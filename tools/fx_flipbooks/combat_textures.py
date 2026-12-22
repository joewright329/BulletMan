"""Bullet holes (with normal maps for real depth), scorch, muzzle flashes and sparks for
the combat effects. Original and free: numpy, scipy and Pillow only.

    python3 tools/fx_flipbooks/combat_textures.py        # writes assets/fx/*.png

hole_<kind>.png / _n.png   bullet holes: stone, metal, wood, cloth, glass (surface_fx.gd)
scorch.png / _n.png        burnt, cratered ground (explosion_fx.gd)
flash_front0..2.png        a muzzle flash from the front; flash_side0..2.png from the side,
                           base at the bottom (gun_fx.gd), all additive
splat0..3.png / _n.png     wet splats, grey, tinted by blood or paint (fx_tex.gd splat)
spray0..1.png              a burst of droplets and torn liquid, for the moment of a body hit
dirt_jets.png              three spikes of earth thrown up by a blast, base at the bottom
"""
import os

import numpy as np
from PIL import Image
from scipy import ndimage as nd

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "fx")
SS = 2   # drawn at twice the size, then shrunk: smooth edges


def fbm(n, cells, seed, octs=5, fall=0.5):
    r = np.random.default_rng(seed)
    t = np.zeros((n, n), np.float32)
    a = 1.0
    for _ in range(octs):
        g = r.random((cells + 3, cells + 3)).astype(np.float32)
        z = nd.zoom(g, n / cells, order=3)
        t += a * (z[:n, :n] - 0.5)
        a *= fall
        cells *= 2
    return t / t.std()


def ring_noise(ang, seed, freqs=(3, 5, 9, 15, 23), fall=0.75):
    r = np.random.default_rng(seed)
    t = np.zeros_like(ang)
    a = 1.0
    for f in freqs:
        t += a * np.sin(ang * f + r.random() * 7)
        a *= fall
    return t / 1.8


