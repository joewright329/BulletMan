"""Makes Head Office's own surface textures (graphics swarm, 2026-12-22): python3 tools/office_textures.py
Clean ceiling tiles, painted walls, carpet tiles, veneer, fabric, blinds, asphalt, brick, painted steel,
corrugated iron, tower fronts, wall art, a ceiling stain and the sky with the city on its horizon."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
OUT = os.path.join(ROOT, "office")
N = 1024
rng = np.random.default_rng(7)


def noise(sx, sy=None, n=N, m=None):
    a = gaussian_filter(rng.standard_normal((n, m or n)), (sy or sx, sx), mode="wrap")
    return a / a.std()


def fbm(s, octs=4, n=N, m=None):
    out = 0.0
    for i in range(octs):
        out = out + noise(max(s / 2 ** i, 0.5), n=n, m=m) * 0.55 ** i
    return out / np.std(out)


def save(name, rgb, h=None, k=1.0, q=90):
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    p = os.path.join(OUT, name + ".jpg")
    Image.fromarray(rgb).save(p, quality=q)
    imp(p, "wall.jpg.import")
    lin = (rgb / 255.0) ** 2.2
    print(name, "mean linear %.3f" % (lin @ [0.3, 0.5, 0.2]).mean(), "hex %02x%02x%02x" % tuple(int(v) for v in rgb.reshape(-1, 3).mean(0)))
    if h is not None:
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
        nrm = np.stack([-gx, gy, np.ones_like(h)], -1)   # Godot normal maps: green up
        nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
        p = os.path.join(OUT, name + "_n.png")
        Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(p)
        imp(p, "wall_n.png.import")


def imp(path, like):
    """Same import settings as the map's other textures; Godot fills in the rest."""
    dst = path + ".import"
    if os.path.exists(dst):
        return
    src = open(os.path.join(OUT, like)).read()
    params = src[src.index("[params]"):]
    rel = "res://assets/textures/" + os.path.relpath(path, ROOT)
    open(dst, "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n%s' % (rel, params))


def flat(col, v):
    return np.array(col, float)[None, None, :] * (1.0 + v[..., None])


yy, xx = np.mgrid[0:N, 0:N]


def ceiling():
    T = 256
    u, v = xx % T, yy % T
    e = np.minimum(np.minimum(u, T - 1 - u), np.minimum(v, T - 1 - v)).astype(float)
    shade = rng.normal(0, 0.012, (4, 4))[yy // T, xx // T]
    pits = np.clip(noise(1.6) - 1.7, 0, 1) + 0.6 * np.clip(noise(3.0, 1.3) - 1.9, 0, 1)
    c = flat((222, 221, 215), shade + 0.008 * noise(20) - 0.13 * gaussian_filter(pits, 0.7, mode="wrap"))
    bar = np.clip((6.0 - e) / 1.5, 0, 1)
    dark = np.exp(-((e - 9.0) / 3.0) ** 2)
    c *= (1 - 0.14 * dark - 0.06 * np.exp(-e / 26.0))[..., None]
    c = c * (1 - bar[..., None]) + np.array([205, 207, 208.0]) * bar[..., None]
    h = np.where(e < 7, 2.5, 0.0) + 1.5 * np.clip((e - 10) / 10.0, 0, 1) - 1.2 * pits
    save("ceiling", c, gaussian_filter(h, 1.2, mode="wrap"), 0.35)


def wall():
    st = noise(2.2) * 0.5 + noise(5) * 0.5
    c = flat((226, 224, 218), 0.010 * noise(140) + 0.006 * noise(40, 90) + 0.007 * st)
    save("wall", c, gaussian_filter(st, 1.0, mode="wrap"), 0.10)


def tiles_of(base, n, seed_amp, accent=None, name="", rough=0.10):
    T = N // n
    ti, tj = yy // T, xx // T
    turn = (ti + tj) % 2 == 0
    amp = rng.normal(0, seed_amp, (n, n))[ti, tj]
    rib_h = np.sin(xx * 2 * np.pi / 8.0)
    rib_v = np.sin(yy * 2 * np.pi / 8.0)
    rib = np.where(turn, rib_h, rib_v)
    fuzz = noise(0.9)
    u, v = xx % T, yy % T
    e = np.minimum(np.minimum(u, T - 1 - u), np.minimum(v, T - 1 - v)).astype(float)
    seam = np.exp(-e / 2.2)
    c = flat(base, amp + 0.05 * rib + rough * fuzz * 0.6 + 0.03 * noise(50) + np.where(turn, 0.035, -0.035) - 0.22 * seam)
    if accent is not None:
        for (a, b) in accent[1]:
            m = (ti == a) & (tj == b)
            c[m] = (flat(accent[0], amp + 0.05 * rib + rough * fuzz * 0.6 - 0.22 * seam))[m]
    save(name, c, gaussian_filter(rib * 1.0 + fuzz * 0.8 - seam * 3, 0.8, mode="wrap"), 0.22)


def desk():
    # The veneer photo with its four coffee rings (the same four on every desk) taken out.
    src = np.array(Image.open(os.path.join(OUT, "desk.jpg")).convert("RGB")).astype(float)
    w = np.zeros((N, N))
    for cx, cy in [(240, 185), (820, 190), (170, 845), (785, 850)]:
        w = np.maximum(w, np.clip((150 - np.hypot(xx - cx, yy - cy)) / 30.0, 0, 1))
    fill = np.roll(src, 300, axis=1)
    fill2 = np.roll(src, -290, axis=1)
    use = np.where((np.roll(w, 300, axis=1) > 0)[..., None], fill2, fill)
    c = src * (1 - w[..., None]) + use * w[..., None]
    c *= (1 + 0.05 * noise(120, 3) + 0.03 * noise(60, 1.2))[..., None]
    save("veneer", c, noise(60, 1.5) * 0.6, 0.12)


def partition():
    a = np.sin(xx * 2 * np.pi / 6.4) * np.sin(yy * 2 * np.pi / 6.4)
    slub = noise(9, 0.9) * 0.5 + noise(0.9, 9) * 0.5
    c = flat((104, 122, 132), 0.07 * a + 0.055 * slub + 0.05 * noise(1.0) + 0.02 * noise(90))
    save("partition", c, a + slub * 0.6, 0.18)


def blind():
    T = 64
    t = (yy % T) / T
    c = flat((226, 220, 204), 0.10 * np.cos((t - 0.35) * 2 * np.pi) - 0.45 * np.exp(-((t - 0.97) / 0.05) ** 2) + 0.012 * noise(80, 2))
    for x0 in (128, 640):
        c *= (1 - 0.25 * np.exp(-((xx - x0) / 3.0) ** 2))[..., None]
    save("blind", c)


def brick():
    # The foundry's brick, calmer: less soot, browner, mortar less stark.
    s = np.array(Image.open(os.path.join(ROOT, "steel_mill", "brick.jpg")).convert("RGB")).astype(float)
    lum = s.mean(-1, keepdims=True)
    low = gaussian_filter(lum[..., 0], 40, mode="wrap")[..., None]
    c = (s * 0.5 + lum * 0.5) * (120.0 / low)
    m = c.mean((0, 1), keepdims=True)
    c = m + (c - m) * 0.55
    c = c * np.array([1.06, 0.98, 0.90])
    Image.open(os.path.join(ROOT, "steel_mill", "brick_n.png")).save(os.path.join(OUT, "brick_n.png"))
    imp(os.path.join(OUT, "brick_n.png"), "wall_n.png.import")
    save("brick", c)


def asphalt():
    st = noise(1.6)
    stones = np.clip(st - 0.6, 0, 2)
    big = fbm(120, 4)
    cr = np.abs(fbm(90, 5))
    crack = np.exp(-(cr / 0.018) ** 2) * (noise(130) > 0.3)
    crack = gaussian_filter(crack.astype(float), 0.8, mode="wrap")
    c = flat((92, 93, 96), 0.13 * stones + 0.05 * noise(0.8) + 0.055 * big - 0.55 * crack)
    save("asphalt", c, stones * 1.5 - crack * 6 + noise(0.9) * 0.5, 0.25)


def paintsteel():
    big = fbm(70, 4)
    drip = noise(2.0, 60)
    rust = np.clip((fbm(30, 6) - 2.7) * 2.5, 0, 0.5)[..., None]
    c = flat((132, 142, 150), 0.03 * big + 0.03 * drip + 0.012 * noise(1.0))
    r = flat((112, 74, 50), 0.16 * noise(3))
    c = c * (1 - rust) + r * rust
    save("paintsteel", c, rust[..., 0] * -1.5 + noise(5) * 0.15, 0.4)


def container():
    P = 128
    t = (xx % P) / P
    h = np.clip((np.abs(t - 0.5) - 0.17) / 0.10, 0, 1)
    rust = np.clip((fbm(30, 6) - 2.4) * 2.5, 0, 0.5)
    streak = np.clip(noise(3.0, 90) - 1.2, 0, 1)
    c = flat((158, 162, 164), 0.02 * fbm(90, 3) - 0.10 * (1 - h) - 0.12 * streak + 0.01 * noise(1))
    r = flat((120, 82, 58), 0.15 * noise(3))
    c = c * (1 - rust[..., None]) + r * rust[..., None]
    save("container", c, gaussian_filter(h, 2, mode="wrap") * 22, 0.35)


def tower():
    # 16 m square: 4 floors, 8 bays
    fh, bw = N // 4, N // 8
    fl, by = yy // fh, xx // bw
    v, u = (yy % fh) / fh, (xx % bw) / bw
    glass = (v > 0.26) & (u > 0.06) & (u < 0.94)
    shade = rng.normal(0, 0.10, (4, 8))[fl, by]
    grad = 0.25 * (0.6 - v)
    cl = 0.12 * noise(160, 70)
    c = flat((104, 124, 140), shade + grad + cl)
    lit = (rng.random((4, 8)) < 0.09)[fl, by]
    c[lit] = np.array([196, 176, 138]) * (0.75 + 0.35 * v[lit][:, None])
    blindy = (rng.random((4, 8)) < 0.3)[fl, by] & (v < 0.5)
    c[blindy] = np.array([150, 158, 162])
    fr = flat((142, 147, 150), 0.02 * noise(3))
    sp = flat((92, 103, 112), 0.02 * noise(3))
    c = np.where(glass[..., None], c, np.where((v <= 0.22)[..., None] & (v > 0.04)[..., None], sp, fr))
    save("tower", c, np.where(glass, 0.0, 3.0), 0.2)


def art():
    n = 512
    y, x = np.mgrid[0:n, 0:n] / n
    out = np.zeros((n * 2, n * 2, 3))
    pal = [[(232, 224, 208), (38, 74, 90), (204, 120, 62), (226, 186, 116)], [(226, 226, 220), (60, 66, 76), (150, 60, 50), (180, 186, 188)],
           [(28, 48, 62), (66, 122, 132), (226, 200, 150), (208, 104, 66)], [(236, 230, 218), (92, 112, 86), (54, 66, 60), (210, 170, 110)]]
    for i, p in enumerate(pal):
        p = [np.array(k, float) for k in p]
        g = gaussian_filter(rng.standard_normal((n, n)), 40)
        g /= g.std()
        a = np.tile(p[0], (n, n, 1))
        if i == 0:
            a[y > 0.62 + 0.05 * g] = p[1]
            a[np.hypot(x - 0.6, y - 0.4) < 0.2] = p[2]
            a[(y > 0.75 + 0.04 * g)] = p[3]
        elif i == 1:
            for k in range(7):
                m = (x > 0.08 + k * 0.125) & (x < 0.15 + k * 0.125) & (y > 0.2 + 0.08 * np.sin(k * 2.1)) & (y < 0.85 - 0.1 * np.cos(k * 1.7))
                a[m] = p[1 + k % 3]
        elif i == 2:
            for k in range(6):
                a[y > 0.3 + k * 0.11 + 0.05 * np.sin(x * 7 + k) + 0.02 * g] = p[1] * (1 - k * 0.12)
            a[np.hypot(x - 0.35, y - 0.22) < 0.09] = p[2]
        else:
            a[(x + 0.05 * g) + y > 1.05] = p[1]
            a[(x + 0.05 * g) - y > 0.35] = p[3]
            a[np.hypot(x - 0.3, y - 0.65) < 0.17] = p[2]
        tex = rng.standard_normal((n, n))
        a *= (1 + 0.03 * gaussian_filter(tex, 1.2) / 0.3 + 0.03 * g)[..., None]
        out[(i // 2) * n:(i // 2 + 1) * n, (i % 2) * n:(i % 2 + 1) * n] = a
    save("art", out)


def stain():
    n = 256
    y, x = np.mgrid[0:n, 0:n] / n - 0.5
    g = gaussian_filter(rng.standard_normal((n, n)), 16)
    g = g / g.std() + 0.4 * noise(6, n=n)
    r = np.hypot(x, y) * 2 + 0.07 * g
    a = 0.26 * np.clip((0.72 - r) / 0.1, 0, 1) + 0.45 * np.exp(-((r - 0.68) / 0.035) ** 2) + 0.25 * np.exp(-((r - 0.42) / 0.03) ** 2)
    a *= np.clip((0.98 - np.maximum(abs(x), abs(y)) * 2) / 0.05, 0, 1)
    im = np.zeros((n, n, 4), np.uint8)
    im[..., 0], im[..., 1], im[..., 2] = 122, 92, 54
    im[..., 3] = np.clip(a, 0, 1) * 255
    p = os.path.join(OUT, "stain.png")
    Image.fromarray(im).save(p)
    imp(p, "wall.jpg.import")


def sky():
    W, H = 4096, 2048
    HZ = H // 2                      # horizon row; rows are even steps of angle up and down
    v, u = np.mgrid[0:H, 0:W].astype(np.float32)
    el = (HZ - v) / HZ * 90.0        # degrees
    az = (u + 0.5) / W * 360.0       # photo_sky: u = atan(x, -z)/360 + 0.5
    sun_az = (np.degrees(np.arctan2(-0.766, -0.643)) + 180.0) % 360.0
    d_az = (az - sun_az + 180) % 360 - 180
    near = np.exp(-(d_az / 70.0) ** 2) * np.exp(-((el - 20) / 32.0) ** 2)
    core = np.exp(-(d_az / 16.0) ** 2) * np.exp(-((el - 26) / 11.0) ** 2)
    t = np.clip(el / 70.0, 0, 1)[..., None]
    base = np.array([196, 206, 214.0]) * (1 - t) ** 1.3 + np.array([96, 126, 160.0]) * (1 - (1 - t) ** 1.3)
    base = base + near[..., None] * np.array([48, 30, 2.0]) + core[..., None] * np.array([40, 34, 22.0])
    # clouds laid on a flat ceiling: sample a tiling noise by perspective
    n = fbm(60, 6)
    n2 = fbm(36, 5)
    r = 1.0 / np.maximum(np.tan(np.radians(np.maximum(el, 2.0))), 0.02)
    a = np.radians(az)
    r = np.minimum(r, 16.0)
    px, pz = np.sin(a) * r, np.cos(a) * r
    def samp(t_, k, off):
        return t_[((pz * k + off) % N).astype(int), ((px * k + off * 2) % N).astype(int)]
    cl = samp(n, 95, 100)
    fade = np.clip((el - 5) / 10, 0, 1)
    cov = gaussian_filter(np.clip((cl + 0.35) / 1.1, 0, 1), 1.2) * fade
    lo = gaussian_filter(samp(n2, 60, 400), 1.5)
    ccol = np.array([176, 182, 190.0]) + lo[..., None] * 11 + near[..., None] * np.array([60, 42, 18.0]) + core[..., None] * 40
    edge = cov * (1 - cov) * 4
    ccol = ccol + edge[..., None] * (14 + 40 * near[..., None])
    c = base * (1 - cov[..., None] * 0.85) + ccol * cov[..., None] * 0.85
    # the city photo on the horizon: half of it is one repeat, 45 degrees wide
    ph = np.array(Image.open(os.path.join(ROOT, "backdrop", "city.jpg")).convert("RGB").resize((1024, 500))).astype(np.float32)[:, :512]
    band = np.concatenate([ph, ph[:, ::-1]], 1)
    band = np.tile(band, (1, W // 1024, 1))
    top, bot = 215, 500              # photo rows used
    hz_row = 372                     # photo row that sits on the horizon
    y0 = HZ - (hz_row - top)
    seg = band[top:bot]
    dark = np.clip((178 - seg.mean(-1)) / 45.0, 0, 1)
    dark = gaussian_filter(dark, 1.0)
    dark[:20] *= np.linspace(0, 1, 20)[:, None]
    hz = 0.80 + 0.35 * np.sin(np.radians(az[0]) * 3 + 1.0)[None, :, None]   # haze drifts, so repeats differ
    lit = near[HZ, :][None, :, None]
    sc = seg * (1.02 + 0.25 * lit) + np.array([34, 22, 6]) * lit
    haze = np.array([186, 196, 205.0]) + np.array([44, 26, 4]) * lit
    sc = sc * 0.92 * np.clip(hz, 0.7, 1.1) + haze * (1 - 0.92 * np.clip(hz, 0.7, 1.1))
    c[y0:y0 + seg.shape[0]] = c[y0:y0 + seg.shape[0]] * (1 - dark[..., None]) + sc * dark[..., None]
    # below the photo: streets lost in haze, darker straight down
    y1 = y0 + seg.shape[0]
    k = np.linspace(0, 1, H - y1)[:, None, None]
    last = gaussian_filter(c[y1 - 40:y1].mean(0), (60, 0), mode="wrap")[None]
    lowc = last * (1 - k) + np.array([70, 78, 84.0]) * k
    c[y1:] = lowc
    m = np.clip(np.arange(60) / 60.0, 0, 1)[:, None, None]
    c[y1 - 60:y1] = c[y1 - 60:y1] * (1 - m) + last * m
    p = os.path.join(ROOT, "sky", "office.jpg")
    Image.fromarray(np.clip(c + rng.normal(0, 0.6, c.shape), 0, 255).astype(np.uint8)).save(p, quality=88)
    imp(p, "wall.jpg.import")


if __name__ == "__main__":
    ceiling()
    wall()
    tiles_of((82, 96, 110), 4, 0.035, None, "carpet")
    tiles_of((116, 112, 108), 4, 0.05, ((70, 100, 108), [(0, 2), (2, 1), (3, 3)]), "carpet2")
    desk(); partition(); blind(); brick(); asphalt(); paintsteel(); container(); tower(); art(); stain(); sky()
