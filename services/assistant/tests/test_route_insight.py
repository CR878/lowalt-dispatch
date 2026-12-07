"""Shared route timeline, grounded turn explanations and fleet boundaries."""

import json
from datetime import UTC, datetime, timedelta
from types import SimpleNamespace

import pytest

from planner.georef import enu_to_wgs84
from services.assistant import app as api
from services.assistant import tools
from services.assistant.airspace_snapshot import snapshot_from_geojson
from services.assistant.engine import Engine, Settings
from services.assistant.models import ActiveRoute
from services.assistant.route_insight import RouteInsightQuery, route_insight
from services.assistant.tests.test_airspace_constraints import make_fc, make_zone_feature
from services.assistant.tests.test_assistant import FakeModel, make_turn, tool_call


def cache_building(tmp_path, monkeypatch, item, ring, *, age_hours=0, coverage="complete"):
    scene_id = "e" * 16
    directory = tmp_path / scene_id
    directory.mkdir()
    monkeypatch.setenv("AERIS_OSM_CACHE_DIR", str(tmp_path))
    stamp = (datetime.now(UTC) - timedelta(hours=age_hours)).isoformat()
    bbox = [115.82, 28.69, 115.84, 28.71]
    feature = {
        "type": "Feature",
        "properties": {"id": "osm-way-42"},
        "geometry": {"type": "Polygon", "coordinates": [[enu_to_wgs84((115.83, 28.7), p) for p in ring]]},
    }
    for filename, features in (("obstacles.geojson", [feature]), ("roads.geojson", [])):
        (directory / filename).write_text(
            json.dumps(
                {
                    "type": "FeatureCollection",
                    "status": "real",
                    "bbox": bbox,
                    "fetched_at": stamp,
                    "features": features,
                }
            ),
            encoding="utf-8",
        )
    (directory / "metadata.json").write_text(
        json.dumps(
            {
                "schema_version": 1,
                "scene_id": scene_id,
                "bbox": bbox,
                "fetched_at": stamp,
                "building_count": 1,
                "road_count": 0,
                "coverage_status": coverage,
                "source": "test snapshot",
            }
        ),
        encoding="utf-8",
    )
    item["real_route"].update(scene_id=scene_id, clearance_m=5)
    return feature


def test_building_evidence_uses_bound_snapshot_and_clearance(tmp_path, monkeypatch):
    item, store, query = mission()
    feature = cache_building(tmp_path, monkeypatch, item, [(40, 63), (50, 63), (50, 73), (40, 73), (40, 63)])
    result = route_insight(query, store)
    turn = result["turns"][0]
    assert turn["building_ids"] == ["osm-way-42"]
    assert turn["path_building_clear"] is True
    assert "5 m 净空范围" in turn["reason"]
    assert result["building_features"][0]["geometry"] == json.loads(json.dumps(feature["geometry"]))
    original_digest = result["inspection_digest"]
    item["real_route"]["clearance_m"] = 0
    footprint_only = route_insight(query, store)
    assert footprint_only["turns"][0]["building_ids"] == []
    assert footprint_only["inspection_digest"] != original_digest


@pytest.mark.parametrize("age_hours,coverage", [(48, "complete"), (0, "partial")])
def test_expired_or_partial_buildings_are_not_used(tmp_path, monkeypatch, age_hours, coverage):
    item, store, query = mission()
    cache_building(
        tmp_path,
        monkeypatch,
        item,
        [(35, 35), (60, 35), (60, 65), (35, 65), (35, 35)],
        age_hours=age_hours,
        coverage=coverage,
    )
    result = route_insight(query, store)
    assert result["building_basis"]["status"] == "unavailable"
    assert result["building_features"] == []
    assert result["turns"][0]["path_building_clear"] is None
    assert "未重新联网" in result["turns"][0]["reason"]


def test_original_path_conflict_is_not_explained_as_success(tmp_path, monkeypatch):
    item, store, query = mission()
    cache_building(tmp_path, monkeypatch, item, [(90, -10), (110, -10), (110, 10), (90, 10), (90, -10)])
    result = route_insight(query, store)
    assert result["turns"][0]["path_building_clear"] is False
    assert "需重新规划" in result["turns"][0]["reason"]
    assert result["building_features"][0]["properties"]["id"] == "osm-way-42"


