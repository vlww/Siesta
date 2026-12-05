import { scaleLinear } from "d3-scale";
import { C } from "../theme";

export type Line = { pts: [number, number][]; color?: string; width?: number; dashed?: boolean; opacity?: number };
export type Axis = { lo: number; hi: number; ticks: number[]; label: (v: number) => string };

type Props = {
  width: number;
  height: number;
  x: Axis;
  y: { lo: number; hi: number; ticks?: number[]; label?: (v: number) => string };
  lines: Line[];
  limit?: { v: number; label: string; color?: string };
  bands?: [number, number][];                       // shaded x-ranges (breaks)
  pins?: number[];                                  // alert pins at x
  cone?: [number, number, number][];                // [x, lo, hi] prediction band
  coneColor?: string;
  now?: [number, number] | null;                    // current point, with halo
  nowColor?: string;
  gap?: number;                                     // break the line where x jumps by more than this
  compact?: boolean;                                // card size: fewer labels
  yRight?: boolean;
};

/** The console's one chart: phone styling (thin bone line, dashed red limit, shaded breaks, pins, halo on the
 *  current point), used for live heart rate, today's heart rate from the API and the readiness line. */
export function TimeChart(p: Props) {
  const { width, height, x: X, y: Y, compact } = p;
  if (width <= 0 || height <= 0) return null;
  const pad = { l: p.yRight ? 4 : compact ? 4 : 52, r: p.yRight ? 52 : 8, t: compact ? 8 : 12, b: compact ? 26 : 32 };
  const x = scaleLinear().domain([X.lo, X.hi]).range([pad.l, width - pad.r]);
  const y = scaleLinear().domain([Y.lo, Y.hi]).range([height - pad.b, pad.t]).clamp(true);
  const segs = (pts: [number, number][]) => {
    const out: [number, number][][] = [];
    let cur: [number, number][] = [];
    for (const q of pts) {
      if (cur.length && p.gap != null && q[0] - cur[cur.length - 1][0] > p.gap) { out.push(cur); cur = []; }
      cur.push(q);
    }
    if (cur.length) out.push(cur);
    return out;
  };
  const d = (pts: [number, number][]) => pts.map((q, i) => `${i ? "L" : "M"}${x(q[0]).toFixed(1)},${y(q[1]).toFixed(1)}`).join("");
  const cone = p.cone && p.cone.length > 1
    ? p.cone.map((q, i) => `${i ? "L" : "M"}${x(q[0])},${y(q[2])}`).join("") +
      p.cone.slice().reverse().map((q) => `L${x(q[0])},${y(q[1])}`).join("") + "Z"
    : null;
  const nowC = p.nowColor ?? C.bone;
  // keep x labels at least 64px apart
  const px = X.ticks.length > 1 ? (x(X.ticks[X.ticks.length - 1]) - x(X.ticks[0])) / (X.ticks.length - 1) : 999;
  const stride = Math.max(1, Math.ceil(64 / Math.max(1, px)));
  return (
    <svg width={width} height={height} className="tchart" role="img">
      {(Y.ticks ?? []).map((v) => (
        <g key={`y${v}`}>
          <line x1={pad.l} x2={width - pad.r} y1={y(v)} y2={y(v)} stroke={C.rule} strokeWidth={1} />
          {!compact && (
            <text x={p.yRight ? width - pad.r + 8 : pad.l - 10} y={y(v) + 6} className="ax"
              textAnchor={p.yRight ? "start" : "end"}>{Y.label ? Y.label(v) : v}</text>
          )}
        </g>
      ))}
      {(p.bands ?? []).map(([a, b], i) => (
        <rect key={`b${i}`} x={x(a)} width={Math.max(2, x(b) - x(a))} y={pad.t} height={height - pad.t - pad.b}
          fill={C.shade} fillOpacity={0.18} />
      ))}
      {p.limit && (
        <g>
          <line x1={pad.l} x2={width - pad.r} y1={y(p.limit.v)} y2={y(p.limit.v)} stroke={p.limit.color ?? C.ember}
            strokeWidth={1.5} strokeDasharray="5 5" />
          <text x={width - pad.r - 4} y={y(p.limit.v) - pad.t < 22 ? y(p.limit.v) + 20 : y(p.limit.v) - 8} className="ax lim" textAnchor="end"
            fill={p.limit.color ?? C.ember}>{p.limit.label}</text>
        </g>
      )}
      {cone && <path d={cone} fill={p.coneColor ?? C.orange} fillOpacity={0.3} />}
      {p.lines.map((l, i) => segs(l.pts).map((sg, j) => (
        <path key={`l${i}-${j}`} d={d(sg)} fill="none" stroke={l.color ?? C.bone} strokeWidth={l.width ?? 2.5}
          strokeOpacity={l.opacity ?? 1} strokeDasharray={l.dashed ? "6 5" : undefined} strokeLinejoin="round" strokeLinecap="round" />
      )))}
      {(p.pins ?? []).map((m, i) => (
        <g key={`p${i}`} transform={`translate(${x(m)},${pad.t})`}>
          <line y1={0} y2={height - pad.t - pad.b} stroke={C.ember} strokeWidth={1.5} strokeOpacity={0.6} />
          <circle r={6} fill={C.ember} />
        </g>
      ))}
      {p.now && (
        <g transform={`translate(${x(p.now[0])},${y(p.now[1])})`} style={{ transition: "transform 400ms var(--spring)" }}>
          <circle r={compact ? 14 : 20} fill={nowC} fillOpacity={0.12} className="halo" />
          <circle r={compact ? 8 : 11} fill={nowC} fillOpacity={0.25} />
          <circle r={compact ? 4.5 : 6} fill={nowC} />
        </g>
      )}
      {X.ticks.filter((_, i) => i % stride === 0).map((v, i) => (
        <text key={`x${v}`} x={x(v)} y={height - 6} className="ax"
          textAnchor={i === 0 && x(v) - pad.l < 30 ? "start" : x(v) > width - pad.r - 40 ? "end" : "middle"}>{X.label(v)}</text>
      ))}
    </svg>
  );
}

