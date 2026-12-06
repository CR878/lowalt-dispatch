const mapWidth = 1000;
const mapHeight = 420;
const cyan = "#8deee2";
const amber = "#ffcf83";

type Point = readonly [number, number];

const origin: Point = [172, 298];
const destination: Point = [827, 131];
const route: Point[] = [
  origin,
  [244, 254],
  [320, 264],
  [394, 220],
  [479, 210],
  [557, 177],
  [663, 187],
  [746, 119],
  destination,
];
const diversion: Point = [380, 327];
const diversionRoute: Point[] = [[394, 220], [347, 288], diversion];
const shortcut: Point[] = [origin, [524, 124], destination];
const avoidanceArea: Point[] = [
  [480, 96],
  [544, 88],
  [588, 135],
  [571, 170],
  [496, 160],
];
const districts = [
  [36, 25, 375, 138],
  [40, 180, 286, 220],
  [328, 274, 115, 130],
  [531, 23, 427, 126],
  [658, 165, 300, 213],
  [536, 278, 103, 126],
];

const segmentLengths = route
  .slice(1)
  .map(([x, y], index) => Math.hypot(x - route[index][0], y - route[index][1]));
const routeLength = segmentLengths.reduce((total, length) => total + length, 0);

function routePoints(fraction: number) {
  let remaining = fraction * routeLength;
  const points = [origin];
  for (const [index, length] of segmentLengths.entries()) {
    const from = route[index];
    const to = route[index + 1];
    if (remaining <= length) {
      const ratio = remaining / length;
      points.push([
        from[0] + (to[0] - from[0]) * ratio,
        from[1] + (to[1] - from[1]) * ratio,
      ]);
      break;
    }
    remaining -= length;
    points.push(to);
  }
  return points;
}

function trace(ctx: CanvasRenderingContext2D, points: Point[]) {
  ctx.beginPath();
  ctx.moveTo(...points[0]);
  for (const point of points.slice(1)) ctx.lineTo(...point);
}

function circle(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  radius: number,
) {
  ctx.beginPath();
  ctx.arc(x, y, radius, 0, Math.PI * 2);
}

function river(ctx: CanvasRenderingContext2D) {
  ctx.beginPath();
  ctx.moveTo(368, -55);
  ctx.bezierCurveTo(524, 112, 390, 106, 461, 217);
  ctx.bezierCurveTo(560, 354, 384, 350, 516, 480);
}

