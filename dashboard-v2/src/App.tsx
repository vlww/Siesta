import { useEffect, useMemo, useState } from "react";
import { useCrew, useHeat, useShift, useTick, useNextBreak, staleSeconds } from "./live";
import type { LogItem, Toast } from "./live";
import type { Shift, Wearer, Heat } from "./types";
import { C, readinessColor, readinessWord, zoneName } from "./theme";
import { PulseRibbon } from "./ui/PulseRibbon";
import { StrainMap } from "./ui/StrainMap";
import { Thermometer } from "./ui/Thermometer";
import { Stripes } from "./ui/Stripes";
import { Ring } from "./ui/Ring";
import { Sparkline } from "./ui/Sparkline";
import { ReadinessGrid } from "./ui/ReadinessGrid";
import { useSize } from "./ui/useSize";

type Tab = "now" | "readiness";
type Status = "Alert" | "Break" | "Working" | "Off";

const clock = (d: Date) => d.toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
const STALE_S = 120;

function statusOf(s: Shift | null): Status {
  if (!s) return "Off";
  return s.shift_state === "alert" ? "Alert" : s.shift_state === "break" ? "Break"
    : s.shift_state === "off" ? "Off" : "Working";
}
const statusColor: Record<Status, string> = { Alert: C.ember, Break: C.shade, Working: C.bone, Off: C.muted };

/** Presenter keys: no on-screen hint. */
function usePresenterKeys(send: (m: object) => void) {
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      if (e.metaKey || e.ctrlKey || e.altKey || (e.target as HTMLElement)?.tagName === "INPUT") return;
      const k = e.key.toLowerCase();
      if (k === "r") send({ cmd: "feed" });
      else if (["1", "2", "3", "4"].includes(k)) send({ cmd: "speed", key: +k });
      else if (k === "b") send({ cmd: "break" });
      else if (k === "c") send({ cmd: "resume" });
      else if (k === "e") send({ cmd: "checkin" });
      else if (k === "0") send({ cmd: "reset" });
    };
    window.addEventListener("keydown", on);
    return () => window.removeEventListener("keydown", on);
  }, [send]);
}

export function App() {
  const live = useShift();
  const crew = useCrew();
  const heat = useHeat();
  const [tab, setTab] = useState<Tab>("now");
  const [drawer, setDrawer] = useState(false);
  const [sheet, setSheet] = useState<null | "heat" | "core">(null);
  useTick(250);
  usePresenterKeys(live.send);

  const s = live.shift;
  const nb = useNextBreak(s, live.recvAt);
  const stale = staleSeconds(s, live.recvAt);
  const isStale = !!s && s.shift_state !== "alert" && s.shift_state !== "off" && stale != null && stale > STALE_S;

  return (
    <div className={`app ${s?.shift_state === "alert" ? "is-alert" : ""}`}>
      <TopBar heat={heat} online={live.online} tab={tab} setTab={setTab} log={live.log}
        onLog={() => setDrawer((d) => !d)} onHeatInfo={() => setSheet("heat")} />
      {tab === "now" ? (
        <div className="now">
          <CrewRail crew={crew?.wearers ?? null} shift={s} nb={nb} />
          <Selected shift={s} nb={nb} stale={isStale ? stale : null} live={live} onCoreInfo={() => setSheet("core")} />
        </div>
      ) : (
        <Readiness wearers={crew?.wearers ?? null} />
      )}
      <Toasts toasts={live.toasts} />
      {drawer && <Drawer log={live.log} onClose={() => setDrawer(false)} />}
      {sheet && <Sheet kind={sheet} heat={heat} onClose={() => setSheet(null)} />}
    </div>
  );
}

