#!/usr/bin/env python3
"""Draws Server Farm's own textures (graphics swarm wave 2, 2026-12-22): server cabinet fronts,
raised floor, wall panels, tread plate, ceiling, yard concrete, worn hazard paint.
Everything is drawn from code (numpy + PIL), nothing downloaded.
    python3 tools/tex_data_centre.py [rack floor wall deck steel plate ceil yard hazard]
Writes assets/textures/data_centre/dc_*.jpg / _n.png (and dc_rack_led.png)."""
import sys, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, distance_transform_edt
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/textures/data_centre")
R = np.random.default_rng(7)


def noise(n, cells, seed=0, octaves=4, aspect=1.0):
    """Tiling smooth noise 0..1, n x n, `cells` blobs across (aspect stretches it downwards)."""
    r = np.random.default_rng(seed)
    out = np.zeros((n, n), np.float32); amp = 1.0; tot = 0.0
    for o in range(octaves):
        cx = max(1, int(cells * 2 ** o)); cy = max(1, int(cells * 2 ** o / aspect))
        g = r.random((cy, cx)).astype(np.float32)
        ys = np.arange(n) * cy / n; xs = np.arange(n) * cx / n
        y0 = ys.astype(int); x0 = xs.astype(int); fy = ys - y0; fx = xs - x0
        fy = (fy * fy * (3 - 2 * fy))[:, None]; fx = (fx * fx * (3 - 2 * fx))[None]
        y1 = (y0 + 1) % cy; x1 = (x0 + 1) % cx
        a = g[y0][:, x0] * (1 - fx) + g[y0][:, x1] * fx
        b = g[y1][:, x0] * (1 - fx) + g[y1][:, x1] * fx
        out += amp * (a * (1 - fy) + b * fy); tot += amp; amp *= 0.5
    return out / tot


