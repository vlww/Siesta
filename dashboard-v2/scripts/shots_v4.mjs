// Console redesign screenshots at 1920x1080 and 1440x900. Usage: node scripts/shots_v4.mjs [baseUrl]
// (backend with LIVE_SOURCE=replay). Writes ../screenshots/v4/.
import puppeteer from "puppeteer-core";
import { mkdirSync } from "node:fs";

const BASE = process.argv[2] ?? "http://localhost:8000";
const OUT = "../screenshots/v4";
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
mkdirSync(OUT, { recursive: true });
let last = null;
const ws = new WebSocket(BASE.replace("http", "ws") + "/ws/live?role=dashboard");
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "state") last = m; };
await new Promise((r) => (ws.onopen = r));
const until = async (pred, ms = 150_000) => {
  const t0 = Date.now();
  while (!(last && pred(last))) {
    if (Date.now() - t0 > ms) throw new Error("timeout; last=" + JSON.stringify(last && { s: last.shift_state, m: last.minute }));
    await new Promise((r) => setTimeout(r, 20));
  }
  return last;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const sizes = (process.env.SIZES ?? "1920x1080,1440x900").split(",").map((s) => s.split("x").map(Number));
const only = process.env.ONLY ?? "";

const browser = await puppeteer.launch({ executablePath: CHROME, headless: true, args: ["--force-device-scale-factor=1"] });
for (const [W, H] of sizes) {
  const tag = `${W}`;
  const page = await browser.newPage();
  page.on("pageerror", (e) => log("PAGE ERROR", e.message));
  await page.setViewport({ width: W, height: H });
  await page.goto(BASE + "/", { waitUntil: "networkidle0" });
  if (only !== "ready") {
    await page.keyboard.press("0");
    await until((s) => s.shift_state === "off");
    await page.keyboard.press("4");
    await page.keyboard.press("r");
    await until((s) => s.shift_state === "working" && s.minute >= 14);
    await page.keyboard.press("1");
    await sleep(1500);
    await page.screenshot({ path: `${OUT}/${tag}_crew.png` });
    log(tag, "cards", await page.$$eval(".card", (e) => e.length));
    await page.click(".card.is-live");
    await sleep(1200);
    await page.screenshot({ path: `${OUT}/${tag}_detail_you.png` });
    await page.keyboard.press("Escape");
    await page.keyboard.press("4");
    await until((s) => s.shift_state === "alert");
    await page.keyboard.press("1");
    const t0 = Date.now();
    await page.waitForSelector(".cell:first-child .card.st-alert", { timeout: 5000 });
    log(tag, `alert card first after ${Date.now() - t0} ms`);
    await sleep(1200);
    await page.screenshot({ path: `${OUT}/${tag}_crew_alert.png` });
    await page.click(".card.is-live");
    await sleep(1200);
    await page.screenshot({ path: `${OUT}/${tag}_detail_you_alert.png` });
    await page.keyboard.press("Escape");
    await sleep(300);
  }
  const other = await page.$$(".card:not(.is-live)");
  await other[0].click();
  await sleep(1200);
  await page.screenshot({ path: `${OUT}/${tag}_detail_other.png` });
  await page.keyboard.press("Escape");
  await page.evaluate(() => [...document.querySelectorAll(".tabs button")].find((b) => b.textContent.startsWith("Readiness")).click());
  await sleep(1200);
  await page.screenshot({ path: `${OUT}/${tag}_readiness.png` });
  const cells = await page.$$(".hg-row:not(.hg-head) .hg-cell");
  await cells[Math.min(cells.length - 1, 14 * 2 + 10)].hover();
  await sleep(400);
  await page.screenshot({ path: `${OUT}/${tag}_readiness_hover.png` });
  await page.close();
}
await browser.close();
ws.close();
process.exit(0);