function TopBar({ heat, online, tab, setTab, log, onLog, onHeatInfo }: {
  heat: Heat | null; online: boolean; tab: Tab; setTab: (t: Tab) => void; log: LogItem[]; onLog: () => void; onHeatInfo: () => void;
}) {
  const alerts = log.filter((l) => l.tone === "alert").length;
  return (
    <header className="top">
      <img src="/brand/siesta_wordmark_white.svg" alt="Siesta" className="wordmark" />
      <div className="site">{heat?.place ?? "Austin, TX"}</div>
      <nav className="tabs">
        <button className={tab === "now" ? "on" : ""} onClick={() => setTab("now")}>Crew now</button>
        <button className={tab === "readiness" ? "on" : ""} onClick={() => setTab("readiness")}>Readiness</button>
      </nav>
      <div className="spacer" />
      <button className="heat" onClick={onHeatInfo} aria-label="Heat index">
        <span className="label">Heat index</span>
        <span className="heat-now">{heat ? `${Math.round(heat.heat_index_f)}°` : "–"}</span>
        {heat?.hourly && <Sparkline values={heat.hourly.map((h) => h.heat_index_f)} width={150} height={40} />}
        {heat?.peak_f != null && <span className="heat-peak"><span className="label">Peak</span> {Math.round(heat.peak_f)}°</span>}
      </button>
      <button className="logbtn" onClick={onLog}>Alerts{alerts ? ` ${alerts}` : ""}</button>
      {!online && <div className="offline"><span className="dot" />Reconnecting</div>}
      <div className="clock">{clock(new Date())}</div>
    </header>
  );
}

function CrewRail({ crew, shift, nb }: { crew: Wearer[] | null; shift: Shift | null; nb: number | null }) {
  const [ref, size] = useSize<HTMLDivElement>();
  const liveLabel = shift?.worker ?? "Wearer 5";
  const st = statusOf(shift);
  const onShift = st !== "Off";
  const rows = useMemo(() => {
    const list = (crew ?? []).map((w) => ({ w, status: (w.label === liveLabel ? st : "Off") as Status }));
    const rank: Record<Status, number> = { Alert: 0, Break: 1, Working: 2, Off: 3 };
    return list.sort((a, b) => rank[a.status] - rank[b.status] || (a.w.score ?? 999) - (b.w.score ?? 999));
  }, [crew, st, liveLabel]);
  const working = rows.filter((r) => r.status !== "Off");
  const off = rows.filter((r) => r.status === "Off");
  return (
    <aside className="rail" ref={ref}>
      <h2 className="rail-h">On shift <span className="count">{working.length}</span></h2>
      {working.length === 0 && <div className="rail-empty">No one on shift</div>}
      {working.map(({ w, status }) => (
        <div key={w.w} className={`row live ${status === "Alert" ? "row-alert" : ""} selected`}>
          <div className="row-top">
            <span className="row-name">{w.label}</span>
            <span className="row-status" style={{ color: statusColor[status] }}>{status}</span>
          </div>
          <div className="row-mid">
            <span className="row-next">
              {status === "Alert" ? "Break now" : status === "Break" ? (shift?.cleared_in_min ? `Cleared in ~${Math.ceil(shift.cleared_in_min)} min` : "Resting")
                : nb != null ? `Next break ${Math.ceil(nb)} min` : ""}
            </span>
            <BandIcons shift={shift} />
          </div>
          {onShift && <Stripes stripes={shift?.stripes ?? []} width={Math.max(100, size.w - 48)} height={14} minCols={40} />}
        </div>
      ))}
      <h2 className="rail-h off">Off shift <span className="count">{off.length}</span></h2>
      {crew == null && <div className="rail-empty">Loading</div>}
      {off.map(({ w }) => (
        <div key={w.w} className="row off">
          <span className="row-name">{w.label}</span>
          <span className="row-ready">
            {w.score != null ? <><span className="rnum" style={{ color: readinessColor(w.score) }}>{w.score}</span> <span className="muted">{readinessWord(w.score)}</span></>
              : <span className="muted">No nights yet</span>}
          </span>
        </div>
      ))}
    </aside>
  );
}

function BandIcons({ shift }: { shift: Shift | null }) {
  const b = shift?.band;
  if (!b) return null;
  return (
    <span className="band-icons">
      {b.connected === false && <span className="warn">No band</span>}
      {b.worn === false && <span className="warn">Off wrist</span>}
      {b.battery != null && b.battery < 20 && <span className="warn">Battery {b.battery}%</span>}
    </span>
  );
}

