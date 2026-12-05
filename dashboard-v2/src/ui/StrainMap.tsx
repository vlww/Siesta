import { scaleLinear } from "d3-scale";
import { C } from "../theme";

const X0 = 36.8, X1 = 39.5, Y0 = 60, Y1 = 190;
const strainAt = (c: number, h: number) => (5 * (c - 37.1)) / 2.4 + (5 * (h - 68)) / 112;

type P = [number, number];
/** Clip polygon to the half-plane where f(p) >= 0 (f linear). */
function clip(poly: P[], f: (p: P) => number): P[] {
  const out: P[] = [];
  for (let i = 0; i < poly.length; i++) {
    const a = poly[i], b = poly[(i + 1) % poly.length];
    const fa = f(a), fb = f(b);
    if (fa >= 0) out.push(a);
    if (fa >= 0 !== fb >= 0) {
      const t = fa / (fa - fb);
      out.push([a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])]);
    }
  }
  return out;
}

const ZONES = [
  { name: "Low", lo: -99, hi: 5, color: C.amber, alpha: 0.05 },
  { name: "Moderate", lo: 5, hi: 7, color: C.orange, alpha: 0.15 },
  { name: "High", lo: 7, hi: 9, color: C.ember, alpha: 0.25 },
  { name: "Very high", lo: 9, hi: 99, color: C.crimson, alpha: 0.4 },
];

type Props = { path: [number, number, number][]; width: number; height: number; trailMin?: number };

export function StrainMap({ path, width, height, trailMin = 10 }: Props) {
  const pad = { l: 8, r: 8, t: 8, b: 34 };
  const x = scaleLinear().domain([X0, X1]).range([pad.l, width - pad.r]).clamp(true);
  const y = scaleLinear().domain([Y0, Y1]).range([height - pad.b, pad.t]).clamp(true);
  const rect: P[] = [[X0, Y0], [X1, Y0], [X1, Y1], [X0, Y1]];
  const fields = ZONES.map((z) => {
    let poly = clip(rect, ([c, h]) => strainAt(c, h) - z.lo);
    poly = clip(poly, ([c, h]) => z.hi - strainAt(c, h));
    return { ...z, poly };
  });
  const last = path.length ? path[path.length - 1] : null;
  const trail = last ? path.filter((p) => p[0] > last[0] - trailMin) : [];
  // label positions: along the diagonal, inside each field
  // each label sits inside its own field (heat strain 5 / 7 / 9 boundaries are straight lines)
  const labelAt: Record<string, P> = { Low: [37.2, 72], Moderate: [37.45, 180], High: [38.42, 180], "Very high": [39.2, 180] };
  return (
    <svg width={width} height={height} className="strain-map" role="img" aria-label="Heat strain map">
      {fields.map((f) => f.poly.length > 2 && (
        <polygon key={f.name} points={f.poly.map(([c, h]) => `${x(c)},${y(h)}`).join(" ")} fill={f.color} fillOpacity={f.alpha} />
      ))}
      {fields.map((f) => (
        <text key={f.name + "t"} x={x(labelAt[f.name][0])} y={y(labelAt[f.name][1])} className="zone-label" textAnchor="middle">{f.name}</text>
      ))}
      {trail.slice(1).map((p, i) => {
        const a = trail[i];
        const age = last![0] - p[0];
        return (
          <line key={p[0]} x1={x(a[1])} y1={y(a[2])} x2={x(p[1])} y2={y(p[2])} stroke={C.bone}
            strokeOpacity={Math.max(0.08, 0.85 * (1 - age / trailMin))} strokeWidth={3} strokeLinecap="round" />
        );
      })}
      {last && (
        <g style={{ transition: "transform 300ms ease" }} transform={`translate(${x(last[1])},${y(last[2])})`}>
          <circle r={22} fill={C.bone} fillOpacity={0.12} />
          <circle r={12} fill={C.bone} fillOpacity={0.22} />
          <circle r={7} fill={C.bone} />
        </g>
      )}
      <text x={pad.l} y={height - 8} className="axis-label">Core temp (est.) →</text>
      <text x={width - pad.r} y={height - 8} className="axis-label" textAnchor="end">↑ Heart rate</text>
    </svg>
  );
}