function drawMap(ctx: CanvasRenderingContext2D) {
  const base = ctx.createLinearGradient(0, 0, mapWidth, mapHeight);
  base.addColorStop(0, "#26353b");
  base.addColorStop(0.55, "#1f2b32");
  base.addColorStop(1, "#142129");
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, mapWidth, mapHeight);

  const roads: Point[][] = [
    [
      [-20, 170],
      [280, 170],
      [326, 201],
      [362, 252],
      [364, 420],
    ],
    [
      [-20, 268],
      [164, 267],
      [302, 284],
      [363, 316],
      [430, 334],
    ],
    [
      [31, -20],
      [34, 230],
      [56, 446],
    ],
    [
      [112, -20],
      [122, 129],
      [133, 197],
      [133, 445],
    ],
    [
      [636, -20],
      [636, 180],
      [687, 214],
      [815, 214],
      [1010, 250],
    ],
    [
      [493, 158],
      [677, 157],
      [705, 131],
      [1015, 129],
    ],
    [
      [650, 257],
      [788, 254],
      [851, 275],
      [1012, 274],
    ],
    [
      [919, -12],
      [924, 137],
      [885, 205],
      [890, 428],
    ],
  ];
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  for (const [left, top, width, height] of districts) {
    for (let x = left; x + 27 < left + width; x += 37) {
      for (let y = top; y + 21 < top + height; y += 32) {
        const pattern = (x * 29 + y * 13) % 19;
        const buildingWidth = 12 + pattern;
        const buildingHeight = 13 + ((pattern * 2) % 10);
        ctx.fillStyle = pattern < 5 ? "#35494b" : "#35434a";
        ctx.fillRect(x - 3, y - 3, 33, 27);
        if (pattern < 5) {
          ctx.save();
          ctx.strokeStyle = "#789a7d49";
          ctx.lineWidth = 0.8;
          for (const offset of [0, 6, 13]) {
            circle(ctx, x + 6 + offset, y + 8 + offset * 0.2, 3.7);
            ctx.stroke();
          }
          ctx.restore();
          continue;
        }
        const offset = 2 + (pattern % 4);
        const leftRoof = x + (pattern % 3);
        const rightRoof = leftRoof + buildingWidth;
        const topRoof = y + (pattern % 2);
        const bottomRoof = topRoof + buildingHeight - 3;
        ctx.fillStyle = "#111c24a0";
        ctx.fillRect(
          leftRoof + offset,
          topRoof + offset + 1,
          buildingWidth,
          buildingHeight,
        );
        panel(
          ctx,
          [
            [leftRoof, bottomRoof],
            [rightRoof, bottomRoof],
            [rightRoof + offset, bottomRoof + offset],
            [leftRoof + offset, bottomRoof + offset],
          ],
          "#1e2b32",
        );
        panel(
          ctx,
          [
            [rightRoof, topRoof],
            [rightRoof + offset, topRoof + offset],
            [rightRoof + offset, bottomRoof + offset],
            [rightRoof, bottomRoof],
          ],
          "#223039",
        );
        const roofTone =
          pattern > 14 ? "#526269" : pattern > 8 ? "#485860" : "#3e525a";
        ctx.fillStyle = roofTone;
        ctx.fillRect(leftRoof, topRoof, buildingWidth, bottomRoof - topRoof);
        ctx.fillStyle = "#7b8e8f85";
        ctx.fillRect(leftRoof, topRoof, buildingWidth, 1);
        if (pattern > 11) {
          ctx.fillStyle = "#26363d";
          ctx.fillRect(leftRoof + 4, topRoof + 4, buildingWidth * 0.42, 3);
        }
      }
    }
  }
  for (const road of roads) {
    line(ctx, road, "#1c292fbb", 8);
    line(ctx, road, "#728489a4", 0.8, [7, 7]);
  }

  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  river(ctx);
  ctx.strokeStyle = "#18242d";
  ctx.lineWidth = 93;
  ctx.stroke();
  river(ctx);
  ctx.strokeStyle = "#304351";
  ctx.lineWidth = 76;
  ctx.stroke();
  river(ctx);
  const water = ctx.createLinearGradient(370, 0, 540, 0);
  water.addColorStop(0, "#26434d");
  water.addColorStop(0.5, "#1d3945");
  water.addColorStop(1, "#29444d");
  ctx.strokeStyle = water;
  ctx.lineWidth = 72;
  ctx.stroke();

  for (const offset of [-22, -9, 10, 24]) {
    ctx.save();
    ctx.translate(offset, 0);
    river(ctx);
    ctx.strokeStyle = "#79a8ac3f";
    ctx.lineWidth = 0.8;
    ctx.setLineDash([6 + (offset % 3), 8, 14, 10]);
    ctx.stroke();
    ctx.restore();
  }

  for (const [y, from, to] of [
    [111, 416, 511],
    [327, 435, 528],
  ]) {
    const bridge: Point[] = [
      [from, y + 8],
      [to, y - 8],
    ];
    line(
      ctx,
      bridge.map(([x, bridgeY]): Point => [x, bridgeY + 3]),
      "#14242cbb",
      12,
    );
    line(ctx, bridge, "#58666a", 9);
    line(ctx, bridge, "#b5c3b986", 1, [4, 3]);
  }

  const edge = ctx.createRadialGradient(500, 195, 140, 500, 195, 570);
  edge.addColorStop(0, "#0b151900");
  edge.addColorStop(1, "#0b141aa2");
  ctx.fillStyle = edge;
  ctx.fillRect(0, 0, mapWidth, mapHeight);
}

function paintStation(
  ctx: CanvasRenderingContext2D,
  [x, y]: Point,
  active: boolean,
) {
  circle(ctx, x, y, 16);
  ctx.fillStyle = active ? "#8deee22d" : "#9ba9b320";
  ctx.fill();
  ctx.strokeStyle = active ? "#8deee283" : "#a1b1bd72";
  ctx.lineWidth = 1;
  ctx.stroke();
  circle(ctx, x, y, 5);
  ctx.fillStyle = active ? cyan : "#9aacb9";
  ctx.fill();
}

