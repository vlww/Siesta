/* Siesta laptop dashboard: Live (strain map), Crew (readiness of every wearer), Today (risk map + work plan).
   Plain JS. Plots ported from reference/siesta_prototype.html. */
"use strict";
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const C = { brand: "#6d1530", abg: "#110807", surf: "#1b0e0b", rule: "#33201b", bone: "#f3e9df", ash: "#a8968c", c0: "#f2b45a", c1: "#ef7a2a", c2: "#e0401c", c3: "#b0120c", shade: "#8db7b9" };
const RIDES = { S2: { name: "Two hoodies", when: "Dec 1, 10:29 pm" }, S3: { name: "Hoodies + 2 breaks", when: "Dec 2, 9:56 am" }, S1b: { name: "T-shirt", when: "Dec 2, 2:47 pm" } };
const ZONES = [[0, 90, "Caution", C.c0, [50, 10]], [90, 103, "Extreme caution", C.c1, [40, 15]], [103, 125, "Danger", C.c2, [25, 15]], [125, 999, "Extreme danger", C.c3, null]];
const RECOVERY_LIMIT = 110;

const st = {
  screen: (location.hash || "#live").slice(1), live: null, crew: null, me: null, heat: null, heatMode: "july", hi: 104,
  ride: "S2", speed: 2, ws: null, connected: false, events: [], emergency: null, open: null, banner: null,
};
if (!["live", "crew", "today"].includes(st.screen)) st.screen = "live";

const rcol = (s) => (s == null ? C.ash : s >= 75 ? C.shade : s >= 55 ? C.c0 : C.c2);
const rlab = (s) => (s >= 75 ? "Good" : s >= 55 ? "Fair" : "Low");
const fmtDate = (d) => (d ? new Date(+d.slice(0, 4), +d.slice(4, 6) - 1, +d.slice(6, 8)).toLocaleDateString("en-US", { weekday: "short", month: "short", day: "numeric" }) : "–");
const hm = (m) => (m == null ? "–" : `${Math.floor(m / 60)}h ${String(Math.round(m % 60)).padStart(2, "0")}m`);
const zoneOf = (e) => ZONES.find((z) => e >= z[0] && e < z[1]);
const effHI = (hi, s) => hi + Math.max(0, 75 - s) * 0.3;
const psiBandColor = (v) => (v >= 9 ? C.c3 : v >= 7 ? C.c2 : v >= 5 ? C.c1 : C.bone);