def test_corrupt_geometry_does_not_become_clear_airspace(tmp_path, monkeypatch):
    item, store, query = mission()
    cache_building(tmp_path, monkeypatch, item, [(35, 35), (60, 35), (60, 65), (35, 65), (35, 35)])
    path = tmp_path / ("e" * 16) / "obstacles.geojson"
    fc = json.loads(path.read_text(encoding="utf-8"))
    fc["features"][0]["geometry"] = None
    path.write_text(json.dumps(fc), encoding="utf-8")
    result = route_insight(query, store)
    assert result["building_basis"]["status"] == "unavailable"
    assert result["building_features"] == []


def test_waypoint_action_uses_same_inspection_and_current_turn_despite_roundoff(monkeypatch):
    _, store, query = mission()
    monkeypatch.setattr(tools, "intake_store", store)
    profile = route_insight(query, store)
    turn = make_turn("这里为什么要拐弯")
    active = ActiveRoute.model_validate(
        query.model_dump(exclude={"intake_id", "scheduled_for", "preview_speed_mps"})
    )
    turn.context = turn.context.model_copy(
        update={
            "selected_intake_id": "test-intake",
            "active_route": active,
            "progress": (profile["turns"][0]["distance_m"] + 1e-8) / profile["length_m"],
            "telemetry_mode": "planning",
            "telemetry": None,
        }
    )
    result = Engine(Settings()).run(turn, lambda _: None)
    timeline = next(b for b in result["presentation"]["blocks"] if b["type"] == "timeline")
    focus = next(item["focus"] for item in timeline["items"] if item.get("focus", {}).get("waypoint") == 2)
    assert focus["inspection_digest"] == profile["inspection_digest"]
    assert focus["route_id"] == query.route_id
    assert "当前/前方拐点 2" in result["text"]


def mission():
    points = [(115.83, 28.7), (115.831, 28.7), (115.831, 28.701)]
    item = {
        "scheduled_for": "2026-11-29T09:00:00+08:00",
        "payload_kg": 3,
        "real_route": {
            "status": "ok",
            "route_id": "test-route",
            "waypoints": [{"x": x, "y": y} for x, y in points],
        },
    }
    store = SimpleNamespace(get=lambda key: item)
    query = RouteInsightQuery(
        route_id="test-route", intake_id="test-intake", frame="WGS84", source="test", waypoints=points
    )
    return item, store, query


def test_turns_and_timing_preserve_route_and_do_not_invent_fleet():
    item, store, query = mission()
    result = route_insight(query, store)
    assert result["turn_count"] == 1
    assert result["turns"][0]["direction"] == "左"
    assert "未保存" in result["turns"][0]["reason"]
    assert result["duration_s"] == pytest.approx(result["length_m"] / 12)
    assert result["fleet"]["available_aircraft"] is None
    assert result["fleet"]["payload_loads"] is None
    item["real_route"]["planning_result"] = {"vehicle_assessment": {"vehicle": {"max_payload_kg": 2}}}
    result = route_insight(query, store)
    assert result["fleet"]["payload_loads"] == 2
    assert result["fleet"]["available_aircraft"] is None
    query.waypoints[1] = (115.832, 28.7)
    assert route_insight(query, store)["status"] == "route_mismatch"


def test_saved_eta_curve_and_explicit_speed_override_are_shared():
    item, store, query = mission()
    base = route_insight(query, store)
    middle, last = [p["distance_m"] for p in base["waypoint_times"]][1:]
    item["real_route"]["planning_result"] = {
        "weather": {
            "provenance": {"time_basis": "reference"},
            "samples": [
                {"s_m": 0, "eta": "2026-11-29T09:00:00+08:00"},
                {"s_m": middle, "eta": "2026-11-29T09:01:00+08:00"},
                {"s_m": last, "eta": "2026-11-29T09:01:30+08:00"},
            ],
        }
    }
    result = route_insight(query, store)
    assert result["duration_s"] == 90
    assert result["waypoint_times"][1]["elapsed_s"] == 60
    assert "ETA" in result["timing_source"]
    query.preview_speed_mps = 5
    override = route_insight(query, store)
    assert override["duration_s"] == pytest.approx(last / 5)
    assert "演练地速假设 5" in override["timing_source"]


def test_turn_reason_has_a_reproducible_shortcut_conflict():
    item, store, query = mission()
    snapshot = snapshot_from_geojson(
        make_fc([make_zone_feature("Z-shortcut", [[(35, 35), (60, 35), (60, 65), (35, 65), (35, 35)]])])
    )
    item["constraint_snapshot"] = snapshot.model_dump(mode="json")
    result = route_insight(query, store)
    assert "Z-shortcut" in result["turns"][0]["reason"]
    assert "直连" in result["turns"][0]["reason"]
    item["scheduled_for"] = "2026-11-29T11:00:00+08:00"
    assert route_insight(query, store)["inspection_digest"] != result["inspection_digest"]


