// Headless screenshots of the crew console, driven by the presenter keys (backend with LIVE_SOURCE=replay).
// Usage: node scripts/shots.mjs [baseUrl] [outDir]
import puppeteer from "puppeteer-core";
import { mkdirSync } from "node:fs";

const BASE = process.argv[2] ?? "http://localhost:8000";
const OUT = process.argv[3] ?? "../screenshots";
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
mkdirSync(OUT, { recursive: true });

// a dashboard socket of our own, to know when the shift reaches each moment
let last = null;
const ws = new WebSocket(BASE.replace("http", "ws") + "/ws/live?role=dashboard");
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "state") last = m; };
await new Promise((r) => (ws.onopen = r));
const until = async (pred, ms = 90_000) => {
  const t0 = Date.now();
  while (!(last && pred(last))) {
    if (Date.now() - t0 > ms) throw new Error("timeout waiting for state; last=" + JSON.stringify(last && { s: last.shift_state, m: last.minute }));
    await new Promise((r) => setTimeout(r, 100));
  }
  return last;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);

const browser = await puppeteer.launch({ executablePath: CHROME, headless: true, args: ["--force-device-scale-factor=1"] });
const checks = [];
for (const [w, h] of [[1920, 1080], [1440, 900]]) {
  const page = await browser.newPage();
  await page.setViewport({ width: w, height: h });
  await page.goto(BASE + "/", { waitUntil: "networkidle0" });
  await page.waitForSelector(".wordmark");
  const tag = `${w}x${h}`;
  await page.keyboard.press("0");
  await until((s) => s.shift_state === "off");
  await page.keyboard.press("4");             // x60
  await page.keyboard.press("r");             // start the shift feed
  const a = await until((s) => s.shift_state === "working" && s.minute >= 12);
  await page.keyboard.press("2");             // x15 so the countdown is visible between minutes
  await sleep(1500);
  const nb1 = await page.$eval(".hero-num.in-ring", (e) => e.textContent);
  await page.screenshot({ path: `${OUT}/console_work_${tag}.png` });
  log(tag, "work at minute", a.minute, "next break shown", nb1, "server", a.next_break_min);
  await page.keyboard.press("4");
  const al = await until((s) => s.shift_state === "alert");
  await sleep(800);
  const toast = await page.$$eval(".toast", (els) => els.map((e) => e.textContent));
  await page.screenshot({ path: `${OUT}/console_alert_${tag}.png` });
  log(tag, "alert at minute", al.minute, "toast", toast);
  checks.push({ tag, alertMinute: al.minute, nb1 });
  await page.keyboard.press("2");             // x15 for the break
  await page.keyboard.press("b");
  await until((s) => s.shift_state === "break" && s.break_hr.length >= 2);
  await sleep(500);
  const hero = await page.$eval(".hero", (e) => e.textContent);
  await page.screenshot({ path: `${OUT}/console_break_${tag}.png` });
  log(tag, "break hero:", hero);
  await page.keyboard.press("4");
  const cl = await until((s) => s.shift_state === "cleared");
  await sleep(300);
  const hero2 = await page.$eval(".hero", (e) => e.textContent);
  log(tag, "cleared at minute", cl.minute, "hr", cl.heart_rate, "hero:", hero2);
  checks.at(-1).cleared = hero2;
  await page.keyboard.press("0");
  await sleep(6500);                          // let the toasts time out
  await page.click(".tabs button:nth-child(2)");
  await page.waitForSelector(".grid-wrap");
  await sleep(500);
  await page.screenshot({ path: `${OUT}/console_readiness_${tag}.png` });
  // type minimum: nothing under 14 px
  const small = await page.evaluate(() => [...document.querySelectorAll("body *")]
    .filter((e) => e.childNodes.length && [...e.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim()))
    .map((e) => [e.textContent.slice(0, 20), parseFloat(getComputedStyle(e).fontSize)]).filter(([, s]) => s < 14));
  log(tag, "text under 14px:", small.length ? small : "none");
  await page.close();
}
// presenter page + compare slide (phone-sized)
const p = await browser.newPage();
await p.setViewport({ width: 390, height: 844, deviceScaleFactor: 2 });
await p.goto(BASE + "/presenter", { waitUntil: "networkidle0" });
await p.screenshot({ path: `${OUT}/presenter_phone.png` });
await p.setViewport({ width: 1920, height: 1080 });
await p.goto(BASE + "/presenter/compare", { waitUntil: "networkidle0" });
await sleep(500);
await p.screenshot({ path: `${OUT}/presenter_compare.png` });
await browser.close();
ws.close();
console.log("RESULT", JSON.stringify(checks));