/* ------------------------------------------------------------------ plots */
function strainMap(path, hrLimit) {
  const W = 560, H = 380, m = { l: 44, r: 14, t: 14, b: 36 }, c0 = 36.9, c1 = 39.3, h0 = 70, h1 = 190;
  const x = (c) => m.l + ((c - c0) / (c1 - c0)) * (W - m.l - m.r), y = (h) => m.t + ((h1 - h) / (h1 - h0)) * (H - m.t - m.b);
  const hAt = (k, c) => 68 + (180 - 68) * (k / 5 - (c - 37.1) / (39.5 - 37.1));
  let g = `<defs><clipPath id="smc"><rect x="${m.l}" y="${m.t}" width="${W - m.l - m.r}" height="${H - m.t - m.b}"/></clipPath></defs><g clip-path="url(#smc)">`;
  [[5, 7, C.c1, 0.22], [7, 9, C.c2, 0.32], [9, 14, C.c3, 0.55]].forEach((b) => {
    g += `<polygon points="${x(c0)},${y(hAt(b[0], c0))} ${x(c1)},${y(hAt(b[0], c1))} ${x(c1)},${y(hAt(b[1], c1))} ${x(c0)},${y(hAt(b[1], c0))}" fill="${b[2]}" opacity="${b[3]}"/>`;
  });
  g += `</g><rect x="${m.l}" y="${m.t}" width="${W - m.l - m.r}" height="${H - m.t - m.b}" fill="none" stroke="${C.rule}"/>`;
  g += `<line x1="${x(38)}" x2="${x(38)}" y1="${m.t}" y2="${H - m.b}" stroke="${C.c2}" stroke-dasharray="4 3"/><line x1="${m.l}" x2="${W - m.r}" y1="${y(hrLimit)}" y2="${y(hrLimit)}" stroke="${C.c0}" stroke-dasharray="4 3"/>`;
  g += `<text x="${x(38) + 5}" y="${H - m.b - 8}" style="fill:${C.c2}">38.0 °C limit</text><text x="${m.l + 6}" y="${y(hrLimit) - 6}" style="fill:${C.c0}">HR limit ${hrLimit} (180 − age)</text>`;
  [80, 100, 120, 140, 160, 180].forEach((h) => (g += `<text x="${m.l - 6}" y="${y(h) + 4}" text-anchor="end">${h}</text>`));
  [37, 37.5, 38, 38.5, 39].forEach((c) => (g += `<text x="${x(c)}" y="${H - m.b + 18}" text-anchor="middle">${c.toFixed(1)}</text>`));
  g += `<text x="${W - m.r}" y="${H - 3}" text-anchor="end">core temp, est. °C →</text><text x="${m.l + 6}" y="${m.t + 15}">heart rate, bpm</text>`;
  g += `<text x="${W - m.r - 8}" y="${m.t + 18}" text-anchor="end" style="fill:${C.bone};font-weight:600">very high strain</text><text x="${x(38.55)}" y="${y(104)}" style="fill:${C.c1};font-weight:600">moderate</text><text x="${x(38.75)}" y="${y(142)}" style="fill:${C.c2};font-weight:600">high</text>`;
  if (path && path.length) {
    const pts = path.map((p) => `${x(p[1]).toFixed(1)},${y(Math.max(h0, p[2])).toFixed(1)}`).join(" ");
    g += `<polyline points="${pts}" fill="none" stroke="${C.bone}" stroke-width="2" stroke-linejoin="round" opacity=".85"/>`;
    const p = path[path.length - 1];
    g += `<circle cx="${x(p[1])}" cy="${y(Math.max(h0, p[2]))}" r="9" fill="${C.c2}" stroke="${C.bone}" stroke-width="2.5"/>`;
  } else {
    g += `<text x="${(m.l + W - m.r) / 2}" y="${H / 2}" text-anchor="middle">No readings yet. Start a shift on the phone, or replay a ride.</text>`;
  }
  return `<svg id="strain-map" viewBox="0 0 ${W} ${H}" role="img" aria-label="Strain map: core temperature (estimated) against heart rate, PSI bands">${g}</svg>`;
}

function riskMap(score, hi) {
  const W = 560, H = 360, m = { l: 44, r: 14, t: 14, b: 36 };
  const x = (s) => m.l + ((s - 20) / 80) * (W - m.l - m.r), y = (h) => m.t + ((120 - h) / 40) * (H - m.t - m.b);
  const xs = []; for (let s = 20; s <= 100; s += 5) xs.push(s);
  const edge = (e, s) => e - Math.max(0, 75 - s) * 0.3;
  let g = `<defs><clipPath id="rmc"><rect x="${m.l}" y="${m.t}" width="${W - m.l - m.r}" height="${H - m.t - m.b}"/></clipPath></defs><g clip-path="url(#rmc)">`;
  ZONES.forEach((z, k) => {
    const lo = Math.max(z[0], 60), hi2 = Math.min(z[1], 160);
    const pts = xs.map((s) => `${x(s)},${y(edge(lo, s))}`).concat(xs.slice().reverse().map((s) => `${x(s)},${y(edge(hi2, s))}`));
    g += `<polygon points="${pts.join(" ")}" fill="${z[3]}" opacity="${[0.16, 0.24, 0.32, 0.5][k]}"/>`;
  });
  g += `</g><rect x="${m.l}" y="${m.t}" width="${W - m.l - m.r}" height="${H - m.t - m.b}" fill="none" stroke="${C.rule}"/>`;
  [80, 90, 100, 110, 120].forEach((h) => (g += `<text x="${m.l - 6}" y="${y(h) + 4}" text-anchor="end">${h}°</text>`));
  [20, 40, 60, 80, 100].forEach((s) => (g += `<text x="${x(s)}" y="${H - m.b + 18}" text-anchor="middle">${s}</text>`));
  g += `<text x="${W - m.r}" y="${H - 3}" text-anchor="end">heat readiness →</text><text x="${m.l + 6}" y="${m.t + 15}">heat index °F</text>`;
  g += `<text x="${W - m.r - 8}" y="${y(84)}" text-anchor="end" style="fill:${C.c0}">Caution</text><text x="${W - m.r - 8}" y="${y(96)}" text-anchor="end" style="fill:${C.c1}">Extreme caution</text><text x="${W - m.r - 8}" y="${y(112)}" text-anchor="end" style="fill:${C.c2}">Danger</text>`;
  if (score != null) {
    const X = x(score), Y = y(Math.min(119, Math.max(81, hi)));
    g += `<line x1="${X}" x2="${X}" y1="${Y}" y2="${H - m.b}" stroke="${C.bone}" stroke-dasharray="2 3" opacity=".6"/><line x1="${m.l}" x2="${X}" y1="${Y}" y2="${Y}" stroke="${C.bone}" stroke-dasharray="2 3" opacity=".6"/>`;
    g += `<circle cx="${X}" cy="${Y}" r="10" fill="${C.abg}" stroke="${C.bone}" stroke-width="2.5"/><circle cx="${X}" cy="${Y}" r="4" fill="${C.bone}"/>`;
  }
  return `<svg id="risk-map" viewBox="0 0 ${W} ${H}" role="img" aria-label="Risk map: readiness ${score}, heat index ${hi} °F">${g}</svg>`;
}

