// /presenter/compare: the gym experiment as three side-by-side columns for a video clip (1920x1080).
// Every value is computed from data/rides_minute.json; same scales and x-axis in every column.
import { useEffect, useState } from "react";
import { api } from "../server";
import { C, coreColor } from "../theme";

type Row = [number, string, number, number, number, number, string];   // [min, clock, hr, skin, core, psi, phase]

const RIDES = [
  { key: "S1b", label: "T-shirt" },
  { key: "S2", label: "Two hoodies" },
  { key: "S3", label: "Two hoodies + breaks" },
];
const ALERT_RIDE = "S2";
const ALERT_MIN = 22;
const CORE_LIMIT = 38.0;
const X_MAX = 37;
const DRAW_S = 5;

// one track per signal, same y-range in every column
/** Half-up rounding: 37.985 shows as 37.99 (toFixed alone gives 37.98, a binary-float artifact). */
const fix = (v: number, d: number) => (Math.round(v * 10 ** d + 1e-6) / 10 ** d).toFixed(d);

const TRACKS = [
  { id: "hr", title: "Heart rate", unit: "bpm", lo: 60, hi: 180, ticks: [60, 120], col: 2, color: C.bone, fmt: (v: number) => `${Math.round(v)}` },
  { id: "skin", title: "Skin temp", unit: "°C", lo: 30, hi: 37, ticks: [30, 37], col: 3, color: C.cream, fmt: (v: number) => fix(v, 1) },
  { id: "core", title: "Core temp, est.", unit: "°C", lo: 37.0, hi: 38.4, ticks: [37, 38.4], col: 4, color: C.amber, fmt: (v: number) => fix(v, 2) },
] as const;

// column geometry (px, inside one column's SVG)
const W = 576;
const PAD_L = 56, PAD_R = 112;
const PW = W - PAD_L - PAD_R;
const TRACK_H = 148, TRACK_GAP = 50, TOP = 64;
const AXIS_H = 34;
const H = TOP + TRACKS.length * TRACK_H + (TRACKS.length - 1) * TRACK_GAP + AXIS_H;
const x = (m: number) => PAD_L + (m / X_MAX) * PW;
const trackTop = (i: number) => TOP + i * (TRACK_H + TRACK_GAP);
const delayAt = (m: number) => (m / X_MAX) * DRAW_S;

type Stats = {
  peakHr: number; peakCore: number; peakPsi: number; skinRise: number;
  overHr: number; cross: number | null; breaks: [number, number][];
};

function stats(rows: Row[], hrLimit: number): Stats {
  const breaks: [number, number][] = [];
  rows.forEach((r) => {
    if (r[6] !== "break") return;
    const last = breaks[breaks.length - 1];
    if (last && last[1] === r[0]) last[1] = r[0] + 1; else breaks.push([r[0], r[0] + 1]);
  });
  const crossRow = rows.find((r) => r[4] >= CORE_LIMIT);
  return {
    peakHr: Math.max(...rows.map((r) => r[2])),
    peakCore: Math.max(...rows.map((r) => r[4])),
    peakPsi: Math.max(...rows.map((r) => r[5])),
    skinRise: Math.max(...rows.map((r) => r[3])) - rows[0][3],   // peak skin temp over the start
    overHr: rows.filter((r) => r[2] > hrLimit).length,
    cross: crossRow ? crossRow[0] : null,
    breaks,
  };
}

const path = (pts: [number, number][]) => pts.map(([a, b], i) => `${i ? "L" : "M"}${a.toFixed(1)},${b.toFixed(1)}`).join("");