function Selected({ shift, nb, stale, live, onCoreInfo }: {
  shift: Shift | null; nb: number | null; stale: number | null; live: ReturnType<typeof useShift>; onCoreInfo: () => void;
}) {
  const [ref, size] = useSize<HTMLDivElement>();
  const st = statusOf(shift);
  if (!shift || st === "Off") {
    return (
      <main className="main" ref={ref}>
        <div className="sel-head"><h1>Wearer 5</h1><span className="sel-status" style={{ color: C.muted }}>Off shift</span></div>
        <div className="empty-main">
          <div className="hero-num muted-num">–</div>
          <div className="label big">Waiting for the shift to start</div>
        </div>
      </main>
    );
  }
  const dim = stale != null;
  const lastStripeRest = shift.stripes.length > 0 && shift.stripes[shift.stripes.length - 1].rest;
  const cleared = shift.shift_state === "cleared" && lastStripeRest;
  const w = size.w;
  const mapH = Math.max(220, Math.min(360, size.h - 600));
  const thermoW = 190;
  const shiftMin = shift.minute ?? 0;
  const startClock = clock(new Date(Date.now() - shiftMin * 60_000));
  return (
    <main className={`main ${dim ? "is-stale" : ""}`} ref={ref}>
      <div className="sel-head">
        <h1>{shift.worker}</h1>
        <span className="sel-status" style={{ color: statusColor[st] }}>{cleared ? "Cleared" : st}</span>
        <span className="spacer" />
        {stale != null && <span className="warn">Last reading {Math.round(stale / 60)} min ago</span>}
        {shift.band.worn === false && <span className="warn">Band off wrist</span>}
        {shift.checkin && <span className="warn ember">Checking in</span>}
      </div>
      <div className="hero-row">
        <Hero shift={shift} nb={nb} cleared={cleared} />
        <Stat label="Heat strain" value={shift.strain != null ? shift.strain.toFixed(1) : "–"} unit={zoneName(shift.strain_zone)} />
        <Stat label="Heart rate" value={shift.heart_rate != null ? String(Math.round(shift.heart_rate)) : "–"} unit="bpm" />
        <Stat label="Core temp (est.)" value={shift.core_temp != null ? shift.core_temp.toFixed(1) + "°" : "–"} unit="C" onInfo={onCoreInfo} />
      </div>
      <PulseRibbon beats={live.beats} lastIbi={live.lastIbi} hr={shift.heart_rate} live={!dim && shift.band.worn !== false} height={130} />
      <div className="maps">
        <div className="map-cell">
          <div className="label">Heat strain</div>
          {w > 0 && <StrainMap path={shift.path} width={w - thermoW - 32} height={mapH} />}
        </div>
        <div className="map-cell">
          <div className="label">Core temp (est.)</div>
          <Thermometer core={shift.core_temp} height={mapH} width={thermoW} dim={dim} />
        </div>
      </div>
      <div className="stripes-full">
        <div className="label">This shift</div>
        {w > 0 && <Stripes stripes={shift.stripes} width={w} height={64} minCols={Math.max(60, shift.stripes.length)}
          labels={{ start: startClock, now: "Now" }} />}
      </div>
    </main>
  );
}

function Hero({ shift, nb, cleared }: { shift: Shift; nb: number | null; cleared: boolean }) {
  const size = window.innerWidth <= 1600 || window.innerHeight <= 960 ? 170 : 200;
  if (shift.shift_state === "alert") {
    return (
      <div className="hero hero-alert">
        <div className="label">Next break</div>
        <div className="hero-word ember">Break now</div>
      </div>
    );
  }
  if (shift.shift_state === "break" || cleared) {
    const ci = shift.cleared_in_min;
    const done = cleared || ci === 0;
    return (
      <div className="hero">
        <div className="label">{done ? "Break" : "Cleared in"}</div>
        <div className="hero-line">
          {done ? <div className="hero-word shade">Cleared</div>
            : <><div className="hero-num shade">~{ci != null ? Math.ceil(ci) : "–"}</div><div className="hero-unit">min</div></>}
        </div>
      </div>
    );
  }
  const total = shift.work_min ?? 25;
  const v = nb == null ? null : Math.ceil(nb);
  const last5 = nb != null && nb <= 5;
  return (
    <div className="hero">
      <div className="label">Next break</div>
      <div className="hero-line">
        <div className="hero-ring">
          <Ring frac={nb == null ? 0 : nb / total} size={size} color={last5 ? C.ember : C.bone} stroke={7} />
          <div className={`hero-num in-ring ${last5 ? "ember" : ""}`}>{v ?? "–"}</div>
        </div>
        <div className="hero-unit">min</div>
      </div>
    </div>
  );
}