def normal(h, strength):
    """Height (in pixels) to a normal map; h tiles."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    z = np.ones_like(h); l = np.sqrt(dx * dx + dy * dy + 1)
    n = np.stack([-dx / l, dy / l, z / l], -1)   # green up
    return ((n * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)


def save(name, col, h, strength, q=90, nsize=None):
    col = np.clip(col, 0, 255).astype(np.uint8)
    Image.fromarray(col).save(f"{OUT}/{name}.jpg", quality=q)
    if nsize and nsize != h.shape[0]:
        f = h.shape[0] // nsize
        h = h.reshape(nsize, f, -1, f).mean((1, 3)) / f
    Image.fromarray(normal(h, strength)).save(f"{OUT}/{name}_n.png", optimize=True)
    lin = ((col / 255.0) ** 2.2) @ np.array([0.3, 0.5, 0.2])
    print(name, col.shape, "tex_mean %.3f" % lin.mean())


def speck(n, seed, sigma=0.7):
    g = gaussian_filter(np.random.default_rng(seed).standard_normal((n, n)).astype(np.float32), sigma, mode="wrap")
    return g / g.std()


def scratches(n, count, seed, length=(40, 300), width=1, blur=0.6):
    """Tiling thin marks, 0..1."""
    r = np.random.default_rng(seed)
    im = Image.new("L", (n, n), 0); d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random(2) * n; a = r.random() * math.tau; l = r.uniform(*length); b = r.uniform(-0.5, 0.5)
        pts = []
        for k in range(9):
            t = k / 8; aa = a + b * t
            pts.append((x + math.cos(aa) * l * t, y + math.sin(aa) * l * t))
        v = int(r.uniform(60, 230))
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                d.line([(px + ox, py + oy) for px, py in pts], fill=v, width=width)
    return gaussian_filter(np.asarray(im, np.float32) / 255, blur, mode="wrap")


# ------------------------------------------------------------------ cabinets
BW, BH, NB = 1024, 4096, 8      # one cabinet front, drawn at twice the final size
U = BH / 48.0


class Bay:
    def __init__(s, seed):
        s.r = np.random.default_rng(seed)
        s.c = Image.new("RGB", (BW, BH), (16, 18, 21)); s.h = Image.new("F", (BW, BH), 0.0)
        s.l = Image.new("RGB", (BW, BH), (0, 0, 0)); s.i = Image.new("L", (BW, BH), 128)
        s.dc, s.dh, s.dl, s.di = [ImageDraw.Draw(x) for x in (s.c, s.h, s.l, s.i)]

    def rect(s, x, y, w, h, col, z, rad=0):
        b = [x, y, x + w - 1, y + h - 1]
        col = tuple(int(v) for v in col)
        if rad:
            s.dc.rounded_rectangle(b, rad, fill=col); s.dh.rounded_rectangle(b, rad, fill=float(z))
        else:
            s.dc.rectangle(b, fill=col); s.dh.rectangle(b, fill=float(z))

    def led(s, x, y, col, idv=None, w=12, h=10):
        idv = s.r.random() if idv is None else idv
        s.rect(x, y, w, h, [40 + v * 0.45 for v in col], s.top(x, y) + 2)
        s.dl.rectangle([x, y, x + w - 1, y + h - 1], fill=tuple(col))
        s.di.rectangle([x - 14, y - 14, x + w + 13, y + h + 13], fill=int(idv * 255))

    def top(s, x, y):
        return s.h.getpixel((int(np.clip(x, 0, BW - 1)), int(np.clip(y, 0, BH - 1))))

    def vents(s, x, y, w, h, px=16, py=16, r=5, col=(9, 10, 11)):
        z = s.top(x, y); k = 0; yy = y + py / 2
        while yy < y + h - r:
            xx = x + px / 2 + (px / 2 if k % 2 else 0)
            while xx < x + w - r:
                s.dc.ellipse([xx - r, yy - r, xx + r, yy + r], fill=col); s.dh.ellipse([xx - r, yy - r, xx + r, yy + r], fill=z - 7)
                xx += px
            yy += py * 0.87; k += 1

    def slots(s, x, y, w, h, n, horiz=True, col=(8, 9, 10)):
        z = s.top(x, y)
        for k in range(n):
            if horiz:
                t = h / n; b = [x, y + k * t + t * 0.25, x + w, y + k * t + t * 0.72]
            else:
                t = w / n; b = [x + k * t + t * 0.25, y, x + k * t + t * 0.72, y + h]
            s.dc.rectangle(b, fill=col); s.dh.rectangle(b, fill=z - 8)

    def screw(s, x, y, r=7):
        z = s.top(x, y)
        s.dc.ellipse([x - r, y - r, x + r, y + r], fill=(120, 124, 128)); s.dh.ellipse([x - r, y - r, x + r, y + r], fill=z + 3)
        s.dc.line([x - r + 2, y - 2, x + r - 2, y + 2], fill=(40, 42, 44), width=2)

    # --- things that go in a cabinet; x0..x1 is the 19 inch opening
    X0, X1 = 74, 950
    GREEN, AMBER, BLUE, CYAN, RED = (70, 255, 110), (255, 160, 40), (70, 140, 255), (90, 230, 255), (255, 50, 35)

    def body(s, y, n, base, z=26):
        s.rect(s.X0, y + 3, s.X1 - s.X0, n * U - 6, base, z, 4)
        for x in (s.X0 + 4, s.X1 - 42):    # ears with pull handles
            s.rect(x, y + 6, 38, n * U - 12, [v * 1.25 for v in base], z + 6, 5)
            s.screw(x + 19, y + 20); s.screw(x + 19, y + n * U - 20)
            if n > 1:
                s.rect(x + 9, y + U * 0.5, 20, (n - 1) * U, (150, 154, 160), z + 24, 9)

    def server1(s, y):
        b = s.pick([(74, 78, 84), (52, 55, 60), (120, 125, 131), (62, 68, 78)])
        s.body(y, 1, b)
        x = s.X0 + 52
        for k in range(8):                       # small drives
            s.rect(x + k * 44, y + 12, 40, U - 24, (30, 32, 35), 20, 3)
            s.rect(x + k * 44 + 4, y + 16, 9, U - 32, (140, 144, 150) if s.r.random() < 0.8 else (190, 110, 40), 30, 2)
            s.led(x + k * 44 + 24, y + U - 30, s.GREEN if s.r.random() < 0.85 else s.AMBER, s.r.random() * 0.65, 9, 9)
        s.vents(x + 368, y + 12, 330, U - 24)
        s.led(s.X1 - 76, y + 18, s.BLUE, 0.9, 14, 12); s.led(s.X1 - 76, y + 46, s.GREEN, 0.8, 14, 12)

    def server2(s, y):
        b = s.pick([(58, 61, 66), (96, 101, 108), (44, 46, 50)])
        s.body(y, 2, b)
        w = (s.X1 - s.X0 - 104) / 4.0; h = (2 * U - 18) / 3.0
        for r_ in range(3):
            for k in range(4):
                x = s.X0 + 52 + k * w; yy = y + 9 + r_ * h
                s.rect(x + 2, yy + 2, w - 4, h - 4, (38, 40, 44), 22, 4)
                s.vents(x + 46, yy + 6, w - 82, h - 12, 13, 13, 4)
                s.rect(x + 8, yy + 7, 28, h - 14, (152, 157, 163), 36, 4)
                s.led(x + w - 24, yy + 9, s.GREEN if s.r.random() < 0.9 else s.AMBER, s.r.random() * 0.65, 11, 9)
                s.led(x + w - 24, yy + h - 20, s.BLUE, 0.85, 11, 8)

    def switch(s, y, cables=True):
        s.body(y, 1, (40, 46, 54)); ends = []
        for r_ in range(2):
            for k in range(24):
                x = s.X0 + 54 + k * 29 + (k // 6) * 10; yy = y + 14 + r_ * 32
                s.rect(x, yy, 24, 22, (12, 13, 14), 16, 2)
                s.led(x + 7, yy - 7, s.GREEN if s.r.random() < 0.75 else s.AMBER, s.r.random() * 0.6, 9, 6)
                if cables and s.r.random() < 0.62:
                    ends.append((x + 12, yy + 11))
        s.led(s.X1 - 74, y + 20, s.CYAN, 0.9, 16, 12); s.led(s.X1 - 74, y + 48, s.GREEN, 0.8, 16, 12)
        return ends

    def blades(s, y, n=8):
        s.body(y, n, (60, 63, 68), 18)
        w = (s.X1 - s.X0 - 100) / 8.0; h = (n - 1.4) * U
        for k in range(8):
            x = s.X0 + 50 + k * w
            if s.r.random() < 0.1:
                s.rect(x + 3, y + 10, w - 6, h - 6, (26, 28, 30), 12, 4); s.vents(x + 12, y + 22, w - 26, h - 34, 18, 18, 5); continue
            s.rect(x + 3, y + 10, w - 6, h - 6, s.pick([(88, 93, 100), (80, 85, 92), (96, 101, 108)]), 34, 6)
            s.vents(x + 16, y + 0.9 * U, w - 34, h * 0.42)
            s.rect(x + 22, y + h * 0.62, w - 46, h * 0.24, (22, 24, 26), 26, 5)
            s.rect(x + 30, y + h * 0.65, w - 62, h * 0.18, (165, 170, 176), 50, 8)
            s.led(x + 22, y + 26, s.GREEN, s.r.random() * 0.6, 16, 14); s.led(x + 50, y + 26, s.BLUE, 0.9, 16, 14)
            s.led(x + 22, y + h - 34, s.GREEN if s.r.random() < 0.8 else s.AMBER, s.r.random() * 0.6, 20, 10)
        for k in range(5):
            x = s.X0 + 56 + k * 152
            s.rect(x, y + (n - 1.25) * U, 140, 1.05 * U, (30, 32, 35), 24, 4); s.slots(x + 8, y + (n - 1.18) * U, 124, 0.9 * U, 5)

    def blank(s, y, n):
        b = s.pick([(34, 36, 39), (44, 47, 50)])
        s.rect(s.X0, y + 3, s.X1 - s.X0, n * U - 6, b, 22, 3)
        for x in (s.X0 + 22, s.X1 - 22):
            s.screw(x, y + 22); s.screw(x, y + n * U - 22)
        if s.r.random() < 0.6:
            s.slots(s.X0 + 100, y + 18, s.X1 - s.X0 - 200, n * U - 36, max(2, int(n * 3)))

    def power(s, y, n=3):
        s.body(y, n, (48, 50, 54))
        s.vents(s.X0 + 60, y + 16, 420, n * U - 32, 22, 22, 7)
        s.rect(s.X0 + 520, y + 26, 210, n * U - 52, (18, 22, 26), 18, 6)
        for k in range(9):     # a little bar read-out
            v = s.r.uniform(0.2, 0.9) * (n * U - 90)
            s.dl.rectangle([s.X0 + 536 + k * 20, y + n * U - 44 - v, s.X0 + 548 + k * 20, y + n * U - 44], fill=(40, 120, 150))
        for k in range(3):
            s.led(s.X0 + 756, y + 30 + k * 40, [s.GREEN, s.AMBER, s.GREEN][k], 0.8, 22, 18)

    def tidy(s, y):      # cable manager: a comb of fingers
        s.rect(s.X0, y + 2, s.X1 - s.X0, U - 4, (24, 26, 28), 14, 3)
        for k in range(20):
            s.rect(s.X0 + 14 + k * 43, y + 6, 22, U - 12, (52, 55, 60), 34, 6)

    def pick(s, a):
        return a[s.r.integers(len(a))]

    def cable(s, pts, col, w=13, z=70):
        """A round cable through the points (smoothed)."""
        p = np.array(pts, float); t = np.linspace(0, len(p) - 1, 60)
        k = np.clip(t.astype(int), 0, len(p) - 2); f = (t - k)[:, None]; f = f * f * (3 - 2 * f)
        q = p[k] * (1 - f) + p[k + 1] * f
        for ww, m, zz in ((w + 6, 0.25, z - 26), (w, 0.72, z - 6), (w * 0.62, 1.0, z), (w * 0.24, 1.35, z + 2)):
            pp = [tuple(v) for v in q]
            s.dc.line(pp, fill=tuple(int(min(255, v * m)) for v in col), width=max(1, int(ww)), joint="curve")
            s.dh.line(pp, fill=float(zz), width=max(1, int(ww)), joint="curve")
        s.dl.line([tuple(v) for v in q], fill=(0, 0, 0), width=int(w))

    def loom(s, ends, y, cols, side=None):
        for k, (x, yy) in enumerate(ends):
            left = (x < BW / 2) if side is None else side
            tx = (30 + s.r.random() * 34) if left else (BW - 64 + s.r.random() * 34)
            col = cols[s.r.integers(len(cols))]
            drop = s.r.uniform(30, 150)
            s.cable([(x, yy), (x + (tx - x) * 0.25, yy + drop), (tx, yy + drop + 90), (tx + s.r.uniform(-6, 6), yy + s.r.uniform(700, 1500))], col, 11)

    def fill(s, plan):
        """plan: list of (kind, units); returns switch cable ends."""
        y = 8.0; todo = []
        for kind, n in plan:
            if y + n * U > BH - 6: break
            if kind == "s1": s.server1(y)
            elif kind == "s2": s.server2(y)
            elif kind == "sw": todo.append((y, s.switch(y)))
            elif kind == "swn": s.switch(y, False)
            elif kind == "bl": s.blades(y, n)
            elif kind == "pw": s.power(y, n)
            elif kind == "td": s.tidy(y)
            elif kind == "gap": pass
            else: s.blank(y, n)
            y += n * U
        return todo

    def rails(s):
        for x in (18, BW - 70):
            s.rect(x, 0, 52, BH, (40, 43, 47), 10)
            for k in range(48 * 2):
                s.rect(x + 18, k * U / 2 + 14, 15, 15, (8, 8, 9), 2)

    def door_mesh(s):
        """A perforated door over what's behind."""
        a = np.asarray(s.c, np.float32) * 0.42; h = np.full((BH, BW), 60, np.float32)
        l = np.asarray(s.l, np.float32) * 0.75
        yy, xx = np.mgrid[0:BH, 0:BW]; P = 20.0
        row = np.floor(yy / (P * 0.87)); cx = (xx + (row % 2) * P / 2) % P - P / 2; cy = yy % (P * 0.87) - P * 0.435
        d = np.sqrt(cx * cx + cy * cy); hole = np.clip((7.6 - d) / 1.5, 0, 1)
        frame = np.zeros_like(hole)
        for b in ((0, 0, 64, BH), (BW - 64, 0, BW, BH), (0, 0, BW, 70), (0, BH - 70, BW, BH), (BW // 2 - 26, 0, BW // 2 + 26, BH), (0, BH // 2 - 30, BW, BH // 2 + 30)):
            frame[b[1]:b[3], b[0]:b[2]] = 1
        solid = np.maximum(1 - hole, frame)[..., None]
        steel = np.array([66, 71, 78], np.float32)
        s.c = Image.fromarray(np.clip(a * (1 - solid) + steel * solid * (1 + 0.25 * frame[..., None]), 0, 255).astype(np.uint8))
        s.l = Image.fromarray(np.clip(l * (1 - solid), 0, 255).astype(np.uint8))
        h = h - 20 * hole * (1 - frame) + 14 * frame
        s.h = Image.fromarray(h); s.dc, s.dh, s.dl = [ImageDraw.Draw(x) for x in (s.c, s.h, s.l)]

    def door_solid(s):
        s.rect(0, 0, BW, BH, (70, 76, 84), 50); s.rect(0, 0, BW, BH, (52, 57, 63), 46)
        s.rect(26, 26, BW - 52, BH - 52, (84, 91, 100), 62, 18)
        for y0, n in ((190, 13), (BH - 1100, 16)):
            s.rect(110, y0 - 24, BW - 220, n * 52 + 48, (66, 72, 79), 52, 14)
            for k in range(n):
                s.rect(140, y0 + k * 52, BW - 280, 30, (12, 13, 15), 30, 10)
                s.rect(140, y0 + k * 52 - 10, BW - 280, 18, (112, 120, 130), 74, 8)
        s.rect(250, 1240, BW - 500, 560, (30, 33, 37), 44, 20)
        s.rect(276, 1266, BW - 552, 330, (10, 16, 20), 38, 8)
        for k in range(15):
            v = 40 + 200 * abs(math.sin(k * 0.9) * math.cos(k * 0.37))
            s.dl.rectangle([296 + k * 29, 1576 - v, 314 + k * 29, 1576], fill=(40, 150, 190))
        for k in range(5):
            s.led(296 + k * 88, 1660, [s.GREEN, s.GREEN, s.AMBER, s.GREEN, s.CYAN][k], 0.75 + 0.04 * k, 46, 26)
        for y in (90, BH - 90):
            for x in (70, BW - 70): s.screw(x, y, 12)


def bay(k):
    b = Bay(100 + k); b.rails()
    warm = [(235, 150, 40), (240, 200, 60)]; cool = [(50, 120, 220), (60, 190, 220), (210, 215, 220)]
    mix = [("sw", 1), ("td", 1), ("sw", 1), ("bk", 1)]
    s1 = [("s1", 1)]; s2 = [("s2", 2)]
    if k == 0:       # perforated door, busy inside
        b.fill(s1 * 6 + s2 * 5 + mix[:1] + s1 * 8 + s2 * 6 + [("bk", 2)] + s1 * 8 + [("pw", 3)]); b.door_mesh()
    elif k == 1:     # solid door, louvres, read-out
        b.door_solid()
    elif k == 2:     # open: 1U servers
        t = b.fill([("sw", 1), ("td", 1)] + s1 * 9 + [("bk", 1)] + s1 * 10 + s2 * 3 + [("bk", 2)] + s1 * 8 + s2 * 3 + [("pw", 3)])
        for y, e in t: b.loom(e, y, cool)
    elif k == 3:     # open: disk shelves
        t = b.fill([("swn", 1), ("bk", 1)] + s2 * 9 + [("bk", 1)] + s1 * 2 + s2 * 9 + [("bk", 2), ("pw", 3), ("bk", 2)])
    elif k == 4:     # open: network cabinet, cable looms
        t = b.fill([("sw", 1), ("td", 1), ("sw", 1), ("td", 1), ("sw", 1), ("td", 1), ("bk", 2), ("sw", 1), ("td", 1), ("sw", 1), ("td", 1)]
                   + s1 * 4 + [("bk", 3)] + s2 * 3 + [("sw", 1), ("td", 1), ("sw", 1), ("bk", 2)] + s2 * 3 + s1 * 5 + [("bk", 2), ("pw", 3)])
        for y, e in t: b.loom(e, y, warm + cool)
    elif k == 5:     # blade chassis
        t = b.fill([("swn", 1), ("bl", 9), ("bk", 1), ("bl", 9), ("sw", 1), ("td", 1), ("bl", 9), ("bk", 1), ("bl", 9), ("pw", 3), ("bk", 3)])
        for y, e in t: b.loom(e, y, [(60, 190, 220), (50, 120, 220)])
    elif k == 6:     # perforated door, blades and disks inside
        b.fill([("bl", 9)] + s2 * 4 + [("swn", 1), ("bk", 1)] + s2 * 4 + [("bl", 9)] + s1 * 7 + [("pw", 3)]); b.door_mesh()
    else:            # half empty, spare units out, power leads hanging
        t = b.fill(s1 * 3 + [("sw", 1), ("gap", 3)] + s2 * 2 + s1 * 4 + [("gap", 5)] + s1 * 3 + [("bk", 1)] + s2 * 4 + [("gap", 3)] + s1 * 5 + [("pw", 3), ("pw", 3)])
        for y, e in t: b.loom(e, y, warm)
        for j in range(9):
            x = 200 + b.r.random() * 620; y = b.pick([1150, 2130]) + b.r.random() * 40
            b.cable([(x, y - 300), (x + b.r.uniform(-60, 60), y - 40), (x + b.r.uniform(-140, 140), y + 60), (30 + 960 * (j % 2), y + 260)], b.pick(warm + [(40, 42, 46)]), 15)
    c = np.asarray(b.c, np.float32); h = np.asarray(b.h, np.float32); l = np.asarray(b.l, np.float32)
    # light in crevices: darker where the surroundings stand higher
    occ = np.clip(gaussian_filter(h, 22) - h, 0, 60) / 60; c = c * (1 - 0.75 * occ)[..., None]
    lum = 1 + 0.10 * np.clip((h - np.roll(gaussian_filter(h, 3), 3, 0)) / 12, -1, 1)
    c *= lum[..., None]
    dust = gaussian_filter(np.random.default_rng(k).standard_normal((BH // 4, BW // 4)), 9).repeat(4, 0).repeat(4, 1); dust /= dust.std()
    c = c * (1 + 0.05 * dust)[..., None] + (np.random.default_rng(k + 50).standard_normal((BH, BW)) * 2.2)[..., None]
    low = np.clip((np.arange(BH) / BH - 0.82) / 0.18, 0, 1)[:, None, None]; c = c * (1 - 0.25 * low) + np.array([60, 54, 46]) * 0.12 * low
    half = lambda a: a.reshape(BH // 2, 2, BW // 2, 2, -1).mean((1, 3))
    idm = np.asarray(b.i, np.float32)[..., None]
    q = lambda a: half(a).reshape(BH // 4, 2, BW // 4, 2, -1).mean((1, 3))
    lg = np.stack([gaussian_filter(l[..., i], 1.5) for i in range(3)], -1)
    return half(c), half(gaussian_filter(h, 1.2)[..., None])[..., 0] / 2, q(lg) * 1.35, np.asarray(b.i)[2::4, 2::4]


def rack():
    parts = [bay(k) for k in range(NB)]
    save("dc_rack", np.concatenate([p[0] for p in parts], 1), np.concatenate([p[1] for p in parts], 1), 0.35, 91)
    led = np.concatenate([np.concatenate([p[2], p[3][..., None].astype(np.float32)], -1) for p in parts], 1)
    Image.fromarray(np.clip(led, 0, 255).astype(np.uint8)).save(f"{OUT}/dc_rack_led.png", optimize=True)


# ------------------------------------------------------------------ surfaces
def floor():
    n = 2048; T = 8; s = n // T        # 8 x 8 raised floor tiles of 60 cm
    r = np.random.default_rng(3)
    base = np.zeros((n, n, 3), np.float32); h = np.zeros((n, n), np.float32)
    yy, xx = np.mgrid[0:s, 0:s]; e = np.minimum(np.minimum(xx, s - 1 - xx), np.minimum(yy, s - 1 - yy)).astype(np.float32)
    sp = speck(n, 5, 0.9)
    kinds = np.zeros((T, T), int)
    for (a, b) in ((1, 1), (1, 2), (4, 5), (6, 1), (5, 5)): kinds[a, b] = 1      # vent tiles
    kinds[2, 6] = 2; kinds[7, 3] = 2                                             # plain steel replacements
    for i in range(T):
        for j in range(T):
            tone = 1 + r.normal(0, 0.055); c = np.array([139, 145, 150], np.float32) * tone * np.array([1, 1 + r.normal(0, .008), 1 + r.normal(0, .014)])
            hh = np.zeros((s, s), np.float32) + r.normal(0, 0.25)
            col = np.ones((s, s, 3), np.float32) * c
            if kinds[i, j] == 1:
                col[:] = np.array([92, 97, 102]) * tone
                m = 22; pit = 15.2
                gx = np.abs(((xx - m) % pit) / pit - .5) * 2; gy = np.abs(((yy - m) % (pit * 2)) / (pit * 2) - .5) * 2
                inside = (e > m)
                hole = np.clip((0.62 - gx) * 6, 0, 1) * np.clip((0.86 - gy) * 9, 0, 1) * inside
                col *= (1 - 0.88 * hole)[..., None]; hh -= 6 * hole
                rib = inside & (((xx - s // 2) ** 2 < 36) | ((yy - s // 2) ** 2 < 36))
                col[rib] = np.array([100, 105, 110]); hh[rib] = 0
            elif kinds[i, j] == 2:
                col[:] = np.array([112, 118, 126]) * tone
            trim = (e < 7) & (e >= 2.0)
            col[trim] = col[trim] * 0.62
            edge = np.clip((2.6 - e) / 1.6, 0, 1); col *= (1 - 0.88 * edge)[..., None]; hh -= 4.5 * edge
            for (cx, cy) in ((17, 17), (s - 18, 17), (17, s - 18), (s - 18, s - 18)):   # corner locks
                d = np.hypot(xx - cx, yy - cy); k = np.clip(6.5 - d, 0, 1); col = col * (1 - k)[..., None] + np.array([70, 73, 77]) * k[..., None]
                hh -= 2 * np.clip(6.5 - d, 0, 1) * (d > 2.5)
            base[i * s:(i + 1) * s, j * s:(j + 1) * s] = col; h[i * s:(i + 1) * s, j * s:(j + 1) * s] = hh
    base *= (1 + 0.045 * sp)[..., None]
    fl = np.clip(noise(n, 256, 9, 1) - 0.78, 0, 1) * 4; base *= (1 - 0.22 * fl)[..., None]          # laminate flecks
    big = noise(n, 3, 11, 5); base *= (0.86 + 0.28 * big)[..., None]
    sc = scratches(n, 130, 12, (30, 260), 2, 0.7); base *= (1 - 0.30 * sc)[..., None]
    lt = scratches(n, 70, 13, (30, 200), 1, 0.6); base += (22 * lt)[..., None]
    hv = scratches(n, 12, 14, (300, 900), 12, 5.0); base *= (1 - 0.45 * hv)[..., None]                # trolley wheel marks
    dirt = np.clip(noise(n, 7, 15, 5) - 0.56, 0, 1) * 4
    base = base * (1 - 0.2 * dirt)[..., None] + np.array([70, 64, 56]) * (0.08 * dirt)[..., None]
    save("dc_floor", base, h, 0.42, 90)


def wall():
    n = 4096; M = 8.0; p = n / M       # 8 m square: the picture's bottom is the floor
    r = np.random.default_rng(21)
    h = np.zeros((n, n), np.float32); c = np.zeros((n, n, 3), np.float32)
    ym = (n - 0.5 - np.arange(n)) / p                                   # height above the floor
    W = 8
    for k in range(W):                                                  # panels 1 m wide
        x0, x1 = int(k * p), int((k + 1) * p)
        for (a, b) in ((1.30, 4.40), (4.40, 6.60)):
            t = 1 + r.normal(0, 0.035); rows = (ym >= a) & (ym < b)
            c[np.ix_(rows, range(x0, x1))] = np.array([146, 153, 159]) * t
        rows = ym >= 6.60; c[np.ix_(rows, range(x0, x1))] = np.array([84, 91, 99]) * (1 + r.normal(0, .03))
        rows = ym < 1.30; c[np.ix_(rows, range(x0, x1))] = np.array([82, 95, 108]) * (1 + r.normal(0, .04))
    xs = (np.arange(n) / p)
    # shallow ribs on the upper sheets
    ribs = (np.abs((xs * 5) % 1 - 0.5) * 2); up = ((ym > 6.72) & (ym < 7.9))[:, None]
    h += up * 7 * np.clip((ribs - 0.45) * 6, 0, 1)[None]
    c *= (1 - 0.12 * up * np.clip((0.5 - ribs) * 6, 0, 1)[None])[..., None]
    def seam_x(x, w=0.010, a=0.0, b=8.0):
        d = np.abs(((xs - x + 4) % 8) - 4); k = np.clip((w - d) / 0.003 + 0.5, 0, 1); rows = ((ym >= a) & (ym < b))[:, None]
        halo = np.clip(1 - d / 0.05, 0, 1) * 0.10
        return k[None] * rows, halo[None] * rows
    for k in range(W):
        s, ha = seam_x(k); h[:] -= 9 * s; c[:] = c * (1 - 0.72 * s - ha)[..., None]
    for y, w, dep in ((1.30, .012, 9), (4.40, .010, 9), (6.60, .014, 10), (0.16, .008, 6)):
        d = np.abs(ym - y); k = np.clip((w - d) / .003 + .5, 0, 1)[:, None]; h -= dep * k
        c *= (1 - 0.7 * k - 0.12 * np.clip(1 - np.abs(ym - y + .05) / .07, 0, 1)[:, None])[..., None]
    # bump rail and a painted band
    rail = ((ym > 1.02) & (ym < 1.20))[:, None] * 1.0
    h += gaussian_filter(rail * 26, (10, 0)); c = c * (1 - rail)[..., None] + np.array([112, 120, 128]) * rail[..., None]
    band = ((ym > 1.36) & (ym < 1.46))[:, None] * (0.55 + 0.45 * np.clip((noise(n, 40, 31, 4) - 0.36) * 9, 0, 1)); c = c * (1 - band)[..., None] + np.array([196, 128, 34]) * band[..., None]
    skirt = (ym < 0.16)[:, None]; c = np.where(skirt[..., None], np.array([34, 37, 41], np.float32), c)
    im = Image.fromarray(c.clip(0, 255).astype(np.uint8)); d = ImageDraw.Draw(im); hi = Image.fromarray(h); dh = ImageDraw.Draw(hi)
    X = lambda x: x * p
    Y = lambda y: n - y * p
    def rect(x, y, w, hh, col, z, rad=0):   # x, y = lower left in metres
        b = [X(x), Y(y + hh), X(x + w), Y(y)]
        d.rounded_rectangle(b, rad, fill=col); dh.rounded_rectangle(b, rad, fill=float(z))
    def fix(x, y):
        rr = 7; d.ellipse([X(x) - rr, Y(y) - rr, X(x) + rr, Y(y) + rr], fill=(104, 108, 112)); dh.ellipse([X(x) - rr, Y(y) - rr, X(x) + rr, Y(y) + rr], fill=5.0)
    for k in range(W):
        for x in (k + .06, k + .94):
            for y in (1.62, 2.9, 4.28, 4.55, 6.48, 6.78, 0.9, 0.28): fix(x, y)
    def grille(x, y, w, hh):
        rect(x - .04, y - .04, w + .08, hh + .08, (112, 118, 124), 10, 8); rect(x, y, w, hh, (20, 22, 25), -8, 4)
        m = int(hh / .05)
        for q in range(m): rect(x + .01, y + q * hh / m + .012, w - .02, hh / m * .5, (120, 127, 133), 9, 2)
    grille(1.16, 1.75, .68, .75); grille(5.14, 4.75, .72, .5); grille(6.2, 0.28, .6, .55)
    # access hatch, breaker box, conduit
    rect(3.18, 1.62, .64, 1.0, (128, 135, 141), 6, 10); rect(3.2, 1.64, .6, .96, (134, 141, 147), 5, 8); rect(3.72, 2.05, .04, .16, (60, 63, 67), 18, 6)
    rect(6.62, 1.7, .36, .52, (86, 94, 102), 26, 10); rect(6.65, 1.73, .30, .46, (98, 106, 114), 30, 8); rect(6.9, 1.9, .03, .12, (30, 32, 34), 38, 4)
    for x, y0, y1 in ((6.74, 2.22, 6.6), (6.82, 2.22, 6.6), (2.5, 4.4, 8.0)):
        rect(x, y0, .032, y1 - y0, (104, 110, 116), 20, 0); rect(x + .008, y0, .010, y1 - y0, (152, 158, 163), 24, 0)
        for y in np.arange(y0 + .3, y1, .8): rect(x - .02, y, .072, .035, (80, 85, 90), 26, 3)
    c = np.asarray(im, np.float32).copy(); h = gaussian_filter(np.asarray(hi, np.float32), 1.0, mode="wrap")
    occ = np.clip(gaussian_filter(h, 14, mode="wrap") - h, 0, 14) / 14; c *= (1 - 0.45 * occ)[..., None]
    # rain-free grime: runs under joints, hand and trolley marks low down, dust high up
    runs = noise(n, 90, 41, 3, aspect=30.0); fall = np.zeros(n)
    for y in (4.40, 6.60, 1.75, 2.9): fall = np.maximum(fall, np.where((ym < y), np.exp(-(y - ym) / 0.8), 0))
    k = np.clip(runs - 0.5, 0, 1) * 2.4 * fall[:, None] * (ym > 1.3)[:, None]; c = c * (1 - 0.34 * k)[..., None] + np.array([70, 58, 44]) * (0.10 * k)[..., None]
    lo = np.clip(1.3 - ym, 0, 1.3)[:, None] / 1.3; s1 = scratches(n, 420, 43, (40, 420), 3, 0.8); s2 = scratches(n, 260, 44, (20, 200), 2, 0.7)
    zone = np.clip((1.9 - ym) * 2, 0.06, 1)[:, None]; c = c * (1 - 0.34 * s1 * zone)[..., None] + (46 * s2 * zone)[..., None]
    c *= (1 - 0.30 * lo * noise(n, 9, 45, 5))[..., None]
    c *= (0.90 + 0.20 * noise(n, 5, 46, 5))[..., None]; c *= (1 + 0.022 * speck(n, 47, 1.0))[..., None]
    save("dc_wall", c, h, 0.5, 88, 2048)


def deck():
    n = 1024; M = 1.2; p = n / M       # tread plate with bolted seams
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); h = np.zeros((n, n), np.float32)
    P = n / 16
    for o in (0, 1):
        gx = ((xx + o * P / 2) % P) - P / 2; gy = ((yy + o * P / 2) % P) - P / 2
        a = 0.785 if o else -0.785
        u = gx * math.cos(a) + gy * math.sin(a); v = -gx * math.sin(a) + gy * math.cos(a)
        h = np.maximum(h, np.clip(1 - (u / 19) ** 2 - (v / 5.5) ** 2, 0, 1) ** 0.6 * 6)
    e = np.minimum(np.minimum(xx, n - 1 - xx), np.minimum(yy, n - 1 - yy))
    seam = np.clip((4.0 - e) / 2, 0, 1); flat = np.clip((46 - e) / 4, 0, 1); h = h * (1 - flat) - 6 * seam
    c = np.ones((n, n, 3), np.float32) * np.array([86, 92, 99])
    wornn = np.clip((noise(n, 5, 61, 5) - 0.42) * 4, 0, 1)
    top = np.clip(h / 6, 0, 1); c += (top * wornn * 46)[..., None]; c *= (1 - 0.75 * seam)[..., None]; c *= (0.9 + 0.1 * flat)[..., None]
    for cx in (24, n - 24):
        for cy in np.linspace(24, n - 24, 5):
            for a, b in ((cx, cy), (cy, cx)):
                d = np.hypot(xx - a, yy - b); k = np.clip(9 - d, 0, 1); h = np.maximum(h, k * 5); c = c * (1 - k)[..., None] + np.array([128, 133, 138]) * k[..., None]
    c *= (0.78 + 0.44 * noise(n, 4, 62, 5))[..., None]; s = scratches(n, 90, 63, (40, 260), 2, 0.7); c += (30 * s)[..., None]
    g = np.clip((noise(n, 6, 64, 5) - 0.55) * 5, 0, 1); c = c * (1 - 0.22 * g)[..., None] + np.array([80, 58, 38]) * (0.10 * g)[..., None]
    c *= (1 + 0.035 * speck(n, 65))[..., None]
    save("dc_deck", c, gaussian_filter(h, 0.8, mode="wrap"), 0.5, 90)


def plate():
    steel("dc_plate", ())          # the same sheet without louvres: trims, ramp beams, tanks


def steel(name="dc_steel", louvres=((1, 0), (2, 1))):
    n = 1024; M = 2.4; p = n / M       # painted sheet panels for housings and blocks: 1.2 x 0.8 m
    c = np.zeros((n, n, 3), np.float32); h = np.zeros((n, n), np.float32); r = np.random.default_rng(71)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); pw = n / 2; ph = n / 3
    for i in range(3):
        for j in range(2):
            y0, y1, x0, x1 = int(i * ph), int((i + 1) * ph), int(j * pw), int((j + 1) * pw); c[y0:y1, x0:x1] = np.array([78, 87, 97]) * (1 + r.normal(0, .06))
    ex = np.minimum(xx % pw, pw - xx % pw); ey = np.minimum(yy % ph, ph - yy % ph); e = np.minimum(ex, ey)
    seam = np.clip((3.4 - e) / 1.6, 0, 1); h += 6 * np.clip(e / 9, 0, 1) - 4 * seam; c *= (1 - .72 * seam)[..., None]
    c += (22 * np.clip(1 - np.abs(e - 7) / 3.5, 0, 1))[..., None]
    for i in range(3):
        for j in range(2):
            for fx in (18, pw - 18):
                for fy in (18, ph / 2, ph - 18):
                    d = np.hypot(xx - j * pw - fx, yy - i * ph - fy); k = np.clip(6 - d, 0, 1); h += 3 * k; c = c * (1 - k)[..., None] + np.array([124, 130, 136]) * k[..., None]
    for (i, j) in louvres:                         # louvred panels
        for q in range(9):
            y = i * ph + 70 + q * 22; m = (xx > j * pw + 90) & (xx < (j + 1) * pw - 90) & (yy > y) & (yy < y + 10); c[m] = (18, 20, 22); h[m] -= 7
            m2 = (xx > j * pw + 90) & (xx < (j + 1) * pw - 90) & (yy > y - 5) & (yy <= y); c[m2] = (128, 137, 146); h[m2] += 4
    c *= (0.84 + 0.32 * noise(n, 3, 72, 5))[..., None]
    chip = np.clip((noise(n, 24, 73, 4) - 0.60) * 14, 0, 1) * np.clip(1 - e / 26, 0, 1); c = c * (1 - chip)[..., None] + np.array([120, 118, 114]) * chip[..., None]
    runs = np.clip(noise(n, 40, 74, 3, 16.0) - 0.55, 0, 1) * 2; c = c * (1 - .3 * runs)[..., None] + np.array([70, 48, 30]) * (.12 * runs)[..., None]
    c += (26 * scratches(n, 80, 75, (30, 200), 1, .6))[..., None]; c *= (1 + .025 * speck(n, 76))[..., None]
    save(name, c, gaussian_filter(h, 1.0, mode="wrap"), 0.55, 90)


def ceil():
    n = 1024; M = 3.0                  # profiled roof deck with purlins and dust
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); P = n / 12
    t = np.abs((xx % P) / P - .5) * 2; prof = np.clip((t - .38) * 5, 0, 1); h = prof * 12
    c = np.ones((n, n, 3), np.float32) * np.array([62, 68, 75]); c *= (0.62 + 0.38 * prof)[..., None]
    for k in range(2):
        d = np.abs((yy - (k + .5) * n / 2)); m = np.clip((22 - d) / 2, 0, 1); h = h * (1 - m) + 20 * m; c = c * (1 - m)[..., None] + np.array([84, 90, 97]) * m[..., None]
        sh = np.clip(1 - np.abs(d - 26) / 10, 0, 1); c *= (1 - .4 * sh)[..., None]
    c *= (0.8 + .4 * noise(n, 4, 81, 5))[..., None]; c *= (1 + .03 * speck(n, 82))[..., None]
    save("dc_ceil", c, gaussian_filter(h, 1.6, mode="wrap"), 0.4, 88)


def yard():
    n = 2048; M = 8.0; p = n / M       # poured slabs with joints, repairs, oil, wet patches
    c = np.ones((n, n, 3), np.float32) * np.array([104, 106, 107]); h = np.zeros((n, n), np.float32)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); r = np.random.default_rng(91)
    for i in range(2):
        for j in range(2):
            c[i * n // 2:(i + 1) * n // 2, j * n // 2:(j + 1) * n // 2] *= 1 + r.normal(0, .06)
    m = (xx > 1230) & (xx < 1790) & (yy > 300) & (yy < 700); c[m] = c[m] * .66; h[m] += .8        # patched trench
    ag = noise(n, 200, 92, 2); c *= (0.86 + .28 * ag)[..., None]; h += ag * 1.6; c *= (1 + .07 * speck(n, 93, .8))[..., None]
    c *= (0.76 + .46 * noise(n, 4, 94, 6))[..., None]
    ex = np.minimum(xx % (n / 2), n / 2 - xx % (n / 2)); ey = np.minimum(yy % (n / 2), n / 2 - yy % (n / 2)); e = np.minimum(ex, ey)
    s = np.clip((5 - e) / 2, 0, 1); h -= 9 * s; c *= (1 - .72 * s - .2 * np.clip(1 - e / 40, 0, 1))[..., None]
    broom = gaussian_filter(np.random.default_rng(95).standard_normal((1, n)).repeat(n, 0), (0, 1.2), mode="wrap"); h += broom * .5
    # cracks
    im = Image.new("L", (n, n), 0); d = ImageDraw.Draw(im)
    for _ in range(9):
        x, y = r.random(2) * n; a = r.random() * 6.28; pts = [(x, y)]
        for q in range(26):
            a += r.normal(0, .45); x += math.cos(a) * 26; y += math.sin(a) * 26; pts.append((x, y))
        for ox in (-n, 0, n):
            for oy in (-n, 0, n): d.line([(u + ox, v + oy) for u, v in pts], fill=255, width=3)
    k = gaussian_filter(np.asarray(im, np.float32) / 255, .8, mode="wrap"); h -= 5 * k; c *= (1 - .6 * k)[..., None]
    tyre = scratches(n, 9, 96, (700, 1800), 46, 6.0) * (0.55 + .45 * noise(n, 120, 97, 2)); c *= (1 - .38 * tyre)[..., None]
    oil = np.clip((noise(n, 9, 98, 4) - .66) * 9, 0, 1); c *= (1 - .55 * oil)[..., None]
    wet = np.clip((noise(n, 4, 99, 4) - .60) * 11, 0, 1); wet = wet * wet * (3 - 2 * wet)
    c = c * (1 - .5 * wet)[..., None] + np.array([30, 36, 44]) * (.10 * wet)[..., None]; h = h * (1 - .92 * wet)
    save("dc_yard", c, h, 0.55, 89)


def hazard():
    n = 1024; M = 1.6
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32); t = ((xx + yy) / (n / 4)) % 1; e = np.minimum(np.abs(t - .5), np.minimum(t, 1 - t)) * n / 4 * .7071
    y = (t < .5)[..., None]; c = np.where(y, np.array([206, 148, 26], np.float32), np.array([30, 31, 33], np.float32))
    worn = np.clip((noise(n, 7, 111, 6) - .53) * 10, 0, 1) * np.clip(noise(n, 60, 112, 3) * 2 - .3, 0, 1)
    c = c * (1 - .8 * worn)[..., None] + np.array([104, 106, 108]) * (.8 * worn)[..., None]
    c *= (0.78 + .4 * noise(n, 4, 113, 5))[..., None]; sc = scratches(n, 160, 114, (30, 340), 3, .8); c = c * (1 - .45 * sc)[..., None] + np.array([110, 110, 108]) * (.2 * sc)[..., None]
    c *= (1 + .03 * speck(n, 115))[..., None]
    save("dc_hazard", c, gaussian_filter((1 - worn) * 1.5, 1, mode="wrap"), .5, 88)


if __name__ == "__main__":
    for f in sys.argv[1:] or ["rack", "floor", "wall", "deck", "steel", "plate", "ceil", "yard", "hazard"]:
        globals()[f]()
