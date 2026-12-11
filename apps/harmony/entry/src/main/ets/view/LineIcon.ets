@Component
export struct LineIcon {
  /** home | tasks | map | settings | gear | scene | alert */
  @Prop kind: string = 'home';
  @Prop color: string = '#0B0F14';
  /** 画出来的边长，单位 vp。路径本身画在 24×24 里，再缩放到这个尺寸。 */
  @Prop iconSize: number = 24;

  build() {
    if (this.kind === 'settings' || this.kind === 'gear') {
      this.gear()
    } else {
      this.strokeIcon()
    }
  }

  @Builder
  strokeIcon() {
    Shape() {
      Path()
        .width(24)
        .height(24)
        .commands(this.commands())
        .fill('#00000000')
        .stroke(this.color)
        .strokeWidth(2)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .viewPort({ x: 0, y: 0, width: 24, height: 24 })
  }

  @Builder
  gear() {
    Stack() {
      Circle()
        .width(this.iconSize * 0.42)
        .height(this.iconSize * 0.42)
        .fill('#00000000')
        .stroke(this.color)
        .strokeWidth(1.8)
      Shape() {
        Path()
          .width(24)
          .height(24)
          .commands('M12 2.4 V6.2 M12 17.8 V21.6 M2.4 12 H6.2 M17.8 12 H21.6 M5.2 5.2 L7.8 7.8 M16.2 16.2 L18.8 18.8 M18.8 5.2 L16.2 7.8 M7.8 16.2 L5.2 18.8')
          .fill('#00000000')
          .stroke(this.color)
          .strokeWidth(2)
          .strokeLineCap(LineCapStyle.Round)
      }
      .width(this.iconSize)
      .height(this.iconSize)
      .viewPort({ x: 0, y: 0, width: 24, height: 24 })
    }
    .width(this.iconSize)
    .height(this.iconSize)
  }

  private commands(): string {
    if (this.kind === 'tasks') {
      return 'M7 3 H15 L19 7 V21 H7 Z M10 11 H16 M10 15 H16 M15 3 V7 H19';
    }
    if (this.kind === 'map') {
      return 'M4 6 L9 4 L15 6 L20 4 V18 L15 20 L9 18 L4 20 Z M9 4 V18 M15 6 V20';
    }
    if (this.kind === 'scene') {
      return 'M4 16 L12 6 L20 16 M8 16 V20 H16 V16';
    }
    if (this.kind === 'alert') {
      return 'M12 4 V6 M7 10 H17 V15 L19 17 H5 L7 15 V10 M10 19 H14';
    }
    return 'M4 11 L12 4 L20 11 M7 11 V20 H17 V11';
  }
}
