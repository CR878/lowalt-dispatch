import { lngLatToEnu } from '../common/EnuGeo';
import type { JsonObject, JsonValue } from './json_types';
import type { InsightRequest, PreviewRoute, ToolTrace } from './assistant_types';

export interface PlanningStepView {
  key: string;
  label: string;
  status: string;
  statusLabel: string;
  detail: string;
}

export interface PhaseChip {
  key: string;
  shortLabel: string;
  stateLabel: string;
}

export interface GapItem {
  key: string;
  title: string;
  impact: string;
}

/** 从已有工单接口读到的路线证据。没有的字段留空，不补造阶段或耗时。 */
export interface IntakeCard {
  intakeId: string;
  origin: string;
  destination: string;
  routeStatusLabel: string;
  pending: boolean;
  lengthKm: string;
  verdict: string;
  steps: PlanningStepView[];
  chips: PhaseChip[];
  completedCount: number;
  phaseGapCount: number;
  gaps: GapItem[];
  routeId: string;
  frame: string;
  waypoints: number[][];
  savedNote: string;
}

const PHASE_KEYS: string[] = ['airspace', 'buildings', 'search', 'check', 'weather', 'result'];
const PHASE_LABELS: string[] = ['绑定空域约束', '加载建筑场景', '搜索避障航线', '复核实际航段', '评估沿线环境', '发布规划结果'];
const PHASE_SHORT: string[] = ['空域', '场景', '寻路', '校验', '环境', '结果'];
const INCOMPLETE: string[] = [
  'unavailable', 'blocked', 'no_route', 'error', 'route_mismatch', 'no_match', 'needs_map_pin', 'ambiguous'
];

function asRecord(value: JsonValue): JsonObject | null {
  if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  return value as JsonObject;
}

function finiteNumber(value: JsonValue): number | null {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return null;
  }
  return value;
}

function token(value: JsonValue, limit: number): string {
  if (typeof value !== 'string') {
    return '';
  }
  const trimmed = value.trim();
  return trimmed.length > limit ? trimmed.slice(0, limit) : trimmed;
}

function textOf(value: JsonValue, limit: number): string {
  if (typeof value !== 'string') {
    return '';
  }
  const trimmed = value.trim();
  if (trimmed === 'null' || trimmed === 'undefined' || trimmed === 'unavailable' || trimmed === 'not_implemented') {
    return '';
  }
  return trimmed.length > limit ? trimmed.slice(0, limit) : trimmed;
}

function cleanSentence(value: string): string {
  const text = textOf(value, 450);
  return text.length > 0 ? text : '';
}

function phaseIndex(key: string): number {
  for (let i = 0; i < PHASE_KEYS.length; i++) {
    if (PHASE_KEYS[i] === key) {
      return i;
    }
  }
  return -1;
}

function statusLabel(status: string): string {
  if (status === 'running') {
    return '进行中';
  }
  if (status === 'completed') {
    return '已完成';
  }
  if (status === 'error') {
    return '未通过';
  }
  if (status === 'unavailable') {
    return '数据不完整';
  }
  return '';
}

export function toolStateLabel(trace: ToolTrace): string {
  if (trace.status === 'running') {
    return '正在执行';
  }
  if (trace.status === 'error') {
    return '执行中断';
  }
  const status = token(trace.result['status'], 40);
  for (let i = 0; i < INCOMPLETE.length; i++) {
    if (status === INCOMPLETE[i]) {
      return '返回缺口';
    }
  }
  return '已返回';
}

