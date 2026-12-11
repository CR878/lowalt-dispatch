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
          Row() {
            Column() {
              Text('深圳湾')
                .width('100%')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0B0F14')
              Text('预渲染仿真播放')
                .width('100%')
                .fontSize(13)
                .fontColor('#5B6573')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text('仿真')
              .fontSize(13)
              .fontColor('#0B0F14')
              .backgroundColor('#E6FF3B')
              .borderRadius(999)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Row({ space: 8 }) {
            Column() {
              Text('画面')
                .fontSize(12)
                .fontColor('#5B6573')
              Text('预渲染')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .padding(12)
            .backgroundColor('#F3F6FA')
            .borderRadius(18)
            .alignItems(HorizontalAlign.Start)
            Column() {
              Text('用途')
                .fontSize(12)
                .fontColor('#5B6573')
              Text('不是测绘')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#0B0F14')
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .padding(12)
            .backgroundColor('#F3F6FA')
            .borderRadius(18)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .margin({ top: 14 })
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
