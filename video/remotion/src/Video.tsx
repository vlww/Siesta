// Siesta Devpost video. Everything is placed from timeline.json (built by video/build/timeline.py from
// the Whisper word timestamps and manifest.json). No element ever scales footage up.
import React from "react";
import {
  AbsoluteFill, Audio, Freeze, Img, OffthreadVideo, Sequence, continueRender, delayRender,
  interpolate, spring, staticFile, useCurrentFrame, useVideoConfig, random,
} from "remotion";
import TL from "./timeline.json";
import { ICONS, BandGlyph, Glyph } from "./Icons";

export const FPS = 30;
const C = {
  brand: "#6d1530", ground: "#2a0806", bg: "#110807", surface: "#1b0e0b", rule: "#33201b",
  bone: "#f3e9df", muted: "#a8968c", amber: "#f2b45a", orange: "#ef7a2a", ember: "#e0401c", crimson: "#b0120c", shade: "#8db7b9",
};
const SANS = "'Instrument Sans', system-ui, sans-serif";
const NUM = "'Baloo 2', system-ui, sans-serif";

// ---------- fonts ----------
const fontHandle = typeof window !== "undefined" ? delayRender("fonts") : null;
if (typeof window !== "undefined") {
  const faces = [
    new FontFace("Baloo 2", `url(${staticFile("fonts/Baloo2-ExtraBold.woff2")})`, { weight: "800" }),
    new FontFace("Instrument Sans", `url(${staticFile("fonts/InstrumentSans-Regular.ttf")})`, { weight: "400" }),
    new FontFace("Instrument Sans", `url(${staticFile("fonts/InstrumentSans-Medium.ttf")})`, { weight: "500" }),
    new FontFace("Instrument Sans", `url(${staticFile("fonts/InstrumentSans-SemiBold.ttf")})`, { weight: "600" }),
  ];
  Promise.all(faces.map((f) => f.load())).then((fs) => { fs.forEach((f) => document.fonts.add(f)); continueRender(fontHandle!); });
}

type El = Record<string, any>;
const f = (s: number) => Math.round(s * FPS);

// enter: spring 24px up + fade (~300 ms); exit: fade 200 ms
function useInOut(dur: number) {
  const frame = useCurrentFrame();
  const sp = spring({ frame, fps: FPS, config: { damping: 18, stiffness: 170, mass: 0.6 }, durationInFrames: 9 });
  const out = interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return { op: Math.min(sp, out), dy: (1 - sp) * 24, frame };
}

// ---------- footage ----------
const src = (s: string) => staticFile(s.includes("/") ? s : `proxies/${s === "2b_2c" ? "2b_2c_blur" : s === "3_screenrec" ? "3_screenrec_blur" : s}.mp4`);

function Footage({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const v = <OffthreadVideo src={src(e.src)} trimBefore={f(e.frm)} playbackRate={e.rate ?? 1} muted
    style={{ width: "100%", height: "100%", objectFit: "contain", display: "block" }} />;
  const freezeAt = e.freeze_after != null ? f(e.freeze_after - e.at) : null;
  const [x, y, w, h] = e.box;
  return (
    <div style={{ position: "absolute", left: x, top: y, width: w, height: h, overflow: "hidden", borderRadius: e.radius ?? 0,
      border: e.radius ? `2px solid ${C.rule}` : undefined }}>
      {freezeAt != null && frame >= freezeAt ? <Freeze frame={freezeAt - 1}>{v}</Freeze> : v}
    </div>
  );
}

function Phone({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const h: number = e.h, w = Math.round(h * 666 / 1440);
  const r = Math.round(w * 0.121);
  let tx = 0, ty = 0, op = 1;
  if (e.slide === "right" || e.slide === "left") {
    const sIn = spring({ frame, fps: FPS, config: { damping: 20, stiffness: 140 }, durationInFrames: 10 });
    const sOut = interpolate(frame, [dur - 9, dur], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
    const off = e.slide === "right" ? 1920 - e.x + 40 : -(e.x + w + 40);
    tx = off * (1 - sIn) + off * sOut;
  } else if (e.slide === "up") {
    const io = spring({ frame, fps: FPS, config: { damping: 18, stiffness: 170, mass: 0.6 }, durationInFrames: 9 });
    ty = (1 - io) * 24; op = io;
  }
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, width: w, height: h, transform: `translate(${tx}px, ${ty}px)`, opacity: op,
      borderRadius: r, overflow: "hidden", border: `2px solid ${C.rule}`, boxShadow: "0 18px 48px rgba(0,0,0,0.45)", background: C.bg }}>
      {e.img
        ? <Img src={staticFile(e.src)} style={{ width: "100%", height: "100%", objectFit: "contain" }} />
        : <OffthreadVideo src={src(e.src)} trimBefore={f(e.frm)} playbackRate={e.rate ?? 1} muted style={{ width: "100%", height: "100%", objectFit: "contain" }} />}
    </div>
  );
}

