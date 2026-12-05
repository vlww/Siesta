// End-to-end presenter flow: keys pressed on the console drive the shift; at each moment we capture the console
// (1920x1080), the phone app, and the Live Activity in the Dynamic Island (phone app backgrounded).
// Usage: node scripts/presenter_flow.mjs <simulator-udid-with-dynamic-island>   (backend with LIVE_SOURCE=replay)
import puppeteer from "puppeteer-core";
import { execFileSync } from "node:child_process";
import { mkdirSync } from "node:fs";

const SIM = process.argv[2];
const BASE = "http://localhost:8000";
const OUT = "../screenshots/v3/flow";
mkdirSync(OUT, { recursive: true });
let last = null;
const ws = new WebSocket(BASE.replace("http", "ws") + "/ws/live?role=dashboard");
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.type === "state") last = m; };
await new Promise((r) => (ws.onopen = r));
const until = async (pred, ms = 180_000) => {
  const t0 = Date.now();
  while (!(last && pred(last))) {
    if (Date.now() - t0 > ms) throw new Error("timeout; last=" + JSON.stringify(last && { s: last.shift_state, m: last.minute }));
    await new Promise((r) => setTimeout(r, 20));
  }
  return last;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const sim = (...a) => execFileSync("xcrun", ["simctl", ...a], { stdio: "pipe" });
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);

const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080 });
await page.goto(BASE + "/", { waitUntil: "networkidle0" });
const key = (k) => page.keyboard.press(k);

async function capture(name) {
  await key("1");                                    // real time while we look
  await page.screenshot({ path: `${OUT}/${name}_console.png` });
  try { sim("terminate", SIM, "vl.Siesta"); } catch {}
  sim("launch", SIM, "vl.Siesta", "-shot", "shift");
  await sleep(4500);
  sim("io", SIM, "screenshot", `${OUT}/${name}_phone.png`);
  sim("launch", SIM, "com.apple.Preferences");      // background the app: the Live Activity shows in the island
  await sleep(2500);
  sim("io", SIM, "screenshot", `${OUT}/${name}_island.png`);
  const hero = await page.$eval(".hero", (e) => e.textContent).catch(() => "");
  log(name, `state=${last.shift_state} minute=${last.minute} next_break=${last.next_break_min?.toFixed?.(1)} console hero="${hero}"`);
}

await key("0");
await until((s) => s.shift_state === "off");
try { sim("launch", SIM, "vl.Siesta", "-shot", "shift"); } catch {}
await sleep(3000);
await key("4"); await key("r");                       // R: start, x60
await until((s) => s.shift_state === "working" && s.minute >= 12);
await capture("1_countdown");
await key("4");
const al = await until((s) => s.shift_state === "alert");
log("ALERT at minute", al.minute);
await capture("2_alert");
await key("b");                                       // B: break
await key("2");
await until((s) => s.shift_state === "break" && s.break_hr.length >= 2);
await capture("3_break");
await key("3");
await until((s) => s.shift_state === "cleared");
await capture("4_cleared");
await key("c");                                       // C: back to work
await sleep(1000);
log("after C:", last.shift_state);
await key("0");
await browser.close();
ws.close();
