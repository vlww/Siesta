// Animated flat icons for the overlay boxes. Every icon draws in a 400x260 viewBox and takes t (seconds since it appeared).
import React from "react";
import TL from "./timeline.json";

const C = {
  bg: "#110807", surface: "#1b0e0b", rule: "#33201b", off: "#4a2e27",
  bone: "#f3e9df", muted: "#a8968c", amber: "#f2b45a", orange: "#ef7a2a", ember: "#e0401c", crimson: "#b0120c", shade: "#8db7b9",
};
const NUM = "'Baloo 2', system-ui, sans-serif";
const clamp = (x: number, a = 0, b = 1) => Math.max(a, Math.min(b, x));
const ease = (x: number) => 1 - Math.pow(1 - clamp(x), 3);
type IP = { t: number; e: Record<string, any> };

// pictogram person: head + rounded body, origin at the chest
function Person({ x, y, s = 1, fill = C.bone, hat }: { x: number; y: number; s?: number; fill?: string; hat?: string }) {
  return (
    <g transform={`translate(${x} ${y}) scale(${s})`}>
      <circle cx={0} cy={-24} r={10} fill={fill} />
      <rect x={-14} y={-11} width={28} height={40} rx={10} fill={fill} />
      {hat && <g fill={hat}><path d="M-12,-27 a12,11 0 0 1 24,0 z" /><rect x={-16} y={-29} width={32} height={4.5} rx={2} /></g>}
    </g>
  );
}

function Sun({ x, y, r, t, color = C.amber, rays = 10 }: { x: number; y: number; r: number; t: number; color?: string; rays?: number }) {
  return (
    <g transform={`translate(${x} ${y})`}>
      <g transform={`rotate(${t * 24})`}>
        {Array.from({ length: rays }, (_, i) => (
          <rect key={i} x={-r * 0.09} y={-r * 1.75} width={r * 0.18} height={r * 0.5} rx={r * 0.09} fill={color} transform={`rotate(${(360 / rays) * i})`} />
        ))}
      </g>
      <circle r={r} fill={color} />
    </g>
  );
}

function Thermo({ x, y, h, t, level = 0.85, color = C.ember }: { x: number; y: number; h: number; t: number; level?: number; color?: string }) {
  const k = 0.18 + (level - 0.18) * ease(t / 1.6) + 0.015 * Math.sin(t * 3);
  const w = 30, bulb = 27;
  return (
    <g transform={`translate(${x} ${y})`}>
      <rect x={-w / 2} y={0} width={w} height={h} rx={w / 2} fill={C.surface} stroke={C.bone} strokeWidth={5} />
      <circle cx={0} cy={h + 8} r={bulb} fill={C.surface} stroke={C.bone} strokeWidth={5} />
      <circle cx={0} cy={h + 8} r={bulb - 9} fill={color} />
      <rect x={-6} y={h - (h - 14) * k} width={12} height={(h - 14) * k + 6} rx={6} fill={color} />
      {[0.25, 0.5, 0.75].map((q) => <rect key={q} x={w / 2 + 8} y={h * (1 - q)} width={14} height={4} rx={2} fill={C.muted} />)}
    </g>
  );
}

export function BandGlyph({ color, t = 0, flash = 0 }: { color: string | null; t?: number; flash?: number }) {
  const led = color ?? "#3a3432";
  const pulse = color ? 0.22 + 0.08 * Math.sin(t * 4) : 0;
  return (
    <svg viewBox="0 0 120 160" width="100%" height="100%">
      <rect x={38} y={0} width={44} height={160} rx={6} fill="#2a2625" />
      {Array.from({ length: 13 }, (_, i) => <rect key={i} x={38} y={6 + i * 12} width={44} height={2} fill="#1c1918" />)}
      <rect x={21} y={41} width={78} height={78} rx={22} fill="#141211" stroke="#3d3735" strokeWidth={3} />
      <rect x={34} y={54} width={52} height={52} rx={15} fill="#1d1a19" />
      {color && <circle cx={60} cy={80} r={21 + flash * 26} fill={led} opacity={pulse * (1 - flash * 0.6) + flash * 0.25} />}
      <circle cx={60} cy={80} r={10} fill={led} />
      {color && <circle cx={57} cy={77} r={3} fill="#ffffff" opacity={0.75} />}
    </svg>
  );
}

