// Settings, live weather, hot day, light theme, small windows. Usage: node scripts/shots_v5.mjs [baseUrl] → ../screenshots/v5/
import puppeteer from "puppeteer-core";
import { mkdirSync } from "node:fs";

const BASE = process.argv[2] ?? "http://localhost:8000";
const OUT = "../screenshots/v5";
mkdirSync(OUT, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true });

async function shot(name, { W = 1920, H = 1080, settings = {}, act } = {}) {
  const page = await browser.newPage();
  page.on("pageerror", (e) => console.log("PAGE ERROR", name, e.message));
  await page.setViewport({ width: W, height: H });
  await page.goto(BASE + "/", { waitUntil: "domcontentloaded" });
  await page.evaluate((s) => localStorage.setItem("siesta:settings", JSON.stringify({ heat: "live", place: "austin", theme: "dark", ...s })), settings);
  await page.reload({ waitUntil: "networkidle0" });
  await sleep(1200);
  if (act) await act(page);
  await page.screenshot({ path: `${OUT}/${name}.png` });
  console.log("shot", name);
  await page.close();
}
const openOther = async (p) => { await (await p.$$(".card:not(.is-live)"))[0].click(); await sleep(1200); };

await shot("crew_live_weather");
await shot("settings_open", { act: async (p) => { await p.click(".gear"); await sleep(400); } });
await shot("crew_hot_day", { settings: { heat: "hot" } });
await shot("crew_light", { settings: { theme: "light", heat: "hot" } });
await shot("crew_1280", { W: 1280, H: 800, settings: { heat: "hot" } });
await shot("detail_other_1280", { W: 1280, H: 800, settings: { heat: "hot" }, act: openOther });
await shot("detail_other_live_weather", { act: openOther });
await shot("detail_other_light", { settings: { theme: "light", heat: "hot" }, act: openOther });
await shot("resize_after", { W: 1920, H: 1080, act: async (p) => { await p.setViewport({ width: 1300, height: 900 }); await sleep(120); } });
await browser.close();
process.exit(0);
