#!/usr/bin/env python3
"""High Roller's own surfaces and slot pictures (graphics swarm, 2026-12-22), drawn by code.
   python3 tools/gen_casino_tex.py    writes into assets/textures/casino/"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "casino")
N = 1024
rng = np.random.default_rng(7)
Y, X = np.mgrid[0:N, 0:N] / N


def noise(sx, sy=None, seed=0):
    r = np.random.default_rng(seed).standard_normal((N, N))
    g = nd.gaussian_filter(r, (sy or sx, sx), mode="wrap")
    return (g - g.mean()) / g.std()


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    return a * (1 - k[..., None]) + np.asarray(b, float) * k[..., None]


def flat(c):
    return np.ones((N, N, 3)) * np.asarray(c, float)


def save(name, rgb, h=None, strength=6.0):
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(f"{OUT}/{name}.jpg", quality=92)
    if h is None:
        h = np.zeros((N, N))
    h = nd.gaussian_filter(h, 0.8, mode="wrap")
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-gx, gy, np.ones((N, N))])   # +y up, as the other maps' normals
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/{name}_n.png")
    lin = (np.clip(rgb, 0, 255) / 255) ** 2.2
    print(name, "mean brightness %.3f" % (lin @ np.array([0.3, 0.5, 0.2])).mean())


def cells(n, off=0.0):
    """Position in each cell of an n x n grid, -0.5..0.5; odd rows shifted by off."""
    v = Y * n
    r = np.floor(v)
    u = X * n + off * (r % 2)
    return u - np.floor(u) - 0.5, v - r - 0.5, np.floor(u) % n, r


def line(d, w, soft=0.006):
    return 1 - ss(w - soft, w + soft, np.abs(d))


# ---- carpet: crimson, an ogee lattice in gold and quiet medallions, about 1.2 m each
def carpet():
    n = 2
    u, v = X * n, Y * n
    wave = 0.25 * np.cos(2 * np.pi * v)
    col = flat((116, 17, 34))
    weave = 0.5 + 0.5 * np.sin(X * 2 * np.pi * 256) * np.sin(Y * 2 * np.pi * 256)
    d1 = np.abs(((u - 0.25 - wave + 0.25) % 1.0) - 0.5)
    d2 = np.abs(((u + 0.25 + wave - 0.25) % 1.0) - 0.5)
    lat = np.minimum(np.abs(0.5 - d1), np.abs(0.5 - d2))
    # inside alternate ogees a darker plum ground
    col = mix(col, (82, 14, 44), 0.55 * ss(-0.2, 0.2, np.cos(2 * np.pi * u) * np.cos(2 * np.pi * v)))
    col = mix(col, (30, 24, 62), 0.85 * line(lat, 0.052))
    col = mix(col, (186, 134, 58), 0.92 * line(lat, 0.017))
    for cx, cy, c1, c2 in [(0, 0, (196, 142, 62), (24, 96, 104)), (0.5, 0.5, (202, 92, 60), (170, 34, 96))]:
        a = ((u - cx + 0.5) % 1.0) - 0.5
        b = ((v - cy + 0.5) % 1.0) - 0.5
        r = np.hypot(a, b)
        t = np.arctan2(b, a)
        petal = 0.15 + 0.065 * np.cos(8 * t)
        col = mix(col, c2, 0.8 * (1 - ss(-0.008, 0.008, r - petal)))
        col = mix(col, c1, 0.85 * line(r - petal, 0.010))
        col = mix(col, c1, 0.85 * line(r - 0.075, 0.009))
        col = mix(col, c1, 0.8 * (1 - ss(0.020, 0.03, r)))
        for k in range(8):   # small buds round it
            w = k * np.pi / 4 + np.pi / 8
            q = np.hypot(a - 0.27 * np.cos(w), (b - 0.27 * np.sin(w)))
            col = mix(col, c1, 0.75 * (1 - ss(0.014, 0.022, q)))
    col *= (0.90 + 0.16 * weave)[..., None] * (1 + 0.035 * noise(40, seed=3))[..., None]
    save("floor_deco", col, weave * 0.35 + 0.02 * noise(2, seed=4), 2.0)


# ---- wall: plum silk with a gold damask, 1.25 m repeat, no seams or tears
def wall():
    col = flat((70, 26, 82))
    pat = np.zeros((N, N))
    for ox, oy in [(0, 0), (0.5, 0.5)]:
        n = 3
        a = ((X * n - ox + 0.5) % 1.0) - 0.5
        b = (((Y * 2 - oy + 0.5) % 1.0) - 0.5) * 1.5
        r = np.hypot(a, b)
        t = np.arctan2(a, -b)
        leaf = 0.34 * (0.62 + 0.38 * np.cos(3 * t)) * (1 + 0.25 * np.cos(t))
        pat = np.maximum(pat, line(r - leaf, 0.018))
        pat = np.maximum(pat, 0.7 * (1 - ss(-0.01, 0.01, r - leaf * 0.6)))
        pat = np.maximum(pat, line(np.hypot(a, b * 0.75) - 0.42 - 0.02 * np.cos(10 * t), 0.012))
        for s in (-1, 1):
            q = np.hypot(a - s * 0.17, b - 0.27)
            pat = np.maximum(pat, line(q - 0.075, 0.014) * (q < 0.2))
    col = mix(col, (150, 92, 96), 0.55 * pat)
    silk = noise(0.8, 60, seed=5)
    col *= (1 + 0.035 * silk + 0.03 * noise(70, seed=6))[..., None]
    save("wall_silk", col, pat * 0.6, 2.0)


# ---- polished brass: brushed, even, warm
def brass():
    col = flat((206, 150, 66))
    b = noise(50, 0.7, seed=8) * 0.6 + noise(12, 0.6, seed=9) * 0.4
    col *= (1 + 0.045 * b + 0.05 * noise(90, seed=10))[..., None]
    col = mix(col, (236, 190, 112), 0.25 * ss(0.6, 2.2, b))
    save("brass", col, 0.10 * b, 1.4)


# ---- lacquer panels, one metre each: oxblood field, raised frame, brass inlay
def lacquer(name, field, frame, inlay, gem, shift=0.0):
    a, b = np.abs(X - 0.5), np.abs((Y + shift) % 1.0 - 0.5)
    e = 0.5 - np.maximum(a, b)
    col = flat(field)
    col = mix(col, frame, 1 - ss(0.10, 0.104, e))
    col = mix(col, inlay, line(e - 0.115, 0.011, 0.003))
    col = mix(col, inlay, 1 - ss(0.018, 0.022, e))
    d = a + b
    col = mix(col, gem, 0.9 * (1 - ss(0.150, 0.154, d)))
    col = mix(col, inlay, line(d - 0.16, 0.009, 0.003))
    col = mix(col, inlay, line(d - 0.07, 0.007, 0.003))
    h = ss(0.10, 0.125, e) * -0.6 + line(e - 0.115, 0.012) * 0.8 + ss(0.17, 0.15, d) * 0.5
    col *= (1 + 0.03 * noise(60, 2, seed=11) + 0.03 * noise(80, seed=12))[..., None]
    save(name, col, h, 5.0)


# ---- vault steel: brushed plates with a bolted joint every metre
def steel():
    col = flat((112, 118, 128))
    b = noise(60, 0.7, seed=13)
    col *= (1 + 0.05 * b + 0.05 * noise(70, seed=14))[..., None]
    a, c = np.abs(((X * 2) % 1) - 0.5), np.abs(((Y * 2) % 1) - 0.5)
    e = 0.5 - np.maximum(a, c)
    col = mix(col, (40, 43, 50), 1 - ss(0.008, 0.016, e))
    h = -(1 - ss(0.006, 0.02, e)) * 1.0
    for px in (0.08, 0.36):
        for _ in (0,):
            q = np.hypot(a - (0.5 - px), c - (0.5 - 0.08))
            col = mix(col, (150, 156, 166), 1 - ss(0.018, 0.023, q))
            col = mix(col, (50, 53, 60), line(q - 0.027, 0.005, 0.003))
            h = np.maximum(h, (1 - ss(0.005, 0.024, q)) * 1.0)
    save("vault_steel", col, h, 5.0)


# ---- brushed stainless for the kitchen, staff lockers and stairs
def stainless():
    b = noise(0.7, 70, seed=15)
    col = flat((150, 156, 160)) * (1 + 0.05 * b + 0.05 * noise(80, seed=16))[..., None]
    save("stainless", col, 0.08 * b, 1.2)


# ---- painted plaster and glazed tiles for the staff side
def service():
    col = flat((186, 172, 142)) * (1 + 0.025 * noise(60, seed=17) + 0.02 * noise(8, seed=18))[..., None]
    save("staff_plaster", col, 0.05 * noise(5, seed=19), 1.5)
    r = np.floor(Y * 8)
    u = X * 4 + 0.5 * (r % 2)
    a, b = np.abs(u - np.floor(u) - 0.5) / 4, np.abs(Y * 8 - r - 0.5) / 8
    e = np.minimum(0.125 - a, 0.0625 - b)
    ident = np.random.default_rng(3).random((8, 4))[r.astype(int) % 8, np.floor(u).astype(int) % 4]
    col = flat((26, 104, 100)) * (0.86 + 0.3 * ident)[..., None]
    col = mix(col, (150, 146, 132), 1 - ss(0.0025, 0.004, e))
    save("staff_tile", col, ss(0.0, 0.012, e), 5.0)


# ---- one ceiling coffer: painted field, gold rosette and rays, gold border
def coffer():
    a, b = X - 0.5, Y - 0.5
    r, t = np.hypot(a, b), np.arctan2(b, a)
    e = 0.5 - np.maximum(np.abs(a), np.abs(b))
    col = flat((122, 24, 40))
    ray = ss(-0.15, 0.15, np.cos(24 * t))
    col = mix(col, (150, 40, 44), 0.6 * ray * ss(0.2, 0.3, r))
    gold = (214, 160, 74)
    for rr, w in [(0.40, 0.006), (0.375, 0.003), (0.235, 0.007), (0.10, 0.006)]:
        col = mix(col, gold, line(r - rr, w, 0.002))
    pet = 0.165 + 0.055 * np.abs(np.cos(6 * t))
    k = (1 - ss(-0.003, 0.003, r - pet)) * ss(0.098, 0.102, r)
    col = mix(col, gold, k * (0.55 + 0.45 * ss(0.1, 0.22, r)))
    col = mix(col, (238, 196, 112), 1 - ss(0.05, 0.055, r))
    for s in (12,):
        q = np.hypot(r - 0.31, ((t * s / (2 * np.pi)) % 1.0 - 0.5) * 2 * np.pi * 0.31 / s)
        col = mix(col, gold, 1 - ss(0.018, 0.022, q))
    corner = np.hypot(np.abs(a) - 0.43, np.abs(b) - 0.43)
    col = mix(col, gold, line(corner - 0.035, 0.007, 0.002))
    col = mix(col, gold, 1 - ss(0.028, 0.032, e))
    h = k * 0.8 + line(r - 0.235, 0.012) + line(r - 0.40, 0.012) + (1 - ss(0.02, 0.036, e))
    col *= (1 + 0.04 * noise(50, seed=20))[..., None]
    save("coffer", col, h, 4.0)


# ---- bundles of notes for the counting room (no print on them)
def cash():
    u, v = X * 6, Y * 12
    a, b = np.abs(u - np.floor(u) - 0.5) / 6, np.abs(v - np.floor(v) - 0.5) / 12
    e = np.minimum(1 / 12 - a, 1 / 24 - b)
    sh = np.random.default_rng(5).random((12, 6))[np.floor(v).astype(int) % 12, np.floor(u).astype(int) % 6]
    col = flat((92, 140, 88)) * (0.75 + 0.45 * sh)[..., None]
    col = mix(col, (150, 184, 136), 0.6 * line(e - 0.012, 0.0022, 0.002))
    col = mix(col, (150, 184, 136), 0.6 * line(np.hypot(a, b) - 0.017, 0.003, 0.002))
    col = mix(col, (224, 208, 160), 1 - ss(0.010, 0.013, a))
    col = mix(col, (20, 34, 22), 1 - ss(0.0015, 0.004, e))
    save("cash", col, ss(0, 0.008, e), 5.0)


# ---- velvet for the stage drapes
def velvet():
    b = noise(1.0, 14, seed=21)
    col = flat((150, 14, 40)) * (1 + 0.07 * b)[..., None]
    save("velvet", col, 0.1 * b, 1.0)


# ---------------------------------------------------------------- slot pictures
S = 512


def shade(im, mask, c1, c2):
    g = np.linspace(0, 1, S)[:, None, None]
    arr = np.asarray(c1, float) * (1 - g) + np.asarray(c2, float) * g
    lay = Image.fromarray(np.broadcast_to(arr, (S, S, 3)).astype(np.uint8))
    rim = mask.filter(ImageFilter.MaxFilter(17))
    im.paste((30, 10, 24, 255), (0, 0), rim)
    im.paste(lay.convert("RGBA"), (0, 0), mask)


def sym(k):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    def m():
        i = Image.new("L", (S, S), 0)
        return i, ImageDraw.Draw(i)
    if k == 0:      # gem
        i, d = m(); d.polygon([(130, 110), (382, 110), (462, 210), (256, 440), (50, 210)], fill=255)
        shade(im, i, (120, 240, 255), (10, 110, 230))
        d = ImageDraw.Draw(im)
        d.polygon([(130, 110), (180, 210), (50, 210)], fill=(170, 246, 255, 255))
        d.polygon([(180, 210), (332, 210), (256, 440)], fill=(50, 170, 250, 255))
        d.polygon([(130, 110), (256, 110), (180, 210)], fill=(230, 255, 255, 255))
        d.polygon([(382, 110), (462, 210), (332, 210)], fill=(20, 130, 230, 255))
    elif k == 1:    # cherries
        d = ImageDraw.Draw(im)
        d.line([(160, 330), (200, 180), (330, 80)], fill=(40, 150, 50, 255), width=22, joint="curve")
        d.line([(350, 340), (340, 200), (330, 80)], fill=(40, 150, 50, 255), width=22, joint="curve")
        i, dd = m(); dd.ellipse([60, 260, 260, 460], fill=255); dd.ellipse([255, 270, 455, 470], fill=255)
        shade(im, i, (255, 90, 90), (190, 0, 30))
        d.ellipse([100, 295, 150, 340], fill=(255, 220, 220, 255)); d.ellipse([295, 305, 345, 350], fill=(255, 220, 220, 255))
        d.polygon([(330, 80), (440, 60), (470, 130), (380, 140)], fill=(70, 200, 70, 255))
    elif k == 2:    # star
        i, d = m()
        p = [(256 + (215 if j % 2 == 0 else 95) * np.sin(j * np.pi / 5), 270 - (215 if j % 2 == 0 else 95) * np.cos(j * np.pi / 5)) for j in range(10)]
        d.polygon(p, fill=255); shade(im, i, (255, 250, 150), (255, 150, 10))
        d = ImageDraw.Draw(im)
        for j in range(0, 10, 2):
            d.polygon([p[j], p[(j + 1) % 10], (256, 270)], fill=(255, 235, 120, 255))
    elif k == 3:    # bell
        i, d = m(); d.pieslice([126, 70, 386, 330], 180, 360, fill=255); d.rectangle([126, 198, 386, 330], fill=255)
        d.polygon([(126, 300), (386, 300), (450, 400), (62, 400)], fill=255); d.ellipse([206, 370, 306, 470], fill=255); d.ellipse([226, 40, 286, 100], fill=255)
        shade(im, i, (255, 236, 130), (226, 130, 10))
        d = ImageDraw.Draw(im); d.rectangle([84, 356, 428, 380], fill=(170, 80, 10, 255)); d.pieslice([160, 110, 250, 330], 180, 270, fill=(255, 250, 210, 255))
    elif k == 4:    # clover
        i, d = m()
        for x, y in [(170, 170), (342, 170), (170, 330), (342, 330)]:
            d.ellipse([x - 92, y - 92, x + 92, y + 92], fill=255)
        d.polygon([(240, 280), (272, 280), (330, 480), (290, 480)], fill=255)
        shade(im, i, (120, 255, 120), (10, 140, 50))
        d = ImageDraw.Draw(im); d.line([(256, 250), (170, 165)], fill=(10, 110, 40, 255), width=10); d.line([(256, 250), (342, 165)], fill=(10, 110, 40, 255), width=10)
        d.line([(256, 250), (170, 335)], fill=(10, 110, 40, 255), width=10); d.line([(256, 250), (342, 335)], fill=(10, 110, 40, 255), width=10)
    elif k == 5:    # crown
        i, d = m(); d.polygon([(60, 150), (160, 260), (256, 90), (352, 260), (452, 150), (410, 400), (102, 400)], fill=255)
        for x, y in [(60, 140), (256, 80), (452, 140)]:
            d.ellipse([x - 32, y - 32, x + 32, y + 32], fill=255)
        shade(im, i, (255, 240, 130), (240, 140, 20))
        d = ImageDraw.Draw(im); d.rectangle([102, 340, 410, 376], fill=(200, 20, 60, 255))
        for x in (160, 256, 352):
            d.ellipse([x - 20, 338, x + 20, 378], fill=(90, 230, 255, 255))
    elif k == 6:    # heart
        i, d = m(); d.ellipse([60, 90, 276, 306], fill=255); d.ellipse([236, 90, 452, 306], fill=255); d.polygon([(78, 250), (434, 250), (256, 460)], fill=255)
        shade(im, i, (255, 120, 190), (225, 0, 90))
        ImageDraw.Draw(im).ellipse([110, 130, 190, 190], fill=(255, 225, 240, 255))
    else:           # coin
        i, d = m(); d.ellipse([56, 56, 456, 456], fill=255); shade(im, i, (255, 240, 140), (230, 140, 10))
        d = ImageDraw.Draw(im); d.ellipse([110, 110, 402, 402], outline=(180, 95, 5, 255), width=18)
        d.polygon([(256, 150), (340, 256), (256, 362), (172, 256)], fill=(190, 100, 5, 255))
    return im


def pictures():
    ims = [sym(k) for k in range(8)]
    at = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for k, s in enumerate(ims):
        at.paste(s.resize((224, 224), Image.LANCZOS), (k % 4 * 256 + 16, k // 4 * 256 + 16))
    arr = np.asarray(at).copy()   # colour bleeds out under the clear parts so edges don't go dark
    clear = arr[..., 3] == 0
    ix = nd.distance_transform_edt(clear, return_distances=False, return_indices=True)
    arr[..., :3] = arr[..., :3][tuple(ix)]
    Image.fromarray(arr).save(f"{OUT}/slot_symbols.png")
    strip = Image.new("RGB", (512, 1280))
    bg = [((90, 10, 60), (40, 0, 40)), ((16, 40, 110), (6, 12, 60)), ((110, 14, 26), (50, 0, 14)), ((10, 80, 80), (4, 30, 50)), ((70, 22, 110), (26, 6, 60))]
    for k, s in enumerate([7, 0, 2, 1, 5]):
        c1, c2 = map(np.asarray, bg[k])
        yy, xx = np.mgrid[0:256, 0:512]
        r = np.hypot((xx - 256) / 256, (yy - 128) / 128)
        t = np.arctan2((yy - 128) * 0.9, xx - 256)
        g = np.clip(1 - r * 0.75, 0, 1)[..., None]
        ray = (0.78 + 0.22 * ss(-0.2, 0.2, np.cos(14 * t)))[..., None]
        cell = (c2 * (1 - g) + c1 * 1.5 * g) * ray
        cell[:5] = cell[-5:] = (214, 160, 74)
        im = Image.fromarray(np.clip(cell, 0, 255).astype(np.uint8)).convert("RGBA")
        q = ims[s].resize((262, 214), Image.LANCZOS)
        im.alpha_composite(q, (125, 21))
        strip.paste(im.convert("RGB"), (0, k * 256))
    strip.save(f"{OUT}/reel_strip.png")
    # the slot cabinet in other colours: only its red paint changes
    src = Image.open(os.path.join(OUT, "..", "..", "models", "casino", "slot_0.webp")).convert("RGB")
    a = np.asarray(src).astype(float)
    red = ss(1.6, 2.4, a[..., 0] / np.maximum(np.maximum(a[..., 1], a[..., 2]), 6)) * ss(12, 40, a[..., 0])
    red *= ss(0.55, 0.45, a[..., 1] / np.maximum(a[..., 0], 1))
    lum = a[..., 0] / 120.0
    for nm, c in {"red": (176, 14, 30), "blue": (22, 52, 170), "violet": (104, 24, 150), "teal": (8, 112, 116), "black": (34, 32, 42)}.items():
        o = mix(np.minimum(a * 1.25, 255), (0, 0, 0), red) + (np.asarray(c, float) * np.minimum(lum, 1.3)[..., None]) * red[..., None]
        Image.fromarray(np.clip(o, 0, 255).astype(np.uint8)).save(f"{OUT}/slot_{nm}.jpg", quality=92)


carpet(); wall(); brass()
lacquer("lacquer_red", (104, 14, 24), (52, 12, 16), (206, 152, 70), (24, 16, 22))
lacquer("lacquer_black", (30, 26, 36), (16, 14, 20), (206, 152, 70), (110, 16, 40))
lacquer("lacquer_rail", (104, 14, 24), (52, 12, 16), (206, 152, 70), (24, 16, 22), 0.5)   # for rails half a metre off the grid
cash(); steel(); stainless(); service(); coffer(); velvet(); pictures()