// ---------- icons ----------
function People({ t }: IP) {
  const cols = 10, rows = 4, n = cols * rows, lit = Math.round(ease(t / 1.8) * n);
  const order = Array.from({ length: n }, (_, i) => (i * 17) % n);        // light them up scattered, not row by row
  return (
    <g>
      {order.map((idx, rank) => {
        const cx = idx % cols, cy = Math.floor(idx / cols), on = rank < lit;
        return <Person key={idx} x={38 + cx * 36} y={52 + cy * 58 + (on ? Math.sin(t * 2.4 + idx) * 1.6 : 0)} s={0.78} fill={on ? C.ember : C.off} />;
      })}
    </g>
  );
}

function Worker({ t }: IP) {
  const drop = (ph: number) => { const u = (t * 0.9 + ph) % 1; return { y: -30 + u * 46, o: (1 - u) * clamp(u * 5) }; };
  const d1 = drop(0), d2 = drop(0.5);
  return (
    <g>
      <Sun x={312} y={70} r={30} t={t} />
      <g transform={`translate(170 ${150 + Math.sin(t * 2) * 2.5})`}>
        <Person x={0} y={0} s={3.4} hat={C.amber} />
        <path d={`M62,${d1.y} q9,13 0,19 q-9,-6 0,-19z`} fill={C.shade} opacity={d1.o} />
        <path d={`M-64,${d2.y} q9,13 0,19 q-9,-6 0,-19z`} fill={C.shade} opacity={d2.o} />
      </g>
    </g>
  );
}

function limb(x: number, y: number, a1: number, a2: number, l1: number, l2: number, color: string, w = 17) {
  const x1 = x + Math.sin(a1) * l1, y1 = y + Math.cos(a1) * l1;
  const x2 = x1 + Math.sin(a2) * l2, y2 = y1 + Math.cos(a2) * l2;
  return <polyline points={`${x},${y} ${x1},${y1} ${x2},${y2}`} fill="none" stroke={color} strokeWidth={w} strokeLinecap="round" strokeLinejoin="round" />;
}
function Runner({ t }: IP) {
  const p = t * 8.5, s = Math.sin(p), c = Math.cos(p);
  const bob = Math.abs(c) * 6;
  return (
    <g>
      {[0, 1, 2].map((i) => { const u = (t * 1.4 + i / 3) % 1; return <rect key={i} x={110 - u * 90} y={84 + i * 34} width={46} height={6} rx={3} fill={C.muted} opacity={(1 - u) * 0.8} />; })}
      <rect x={90} y={226} width={230} height={5} rx={2.5} fill={C.rule} />
      <g transform={`translate(212 ${132 - bob})`}>
        {limb(-6, 14, -s * 0.95, -s * 0.95 - 0.75 - 0.35 * c, 40, 40, C.muted)}
        {limb(8, -42, s * 0.9, s * 0.9 + 1.3, 30, 28, C.muted, 15)}
        <line x1={10} y1={-46} x2={-6} y2={14} stroke={C.bone} strokeWidth={22} strokeLinecap="round" />
        <circle cx={22} cy={-74} r={17} fill={C.bone} />
        {limb(-6, 14, s * 0.95, s * 0.95 - 0.75 + 0.35 * c, 40, 40, C.bone)}
        {limb(8, -42, -s * 0.9, -s * 0.9 + 1.3, 30, 28, C.bone, 15)}
      </g>
    </g>
  );
}

function Football({ t }: IP) {
  return (
    <g transform={`translate(200 ${130 + Math.sin(t * 2.6) * 10}) rotate(${-24 + Math.sin(t * 1.9) * 12})`}>
      <path d="M-98,0 C-60,-62 60,-62 98,0 C60,62 -60,62 -98,0z" fill={C.orange} />
      <path d="M-70,-30 q14,30 0,60 M70,-30 q-14,30 0,60" fill="none" stroke={C.bone} strokeWidth={6} />
      <rect x={-40} y={-4} width={80} height={8} rx={4} fill={C.bone} />
      {[-28, -9, 9, 28].map((x) => <rect key={x} x={x - 3} y={-15} width={6} height={30} rx={3} fill={C.bone} />)}
    </g>
  );
}

