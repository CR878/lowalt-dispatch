/**
 * 浅色页面底纹。图在 rawfile/visual/page_bg.jpg，本身已经很淡。
 * 只铺在白底页面上，不铺到地图底图、深圳湾场景和示意画布。
 */
@Component
export struct PageBackdrop {
  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#F3F6FA')
      Image($rawfile('visual/page_bg.jpg'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
    }
    .width('100%')
    .height('100%')
  }
}
