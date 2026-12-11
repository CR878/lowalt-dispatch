import { AlertStore } from '../client/AlertStore';
import { LocalAlert } from '../model/types';
import { isWireframeStandIn } from '../view/DroneArt';
import { PageBackdrop } from '../view/PageBackdrop';
import { TopBar } from '../view/TopBar';

interface LoadedPicture {
  width: number;
  height: number;
}

@Entry
@Component
struct AlertsPage {
  @State alerts: LocalAlert[] = [];
  @State refreshing: boolean = false;
  @State standIn: boolean = true;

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
      PageBackdrop()
      Column() {
        TopBar({ title: '', showBack: true })
        Column() {
          Text('告警')
            .width('100%')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0B0F14')
          Text(this.alerts.length === 0 ? '当前没有告警' : String(this.alerts.length) + ' 条记录')
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 4 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 8, bottom: 12 })
        .alignItems(HorizontalAlign.Start)
        if (this.alerts.length === 0) {
          Column() {
            Column() {
            Stack() {
              if (this.standIn) {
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
              }
              // rawfile/visual/empty_alerts.png：8×8 占位时显示线框，更大的正式图不再画线框。
              Image($rawfile('visual/empty_alerts.png'))
                .width(200)
                .height(200)
                .objectFit(ImageFit.Contain)
                .onComplete((event: LoadedPicture) => {
                  this.standIn = isWireframeStandIn(event.width, event.height);
                })
                .onError(() => {
                  this.standIn = true;
                })
            }
            .width(200)
            .height(200)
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
            .width('86%')
            .padding(20)
            .backgroundColor('#FFFFFF')
            .border({ width: 1, color: '#E7EBF1' })
            .borderRadius(24)
            .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 12 }) {
            ListItem() {
              Text('记录')
                .width('100%')
                .fontSize(13)
                .fontColor('#5B6573')
            }
            ForEach(this.alerts, (alert: LocalAlert) => {
              ListItem() {
                Column() {
                  Row() {
                    Text(alert.title)
                      .layoutWeight(1)
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(alert.kind === 'plan_not_found' || alert.kind === 'snapshot_stale' ? '#B54708' : '#B42318')
                    Text(showWhen(alert.at))
                      .fontSize(12)
                      .fontColor('#5B6573')
                      .margin({ left: 8 })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                  Text(alert.scope)
                    .width('100%')
                    .fontSize(12)
                    .fontColor('#5B6573')
                    .margin({ top: 12 })
                    .padding({ top: 12 })
                    .border({ width: { top: 1 }, color: '#E7EBF1' })
                  Text(alert.detail)
                    .width('100%')
                    .fontSize(14)
                    .fontColor('#0B0F14')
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
