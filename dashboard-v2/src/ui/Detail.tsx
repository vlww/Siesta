import { useEffect } from "react";
import type { Card as CardT } from "../logic";
import { isCleared, lastBreakHR, recoveryFit, restBands, last14, planFor, shortDate } from "../logic";
import type { Night, Shift, Signals, Today } from "../types";
import { C, STATUS, clock, coreColor, readinessColor, readinessText, readinessWord, strainColor } from "../theme";
import { useTween } from "../live";
import { useSize } from "./useSize";
import { TimeChart, clockAxis, shiftAxis, yRange } from "./TimeChart";
import { StrainMap } from "./StrainMap";
import { Thermometer } from "./Thermometer";
import { Stripes } from "./Stripes";
import { Ring } from "./Ring";
import { HeatShift, zoneColor } from "./HeatShift";
import { Ladder, Pill, SendBreak } from "./Card";

/** Slide-over with everything for one wearer. Esc or the scrim closes it. */
export function Detail({ c, shift, nb, today, onClose, onSendBreak }: {
  c: CardT; shift: Shift | null; nb: number | null; today: Today | null; onClose: () => void; onSendBreak: () => void;
}) {
  useEffect(() => {
    const on = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", on);
    return () => window.removeEventListener("keydown", on);
  }, [onClose]);
  const liveOn = c.live && !!shift && shift.shift_state !== "off";
  return (
    <div className="scrim" onClick={onClose}>
      <aside className="detail" onClick={(e) => e.stopPropagation()} role="dialog" aria-label={c.label}>
        <header className="d-head">
          <h1>{c.label}</h1>
          <Pill status={c.status} cleared={c.cleared} />
          {liveOn && shift!.shift_state === "alert" && <Ladder step={shift!.escalation ?? null} lead={shift!.break_from === "lead"} />}
          <span className="spacer" />
          <SendBreak live={c.live} shift={shift} onSend={onSendBreak} big />
          {liveOn && shift!.shift_state === "alert" && shift!.break_from === "lead" && <span className="sent">Break sent</span>}
          <button className="close" onClick={onClose} aria-label="Close">Esc</button>
        </header>
        <div className="d-body">
          {liveOn ? <LiveDetail shift={shift!} nb={nb} /> : null}
          <WearerDetail c={c} today={today} compact={liveOn} />
        </div>
      </aside>
    </div>
  );
}

/* ---------- the live wearer ---------- */

function Big({ label, v, digits = 0, unit, color, est }: { label: string; v: number | null; digits?: number; unit?: string; color?: string; est?: boolean }) {
  const t = useTween(v);
  return (
    <div className="big-stat">
      <div className="lbl">{label}{est && <span className="est"> est.</span>}</div>
      <div className="num" style={{ color }}>{t == null ? "–" : t.toFixed(digits)}{unit && <small>{unit}</small>}</div>
    </div>
  );
}

function Chip({ label, v, unit }: { label: string; v: number | null | undefined; unit: string }) {
  if (v == null || v <= 0) return null;
  return <span className="chip"><span className="lbl">{label}</span><b>{Math.round(v)}</b><span className="lbl">{unit}</span></span>;
}