function Chart({ id, rows, st, hrLimit, alert }: { id: string; rows: Row[]; st: Stats; hrLimit: number; alert: boolean }) {
  const bottom = trackTop(TRACKS.length - 1) + TRACK_H;
  const end = rows[rows.length - 1][0];
  return (
    <svg width={W} height={H} className="cx-chart">
      <defs>
        <clipPath id={`draw-${id}`}>
          <rect x={0} y={0} height={H} className="cx-draw" />
        </clipPath>
      </defs>
      {/* break minutes, shaded across every track */}
      {st.breaks.map(([a, b]) => TRACKS.map((t, i) => (
        <rect key={`${a}-${t.id}`} x={x(a)} y={trackTop(i)} width={x(b) - x(a)} height={TRACK_H} fill={C.shade} opacity={0.2} />
      )))}
      {alert && (
        <g className="cx-pop" style={{ animationDelay: `${0.3 + delayAt(ALERT_MIN)}s` }}>
          <line x1={x(ALERT_MIN)} x2={x(ALERT_MIN)} y1={TOP - 44} y2={bottom} stroke={C.bone} strokeWidth={2} />
          <circle cx={x(ALERT_MIN)} cy={TOP - 44} r={6} fill={C.bone} />
          <text x={x(ALERT_MIN) + 14} y={TOP - 36} className="cx-pin">Siesta alert</text>
        </g>
      )}
      {TRACKS.map((t, i) => {
        const y0 = trackTop(i);
        const y = (v: number) => y0 + TRACK_H - ((v - t.lo) / (t.hi - t.lo)) * TRACK_H;
        const limit = t.id === "hr" ? hrLimit : t.id === "core" ? CORE_LIMIT : null;
        const pts: [number, number][] = rows.map((r) => [x(r[0]), y(r[t.col])]);
        const last = rows[rows.length - 1];
        const lastOver = limit != null && last[t.col] > limit;
        return (
          <g key={t.id}>
            <text x={PAD_L} y={y0 - 10} className="cx-track">{t.title}</text>
            <text x={PAD_L + PW + 8} y={y0 - 10} className="cx-unit">{t.unit}</text>
            <line x1={PAD_L} x2={PAD_L + PW} y1={y0 + TRACK_H} y2={y0 + TRACK_H} stroke={C.rule} />
            {t.ticks.map((v) => (
              <text key={v} x={PAD_L - 10} y={y(v) + 7} textAnchor="end" className="cx-tick">{v}</text>
            ))}
            {limit != null && (
              <>
                <line x1={PAD_L} x2={PAD_L + PW} y1={y(limit)} y2={y(limit)} stroke={C.muted} strokeDasharray="6 6" strokeWidth={1.5} />
                <text x={PAD_L - 10} y={y(limit) + 7} textAnchor="end" className="cx-tick lim">{t.id === "core" ? "Limit" : limit}</text>
                <clipPath id={`over-${id}-${t.id}`}><rect x={0} y={y0 - 20} width={W} height={y(limit) - y0 + 20} /></clipPath>
              </>
            )}
            <g clipPath={`url(#draw-${id})`}>
              <path d={path(pts)} fill="none" stroke={t.color} strokeWidth={3.5} strokeLinejoin="round" strokeLinecap="round" />
              {limit != null && (
                <path d={path(pts)} fill="none" stroke={C.ember} strokeWidth={3.5} strokeLinejoin="round" strokeLinecap="round"
                  clipPath={`url(#over-${id}-${t.id})`} />
              )}
            </g>
            {/* last value at the line's right end */}
            <g className="cx-pop" style={{ animationDelay: `${0.3 + delayAt(end)}s` }}>
              <circle cx={x(end)} cy={y(last[t.col])} r={5} fill={lastOver ? C.ember : t.color} />
              <text x={x(end) + 12} y={y(last[t.col]) + 9} className="cx-end" fill={lastOver ? C.ember : C.bone}>{t.fmt(last[t.col])}</text>
            </g>
            {t.id === "core" && st.cross != null && (() => {
              const r = rows.find((q) => q[0] === st.cross)!;
              const cy = y(r[4]);
              return (
                <g className="cx-pop" style={{ animationDelay: `${0.3 + delayAt(st.cross)}s` }}>
                  <text x={x(st.cross) - 14} y={cy - 19} textAnchor="end" className="cx-cross">{`38.0 °C · min ${st.cross}`}</text>
                  <circle cx={x(st.cross)} cy={cy} r={9} fill={C.ember} />
                </g>
              );
            })()}
          </g>
        );
      })}
      {[0, 10, 20, 30].map((m) => (
        <text key={m} x={x(m)} y={bottom + 28} textAnchor="middle" className="cx-tick">{m}</text>
      ))}
      <text x={PAD_L + PW + 8} y={bottom + 28} className="cx-unit">min</text>
    </svg>
  );
}

function StripeRow({ rows }: { rows: Row[] }) {
  const w = PW / X_MAX;
  return (
    <svg width={W} height={40} className="cx-stripes">
      {rows.map((r) => (
        <rect key={r[0]} x={PAD_L + r[0] * w} y={0} width={w + 0.5} height={40}
          fill={r[6] === "break" ? C.shade : r[4] >= CORE_LIMIT ? C.ember : coreColor(r[4])} />
      ))}
    </svg>
  );
}

export function Compare() {
  const [rides, setRides] = useState<Record<string, Row[]> | null>(null);
  const [age, setAge] = useState<number | null>(null);
  useEffect(() => {
    fetch(api("/api/rides")).then((r) => r.json()).then(setRides).catch(() => {});
    fetch(api("/api/me")).then((r) => r.json()).then((m) => setAge(typeof m.age === "number" ? m.age : 20)).catch(() => setAge(20));
  }, []);
  if (!rides || age == null) return <div className="cx" />;
  const hrLimit = 180 - age;
  return (
    <div className="cx">
      {RIDES.map((rd) => {
        const rows = rides[rd.key] ?? [];
        if (!rows.length) return <section key={rd.key} className="cx-col" />;
        const st = stats(rows, hrLimit);
        const over = st.cross != null;
        const cells: [string, string, string, boolean][] = [
          ["Peak HR", `${Math.round(st.peakHr)}`, "bpm", st.peakHr > hrLimit],
          ["Peak core (est.)", fix(st.peakCore, 2), "°C", st.peakCore >= CORE_LIMIT],
          ["Peak strain (PSI)", fix(st.peakPsi, 1), "", false],
          ["Skin temp rise", `+${fix(st.skinRise, 1)}`, "°C", false],
          ["Minutes over HR limit", `${st.overHr}`, "min", st.overHr > 0],
          ["Time to 38.0 °C", over ? `${st.cross}` : "Never", over ? "min" : "", over],
        ];
        return (
          <section key={rd.key} className="cx-col">
            <header className="cx-head">
              <h2>{rd.label}</h2>
              <span className={`cx-chip ${over ? "over" : "under"}`}>{over ? `Over limit at ${st.cross} min` : "Under limit"}</span>
            </header>
            <Chart id={rd.key} rows={rows} st={st} hrLimit={hrLimit} alert={rd.key === ALERT_RIDE} />
            <StripeRow rows={rows} />
            <div className="cx-stats">
              {cells.map(([k, v, u, red]) => (
                <div key={k}>
                  <b className={red ? "red" : ""}>{v}{u && <small>{u}</small>}</b>
                  <span>{k}</span>
                </div>
              ))}
            </div>
          </section>
        );
      })}
    </div>
  );
}
