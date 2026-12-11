import { ShenzhenSceneView } from '../view/ShenzhenSceneView';
import { TopBar } from '../view/TopBar';

@Entry
@Component
struct ShenzhenPage {
  build() {
    Stack({ alignContent: Alignment.Top }) {
      ShenzhenSceneView()

      Column() {
        TopBar({
          title: '深圳湾三维',
          showBack: true,
          showBackgroundToggle: false,
          showMapTools: false
        })
        Blank()
          .layoutWeight(1)
        Column() {
          Text('离线场景')
            .fontSize(12)
            .fontColor('#5B6573')
            .backgroundColor('#F3F6FA')
            .borderRadius(999)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          Text('湾区场景')
            .width('100%')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0B0F14')
            .margin({ top: 10 })
          Text('离线三维，不是测绘地图。')
            .width('100%')
            .fontSize(13)
            .fontColor('#5B6573')
            .margin({ top: 4 })
        }
        .width('100%')
        .padding(20)
        .margin({ left: 16, right: 16, bottom: 20 })
        .backgroundColor('#FFFFFF')
        .border({ width: 1, color: '#E7EBF1' })
        .borderRadius(24)
        .shadow({ radius: 28, color: '#120B0F14', offsetX: 0, offsetY: 10 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }
}
