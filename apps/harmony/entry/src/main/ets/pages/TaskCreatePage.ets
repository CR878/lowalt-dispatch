import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { MapBridge, MapPick } from '../client/MapBridge';
import { Repository } from '../client/Repository';
import { ParseError } from '../model/errors';
import { parseTask } from '../model/parse';
import { showNumber, showText } from '../model/show';
import { taskBody } from '../model/serialize';
import {
  GeoPolygon,
  LandingSite,
  PlanRequest,
  PlanResponse,
  Position,
  SceneDocument,
  Task
} from '../model/types';
import { PageBackdrop } from '../view/PageBackdrop';
import { TopBar } from '../view/TopBar';

@Component
struct Field {
  @Prop label: string = '';
  @Prop hint: string = '';
  @Link text: string;

  build() {
    Column() {
      Text(this.label)
        .fontSize(13)
        .fontColor('#5B6573')
      TextInput({ text: this.text, placeholder: this.hint })
        .width('100%')
        .height(40)
        .margin({ top: 4 })
        .onChange((value: string) => {
          this.text = value;
        })
    }
    .width('100%')
    .margin({ top: 8 })
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
struct FormCard {
  @Prop title: string = '';
  @BuilderParam content: () => void;

  build() {
    Column() {
      Text(this.title)
        .width('100%')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#0B0F14')
      this.content()
    }
    .width('100%')
    .padding(14)
    .margin({ top: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
struct CheckRow {
  @Prop itemId: string = '';
  @Prop label: string = '';
  @Prop checked: boolean = false;
  onToggle: (id: string, on: boolean) => void = (_id: string, _on: boolean) => {
  };

  build() {
    Row() {
      Checkbox()
        .select(this.checked)
        .selectedColor('#E6FF3B')
        .unselectedColor('#E7EBF1')
        .mark({ strokeColor: '#0B0F14', strokeWidth: 2 })
        .onChange((on: boolean) => {
          this.onToggle(this.itemId, on);
        })
      Text(this.label)
        .fontSize(14)
        .margin({ left: 8 })
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ bottom: 8 })
  }
}

@Entry
@Component
struct TaskCreatePage {
  @State step: number = 0;
  @State errorText: string = '';
  private scroller: Scroller = new Scroller();
  @State busy: boolean = false;
  @State taskId: string = '';
  @State originX: string = '150';
  @State originY: string = '150';
  @State originAlt: string = '0';
  @State destX: string = '2650';
  @State destY: string = '2750';
  @State destAlt: string = '30';
  @State payload: string = '1';
  @State vehicleType: string = '';
  @State initialEnergy: string = '100';
  @State reserveEnergy: string = '20';
  @State timeLimit: string = '';
  @State simulated: boolean = true;
  @State scene: SceneDocument | null = null;
  @State zoneIds: string[] = [];
  @State siteIds: string[] = [];
  @State snapshotId: string = '';
  @State algorithm: string = '';
  @State plan: PlanResponse | null = null;

  onPageShow(): void {
    const pick: MapPick | null = MapBridge.consumePick();
    if (pick === null) {
      return;
    }
    if (pick.field === 'origin') {
      this.originX = String(pick.x);
      this.originY = String(pick.y);
    } else if (pick.field === 'destination') {
      this.destX = String(pick.x);
      this.destY = String(pick.y);
    }
    this.plan = null;
    this.errorText = '已回填' + (pick.field === 'origin' ? '起点' : '终点') +
      '坐标。请核对后手动提交，选点本身没有创建任务。';
  }

  private pickPoint(field: string): void {
    MapBridge.beginPick(field);
    router.pushUrl({ url: 'pages/MapPage', params: { pickTarget: field } });
  }

  private suggestTaskId(): void {
    const now = new Date();
    const date = String(now.getFullYear()) + String(now.getMonth() + 1).padStart(2, '0') +
      String(now.getDate()).padStart(2, '0');
    const random = Math.floor(Math.random() * 10000).toString().padStart(4, '0');
    this.taskId = 'T-' + date + '-' + random;
  }

  private fail(err: Object, recordAlert: boolean): void {
    let message = '无法提交';
    if (recordAlert) {
      message = AlertStore.recordFromError('新建任务', err);
    } else if (err instanceof ParseError || err instanceof Error) {
      message = err.message;
    }
    this.errorText = this.userError(message);
    this.busy = false;
  }

  private userError(message: string): string {
    if (message.indexOf('task.task_id') >= 0 && message.indexOf('不能为空') >= 0) {
      return '请填写任务编号';
    }
    return message;
  }

  private goStep(next: number): void {
    this.step = next;
    setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }, 50);
  }

  private metersText(value: number | null): string {
    if (value === null || !Number.isFinite(value)) {
      return '';
    }
    const tenths = Math.round(value * 10) / 10;
    const whole = Math.round(tenths);
    if (Math.abs(tenths - whole) < 0.05) {
      return String(whole);
    }
    return tenths.toFixed(1);
  }

  private plainAlgorithm(value: string): string {
    if (value === 'example_polyline') {
      return '示例折线';
    }
    if (value === 'example_blocked') {
      return '示例无解';
    }
    return value;
  }

  private hideRaw(value: string): boolean {
    if (value.length === 0 || value === 'null' || value === 'unavailable' || value === 'not_implemented') {
      return true;
    }
    if (value.indexOf('energy_budget_wh') >= 0 || value.indexOf('RoutePlan') >= 0) {
      return true;
    }
    if (value.indexOf('MockDataSource') >= 0 || value.indexOf('planner.astar') >= 0) {
      return true;
    }
    if (value.indexOf('found=false') >= 0 || value.indexOf('status=unavailable') >= 0) {
      return true;
    }
    if (value.indexOf('initial_energy_wh') >= 0) {
      return true;
    }
    return false;
  }

  private plainLimits(items: string[]): string[] {
    const kept: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (!this.hideRaw(items[i])) {
        kept.push(items[i]);
      }
    }
    return kept;
  }

  private readNumber(text: string, label: string): number {
    const value = Number(text);
    if (!Number.isFinite(value)) {
      throw new ParseError(label + ' 需要填写数字');
    }
    return value;
  }

  private buildTask(): Task {
    const origin: Position = {
      frame: 'enu_m',
      x_m: this.readNumber(this.originX, '起点东向'),
      y_m: this.readNumber(this.originY, '起点北向'),
      alt_m: this.readNumber(this.originAlt, '起点高度'),
      alt_ref: 'rel_takeoff',
      lat_deg: null,
      lon_deg: null
    };
    const destination: Position = {
      frame: 'enu_m',
      x_m: this.readNumber(this.destX, '终点东向'),
      y_m: this.readNumber(this.destY, '终点北向'),
      alt_m: this.readNumber(this.destAlt, '终点高度'),
      alt_ref: 'rel_takeoff',
      lat_deg: null,
      lon_deg: null
    };
    const limitText = this.timeLimit.trim();
    const task: Task = {
      task_id: this.taskId.trim(),
      origin: origin,
      destination: destination,
      payload_kg: this.readNumber(this.payload, '载荷'),
      vehicle_type: this.vehicleType.trim().length === 0 ? 'placeholder' : this.vehicleType.trim(),
      initial_energy_wh: this.readNumber(this.initialEnergy, '初始能量'),
      reserve_energy_wh: this.readNumber(this.reserveEnergy, '保留能量'),
      time_limit_s: limitText.length === 0 ? null : this.readNumber(limitText, '时限'),
      provenance: {
        source: 'harmony:manual',
        version: '0',
        captured_at: new Date().toISOString(),
        valid_from: null,
        valid_until: null,
        is_simulated: this.simulated,
        uncertainty_note: '示例。手机端手工填写，不是实测任务。'
      }
    };
    return parseTask(taskBody(task));
  }

  private submitTask(): void {
    this.busy = true;
    this.errorText = '';
    let task: Task;
    try {
      task = this.buildTask();
    } catch (err) {
      this.fail(err as Object, false);
      return;
    }
    Repository.get().createTask(task).then(() => {
      this.taskId = task.task_id;
      this.busy = false;
      this.goStep(1);
      this.loadScene();
    }).catch((err: Object) => {
      this.fail(err, true);
    });
  }

  private loadScene(): void {
    this.busy = true;
    Repository.get().getScene('v0').then((scene: SceneDocument) => {
      this.scene = scene;
      this.busy = false;
    }).catch((err: Object) => {
      this.fail(err, true);
    });
  }

  private contains(list: string[], id: string): boolean {
    for (let i = 0; i < list.length; i++) {
      if (list[i] === id) {
        return true;
      }
    }
    return false;
  }

  private toggle(list: string[], id: string, on: boolean): string[] {
    const next: string[] = [];
    for (let i = 0; i < list.length; i++) {
      if (list[i] !== id) {
        next.push(list[i]);
      }
    }
    if (on) {
      next.push(id);
    }
    return next;
  }

  private submitScene(): void {
    this.busy = true;
    this.errorText = '';
    Repository.get().snapshotFromScene(this.taskId, {
      scene_id: 'v0',
      active_zone_ids: this.zoneIds,
      occupied_site_ids: this.siteIds
    }).then((result) => {
      this.snapshotId = result.snapshot.snapshot_id;
      this.busy = false;
      this.goStep(2);
    }).catch((err: Object) => {
      this.fail(err, true);
    });
  }

  private submitPlan(): void {
    this.busy = true;
    this.errorText = '';
    const request: PlanRequest = {
      snapshot_id: this.snapshotId.length === 0 ? null : this.snapshotId,
      algorithm: this.algorithm.trim().length === 0 ? null : this.algorithm.trim()
    };
    Repository.get().plan(this.taskId, request).then((plan: PlanResponse) => {
      this.plan = plan;
      this.busy = false;
      if (!plan.route.found) {
        const reason = plan.route.reason === null ? '找不到航线' : plan.route.reason;
        AlertStore.add('plan_not_found', '规划未找到航线', reason, this.taskId);
      }
    }).catch((err: Object) => {
      this.fail(err, true);
    });
  }

  @Builder
  stepPill(index: number, label: string) {
    Text(label)
      .layoutWeight(1)
      .height(40)
      .textAlign(TextAlign.Center)
      .fontSize(13)
      .fontColor(this.step === index ? '#0B0F14' : '#5B6573')
      .backgroundColor(this.step === index ? '#E6FF3B' : '#FFFFFF')
      .border({ width: 1, color: this.step === index ? '#E6FF3B' : '#E7EBF1' })
      .borderRadius(999)
  }

  build() {
    Stack() {
      PageBackdrop()
      Column() {
        TopBar({ title: '', showBack: true })
        Scroll(this.scroller) {
          Column() {
            Text(this.step === 0 ? '任务单' : (this.step === 1 ? '场景' : '规划'))
              .width('100%')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor('#0B0F14')
            Text('只提交任务、快照和规划请求，不会下发飞控指令。')
              .width('100%')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ top: 6 })
            Column() {
              Text('步骤')
                .width('100%')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
              Text(this.step === 0 ? '第 1 步' : (this.step === 1 ? '第 2 步' : '第 3 步'))
                .width('100%')
                .fontSize(13)
                .fontColor('#5B6573')
                .margin({ top: 4, bottom: 10 })
              Row({ space: 8 }) {
                this.stepPill(0, '1 任务单')
                this.stepPill(1, '2 场景')
                this.stepPill(2, '3 规划')
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .margin({ top: 16 })
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Start)
            if (this.step === 0) {
              this.taskForm()
            }
            if (this.step === 1) {
              this.sceneForm()
            }
            if (this.step === 2) {
              this.planForm()
            }
            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(13)
                .fontColor('#B42318')
                .margin({ top: 12 })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 32 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  taskForm() {
    FormCard({ title: '任务编号' }) {
      Field({ label: '任务编号', text: $taskId })
      Button('生成任务编号')
        .width('100%')
        .height(36)
        .margin({ top: 6 })
        .backgroundColor('#FFFFFF')
        .fontColor('#0B0F14')
        .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(999)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          this.suggestTaskId();
        })
    }
    FormCard({ title: '起点' }) {
      Field({ label: '起点向东（米）', text: $originX })
      Field({ label: '起点向北（米）', text: $originY })
      Button('在地图上选择起点')
        .width('100%')
        .height(38)
        .margin({ top: 6 })
        .backgroundColor('#FFFFFF')
        .fontColor('#0B0F14')
        .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(999)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          this.pickPoint('origin');
        })
      Field({ label: '起点高度（米）', text: $originAlt })
    }
    FormCard({ title: '终点' }) {
      Field({ label: '终点向东（米）', text: $destX })
      Field({ label: '终点向北（米）', text: $destY })
      Button('在地图上选择终点')
        .width('100%')
        .height(38)
        .margin({ top: 6 })
        .backgroundColor('#FFFFFF')
        .fontColor('#0B0F14')
        .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(999)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          this.pickPoint('destination');
        })
      Field({ label: '终点高度（米）', text: $destAlt })
    }
    FormCard({ title: '载荷与机型' }) {
      Field({ label: '载荷（千克）', text: $payload })
      Field({ label: '机型', text: $vehicleType, hint: '未指定' })
    }
    FormCard({ title: '能量与时限' }) {
      Field({ label: '初始能量（瓦时）', text: $initialEnergy })
      Field({ label: '保留能量（瓦时）', text: $reserveEnergy })
      Field({ label: '时限（秒，可留空）', text: $timeLimit })
    }
    FormCard({ title: '提交' }) {
      Row() {
        Checkbox()
          .select(this.simulated)
          .selectedColor('#E6FF3B')
          .unselectedColor('#E7EBF1')
          .mark({ strokeColor: '#0B0F14', strokeWidth: 2 })
          .onChange((on: boolean) => {
            this.simulated = on;
          })
        Text('任务单标记为仿真')
          .margin({ left: 8 })
      }
      .margin({ top: 10 })
      Text('坐标单位是米，不是经纬度。默认起终点与示例相同。')
        .fontSize(12)
        .fontColor('#5B6573')
        .margin({ top: 8 })
      Button(this.busy ? '提交中…' : '提交任务单')
        .width('100%')
        .height(48)
        .margin({ top: 12 })
        .backgroundColor('#E6FF3B')
        .fontColor('#0B0F14')
        .borderRadius(999)
        .enabled(!this.busy)
        .stateStyles({
          pressed: { .backgroundColor('#D3F11F') },
          normal: { .backgroundColor('#E6FF3B') }
        })
        .onClick(() => {
          this.submitTask();
        })
    }
  }

