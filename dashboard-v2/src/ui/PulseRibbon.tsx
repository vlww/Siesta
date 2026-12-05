import { useEffect, useRef } from "react";
import { C } from "../theme";

/** Pulse shape for one beat, t in seconds since the beat. Sharp upstroke, slower fall, small dicrotic notch. */
function pulse(t: number, ibi: number): number {
  const k = Math.min(1, Math.max(0.55, ibi / 0.8));   // fast hearts: narrower pulse
  const u = t / k;
  if (u < 0) return 0;
  if (u < 0.07) return Math.sin((u / 0.07) * (Math.PI / 2));
  if (u < 0.26) return 1 - 0.62 * ((u - 0.07) / 0.19) ** 0.8;          // fall
  if (u < 0.3) return 0.38 - 0.1 * ((u - 0.26) / 0.04);                 // notch
  if (u < 0.36) return 0.28 + 0.1 * Math.sin(((u - 0.3) / 0.06) * Math.PI); // small bump
  if (u < 0.7) return 0.28 * (1 - (u - 0.36) / 0.34) ** 1.6;            // decay
  return 0;
}

type Props = {
  beats: React.MutableRefObject<number[]>;
  lastIbi: React.MutableRefObject<number>;
  hr: number | null;
  live: boolean;            // false: flat line (no band / stale)
  height?: number;
  windowS?: number;
};

export function PulseRibbon({ beats, lastIbi, hr, live, height = 140, windowS = 7 }: Props) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const hrEl = useRef<HTMLDivElement>(null);
  const liveRef = useRef(live);
  liveRef.current = live;

  useEffect(() => {
    const cv = canvas.current!;
    const ctx = cv.getContext("2d")!;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let raf = 0;
    const lag = 0.25; // seconds: the newest beat draws in from the right edge
    const draw = () => {
      const dpr = window.devicePixelRatio || 1;
      const w = cv.clientWidth, h = cv.clientHeight;
      if (cv.width !== w * dpr || cv.height !== h * dpr) { cv.width = w * dpr; cv.height = h * dpr; }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);
      const now = performance.now() / 1000 - lag;
      const bs = beats.current.map((b) => b / 1000);
      const ibi = lastIbi.current || 0.6;
      const base = h * 0.78, amp = h * 0.62;
      ctx.beginPath();
      const step = 2;
      for (let x = 0; x <= w; x += step) {
        const t = now - windowS * (1 - x / w);
        let y = 0;
        if (liveRef.current) for (const b of bs) { if (t >= b && t - b < 0.9) y += pulse(t - b, ibi); }
        const py = base - Math.min(1.15, y) * amp;
        if (x === 0) ctx.moveTo(x, py); else ctx.lineTo(x, py);
      }
      ctx.lineWidth = 2.5;
      ctx.lineJoin = "round";
      ctx.strokeStyle = liveRef.current ? C.bone : C.rule;
      ctx.shadowColor = "rgba(243,233,223,0.35)";
      ctx.shadowBlur = liveRef.current ? 10 : 0;
      ctx.stroke();
      ctx.shadowBlur = 0;
      // pulse the HR number on each beat
      const last = bs.length ? bs[bs.length - 1] : -10;
      const since = now + lag - last;
      if (hrEl.current) {
        const s = liveRef.current && since >= 0 && since < 0.25 && !reduce ? 1 + 0.06 * (1 - since / 0.25) : 1;
        hrEl.current.style.transform = `scale(${s})`;
      }
      raf = requestAnimationFrame(draw);
    };
    raf = requestAnimationFrame(draw);
    return () => cancelAnimationFrame(raf);
  }, [beats, lastIbi, windowS]);

  return (
    <div className="ribbon" style={{ height }}>
      <canvas ref={canvas} className="ribbon-canvas" />
      <div className="ribbon-hr">
        <div ref={hrEl} className="ribbon-hr-num">{live && hr != null ? Math.round(hr) : "–"}</div>
        <div className="label">bpm</div>
      </div>
    </div>
  );
}