export function toolSummary(trace: ToolTrace): string {
  if (trace.status === 'running') {
    return '正在读取或计算，请等待工具返回。';
  }
  const result = trace.result;
  if (trace.status === 'error') {
    const reason = cleanSentence(textOf(result['reason'], 450));
    return reason.length > 0 ? reason : '调用已停止、超时或失败，没有完整结果。';
  }
  const status = token(result['status'], 40);
  let incomplete = false;
  for (let i = 0; i < INCOMPLETE.length; i++) {
    if (status === INCOMPLETE[i]) {
      incomplete = true;
    }
  }
  if (incomplete) {
    const reason = cleanSentence(textOf(result['reason'], 450));
    if (reason.length > 0) {
      return reason;
    }
    const summary = cleanSentence(textOf(result['summary'], 450));
    if (summary.length > 0) {
      return summary;
    }
    const note = cleanSentence(textOf(result['note'], 450));
    return note.length > 0 ? note : '缺少可用依据，请核对数据与输入后重试。';
  }
  if (trace.name === 'resolve_real_place') {
    const point = result['point'];
    if (Array.isArray(point) && point.length === 2) {
      const lng = finiteNumber(point[0] as JsonValue);
      const lat = finiteNumber(point[1] as JsonValue);
      if (lng !== null && lat !== null) {
        const name = textOf(result['name'], 80);
        return '识别地点：' + (name.length > 0 ? name : '所选地点') + '\n经纬度：' +
          lng.toFixed(6) + ', ' + lat.toFixed(6) + '\n请核对是否为预期校区或实际起降点。';
      }
    }
    const candidates = result['candidates'];
    if (Array.isArray(candidates) && candidates.length > 0) {
      return '找到 ' + String(candidates.length) + ' 个地点候选，需确认具体地点后规划。';
    }
  }
  if (trace.name === 'search_project_docs' && Array.isArray(result['excerpts'])) {
    const excerpts = result['excerpts'] as JsonValue[];
    const headings: string[] = [];
    for (let i = 0; i < excerpts.length && headings.length < 2; i++) {
      const row = asRecord(excerpts[i]);
      if (row !== null) {
        const heading = textOf(row['heading'], 80);
        const path = textOf(row['path'], 80);
        const label = heading.length > 0 ? heading : path;
        if (label.length > 0) {
          headings.push(label);
        }
      }
    }
    if (excerpts.length === 0) {
      return '没有检索到匹配依据，当前问题尚不能由项目文档确认。';
    }
    return '检索到 ' + String(excerpts.length) + ' 条文档依据' +
      (headings.length > 0 ? '：' + headings.join('、') : '') + '。可在回答下方查看来源章节。';
  }
  if (trace.name === 'explain_route_details') {
    const length = finiteNumber(result['length_m']);
    const duration = finiteNumber(result['duration_s']);
    const turns = finiteNumber(result['turn_count']);
    if (length !== null && duration !== null && turns !== null) {
      const timing = textOf(result['timing_source'], 180);
      return '当前路线 ' + (length / 1000).toFixed(2) + ' km，预计 ' + (duration / 60).toFixed(1) +
        ' 分钟，计数转向 ' + String(turns) + ' 次。\n耗时依据：' + (timing.length > 0 ? timing : '未记录') + '。';
    }
  }
  if (trace.name === 'get_airspace_zones') {
    const count = finiteNumber(result['enforced_zone_count']);
    if (count !== null) {
      return '本次快照包含 ' + String(count) + ' 个参与避让区域。此记录不构成官方空域放行。';
    }
  }
  if (trace.name === 'create_task_intake') {
    const intake = asRecord(result['intake']);
    const route = intake === null ? null : asRecord(intake['real_route']);
    const routeStatus = route === null ? '' : token(route['status'], 40);
    if (routeStatus === 'pending') {
      return '工单已保存。路线正在后台计算，刷新工单可看到阶段或结果。';
    }
    if (routeStatus === 'ok') {
      return '工单已保存。已保存几何路线。地图页只展示局部示意航线，经纬度航线不在这里描画。';
    }
    if (intake !== null) {
      return '工单已保存。路线结果待核实，请查看工单中的缺口。';
    }
  }
  const summary = cleanSentence(textOf(result['summary'], 450));
  if (summary.length > 0) {
    return summary;
  }
  const reason = cleanSentence(textOf(result['reason'], 450));
  if (reason.length > 0) {
    return reason;
  }
  const note = cleanSentence(textOf(result['note'], 450));
  if (note.length > 0) {
    return note;
  }
  return '工具已返回业务数据。';
}

