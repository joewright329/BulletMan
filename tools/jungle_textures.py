"""Jungle Temple's own surfaces, made from the map's existing photos (graphics swarm, 2026-12-22).
Cuts the clean parts out of a texture and scatters them over a wrapping canvas, so roots, baked-in
puddles and gaps go and nothing repeats in a grid:
  moss_carpet  soft moss with no stones or roots (caps, ground, trunks)
  soil         dark forest soil with leaves, no baked puddles
  canopy       leaf mass for tree crowns
and repaints the overcast sky photo with broken cloud, blue gaps and a sun behind them.
Needs the original sky: git show dbc69a5:assets/textures/sky/rainforest.jpg > /tmp/rf_sky.jpg
Usage: python3 tools/jungle_textures.py
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

T = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
R = os.path.join(T, "rainforest")
rng = np.random.default_rng(7)


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.float32) / 255.0


def noise(h, w, cells, seed):
    """Smooth noise that wraps left-right and top-bottom, 0..1."""
    r = np.random.default_rng(seed)
    g = r.random((max(1, int(cells * h / w)), cells))
    z = nd.zoom(np.pad(g, 3, mode="wrap"), (h / g.shape[0], w / g.shape[1]), order=3, grid_mode=True, mode="grid-wrap")
    oy, ox = 3 * h // g.shape[0], 3 * w // g.shape[1]
    z = z[oy:oy + h, ox:ox + w]
    return (z - z.min()) / (z.max() - z.min())


def fbm(h, w, cells, seed, octs=5):
    s = sum(noise(h, w, cells * 2 ** o, seed + o) * 0.5 ** o for o in range(octs))
    return (s - s.min()) / (s.max() - s.min())


def scatter(src, score, rad, count, n=1024, keep=0.12):
    """Pastes round, ragged pieces of src (centred where score is best) over a wrapping n x n canvas."""
    h, w = score.shape
    sc = nd.uniform_filter(score, rad * 2)
    ys, xs = np.mgrid[rad:h - rad:8, rad:w - rad:8]
    ys, xs = ys.ravel(), xs.ravel()
    best = np.argsort(-sc[ys, xs])[:max(24, int(len(ys) * keep))]
    out = np.zeros((n, n, 3), np.float32)
    yy, xx = np.mgrid[-rad:rad, -rad:rad]
    d = np.hypot(yy, xx) / rad
    ragged = [fbm(rad * 2, rad * 2, 5, 100 + i, 4) for i in range(12)]
    grid = int(np.ceil(np.sqrt(count)))
    spots = [((i + rng.random()) * n / grid, (j + rng.random()) * n / grid) for i in range(grid) for j in range(grid)]
    rng.shuffle(spots)
    for cy, cx in spots:
        b = rng.choice(best)
        p = src[ys[b] - rad:ys[b] + rad, xs[b] - rad:xs[b] + rad]
        k = rng.integers(4)
        p = np.rot90(p, k)
        if rng.random() < 0.5:
            p = p[:, ::-1]
        m = np.clip((0.93 - d - 0.45 * ragged[rng.integers(12)]) * 9.0, 0, 1)[..., None]
        iy = (np.arange(-rad, rad) + int(cy)) % n
        ix = (np.arange(-rad, rad) + int(cx)) % n
        a = out[np.ix_(iy, ix)]
        out[np.ix_(iy, ix)] = a * (1 - m) + p * m
    return out


def even(img, sig=90, k=0.7):
    """Takes out slow light and dark so tiling can't be seen."""
    l = img.mean(2)
    lo = nd.gaussian_filter(l, sig, mode="wrap")
    return np.clip(img * (1 + k * (l.mean() / np.maximum(lo, 1e-3) - 1))[..., None], 0, 1)


def normal(img, strength):
    l = img @ np.array([0.3, 0.5, 0.2], np.float32)
    l = 0.6 * nd.gaussian_filter(l, 1.2, mode="wrap") + 1.6 * nd.gaussian_filter(l, 4, mode="wrap")
    dx = (np.roll(l, -1, 1) - np.roll(l, 1, 1)) * strength
    dy = (np.roll(l, -1, 0) - np.roll(l, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(l)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))


def save(name, img, strength):
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(R, name + ".jpg"), quality=90)
    normal(img, strength).save(os.path.join(R, name + "_n.png"))
    lin = np.clip(img, 0, 1) ** 2.2
    print(name, "mean", (lin @ np.array([0.3, 0.5, 0.2])).mean().round(3), lin.mean((0, 1)).round(3))


def grade(img, mul, sat=1.0, gamma=1.0):
    l = img.mean(2, keepdims=True)
    return np.clip(np.clip(l + (img - l) * sat, 0, 1) ** gamma * np.array(mul, np.float32), 0, 1)


