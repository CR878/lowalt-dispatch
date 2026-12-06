import type { ChartSpec } from "./ChartBlock";
import { readTaskEvidence, type TaskEvidence } from "./taskEvidence.ts";

type BlockBase = {
  title: string;
  source: string;
  as_of: string | null;
  note: string;
};
export type RoutePointFocus = {
  route_id: string;
  inspection_digest: string;
  waypoint: number;
};
export type ResponseBlock = BlockBase &
  (
    | { type: "task_evidence"; evidence: TaskEvidence }
    | {
        type: "metrics";
        items: { label: string; value: number | null; unit: string }[];
      }
    | { type: "chart"; chart: ChartSpec }
    | { type: "table"; columns: string[]; rows: (string | number | null)[][] }
    | {
        type: "timeline";
        items: {
          time: string;
          title: string;
          detail: string;
          level: "info" | "warning" | "success";
          focus?: RoutePointFocus | null;
        }[];
      }
    | {
        type: "route";
        route_id: string;
        draft_digest: string;
        length_m: number;
        waypoints: [number, number][];
      }
    | {
        type: "env_matrix";
        verdict: "pass" | "degraded" | "blocked" | "unknown";
        verdict_reason: string;
        factors: {
          id: string;
          name: string;
          status:
            | "modeled"
            | "threshold_only"
            | "not_evaluated"
            | "unavailable";
          value: number | string | null;
          unit: string;
          threshold: number | null;
          threshold_source: string | null;
          effect: "hard" | "soft" | "info";
          segment_index: number | null;
          reason: string;
        }[];
        coverage_statement: string;
        evidence_id: string;
      }
    | {
        type: "gaps";
        items: { factor: string; why: string; to_close: string }[];
        total: number;
      }
    | {
        type: "time_window";
        options: {
          scheduled_for: string;
          verdict: "pass" | "degraded" | "blocked" | "unknown";
          reason: string;
        }[];
        caveat: string;
      }
  );
export type Presentation = { version: 1 | 2; blocks: ResponseBlock[] };

const object = (v: unknown): v is Record<string, unknown> =>
  !!v && typeof v === "object" && !Array.isArray(v);
const text = (v: unknown, limit = 240): v is string =>
  typeof v === "string" && v.length <= limit;
const finite = (v: unknown): v is number =>
  typeof v === "number" && Number.isFinite(v);
const cell = (v: unknown) => v === null || finite(v) || text(v, 300);
const routeFocus = (v: unknown) =>
  v == null ||
  (object(v) &&
    text(v.route_id, 160) &&
    v.route_id.length > 0 &&
    typeof v.inspection_digest === "string" &&
    /^[a-f0-9]{64}$/.test(v.inspection_digest) &&
    finite(v.waypoint) &&
    Number.isInteger(v.waypoint) &&
    v.waypoint >= 1 &&
    v.waypoint <= 1000);

