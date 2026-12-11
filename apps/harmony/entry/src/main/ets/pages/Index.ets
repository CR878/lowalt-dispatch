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
      .fontColor('#0B0F14')
      .backgroundColor(kind === 'background' && this.bg3dEnabled ? '#E6FF3B' : '#FFFFFF')
      .border({ width: 1, color: '#E7EBF1' })
      .borderRadius(999)
      .padding({ left: 12, right: 12 })
      .onClick(() => {
        this.handleChip(kind);
      })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(17)
      .fontWeight(FontWeight.Medium)
      .fontColor('#0B0F14')
      .width('100%')
      .margin({ top: 20, bottom: 12 })
  }

  @Builder
  capsule(title: string, subtitle: string, badge: string, entryKey: string) {
    Row() {
      Column() {
        Text(title)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0B0F14')
        Text(subtitle)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(12)
          .fontColor('#5B6573')
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(badge)
        .fontSize(12)
        .fontColor('#5B6573')
        .margin({ left: 8 })
    }
    .width('100%')
    .height(72)
    .padding({ left: 16, right: 16 })
    .margin({ bottom: 12 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.handleEntry(entryKey);
    })
  }

  build() {
    Stack() {
      Drone3DBackground({ scrimColor: '#E6F3F6FA' })
      Column() {
        Column() {
          Row() {
            Column() {
              Text('AERIS')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .letterSpacing(3)
                .fontColor('#0B0F14')
              Text('低空任务调度')
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0B0F14')
                .margin({ top: 6 })
            }
            .alignItems(HorizontalAlign.Start)
            Blank()
            Text('仿真演示')
              .fontSize(12)
              .fontColor('#0B0F14')
              .backgroundColor('#FFFFFF')
              .border({ width: 1, color: '#E7EBF1' })
              .borderRadius(999)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Column() {
            Row() {
              Circle()
                .width(8)
                .height(8)
                .fill('#34C759')
                .margin({ right: 8 })
              Text('运行状态')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
              Blank()
              Text(this.healthText)
                .fontSize(13)
                .fontColor('#5B6573')
            }
            .width('100%')
            if (this.statusNote.length > 0) {
              Text(this.statusNote)
                .width('100%')
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .fontSize(12)
                .fontColor('#5B6573')
                .margin({ top: 8 })
            }
            Row() {
              this.statusChip(this.bg3dEnabled ? '3D 背景：开' : '3D 背景：关', 'background')
            }
            .width('100%')
            .margin({ top: 12 })
          }
          .width('100%')
          .padding(16)
          .margin({ top: 20 })
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7EBF1' })
          .borderRadius(24)
          .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 8 })

        Refresh({ refreshing: $$this.refreshing }) {
          Scroll(this.scroller) {
            Column() {
              this.sectionTitle('功能')
              this.capsule('任务列表', '查看任务', '进入', 'tasks')
              this.capsule('新建任务', '填写起终点', '进入', 'create')
              this.capsule('告警', String(this.alertCount) + ' 条', '查看', 'alerts')
              this.capsule('设置', '连接与背景', '进入', 'settings')
              this.capsule('地图', '街道与卫星', '进入', 'map')
              this.capsule('深圳湾三维', '湾区场景', '进入', 'shenzhen')
            }
            .width('100%')
            .padding({ left: 20, right: 20, bottom: 24 })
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