export function intakeIdFromTraces(traces: ToolTrace[]): string {
  for (let i = traces.length - 1; i >= 0; i--) {
    if (traces[i].name !== 'create_task_intake') {
      continue;
    }
    const direct = textOf(traces[i].result['intake_id'], 160);
    if (direct.length > 0) {
      return direct;
    }
    const intake = asRecord(traces[i].result['intake']);
    if (intake !== null) {
      const nested = textOf(intake['intake_id'], 160);
      if (nested.length > 0) {
        return nested;
      }
    }
  }
  return '';
}

function readSteps(value: JsonValue): PlanningStepView[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > 12) {
    return [];
  }
  const steps: PlanningStepView[] = [];
  for (let i = 0; i < value.length; i++) {
    const row = asRecord(value[i] as JsonValue);
    if (row === null) {
      continue;
    }
    const key = token(row['key'], 40);
    const index = phaseIndex(key);
    const status = token(row['status'], 20);
    const detail = textOf(row['detail'], 1000);
    const label = statusLabel(status);
    if (index < 0 || label.length === 0 || detail.length === 0) {
      continue;
    }
    steps.push({
      key: key,
      label: PHASE_LABELS[index],
      status: status,
      statusLabel: label,
      detail: detail
    });
  }
  return steps;
}

function readLonLat(value: JsonValue): number[] | null {
  if (Array.isArray(value) && value.length >= 2) {
    const lng = finiteNumber(value[0] as JsonValue);
    const lat = finiteNumber(value[1] as JsonValue);
    if (lng !== null && lat !== null && lng >= -180 && lng <= 180 && lat >= -85.0511 && lat <= 85.0511) {
      return [lng, lat];
    }
    return null;
  }
  const row = asRecord(value);
  if (row === null) {
    return null;
  }
  const lng = finiteNumber(row['lng']) !== null ? finiteNumber(row['lng']) : finiteNumber(row['x']);
  const lat = finiteNumber(row['lat']) !== null ? finiteNumber(row['lat']) : finiteNumber(row['y']);
  if (lng === null || lat === null || lng < -180 || lng > 180 || lat < -85.0511 || lat > 85.0511) {
    return null;
  }
  return [lng, lat];
}

function routeStatusLabel(status: string): string {
  if (status === 'pending') {
    return '后台计算中';
  }
  if (status === 'ok') {
    return '几何路线已生成';
  }
  if (status === 'no_route') {
    return '未生成可用路线';
  }
  if (status.length === 0) {
    return '路线状态还没有返回';
  }
  return '路线没有生成';
}

function pushGap(gaps: GapItem[], key: string, title: string, impact: string): void {
  for (let i = 0; i < gaps.length; i++) {
    if (gaps[i].key === key) {
      return;
    }
  }
  const clean = textOf(impact, 400);
  gaps.push({ key: key, title: title, impact: clean.length > 0 ? clean : title });
}