function paintParcel(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  size: number,
) {
  ctx.save();
  ctx.translate(x, y);
  ctx.fillStyle = amber;
  ctx.strokeStyle = "#35291d";
  ctx.beginPath();
  ctx.roundRect(-size / 2, -size / 2, size, size, 2.5);
  ctx.fill();
  ctx.stroke();
  trace(ctx, [
    [0, -size / 2],
    [0, 0],
  ]);
  ctx.stroke();
  ctx.restore();
}

function paintAircraft(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  parcelOnboard: boolean,
) {
  ctx.save();
  ctx.translate(x, y);
  ctx.shadowBlur = 23;
  ctx.shadowColor = "#8deee283";
  circle(ctx, 0, 0, 23);
  ctx.fillStyle = "#142a32";
  ctx.fill();
  ctx.shadowBlur = 0;
  ctx.strokeStyle = cyan;
  ctx.lineWidth = 1.4;
  ctx.stroke();
  trace(ctx, [
    [-10, -8],
    [10, 8],
  ]);
  ctx.stroke();
  trace(ctx, [
    [10, -8],
    [-10, 8],
  ]);
  ctx.stroke();
  for (const [rotorX, rotorY] of [
    [-10, -8],
    [10, -8],
    [-10, 8],
    [10, 8],
  ]) {
    circle(ctx, rotorX, rotorY, 4.4);
    ctx.fillStyle = "#162d34";
    ctx.fill();
    ctx.stroke();
  }
  circle(ctx, 0, 0, 3.5);
  ctx.fillStyle = "#e8fffa";
  ctx.fill();
  if (parcelOnboard) paintParcel(ctx, 15, 15, 12);
  ctx.restore();
}

const clamp = (value: number) => Math.max(0, Math.min(1, value));
const smooth = (value: number) => value * value * (3 - 2 * value);
const span = (value: number, from: number, to: number) =>
  smooth(clamp((value - from) / (to - from)));

function line(
  context: CanvasRenderingContext2D,
  points: Point[],
  color: string,
  width: number,
  dash: number[] = [],
) {
  trace(context, points);
  context.strokeStyle = color;
  context.lineWidth = width;
  context.setLineDash(dash);
  context.stroke();
  context.setLineDash([]);
}

function pill(
  ctx: CanvasRenderingContext2D,
  text: string,
  x: number,
  y: number,
  color: string,
  align: "left" | "right" | "center" = "center",
) {
  ctx.save();
  ctx.font = `600 12px "Microsoft YaHei", "PingFang SC", sans-serif`;
  const width = ctx.measureText(text).width + 18;
  const left =
    align === "left" ? x : align === "right" ? x - width : x - width / 2;
  ctx.beginPath();
  ctx.roundRect(left, y - 12, width, 24, 8);
  ctx.fillStyle = "#101a24ec";
  ctx.fill();
  ctx.strokeStyle = "#809aab68";
  ctx.lineWidth = 1;
  ctx.stroke();
  ctx.fillStyle = color;
  ctx.textBaseline = "middle";
  ctx.fillText(text, left + 9, y);
  ctx.restore();
}

function panel(
  ctx: CanvasRenderingContext2D,
  corners: Point[],
  fill: string | CanvasGradient,
  stroke?: string,
  width = 1,
) {
  trace(ctx, corners);
  ctx.closePath();
  ctx.fillStyle = fill;
  ctx.fill();
  if (stroke) {
    ctx.strokeStyle = stroke;
    ctx.lineWidth = width;
    ctx.stroke();
  }
}

