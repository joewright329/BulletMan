#!/usr/bin/env python3
"""Makes the story-prop decals (lighting and story pass, 2026-12-21): tyre tracks,
sled tracks, a boot-print trail, drag marks and an oil stain, as greyscale albedo with
alpha (tinted per map in scripts/art/story_props.gd) plus a normal map for the ones
pressed into the ground. The trails tile along their length, so a long track is a row
of short decals bent round a curve.

    python3 tools/story_decals.py            # writes assets/textures/decals/*.png
"""
import math
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "decals")
RNG = np.random.default_rng(21)


def tile_noise(h, w, cells, seed):
    """Smooth value noise that wraps in both directions."""
    r = np.random.default_rng(seed)
    g = r.random((cells[0], cells[1]))
    ys = np.arange(h) / h * cells[0]
    xs = np.arange(w) / w * cells[1]
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = (ys - y0)[:, None]
    fx = (xs - x0)[None, :]
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % cells[0]
    x1 = (x0 + 1) % cells[1]
    a = g[y0][:, x0]
    b = g[y0][:, x1]
    c = g[y1][:, x0]
    d = g[y1][:, x1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(h, w, base, seed, octaves=4):
    out = np.zeros((h, w))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        out += amp * tile_noise(h, w, (base[0] * 2 ** o, base[1] * 2 ** o), seed + o)
        tot += amp
        amp *= 0.5
    return out / tot


def normal_from_height(hgt, strength):
    gy, gx = np.gradient(hgt)
    n = np.dstack([-gx * strength, gy * strength, np.ones_like(hgt)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(name, shade, alpha, hgt=None, strength=0.0):
    rgb = np.clip(shade * 255, 0, 255).astype(np.uint8)
    a = np.clip(alpha * 255, 0, 255).astype(np.uint8)
    Image.fromarray(np.dstack([rgb, rgb, rgb, a]), "RGBA").save(os.path.join(OUT, name + ".png"))
    if hgt is not None:
        Image.fromarray(normal_from_height(hgt, strength), "RGB").save(os.path.join(OUT, name + "_n.png"))
    print("wrote", name)


def band(x, lo, hi, soft):
    return np.clip((x - lo) / soft, 0, 1) * np.clip((hi - x) / soft, 0, 1)


def tyre_tracks():
    """Two tread bands 2 m apart (a jeep), chevron blocks, sand pushed up at the edges."""
    w, h = 256, 1024          # 2.2 m wide, 8.8 m long
    x = np.arange(w)[None, :] / w * np.ones((h, 1))
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    n = fbm(h, w, (16, 4), 3)
    hgt = np.zeros((h, w))
    alpha = np.zeros((h, w))
    shade = np.full((h, w), 0.55)
    for c in (0.2, 0.8):
        half = 0.1
        u = (x - c) / half                       # -1..1 across the band
        inside = band(x, c - half, c + half, 0.012)
        rim = np.exp(-((np.abs(u) - 1.25) ** 2) / 0.05) * (np.abs(u) > 0.9)
        # chevron tread: blocks every 1/32 of the length, bent into a V
        phase = (y * 32 + np.abs(u) * 0.55) % 1.0
        tread = (phase < 0.45).astype(float) * (np.abs(u) < 0.92)
        groove = 1.0 - tread * 0.9
        hgt += inside * (-0.6 - 0.35 * groove) + rim * 0.45
        alpha += inside * (0.72 + 0.18 * tread) + rim * 0.3
        shade -= inside * (0.18 + 0.14 * groove) - rim * 0.18
    alpha *= 0.75 + 0.5 * n
    hgt += (n - 0.5) * 0.3
    save("tyre_tracks", np.clip(shade, 0, 1), np.clip(alpha, 0, 1), hgt, 6.0)


def sled_tracks():
    """Two runner grooves 0.6 m apart with boot prints between (someone hauling)."""
    w, h = 256, 1024          # 1.2 m wide, 4.8 m long
    x = np.arange(w)[None, :] / w * np.ones((h, 1))
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    n = fbm(h, w, (12, 3), 7)
    hgt = np.zeros((h, w))
    alpha = np.zeros((h, w))
    for c in (0.25, 0.75):
        g = np.exp(-((x - c) ** 2) / 0.00018)
        hgt -= g * 0.9
        alpha += g * 0.95 + np.exp(-((x - c) ** 2) / 0.0012) * 0.25
    # boot prints down the middle, 4 per tile, alternating sides
    for k in range(4):
        cy = (k + 0.5) / 4
        cx = 0.5 + (0.06 if k % 2 else -0.06)
        hgt, alpha = _boot(hgt, alpha, x, y, cx, cy, 0.035, 0.05, 0.6, k % 2 == 1)
    alpha *= 0.7 + 0.5 * n
    save("sled_tracks", np.full((h, w), 0.42), np.clip(alpha, 0, 1), hgt + (n - 0.5) * 0.2, 7.0)


def _boot(hgt, alpha, x, y, cx, cy, rx, ry, depth, right):
    """A boot print: sole and heel, with a few lug lines across it."""
    for oy, sx, sy in ((-0.38, 1.0, 0.58), (0.45, 0.82, 0.36)):   # sole, then heel
        py = cy + oy * ry * 2
        e = ((x - cx) / (rx * sx)) ** 2 + ((y - py) / (ry * sy)) ** 2
        m = np.clip((1.0 - e) * 6.0, 0, 1)
        lugs = 0.75 + 0.25 * (np.sin((y - py) / ry * 26) > 0)
        hgt -= m * depth * lugs
        alpha += m * 0.85
    return hgt, alpha


def footprints():
    """A trail of boot prints, 4 to a tile (0.8 m apart), left and right."""
    w, h = 128, 1024          # 0.4 m wide, 3.2 m long
    x = np.arange(w)[None, :] / w * np.ones((h, 1))
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    hgt = np.zeros((h, w))
    alpha = np.zeros((h, w))
    for k in range(4):
        cx = 0.5 + (0.22 if k % 2 else -0.22)
        hgt, alpha = _boot(hgt, alpha, x, y, cx, (k + 0.5) / 4, 0.13, 0.04, 0.8, k % 2 == 1)
    n = fbm(h, w, (16, 2), 11)
    alpha *= 0.7 + 0.5 * n
    save("footprints", np.full((h, w), 0.4), np.clip(alpha, 0, 1), hgt, 8.0)


def drag_marks():
    """Two broken heel furrows with smears between them: something heavy dragged."""
    w, h = 256, 1024          # 1 m wide, 4 m long
    x = np.arange(w)[None, :] / w * np.ones((h, 1))
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    n = fbm(h, w, (8, 2), 5)
    breaks = fbm(h, w, (24, 1), 9)
    wobble = (fbm(h, 1, (6, 1), 13)[:, 0:1] - 0.5) * 0.08
    hgt = np.zeros((h, w))
    alpha = np.zeros((h, w))
    for c in (0.36, 0.64):
        g = np.exp(-((x - c - wobble) ** 2) / 0.0009) * (breaks > 0.38)
        hgt -= g * 0.7
        alpha += g * 0.9
    streaks = fbm(h, w, (3, 20), 23)   # long thin smears along the pull
    smear = np.exp(-((x - 0.5 - wobble) ** 2) / 0.02) * np.clip((streaks - 0.45) * 4, 0, 1) * (0.25 + 0.3 * n)
    alpha += smear
    save("drag_marks", np.full((h, w), 0.3), np.clip(alpha, 0, 1), hgt, 6.0)


def oil_stain():
    """A dark pool soaked into the ground, with a darker wet core and drip spots."""
    w = h = 512
    yy, xx = np.mgrid[0:h, 0:w] / w - 0.5
    n = fbm(h, w, (4, 4), 17, 5)
    r = np.sqrt(xx ** 2 + yy ** 2) + (n - 0.5) * 0.25
    alpha = np.clip((0.33 - r) * 9, 0, 1) * 0.85
    core = np.clip((0.18 - r) * 10, 0, 1)
    alpha = np.maximum(alpha, core * 0.95)
    for _ in range(14):
        cx, cy = RNG.uniform(-0.42, 0.42, 2)
        rr = RNG.uniform(0.008, 0.03)
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        alpha = np.maximum(alpha, np.clip((rr - d) * 120, 0, 1) * 0.8)
    shade = 0.12 - core * 0.06
    save("oil_stain", np.full((h, w), 1.0) * shade, alpha)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    tyre_tracks()
    sled_tracks()
    footprints()
    drag_marks()
    oil_stain()
