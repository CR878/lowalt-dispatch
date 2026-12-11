import { AlertStore } from '../client/AlertStore';
import { LocalAlert } from '../model/types';
import { TopBar } from '../view/TopBar';

@Entry
@Component
struct AlertsPage {
  @State alerts: LocalAlert[] = [];
  @State refreshing: boolean = false;
  /** rawfile/visual/empty_alerts.png，建议 480×360，透明底。没有文件时显示线框占位。 */
  @State emptyArt: boolean = false;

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
    Column() {
        TopBar({ title: '告警', showBack: true })
        if (this.alerts.length === 0) {
          Column() {
            Stack() {
              Circle()
                .width(72)
                .height(72)
                .fill('#FFFFFF')
                .stroke('#E7EBF1')
                .strokeWidth(1)
              Text('!')
                .fontSize(28)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
              Image($rawfile('visual/empty_alerts.png'))
                .width(160)
                .height(120)
                .objectFit(ImageFit.Contain)
                .opacity(this.emptyArt ? 1 : 0)
                .onComplete(() => {
                  this.emptyArt = true;
                })
                .onError(() => {
                  this.emptyArt = false;
                })
            }
            .width(160)
            .height(120)
            .clip(true)
            Text('还没有告警。')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0B0F14')
              .margin({ top: 16 })
            Text('新的告警会出现在这里。')
              .fontSize(13)
              .fontColor('#5B6573')
              .margin({ top: 6 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 10 }) {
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
          .padding({ left: 16, right: 16, top: 16, bottom: 28 })
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshing = true;
          this.reload();
        })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F3F6FA')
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
