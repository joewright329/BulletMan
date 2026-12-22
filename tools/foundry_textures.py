#!/usr/bin/env python3
"""Foundry surfaces made in code (graphics swarm, 2026-12-22): oily mill floor, tread plate,
riveted plate, corrugated sheet, worn hazard paint, cinder yard, and calmer copies of the
map's brick and rust. All tile. Contrast is kept low on purpose: fine bright detail crawls.
  python3 tools/foundry_textures.py      (writes assets/textures/steel_mill/*.jpg + *_n.png)"""
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, distance_transform_edt

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/textures/steel_mill/")
N = 1024
R = np.random.default_rng(7)
Y, X = np.mgrid[0:N, 0:N].astype(float)


def noise(px, seed, aniso=(1, 1)):
    """Tiling smooth noise, features about px pixels wide, mean 0, about -1..1."""
    r = np.random.default_rng(seed).standard_normal((N, N))
    g = gaussian_filter(r, (px * aniso[0] / 2.5, px * aniso[1] / 2.5), mode="wrap")
    return np.clip(g / (g.std() * 2.2), -1.4, 1.4)


def fbm(px, seed, n=4):
    s, a, t = 0, 1, 0
    for i in range(n):
        s = s + a * noise(max(px / 2 ** i, 1.2), seed + i)
        t += a
        a *= .55
    return s / t


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tint(v, c):
    return v[..., None] * np.array(c, float)


def mix(a, b, k):
    k = k[..., None] if k.ndim == 2 else k
    return a * (1 - k) + b * k


def save(name, col, h, strength):
    """h in pixels of height; strength scales the slope."""
    col = np.clip(col, 0.01, 1)
    Image.fromarray((col * 255 + .5).astype(np.uint8)).save(D + name + ".jpg", quality=92)
    h = np.asarray(h, float)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2 * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2 * strength
    n = np.stack([-gx, gy, np.ones_like(h)], -1)   # green up, as the other maps' textures
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    im = Image.fromarray(((n * .5 + .5) * 255 + .5).astype(np.uint8)).resize((512, 512), Image.BOX)
    im.save(D + name + "_n.png")
    print('\t"steel_mill/%s": lum %.3f   avg %s' % (name, ((col ** 2.2) @ [.3, .5, .2]).mean(),
          "".join("%02x" % int(v * 255) for v in col.mean((0, 1)))))


def lines(paths, w):
    """Tiling polylines as a soft 0..1 mask."""
    im = Image.new("L", (N, N))
    d = ImageDraw.Draw(im)
    for p in paths:
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line([(x + ox, y + oy) for x, y in p], fill=255, width=w)
    return gaussian_filter(np.asarray(im) / 255., .7, mode="wrap")


def crack(seed, n, steps=40, step=11):
    r = np.random.default_rng(seed)
    out = []
    for _ in range(n):
        p = r.uniform(0, N, 2)
        a = r.uniform(0, 6.28)
        path = [tuple(p)]
        for _ in range(int(r.uniform(.4, 1) * steps)):
            a += r.normal(0, .35)
            p = p + step * np.array([np.cos(a), np.sin(a)])
            path.append(tuple(p))
        out.append(path)
    return out


# --- mill floor: 6 m tile (171 px a metre). Trowelled concrete, 3 m saw cuts, oil.
def mill_floor():
    v = .47 + .035 * fbm(160, 1) + .022 * fbm(26, 9) + .016 * noise(2.2, 20)
    c = tint(v, (1, .995, .975))
    c = mix(c, tint(v, (.93, .98, 1.05)), sm(-.3, .8, fbm(240, 30, 2)))
    oil = sm(.42, .95, fbm(120, 40)) * .55 + sm(.62, 1.0, fbm(46, 44)) * .3
    c = mix(c, tint(v * .5, (1.0, .95, .88)), np.clip(oil, 0, .7))
    pale = sm(.55, 1.05, fbm(90, 50)) * .22
    c = mix(c, tint(v * 1.35, (1, 1, .98)), pale)
    joint = lines([[(0, 256), (N, 256)], [(0, 768), (N, 768)], [(256, 0), (256, N)], [(768, 0), (768, N)]], 3)
    spall = lines([[(0, 256), (N, 256)], [(0, 768), (N, 768)], [(256, 0), (256, N)], [(768, 0), (768, N)]], 9) * sm(.35, .8, noise(18, 60))
    cr = lines(crack(5, 5), 1)
    c *= (1 - .62 * joint - .25 * spall - .4 * cr)[..., None]
    h = 2.0 * noise(3, 21) * .25 + 1.2 * fbm(60, 9) - 4 * joint - 2 * spall - 1.6 * cr
    save("mill_floor", c, h, .35)


