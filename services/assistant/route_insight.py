"""One route/time explanation shared by the map rehearsal and Agent tools."""

from __future__ import annotations

import bisect
import hashlib
import json
import math
from datetime import datetime, timedelta

from pydantic import Field, field_validator
from shapely.geometry import LineString
from shapely.strtree import STRtree

from planner.georef import distance_m, wgs84_to_enu
from planner.real import _project_geometry
from services.assistant import osm_obstacles
from services.assistant.airspace_snapshot import ConstraintSnapshot, check_route_against_snapshot
from services.assistant.models import ActiveRoute


class RouteInsightQuery(ActiveRoute):
    intake_id: str | None = Field(default=None, max_length=160)
    scheduled_for: datetime | None = None
    preview_speed_mps: float | None = Field(default=None, ge=0.5, le=100)

    @field_validator("scheduled_for")
    @classmethod
    def timezone(cls, value):
        if value is not None and value.tzinfo is None:
            raise ValueError("起飞时刻需要时区")
        return value


def _instant(value):
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        return parsed if parsed.tzinfo else None
    except (ValueError, TypeError, AttributeError):
        return None


def _positive(value):
    return (
        isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value > 0
    )


def interpolate_at(xs, ys, x):
    index = min(len(xs) - 2, max(0, bisect.bisect_right(xs, x) - 1))
    fraction = max(0, min(1, (x - xs[index]) / max(1e-9, xs[index + 1] - xs[index])))
    return ys[index] + fraction * (ys[index + 1] - ys[index])


def _building_snapshot(saved, planning, origin):
    scene_id = saved.get("scene_id") or planning.get("scene_id")
    clearance = saved.get("clearance_m", planning.get("clearance_m"))
    clearance = (
        float(clearance)
        if not isinstance(clearance, bool) and (clearance == 0 or _positive(clearance))
        else None
    )
    basis = {
        "status": "unavailable",
        "scene_id": scene_id,
        "clearance_m": clearance,
        "reason": "未保存建筑快照，未核实局部建筑避障。",
    }
    if not scene_id:
        return basis, [], None, None
    try:
        scene = osm_obstacles.load_cached_scene(scene_id)
        metadata = scene["metadata"]
        if metadata.get("coverage_status") not in {"complete", "queried_empty"}:
            raise ValueError("建筑覆盖不完整")
        features = scene["obstacles"]["features"]
        polygons = [_project_geometry(f["geometry"], origin) for f in features]
        west, south, east, north = metadata["bbox"]
        coverage = _project_geometry(
            {
                "type": "Polygon",
                "coordinates": [[(west, south), (east, south), (east, north), (west, north), (west, south)]],
            },
            origin,
        )
        basis.update(
            status="ok",
            reason="同一保存建筑快照的局部直连复核；不是原规划器的逐步日志。",
            fetched_at=metadata.get("source_fetched_at", metadata.get("fetched_at")),
            source=metadata.get("source"),
            bbox=metadata["bbox"],
            geometry_digest=hashlib.sha256(
                json.dumps(features, sort_keys=True, allow_nan=False).encode()
            ).hexdigest(),
        )
        return basis, features, STRtree(polygons), coverage
    except (osm_obstacles.OSMDataUnavailable, ValueError, TypeError, KeyError, AttributeError):
        basis["reason"] = "建筑快照过期、不完整或不可用，未绕过缓存时效，也未重新联网。"
        return basis, [], None, None