export function parseIntakeCard(raw: JsonValue): IntakeCard | null {
  const obj = asRecord(raw);
  if (obj === null) {
    return null;
  }
  const intakeId = textOf(obj['intake_id'], 160);
  if (intakeId.length === 0) {
    return null;
  }
  const origin = asRecord(obj['origin']);
  const destination = asRecord(obj['destination']);
  const route = asRecord(obj['real_route']);
  const planning = route === null ? null : asRecord(route['planning_result']);
  let steps = readSteps(obj['planning_progress']);
  if (steps.length === 0 && planning !== null) {
    steps = readSteps(planning['planning_progress']);
  }
  const chips: PhaseChip[] = [];
  let completedCount = 0;
  let phaseGapCount = 0;
  if (steps.length > 0) {
    for (let i = 0; i < PHASE_KEYS.length; i++) {
      let state = '尚未执行';
      for (let j = 0; j < steps.length; j++) {
        if (steps[j].key === PHASE_KEYS[i]) {
          state = steps[j].statusLabel;
          if (steps[j].status === 'completed') {
            completedCount += 1;
          }
          if (steps[j].status === 'error' || steps[j].status === 'unavailable') {
            phaseGapCount += 1;
          }
        }
      }
      chips.push({ key: PHASE_KEYS[i], shortLabel: PHASE_SHORT[i], stateLabel: state });
    }
  }
  const status = route === null ? '' : token(route['status'], 40);
  const length = route === null ? null : finiteNumber(route['length_m']);
  const check = route === null ? asRecord(obj['airspace_check']) : asRecord(route['airspace_check']);
  const verdict = check === null ? '' : textOf(check['verdict_label'], 240);
  const frame = route === null ? '' : token(route['frame'], 16);
  const routeId = route === null ? '' : textOf(route['route_id'], 160);
  const waypoints: number[][] = [];
  if (frame === 'WGS84' && route !== null && Array.isArray(route['waypoints'])) {
    const rows = route['waypoints'] as JsonValue[];
    for (let i = 0; i < rows.length && waypoints.length < 1000; i++) {
      const point = readLonLat(rows[i]);
      if (point !== null) {
        waypoints.push(point);
      }
    }
  }
  const gaps: GapItem[] = [];
  for (let i = 0; i < steps.length; i++) {
    if (steps[i].status === 'error' || steps[i].status === 'unavailable') {
      const title = steps[i].key === 'weather' ? '沿线环境数据不完整' :
        steps[i].key === 'search' ? '几何寻路未完成' :
          steps[i].key === 'check' ? '航段校验未通过' : '规划阶段存在缺口';
      pushGap(gaps, steps[i].key, title, steps[i].detail);
    }
  }
  const weather = asRecord(obj['weather']);
  const routeWeather = planning === null ? null : asRecord(planning['weather']);
  const weatherStatus = routeWeather !== null ? token(routeWeather['status'], 40) :
    weather === null ? '' : token(weather['status'], 40);
  if (weatherStatus.length > 0 && weatherStatus !== 'ok') {
    const reason = routeWeather !== null ? textOf(routeWeather['reason'], 240) : textOf(weather === null ? '' : weather['reason'], 240);
    pushGap(gaps, 'weather', '沿线天气未完整获取', reason.length > 0 ? reason : '沿线天气没有完整记录，没有把缺失值当成零风。');
  }
  const energy = routeWeather === null ? null : asRecord(routeWeather['energy']);
  if (energy !== null && token(energy['status'], 40) !== 'ok') {
    const reason = textOf(energy['reason'], 240);
    pushGap(gaps, 'energy', '能耗与备降余量待核实', reason.length > 0 ? reason : '缺少完整天气或已标定机型依据，实际能耗与备降余量未判定。');
  }
  pushGap(gaps, 'official', '官方空域待人工核对', '当前已知区域检查不能替代飞行许可核验。');
  if (check !== null && check['passed_known_snapshot'] === false) {
    pushGap(gaps, 'airspace', '路线存在已知区域冲突', verdict.length > 0 ? verdict : '已知区域检查未通过。');
  } else if (check !== null && check['passed_known_snapshot'] !== true) {
    pushGap(gaps, 'airspace', '已知空域检查未判定', verdict.length > 0 ? verdict : '未绑定完整的空域检查结论。');
  }
  const saved = route === null ? '' : textOf(route['note'], 240);
  return {
    intakeId: intakeId,
    origin: origin === null ? '' : textOf(origin['name'], 120),
    destination: destination === null ? '' : textOf(destination['name'], 120),
    routeStatusLabel: routeStatusLabel(status),
    pending: status === 'pending',
    lengthKm: length === null || length < 0 ? '' : (length / 1000).toFixed(2),
    verdict: verdict,
    steps: steps,
    chips: chips,
    completedCount: completedCount,
    phaseGapCount: phaseGapCount,
    gaps: gaps,
    routeId: routeId,
    frame: waypoints.length >= 2 ? 'WGS84' : '',
    waypoints: waypoints.length >= 2 ? waypoints : [],
    savedNote: saved
  };
}

