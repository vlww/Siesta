// Compose 3:2 (2400x1600) Devpost gallery images from screenshots, demo-video frames and banner stills.
// usage: node devpost/gallery/gallery.mjs [outDir]
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_PATH || "/Users/vl/Graveyard-Shift/node_modules/playwright");
const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "../..");
const out = resolve(process.argv[2] || join(here, "out"));
mkdirSync(out, { recursive: true });

const u = f => pathToFileURL(join(root, f)).href;
const src = f => pathToFileURL(join(here, "src", f)).href;
const flamePath = readFileSync(join(root, "brand/siesta_flame_white.svg"), "utf8").match(/d="([^"]+)"/)[1];
const flame = `<svg viewBox="-10 -10 220 320" class="flame"><path d="${flamePath}" fill="#e0401c"/></svg>`;

const head = (kicker, title, sub) => `
  <header>
    <div class="kicker">${flame}<span>${kicker}</span></div>
    <h1>${title}</h1>${sub ? `<p class="sub">${sub}</p>` : ""}
  </header>`;
const phones = (items, h = 1080) => `<div class="row">${items.map(([f, cap]) =>
  `<figure><img class="phone" style="height:${h}px" src="${u(f)}"><figcaption>${cap}</figcaption></figure>`).join("")}</div>`;
const shot = (f, w = 1920) => `<div class="row"><img class="shot" style="width:${w}px" src="${u(f)}"></div>`;

const SLIDES = {
  "02-band-break-now": `
    <div class="photo" style="background-image:url(${src("band-break-now.jpg")})"></div>
    <div class="strip">
      <div>${head("Live demo", "Break now, on your wrist.")}</div>
      <p class="side">The crew dashboard fires the alert.<br>The Sensor Bio band glows red and buzzes.</p>
    </div>`,
  "03-led-states": `${head("Sensor Bio SDK · userLED + hapticMotor", "A traffic light on the wrist.")}
    <div class="row" style="gap:44px">${[["led-green.jpg", "Working"], ["led-yellow.jpg", "Strain rising"], ["led-red.jpg", "Break now"], ["led-blue.jpg", "On break"]]
      .map(([f, c]) => `<figure><img class="sq" src="${src(f)}"><figcaption>${c}</figcaption></figure>`).join("")}</div>`,
  "04-app-morning": `${head("Every morning", "How much heat can you take today?")}
    ${phones([["screenshots/v3/today.png", "Heat readiness"], ["screenshots/v3/why.png", "Why: vs. your normal"], ["screenshots/v3/today_heat.png", "Today's heat, for you"]])}`,
  "05-app-live": `${head("During work", "The next break, before you need it.")}
    ${phones([["screenshots/v3/shift.png", "Next break"], ["screenshots/v3/live_heat.png", "Running hot"], ["screenshots/v3/shift_strain.png", "Strain map"]])}`,
  "06-app-break": `${head("Two kinds of breaks", "Breaks that end when you recover.")}
    ${phones([["screenshots/v3/break_now.png", "Break now"], ["screenshots/v3/cleared.png", "Cleared under 110 bpm"], ["screenshots/v3/me.png", "Your recovery speed"]])}`,
  "07-app-safety": `${head("If something goes wrong", "No answer? Siesta escalates.")}
    ${phones([["screenshots/v3/break_now_lead.png", "Lead notified"], ["screenshots/v3/calling_countdown.png", "Emergency text"], ["screenshots/v3/lock_activity.png", "Live Activity"], ["screenshots/v3/home_widget.png", "Widget"]], 1000)}`,
  "08-dashboard-crew": `${head("Crew dashboard", "The whole crew at a glance.")}${shot("screenshots/v5/crew_live_weather.png")}`,
  "09-dashboard-alert": `${head("Crew dashboard · live", "A live alert, with the core-temp forecast.")}${shot("screenshots/v4/1920_detail_you_alert.png")}`,
  "10-dashboard-detail": `${head("Crew dashboard · detail", "Why someone is “Not today.”")}${shot("screenshots/v5/detail_other_live_weather.png")}`,
  "11-experiment": `${head("Our gym experiment", "Siesta warned 5 minutes before the limit.")}${shot("screenshots/compare/compare.png")}`,
  "12-gym": `${head("Primary research", "A Texas summer, made in a gym.")}
    <div class="row" style="gap:44px">${[["5_bike.jpg", "Same bike, 30 min", "center"], ["5_tshirt_pic.jpg", "Ride 1: T-shirt", "85% center"], ["5_hoodienobreaks_pic.jpg", "Ride 2: two hoodies", "90% center"]]
      .map(([f, c, pos]) => `<figure><img class="pic" style="object-position:${pos}" src="${src(f)}"><figcaption>${c}</figcaption></figure>`).join("")}
      <figure><img class="pic" src="${u("video/clips/5_hoodienobreaks_graph.jpg")}"><figcaption>Ride 2 in the Sensor Bio app</figcaption></figure></div>`,
  "13-numbers": `${head("Why heat, why Texas", "Heat is the deadliest weather in Texas.")}
    <div class="row"><img class="shot" style="width:2160px" src="${u("dashboard-v2/public/devpost/02b-by-the-numbers.png")}"></div>`,
  "14-architecture": `${head("How it works", "Band, phone, server, crew.")}
    <div class="row arch">
      ${[["Sensor Bio band", "Per-second heart rate<br>LED + haptic alerts"], ["iPhone app", "SDK 4.3.1, SwiftUI<br>Runs offline too"], ["Siesta server", "ECTemp · PSI · break rules<br>FastAPI"], ["Crew dashboard", "React · live strain<br>Send break"]]
        .map(([a, b], i) => `${i ? '<div class="arrow"><span class="up">heart rate →</span><span class="down">← break now</span></div>' : ""}<div class="node"><b>${a}</b><span>${b}</span></div>`).join("")}
    </div>
    <div class="apis"><span>Sensor Bio REST API · everyone's sleep and heart rate</span><span>National Weather Service · heat index</span><span>Twilio · emergency text</span></div>`,
};