# --- tread plate: 2 m tile (512 px a metre): plates 2 x 1 m, lens lugs in alternate directions.
def deck():
    v = .335 + .03 * fbm(200, 100) + .018 * noise(2.5, 104)
    c = tint(v, (.96, 1.0, 1.05))
    s = 32.0
    ix, iy = np.floor(X / s), np.floor(Y / s)
    fx, fy = X - (ix + .5) * s, Y - (iy + .5) * s
    turn = ((ix + iy) % 2) * 2 - 1
    a = (fx + turn * fy) / 1.4142
    b = (fx - turn * fy) / 1.4142
    lug = np.clip(1 - (a / 13.) ** 2 - (b / 3.6) ** 2, 0, 1) ** .5
    worn = sm(-.5, .9, fbm(230, 110, 3))
    c = mix(c, tint(v * 1.38, (.99, 1.0, 1.02)), sm(.1, .8, lug) * (.35 + .45 * worn))
    dirt = np.clip(gaussian_filter((lug > 0).astype(float), 3, mode="wrap") - (lug > 0), 0, 1)
    c *= (1 - .35 * dirt)[..., None]
    rust = sm(.45, 1.0, fbm(70, 120)) * .5
    c = mix(c, tint(v, (1.12, .86, .68)), rust * (1 - lug * .7))
    seam = lines([[(0, 0), (N, 0)], [(0, 512), (N, 512)], [(0, 0), (0, 512)], [(512, 512), (512, N)]], 5)
    c *= (1 - .6 * seam)[..., None]
    lug = lug * (1 - np.clip(gaussian_filter(seam, 4, mode="wrap") * 3, 0, 1))
    save("deck", c, 3.2 * lug - 4 * seam + .5 * fbm(80, 130), .5)


# --- riveted plate: 3 m tile (341 px a metre): 1.5 m plates, welds, rivets, soft streaks.
def plate():
    v = .40 + .045 * fbm(220, 200, 3) + .012 * noise(2.5, 204)
    c = tint(v, (.95, 1.0, 1.05))
    streak = sm(.3, 1.1, noise(16, 210, (14, 1)) * .6 + fbm(150, 212) * .6)
    c = mix(c, tint(v * .72, (1.12, .92, .78)), streak * .55)
    scr = sm(.8, 1.2, noise(3, 220, (1, 22))) * .25
    c = mix(c, tint(v * 1.3, (1, 1, 1)), scr)
    seam = lines([[(0, 4), (N, 4)], [(0, 516), (N, 516)], [(4, 0), (4, 512)], [(516, 512), (516, N)]], 6)
    riv = np.zeros((N, N))
    hal = np.zeros((N, N))
    pts = []
    for k in range(32):
        q = 16 + k * 32
        for off in (-18, 26):
            pts += [(q, (4 + off) % N), (q, 516 + off)]
            pts += [((4 + off) % N, q)] if q < 512 else [(516 + off, q)]
    for (px, py) in pts:
        dx = (X - px + N / 2) % N - N / 2
        dy = (Y - py + N / 2) % N - N / 2
        r2 = dx * dx + dy * dy
        riv = np.maximum(riv, np.clip(1 - r2 / 30., 0, 1) ** .5)
        hal = np.maximum(hal, np.exp(-np.maximum(r2 - 30, 0) / 60.) * (r2 > 26))
    c *= (1 - .5 * seam - .22 * hal)[..., None]
    c = mix(c, tint(v * 1.2, (1, 1, 1)), riv * .5)
    save("plate", c, 4 * riv - 4 * seam + 2.2 * fbm(130, 230, 2), .45)


