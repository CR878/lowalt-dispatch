import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { Repository } from '../client/Repository';
import { SettingsStore } from '../client/SettingsStore';
import { Health } from '../model/types';
import { Drone3DBackground } from '../view/Drone3DBackground';

@Entry
@Component
struct Index {
  @StorageLink('sourceMode') sourceMode: string = 'mock';
  @StorageLink('bg3dEnabled') bg3dEnabled: boolean = true;
  @StorageLink('alertCount') alertCount: number = 0;
  @State healthText: string = '检查中';
  @State statusNote: string = '';
  @State refreshing: boolean = false;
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

  private handleChip(kind: string): void {
    if (kind === 'background') {
      SettingsStore.setBg3dEnabled(!this.bg3dEnabled);
    }
  }

  private handleEntry(entryKey: string): void {
    if (entryKey === 'tasks') {
      router.pushUrl({ url: 'pages/TaskListPage' });
      return;
    }
    if (entryKey === 'create') {
      router.pushUrl({ url: 'pages/TaskCreatePage' });
      return;
    }
    if (entryKey === 'map') {
      router.pushUrl({ url: 'pages/MapPage' });
      return;
    }
    if (entryKey === 'alerts') {
      router.pushUrl({ url: 'pages/AlertsPage' });
      return;
    }
    if (entryKey === 'settings') {
      router.pushUrl({ url: 'pages/SettingsPage' });
      return;
    }
    if (entryKey === 'agent') {
      router.pushUrl({ url: 'pages/AgentPage' });
      return;
    }
    if (entryKey === 'shenzhen') {
      router.pushUrl({ url: 'pages/ShenzhenPage' });
    }
  }

  @Builder
  statusChip(text: string, kind: string) {
    Text(text)
      .height(32)
      .maxLines(1)
      .fontSize(12)
      .fontColor(kind === 'dispatch' ? '#7A4E00' : kind === 'simulation' ? '#7A2E0E' : kind === 'background' ? '#0B6E4F' : '#31433D')
      .backgroundColor(kind === 'dispatch' ? '#FFF4D6' : kind === 'simulation' ? '#FDE7D9' : kind === 'background' ? '#E6F7F0' : '#E6FFFFFF')
      .borderRadius(16)
      .padding({ left: 12, right: 12 })
      .onClick(() => {
        this.handleChip(kind);
      })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor('#10231E')
      .width('100%')
      .margin({ top: 18, bottom: 10 })
  }

  @Builder
  capsule(title: string, subtitle: string, badge: string, entryKey: string, tone: string) {
    Column() {
      Row() {
        Text(title)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#10231E')
        Text(badge)
          .maxLines(1)
          .fontSize(11)
          .fontColor(tone === 'reference' ? '#B42318' : tone === 'unavailable' ? '#7A4E00' :
            tone === 'demo' ? '#355C7D' : '#0B6E4F')
          .backgroundColor(tone === 'reference' ? '#FDECEC' : tone === 'unavailable' ? '#FFF4D6' :
            tone === 'demo' ? '#E6F0F6' : '#E6F7F0')
          .borderRadius(8)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .margin({ left: 4 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(subtitle)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(11)
        .fontColor('#52655E')
        .margin({ top: 5 })
    }
    .layoutWeight(1)
    .height(72)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16 })
    .backgroundColor('#E6FFFFFF')
    .border({ width: 1, color: tone === 'reference' ? '#66D64545' : '#66FFFFFF' })
    .borderRadius(16)
    .onClick(() => {
      this.handleEntry(entryKey);
    })
  }

  build() {
    Stack() {
      Drone3DBackground({ scrimColor: '#5207121C' })
      Column() {
        Column() {
          Row() {
            Column() {
              Text('AERIS')
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor('#F2FAF7')
              Text('低空任务调度')
                .fontSize(14)
                .fontColor('#D9ECF5')
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            Blank()
            Text('仿真演示')
              .fontSize(12)
              .fontColor('#F2FAF7')
              .backgroundColor('#33000000')
              .borderRadius(12)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Column() {
            Row() {
              Text('运行状态')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor('#10231E')
              Blank()
              Text(this.healthText)
                .fontSize(13)
                .fontColor('#0B6E4F')
            }
            .width('100%')
            if (this.statusNote.length > 0) {
              Text(this.statusNote)
                .width('100%')
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .fontSize(11)
                .fontColor('#52655E')
                .margin({ top: 5 })
            }
            Row() {
              this.statusChip(this.bg3dEnabled ? '3D 背景：开' : '3D 背景：关', 'background')
            }
            .width('100%')
            .margin({ top: 10 })
          }
          .width('100%')
          .padding(14)
          .margin({ top: 18 })
          .backgroundColor('#D9FFFFFF')
          .border({ width: 1, color: '#66FFFFFF' })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 22, bottom: 14 })

        Refresh({ refreshing: $$this.refreshing }) {
          Scroll(this.scroller) {
            Column() {
              this.sectionTitle('功能')
              Row({ space: 12 }) {
                this.capsule('任务列表', '查看任务', '进入', 'tasks', 'normal')
                this.capsule('新建任务', '填写起终点', '进入', 'create', 'normal')
              }
              .width('100%')
              Row({ space: 12 }) {
                this.capsule('调度助手', '对话安排', '进入', 'agent', 'normal')
                this.capsule('告警', String(this.alertCount) + ' 条', '查看', 'alerts', 'normal')
              }
              .width('100%')
              .margin({ top: 12 })
              Row({ space: 12 }) {
                this.capsule('设置', '连接与背景', '进入', 'settings', 'normal')
                this.capsule('地图', '街道与卫星', '进入', 'map', 'normal')
              }
              .width('100%')
              .margin({ top: 12 })

              this.sectionTitle('场景')
              Row({ space: 12 }) {
                this.capsule('深圳湾三维', '湾区场景', '进入', 'shenzhen', 'normal')
              }
              .width('100%')
              .margin({ bottom: 24 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 16 })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Auto)
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshing = true;
          this.reloadStatus();
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
