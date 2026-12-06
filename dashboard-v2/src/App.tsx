import { sleepDur } from "./ui/Sleep";
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { setLiveName, useBio, useCrew, useHeat, useNextBreak, useShift, useTick, useToday } from "./live";
import type { Toast } from "./live";
import type { Heat, Night, Today, Wearer } from "./types";
import { C, STATUS, clock, heatColor, heatZone, readinessColor, readinessText, type Status } from "./theme";
import { cards, counts, last14, shortDate, type Card } from "./logic";
import { SkeletonCard, WearerCard } from "./ui/Card";
import { Detail } from "./ui/Detail";
import { HeatShift } from "./ui/HeatShift";
import { useSize } from "./ui/useSize";
import { api } from "./server";
import { PLACES, heatQuery, setSettings, useSettings, type Settings } from "./settings";

type Tab = "crew" | "readiness";

/** Presenter keys: no on-screen hint. */
function usePresenterKeys(send: (m: object) => void) {
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || (e.target as HTMLElement)?.tagName === "INPUT") return;
      const k = e.key.toLowerCase();
      if (k === "r") send({ cmd: "feed" });
      else if (["1", "2", "3", "4", "8"].includes(k)) send({ cmd: "speed", key: +k });
      else if (k === "b") send({ cmd: "break" });
      else if (k === "c") send({ cmd: "resume" });
      else if (k === "e") send({ cmd: "call" });
      else if (k === "f") send({ cmd: "checkin" });
      else if (k === "p") send({ cmd: "pair" });
      else if (k === "0") send({ cmd: "reset" });
    };
    window.addEventListener("keydown", on);
    return () => window.removeEventListener("keydown", on);
  }, [send]);
}

export function App() {
  const st = useSettings();
  return <Console key={st.theme} st={st} />;
}

function Console({ st }: { st: Settings }) {
  const live = useShift();
  const crew = useCrew();
  const heat = useHeat(heatQuery(st));
  const today = useToday(heatQuery(st));
  const bio = useBio();
  const [tab, setTab] = useState<Tab>("crew");
  const [open, setOpen] = useState<string | null>(null);
  useTick(500);
  usePresenterKeys(live.send);

  const s = live.shift;
  const nb = useNextBreak(s, live.recvAt);
  const list = useMemo(() => cards(crew, bio, s, nb), [crew, bio, s, nb]);
  const n = counts(list);
  const me = crew?.wearers.find((w) => w.me);
  setLiveName(me?.label);
  const sendBreak = useCallback(() => live.send({ cmd: "send_break", w: me?.w ?? 5 }), [live.send, me?.w]);
  const close = useCallback(() => setOpen(null), []);
  const sel = open ? list.find((c) => c.key === open) ?? null : null;
  const heatNow = heat?.heat_index_f ?? today?.heat.now ?? null;

  return (
    <div className={`app ${s?.shift_state === "alert" ? "is-alert" : ""}`}>
      <TopBar heat={heat} today={today} counts={n} online={live.online} st={st} />
      <nav className="tabs">
        <button className={tab === "crew" ? "on" : ""} onClick={() => setTab("crew")}>Crew <span>{list.length}</span></button>
        <button className={tab === "readiness" ? "on" : ""} onClick={() => setTab("readiness")}>Readiness</button>
      </nav>
      {tab === "crew"
        ? <CrewGrid list={crew ? list : null} shift={s} nb={nb} heatNow={heatNow} onOpen={setOpen} onSendBreak={sendBreak} />
        : <ReadinessTab wearers={crew?.wearers ?? null} today={today} onOpen={(w) => setOpen(w.me ? "you" : `w${w.w}`)} />}
      <Toasts toasts={live.toasts} />
      {sel && <Detail c={sel} shift={s} nb={nb} today={today} onClose={close} onSendBreak={sendBreak} />}
    </div>
  );
}

