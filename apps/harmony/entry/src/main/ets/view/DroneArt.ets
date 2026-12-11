/**
 * 可替换的无人机画面。不使用 WebGL。
 *
 * 主视觉：entry/src/main/resources/rawfile/visual/drone_hero.png
 *   显示区域宽约 387vp、高 220vp。建议透明底 PNG，至少 1161×660（按 3 倍）。
 * 缩略图：entry/src/main/resources/rawfile/visual/drone_thumb.png
 *   圆形，边长由 box 决定（首页和任务列表用 44vp）。建议 132×132。
 *
 * 仓库里这两张目前是 8×8 全透明占位，只为了让 $rawfile 在编译期找得到文件。
 * 解码尺寸仍是 8×8 时画线框。换成更大的正式图后不再画线框，避免透明底透出线框。
 */

interface LoadedPicture {
  width: number;
  height: number;
}

/** 占位图是 8×8。任一方向更大就当成正式图。 */
export function isWireframeStandIn(width: number, height: number): boolean {
  return width <= 8 && height <= 8;
}

@Component
export struct DroneHero {
  @StorageLink('bg3dEnabled') bg3dEnabled: boolean = true;
  @State standIn: boolean = true;

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#CFE4FF', 0.0], ['#F4F9FF', 1.0]]
        })
      if (this.bg3dEnabled && this.standIn) {
        this.quad(148, 100, 36)
      }
      if (this.bg3dEnabled) {
        Image($rawfile('visual/drone_hero.png'))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .onComplete((event: LoadedPicture) => {
            this.standIn = isWireframeStandIn(event.width, event.height);
          })
          .onError(() => {
            this.standIn = true;
          })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  @Builder
  quad(span: number, tall: number, rotor: number) {
    Stack() {
      Column()
        .width(span - rotor)
        .height(6)
        .borderRadius(3)
        .backgroundColor('#C5D8F0')
      Row()
        .width(6)
        .height(tall - rotor)
        .borderRadius(3)
        .backgroundColor('#C5D8F0')
      Stack() {
        this.rotorMark(rotor)
      }
      .width(rotor)
      .height(rotor)
      .position({ x: 0, y: 0 })
      Stack() {
        this.rotorMark(rotor)
      }
      .width(rotor)
      .height(rotor)
      .position({ x: span - rotor, y: 0 })
      Stack() {
        this.rotorMark(rotor)
      }
      .width(rotor)
      .height(rotor)
      .position({ x: 0, y: tall - rotor })
      Stack() {
        this.rotorMark(rotor)
      }
      .width(rotor)
      .height(rotor)
      .position({ x: span - rotor, y: tall - rotor })
      Column()
        .width(46)
        .height(28)
        .borderRadius(14)
        .backgroundColor('#FFFFFF')
        .border({ width: 1.5, color: '#0B0F14' })
    }
    .width(span)
    .height(tall)
  }

  @Builder
  rotorMark(rotor: number) {
    Stack() {
      Circle()
        .width(rotor)
        .height(rotor)
        .fill('#FFFFFF')
        .stroke('#0B0F14')
        .strokeWidth(1.5)
      Circle()
        .width(rotor * 0.22)
        .height(rotor * 0.22)
        .fill('#0B0F14')
    }
    .width(rotor)
    .height(rotor)
  }
}

@Component
export struct DroneThumb {
  @Prop box: number = 44;
  @State standIn: boolean = true;

  build() {
    Stack() {
      Circle()
        .width(this.box)
        .height(this.box)
        .fill('#F3F6FA')
      if (this.standIn) {
        this.mini()
      }
      Image($rawfile('visual/drone_thumb.png'))
        .width(this.box)
        .height(this.box)
        .borderRadius(this.box / 2)
        .objectFit(ImageFit.Cover)
        .onComplete((event: LoadedPicture) => {
          this.standIn = isWireframeStandIn(event.width, event.height);
        })
        .onError(() => {
          this.standIn = true;
        })
    }
    .width(this.box)
    .height(this.box)
    .clip(true)
    .borderRadius(this.box / 2)
  }

  @Builder
  mini() {
    Stack() {
      Column()
        .width(this.box * 0.46)
        .height(2)
        .borderRadius(1)
        .backgroundColor('#8AA4C2')
      Row()
        .width(2)
        .height(this.box * 0.34)
        .borderRadius(1)
        .backgroundColor('#8AA4C2')
      Circle()
        .width(this.box * 0.16)
        .height(this.box * 0.16)
        .fill('#FFFFFF')
        .stroke('#0B0F14')
        .strokeWidth(1)
        .position({ x: this.box * 0.18, y: this.box * 0.30 })
      Circle()
        .width(this.box * 0.16)
        .height(this.box * 0.16)
        .fill('#FFFFFF')
        .stroke('#0B0F14')
        .strokeWidth(1)
        .position({ x: this.box * 0.66, y: this.box * 0.30 })
      Column()
        .width(this.box * 0.22)
        .height(this.box * 0.14)
        .borderRadius(this.box * 0.07)
        .backgroundColor('#FFFFFF')
        .border({ width: 1, color: '#0B0F14' })
    }
    .width(this.box)
    .height(this.box)
  }
}