function timeline(path, breaks) {
  const W = 560, H = 220, m = { l: 46, r: 44, t: 12, b: 28 };
  if (!path || path.length < 2) return `<svg viewBox="0 0 ${W} ${H}"><text x="${W / 2}" y="${H / 2}" text-anchor="middle">The ride's core temp and heart rate will draw here.</text></svg>`;
  const T = Math.max(30, path[path.length - 1][0]);
  const x = (t) => m.l + (t / T) * (W - m.l - m.r), yc = (c) => m.t + ((38.7 - c) / (38.7 - 36.9)) * (H - m.t - m.b), yh = (h) => m.t + ((185 - h) / (185 - 70)) * (H - m.t - m.b);
  let g = `<rect x="${m.l}" y="${m.t}" width="${W - m.l - m.r}" height="${H - m.t - m.b}" fill="none" stroke="${C.rule}"/>`;
  (breaks || []).forEach(([a, b]) => (g += `<rect x="${x(a)}" y="${m.t}" width="${Math.max(2, x(b) - x(a))}" height="${H - m.t - m.b}" fill="${C.shade}" opacity=".22"/>`));
  [37, 37.5, 38, 38.5].forEach((v) => (g += `<text x="${m.l - 6}" y="${yc(v) + 4}" text-anchor="end">${v.toFixed(1)}°</text>`));
  [100, 140, 180].forEach((v) => (g += `<text x="${W - m.r + 6}" y="${yh(v) + 4}">${v}</text>`));
  g += `<line x1="${m.l}" x2="${W - m.r}" y1="${yc(38)}" y2="${yc(38)}" stroke="${C.c2}" stroke-dasharray="5 4"/>`;
  const P = (k, y) => path.map((p, i) => (i ? "L" : "M") + x(p[0]).toFixed(1) + "," + y(p[k]).toFixed(1)).join("");
  g += `<path d="${P(2, yh)}" fill="none" stroke="${C.c0}" stroke-width="2"/><path d="${P(1, yc)}" fill="none" stroke="${C.c2}" stroke-width="3.5"/>`;
  g += `<text x="${m.l}" y="${H - 8}">0 min</text><text x="${W - m.r}" y="${H - 8}" text-anchor="end">${Math.round(T)} min</text><text x="${(m.l + W - m.r) / 2}" y="${H - 8}" text-anchor="middle">red: core temp, est. (left) · amber: heart rate (right)</text>`;
  return `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="Core temperature (estimated) and heart rate over the shift">${g}</svg>`;
}

function recCurve(hrs) {
  const W = 420, H = 120, n = Math.max(4, hrs.length), x = (i) => 12 + (i * (W - 24)) / (n - 1), y = (h) => 10 + ((170 - h) / 80) * (H - 30);
  let g = `<line x1="0" x2="${W}" y1="${y(RECOVERY_LIMIT)}" y2="${y(RECOVERY_LIMIT)}" stroke="${C.shade}" stroke-dasharray="4 3"/><text x="${W - 4}" y="${y(RECOVERY_LIMIT) - 6}" text-anchor="end" style="fill:${C.shade}">cleared under 110</text>`;
  if (hrs.length) {
    g += `<polyline points="${hrs.map((h, i) => `${x(i)},${y(h)}`).join(" ")}" fill="none" stroke="${C.bone}" stroke-width="2.5"/>`;
    const k = hrs.length - 1; g += `<circle cx="${x(k)}" cy="${y(hrs[k])}" r="6" fill="${hrs[k] < RECOVERY_LIMIT ? C.shade : C.c1}"/>`;
  }
  return `<svg viewBox="0 0 ${W} ${H}" aria-label="Heart rate recovering during the break">${g}</svg>`;
}