function LiveDetail({ shift: s, nb }: { shift: Shift; nb: number | null }) {
  const [ref, size] = useSize<HTMLDivElement>();
  const w = size.w;
  const cleared = isCleared(s);
  const live = !!s.secs && s.secs.length > s.path.length;
  const pts: [number, number][] = live ? s.secs! : s.path.map((p) => [p[0], p[2]]);
  const now = Math.max(s.minute ?? 0, pts.length ? pts[pts.length - 1][0] : 0);   // per-second line runs ahead of the minute
  // heart rate now: the last 10 s of the band's per-second readings (the minute value lags up to a minute)
  const recent = live ? pts.slice(-10) : [];
  const hrNow = recent.length ? Math.round(recent.reduce((a, q) => a + q[1], 0) / recent.length) : s.heart_rate;
  const X = shiftAxis(now);
  const hrY = yRange(pts.map((p) => p[1]).concat(s.hr_cap), 20, [], 6);
  const corePts: [number, number][] = s.path.map((p) => [p[0], p[1]]);
  const cone = (s.cone ?? []).map((q) => [q[0], q[2], q[3]] as [number, number, number]);
  const coreX = shiftAxis(Math.max(now, ...(cone.length ? [cone[cone.length - 1][0] / 1.12] : [0])));
  const coreY = yRange(corePts.map((p) => p[1]).concat(cone.flatMap((q) => [q[1], q[2]])), 0.5, [37.5, 38.0], 0.1);
  const hero = s.shift_state === "alert" ? { word: "Break now", color: C.ember, sub: s.break_kind === "cooldown" ? "Cool-down" : "Reset" }
    : s.shift_state === "break" ? { word: s.cleared_in_min != null ? `~${Math.ceil(s.cleared_in_min)} min` : "Resting", color: C.shade, sub: s.break_from === "self" ? "Own break" : s.break_kind === "cooldown" ? "Cool-down" : "Reset" }
    : cleared ? { word: "Cleared", color: C.shade, sub: "Back to it" }
    : { word: nb != null ? `${Math.ceil(nb)} min` : "Steady", color: nb != null && nb <= 5 ? C.amber : C.bone, sub: nb != null ? `Next break · ${clock(Date.now() + (nb * 60_000) / Math.max(1, s.rate || 1))}` : "Next break" };
  const half = Math.floor((w - 32) / 2);
  const third = Math.floor((w - 64) / 3);
  return (
    <section className="d-live" ref={ref}>
      <div className="d-hero">
        <div className="hero-block">
          <div className="lbl">{hero.sub}</div>
          <div className="hero-word" style={{ color: hero.color }}>{hero.word}</div>
        </div>
        <Big label="Heart rate" v={hrNow} unit=" bpm" color={hrNow != null && hrNow >= 0.9 * s.hr_cap ? C.amber : C.bone} />
        <Big label="Core temp" est v={s.core_temp} digits={1} unit=" °C" color={s.core_temp != null ? coreColor(s.core_temp) : undefined} />
        <Big label="Heat strain" v={s.strain} digits={1} color={s.strain != null ? strainColor(s.strain) : undefined} />
        <div className="chips">
          <Chip label="HRV" v={s.hrv} unit="ms" />
          <Chip label="Breathing" v={s.breathing} unit="/min" />
          <Chip label="SpO2" v={s.spo2} unit="%" />
          <BandChip shift={s} />
        </div>
      </div>
      {w > 0 && (
        <>
          <h2 className="d-h">Heart rate <span className="lbl">limit {s.hr_cap}</span></h2>
          <TimeChart width={w} height={300} x={X} y={{ ...hrY, label: (v) => `${v}` }} gap={live ? 1 / 3 : 3}
            lines={[{ pts }]} limit={{ v: s.hr_cap, label: `Limit ${s.hr_cap}` }} bands={restBands(s)}
            pins={(s.alerts_log ?? []).map((a) => a.minute ?? 0)} now={pts[pts.length - 1] ?? null}
            nowColor={STATUS[s.shift_state === "alert" ? "alert" : "ok"].color} />
          <div className="d-row">
            <div style={{ width: third }}>
              <h2 className="d-h">Core temp <span className="lbl">est. · next 10 min</span></h2>
              <TimeChart width={third} height={300} x={coreX} y={{ ...coreY, label: (v) => `${v.toFixed(1)}°` }}
                lines={[{ pts: corePts, color: C.bone }]} cone={cone} coneColor={C.orange}
                limit={{ v: 38.0, label: "38.0°" }} bands={restBands(s)} now={corePts[corePts.length - 1] ?? null}
                nowColor={s.core_temp != null ? coreColor(s.core_temp) : C.bone} />
            </div>
            <div style={{ width: third }}>
              <h2 className="d-h">Heat strain</h2>
              <StrainMap path={s.path} width={third} height={300} />
            </div>
            <div style={{ width: third }}>
              <h2 className="d-h">Core temp <span className="lbl">est.</span></h2>
              <Thermometer core={s.core_temp} height={300} width={third} cone={s.cone} />
            </div>
          </div>
          <h2 className="d-h">This session</h2>
          <Stripes stripes={s.stripes} width={w} height={48} minCols={Math.max(60, s.stripes.length)}
            labels={{ start: clock(Date.now() - (now * 60_000) / Math.max(1, s.rate || 1)), now: "Now" }} />
          <div className="d-row">
            <div style={{ width: half }}><Breaks shift={s} /></div>
            <div style={{ width: half }}><Recovery shift={s} width={half} /></div>
          </div>
        </>
      )}
    </section>
  );
}

