import { router } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AlertStore } from '../client/AlertStore';
import { AppHost } from '../client/AppHost';
import { AssistantClient } from '../client/AssistantClient';
import { DrillSession } from '../client/DrillSession';
import { MapBridge } from '../client/MapBridge';
import { SettingsStore } from '../client/SettingsStore';
import {
  audienceSource,
  formatLonLat,
  geographicPreview,
  intakeIdFromTraces,
  parseIntakeCard,
  riskLabel,
  toolStateLabel,
  toolSummary,
  wgsInsightRequest
} from '../model/assistant_activity';
import type { GapItem, IntakeCard, PhaseChip, PlanningStepView } from '../model/assistant_activity';
import { createDemoContext, DemoTerrainModel } from '../model/assistant_context';
import { parseAssistantDraft } from '../model/assistant_parse';
import type { JsonObject, JsonValue } from '../model/json_types';
import type {
  AssistantDraft,
  AssistantHealth,
  AssistantMapPin,
  AssistantPacket,
  AssistantResult,
  Capabilities,
  ChoiceOption,
  Clarification,
  ClarificationQuestion,
  DocumentExcerpt,
  GeoPlace,
  HistoryItem,
  IntakeConfirmation,
  PresentationBlock,
  PreviewRoute,
  RoutePointFocus,
  TerrainChange,
  ToolTrace,
  TurnRequest
} from '../model/assistant_types';
import { toolLabel } from '../model/assistant_types';
import { previewInsightRequest } from '../model/drill_preview';
import { showNumber, showText } from '../model/show';
import { AssistantBlockView } from '../view/AssistantBlocks';
import { PageBackdrop } from '../view/PageBackdrop';
import { TopBar } from '../view/TopBar';

interface ChatMessage {
  id: string;
  role: string;
  text: string;
  state: string;
  traces: ToolTrace[];
  result: AssistantResult | null;
  confirmation: IntakeConfirmation | null;
  requestId: string;
}

interface PlaceFocus {
  name: string;
  point: number[];
}

function enuPoint(value: JsonValue): number[] | null {
  if (!Array.isArray(value) || value.length !== 2) {
    return null;
  }
  const point = value as JsonValue[];
  if (typeof point[0] !== 'number' || typeof point[1] !== 'number' ||
    !Number.isFinite(point[0]) || !Number.isFinite(point[1]) ||
    point[0] < 0 || point[0] > 3000 || point[1] < 0 || point[1] > 3000) {
    return null;
  }
  return [point[0], point[1]];
}

function flightPoint(message: ChatMessage): number[] | null {
  if (message.result === null) {
    return null;
  }
  for (let i = 0; i < message.result.traces.length; i++) {
    const trace = message.result.traces[i];
    if (trace.name === 'get_flight_status') {
      return enuPoint(trace.result['point']);
    }
  }
  return null;
}

function placePoints(message: ChatMessage): PlaceFocus[] {
  const found: PlaceFocus[] = [];
  if (message.result === null) {
    return found;
  }
  for (let i = 0; i < message.result.traces.length; i++) {
    const trace = message.result.traces[i];
    if (trace.name !== 'list_places' || !Array.isArray(trace.result['places'])) {
      continue;
    }
    const rows = trace.result['places'] as JsonValue[];
    for (let j = 0; j < rows.length; j++) {
      if (rows[j] === null || typeof rows[j] !== 'object' || Array.isArray(rows[j])) {
        continue;
      }
      const place = rows[j] as JsonObject;
      const point = enuPoint(place['point']);
      if (typeof place['name'] === 'string' && point !== null) {
        found.push({ name: place['name'], point: point });
      }
    }
  }
  return found;
}

@Entry
@Component
struct AgentPage {
  @State messages: ChatMessage[] = [];
  @State input: string = '';
  @State draft: AssistantDraft | null = null;
  @State health: AssistantHealth | null = null;
  @State capabilities: Capabilities | null = null;
  @State connection: string = 'checking';
  @State busy: boolean = false;
  @State webSearch: boolean = false;
  @State errorText: string = '';
  @State savedSignature: string = '';
  @State preview: PreviewRoute | null = null;
  @State confirmWhen: string = '';
  @State confirmPayload: string = '';
  @State confirmPriority: string = 'P2';
  @State originOverride: GeoPlace | null = null;
  @State destinationOverride: GeoPlace | null = null;
  @State candidateField: string = '';
  @State placeQuery: string = '';
  @State placeCandidates: GeoPlace[] = [];
  @State searchingPlace: boolean = false;
  @State clearArmed: boolean = false;
  @State terrain: TerrainChange | null = null;
  @State intakeCard: IntakeCard | null = null;
  @State intakeNote: string = '';
  @State intakeTiming: string = '';
  @State intakeTurns: string = '';
  @State intakeBasis: string = '';
  @State previewTiming: string = '';
  @State previewTurns: string = '';
  @State previewBasis: string = '';
  private client: AssistantClient | null = null;
  private intakeTimer: number = -1;
  private intakeStarted: number = 0;
  private intakeToken: number = 0;
  private watchedIntakeId: string = '';
  private intakeInsightRoute: string = '';
  private previewToken: number = 0;
  private terrainModel: DemoTerrainModel = new DemoTerrainModel();
  private scroller: Scroller = new Scroller();
  private confirmationSignature: string = '';
  private confirmationId: string = '';

  aboutToAppear(): void {
    try {
      this.client = new AssistantClient(SettingsStore.load().assistantBase);
      const saved = SettingsStore.readAssistantDraft();
      if (saved.length > 0) {
        this.draft = parseAssistantDraft(JSON.parse(saved));
        this.savedSignature = this.draft === null ? '' : JSON.stringify(this.draft);
      }
      this.refresh();
    } catch (err) {
      this.connection = 'offline';
      this.errorText = AlertStore.recordFromError('调度助手', err as Object);
    }
  }

  aboutToDisappear(): void {
    this.stopIntakeWatch();
    if (this.client !== null) {
      this.client.cancel();
    }
  }

  private onlineLabel(): string {
    if (this.health !== null && this.health.model_configured) {
      return '助手已连接 · 模型';
    }
    if (this.capabilities === null) {
      return '助手已连接 · 本地';
    }
    return '助手已连接 · 本地';
  }

  private refresh(): void {
    if (this.client === null) {
      return;
    }
    this.connection = 'checking';
    this.client.health().then((health: AssistantHealth) => {
      this.health = health;
      this.connection = 'online';
    }).catch((_err: Object) => {
      this.connection = 'offline';
    });
    this.client.capabilities().then((value: Capabilities) => {
      this.capabilities = value;
    }).catch((_err: Object) => {
      this.capabilities = null;
    });
  }

