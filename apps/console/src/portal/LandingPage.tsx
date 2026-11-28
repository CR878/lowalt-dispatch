import { useId, useState, type CSSProperties } from "react";
import {
  Activity,
  ArrowRight,
  Check,
  ChevronRight,
  Compass,
  Cpu,
  FileBarChart2,
  Orbit,
  Pause,
  Play,
  Radio,
  Route,
  ShieldCheck,
  Users,
} from "lucide-react";
import type { User } from "./api";
import { ThemeToggle } from "./Theme";
import { useLandingMotion } from "../ui/useLandingMotion";
import HomeDrone from "./HomeDrone";
import { HomeDelivery } from "./HomeDelivery";
import { LandingPhotoStories } from "./LandingPhotoStories";
import { LandingFieldVideos } from "./LandingFieldVideos";
import {
  LandingCapabilityGraphic,
  useLandingCapabilityEvidence,
  type CapabilityKind,
} from "./LandingCapabilityGraphic";
import "./landing.css";
import "./landing-showcase.css";

const capabilities = [
  {
    path: "/missions",
    title: "任务中心",
    description: "创建配送任务，核对规划参数并查看执行回执。",
    kind: "task",
  },
  {
    path: "/airspace",
    title: "空域态势",
    description: "真实地图、二维与三维视角，叠加天气、地形和航线信息。",
    kind: "airspace",
  },
  {
    path: "/fleet",
    title: "设备与遥测",
    description: "汇集飞行参数与设备状态，清楚区分实时遥测、过期数据与演示。",
    kind: "telemetry",
  },
  {
    path: "/analytics",
    title: "运行记录",
    description: "串联任务版本、工具调用、校验与回执，随时查看并导出完整记录。",
    kind: "review",
  },
] satisfies {
  path: string;
  title: string;
  description: string;
  kind: CapabilityKind;
}[];

// Each building uses a left offset, width, and height relative to its skyline layer.
const skyline = [
  [
    [0, 10, 24],
    [8, 6, 41],
    [14, 8, 33],
    [23, 6, 53],
    [29, 8, 39],
    [37, 6, 63],
    [43, 10, 42],
    [51, 9, 54],
    [60, 5, 70],
    [66, 10, 47],
    [75, 7, 58],
    [82, 8, 44],
    [89, 7, 35],
    [95, 6, 28],
  ],
  [
    [5, 7, 20],
    [12, 5, 34],
    [19, 8, 28],
    [27, 7, 48],
    [35, 8, 29],
    [43, 7, 62],
    [50, 6, 48],
    [57, 6, 87],
    [65, 8, 40],
    [74, 7, 72],
    [82, 5, 56],
    [88, 7, 33],
    [95, 5, 22],
  ],
];