function drawBox(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  size: number,
) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(size / 64, size / 64);
  const front = ctx.createLinearGradient(-30, -15, 13, 23);
  front.addColorStop(0, "#e9ab58");
  front.addColorStop(0.42, "#bf773b");
  front.addColorStop(1, "#97542e");
  panel(
    ctx,
    [
      [-33, -14],
      [5, -4],
      [5, 21],
      [-29, 11],
    ],
    front,
    "#392719",
  );
  panel(
    ctx,
    [
      [5, -4],
      [30, -16],
      [27, 9],
      [5, 21],
    ],
    "#74472e",
    "#463022",
  );
  panel(
    ctx,
    [
      [-33, -14],
      [-10, -25],
      [30, -16],
      [5, -4],
    ],
    "#f4bf70",
    "#a06538",
  );
  panel(
    ctx,
    [
      [-33, -14],
      [5, -4],
      [30, -16],
      [29, -11],
      [5, 2],
      [-32, -8],
    ],
    "#b97540",
    "#965930",
  );
  for (const grip of [-25, -19, -13, -7]) {
    line(
      ctx,
      [
        [grip, -3 + (grip + 25) * 0.23],
        [grip + 1, 9 + (grip + 25) * 0.23],
      ],
      "#6b3d2b70",
      1.6,
    );
  }
  line(
    ctx,
    [
      [-23, -18],
      [-12, -15],
      [-5, -18],
      [-15, -21],
    ],
    "#583d2b",
    2.5,
  );
  line(
    ctx,
    [
      [-10, -5],
      [-10, 0],
    ],
    "#fce09d",
    3.5,
  );
  line(
    ctx,
    [
      [16, -7],
      [16, -2],
    ],
    "#d19152",
    3.5,
  );
  panel(
    ctx,
    [
      [-10, 1],
      [2, 4],
      [2, 15],
      [-10, 12],
    ],
    "#ececdd",
  );
  line(
    ctx,
    [
      [-4, 4],
      [-4, 12],
    ],
    "#98433d",
    2.4,
  );
  line(
    ctx,
    [
      [-7, 7.3],
      [-1, 9],
    ],
    "#98433d",
    2.4,
  );
  ctx.restore();
}

function drawPlatform(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  rx: number,
  ry: number,
  arriving: boolean,
  lift: number,
) {
  ctx.save();
  ctx.translate(x, y);
  const ellipse = (atY: number, horizontal: number, vertical: number) => {
    ctx.beginPath();
    ctx.ellipse(0, atY, horizontal, vertical, 0, 0, 2 * Math.PI);
  };
  ctx.shadowColor = "#000b";
  ctx.shadowBlur = 25;
  ctx.shadowOffsetY = 9;
  ellipse(ry * 0.13, rx * 1.006, ry);
  ctx.fillStyle = "#091116";
  ctx.fill();
  ctx.shadowBlur = ctx.shadowOffsetY = 0;

  const deck = ctx.createLinearGradient(-rx * 0.6, -ry, rx * 0.76, ry);
  deck.addColorStop(0, "#415357");
  deck.addColorStop(0.47, "#273940");
  deck.addColorStop(1, "#17262e");
  ellipse(0, rx, ry);
  ctx.fillStyle = deck;
  ctx.fill();
  ctx.strokeStyle = "#91ada68a";
  ctx.lineWidth = 1;
  ctx.stroke();
  ellipse(0, rx * 0.91, ry * 0.87);
  ctx.strokeStyle = "#9db7b347";
  ctx.stroke();
  ellipse(0, rx * 0.7, ry * 0.61);
  ctx.setLineDash([7, 6]);
  ctx.strokeStyle = "#b3d7cb7a";
  ctx.stroke();
  ctx.setLineDash([]);

  const accent = arriving ? cyan : "#ffcc86";
  for (let index = 0; index < 14; index++) {
    const angle = (index / 14) * Math.PI * 2;
    const xs = Math.cos(angle);
    const ys = Math.sin(angle);
    const bright = index % 3 === 0;
    ctx.shadowColor = bright ? accent : "transparent";
    ctx.shadowBlur = bright ? 7 : 0;
    line(
      ctx,
      [
        [xs * rx * 0.91, ys * ry * 0.868],
        [xs * rx * 0.977, ys * ry * 0.962],
      ],
      bright ? accent : "#8da7a597",
      bright ? 2.3 : 1,
    );
  }
  ctx.shadowBlur = 0;

  ctx.beginPath();
  ctx.ellipse(0, 0, rx * 0.985, ry * 0.96, 0, Math.PI * 0.15, Math.PI * 0.85);
  ctx.strokeStyle = "#b3c9c66e";
  ctx.lineWidth = 1.4;
  ctx.stroke();

  ctx.save();
  ctx.scale(1, ry / rx);
  ctx.fillStyle = "#accec347";
  ctx.font = `650 ${Math.max(20, rx * 0.43)}px "JetBrains Mono Variable", Consolas, monospace`;
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("H", 0, 17);
  ctx.restore();

  ctx.save();
  ctx.scale(1, (ry * 0.65) / (rx * 0.64));
  const shadow = ctx.createRadialGradient(0, 1, 0, 0, 1, rx * 0.65);
  shadow.addColorStop(0, lift > 0.65 ? "#06101455" : "#061014ca");
  shadow.addColorStop(1, "#06101400");
  ctx.fillStyle = shadow;
  ctx.fillRect(-rx * 0.65, -rx * 0.65, rx * 1.3, rx * 1.3);
  ctx.restore();
  ctx.restore();
}

