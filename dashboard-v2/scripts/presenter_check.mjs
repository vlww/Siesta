// Clicks the /presenter page buttons and reads its readout: next break counts down, alert at 22, break -> cleared.
import puppeteer from "puppeteer-core";
const BASE = process.argv[2] ?? "http://localhost:8000";
const b = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true });
const p = await b.newPage();
await p.setViewport({ width: 390, height: 844 });
await p.goto(BASE + "/presenter", { waitUntil: "networkidle0" });
const click = (t) => p.evaluate((t) => [...document.querySelectorAll("button")].find((x) => x.textContent.startsWith(t)).click(), t);
const read = () => p.$$eval(".pres-read b", (e) => e.map((x) => x.textContent));
const until = async (f, ms = 90000) => { const t = Date.now(); for (;;) { const r = await read(); if (f(r)) return r; if (Date.now() - t > ms) throw new Error("timeout " + r); await new Promise((r) => setTimeout(r, 100)); } };
await click("0"); await until((r) => r[0] === "off");
await click("4"); await click("R");
const seen = [];
let r = await until((r) => r[0] === "working" && +r[1] >= 5);
await click("2");                                   // x15: watch the countdown between minutes
for (let i = 0; i < 6; i++) { r = await read(); seen.push(`min ${r[1]} next ${r[2]}`); await new Promise((x) => setTimeout(x, 700)); }
console.log("countdown:", seen.join(" | "));
await click("4");
r = await until((r) => r[0] === "alert"); console.log("alert:", r.join(" "));
await click("2"); await click("B");
r = await until((r) => r[0] === "break"); console.log("break:", r.join(" "));
await click("4");
r = await until((r) => r[0] === "cleared"); console.log("cleared:", r.join(" "));
await click("0");
await b.close();
