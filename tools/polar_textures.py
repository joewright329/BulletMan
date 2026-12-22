"""Makes Polar Outpost's own textures (graphics swarm wave 2). Run: python3 tools/polar_textures.py
Everything tiles except the lake map and the sky. No outside images are used, only assets/textures/antarctica."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d, distance_transform_edt, map_coordinates

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
OUT = os.path.join(ROOT, "antarctica")
rng = np.random.default_rng(7)


def noise(h, w, sy, sx=None, seed=0):
    """Tiling smooth noise, 0..1, blobs about sy x sx pixels."""
    sx = sy if sx is None else sx
    r = np.random.default_rng(seed)
    n = gaussian_filter(r.standard_normal((h, w)), (sy, sx), mode="wrap")
    n = (n - n.mean()) / n.std()
    return np.clip(n * 0.22 + 0.5, 0, 1)


def fbm(h, w, s, seed, octs=4, ax=1.0):
    t = 0
    a = 0
    for i in range(octs):
        k = 0.5 ** i
        t = t + noise(h, w, max(s * k, 0.6), max(s * k * ax, 0.6), seed + i) * k
        a += k
    t = t / a
    return np.clip((t - t.mean()) / t.std() * 0.22 + 0.5, 0, 1)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def normal(height, metres, wrap=True, flip=1.0):
    """height in metres, image covers `metres` across; green up."""
    px = metres / height.shape[1]
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * px)
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * px)
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return ((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)


def save(rgb, name, folder=OUT, q=93):
    im = np.clip(rgb, 0, 1) if rgb.dtype != np.uint8 else rgb
    if im.dtype != np.uint8:
        im = (im * 255 + rng.random(im.shape)).clip(0, 255).astype(np.uint8)
    p = os.path.join(folder, name)
    Image.fromarray(im).save(p, quality=q) if name.endswith("jpg") else Image.fromarray(im).save(p)


def mix(a, b, k):
    k = k[..., None] if np.ndim(k) == 2 else k
    return a * (1 - k) + b * k


def col(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


N = 1024
yy, xx = np.mgrid[0:N, 0:N] / N


def ribbed_red():
    """Painted trapezoid cladding, 2.4 m a tile: 8 ribs, a panel lap every 1.2 m."""
    ribs = 8
    p = (xx * ribs) % 1.0
    d = np.abs(p - 0.5)
    rib = 1 - ss(0.13, 0.21, d)                # flat-topped rib
    h = rib * 0.035
    lap = np.minimum(np.abs(xx - 0.0625), np.abs(xx - 0.5625))   # vertical lap in the flat between ribs
    h -= (1 - ss(0.0, 0.0035, lap)) * 0.012
    h += fbm(N, N, 60, 11, 3) * 0.006          # oil-canning
    # screws: two rows
    sy = np.minimum(np.abs(yy - 0.12), np.abs(yy - 0.62)) * 2.4
    sx = np.abs(((xx * ribs + 0.0) % 1.0) - 0.0)
    sx = np.minimum(sx, 1 - sx) * 0.3
    sr = np.hypot(sy, sx)
    screw = 1 - ss(0.010, 0.016, sr)
    h += screw * 0.008
    base = mix(np.ones((N, N, 3)) * col("84271e"), np.ones((N, N, 3)) * col("983325"), fbm(N, N, 90, 21))
    fade = fbm(N, N, 40, 31, 4) * 0.6 + noise(N, N, 160, 5, 32) * 0.4
    base = mix(base, col("ab5a49"), ss(0.45, 1.0, fade) * 0.5)      # sun-faded chalky paint
    base *= (1 - 0.32 * (ss(0.13, 0.19, d) * (1 - ss(0.19, 0.30, d))))[..., None]   # shade at the rib's foot
    base *= (1 + 0.16 * rib)[..., None]
    # dirt that ran down from the screws and laps
    run = noise(N, N, 130, 4, 41)
    base = mix(base, col("4a1812"), ss(0.62, 0.9, run) * 0.45)
    # few chips to grey primer, on the ribs mostly
    ch = fbm(N, N, 7, 51, 4) * 0.62 + fbm(N, N, 80, 57, 2) * 0.38 + 0.06    # in clusters, not everywhere
    base *= (0.93 + 0.14 * fbm(N, N, 3, 58, 3))[..., None]
    chip = ss(0.80, 0.84, ch + rib * 0.05)
    edge = ss(0.77, 0.80, ch + rib * 0.05) * (1 - chip)
    base = mix(base, col("6e716f"), chip * 0.9)
    base = mix(base, col("5a1d14"), edge * 0.6)
    h -= chip * 0.002
    base = mix(base, col("8b8f92"), screw * 0.7)
    base *= (1 - 0.55 * (1 - ss(0.0, 0.004, lap)))[..., None]
    # frost clinging in the flats
    fr = fbm(N, N, 22, 61, 5) * 0.7 + noise(N, N, 90, 10, 66) * 0.3
    base = mix(base, col("d3dce6"), ss(0.5, 1.0, fr) * 0.34 * (1 - rib * 0.7) * (0.55 + 0.9 * (noise(N, N, 2, None, 67) - 0.2)))
    save(base, "hut.jpg")
    save(normal(h, 2.4), "hut_n.png")
    return base


def panels_grey():
    """Flat insulated panels, 2.4 m a tile: 1.2 m wide, sunk joints, rows of fixings."""
    jx = np.minimum(np.minimum(xx, 1 - xx), np.abs(xx - 0.5)) * 2.4
    jy = np.minimum(yy, 1 - yy) * 2.4
    j = np.minimum(jx, jy)
    h = ss(0.006, 0.022, j) * 0.012
    # two shallow stiffening swages across each panel
    for yc in (0.28, 0.72):
        s = np.abs(yy - yc) * 2.4
        inside = ss(0.12, 0.17, jx)
        h += (1 - ss(0.03, 0.055, s)) * 0.010 * inside
    h += fbm(N, N, 70, 12, 3) * 0.004
    fx = np.minimum(np.abs(jx - 0.055), 9)
    fy = np.abs((yy * 6 + 0.5) % 1.0 - 0.5) / 6 * 2.4
    fix = 1 - ss(0.009, 0.014, np.hypot(fx, fy))
    h += fix * 0.005
    pan = (xx > 0.5).astype(float)
    base = np.ones((N, N, 3)) * col("6d7a86")
    base *= (0.94 + 0.12 * pan)[..., None]
    base = mix(base, col("8b97a1"), ss(0.45, 0.9, fbm(N, N, 60, 22)) * 0.6)
    base = mix(base, col("4a545e"), ss(0.58, 0.95, noise(N, N, 150, 5, 42)) * 0.28)
    base = mix(base, col("454e57"), (1 - ss(0.01, 0.12, jy)) * 0.35)
    scr = fbm(N, N, 5, 52, 3, 6.0)
    base = mix(base, col("98a3ac"), ss(0.80, 0.95, scr) * 0.22)
    base *= (1 - 0.6 * (1 - ss(0.004, 0.014, j)))[..., None]
    base = mix(base, col("b9c0c6"), fix * 0.5)
    fr = fbm(N, N, 26, 62, 5)
    base *= (0.94 + 0.12 * fbm(N, N, 3, 59, 3))[..., None]
    base = mix(base, col("d6dee8"), ss(0.5, 1.0, fr) * 0.26 * (0.55 + 0.9 * (noise(N, N, 2, None, 68) - 0.2)))
    save(base, "hutdark.jpg")
    save(normal(h, 2.4), "hutdark_n.png")
    return base


def deck():
    """Steel walkway planks with raised grip studs, 2.4 m a tile: 0.3 m planks."""
    pl = 8
    v = (yy * pl) % 1.0
    jv = np.minimum(v, 1 - v) * 0.3
    row = np.floor(yy * pl)
    h = ss(0.004, 0.014, jv) * 0.012
    gx = (xx * 16 + 0.5 * (row % 2)) % 1.0 - 0.5
    gv = ((v * 2) % 1.0) - 0.5
    r = np.hypot(gx * 0.15, gv * 0.15)
    stud = 1 - ss(0.022, 0.036, r)
    h += stud * 0.007
    r2 = np.random.default_rng(5)
    sh = r2.uniform(0.86, 1.1, pl)[row.astype(int)]
    base = np.ones((N, N, 3)) * col("5f676e") * sh[..., None]
    base = mix(base, col("80888f"), ss(0.45, 0.9, fbm(N, N, 40, 23, 4, 3.0)) * 0.6)
    base = mix(base, col("a4acb2"), stud * 0.45)
    base = mix(base, col("5c4636"), ss(0.62, 1.0, fbm(N, N, 18, 43)) * 0.4)
    base *= (1 - 0.65 * (1 - ss(0.004, 0.013, jv)))[..., None]
    fr = fbm(N, N, 34, 63, 5)
    base = mix(base, col("dbe3ec"), ss(0.5, 1.0, fr) * 0.35 * (0.5 + noise(N, N, 2, None, 69)))
    save(base, "deck.jpg")
    save(normal(h, 2.4), "deck_n.png")
    return base


def liner():
    """Inside walls, 2.4 m a tile: cream painted boards with a thin joint every 0.3 m."""
    b = 8
    p = (xx * b) % 1.0
    j = np.minimum(p, 1 - p) * 0.3
    h = ss(0.002, 0.012, j) * 0.010 + fbm(N, N, 60, 14, 3) * 0.002
    r2 = np.random.default_rng(8)
    sh = r2.uniform(0.93, 1.04, b)[np.floor(xx * b).astype(int)]
    base = np.ones((N, N, 3)) * col("b9ac92") * sh[..., None]
    grain = noise(N, N, 60, 1.2, 24)
    base *= (0.94 + 0.12 * grain)[..., None]
    base = mix(base, col("8d7c60"), ss(0.5, 1.0, fbm(N, N, 70, 44, 4)) * 0.35)
    base *= (0.95 + 0.1 * fbm(N, N, 3, 54, 3))[..., None]
    base *= (1 - 0.6 * (1 - ss(0.002, 0.009, j)))[..., None]
    save(base, "liner.jpg")
    save(normal(h, 2.4), "liner_n.png")
    return base


def snow_wind():
    """RG = slope of wind-carved ridges (0.5 = flat), B = their height, for a 12 m tile."""
    M = 1024
    n = 0
    y, x = np.mgrid[0:M, 0:M]
    warp = (noise(M, M, 90, 120, 71) - 0.5) * 70
    for i, (sy, sx, a) in enumerate([(26, 130, 1.0), (11, 60, 0.55), (5, 26, 0.22)]):
        r = noise(M, M, sy, sx, 72 + i)
        r = map_coordinates(r, [(y + warp) % M, x], order=1, mode="wrap")
        r = 1 - np.abs(r * 2 - 1) if i < 2 else r
        n = n + r * a
    n = (n - n.min()) / (n.max() - n.min())
    # steeper on the lee side: skew the ridges down-wind
    sk = map_coordinates(n, [(y - n * 26) % M, x], order=1, mode="wrap")
    sk = gaussian_filter(sk, 1.6, mode="wrap")
    px = 12.0 / M
    amp = 0.22
    dx = (np.roll(sk, -1, 1) - np.roll(sk, 1, 1)) / (2 * px) * amp
    dy = (np.roll(sk, -1, 0) - np.roll(sk, 1, 0)) / (2 * px) * amp
    save(np.stack([np.clip(dx * 0.5 + 0.5, 0, 1), np.clip(dy * 0.5 + 0.5, 0, 1), sk], -1), "snow_wind.png")


def lake():
    """The frozen lake, 56 x 22 m: R = pressure cracks, G = snow and frost lying on it, B = how deep and clear."""
    W, H = 2048, 800
    s = W / 56.0
    crack = np.zeros((H, W))
    r = np.random.default_rng(19)

    def walk(x, y, a, length, w, depth):
        nonlocal crack
        n = int(length)
        t = 0.0
        for i in range(n):
            t = t * 0.93 + r.normal(0, 0.035)
            a2 = a + t
            x += np.cos(a2)
            y += np.sin(a2)
            xi, yi = int(x), int(y)
            if not (0 <= xi < W and 0 <= yi < H):
                return
            ww = w * (1 - 0.7 * i / n)
            rr = int(np.ceil(ww)) + 1
            ys, xs = slice(max(yi - rr, 0), yi + rr + 1), slice(max(xi - rr, 0), xi + rr + 1)
            gy, gx = np.mgrid[ys, xs] if False else np.meshgrid(np.arange(ys.start, min(ys.stop, H)), np.arange(xs.start, min(xs.stop, W)), indexing="ij")
            v = np.clip(ww + 0.5 - np.hypot(gx - x, gy - y), 0, 1) * min(1.0, 0.45 + 0.3 * w)
            crack[gy, gx] = np.maximum(crack[gy, gx], v)
            if depth < 3 and r.random() < 0.011:
                walk(x, y, a2 + r.choice([-1, 1]) * r.uniform(0.5, 1.2), length * r.uniform(0.25, 0.55), max(w * 0.6, 0.7), depth + 1)

    for i in range(9):
        side = i % 4
        x, y, a = [(0, r.uniform(0, H), r.uniform(-0.5, 0.5)), (W - 1, r.uniform(0, H), np.pi + r.uniform(-0.5, 0.5)),
                   (r.uniform(0, W), 0, np.pi / 2 + r.uniform(-0.7, 0.7)), (r.uniform(0, W), H - 1, -np.pi / 2 + r.uniform(-0.7, 0.7))][side]
        walk(x, y, a, r.uniform(900, 1700), r.uniform(1.8, 3.4), 0)
    for i in range(5):    # star breaks
        x, y = r.uniform(150, W - 150), r.uniform(100, H - 100)
        a0 = r.uniform(0, 6.28)
        for k in range(7):
            walk(x, y, a0 + k * 0.9 + r.uniform(-0.2, 0.2), r.uniform(70, 230), 1.3, 2)
    crack = np.clip(crack + gaussian_filter(crack, 3.0) * 0.9 + gaussian_filter(crack, 14.0) * 0.8, 0, 1)
    y, x = np.mgrid[0:H, 0:W]
    edge = np.minimum(np.minimum(x, W - x), np.minimum(y, H - y)) / s     # metres in from the map's edge
    shore = fbm(H, W, 95, 81, 5)
    lie = 1 - ss(1.2, 2.5, edge + (shore - 0.5) * 6.0)                       # snow over the shore
    st = fbm(H, W, 26, 91, 5, 4.0)                                         # wind-blown streaks
    frost = ss(0.60, 0.88, st) * 0.85
    g = np.clip(np.maximum(lie, frost), 0, 1)
    b = fbm(H, W, 120, 101, 4)
    save(np.stack([crack, g, b], -1), "lake.png")


def windows():
    """Four lit windows in a row (top) and the same panes seen from inside (bottom): glow colours."""
    w, h = 256, 192
    im = np.zeros((h * 2, w * 4, 3))
    y, x = np.mgrid[0:h, 0:w]
    u, v = x / w, y / h
    for k in range(4):
        n1 = fbm(h, w, 14, 200 + k, 5)
        rim = np.minimum(np.minimum(u, 1 - u) * 1.35, np.minimum(v, 1 - v))
        frost = ss(0.0, 1.0, np.clip(1.15 - rim * 5.5 + (n1 - 0.5) * 1.6, 0, 1))
        lampx = [0.3, 0.7, 0.5, 0.62][k]
        warm = np.exp(-((u - lampx) ** 2 * 4 + (v - 0.25) ** 2 * 5))
        c = mix(np.ones((h, w, 3)) * col("a4561c"), np.ones((h, w, 3)) * col("ffd89a"), np.clip(warm * 1.05, 0, 1))
        # shapes inside: shelf and things on it, a blind half down
        sil = 0.62 * ss(0.62, 0.95, v)
        cw = [0.20, 0.13, 0.26, 0.16][k] + 0.05 * v
        cur = np.maximum(1 - ss(cw - 0.03, cw, u), ss(1 - cw, 1 - cw + 0.03, u))
        fold = 0.62 + 0.22 * np.sin(u * 95 + 2.0 * np.sin(v * 3))
        if k in (1, 3):
            bl = v < [0, 0.34, 0, 0.5][k]
            c[bl] = mix(c, col("d99a55"), np.full((h, w), 0.6))[bl] * (0.72 + 0.28 * (np.sin(v * h * 0.42) > -0.3))[bl][:, None]
        c = c * (1 - sil)[..., None]
        c = mix(c, c * fold[..., None] * col("e8a878"), cur)
        c = mix(c, col("ffe3b8") * 0.72, frost * 0.55)
        mull = (np.abs(u - 0.5) < 0.018) | (np.abs(v - 0.44) < 0.022)
        c[mull] *= 0.10
        im[:h, k * w:(k + 1) * w] = c
        day = mix(np.ones((h, w, 3)) * col("6f9cc8"), np.ones((h, w, 3)) * col("cfe2f4"), np.clip(1.2 - v * 1.1, 0, 1))
        day = mix(day, col("eaf3fb"), frost * 0.8)
        day[mull] *= 0.12
        im[h:, k * w:(k + 1) * w] = day ** 1.6 * 0.55
    save(im, "windows.png")


def sky():
    """A clear cold evening: 360 degrees, horizon at 0.86 down. The sun sits where the map's sun light does.
    Drawn in strips, so it needs little memory."""
    W, H = 4096, 1024
    HV = 0.86
    az = np.radians(62.0)      # clockwise from -Z; the map turns its sun light to match
    el = np.radians(20.0)
    M = 1024
    big = gaussian_filter(fbm(M, M, 60, 401, 4, 0.45), 2.5, mode="wrap").astype(np.float32)
    fine = fbm(M, M, 20, 411, 5, 0.3).astype(np.float32)
    bankmap = fbm(256, 2048, 22, 421, 5, 3.5).astype(np.float32)
    s = np.array([np.sin(az) * np.cos(el), np.sin(el), -np.cos(az) * np.cos(el)], np.float32)
    out = np.zeros((H, W, 3), np.uint8)
    x = ((np.arange(W) + 0.5) / W).astype(np.float32)
    y = ((np.arange(H) + 0.5) / H).astype(np.float32)
    e = np.where(y <= HV, (1 - y / HV) * np.pi / 2, -(y - HV) / (1 - HV) * np.pi / 2).astype(np.float32)
    for y0 in range(0, H, 64):
        A, E = np.meshgrid((x - 0.5) * 2 * np.pi, e[y0:y0 + 64])
        dx, dy, dz = np.sin(A) * np.cos(E), np.sin(E), -np.cos(A) * np.cos(E)
        ang = np.degrees(np.arccos(np.clip(dx * s[0] + dy * s[1] + dz * s[2], -1, 1)))
        up = np.clip(dy, 0, 1)
        toward = np.clip((np.cos(A - az) + 1) / 2, 0, 1)
        one = np.ones(A.shape + (3,), np.float32)
        c = mix(one * col("86abd0"), one * col("33629c"), ss(0.05, 0.95, up))
        low = mix(one * col("b9c0da"), one * col("f7d3a4"), ss(0.45, 1.0, toward))
        c = mix(c, low, np.exp(-up * 6.0) * 0.92)
        c = mix(c, col("d6b2c2"), np.exp(-((up - 0.14) / 0.07) ** 2) * (1 - ss(0.1, 0.6, toward)) * 0.45)   # pink band opposite the sun
        c = mix(c, col("8b9fc6"), np.exp(-(up / 0.05) ** 2) * (1 - ss(0.1, 0.55, toward)) * 0.55)
        # thin high cloud: streaks on a flat layer, so they run together toward the horizon
        t = 1.0 / (up + 0.16)
        rot = np.radians(28)
        px, pz = dx * t, dz * t
        qx, qy = px * np.cos(rot) - pz * np.sin(rot), px * np.sin(rot) + pz * np.cos(rot)
        def look(im, k):
            return map_coordinates(im, [(qy * k) % (M - 1), (qx * k) % (M - 1)], order=1)
        cl = ss(0.40, 0.95, look(big, 70) * 0.68 + look(fine, 120) * 0.32) * ss(0.04, 0.22, up)
        lit = mix(one * col("d5e0ee"), one * col("fff0da"), np.exp(-ang / 40))
        c = mix(c, lit, cl * 0.62)
        bank = map_coordinates(bankmap, [np.clip(up * 800, 0, 255), np.broadcast_to(x * 2047, A.shape)], order=1)
        bk = ss(0.35, 0.75, bank) * np.exp(-((up - 0.15) / 0.07) ** 2)
        c = mix(c, mix(one * col("9fb0ce"), one * col("ffe3c0"), ss(0.6, 1.0, toward)), bk * 0.6)
        # the sun, its glow, a faint 22 degree ring and soft sun dogs
        c = c + np.exp(-ang / 10.0)[..., None] * col("ffc988") * 0.30 + np.exp(-ang / 2.4)[..., None] * col("fff0cf") * 0.45
        ring = np.exp(-((ang - 22) / 1.3) ** 2) + 0.5 * np.exp(-np.clip(ang - 22, 0, 99) / 4.0) * (ang > 22)
        c = c + ring[..., None] * col("ffe9d0") * 0.04
        side = np.abs(np.degrees((A - az + np.pi) % (2 * np.pi) - np.pi))
        dog = np.exp(-(np.degrees(E - el) / 2.2) ** 2) * (np.exp(-((side - 23.2) / 1.6) ** 2) + 0.4 * np.exp(-np.clip(side - 23.2, 0, 99) / 4.0) * (side > 23.2))
        c = c + dog[..., None] * col("ffd3a0") * 0.10
        c = mix(c, col("fffaf0"), 1 - ss(0.5, 0.85, ang))
        ground = mix(one * col("a8bad6"), one * col("e0d2c6"), ss(0.5, 1.0, toward))
        c = np.where((E < 0)[..., None], ground, c)
        out[y0:y0 + 64] = (np.clip(c, 0, 1) * 254 + rng.random(c.shape)).astype(np.uint8)
    save(out, "antarctica.jpg", os.path.join(ROOT, "sky"), 95)


if __name__ == "__main__":
    for f in (ribbed_red, panels_grey, deck, liner):
        b = f()
        lin = np.where(b <= 0.04045, b / 12.92, ((np.clip(b, 0, 1) + 0.055) / 1.055) ** 2.4)
        m = b.mean((0, 1)).clip(0, 1)
        print(f.__name__, "mean linear %.3f" % (lin * [0.3, 0.5, 0.2]).sum(-1).mean(), "colour", "".join("%02x" % int(v * 255) for v in m))
    snow_wind()
    lake()
    windows()
    sky()