function spark(scores) {
  if (!scores.length) return "";
  const x = (i) => 3 + i * (110 / Math.max(1, scores.length - 1)), y = (s) => 26 - ((s - 20) / 80) * 22;
  return `<svg viewBox="0 0 116 30" aria-hidden="true"><polyline points="${scores.map((v, i) => `${x(i)},${y(v)}`).join(" ")}" fill="none" stroke="${C.ash}" stroke-width="1.5"/><circle cx="${x(scores.length - 1)}" cy="${y(scores[scores.length - 1])}" r="3" fill="${rcol(scores[scores.length - 1])}"/></svg>`;
}

function dist(wearers) {
  const W = 560, H = 190, m = { l: 14, r: 14, t: 28, b: 34 }, x = (v) => m.l + ((v - 20) / 80) * (W - m.l - m.r);
  let g = "";
  [[20, 55, C.c2, "Low"], [55, 75, C.c0, "Fair"], [75, 100, C.shade, "Good"]].forEach((b) => {
    g += `<rect x="${x(b[0])}" y="${m.t}" width="${x(b[1]) - x(b[0]) - 2}" height="${H - m.t - m.b}" fill="${b[2]}" opacity=".14"/><text x="${(x(b[0]) + x(b[1])) / 2}" y="${m.t - 10}" text-anchor="middle" style="fill:${C.bone};font-weight:600">${b[3]}</text>`;
  });
  const used = {};
  wearers.filter((w) => w.score != null).sort((a, b) => a.score - b.score).forEach((w) => {
    const k = Math.round(w.score / 4); used[k] = (used[k] || 0) + 1; const cy = H - m.b - 12 - (used[k] - 1) * 20;
    g += `<circle cx="${x(w.score)}" cy="${cy}" r="${w.me ? 9 : 7}" fill="${rcol(w.score)}" stroke="${w.me ? C.bone : "none"}" stroke-width="2.5"/>${w.me ? `<text x="${x(w.score)}" y="${cy - 14}" text-anchor="middle" style="fill:${C.bone};font-weight:600">You</text>` : ""}`;
  });
  [20, 40, 60, 80, 100].forEach((v) => (g += `<text x="${x(v)}" y="${H - m.b + 18}" text-anchor="middle">${v}</text>`));
  return `<svg id="crew-dist" viewBox="0 0 ${W} ${H}" role="img" aria-label="Readiness of every wearer">${g}</svg>`;
}

/* ------------------------------------------------------------------ LIVE */
function breaksFromLog(s) {
  const out = []; let a = null;
  (s.log || []).forEach((e) => { if (e.msg.startsWith("Break started")) a = e.minute; if (e.msg.startsWith("Cleared") && a != null) { out.push([a, e.minute]); a = null; } });
  if (a != null && s.minute != null) out.push([a, s.minute]);
  return out;
}

function liveBanner(s) {
  if (st.emergency) {
    const e = st.emergency;
    return `<div class="banner sos" role="alert"><div><span class="tag">${e.simulated ? "Emergency call · simulated (Twilio not configured)" : "Emergency call · Twilio"}</span><h2>Calling the emergency contact</h2></div><p>“${esc(e.message)}”</p><div class="act"><button class="btn ghost" data-act="dismiss-sos" style="color:var(--abg);border-color:var(--abg)">Dismiss</button></div></div>`;
  }
  if (!s) return "";
  if (s.status === "alert") {
    return `<div class="banner red" role="alert" id="alert-banner"><div><span class="tag" style="color:#ffd9c9">Siesta · minute ${Math.round(s.minute)} · band buzzing red</span><h2>Take a shade break</h2></div><p>${esc(s.reason)}.</p><div class="act"><button class="btn" data-act="break">Start break</button><button class="btn ghost" data-act="ignore">Ignore</button></div></div>`;
  }
  if (s.status === "break") {
    const hrs = s.break_hr || [], last = hrs[hrs.length - 1];
    return `<div class="banner break" id="break-banner"><div><span class="tag hot">On break · ${hrs.length} min</span><h2>Not cleared yet${last ? ` · ${Math.round(last)} bpm` : ""}</h2><p class="muted">Stay in the shade until heart rate drops under 110 (ACGIH recovery check).</p></div><div class="act" style="grid-row:1/3">${recCurve(hrs)}</div></div>`;
  }
  if (s.status === "cleared") {
    return `<div class="banner ok" id="cleared-banner"><div><span class="tag" style="color:#0b1414">Band glowing green</span><h2>Cleared to go back</h2></div><p>Heart rate has recovered under 110.</p></div>`;
  }
  return "";
}

