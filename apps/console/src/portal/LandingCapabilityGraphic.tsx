import { useEffect, useId, useState } from "react";
import {
  ArrowDown,
  Check,
  MapPin,
  Package,
  ShieldCheck,
  X,
} from "lucide-react";
import {
  readTaskEvidence,
  type EvidencePoint,
  type TaskEvidence,
} from "../assistant/taskEvidence";
import "./landing-capability-graphic.css";

export function useLandingCapabilityEvidence() {
  const [evidence, setEvidence] = useState<TaskEvidence | null>();
  useEffect(() => {
    const controller = new AbortController();
    fetch(`${import.meta.env.BASE_URL}task-evidence.json`, {
      signal: controller.signal,
    })
      .then((response) => {
        if (!response.ok) throw new Error("演示记录不可用");
        return response.json();
      })
      .then((value) =>
        setEvidence(readTaskEvidence(value?.cases?.main) ?? null),
      )
      .catch(() => {
        if (!controller.signal.aborted) setEvidence(null);
      });
    return () => controller.abort();
  }, []);
  return evidence;
}

export type CapabilityKind = "task" | "airspace" | "telemetry" | "review";

const checkLabels: Record<string, string> = {
  endpoint_binding: "起终点",
  payload_limit: "载荷",
  clearance: "净空",
  restriction_zone: "限制区",
  energy: "能耗",
  diversion_reachability: "备降可达",
  time_limit: "时限",
};

function TaskGraphic({ evidence }: { evidence: TaskEvidence }) {
  return (
    <div className="lcg-task">
      <div className="lcg-task-route">
        <p>
          <MapPin size={15} aria-hidden="true" />
          <span>
            <small>起点</small>
            {evidence.origin}
          </span>
        </p>
        <ArrowDown size={13} aria-hidden="true" />
        <p>
          <MapPin size={15} aria-hidden="true" />
          <span>
            <small>终点</small>
            {evidence.destination}
          </span>
        </p>
      </div>
      <div className="lcg-task-payload">
        <Package size={21} aria-hidden="true" />
        <small>载荷</small>
        <strong>
          {evidence.payload_kg}
          <small> kg</small>
        </strong>
      </div>
    </div>
  );
}

function MapGraphic({ evidence }: { evidence: TaskEvidence }) {
  const title = useId();
  const x = (value: number) => 12 + (value / 3000) * 130;
  const y = (value: number) => 12 + ((3000 - value) / 3000) * 130;
  const coords = ([east, north]: EvidencePoint) => `${x(east)},${y(north)}`;
  const endpoints = [evidence.waypoints[0], evidence.waypoints.at(-1)!];
  return (
    <div className="lcg-map">
      <svg viewBox="0 0 155 155" role="img" aria-labelledby={title}>
        <title
          id={title}
        >{`仿真航线地图，含 ${evidence.buildings.length} 栋建筑和 ${evidence.sites.length} 处备降点`}</title>
        {[12, 44.5, 77, 109.5, 142].map((position) => (
          <line
            className="lcg-gridline"
            key={`x${position}`}
            x1={position}
            x2={position}
            y1="12"
            y2="142"
          />
        ))}
        {[12, 44.5, 77, 109.5, 142].map((position) => (
          <line
            className="lcg-gridline"
            key={`y${position}`}
            y1={position}
            y2={position}
            x1="12"
            x2="142"
          />
        ))}
        {evidence.buildings.map((building, index) => (
          <polygon
            className="lcg-building"
            key={index}
            points={building.map(coords).join(" ")}
          />
        ))}
        <polyline
          className="lcg-series lcg-map-route"
          points={evidence.waypoints.map(coords).join(" ")}
          pathLength="1"
        />
        {evidence.sites.map(({ id, point: [east, north] }) => (
          <circle
            className="lcg-map-site"
            key={id}
            cx={x(east)}
            cy={y(north)}
            r="4"
          />
        ))}
        {endpoints.map(([east, north], index) => (
          <circle
            className="lcg-map-end"
            key={index}
            cx={x(east)}
            cy={y(north)}
            r="4.1"
          />
        ))}
      </svg>
      <div className="lcg-map-caption">
        <span>{(evidence.length_m / 1000).toFixed(2)} km</span>
        <span>
          <i />
          {evidence.sites.length} 处备降点
        </span>
      </div>
    </div>
  );
}