export function wgsInsightRequest(card: IntakeCard): InsightRequest | null {
  if (card.frame !== 'WGS84' || card.routeId.length === 0 || card.waypoints.length < 2) {
    return null;
  }
  const copied: number[][] = [];
  for (let i = 0; i < card.waypoints.length; i++) {
    copied.push([card.waypoints[i][0], card.waypoints[i][1]]);
  }
  return {
    route_id: card.routeId,
    task_id: null,
    frame: 'WGS84',
    source: 'assistant-intake',
    waypoints: copied,
    intake_id: card.intakeId,
    scheduled_for: null,
    preview_speed_mps: null
  };
}

function hasHan(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code >= 0x4e00 && code <= 0x9fff) {
      return true;
    }
  }
  return false;
}

/** 工具来源只保留给人看的中文。英文内部名改成短中文，或直接不显示。 */
export function audienceSource(source: string): string {
  const text = source.trim();
  if (text.length === 0) {
    return '';
  }
  const lower = text.toLowerCase();
  if (lower.indexOf('open-meteo') >= 0) {
    return '时段天气预报';
  }
  if (lower.indexOf('planner') >= 0 || lower.indexOf('astar') >= 0) {
    return '几何路线计算';
  }
  if (lower.indexOf('px4') >= 0) {
    return '演练遥测';
  }
  if (!hasHan(text)) {
    return '';
  }
  if (text.indexOf('M3') >= 0 || text.indexOf('M4') >= 0 || text.indexOf('WGS84') >= 0 ||
    text.indexOf('ENU') >= 0 || lower.indexOf('unavailable') >= 0 || lower.indexOf('not_implemented') >= 0) {
    return '';
  }
  return text;
}

export function formatLonLat(point: number[]): string {
  if (point.length < 2 || !Number.isFinite(point[0]) || !Number.isFinite(point[1])) {
    return '';
  }
  if (point[0] < -180 || point[0] > 180 || point[1] < -90 || point[1] > 90) {
    return '';
  }
  return '经度 ' + point[0].toFixed(6) + '，纬度 ' + point[1].toFixed(6);
}

/** 把工单经纬度换成地图预览用的局部坐标。画线时会再换回原来的经纬度。 */
export function geographicPreview(card: IntakeCard): PreviewRoute | null {
  if (card.frame !== 'WGS84' || card.waypoints.length < 2) {
    return null;
  }
  const enu: number[][] = [];
  for (let i = 0; i < card.waypoints.length; i++) {
    const point = card.waypoints[i];
    if (point.length < 2 || !Number.isFinite(point[0]) || !Number.isFinite(point[1])) {
      return null;
    }
    enu.push(lngLatToEnu([point[0], point[1]]));
  }
  let lengthM = 0;
  if (card.lengthKm.length > 0) {
    const km = Number(card.lengthKm);
    if (Number.isFinite(km) && km >= 0) {
      lengthM = km * 1000;
    }
  }
  const routeId = card.routeId.length > 0 ? card.routeId : card.intakeId;
  return {
    status: 'geometry_only',
    route_id: routeId,
    draft_digest: card.intakeId,
    waypoints: enu,
    length_m: lengthM,
    waypoint_count: enu.length,
    source: '工单航线',
    assumptions: '几何参考，未下发，不是真实飞行。',
    dispatch_enabled: false,
    geographic: true
  };
}

export function riskLabel(status: string): string {
  if (status === 'no_change_data') {
    return '还没有地形变化数据';
  }
  if (status === 'review_required') {
    return '需要复核';
  }
  if (status === 'past_segments_only') {
    return '只影响已经经过的航段';
  }
  if (status === 'outside_footprint') {
    return '变化在当前范围外';
  }
  return '需要查看说明';
}
