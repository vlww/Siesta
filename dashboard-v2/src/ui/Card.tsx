import type { Card as CardT } from "../logic";
import { isCleared, restBands, scored, smoothHR } from "../logic";
import type { Shift } from "../types";
import { C, STATUS, clock, readinessColor, readinessText, strainColor, heatColor } from "../theme";
import { useSize } from "./useSize";
import { TimeChart, clockAxis, shiftAxis, yRange } from "./TimeChart";
import { useTween } from "../live";
import { useEffect, useState } from "react";

/** Send break, on every card. It reaches a phone only for the live wearer on a session; elsewhere it just confirms. */
export function SendBreak({ live, shift, onSend, big }: { live: boolean; shift: Shift | null; onSend: () => void; big?: boolean }) {
  const [sent, setSent] = useState(false);
  useEffect(() => {
    if (!sent) return;
    const t = setTimeout(() => setSent(false), 4000);
    return () => clearTimeout(t);
  }, [sent]);
  const st = live && shift ? shift.shift_state : "off";
  const resting = st === "alert" || st === "break";
  const label = sent ? "Sent" : st === "break" ? "On break" : st === "alert" ? "Break due" : "Send break";
  return (
    <button className={`send ${big ? "big" : ""}`} disabled={sent || resting}
      onClick={(e) => { e.stopPropagation(); if (live) onSend(); setSent(true); }}>
      {label}
    </button>
  );
}

export function Pill({ status, cleared }: { status: CardT["status"]; cleared?: boolean }) {
  const s = STATUS[status];
  return <span className={`pill pill-${status}`} style={{ color: s.color }}>{cleared ? "Cleared" : s.word}</span>;
}

export function Score({ score, sick, big }: { score: number | null; sick?: boolean; big?: boolean }) {
  const v = useTween(score);
  if (score == null) return sick ? <span className={`score ${big ? "big" : ""}`} style={{ color: C.ember }}>Low</span> : null;
  return <span className={`score ${big ? "big" : ""}`} style={{ color: readinessText(score) }}>{Math.round(v ?? score)}</span>;
}

/** A thin barcode: one bar per item, heat-colored (shift minutes by strain, or nights by readiness). */
export function Barcode({ colors, width, height = 18 }: { colors: string[]; width: number; height?: number }) {
  if (width <= 0 || !colors.length) return null;
  const w = width / colors.length;
  return (
    <svg width={width} height={height} className="barcode" aria-hidden>
      {colors.map((c, i) => <rect key={i} x={i * w} width={Math.max(1, w - (w > 6 ? 1.5 : 0))} height={height} fill={c} />)}
    </svg>
  );
}

/** What the card's line shows: the live shift, today's heart rate from the band sync, or 14 nights of readiness. */
function CardChart({ c, shift, width, height }: { c: CardT; shift: Shift | null; width: number; height: number }) {
  const limit = c.live ? shift?.hr_cap : c.wearer?.hr_limit ?? undefined;
  if (c.live && shift && shift.shift_state !== "off" && (shift.path.length || shift.secs?.length)) {
    const live = !!shift.secs && shift.secs.length > shift.path.length;
    const pts: [number, number][] = live ? smoothHR(shift.secs!) : shift.path.map((p) => [p[0], p[2]]);
    const now = Math.max(shift.minute ?? 0, pts[pts.length - 1][0]);   // the per-second line runs ahead of the last full minute
    const Y = yRange(pts.map((p) => p[1]), 20, [shift.hr_cap]);
    return (
      <TimeChart compact width={width} height={height} x={shiftAxis(now)} y={Y} gap={live ? 1 / 3 : 3}
        lines={[{ pts }]} limit={{ v: shift.hr_cap, label: `${shift.hr_cap}` }} bands={restBands(shift)}
        pins={(shift.alerts_log ?? []).map((a) => a.minute ?? 0)} now={pts[pts.length - 1]}
        nowColor={STATUS[c.status].color === C.muted ? C.bone : STATUS[c.status].color} />
    );
  }
  const pts = c.bio?.points ?? [];
  if (pts.length >= 3) {
    const Y = yRange(pts.map((p) => p[1]), 20, limit ? [limit] : []);
    return (
      <TimeChart compact width={width} height={height} x={clockAxis(pts[0][0], pts[pts.length - 1][0], 2)} y={Y}
        gap={20 * 60_000} lines={[{ pts, color: C.bone, width: 2 }]}
        limit={limit ? { v: limit, label: `${limit}` } : undefined} now={pts[pts.length - 1]} nowColor={C.muted} />
    );
  }
  const nights = scored(c.wearer?.history ?? []);
  if (nights.length >= 2) {
    const line: [number, number][] = nights.map((n, i) => [i, n.score]);
    return (
      <TimeChart compact width={width} height={height}
        x={{ lo: 0, hi: Math.max(1, nights.length - 1), ticks: [0, nights.length - 1], label: (i) => (i === 0 ? `${nights.length} nights` : "Last night") }}
        y={{ lo: 20, hi: 100, ticks: [55, 75] }} lines={[{ pts: line, color: C.muted, width: 2 }]}
        now={line[line.length - 1]} nowColor={readinessColor(line[line.length - 1][1])} />
    );
  }
  return <div className="card-quiet">No nights yet</div>;
}