// ---------- overlays ----------
function Dot({ color, size = 14 }: { color: string; size?: number }) {
  return <span style={{ display: "inline-block", width: size, height: size, borderRadius: size, background: color, flex: "none" }} />;
}
function Pill({ children, style }: { children: React.ReactNode; style?: React.CSSProperties }) {
  return (
    <div style={{ display: "inline-flex", alignItems: "center", gap: 16, padding: "14px 28px", borderRadius: 999,
      background: "rgba(27,14,11,0.9)", color: C.bone, fontFamily: SANS, fontWeight: 500, fontSize: 34, lineHeight: 1.15, whiteSpace: "nowrap", ...style }}>
      {children}
    </div>
  );
}

function Chip({ e, dur }: { e: El; dur: number }) {
  const { op, dy } = useInOut(dur);
  const pos: React.CSSProperties = e.x != null && e.y != null && !e.bottom
    ? { left: e.x, top: e.y } : { left: e.x ?? 64, bottom: 64 };
  return (
    <div style={{ position: "absolute", ...pos, opacity: op, transform: `translateY(${dy}px)` }}>
      <Pill><Dot color={e.dot} />{e.text}</Pill>
    </div>
  );
}

function Tag({ e, dur }: { e: El; dur: number }) {
  const { op, dy } = useInOut(dur);
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)` }}>
      <Pill style={{ fontWeight: 600, fontSize: 32, padding: "12px 24px", background: "rgba(17,8,7,0.92)" }}><Dot color={e.color} size={18} />{e.label}</Pill>
    </div>
  );
}

function Badge({ e, dur }: { e: El; dur: number }) {
  const { op } = useInOut(dur);
  return (
    <div style={{ position: "absolute", right: 48, top: 40, opacity: op, padding: "6px 14px", borderRadius: 8, background: "rgba(17,8,7,0.8)",
      color: C.muted, fontFamily: SANS, fontWeight: 600, fontSize: 24 }}>{e.text}</div>
  );
}

function Later({ e, dur }: { e: El; dur: number }) {
  const { op } = useInOut(dur);
  return <div style={{ position: "absolute", left: e.x ?? 48, top: e.y ?? 40, opacity: op, padding: "6px 14px", borderRadius: 8, background: "rgba(17,8,7,0.8)",
    color: C.bone, fontFamily: SANS, fontWeight: 600, fontSize: 28 }}>Later</div>;
}

function Dim({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const fi = e.fade ? interpolate(frame, [0, f(e.fade)], [0, 1], { extrapolateRight: "clamp" }) : 1;
  return <AbsoluteFill style={{ background: C.bg, opacity: e.op * fi }} />;
}

const fmtNum = (n: number) => n.toLocaleString("en-US");
function Stat({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  const k = interpolate(frame, [0, 24], [0, 1], { extrapolateRight: "clamp", easing: (t) => 1 - Math.pow(1 - t, 3) });
  const val = e.frac ? e.frac : fmtNum(Math.round((e.num as number) * k));
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, transform: `translate(-50%, -50%) translateY(${dy}px)`, opacity: op, textAlign: "center",
      padding: e.backing ? "28px 48px 32px" : 0, background: e.backing ? "rgba(17,8,7,0.92)" : undefined, borderRadius: e.backing ? 8 : 0 }}>
      <div style={{ fontFamily: NUM, fontWeight: 800, fontSize: 160, lineHeight: 1, color: C.bone, fontVariantNumeric: "tabular-nums", whiteSpace: "nowrap" }}>
        {e.pre}{val}{e.suf ?? ""}
      </div>
      <div style={{ fontFamily: SANS, fontSize: 32, color: C.muted, marginTop: 14, whiteSpace: "nowrap" }}>{e.label}</div>
      {e.source && <div style={{ fontFamily: SANS, fontSize: 20, color: C.muted, marginTop: 14, opacity: 0.85 }}>{e.source}</div>}
    </div>
  );
}

function HB({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  const s = f(e.strike - e.at);
  const k = interpolate(frame, [s, s + 15], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const l2 = interpolate(frame, [s + 8, s + 16], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, transform: `translate(-50%, -50%) translateY(${dy}px)`, opacity: op, textAlign: "center" }}>
      <div style={{ fontFamily: NUM, fontWeight: 800, fontSize: 150, lineHeight: 1, color: C.bone }}>HB 2127</div>
      <div style={{ position: "relative", display: "inline-block", marginTop: 26, fontFamily: SANS, fontWeight: 500, fontSize: 44, color: C.bone }}>
        Required water breaks
        <div style={{ position: "absolute", left: -8, top: "54%", height: 5, width: `calc(${k * 100}% + ${k * 16}px)`, background: C.ember }} />
      </div>
      <div style={{ fontFamily: SANS, fontSize: 32, color: C.muted, marginTop: 18, opacity: l2 }}>Cities can't require water breaks</div>
    </div>
  );
}

function Weather({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  const s = f(e.line2 - e.at);
  const sp = spring({ frame: frame - s, fps: FPS, config: { damping: 18, stiffness: 170, mass: 0.6 }, durationInFrames: 9 });
  const line = (a: React.ReactNode, b: React.ReactNode, color: string) => (
    <div style={{ display: "flex", alignItems: "baseline", gap: 22, fontFamily: SANS, fontSize: 50, color: C.bone, whiteSpace: "nowrap" }}>
      <span style={{ fontFamily: NUM, fontWeight: 800, fontSize: 64, color }}>{a}</span><span style={{ color: C.muted }}>→</span><span>{b}</span>
    </div>
  );
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)`, display: "flex", flexDirection: "column", gap: 40 }}>
      {line("Weather app", "how hot it is", C.bone)}
      <div style={{ opacity: frame >= s ? sp : 0, transform: `translateY(${(1 - sp) * 24}px)` }}>
        {line("Siesta", <span>how much heat <b style={{ color: C.orange, fontWeight: 600 }}>you</b> can take</span>, C.orange)}
      </div>
    </div>
  );
}

