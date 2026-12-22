#!/usr/bin/env python3
"""Draws Orbital Station's own clean sci-fi surfaces (graphics swarm wave 2, 2026-12-22).
python3 tools/space_textures.py            writes assets/textures/space/{panel,floor,dark,ceil,hull}.jpg + _n.png
and assets/textures/backdrop/nebula.jpg. No downloads, no paid assets: everything is computed here.
panel is a 10 x 10 m tile: two storeys (the maps' floors are 5 m apart), so the skirting, the big
panels and the head beam always land at the right height on every wall."""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")


def noise(n, lo, hi, seed, stretch=(1, 1)):
    """Tileable noise with features between lo and hi cycles per tile, -1..1."""
    r = np.random.default_rng(seed)
    f = np.fft.rfft2(r.standard_normal((n, n)).astype(np.float32))
    fy = np.fft.fftfreq(n)[:, None] * n * stretch[0]
    fx = np.fft.rfftfreq(n)[None, :] * n * stretch[1]
    k = np.sqrt(fx * fx + fy * fy)
    amp = np.where((k >= lo) & (k <= hi), 1.0 / np.maximum(k, 1), 0)
    a = np.fft.irfft2(f * amp, (n, n))
    return (a / (np.abs(a).max() + 1e-9)).astype(np.float32)


