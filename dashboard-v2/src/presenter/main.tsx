// Presenter-only page (not linked from the product). Excluded from scripts/check_copy.sh.
import { createRoot } from "react-dom/client";
import { useEffect, useState } from "react";
import { useShift, useTick, useNextBreak, useHealth } from "../live";
import { api } from "../server";
import { Stripes } from "../ui/Stripes";
import { useSize } from "../ui/useSize";
import "../styles.css";
import "./presenter.css";

function Controls() {
  const live = useShift();
  useTick(250);
  const s = live.shift;
  const nb = useNextBreak(s, live.recvAt);
  const h = useHealth();
  const [heatSrc, setHeatSrc] = useState<string>("…");
  useEffect(() => { fetch(api("/api/today")).then((r) => r.json()).then((t) => setHeatSrc(`${t.heat?.source ?? "?"} · ${t.heat?.label ?? ""}`)).catch(() => {}); }, []);
  const led = s?.led ?? { color: "off", blink: false };
  const ledColor: Record<string, string> = { blue: "#6f9fd8", amber: "#f2b45a", yellow: "#f2d45a", red: "#e0401c", green: "#7cc47f", purple: "#b48ad8", off: "#33201b" };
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
        <div><span className="label">Band LED</span><b><i className={`led ${led.blink ? "blink" : ""}`} style={{ background: ledColor[led.color] ?? "#33201b" }} /> {led.color}</b></div>
      </div>
      <div className="pres-read health">
        {([["Backend", h?.backend], ["Phone", h?.phone], ["Band", h?.band], ["API data", h?.api], ["Twilio", h?.twilio]] as [string, boolean | undefined][]).map(([k, ok]) => (
          <div key={k}><span className="label">{k}</span><b style={{ color: ok ? "#8db7b9" : ok === false ? "#e0401c" : "#a8968c" }}>{ok == null ? "…" : ok ? "ready" : "no"}</b></div>
        ))}
        {h && <div><span className="label">Biometrics</span><b>{h.api_detail.wearers_with_hr} wearers · {h.api_detail.biometrics_age_s != null ? `${Math.round(h.api_detail.biometrics_age_s / 60)} min old` : "none"}</b></div>}
      </div>
      <div className="pres-read">
        <div><span className="label">Band source</span><b>{s?.band_source === "band" ? "Sensor Bio band (SDK)" : "backup stream (recorded S2)"}</b></div>
        <div><span className="label">Heat source</span><b>{heatSrc}</b></div>
      </div>
      <div className="pres-speeds">
        {btn("Use band", { cmd: "band_source", use: "band" }, s?.band_source === "band" ? "on" : "")}
        {btn("Use backup", { cmd: "band_source", use: "backup" }, s?.band_source !== "band" ? "on" : "")}
      </div>
      {btn("R · start / restart replayed shift", { cmd: "feed" }, "wide")}
      <div className="pres-speeds">
        {[1, 2, 3, 4].map((k) => btn(`${k} · ×${[1, 15, 30, 60][k - 1]}`, { cmd: "speed", key: k }))}
        {btn("8 · ×8", { cmd: "speed", key: 8 })}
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
  useEffect(() => { fetch(api("/api/rides")).then((r) => r.json()).then(setRides).catch(() => {}); }, []);
  const bands = [
    { key: "S1b", label: "T-shirt" },
    { key: "S2", label: "Two hoodies" },
    { key: "S3", label: "Two hoodies + breaks" },
  ];
  const cols = rides ? Math.max(...bands.map((b) => rides[b.key]?.length ?? 0)) : 40;
  const [cmp, setCmp] = useState<{ fixed_rest_min: number; siesta_rest_min: number } | null>(null);
  useEffect(() => { fetch(api("/api/compare")).then((r) => r.json()).then(setCmp).catch(() => {}); }, []);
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
      {cmp && <div className="cmp-rest">Fixed plan: {cmp.fixed_rest_min} min resting · Siesta: {cmp.siesta_rest_min} min resting</div>}
    </div>
  );
}

const root = createRoot(document.getElementById("root")!);
root.render(location.pathname.startsWith("/presenter/compare") ? <Compare /> : <Controls />);
