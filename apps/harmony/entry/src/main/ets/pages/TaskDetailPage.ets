import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { ApiError } from '../model/errors';
import { showPosition, showText } from '../model/show';
import {
  LandingSite,
  MarginView,
  PlanRequest,
  RiskEvent,
  RiskSnapshot,
  RouteRecord,
  Task
} from '../model/types';
import { PageBackdrop } from '../view/PageBackdrop';
import { TopBar } from '../view/TopBar';

interface DetailParams {
  taskId?: string;
}

@Entry
@Component
struct TaskDetailPage {
  @State taskId: string = '';
  @State task: Task | null = null;
  @State snapshot: RiskSnapshot | null = null;
  @State snapshotNote: string = '';
  @State routes: RouteRecord[] = [];
  @State selectedRouteId: string = '';
  @State marginView: MarginView | null = null;
  @State errorText: string = '';
  @State busy: boolean = false;

  aboutToAppear(): void {
    const raw = router.getParams() as DetailParams;
    if (raw !== undefined && raw !== null && raw.taskId !== undefined) {
      this.taskId = raw.taskId;
    }
    this.reload();
  }

  private reload(): void {
    if (this.taskId.length === 0) {
      this.errorText = '缺少任务编号';
      return;
    }
    this.errorText = '';
    const source = Repository.get();
    source.getTask(this.taskId).then((task: Task) => {
      this.task = task;
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('任务详情', err);
    });
    source.getLatestSnapshot(this.taskId).then((snapshot: RiskSnapshot) => {
      this.snapshot = snapshot;
      this.snapshotNote = '';
    }).catch((err: Object) => {
      this.snapshot = null;
      if (err instanceof ApiError && err.status === 404) {
        this.snapshotNote = err.detailText;
        return;
      }
      this.errorText = AlertStore.recordFromError('最新快照', err);
    });
    source.listRoutes(this.taskId).then((routes: RouteRecord[]) => {
      this.routes = routes;
      if (routes.length > 0) {
        this.selectedRouteId = routes[routes.length - 1].route_id;
        this.loadMargin(this.selectedRouteId);
      } else {
        this.selectedRouteId = '';
        this.marginView = null;
      }
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('航线列表', err);
    });
  }

  private loadMargin(routeId: string): void {
    Repository.get().getMargin(this.taskId, routeId).then((margin: MarginView) => {
      this.marginView = margin;
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('备降余量', err);
    });
  }

  private replan(): void {
    this.busy = true;
    this.errorText = '';
    const request: PlanRequest = {
      snapshot_id: this.snapshot === null ? null : this.snapshot.snapshot_id,
      algorithm: null
    };
    Repository.get().plan(this.taskId, request).then((plan) => {
      this.busy = false;
      if (!plan.route.found) {
        const reason = plan.route.reason === null ? 'found=false' : plan.route.reason;
        AlertStore.add('plan_not_found', '规划未找到航线', reason, this.taskId);
      }
      this.reload();
    }).catch((err: Object) => {
      this.busy = false;
      this.errorText = AlertStore.recordFromError('重新规划', err);
    });
  }

