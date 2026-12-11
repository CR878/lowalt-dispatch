@Component
export struct LineIcon {
  /** home | tasks | map | settings | task | gear */
  @Prop kind: string = 'home';
  @Prop color: string = '#0B0F14';
  @Prop iconSize: number = 22;

  build() {
    Shape() {
      Path()
        .commands(this.commands())
        .width(this.iconSize)
        .height(this.iconSize)
        .fill('#00000000')
        .stroke(this.color)
        .strokeWidth(1.6)
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .viewPort({ x: 0, y: 0, width: 24, height: 24 })
  }

  private commands(): string {
    if (this.kind === 'tasks') {
      return 'M7 3 H15 L19 7 V21 H7 Z M10 12 H16 M10 16 H16 M15 3 V7 H19';
    }
    if (this.kind === 'map') {
      return 'M4 6 L9 4 L15 6 L20 4 V18 L15 20 L9 18 L4 20 Z M9 4 V18 M15 6 V20';
    }
    if (this.kind === 'settings' || this.kind === 'gear') {
      return 'M12 8 A4 4 0 1 0 12.01 8 M12 3 V5 M12 19 V21 M3 12 H5 M19 12 H21 M5.6 5.6 L7 7 M17 17 L18.4 18.4 M18.4 5.6 L17 7 M7 17 L5.6 18.4';
    }
    if (this.kind === 'task') {
      return 'M8 3 H16 V7 H8 Z M6 7 H18 V21 H6 Z M9 12 H15 M9 16 H15';
    }
    return 'M4 11 L12 4 L20 11 M7 10 V20 H17 V10';
  }
}