function SpatialCanvas({ variant = 0 }: { variant?: number }) {
  const prefix = useId().replace(/:/g, "");
  const id = (name: string) => `${prefix}-${name}`;
  const paint = (name: string) => `url(#${id(name)})`;
  const buildings = Array.from({ length: 23 }, (_, i) => ({
    x: 124 + (i % 6) * 83 + (Math.floor(i / 6) % 2) * 27,
    y: 221 + Math.floor(i / 6) * 56 - (i % 6) * 16,
    w: 28 + ((i * 7) % 30),
    h: 22 + ((i * 13) % 64),
  }));
  return (
    <svg
      className="l-spatial-canvas"
      viewBox="0 0 860 610"
      fill="none"
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={id("l-city-top")} x2="1" y2="1">
          <stop stopColor="#d6d8ff" />
          <stop offset="1" stopColor="#a8c7ef" />
        </linearGradient>
        <linearGradient id={id("l-city-side")} x2="0" y2="1">
          <stop stopColor="#a7a7ed" stopOpacity=".75" />
          <stop offset="1" stopColor="#7f91d3" stopOpacity=".16" />
        </linearGradient>
        <radialGradient id={id("l-field")}>
          <stop stopColor="#9ed9fc" stopOpacity=".21" />
          <stop offset="1" stopColor="#8678e5" stopOpacity="0" />
        </radialGradient>
        <linearGradient id={id("l-route")} x2="1" y2="1">
          <stop stopColor="#6df5dc" />
          <stop offset="1" stopColor="#b0d0ff" />
        </linearGradient>
        <filter id={id("l-glow")}>
          <feGaussianBlur stdDeviation="5" />
        </filter>
        <pattern
          id={id("l-net")}
          width="42"
          height="42"
          patternUnits="userSpaceOnUse"
        >
          <path d="M42 0H0V42" stroke="#a6bcf0" strokeOpacity=".2" />
        </pattern>
      </defs>
      <ellipse cx="425" cy="347" rx="375" ry="191" fill={paint("l-field")} />
      <g transform="translate(80 197) matrix(1 .32 -1 .32 265 -10)">
        <rect width="460" height="460" fill={paint("l-net")} />
        <rect
          x="-35"
          y="-35"
          width="530"
          height="530"
          stroke="#b6c8fc"
          strokeOpacity=".16"
        />
        <rect
          x="-70"
          y="-70"
          width="600"
          height="600"
          stroke="#b6c8fc"
          strokeOpacity=".07"
        />
      </g>
      <g className="l-city-buildings">
        {buildings.map((b, i) => (
          <g key={i} opacity={i % 3 === 0 ? 0.7 : 0.9}>
            <path
              d={`M${b.x} ${b.y - b.h}l${b.w} 14-${b.w} 14-${b.w}-14Z`}
              fill={paint("l-city-top")}
            />
            <path
              d={`M${b.x - b.w} ${b.y - b.h}l${b.w} 14v${b.h}l-${b.w}-14Z`}
              fill={paint("l-city-side")}
            />
            <path
              d={`M${b.x} ${b.y - b.h + 14}l${b.w}-14v${b.h}l-${b.w} 14Z`}
              fill="#657fbe"
              fillOpacity=".37"
            />
            <path
              d={`M${b.x - b.w + 5} ${b.y - b.h + 9}l${b.w - 10} 9M${b.x - b.w + 5} ${b.y - b.h + 18}l${b.w - 10} 9`}
              stroke="#d2e7ff"
              strokeOpacity=".25"
            />
          </g>
        ))}
      </g>
      <ellipse
        cx="420"
        cy="325"
        rx="256"
        ry="125"
        stroke="#aad9f6"
        strokeOpacity=".12"
      />
      <ellipse
        cx="420"
        cy="325"
        rx="282"
        ry="143"
        stroke="#aad9f6"
        strokeOpacity=".2"
        strokeDasharray="3 9"
        className="l-orbit-line"
      />
      <path
        id={id("l-flight-path")}
        d={
          variant === 1
            ? "M154 363 246 318 340 350 421 288 550 323 680 250"
            : "M154 363 247 391 368 330 405 254 538 212 680 250"
        }
        stroke="#62e7cf"
        strokeWidth="11"
        strokeOpacity=".14"
        filter={paint("l-glow")}
      />
      <path
        d={
          variant === 1
            ? "M154 363 246 318 340 350 421 288 550 323 680 250"
            : "M154 363 247 391 368 330 405 254 538 212 680 250"
        }
        stroke={paint("l-route")}
        strokeWidth="2.3"
        strokeDasharray="6 5"
        className="l-route-motion"
      />
      {[
        [154, 363],
        [680, 250],
      ].map(([x, y], i) => (
        <g key={i}>
          <ellipse
            cx={x}
            cy={y}
            rx="16"
            ry="7"
            fill="#70e8d1"
            fillOpacity=".12"
            stroke="#8fe7db"
            strokeOpacity=".5"
          />
          <circle cx={x} cy={y} r="4" fill="#b5ffed" />
          <path
            d={`M${x} ${y - 6}v-40`}
            stroke="#b3d9f2"
            strokeOpacity=".35"
            strokeDasharray="3 4"
          />
          <text
            x={x - 9}
            y={y - 55}
            fill="#c8dcf9"
            fontSize="10"
            fontFamily="monospace"
          >
            {i ? "DESTINATION" : "ORIGIN"}
          </text>
        </g>
      ))}
      <g className="l-drone-float">
        <path
          d="M422 141v136"
          stroke="#b9e7ff"
          strokeOpacity=".3"
          strokeDasharray="3 6"
        />
        <ellipse
          cx="422"
          cy="279"
          rx="28"
          ry="9"
          fill="#98f4de"
          fillOpacity=".07"
          stroke="#9de9df"
          strokeOpacity=".35"
        />
        <g transform="translate(422 140)">
          <ellipse
            cy="7"
            rx="75"
            ry="22"
            fill="#a1cfff"
            fillOpacity=".13"
            filter={paint("l-glow")}
          />
          <path
            d="m-38-14 76 28m-76 0 76-28"
            stroke="#d7e9ff"
            strokeWidth="8"
            strokeLinecap="round"
          />
          <g fill="#dce9ff" fillOpacity=".1" stroke="#d9edff" strokeWidth="1.2">
            {[
              [-43, -17],
              [43, -17],
              [-43, 17],
              [43, 17],
            ].map(([x, y]) => (
              <ellipse key={x + ":" + y} cx={x} cy={y} rx="24" ry="10" />
            ))}
          </g>
          <path d="M-13-16h26l7 25-20 10-20-10Z" fill="#eff5ff" />
          <path d="M-6-5h12" stroke="#5f8ef5" strokeWidth="2" />
          <circle cy="14" r="3" fill="#5b8df2" />
        </g>
      </g>
      <path
        d="M623 100h-46l-30 27M642 410h-42l-28-24"
        stroke="#bccaf4"
        strokeOpacity=".35"
      />
      <text x="630" y="104" fill="#dceaff" fontSize="9" letterSpacing="2">
        AIRSPACE / AERIS
      </text>
      <text x="650" y="414" fill="#dceaff" fontSize="9" letterSpacing="1">
        ROUTE VISUALIZATION
      </text>
    </svg>
  );
}

