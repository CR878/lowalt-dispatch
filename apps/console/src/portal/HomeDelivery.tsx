import { useEffect, useRef, useState } from "react";
import {
  ArrowRight,
  CheckCircle2,
  ChevronDown,
  LockKeyhole,
  Radio,
  Route,
} from "lucide-react";
import { createDeliveryScene } from "./deliveryScene";
import "./home-delivery.css";

const motionDuration = 24_000;
const endHold = 2_500;
const stillFrame = 0.35;
const enterRatio = 0.45;
const exitRatio = 0.1;

const stages = [
  {
    name: "装载起飞",
    title: "货舱锁定，准备起飞",
    description: "应急医疗包进入货舱，锁扣合拢后进入起飞准备。",
    status: "应急医疗物资",
    icon: LockKeyhole,
    start: 0,
  },
  {
    name: "规划航线",
    title: "选定航线，保留备降选择",
    description: "筛掉穿越避让区的捷径，将河西备降点纳入候选航线比较。",
    status: "备降点 · 河西",
    icon: Route,
    start: 0.22,
  },
  {
    name: "跨河巡航",
    title: "沿选定航线跨河",
    description: "青色航迹标出已飞航段，备降点留在态势图上供调度员查看。",
    status: "选定航线",
    icon: Radio,
    start: 0.46,
  },
  {
    name: "到站交付",
    title: "物资送达接收区",
    description: "无人机降落后，医疗包从货舱移交到河东救援点的接收区。",
    status: "交接演示",
    icon: CheckCircle2,
    start: 0.8,
  },
];

function prefersReducedMotion(media: MediaQueryList) {
  try {
    return media.matches || localStorage.getItem("aeris-motion") === "reduced";
  } catch {
    return media.matches;
  }
}

function stepAt(progress: number) {
  const upcoming = stages.findIndex((item) => item.start > progress);
  return upcoming < 0 ? stages.length - 1 : upcoming - 1;
}