function validBlock(value: unknown): value is ResponseBlock {
  if (
    !object(value) ||
    !text(value.title, 80) ||
    !text(value.source) ||
    !(value.as_of === null || text(value.as_of, 80)) ||
    !text(value.note, 600)
  )
    return false;
  switch (value.type) {
    case "task_evidence":
      return !!readTaskEvidence(value.evidence);
    case "metrics":
      return (
        Array.isArray(value.items) &&
        value.items.length > 0 &&
        value.items.length <= 8 &&
        value.items.every(
          (item: unknown) =>
            object(item) &&
            text(item.label, 60) &&
            text(item.unit, 24) &&
            (item.value === null || finite(item.value)),
        )
      );
    case "chart": {
      const c = value.chart;
      return (
        object(c) &&
        ["bar", "pie", "line"].includes(String(c.type)) &&
        text(c.title, 80) &&
        text(c.unit, 24) &&
        Array.isArray(c.data) &&
        c.data.length > 0 &&
        c.data.length <= 12 &&
        c.data.every(
          (item: unknown) =>
            object(item) &&
            text(item.label, 80) &&
            finite(item.value) &&
            (c.type !== "pie" || item.value >= 0),
        )
      );
    }
    case "table":
      return (
        Array.isArray(value.columns) &&
        value.columns.length > 0 &&
        value.columns.length <= 6 &&
        value.columns.every((v) => text(v, 80)) &&
        Array.isArray(value.rows) &&
        value.rows.length <= 20 &&
        value.rows.every(
          (row) =>
            Array.isArray(row) &&
            row.length === (value.columns as unknown[]).length &&
            row.every(cell),
        )
      );
    case "timeline":
      return (
        Array.isArray(value.items) &&
        value.items.length <= 30 &&
        value.items.every(
          (item: unknown) =>
            object(item) &&
            text(item.time, 80) &&
            text(item.title, 200) &&
            text(item.detail, 1000) &&
            routeFocus(item.focus) &&
            ["info", "warning", "success"].includes(String(item.level)),
        )
      );
    case "route":
      return (
        text(value.route_id, 160) &&
        text(value.draft_digest, 160) &&
        finite(value.length_m) &&
        value.length_m >= 0 &&
        Array.isArray(value.waypoints) &&
        value.waypoints.length >= 2 &&
        value.waypoints.length <= 5000 &&
        value.waypoints.every(
          (p) =>
            Array.isArray(p) &&
            p.length === 2 &&
            p.every((v) => finite(v) && v >= 0 && v <= 3000),
        )
      );
    case "env_matrix":
      return (
        ["pass", "degraded", "blocked", "unknown"].includes(
          String(value.verdict),
        ) &&
        text(value.verdict_reason, 400) &&
        text(value.coverage_statement, 400) &&
        text(value.evidence_id, 32) &&
        Array.isArray(value.factors) &&
        value.factors.length > 0 &&
        value.factors.length <= 40 &&
        value.factors.every(
          (f) =>
            object(f) &&
            text(f.id, 64) &&
            text(f.name, 40) &&
            [
              "modeled",
              "threshold_only",
              "not_evaluated",
              "unavailable",
            ].includes(String(f.status)) &&
            (f.value === null || finite(f.value) || text(f.value, 300)) &&
            text(f.unit, 16) &&
            (f.threshold === null || finite(f.threshold)) &&
            (f.threshold_source === null || text(f.threshold_source, 200)) &&
            ["hard", "soft", "info"].includes(String(f.effect)) &&
            (f.segment_index === null ||
              (finite(f.segment_index) &&
                Number.isInteger(f.segment_index) &&
                f.segment_index >= 0)) &&
            text(f.reason, 300),
        )
      );
    case "gaps":
      return (
        Array.isArray(value.items) &&
        value.items.length > 0 &&
        value.items.length <= 20 &&
        finite(value.total) &&
        Number.isInteger(value.total) &&
        value.total >= value.items.length &&
        value.items.every(
          (i) =>
            object(i) &&
            text(i.factor, 64) &&
            text(i.why, 300) &&
            text(i.to_close, 300),
        )
      );
    case "time_window":
      return (
        Array.isArray(value.options) &&
        value.options.length >= 2 &&
        value.options.length <= 24 &&
        value.options.every(
          (o) =>
            object(o) &&
            text(o.scheduled_for, 64) &&
            ["pass", "degraded", "blocked", "unknown"].includes(
              String(o.verdict),
            ) &&
            text(o.reason, 200),
        ) &&
        text(value.caveat, 400)
      );
    default:
      return false;
  }
}

/** An unsupported UI block falls back to the existing text reply. */
export function readPresentation(value: unknown): Presentation | undefined {
  if (
    !object(value) ||
    (value.version !== 1 && value.version !== 2) ||
    !Array.isArray(value.blocks)
  )
    return undefined;
  const blocks = value.blocks.slice(0, 6).filter(validBlock);
  return blocks.length
    ? { version: value.version === 2 ? 2 : 1, blocks }
    : undefined;
}
