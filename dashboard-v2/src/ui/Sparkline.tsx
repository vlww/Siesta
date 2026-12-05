import { scaleLinear } from "d3-scale";
import { line, curveMonotoneX } from "d3-shape";
import { C } from "../theme";

export function Sparkline({ values, width, height, color = C.amber }: { values: number[]; width: number; height: number; color?: string }) {
  if (values.length < 2) return <svg width={width} height={height} />;
  const lo = Math.min(...values), hi = Math.max(...values);
  const x = scaleLinear().domain([0, values.length - 1]).range([4, width - 4]);
  const y = scaleLinear().domain([lo - 1, hi + 1]).range([height - 4, 4]);
  const d = line<number>().x((_, i) => x(i)).y((v) => y(v)).curve(curveMonotoneX)(values) ?? "";
  const peak = values.indexOf(hi);
  return (
    <svg width={width} height={height} aria-hidden>
      <path d={d} fill="none" stroke={color} strokeWidth={2.5} />
      <circle cx={x(0)} cy={y(values[0])} r={4} fill={C.bone} />
      <circle cx={x(peak)} cy={y(hi)} r={3} fill={color} />
    </svg>
  );
}
