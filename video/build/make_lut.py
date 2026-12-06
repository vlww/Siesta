# HLG (BT.2020) -> SDR BT.709 3D LUT. Hue-preserving: the highlight knee is applied to the max channel and every
# channel is scaled by the same factor, so bright skin doesn't clip to orange. usage: make_lut.py [gain] [out]
import sys, numpy as np
N = 65
gain = float(sys.argv[1]) if len(sys.argv) > 1 else 3.0
out_path = sys.argv[2] if len(sys.argv) > 2 else 'build/hlg2sdr.cube'
a, b, c = 0.17883277, 0.28466892, 0.55991073
def inv_oetf(e): return np.where(e <= 0.5, (e**2) / 3, (np.exp((e - c) / a) + b) / 12)
M = np.array([[1.6605, -0.5876, -0.0728], [-0.1246, 1.1329, -0.0083], [-0.0182, -0.1006, 1.1187]])  # 2020->709 linear
g = np.linspace(0, 1, N)
B, G, R = np.meshgrid(g, g, g, indexing='ij')  # cube order: R fastest
rgb = np.stack([R, G, B], -1).reshape(-1, 3)
E = inv_oetf(rgb)
Ys = (E @ np.array([0.2627, 0.6780, 0.0593]))[:, None]
D = E * np.power(np.maximum(Ys, 1e-6), 0.2)       # display linear, 1.0 = 1000 nits
x = np.clip(D @ M.T, 0, None) * gain
m = np.maximum(x.max(1, keepdims=True), 1e-6)
k = 0.6
ym = np.where(m < k, m, k + (1 - k) * (1 - np.exp(-(m - k) / (1 - k))))
y = x * (ym / m)
# gentle highlight desaturation toward white as the knee compresses
lum = (y @ np.array([0.2126, 0.7152, 0.0722]))[:, None]
t = np.clip((m - k) / 2.0, 0, 1) * 0.35
y = y * (1 - t) + lum * t
o = np.power(np.clip(y, 0, 1), 1 / 2.4)
with open(out_path, 'w') as f:
    f.write(f"LUT_3D_SIZE {N}\n")
    for r in o: f.write(f"{r[0]:.5f} {r[1]:.5f} {r[2]:.5f}\n")