function Basketball({ t }: IP) {
  const b = Math.abs(Math.sin(t * 3.6)), y = 178 - b * 104, sq = b < 0.12 ? 1 - (0.12 - b) * 1.4 : 1;
  return (
    <g>
      <ellipse cx={200} cy={236} rx={52 - b * 22} ry={7} fill="#000" opacity={0.35 - b * 0.2} />
      <g transform={`translate(200 ${y}) scale(${2 - sq} ${sq}) rotate(${t * 70})`}>
        <circle r={54} fill={C.amber} />
        <path d="M-54,0 H54 M0,-54 V54 M-38,-38 q38,38 0,76 M38,-38 q-38,38 0,76" fill="none" stroke={C.bg} strokeWidth={5} />
      </g>
    </g>
  );
}

function Baseball({ t }: IP) {
  const x = 200 + Math.sin(t * 1.7) * 34, y = 132 + Math.cos(t * 2.3) * 14;
  return (
    <g>
      {[0, 1, 2].map((i) => <rect key={i} x={x - 150 - i * 12} y={y - 30 + i * 30} width={56 - i * 10} height={6} rx={3} fill={C.muted} opacity={0.7 - i * 0.15} />)}
      <g transform={`translate(${x} ${y}) rotate(${t * 150})`}>
        <circle r={62} fill={C.bone} />
        <path d="M-42,-46 q30,46 0,92 M42,-46 q-30,46 0,92" fill="none" stroke={C.ember} strokeWidth={5} />
        {[-30, -15, 0, 15, 30].map((d) => <g key={d} stroke={C.ember} strokeWidth={4} strokeLinecap="round"><line x1={-34} y1={d} x2={-22} y2={d - 3} /><line x1={34} y1={d} x2={22} y2={d - 3} /></g>)}
      </g>
    </g>
  );
}

function Heat({ t }: IP) {
  return <g><Sun x={140} y={126} r={50} t={t} /><Thermo x={292} y={34} h={150} t={t} /></g>;
}

function Capitol({ t }: IP) {
  const u = (t * 1.1) % 1, ang = u < 0.25 ? -42 + (u / 0.25) * 42 : -42 * ease((u - 0.25) / 0.6) * (u < 0.85 ? 1 : 1) + 0;
  const swing = u < 0.25 ? ang : -42 * ease((u - 0.25) / 0.75);
  const hit = u >= 0.25 && u < 0.4 ? 1 - (u - 0.25) / 0.15 : 0;
  return (
    <g>
      <g fill={C.bone}>
        <rect x={52} y={212} width={196} height={14} rx={3} />
        <rect x={64} y={196} width={172} height={12} rx={3} />
        {[0, 1, 2, 3, 4].map((i) => <rect key={i} x={74 + i * 35} y={128} width={14} height={66} rx={3} />)}
        <path d="M58,122 L150,82 L242,122z" />
        <path d="M118,84 a32,34 0 0 1 64,0z" />
        <rect x={147} y={26} width={5} height={28} />
      </g>
      <path d="M152,28 l26,7 l-26,7z" fill={C.ember} />
      <g transform={`translate(378 196) rotate(${swing})`}>
        <rect x={-96} y={-7} width={96} height={14} rx={7} fill={C.amber} />
        <rect x={-122} y={-34} width={38} height={68} rx={9} fill={C.amber} />
      </g>
      <rect x={236} y={228} width={74} height={14} rx={5} fill={C.muted} />
      {hit > 0 && [-1, 0, 1].map((i) => <rect key={i} x={270 + i * 30} y={196 - hit * 6} width={5} height={16} rx={2.5} fill={C.amber} opacity={hit} transform={`rotate(${i * 28} ${270 + i * 30} 212)`} />)}
    </g>
  );
}