const css = `
  @font-face { font-family: Baloo; src: url(${u("brand/Baloo2-ExtraBold.woff2")}); }
  @font-face { font-family: IS; src: url(${u("dashboard-v2/src/fonts/InstrumentSans-Medium.ttf")}); font-weight: 500; }
  @font-face { font-family: IS; src: url(${u("dashboard-v2/src/fonts/InstrumentSans-SemiBold.ttf")}); font-weight: 600; }
  * { box-sizing: border-box; }
  body { margin: 0; width: 2400px; height: 1600px; background: #110807; color: #f3e9df; font-family: IS; overflow: hidden;
         display: flex; flex-direction: column; padding: 96px 120px 80px; position: relative; }
  header { margin-bottom: 56px; }
  .kicker { display: flex; align-items: center; gap: 16px; color: #e0401c; font: 600 40px IS; }
  .flame { height: 52px; }
  h1 { margin: 18px 0 0; font: 800 104px/1 Baloo; letter-spacing: -1px; }
  .sub { margin: 20px 0 0; font: 500 36px IS; color: #a8968c; }
  .row { flex: 1; display: flex; justify-content: center; align-items: center; gap: 72px; }
  figure { margin: 0; display: flex; flex-direction: column; align-items: center; gap: 28px; }
  figcaption { font: 500 34px IS; color: #a8968c; }
  .phone { border-radius: 64px; border: 4px solid #33201b; }
  .shot { border-radius: 20px; border: 4px solid #33201b; }
  .sq { width: 520px; height: 520px; object-fit: cover; border-radius: 28px; border: 4px solid #33201b; }
  .pic { width: 500px; height: 820px; object-fit: cover; border-radius: 24px; border: 4px solid #33201b; }
  .photo { position: absolute; inset: 0 0 330px 0; background-size: cover; background-position: center 40%; }
  .strip { position: absolute; left: 0; right: 0; bottom: 0; height: 330px; padding: 56px 120px; display: flex; justify-content: space-between; align-items: flex-end; background: #110807; }
  .strip header { margin: 0; }
  .side { font: 500 36px/1.45 IS; color: #a8968c; text-align: right; margin: 0 0 8px; }
  .arch { gap: 0; }
  .node { width: 420px; height: 300px; border: 4px solid #33201b; background: #1b0e0b; border-radius: 28px; display: flex; flex-direction: column; justify-content: center; padding: 0 40px; gap: 22px; }
  .node b { font: 800 52px/1 Baloo; }
  .node span { font: 500 30px/1.4 IS; color: #a8968c; }
  .arrow { width: 200px; white-space: nowrap; height: 300px; display: flex; flex-direction: column; justify-content: center; gap: 22px; align-items: center; font: 600 26px IS; }
  .arrow .up { color: #f2b45a; } .arrow .down { color: #e0401c; }
  .apis { display: flex; justify-content: center; gap: 56px; font: 500 30px IS; color: #a8968c; margin-bottom: 40px; }
  .apis span { border-top: 4px solid #33201b; padding-top: 20px; }
`;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 2400, height: 1600 }, deviceScaleFactor: 1 });
for (const [name, body] of Object.entries(SLIDES)) {
  const f = join(process.env.TMPDIR || tmpdir(), `siesta-gallery-${name}.html`);
  writeFileSync(f, `<!doctype html><html><head><meta charset="utf-8"><style>${css}</style></head><body>${body}</body></html>`);
  await page.goto(pathToFileURL(f).href);
  await page.evaluate(() => Promise.all([...document.images].map(i => i.decode())).then(() => document.fonts.ready));
  await page.screenshot({ path: join(out, `${name}.jpg`), type: "jpeg", quality: 90 });
  console.log("gallery", name);
}
await browser.close();