function Stack({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)`, display: "flex", flexDirection: "column", gap: 18 }}>
      <Pill style={{ fontWeight: 600 }}><Dot color={e.dot} />{e.head}</Pill>
      {(e.items as [string, number][]).map(([t, at], i) => {
        const s = f(at - e.at);
        const sp = spring({ frame: frame - s, fps: FPS, config: { damping: 18, stiffness: 170, mass: 0.6 }, durationInFrames: 9 });
        return (
          <div key={t} style={{ marginLeft: 40, opacity: frame >= s ? sp : 0, transform: `translateY(${(1 - sp) * 24}px)` }}>
            <Pill style={{ fontSize: 32, padding: "10px 24px" }}>{(e.glyphs as string[] | undefined)?.[i] && <Glyph name={e.glyphs[i]} color={C.amber} />}{t}</Pill>
          </div>
        );
      })}
    </div>
  );
}

function Arrow({ e, dur }: { e: El; dur: number }) {
  const { op, frame } = useInOut(dur);
  const k = interpolate(frame, [0, 14], [0, 1], { extrapolateRight: "clamp", easing: (t) => 1 - Math.pow(1 - t, 3) });
  const x0 = e.x - 20, x1 = e.tx + 12;
  const xe = x0 + (x1 - x0) * k;
  return (
    <div style={{ position: "absolute", inset: 0, opacity: op }}>
      <svg width={1920} height={1080} style={{ position: "absolute", inset: 0 }}>
        <line x1={x0} y1={e.ty} x2={xe} y2={e.ty} stroke={C.orange} strokeWidth={4} />
        {k > 0.95 && <path d={`M${x1 + 22},${e.ty - 14} L${x1},${e.ty} L${x1 + 22},${e.ty + 14}`} fill="none" stroke={C.orange} strokeWidth={4} />}
      </svg>
      <div style={{ position: "absolute", left: e.x, top: e.y - 34 }}><Pill><Dot color={C.orange} />{e.label}</Pill></div>
    </div>
  );
}

function MiniTimeline({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  const W = 600, H = 360, pad = 34;
  const k = interpolate(frame, [0, 40], [0, 1], { extrapolateRight: "clamp" });
  const bk = f(e.brk - e.at);
  const bs = spring({ frame: frame - bk, fps: FPS, config: { damping: 16, stiffness: 160 }, durationInFrames: 10 });
  const lim = 120, cross = 0.78, brk = 0.56;
  const pts = Array.from({ length: 41 }, (_, i) => {
    const t = i / 40; return [pad + t * (W - 2 * pad), H - 40 - (H - 110) * Math.pow(t, 1.6)] as [number, number];
  });
  const shown = pts.filter((_, i) => i / 40 <= k);
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)`, background: "rgba(17,8,7,0.9)", borderRadius: 8 }}>
      <svg width={W} height={H}>
        <line x1={pad} x2={W - pad} y1={lim} y2={lim} stroke={C.muted} strokeDasharray="10 8" strokeWidth={2} />
        <text x={W - pad} y={lim - 12} textAnchor="end" fill={C.muted} fontFamily={SANS} fontSize={24}>Limit</text>
        <polyline points={shown.map((p) => p.join(",")).join(" ")} fill="none" stroke={C.amber} strokeWidth={5} strokeLinecap="round" strokeLinejoin="round" />
        {frame >= bk && (
          <g opacity={bs}>
            <line x1={pad + brk * (W - 2 * pad)} x2={pad + brk * (W - 2 * pad)} y1={60} y2={H - 30} stroke={C.shade} strokeWidth={3} />
            <text x={pad + brk * (W - 2 * pad) - 12} y={52} textAnchor="end" fill={C.shade} fontFamily={SANS} fontWeight={600} fontSize={28}>Break</text>
            <text x={pad + (brk + cross) / 2 * (W - 2 * pad)} y={H - 6} textAnchor="middle" fill={C.bone} fontFamily={SANS} fontSize={24}>5 min</text>
            <line x1={pad + brk * (W - 2 * pad)} x2={pad + cross * (W - 2 * pad)} y1={H - 34} y2={H - 34} stroke={C.bone} strokeWidth={2} />
          </g>
        )}
        <text x={pad} y={H - 6} fill={C.muted} fontFamily={SANS} fontSize={24}>Core temp (est.)</text>
      </svg>
    </div>
  );
}