function renderLive() {
  const s = st.live || {}, path = s.path || [], v = s.psi;
  const band = v == null ? "–" : v >= 9 ? "Very high" : v >= 7 ? "High" : v >= 5 ? "Moderate" : "Low";
  const src = s.source === "replay" ? `<span class="tag hot">Replay · ${esc((RIDES[s.ride] || {}).name || "recorded ride")} ride${RIDES[s.ride] ? ", recorded " + RIDES[s.ride].when : ""}</span>`
    : s.source === "band" ? `<span class="tag" style="color:var(--shade)">Live · Sensor Bio band via phone</span>` : `<span class="tag">Waiting for a shift</span>`;
  let pred = `<b>Holding steady</b>Not on track to reach a limit.`;
  if (!path.length) pred = `<b>No shift running</b>Start a shift on the phone, or replay a recorded ride below.`;
  else if (s.status === "break") pred = `<b style="color:${C.shade}">On a break</b>Recovering in the shade.`;
  else if (s.core_est >= 38) pred = `<b style="color:${C.c2}">Over 38.0 °C core (est.)</b>Above the limit for workers not used to heat.`;
  else if (s.eta_38_min != null && s.eta_38_min <= 10) pred = `<b style="color:${s.eta_38_min <= 5 ? C.c2 : C.c1}">38.0 °C in about ${Math.max(1, Math.round(s.eta_38_min))} min (est.)</b>Core temp, est., is rising.`;
  const log = (s.log || []).slice().reverse();
  $("screen-live").innerHTML = `${liveBanner(s)}
  <div class="top"><h2>Live</h2>${src}</div>
  <div class="cols">
    <div>
      <div class="hero"><div class="num" id="psi-num" style="color:${v == null ? C.ash : psiBandColor(v)}">${v == null ? "–" : v.toFixed(1)}</div>
        <div><div class="lbl">Strain index, 0–10 (PSI)</div><div class="z">${band} strain</div><p>${s.minute != null ? `minute ${Math.round(s.minute)}` : "no readings"}</p></div></div>
      <div class="map">${strainMap(path, s.hr_limit || 160)}</div>
      <div class="trio">
        <div><span>Core temp, est.</span><b style="color:${s.core_est >= 38 ? C.c2 : "inherit"}">${s.core_est != null ? s.core_est.toFixed(2) + "°" : "–"}</b></div>
        <div><span>Heart rate</span><b style="color:${s.hr > s.hr_limit ? C.c2 : "inherit"}">${s.hr != null ? Math.round(s.hr) : "–"}</b></div>
        <div><span>HR limit</span><b>${s.hr_limit ?? "–"}</b></div>
        <div><span>HRV</span><b>${s.hrv ? Math.round(s.hrv) : "–"}</b></div>
      </div>
      <p class="pred">${pred}</p>
    </div>
    <div>
      <div class="ctl" id="replay-ctl">
        <select id="ride" aria-label="Recorded ride">${Object.keys(RIDES).map((k) => `<option value="${k}" ${k === st.ride ? "selected" : ""}>${RIDES[k].name}</option>`).join("")}</select>
        <select id="speed" aria-label="Replay speed">${[1, 2, 4, 8].map((n) => `<option value="${n}" ${n === st.speed ? "selected" : ""}>${n} min/s</option>`).join("")}</select>
        <button class="btn" data-act="replay">Replay ride</button>
        <button class="btn ghost" data-act="stop">Stop</button>
        <button class="btn ghost" data-act="sos">Test emergency call</button>
      </div>
      <p class="note">Replay plays a real recorded gym ride (heart rate from the band's raw PPG) through the same server-side alert rule the phone uses.</p>
      <h3>Shift so far</h3>
      <div class="fig">${timeline(path, breaksFromLog(s))}</div>
      <h3>Event log</h3>
      <ul class="log" id="log">${log.length ? log.map((e) => `<li><span>${e.minute != null ? Math.round(e.minute) + " min" : "–"}</span>${esc(e.msg)}</li>`).join("") : `<li><span>–</span>Nothing yet.</li>`}</ul>
      <h3>Alert rule</h3>
      <p class="muted" style="margin:0">Checked every minute: alert when core temp (est., US Army ECTemp model) is on track to reach 38.0 °C within 5 minutes, or heart rate stays above 180 − age for 2 minutes. Cleared when heart rate drops under 110. On the two-hoodie ride it fires at minute 22, five minutes before the limit.</p>
    </div>
  </div>`;
}