function TopBar({ heat, today, counts: n, online, st }: {
  heat: Heat | null; today: Today | null; counts: Record<Status, number>; online: boolean; st: Settings;
}) {
  const hi = heat?.heat_index_f ?? today?.heat.now ?? null;
  const [gear, setGear] = useState(false);
  const hot = st.heat === "hot";
  const order: Status[] = ["alert", "break", "near", "ok", "off"];
  return (
    <header className="top">
      <img src={api(st.theme === "light" ? "/brand/siesta_wordmark_crimson.svg" : "/brand/siesta_wordmark_white.svg")} alt="Siesta" className="wordmark" />
      {hi != null && (
        <div className="heat">
          <span className="heat-now" style={{ color: heatColor(hi) }}>{Math.round(hi)}°</span>
          <span className="heat-meta">
            <span className={`lbl ${hot ? "hot" : ""}`}>{hot ? "Hot day" : `Heat index · ${heat?.place?.split(",")[0] ?? PLACES[st.place]?.label ?? ""}`}</span>
            <b style={{ color: heatColor(hi) }}>{heatZone(hi)}</b>
          </span>
        </div>
      )}
      <span className="spacer" />
      <div className="counts">
        {order.map((k) => (
          <span key={k} className={`count c-${k} ${n[k] ? "" : "zero"}`} style={{ color: n[k] ? STATUS[k].color : undefined }}>
            <b>{n[k]}</b>{STATUS[k].word}
          </span>
        ))}
      </div>
      {!online && <span className="offline">Offline · cached</span>}
      <div className="clock">{clock(new Date())}</div>
      <button className={`gear ${gear ? "on" : ""}`} onClick={() => setGear((g) => !g)} aria-label="Settings">
        <svg width="28" height="28" viewBox="-12 -12 24 24" fill="currentColor" aria-hidden>
          {Array.from({ length: 8 }, (_, k) => <rect key={k} x={-2} y={-11} width={4} height={5} rx={1} transform={`rotate(${k * 45})`} />)}
          <circle r={7.5} />
          <circle r={3} fill="var(--bg)" />
        </svg>
      </button>
      {gear && <SettingsPanel st={st} heat={heat} onClose={() => setGear(false)} />}
    </header>
  );
}

/** FLIP: cards glide to their new place when the order changes (spring easing from the phone). */
function useFlip(keys: string[]) {
  const els = useRef(new Map<string, HTMLElement>());
  const prev = useRef(new Map<string, DOMRect>());
  const sig = keys.join(",");
  useLayoutEffect(() => {
    const next = new Map<string, DOMRect>();
    els.current.forEach((el, k) => {
      const r = el.getBoundingClientRect();
      next.set(k, r);
      const p = prev.current.get(k);
      if (!p) return;
      const dx = p.left - r.left, dy = p.top - r.top;
      if (Math.abs(dx) < 1 && Math.abs(dy) < 1) return;
      el.animate([{ transform: `translate(${dx}px, ${dy}px)` }, { transform: "translate(0, 0)" }],
        { duration: 580, easing: getComputedStyle(document.documentElement).getPropertyValue("--spring").trim() || "ease-out" });
    });
    prev.current = next;
  }, [sig]);
  return (k: string) => (el: HTMLElement | null) => { if (el) els.current.set(k, el); else els.current.delete(k); };
}

function CrewGrid({ list, shift, nb, heatNow, onOpen, onSendBreak }: {
  list: Card[] | null; shift: ReturnType<typeof useShift>["shift"]; nb: number | null; heatNow: number | null;
  onOpen: (k: string) => void; onSendBreak: () => void;
}) {
  const reg = useFlip((list ?? []).map((c) => c.key));
  return (
    <main className="grid">
      {list == null
        ? Array.from({ length: 8 }, (_, i) => <SkeletonCard key={i} />)
        : list.map((c) => (
          <div key={c.key} ref={reg(c.key)} className="cell">
            <WearerCard c={c} shift={c.live ? shift : null} nb={nb} heatNow={heatNow} onOpen={() => onOpen(c.key)} onSendBreak={onSendBreak} />
          </div>
        ))}
    </main>
  );
}

/* ---------- Readiness tab ---------- */

const SIGS: { k: "asleep" | "rhr" | "hrv" | "rr"; label: string; fmt: (v: number) => React.ReactNode }[] = [
  { k: "asleep", label: "Sleep", fmt: sleepDur },
  { k: "rhr", label: "Resting HR", fmt: (v) => `${Math.round(v)}` },
  { k: "hrv", label: "HRV", fmt: (v) => `${Math.round(v)} ms` },
  { k: "rr", label: "Breathing", fmt: (v) => v.toFixed(1) },
];

