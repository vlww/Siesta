// Headless check: Live, Crew and Today render with the strain map and risk map; replay S2 → alert → break → cleared.
// Usage: (backend running on :8000)  cd dashboard && npm install && npm run check [-- --shots=/some/dir]
import puppeteer from "puppeteer-core";
import fs from "node:fs";

const BASE = process.env.SIESTA_URL || "http://localhost:8000";
const shots = (process.argv.find((a) => a.startsWith("--shots=")) || "").slice(8);
const chrome = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
if (shots) fs.mkdirSync(shots, { recursive: true });

const browser = await puppeteer.launch({ executablePath: chrome, headless: true, args: ["--no-sandbox"] });
const page = await browser.newPage();
await page.setViewport({ width: 1440, height: 1000 });
const errors = [];
page.on("pageerror", (e) => errors.push(e.message));
page.on("console", (m) => m.type() === "error" && errors.push(m.text()));
let ok = true;
const check = (name, cond, detail = "") => { console.log(`${cond ? "PASS" : "FAIL"}  ${name}${detail ? "  " + detail : ""}`); ok &&= !!cond; };
const shot = async (n) => shots && page.screenshot({ path: `${shots}/${n}.png`, fullPage: true });

// LIVE
await page.goto(`${BASE}/#live`, { waitUntil: "networkidle0" });
await page.waitForSelector("#screen-live #strain-map");
check("Live screen visible", await page.$eval("#screen-live", (s) => !s.hidden));
check("Live: strain map rendered", await page.$eval("#strain-map", (s) => s.querySelectorAll("polygon").length >= 3), "(PSI bands)");
check("Live: websocket connected", await page.waitForFunction(() => document.querySelector("#conn .dot.on"), { timeout: 5000 }).then(() => true, () => false));
await page.select("#ride", "S2"); await page.select("#speed", "8");
await page.click('[data-act="replay"]');
const alerted = await page.waitForSelector("#alert-banner", { timeout: 15000 }).then(() => true, () => false);
const alertText = alerted ? await page.$eval("#alert-banner", (e) => e.innerText.replace(/\s+/g, " ")) : "";
check("Live: replay S2 fires break alert", alerted && /minute 22/i.test(alertText), alertText.slice(0, 90));
check("Live: replay is labelled as replay", /Replay/i.test(await page.$eval("#screen-live .top", (e) => e.innerText)));
check("Live: strain path drawn", await page.$eval("#strain-map", (s) => !!s.querySelector("polyline")));
await shot("live-alert");
await page.click('[data-act="break"]');
const cleared = await page.waitForSelector("#cleared-banner", { timeout: 15000 }).then(() => true, () => false);
check("Live: break → cleared to go back", cleared);
await shot("live-cleared");
await page.click('[data-act="stop"]');

// CREW
await page.click('nav [data-screen="crew"]');
await page.waitForSelector("#crew-list .cr");
check("Crew screen visible", await page.$eval("#screen-crew", (s) => !s.hidden));
const rows = await page.$$eval("#crew-list .cr", (r) => r.length);
check("Crew: one row per wearer", rows >= 15, `${rows} rows`);
check("Crew: distribution plot rendered", await page.$eval("#crew-dist", (s) => s.querySelectorAll("circle").length >= 10));
const crewText = await page.$eval("#screen-crew", (e) => e.innerText);
check("Crew: anonymized labels only", /Wearer \d+/.test(crewText) && !/@/.test(crewText));
await shot("crew");

// TODAY
await page.click('nav [data-screen="today"]');
await page.waitForSelector("#risk-map");
check("Today screen visible", await page.$eval("#screen-today", (s) => !s.hidden));
check("Today: risk map rendered", await page.$eval("#risk-map", (s) => s.querySelectorAll("polygon").length === 4 && s.querySelectorAll("circle").length === 2), "(4 NWS bands + marker)");
await page.click('[data-heat="manual"]').catch(() => {});
await page.$eval("#hi", (el) => { el.value = 104; el.dispatchEvent(new Event("input", { bubbles: true })); });
await page.waitForFunction(() => /Danger: work 25 min, rest 15/.test(document.querySelector("#screen-today").innerText), { timeout: 5000 }).catch(() => {});
const today = await page.$eval("#screen-today", (e) => e.innerText.replace(/\s+/g, " "));
check("Today: readiness + work plan at 104 °F", /58/.test(today) && /Danger: work 25 min, rest 15/.test(today));
check("Today: prototype rule labelled", /prototype rules?/.test(today));
await shot("today");

check("No page errors", errors.length === 0, errors.join(" | "));
await browser.close();
console.log(ok ? "\nALL CHECKS PASSED" : "\nSOME CHECKS FAILED");
process.exit(ok ? 0 : 1);
