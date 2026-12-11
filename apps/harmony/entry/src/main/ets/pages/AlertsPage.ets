import { AlertStore } from '../client/AlertStore';
import { LocalAlert } from '../model/types';
import { Drone3DBackground } from '../view/Drone3DBackground';
import { TopBar } from '../view/TopBar';

@Entry
@Component
struct AlertsPage {
  @State alerts: LocalAlert[] = [];
  @State refreshing: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  onPageShow(): void {
    this.reload();
  }

  private reload(): void {
    this.alerts = AlertStore.list();
    this.refreshing = false;
  }

  build() {
    Stack() {
      Drone3DBackground({ scrimColor: '#E6F3F6FA' })
      Column() {
        TopBar({ title: '告警', showBack: true })
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 10 }) {
            if (this.alerts.length === 0) {
              ListItem() {
                Text('还没有告警。')
                  .fontSize(14)
                  .fontColor('#5B6573')
                  .padding(12)
              }
            }
            ForEach(this.alerts, (alert: LocalAlert) => {
              ListItem() {
                Column() {
                  Text(alert.title)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(alert.kind === 'plan_not_found' || alert.kind === 'snapshot_stale' ? '#B54708' : '#B42318')
                  Text(showWhen(alert.at))
                    .fontSize(12)
                    .fontColor('#5B6573')
                    .margin({ top: 4 })
                  Text(alert.scope)
                    .fontSize(12)
                    .fontColor('#5B6573')
                    .margin({ top: 2 })
                  Text(alert.detail)
                    .fontSize(13)
                    .margin({ top: 6 })
                }
                .width('100%')
                .padding(14)
                .backgroundColor('#FFFFFF')
                .border({ width: 1, color: '#E7EBF1' })
                .borderRadius(24)
                .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
                .alignItems(HorizontalAlign.Start)
              }
            }, (alert: LocalAlert) => alert.id)
          }
          .width('100%')
          .height('100%')
          .padding(16)
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshing = true;
          this.reload();
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}

function showWhen(value: string): string {
  const parsed = Date.parse(value);
  if (!Number.isFinite(parsed)) {
    return '';
  }
  const date = new Date(parsed);
  return String(date.getMonth() + 1) + '月' + String(date.getDate()) + '日 ' +
    twoDigits(date.getHours()) + ':' + twoDigits(date.getMinutes());
}

function twoDigits(value: number): string {
  return value < 10 ? '0' + String(value) : String(value);
}
