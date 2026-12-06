import { useEffect, useRef } from "react";
import "./landing-field-videos.css";

const clips = [
  {
    asset: "nasa-healthcare-delivery",
    category: "医疗配送",
    title: "抵达指定接收点",
    description:
      "无人机携带包裹接近住宅，在指定位置下降，完成最后一段物资转运。",
  },
  {
    asset: "terrain-survey",
    category: "航线踏勘",
    title: "从空中识别沿途地形",
    description:
      "无人机升空后俯瞰道路、林地和坡面，为配送航线选择与备降点踏勘提供参考。",
  },
];

function FieldVideo({ asset, title }: { asset: string; title: string }) {
  const videoRef = useRef<HTMLVideoElement>(null);

  useEffect(() => {
    const video = videoRef.current;
    if (!video || !("IntersectionObserver" in window)) return;

    const preference = matchMedia("(prefers-reduced-motion: reduce)");
    let isInView = false;

    const updatePlayback = () => {
      let reducedMotion = preference.matches;
      try {
        reducedMotion ||= localStorage.getItem("aeris-motion") === "reduced";
      } catch {
        // The system preference remains available when storage is blocked.
      }

      const shouldPlay = isInView && !document.hidden && !reducedMotion;
      video.autoplay = shouldPlay;
      if (shouldPlay) {
        if (!video.hasAttribute("src")) video.src = `/home-videos/${asset}.mp4`;
        void video.play().catch(() => {
          // Browser playback restrictions can leave the poster in place.
        });
        return;
      }

      video.pause();
      if (reducedMotion && video.hasAttribute("src")) {
        video.removeAttribute("src");
        video.load();
      }
    };

    const observer = new IntersectionObserver(
      ([entry]) => {
        isInView = entry.isIntersecting && entry.intersectionRatio >= 0.15;
        updatePlayback();
      },
      { threshold: 0.15 },
    );
    observer.observe(video);
    document.addEventListener("visibilitychange", updatePlayback);
    preference.addEventListener("change", updatePlayback);
    window.addEventListener("storage", updatePlayback);

    return () => {
      observer.disconnect();
      document.removeEventListener("visibilitychange", updatePlayback);
      preference.removeEventListener("change", updatePlayback);
      window.removeEventListener("storage", updatePlayback);
      video.autoplay = false;
      video.pause();
    };
  }, [asset]);

  return (
    <video
      ref={videoRef}
      muted
      loop
      playsInline
      disablePictureInPicture
      disableRemotePlayback
      preload="none"
      poster={`/home-videos/${asset}.webp`}
      width={1280}
      height={720}
      aria-label={title}
    />
  );
}

export function LandingFieldVideos() {
  return (
    <section
      className="home-field-videos"
      id="field-videos"
      aria-labelledby="home-field-videos-title"
    >
      <div className="home-field-videos-inner">
        <div className="home-field-videos-heading">
          <h2 id="home-field-videos-title" data-reveal-item>
            低空配送实拍
          </h2>
          <p data-reveal-item="1">
            从沿途地形踏勘到定点交接，了解无人机配送如何抵达目的地。
          </p>
        </div>
        <div className="home-field-videos-grid">
          {clips.map((clip, index) => (
            <article
              className="home-field-video"
              key={clip.asset}
              data-reveal-item={index}
            >
              <div className="home-field-video-media">
                <FieldVideo asset={clip.asset} title={clip.title} />
              </div>
              <div className="home-field-video-info">
                <p className="home-field-video-category">{clip.category}</p>
                <h3>{clip.title}</h3>
                <p>{clip.description}</p>
              </div>
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