  @Builder
  sceneForm() {
    if (this.scene !== null) {
      FormCard({ title: '场景概况' }) {
        Text('场景 ' + this.scene.scene_id)
          .fontSize(13)
        Text(this.scene.is_simulated ? '场景标记：仿真' : '场景标记：非仿真')
          .fontSize(13)
          .margin({ top: 4 })
        Text('障碍 ' + String(this.scene.counts.obstacles) + '，禁飞区 ' +
          String(this.scene.counts.restriction_zones) + '，备降点 ' + String(this.scene.counts.landing_sites))
          .fontSize(13)
          .margin({ top: 4 })
      }
      FormCard({ title: '生效禁飞区（可多选）' }) {
      ForEach(this.scene.restriction_zones, (zone: GeoPolygon) => {
        CheckRow({
          itemId: zone.id,
          label: zone.id + '  高度 ' + showNumber(zone.alt_min_m) + '–' + showNumber(zone.alt_max_m) + ' m',
          checked: this.contains(this.zoneIds, zone.id),
          onToggle: (id: string, on: boolean) => {
            this.zoneIds = this.toggle(this.zoneIds, id, on);
          }
        })
      }, (zone: GeoPolygon) => zone.id)
      }
      FormCard({ title: '占用备降点（可多选）' }) {
      ForEach(this.scene.landing_sites, (site: LandingSite) => {
        CheckRow({
          itemId: site.site_id,
          label: site.site_id + '  (' + String(site.position.x_m) + ', ' + String(site.position.y_m) + ') 半径 ' +
            String(site.radius_m) + ' m',
          checked: this.contains(this.siteIds, site.site_id),
          onToggle: (id: string, on: boolean) => {
            this.siteIds = this.toggle(this.siteIds, id, on);
          }
        })
      }, (site: LandingSite) => site.site_id)
      Text('勾选 R04 且终点落在该多边形内时，示例规划会返回找不到航线。真实接口还会绕开障碍。')
        .fontSize(12)
        .fontColor('#5B6573')
        .margin({ top: 4 })
      }
    }
    FormCard({ title: '快照' }) {
    Button(this.busy ? '提交中…' : '生成快照')
      .width('100%')
      .height(48)
      .margin({ top: 12 })
      .backgroundColor('#E6FF3B')
      .fontColor('#0B0F14')
      .borderRadius(999)
      .enabled(!this.busy && this.scene !== null)
      .stateStyles({
        pressed: { .backgroundColor('#D3F11F') },
        normal: { .backgroundColor('#E6FF3B') }
      })
      .onClick(() => {
        this.submitScene();
      })
    }
  }