function NoWater({ t, e }: IP) {
  const k = ease((t - (e.strike ?? 0.4)) / 0.5);
  const wob = Math.sin(t * 3) * 3;
  const R = 104, len = 2 * Math.PI * R;
  return (
    <g>
      <path d={`M200,${34 + wob} C200,${34 + wob} 132,128 132,172 a68,68 0 0 0 136,0 C268,128 200,${34 + wob} 200,${34 + wob}z`} fill={C.shade} />
      <path d="M160,176 a40,40 0 0 0 30,36" fill="none" stroke={C.bone} strokeWidth={8} strokeLinecap="round" opacity={0.8} />
      <circle cx={200} cy={138} r={R} fill="none" stroke={C.ember} strokeWidth={14} strokeDasharray={`${len * k} ${len}`} transform="rotate(-135 200 138)" />
      <line x1={200 - R * 0.707} y1={138 - R * 0.707} x2={200 - R * 0.707 + 2 * R * 0.707 * k} y2={138 - R * 0.707 + 2 * R * 0.707 * k} stroke={C.ember} strokeWidth={14} strokeLinecap="round" opacity={k > 0 ? 1 : 0} />
    </g>
  );
}

function Nap({ t }: IP) {
  const br = Math.sin(t * 1.6) * 2.5;
  return (
    <g>
      <path d="M70,120 a130,104 0 0 1 260,0z" fill={C.shade} />
      <path d="M70,120 q32,-26 65,0 q32,-26 65,0 q32,-26 65,0 q32,-26 65,0z" fill={C.surface} opacity={0.35} />
      <rect x={197} y={16} width={6} height={200} rx={3} fill={C.muted} />
      <rect x={60} y={222} width={280} height={6} rx={3} fill={C.rule} />
      <circle cx={112} cy={196} r={20} fill={C.bone} />
      <rect x={138} y={176 - br} width={150} height={40 + br} rx={20} fill={C.bone} />
      {[0, 1, 2].map((i) => {
        const u = (t * 0.45 + i / 3) % 1;
        return <text key={i} x={96 - u * 34} y={166 - u * 96} fontFamily={NUM} fontWeight={800} fontSize={24 + u * 26} fill={C.bone} opacity={(1 - u) * clamp(u * 6)}>z</text>;
      })}
    </g>
  );
}

function Clock({ t }: IP) {
  const k = ease(t / 1.4), a = k * 83, r = 92, cx = 200, cy = 130;
  const rad = ((a - 90) * Math.PI) / 180, x = cx + Math.cos(rad) * r, y = cy + Math.sin(rad) * r;
  return (
    <g>
      <circle cx={cx} cy={cy} r={r + 12} fill={C.surface} stroke={C.bone} strokeWidth={8} />
      <path d={`M${cx},${cy} L${cx},${cy - r} A${r},${r} 0 0 1 ${x},${y}z`} fill={C.shade} />
      {Array.from({ length: 12 }, (_, i) => <rect key={i} x={cx - 2.5} y={cy - r - 2} width={5} height={14} rx={2.5} fill={C.muted} transform={`rotate(${i * 30} ${cx} ${cy})`} />)}
      <line x1={cx} y1={cy} x2={cx + Math.cos(rad) * (r - 16)} y2={cy + Math.sin(rad) * (r - 16)} stroke={C.bone} strokeWidth={8} strokeLinecap="round" />
      <circle cx={cx} cy={cy} r={9} fill={C.bone} />
    </g>
  );
}

const HEART = "M0,34 C-58,-6 -46,-58 -18,-58 C-6,-58 0,-48 0,-40 C0,-48 6,-58 18,-58 C46,-58 58,-6 0,34z";
function Heart({ t }: IP) {
  const u = (t * 1.25) % 1, beat = u < 0.12 ? u / 0.12 : u < 0.3 ? 1 - (u - 0.12) / 0.18 : 0;
  const pts = "20,150 110,150 128,118 146,186 166,96 184,170 198,150 380,150";
  const L = 560, k = (t * 0.7) % 1;
  return (
    <g>
      <polyline points={pts} fill="none" stroke={C.rule} strokeWidth={6} strokeLinejoin="round" />
      <polyline points={pts} fill="none" stroke={C.amber} strokeWidth={6} strokeLinejoin="round" strokeLinecap="round" strokeDasharray={`120 ${L}`} strokeDashoffset={120 - k * (L + 120)} />
      <g transform={`translate(276 ${118}) scale(${1.25 + beat * 0.14})`}><path d={HEART} fill={C.ember} /></g>
    </g>
  );
}

