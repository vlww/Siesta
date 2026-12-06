// Render every banner in banners.html to an animated GIF (and a still PNG of the hold frame).
// usage: node render.mjs [outDir] [only-name] [--stills]
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync, rmSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_PATH || "/Users/vl/Graveyard-Shift/node_modules/playwright");

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2).filter(a => !a.startsWith("--"));
const stillsOnly = process.argv.includes("--stills");
const out = resolve(args[0] || join(here, "out"));
const only = args[1];
const OUT_W = 1000, FPS = 20;
mkdirSync(out, { recursive: true });

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1600, height: 700 } });
await page.goto(pathToFileURL(join(here, "banners.html")).href);
await page.evaluate(() => window.ready);
const names = (await page.evaluate(() => Object.keys(window.BANNERS))).filter(n => !only || n === only);

for (const name of names) {
  const { frames } = await page.evaluate(n => window.setup(n), name);
  const tmp = join(out, `.frames-${name}`);
  rmSync(tmp, { recursive: true, force: true }); mkdirSync(tmp);
  const count = stillsOnly ? 1 : frames;
  for (let i = 0; i < count; i++) {
    const t = stillsOnly ? 0.75 : i / frames;
    const url = await page.evaluate(([n, t]) => window.drawFrame(n, t), [name, t]);
    writeFileSync(join(tmp, `f${String(i).padStart(4, "0")}.png`), Buffer.from(url.split(",")[1], "base64"));
  }
  // still frame (t = .75: charts are fully drawn, counters landed)
  const still = await page.evaluate(([n]) => window.drawFrame(n, 0.75), [name]);
  writeFileSync(join(out, `${name}.png`), Buffer.from(still.split(",")[1], "base64"));
  if (!stillsOnly) {
    const scale = `fps=${FPS},scale=${OUT_W}:-1:flags=lanczos`;
    execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-framerate", String(FPS), "-i", join(tmp, "f%04d.png"),
      "-vf", `${scale},split[a][b];[a]palettegen=max_colors=96:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle`,
      "-loop", "0", join(out, `${name}.gif`)]);
  }
  rmSync(tmp, { recursive: true, force: true });
  console.log("rendered", name);
}
await browser.close();
