// Screenshots of /presenter/compare at 1920x1080: mid-animation and after it finishes, plus a layout check.
// Usage: node scripts/compare_shot.mjs [url] [outDir]
import puppeteer from "puppeteer-core";
import { mkdirSync } from "node:fs";

const URL = process.argv[2] ?? "http://localhost:8000/presenter/compare";
const OUT = process.argv[3] ?? "../screenshots/compare";
mkdirSync(OUT, { recursive: true });
const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", headless: true });
const page = await browser.newPage();
await page.setViewport({ width: 1920, height: 1080, deviceScaleFactor: 1 });
await page.goto(URL, { waitUntil: "networkidle0" });
await page.waitForSelector(".cx-col svg");
await new Promise((r) => setTimeout(r, 2800));
await page.screenshot({ path: `${OUT}/compare_mid.png` });
await new Promise((r) => setTimeout(r, 4500));
await page.screenshot({ path: `${OUT}/compare.png` });
// layout check: every text box inside the page, and no two text boxes overlapping
const report = await page.evaluate(() => {
  const els = [...document.querySelectorAll(".cx text, .cx h2, .cx-chip, .cx-stats b, .cx-stats span")];
  const boxes = els.map((e) => ({ t: e.textContent, r: e.getBoundingClientRect() })).filter((b) => b.r.width > 0);
  const out = boxes.filter((b) => b.r.left < 0 || b.r.right > 1920 || b.r.top < 0 || b.r.bottom > 1080).map((b) => `off-page: ${b.t}`);
  for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) {
    const a = boxes[i].r, b = boxes[j].r;
    if (a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1 && !boxes[i].t.includes(boxes[j].t) && !boxes[j].t.includes(boxes[i].t))
      out.push(`overlap: "${boxes[i].t}" / "${boxes[j].t}"`);
  }
  const cols = [...document.querySelectorAll(".cx-col")].map((c) => [...c.querySelectorAll("svg, .cx-head, .cx-stats")].map((e) => Math.round(e.getBoundingClientRect().top)).join(","));
  return { issues: out, colTops: cols };
});
console.log(JSON.stringify(report, null, 1));
await browser.close();
