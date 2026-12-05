import { scaleLinear } from "d3-scale";
import { C, coreColor } from "../theme";

type Props = { core: number | null; height: number; width?: number; dim?: boolean; cone?: [number, number, number, number][] };

/** Core temp (est.) column with the next 10 minutes as a widening cone (mean ± 1.96·√v), as on the phone. */
export function Thermometer({ core, height, width = 300, dim, cone = [] }: Props) {
  const top = 14, bottom = height - 34, barW = 28, bx = 18;
  const y = scaleLinear().domain([36.8, 39]).range([bottom, top]).clamp(true);
  const fillTop = core != null ? y(core) : bottom;
  const marks = [{ v: 38.0, t: "limit", c: C.ember }, { v: 38.5, t: "stop", c: C.crimson }];
  const x0 = bx + barW + 8, x1 = width - 96;
  const xs = (i: number) => x0 + ((x1 - x0) * i) / Math.max(1, cone.length - 1);
  const band = cone.length > 1
    ? cone.map((p, i) => `${i ? "L" : "M"}${xs(i)},${y(p[3])}`).join("") +
      cone.slice().reverse().map((p, i) => `L${xs(cone.length - 1 - i)},${y(p[2])}`).join("") + "Z"
    : "";
  const mean = cone.map((p, i) => `${i ? "L" : "M"}${xs(i)},${y(p[1])}`).join("");
  const tip = cone[cone.length - 1];
  return (
    <svg width={width} height={height} className="thermo" role="img" aria-label="Core temp (est.) with the next 10 minutes">
      <rect x={bx} y={top} width={barW} height={bottom - top} fill={C.surface} stroke={C.rule} />
      <rect x={bx} y={fillTop} width={barW} height={bottom - fillTop}
        fill={core != null ? coreColor(core) : C.rule} fillOpacity={dim ? 0.4 : 1}
        style={{ transition: "y 300ms ease, height 300ms ease, fill 300ms ease" }} />
      {band && <path d={band} fill={coreColor(tip[1])} fillOpacity={dim ? 0.15 : 0.35} />}
      {mean && <path d={mean} fill="none" stroke={C.bone} strokeWidth={2} strokeDasharray="6 5" />}
      {tip && <text x={x1} y={bottom + 24} className="axis-label" textAnchor="end">+10 min</text>}
      {marks.map((m) => (
        <g key={m.v}>
          <line x1={bx - 6} x2={x1} y1={y(m.v)} y2={y(m.v)} stroke={m.c} strokeWidth={1.5} strokeDasharray="3 4" />
          <text x={x1 + 10} y={y(m.v) + 6} className="mark-label" fill={m.c}>{m.v.toFixed(1)} {m.t}</text>
        </g>
      ))}
      <text x={bx + barW / 2} y={height - 8} className="axis-label" textAnchor="middle">°C</text>
    </svg>
  );
}