export default function LandingPage({
  go,
  user,
}: {
  go: (path: string) => void;
  user: User | null;
}) {
  const [scene, setScene] = useState(0);
  const capabilityEvidence = useLandingCapabilityEvidence();
  const [marqueePaused, setMarqueePaused] = useState(false);
  const motionRoot = useLandingMotion();
  const destination = (path: string) =>
    go(user ? path : "/login?next=" + encodeURIComponent(path));
  const scenes = [
    {
      name: "低空配送",
      icon: Route,
      title: "从出发，到抵达。",
      text: "围绕起终点、载荷与可用能量，验证配送任务的规划和回执链路。",
      tags: ["场景任务", "路线审核", "执行回执"],
    },
    {
      name: "园区巡检",
      icon: Compass,
      title: "复杂空间，清晰掌握。",
      text: "在地图中了解空间、地形与天气信息，为巡检任务积累可复核的规划依据。",
      tags: ["地图定位", "地形视角", "风险信息"],
    },
    {
      name: "应急响应",
      icon: ShieldCheck,
      title: "面对变化，留有下一步。",
      text: "在仿真场景中观察限制区与备降条件变化，记录安全校验与处置结果。",
      tags: ["动态限制", "安全校验", "决策追溯"],
    },
  ];
  return (
    <div className="aeris-home" ref={motionRoot}>
      <a className="l-skip-link" href="#delivery">
        跳到配送演示
      </a>
      <header className="l-header">
        <div className="l-header-inner">
          <a
            className="l-brand"
            href="/"
            onClick={(e) => {
              e.preventDefault();
              go("/");
            }}
          >
            <Orbit size={28} />
            <strong>
              AERIS<span>低空智能调度</span>
            </strong>
          </a>
          <nav aria-label="产品导航">
            <a href="#delivery">配送演示</a>
            <a href="#capabilities">产品能力</a>
            <a href="#field-videos">实拍视频</a>
            <button onClick={() => destination("/help")}>使用指南</button>
          </nav>
          <div className="l-account">
            <ThemeToggle />
            <button onClick={() => go(user ? "/workspace" : "/login")}>
              {user ? "工作台" : "登录"}
              <ArrowRight size={15} />
            </button>
            <button className="l-outline" onClick={() => go("/register")}>
              免费试用
            </button>
          </div>
        </div>
      </header>
      <main>
        <section className="l-showcase" aria-labelledby="showcase-title">
          <div className="l-showcase-texture" aria-hidden="true" />
          <div className="l-showcase-inner">
            <div className="l-showcase-copy">
              <div className="l-showcase-identity">
                <Route size={16} aria-hidden="true" /> 低空配送规划平台
              </div>
              <h1 id="showcase-title">
                为低空配送<span>规划每一程</span>
              </h1>
              <p>
                综合载荷、机型与空域条件生成配送航线，逐段校验沿途的备降可达性。
              </p>
              <div className="l-showcase-actions">
                <a className="l-showcase-primary" href="/console">
                  观看深圳三维演示
                  <ArrowRight size={16} aria-hidden="true" />
                </a>
                <button
                  type="button"
                  className="p-hero-cta l-showcase-secondary"
                  onClick={() => destination("/missions/new")}
                >
                  创建配送任务 <ArrowRight size={16} aria-hidden="true" />
                </button>
              </div>
            </div>
            <div className="l-showcase-visual">
              <div className="l-showcase-light" aria-hidden="true" />
              <div className="l-showcase-terrain" aria-hidden="true" />
              <div className="l-showcase-city" aria-hidden="true">
                {skyline.map((buildings, layer) => (
                  <div className="l-showcase-skyline" key={layer}>
                    {buildings.map(([left, width, height]) => (
                      <span
                        key={left}
                        style={
                          {
                            "--city-left": `${left}%`,
                            "--city-width": `${width}%`,
                            "--city-height": `${height}%`,
                          } as CSSProperties
                        }
                      />
                    ))}
                  </div>
                ))}
              </div>
              <div className="l-showcase-wave" aria-hidden="true" />
              <div
                className="l-showcase-stage"
                id="hero-model-slot"
                data-model-slot="hero"
              >
                <HomeDrone />
              </div>
              <div className="l-showcase-meta">
                <p>示例机型 · CR30</p>
              </div>
            </div>
          </div>
        </section>
        <HomeDelivery />
        <LandingFieldVideos />
        <LandingPhotoStories />
        <div className="l-capability-strip" data-reveal-item>
          <span>一条链路，连接完整决策。</span>
          {[
            { icon: Cpu, label: "任务 Agent" },
            { icon: Route, label: "航线规划" },
            { icon: ShieldCheck, label: "独立校验" },
            { icon: Radio, label: "执行回执" },
            { icon: Activity, label: "状态追踪" },
          ].map((item, i) => (
            <div key={item.label}>
              <item.icon size={19} />
              <strong>{item.label}</strong>
              {i < 4 && <ChevronRight size={13} />}
            </div>
          ))}
        </div>
        <section className="l-section l-capabilities" id="capabilities">
          <div className="l-section-heading">
            <div>
              <h2 data-reveal-item>从任务到回执</h2>
              <p data-reveal-item="1">
                从同一份冻结仿真记录看配送任务、规划与独立校验。
              </p>
            </div>
          </div>
          <div className="l-feature-grid">
            {capabilities.map((c, index) => (
              <a
                key={c.path}
                className="l-feature-card"
                data-reveal-item={index % 2 === 0 ? "0" : "1"}
                href={c.path}
                onClick={(e) => {
                  if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
                  e.preventDefault();
                  destination(c.path);
                }}
              >
                <div className="l-feature-text">
                  <h3>
                    {c.title}
                    <ArrowRight size={20} aria-hidden="true" />
                  </h3>
                  <p>{c.description}</p>
                </div>
                <LandingCapabilityGraphic
                  kind={c.kind}
                  evidence={capabilityEvidence}
                />
              </a>
            ))}
          </div>
        </section>
        <section className="l-scenarios" id="scenarios">
          <div className="l-section">
            <div className="l-section-heading">
              <div>
                <h2 data-reveal-item>低空应用场景</h2>
                <p data-reveal-item="1">
                  选择配送、巡检或应急响应，查看对应的任务流程。
                </p>
              </div>
            </div>
            <div
              className="l-scenario-tabs"
              role="tablist"
              aria-label="应用场景"
              data-reveal-item="1"
            >
              {scenes.map((s, i) => (
                <button
                  key={s.name}
                  role="tab"
                  aria-selected={scene === i}
                  aria-controls="scenario-content"
                  id={"scenario-tab-" + i}
                  tabIndex={scene === i ? 0 : -1}
                  onClick={() => setScene(i)}
                  onKeyDown={(event) => {
                    const next =
                      event.key === "Home"
                        ? 0
                        : event.key === "End"
                          ? scenes.length - 1
                          : event.key === "ArrowRight"
                            ? (i + 1) % scenes.length
                            : event.key === "ArrowLeft"
                              ? (i + scenes.length - 1) % scenes.length
                              : null;
                    if (next === null) return;
                    event.preventDefault();
                    setScene(next);
                    document.getElementById("scenario-tab-" + next)?.focus();
                  }}
                >
                  <s.icon size={17} />
                  {s.name}
                </button>
              ))}
            </div>
            <div
              className="l-scenario-panel"
              id="scenario-content"
              role="tabpanel"
              aria-labelledby={"scenario-tab-" + scene}
              data-reveal-item="2"
            >
              <div className="l-scenario-copy" key={scene}>
                <span className="l-small-label">
                  应用方向 / {scenes[scene].name}
                </span>
                <h3>{scenes[scene].title}</h3>
                <p>{scenes[scene].text}</p>
                <details>
                  <summary>
                    <ChevronRight size={16} aria-hidden="true" />
                    场景细节
                  </summary>
                  <div className="l-scenario-tags">
                    {scenes[scene].tags.map((t) => (
                      <span key={t}>
                        <Check size={13} />
                        {t}
                      </span>
                    ))}
                  </div>
                </details>
                <button
                  onClick={() =>
                    destination(scene === 1 ? "/airspace" : "/missions/new")
                  }
                >
                  {scene === 1 ? "探索空域态势" : "从场景任务开始"}
                  <ArrowRight size={16} />
                </button>
                <small>应用流程示意，当前执行采用本地合成联调。</small>
              </div>
              <div className="l-scenario-art" key={`art-${scene}`}>
                <SpatialCanvas variant={scene} />
                <span>
                  <i />
                  SPATIAL WORKFLOW / 0{scene + 1}
                </span>
              </div>
            </div>
          </div>
        </section>
        <section className="l-section l-workflow" id="workflow">
          <div className="l-section-heading">
            <div>
              <h2 data-reveal-item>开始规划配送任务</h2>
            </div>
            <button data-reveal-item="1" onClick={() => destination("/help")}>
              打开新手指南
              <ArrowRight size={16} />
            </button>
          </div>
          <div className="l-workflow-grid">
            {[
              {
                icon: FlagIcon,
                title: "选择场景，定义目标",
                text: "选择已有场景，明确任务起终点；也可以输入自己的仿真参数。",
                step: "01",
                tone: "blue",
              },
              {
                icon: ShieldCheck,
                title: "核对参数，再做决定",
                text: "逐项核对运行边界，人工确认后启动规划与独立安全校验。",
                step: "02",
                tone: "teal",
              },
              {
                icon: FileBarChart2,
                title: "查看结果，追溯依据",
                text: "获得明确状态与执行回执，查看审计、导出记录或创建下一项任务。",
                step: "03",
                tone: "violet",
              },
            ].map((w, index) => (
              <div
                className={"l-workflow-card l-tone-" + w.tone}
                key={w.step}
                data-reveal-item={index}
              >
                <div>
                  <span>{w.step}</span>
                  <w.icon size={22} />
                </div>
                <h3>{w.title}</h3>
                <p>{w.text}</p>
              </div>
            ))}
          </div>
        </section>
        <section className="l-bottom-note" data-reveal-item>
          <div>
            <span className="l-bottom-symbol">
              <Orbit size={45} strokeWidth={1} />
            </span>
            <div>
              <h2>团队工作区</h2>
              <p>本地部署起步，角色权限守护，任务证据随时可查。</p>
            </div>
          </div>
          <div className="l-bottom-points">
            <span>
              <Users size={17} />
              团队协作
            </span>
            <span>
              <ShieldCheck size={17} />
              角色权限
            </span>
            <span>
              <Cpu size={17} />
              本地运行
            </span>
          </div>
        </section>
        <section
          className="l-marquee"
          aria-label="AERIS 核心能力"
          data-paused={marqueePaused}
        >
          <div className="l-marquee-heading">
            <span>从任务理解，到决策追溯</span>
            <button
              aria-label={marqueePaused ? "播放能力滚动" : "暂停能力滚动"}
              aria-pressed={marqueePaused}
              onClick={() => setMarqueePaused((value) => !value)}
            >
              {marqueePaused ? <Play size={14} /> : <Pause size={14} />}
            </button>
          </div>
          <div className="l-marquee-window">
            <div className="l-marquee-track">
              {[0, 1].map((copy) => (
                <div
                  className="l-marquee-group"
                  key={copy}
                  aria-hidden={copy === 1 ? true : undefined}
                >
                  {[
                    "任务理解",
                    "空间感知",
                    "航线规划",
                    "独立校验",
                    "执行回执",
                    "决策追溯",
                  ].map((label) => (
                    <span key={label}>
                      <Orbit size={20} />
                      {label}
                    </span>
                  ))}
                </div>
              ))}
            </div>
          </div>
        </section>
      </main>
      <footer className="l-footer">
        <a
          className="l-brand"
          href="/"
          onClick={(e) => {
            e.preventDefault();
            go("/");
          }}
        >
          <Orbit size={23} />
          <strong>AERIS</strong>
        </a>
        <span>低空智能调度平台</span>
        <div>
          <a href="/demo">竞赛演示</a>
          <button onClick={() => destination("/help")}>使用指南</button>
          <button onClick={() => go("/login")}>账户登录</button>
          <small>© 2026 AERIS · LOCAL WORKSPACE</small>
        </div>
      </footer>
    </div>
  );
}
function FlagIcon({ size = 22 }: { size?: number }) {
  return <Compass size={size} />;
}
