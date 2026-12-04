import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  parseAssistantHealth,
  parseAssistantNdjson,
  parseAssistantResult,
  parseCapabilities,
  parsePlaceSearch,
} from './.generated/model/assistant_parse.ts';
import type { AssistantPacket, AssistantResult } from './.generated/model/assistant_types.ts';
import { collectBounds, polygonContains, routeDistance, zoneAt } from './.generated/model/map_math.ts';
import { unwrapPayload } from './.generated/model/json_read.ts';
import { createDemoContext, DemoTerrainModel } from './.generated/model/assistant_context.ts';
import { parseScene } from './.generated/model/parse.ts';

declare const process: { exit(code: number): never };

function assert(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(message);
  }
}

function sampleResult(): AssistantResult {
  return {
    turn_id: '123e4567-e89b-42d3-a456-426614174000',
    provider: 'local',
    text: '已生成可编辑的任务卡。',
    traces: [{
      id: 'tool-1',
      name: 'update_task_draft',
      status: 'completed',
      elapsed_ms: 2.5,
      source: '本地业务工具',
      arguments: { payload_kg: 1 },
      result: { status: 'ok' },
    }],
    documents: [{
      path: 'docs/接口契约.md',
      heading: 'Task',
      start_line: 31,
      end_line: 44,
      revision: 'abc123',
      text: '字段不全时走确认流程，不允许猜。',
    }],
    draft: { name: '医疗配送', origin: '医疗物资中转站', destination: '北区应急中心', payload_kg: 1, priority: 'P1' },
    draft_digest: 'draft-v1',
    route: {
      status: 'geometry_only',
      route_id: 'preview-v1',
      draft_digest: 'draft-v1',
      waypoints: [[150, 150], [600, 700], [2650, 2750]],
      length_m: 3000,
      waypoint_count: 3,
      source: 'planner.astar',
      assumptions: '仅几何预览',
      dispatch_enabled: false,
    },
    risk: null,
    task_status: null,
    dispatch_enabled: false,
    is_simulated: true,
    created_at: '2026-12-04T06:00:00Z',
    clarification: null,
    presentation: {
      version: 1,
      blocks: [{
        type: 'metrics',
        title: '飞行状态',
        source: '演示遥测',
        as_of: null,
        note: '不是实测',
        metrics: [{ label: '电量', value: 83.4, unit: '%' }],
        chart: null,
        columns: [],
        rows: [],
        timeline: [],
        route: null,
      }],
    },
  };
}

function main(): void {
  const result = sampleResult();
  const parsed = parseAssistantResult(result as unknown as ESObject);
  assert(parsed.draft?.payload_kg === 1, 'draft parsed');
  assert(parsed.route?.waypoints.length === 3, 'preview parsed');
  const withPresentation = parseAssistantResult({
    ...result,
    presentation: {
      version: 1,
      blocks: [{
        type: 'metrics', title: '飞行状态', source: '演示遥测', as_of: null, note: '不是实测',
        items: [{ label: '电量', value: 83.4, unit: '%' }],
      }],
    },
  } as unknown as ESObject);
  assert(withPresentation.presentation?.blocks[0].metrics[0].value === 83.4, 'metrics parsed');
  assert(parsed.documents[0].start_line === 31, 'document evidence parsed');
  const risk = parseAssistantResult({
    ...result,
    risk: {
      status: 'review_required', focus_point: [2100, 1900], remaining_segment_count: 1,
      affected_segments: [{ segment: 7, distance_m: [2100, 2200] }], terrain_revision: 1,
      limitation: '仅平面筛查', source: '演示地形', stale: false,
    },
  } as unknown as ESObject);
  assert(risk.risk?.affected_segments.length === 1 && risk.risk.focus_point?.[0] === 2100, 'risk detail parsed');

  const packets: AssistantPacket[] = [];
  const ndjson = [
    JSON.stringify({ type: 'start', provider: 'local' }),
    JSON.stringify({ type: 'tool_start', id: 'tool-1', name: 'update_task_draft' }),
    JSON.stringify({ type: 'tool_result', trace: result.traces[0] }),
    JSON.stringify({ type: 'result', result }),
    '',
  ].join('\n');
  const streamed = parseAssistantNdjson(ndjson, (packet) => packets.push(packet));
  assert(streamed.turn_id === result.turn_id && packets.length === 4, 'NDJSON complete');
  assert(packets[2].trace?.status === 'completed', 'tool trace packet');

  let invalidBoundary = false;
  try {
    parseAssistantResult({ ...result, dispatch_enabled: true } as unknown as ESObject);
  } catch (_err) {
    invalidBoundary = true;
  }
  assert(invalidBoundary, 'dispatch=true is rejected');

  let invalidPoints = false;
  try {
    parseAssistantResult({
      ...result,
      route: { ...result.route!, waypoints: [[150, 150], [4000, 200]], waypoint_count: 2 },
    } as unknown as ESObject);
  } catch (_err) {
    invalidPoints = true;
  }
  assert(invalidPoints, 'out-of-scene preview is rejected');

  const health = parseAssistantHealth({
    status: 'ok', protocol: 'aeris-assistant-1', provider: 'maas', model_configured: true, dispatch_enabled: false,
  } as ESObject);
  assert(health.provider === 'maas' && health.model_configured, 'assistant health');
  const capabilities = parseCapabilities({
    available: ['文档问答'], pending: ['飞控下发'], dispatch_enabled: false, is_simulated: true,
  } as ESObject);
  assert(capabilities.available.length === 1 && capabilities.pending[0] === '飞控下发', 'capabilities');

  const places = parsePlaceSearch({
    places: [{ name: '示例地点', address: '示例地址', point: [121.4737, 31.2304], source: 'osm_search', capturedAt: '2026-12-04T06:00:00Z' }],
    source: 'cache', crs: 'EPSG:4326',
  } as ESObject);
  assert(places.places[0].point[0] === 121.4737, 'WGS84 place search');

  const root = dirname(fileURLToPath(import.meta.url));
  const sceneText = readFileSync(join(root, '../entry/src/main/resources/rawfile/mock/scene_v0.json'), 'utf8');
  const scene = parseScene(unwrapPayload(sceneText));
  const bounds = collectBounds(scene, null, null, [[150, 150], [2650, 2750]]);
  assert(bounds.minX < 0 && bounds.maxX >= 2650 && bounds.maxY >= 2750, 'bounds include real data');
  assert(routeDistance([[0, 0], [300, 400]]) === 500, 'route distance');
  assert(polygonContains(2500, 2500, scene.restriction_zones[3].rings), 'zone contains point');
  assert(zoneAt(scene, 2500, 2500)?.id === 'R04', 'tap selects R04');
  assert(zoneAt(scene, 2999, 2999) === null, 'outside zones stays unselected');

  const terrainModel = new DemoTerrainModel();
  const firstTerrain = terrainModel.inject();
  const secondTerrain = terrainModel.inject();
  assert(firstTerrain.revision === 1 && firstTerrain.count > 0 && firstTerrain.bounds !== null, 'demo terrain first patch');
  assert(secondTerrain.revision === 2 && secondTerrain.maxDelta > 0, 'demo terrain revision and delta');
  assert(createDemoContext([], secondTerrain).terrain?.revision === 2, 'assistant carries explicit demo terrain');
  assert(createDemoContext([], secondTerrain).telemetry_mode === 'demo', 'demo telemetry is not live');

  console.log('assistant and map tests passed');
}

try {
  main();
} catch (err) {
  console.error(err);
  process.exit(1);
}