function Stat({ label, value, unit, onInfo }: { label: string; value: string; unit: string; onInfo?: () => void }) {
  return (
    <div className="stat">
      <div className="label">{label}{onInfo && <button className="info" onClick={onInfo} aria-label="More">i</button>}</div>
      <div className="stat-num">{value}</div>
      <div className="stat-unit">{unit}</div>
    </div>
  );
}

function Readiness({ wearers }: { wearers: Wearer[] | null }) {
  const [ref, size] = useSize<HTMLDivElement>();
  const atRisk = (wearers ?? []).filter((w) => w.sick || (w.score != null && w.score < 60))
    .sort((a, b) => (a.score ?? 0) - (b.score ?? 0));
  return (
    <div className="readiness">
      <section className="grid-sec" ref={ref}>
        <h2 className="sec-h">Heat readiness, last 14 nights</h2>
        {wearers == null ? <div className="empty">Loading</div> : <ReadinessGrid wearers={wearers} width={size.w} height={size.h - 150} />}
        <div className="legend">
          <span><i style={{ background: readinessColor(45) }} />Low</span>
          <span><i style={{ background: readinessColor(65) }} />Fair</span>
          <span><i style={{ background: readinessColor(88) }} />Good</span>
          <span><i className="sick" />Sick day</span>
        </div>
      </section>
      <aside className="risk">
        <h2 className="sec-h">At risk today</h2>
        {wearers != null && atRisk.length === 0 && <div className="empty">Everyone is ready</div>}
        {atRisk.map((w) => {
          const main = w.history[w.history.length - 1]?.reason;
          return (
            <div key={w.w} className="risk-row">
              <div className="risk-num" style={{ color: readinessColor(w.score ?? 40) }}>{w.score ?? "–"}</div>
              <div>
                <div className="risk-name">{w.label}</div>
                <div className="risk-why">{w.sick ? "Possible illness" : main ?? readinessWord(w.score)}</div>
              </div>
            </div>
          );
        })}
      </aside>
    </div>
  );
}

function Toasts({ toasts }: { toasts: Toast[] }) {
  return (
    <div className="toasts" aria-live="polite">
      {toasts.map((t) => <div key={t.id} className={`toast ${t.tone}`}>{t.text}</div>)}
    </div>
  );
}

function Drawer({ log, onClose }: { log: LogItem[]; onClose: () => void }) {
  return (
    <div className="drawer">
      <div className="drawer-head"><h2 className="sec-h">Alerts</h2><button className="close" onClick={onClose}>Close</button></div>
      {log.length === 0 && <div className="empty">No alerts this shift</div>}
      {log.map((l, i) => (
        <div key={i} className={`log-row ${l.tone}`}><span className="log-t">{clock(new Date(l.at))}</span>{l.text}</div>
      ))}
    </div>
  );
}

function Sheet({ kind, heat, onClose }: { kind: "heat" | "core"; heat: Heat | null; onClose: () => void }) {
  return (
    <div className="sheet-back" onClick={onClose}>
      <div className="sheet" onClick={(e) => e.stopPropagation()}>
        {kind === "heat" ? (
          <>
            <h2 className="sec-h">Heat index</h2>
            <p>{heat?.label ?? "Unavailable"}</p>
            <p className="muted">{heat?.band}</p>
          </>
        ) : (
          <>
            <h2 className="sec-h">Core temp (est.)</h2>
            <p>Estimated from heart rate. Not a medical reading.</p>
            <p className="muted">38.0 °C is the limit for workers not used to heat.</p>
          </>
        )}
        <button className="close" onClick={onClose}>Close</button>
      </div>
    </div>
  );
}