function BandChip({ shift }: { shift: Shift }) {
  const b = shift.band;
  if (b.connected === false) return <span className="chip warn">No band</span>;
  return (
    <span className={`chip ${b.worn === false ? "warn" : ""}`}>
      <span className="lbl">Band</span>{b.battery != null && <b>{b.battery}%</b>}
      <span className="lbl">{b.worn === false ? "Off wrist" : "Worn"}</span>
    </span>
  );
}

/** Every break of the session: a 3-min reset or a 10-min cool-down, why, and how it ended. */
function Breaks({ shift }: { shift: Shift }) {
  const list = shift.alerts_log ?? [];
  const resets = list.filter((a) => a.kind !== "cooldown").length, cools = list.length - resets;
  return (
    <div>
      <h2 className="d-h">Breaks <span className="lbl">{resets} reset · {cools} cool-down</span></h2>
      {list.length === 0 ? <div className="quiet">None yet</div> : (
        <ul className="breaks">
          {list.slice(-5).reverse().map((a, i) => (
            <li key={i}>
              <span className="b-kind" style={{ color: a.kind === "cooldown" ? C.shade : C.bone }}>{a.kind === "cooldown" ? "Cool-down" : "Reset"}</span>
              <span className="b-at">{a.minute != null ? shiftAxis(a.minute).label(a.minute) : ""}</span>
              <span className="b-why">{a.reason}</span>
              {a.outcome && <span className="b-out">{a.outcome}</span>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

/** Last break's heart rate against this wearer's recovery curve: when it crosses 110 they are cleared. */
function Recovery({ shift, width }: { shift: Shift; width: number }) {
  const hrs = lastBreakHR(shift);
  const fit = recoveryFit(hrs);
  if (!fit) return <div><h2 className="d-h">Recovery</h2><div className="quiet">After the first break</div></div>;
  const span = Math.max(6, hrs.length + 1, Math.ceil(fit.clearedAt) + 1);
  const curve: [number, number][] = Array.from({ length: span * 4 + 1 }, (_, i) => [1 + i / 4, fit.at(1 + i / 4)]);
  const dots: [number, number][] = hrs.map((h, i) => [i + 1, h]);
  const Y = yRange(hrs.concat(110), 20, [], 6);
  return (
    <div>
      <h2 className="d-h">Recovery <span className="lbl">cleared at ~{fit.clearedAt.toFixed(1)} min</span></h2>
      <TimeChart width={width} height={220} x={{ lo: 1, hi: span, ticks: Array.from({ length: span }, (_, i) => i + 1), label: (v) => `${v}m` }}
        y={{ ...Y, label: (v) => `${v}` }} lines={[{ pts: curve, color: C.shade, width: 2, dashed: true }, { pts: dots, color: C.bone }]}
        limit={{ v: 110, label: "110", color: C.shade }} now={dots[dots.length - 1]} nowColor={C.shade} />
    </div>
  );
}

/* ---------- everyone: readiness, why, trends, today's plan ---------- */

const SIG: { k: keyof Signals; label: string; unit: string; fmt: (v: number) => string; worseUp: boolean }[] = [
  { k: "asleep", label: "Sleep", unit: "", fmt: (v) => `${Math.floor(v / 60)}h${String(Math.round(v % 60)).padStart(2, "0")}`, worseUp: false },
  { k: "rhr", label: "Resting HR", unit: "bpm", fmt: (v) => `${Math.round(v)}`, worseUp: true },
  { k: "hrv", label: "HRV", unit: "ms", fmt: (v) => `${Math.round(v)}`, worseUp: false },
  { k: "rr", label: "Breathing", unit: "/min", fmt: (v) => v.toFixed(1), worseUp: true },
];

function WearerDetail({ c, today, compact }: { c: CardT; today: Today | null; compact: boolean }) {
  const [ref, size] = useSize<HTMLDivElement>();
  const w = size.w;
  const wr = c.wearer;
  const hist = wr?.history ?? [];
  const last = wr?.date ?? hist[hist.length - 1]?.date ?? null;
  const dates = last ? last14(last) : [];
  const byDate = new Map(hist.map((n) => [n.date, n]));
  const nights = dates.map((d) => byDate.get(d) ?? null);
  const peak = today?.hours.length ? Math.max(...today.hours.map((h) => h.hi)) : null;
  const plan = peak != null ? planFor(peak, c.score, c.sick) : null;
  const add = Math.max(0, 75 - (c.score ?? 75)) * 0.3;
  const bio = c.bio?.points ?? [];
  const half = Math.floor((w - 32) / 2);
  return (
    <section className="d-wearer" ref={ref}>
      {!compact && (
        <div className="d-ready">
          <Dial score={c.score} sick={c.sick} />
          <div className="why">
            {SIG.map((s) => <Why key={s.k} s={s} night={nights[nights.length - 1]} normal={wr?.normal} />)}
          </div>
        </div>
      )}
      {w > 0 && (
        <>
          {!compact && bio.length >= 3 && (
            <>
              <h2 className="d-h">Heart rate today <span className="lbl">synced {clock(c.bio!.last_ts ?? bio[bio.length - 1][0])}</span></h2>
              <TimeChart width={w} height={240} x={clockAxis(bio[0][0], bio[bio.length - 1][0], 1)}
                y={{ ...yRange(bio.map((p) => p[1]), 20, wr?.hr_limit ? [wr.hr_limit] : []), label: (v) => `${v}` }}
                gap={20 * 60_000} lines={[{ pts: bio }]} now={bio[bio.length - 1]} nowColor={C.muted}
                limit={wr?.hr_limit ? { v: wr.hr_limit, label: `Limit ${wr.hr_limit}` } : undefined} />
            </>
          )}
          {!compact && (
            <>
              <h2 className="d-h">Today's heat <span className="lbl">{plan ? planText(plan, c.sick) : ""}</span></h2>
              {today && <HeatShift hours={today.hours} width={w} height={300}
                shifted={add > 0.5 ? [{ label: "Their heat", add, color: readinessColor(c.score ?? 40) }] : []}
                plan={c.sick ? null : plan?.blocks} planZoneColor={plan ? zoneColor(plan.zone) : undefined} />}
            </>
          )}
          <div className="d-row">
            <div style={{ width: compact ? w : half }}>
              <h2 className="d-h">Readiness <span className="lbl">14 nights</span></h2>
              <ReadinessLine nights={nights} dates={dates} width={compact ? w : half} />
            </div>
            {!compact && (
              <div className="trends" style={{ width: half }}>
                {SIG.map((s) => (
                  <div key={s.k} style={{ width: Math.floor((half - 16) / 2) }}>
                    <h2 className="d-h">{s.label}</h2>
                    <Trend nights={nights} k={s.k} normal={wr?.normal?.[s.k] ?? null} width={Math.floor((half - 16) / 2)} fmt={s.fmt} />
                  </div>
                ))}
              </div>
            )}
          </div>
        </>
      )}
    </section>
  );
}

const planText = (p: ReturnType<typeof planFor>, sick: boolean) =>
  sick ? "Light activity only" : `${p.zone} · ${p.resets} resets · ${p.cools} cool-downs`;

function Dial({ score, sick }: { score: number | null; sick: boolean }) {
  const v = useTween(score);
  const col = score != null ? readinessText(score) : C.ember;
  return (
    <div className="dial">
      <Ring frac={(v ?? 0) / 100} size={200} color={score != null ? readinessColor(score) : C.rule} stroke={10} />
      <div className="dial-in">
        <div className="num" style={{ color: col }}>{score != null ? Math.round(v ?? score) : sick ? "Low" : "–"}</div>
        <div className="lbl">{score != null ? readinessWord(score) : sick ? "Take it easy" : "No nights yet"}</div>
      </div>
    </div>
  );
}

function Why({ s, night, normal }: { s: (typeof SIG)[number]; night: Night | null; normal?: Signals }) {
  const v = night?.signals?.[s.k] ?? null, n = normal?.[s.k] ?? null;
  const d = v != null && n != null ? v - n : null;
  const rel = d != null && n ? d / n : 0;
  const worse = d != null && (s.worseUp ? rel > 0.05 : rel < -0.05);
  const same = d != null && (s.k === "rr" ? Math.abs(d) < 0.05 : Math.round(Math.abs(d)) === 0);
  const diff = d == null ? "" : s.k === "asleep" ? `${d > 0 ? "+" : "−"}${Math.round(Math.abs(d))} min`
    : `${d > 0 ? "+" : "−"}${s.k === "rr" ? Math.abs(d).toFixed(1) : Math.round(Math.abs(d))}`;
  return (
    <div className={`why-chip ${worse ? "worse" : ""}`}>
      <div className="lbl">{s.label}</div>
      <div className="num">{v != null ? s.fmt(v) : "–"}<small>{s.unit}</small></div>
      <div className="lbl d">{d == null ? "No normal yet" : same ? "Normal" : `${diff} vs normal`}</div>
    </div>
  );
}

function ReadinessLine({ nights, dates, width }: { nights: (Night | null)[]; dates: string[]; width: number }) {
  const pts: [number, number][] = nights.flatMap((n, i) => (n?.score != null ? [[i, n.score] as [number, number]] : []));
  if (pts.length < 1) return <div className="quiet">No nights yet</div>;
  return (
    <TimeChart width={width} height={240} gap={1.5}
      x={{ lo: 0, hi: 13, ticks: [0, 4, 9, 13], label: (i) => (i === 13 ? "Last night" : shortDate(dates[i])) }}
      y={{ lo: 20, hi: 100, ticks: [55, 75, 100], label: (v) => `${v}` }}
      lines={[{ pts, color: C.muted, width: 2 }]} now={pts[pts.length - 1]} nowColor={readinessColor(pts[pts.length - 1][1])} />
  );
}

function Trend({ nights, k, normal, width, fmt }: { nights: (Night | null)[]; k: keyof Signals; normal: number | null; width: number; fmt: (v: number) => string }) {
  const pts: [number, number][] = nights.flatMap((n, i) => (n?.signals?.[k] != null ? [[i, n.signals[k] as number] as [number, number]] : []));
  if (pts.length < 2) return <div className="quiet">–</div>;
  const vals = pts.map((p) => p[1]).concat(normal ?? []);
  const lo = Math.min(...vals), hi = Math.max(...vals), pad = (hi - lo) * 0.15 || 1;
  return (
    <div className="trend">
      <div className="num">{fmt(pts[pts.length - 1][1])}</div>
      <TimeChart compact width={width} height={110} gap={1.5} x={{ lo: 0, hi: 13, ticks: [], label: () => "" }}
        y={{ lo: lo - pad, hi: hi + pad }} lines={[{ pts, color: C.bone, width: 2 }]}
        limit={normal != null ? { v: normal, label: "normal", color: C.muted } : undefined}
        now={pts[pts.length - 1]} nowColor={C.bone} />
    </div>
  );
}

