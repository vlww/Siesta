import { scaleLinear } from "d3-scale";
import { C, coreColor } from "../theme";

type Props = { core: number | null; height: number; width?: number; dim?: boolean };

export function Thermometer({ core, height, width = 150, dim }: Props) {
  const top = 14, bottom = height - 34, barW = 28, bx = 18;
  const y = scaleLinear().domain([36.5, 40]).range([bottom, top]).clamp(true);
  const fillTop = core != null ? y(core) : bottom;
  const marks = [{ v: 38.0, t: "limit" }, { v: 38.5, t: "stop" }];
  return (
    <svg width={width} height={height} className="thermo" role="img" aria-label="Core temp (est.)">
      <rect x={bx} y={top} width={barW} height={bottom - top} fill={C.surface} stroke={C.rule} />
      <rect x={bx} y={fillTop} width={barW} height={bottom - fillTop}
        fill={core != null ? coreColor(core) : C.rule} fillOpacity={dim ? 0.4 : 1}
        style={{ transition: "y 300ms ease, height 300ms ease, fill 300ms ease" }} />
      {marks.map((m) => (
        <g key={m.v}>
          <line x1={bx - 6} x2={bx + barW + 6} y1={y(m.v)} y2={y(m.v)} stroke={C.bone} strokeWidth={2} />
          <text x={bx + barW + 14} y={y(m.v) + 6} className="mark-label">{m.v.toFixed(1)} {m.t}</text>
        </g>
      ))}
      <text x={bx + barW / 2} y={height - 8} className="axis-label" textAnchor="middle">°C</text>
    </svg>
  );
}