  @Builder
  planForm() {
    FormCard({ title: '规划方式' }) {
    Text(this.snapshotId.length === 0 ? '还没有快照。' : '快照已生成，可以开始规划。')
      .fontSize(13)
      .fontColor('#0B0F14')
    Field({ label: '规划方式（可留空）', text: $algorithm })
    Text('留空则由服务端用当前入口。真实接口不会因为这个名字切换规划器。')
      .fontSize(12)
      .fontColor('#5B6573')
      .margin({ top: 4 })
    Button(this.busy ? '规划中…' : '开始规划')
      .width('100%')
      .height(48)
      .margin({ top: 12 })
      .backgroundColor('#E6FF3B')
      .fontColor('#0B0F14')
      .borderRadius(999)
      .enabled(!this.busy)
      .stateStyles({
        pressed: { .backgroundColor('#D3F11F') },
        normal: { .backgroundColor('#E6FF3B') }
      })
      .onClick(() => {
        this.submitPlan();
      })
    }
    if (this.plan !== null) {
      FormCard({ title: '规划结果' }) {
      Text(this.plan.route.found ? '已找到航线' : '没有航线')
        .fontSize(18)
        .fontColor(this.plan.route.found ? '#0B0F14' : '#B54708')
        .margin({ top: 12 })
      if (this.plan.route.length_m !== null) {
        Text('长度 ' + this.metersText(this.plan.route.length_m) + ' 米')
          .fontSize(14)
          .margin({ top: 4 })
      }
      if (this.plan.route.reason !== null && this.plan.route.reason.length > 0) {
        Text('说明：' + this.plan.route.reason)
          .fontSize(14)
          .margin({ top: 4 })
      }
      if (this.plan.route.algorithm.length > 0) {
        Text('规划方式：' + this.plainAlgorithm(this.plan.route.algorithm))
          .fontSize(13)
          .margin({ top: 4 })
      }
      if (!this.hideRaw(this.plan.route.route_plan_status)) {
        Text('能量：' + this.plan.route.route_plan_status)
          .fontSize(13)
          .margin({ top: 4 })
      }
      if (!this.hideRaw(this.plan.route.route_plan_detail)) {
        Text(this.plan.route.route_plan_detail)
          .fontSize(12)
          .fontColor('#5B6573')
      }
      if (!this.hideRaw(this.plan.route.margin_status)) {
        Text('备降余量：' + this.plan.route.margin_status)
          .fontSize(13)
          .margin({ top: 4 })
      }
      if (!this.hideRaw(this.plan.route.margin_detail)) {
        Text(this.plan.route.margin_detail)
          .fontSize(12)
          .fontColor('#5B6573')
      }
      if (this.plainLimits(this.plan.route.limitations).length > 0) {
        Text('限制说明')
          .fontSize(14)
          .margin({ top: 8 })
        ForEach(this.plainLimits(this.plan.route.limitations), (item: string) => {
          Text(item)
            .fontSize(12)
            .margin({ top: 4 })
        }, (item: string) => item)
      }
      if (!this.hideRaw(this.plan.agent.status)) {
        Text('助手：' + this.plan.agent.status)
          .fontSize(12)
          .margin({ top: 8 })
      }
      Button('查看任务')
        .width('100%')
        .margin({ top: 12 })
        .backgroundColor('#FFFFFF')
      .fontColor('#0B0F14')
      .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(999)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          router.pushUrl({ url: 'pages/TaskDetailPage', params: { taskId: this.taskId } });
        })
      Button('在地图看')
        .width('100%')
        .margin({ top: 8 })
        .backgroundColor('#FFFFFF')
      .fontColor('#0B0F14')
      .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(999)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          router.pushUrl({
            url: 'pages/MapPage',
            params: { taskId: this.taskId, routeId: this.plan === null ? '' : this.plan.route.route_id }
          });
        })
      }
    }
  }
}
