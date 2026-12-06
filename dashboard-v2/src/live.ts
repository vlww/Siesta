import { useEffect, useRef, useState, useCallback } from "react";
import type { Bio, Crew, Health, Heat, Shift, ShiftEvent, Today } from "./types";

export type Toast = { id: number; text: string; tone: "alert" | "rest" | "info"; at: number };
export type LogItem = { at: number; text: string; tone: Toast["tone"] };

/** Name of the wearer streaming from the phone, for event toasts (set from the crew list). */
let liveName = "Live";
export const setLiveName = (n: string | undefined) => { if (n) liveName = n; };

const wsUrl = () => `${location.protocol === "https:" ? "wss" : "ws"}://${location.host}/ws/live?role=dashboard`;

/** The live shift feed: state snapshots, beat times (no re-render) and events. */
export function useShift() {
  const [shift, setShift] = useState<Shift | null>(null);
  const [recvAt, setRecvAt] = useState(0);
  const [online, setOnline] = useState(false);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [log, setLog] = useState<LogItem[]>([]);
  const beats = useRef<number[]>([]);        // performance.now() of each beat
  const lastIbi = useRef<number>(0);
  const ws = useRef<WebSocket | null>(null);
  const nextId = useRef(1);

  const push = useCallback((text: string, tone: Toast["tone"]) => {
    const t = { id: nextId.current++, text, tone, at: Date.now() };
    setToasts((x) => [...x, t]);
    setLog((x) => [{ at: t.at, text, tone }, ...x].slice(0, 60));
    setTimeout(() => setToasts((x) => x.filter((y) => y.id !== t.id)), 6000);
  }, []);

  useEffect(() => {
    let stop = false;
    let timer: number | undefined;
    const connect = () => {
      const s = new WebSocket(wsUrl());
      ws.current = s;
      s.onopen = () => setOnline(true);
      s.onclose = () => {
        setOnline(false);
        if (!stop) timer = window.setTimeout(connect, 1500);
      };
      s.onmessage = (e) => {
        const m = JSON.parse(e.data);
        if (m.type === "state") {
          setShift(m as Shift);
          setRecvAt(performance.now());
        } else if (m.type === "beat") {
          const now = performance.now();
          beats.current.push(now);
          lastIbi.current = m.ibi;
          if (beats.current.length > 40) beats.current.splice(0, beats.current.length - 40);
        } else if (m.type === "event") {
          const ev = m as ShiftEvent;
          const who = liveName;
          if (ev.event === "alert") push(`${who}: Break now`, "alert");
          else if (ev.event === "break") push(`${who}: on a break`, "rest");
          else if (ev.event === "cleared") push(`${who}: cleared`, "rest");
          else if (ev.event === "collapse" || ev.event === "checkin") push(`${who}: possible fall`, "alert");
          else if (ev.event === "ok") push(`${who}: OK`, "rest");
          else if (ev.event === "emergency") push("Texting the emergency contact", "alert");
        }
      };
    };
    connect();
    return () => {
      stop = true;
      window.clearTimeout(timer);
      ws.current?.close();
    };
  }, [push]);

  const send = useCallback((m: object) => {
    if (ws.current?.readyState === WebSocket.OPEN) ws.current.send(JSON.stringify(m));
  }, []);

  return { shift, recvAt, online, toasts, log, beats, lastIbi, send };
}

/** Fetch JSON on an interval; every good answer is kept in localStorage, so the console still renders
 *  everything from cache when the network drops (never an empty card during the pitch). */
export function useJson<T>(url: string, everyMs = 0): T | null {
  const key = `siesta:${url}`;
  const [v, setV] = useState<T | null>(() => {
    try { const c = localStorage.getItem(key); return c ? (JSON.parse(c) as T) : null; } catch { return null; }
  });
  useEffect(() => {
    let alive = true;
    const load = () => fetch(url).then((r) => (r.ok ? r.json() : null)).then((j) => {
      if (!alive || !j) return;
      setV(j);
      try { localStorage.setItem(key, JSON.stringify(j)); } catch { /* full: keep memory copy */ }
    }).catch(() => {});
    load();
    const t = everyMs ? window.setInterval(load, everyMs) : undefined;
    return () => { alive = false; window.clearInterval(t); };
  }, [url, everyMs, key]);
  return v;
}

export const useCrew = () => useJson<Crew>("/api/crew", 5 * 60_000);
export const useHeat = (q = "") => useJson<Heat>("/api/heat" + q, 30 * 60_000);
export const useToday = (q = "") => useJson<Today>("/api/today" + q, 30 * 60_000);
export const useBio = () => useJson<Bio>("/api/crew/biometrics", 60_000);
export const useHealth = () => useJson<Health>("/api/health", 5_000);

/** A number that springs to its new value (values tween instead of jumping). */
export function useTween(target: number | null | undefined, ms = 600): number | null {
  const [v, setV] = useState<number | null>(target ?? null);
  const from = useRef<number | null>(target ?? null);
  useEffect(() => {
    if (target == null) { setV(null); from.current = null; return; }
    const a = from.current ?? target, t0 = performance.now();
    let raf = 0;
    const step = (now: number) => {
      const k = Math.min(1, (now - t0) / ms);
      const e = 1 - Math.pow(1 - k, 3);
      const x = a + (target - a) * e;
      setV(x); from.current = x;
      if (k < 1) raf = requestAnimationFrame(step);
    };
    raf = requestAnimationFrame(step);
    return () => cancelAnimationFrame(raf);
  }, [target, ms]);
  return v;
}

/** Re-render on an interval (for countdowns and clocks). */
export function useTick(ms: number) {
  const [, set] = useState(0);
  useEffect(() => {
    const t = window.setInterval(() => set((x) => x + 1), ms);
    return () => window.clearInterval(t);
  }, [ms]);
}

/**
 * Next break in minutes, counting down smoothly between minute updates.
 * Only ever moves down within a work block.
 */
export function useNextBreak(shift: Shift | null, recvAt: number) {
  const floor = useRef<{ block: number; minute: number; v: number } | null>(null);
  if (!shift || shift.next_break_min == null) return null;
  const elapsedMin = ((performance.now() - recvAt) / 1000) * (shift.rate || 1) / 60;
  let v = Math.max(0, shift.next_break_min - Math.min(elapsedMin, 1));
  const f = floor.current;
  const minute = shift.minute ?? 0;
  // same work block of the same shift (a new shift restarts the minute count)
  if (f && f.block === shift.block_start && minute >= f.minute) v = Math.min(v, f.v);
  floor.current = { block: shift.block_start, minute, v };
  return v;
}

/** Seconds since the last reading, counting up between updates. */
export function staleSeconds(shift: Shift | null, recvAt: number) {
  if (!shift || shift.last_reading_age_s == null) return null;
  return shift.last_reading_age_s + (performance.now() - recvAt) / 1000;
}