// Poster coordinates follow the exposed front wall of the existing CR30 model.
// The hatch animates in that wall's plane and is masked by its outer frame.
function paintCargoBay(
  ctx: CanvasRenderingContext2D,
  anchorX: number,
  anchorY: number,
  scale: number,
  opening: number,
  locked: boolean,
  cargo: number,
) {
  ctx.save();
  ctx.translate(anchorX, anchorY);
  ctx.scale(scale, scale);
  ctx.transform(1, 0.27, 0, 1, 0, 0);

  const frame = ctx.createLinearGradient(0, 0, 88, 72);
  frame.addColorStop(0, "#697575");
  frame.addColorStop(0.44, "#434d51");
  frame.addColorStop(1, "#252c31");
  panel(
    ctx,
    [
      [0, 0],
      [107, 0],
      [117, 65],
      [4, 64],
    ],
    frame,
    "#8d9a9a",
    2,
  );
  panel(
    ctx,
    [
      [9, 8],
      [100, 8],
      [107, 59],
      [13, 57],
    ],
    "#101518",
    "#252d30",
    3,
  );

  ctx.save();
  trace(ctx, [
    [10, 10],
    [98, 10],
    [105, 57],
    [15, 56],
  ]);
  ctx.closePath();
  ctx.clip();
  const interior = ctx.createLinearGradient(0, 11, 22, 60);
  interior.addColorStop(0, "#080b0d");
  interior.addColorStop(1, "#1a2829");
  panel(
    ctx,
    [
      [8, 6],
      [106, 6],
      [110, 62],
      [13, 61],
    ],
    interior,
  );
  panel(
    ctx,
    [
      [11, 13],
      [31, 19],
      [32, 43],
      [16, 55],
    ],
    "#333f42",
  );
  panel(
    ctx,
    [
      [95, 11],
      [82, 20],
      [85, 46],
      [105, 58],
    ],
    "#293437",
  );
  panel(
    ctx,
    [
      [32, 42],
      [85, 42],
      [106, 58],
      [15, 56],
    ],
    "#3c4e4c",
  );
  for (const x of [32, 51, 68, 86]) {
    line(
      ctx,
      [
        [x, 43],
        [x + (x - 53) * 0.33, 58],
      ],
      "#96c2a856",
      2,
    );
  }
  ctx.save();
  ctx.globalAlpha *= cargo;
  drawBox(ctx, 60, 41, 49);
  ctx.restore();
  ctx.restore();

  const closed = 1 - opening;
  if (closed > 0.035) {
    ctx.save();
    ctx.transform(1, -opening * 0.08, -opening * 0.23, closed, 0, 0);
    const door = ctx.createLinearGradient(0, 50, 93, 0);
    door.addColorStop(0, "#333a3e");
    door.addColorStop(1, "#60696b");
    panel(
      ctx,
      [
        [9, 8],
        [100, 8],
        [108, 58],
        [13, 57],
      ],
      door,
      "#172024",
      2.7,
    );
    panel(
      ctx,
      [
        [19, 14],
        [91, 14],
        [97, 51],
        [23, 50],
      ],
      "#50595b",
      "#81898857",
      1.5,
    );
    line(
      ctx,
      [
        [22, 19],
        [85, 19],
      ],
      "#9ca4a35e",
      1.5,
    );
    line(
      ctx,
      [
        [25, 45],
        [93, 45],
      ],
      "#272e31ac",
      2,
    );
    panel(
      ctx,
      [
        [48, 42],
        [69, 42],
        [71, 50],
        [48, 50],
      ],
      "#2a2d30",
      "#8b969775",
    );
    ctx.fillStyle = locked ? cyan : amber;
    ctx.shadowColor = ctx.fillStyle;
    ctx.shadowBlur = 9;
    ctx.fillRect(53, 44, 11, 2.6);
    ctx.restore();
  }

  // The folded gate is still visible from below when the loading bay is open.
  if (opening > 0.08) {
    ctx.save();
    ctx.globalAlpha *= clamp(opening * 1.3);
    panel(
      ctx,
      [
        [12, 56],
        [105, 57],
        [99, 62 + 17 * opening],
        [3, 61 + 13 * opening],
      ],
      "#414e50",
      "#8a9799",
      1.4,
    );
    for (const turn of [6, 11, 16]) {
      line(
        ctx,
        [
          [14 - turn * opening * 0.3, 56 + turn * opening],
          [97 - turn * opening * 0.25, 57 + turn * opening],
        ],
        "#848e8e69",
        1.4,
      );
    }
    ctx.restore();
  }

  for (const [boltX, boltY] of [
    [6, 4],
    [104, 4],
    [9, 60],
    [110, 61],
  ]) {
    circle(ctx, boltX, boltY, 2.3);
    ctx.fillStyle = "#a6afae";
    ctx.fill();
    line(
      ctx,
      [
        [boltX - 1.2, boltY],
        [boltX + 1.2, boltY],
      ],
      "#43494a",
      1,
    );
  }
  ctx.restore();
}

