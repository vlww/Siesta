import { scaleLinear } from "d3-scale";
import { line, curveMonotoneX } from "d3-shape";
import { C } from "../theme";

export type HourHeat = { hour: number; hi: number; eff: number; zone: string };
const hourText = (h: number) => (h === 12 ? "12 PM" : h > 12 ? `${h - 12} PM` : `${h} AM`);

/** NWS heat index by hour with the Extreme caution / Danger bands, labelled directly. */
export function HeatCurve({ hours, width, height }: { hours: HourHeat[]; width: number; height: number }) {
  if (hours.length < 2 || width <= 0) return <div className="empty">Heat forecast unavailable</div>;
  const pad = { l: 8, r: 8, t: 36, b: 30 };
  const lo = Math.min(...hours.map((h) => h.hi)) - 4, hi = Math.max(118, Math.max(...hours.map((h) => h.hi)) + 4);
  const x = scaleLinear().domain([hours[0].hour, hours[hours.length - 1].hour]).range([pad.l, width - pad.r]);
  const y = scaleLinear().domain([lo, hi]).range([height - pad.b, pad.t]).clamp(true);
  const path = line<HourHeat>().x((d) => x(d.hour)).y((d) => y(d.hi)).curve(curveMonotoneX)(hours) ?? "";
  const danger = hours.find((h) => h.hi >= 103);
  return (
    <svg width={width} height={height} role="img" aria-label="Heat index by hour">
      <rect x={pad.l} width={width - pad.l - pad.r} y={y(103)} height={y(90) - y(103)} fill={C.orange} fillOpacity={0.12} />
      <rect x={pad.l} width={width - pad.l - pad.r} y={y(125)} height={y(103) - y(125)} fill={C.ember} fillOpacity={0.18} />
      <text x={width - pad.r - 6} y={y(103) + 22} textAnchor="end" className="axis-label" fill={C.orange}>Extreme caution</text>
      <text x={width - pad.r - 6} y={y(103) - 8} textAnchor="end" className="axis-label" fill={C.ember}>Danger</text>
      <path d={path} fill="none" stroke={C.bone} strokeWidth={3} />
      {danger && (
        <g>
          <line x1={x(danger.hour)} x2={x(danger.hour)} y1={pad.t - 6} y2={height - pad.b} stroke={C.ember} strokeWidth={2} />
          <text x={x(danger.hour) + 8} y={pad.t - 12} className="mark-label" fill={C.ember}>Danger from {hourText(danger.hour)}</text>
        </g>
      )}
      {hours.filter((h) => h.hour % 4 === 0).map((h, i, all) => (
        <text key={h.hour} x={x(h.hour)} y={height - 6} textAnchor={i === all.length - 1 ? "end" : i === 0 ? "start" : "middle"} className="axis-label">{hourText(h.hour)}</text>
      ))}
    </svg>
  );
}
