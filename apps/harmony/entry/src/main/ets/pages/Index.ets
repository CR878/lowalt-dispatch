import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { Health, Task } from '../model/types';
import { showPosition } from '../model/show';
import { BottomNav } from '../view/BottomNav';
import { Drone3DBackground } from '../view/Drone3DBackground';
import { LineIcon } from '../view/LineIcon';

class TaskDetailParams {
  taskId: string = '';

  constructor(taskId: string) {
    this.taskId = taskId;
  }
}

@Component
struct HomeEntryTile {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop url: string = '';
  @Prop topGap: number = 0;

  build() {
    Column() {
      Text(this.title)
        .width('100%')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#0B0F14')
      Text(this.subtitle)
        .width('100%')
        .fontSize(12)
        .fontColor('#5B6573')
        .margin({ top: 4 })
    }
    .width('100%')
    .height(88)
    .padding(14)
    .margin({ top: this.topGap })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .onClick(() => {
      router.pushUrl({ url: this.url });
    })
    .stateStyles({
      pressed: { .opacity(0.72) },
      normal: { .opacity(1) }
    })
  }
}

@Entry
@Component
struct Index {
  @StorageLink('sourceMode') sourceMode: string = 'mock';
  @StorageLink('bg3dEnabled') bg3dEnabled: boolean = true;
  @StorageLink('alertCount') alertCount: number = 0;
  @State healthText: string = '检查中';
  @State statusNote: string = '';
  @State refreshing: boolean = false;
  @State tasks: Task[] = [];
  private healthTimer: number = -1;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.reloadStatus();
    this.healthTimer = setInterval(() => {
      this.reloadStatus();
    }, 10000);
  }

  aboutToDisappear(): void {
    if (this.healthTimer >= 0) {
      clearInterval(this.healthTimer);
      this.healthTimer = -1;
    }
  }

  onPageShow(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.reloadTasks();
  }

  private reloadStatus(): void {
    Repository.get().getHealth().then((health: Health) => {
      if (health.status === 'ok') {
        this.healthText = this.sourceMode === 'mock' ? '本地正常' : '已连接';
      } else if (health.status === 'degraded') {
        this.healthText = '服务降级';
        AlertStore.add('health_degraded', '服务降级', '首页 /health 为 degraded。' + health.storage_note, '首页状态');
      } else {
        this.healthText = health.status;
      }
      this.statusNote = '';
      this.refreshing = false;
    }).catch((err: Object) => {
      this.healthText = '连接失败';
      this.statusNote = AlertStore.recordFromError('首页状态', err);
      this.refreshing = false;
    });
  }

  private reloadTasks(): void {
    Repository.get().listTasks().then((tasks: Task[]) => {
      this.tasks = tasks;
    }).catch((_err: Object) => {
      this.tasks = [];
    });
  }

  private open(url: string): void {
    router.pushUrl({ url: url });
  }

  private openTask(taskId: string): void {
    const params = new TaskDetailParams(taskId);
    router.pushUrl({ url: 'pages/TaskDetailPage', params: params });
  }

  @Builder
  specCell(label: string, value: string) {
    Column() {
      Text(label)
        .fontSize(12)
        .fontColor('#5B6573')
      Text(value)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#0B0F14')
        .margin({ top: 4 })
        .maxLines(1)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  taskRow(task: Task) {
    Row() {
      Column() {
        LineIcon({ kind: 'task', color: '#0B0F14', iconSize: 18 })
      }
      .width(36)
      .height(36)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor('#F3F6FA')
      .borderRadius(16)
      Column() {
        Text(task.task_id)
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
          .maxLines(1)
        Text('起点 ' + showPosition(task.origin))
          .width('100%')
          .fontSize(12)
          .fontColor('#5B6573')
          .maxLines(1)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .margin({ left: 12 })
      .alignItems(HorizontalAlign.Start)
      Text('›')
        .fontSize(20)
        .fontColor('#5B6573')
    }
    .width('100%')
    .padding(14)
    .margin({ bottom: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openTask(task.task_id);
    })
    .stateStyles({
      pressed: { .opacity(0.72) },
      normal: { .opacity(1) }
    })
  }

  build() {
    Column() {
      Scroll(this.scroller) {
        Column() {
          Row() {
            Text('AERIS')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .letterSpacing(4)
              .fontColor('#0B0F14')
            Blank()
            Text('仿真演示')
              .fontSize(12)
              .fontColor('#0B0F14')
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .borderRadius(999)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            Column() {
              LineIcon({ kind: 'gear', color: '#0B0F14', iconSize: 18 })
            }
            .width(36)
            .height(36)
            .margin({ left: 8 })
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor('#E7EBF1')
            .borderRadius(18)
              .onClick(() => {
                this.open('pages/SettingsPage');
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text('低空任务调度')
            .width('100%')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0B0F14')
            .margin({ top: 16 })
          Row() {
            Circle()
              .width(8)
              .height(8)
              .fill('#34C759')
            Text(this.healthText)
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ left: 8 })
          }
          .width('100%')
          .margin({ top: 8 })
          if (this.statusNote.length > 0) {
            Text(this.statusNote)
              .width('100%')
              .fontSize(12)
              .fontColor('#5B6573')
              .margin({ top: 6 })
              .maxLines(2)
          }

          Stack() {
            Drone3DBackground()
          }
          .width('100%')
          .height(220)
          .margin({ top: 20 })
          .borderRadius(24)
          .clip(true)

          Row() {
            this.specCell('任务', String(this.tasks.length))
            Column().width(1).height(36).backgroundColor('#E7EBF1')
            this.specCell('告警', String(this.alertCount))
            Column().width(1).height(36).backgroundColor('#E7EBF1')
            this.specCell('状态', this.healthText)
          }
          .width('100%')
          .margin({ top: 16 })
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .borderRadius(24)

          Row() {
            Text('任务')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0B0F14')
            Blank()
            Text('全部')
              .fontSize(13)
              .fontColor('#5B6573')
              .onClick(() => {
                this.open('pages/TaskListPage');
              })
          }
          .width('100%')
          .margin({ top: 24, bottom: 12 })

          if (this.tasks.length === 0) {
            Text('还没有任务。')
              .width('100%')
              .fontSize(14)
              .fontColor('#5B6573')
              .margin({ bottom: 12 })
          }
          ForEach(this.tasks.slice(0, 3), (task: Task) => {
            this.taskRow(task)
          }, (task: Task) => task.task_id)

          Text('去看看')
            .width('100%')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0B0F14')
            .margin({ top: 8, bottom: 12 })
          Row({ space: 12 }) {
            Column() {
              HomeEntryTile({ title: '地图', subtitle: '街道与卫星', url: 'pages/MapPage' })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Column() {
              HomeEntryTile({ title: '深圳湾三维', subtitle: '湾区场景', url: 'pages/ShenzhenPage' })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          HomeEntryTile({
            title: '告警',
            subtitle: String(this.alertCount) + ' 条',
            url: 'pages/AlertsPage',
            topGap: 12
          })

          Button('新建任务')
            .width('100%')
            .height(56)
            .margin({ top: 20, bottom: 12 })
            .backgroundColor('#E6FF3B')
            .fontColor('#0B0F14')
            .fontSize(16)
            .borderRadius(999)
            .onClick(() => {
              this.open('pages/TaskCreatePage');
            })
            .stateStyles({
              pressed: { .backgroundColor('#D3F11F') },
              normal: { .backgroundColor('#E6FF3B') }
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      BottomNav({ current: 'home' })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F6FA')
  }
}
