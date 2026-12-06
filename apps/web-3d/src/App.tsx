import { ANCHOR } from "./geo/enu.ts";
import "./App.css";

function flag(value: string | undefined): string {
  return value && value.length > 0
    ? "已配置（值未显示）"
    : "未配置（待用户申请 token）";
}

export default function App() {
  const apiBase = import.meta.env.VITE_API_BASE || "http://127.0.0.1:8000";
  const lat = import.meta.env.VITE_ANCHOR_LAT || String(ANCHOR.lat);
  const lon = import.meta.env.VITE_ANCHOR_LON || String(ANCHOR.lon);
  const h = import.meta.env.VITE_ANCHOR_H || String(ANCHOR.h);

  return (
    <>
      <header className="studio-nav">
        <strong>AERIS</strong>
        <span>低空配送航线规划</span>
      </header>
      <main className="page">
        <section className="studio-intro">
          <h1>三维场景预览</h1>
          <p className="sub">
            查看低空航线演示存档，以及用于复现场景的坐标和地图配置。
          </p>
          <a className="legacy-link" href="/legacy/demo-baseline.html">
            打开演示存档 <span aria-hidden="true">↗</span>
          </a>
        </section>
        <section className="studio-panel" aria-labelledby="studio-config">
          <h2 id="studio-config">场景配置</h2>
          <dl className="meta">
            <div>
              <dt>API 根地址</dt>
              <dd>
                <code>{apiBase}</code>
              </dd>
            </div>
            <div>
              <dt>坐标锚点 · 兴隆湖湖心</dt>
              <dd>
                <code>
                  {lat}°N, {lon}°E · {h} m
                </code>
              </dd>
            </div>
            <div>
              <dt>天地图</dt>
              <dd>{flag(import.meta.env.VITE_TIANDITU_TOKEN)}</dd>
            </div>
            <div>
              <dt>Cesium ion</dt>
              <dd>{flag(import.meta.env.VITE_CESIUM_ION_TOKEN)}</dd>
            </div>
          </dl>
        </section>
      </main>
    </>
  );
}