function Dots({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const cols = ["#3fbf6a", "#f2c84b", "#e0401c", "#4a8fe0", "#9b6bd6"];
  const out = interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, padding: "18px 14px", borderRadius: 40, background: "rgba(17,8,7,0.85)",
      display: "flex", flexDirection: "column", gap: 18, opacity: out }}>
      {cols.map((c, i) => {
        const sp = spring({ frame: frame - i * 3, fps: FPS, config: { damping: 14, stiffness: 180 }, durationInFrames: 10 });
        return <div key={c} style={{ width: 40, height: 40, borderRadius: 40, background: c, opacity: frame >= i * 3 ? sp : 0, transform: `scale(${0.6 + 0.4 * sp})` }} />;
      })}
    </div>
  );
}

function Pulse({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const out = interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const p = (frame % 36) / 36;
  if (e.box) {
    const [x0, y0, x1, y1] = e.box; const g = 6 + p * 14;
    return <div style={{ position: "absolute", left: x0 - g, top: y0 - g, width: x1 - x0 + 2 * g, height: y1 - y0 + 2 * g, borderRadius: 16 + g,
      border: `3px solid ${C.ember}`, opacity: (1 - p) * out }} />;
  }
  const [cx, cy] = e.dot; const r = 10 + p * 40;
  return <div style={{ position: "absolute", left: cx - r, top: cy - r, width: 2 * r, height: 2 * r, borderRadius: 2 * r, border: `4px solid ${C.bone}`, opacity: (1 - p) * out }} />;
}

function Fall({ e, dur }: { e: El; dur: number }) {
  const { op, dy } = useInOut(dur);
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)`, display: "flex", flexDirection: "column", gap: 18 }}>
      <Pill><Dot color={C.ember} />Hard fall detected</Pill>
      <div style={{ marginLeft: 40 }}><Pill style={{ fontSize: 32, padding: "10px 24px" }}>30 s to respond</Pill></div>
      <div style={{ marginLeft: 40 }}><Pill style={{ fontSize: 32, padding: "10px 24px" }}>Then the contact is texted</Pill></div>
    </div>
  );
}

function Question({ e, dur }: { e: El; dur: number }) {
  const { op, dy } = useInOut(dur);
  return (
    <AbsoluteFill style={{ background: C.bg, alignItems: "center", justifyContent: "center" }}>
      <div style={{ fontFamily: NUM, fontWeight: 800, fontSize: 110, color: C.bone, opacity: op, transform: `translateY(${dy}px)` }}>{e.text}</div>
    </AbsoluteFill>
  );
}

function Photo({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const op = Math.min(interpolate(frame, [0, f(e.fade ?? 0.2)], [0, 1], { extrapolateRight: "clamp" }),
    interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }));
  const [x, y, w, h] = e.box;
  return <AbsoluteFill style={{ background: C.bg }}><Img src={staticFile(e.src)} style={{ position: "absolute", left: x, top: y, width: w, height: h, objectFit: "contain", opacity: op }} /></AbsoluteFill>;
}

function Photos({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const W = 580, gap = 40, x0 = (1920 - 3 * W - 2 * gap) / 2;
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      {(e.items as [string, string, number][]).map(([s, label, at], i) => {
        const st = f(at - e.at);
        const sp = spring({ frame: frame - st, fps: FPS, config: { damping: 20, stiffness: 150 }, durationInFrames: 10 });
        return (
          <div key={s} style={{ position: "absolute", left: x0 + i * (W + gap), top: 250, width: W, opacity: frame >= st ? sp : 0, transform: `translateX(${(1 - sp) * 120}px)` }}>
            <Img src={staticFile(s)} style={{ width: W, height: W * 0.75, objectFit: "contain", borderRadius: 8, background: C.surface }} />
            <div style={{ marginTop: 26, textAlign: "center", fontFamily: NUM, fontWeight: 800, fontSize: 52, color: C.bone }}>{label}</div>
          </div>
        );
      })}
    </AbsoluteFill>
  );
}

function Graphs({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const op = interpolate(frame, [0, 6], [0, 1], { extrapolateRight: "clamp" });
  const H = 820, W = Math.round(H * 1170 / 1960), gap = 50, x0 = (1920 - 3 * W - 2 * gap) / 2;
  const labels = ["T-shirt", "2 hoodies", "2 hoodies + breaks"];
  return (
    <AbsoluteFill style={{ background: C.bg, opacity: op }}>
      {(e.items as string[]).map((s, i) => (
        <div key={s} style={{ position: "absolute", left: x0 + i * (W + gap), top: 140, width: W }}>
          <Img src={staticFile(s)} style={{ width: W, height: H, objectFit: "contain", borderRadius: 26, border: `2px solid ${C.rule}` }} />
        </div>
      ))}
      <div style={{ position: "absolute", top: 44, width: "100%", textAlign: "center" }}><Pill><Dot color={C.ember} />{e.label}</Pill></div>
      {labels.map((l, i) => <div key={l} style={{ position: "absolute", top: 980, left: x0 + i * (W + gap), width: W, textAlign: "center", fontFamily: SANS, fontSize: 32, color: C.muted }}>{l}</div>)}
    </AbsoluteFill>
  );
}

// ---------- wordmark ----------
function Wordmark({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const t = frame / FPS;
  const wm = TL.wordmark;
  const inK = interpolate(frame, [0, 12], [0, 1], { extrapolateRight: "clamp" });
  const tagAt = f(e.tag - e.at);
  const tagK = interpolate(frame, [tagAt, tagAt + 18], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const fade = interpolate(frame, [f(e.fadeout - e.at), dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  // flame flicker: smooth noise from layered sines with per-run random phases, kept within +-4%
  const n = (seed: string, sp: number) => Math.sin(t * sp + random(seed) * 6.28);
  const sc = 1 + 0.025 * n("a", 9.1) + 0.015 * n("b", 17.3);
  const sk = 2.2 * n("c", 7.7) + 1.0 * n("d", 13.1);
  const vb = wm.viewBox.split(" ").map(Number);
  const W = 1500, H = W * vb[3] / vb[2];
  // flame base in viewBox coords: g translate(250, 998.66) scale(1,-1); flame translate(534, 798.66) scale(1.5119, -1.5119); base (101, 297)
  const g = wm.g.match(/translate\(([\d.]+),([\d.]+)\)/)!.slice(1).map(Number);
  const ft = wm.flame_t.match(/translate\(([\d.]+),([\d.]+)\) scale\(([\d.]+)/)!.slice(1).map(Number);
  const fx = g[0] + ft[0] + ft[2] * 101, fy = g[1] - (ft[1] - ft[2] * 297);
  const ftop = g[1] - (ft[1] - ft[2] * 6);
  const glowY = 50 - 4 * Math.min(1, t / 6) + 1.2 * Math.sin(t * 1.3);
  const glowS = 1 + 0.04 * Math.sin(t * 1.1);
  const sparks = Array.from({ length: 8 }, (_, i) => {
    const period = 1.6 + random(`p${i}`) * 1.2, ph = random(`o${i}`) * period;
    const u = ((t + ph) % period) / period;
    const x = fx + (random(`x${i}`) - 0.5) * 120 + Math.sin(u * 6 + i) * 18;
    const y = ftop + 40 - u * 260;
    return { x, y, r: 5 + random(`r${i}`) * 5, o: (1 - u) * Math.min(1, u * 6) * 0.9 };
  });
  return (
    <AbsoluteFill style={{ background: fade < 1 ? "#000" : undefined }}>
    <AbsoluteFill style={{ opacity: inK * fade, background: `radial-gradient(ellipse 75% 75% at 50% 50%, ${C.brand} 0%, ${C.brand} 45%, ${C.ground} 100%)` }}>
      <div style={{ position: "absolute", left: "50%", top: `${glowY}%`, width: 1100, height: 1100, marginLeft: -550, marginTop: -550, borderRadius: "50%",
        transform: `scale(${glowS})`, background: "radial-gradient(circle, rgba(242,180,90,0.30) 0%, rgba(239,122,42,0.14) 40%, rgba(109,21,48,0) 70%)" }} />
      <svg viewBox={wm.viewBox} width={W} height={H} style={{ position: "absolute", left: (1920 - W) / 2, top: 470 - H / 2 }}>
        <defs>
          <filter id="shimmer" x="-5%" y="-10%" width="110%" height="120%">
            <feTurbulence type="fractalNoise" baseFrequency={`0.004 ${0.018 + 0.002 * Math.sin(t * 0.9)}`} numOctaves={2} seed={3}
              result="noise">
            </feTurbulence>
            <feOffset in="noise" dy={-t * 60} result="moved" />
            <feDisplacementMap in="SourceGraphic" in2="moved" scale={14} xChannelSelector="R" yChannelSelector="G" />
          </filter>
        </defs>
        <g filter="url(#shimmer)">
          <g transform={wm.g} fill="#ffffff">
            {wm.letters.map((d: string, i: number) => <path key={i} d={d} />)}
          </g>
          <g transform={`translate(${fx} ${fy}) scale(${sc}) skewX(${sk}) translate(${-fx} ${-fy})`}>
            <g transform={wm.g} fill="#ffffff"><path transform={wm.flame_t} d={wm.flame_d} /></g>
          </g>
        </g>
        {sparks.map((s, i) => <circle key={i} cx={s.x} cy={s.y} r={s.r} fill={i % 2 ? C.amber : "#ffffff"} opacity={s.o} />)}
      </svg>
      <div style={{ position: "absolute", top: 470 + H / 2 + 40, width: "100%", textAlign: "center", fontFamily: SANS, fontWeight: 500, fontSize: 56,
        color: C.bone, opacity: tagK, transform: `translateY(${(1 - tagK) * 16}px)` }}>A short break, at the right time.</div>
    </AbsoluteFill>
    </AbsoluteFill>
  );
}

// ---------- icon boxes, formula, band light ----------
// A box with one animated icon and an optional head/label. The icon keeps moving for as long as the box is up.
function IconBox({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const sp = spring({ frame, fps: FPS, config: { damping: 13, stiffness: 150, mass: 0.7 }, durationInFrames: 14 });
  const out = interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const Icon = ICONS[e.icon];
  const t = frame / FPS;
  const float = Math.sin(t * 1.3 + (e.x + e.y) * 0.01) * 5;
  const pad = 18, headH = e.head ? 58 : 0, labelH = e.label ? 62 : 0;
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, width: e.w, height: e.h, opacity: Math.min(1, sp * 1.4) * out,
      transform: `translateY(${(1 - sp) * 46 + float}px) scale(${0.86 + 0.14 * sp})`, background: "rgba(27,14,11,0.94)", border: `2px solid ${e.accent ?? C.rule}`,
      borderRadius: 22, overflow: "hidden", display: "flex", flexDirection: "column", padding: pad, boxSizing: "border-box" }}>
      {e.head && <div style={{ height: headH, fontFamily: NUM, fontWeight: 800, fontSize: 44, lineHeight: 1, color: e.headColor ?? C.bone, whiteSpace: "nowrap" }}>{e.head}</div>}
      <svg viewBox="0 0 400 260" style={{ width: "100%", height: e.h - 2 * pad - headH - labelH, display: "block" }}><Icon t={t} e={{ ...e, strike: e.strike != null ? e.strike - e.at : undefined }} /></svg>
      {e.label && <div style={{ height: labelH, display: "flex", alignItems: "flex-end", justifyContent: "center", fontFamily: SANS, fontWeight: 500, fontSize: e.labelSize ?? 30,
        color: C.bone, whiteSpace: "nowrap" }}>{e.label}</div>}
    </div>
  );
}

// ECTemp (Buller et al. 2013), the model in models/ectemp.py
function Formula({ e, dur }: { e: El; dur: number }) {
  const { op, dy, frame } = useInOut(dur);
  const l2 = spring({ frame: frame - 10, fps: FPS, config: { damping: 18, stiffness: 170, mass: 0.6 }, durationInFrames: 9 });
  const M: React.CSSProperties = { fontFamily: "'Times New Roman', Times, serif", fontStyle: "italic", fontSize: 50, color: C.bone, whiteSpace: "nowrap", lineHeight: 1.25 };
  const sub = (x: React.ReactNode) => <sub style={{ fontSize: "0.55em", fontStyle: "italic" }}>{x}</sub>;
  const up: React.CSSProperties = { fontStyle: "normal" };
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: op, transform: `translateY(${dy}px)`, background: "rgba(17,8,7,0.94)", border: `2px solid ${C.rule}`,
      borderRadius: 16, padding: "26px 36px 28px" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 14, fontFamily: SANS, fontWeight: 600, fontSize: 28, color: C.amber, marginBottom: 14 }}>
        <Dot color={C.amber} />US Army heat-strain model (ECTemp)</div>
      <div style={M}>CT{sub("t")} <span style={up}>=</span> CT{sub(<>t<span style={up}>−1</span></>)} <span style={up}>+</span> K{sub("t")} <span style={up}>(</span> HR{sub("t")} <span style={up}>−</span> h<span style={up}>(</span>CT{sub(<>t<span style={up}>−1</span></>)}<span style={up}>) )</span></div>
      <div style={{ ...M, fontSize: 38, color: C.muted, marginTop: 10, opacity: l2, transform: `translateY(${(1 - l2) * 16}px)` }}>
        h<span style={up}>(</span>CT<span style={up}>) = −4.5714</span> CT<sup style={{ fontSize: "0.55em", ...up }}>2</sup> <span style={up}>+ 384.4286</span> CT <span style={up}>− 7887.1</span></div>
      <div style={{ fontFamily: SANS, fontSize: 24, color: C.muted, marginTop: 16 }}>Core temp from heart rate · Kalman filter, every minute · Buller et al. 2013</div>
    </div>
  );
}

// The band drawn as an icon; its light follows the color of the real band. states: [[sectionTime, color|null, word], ...]
function BandIcon({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const t = frame / FPS + e.at;
  const states = e.states as [number, string | null, string][];
  let cur = states[0];
  for (const s of states) if (t >= s[0]) cur = s;
  const since = t - cur[0];
  const flash = cur[1] && since >= 0 && since < 0.6 ? 1 - since / 0.6 : 0;
  const inK = interpolate(frame, [0, 8], [0, 1], { extrapolateRight: "clamp" });
  const S = e.size ?? 150;
  return (
    <div style={{ position: "absolute", left: e.x, top: e.y, opacity: inK, display: "flex", flexDirection: "column", alignItems: "center", gap: 6,
      padding: "14px 16px 12px", borderRadius: 18, background: "rgba(17,8,7,0.88)", border: `2px solid ${cur[1] ?? C.rule}` }}>
      <div style={{ width: S * 0.75, height: S, transform: `scale(${1 + flash * 0.08})` }}><BandGlyph color={cur[1]} t={t} flash={flash} /></div>
      <div style={{ fontFamily: SANS, fontWeight: 600, fontSize: 24, color: cur[1] ?? C.muted, minWidth: 110, textAlign: "center" }}>{cur[2]}</div>
    </div>
  );
}

// a photo card (never scaled above its box; object-fit cover inside a square crop the photo was made for)
function Card({ e, dur }: { e: El; dur: number }) {
  const frame = useCurrentFrame();
  const sp = spring({ frame, fps: FPS, config: { damping: 16, stiffness: 150, mass: 0.7 }, durationInFrames: 12 });
  const out = interpolate(frame, [dur - 6, dur], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const [x, y, w, h] = e.box;
  return (
    <div style={{ position: "absolute", left: x, top: y, width: w, opacity: Math.min(1, sp * 1.4) * out, transform: `translateX(${(1 - sp) * 90}px) rotate(${e.tilt ?? 0}deg)` }}>
      <Img src={staticFile(e.src)} style={{ width: w, height: h, objectFit: "cover", borderRadius: 22, border: `2px solid ${C.rule}`, display: "block", boxShadow: "0 18px 48px rgba(0,0,0,0.45)" }} />
      {e.label && <div style={{ marginTop: 18, textAlign: "center" }}><Pill><Dot color={e.dot ?? C.shade} />{e.label}</Pill></div>}
    </div>
  );
}

function Label({ e, dur }: { e: El; dur: number }) {
  const { op, dy } = useInOut(dur);
  return <div style={{ position: "absolute", left: e.x, top: e.y, width: e.w, textAlign: "center", opacity: op, transform: `translateY(${dy}px)`,
    fontFamily: NUM, fontWeight: 800, fontSize: e.size ?? 44, color: C.bone, whiteSpace: "nowrap" }}>{e.text}</div>;
}

const MAP: Record<string, React.FC<{ e: El; dur: number }>> = {
  video: Footage, phone: Phone, chip: Chip, tag: Tag, badge: Badge, dim: Dim, stat: Stat, hb: HB, weather: Weather, stack: Stack,
  arrow: Arrow, timeline: MiniTimeline, dots: Dots, pulse: Pulse, fall: Fall, question: Question, img: Photo, photos: Photos, graphs: Graphs,
  wordmark: Wordmark, later: Later, iconbox: IconBox, formula: Formula, bandicon: BandIcon, card: Card, label: Label,
};

function DipEl({ frames }: { frames: number }) {
  const frame = useCurrentFrame();
  const h = frames / 2;
  const o = interpolate(frame, [0, h, frames], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return <AbsoluteFill style={{ background: C.bg, opacity: o }} />;
}

export function Section({ s, voice = true }: { s: any; voice?: boolean }) {
  return (
    <AbsoluteFill style={{ background: C.bg, overflow: "hidden" }}>
      {s.els.map((e: El, i: number) => {
        if (e.t === "dip") return <Sequence key={i} from={f(e.at) - 1} durationInFrames={e.frames + 1} layout="none"><DipEl frames={e.frames + 1} /></Sequence>;
        const Comp = MAP[e.t];
        const from = f(e.at), dur = Math.max(1, f(e.end) - from);
        return <Sequence key={i} from={from} durationInFrames={dur} layout="none"><Comp e={e} dur={dur} /></Sequence>;
      })}
      {voice && <Sequence from={0}><Audio src={staticFile(s.audio)} /></Sequence>}
    </AbsoluteFill>
  );
}

// captions: bottom centre, raised above bottom chips
function Captions({ offset = 0, only }: { offset?: number; only?: number }) {
  const frame = useCurrentFrame() / FPS + offset;
  const c = (TL.captions as any[]).find((q) => frame >= q.s && frame < q.e && (only == null || q.sec === only));
  if (!c) return null;
  return (
    <div style={{ position: "absolute", left: 0, right: 0, bottom: c.raise ? 160 : 56, textAlign: "center" }}>
      <span style={{ display: "inline-block", maxWidth: 1400, padding: "8px 20px", borderRadius: 8, background: "rgba(17,8,7,0.72)", color: C.bone,
        fontFamily: SANS, fontWeight: 500, fontSize: 36, lineHeight: 1.3 }}>{c.text}</span>
    </div>
  );
}

export const total = Math.round(TL.total * FPS);

// music bed: quiet under the voice, a little fuller in the gaps between sentences and under the end card
const MUSIC_UNDER = 0.2, MUSIC_GAP = 0.48;
const MUSIC: number[] = (() => {
  const raw = Array.from({ length: total }, (_, fr) => {
    const t = fr / FPS;
    return (TL.captions as any[]).some((q) => t >= q.s - 0.1 && t < q.e + 0.1) ? MUSIC_UNDER : MUSIC_GAP;
  });
  const win = 12;
  return raw.map((_, i) => { let a = 0, n = 0; for (let j = Math.max(0, i - win); j <= Math.min(total - 1, i + win); j++) { a += raw[j]; n++; } return a / n; });
})();

export function Main({ captions = false, music = true }: { captions?: boolean; music?: boolean }) {
  const secs = TL.sections as any[];
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      {secs.map((s) => (
        <Sequence key={s.n} from={f(s.start)} durationInFrames={f(s.start + s.len) - f(s.start)} name={`S${s.n}`}><Section s={s} /></Sequence>
      ))}
      {secs.filter((s) => s.dip).map((s) => (
        <Sequence key={`d${s.n}`} from={f(s.start) - 3} durationInFrames={6} name={`dip${s.n}`}><DipEl frames={6} /></Sequence>
      ))}
      {captions && <Captions />}
      {music && <Audio src={staticFile("audio/music.wav")} volume={(fr) => MUSIC[Math.max(0, Math.min(total - 1, fr))]} />}
    </AbsoluteFill>
  );
}

export const s7 = (TL.sections as any[]).find((s) => s.n === 7);
export const s7len = f(s7.len);
export function Band({ voice = true, hold = 0, captions = false }: { voice?: boolean; hold?: number; captions?: boolean }) {
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <Freeze frame={s7len - 10} active={(fr) => hold > 0 && fr >= s7len - 10}><Section s={s7} voice={voice} /></Freeze>
      {captions && <Captions offset={s7.start} only={7} />}
    </AbsoluteFill>
  );
}