def grid(n):
    c = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(c, c)
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(name, rgb, a):
    img = np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])
    # shrink with premultiplied colour, so clear texels don't bleed in
    pm = img.copy()
    pm[..., :3] *= pm[..., 3:]
    h, w = a.shape
    pm = pm.reshape(h // SS, SS, w // SS, SS, 4).mean((1, 3))
    pm[..., :3] /= np.maximum(pm[..., 3:], 1e-3)
    Image.fromarray((np.clip(pm, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))


def save_n(name, h, a, strength):
    gy, gx = np.gradient(h)
    n = h.shape[0]
    nx = -gx * n * 0.5 * strength
    ny = gy * n * 0.5 * strength      # OpenGL: green up
    nz = np.ones_like(nx)
    l = np.sqrt(nx * nx + ny * ny + 1)
    v = np.dstack([nx / l, ny / l, nz / l]) * 0.5 + 0.5
    s = v.shape[0] // SS
    v = v.reshape(s, SS, s, SS, 3).mean((1, 3))
    Image.fromarray((v * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_n.png"))


def grey(v, tint=(1, 1, 1)):
    return np.dstack([v * t for t in tint])


def holes():
    n = 128 * SS
    x, y, r, ang = grid(n)
    # --- stone: a broken crater with a pale fresh-stone chip area, a deep dark core, cracks
    f = fbm(n, 6, 3)
    crater = 0.52 + 0.09 * ring_noise(ang, 5) + 0.03 * f
    core = 0.17 + 0.03 * ring_noise(ang, 8)
    bowl = np.clip(1 - r / crater, 0, 1)
    facets = np.round((np.sin(ang * 5 + f * 0.8) * 0.5 + 0.5) * 3) / 3 * 0.25    # flaked steps
    h = -bowl ** 0.8 * (0.8 + facets) - ss(core, core * 0.4, r) * 1.0
    pale = 0.66 + 0.07 * f + 0.1 * facets
    shade = pale * (1 - 0.8 * ss(core * 1.9, core * 0.7, r))
    # the upper lip is in shade, the lower lip catches light: reads as a hole in any light
    shade *= 1 - 0.38 * bowl * np.clip(-y / np.maximum(r, 0.05), -0.6, 1)
    a = ss(crater, crater - 0.05, r) * 0.95
    dust = 0.35 * np.clip(1 - r / (0.92 + 0.08 * ring_noise(ang, 12)), 0, 1)
    cr = np.zeros_like(r)
    rng = np.random.default_rng(4)
    for k in range(5):
        a0 = k * 2 * np.pi / 5 + rng.uniform(-0.5, 0.5)
        ln = rng.uniform(0.7, 0.95)
        d = np.abs(np.angle(np.exp(1j * (ang - a0 - 0.25 * np.sin(r * 9 + k))))) * r
        cr = np.maximum(cr, ss(0.022 * (1.1 - r / ln), 0.0, d) * (r < ln) * (r > crater * 0.8))
    rgb = grey(shade, (1.0, 0.97, 0.92))
    rgb = np.where((r > crater)[..., None], grey(np.where(cr > 0.1, 0.1, 0.3)), rgb)
    save("hole_stone", rgb, np.maximum(np.maximum(a, dust * (r > crater)), cr * 0.8))
    save_n("hole_stone", h * 0.09, a, 1.0)
    # --- metal: a punched hole with a raised, bright, torn lip and scraped paint
    f = fbm(n, 5, 13)
    core = 0.23 + 0.025 * ring_noise(ang, 21)
    lip = np.exp(-((r - core - 0.07) / 0.06) ** 2)
    dent = np.clip(1 - r / 0.8, 0, 1)
    h = lip * 0.5 - dent * 0.7 - ss(core, core * 0.6, r)
    bare = 0.46 + 0.45 * lip * (0.75 + 0.25 * np.sin(ang * 11 + f)) * np.clip(0.75 + 0.5 * y / np.maximum(r, 0.05), 0.3, 1.2)
    v = np.where(r < core, 0.02, bare)
    edge = 0.5 + 0.07 * ring_noise(ang, 23) + 0.04 * f
    a = np.maximum(ss(edge, edge - 0.08, r), 0.5 * np.clip(1 - r / 0.9, 0, 1))
    v = np.where(r > edge, 0.07, v)
    save("hole_metal", grey(v, (1.0, 0.98, 0.95)), a)
    save_n("hole_metal", h * 0.08, a, 1.0)
    # --- wood: splinters torn along the grain (texture x is along the grain)
    g = nd.gaussian_filter1d(np.random.default_rng(6).random((n, n)), 26, axis=1)
    g = nd.gaussian_filter1d((g - g.mean()) / g.std(), 1.5, axis=0)
    rr = np.hypot(x * 0.62, y * 1.25)
    tear = 0.38 + 0.13 * g
    core = 0.17 + 0.03 * ring_noise(ang, 31)
    a = ss(tear, tear - 0.05, rr)
    v = 0.62 + 0.14 * g
    v = v * (1 - 0.92 * ss(core * 1.5, core * 0.8, r))
    v *= 1 - 0.35 * np.clip(-y * 3, 0, 1) * a
    save("hole_wood", grey(v, (1.0, 0.78, 0.52)), np.maximum(a * 0.95, 0.35 * np.clip(1 - rr / 0.6, 0, 1)))
    save_n("hole_wood", (-np.clip(1 - rr / 0.4, 0, 1) * 0.7 - ss(core, core * 0.5, r) + 0.12 * g * a) * 0.09, a, 1.0)
    # --- cloth: a small round hole, a frayed dark edge, folds pulled in towards it
    f = fbm(n, 8, 15)
    core = 0.2 + 0.05 * ring_noise(ang, 41, (7, 11, 17, 29), 0.9)
    pull = 0.5 + 0.5 * np.sin(ang * 7 + f * 0.3)
    a = np.maximum(ss(core + 0.05, core, r), 0.5 * np.clip(1 - r / 0.85, 0, 1) * (0.35 + 0.65 * pull))
    save("hole_cloth", grey(np.where(r < core + 0.02, 0.03, 0.12), (1, 0.95, 0.9)), a)
    save_n("hole_cloth", (-np.clip(1 - r / 0.9, 0, 1) * (0.6 + 0.4 * pull)) * 0.09, a, 1.0)
    # --- glass: a punched hole, long branching cracks and broken rings between them
    rng = np.random.default_rng(9)
    spokes = np.sort((np.arange(13) + rng.uniform(-0.35, 0.35, 13)) / 13 * 2 * np.pi - np.pi)
    a = np.zeros_like(r)
    for k, a0 in enumerate(spokes):
        ln = rng.uniform(0.55, 1.0)
        bend = rng.uniform(-0.25, 0.25)
        d = np.abs(np.angle(np.exp(1j * (ang - a0 - bend * r)))) * r
        a = np.maximum(a, ss(0.016, 0.004, d) * np.clip(1.25 - r / ln, 0, 1) * (r < ln))
    near = np.min(np.stack([np.abs(np.angle(np.exp(1j * (ang - s)))) for s in spokes]), 0)
    for k, q in enumerate((0.2, 0.34, 0.52)):
        rad = q * (1 - 0.35 * near) + 0.02 * np.sin(ang * 3 + k)
        gate = ss(-0.3, 0.3, ring_noise(ang, 50 + k, (2, 3, 5)))
        a = np.maximum(a, ss(0.014, 0.004, np.abs(r - rad)) * (0.9 - q) * gate)
    crush = ss(0.17, 0.05, r + 0.03 * fbm(n, 14, 44))
    a = np.maximum(a * 0.9, np.maximum(crush * 0.75, 0.12 * np.clip(1 - r / 0.5, 0, 1)))
    v = np.where(r < 0.055, 0.03, 0.93)
    save("hole_glass", grey(v, (0.93, 0.98, 1.0)), np.where(r < 0.055, 1, a))


def scorch():
    n = 512 * SS // 2
    x, y, r, ang = grid(n)
    f = fbm(n, 5, 61)
    g = fbm(n, 22, 62, 4, 0.6)
    # thin rays of soot thrown out from the middle
    m = 720
    rr = np.random.default_rng(63).random(m)
    rays = nd.gaussian_filter1d(rr, 5, mode="wrap") * 0.7 + nd.gaussian_filter1d(rr[::-1], 16, mode="wrap") * 1.1
    rays = (rays - rays.mean()) / rays.std()
    ry = rays[((ang + np.pi) / (2 * np.pi) * m).astype(int) % m]
    reach = 0.66 + 0.1 * ry + 0.09 * f + 0.02 * g
    soot = ss(reach, 0.12, r) ** 0.8
    a = np.clip(soot * (0.98 + 0.1 * g) - 0.02, 0, 0.94)
    a *= ss(1.0, 0.85, r)
    bowl = np.clip(1 - r / (0.33 + 0.02 * f), 0, 1)
    v = 0.045 + 0.02 * g + 0.10 * ss(0.3, 0.02, r + 0.05 * f)   # ashy grey where it burnt hottest
    save("scorch", grey(np.clip(v, 0.015, 1), (1.0, 0.92, 0.84)), a)
    save_n("scorch", -ss(0, 1, bowl) * 0.05 + np.exp(-((r - 0.38) / 0.06) ** 2) * 0.012 + 0.0035 * g * ss(0.7, 0.2, r), a, 1.0)
    # what still glows in the cracks just after the blast
    vein = ss(0.22, 0.0, np.abs(fbm(n, 9, 66, 4))) * ss(0.42, 0.05, r + 0.05 * f)
    e = np.clip(vein + 0.35 * ss(0.22, 0.0, r + 0.04 * f), 0, 1)
    save("scorch_glow", np.dstack([e, e ** 1.9 * 0.55, e ** 4 * 0.25]), np.ones_like(e))


def heat(v):
    """0 = nothing, 1 = white-hot: deep orange to yellow to white."""
    return np.dstack([np.clip(v * 2.6, 0, 1), np.clip(v * 1.75 - 0.12, 0, 1) ** 1.15, np.clip(v * 1.6 - 0.5, 0, 1) ** 1.2])


def flashes():
    n = 256 * SS
    x, y, r, ang = grid(n)
    for s in range(3):
        rng = np.random.default_rng(100 + s)
        f = fbm(n, 5, 110 + s)
        v = np.exp(-(r / 0.15) ** 2) * 1.4 + np.exp(-(r / 0.4) ** 2) * 0.33
        k = 5 + s % 2
        base = rng.uniform(0, 6.28)
        for i in range(k):
            a0 = base + (i + rng.uniform(-0.2, 0.2)) / k * 2 * np.pi
            ln = rng.uniform(0.55, 0.98)
            wd = rng.uniform(0.13, 0.22)
            u = x * np.cos(a0) + y * np.sin(a0)
            w = -x * np.sin(a0) + y * np.cos(a0) + 0.05 * f * np.clip(u, 0, 1)
            t = np.clip(u / ln, 0, 1)
            half = wd * np.sqrt(t + 0.02) * (1 - t) * 1.9 + 1e-3       # petals: narrow, fat, then a point
            pet = np.exp(-(w / half) ** 2) * (u > 0) * (1 - t) ** 0.7
            v = np.maximum(v, pet * (0.95 + 0.12 * f))
        v = np.clip(v * (1 + 0.1 * f), 0, 1) * ss(1.0, 0.8, r)
        save("flash_front%d" % s, heat(v), ss(0.0, 0.3, v))
    # from the side: a few tongues of burning gas fanning out of the muzzle, torn at their tips
    for s in range(3):
        rng = np.random.default_rng(150 + s)
        f = fbm(n, 4, 130 + s, 5, 0.6)
        up = (1 - y) / 2 - 0.03               # 0 at the muzzle, 1 at the tip
        v = np.exp(-(np.hypot(x * 1.1, (up - 0.05) * 2.0) / 0.16) ** 2) * 1.3
        fan = [(0.0, 0.95, 0.2), (-0.42, 0.6, 0.13), (0.45, 0.55, 0.13), (-0.2, 0.74, 0.12), (0.2, 0.7, 0.12)]
        for a0, ln, wd in fan:
            a0 += rng.uniform(-0.09, 0.09)
            ln *= rng.uniform(0.82, 1.05)
            u = x * 0.5 * np.sin(a0) + up * np.cos(a0)
            w = x * 0.5 * np.cos(a0) - up * np.sin(a0) + 0.022 * f * np.clip(u * 2, 0, 1)
            t = np.clip(u / ln, 0, 1)
            half = wd * (t + 0.03) ** 0.6 * (1 - t) ** 0.8 * 1.25 + 1e-3
            v = np.maximum(v, np.exp(-(w / half) ** 2) * (u > 0) * (u < ln) * np.clip(1.15 - 0.8 * t + 0.16 * f * t, 0, 1.2))
        v = np.clip(v, 0, 1) * ss(1.0, 0.85, up) * ss(-0.03, 0.02, up) * ss(1.0, 0.8, np.abs(x))
        save("flash_side%d" % s, heat(v), ss(0.0, 0.3, v))


def liquid(n, blobs, streaks, f, edge=0.0):
    """Height field of drops that melt together: metaballs plus tapering streaks."""
    x, y, _, _ = grid(n)
    h = np.zeros((n, n), np.float32)
    for bx, by, br in blobs:
        h += np.exp(-((x - bx) ** 2 + (y - by) ** 2) / (br * br)) * 1.0
    for a0, r0, r1, w in streaks:
        u = x * np.cos(a0) + y * np.sin(a0)
        v = -x * np.sin(a0) + y * np.cos(a0) + 0.012 * f
        t = np.clip((u - r0) / (r1 - r0), 0, 1)
        half = w * (1 - 0.85 * t) + 0.002
        h += np.exp(-(v / half) ** 2) * (u > r0) * (u < r1) * (1 - 0.3 * t)
    return h


def splats():
    n = 256 * SS
    for s in range(4):
        rng = np.random.default_rng(200 + s)
        f = fbm(n, 7, 210 + s)
        x, y, r, ang = grid(n)
        blobs = [(0, 0, 0.27)]
        for _ in range(9):
            a, d = rng.uniform(0, 6.28), rng.uniform(0.12, 0.3)
            blobs.append((np.cos(a) * d, np.sin(a) * d, rng.uniform(0.07, 0.14)))
        streaks = []
        for _ in range(15):
            a, ln = rng.uniform(0, 6.28), rng.uniform(0.4, 0.85)
            streaks.append((a, 0.12, ln, rng.uniform(0.018, 0.045)))
            blobs.append((np.cos(a) * ln, np.sin(a) * ln, rng.uniform(0.012, 0.04)))      # the bead a streak ends in
        for _ in range(46):
            a, d = rng.uniform(0, 6.28), rng.uniform(0.35, 0.95)
            blobs.append((np.cos(a) * d, np.sin(a) * d, rng.uniform(0.005, 0.02) * (1.3 - d * 0.6)))
        h = liquid(n, blobs, streaks, f) + 0.05 * f * (r < 0.6)
        a = ss(0.34, 0.5, h) * ss(1.0, 0.93, r)
        thick = 1 - np.exp(-np.maximum(h - 0.36, 0) * 1.5)
        v = 0.98 - 0.42 * thick + 0.03 * f          # thin edges bright, thick middle dark
        save("splat%d" % s, grey(np.clip(v, 0, 1)), a)
        dome = nd.gaussian_filter(np.minimum(h, 1.1), 3)
        save_n("splat%d" % s, dome * 0.035 + 0.0025 * f, a, 1.0)


def sprays():
    n = 128 * SS
    for s in range(2):
        rng = np.random.default_rng(300 + s)
        f = fbm(n, 6, 310 + s, 5, 0.65)
        x, y, r, ang = grid(n)
        blobs, streaks = [], []
        for _ in range(70):
            a, d = rng.uniform(0, 6.28), rng.uniform(0.2, 0.95) ** 0.8
            blobs.append((np.cos(a) * d, np.sin(a) * d, rng.uniform(0.012, 0.045) * (1.25 - d * 0.7)))
        for _ in range(16):
            a = rng.uniform(0, 6.28)
            streaks.append((a, 0.03, rng.uniform(0.4, 0.9), rng.uniform(0.02, 0.05)))
        h = liquid(n, blobs, streaks, f)
        torn = ss(0.0, 1.0, 1.05 - r * 1.8 + 0.3 * f) * 0.6       # ragged mist in the middle
        a = np.maximum(ss(0.35, 0.6, h), torn) * ss(1.0, 0.85, r)
        save("spray%d" % s, grey(np.clip(0.85 - 0.25 * ss(0.4, 1.4, h) + 0.08 * f, 0, 1)), a)


def dirt_jets():
    n = 256 * SS
    tiles_c, tiles_a = [], []
    for s in range(3):
        rng = np.random.default_rng(400 + s)
        f = fbm(n, 5, 410 + s, 6, 0.62)
        g = fbm(n, 24, 420 + s, 4, 0.7)
        x, y, _, _ = grid(n)
        t = (1 - y) / 2                                   # 0 at the ground, 1 at the top
        # fingers of soil: rays from a point under the ground, each its own height
        ang = np.arctan2(x, t + 0.55)
        m = 240
        fin = nd.gaussian_filter1d(rng.random(m), 2.2)
        fin = (fin - fin.mean()) / fin.std()
        fi = fin[np.clip(((ang + 0.7) / 1.4 * m).astype(int), 0, m - 1)]
        top = 0.78 * np.exp(-(ang / 0.42) ** 2) + 0.12 * fi * np.exp(-(ang / 0.6) ** 2)
        body = ss(0.03, -0.3, t - top + 0.06 * f + 0.05 * g)
        body *= ss(1.1, 0.25, np.abs(x + 0.03 * f) / (0.2 + 0.75 * t) + 0.1 * g)
        body *= 0.8 + 0.2 * ss(-0.9, 0.7, f + 0.5 * g)
        cl = np.zeros_like(x)
        for _ in range(130):
            a0 = rng.normal(0, 0.2)
            h = rng.uniform(0.25, 0.97)
            cx = np.tan(a0) * (h + 0.55)
            cy = 1 - 2 * h
            r0 = rng.uniform(0.006, 0.022) * (1.3 - 0.6 * h)
            sel = (np.abs(x - cx) < 0.12) & (np.abs(y - cy) < 0.12)
            dx, dy = x[sel] - cx, y[sel] - cy
            u = dx * np.sin(a0) - dy * np.cos(a0)
            w = dx * np.cos(a0) + dy * np.sin(a0)
            cl[sel] = np.maximum(cl[sel], ss(1.0, 0.5, np.hypot(w / r0, u / (r0 * rng.uniform(1.0, 2.6))) + 0.15 * g[sel]))
        a = np.maximum(body * 0.95, cl) * ss(0.0, 0.08, t) * ss(1, 0.9, np.abs(x)) * ss(1.0, 0.95, t)
        v = 0.74 + 0.13 * f + 0.09 * g - 0.18 * ss(0.5, 0.0, t)
        v = np.where(cl > body, 0.5 + 0.08 * g, v)
        tiles_c.append(v)
        tiles_a.append(a)
    save("dirt_jets", grey(np.hstack(tiles_c)), np.hstack(tiles_a))


if __name__ == "__main__":
    holes()
    scorch()
    flashes()
    splats()
    sprays()
    dirt_jets()
