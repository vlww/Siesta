import { C, strainColor } from "../theme";
import type { Stripe } from "../types";

type Props = { stripes: Stripe[]; width: number; height: number; minCols?: number; labels?: { start: string; now: string } };

/** Shift heat stripes: one stripe per minute, colored by heat strain; break minutes in shade. */
export function Stripes({ stripes, width, height, minCols = 60, labels }: Props) {
  const cols = Math.max(minCols, stripes.length);
  const w = width / cols;
  const lh = labels ? 28 : 0;
  return (
    <svg width={width} height={height + lh} className="stripes" role="img" aria-label="Shift heat stripes">
      <rect x={0} y={0} width={width} height={height} fill={C.surface} />
      {stripes.map((s, i) => (
        <rect key={i} x={i * w} y={0} width={Math.ceil(w) + 0.5} height={height} fill={s.rest ? C.shade : strainColor(s.s)} />
      ))}
      {labels && stripes.length > 0 && (
        <>
          <text x={0} y={height + 22} className="axis-label">{labels.start}</text>
          <text x={Math.min(width, stripes.length * w)} y={height + 22} className="axis-label"
            textAnchor={stripes.length * w > width - 80 ? "end" : "middle"}>{labels.now}</text>
        </>
      )}
    </svg>
  );
}