function ReadinessTab({ wearers, today, onOpen }: { wearers: Wearer[] | null; today: Today | null; onOpen: (w: Wearer) => void }) {
  const [ref, size] = useSize<HTMLDivElement>();
  const [tip, setTip] = useState<{ x: number; y: number; w: Wearer; n: Night | null; d: string } | null>(null);
  const last = (wearers ?? []).map((w) => w.date).filter(Boolean).sort().pop() as string | undefined;
  const dates = last ? last14(last) : [];
  const rows = [...(wearers ?? [])].sort((a, b) => (a.score ?? 999) - (b.score ?? 999));
  return (
    <main className="ready">
      <section className="ready-heat" ref={ref}>
        <h2 className="d-h">Today's heat <span className="lbl">by readiness</span></h2>
        {today && size.w > 0 ? (
          <HeatShift hours={today.hours} width={size.w} height={240}
            shifted={[{ label: "Fair night", add: 10 * 0.3, color: readinessColor(65) }, { label: "Low night", add: 30 * 0.3, color: readinessColor(45) }]} />
        ) : <div className="sk sk-chart" style={{ height: 240 }} />}
      </section>
      <section className="heatgrid" onMouseLeave={() => setTip(null)}>
        <div className="hg-row hg-head">
          <span className="hg-who" />
          {dates.map((d, i) => <span key={d} className="hg-date">{i === 13 ? "Last night" : i % 2 === 1 ? shortDate(d) : ""}</span>)}
          <span className="hg-today">Today</span>
        </div>
        {wearers == null && Array.from({ length: 10 }, (_, i) => <div key={i} className="hg-row"><span className="sk sk-foot" /></div>)}
        {rows.map((w) => {
          const by = new Map(w.history.map((n) => [n.date, n]));
          return (
            <div key={w.w} className="hg-row" onClick={() => onOpen(w)} tabIndex={0} onKeyDown={(e) => e.key === "Enter" && onOpen(w)}>
              <span className="hg-who">{w.label}</span>
              {dates.map((d) => {
                const n = by.get(d) ?? null;
                return (
                  <span key={d} className={`hg-cell ${n?.sick ? "sick" : ""}`}
                    style={{ background: n?.score != null ? readinessColor(n.score) : undefined }}
                    onMouseEnter={(e) => {
                      const r = (e.target as HTMLElement).getBoundingClientRect();
                      setTip({ x: r.left + r.width / 2, y: r.top, w, n, d });
                    }}>{n?.score ?? ""}</span>
                );
              })}
              <span className="hg-today" style={{ color: w.score != null ? readinessText(w.score) : w.sick ? C.ember : C.muted }}>
                {w.score ?? (w.sick ? "Low" : "–")}
              </span>
            </div>
          );
        })}
      </section>
      {tip && (
        <div className="tip" style={{ left: tip.x, top: tip.y }}>
          <div className="tip-h"><b>{tip.w.label}</b><span>{shortDate(tip.d)}</span>
            {tip.n?.score != null && <b style={{ color: readinessText(tip.n.score) }}>{tip.n.score}</b>}</div>
          {tip.n?.signals ? (
            <div className="tip-sig">
              {SIGS.map((s) => {
                const v = tip.n!.signals![s.k], nm = tip.w.normal?.[s.k];
                return (
                  <span key={s.k}><span className="lbl">{s.label}</span><b>{v != null ? s.fmt(v) : "–"}</b>
                    <span className="lbl">{nm != null ? s.fmt(nm) : ""}</span></span>
                );
              })}
            </div>
          ) : <div className="lbl">No night</div>}
          {tip.n?.reason && <div className="tip-why">{tip.n.reason}</div>}
        </div>
      )}
    </main>
  );
}

function Seg<T extends string>({ label, value, opts, on }: { label: string; value: T; opts: [T, string][]; on: (v: T) => void }) {
  return (
    <div className="seg-row">
      <div className="lbl">{label}</div>
      <div className="seg">
        {opts.map(([k, t]) => <button key={k} className={value === k ? "on" : ""} onClick={() => on(k)}>{t}</button>)}
      </div>
    </div>
  );
}

/** Settings: heat source (live forecast or the hot-day profile), place, theme. */
function SettingsPanel({ st, heat, onClose }: { st: Settings; heat: Heat | null; onClose: () => void }) {
  useEffect(() => {
    const on = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", on);
    return () => window.removeEventListener("keydown", on);
  }, [onClose]);
  return (
    <>
      <div className="pop-scrim" onClick={onClose} />
      <div className="settings" role="dialog" aria-label="Settings">
        <h2>Settings</h2>
        <Seg label="Heat" value={st.heat} opts={[["live", "Live weather"], ["hot", "Hot day 104°"]]} on={(v) => setSettings({ heat: v })} />
        <div className="seg-note lbl">{st.heat === "hot" ? "Typical summer afternoon, not a forecast" : heat?.source === "nws" ? "National Weather Service, hourly" : ""}</div>
        <Seg label="Place" value={st.place} opts={Object.entries(PLACES).map(([k, p]) => [k, p.label] as [string, string])} on={(v) => setSettings({ place: v })} />
        <Seg label="Theme" value={st.theme} opts={[["dark", "Dark"], ["light", "Light"]]} on={(v) => setSettings({ theme: v })} />
      </div>
    </>
  );
}

function Toasts({ toasts }: { toasts: Toast[] }) {
  return (
    <div className="toasts" aria-live="polite">
      {toasts.slice(-1).map((t) => <div key={t.id} className={`toast ${t.tone}`}>{t.text}</div>)}
    </div>
  );
}