function drawCloseup(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  progress: number,
  arriving: boolean,
  poster: HTMLImageElement,
) {
  const focus = arriving ? span(progress, 0.8, 0.91) : span(progress, 0, 0.12);
  const narrow = width < 600;
  const center = width * (narrow ? 0.48 : 0.5);
  const platform = height * 0.81;
  const backdrop = ctx.createRadialGradient(
    center,
    height * 0.4,
    8,
    center,
    height * 0.4,
    width * 0.78,
  );
  backdrop.addColorStop(0, "#465658");
  backdrop.addColorStop(0.5, "#223138");
  backdrop.addColorStop(1, "#11191f");
  ctx.fillStyle = backdrop;
  ctx.fillRect(0, 0, width, height);

  const floor = ctx.createLinearGradient(0, height * 0.62, 0, height);
  floor.addColorStop(0, "#15232a00");
  floor.addColorStop(1, "#101c22e8");
  ctx.fillStyle = floor;
  ctx.fillRect(0, height * 0.62, width, height * 0.38);
  for (let index = -4; index <= 4; index++) {
    const offset = (width * index) / 6;
    line(
      ctx,
      [
        [center + offset * 0.34, height * 0.62],
        [center + offset, height],
      ],
      "#b8ccca19",
      1,
    );
  }
  for (let index = 0; index < 6; index++) {
    const y = height * (0.62 + (index / 5) ** 2 * 0.38);
    line(
      ctx,
      [
        [0, y],
        [width, y],
      ],
      "#b8ccca1c",
      1,
    );
  }

  const lift = arriving
    ? 1 - span(progress, 0.835, 0.925)
    : span(progress, 0.147, 0.23);
  const loading = span(progress, 0.043, 0.115);
  const unloading = span(progress, 0.923, 0.985);
  const opening = arriving
    ? span(progress, 0.905, 0.938) * (1 - span(progress, 0.978, 0.998))
    : span(progress, 0.008, 0.048) * (1 - span(progress, 0.105, 0.148));
  const lock = arriving
    ? 1 - span(progress, 0.908, 0.938) + span(progress, 0.978, 0.998)
    : span(progress, 0.12, 0.145);
  const modelWidth =
    Math.min(width * (narrow ? 0.94 : 0.76), height * 1.54) *
    (0.99 + 0.055 * focus);
  const modelScale = modelWidth / 1092;
  const modelHeight = modelScale * 571;
  const modelLeft = center - modelWidth / 2;
  const bodyY = platform - modelHeight * 0.94 - lift * height * 0.18;
  const bodyReady = poster.complete && poster.naturalWidth > 0;
  const bayX = modelLeft + 456 * modelScale;
  const bayY = bodyY + 224 * modelScale;
  const boxX = bayX + 63 * modelScale;
  const boxY = bayY + 55 * modelScale;
  const padSize = Math.min(width * 0.39, height * 0.72);
  const spotX = center + modelWidth * 0.27;
  const spotY = platform + height * 0.024;

  drawPlatform(ctx, center, platform, padSize, height * 0.122, arriving, lift);
  const tray = Math.max(17, Math.min(width * 0.073, height * 0.125));
  panel(
    ctx,
    [
      [spotX - tray, spotY],
      [spotX - tray * 0.59, spotY - tray * 0.25],
      [spotX + tray, spotY],
      [spotX + tray * 0.55, spotY + tray * 0.32],
    ],
    "#354347",
    arriving ? "#9ac6b496" : "#d6ad7389",
  );
  line(
    ctx,
    [
      [spotX - tray * 0.68, spotY + tray * 0.08],
      [spotX + tray * 0.52, spotY + tray * 0.31],
      [spotX + tray * 0.93, spotY + tray * 0.06],
    ],
    "#0c151bb0",
    2,
  );
  const cargoOnTray = arriving ? unloading : 1 - loading;
  if (cargoOnTray > 0) {
    ctx.save();
    ctx.globalAlpha *= cargoOnTray * 0.5;
    ctx.beginPath();
    ctx.ellipse(
      spotX,
      spotY + 3,
      tray * 0.45,
      tray * 0.14,
      0.08,
      0,
      Math.PI * 2,
    );
    ctx.fillStyle = "#111419";
    ctx.fill();
    ctx.restore();
  }

  if (bodyReady) {
    ctx.drawImage(poster, modelLeft, bodyY, modelWidth, modelHeight);
    const storedCargo = arriving
      ? 1 - span(progress, 0.929, 0.947)
      : span(progress, 0.103, 0.118);
    paintCargoBay(
      ctx,
      bayX,
      bayY,
      modelScale,
      opening,
      lock > 0.55,
      storedCargo,
    );
    // Restore the forward strut and motor where they pass over the bay frame.
    ctx.save();
    trace(
      ctx,
      [
        [582, 198],
        [607, 196],
        [638, 264],
        [612, 285],
        [606, 348],
        [581, 352],
        [577, 270],
        [567, 245],
      ].map(
        ([x, y]): Point => [modelLeft + x * modelScale, bodyY + y * modelScale],
      ),
    );
    ctx.closePath();
    ctx.clip();
    ctx.drawImage(poster, modelLeft, bodyY, modelWidth, modelHeight);
    ctx.restore();
  } else {
    paintAircraft(ctx, center, bodyY + modelHeight * 0.53, false);
  }

  const groundSize = Math.max(30, modelWidth * 0.081);
  const airborneBoxSize = Math.max(19, modelWidth * 0.052);
  if (!arriving && progress < 0.113) {
    drawBox(
      ctx,
      spotX + (boxX - spotX) * loading,
      spotY +
        (boxY - spotY) * loading -
        Math.sin(loading * Math.PI) * height * 0.1,
      groundSize + (airborneBoxSize - groundSize) * loading,
    );
  }
  if (arriving && progress > 0.936) {
    drawBox(
      ctx,
      boxX + (spotX - boxX) * unloading,
      boxY +
        (spotY - boxY) * unloading -
        Math.sin(unloading * Math.PI) * height * 0.09,
      airborneBoxSize + (groundSize - airborneBoxSize) * unloading,
    );
  }

  const state = arriving
    ? progress < 0.923
      ? "下降落地"
      : progress < 0.98
        ? "货舱开启 · 移交物资"
        : "物资已移至接收区"
    : progress < 0.033
      ? "货舱解锁"
      : progress < 0.12
        ? "物资装载"
        : "锁扣闭合 · 准备起飞";
  pill(ctx, state, 16, 25, arriving || lock > 0.55 ? cyan : amber, "left");
  pill(
    ctx,
    arriving ? "接收区" : "中心物资站",
    width - 16,
    height - 24,
    "#dceef4",
    "right",
  );
}

