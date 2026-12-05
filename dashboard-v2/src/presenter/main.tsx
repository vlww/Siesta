// Presenter-only page (not linked from the product). Excluded from scripts/check_copy.sh.
import { createRoot } from "react-dom/client";
import { useEffect, useState } from "react";
import { useShift, useTick, useNextBreak } from "../live";
import { Stripes } from "../ui/Stripes";
import { useSize } from "../ui/useSize";
import "../styles.css";
import "./presenter.css";

function Controls() {
  const live = useShift();
  useTick(250);
  const s = live.shift;
  const nb = useNextBreak(s, live.recvAt);
  const btn = (label: string, m: object, cls = "") => (
    <button className={`pbtn ${cls}`} onClick={() => live.send(m)}>{label}</button>
  );
  return (
    <div className="pres">
      <div className="pres-read">
        <div><span className="label">State</span><b>{s?.shift_state ?? "–"}</b></div>
        <div><span className="label">Minute</span><b>{s?.minute ?? "–"}</b></div>
        <div><span className="label">Next break</span><b>{nb != null ? nb.toFixed(1) : "–"}</b></div>
        <div><span className="label">Speed</span><b>×{s?.rate ?? 1}</b></div>
        <div><span className="label">Link</span><b>{live.online ? "on" : "off"}</b></div>
      </div>
      {btn("R · start / restart replayed shift", { cmd: "feed" }, "wide")}
      <div className="pres-speeds">
        {[1, 2, 3, 4].map((k) => btn(`${k} · ×${[1, 15, 30, 60][k - 1]}`, { cmd: "speed", key: k }))}
      </div>
      {btn("B · start break", { cmd: "break" }, "wide")}
      {btn("C · end break", { cmd: "resume" }, "wide")}
      {btn("E · skip to call countdown", { cmd: "call" }, "wide")}
      {btn("F · phone drop: are you OK?", { cmd: "checkin" }, "wide")}
      {btn("P · pairing demo on phone", { cmd: "pair" }, "wide")}
      {btn("0 · reset", { cmd: "reset" }, "wide")}
      <a className="pres-link" href="/presenter/compare">Experiment slide →</a>
    </div>
  );
}

type Row = [number, string, number, number, number, number, string];

function Compare() {
  const [rides, setRides] = useState<Record<string, Row[]> | null>(null);
  const [ref, size] = useSize<HTMLDivElement>();
  useEffect(() => { fetch("/api/rides").then((r) => r.json()).then(setRides).catch(() => {}); }, []);
  const bands = [
    { key: "S1b", label: "T-shirt" },
    { key: "S2", label: "Two hoodies" },
    { key: "S3", label: "Two hoodies + breaks" },
  ];
  const cols = rides ? Math.max(...bands.map((b) => rides[b.key]?.length ?? 0)) : 40;
  return (
    <div className="compare" ref={ref}>
      <h1 className="cmp-title">Same rider. Same bike. Three outfits.</h1>
      {bands.map((b) => (
        <div key={b.key} className="cmp-row">
          <div className="cmp-label">{b.label}</div>
          {rides && size.w > 0 && (
            <Stripes width={size.w - 64} height={150} minCols={cols}
              stripes={(rides[b.key] ?? []).map((r) => ({ s: r[5], rest: r[6] === "break" }))} />
          )}
        </div>
      ))}
      <div className="cmp-foot label">One stripe per minute, colored by heat strain. Blue = break.</div>
    </div>
  );
}

const root = createRoot(document.getElementById("root")!);
root.render(location.pathname.startsWith("/presenter/compare") ? <Compare /> : <Controls />);