class Tile:
    def __init__(s, metres, px, base, seed):
        s.m, s.n = metres, px
        s.k = px / metres
        s.h = np.zeros((px, px), np.float32)      # height in metres
        s.c = np.empty((px, px, 3), np.float32)
        s.c[:] = base
        s.wear = np.zeros((px, px), np.float32)   # bright edges
        s.rng = np.random.default_rng(seed)

    def win(s, cx, cy, hw, hh, pad=0.06):
        """Pixel window round a shape; y is metres above the tile's bottom. Wraps."""
        x0, x1 = int((cx - hw - pad) * s.k), int((cx + hw + pad) * s.k) + 1
        y0, y1 = int((s.m - cy - hh - pad) * s.k), int((s.m - cy + hh + pad) * s.k) + 1
        X, Y = np.arange(x0, x1), np.arange(y0, y1)
        px = (X + 0.5) / s.k - cx
        py = s.m - (Y + 0.5) / s.k - cy
        return np.ix_(Y % s.n, X % s.n), np.abs(px)[None, :].astype(np.float32), np.abs(py)[:, None].astype(np.float32), px[None, :], py[:, None]

    def plate(s, cx, cy, w, h, rise, col=None, bevel=0.018, cut=0.0, r=0.02, edge=0.35, corners=None, shade=0.0):
        """A plate with bevelled edges; rise < 0 sinks it. cut = 45 degree corners."""
        hw, hh = w / 2, h / 2
        ix, ax, ay, px, py = s.win(cx, cy, hw, hh)
        qx, qy = ax - hw + r, ay - hh + r
        d = np.minimum(np.maximum(qx, qy), 0) + np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - r
        if cut > 0:
            c = (ax + ay - (hw + hh - cut)) / 1.4142
            if corners == "top":
                c = np.where(py > 0, c, -9)
            elif corners == "bottom":
                c = np.where(py < 0, c, -9)
            elif corners == "diag":
                c = np.where(px * py > 0, c, -9)
            d = np.maximum(d, c)
        t = np.clip(-d / bevel, 0, 1)
        t = t * t * (3 - 2 * t)
        s.h[ix] += rise * t
        m = np.clip(-d * s.k + 0.5, 0, 1)
        if col is not None:
            s.c[ix] = s.c[ix] * (1 - m[..., None]) + np.asarray(col, np.float32) * m[..., None]
        if shade:
            s.c[ix] *= (1 - shade * m * np.clip(1 + d / 0.12, 0, 1))[..., None]
        s.wear[ix] = np.maximum(s.wear[ix] * (1 - m), m * edge * np.exp(-((d + bevel * 0.7) / (bevel * 0.55)) ** 2))

    def bolt(s, cx, cy, r=0.022, col=0.2):
        s.plate(cx, cy, r * 2, r * 2, -0.006, (col, col, col * 1.03), bevel=0.006, r=r, edge=0)
        s.plate(cx, cy, r * 1.2, r * 1.2, 0.006, (col * 2.2,) * 3, bevel=0.006, r=r * 0.6, edge=0.2)

    def slots(s, cx, cy, w, h, step, col, vertical=True):
        s.plate(cx, cy, w, h, -0.02, (col * 1.5,) * 3, bevel=0.02, r=0.03, edge=0.2)
        L = w if vertical else h
        k = int((L - 0.08) / step)
        for i in range(k):
            o = (i - (k - 1) / 2) * step
            if vertical:
                s.plate(cx + o, cy, step * 0.5, h - 0.1, -0.025, (col,) * 3, bevel=0.012, r=0.02, edge=0.15)
            else:
                s.plate(cx, cy + o, w - 0.1, step * 0.5, -0.025, (col,) * 3, bevel=0.012, r=0.02, edge=0.15)

    def save(s, path, npx, bump=1.0, quality=90, grain=0.03, smudge=0.06, seed=5, wear_col=0.75):
        n = s.n
        # shade gathers in seams: darker where the surface is lower than round about
        ao = np.clip((ndi.gaussian_filter(s.h, 0.05 * s.k, mode="wrap") - s.h) / 0.022, -0.4, 1)
        ao2 = np.clip((ndi.gaussian_filter(s.h, 0.14 * s.k, mode="wrap") - s.h) / 0.03, 0, 1)
        c = s.c * (1 - 0.45 * np.clip(ao, 0, 1) - 0.18 * ao2 + 0.06 * np.clip(-ao, 0, 1))[..., None]
        brk = np.clip(0.75 + 1.2 * noise(n, 12, n // 20, seed + 3), 0, 1.4)   # wear comes and goes along an edge
        w = np.clip(s.wear * brk, 0, 0.6)[..., None]
        c = c * (1 - w) + wear_col * w * np.clip(s.c / 0.4, 0.55, 1.15)
        cloud = noise(n, 2, 26, seed)
        fine = noise(n, n // 16, n // 3, seed + 1)
        brush = noise(n, 20, n // 3, seed + 2, stretch=(1, 0.08))
        c *= (1 + smudge * cloud + grain * fine + grain * 0.8 * brush)[..., None]
        # a few faint scuffs
        rng = s.rng
        scr = np.zeros((n, n), np.float32)
        for _ in range(60):
            x, y, a, L = rng.uniform(0, n), rng.uniform(0, n), rng.normal(0, 0.5), rng.uniform(0.05, 0.35) * s.k
            t = np.arange(0, L)
            scr[(y + np.sin(a) * t).astype(int) % n, (x + np.cos(a) * t).astype(int) % n] = rng.uniform(0.3, 1)
        c += (ndi.gaussian_filter(scr, 0.8, mode="wrap") * 0.10)[..., None]
        c = np.clip(c, 0, 1)
        Image.fromarray((c * 255 + 0.5).astype(np.uint8)).save(path + ".jpg", quality=quality)
        # normal map: +x right, +y up (OpenGL), as the Meshy ones
        f = n // npx
        h = s.h.reshape(npx, f, npx, f).mean((1, 3))
        kk = s.k / f
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * kk * bump
        gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * 0.5 * kk * bump
        z = 1 / np.sqrt(gx * gx + gy * gy + 1)
        nm = np.stack([-gx * z, -gy * z, z], -1)
        Image.fromarray(((nm * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(path + "_n.png", optimize=True)
        print(os.path.basename(path), "mean linear", float((np.power(c, 2.2) @ np.array([0.3, 0.5, 0.2])).mean()))


def col(v, cool=0.03):
    return (v * (1 - cool), v, v * (1 + cool))


def panel():
    t = Tile(10.0, 4096, col(0.25), 1)
    LIGHT, MID, DARK, GUN = col(0.66, 0.02), col(0.55, 0.03), col(0.42, 0.05), col(0.33, 0.05)
    bays = [[2.0, 1.5, 0.5, 2.5, 1.5, 0.5, 1.5], [1.5, 0.5, 2.5, 2.0, 0.5, 1.5, 1.5]]
    kinds = [["plain", "inset", "rib", "split", "vent", "rib", "hatch"], ["hatch", "rib", "plain", "inset", "rib", "split", "vent"]]
    g = 0.03
    for s in range(2):
        y = s * 5.0
        t.plate(5.0, y + 4.88, 10.4, 0.2, 0.03, DARK, edge=0.25)      # head beam
        for i in range(10):
            t.bolt(i + 0.5, y + 4.88)
        x = 0.0
        for w, k in zip(bays[s], kinds[s]):
            cx = x + w / 2
            x += w
            if k == "rib":     # a deep dark channel with a slim raised spine, floor to head
                t.plate(cx, y + 2.45, w - g * 2, 4.55, 0.012, GUN, edge=0.25)
                t.plate(cx, y + 2.45, w * 0.46, 4.4, 0.035, DARK, bevel=0.03, cut=0.05, edge=0.4)
                for yy in (0.6, 1.8, 3.0, 4.2):
                    t.plate(cx, y + yy, w * 0.24, 0.36, -0.02, GUN, bevel=0.012, edge=0.2)
                continue
            # dado
            t.plate(cx, y + 0.56, w - g, 0.8, 0.028, DARK, cut=0.08, corners="top", edge=0.35)
            t.plate(cx, y + 0.56, w - 0.36, 0.44, -0.012, None, bevel=0.012, edge=0.12, shade=0.12)
            # main field
            my, mh = y + 2.28, 2.46
            if k == "plain":
                t.plate(cx, my, w - g, mh, 0.034, LIGHT, bevel=0.022, cut=0.16, r=0.01)
                t.plate(cx, my + 0.95, w - 0.5, 0.05, -0.014, GUN, bevel=0.01, edge=0.1)
                for sx in (-1, 1):
                    for sy in (-1, 1):
                        t.bolt(cx + sx * (w / 2 - 0.14), my + sy * (mh / 2 - 0.26))
            elif k == "inset":
                t.plate(cx, my, w - g, mh, 0.034, LIGHT, bevel=0.022, cut=0.16, r=0.01)
                t.plate(cx, my - 0.05, w - 0.5, mh - 0.62, -0.03, MID, bevel=0.03, cut=0.14, corners="diag", edge=0.3, shade=0.2)
                t.plate(cx, my - 0.05, w - 0.8, mh - 0.95, 0.016, None, bevel=0.014, cut=0.1, corners="diag", edge=0.25)
            elif k == "split":
                t.plate(cx, my - 0.68, w - g, mh / 2 - 0.17, 0.034, LIGHT, bevel=0.022, cut=0.14, corners="bottom", r=0.01)
                t.plate(cx - w * 0.17, my + 0.62, w * 0.66 - g, mh / 2 - 0.04, 0.034, MID, bevel=0.022, cut=0.14, corners="diag", r=0.01)
                t.plate(cx + w * 0.335, my + 0.62, w * 0.33 - g, mh / 2 - 0.04, 0.034, LIGHT, bevel=0.022, r=0.01)
                t.plate(cx + w * 0.335, my + 0.62, w * 0.33 - 0.3, mh / 2 - 0.4, -0.022, GUN, bevel=0.018, edge=0.2)
                for i in range(3):
                    t.plate(cx + w * 0.335, my + 0.36 + i * 0.26, w * 0.33 - 0.42, 0.14, 0.018, DARK, bevel=0.012, edge=0.25)
            elif k == "vent":
                t.plate(cx, my, w - g, mh, 0.034, MID, bevel=0.022, cut=0.16, r=0.01)
                t.slots(cx, my - 0.62, w - 0.44, 0.7, 0.12, 0.13, vertical=False)
                t.plate(cx, my + 0.42, w - 0.44, 0.95, 0.014, LIGHT, bevel=0.016, cut=0.1, edge=0.3)
            elif k == "hatch":
                t.plate(cx, my, w - g, mh, 0.034, LIGHT, bevel=0.022, cut=0.16, r=0.01)
                t.plate(cx, my, w - 0.36, mh - 0.42, -0.022, GUN, bevel=0.018, r=0.12, edge=0.2)
                t.plate(cx, my, w - 0.46, mh - 0.52, 0.03, MID, bevel=0.02, r=0.1, edge=0.35)
                t.plate(cx + w / 2 - 0.46, my, 0.1, 0.5, -0.02, GUN, bevel=0.012, r=0.04, edge=0.2)
                t.plate(cx + w / 2 - 0.46, my, 0.035, 0.4, 0.03, LIGHT, bevel=0.012, r=0.015, edge=0.4)
            # frieze under the head beam
            t.plate(cx, y + 4.19, w - g, 1.08, 0.026, MID if k in ("plain", "hatch") else DARK, bevel=0.02, cut=0.12, corners="bottom")
            if k in ("plain", "split"):
                n = max(1, int(w / 0.8))
                for i in range(n):
                    t.plate(cx + (i - (n - 1) / 2) * (w - 0.2) / n, y + 4.19, (w - 0.2) / n - 0.12, 0.62, -0.018, None, bevel=0.016, cut=0.08, edge=0.2, shade=0.18)
            elif k == "vent":
                t.slots(cx, y + 4.19, w - 0.4, 0.5, 0.11, 0.1)
    t.save(OUT + "/space/panel", 2048, seed=11, bump=1.0, quality=88)


def floor():
    t = Tile(4.0, 2048, col(0.20), 2)
    A, B, C = col(0.42, 0.03), col(0.385, 0.04), col(0.34, 0.05)
    # x, y (lower left), w, h, colour, kind
    for x, y, w, h, c, k in [(0, 0, 2, 2, A, "pad"), (2, 0, 1, 2, B, ""), (3, 0, 1, 1, A, "sq"), (3, 1, 1, 1, C, "grip"),
                             (0, 2, 1, 1, C, ""), (1, 2, 2, 1, A, ""), (3, 2, 1, 2, B, "pad"), (0, 3, 1, 1, A, "sq"), (1, 3, 2, 1, B, "pad")]:
        cx, cy = x + w / 2, y + h / 2
        t.plate(cx, cy, w - 0.018, h - 0.018, 0.012, c, bevel=0.012, cut=0.035, r=0.008, edge=0.3)
        for sx in (-1, 1):
            for sy in (-1, 1):
                t.bolt(cx + sx * (w / 2 - 0.09), cy + sy * (h / 2 - 0.09), r=0.014, col=0.16)
        if k == "pad":
            t.plate(cx, cy, w - 0.34, h - 0.34, -0.005, None, bevel=0.008, cut=0.1, edge=0.2, shade=0.12)
        elif k == "sq":
            t.plate(cx, cy, 0.5, 0.5, -0.008, C, bevel=0.01, r=0.05, edge=0.25)
            t.plate(cx, cy, 0.42, 0.42, 0.008, B, bevel=0.01, r=0.04, edge=0.25)
        elif k == "grip":   # broad anti-slip bars: big enough never to crawl
            t.plate(cx, cy, w - 0.24, h - 0.24, -0.006, col(0.26), bevel=0.01, r=0.03, edge=0.15)
            for i in range(6):
                t.plate(cx, cy + (i - 2.5) * 0.12, w - 0.34, 0.07, 0.008, C, bevel=0.014, r=0.03, edge=0.25)
    t.save(OUT + "/space/floor", 1024, seed=21, bump=1.3, quality=90, smudge=0.12, grain=0.035, wear_col=0.62)


def dark():
    t = Tile(2.0, 1024, col(0.20), 3)
    A, B = col(0.36, 0.04), col(0.32, 0.05)
    for x, y, w, h, c in [(0, 0, 1.2, 1, A), (1.2, 0, 0.8, 1, B), (0, 1, 0.8, 1, B), (0.8, 1, 1.2, 1, A)]:
        cx, cy = x + w / 2, y + h / 2
        t.plate(cx, cy, w - 0.016, h - 0.016, 0.01, c, bevel=0.012, cut=0.03, r=0.01, edge=0.35)
        t.plate(cx, cy, w - 0.24, h - 0.24, -0.004, None, bevel=0.01, cut=0.05, edge=0.15)
    t.save(OUT + "/space/dark", 512, seed=31, bump=1.0, smudge=0.08, grain=0.04)


def ceil():
    t = Tile(5.0, 2048, col(0.24), 4)
    M, D = col(0.52, 0.03), col(0.42, 0.04)
    for i in range(4):
        for j in range(4):
            cx, cy = (i + 0.5) * 1.25, (j + 0.5) * 1.25
            k = (i * 3 + j * 2) % 5
            t.plate(cx, cy, 1.21, 1.21, 0.02, M if k else D, bevel=0.02, cut=0.12, edge=0.3)
            if k in (1, 3):
                t.plate(cx, cy, 0.86, 0.86, -0.03, D, bevel=0.03, cut=0.1, edge=0.25, shade=0.2)
            elif k == 0:
                t.slots(cx, cy, 0.9, 0.9, 0.15, 0.17)
    t.save(OUT + "/space/ceil", 1024, seed=41, bump=1.0)


def nebula():
    """Equirectangular dust band and glow, no stars (the sky shader draws those sharply)."""
    W, H = 2048, 1024
    lon = (np.arange(W) + 0.5) / W * 2 * np.pi
    lat = (0.5 - (np.arange(H) + 0.5) / H) * np.pi
    LO, LA = np.meshgrid(lon, lat)
    d = np.stack([np.cos(LA) * np.cos(LO), np.sin(LA), np.cos(LA) * np.sin(LO)], -1)
    n = 128
    vols = [np.random.default_rng(90 + i).standard_normal((n, n, n)).astype(np.float32) for i in range(3)]
    def fbm(p, i, base, octs):
        out = np.zeros(p.shape[:2]); a = 1.0; tot = 0
        for o in range(octs):
            q = (p * base * 2 ** o + 40 + 7.3 * o)
            out += a * ndi.map_coordinates(vols[i], [q[..., 0], q[..., 1], q[..., 2]], order=1 if o > 3 else 3, mode="grid-wrap"); tot += a; a *= 0.55
        return out / tot
    warp = np.stack([fbm(d, i, 1.5, 4) for i in range(3)], -1)
    p = d + warp * 0.35
    axis = np.array([0.35, 0.80, 0.49]); axis /= np.linalg.norm(axis)
    off = d @ axis + 0.12 * warp[..., 0]
    band = np.exp(-(off / 0.20) ** 2)
    f1, f2, f3 = fbm(p, 0, 2.5, 7), fbm(p, 1, 3.5, 7), fbm(p, 2, 2.0, 5)
    s = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
    glow = band * s(f1, -0.5, 0.8)
    dust = s(f2, 0.0, 0.7) * np.exp(-((off - 0.02) / 0.10) ** 2)
    core = np.exp(-(off / 0.09) ** 2) * s(f3, -0.3, 0.7)
    img = glow[..., None] * np.array([0.16, 0.24, 0.50]) * 0.8 + core[..., None] * np.array([0.62, 0.42, 0.36]) * 0.6
    img += (band * s(f3, 0.15, 0.9) * s(f1, 0.0, 0.8))[..., None] * np.array([0.55, 0.14, 0.34]) * 0.55
    img += (s(f3, -0.6, 1.2) * s(f1, -0.9, 1.0) * (1 - band))[..., None] * np.array([0.03, 0.06, 0.13]) * 0.5
    img *= (1 - 0.8 * dust)[..., None]
    img = np.clip(img, 0, 1)
    out = np.power(img, 1 / 2.2) * 255 + np.random.default_rng(1).uniform(-0.8, 0.8, img.shape)   # dither: no banding
    Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(OUT + "/backdrop/nebula.jpg", quality=93)


def hull():
    """Outside plating for ships: long pale plates in rows, 6 m a tile."""
    t = Tile(6.0, 1024, col(0.30), 6)
    A, B, D = col(0.60, 0.01), col(0.54, 0.02), col(0.40, 0.04)
    for j, row in enumerate([[2.4, 1.2, 2.4], [1.5, 3.0, 1.5], [3.0, 0.9, 2.1], [1.8, 1.8, 2.4]]):
        x = 0.0
        for i, w in enumerate(row):
            c = [A, B, A, D][(i * 2 + j) % 4]
            t.plate(x + w / 2, j * 1.5 + 0.75, w - 0.03, 1.47, 0.02, c, bevel=0.02, cut=0.06, edge=0.25)
            if w < 1.6:
                t.plate(x + w / 2, j * 1.5 + 0.75, w - 0.4, 1.0, -0.02, None, bevel=0.02, cut=0.1, edge=0.2, shade=0.15)
            x += w
    t.save(OUT + "/space/hull", 512, seed=61, bump=1.0)


def solar():
    """One solar panel: 6 x 4 dark blue cells with silver lines in a pale frame (uv 0..1)."""
    W, H = 768, 512
    img = np.empty((H, W, 3), np.float32); img[:] = (0.62, 0.64, 0.66)
    r = np.random.default_rng(3)
    y, x = np.mgrid[0:H, 0:W]
    nx, ny, m = 6, 4, 20
    cw, ch = (W - 2 * m) / nx, (H - 2 * m) / ny
    for i in range(nx):
        for j in range(ny):
            u, v = (x - m - i * cw), (y - m - j * ch)
            a = np.minimum(np.minimum(u, cw - u), np.minimum(v, ch - v))
            cutc = np.minimum(np.minimum(u + v, cw - u + v), np.minimum(u + ch - v, cw - u + ch - v))
            k = np.clip(np.minimum(a - 3, cutc - 18), 0, 1)[..., None]
            t = r.uniform(0.8, 1.25)
            c = np.stack([0.12 * t + 0.05 * u / cw, 0.22 * t + 0.08 * v / ch, 0.50 * t + 0.14 * v / ch], -1)
            bus = (np.abs((u % (cw / 3)) - cw / 6) < 1.6)
            c = np.where(bus[..., None], 0.62, c)
            img = img * (1 - k) + c * k
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(OUT + "/space/solar.jpg", quality=92)


if __name__ == "__main__":
    for f in (sys.argv[1:] or ["panel", "floor", "dark", "ceil", "hull", "nebula", "solar"]):
        globals()[f]()