export function createDeliveryScene(canvas: HTMLCanvasElement) {
  const ctx = canvas.getContext("2d");
  const background = document.createElement("canvas");
  const backgroundContext = background.getContext("2d");
  if (!ctx || !backgroundContext) return undefined;
  const pixelRatio = Math.min(window.devicePixelRatio || 1, 2);
  let width = 0;
  let height = 0;

  function resize(nextWidth: number, nextHeight: number) {
    if (
      !nextWidth ||
      !nextHeight ||
      (nextWidth === width && nextHeight === height)
    )
      return;
    width = nextWidth;
    height = nextHeight;
    canvas.width = background.width = Math.round(width * pixelRatio);
    canvas.height = background.height = Math.round(height * pixelRatio);
    backgroundContext!.setTransform(
      canvas.width / mapWidth,
      0,
      0,
      canvas.height / mapHeight,
      0,
      0,
    );
    drawMap(backgroundContext!);
  }

  function drawPlan(context: CanvasRenderingContext2D, progress: number) {
    const mobile = width < 600;
    const track = span(progress, 0.46, 0.84);
    const planning = span(progress, 0.21, 0.3);
    const selected = span(progress, 0.28, 0.36);
    const fading = span(progress, 0.44, 0.55);
    const mapScale =
      1 + 0.14 * Math.max(1 - planning, span(progress, 0.78, 0.88));
    const pan = (mapScale - 1) * width * (progress < 0.5 ? 0.22 : 0.77);
    const project = ([x, y]: Point): Point => [
      (x / mapWidth) * width * mapScale - pan,
      (y / mapHeight) * height * mapScale - ((mapScale - 1) * height) / 2,
    ];
    context.drawImage(
      background,
      -pan,
      -((mapScale - 1) * height) / 2,
      width * mapScale,
      height * mapScale,
    );
    context.lineJoin = "round";
    context.lineCap = "round";
    const outlinedPath = avoidanceArea.map(project);
    context.save();
    context.globalAlpha *= planning * (1 - 0.42 * fading);
    trace(context, outlinedPath);
    context.closePath();
    context.fillStyle = "#ffaa5c24";
    context.fill();
    context.strokeStyle = "#ffd18d93";
    context.lineWidth = 1;
    context.setLineDash([4, 4]);
    context.stroke();
    line(context, shortcut.map(project), "#ffca80ba", 1.4, [4, 6]);
    const [constraintX, constraintY] = project([549, 106]);
    pill(context, "避让区", constraintX, Math.max(42, constraintY - 20), amber);
    context.restore();

    line(context, route.map(project), "#a0b8c17a", 1.4, [3, 6]);
    context.save();
    context.globalAlpha *= selected;
    line(context, route.map(project), "#8deee29c", 2.3);
    line(context, diversionRoute.map(project), "#aedcd297", 1.65, [3, 5]);
    const [backupX, backupY] = project(diversion);
    circle(context, backupX, backupY, 8);
    context.strokeStyle = "#ace8d3ab";
    context.lineWidth = 1;
    context.stroke();
    circle(context, backupX, backupY, 3);
    context.fillStyle = "#bcf3d9";
    context.fill();
    pill(
      context,
      "河西备降点",
      backupX,
      Math.min(height - 19, backupY + 23),
      "#bcf3d9",
    );
    if (!mobile) {
      const [routeX, routeY] = project([621, 206]);
      pill(context, "选定航线", routeX, routeY + 18, cyan);
    }
    context.restore();

    const traversed = routePoints(track).map(project);
    if (track > 0) {
      context.shadowBlur = 13;
      context.shadowColor = "#8deee2a8";
      line(context, traversed, cyan, 3);
      context.shadowBlur = 0;
    }
    const from = project(origin);
    const to = project(destination);
    paintStation(context, from, progress < 0.46);
    paintStation(context, to, progress > 0.75);

    if (mobile) {
      pill(context, "起点", from[0], from[1] + 25, "#d1e4ec");
      pill(
        context,
        "接收区",
        Math.min(width - 37, to[0]),
        Math.max(20, to[1] - 25),
        "#d1e4ec",
      );
    } else {
      pill(context, "中心物资站", from[0], from[1] + 29, "#d1e4ec");
      pill(context, "河东救援点", to[0], to[1] - 29, "#d1e4ec");
    }

    const [x, y] = traversed[traversed.length - 1];
    const lift = 22 + 24 * Math.sin(Math.PI * track);
    line(
      context,
      [
        [x, y],
        [x, y - lift],
      ],
      "#9ae9e282",
      1,
    );
    paintAircraft(context, x, y - lift, true);
  }

  const poster = new Image();
  let lastProgress = 0;
  poster.onload = () => paint(lastProgress);
  poster.src = `${import.meta.env.BASE_URL}home-media/cr30-studio.webp`;

  function paint(progress: number) {
    lastProgress = progress;
    if (!width || !height) return;
    const context = ctx!;
    context.setTransform(pixelRatio, 0, 0, pixelRatio, 0, 0);
    const pickup = 1 - span(progress, 0.168, 0.248);
    const arrival = span(progress, 0.787, 0.88);
    const closeup = Math.max(pickup, arrival);
    if (closeup < 1) drawPlan(context, progress);
    if (closeup > 0) {
      context.save();
      context.globalAlpha = closeup;
      drawCloseup(context, width, height, progress, arrival > 0, poster);
      context.restore();
    }
  }

  return { resize, paint };
}
