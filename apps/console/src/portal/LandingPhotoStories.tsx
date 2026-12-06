import { ArrowUpRight, ChevronDown } from "lucide-react";
import "./landing-photo-stories.css";

const stories = [
  {
    asset: "delivery-portugal",
    location: "葡萄牙 · 2016",
    title: "无人机送餐",
    alt: "一架装有圆筒形货舱的 Connect Robotics 多旋翼无人机正在飞行",
    description: "Connect Robotics 用无人机为山区居民运送餐食。",
    author: "Eduardofamendes",
    source:
      "https://commons.wikimedia.org/wiki/File:Connect_Robotics_Delivery_Drone.jpg",
    width: 1280,
    height: 853,
  },
  {
    asset: "shenzhen-shiyan",
    location: "深圳石岩 · 2024",
    title: "城市低空环境",
    alt: "航拍深圳石岩，密集城区被山地和水域环绕",
    description: "从空中看石岩，建筑、道路和山地组成了不同的航线规划环境。",
    author: "Windmemories",
    source:
      "https://commons.wikimedia.org/wiki/File:20241207_Aerial_view_of_Shiyan,_Shenzhen.jpg",
    width: 1600,
    height: 1067,
  },
];

export function LandingPhotoStories() {
  return (
    <section
      className="home-photos"
      id="field-stories"
      aria-labelledby="home-photos-title"
    >
      <div className="home-photos-inner">
        <h2 id="home-photos-title" data-reveal-item>
          真实场景
        </h2>
        <p className="home-photos-intro" data-reveal-item="1">
          从实际配送到城市空域，看看低空任务发生在哪里。
        </p>
        <div className="home-photos-grid">
          {stories.map((story, index) => (
            <figure
              className="home-photo"
              key={story.asset}
              data-reveal-item={index}
            >
              <img
                src={`/home-photos/${story.asset}-${story.width}.webp`}
                srcSet={`/home-photos/${story.asset}-720.webp 720w, /home-photos/${story.asset}-${story.width}.webp ${story.width}w`}
                sizes="(max-width: 720px) calc(100vw - 40px), (max-width: 1400px) 53vw, 740px"
                width={story.width}
                height={story.height}
                alt={story.alt}
                loading="lazy"
                decoding="async"
              />
              <figcaption>
                <p className="home-photo-location">{story.location}</p>
                <h3>{story.title}</h3>
                <p>{story.description}</p>
              </figcaption>
            </figure>
          ))}
        </div>
        <details className="home-photo-credits">
          <summary>
            照片来源与授权 <ChevronDown size={16} aria-hidden="true" />
          </summary>
          <ul>
            {stories.map((story) => (
              <li key={story.asset}>
                <a href={story.source} target="_blank" rel="noreferrer">
                  {story.title} · {story.author}{" "}
                  <ArrowUpRight size={14} aria-hidden="true" />
                </a>
              </li>
            ))}
          </ul>
          <p>照片来自 Wikimedia Commons，本站版本经过缩放与压缩。</p>
          <a
            href="https://creativecommons.org/licenses/by-sa/4.0/"
            target="_blank"
            rel="noreferrer"
          >
            CC BY-SA 4.0 <ArrowUpRight size={14} aria-hidden="true" />
          </a>
        </details>
      </div>
    </section>
  );
}
