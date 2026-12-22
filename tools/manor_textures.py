#!/usr/bin/env python3
"""Hollow Manor's own textures (graphics swarm, 2026-12-22), drawn from code: clapboards, oak
floor, stained boards, damask wallpapers, panelling, coffered ceiling, rugs, leaded windows,
shutters, paintings, hedge leaves and grimy glass. Everything tiles where it needs to.
    python3 tools/manor_textures.py [name ...]     writes assets/textures/haunted_house/
Prints each colour texture's average brightness (real_mat.gd GLOSS) and colour (surface_fx.gd)."""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, map_coordinates

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "haunted_house")
R = np.random.default_rng(1313)


def noise(w, h, sx, sy, seed=None):
    """Tiling soft noise, 0..1, blobs about sx by sy pixels."""
    r = np.random.default_rng(seed) if seed is not None else R
    n = gaussian_filter(r.standard_normal((h, w)), (sy, sx), mode="wrap")
    n = (n - n.mean()) / (n.std() + 1e-9)
    return np.clip(n * 0.22 + 0.5, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    if np.ndim(k) == 2:
        k = k[..., None]
    return np.asarray(a, float) * (1 - k) + np.asarray(b, float) * k


def hexc(s):
    return np.array([int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def save(name, rgb, q=90):
    a = np.clip(rgb, 0, 1)
    im = Image.fromarray((a * 255 + 0.5).astype(np.uint8))
    ext = ".png" if a.shape[2] == 4 else ".jpg"
    im.save(os.path.join(OUT, name + ext), quality=q)
    c = a[..., :3]
    lin = np.where(c < 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = c.mean((0, 1)) * 255
    print("%-14s mean %.3f  colour %02x%02x%02x" % (name, (lin @ [0.3, 0.5, 0.2]).mean(), *[int(v) for v in m]))


def normal(name, hgt, k, wrap=True):
    """hgt in pixels of height; k = strength."""
    m = "wrap" if wrap else "edge"
    p = np.pad(hgt, 1, mode=m)
    dx = (p[1:-1, 2:] - p[1:-1, :-2]) * 0.5 * k
    dy = (p[2:, 1:-1] - p[:-2, 1:-1]) * 0.5 * k
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name + "_n.png"))


def grain(w, h, seed):
    """Wood grain running along x, 0..1."""
    g = noise(w, h, 90, 1.3, seed) * 0.5 + noise(w, h, 40, 3.5, seed + 1) * 0.3 + noise(w, h, 160, 9, seed + 2) * 0.2
    return (g - g.min()) / (g.max() - g.min())


def boards(n, rows, joints, seed, gap):
    """Rows of boards along x: (per-board random, height, gap mask)."""
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:n, 0:n]
    bh = n / rows
    row = (y / bh).astype(int)
    fy = (y % bh)
    val = np.zeros((n, n))
    gapm = np.zeros((n, n))
    off = np.zeros((n, n))
    for i in range(rows):
        cuts = np.sort((r.random() + (np.arange(joints) + r.uniform(-0.2, 0.2, joints)) / joints) % 1.0) * n
        rx = np.arange(n)
        idx = np.searchsorted(cuts, rx) % joints
        shades = r.random(joints)
        offs = r.random(joints)
        m = row == i
        val[m] = np.broadcast_to(shades[idx], (n, n))[m]
        off[m] = np.broadcast_to(offs[idx], (n, n))[m]
        d = np.min(np.abs((rx[:, None] - cuts[None, :] + n / 2) % n - n / 2), axis=1)
        gapm[m] = np.maximum(gapm, np.broadcast_to(1 - step(gap * 0.5, gap * 1.2, d), (n, n)))[m]
    edge = np.minimum(fy, bh - fy)
    gapm = np.maximum(gapm, 1 - step(gap * 0.4, gap * 1.2, edge))
    return val, off, gapm, fy / bh


def shifted_grain(n, off, seed):
    g = grain(n, n, seed)
    y, x = np.mgrid[0:n, 0:n]
    return g[(y + (off * 997).astype(int) * 7) % n, (x + (off * 991).astype(int)) % n]


# ------------------------------------------------------------------- surfaces

def siding():
    n = 1024
    val, off, gap, fy = boards(n, 16, 2, 5, 1.6)
    g = shifted_grain(n, off, 20)
    paint = mix(hexc("4b5557"), hexc("5f6965"), val * 0.7 + g * 0.3)
    wood = mix(hexc("37332e"), hexc("554c43"), g)
    peel = noise(n, n, 34, 7, 31) * 0.62 + noise(n, n, 7, 2.2, 32) * 0.24 + g * 0.14
    pk = step(0.60, 0.63, peel - 0.015 + (fy - 0.5) * 0.05)
    col = mix(paint, wood, pk)
    col *= (0.90 + 0.16 * noise(n, n, 90, 60, 33))[..., None]
    lap = step(0.0, 0.16, fy)              # shadow under the board above
    col *= (0.42 + 0.58 * lap)[..., None]
    col *= (1 + 0.10 * step(0.86, 0.97, fy))[..., None]     # the lit bottom lip
    col *= (1 - 0.55 * gap * (fy > 0.14))[..., None]
    save("siding", col)
    h = fy * 7.0 - 7.0 * (1 - step(0.0, 0.05, fy)) * 0 + (1 - pk) * 0.9 + g * 0.8 - gap * 2.0
    normal("siding", gaussian_filter(h, 0.7, mode="wrap"), 0.9)


def floor():
    n = 1024
    val, off, gap, fy = boards(n, 12, 2, 8, 1.5)
    g = shifted_grain(n, off, 40)
    col = mix(hexc("3b2415"), hexc("7a5030"), np.clip(g * 0.62 + val * 0.33, 0, 1))
    red = np.asarray([1.02, 0.95, 0.90])
    col = np.where((val > 0.75)[..., None], col * red, col)
    wear = noise(n, n, 120, 70, 43)
    col *= (0.86 + 0.3 * wear)[..., None]
    col *= (1 - 0.72 * gap)[..., None]
    save("floor", col)
    normal("floor", gaussian_filter(g * 1.1 - gap * 3.0, 0.8, mode="wrap"), 0.8)


def darkwood():
    n = 1024
    val, off, gap, fy = boards(n, 9, 1, 12, 2.0)
    g = shifted_grain(n, off, 50)
    col = mix(hexc("241812"), hexc("4e3526"), np.clip(g * 0.65 + val * 0.35, 0, 1))
    col *= (0.88 + 0.26 * noise(n, n, 80, 80, 52))[..., None]
    col *= (1 - 0.7 * gap)[..., None]
    h = g * 1.4 - gap * 3.5
    save("darkwood", np.rot90(col))
    normal("darkwood", gaussian_filter(np.rot90(h), 0.8, mode="wrap"), 0.9)


def moulding():
    n = 512
    g = grain(n, n, 60)
    col = mix(hexc("422519"), hexc("613925"), g)
    col *= (0.9 + 0.2 * noise(n, n, 60, 40, 61))[..., None]
    save("moulding", col)
    normal("moulding", g * 0.8, 0.7)


def leaf(d, cx, cy, ang, ln, w, s, v=255):
    """A pointed, slightly curled leaf drawn into mask d."""
    pts = []
    for side in (1, -1):
        rng = np.linspace(0, 1, 14)
        if side == -1:
            rng = rng[::-1]
        for t in rng:
            r = w * np.sin(np.pi * t ** 0.75) * side
            bend = 0.28 * ln * t * t * np.sign(np.cos(ang) + 1e-6) * (abs(np.cos(ang)) > 0.12)
            px, py = t * ln, r + 0
            a = ang + bend / ln
            pts.append(((cx + np.cos(a) * px - np.sin(a) * py) * s, (cy - np.sin(a) * px - np.cos(a) * py) * s))
    d.polygon(pts, fill=v)


def damask(cols, rows, n=1024, s=2):
    """Half-drop damask: a palmette in an ogee frame. Returns 0..1 mask."""
    cw, ch = n / cols, n / rows
    im = Image.new("L", (n * s, n * s), 0)
    d = ImageDraw.Draw(im)
    for i in range(-1, cols + 1):
        for j in range(-1, rows + 1):
            for hx, hy in ((0, 0), (0.5, 0.5)):
                cx, cy = (i + 0.5 + hx) * cw, (j + 0.5 + hy) * ch
                u = cw / 2.2
                for a, l, w in ((90, .62, .13), (62, .56, .10), (118, .56, .10), (36, .47, .09), (144, .47, .09), (10, .36, .075), (170, .36, .075)):
                    leaf(d, cx, cy + u * .05, np.radians(a), l * u, w * u, s)
                for a, l, w in ((-90, .5, .08), (-58, .42, .075), (-122, .42, .075), (-25, .30, .06), (-155, .30, .06)):
                    leaf(d, cx, cy + u * .12, np.radians(a), l * u, w * u, s)
                r = .075 * u
                d.ellipse([(cx - r) * s, (cy + .08 * u - r) * s, (cx + r) * s, (cy + .08 * u + r) * s], fill=0)
                r *= .55
                d.ellipse([(cx - r) * s, (cy + .08 * u - r) * s, (cx + r) * s, (cy + .08 * u + r) * s], fill=255)
                # ogee frame: two mirrored S curves, leaf buds along them
                for sx in (1, -1):
                    pts = []
                    for t in np.linspace(0, 1, 40):
                        x = cx + sx * cw * 0.25 * (1 - np.cos(t * np.pi * 2)) * 0.98
                        pts.append((x * s, (cy - ch / 2 + t * ch) * s))
                    d.line(pts, fill=205, width=int(cw * 0.028 * s))
                    for t in (0.2, 0.35, 0.65, 0.8):
                        x = cx + sx * cw * 0.25 * (1 - np.cos(t * np.pi * 2)) * 0.98
                        leaf(d, x, cy - ch / 2 + t * ch, np.radians(90 - sx * (60 if t < .5 else -60) * -1), .16 * u, .05 * u, s, 220)
    return np.asarray(im.resize((n, n), Image.LANCZOS)).astype(float) / 255


def paper(name, cols, rows, dark, light, gold, stripe):
    n = 1024
    m = damask(cols, rows)
    y, x = np.mgrid[0:n, 0:n]
    ground = mix(dark, light, noise(n, n, 60, 60, 70) * 0.5 + 0.1)
    if stripe:
        st = step(0.42, 0.46, np.abs(((x / n * cols * 2) % 1) - 0.5) * 1.0)
        ground = mix(ground, np.asarray(dark) * 0.75, st * 0.8)
    weave = 0.5 + 0.5 * np.sin(y * np.pi / 2)
    col = mix(ground, gold, m * (0.46 + 0.18 * noise(n, n, 40, 40, 71)))
    col *= (0.985 + 0.03 * weave)[..., None]
    damp = noise(n, n, 110, 150, 72)
    col = mix(col, col * np.array([0.72, 0.66, 0.58]), step(0.55, 0.78, damp) * 0.8)
    scuff = step(0.66, 0.74, noise(n, n, 10, 16, 73) * 0.5 + noise(n, n, 60, 60, 74) * 0.5)
    col = mix(col, col * 0.6 + 0.10, scuff * 0.35)
    save(name, col)
    normal(name, gaussian_filter(m, 1.0, mode="wrap") * 1.6 + noise(n, n, 2, 2, 75) * 0.5, 0.8)


def paint():
    """Old white lead paint on carved wood: soft streaks, hairline cracks, a few chips."""
    n = 512
    g = grain(n, n, 190)
    col = mix(hexc("8f8f86"), hexc("aeaca0"), g * .5 + noise(n, n, 40, 40, 191) * .5)
    chip = step(.70, .74, noise(n, n, 7, 3, 192) * .7 + noise(n, n, 2.5, 1.5, 193) * .3)
    col = mix(col, hexc("6e675b"), chip * .7)
    save("paint", col)
    normal("paint", g * .5 - chip * 1.0, .7)


def wallpaper():
    paper("wallpaper", 4, 3, hexc("581416"), hexc("7a2020"), hexc("b0793c"), False)


def wallpaper2():
    paper("wallpaper2", 4, 3, hexc("16382f"), hexc("235044"), hexc("8c9a62"), True)


def wainscot():
    """One raised panel, 0.8 m wide by 1.0 m high; repeats sideways only."""
    w, h = 512, 640
    y, x = np.mgrid[0:h, 0:w].astype(float)
    dx = np.minimum(x, w - x)
    dy = np.minimum(y - 40, h - 60 - y)
    d = np.minimum(dx - 52, dy - 30)            # distance inside the frame opening
    hgt = np.where(d < 0, 14.0, 0.0)
    hgt = np.where((d >= 0) & (d < 16), 14 - 10 * step(0, 16, d) + 3 * np.sin(np.clip(d / 16, 0, 1) * np.pi), hgt)
    hgt = np.where((d >= 16) & (d < 24), 4.0, hgt)
    hgt = np.where(d >= 24, 4 + 9 * step(24, 62, d), hgt)
    gv = np.rot90(grain(h, w, 80))[:h, :w]
    gh = grain(w, h, 82)
    rail = (dy < 30) & True
    g = np.where(rail, gh, gv)
    col = mix(hexc("4a2b1e"), hexc("6f422c"), g)
    ao = gaussian_filter(hgt, 9, mode="nearest") - hgt
    col *= np.clip(1 - np.clip(ao, 0, 10) * 0.075, 0.35, 1)[..., None]
    col *= (1 + 0.22 * ((d > 24) & (d < 62) & (y > h * 0.7) & (dy - 30 <= dx - 52)) + 0.10 * (d > 62))[..., None]
    seam = 1 - step(0.5, 2.5, dx)
    seam = np.maximum(seam, (np.abs(dy - 30) < 1.4) * (dx > 52) * 0.0)
    joint = (np.abs(dx - 52) < 1.3) & rail
    col *= (1 - 0.55 * seam - 0.4 * joint)[..., None]
    save("wainscot", col)
    normal("wainscot", gaussian_filter(hgt, 1.2, mode="nearest") + g * 0.6, 0.55, wrap=False)


def coffer():
    """Coffered ceiling, two by two coffers in 2.4 m: dark beams, aged plaster with a rosette."""
    n = 1024
    c = n // 2
    y, x = np.mgrid[0:n, 0:n].astype(float)
    fx, fy = x % c, y % c
    d = np.minimum(np.minimum(fx, c - fx), np.minimum(fy, c - fy))
    hgt = np.where(d < 58, 34.0, 0)
    hgt = np.where((d >= 58) & (d < 96), 34 - 26 * step(58, 96, d) + 4 * np.sin(np.clip((d - 58) / 38, 0, 1) * np.pi * 2), hgt)
    hgt = np.where((d >= 96) & (d < 108), 8.0, hgt)
    gx, gy = grain(n, n, 90), np.rot90(grain(n, n, 91))
    horiz = np.minimum(fy, c - fy) < np.minimum(fx, c - fx)
    g = np.where(horiz, gx, gy)
    wood = mix(hexc("3d2418"), hexc("6e452c"), g)
    plaster = mix(hexc("8f8267"), hexc("b0a283"), noise(n, n, 50, 50, 92))
    plaster = mix(plaster, hexc("6d5a3f"), step(0.52, 0.75, noise(n, n, 70, 70, 93)) * 0.6)
    crack = np.abs(noise(n, n, 30, 30, 94) - 0.5)
    plaster *= (1 - 0.35 * (1 - step(0.0, 0.006, crack)) * step(0.45, 0.6, noise(n, n, 60, 60, 95)))[..., None]
    rx, ry = fx - c / 2, fy - c / 2
    rr, a = np.hypot(rx, ry), np.arctan2(ry, rx)
    ros = np.clip(1 - np.abs(rr - 40) / (22 + 8 * np.cos(a * 8)), 0, 1) + np.clip(1 - rr / 14, 0, 1) + np.clip(1 - np.abs(rr - 84) / 5, 0, 1) * 0.7
    col = np.where((d < 100)[..., None], wood, plaster)
    ros = np.clip(ros, 0, 1) * (d > 108)
    hgt = hgt + ros * 9
    ao = gaussian_filter(hgt, 16, mode="wrap") - hgt
    col *= np.clip(1 - np.clip(ao, 0, 30) * 0.035, 0.3, 1.1)[..., None]
    save("coffer", col)
    normal("coffer", gaussian_filter(hgt, 1.6, mode="wrap") + g * 0.5, 0.4)


# ------------------------------------------------------------------- pictures

def rug():
    w, h, s = 512, 768, 2
    pal = [hexc(c) for c in ("3a1012", "161c2b", "8a6d42", "5e241d", "a3926f")]
    y, x = np.mgrid[0:h, 0:w].astype(float)
    d = np.minimum(np.minimum(x, w - x), np.minimum(y, h - y))
    im = Image.new("L", (w * s, h * s), 0)
    dr = ImageDraw.Draw(im)
    # field of small palmettes, a big medallion, border leaves: drawn as index values
    for i in range(-1, 9):
        for j in range(-1, 13):
            cx, cy = i * 64 + (j % 2) * 32, j * 64
            for a in range(0, 360, 60):
                leaf(dr, cx, cy, np.radians(a + 30), 20, 5, s, 120)
    base = np.asarray(im.resize((w, h), Image.LANCZOS)) / 255.0
    col = mix(pal[0], pal[3], (base > 0.2) * 1.0)
    ex, ey = (x - w / 2) / 140, (y - h / 2) / 215
    rr = np.hypot(ex, ey) * (1 + 0.07 * np.cos(np.arctan2(ey, ex) * 12))
    for lim, c in ((1.0, 2), (0.955, 1), (0.72, 2), (0.69, 3), (0.42, 4), (0.39, 1), (0.16, 2)):
        col = np.where((rr < lim)[..., None], pal[c], col)
    im = Image.new("L", (w * s, h * s), 0)
    dr = ImageDraw.Draw(im)
    for k in range(20):
        a = k / 20 * 2 * np.pi
        leaf(dr, w / 2 + np.cos(a) * 118 * .99, h / 2 + np.sin(a) * 180, -a + np.pi, 34, 8, s)
        leaf(dr, w / 2 + np.cos(a) * 50, h / 2 + np.sin(a) * 78, -a + np.pi, 26, 7, s)
    md = np.asarray(im.resize((w, h), Image.LANCZOS)) / 255.0
    col = mix(col, pal[4], md * 0.85)
    im = Image.new("L", (w * s, h * s), 0)
    dr = ImageDraw.Draw(im)
    for k in range(16):
        for yy in (44, h - 44):
            for a in (0, 90, 180, 270):
                leaf(dr, (k + .5) * 32, yy, np.radians(a), 13, 4.5, s)
    for k in range(24):
        for xx in (44, w - 44):
            for a in (0, 90, 180, 270):
                leaf(dr, xx, (k + .5) * 32, np.radians(a), 13, 4.5, s)
    bd = np.asarray(im.resize((w, h), Image.LANCZOS)) / 255.0
    border = mix(np.broadcast_to(pal[1], col.shape), pal[2], bd)
    col = np.where((d < 72)[..., None], border, col)
    for a, b, c in ((72, 78, 4), (66, 72, 3), (16, 22, 2), (0, 16, 0)):
        col = np.where(((d >= a) & (d < b))[..., None], pal[c], col)
    col = col * (0.86 + 0.2 * noise(w, h, 1.2, 1.2, 100) + 0.0)[..., None]
    fade = step(0.5, 0.8, noise(w, h, 50, 60, 101))
    col = mix(col, col * 0.7 + 0.05, fade * 0.6)
    save("rug", col)


def runner():
    """Stair carpet: 1.4 m wide, repeats lengthways every 1.4 m."""
    w = 512
    m = damask(4, 4, 512)
    y, x = np.mgrid[0:w, 0:w].astype(float)
    d = np.minimum(x, w - x)
    col = mix(hexc("5d1115"), hexc("8f2a24"), m)
    for a, b, c in ((0, 14, "241012"), (14, 26, "b08a4e"), (26, 58, "2a1014"), (58, 66, "b08a4e")):
        col = np.where(((d >= a) & (d < b))[..., None], hexc(c), col)
    dots = ((x - 42) ** 2 + ((y % 32) - 16) ** 2 < 50) | ((w - x - 42) ** 2 + ((y % 32) - 16) ** 2 < 50)
    col = np.where(dots[..., None], hexc("b08a4e"), col)
    col *= (0.88 + 0.2 * noise(w, w, 1.2, 1.2, 110))[..., None]
    save("runner", col)


def lancet(w, h, s):
    """Masks for a two-light gothic window with a tracery circle: (glass, lead)."""
    W, H = w * s, h * s
    gl = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(gl)

    def arch(x0, x1, top, bot, fill):
        r = (x1 - x0)
        spring = top + r * 0.866
        pts = [(x0, bot), (x0, spring)]
        for t in np.linspace(0, 1, 24):
            a = np.pi - t * np.pi / 3
            pts.append((x1 + np.cos(a) * r, spring - np.sin(a) * r))
        for t in np.linspace(1, 0, 24):
            a = t * np.pi / 3
            pts.append((x0 + np.cos(a) * r, spring - np.sin(a) * r))
        pts.append((x1, bot))
        d.polygon([(p[0] * s, p[1] * s) for p in pts], fill=fill)
    arch(26, w - 26, 20, h - 26, 90)            # the stone or timber tracery field
    m = 16
    mu = 17
    mid = w / 2
    arch(26 + m, mid - mu, h * 0.27, h - 40, 255)
    arch(mid + mu, w - 26 - m, h * 0.27, h - 40, 255)
    r = w * 0.10
    cy = h * 0.205
    for k in range(4):
        a = k * np.pi / 2 + np.pi / 4
        cx, yy = mid + np.cos(a) * r * 0.55, cy + np.sin(a) * r * 0.55
        q = r * 0.62
        d.ellipse([(cx - q) * s, (yy - q) * s, (cx + q) * s, (yy + q) * s], fill=255)
    a = np.asarray(gl.resize((w, h), Image.LANCZOS)) / 255.0
    return step(0.5, 0.9, a), step(0.1, 0.3, a)


def window():
    w, h = 512, 1024
    glass, field = lancet(w, h, 2)
    y, x = np.mgrid[0:h, 0:w].astype(float)
    # leading: diamonds with a bar every quarter
    p = 58.0
    u, v = (x + y * 0.62) / p, (x - y * 0.62) / p
    du, dv = np.abs((u % 1) - 0.5), np.abs((v % 1) - 0.5)
    lead = np.maximum(step(0.455, 0.49, du), step(0.455, 0.49, dv))
    bars = np.maximum.reduce([step(5.5, 3.5, np.abs(y - k)) for k in (h * 0.5, h * 0.72)])
    r = np.random.default_rng(3)
    tone = r.random((60, 60))
    pane = tone[(np.floor(u + 0.5).astype(int)) % 60, (np.floor(v + 0.5).astype(int)) % 60]
    wood = mix(hexc("2b211b"), hexc("4b3b30"), np.rot90(grain(h, w, 120)))
    # lit room: glow low down, curtains gathered at the sides, a figure of nothing at all
    cx = (x - w / 2) / (w / 2)
    glow = np.exp(-((x - w * 0.46) ** 2 / (2 * 260 ** 2) + (y - h * 0.68) ** 2 / (2 * 250 ** 2))) * np.where(y < h * 0.27, 0.35, 1.0)
    room = mix(hexc("5a2508"), hexc("ffb95a"), np.clip(glow * 0.95 + 0.12, 0, 1))
    edge = np.abs(cx) - (0.70 + 0.10 * np.clip((y / h - 0.5) * 2, -1, 1) ** 2)
    folds = 0.62 + 0.38 * np.sin(cx * 58 + np.sin(y / 90) * 1.2)
    curt = np.stack([0.42 * folds, 0.10 * folds, 0.05 * folds], -1) * (0.5 + 0.8 * glow)[..., None]
    room = mix(room, curt, step(-0.02, 0.02, edge))
    room *= (0.72 + 0.5 * pane)[..., None]
    dirt = step(0.45, 0.8, noise(w, h, 40, 60, 121))
    room *= (1 - 0.45 * dirt)[..., None]
    k = glass * (1 - lead * 0.92) * (1 - bars) * np.where(y < h * 0.262, 0.22, 1.0)
    em = room * k[..., None]
    alb = mix(wood * np.where(field > 0.5, 0.8, 1.0)[..., None], np.array([0.03, 0.035, 0.045]), glass)
    alb = mix(alb, np.array([0.05, 0.05, 0.055]), glass * np.maximum(lead, bars))
    save("win_lit", alb)
    save("win_lit_e", em)
    # moonlit from inside: pale sky, brighter high up, branch shadows across it
    sky = mix(hexc("16243c"), hexc("9db6de"), np.clip(1.1 - y / h * 0.9, 0, 1) * (0.65 + 0.45 * noise(w, h, 60, 40, 122)))
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    rr = np.random.default_rng(9)

    def branch(px, py, a, ln, wd):
        if wd < 1.5 or ln < 14:
            return
        qx, qy = px + np.cos(a) * ln, py - np.sin(a) * ln
        d.line([(px, py), (qx, qy)], fill=255, width=int(wd))
        for _ in range(2 + (rr.random() < .4)):
            branch(qx, qy, a + rr.uniform(-.75, .75), ln * rr.uniform(.66, .86), wd * .68)
    branch(90, h, np.radians(72), 210, 26)
    branch(470, h * .95, np.radians(112), 150, 17)
    br = np.asarray(im.filter(ImageFilter.GaussianBlur(1.5))) / 255.0
    sky = mix(sky, hexc("0a1120"), br * 0.9)
    sky *= (0.78 + 0.4 * pane)[..., None]
    sky *= (1 - 0.4 * dirt)[..., None]
    save("win_moon_e", sky * k[..., None])
    # what falls on the floor: the same tracery, soft, single channel
    fl = gaussian_filter(k * (0.7 + 0.5 * pane) * (1 - 0.55 * br), 4)
    save("win_pool", np.repeat(fl[..., None], 3, 2) / fl.max())


def rose():
    n, s = 768, 2
    im = Image.new("L", (n * s, n * s), 0)
    d = ImageDraw.Draw(im)
    c = n / 2

    def disc(x, y, r, f):
        d.ellipse([(x - r) * s, (y - r) * s, (x + r) * s, (y + r) * s], fill=f)
    disc(c, c, c - 12, 80)
    for k in range(12):
        a = k / 12 * 2 * np.pi
        disc(c + np.cos(a) * c * .74, c + np.sin(a) * c * .74, c * .155, 255)
        pts = []
        for t, wd in ((.20, .028), (.42, .075), (.54, .062), (.58, 0), (.54, -.062), (.42, -.075), (.20, -.028)):
            aa = a + np.pi / 12
            pts.append(((c + np.cos(aa) * c * t - np.sin(aa) * c * wd) * s, (c + np.sin(aa) * c * t + np.cos(aa) * c * wd) * s))
        d.polygon(pts, fill=255)
    disc(c, c, c * .145, 255)
    a = np.asarray(im.resize((n, n), Image.LANCZOS)) / 255.0
    glass, field = step(.5, .9, a), step(.1, .3, a)
    y, x = np.mgrid[0:n, 0:n].astype(float)
    rr, an = np.hypot(x - c, y - c) / c, np.arctan2(y - c, x - c)
    pal = np.stack([hexc(q) for q in ("ff8a2a", "d8321e", "ffc65c", "b01e2c", "3f74c8", "ffa23e")])
    ring = np.where(rr < .17, 2, np.where(rr < .6, (np.floor((an / (2 * np.pi)) * 12) % 2 * 1).astype(int), 3 + (np.round(an / (2 * np.pi) * 12) % 3).astype(int)))
    col = pal[ring] * (0.7 + 0.5 * noise(n, n, 14, 14, 130))[..., None]
    lead = step(.93, .975, np.abs(((rr * 11) % 1) - .5) * 2) * .7
    k = glass * (1 - lead)
    stone = mix(hexc("4e4b45"), hexc("77736a"), noise(n, n, 6, 6, 131))
    alb = mix(stone * np.where(field > .5, 1.0, .75)[..., None], np.array([.03, .03, .04]), glass)
    alpha = step(1.0, .985, rr)
    save("rose", np.concatenate([alb, alpha[..., None]], -1))
    save("rose_e", col * k[..., None])


def eye():
    """Attic window: a wide pointed eye of glass with bars, tinted by the map's own glow."""
    w, h = 512, 384
    y, x = np.mgrid[0:h, 0:w].astype(float)
    cx, cy = (x - w / 2) / (w / 2), (y - h * .55) / (h * .5)
    lid = np.abs(cy) - (1 - np.abs(cx) ** 1.7) * .80
    glass = 1 - step(-.05, -.02, lid)
    bars = np.maximum.reduce([1 - step(.018, .03, np.abs(cx - k)) for k in (-.62, -.31, 0, .31, .62)] + [1 - step(.03, .05, np.abs(cy - k)) for k in (-.05,)])
    hot = np.exp(-(cx ** 2 / .22 + (cy + .05) ** 2 / .16))
    v = glass * (1 - bars) * (.28 + .85 * hot) * (.8 + .35 * noise(w, h, 12, 12, 140))
    save("eye_e", np.repeat(v[..., None], 3, 2))


def shutter():
    w, h = 256, 512
    y, x = np.mgrid[0:h, 0:w].astype(float)
    dx = np.minimum(x, w - x)
    dy = np.minimum(np.minimum(y, h - y), np.abs(y - h * .52))
    fr = (dx < 30) | (dy < 22)
    p = 30.0
    f = (y % p) / p
    hgt = np.where(fr, 16.0, 2 + 11 * f)
    g = grain(w, h, 150)
    col = mix(hexc("1c2a2a"), hexc("35494a"), g * .6 + .2 * noise(w, h, 30, 30, 151))
    peel = step(.58, .62, noise(w, h, 9, 14, 152) * .7 + noise(w, h, 3, 3, 153) * .3)
    col = mix(col, hexc("5a4c3f"), peel)
    col *= np.where(fr, 1.0, .35 + .75 * f)[..., None]
    ao = gaussian_filter(hgt, 5, mode="nearest") - hgt
    col *= np.clip(1 - np.clip(ao, 0, 10) * .05, .4, 1)[..., None]
    save("shutter", col)
    normal("shutter", gaussian_filter(hgt, .9, mode="nearest") + g, .6, wrap=False)


def paintings():
    """Three dark oils side by side: moonlit hills, a wreck on a black sea, a hooded sitter."""
    w, h = 512, 640
    y, x = np.mgrid[0:h, 0:w].astype(float)
    out = []
    n1 = noise(w, h, 60, 18, 160)
    sky = mix(hexc("101722"), hexc("4c5a62"), np.clip(n1 * 1.1 - .1, 0, 1))
    moon = np.hypot(x - 350, y - 170)
    sky = mix(sky, hexc("efe2b8"), 1 - step(26, 32, moon)) + (np.exp(-moon / 90) * .35)[..., None] * hexc("d8c890")
    for k, (b, amp, c) in enumerate(((380, 60, "2b3230"), (450, 45, "1c2019"), (540, 30, "0f110d"))):
        ridge = b + amp * np.interp(np.arange(w), np.linspace(0, w, 9), np.random.default_rng(20 + k).uniform(-1, 1, 9))
        sky = np.where((y > ridge[None, :])[..., None], mix(hexc(c), hexc(c) * 1.8, noise(w, h, 20, 5, 161 + k)), sky)
    out.append(sky)
    n2 = noise(w, h, 40, 14, 165)
    sea = mix(hexc("1a1512"), hexc("8a6238"), np.clip(1.2 - np.abs(y - 330) / 220, 0, 1) * n2 * 1.3)
    wav = np.sin(y / 9 + np.sin(x / 38 + y / 60) * 2.2) * .5 + .5
    sea = np.where((y > 360)[..., None], mix(hexc("0c1213"), hexc("4d5a50"), (wav ** 4) * .8 * n2), sea)
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    d.polygon([(150, 380), (370, 350), (340, 430), (190, 440)], fill=255)
    for a, b in (((210, 390), (170, 190)), ((280, 380), (262, 150)), ((335, 370), (350, 230))):
        d.line([a, b], fill=255, width=7)
    d.polygon([(262, 170), (275, 300), (210, 290)], fill=190)
    sea = mix(sea, hexc("080706"), np.asarray(im.filter(ImageFilter.GaussianBlur(2))) / 255.0)
    out.append(sea)
    bg = mix(hexc("120d0a"), hexc("4a3420"), np.exp(-((x - 180) ** 2 + (y - 220) ** 2) / (2 * 190 ** 2)))
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    d.polygon([(60, h), (110, 430), (190, 350), (330, 350), (410, 430), (470, h)], fill=255)
    d.ellipse([165, 120, 350, 390], fill=255)
    hood = np.asarray(im.filter(ImageFilter.GaussianBlur(5))) / 255.0
    pic = mix(bg, mix(hexc("0d0a0c"), hexc("3a1c20"), step(260, 60, np.hypot(x - 150, y - 300)) * .8), hood)
    face = np.exp(-(((x - 252) / 46) ** 2 + ((y - 262) / 66) ** 2) ** 2)
    pic = mix(pic, mix(hexc("3a281c"), hexc("b99a72"), step(300, 215, x)), face * .85)
    for ex in (232, 274):
        pic = mix(pic, hexc("120c09"), np.exp(-(((x - ex) / 13) ** 2 + ((y - 250) / 9) ** 2)))
    out.append(pic)
    a = np.concatenate(out, 1)
    a = a * (.9 + .2 * noise(w * 3, h, 3, 1.2, 170))[..., None]
    save("paintings", np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((1536, 640))) / 255.0)