/** The phone's open-ended shift axis (Components/ShiftCharts.swift, Axis): the whole shift always fits. */
export const shiftAxis = (now: number): Axis => {
  const span = Math.max(1.5, now * 1.12 + 0.4);
  const step = span <= 7 ? 1 : span <= 35 ? 5 : span <= 100 ? 15 : span <= 200 ? 30 : 60;
  const ticks: number[] = [];
  for (let t = 0; t <= span + 1e-9; t += step) ticks.push(t);
  const label = (m: number) => {
    const v = Math.round(m);
    if (v === 0) return "0";
    if (v % 60 === 0) return `${v / 60}h`;
    return v >= 60 ? `${Math.floor(v / 60)}h${v % 60}` : `${v}m`;
  };
  return { lo: 0, hi: span, ticks, label };
};

/** A clock axis over epoch-ms, ticks on whole hours. */
export const clockAxis = (lo: number, hi: number, every = 2): Axis => {
  const ticks: number[] = [];
  const d = new Date(lo); d.setMinutes(0, 0, 0); d.setHours(d.getHours() + 1);
  for (let t = d.getTime(); t <= hi; t += 3600_000) if (new Date(t).getHours() % every === 0) ticks.push(t);
  const label = (t: number) => {
    const h = new Date(t).getHours();
    return h === 0 ? "12 AM" : h === 12 ? "12 PM" : h > 12 ? `${h - 12} PM` : `${h} AM`;
  };
  return { lo, hi, ticks, label };
};

/** Nice y range around the values (and the limit) with ticks every `step`. */
export const yRange = (vals: number[], step: number, extra: number[] = [], pad = 4) => {
  const all = vals.concat(extra).filter((v) => Number.isFinite(v));
  const lo = Math.floor((Math.min(...all) - pad) / step) * step;
  const hi = Math.ceil((Math.max(...all) + pad) / step) * step;
  const ticks: number[] = [];
  for (let v = lo; v <= hi; v += step) ticks.push(v);
  return { lo, hi, ticks };
};
