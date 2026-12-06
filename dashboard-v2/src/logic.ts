import type { Bio, BioWearer, Crew, Shift, Wearer, Night } from "./types";
import { STATUS, type Status } from "./theme";

export type Card = {
  key: string;
  w: number | null;
  label: string;
  live: boolean;                 // the wearer streaming from the phone right now
  status: Status;
  cleared: boolean;
  score: number | null;
  sick: boolean;
  wearer: Wearer | null;
  bio: BioWearer | null;
};

/** Per-second heart rate for drawing: a 5-point median drops single-reading glitches, then the line may climb or
 *  fall at most 4 bpm a second (faster than a real heart changes), so a late batch of readings ramps up to its
 *  level instead of drawing a vertical spike. Points are [shift minute, bpm]; display only, alerts use minutes. */
export function smoothHR(pts: [number, number][]): [number, number][] {
  const out: [number, number][] = [];
  for (let i = 0; i < pts.length; i++) {
    const w = pts.slice(Math.max(0, i - 2), i + 3).map((p) => p[1]).sort((a, b) => a - b);
    let v = w[Math.floor(w.length / 2)];
    if (out.length) {
      const prev = out[out.length - 1];
      const dt = (pts[i][0] - prev[0]) * 60;
      if (dt < 20) {   // across a real gap the line breaks anyway
        const lim = 4 * Math.max(1, dt);
        v = Math.min(prev[1] + lim, Math.max(prev[1] - lim, v));
      }
    }
    out.push([pts[i][0], v]);
  }
  return out;
}

export const lastRest = (s: Shift | null) => !!s && s.stripes.length > 0 && s.stripes[s.stripes.length - 1].rest;
export const isCleared = (s: Shift | null) => !!s && s.shift_state === "cleared" && lastRest(s);

/** Live wearer status, the same thresholds as the phone's heat check (Store.HeatLevel: running hot) and band light. */
export function liveStatus(s: Shift | null, nb: number | null): Status {
  if (!s || s.shift_state === "off") return "off";
  if (s.shift_state === "alert") return "alert";
  if (s.shift_state === "break" || isCleared(s)) return "break";
  const hr = s.heart_rate, lim = s.hr_cap, core = s.core_temp;
  const near = (nb != null && nb <= 5) || (hr != null && hr >= 0.9 * lim) || (core != null && core >= 37.5);
  return near ? "near" : "ok";
}

/** One card per wearer, most urgent first: status, then the live wearer, then lowest readiness. */
export function cards(crew: Crew | null, bio: Bio | null, shift: Shift | null, nb: number | null): Card[] {
  const ws = crew?.wearers ?? [];
  const me = ws.find((w) => w.me) ?? null;
  const byW = new Map((bio?.wearers ?? []).map((b) => [b.w, b]));
  const live: Card = {
    key: "you", w: me?.w ?? null, label: me?.label ?? "Live", live: true, status: liveStatus(shift, nb), cleared: isCleared(shift),
    score: me?.score ?? null, sick: me?.sick ?? false, wearer: me, bio: me ? byW.get(me.w) ?? null : null,
  };
  const others: Card[] = ws.filter((w) => !w.me).map((w) => ({
    key: `w${w.w}`, w: w.w, label: w.label, live: false, status: "off", cleared: false,
    score: w.score, sick: w.sick, wearer: w, bio: byW.get(w.w) ?? null,
  }));
  const all = [live, ...others];
  return all.sort((a, b) => STATUS[a.status].rank - STATUS[b.status].rank
    || Number(b.live) - Number(a.live)
    || (a.sick === b.sick ? 0 : a.sick ? -1 : 1)
    || (a.score ?? 999) - (b.score ?? 999));
}

export function counts(list: Card[]): Record<Status, number> {
  const c: Record<Status, number> = { alert: 0, break: 0, near: 0, ok: 0, off: 0 };
  for (const x of list) c[x.status] += 1;
  return c;
}

