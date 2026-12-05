// v3 console screenshots at 1920x1080: Today's plan, Live (normal), Live with an alert row (+ escalation).
// Usage: node scripts/shots_v3.mjs [baseUrl]   (backend with LIVE_SOURCE=replay). Writes ../screenshots/v3/.
import puppeteer from "puppeteer-core";
import { mkdirSync } from "node:fs";

const BASE = process.argv[2] ?? "http://localhost:8000";
const OUT = "../screenshots/v3";
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
mkdirSync(OUT, { recursive: true });
let last = null;
const ws = new WebSocket(BASE.replace("http", "ws") + "/ws/live?role=dashboard");
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "state") last = m; };
await new Promise((r) => (ws.onopen = r));
const until = async (pred, ms = 120_000) => {
  const t0 = Date.now();
  while (!(last && pred(last))) {
    if (Date.now() - t0 > ms) throw new Error("timeout; last=" + JSON.stringify(last && { s: last.shift_state, m: last.minute }));
    await new Promise((r) => setTimeout(r, 20));
  }
  return last;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);

const browser = await puppeteer.launch({ executablePath: CHROME, headless: true, args: ["--force-device-scale-factor=1"] });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080 });
await page.goto(BASE + "/", { waitUntil: "networkidle0" });
await page.keyboard.press("0");
await until((s) => s.shift_state === "off");
await page.evaluate(() => [...document.querySelectorAll(".tabs button")].find((b) => b.textContent === "Today's plan").click());
await sleep(1500);
await page.screenshot({ path: `${OUT}/console_plan.png` });
log("plan rows", await page.$$eval(".plan-row", (e) => e.length));
await page.evaluate(() => [...document.querySelectorAll(".tabs button")].find((b) => b.textContent === "Live").click());
await page.keyboard.press("4");
await page.keyboard.press("r");
const a = await until((s) => s.shift_state === "working" && s.minute >= 19);
await page.keyboard.press("1");
await sleep(1500);
await page.screenshot({ path: `${OUT}/console_live.png` });
log("live at minute", a.minute, "cone points", a.cone?.length, "not connected rows", await page.$$eval(".row.off", (e) => e.length));
await page.keyboard.press("4");
const al = await until((s) => s.shift_state === "alert");
const t0 = Date.now();
await page.waitForSelector(".row-alert", { timeout: 5000 });
const ms = Date.now() - t0;
const first = await page.$eval(".rail .row", (e) => e.classList.contains("row-alert"));
await page.keyboard.press("1");
log("alert at minute", al.minute, `alert row on screen after ${ms} ms, first row: ${first}`);
await sleep(1200);
await page.screenshot({ path: `${OUT}/console_alert.png` });
ws.send(JSON.stringify({ cmd: "escalate", step: "lead" }));
await sleep(1200);
await page.screenshot({ path: `${OUT}/console_alert_lead.png` });
log("escalation", await page.$eval(".esc", (e) => e.textContent));
// v3.1: the crew lead sends a break
await page.keyboard.press("0");
await until((s) => s.shift_state === "off");
await page.keyboard.press("4");
await page.keyboard.press("r");
await until((s) => s.shift_state === "working" && s.minute >= 12);
await page.keyboard.press("1");
await sleep(1500);
await page.waitForSelector(".send-break", { timeout: 5000 });
await page.screenshot({ path: `${OUT}/console_send_break.png` });
const t1 = Date.now();
await page.click(".send-break");
await until((s) => s.shift_state === "alert" && s.break_from === "lead");
await page.waitForSelector(".sent", { timeout: 5000 });
log(`send break -> alert in ${Date.now() - t1} ms`);
await sleep(1200);
await page.screenshot({ path: `${OUT}/console_break_sent.png` });
await page.keyboard.press("0");
await browser.close();
ws.close();
