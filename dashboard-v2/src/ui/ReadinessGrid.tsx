import { useState } from "react";
import { C, readinessColor } from "../theme";
import type { Wearer } from "../types";

const fmtDate = (d: string) => {
  const dt = new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8));
  return dt.toLocaleDateString(undefined, { month: "short", day: "numeric" });
};
const dayShift = (d: string, k: number) => {
  const dt = new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8) + k);
  return `${dt.getFullYear()}${String(dt.getMonth() + 1).padStart(2, "0")}${String(dt.getDate()).padStart(2, "0")}`;
};

type Props = { wearers: Wearer[]; width: number; height: number };

/** Workers x last 14 nights, colored by heat readiness, most at risk first. */
export function ReadinessGrid({ wearers, width, height }: Props) {
  const [tip, setTip] = useState<{ x: number; y: number; text: string; sub: string } | null>(null);
  const last = wearers.map((w) => w.date).filter(Boolean).sort().pop() as string | undefined;
  if (!last) return <div className="empty">No nights yet</div>;
  const dates = Array.from({ length: 14 }, (_, i) => dayShift(last, i - 13));
  const rows = [...wearers].sort((a, b) => (a.score ?? 999) - (b.score ?? 999));
  const labelW = 150, gap = 4;
  const cell = Math.max(28, Math.min(64, Math.floor((width - labelW) / 14) - gap));
  const rowH = Math.max(28, Math.min(44, cell, Math.floor((height - 36) / Math.max(1, rows.length)) - gap));
  return (
    <div className="grid-wrap" onMouseLeave={() => setTip(null)}>
      <svg width={labelW + 14 * (cell + gap)} height={36 + rows.length * (rowH + gap)} role="img" aria-label="Heat readiness by night">
        {dates.map((d, i) => (i % 2 === 1 || i === 13) && (
          <text key={d} x={labelW + i * (cell + gap) + (i === 13 ? cell : cell / 2)} y={22} className="grid-date" textAnchor={i === 13 ? "end" : "middle"}>
            {i === 13 ? "Last night" : fmtDate(d)}
          </text>
        ))}
        {rows.map((w, r) => {
          const byDate = new Map(w.history.map((n) => [n.date, n]));
          const yy = 36 + r * (rowH + gap);
          return (
            <g key={w.w}>
              <text x={0} y={yy + rowH / 2 + 7} className="grid-row-label">{w.label}</text>
              {dates.map((d, i) => {
                const n = byDate.get(d);
                const xx = labelW + i * (cell + gap);
                return (
                  <g key={d}
                    onMouseEnter={() => setTip(n && n.score != null
                      ? { x: xx + cell / 2, y: yy, text: `${w.label} · ${fmtDate(d)} · ${n.score}`, sub: n.reason ?? "Normal night" }
                      : { x: xx + cell / 2, y: yy, text: `${w.label} · ${fmtDate(d)}`, sub: "No data" })}>
                    <rect x={xx} y={yy} width={cell} height={rowH}
                      fill={n && n.score != null ? readinessColor(n.score) : C.surface} />
                    {n?.sick && <path d={`M${xx + cell - 14},${yy} L${xx + cell},${yy} L${xx + cell},${yy + 14} Z`} fill={C.bone} />}
                  </g>
                );
              })}
            </g>
          );
        })}
      </svg>
      {tip && (
        <div className="tip" style={{ left: tip.x, top: tip.y - 8 }}>
          <div className="tip-main">{tip.text}</div>
          <div className="tip-sub">{tip.sub}</div>
        </div>
      )}
    </div>
  );
}