def hedge():
    n, s = 512, 2
    r = np.random.default_rng(4)
    layers = Image.new("RGBA", (n * s, n * s), (18, 24, 14, 255))
    hg = Image.new("L", (n * s, n * s), 0)
    d, dh = ImageDraw.Draw(layers), ImageDraw.Draw(hg)
    for k in range(2600):
        t = k / 2600
        c = mix(hexc("16200f"), hexc("4c5f30"), t * r.uniform(.6, 1))
        if r.random() < .08:
            c = hexc("5e4a26") * (.5 + .6 * t)
        px, py, a, ln = r.random() * n, r.random() * n, r.random() * 6.28, r.uniform(16, 26)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                if -30 < px + ox < n + 30 and -30 < py + oy < n + 30:
                    leaf(d, px + ox, py + oy, a, ln, ln * .24, s, tuple(int(v * 255) for v in c) + (255,))
                    leaf(dh, px + ox, py + oy, a, ln, ln * .24, s, int(40 + 215 * t))
    col = np.asarray(layers.resize((n, n), Image.LANCZOS))[..., :3] / 255.0
    save("hedge", col)
    normal("hedge", gaussian_filter(np.asarray(hg.resize((n, n), Image.LANCZOS)) / 255.0, .8, mode="wrap") * 7, .7)
    card = Image.new("RGBA", (n * s, n * s), (34, 44, 22, 0))
    d = ImageDraw.Draw(card)
    for k in range(420):
        t = k / 420
        x = r.random() * n
        py = n - 10 - abs(r.normal()) * n * .34
        c = mix(hexc("1c2814"), hexc("506334"), t)
        leaf(d, x, py, r.uniform(.3, 2.8), r.uniform(34, 60), 10, s, tuple(int(v * 255) for v in c) + (255,))
    save("hedge_card", np.asarray(card.resize((n, n), Image.LANCZOS)) / 255.0)


