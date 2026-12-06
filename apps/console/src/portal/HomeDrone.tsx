import { useEffect, useRef } from "react";
import type { HomeDroneStage } from "./homeDroneStage";
import "./home-drone.css";

export default function HomeDrone({
  className = "",
  paused = false,
}: {
  className?: string;
  paused?: boolean;
}) {
  const host = useRef<HTMLDivElement>(null);
  const stage = useRef<HomeDroneStage>(null);
  const requestedPause = useRef(paused);

  useEffect(() => {
    requestedPause.current = paused;
    stage.current?.setPaused(paused);
  }, [paused]);

  useEffect(() => {
    const element = host.current;
    if (!element) return;

    let disposed = false;
    let visible = !("IntersectionObserver" in window);
    let loading = false;
    const preference = matchMedia("(prefers-reduced-motion: reduce)");
    const reducedMotion = () => {
      try {
        return (
          preference.matches ||
          localStorage.getItem("aeris-motion") === "reduced"
        );
      } catch {
        return preference.matches;
      }
    };

    async function syncStage() {
      const reduced = reducedMotion();
      if (stage.current) {
        stage.current.setVisible(visible && !document.hidden && !reduced);
        element!.dataset.droneState = reduced ? "poster" : stage.current.state;
        return;
      }
      if (!visible || reduced || loading || disposed) return;
      loading = true;
      try {
        const { mountHomeDrone } = await import("./homeDroneStage");
        if (disposed || reducedMotion()) return;
        const renderer = mountHomeDrone(
          element!,
          (state) => {
            if (!disposed)
              element!.dataset.droneState = reducedMotion() ? "poster" : state;
          },
          requestedPause.current,
        );
        stage.current = renderer;
        renderer.setVisible(visible && !document.hidden);
      } catch {
        if (!disposed) element!.dataset.droneState = "poster";
      }
    }

    const observer =
      "IntersectionObserver" in window
        ? new IntersectionObserver(([entry]) => {
            visible = entry.isIntersecting;
            void syncStage();
          })
        : null;
    observer?.observe(element);
    preference.addEventListener("change", syncStage);
    window.addEventListener("storage", syncStage);
    document.addEventListener("visibilitychange", syncStage);
    void syncStage();

    return () => {
      disposed = true;
      observer?.disconnect();
      preference.removeEventListener("change", syncStage);
      window.removeEventListener("storage", syncStage);
      document.removeEventListener("visibilitychange", syncStage);
      stage.current?.dispose();
      stage.current = null;
    };
  }, []);

  return (
    <div
      ref={host}
      className={`home-drone ${className}`.trim()}
      data-drone-state="poster"
      role="img"
      aria-label="CR30 四旋翼配送无人机三维模型，带有碳纤维机臂、四组螺旋桨和机身下方的货舱"
    >
      <img
        className="home-drone-poster"
        src={`${import.meta.env.BASE_URL}home-media/cr30-studio.webp`}
        alt=""
        aria-hidden="true"
        fetchPriority="high"
      />
    </div>
  );
}
