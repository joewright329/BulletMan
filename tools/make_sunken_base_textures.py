"""Sunken Base's deck plate and painted bulkhead (free, code-made, 2026-12-22): calm, low-contrast
surfaces with welded seams, bolts and rust runs, in place of the striped grille and the black-green
hull. Photographic grain is borrowed from the map's own hull and steel textures.
  python3 tools/make_sunken_base_textures.py      (from the project folder)"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as gf, zoom

N = 1024
T = "assets/textures/"
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


def noise(sig, seed):
    r = np.random.default_rng(seed).standard_normal((N, N)).astype(np.float32)
    r = gf(r, sig, mode="wrap")
    return r / r.std()


def photo(path, sig):
    a = np.asarray(Image.open(path).convert("L").resize((N, N), Image.LANCZOS), np.float32) / 255
    a = a - gf(a, sig, mode="wrap")
    return np.clip(a / a.std(), -2.5, 2.5)


def dist(v, lines, period=N):
    d = np.full_like(v, 1e9)
    for l in lines:
        k = np.abs(v - l)
        d = np.minimum(d, np.minimum(k, period - k))
    return d


def bolts(pts, r):
    h = np.zeros((N, N), np.float32)
    for x, y in pts:
        dx = np.abs(xx - x % N); dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - y % N); dy = np.minimum(dy, N - dy)
        h = np.maximum(h, np.clip(1.3 - np.hypot(dx, dy) / r, 0, 1))
    return np.minimum(h, 0.8) / 0.8


def save(name, col, h, bump):
    Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).save(T + "underwater/%s.jpg" % name, quality=92)
    h = zoom(np.pad(h, 0), 0.5, order=1)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * bump
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * bump
    n = np.dstack([-gx, gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(T + "underwater/%s_n.png" % name)
    lin = np.clip(col, 0, 1) ** 2.2
    print(name, "mean linear", lin.mean().round(3), "srgb", (col.mean((0, 1)) * 255).round())


def runs(pts, width, length, seed):
    """rust running down from points"""
    m = np.zeros((N, N), np.float32)
    r = np.random.default_rng(seed)
    for x, y in pts:
        L = length * r.uniform(0.4, 1.3); w = width * r.uniform(0.6, 1.5); s = r.uniform(0.3, 1.0)
        dy = (yy - y) % N
        dx = np.abs(xx - x % N - 3 * np.sin(dy * 0.03 + x)); dx = np.minimum(dx, N - dx)
        m = np.maximum(m, s * np.exp(-(dx / w) ** 2) * np.exp(-dy / L) * (dy < L * 4))
    return m


grain = photo(T + "underwater/hull.jpg", 10)
steel = photo(T + "trim/tr_ruststeel.jpg", 14)

# --- deck: 4 m tile, 2 x 2 m plates, every other row half a plate along
row = (yy // 512).astype(int)
sh = np.where(row == 1, 256, 0)
u = (xx + sh) % 512
v = yy % 512
du = np.minimum(u, 512 - u)
dv = np.minimum(v, 512 - v)
d = np.minimum(du, dv)
seam = np.exp(-(d / 3.2) ** 2)
lip = np.exp(-((d - 10) / 5.0) ** 2)
pid = ((xx + sh) // 512).astype(int) % 2 + 2 * row
tone = np.array([0.0, 0.035, -0.03, 0.012])[pid]
inset = np.clip((d - 34) / 5, 0, 1)            # rough anti-slip pad inside a smooth border
fine = noise(1.1, 3)
bp = [(x * 512 - s + a, r * 512 + b) for r, s in [(0, 0), (1, 256)] for x in range(2) for a in (24, 488) for b in (24, 256, 488)]
b = bolts(bp, 8)
big = noise(70, 5); mid = noise(18, 6)
L = 0.455 + tone + 0.016 * grain + 0.012 * fine * inset - 0.02 * inset + 0.028 * big + 0.012 * mid
L += 0.05 * lip - 0.2 * seam + 0.07 * b
scuff = np.clip(noise((1.2, 26), 8) - 1.4, 0, 2) * np.clip(mid + 0.4, 0, 1)
L += 0.03 * scuff
base = np.dstack([L * 0.95, L * 1.02, L * 1.05])
rust = np.clip(0.9 * np.exp(-(d / 14.0) ** 2) * np.clip(mid + 0.3 * steel - 0.4, 0, 1.2), 0, 0.75)
rc = np.dstack([0.43 + 0.05 * steel, 0.29 + 0.03 * steel, 0.19 + 0.02 * steel])
base = base * (1 - rust[..., None]) + rc * rust[..., None]
save("deck", base, -1.6 * seam + 0.35 * lip + 1.0 * b + 0.16 * fine * inset + 0.35 * inset + 0.05 * grain, 1.5)

# --- bulkhead: 3.5 m tile, painted plates with welded seams and stiffener lines
vx = dist(xx, [0, 512])
hy = dist(yy, [300, 860])
d = np.minimum(vx, hy)
seam = np.exp(-(d / 3.0) ** 2)
weld = np.exp(-((d - 7) / 4.0) ** 2)
bp = [(x + s, y) for x in (0, 512) for s in (-22, 22) for y in range(20, N, 80)]
bp += [(x, y + s) for y in (300, 860) for s in (-22, 22) for x in range(64, N, 64) if abs(x - 512) > 40]
b = bolts(bp, 6.5)
pid = (xx // 512).astype(int) + 2 * ((yy > 300) & (yy < 860)).astype(int)
tone = np.array([0.0, -0.025, 0.02, 0.0])[pid]
big = noise(80, 15); mid = noise(22, 16)
L = 0.64 + tone + 0.022 * grain + 0.018 * big + 0.012 * mid - 0.22 * seam + 0.05 * weld + 0.04 * b
below = np.minimum((yy - 300) % N, (yy - 860) % N)
L -= 0.07 * np.exp(-below / 60.0) * np.clip(0.7 + 0.5 * noise((3, 14), 4), 0, 1.5)   # dirt under each ledge
col = np.dstack([L * 0.93, L * 1.0, L * 0.985])
chips = np.clip((noise(7, 21) + 0.35 * steel + 1.3 * np.exp(-(d / 26.0) ** 2) - 2.35) * 3, 0, 1)
r = runs([bp[i] for i in rng.choice(len(bp), 26, replace=False)], 4.5, 90, 9)
rust = np.clip(0.62 * r * (0.8 + 0.2 * grain) + 0.9 * chips, 0, 0.92)
rc = np.dstack([0.47 + 0.06 * steel, 0.29 + 0.04 * steel, 0.17 + 0.02 * steel])
col = col * (1 - rust[..., None]) + rc * rust[..., None]
save("bulkhead", col, -1.5 * seam + 0.7 * weld + 1.0 * b - 0.5 * chips + 0.05 * grain, 1.5)

# --- caustics: bright wandering lines where cells meet (tiles), for water light on floors and sand
M = 512
r = np.random.default_rng(31)
my, mx = np.mgrid[0:M, 0:M].astype(np.float32) / M


def cells(n, warp):
    g = (np.stack(np.meshgrid(np.arange(n), np.arange(n)), -1).reshape(-1, 2) + r.uniform(0.1, 0.9, (n * n, 2))) / n
    wx = mx + warp * np.sin(2 * np.pi * (my * 2 + 0.2)) + warp * 0.6 * np.sin(2 * np.pi * (mx * 3 + my))
    wy = my + warp * np.sin(2 * np.pi * (mx * 2 + 0.7)) + warp * 0.6 * np.sin(2 * np.pi * (my * 3 - mx))
    f1 = np.full((M, M), 9.0); f2 = f1.copy()
    for x, y in g:
        dx = np.abs(wx - x) % 1; dx = np.minimum(dx, 1 - dx)
        dy = np.abs(wy - y) % 1; dy = np.minimum(dy, 1 - dy)
        dd = np.hypot(dx, dy)
        f2 = np.where(dd < f1, f1, np.minimum(f2, dd)); f1 = np.minimum(f1, dd)
    return (f2 - f1) * n


c = np.exp(-(cells(6, 0.02) / 0.16) ** 1.2) + 0.45 * np.exp(-(cells(11, 0.012) / 0.2) ** 1.2)
c = gf(c, 1.6, mode="wrap")
c = np.clip(c / np.percentile(c, 99.5), 0, 1)
Image.fromarray((c * 255).astype(np.uint8)).convert("RGB").save(T + "underwater/caustics.png")
