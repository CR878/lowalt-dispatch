import { router } from '@kit.ArkUI';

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
    .padding({ left: 8, right: 8, top: 8, bottom: 10 })
    .backgroundColor('#FFFFFF')
    .border({ width: { top: 1 }, color: '#E7EBF1' })
  }

  @Builder
  item(key: string, label: string, url: string) {
    Column() {
      Text(this.mark(key))
        .fontSize(14)
        .fontColor('#0B0F14')
        .width(36)
        .height(36)
        .textAlign(TextAlign.Center)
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
      if (this.current === key) {
        return;
      }
      const before = router.getLength();
      router.back({ url: url });
      if (router.getLength() === before) {
        router.pushUrl({ url: url });
      }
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

  private mark(key: string): string {
    if (key === 'home') {
      return '首';
    }
    if (key === 'tasks') {
      return '单';
    }
    if (key === 'map') {
      return '图';
    }
    return '设';
  }
}