  private updateMessage(id: string, text: string, state: string, traces: ToolTrace[], result: AssistantResult | null): void {
    const next: ChatMessage[] = [];
    for (let i = 0; i < this.messages.length; i++) {
      const old = this.messages[i];
      if (old.id === id) {
        next.push({
          id: old.id,
          role: old.role,
          text: text,
          state: state,
          traces: traces,
          result: result,
          confirmation: old.confirmation,
          requestId: old.requestId
        });
      } else {
        next.push(old);
      }
    }
    this.messages = next;
  }

  private currentMessage(id: string): ChatMessage | null {
    for (let i = 0; i < this.messages.length; i++) {
      if (this.messages[i].id === id) {
        return this.messages[i];
      }
    }
    return null;
  }

  private send(value: string, confirmation: IntakeConfirmation | null = null, requestId: string = ''): void {
    const question = value.trim();
    if (this.client === null || this.busy || this.connection !== 'online' || question.length === 0 ||
      question.length > 3000) {
      return;
    }
    const actualRequestId = requestId.length === 0 ? newUuid() : requestId;
    const assistantId = newUuid();
    const history: HistoryItem[] = [];
    const done = this.messages.filter((item: ChatMessage) => item.state === 'done' && item.text.length > 0).slice(-14);
    for (let i = 0; i < done.length; i++) {
      history.push({ role: done[i].role, content: done[i].text.slice(0, 6000) });
    }
    const user: ChatMessage = {
      id: newUuid(),
      role: 'user',
      text: question,
      state: 'done',
      traces: [],
      result: null,
      confirmation: confirmation,
      requestId: actualRequestId
    };
    const pending: ChatMessage = {
      id: assistantId,
      role: 'assistant',
      text: '',
      state: 'pending',
      traces: [],
      result: null,
      confirmation: null,
      requestId: actualRequestId
    };
    this.messages = [...this.messages, user, pending].slice(-60);
    this.input = '';
    this.busy = true;
    this.errorText = '';
    this.clearArmed = false;
    const request: TurnRequest = {
      request_id: actualRequestId,
      text: question,
      history: history,
      draft: this.draft,
      context: createDemoContext(AlertStore.list(), this.terrain),
      web_search: this.webSearch,
      confirmation: confirmation
    };
    this.client.turn(request, (packet: AssistantPacket) => {
      const message = this.currentMessage(assistantId);
      if (message === null) {
        return;
      }
      const traces = [...message.traces];
      if (packet.type === 'tool_start') {
        traces.push({
          id: packet.id,
          name: packet.name,
          status: 'running',
          elapsed_ms: 0,
          source: '',
          arguments: {},
          result: {}
        });
      } else if (packet.type === 'tool_result' && packet.trace !== null) {
        for (let i = 0; i < traces.length; i++) {
          if (traces[i].id === packet.trace.id) {
            traces[i] = packet.trace;
          }
        }
      }
      this.updateMessage(assistantId, message.text, message.state, traces, message.result);
      this.scroller.scrollEdge(Edge.Bottom);
    }).then((result: AssistantResult) => {
      const message = this.currentMessage(assistantId);
      this.updateMessage(assistantId, result.text, 'done', result.traces, result);
      this.busy = false;
      this.connection = 'online';
      this.health = {
        provider: result.provider,
        status: 'ok',
        model_configured: result.provider === 'maas',
        dispatch_enabled: false,
        protocol: 'aeris-assistant-1'
      };
      if (result.draft !== null && JSON.stringify(result.draft) !== JSON.stringify(this.draft)) {
        this.clearPreview();
      }
      this.draft = result.draft;
      if (result.route !== null) {
        this.preview = result.route;
        this.loadPreviewTiming(result.route);
      }
      this.watchIntake(intakeIdFromTraces(result.traces));
      if (result.clarification !== null) {
        this.prepareConfirmation(result.clarification);
      }
      if (message !== null) {
        this.scroller.scrollEdge(Edge.Bottom);
      }
    }).catch((err: Object) => {
      const message = this.currentMessage(assistantId);
      const traces = message === null ? [] : message.traces.map((trace: ToolTrace) => {
        if (trace.status === 'running') {
          return {
            id: trace.id,
            name: trace.name,
            status: 'error',
            elapsed_ms: trace.elapsed_ms,
            source: trace.source,
            arguments: trace.arguments,
            result: trace.result
          } as ToolTrace;
        }
        return trace;
      });
      const reason = err instanceof Error ? err.message : '助手请求失败';
      this.updateMessage(assistantId, reason, 'error', traces, null);
      this.busy = false;
    });
  }

  private stop(): void {
    if (this.client !== null) {
      this.client.cancel();
    }
    this.busy = false;
    const next: ChatMessage[] = [];
    for (let i = 0; i < this.messages.length; i++) {
      const old = this.messages[i];
      if (old.state === 'pending') {
        next.push({
          id: old.id,
          role: old.role,
          text: '已停止本轮请求。若工单已经保存，可使用相同请求标识重试获取原结果。',
          state: 'error',
          traces: old.traces,
          result: old.result,
          confirmation: old.confirmation,
          requestId: old.requestId
        });
      } else {
        next.push(old);
      }
    }
    this.messages = next;
  }

  private retry(message: ChatMessage): void {
    const index = this.messages.indexOf(message);
    if (index > 0) {
      const previous = this.messages[index - 1];
      if (previous.role === 'user') {
        this.send(previous.text, previous.confirmation, previous.requestId);
      }
    }
  }

  private prepareConfirmation(data: Clarification): void {
    this.originOverride = null;
    this.destinationOverride = null;
    this.placeCandidates = [];
    this.candidateField = '';
    this.confirmWhen = data.scheduled_for === null ? '' : toUtc8Input(data.scheduled_for);
    const scheduledQuestion = data.questions.find((item) => item.field === 'scheduled_for');
    if (this.confirmWhen.length === 0 && scheduledQuestion !== undefined && scheduledQuestion.current !== null) {
      this.confirmWhen = toUtc8Input(scheduledQuestion.current);
    }
    this.confirmPayload = data.payload_kg === null ? '' : String(data.payload_kg);
    this.confirmPriority = data.priority === 'P1' ? 'P1' : 'P2';
  }

  private effectivePin(pin: AssistantMapPin): GeoPlace | null {
    const override = pin.field === 'origin' ? this.originOverride : this.destinationOverride;
    if (override !== null) {
      return override;
    }
    if (pin.point !== null && pin.crs === 'EPSG:4326') {
      return {
        name: pin.name,
        address: pin.address,
        point: pin.point,
        source: pin.source,
        capturedAt: ''
      };
    }
    return null;
  }