function Early({ t }: IP) {
  const k = clamp(t / 1.5), W = 320, x0 = 40, y0 = 222, lim = 62, brk = 0.6;
  const pts = Array.from({ length: 41 }, (_, i) => { const q = i / 40; return [x0 + q * W, y0 - 190 * Math.pow(q, 1.7)] as [number, number]; });
  const shown = pts.filter((_, i) => i / 40 <= Math.min(k, brk));
  const after = pts.filter((_, i) => i / 40 >= brk);
  const bx = x0 + brk * W, by = y0 - 190 * Math.pow(brk, 1.7), s = ease((t - 1.0) / 0.5);
  return (
    <g>
      <line x1={x0} x2={x0 + W} y1={lim} y2={lim} stroke={C.ember} strokeWidth={5} strokeDasharray="14 10" />
      <polyline points={after.map((p) => p.join(",")).join(" ")} fill="none" stroke={C.off} strokeWidth={6} strokeDasharray="4 12" strokeLinecap="round" />
      <polyline points={shown.map((p) => p.join(",")).join(" ")} fill="none" stroke={C.amber} strokeWidth={8} strokeLinecap="round" strokeLinejoin="round" />
      <g opacity={s} transform={`translate(${bx} ${by}) scale(${0.6 + 0.4 * s})`}>
        <circle r={30} fill={C.shade} />
        <path d="M-13,1 l9,10 l17,-20" fill="none" stroke={C.bg} strokeWidth={8} strokeLinecap="round" strokeLinejoin="round" />
      </g>
    </g>
  );
}

function Combo({ t }: IP) {
  const fl = 1 + 0.04 * Math.sin(t * 9) + 0.02 * Math.sin(t * 17), sk = 3 * Math.sin(t * 7);
  const cols = ["#3fbf6a", "#f2c84b", "#e0401c", "#4a8fe0", "#9b6bd6"], col = cols[Math.floor(t / 0.8) % cols.length];
  return (
    <g>
      <svg x={36} y={22} width={150} height={200} viewBox="0 0 120 160"><BandGlyphInner color={col} t={t} /></svg>
      <path d="M200,104 v44 M178,126 h44" stroke={C.muted} strokeWidth={9} strokeLinecap="round" />
      <svg x={236} y={30} width={130} height={190} viewBox="-10 -10 220 320" overflow="visible">
        <g transform={`translate(101 297) scale(${fl}) skewX(${sk}) translate(-101 -297)`}><path d={(TL as any).wordmark.flame_d} fill={C.ember} /></g>
      </svg>
    </g>
  );
}
// same drawing as BandGlyph but without the outer <svg>, for nesting
function BandGlyphInner({ color, t }: { color: string; t: number }) {
  return (
    <g>
      <rect x={38} y={0} width={44} height={160} rx={6} fill="#2a2625" />
      {Array.from({ length: 13 }, (_, i) => <rect key={i} x={38} y={6 + i * 12} width={44} height={2} fill="#1c1918" />)}
      <rect x={21} y={41} width={78} height={78} rx={22} fill="#141211" stroke="#3d3735" strokeWidth={3} />
      <rect x={34} y={54} width={52} height={52} rx={15} fill="#1d1a19" />
      <circle cx={60} cy={80} r={21} fill={color} opacity={0.22 + 0.08 * Math.sin(t * 4)} />
      <circle cx={60} cy={80} r={10} fill={color} />
    </g>
  );
}

function Bars({ t }: IP) {
  const hs = [0.34, 0.46, 0.6, 0.78, 0.92, 1, 0.9, 0.7], cols = [C.amber, C.amber, C.orange, C.orange, C.ember, C.crimson, C.ember, C.orange];
  return (
    <g>
      <Sun x={70} y={62} r={24} t={t} />
      {hs.map((h, i) => {
        const k = ease((t - i * 0.08) / 0.5), H = 150 * h * k;
        return <rect key={i} x={48 + i * 40} y={226 - H} width={26} height={H} rx={6} fill={cols[i]} />;
      })}
      <rect x={40} y={228} width={324} height={5} rx={2.5} fill={C.rule} />
    </g>
  );
}