# --- corrugated sheet: 2 m tile, 8 ribs, sheet laps every 2 m, rust bleeding from the laps.
def corrug():
    p = (X % 128) / 128.
    prof = sm(.08, .26, p) * (1 - sm(.56, .74, p))
    v = .46 + .03 * fbm(260, 300, 3) + .010 * noise(2.5, 304)
    v = v * (.86 + .18 * prof)
    c = tint(v, (.93, 1.0, 1.06))
    lap = np.exp(-((Y - 20) % N) / 7.)
    bleed = np.exp(-((Y - 20) % N) / 260.) * sm(-.1, .9, noise(20, 310, (16, 1)))
    rust = np.clip(bleed * .6 + sm(.6, 1.1, fbm(120, 315)) * .35, 0, .75)
    c = mix(c, tint(v * .8, (1.22, .86, .62)), rust)
    c *= (1 - .45 * lap)[..., None]
    for k in range(8):   # fixing screws in the valleys, just under the lap
        x, y = k * 128 + 116, 52
        r2 = ((X - x + N / 2) % N - N / 2) ** 2 + (Y - y) ** 2
        c *= (1 - .45 * np.exp(-r2 / 40.))[..., None]
    save("corrug", c, 11 * prof - 4 * lap, .42)


# --- hazard paint: 1.2 m tile, 45 degree bars, chipped to steel.
def hazard():
    b = ((X + Y) % 512) / 512.
    yel = sm(.0, .012, b) * (1 - sm(.5, .512, b))
    v = 1 + .05 * fbm(120, 400) + .02 * noise(3, 405)
    c = mix(tint(v * .115, (1, 1, 1)), tint(v, (.80, .56, .10)), yel)
    chip = sm(.52, .66, fbm(46, 410) + .15 * noise(5, 415))
    c = mix(c, tint(v * .30, (1, .98, .95)), chip * .85)
    dirt = sm(.0, 1.0, fbm(180, 420))
    c *= (1 - .35 * dirt)[..., None]
    save("hazard", c, -1.4 * chip, .5)


# --- yard: 6 m tile: rolled cinder and old asphalt with stones.
def yard():
    v = .36 + .045 * fbm(170, 500) + .03 * noise(4, 505) + .02 * noise(1.8, 507)
    c = tint(v, (1.0, .985, .96))
    c = mix(c, tint(v * 1.25, (1.05, .98, .88)), sm(.1, .9, fbm(210, 510)) * .5)
    c = mix(c, tint(v * .6, (.96, 1.0, 1.05)), sm(.35, .95, fbm(130, 520)) * .6)
    st = sm(.75, 1.0, noise(6, 530)) * sm(-.4, .6, fbm(140, 535))
    c = mix(c, tint(v * 1.5, (1, .98, .95)), st * .5)
    cr = lines(crack(9, 8), 2)
    c *= (1 - .45 * cr)[..., None]
    save("yard", c, 2.4 * st + .9 * noise(4, 505) + 1.2 * fbm(60, 540) - 3 * cr, .4)


def calm(src, dst, sat, to, k, contrast, gain):
    a = np.asarray(Image.open(D + src + ".jpg").convert("RGB")) / 255.
    g = a @ [.3, .5, .2]
    a = mix(g[..., None].repeat(3, 2), a, np.full((N, N), sat))
    a = mix(a, tint(g, to), np.full((N, N), k))
    m = a.mean((0, 1))
    a = np.clip((m + (a - m) * contrast) * gain, 0, 1)
    n = Image.open(D + src + "_n.png")
    Image.fromarray((a * 255 + .5).astype(np.uint8)).save(D + dst + ".jpg", quality=92)
    n.save(D + dst + "_n.png")
    print('\t"steel_mill/%s": lum %.3f   avg %s' % (dst, ((a ** 2.2) @ [.3, .5, .2]).mean(),
          "".join("%02x" % int(v * 255) for v in a.mean((0, 1)))))


mill_floor(); deck(); plate(); corrug(); hazard(); yard()
calm("brick", "brick_soot", .5, (1.10, .97, .90), .45, .72, 1.0)
calm("rust", "rust_dull", .5, (1.14, .95, .82), .35, .7, .85)