/* ------------------------------------------------------------------ CREW */
function renderCrew() {
  const c = st.crew;
  if (!c) { $("screen-crew").innerHTML = `<div class="top"><h2>Crew</h2><small>loading…</small></div>`; return; }
  const list = c.wearers.slice().sort((a, b) => (a.score == null) - (b.score == null) || (b.sick - a.sick) || (a.score - b.score));
  const cnt = { Low: 0, Fair: 0, Good: 0, na: 0 }; list.forEach((w) => (w.score == null ? cnt.na++ : cnt[rlab(w.score)]++));
  const scored = list.filter((w) => w.score != null).length;
  const devTxt = (d) => {
    if (!d || d.battery == null) return "";
    const ago = d.last_sync ? Math.round((Date.now() - d.last_sync) / 3600000) : null;
    return `band ${d.battery}%${d.battery < 20 ? " · low" : ""}${ago != null ? `<br>synced ${ago < 1 ? "<1" : ago} h ago` : ""}`;
  };
  $("screen-crew").innerHTML = `<div class="top"><h2>Crew</h2><small>${scored} of ${c.count} wearers have a baseline · latest night each · ${c.source === "live" ? "live from Sensor Bio" : "from exported data"}</small></div>
  <div class="cols">
    <div>
      <div class="tally"><div><b style="color:${C.c2}">${cnt.Low}</b><span>low</span></div><div><b style="color:${C.c0}">${cnt.Fair}</b><span>fair</span></div><div><b style="color:${C.shade}">${cnt.Good}</b><span>good</span></div><div><b style="color:${C.ash}">${cnt.na}</b><span>no baseline</span></div></div>
      <div class="crew" id="crew-list">${list.map((w) => `<div class="cr" data-w="${w.w}" role="button" tabindex="0" aria-expanded="${st.open === w.w}">
        <span class="s" style="color:${rcol(w.score)}">${w.score ?? "–"}</span>
        <span><span class="w">${w.me ? "You (" + esc(w.label) + ")" : esc(w.label)}</span>${w.sick ? ` <span class="sick">· sick-day flag</span>` : ""}<small>${w.score != null ? fmtDate(w.date) : `${w.nights} night${w.nights === 1 ? "" : "s"} recorded, needs 3`}</small></span>
        ${spark(w.last7)}<span class="dev">${devTxt(w.device)}</span></div>
        ${st.open === w.w && w.drivers.length ? `<div class="dt"><table>${w.drivers.map((d) => `<tr><td>${d.name}</td><td style="color:${d.worse ? C.c1 : C.bone}">${d.name === "Sleep" ? hm(d.value) : (d.value ?? "–") + " " + d.unit}</td><td>normal ${d.name === "Sleep" ? hm(d.normal) : (d.normal ?? "–") + " " + d.unit}</td></tr>`).join("")}</table></div>` : ""}`).join("")}</div>
      <p class="note">Wearers anonymized. Sick-day flags sort first, then lowest readiness. Click a row for what drove the score.</p>
    </div>
    <div>
      <h3 style="margin-top:0">Where the crew lands</h3>
      <div class="fig">${dist(c.wearers)}</div>
      <p class="note">Each dot is one wearer's latest night. Readiness compares last night's resting heart rate, HRV, breathing rate and sleep with that person's own normal.</p>
      ${c.corr ? `<p class="note">Across ${c.n_pairs} nights Siesta's score agrees with Sensor Bio's recovery score at r = ${c.corr}: related, but weighted for heat.</p>` : ""}
    </div>
  </div>`;
}

