import { C } from "../theme";

/** Thin depleting ring. frac 1 = full. */
export function Ring({ frac, size, color = C.bone, stroke = 6 }: { frac: number; size: number; color?: string; stroke?: number }) {
  const r = size / 2 - stroke;
  const circ = 2 * Math.PI * r;
  const f = Math.max(0, Math.min(1, frac));
  return (
    <svg width={size} height={size} className="ring" aria-hidden>
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={C.rule} strokeWidth={stroke} />
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={color} strokeWidth={stroke}
        strokeDasharray={`${circ * f} ${circ}`} transform={`rotate(-90 ${size / 2} ${size / 2})`}
        style={{ transition: "stroke-dasharray 300ms linear, stroke 300ms" }} />
    </svg>
  );
}
