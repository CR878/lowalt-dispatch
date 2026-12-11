/**
 * 线性图标。不用 Shape/Path 的 viewPort：那套坐标系不会按组件尺寸缩放，
 * 任务和地图会被裁成小黑块，设置的齿痕缩在角落，再叠上一个正常大小的圆。
 * 这里按画布的实际像素来画，四个图标互不重叠。
 */
@Component
export struct LineIcon {
  /** home | tasks | map | settings | gear | agent */
  @Prop kind: string = 'home';
  @Prop color: string = '#0B0F14';
  @Prop iconSize: number = 24;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.context)
      .width(this.iconSize)
      .height(this.iconSize)
      .onReady(() => {
        this.paint(this.iconSize);
      })
      .onAreaChange((_old: Area, area: Area) => {
        const size = lengthPx(area.width);
        if (size > 1) {
          this.paint(size);
        }
      })
  }

  private paint(size: number): void {
    const ctx = this.context;
    ctx.clearRect(0, 0, size, size);
    ctx.strokeStyle = this.color;
    ctx.lineWidth = Math.max(1.6, size * 0.08);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    if (this.kind === 'tasks') {
      this.traceTasks(ctx, size);
    } else if (this.kind === 'map') {
      this.traceMap(ctx, size);
    } else if (this.kind === 'settings' || this.kind === 'gear') {
      this.traceGear(ctx, size);
    } else if (this.kind === 'agent') {
      this.traceAgent(ctx, size);
    } else {
      this.traceHome(ctx, size);
    }
    ctx.stroke();
  }

  private traceHome(ctx: CanvasRenderingContext2D, size: number): void {
    ctx.moveTo(size * 0.18, size * 0.46);
    ctx.lineTo(size * 0.50, size * 0.16);
    ctx.lineTo(size * 0.82, size * 0.46);
    ctx.moveTo(size * 0.30, size * 0.44);
    ctx.lineTo(size * 0.30, size * 0.82);
    ctx.lineTo(size * 0.70, size * 0.82);
    ctx.lineTo(size * 0.70, size * 0.44);
  }

  private traceTasks(ctx: CanvasRenderingContext2D, size: number): void {
    ctx.moveTo(size * 0.30, size * 0.16);
    ctx.lineTo(size * 0.56, size * 0.16);
    ctx.lineTo(size * 0.72, size * 0.32);
    ctx.lineTo(size * 0.72, size * 0.84);
    ctx.lineTo(size * 0.30, size * 0.84);
    ctx.closePath();
    ctx.moveTo(size * 0.56, size * 0.16);
    ctx.lineTo(size * 0.56, size * 0.32);
    ctx.lineTo(size * 0.72, size * 0.32);
    ctx.moveTo(size * 0.40, size * 0.50);
    ctx.lineTo(size * 0.62, size * 0.50);
    ctx.moveTo(size * 0.40, size * 0.64);
    ctx.lineTo(size * 0.62, size * 0.64);
  }

  private traceMap(ctx: CanvasRenderingContext2D, size: number): void {
    ctx.moveTo(size * 0.16, size * 0.30);
    ctx.lineTo(size * 0.38, size * 0.20);
    ctx.lineTo(size * 0.38, size * 0.78);
    ctx.lineTo(size * 0.16, size * 0.70);
    ctx.closePath();
    ctx.moveTo(size * 0.38, size * 0.20);
    ctx.lineTo(size * 0.62, size * 0.30);
    ctx.lineTo(size * 0.62, size * 0.86);
    ctx.lineTo(size * 0.38, size * 0.78);
    ctx.moveTo(size * 0.62, size * 0.30);
    ctx.lineTo(size * 0.84, size * 0.22);
    ctx.lineTo(size * 0.84, size * 0.74);
    ctx.lineTo(size * 0.62, size * 0.86);
  }

  private traceAgent(ctx: CanvasRenderingContext2D, size: number): void {
    ctx.moveTo(size * 0.20, size * 0.22);
    ctx.lineTo(size * 0.80, size * 0.22);
    ctx.lineTo(size * 0.80, size * 0.62);
    ctx.lineTo(size * 0.46, size * 0.62);
    ctx.lineTo(size * 0.30, size * 0.80);
    ctx.lineTo(size * 0.36, size * 0.62);
    ctx.lineTo(size * 0.20, size * 0.62);
    ctx.closePath();
    ctx.moveTo(size * 0.34, size * 0.38);
    ctx.lineTo(size * 0.66, size * 0.38);
    ctx.moveTo(size * 0.34, size * 0.50);
    ctx.lineTo(size * 0.56, size * 0.50);
  }

  private traceGear(ctx: CanvasRenderingContext2D, size: number): void {
    const ys: number[] = [0.28, 0.50, 0.72];
    const xs: number[] = [0.34, 0.68, 0.50];
    for (let i = 0; i < 3; i++) {
      const y = size * ys[i];
      ctx.moveTo(size * 0.18, y);
      ctx.lineTo(size * 0.82, y);
      const knob = size * xs[i];
      ctx.moveTo(knob + size * 0.09, y);
      ctx.arc(knob, y, size * 0.09, 0, Math.PI * 2);
    }
  }
}

function lengthPx(value: Length): number {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value;
  }
  if (typeof value === 'string') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }
  return 1;
}