moss = load(os.path.join(R, "moss.jpg"))
green = moss[..., 1] - 0.5 * moss[..., 0] - 0.5 * moss[..., 2]
grey = (moss.max(2) - moss.min(2)) < 0.10
save("moss_carpet", grade(even(scatter(moss, np.where(grey, -0.6, 0.0) + green, 56, 900, keep=0.06)), (1.12, 1.12, 0.9), 1.1, 0.9), 7)

mud = load(os.path.join(R, "mud.jpg"))
bright = nd.maximum_filter((mud.min(2) > 0.5).astype(np.float32), 25)
save("soil", grade(even(scatter(mud, -bright, 90, 420, keep=0.5)), (1.12, 0.98, 0.80), 1.25, 1.0), 7)

leaf = load(os.path.join(R, "leaf.jpg"))
pale = nd.maximum_filter(((leaf.max(2) - leaf.min(2)) < 0.05).astype(np.float32) * (leaf.mean(2) > 0.35), 31)
save("canopy", grade(even(scatter(leaf, -pale * 5, 100, 300, keep=0.6)), (1.25, 1.2, 0.85), 1.1, 0.85), 6)

# ---- the sky
src = "/tmp/rf_sky.jpg"
if os.path.exists(src):
    H, W = 1144, 4096
    sky = np.asarray(Image.open(src).convert("RGB").resize((W, H), Image.LANCZOS)).astype(np.float32) / 255.0
    v = np.linspace(0, 1, H)[:, None]
    # clouds get flatter and smaller toward the horizon: sample the noise in "height over the ground" space
    a = np.clip((0.5 - v) / 0.5, 0.0, 1.0) * np.pi / 2
    def dome(cells, seed):
        n = 2048
        f = fbm(n, n, cells, seed, 6)
        rad = 1.0 / np.maximum(np.tan(np.maximum(a, 0.055)), 0.02)
        th = np.linspace(0, 2 * np.pi, W, endpoint=False)[None, :]
        rr = np.log1p(rad) * 0.36
        x = (rr * np.sin(th)) % 1.0 * n
        y = (rr * np.cos(th)) % 1.0 * n
        return nd.map_coordinates(f, [y, x], order=1, mode="grid-wrap")
    c1 = dome(7, 11)
    c2 = dome(7, 11 + 40)
    fine = dome(28, 91)
    cov = np.clip((c1 * 0.75 + c2 * 0.35 + (fine - 0.5) * 0.30 - 0.44) * 5.0, 0, 1)
    cov = cov * cov * (3 - 2 * cov)
    # sun where the map's sunlight comes from
    th = np.linspace(-np.pi, np.pi, W, endpoint=False)[None, :]
    d = np.dstack([np.sin(th) * np.cos(a), np.broadcast_to(np.sin(a), (H, W)), -np.cos(th) * np.cos(a)])
    s = np.array([0.287, 0.819, 0.497]); s /= np.linalg.norm(s)
    mu = np.clip(d @ s, 0, 1)
    up = np.sin(a)
    blue = np.array([0.36, 0.56, 0.74]) * (1 - up[..., None]) ** 0 * (0.75 + 0.0 * up[..., None])
    hor = np.array([0.80, 0.86, 0.84])
    t = np.clip(up * 1.7, 0, 1)[..., None] ** 0.6
    base = hor * (1 - t) + blue * t
    thick = np.clip((c1 + (fine - 0.5) * 0.35 - 0.45) * 1.9, 0, 1)
    shade = (0.93 - 0.36 * thick * (1 - 0.5 * mu ** 4))[..., None]
    cloud = shade * np.array([1.0, 0.985, 0.955])
    cloud = cloud * (0.92 + 0.08 * (sky.mean(2, keepdims=True) / 0.7))
    new = base * (1 - cov[..., None]) + cloud * cov[..., None]
    glow = (mu ** 60 * 0.45 + mu ** 700 * 1.2)[..., None] * np.array([1.0, 0.93, 0.76])
    new = np.clip(new + glow, 0, 1)
    # keep the photo's hills and forest, a little warmer; blend where the photo is sky-coloured
    # (so the ridge line stays crisp), and always above the hills
    gr = sky.max(2) - sky.min(2)
    issky = np.clip((sky.mean(2) - 0.50) * 7, 0, 1)
    top = np.clip((0.505 - v) / 0.05, 0, 1)
    k = nd.gaussian_filter(np.maximum(issky * top, np.clip((0.43 - v) / 0.02, 0, 1)), 1.5)[..., None]
    land = grade(sky, (1.08, 1.06, 0.92), 1.2, 0.95)
    out = land * (1 - k) + new * k
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(os.path.join(T, "sky", "rainforest.jpg"), quality=88)