export function WearerCard({ c, shift, nb, heatNow, onOpen, onSendBreak }: {
  c: CardT; shift: Shift | null; nb: number | null; heatNow: number | null; onOpen: () => void; onSendBreak: () => void;
}) {
  const [ref, size] = useSize<HTMLDivElement>();
  const [bref, bsize] = useSize<HTMLDivElement>();
  const liveOn = c.live && shift && shift.shift_state !== "off";
  const feels = heatNow != null && c.score != null ? Math.round(heatNow + Math.max(0, 75 - c.score) * 0.3) : null;
  const stripes = liveOn ? shift!.stripes.map((s) => (s.rest ? C.shade : strainColor(s.s)))
    : scored(c.wearer?.history ?? []).map((n) => readinessColor(n.score));
  let left: React.ReactNode = null;
  if (liveOn) {
    const s = shift!;
    left = s.shift_state === "alert" ? <span className="kv ember"><b>Break now</b>{s.break_kind === "cooldown" ? "Cool-down" : "Reset"}</span>
      : s.shift_state === "break" ? <span className="kv shade"><b>{s.cleared_in_min != null ? `~${Math.ceil(s.cleared_in_min)} min` : "Resting"}</b>{s.break_kind === "cooldown" ? "Cool-down" : "Reset"}</span>
      : isCleared(s) ? <span className="kv shade"><b>Cleared</b>HR under 110</span>
      : <span className="kv"><b>{nb != null ? `${Math.ceil(nb)} min` : "Steady"}</b>Next break</span>;
  } else if (c.bio?.last_ts && (c.bio.points.length >= 3)) {
    left = <span className="kv"><b>{clock(c.bio.last_ts)}</b>Synced</span>;
  } else if (c.wearer?.date) {
    left = <span className="kv"><b>{c.wearer.nights}</b>Nights</span>;
  }
  return (
    <article className={`card st-${c.status} ${c.live ? "is-live" : ""}`} onClick={onOpen} tabIndex={0}
      onKeyDown={(e) => e.key === "Enter" && onOpen()} aria-label={`${c.label}, ${STATUS[c.status].word}`}>
      <header className="card-top">
        <div className="who-wrap">
          <span className="who">{c.label}</span>
          <Pill status={c.status} cleared={c.cleared} />
        </div>
        {feels != null && (
          <div className="stat feels"><b style={{ color: heatColor(feels) }}>{feels}°</b><span className="lbl">Feels</span></div>
        )}
        {(c.score != null || c.sick) && (
          <div className="stat"><Score score={c.score} sick={c.sick} /><span className="lbl">Readiness</span></div>
        )}
      </header>
      {liveOn && shift!.shift_state === "alert" && <Ladder step={shift!.escalation ?? null} lead={shift!.break_from === "lead"} />}
      <div className="card-chart" ref={ref}>
        {size.w > 0 && <CardChart c={c} shift={shift} width={size.w} height={size.h} />}
      </div>
      <footer className="card-bot">
        {left}
        <div className="bar-wrap" ref={bref}><Barcode colors={stripes.slice(-60)} width={bsize.w} /></div>
        <SendBreak live={c.live} shift={shift} onSend={onSendBreak} />
      </footer>
    </article>
  );
}

/** Unanswered alert: Break now → lead notified → calling the contact. */
export function Ladder({ step, lead }: { step: string | null; lead?: boolean }) {
  const at = step === "calling" ? 2 : step === "lead" ? 1 : 0;
  const steps = [lead ? "Break sent" : "Break now", "Lead notified", "Texting"];
  return (
    <div className="ladder">
      {steps.map((t, i) => <span key={t} className={i < at ? "done" : i === at ? "on" : ""}>{t}</span>)}
    </div>
  );
}

export function SkeletonCard() {
  return (
    <article className="card skel" aria-hidden>
      <header className="card-top"><span className="sk sk-name" /><span className="spacer" /><span className="sk sk-num" /></header>
      <div className="card-chart"><span className="sk sk-chart" /></div>
      <footer className="card-bot"><span className="sk sk-foot" /></footer>
    </article>
  );
}
