# Makes the background music bed: a calm ambient pad with a few soft bell notes, synthesized here (no samples, no licence needed).
# usage: python scripts/music.py   -> build/audio/music.wav (length = video length + 2 s), normalized to -20 LUFS
import json, pathlib, subprocess, numpy as np
from scipy.io import wavfile
from scipy.signal import fftconvolve, butter, sosfilt

V = pathlib.Path(__file__).resolve().parents[1]
SR = 44100
total = json.load(open(V / "remotion/src/timeline.json"))["total"] + 2.0
N = int(total * SR)
rng = np.random.default_rng(7)
t = np.arange(N) / SR
def hz(m): return 440.0 * 2 ** ((m - 69) / 12)

BAR = 8.0                                             # seconds per chord
CHORDS = [                                            # (bass, pad notes) as MIDI: Dmaj9, Bm7, Gmaj7, Asus2
    (38, [50, 57, 61, 64, 66]), (35, [47, 54, 57, 62, 66]), (31, [43, 50, 54, 57, 62]), (33, [45, 52, 57, 59, 64]),
]
PENTA = [62, 64, 66, 69, 71, 74, 76, 78]              # D major pentatonic for the bell notes

L = np.zeros(N); R = np.zeros(N)
def add(sig, start, pan):
    i = int(start * SR)
    if i >= N: return
    sig = sig[: N - i]
    L[i:i + len(sig)] += sig * np.cos(pan * np.pi / 2); R[i:i + len(sig)] += sig * np.sin(pan * np.pi / 2)

def pad(m, dur, amp):
    n = int((dur + 4.0) * SR); x = np.arange(n) / SR; f = hz(m)
    y = sum(a * np.sin(2 * np.pi * f * h * (1 + d) * x + rng.uniform(0, 6.28))
            for h, a in ((1, 1.0), (2, 0.28), (3, 0.08)) for d in (-0.0025, 0.0, 0.0025))
    env = np.minimum(1, x / 3.0) * np.minimum(1, (dur + 4.0 - x) / 4.0)       # 3 s swell in, 4 s tail into the next chord
    return amp * y * env * (1 + 0.12 * np.sin(2 * np.pi * 0.11 * x + rng.uniform(0, 6.28)))

def bell(m, amp):
    n = int(5 * SR); x = np.arange(n) / SR; f = hz(m)
    y = np.sin(2 * np.pi * f * x) + 0.22 * np.sin(2 * np.pi * 2 * f * x) * np.exp(-x * 2.5) + 0.06 * np.sin(2 * np.pi * 3.01 * f * x) * np.exp(-x * 5)
    return amp * y * np.minimum(1, x / 0.012) * np.exp(-x * 1.1)

bars = int(np.ceil(total / BAR))
for b in range(bars):
    bass, notes = CHORDS[b % 4]
    for k, m in enumerate(notes): add(pad(m, BAR, 0.05), b * BAR, 0.25 + 0.5 * (k / (len(notes) - 1)))
    add(pad(bass, BAR, 0.10), b * BAR, 0.5)
    if b >= 1:                                         # bells come in after the first chord, two or three per bar, never busy
        for beat in (1.0, 3.0, 5.0, 6.5):
            if rng.random() < 0.62:
                m = int(rng.choice(PENTA))
                for echo, g in ((0.0, 1.0), (0.42, 0.42), (0.84, 0.18)):
                    add(bell(m, 0.085 * g), b * BAR + beat + echo, 0.3 + 0.4 * rng.random())

# room: exponentially decaying filtered noise as the impulse response
irn = int(3.0 * SR); ix = np.arange(irn) / SR
lp = butter(2, 3500, "low", fs=SR, output="sos")
def verb(x):
    ir = sosfilt(lp, rng.standard_normal(irn)) * np.exp(-ix * 2.2); ir /= np.sqrt((ir ** 2).sum())
    return fftconvolve(x, ir)[:N]
L, R = 0.62 * L + 0.38 * verb(L), 0.62 * R + 0.38 * verb(R)
soft = butter(2, [45, 5200], "band", fs=SR, output="sos")
L, R = sosfilt(soft, L), sosfilt(soft, R)
fade = np.minimum(1, t / 2.0) * np.minimum(1, (total - t) / 3.0)
y = np.stack([L, R], 1) * fade[:, None]
y = y / np.abs(y).max() * 0.5
out = V / "build/audio"; out.mkdir(parents=True, exist_ok=True)
wavfile.write(out / "music_raw.wav", SR, (y * 32767).astype(np.int16))
subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(out / "music_raw.wav"), "-af", "loudnorm=I=-20:TP=-3:LRA=7", "-ar", "48000", str(out / "music.wav")], check=True)
(out / "music_raw.wav").unlink()
print("music", round(total, 2), "s ->", out / "music.wav")