export function HomeDelivery() {
  const canvas = useRef<HTMLCanvasElement>(null);
  const scene = useRef<HTMLDivElement>(null);
  const elapsed = useRef(0);
  const activeStage = useRef(0);
  const renderer = useRef<ReturnType<typeof createDeliveryScene>>(undefined);
  const [stage, setStage] = useState(0);
  const [visible, setVisible] = useState(false);
  const [foreground, setForeground] = useState(() => !document.hidden);
  const [started, setStarted] = useState(false);
  const [finished, setFinished] = useState(false);
  const [reduced, setReduced] = useState(() =>
    prefersReducedMotion(matchMedia("(prefers-reduced-motion: reduce)")),
  );

  useEffect(() => {
    const element = scene.current;
    if (!element) return;
    const preference = matchMedia("(prefers-reduced-motion: reduce)");
    const motionChanged = () => setReduced(prefersReducedMotion(preference));
    const visibilityChanged = () => setForeground(!document.hidden);
    const observer = new IntersectionObserver(
      ([entry]) => {
        const ratio = entry.intersectionRatio;
        setVisible(
          (wasVisible) => ratio >= (wasVisible ? exitRatio : enterRatio),
        );
      },
      { threshold: [exitRatio, enterRatio] },
    );
    observer.observe(element);
    preference.addEventListener("change", motionChanged);
    window.addEventListener("storage", motionChanged);
    document.addEventListener("visibilitychange", visibilityChanged);
    return () => {
      observer.disconnect();
      preference.removeEventListener("change", motionChanged);
      window.removeEventListener("storage", motionChanged);
      document.removeEventListener("visibilitychange", visibilityChanged);
    };
  }, []);

  useEffect(() => {
    if (!canvas.current || !scene.current) return;
    const element = scene.current;
    renderer.current = createDeliveryScene(canvas.current);
    const resize = () => {
      const current = renderer.current;
      current?.resize(element.clientWidth, element.clientHeight);
      current?.paint(
        Number(element.style.getPropertyValue("--delivery-progress")),
      );
    };
    const observer = new ResizeObserver(resize);
    observer.observe(element);
    resize();
    return () => {
      observer.disconnect();
      renderer.current = undefined;
    };
  }, []);

  useEffect(() => {
    const element = scene.current;
    if (!element) return;

    function paint(progress: number) {
      renderer.current?.paint(progress);
      element?.style.setProperty("--delivery-progress", String(progress));
    }

    if (reduced || !visible) {
      elapsed.current = 0;
      activeStage.current = 0;
      setStage(0);
      setStarted(false);
      setFinished(false);
      paint(reduced ? stillFrame : 0);
      return;
    }

    let progress = Math.min(1, elapsed.current / motionDuration);
    paint(progress);

    if (!foreground || finished) return;
    setStarted(true);

    let frame = 0;
    let previous: number | undefined;
    function advance(time: number) {
      if (previous !== undefined) elapsed.current += time - previous;
      previous = time;
      const nextProgress = Math.min(1, elapsed.current / motionDuration);
      if (nextProgress !== progress) {
        paint(nextProgress);
        progress = nextProgress;
        const nextStage = stepAt(progress);
        if (nextStage !== activeStage.current) {
          activeStage.current = nextStage;
          setStage(nextStage);
        }
      }
      if (elapsed.current < motionDuration + endHold) {
        frame = requestAnimationFrame(advance);
      } else {
        setFinished(true);
      }
    }

    frame = requestAnimationFrame(advance);
    return () => cancelAnimationFrame(frame);
  }, [visible, foreground, reduced, finished]);

  const playback = reduced
    ? "static"
    : finished
      ? "complete"
      : visible && foreground
        ? "playing"
        : started
          ? "paused"
          : "idle";
  const current = stages[stage];
  const StageIcon = current.icon;

  return (
    <section
      className="home-delivery"
      id="delivery"
      data-motion={reduced ? "reduced" : undefined}
      data-playback={playback}
      aria-labelledby="delivery-title"
    >
      <div className="home-delivery-inner">
        <header className="home-delivery-header">
          <div>
            <p data-reveal-item>低空应急配送</p>
            <h2 id="delivery-title" data-reveal-item="1">
              穿过城区，把物资送到救援点。
            </h2>
          </div>
          <p data-reveal-item="2">
            一次模拟配送，展示医疗物资如何装载、规划航线、跨河并完成交接。
          </p>
        </header>

        <div className="home-delivery-card">
          <div className="home-delivery-flight">
            <div className="home-delivery-route">
              <div>
                <span>出发</span>
                <strong>中心物资站</strong>
              </div>
              <ArrowRight size={22} aria-hidden="true" />
              <div>
                <span>抵达</span>
                <strong>河东救援点</strong>
              </div>
            </div>
            <span className="home-delivery-simulation">情景动画</span>
          </div>

          <div className="home-delivery-scene" ref={scene}>
            <canvas ref={canvas} aria-hidden="true" />
            {!reduced && (
              <div className="home-delivery-progress" aria-hidden="true" />
            )}
          </div>

          {!reduced && (
            <div className="home-delivery-stage-copy">
              <div key={stage} className="home-delivery-stage-info">
                <div>
                  <h3>{current.title}</h3>
                  <p>{current.description}</p>
                </div>
                <span>
                  <StageIcon size={15} aria-hidden="true" />
                  {current.status}
                </span>
              </div>
            </div>
          )}

          <ol className="home-delivery-stages" aria-label="配送阶段">
            {stages.map((item, index) => (
              <li
                key={item.name}
                aria-current={!reduced && stage === index ? "step" : undefined}
                data-complete={
                  !reduced && (index < stage || finished) ? "true" : undefined
                }
              >
                <span>
                  <item.icon size={16} aria-hidden="true" /> {item.name}
                </span>
                {reduced && <p>{item.description}</p>}
              </li>
            ))}
          </ol>
        </div>

        <details className="home-delivery-details">
          <summary>
            查看任务场景说明 <ChevronDown size={19} aria-hidden="true" />
          </summary>
          <div>
            <p>
              运送物品为应急医疗物资。站点、飞行路径与交付动作均为虚拟城区中的动画示意，实际任务需经过参数审核和航线校验。
            </p>
            {!reduced && (
              <ul className="home-delivery-explainer">
                {stages.map((item) => (
                  <li key={item.name}>
                    <strong>{item.name}</strong>
                    <span>{item.description}</span>
                  </li>
                ))}
              </ul>
            )}
            <a href="/demo">
              观看竞赛演示 <ArrowRight size={17} aria-hidden="true" />
            </a>
          </div>
        </details>
      </div>
    </section>
  );
}