  private searchPlace(field: string, pin: AssistantMapPin): void {
    this.candidateField = field;
    this.placeQuery = pin.name;
    this.placeCandidates = [];
    this.runPlaceSearch();
  }

  private runPlaceSearch(): void {
    if (this.client === null || this.placeQuery.trim().length < 2 || this.searchingPlace) {
      return;
    }
    this.searchingPlace = true;
    this.errorText = '';
    this.client.searchPlaces(this.placeQuery).then((result) => {
      this.placeCandidates = result.places;
      this.searchingPlace = false;
      if (result.places.length === 0) {
        this.errorText = result.note.length > 0 ? result.note : '没有找到匹配地点，请改用更完整的名称。';
      }
    }).catch((err: Object) => {
      this.searchingPlace = false;
      this.errorText = AlertStore.recordFromError('地点搜索', err);
    });
  }

  private choosePlace(place: GeoPlace): void {
    if (this.candidateField === 'origin') {
      this.originOverride = place;
    } else {
      this.destinationOverride = place;
    }
    this.placeCandidates = [];
    this.candidateField = '';
  }

  private submitConfirmation(data: Clarification): void {
    let origin: GeoPlace | null = null;
    let destination: GeoPlace | null = null;
    for (let i = 0; i < data.map_pins.length; i++) {
      const pin = data.map_pins[i];
      if (pin.field === 'origin') {
        origin = this.effectivePin(pin);
      } else if (pin.field === 'destination') {
        destination = this.effectivePin(pin);
      }
    }
    const payload = Number(this.confirmPayload);
    if (origin === null || destination === null || !validLocalSchedule(this.confirmWhen) ||
      !Number.isFinite(payload) || payload < 0 || payload > 100) {
      this.errorText = '确认前需要填写起飞时间、起点和终点，以及 0 到 100 公斤载荷。缺了不会替你猜。';
      return;
    }
    const scheduled = this.confirmWhen + ':00+08:00';
    const text = '确认创建任务工单：' + origin.name + ' → ' + destination.name + '，' +
      this.confirmWhen.replace('T', ' ') + ' 北京时间，载荷 ' + String(payload) + ' 公斤，优先级 ' + this.confirmPriority + '。';
    const signature = JSON.stringify([origin.name, origin.point, destination.name, destination.point, scheduled, payload,
      this.confirmPriority]);
    if (signature !== this.confirmationSignature) {
      this.confirmationSignature = signature;
      this.confirmationId = newUuid();
    }
    const confirmation: IntakeConfirmation = {
      confirmation_id: this.confirmationId,
      text: text,
      origin: origin.name,
      destination: destination.name,
      origin_point: origin.point,
      destination_point: destination.point,
      scheduled_for: scheduled,
      payload_kg: payload,
      priority: this.confirmPriority
    };
    this.send(text, confirmation);
  }

  private updateDraft(field: string, value: string): void {
    if (this.draft === null) {
      return;
    }
    const next: AssistantDraft = {
      name: this.draft.name,
      origin: this.draft.origin,
      destination: this.draft.destination,
      payload_kg: this.draft.payload_kg,
      priority: this.draft.priority
    };
    if (field === 'name') {
      next.name = value;
    } else if (field === 'origin') {
      next.origin = value.length === 0 ? null : value;
    } else if (field === 'destination') {
      next.destination = value.length === 0 ? null : value;
    } else if (field === 'payload') {
      const parsed = Number(value);
      next.payload_kg = value.length > 0 && Number.isFinite(parsed) && parsed >= 0 && parsed <= 100 ? parsed : null;
    } else {
      next.priority = value === 'P1' ? 'P1' : 'P2';
    }
    this.draft = next;
    this.clearPreview();
  }

  private draftComplete(): boolean {
    return this.draft !== null && this.draft.name.trim().length > 0 && this.draft.origin !== null &&
      this.draft.origin.trim().length > 0 && this.draft.destination !== null && this.draft.destination.trim().length > 0 &&
      this.draft.payload_kg !== null;
  }

  private saveDraft(): void {
    if (this.draft === null || !this.draftComplete()) {
      return;
    }
    SettingsStore.writeAssistantDraft(JSON.stringify(this.draft));
    this.savedSignature = JSON.stringify(this.draft);
    this.errorText = '任务草稿已保存在本机。它还不是正式任务，也没有派出飞机。';
  }

  private showIntakeRoute(): void {
    const card = this.intakeCard;
    if (card === null) {
      return;
    }
    const route = geographicPreview(card);
    if (route === null) {
      return;
    }
    MapBridge.setPreview(route);
    MapBridge.setFocus(route.waypoints[0], '工单航线起点');
    router.pushUrl({ url: 'pages/MapPage' });
  }

  private showPreview(route: PreviewRoute): void {
    this.preview = route;
    MapBridge.setPreview(route);
    router.pushUrl({ url: 'pages/MapPage' });
  }

  private showFocus(point: number[], label: string): void {
    MapBridge.setFocus(point, label);
    router.pushUrl({ url: 'pages/MapPage' });
  }

  private locateRoutePoint(target: RoutePointFocus): void {
    if (!DrillSession.focusWaypoint(target)) {
      this.errorText = DrillSession.consumeNotice();
      return;
    }
    const evidence = DrillSession.getEvidence();
    if (evidence !== null && evidence.drawOnEnu) {
      MapBridge.setFocus(evidence.point, '航点 ' + String(evidence.waypoint) + ' · 规划演练');
    }
    router.pushUrl({
      url: 'pages/MapPage',
      params: { taskId: DrillSession.getTaskId(), routeId: target.route_id }
    });
  }

  private injectDemoTerrain(): void {
    this.terrain = this.terrainModel.inject();
    AlertStore.add('demo_terrain', '已放入一次演示地形变化',
      String(this.terrain.count) + ' 个网格，最大高差 ' + String(this.terrain.maxDelta) + ' 米。不是实测。', '调度助手');
    this.errorText = '演示地形已准备好，可以让助手分析对航线的影响。';
  }

  private clearPreview(): void {
    this.preview = null;
    this.previewTiming = '';
    this.previewTurns = '';
    this.previewBasis = '';
    this.previewToken += 1;
    MapBridge.setPreview(null);
  }

  private pinCaption(pin: AssistantMapPin): string {
    const chosen = this.effectivePin(pin);
    if (chosen === null) {
      return '还没有坐标，请搜索后再选择。';
    }
    const line = formatLonLat(chosen.point);
    const source = audienceSource(chosen.source);
    if (line.length === 0) {
      return source.length > 0 ? source : '已选择这个地点。';
    }
    return source.length > 0 ? line + ' · ' + source : line;
  }

