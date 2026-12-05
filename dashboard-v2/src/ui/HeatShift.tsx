import { scaleLinear } from "d3-scale";
import { line, curveMonotoneX } from "d3-shape";
import { C, heatColor } from "../theme";
import type { HourHeat } from "../types";
import type { Block } from "../logic";

const hourText = (h: number) => (h === 0 ? "12 AM" : h === 12 ? "12 PM" : h > 12 ? `${h - 12} PM` : `${h} AM`);

export type Shifted = { label: string; add: number; color: string };

/** Today's NWS heat index by hour, with readiness-adjusted "your heat" curves (dashed) and, optionally,
 *  a plan bar (work / reset / cool-down) aligned under the 8 AM – 4 PM part of the day. */
export function HeatShift({ hours, width, height, shifted = [], plan, planZoneColor }: {
  hours: HourHeat[]; width: number; height: number; shifted?: Shifted[]; plan?: Block[] | null; planZoneColor?: string;
}) {
  if (hours.length < 2 || width <= 0) return null;
  const planH = plan ? 44 : 0;
  const pad = { l: 8, r: 150, t: 40, b: 36 + planH };
  const maxAdd = Math.max(0, ...shifted.map((s) => s.add));
  const lo = Math.min(...hours.map((h) => h.hi)) - 4;
  const hi = Math.max(118, Math.max(...hours.map((h) => h.hi)) + maxAdd + 4);
  const x = scaleLinear().domain([hours[0].hour, hours[hours.length - 1].hour]).range([pad.l, width - pad.r]);
  const y = scaleLinear().domain([lo, hi]).range([height - pad.b, pad.t]).clamp(true);
  const mk = (add: number) => line<HourHeat>().x((d) => x(d.hour)).y((d) => y(d.hi + add)).curve(curveMonotoneX)(hours) ?? "";
  const last = hours[hours.length - 1];
  const peak = hours.reduce((a, b) => (b.hi > a.hi ? b : a));
  const danger = hours.find((h) => h.hi >= 103);
  // hour labels at least 72px apart
  const pxHour = (width - pad.l - pad.r) / Math.max(1, last.hour - hours[0].hour);
  const every = [1, 2, 3, 4, 6].find((e) => e * pxHour >= 72) ?? 6;
  // plan blocks at their real clock time (minutes after 8 AM), clipped to the hours on the chart
  const h0 = hours[0].hour, h1 = last.hour;
  const planRects = (plan ?? []).map((b) => {
    const a = Math.max(h0, 8 + b.x / 60), e = Math.min(h1, 8 + (b.x + b.w) / 60);
    return e > a ? { b, x0: x(a), x1: x(e) } : null;
  }).filter((r): r is { b: Block; x0: number; x1: number } => r != null);
  // labels at the right end, nudged apart
  const ends = [{ label: "Heat index", y: y(last.hi), color: C.bone }, ...shifted.map((s) => ({ label: s.label, y: y(last.hi + s.add), color: s.color }))]
    .sort((a, b) => a.y - b.y);
  for (let i = 1; i < ends.length; i++) if (ends[i].y - ends[i - 1].y < 24) ends[i].y = ends[i - 1].y + 24;
  return (
    <svg width={width} height={height} role="img" aria-label="Heat index today">
      <rect x={pad.l} width={width - pad.l - pad.r} y={y(103)} height={y(90) - y(103)} fill={C.orange} fillOpacity={0.1} />
      <rect x={pad.l} width={width - pad.l - pad.r} y={y(125)} height={Math.max(0, y(103) - y(125))} fill={C.ember} fillOpacity={0.16} />
      <text x={pad.l + 8} y={y(103) - 10} className="ax" fill={C.ember}>Danger</text>
      <text x={pad.l + 8} y={y(103) + 26} className="ax" fill={C.orange}>Extreme caution</text>
      {shifted.map((s) => <path key={s.label} d={mk(s.add)} fill="none" stroke={s.color} strokeWidth={2.5} strokeDasharray="7 6" />)}
      <path d={mk(0)} fill="none" stroke={C.bone} strokeWidth={3} />
      {danger && <line x1={x(danger.hour)} x2={x(danger.hour)} y1={pad.t - 8} y2={height - pad.b} stroke={C.ember} strokeWidth={1.5} />}
      {danger && <text x={x(danger.hour) + 8} y={pad.t - 16} className="ax" fill={C.ember}>Danger from {hourText(danger.hour)}</text>}
      <g transform={`translate(${x(peak.hour)},${y(peak.hi)})`}>
        <circle r={6} fill={heatColor(peak.hi)} />
        <text y={-14} textAnchor="middle" className="ax num" fill={heatColor(peak.hi)}>{Math.round(peak.hi)}°</text>
      </g>
      {ends.map((e) => <text key={e.label} x={width - pad.r + 12} y={e.y + 6} className="ax" fill={e.color}>{e.label}</text>)}
      {hours.filter((h) => h.hour % every === 0).map((h, i) => (
        <text key={h.hour} x={x(h.hour)} y={height - pad.b + 26} textAnchor={i === 0 && x(h.hour) - pad.l < 30 ? "start" : "middle"} className="ax">{hourText(h.hour)}</text>
      ))}
      {plan && (
        <g transform={`translate(0,${height - planH + 8})`}>
          {planRects.length === 0 && <text x={pad.l} y={20} className="ax">Work day over</text>}
          {planRects.map(({ b, x0, x1 }, i) => {
            const rest = b.kind !== "work", cool = b.kind === "cooldown";
            return <rect key={i} x={x0} y={rest && !cool ? 6 : 0} width={Math.max(rest ? 3 : 1, x1 - x0 - (rest ? 0 : 2))}
              height={rest && !cool ? 18 : 30} fill={rest ? C.shade : planZoneColor ?? C.ember} fillOpacity={rest && !cool ? 0.75 : 1} />;
          })}
          <rect x={width - pad.r + 12} y={4} width={14} height={14} fill={planZoneColor ?? C.ember} />
          <text x={width - pad.r + 32} y={17} className="ax">Work</text>
          <rect x={width - pad.r + 80} y={4} width={14} height={14} fill={C.shade} />
          <text x={width - pad.r + 100} y={17} className="ax">Break</text>
        </g>
      )}
    </svg>
  );
}

export const zoneColor = (z: string) => (z === "Extreme danger" ? C.crimson : z === "Danger" ? C.ember : z === "Extreme caution" ? C.orange : C.amber);
