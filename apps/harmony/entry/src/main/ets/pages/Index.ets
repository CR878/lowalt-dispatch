import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { Health, Task } from '../model/types';
import { showPosition } from '../model/show';
import { BottomNav } from '../view/BottomNav';
import { DroneHero, DroneThumb } from '../view/DroneArt';
import { LineIcon } from '../view/LineIcon';
import { PageBackdrop } from '../view/PageBackdrop';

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
  @Prop mark: string = 'map';
  /** map | shenzhen | alerts | 空字符串表示只用线性图标 */
  @Prop art: string = '';
  @Prop topGap: number = 0;

  build() {
    Column() {
      if (this.art === 'map') {
        Image($rawfile('visual/map_entry.jpg'))
          .width('100%')
          .height(132)
          .borderRadius(16)
          .objectFit(ImageFit.Cover)
      } else if (this.art === 'shenzhen') {
        Image($rawfile('visual/shenzhen_entry.jpg'))
          .width('100%')
          .height(132)
          .borderRadius(16)
          .objectFit(ImageFit.Cover)
      } else if (this.art === 'alerts') {
        Image($rawfile('visual/alerts_entry.jpg'))
          .width('100%')
          .height(132)
          .borderRadius(16)
          .objectFit(ImageFit.Contain)
          .backgroundColor('#FFFFFF')
      } else if (this.art === 'agent') {
        Column() {
          Text('航线依据')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0B0F14')
          Text('对话 · 工具 · 工单')
            .fontSize(13)
            .fontColor('#0B0F14')
            .margin({ top: 6 })
        }
        .width('100%')
        .height(132)
        .padding({ left: 16 })
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#E6FF3B')
      }
      Row() {
        Column() {
          Text(this.title)
            .width('100%')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0B0F14')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.subtitle)
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(18)
          .fontColor('#5B6573')
          .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: 12 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(14)
    .margin({ top: this.topGap })
    .justifyContent(FlexAlign.Start)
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
  @StorageLink('alertCount') alertCount: number = 0;
  @State healthText: string = '检查中';
  @State statusNote: string = '';
  @State refreshing: boolean = false;
  @State tasks: Task[] = [];
  @State taskCount: number = 0;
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
      this.taskCount = tasks.length;
    }).catch((_err: Object) => {
      this.tasks = [];
      this.taskCount = 0;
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
  taskRow(task: Task) {
    Row() {
      DroneThumb({ box: 44 })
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
    Stack() {
      PageBackdrop()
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
              LineIcon({ kind: 'gear', color: '#0B0F14', iconSize: 22 })
            }
            .width(40)
            .height(40)
            .margin({ left: 8 })
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(20)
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
            DroneHero()
          }
          .width('100%')
          .height(220)
          .margin({ top: 20 })
          .borderRadius(24)
          .clip(true)

          Row() {
            Column() {
              Text('任务')
                .fontSize(12)
                .fontColor('#5B6573')
              Text(String(this.taskCount))
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Center)
            .padding({ top: 12, bottom: 12 })
            Column().width(1).height(36).backgroundColor('#E7EBF1')
            Column() {
              Text('告警')
                .fontSize(12)
                .fontColor('#5B6573')
              Text(String(this.alertCount))
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Center)
            .padding({ top: 12, bottom: 12 })
            Column().width(1).height(36).backgroundColor('#E7EBF1')
            Column() {
              Text('状态')
                .fontSize(12)
                .fontColor('#5B6573')
              Text(this.healthText)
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
          Column({ space: 12 }) {
            HomeEntryTile({ title: '地图', subtitle: '街道与卫星', url: 'pages/MapPage', mark: 'map', art: 'map' })
            HomeEntryTile({ title: '深圳湾三维', subtitle: '湾区场景', url: 'pages/ShenzhenPage', mark: 'scene', art: 'shenzhen' })
            HomeEntryTile({
              title: '告警',
              subtitle: String(this.alertCount) + ' 条',
              url: 'pages/AlertsPage',
              mark: 'alert',
              art: 'alerts'
            })
            HomeEntryTile({
              title: '调度助手',
              subtitle: '对话与航线依据',
              url: 'pages/AgentPage',
              mark: 'agent',
              art: 'agent'
            })
          }
          .width('100%')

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
        .padding({ left: 20, right: 20, top: 16, bottom: 28 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      BottomNav({ current: 'home' })
    }
    .width('100%')
    .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