  private placeCaption(place: GeoPlace): string {
    const line = formatLonLat(place.point);
    const head = place.address.length > 0 ? place.name + '\n' + place.address : place.name;
    return line.length > 0 ? head + '\n' + line : head;
  }

  private stopIntakeWatch(): void {
    if (this.intakeTimer >= 0) {
      clearTimeout(this.intakeTimer);
      this.intakeTimer = -1;
    }
  }

  private loadPreviewTiming(route: PreviewRoute): void {
    if (this.client === null || route.geographic) {
      return;
    }
    const request = previewInsightRequest(route, null);
    if (request === null) {
      return;
    }
    const token = this.previewToken + 1;
    this.previewToken = token;
    this.previewTiming = '';
    this.previewTurns = '';
    this.previewBasis = '';
    this.client.navigationInsight(request).then((read) => {
      if (token !== this.previewToken || read.profile === null || !read.playable) {
        if (token === this.previewToken) {
          this.previewBasis = '耗时与转向没有读到，没有借用其他航线的数字。';
        }
        return;
      }
      this.previewTiming = (read.profile.duration_s / 60).toFixed(1);
      this.previewTurns = String(read.profile.turn_count);
      this.previewBasis = read.profile.timing_source;
    }).catch(() => {
      if (token === this.previewToken) {
        this.previewBasis = '耗时与转向没有读到，没有借用其他航线的数字。';
      }
    });
  }

  private loadIntakeTiming(card: IntakeCard): void {
    if (this.client === null) {
      return;
    }
    const request = wgsInsightRequest(card);
    if (request === null || request.route_id === this.intakeInsightRoute) {
      return;
    }
    this.intakeInsightRoute = request.route_id;
    this.intakeTiming = '';
    this.intakeTurns = '';
    this.intakeBasis = '';
    this.client.navigationInsight(request).then((read) => {
      if (this.intakeInsightRoute !== request.route_id || read.profile === null || !read.playable) {
        if (this.intakeInsightRoute === request.route_id) {
          this.intakeBasis = '耗时与转向没有读到，没有借用其他航线的数字。';
        }
        return;
      }
      this.intakeTiming = (read.profile.duration_s / 60).toFixed(1);
      this.intakeTurns = String(read.profile.turn_count);
      this.intakeBasis = read.profile.timing_source;
    }).catch(() => {
      if (this.intakeInsightRoute === request.route_id) {
        this.intakeBasis = '耗时与转向没有读到，没有借用其他航线的数字。';
      }
    });
  }

  private watchIntake(id: string): void {
    if (id.length === 0 || this.client === null) {
      return;
    }
    if (this.watchedIntakeId !== id) {
      this.watchedIntakeId = id;
      this.intakeStarted = Date.now();
      this.intakeTiming = '';
      this.intakeTurns = '';
      this.intakeBasis = '';
      this.intakeInsightRoute = '';
      this.intakeCard = null;
    }
    this.stopIntakeWatch();
    const token = this.intakeToken + 1;
    this.intakeToken = token;
    this.client.getIntake(id).then((raw) => {
      if (token !== this.intakeToken) {
        return;
      }
      const card = parseIntakeCard(raw);
      if (card === null) {
        this.intakeNote = '工单记录读到了，但没有可展示的路线字段。';
        return;
      }
      this.intakeCard = card;
      this.intakeNote = '';
      this.loadIntakeTiming(card);
      if (card.pending && Date.now() - this.intakeStarted < 180000) {
        this.intakeTimer = setTimeout(() => {
          this.watchIntake(id);
        }, 1500);
      } else if (card.pending) {
        this.intakeNote = '已停止自动刷新。后台结果还没有确认，可以稍后再问一次工单。';
      }
    }).catch(() => {
      if (token !== this.intakeToken) {
        return;
      }
      this.intakeNote = '工单状态没有读到。没有把断线写成已完成。';
    });
  }

  private clear(): void {
    if (!this.clearArmed) {
      this.clearArmed = true;
      return;
    }
    this.messages = [];
    this.draft = null;
    this.savedSignature = '';
    this.clearPreview();
    this.stopIntakeWatch();
    this.intakeToken += 1;
    this.watchedIntakeId = '';
    this.intakeCard = null;
    this.intakeNote = '';
    this.intakeTiming = '';
    this.intakeTurns = '';
    this.intakeBasis = '';
    SettingsStore.writeAssistantDraft('');
    this.clearArmed = false;
  }