/* ------------------------------------------------------------------ TODAY */
function renderToday() {
  const me = st.me;
  if (!me) { $("screen-today").innerHTML = `<div class="top"><h2>Today</h2><small>loading…</small></div>`; return; }
  const hi = st.hi, score = me.score, plan = me.plan;
  if (score == null) { $("screen-today").innerHTML = `<div class="top"><h2>Today</h2></div><p>Fewer than 3 nights recorded, so Siesta doesn't know your normal yet.</p>${riskMap(null, hi)}`; return; }
  const e = effHI(hi, score), z = zoneOf(e);
  let blocks = "", t = 0, k = 0;
  if (plan && plan.work_min) { while (t < 240) { const len = Math.min(k % 2 ? plan.rest_min : plan.work_min, 240 - t); blocks += `<i style="flex:${len};background:${k % 2 ? C.shade : z[3]}" title="${k % 2 ? "rest" : "work"} ${len} min"></i>`; t += len; k++; } }
  const heatLbl = st.heat ? esc(st.heat.label) : "";
  $("screen-today").innerHTML = `<div class="top"><h2>Today</h2><small>You (${esc(me.w ? "Wearer " + me.w : "")}) · last night ${fmtDate(me.date)}</small></div>
  ${me.sick ? `<div class="warn"><b>Possible illness</b>Resting heart rate and breathing rate are both well above normal. No heavy heat work today.</div>` : ""}
  <div class="cols">
    <div>
      <div class="hero"><div class="num" id="ready-num" style="color:${rcol(score)}">${score}</div><div><div class="lbl">Heat readiness</div><div class="z">${rlab(score)}, plan for ${Math.round(e)} °F</div><p>${score < 75 ? `Last night pushes today's ${hi} °F up by ${Math.round(e - hi)}°.` : "Rested enough to plan for the forecast as is."}</p></div></div>
      <div class="map">${riskMap(score, hi)}</div>
      <div class="ctl"><span class="seg" role="group" aria-label="Heat index source">
        <button data-heat="nws" aria-pressed="${st.heatMode === "nws"}">Now (NWS)</button><button data-heat="july" aria-pressed="${st.heatMode === "july"}">July preview</button><button data-heat="manual" aria-pressed="${st.heatMode === "manual"}">Manual</button></span>
        <span class="muted">Heat index <b style="color:var(--bone)" id="hi-val">${hi} °F</b></span></div>
      <input id="hi" type="range" min="80" max="120" value="${Math.round(hi)}" aria-label="Heat index">
      <p class="note">${heatLbl}</p>
    </div>
    <div>
      <h3 style="margin-top:0">${me.sick ? "Light duty in the shade only" : plan && plan.work_min ? `${plan.zone}: work ${plan.work_min} min, rest ${plan.rest_min}` : `${plan ? plan.zone : z[2]}: light duty only`}</h3>
      ${plan && plan.work_min ? `<div class="plan" id="work-plan">${blocks}</div><div class="pl"><span>1 pm</span><span>3 pm</span><span>5 pm</span></div>` : `<p class="muted">Siesta won't schedule heavy heat work ${me.sick ? "while you may be sick" : "in this zone"}.</p>`}
      <p class="note">Zones are the National Weather Service heat-index bands. The readiness shift (+0.3 °F per point below 75) and the work/rest splits are prototype rules, not an official standard.</p>
      <h3>Why ${score}</h3>
      <div class="drv">${me.drivers.map((d) => `<div>${d.name}</div><div class="v" style="color:${d.worse ? C.c1 : "inherit"}">${d.name === "Sleep" ? hm(d.value) : (d.value ?? "–") + " " + d.unit}</div><div class="n">${d.name === "Sleep" ? hm(d.normal) : (d.normal ?? "–") + " " + d.unit}</div>`).join("")}</div>
      <p class="note">Right column: your normal, from your other nights.</p>
      <h3>Your week</h3>
      <table class="t"><thead><tr><th>Night</th><th class="r">Siesta readiness</th><th class="r">Sensor Bio recovery</th></tr></thead><tbody>${me.history.map((h) => `<tr><td>${fmtDate(h.date)}${h.sick ? " · sick-day flag" : ""}</td><td class="r" style="color:${rcol(h.score)}">${h.score}</td><td class="r">${h.sensorbio_recovery ?? "–"}</td></tr>`).join("")}</tbody></table>
    </div>
  </div>`;
}

/* ------------------------------------------------------------------ plumbing */
function render() {
  document.querySelectorAll("nav button").forEach((b) => b.setAttribute("aria-selected", b.dataset.screen === st.screen));
  document.querySelectorAll("main section").forEach((s) => (s.hidden = s.dataset.screen !== st.screen));
  ({ live: renderLive, crew: renderCrew, today: renderToday })[st.screen]();
  $("conn").innerHTML = `<span class="dot ${st.connected ? "on" : ""}"></span>${st.connected ? "<b>connected</b> to /ws/live" : "reconnecting…"}`;
}

function send(msg) { if (st.ws && st.ws.readyState === 1) st.ws.send(JSON.stringify(msg)); }

function connect() {
  const ws = new WebSocket(`${location.protocol === "https:" ? "wss" : "ws"}://${location.host}/ws/live?role=dashboard`);
  st.ws = ws;
  ws.onopen = () => { st.connected = true; render(); };
  ws.onclose = () => { st.connected = false; render(); setTimeout(connect, 1500); };
  ws.onmessage = (ev) => {
    const m = JSON.parse(ev.data);
    if (m.type === "state") st.live = m;
    if (m.type === "event" && m.event === "emergency") st.emergency = m;
    if (m.type === "event" && m.event === "alert" && st.screen !== "live") { st.screen = "live"; location.hash = "live"; }
    if (st.screen === "live") renderLive();
  };
}