def frond():
    """A dead palm frond, stem up the middle."""
    w, h, s = 256, 512, 2
    r = np.random.default_rng(6)
    im = Image.new("RGBA", (w * s, h * s), (90, 72, 40, 0))
    d = ImageDraw.Draw(im)
    for k in range(46):
        t = k / 46
        for sd in (1, -1):
            a = np.radians(90 - sd * (68 - 34 * t + r.uniform(-9, 9)))
            c = mix(hexc("4a3a1e"), hexc("93804a"), r.random())
            leaf(d, w / 2, h - 30 - t * (h - 110), a, (w * .47) * np.sin(np.pi * (.22 + .7 * t)), 5.5, s, tuple(int(v * 255) for v in c) + (255,))
    d.line([(w / 2 * s, h * s), (w / 2 * s, 40 * s)], fill=(94, 74, 40, 255), width=9)
    save("frond", np.asarray(im.resize((w, h), Image.LANCZOS)) / 255.0)


def pane():
    """Old conservatory glass: clear in the middle, moss and dust creeping from the bars."""
    w, h = 256, 256
    y, x = np.mgrid[0:h, 0:w].astype(float)
    d = np.minimum(np.minimum(x, w - x) * 1.2, np.minimum(y, (h - y) * .6))
    dirt = np.clip(1 - d / (18 + 70 * noise(w, h, 16, 16, 180)), 0, 1)
    streak = step(.55, .8, noise(w, h, 3, 60, 181)) * .22
    a = np.clip(.10 + dirt * .72 + streak, 0, .85)
    col = mix(hexc("9fb4b0"), mix(hexc("3e4a2c"), hexc("7d7a62"), noise(w, h, 10, 10, 182)), np.clip(dirt * 1.4, 0, 1))
    save("pane", np.concatenate([col, a[..., None]], -1))


ALL = [siding, floor, darkwood, moulding, paint, wallpaper, wallpaper2, wainscot, coffer, rug, runner, window, rose, eye, shutter, paintings, hedge, frond, pane]
want = sys.argv[1:]
for f in ALL:
    if not want or f.__name__ in want:
        f()