  build() {
    Stack() {
      PageBackdrop()
      Column() {
        TopBar({ title: '任务详情', showBack: true })
        Scroll() {
          Column() {
            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(13)
                .fontColor('#B42318')
                .backgroundColor('#E6FFF0F0')
                .padding(10)
                .borderRadius(10)
                .margin({ bottom: 8 })
            }
            this.taskCard()
            this.snapshotCard()
            this.routeCard()
            this.marginViewCard()
            Button(this.busy ? '规划中…' : '重新规划')
              .width('100%')
              .height(44)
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
                this.replan();
              })
            Button('在地图看')
              .width('100%')
              .height(44)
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
                  params: { taskId: this.taskId, routeId: this.selectedRouteId }
                });
              })
            Text('重新规划不会下发飞行指令。')
              .fontSize(12)
              .fontColor('#5B6573')
              .margin({ top: 8 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 56 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  taskCard() {
    Column() {
      Text('任务单')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
      if (this.task !== null) {
        Text(this.task.task_id)
          .fontSize(15)
          .margin({ top: 6 })
        Text('起点 ' + showPosition(this.task.origin))
          .fontSize(13)
          .margin({ top: 4 })
        Text('终点 ' + showPosition(this.task.destination))
          .fontSize(13)
          .margin({ top: 2 })
        Text('载荷 ' + String(this.task.payload_kg) + ' 千克' + vehicleLabel(this.task.vehicle_type))
          .fontSize(13)
          .margin({ top: 4 })
        Text('初始能量 ' + String(this.task.initial_energy_wh) + ' 瓦时，保留 ' +
          String(this.task.reserve_energy_wh) + ' 瓦时')
          .fontSize(13)
          .margin({ top: 2 })
        Text('时限 ' + (this.task.time_limit_s === null ? '不限' : String(this.task.time_limit_s) + ' 秒'))
          .fontSize(13)
          .margin({ top: 2 })
        Text(this.task.provenance.is_simulated ? '任务单标记：仿真' : '任务单标记：非仿真')
          .fontSize(13)
          .margin({ top: 4 })
        if (this.task.provenance.is_simulated) {
          Text('仿真示例，不是实测。')
            .fontSize(12)
            .fontColor('#5B6573')
            .margin({ top: 2 })
        }
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  snapshotCard() {
    Column() {
      Text('最新快照')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 12 })
      if (this.snapshotNote.length > 0) {
        Text(this.snapshotNote)
          .fontSize(13)
          .fontColor('#5B6573')
          .margin({ top: 6 })
      }
      if (this.snapshot !== null) {
        Text('已记录')
          .fontSize(14)
          .margin({ top: 6 })
        Text('记录时间 ' + showWhen(this.snapshot.captured_at))
          .fontSize(12)
          .fontColor('#5B6573')
          .margin({ top: 2 })
        if (this.snapshot.valid_until !== null && this.snapshot.valid_until.length > 0) {
          Text('有效至 ' + showWhen(this.snapshot.valid_until))
            .fontSize(12)
            .fontColor('#5B6573')
            .margin({ top: 2 })
        }
        ForEach(this.snapshot.events, (event: RiskEvent) => {
          Text(event.kind === 'restriction_zone' ? '禁飞区 ' + showText(event.zone_id) : showText(event.zone_id))
            .fontSize(12)
            .margin({ top: 4 })
        }, (event: RiskEvent) => event.event_id)
        ForEach(this.snapshot.landing_sites, (site: LandingSite) => {
          Text(site.site_id + (site.occupied ? ' 占用' : ' 空闲'))
            .fontSize(12)
            .margin({ top: 2 })
        }, (site: LandingSite) => site.site_id)
      }
    }
    .width('100%')
    .padding(14)
    .margin({ top: 10 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  routeCard() {
    Column() {
      Text('航线版本')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
      if (this.routes.length === 0) {
        Text('还没有航线。')
          .fontSize(13)
          .fontColor('#5B6573')
          .margin({ top: 6 })
      }
      ForEach(this.routes, (route: RouteRecord) => {
        Column() {
          Text(route.plan_version + (route.found ? ' · 有航线' : ' · 无解'))
            .fontSize(14)
            .fontColor('#0B0F14')
          Text('长度 ' + (route.length_m === null ? '无' : String(Math.round(route.length_m)) + ' 米'))
            .fontSize(12)
            .fontColor('#5B6573')
            .margin({ top: 2 })
          Text(route.is_simulated ? '航线标记：仿真' : '航线标记：非仿真')
            .fontSize(12)
            .margin({ top: 2 })
        }
        .width('100%')
        .padding(8)
        .margin({ top: 8 })
        .backgroundColor(this.selectedRouteId === route.route_id ? '#E6FF3B' : '#F3F6FA')
        .borderRadius(8)
        .alignItems(HorizontalAlign.Start)
        .stateStyles({
          pressed: { .opacity(0.72) },
          normal: { .opacity(1) }
        })
        .onClick(() => {
          this.selectedRouteId = route.route_id;
          this.loadMargin(route.route_id);
        })
      }, (route: RouteRecord) => route.route_id)
    }
    .width('100%')
    .padding(14)
    .margin({ top: 10 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  marginViewCard() {
    Column() {
      Text('备降余量')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
      if (this.marginView === null) {
        Text('选择一条航线后显示。没有航线时这里是空的。')
          .fontSize(13)
          .fontColor('#5B6573')
          .margin({ top: 6 })
      } else {
        Text(this.marginView.status === 'available' ? '余量可用' : '暂无余量')
          .fontSize(15)
          .fontColor(this.marginView.status === 'available' ? '#34C759' : '#B54708')
          .margin({ top: 6 })
        if (this.marginView.min_margin_wh !== null) {
          Text('最小余量 ' + String(this.marginView.min_margin_wh) + ' 瓦时')
            .fontSize(13)
            .margin({ top: 6 })
        }
        if (this.marginView.is_feasible !== null) {
          Text(this.marginView.is_feasible ? '可以降落' : '不能降落')
            .fontSize(13)
            .margin({ top: 2 })
        }
      }
    }
    .width('100%')
    .padding(14)
    .margin({ top: 10 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(HorizontalAlign.Start)
  }
}

function vehicleLabel(value: string): string {
  if (value.length === 0 || value === 'placeholder') {
    return '';
  }
  return '，机型 ' + value;
}

function showWhen(value: string): string {
  const parsed = Date.parse(value);
  if (!Number.isFinite(parsed)) {
    return value.replace('T', ' ').replace('Z', '');
  }
  const date = new Date(parsed);
  return String(date.getFullYear()) + '-' + twoDigits(date.getMonth() + 1) + '-' +
    twoDigits(date.getDate()) + ' ' + twoDigits(date.getHours()) + ':' + twoDigits(date.getMinutes());
}

function twoDigits(value: number): string {
  return value < 10 ? '0' + String(value) : String(value);
}