async function loadCrew() { try { st.crew = await (await fetch("/api/crew")).json(); } catch (e) { console.warn(e); } if (st.screen === "crew") renderCrew(); }
async function loadHeat() {
  try {
    if (st.heatMode !== "manual") { st.heat = await (await fetch(st.heatMode === "july" ? "/api/heat?preview=july" : "/api/heat")).json(); st.hi = Math.round(st.heat.heat_index_f); }
    else st.heat = { label: "Heat index set by hand (sample)" };
  } catch (e) { console.warn(e); }
  await loadMe();
}
let meTimer = null;
async function loadMe() { try { st.me = await (await fetch(`/api/me?hi=${st.hi}`)).json(); } catch (e) { console.warn(e); } if (st.screen === "today") renderToday(); }

document.addEventListener("click", async (ev) => {
  const t = ev.target.closest("[data-screen],[data-act],[data-heat],.cr");
  if (!t) return;
  if (t.matches("nav [data-screen]")) { st.screen = t.dataset.screen; location.hash = st.screen; render(); return; }
  if (t.dataset.heat) { st.heatMode = t.dataset.heat; await loadHeat(); return; }
  if (t.classList.contains("cr")) { const w = +t.dataset.w; st.open = st.open === w ? null : w; renderCrew(); return; }
  const a = t.dataset.act;
  if (a === "replay") { st.emergency = null; send({ cmd: "replay", ride: st.ride, speed: st.speed }); }
  if (a === "stop") send({ cmd: "stop" });
  if (a === "break") send({ cmd: "break" });
  if (a === "ignore") send({ cmd: "ignore" });
  if (a === "dismiss-sos") { st.emergency = null; renderLive(); }
  if (a === "sos") {
    const s = st.live || {};
    await fetch("/api/emergency", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ reason: "Test from dashboard", core_est: s.core_est, hr: s.hr, location: "Hackathon venue, Austin" }) });
  }
});
document.addEventListener("change", (ev) => {
  if (ev.target.id === "ride") st.ride = ev.target.value;
  if (ev.target.id === "speed") st.speed = +ev.target.value;
});
document.addEventListener("input", (ev) => {
  if (ev.target.id !== "hi") return;
  st.hi = +ev.target.value; st.heatMode = "manual"; st.heat = { label: "Heat index set by hand (sample)" };
  $("hi-val").textContent = `${st.hi} °F`;
  clearTimeout(meTimer); meTimer = setTimeout(loadMe, 120);
});
document.addEventListener("keydown", (ev) => { if (ev.key === "Enter" && ev.target.classList.contains("cr")) ev.target.click(); });
window.addEventListener("hashchange", () => { const s = location.hash.slice(1); if (["live", "crew", "today"].includes(s)) { st.screen = s; render(); } });

render(); connect(); loadCrew(); loadHeat();
setInterval(loadCrew, 15 * 60 * 1000);