/** Consecutive rest minutes of the shift, as [start, end] minute ranges (shaded break bands). */
export function restBands(s: Shift): [number, number][] {
  const out: [number, number][] = [];
  const mins = s.path.map((p) => p[0]);
  s.stripes.forEach((st, i) => {
    if (!st.rest) return;
    const m = mins[i] ?? i;
    const last = out[out.length - 1];
    if (last && m - last[1] <= 1.01) last[1] = m + 1;
    else out.push([m, m + 1]);
  });
  return out;
}

/** Heart rate of the most recent break, minute by minute (rest minutes of the path, or the open break). */
export function lastBreakHR(s: Shift): number[] {
  if (s.shift_state === "break" && s.break_hr.length) return s.break_hr;
  const runs: number[][] = [];
  let cur: number[] = [];
  s.stripes.forEach((st, i) => {
    if (st.rest && s.path[i]) cur.push(s.path[i][2]);
    else if (cur.length) { runs.push(cur); cur = []; }
  });
  if (cur.length) runs.push(cur);
  return runs[runs.length - 1] ?? [];
}

/** Exponential recovery, HR(t) = rest + A·e^(−t/τ), anchored at the first break minute (τ = 3.1 min, from real breaks). */
export function recoveryFit(hrs: number[], tau = 3.1, rest = 68) {
  if (!hrs.length) return null;
  const a = hrs[0] - rest;
  const at = (t: number) => rest + a * Math.exp(-(t - 1) / tau);
  const clearedAt = 1 + tau * Math.log(Math.max(1.0001, a / (110 - rest)));
  return { at, clearedAt };
}

/** Prototype plan rule (backend day_plan): readiness shifts the heat; resets every N min of work by zone
 *  (3 min, the learned clearing time); cool-downs (10 min) every other break in Danger, every break above. */
export const RESET_EVERY: Record<string, number> = { Caution: 50, "Extreme caution": 40, Danger: 25, "Extreme danger": 20 };
export const effHeat = (hi: number, score: number | null) => hi + Math.max(0, 75 - (score ?? 75)) * 0.3;
export const planZone = (eff: number) =>
  eff >= 125 ? "Extreme danger" : eff >= 103 ? "Danger" : eff >= 90 ? "Extreme caution" : "Caution";
export type Block = { x: number; w: number; kind: "work" | "reset" | "cooldown" };
export function planFor(peak: number, score: number | null, sick: boolean, span = 480) {
  const zone = sick ? "Extreme danger" : planZone(effHeat(peak, score));
  const blocks: Block[] = [];
  let t = 0, n = 0;
  while (t < span) {
    const w = Math.min(RESET_EVERY[zone], span - t);
    blocks.push({ x: t, w, kind: "work" }); t += w;
    if (t >= span) break;
    n += 1;
    const cool = zone === "Extreme danger" || (zone === "Danger" && n % 2 === 0);
    const r = Math.min(cool ? 10 : 3, span - t);
    blocks.push({ x: t, w: r, kind: cool ? "cooldown" : "reset" }); t += r;
  }
  const rest = blocks.filter((b) => b.kind !== "work");
  return { zone, blocks, rest: rest.reduce((a, b) => a + b.w, 0),
    resets: rest.filter((b) => b.kind === "reset").length, cools: rest.filter((b) => b.kind === "cooldown").length };
}

export const nightDate = (d: string) => new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8));
export const shortDate = (d: string) => nightDate(d).toLocaleDateString(undefined, { month: "short", day: "numeric" });
/** The last 14 nights as dates ending at `last` (YYYYMMDD). */
export function last14(last: string): string[] {
  return Array.from({ length: 14 }, (_, i) => {
    const dt = nightDate(last); dt.setDate(dt.getDate() + i - 13);
    return `${dt.getFullYear()}${String(dt.getMonth() + 1).padStart(2, "0")}${String(dt.getDate()).padStart(2, "0")}`;
  });
}
export const scored = (h: Night[]) => h.filter((n) => n.score != null) as (Night & { score: number })[];

/** Resting heart rate last night vs this wearer's own normal. */
export function rhrVsNormal(w: Wearer | null): { v: number; d: number } | null {
  const dr = w?.drivers.find((x) => x.name.startsWith("Resting"));
  if (!dr || dr.value == null || dr.normal == null) return null;
  return { v: Math.round(dr.value), d: Math.round(dr.value - dr.normal) };
}
