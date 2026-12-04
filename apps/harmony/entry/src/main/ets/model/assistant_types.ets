import type { JsonObject } from './json_types';

export interface AssistantDraft {
  name: string;
  origin: string | null;
  destination: string | null;
  payload_kg: number | null;
  priority: string;
}

export interface Telemetry {
  battery: number;
  voltage: number;
  current: number;
  energyWh: number | null;
  altitude: number;
  speed: number;
  climb: number;
  heading: number;
  pitch: number;
  roll: number;
  rssi: number;
  satellites: number;
  hdop: number;
  rtt: number;
  rotors: number[];
  motorTemp: number;
  coverage: number;
  scanned: number;
  totalCells: number;
  distanceToTarget: number;
  obstacleDistance: number;
}

export interface EventItem {
  id: string;
  time: string;
  type: string;
  title: string;
  detail: string;
}

export interface TerrainBounds {
  minX: number;
  minY: number;
  maxX: number;
  maxY: number;
}

export interface TerrainChange {
  revision: number;
  count: number;
  maxDelta: number;
  source: string;
  capturedAt: string;
  bounds: TerrainBounds | null;
}

export interface AssistantContext {
  is_simulated: boolean;
  sampled_at: string;
  task_id: string;
  selected_task_id: string | null;
  route_id: string;
  progress: number;
  telemetry_mode: string;
  telemetry: Telemetry | null;
  live_telemetry: JsonObject | null;
  terrain: TerrainChange | null;
  events: EventItem[];
}

export interface ToolTrace {
  id: string;
  name: string;
  status: string;
  elapsed_ms: number;
  source: string;
  arguments: JsonObject;
  result: JsonObject;
}

export interface DocumentExcerpt {
  path: string;
  heading: string;
  start_line: number;
  end_line: number;
  revision: string;
  text: string;
}

export interface PreviewRoute {
  status: string;
  route_id: string;
  draft_digest: string;
  waypoints: number[][];
  length_m: number;
  waypoint_count: number;
  source: string;
  assumptions: string;
  dispatch_enabled: boolean;
}

export interface RiskResult {
  status: string;
  focus_point: number[] | null;
  remaining_segment_count: number | null;
  terrain_revision: number | null;
  limitation: string;
  source: string;
  stale: boolean;
}

export interface ChoiceOption {
  label: string;
  value: string;
}

export interface ClarificationQuestion {
  field: string;
  question: string;
  current: string | null;
  options: ChoiceOption[];
}

export interface AssistantMapPin {
  field: string;
  name: string;
  point: number[] | null;
  crs: string;
  source: string;
  address: string;
  confirmed: boolean;
  note: string;
}

export interface Clarification {
  status: string;
  source: string;
  questions: ClarificationQuestion[];
  map_pins: AssistantMapPin[];
  scheduled_for: string | null;
  payload_kg: number | null;
  priority: string | null;
  weather_note: string;
  summary: string;
  is_simulated: boolean;
  dispatch_enabled: boolean;
}

export interface IntakeConfirmation {
  confirmation_id: string;
  text: string;
  origin: string;
  destination: string;
  origin_point: number[];
  destination_point: number[];
  scheduled_for: string;
  payload_kg: number;
  priority: string;
}

export interface TaskStatus {
  source: string;
  task_id: string;
  scenario_id: string;
  planning_label: string;
  execution_label: string | null;
  ack_accepted: boolean | null;
  plan_version: string | null;
}

export interface MetricItem {
  label: string;
  value: number | null;
  unit: string;
}

export interface ChartDatum {
  label: string;
  value: number;
}

export interface ChartSpec {
  type: string;
  title: string;
  unit: string;
  data: ChartDatum[];
}

export interface TimelineItem {
  time: string;
  title: string;
  detail: string;
  level: string;
}

/** 解析后按 type 使用对应字段；不支持的块不会进入页面。 */
export interface PresentationBlock {
  type: string;
  title: string;
  source: string;
  as_of: string | null;
  note: string;
  metrics: MetricItem[];
  chart: ChartSpec | null;
  columns: string[];
  rows: (string | number | null)[][];
  timeline: TimelineItem[];
  route: PreviewRoute | null;
}

export interface Presentation {
  version: number;
  blocks: PresentationBlock[];
}

export interface AssistantResult {
  turn_id: string;
  provider: string;
  text: string;
  traces: ToolTrace[];
  documents: DocumentExcerpt[];
  draft: AssistantDraft | null;
  draft_digest: string | null;
  route: PreviewRoute | null;
  risk: RiskResult | null;
  task_status: TaskStatus | null;
  dispatch_enabled: boolean;
  is_simulated: boolean;
  created_at: string;
  clarification: Clarification | null;
  presentation: Presentation | null;
}

export interface Capabilities {
  available: string[];
  pending: string[];
  dispatch_enabled: boolean;
  is_simulated: boolean;
}

export interface AssistantHealth {
  provider: string;
  status: string;
  model_configured: boolean;
  dispatch_enabled: boolean;
  protocol: string;
}

export interface AssistantPacket {
  type: string;
  provider: string;
  id: string;
  name: string;
  trace: ToolTrace | null;
  result: AssistantResult | null;
  message: string;
}

export interface HistoryItem {
  role: string;
  content: string;
}

export interface TurnRequest {
  request_id: string;
  text: string;
  history: HistoryItem[];
  draft: AssistantDraft | null;
  context: AssistantContext;
  web_search: boolean;
  confirmation: IntakeConfirmation | null;
}

export function toolLabel(name: string): string {
  const labels: Record<string, string> = {
    search_project_docs: '检索项目文档',
    get_flight_status: '读取遥测快照',
    get_task_status: '查询当前联调任务',
    list_events: '查询页面事件',
    list_places: '查询登记地点',
    update_task_draft: '整理任务参数',
    plan_task_preview: '计算几何路线',
    inspect_terrain_risk: '检查变化影响',
    get_capabilities: '检查接入能力',
    resolve_real_place: '解析地点坐标',
    get_weather_forecast: '读取时段天气预报',
    get_airspace_zones: '列出草稿限制区',
    create_task_intake: '确认/生成任务工单',
    get_intake_overview: '汇总工单图表数据'
  };
  const value = labels[name];
  return value === undefined ? '工具调用' : value;
}


export interface GeoPlace {
  name: string;
  address: string;
  point: number[];
  source: string;
  capturedAt: string;
}

export interface PlaceSearchResult {
  places: GeoPlace[];
  source: string;
  crs: string;
  unavailable: boolean;
  note: string;
}
