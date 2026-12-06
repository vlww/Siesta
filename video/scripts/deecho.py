# Tames room echo and background noise in the processed voice, in place, WITHOUT changing its length
# (so build/words/N.json and every timing in timeline.py stay valid; no Whisper re-run needed).
# usage (from video/): python scripts/deecho.py [section numbers]     originals are kept once as build/audio/N_echo.wav
# This ffmpeg has no real de-reverb filter, so this is tail suppression: spectral denoise, then a gentle downward
# expander that pulls the reverb tail down between words, then loudness back to -16 LUFS.
import json, pathlib, shutil, subprocess, sys

A = pathlib.Path(__file__).resolve().parents[1] / "build/audio"
CHAIN = ("highpass=f=90,"
         "afftdn=nr=14:nf=-32:tn=1,"                                                      # steady noise + diffuse room wash
         "agate=threshold=0.02:ratio=2:range=0.3:attack=4:release=140:knee=4:detection=rms,"  # -10 dB at most, soft knee: tails drop, words stay whole
         "equalizer=f=320:t=q:w=1.2:g=-2")                                                 # a little less boxy room tone
def run(c): return subprocess.run(c, capture_output=True, text=True, check=True)
def dur(p): return float(run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p)]).stdout)

for n in [int(x) for x in sys.argv[1:]] or range(1, 12):
    fin, orig, tmp = A / f"{n}.wav", A / f"{n}_echo.wav", A / f"{n}_tmp.wav"
    if not orig.exists(): shutil.copy(fin, orig)                  # always process from the untouched original
    run(["ffmpeg", "-v", "error", "-y", "-i", str(orig), "-af", CHAIN, "-ac", "1", "-ar", "48000", str(tmp)])
    m = run(["ffmpeg", "-i", str(tmp), "-af", "loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json", "-f", "null", "-"]).stderr
    j = json.loads(m[m.rindex("{"):m.rindex("}") + 1])
    run(["ffmpeg", "-v", "error", "-y", "-i", str(tmp), "-af",
         f"loudnorm=I=-16:TP=-1.5:LRA=11:measured_I={j['input_i']}:measured_TP={j['input_tp']}:measured_LRA={j['input_lra']}:"
         f"measured_thresh={j['input_thresh']}:offset={j['target_offset']}:linear=true", "-ar", "48000", str(fin)])
    tmp.unlink()
    d0, d1 = dur(orig), dur(fin)
    assert abs(d0 - d1) < 0.002, f"{n}: length changed {d0} -> {d1}"
    print(n, "ok", round(d1, 3), "s")