@pytest.mark.parametrize(
    "question",
    ["为什么那里要拐弯", "这个地方要拐几次弯", "一共要有多少飞机", "预计飞多久，给我图表", "09:00:05 在哪儿"],
)
def test_agent_uses_actual_route_tool_and_rich_blocks(monkeypatch, question):
    _, store, query = mission()
    monkeypatch.setattr(tools, "intake_store", store)
    turn = make_turn(question)
    turn.context = turn.context.model_copy(
        update={
            "selected_intake_id": "test-intake",
            "active_route": ActiveRoute.model_validate(
                query.model_dump(exclude={"intake_id", "scheduled_for", "preview_speed_mps"})
            ),
            "progress": 0.5,
            "telemetry_mode": "planning",
            "telemetry": None,
        }
    )
    for settings, model in [
        (Settings(), None),
        (
            Settings(provider="maas"),
            FakeModel(
                [tool_call("explain_route_details", {}), {"role": "assistant", "content": "见工具结果"}]
            ),
        ),
    ]:
        result = Engine(settings, model).run(turn, lambda _: None)
        trace = result["traces"][0]
        assert trace["name"] == "explain_route_details"
        assert trace["status"] == "completed"
        assert {b["type"] for b in result["presentation"]["blocks"]} >= {
            "metrics",
            "chart",
            "table",
            "timeline",
        }
        assert "数量未接入" in result["text"]
        assert trace["result"]["route_id"] == "test-route"


def test_readonly_endpoint_validates_geometry_and_matches_agent(client, monkeypatch):
    _, store, query = mission()
    monkeypatch.setattr(api, "intake_store", store)
    response = client.post("/api/assistant/navigation/insight", json=query.model_dump(mode="json"))
    assert response.status_code == 200
    assert response.json() == route_insight(query, store)
    body = query.model_dump(mode="json")
    body["waypoints"][0] = [181, 30]
    assert client.post("/api/assistant/navigation/insight", json=body).status_code == 422
    monkeypatch.setattr(
        api.app.state.identity, "user", lambda _: {"id": "viewer", "permissions": ["map.read"]}
    )
    assert (
        client.post("/api/assistant/navigation/insight", json=query.model_dump(mode="json")).status_code
        == 200
    )
    assert client.post("/api/assistant/intakes/test-intake/route", json={}).status_code == 403


def test_zero_length_and_missing_time_do_not_invent_motion():
    _, store, query = mission()
    query.intake_id = None
    query.frame = "ENU"
    query.waypoints = [(0, 0), (0, 0)]
    assert route_insight(query, store)["status"] == "unavailable"
    query.waypoints = [(0, 0), (100, 0), (100, 0), (100, 100)]
    result = route_insight(query, store)
    assert result["turn_count"] == 1
    assert result["arrival_at"] is None


def test_clock_query_does_not_extrapolate_and_handles_midnight(monkeypatch):
    item, store, query = mission()
    monkeypatch.setattr(tools, "intake_store", store)
    active = ActiveRoute.model_validate(
        query.model_dump(exclude={"intake_id", "scheduled_for", "preview_speed_mps"})
    )
    turn = make_turn("10:00 在哪儿")
    turn.context = turn.context.model_copy(
        update={"selected_intake_id": "test-intake", "active_route": active}
    )
    result = Engine(Settings()).run(turn, lambda _: None)
    assert "未外推" in result["text"]
    assert "cursor" not in result["traces"][0]["result"]
    item["scheduled_for"] = "2026-11-29T23:59:58+08:00"
    turn.text = "00:00:05 在哪里"
    result = Engine(Settings()).run(turn, lambda _: None)
    assert result["traces"][0]["result"]["cursor"]["elapsed_s"] == 7


def test_agent_tool_capabilities_are_live_registration_counts():
    result = Engine(Settings()).run(make_turn("Agent 现在有哪些工具调用？"), lambda _: None)
    caps = result["traces"][0]["result"]
    assert caps["tool_count"] == len(tools.Toolset.SPECS)
    assert "explain_route_details" in caps["tools"]
    assert any(b["type"] == "table" for b in result["presentation"]["blocks"])
