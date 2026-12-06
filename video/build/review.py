# Review sheets from a render: one sheet per section, frames every STEP s (0.5 s for S7 and around overlay starts).
import json, subprocess, sys, pathlib
from PIL import Image, ImageDraw
V = pathlib.Path(__file__).resolve().parents[1]
src = sys.argv[1]; out = pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
only = [int(x) for x in sys.argv[3].split(",")] if len(sys.argv) > 3 else None
TL = json.load(open(V / "remotion/src/timeline.json"))
TW = 384
for s in TL["sections"]:
    if only and s["n"] not in only: continue
    ts = set(round(x * 0.5, 2) for x in range(int(s["len"] * 2) + 1)) if s["n"] in (7,) else set(float(x) for x in range(int(s["len"]) + 1))
    for e in s["els"]:
        if e["t"] in ("video", "dim"): continue
        for d in (0.1, 0.5):
            if e["at"] + d < s["len"]: ts.add(round(e["at"] + d, 2))
    ts = sorted(ts)
    ims = []
    for t in ts:
        g = s["start"] + t
        p = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{g:.3f}", "-i", src, "-frames:v", "1", "-vf", f"scale={TW}:-2", "-f", "image2pipe", "-vcodec", "png", "-"], capture_output=True).stdout
        import io
        im = Image.open(io.BytesIO(p)).convert("RGB"); d = ImageDraw.Draw(im)
        d.rectangle([0, 0, 64, 14], fill=(0, 0, 0)); d.text((2, 1), f"{t:.1f}", fill=(255, 255, 0)); ims.append(im)
    cols = 6; h = ims[0].height
    for part in range(0, len(ims), 36):
        chunk = ims[part:part + 36]; rows = (len(chunk) + cols - 1) // cols
        sh = Image.new("RGB", (cols * TW, rows * h))
        for i, im in enumerate(chunk): sh.paste(im, ((i % cols) * TW, (i // cols) * h))
        sh.save(out / f"s{s['n']:02}_{part // 36}.jpg", quality=85)
    print(s["n"], len(ims))