  private exportConversation(): void {
    try {
      const body = JSON.stringify({
        schema: 'aeris-assistant-1',
        is_simulated: true,
        exported_at: new Date().toISOString(),
        provider: this.health === null ? 'unconnected' : this.health.provider,
        messages: this.messages,
        draft: this.draft,
        dispatch_enabled: false
      }, null, 2);
      const path = AppHost.requireContext().filesDir + '/aeris-assistant-DEMO-' + String(Date.now()) + '.json';
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, body);
      fs.closeSync(file);
      this.errorText = '对话与工具记录已导出到应用文件目录：' + path;
    } catch (err) {
      this.errorText = AlertStore.recordFromError('导出助手记录', err as Object);
    }
  }

  @Builder
  traceView(trace: ToolTrace) {
    Column() {
      Row() {
        Text(toolLabel(trace.name))
          .layoutWeight(1)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
          .maxLines(2)
        Text(toolStateLabel(trace) + (trace.status === 'running' || !Number.isFinite(trace.elapsed_ms) ? '' :
          ' · ' + String(Math.round(trace.elapsed_ms)) + ' ms'))
          .fontSize(12)
          .fontColor('#5B6573')
          .margin({ left: 8 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      Text(toolSummary(trace))
        .width('100%')
        .fontSize(13)
        .lineHeight(20)
        .fontColor('#5B6573')
        .margin({ top: 6 })
      if (audienceSource(trace.source).length > 0) {
        Text('来源：' + audienceSource(trace.source))
          .width('100%')
          .fontSize(12)
          .fontColor('#5B6573')
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding(12)
    .margin({ top: 8 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  documentView(doc: DocumentExcerpt) {
    Column() {
      Text(doc.heading)
        .width('100%')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
      Text('第 ' + String(doc.start_line) + '–' + String(doc.end_line) + ' 行')
        .width('100%')
        .fontSize(12)
        .fontColor('#5B6573')
        .margin({ top: 3 })
      Text(doc.text)
        .width('100%')
        .fontSize(11)
        .lineHeight(17)
        .fontColor('#5B6573')
        .margin({ top: 5 })
    }
    .width('100%')
    .padding(10)
    .margin({ top: 6 })
    .backgroundColor('#F3F6FA')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  clarificationView(data: Clarification) {
    Column() {
      Text('待确认 · AI 任务工单')
        .width('100%')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
      Text(data.summary)
        .width('100%')
        .fontSize(12)
        .lineHeight(18)
        .margin({ top: 6 })
      ForEach(data.questions, (question: ClarificationQuestion, index: number) => {
        Column() {
          Text(String(index + 1) + '. ' + question.question)
            .width('100%')
            .fontSize(12)
            .margin({ top: 5 })
          ForEach(question.options, (option: ChoiceOption) => {
            Button(option.label)
              .height(36)
              .margin({ top: 5 })
              .fontColor('#0B0F14')
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .enabled(!this.busy)
              .onClick(() => {
                this.send(option.value);
              })
          }, (option: ChoiceOption) => option.label)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (question: ClarificationQuestion, index: number) => question.field + String(index))
      ForEach(data.map_pins, (pin: AssistantMapPin) => {
        Column() {
          Text((pin.field === 'origin' ? '起点' : '终点') + ' · ' + pin.name)
            .width('100%')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
          Text(this.pinCaption(pin))
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 3 })
          Button('搜索真实地点坐标')
            .width('100%')
            .height(40)
            .margin({ top: 8 })
            .fontColor('#0B0F14')
            .backgroundColor('#E6FF3B')
            .onClick(() => {
              this.searchPlace(pin.field, pin);
            })
        }
        .width('100%')
        .padding(8)
        .margin({ top: 6 })
        .backgroundColor('#F3F6FA')
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)
      }, (pin: AssistantMapPin) => pin.field)
      if (this.candidateField.length > 0) {
        TextInput({ text: this.placeQuery, placeholder: '输入城市与地点，显式发起搜索' })
          .height(40)
          .margin({ top: 8 })
          .onChange((value: string) => {
            this.placeQuery = value;
          })
        Button(this.searchingPlace ? '搜索中…' : '搜索')
          .width('100%')
          .height(40)
          .margin({ top: 8 })
          .fontColor('#0B0F14')
          .backgroundColor('#E6FF3B')
          .enabled(!this.searchingPlace)
          .onClick(() => {
            this.runPlaceSearch();
          })
        ForEach(this.placeCandidates, (place: GeoPlace, index: number) => {
          Button(this.placeCaption(place))
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .fontSize(13)
            .fontColor('#0B0F14')
            .margin({ top: 8 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .onClick(() => {
              this.choosePlace(place);
            })
        }, (place: GeoPlace, index: number) => String(index) + place.name)
      }
      if (data.weather_note.length > 0) {
        Text(data.weather_note)
          .width('100%')
          .fontSize(11)
          .fontColor('#5B6573')
          .margin({ top: 6 })
      }
      TextInput({ text: this.confirmWhen, placeholder: '起飞时间：YYYY-MM-DDTHH:mm（UTC+8）' })
        .height(40)
        .margin({ top: 8 })
        .onChange((value: string) => {
          this.confirmWhen = value;
        })
      TextInput({ text: this.confirmPayload, placeholder: '载荷 kg（0–100）' })
        .height(40)
        .margin({ top: 6 })
        .onChange((value: string) => {
          this.confirmPayload = value;
        })
      Row({ space: 8 }) {
        Button('P2 常规')
          .layoutWeight(1)
          .fontColor('#0B0F14')
          .backgroundColor(this.confirmPriority === 'P2' ? '#E6FF3B' : '#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .onClick(() => {
            this.confirmPriority = 'P2';
          })
        Button('P1 应急')
          .layoutWeight(1)
          .fontColor('#0B0F14')
          .backgroundColor(this.confirmPriority === 'P1' ? '#E6FF3B' : '#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .onClick(() => {
            this.confirmPriority = 'P1';
          })
      }
      .width('100%')
      .margin({ top: 6 })
      Button('确认并创建任务工单')
        .width('100%')
        .height(44)
        .margin({ top: 8 })
        .fontColor('#0B0F14')
        .backgroundColor('#E6FF3B')
        .enabled(!this.busy)
        .onClick(() => {
          this.submitConfirmation(data);
        })
      Text('工单只做记录，不会派出飞机。地点搜索由你发起，结果仍需自己选择。')
        .width('100%')
        .fontSize(13)
        .fontColor('#5B6573')
        .margin({ top: 6 })
    }
    .width('100%')
    .padding(16)
    .margin({ top: 8 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  messageView(message: ChatMessage) {
    Column() {
      Text(message.role === 'assistant' ? '调度助手' : '你')
        .width('100%')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#5B6573')
      if (message.traces.length > 0) {
        Text('工具执行记录')
          .width('100%')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
          .margin({ top: 8 })
        Text(message.state === 'pending' ? '处理中' : '已结束')
          .width('100%')
          .fontSize(12)
          .fontColor('#5B6573')
          .margin({ top: 2 })
      }
      ForEach(message.traces, (trace: ToolTrace) => {
        this.traceView(trace)
      }, (trace: ToolTrace) => trace.id)
      if (message.text.length > 0) {
        Text(message.text)
          .width('100%')
          .fontSize(15)
          .lineHeight(22)
          .fontColor('#0B0F14')
          .margin({ top: 8 })
      }
      if (message.state === 'pending') {
        Text('正在根据工具结果处理…')
          .width('100%')
          .fontSize(11)
          .fontColor('#5B6573')
          .margin({ top: 6 })
      }
      if (message.result !== null) {
        if (flightPoint(message) !== null) {
          Button('定位演示轨迹位置')
            .height(36)
            .fontSize(13)
            .fontColor('#0B0F14')
            .margin({ top: 8 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .onClick(() => {
              this.showFocus(flightPoint(message)!, 'AER-01 · 演示轨迹位置');
            })
        }
        ForEach(placePoints(message), (place: PlaceFocus) => {
          Button('定位 · ' + place.name)
            .height(36)
            .fontSize(13)
            .fontColor('#0B0F14')
            .margin({ top: 8 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .onClick(() => {
              this.showFocus(place.point, place.name);
            })
        }, (place: PlaceFocus) => place.name)
        ForEach(message.result.documents, (doc: DocumentExcerpt) => {
          this.documentView(doc)
        }, (doc: DocumentExcerpt) => doc.path + String(doc.start_line))
        if (message.result.presentation !== null) {
          ForEach(message.result.presentation.blocks, (block: PresentationBlock) => {
            AssistantBlockView({
              block: block,
              onRoute: (route: PreviewRoute) => {
                this.showPreview(route);
              },
              canFocus: (target: RoutePointFocus): boolean => DrillSession.canFocus(target),
              onRoutePointFocus: (target: RoutePointFocus): void => {
                this.locateRoutePoint(target);
              }
            })
          }, (block: PresentationBlock, index: number) => String(index) + block.type + block.title)
        }
        if (message.result.task_status !== null) {
          Column() {
            Text(message.result.task_status!.planning_label)
              .width('100%')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
            Text('任务：' + message.result.task_status!.task_id + '\n场景：' + message.result.task_status!.scenario_id +
              '\n版本：' + showText(message.result.task_status!.plan_version) + '\n执行：' +
              showText(message.result.task_status!.execution_label) + '\n回执：' +
              (message.result.task_status!.ack_accepted === null ? '暂无' :
                (message.result.task_status!.ack_accepted ? '已确认' : '未确认')))
              .width('100%')
              .fontSize(11)
              .lineHeight(17)
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(10)
          .margin({ top: 8 })
          .backgroundColor('#F3F6FA')
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
        }
        if (message.result.risk !== null) {
          Column() {
            Text('变化影响核查 · ' + riskLabel(message.result.risk!.status))
              .width('100%')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
            Text('平面交叠航段：' +
              String(message.result.risk!.affected_segments.length) + '\n剩余交叠航段：' +
              showNumber(message.result.risk!.remaining_segment_count) + '\n' + message.result.risk!.limitation +
              (audienceSource(message.result.risk!.source).length > 0 ? '\n来源：' + audienceSource(message.result.risk!.source) : '') +
              (message.result.risk!.stale ? '\n当前地形数据已过期。' : ''))
              .width('100%')
              .fontSize(11)
              .lineHeight(17)
              .margin({ top: 4 })
            if (message.result.risk!.focus_point !== null) {
              Button('定位地形变化区域')
                .height(36)
                .fontSize(13)
                .fontColor('#0B0F14')
                .margin({ top: 8 })
                .backgroundColor('#FFFFFF')
                .border({ width: 1, color: '#E7EBF1' })
                .onClick(() => {
                  this.showFocus(message.result!.risk!.focus_point!, '地形变化区域 · 演示');
                })
            }
          }
          .width('100%')
          .padding(10)
          .margin({ top: 8 })
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
          if (message.result.risk!.status === 'no_change_data') {
            Button('放入一次演示地形变化')
              .height(40)
              .fontSize(13)
              .fontColor('#0B0F14')
              .margin({ top: 8 })
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .enabled(!this.busy)
              .onClick(() => {
                this.injectDemoTerrain();
              })
          }
        }
        if (message.result.clarification !== null) {
          this.clarificationView(message.result.clarification)
        }
      }
      if (message.state === 'error') {
        Button('重试本轮问题')
          .height(40)
          .margin({ top: 8 })
          .fontColor('#0B0F14')
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .enabled(!this.busy)
          .onClick(() => {
            this.retry(message);
          })
      }
    }
    .width('100%')
    .padding(14)
    .margin({ top: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  promptCard(title: string, subtitle: string, prompt: string) {
    Row() {
      Column() {
        Text(title)
          .width('100%')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
          .maxLines(1)
        Text(subtitle)
          .width('100%')
          .fontSize(13)
          .fontColor('#5B6573')
          .maxLines(1)
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text('›')
        .fontSize(18)
        .fontColor('#5B6573')
    }
    .width('100%')
    .padding(14)
    .margin({ top: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.input = prompt;
    })
  }

  @Builder
  intakeCardView() {
    if (this.intakeCard !== null) {
      Column() {
        Text('航线规划过程')
          .width('100%')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
        Text(this.intakeCard!.routeStatusLabel)
          .width('100%')
          .fontSize(13)
          .fontColor('#5B6573')
          .margin({ top: 4 })
        if (this.intakeCard!.origin.length > 0 || this.intakeCard!.destination.length > 0) {
          Text(this.intakeCard!.origin + ' → ' + this.intakeCard!.destination)
            .width('100%')
            .fontSize(14)
            .fontColor('#0B0F14')
            .margin({ top: 8 })
        }
        if (this.intakeCard!.steps.length === 0) {
          Text('这条工单没有保存阶段记录。当前只展示接口返回的路线状态。')
            .width('100%')
            .fontSize(13)
            .lineHeight(20)
            .fontColor('#5B6573')
            .margin({ top: 8 })
        } else {
          Text(String(this.intakeCard!.completedCount) + ' / 6 个阶段已完成 · 缺口 ' +
            String(this.intakeCard!.phaseGapCount))
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 8 })
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            ForEach(this.intakeCard!.chips, (chip: PhaseChip) => {
              Column() {
                Text(chip.shortLabel)
                  .fontSize(12)
                  .fontColor('#0B0F14')
                Text(chip.stateLabel)
                  .fontSize(12)
                  .fontColor('#5B6573')
                  .margin({ top: 2 })
                  .maxLines(1)
              }
              .width('31%')
              .padding(8)
              .margin({ top: 8 })
              .backgroundColor('#F3F6FA')
              .borderRadius(12)
              .alignItems(HorizontalAlign.Start)
            }, (chip: PhaseChip) => chip.key)
          }
          .width('100%')
          ForEach(this.intakeCard!.steps, (step: PlanningStepView) => {
            Column() {
              Text(step.label + ' · ' + step.statusLabel)
                .width('100%')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
              Text(step.detail)
                .width('100%')
                .fontSize(13)
                .lineHeight(20)
                .fontColor('#5B6573')
                .margin({ top: 4 })
            }
            .width('100%')
            .padding(12)
            .margin({ top: 8 })
            .backgroundColor('#F3F6FA')
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)
          }, (step: PlanningStepView) => step.key)
        }
        Text('路线结果')
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
          .margin({ top: 14 })
        Text('未下发')
          .fontSize(12)
          .fontColor('#0B0F14')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .margin({ top: 6 })
          .backgroundColor('#E6FF3B')
          .borderRadius(999)
        Text('航线长度 ' + (this.intakeCard!.lengthKm.length > 0 ? this.intakeCard!.lengthKm + ' km' : '还没有长度'))
          .width('100%')
          .fontSize(14)
          .fontColor('#0B0F14')
          .margin({ top: 8 })
        Text('预计航时 ' + (this.intakeTiming.length > 0 ? this.intakeTiming + ' 分钟' : '还没有时序'))
          .width('100%')
          .fontSize(14)
          .fontColor('#0B0F14')
          .margin({ top: 4 })
        Text('计数转向 ' + (this.intakeTurns.length > 0 ? this.intakeTurns + ' 次' : '还没有时序'))
          .width('100%')
          .fontSize(14)
          .fontColor('#0B0F14')
          .margin({ top: 4 })
        Text(this.intakeBasis.length > 0 ? this.intakeBasis :
          (this.intakeCard!.savedNote.length > 0 ? this.intakeCard!.savedNote : '耗时与转向要等时序接口返回，没有借用其他路线的数字。'))
          .width('100%')
          .fontSize(13)
          .lineHeight(20)
          .fontColor('#5B6573')
          .margin({ top: 6 })
        if (this.intakeCard!.verdict.length > 0) {
          Text(this.intakeCard!.verdict)
            .width('100%')
            .fontSize(13)
            .lineHeight(20)
            .fontColor('#0B0F14')
            .margin({ top: 6 })
        }
        if (this.intakeCard!.waypoints.length >= 2) {
          Button('在地图看这条航线')
            .width('100%')
            .height(44)
            .margin({ top: 10 })
            .fontColor('#0B0F14')
            .backgroundColor('#E6FF3B')
            .onClick(() => {
              this.showIntakeRoute();
            })
          Text('地图会画出这条规划航线。它还没有下发，也不是正在飞行。')
            .width('100%')
            .fontSize(13)
            .lineHeight(20)
            .fontColor('#5B6573')
            .margin({ top: 6 })
        }
        ForEach(this.intakeCard!.gaps, (gap: GapItem) => {
          Column() {
            Text(gap.title)
              .width('100%')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0B0F14')
            Text(gap.impact)
              .width('100%')
              .fontSize(13)
              .lineHeight(20)
              .fontColor('#5B6573')
              .margin({ top: 4 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 8 })
        }, (gap: GapItem) => gap.key)
      }
      .width('100%')
      .padding(16)
      .margin({ top: 12 })
      .backgroundColor('#FFFFFF')
      .border({ width: 1, color: '#E7EBF1' })
      .borderRadius(24)
      .alignItems(HorizontalAlign.Start)
    }
    if (this.intakeNote.length > 0) {
      Text(this.intakeNote)
        .width('100%')
        .fontSize(13)
        .fontColor('#5B6573')
        .margin({ top: 8 })
    }
  }

  @Builder
  draftCard() {
    if (this.draft !== null) {
      Column() {
        Text('任务草稿 · 待确认')
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
        TextInput({ text: this.draft.name, placeholder: '任务名称' })
          .height(40)
          .margin({ top: 7 })
          .onChange((value: string) => {
            this.updateDraft('name', value);
          })
        TextInput({ text: this.draft.origin === null ? '' : this.draft.origin, placeholder: '起点（登记地点）' })
          .height(40)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.updateDraft('origin', value);
          })
        TextInput({ text: this.draft.destination === null ? '' : this.draft.destination, placeholder: '终点（登记地点）' })
          .height(40)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.updateDraft('destination', value);
          })
        TextInput({ text: this.draft.payload_kg === null ? '' : String(this.draft.payload_kg), placeholder: '载荷 kg' })
          .height(40)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.updateDraft('payload', value);
          })
        Row({ space: 8 }) {
          Button('P2 常规')
            .layoutWeight(1)
            .fontColor('#0B0F14')
            .backgroundColor(this.draft.priority === 'P2' ? '#E6FF3B' : '#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .onClick(() => {
              this.updateDraft('priority', 'P2');
            })
          Button('P1 应急')
            .layoutWeight(1)
            .fontColor('#0B0F14')
            .backgroundColor(this.draft.priority === 'P1' ? '#E6FF3B' : '#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .onClick(() => {
              this.updateDraft('priority', 'P1');
            })
        }
        .width('100%')
        .margin({ top: 6 })
        Text('保存草稿还不是正式任务。修改草稿后，之前的路线预览不再沿用。')
          .width('100%')
          .fontSize(13)
          .fontColor('#5B6573')
          .margin({ top: 7 })
        Button('预览几何路线')
          .width('100%')
          .height(44)
          .margin({ top: 8 })
          .fontColor('#0B0F14')
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .enabled(this.draftComplete() && !this.busy)
          .onClick(() => {
            this.send('预览当前任务草稿的几何路线');
          })
        Button(this.savedSignature === JSON.stringify(this.draft) ? '草稿已保存在本机' : '保存本机草稿')
          .width('100%')
          .height(44)
          .margin({ top: 8 })
          .fontColor('#0B0F14')
          .backgroundColor('#E6FF3B')
          .enabled(this.draftComplete() && this.savedSignature !== JSON.stringify(this.draft))
          .onClick(() => {
            this.saveDraft();
          })
      }
      .width('100%')
      .padding(16)
      .margin({ top: 12 })
      .backgroundColor('#FFFFFF')
      .border({ width: 1, color: '#E7EBF1' })
      .borderRadius(24)
      .alignItems(HorizontalAlign.Start)
    }
  }

  build() {
    Stack() {
      PageBackdrop()
      Column() {
        TopBar({ title: '调度助手', showBack: true })
        if (this.connection === 'online') {
          Row() {
            Text(this.onlineLabel())
              .layoutWeight(1)
              .fontSize(13)
              .fontColor('#5B6573')
            Button('刷新')
              .height(32)
              .fontSize(13)
              .fontColor('#0B0F14')
              .backgroundColor('#E6FF3B')
              .onClick(() => {
                this.refresh();
              })
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 4 })
        }
        if (this.errorText.length > 0) {
          Text(this.errorText)
            .width('100%')
            .fontSize(13)
            .fontColor('#0B0F14')
            .backgroundColor('#FFFFFF')
            .padding(12)
        }
        Scroll(this.scroller) {
          Column() {
            if (this.messages.length === 0) {
              Text('任务有方向，决策有依据。')
                .width('100%')
                .fontSize(22)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
                .margin({ top: 8 })
              Text('创建配送任务、检查变化影响，也可以询问当前飞行状态。下面的句子填进输入框，发送后才询问助手。')
                .width('100%')
                .fontSize(14)
                .lineHeight(22)
                .fontColor('#5B6573')
                .margin({ top: 8 })
              this.promptCard('规划配送任务', '输入起终点，建立可追溯工单',
                '从江西农业大学到南昌航空大学，规划配送航线')
              this.promptCard('解读当前航线', '查看拐点、时间轴与规划依据',
                '解释当前航线的拐弯、预计耗时，并给我图表')
              this.promptCard('查询项目能力', '从工具登记与知识库获取依据',
                '调度助手现在有哪些工具调用？')
            }
            ForEach(this.messages, (message: ChatMessage) => {
              this.messageView(message)
            }, (message: ChatMessage) => message.id)
            if (this.terrain !== null) {
              Column() {
                Text('演示地形 · ' + String(this.terrain.count) + ' 个网格 · 最大高差 ' +
                  String(this.terrain.maxDelta) + ' 米')
                  .width('100%')
                  .fontSize(14)
                  .fontColor('#0B0F14')
                Button('分析这次演示变化对航线的影响')
                  .width('100%')
                  .height(44)
                  .margin({ top: 8 })
                  .fontColor('#0B0F14')
                  .backgroundColor('#E6FF3B')
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.send('分析最新地形变化对当前航线的影响');
                  })
                Text('这是演示用的地形变化，不是实测，也不能当作净空结论。')
                  .width('100%')
                  .fontSize(13)
                  .fontColor('#5B6573')
                  .margin({ top: 8 })
              }
              .width('100%')
              .padding(16)
              .margin({ top: 12 })
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .borderRadius(24)
              .alignItems(HorizontalAlign.Start)
            }
            this.draftCard()
            this.intakeCardView()
            if (this.preview !== null) {
              Column() {
                Text('几何路线已生成')
                  .width('100%')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#0B0F14')
                Text('未下发')
                  .fontSize(12)
                  .fontColor('#0B0F14')
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .margin({ top: 6 })
                  .backgroundColor('#E6FF3B')
                  .borderRadius(999)
                Text('航线长度 ' + (this.preview.length_m / 1000).toFixed(2) + ' km · ' +
                  String(this.preview.waypoint_count) + ' 个航点')
                  .width('100%')
                  .fontSize(14)
                  .fontColor('#0B0F14')
                  .margin({ top: 8 })
                Text('预计航时 ' + (this.previewTiming.length > 0 ? this.previewTiming + ' 分钟' : '还没有时序'))
                  .width('100%')
                  .fontSize(14)
                  .fontColor('#0B0F14')
                  .margin({ top: 4 })
                Text('计数转向 ' + (this.previewTurns.length > 0 ? this.previewTurns + ' 次' : '还没有时序'))
                  .width('100%')
                  .fontSize(14)
                  .fontColor('#0B0F14')
                  .margin({ top: 4 })
                Text(this.previewBasis.length > 0 ? this.previewBasis : this.preview.assumptions)
                  .width('100%')
                  .fontSize(13)
                  .lineHeight(20)
                  .fontColor('#5B6573')
                  .margin({ top: 6 })
                Button('在地图查看')
                  .width('100%')
                  .height(44)
                  .margin({ top: 10 })
                  .fontColor('#0B0F14')
                  .backgroundColor('#E6FF3B')
                  .onClick(() => {
                    this.showPreview(this.preview!);
                  })
                Button('清除预览')
                  .width('100%')
                  .height(40)
                  .margin({ top: 8 })
                  .fontColor('#0B0F14')
                  .backgroundColor('#FFFFFF')
                  .border({ width: 1, color: '#E7EBF1' })
                  .onClick(() => {
                    this.clearPreview();
                  })
              }
              .width('100%')
              .padding(16)
              .margin({ top: 12 })
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .borderRadius(24)
              .alignItems(HorizontalAlign.Start)
            }
            if (this.messages.length > 0) {
              Row({ space: 8 }) {
                Button('查询状态')
                  .layoutWeight(1)
                  .fontSize(13)
                  .fontColor('#0B0F14')
                  .backgroundColor('#FFFFFF')
                  .border({ width: 1, color: '#E7EBF1' })
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.send('查询当前飞行状态');
                  })
                Button('地点列表')
                  .layoutWeight(1)
                  .fontSize(13)
                  .fontColor('#0B0F14')
                  .backgroundColor('#FFFFFF')
                  .border({ width: 1, color: '#E7EBF1' })
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.send('列出已登记地点');
                  })
                Button('记录摘要')
                  .layoutWeight(1)
                  .fontSize(13)
                  .fontColor('#0B0F14')
                  .backgroundColor('#FFFFFF')
                  .border({ width: 1, color: '#E7EBF1' })
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.send('总结本次任务记录');
                  })
              }
              .width('100%')
              .margin({ top: 12 })
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 12, bottom: 28 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        Column() {
          TextArea({ text: this.input, placeholder: '描述任务，或询问当前风险…' })
            .width('100%')
            .height(64)
            .maxLength(3000)
            .fontSize(13)
            .onChange((value: string) => {
              this.input = value;
            })
          Row({ space: 7 }) {
            Button(this.webSearch ? '联网：开' : '联网：关')
              .height(36)
              .fontSize(13)
              .fontColor('#0B0F14')
              .backgroundColor(this.webSearch ? '#E6FF3B' : '#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .onClick(() => {
                this.webSearch = !this.webSearch;
              })
            Button('导出')
              .height(36)
              .fontSize(13)
              .fontColor('#0B0F14')
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .enabled(this.messages.length > 0)
              .onClick(() => {
                this.exportConversation();
              })
            Button(this.clearArmed ? '确认清空' : '清空')
              .height(36)
              .fontSize(13)
              .fontColor('#0B0F14')
              .backgroundColor(this.clearArmed ? '#E6FF3B' : '#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .enabled(!this.busy && this.messages.length > 0)
              .onClick(() => {
                this.clear();
              })
            Blank()
            Button(this.busy ? '停止' : '发送')
              .width(76)
              .height(44)
              .fontColor('#0B0F14')
              .backgroundColor(this.busy ? '#FFFFFF' : '#E6FF3B')
              .border({ width: 1, color: '#E7EBF1' })
              .enabled(this.busy || (this.connection === 'online' && this.input.trim().length > 0))
              .onClick(() => {
                if (this.busy) {
                  this.stop();
                } else {
                  this.send(this.input);
                }
              })
          }
          .width('100%')
          .margin({ top: 6 })
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#FFFFFF')
        .border({ width: { top: 1 }, color: '#E7EBF1' })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}

function newUuid(): string {
  const random = (length: number): string => {
    let value = '';
    for (let i = 0; i < length; i++) {
      value += Math.floor(Math.random() * 16).toString(16);
    }
    return value;
  };
  return random(8) + '-' + random(4) + '-4' + random(3) + '-' + random(4) + '-' + random(12);
}

function toUtc8Input(value: string): string {
  const timestamp = Date.parse(value);
  if (!Number.isFinite(timestamp)) {
    return '';
  }
  return new Date(timestamp + 8 * 3600000).toISOString().slice(0, 16);
}

function validLocalSchedule(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value)) {
    return false;
  }
  return Number.isFinite(Date.parse(value + ':00+08:00'));
}
