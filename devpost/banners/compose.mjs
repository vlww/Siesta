// Compose phone screenshots / gym photos into framed rows for the Devpost write-up.
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_PATH || "/Users/vl/Graveyard-Shift/node_modules/playwright");
const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "../..");
const out = resolve(process.argv[2] || join(root, "dashboard-v2/public/devpost/screens"));
const tmp = process.argv[3]; // folder with converted HEIC photos
mkdirSync(out, { recursive: true });

const s = f => pathToFileURL(join(root, f)).href;
const ROWS = {
  "app-tour": [
    [s("screenshots/v3/welcome.png"), "Welcome"],
    [s("screenshots/v3/today.png"), "Heat readiness"],
    [s("screenshots/v3/shift.png"), "Live session"],
    [s("screenshots/v3/break_now.png"), "Break now"],
    [s("screenshots/v3/cleared.png"), "Cleared"],
  ],
  "app-data": [
    [s("screenshots/v3/today_heat.png"), "Heat and plan"],
    [s("screenshots/v3/why.png"), "Why: sleep"],
    [s("screenshots/v3/shift_strain.png"), "Strain map"],
    [s("screenshots/v3/me.png"), "Your recovery"],
  ],
  "app-safety": [
    [s("screenshots/v3/break_now_lead.png"), "Lead notified"],
    [s("screenshots/v3/calling_countdown.png"), "Emergency text"],
    [s("screenshots/v3/lock_activity.png"), "Live Activity"],
    [s("screenshots/v3/home_widget.png"), "Widget"],
  ],
  "gym": tmp && [
    [pathToFileURL(join(tmp, "5_bike.jpg")).href, "The bike"],
    [pathToFileURL(join(tmp, "5_tshirt_pic.jpg")).href, "Ride 1: T-shirt"],
    [pathToFileURL(join(tmp, "5_hoodienobreaks_pic.jpg")).href, "Ride 2: two hoodies"],
    [s("video/clips/5_hoodienobreaks_graph.jpg"), "Ride 2 in the Sensor Bio app"],
  ],
};

const fonts = pathToFileURL(join(root, "dashboard-v2/src/fonts/InstrumentSans-Medium.ttf")).href;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 2000, height: 1200 }, deviceScaleFactor: 1 });
for (const [name, items] of Object.entries(ROWS)) {
  if (!items) continue;
  const photo = name === "gym";
  const html = `<!doctype html><html><head><style>
    @font-face { font-family: IS; src: url(${fonts}); }
    body { margin: 0; background: #110807; }
    #row { display: inline-flex; gap: 36px; padding: 56px 64px 44px; background: #110807; align-items: flex-end; }
    figure { margin: 0; display: flex; flex-direction: column; align-items: center; gap: 22px; }
    img { height: ${photo ? 620 : 760}px; border-radius: ${photo ? 22 : 46}px; border: 3px solid #33201b; display: block; }
    figcaption { font: 500 28px IS; color: #a8968c; }
  </style></head><body><div id="row">${items.map(([src, cap]) => `<figure><img src="${src}"><figcaption>${cap}</figcaption></figure>`).join("")}</div></body></html>`;
  const f = join(process.env.TMPDIR || tmpdir(), `siesta-compose-${name}.html`);
  writeFileSync(f, html);
  await page.goto(pathToFileURL(f).href);
  await page.evaluate(() => Promise.all([...document.images].map(i => i.decode())).then(() => document.fonts.ready));
  await page.locator("#row").screenshot({ path: join(out, `${name}.jpg`), type: "jpeg", quality: 86 });
  console.log("composed", name);
}
await browser.close();