function DayOne({ t }: IP) {
  const n = 10, lit = Math.round(ease((t - 0.3) / 0.9) * 5);
  return (
    <g>
      <g transform={`translate(42 22) rotate(${Math.sin(t * 1.6) * 2} 62 70)`}>
        <rect width={124} height={140} rx={14} fill={C.bone} />
        <path d="M0,14 a14,14 0 0 1 14,-14 h96 a14,14 0 0 1 14,14 v28 h-124z" fill={C.ember} />
        <text x={62} y={31} textAnchor="middle" fontFamily={NUM} fontWeight={800} fontSize={26} fill={C.bone}>DAY</text>
        <text x={62} y={124} textAnchor="middle" fontFamily={NUM} fontWeight={800} fontSize={96} fill={C.bg}>1</text>
      </g>
      {Array.from({ length: n }, (_, i) => (
        <Person key={i} x={206 + (i % 5) * 37} y={66 + Math.floor(i / 5) * 74} s={0.95} fill={i < lit ? C.ember : C.off} hat={i < lit ? C.amber : undefined} />
      ))}
      <rect x={42} y={196} width={316} height={5} rx={2.5} fill={C.rule} />
    </g>
  );
}

function You({ t }: IP) {
  const u = (t * 1.25) % 1, beat = u < 0.12 ? u / 0.12 : u < 0.3 ? 1 - (u - 0.12) / 0.18 : 0;
  const k = 0.2 + 0.42 * ease(t / 1.4) + 0.02 * Math.sin(t * 2.5), H = 190;
  return (
    <g>
      <Person x={140} y={150} s={3.6} fill={C.bone} />
      <g transform={`translate(140 148) scale(${0.42 + beat * 0.06})`}><path d={HEART} fill={C.ember} /></g>
      <rect x={278} y={30} width={40} height={H} rx={20} fill={C.surface} stroke={C.bone} strokeWidth={5} />
      <rect x={286} y={38 + (H - 16) * (1 - k)} width={24} height={(H - 16) * k} rx={12} fill={C.orange} />
      <rect x={266} y={74} width={64} height={6} rx={3} fill={C.ember} />
      <text x={298} y={250} textAnchor="middle" fontFamily={NUM} fontWeight={800} fontSize={26} fill={C.muted}>your limit</text>
    </g>
  );
}

function Moon({ t }: IP) {
  return (
    <g>
      <path d="M236,36 a96,96 0 1 0 60,168 a78,78 0 0 1 -60,-168z" fill={C.amber} transform={`rotate(${Math.sin(t * 1.2) * 4} 200 130)`} />
      {[[92, 70, 0], [120, 150, 1.3], [318, 76, 2.2]].map(([x, y, ph], i) => <circle key={i} cx={x} cy={y} r={5 + 2 * Math.sin(t * 3 + ph)} fill={C.bone} opacity={0.6 + 0.4 * Math.sin(t * 3 + ph)} />)}
    </g>
  );
}

export const ICONS: Record<string, React.FC<IP>> = {
  people: People, worker: Worker, runner: Runner, football: Football, basketball: Basketball, baseball: Baseball, heat: Heat, capitol: Capitol, nowater: NoWater,
  nap: Nap, clock: Clock, heart: Heart, early: Early, combo: Combo, bars: Bars, dayone: DayOne, you: You, moon: Moon,
};

// small glyphs for the API pills (24x24)
export function Glyph({ name, color }: { name: string; color: string }) {
  const p: Record<string, React.ReactNode> = {
    sleep: <path d="M15,3 a9,9 0 1 0 6,15 a7.5,7.5 0 0 1 -6,-15z" fill={color} />,
    heart: <path d="M12,21 C1,13 3,4 8,4 c2,0 4,1.5 4,3 c0,-1.5 2,-3 4,-3 c5,0 7,9 -4,17z" fill={color} />,
    wave: <polyline points="1,13 6,13 9,5 13,20 16,9 18,13 23,13" fill="none" stroke={color} strokeWidth={2.4} strokeLinejoin="round" strokeLinecap="round" />,
    breath: <path d="M2,7 q4,-4 8,0 t8,0 t4,0 M2,13 q4,-4 8,0 t8,0 t4,0 M2,19 q4,-4 8,0 t8,0 t4,0" fill="none" stroke={color} strokeWidth={2.2} strokeLinecap="round" />,
  };
  return <svg width={30} height={30} viewBox="0 0 24 24" style={{ flex: "none" }}>{p[name]}</svg>;
}
