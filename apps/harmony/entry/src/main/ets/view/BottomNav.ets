import { router } from '@kit.ArkUI';
import { LineIcon } from './LineIcon';

@Component
export struct BottomNav {
  @Prop current: string = 'home';

  build() {
    Row() {
      this.item('home', '首页', 'pages/Index')
      this.item('tasks', '任务', 'pages/TaskListPage')
      this.item('map', '地图', 'pages/MapPage')
      this.item('settings', '设置', 'pages/SettingsPage')
    }
    .width('100%')
    .height(64)
    .padding({ left: 6, right: 6 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7EBF1' })
    .borderRadius(24)
    .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
    .margin({ left: 16, right: 16, bottom: 12, top: 8 })
  }

  @Builder
  item(key: string, label: string, url: string) {
    Column() {
      Column() {
        LineIcon({ kind: key, color: '#0B0F14', iconSize: 20 })
      }
      .width(36)
      .height(36)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .borderRadius(12)
      .backgroundColor(this.current === key ? '#E6FF3B' : '#00000000')
      Text(label)
        .fontSize(11)
        .fontColor(this.current === key ? '#0B0F14' : '#5B6573')
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .height(64)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.open(key, url);
    })
    .stateStyles({
      pressed: {
        .opacity(0.72)
      },
      normal: {
        .opacity(1)
      }
    })
  }

  private open(key: string, url: string): void {
    if (this.current === key) {
      return;
    }
    const before = router.getLength();
    router.back({ url: url });
    if (router.getLength() === before) {
      router.pushUrl({ url: url });
    }
  }
}