def route_insight(query: RouteInsightQuery, store) -> dict:
    item, saved, planning = {}, {}, {}
    if query.intake_id:
        try:
            item = store.get(query.intake_id)
        except (KeyError, ValueError):
            return {"status": "unavailable", "reason": "工单不存在，请重新打开工单地图。"}
        saved = item.get("real_route") or {}
        points = [(p.get("lng", p.get("x")), p.get("lat", p.get("y"))) for p in saved.get("waypoints", [])]
        if (
            saved.get("status") != "ok"
            or saved.get("route_id") != query.route_id
            or points != query.waypoints
            or query.frame != "WGS84"
        ):
            return {
                "status": "route_mismatch",
                "reason": "当前地图与工单路线版本不同，未借用旧路线的时间与拐点。",
            }
        planning = saved.get("planning_result") or {}
    points = query.waypoints
    distances = [0.0]
    for a, b in zip(points, points[1:], strict=False):
        length = distance_m(a, b) if query.frame == "WGS84" else math.dist(a, b)
        distances.append(distances[-1] + length)
    total = distances[-1]
    if total <= 0:
        return {"status": "unavailable", "reason": "航线没有可播放的长度。"}
    departure = _instant(item.get("scheduled_for")) if item else query.scheduled_for
    weather = planning.get("weather") or {}
    knots = []
    # Reuse only a complete, monotone ETA curve bound to this saved route.
    if (
        query.preview_speed_mps is None
        and departure
        and (weather.get("provenance") or {}).get("time_basis")
        and (weather.get("flight_feasibility") or {}).get("status") != "infeasible"
    ):
        for sample in weather.get("samples") or []:
            at, distance = _instant(sample.get("eta")), sample.get("s_m")
            if (
                at is None
                or not isinstance(distance, (int, float))
                or isinstance(distance, bool)
                or not math.isfinite(distance)
            ):
                knots = []
                break
            knots.append((distance, (at - departure).total_seconds()))
    valid_knots = (
        len(knots) >= 2
        and abs(knots[0][0]) <= 1
        and abs(knots[0][1]) <= 1
        and abs(knots[-1][0] - total) <= 2
        and all(b[0] > a[0] and b[1] > a[1] for a, b in zip(knots, knots[1:], strict=False))
    )
    if valid_knots:
        knots[0] = (0.0, 0.0)
        knots[-1] = (total, knots[-1][1])
        timing_source = "工单已保存的沿线 ETA 曲线（模式估计，含缺风回退时段）"
        speed = None
    else:
        estimate = (planning.get("vehicle_assessment") or {}).get("estimate") or {}
        duration = estimate.get("duration_s") if query.preview_speed_mps is None else None
        if _positive(duration):
            speed, timing_source = total / duration, "工单保存的机型参考耗时，沿距离插值"
        else:
            # ponytail: constant rehearsal ground speed; use saved ETA knots when available.
            speed = query.preview_speed_mps or 12.0
            duration = total / speed
            timing_source = f"演练地速假设 {speed:g} m/s；不含风、起降、悬停和转弯减速"
        knots = [(0.0, 0.0), (total, duration)]
    xs, ys = zip(*knots, strict=True)
    times = [interpolate_at(xs, ys, distance) for distance in distances]
    if departure:
        try:
            departure + timedelta(seconds=times[-1])
        except (ValueError, OverflowError):
            return {"status": "unavailable", "reason": "预计到达时刻超出可表示的日期范围。"}
    snapshot = item.get("constraint_snapshot") or planning.get("constraint_snapshot")
    snapshot = ConstraintSnapshot.model_validate(snapshot) if snapshot else None
    building_basis, buildings, building_tree, building_coverage = (
        _building_snapshot(saved, planning, points[0])
        if query.frame == "WGS84"
        else ({"status": "unavailable", "reason": "未将局部 ENU 航线借用为真实建筑数据。"}, [], None, None)
    )
    inspection_digest = hashlib.sha256(
        json.dumps(
            {
                "route_id": query.route_id,
                "frame": query.frame,
                "waypoints": points,
                "snapshot_digest": snapshot.digest if snapshot else None,
                "constraint_schedule": item.get("scheduled_for") if snapshot else None,
                "building_basis": building_basis,
            },
            sort_keys=True,
            allow_nan=False,
        ).encode()
    ).hexdigest()
    highlighted_buildings = {}
    turns = []
    # Zero-length samples are not turns; retain original waypoint numbers.
    distinct = [0]
    for index in range(1, len(points)):
        if distances[index] - distances[distinct[-1]] > 0.01:
            distinct.append(index)
    for before, index, after in zip(distinct, distinct[1:], distinct[2:], strict=False):
        a, p, b = points[before], points[index], points[after]
        incoming = wgs84_to_enu(a, p) if query.frame == "WGS84" else (p[0] - a[0], p[1] - a[1])
        outgoing = wgs84_to_enu(p, b) if query.frame == "WGS84" else (b[0] - p[0], b[1] - p[1])
        angle = (math.degrees(math.atan2(*outgoing)) - math.degrees(math.atan2(*incoming)) + 180) % 360 - 180
        if abs(angle) < 1:
            continue
        reason = "A* 折线转向；未保存该拐点的独立成因，不能指定某栋建筑为原因"
        zones, building_hits, path_clear = [], [], None
        if snapshot and query.frame == "WGS84" and len(turns) < 20:
            shortcut = check_route_against_snapshot([a, b], snapshot, scheduled_for=item.get("scheduled_for"))
            zones = shortcut.get("conflicting_zone_ids") or []
            if zones:
                reason = (
                    "该拐点前后直连会穿越/接触已知区域 " + "、".join(zones[:4]) + "；依据同一约束快照复核"
                )
        if building_tree is not None and len(turns) < 20:
            shortcut = LineString([wgs84_to_enu(points[0], x) for x in (a, b)])
            actual = LineString([wgs84_to_enu(points[0], x) for x in (a, p, b)])
            clearance = building_basis.get("clearance_m") or 0
            hits = building_tree.query(shortcut, predicate="dwithin", distance=clearance)
            actual_hits = building_tree.query(actual, predicate="dwithin", distance=clearance)
            path_clear = not len(actual_hits) if building_coverage.covers(actual) else None
            shortcut_ids = []
            for hit in sorted({int(h) for h in (*hits, *actual_hits)})[:3]:
                feature = buildings[int(hit)]
                feature_id = str((feature.get("properties") or {}).get("id") or f"building-{hit}")[:160]
                building_hits.append(feature_id)
                if hit in hits:
                    shortcut_ids.append(feature_id)
                highlighted_buildings[feature_id] = {
                    "type": "Feature",
                    "properties": {"id": feature_id},
                    "geometry": feature["geometry"],
                }
            if shortcut_ids:
                rule = (
                    f"{clearance:g} m 净空范围"
                    if building_basis.get("clearance_m") is not None
                    else "足迹（净空间隔未记录）"
                )
                building_reason = "前后航点直连会进入建筑 " + "、".join(shortcut_ids) + " 的" + rule
                building_reason += (
                    "；原拐弯航段未触及这些缓存建筑的检查范围"
                    if path_clear is True
                    else "；原航段也存在建筑冲突，需重新规划"
                    if path_clear is False
                    else "；原航段超出快照覆盖范围，净空未核实"
                )
                reason = (reason + "；" if zones else "") + building_reason
            elif path_clear is False:
                reason = "原航段存在建筑净空冲突，不能把该转向解释为避障成功，需重新规划。"
            elif path_clear is None:
                reason += "；原航段超出快照覆盖范围，净空未核实。"
        if building_tree is None and not zones:
            reason += "；" + building_basis["reason"]
        turns.append(
            {
                "waypoint": index + 1,
                "angle_deg": round(angle, 1),
                "direction": "右" if angle > 0 else "左",
                "distance_m": distances[index],
                "elapsed_s": times[index],
                "reason": reason,
                "before_waypoint": before + 1,
                "after_waypoint": after + 1,
                "building_ids": building_hits,
                "zone_ids": zones,
                "path_building_clear": path_clear,
            }
        )
    vehicle = (planning.get("vehicle_assessment") or {}).get("vehicle") or {}
    capacity, payload = vehicle.get("max_payload_kg"), item.get("payload_kg")
    loads = (
        max(1, math.ceil(payload / capacity))
        if _positive(capacity) and isinstance(payload, (int, float)) and payload >= 0
        else None
    )
    fleet = {
        "available_aircraft": None,
        "payload_loads": loads,
        "reason": (
            f"载荷 {payload:g} kg / 单架载荷上限 {capacity:g} kg，需要至少 {loads} 个载荷批次；假设全部同时运送才对应 {loads} 架。实际可用飞机数量未接入。"
            if loads is not None
            else "缺少已选机型载荷上限或任务载荷，无法计算架次；实际可用飞机数量未接入。"
        ),
    }
    waypoint_times = [
        {
            "waypoint": i + 1,
            "point": list(p),
            "distance_m": distances[i],
            "elapsed_s": times[i],
            "at": (departure + timedelta(seconds=times[i])).isoformat() if departure else None,
        }
        for i, p in enumerate(points)
    ]
    return {
        "status": "ok",
        "route_id": query.route_id,
        "intake_id": query.intake_id,
        "frame": query.frame,
        "inspection_digest": inspection_digest,
        "building_basis": building_basis,
        "building_features": list(highlighted_buildings.values()),
        "source": "当前地图实际航点与已绑定工单" if query.intake_id else "当前地图航点（未绑定工单）",
        "length_m": total,
        "duration_s": times[-1],
        "departure_at": departure.isoformat() if departure else None,
        "arrival_at": waypoint_times[-1]["at"],
        "timing_source": timing_source,
        "speed_mps": speed,
        "time_knots": [{"distance_m": x, "elapsed_s": y} for x, y in knots],
        "waypoint_times": waypoint_times,
        "turns": turns,
        "turn_count": len(turns),
        "turn_threshold_deg": 1,
        "fleet": fleet,
        "is_simulated": True,
        "dispatch_enabled": False,
        "limitation": "规划演练插值，不是实时遥测或承诺到达时刻；转向按相邻非重合航段夹角≥1°计数，忽略数值抖动。",
    }