function MarginGraphic({ evidence }: { evidence: TaskEvidence }) {
  const title = useId();
  const fill = useId();
  const margins = evidence.samples.map((sample) => sample.margin_wh);
  const minimum = Math.min(...margins);
  const low = Math.min(0, minimum);
  const high = Math.max(1, ...margins);
  const y = (margin: number) => 110 - ((margin - low) / (high - low)) * 94;
  const x = (distance: number) =>
    12 + (distance / (evidence.length_m || 1)) * 236;
  const line = evidence.samples
    .map(({ s_m, margin_wh }) => `${x(s_m)},${y(margin_wh)}`)
    .join(" ");
  const first = evidence.samples[0];
  const last = evidence.samples.at(-1)!;
  return (
    <div className="lcg-margin">
      <div className="lcg-margin-value">
        <span>沿线最低备降余量</span>
        <strong>
          {minimum.toFixed(1)}
          <small> Wh</small>
        </strong>
      </div>
      <svg viewBox="0 0 260 118" role="img" aria-labelledby={title}>
        <title
          id={title}
        >{`${evidence.samples.length} 个仿真采样点的备降余量曲线，最低 ${minimum.toFixed(1)} 瓦时`}</title>
        <defs>
          <linearGradient id={fill} x2="0" y2="1">
            <stop stopColor="currentColor" stopOpacity=".27" />
            <stop offset="1" stopColor="currentColor" stopOpacity=".02" />
          </linearGradient>
        </defs>
        {[16, 39.5, 63, 86.5, 110].map((level) => (
          <line
            className="lcg-gridline"
            key={level}
            x1="12"
            x2="248"
            y1={level}
            y2={level}
          />
        ))}
        <line className="lcg-zero" x1="12" x2="248" y1={y(0)} y2={y(0)} />
        <polygon
          points={`${x(first.s_m)},${y(0)} ${line} ${x(last.s_m)},${y(0)}`}
          fill={`url(#${fill})`}
        />
        <polyline className="lcg-series" points={line} pathLength="1" />
        <circle
          className="lcg-map-end"
          cx={x(last.s_m)}
          cy={y(last.margin_wh)}
          r="4"
        />
      </svg>
      <div className="lcg-distance">
        <span>0 km</span>
        <span>{(evidence.length_m / 1000).toFixed(2)} km</span>
      </div>
    </div>
  );
}

function ReviewGraphic({ evidence }: { evidence: TaskEvidence }) {
  const passed = evidence.checks.filter((check) => check.passed).length;
  return (
    <div className="lcg-review">
      <div className="lcg-review-summary">
        <ShieldCheck size={18} aria-hidden="true" />
        <span>独立校验</span>
        <strong>
          {passed}/{evidence.checks.length}
        </strong>
      </div>
      <ul>
        {evidence.checks.map((check) => (
          <li key={check.name} data-pass={check.passed}>
            {check.passed ? (
              <Check size={12} aria-label="通过" />
            ) : (
              <X size={12} aria-label="拒绝" />
            )}
            {checkLabels[check.name] ?? check.name}
          </li>
        ))}
      </ul>
    </div>
  );
}

const charts = {
  task: TaskGraphic,
  airspace: MapGraphic,
  telemetry: MarginGraphic,
  review: ReviewGraphic,
};

export function LandingCapabilityGraphic({
  kind,
  evidence,
}: {
  kind: CapabilityKind;
  evidence?: TaskEvidence | null;
}) {
  const Chart = charts[kind];
  return (
    <div className={`lcg-chart lcg-chart-${kind}`}>
      {evidence ? (
        <Chart evidence={evidence} />
      ) : (
        <p>{evidence === null ? "仿真记录暂不可用" : "正在读取仿真记录…"}</p>
      )}
    </div>
  );
}
