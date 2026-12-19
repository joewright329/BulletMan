"""Renders BulletMan's fire and smoke flipbooks: an animated 3D volume (noise-shaped
fireball or smoke puff) ray-marched with light and self-shadowing, frame by frame,
packed into one sprite sheet for Godot. Original and free: numpy + Pillow only.

    python3 volume_flipbook.py --kind fireball --out assets/fx/fireball.png
    python3 volume_flipbook.py --kind smoke --out assets/fx/smoke.png

The sheet is 6 x 6 frames with straight alpha. In Godot: a billboard particle
material with particles_anim_h_frames = particles_anim_v_frames = 6, played once over
each particle's life (scripts/art/fx_tex.gd flipbook_mat).

(Blender's smoke simulator was the first plan, but the Blender build that runs here
crashes when it bakes smoke, so the volumes are made directly instead.)
"""
import argparse

import numpy as np
from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("--kind", default="fireball")
ap.add_argument("--out", required=True)
ap.add_argument("--grid", type=int, default=176)    # voxels across (x, y); depth is half
ap.add_argument("--size", type=int, default=256)    # pixels per frame in the sheet
ap.add_argument("--cols", type=int, default=6)
ap.add_argument("--seed", type=int, default=7)
args = ap.parse_args()

rng = np.random.default_rng(args.seed)
LAT = 32
lattice = rng.random((LAT, LAT, LAT), dtype=np.float32) * 2.0 - 1.0


def vnoise(x, y, z):
    """Smooth 3D value noise in -1..1, periodic every LAT units."""
    xi = np.floor(x).astype(np.int32)
    yi = np.floor(y).astype(np.int32)
    zi = np.floor(z).astype(np.int32)
    fx = x - xi
    fy = y - yi
    fz = z - zi
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    fz = fz * fz * (3 - 2 * fz)
    xi %= LAT
    yi %= LAT
    zi %= LAT
    x1 = (xi + 1) % LAT
    y1 = (yi + 1) % LAT
    z1 = (zi + 1) % LAT
    L = lattice
    c00 = L[xi, yi, zi] * (1 - fx) + L[x1, yi, zi] * fx
    c10 = L[xi, y1, zi] * (1 - fx) + L[x1, y1, zi] * fx
    c01 = L[xi, yi, z1] * (1 - fx) + L[x1, yi, z1] * fx
    c11 = L[xi, y1, z1] * (1 - fx) + L[x1, y1, z1] * fx
    c0 = c00 * (1 - fy) + c10 * fy
    c1 = c01 * (1 - fy) + c11 * fy
    return c0 * (1 - fz) + c1 * fz


def fbm(x, y, z, octaves=4):
    total = np.zeros_like(x)
    amp = 0.5
    f = 1.0
    for o in range(octaves):
        total += vnoise(x * f + o * 7.1, y * f + o * 3.3, z * f + o * 5.7) * amp
        f *= 2.03
        amp *= 0.5
    return total


def ramp(t, stops):
    """Colour ramp: t (array 0..1) through [(pos, (r, g, b)), ...]."""
    out = np.zeros(t.shape + (3,), dtype=np.float32)
    pos = [s[0] for s in stops]
    for c in range(3):
        out[..., c] = np.interp(t, pos, [s[1][c] for s in stops])
    return out


def soften(a, axis, r):
    """Box blur along one axis (radius r), edges clamped."""
    pad = [(0, 0)] * a.ndim
    pad[axis] = (r + 1, r)
    c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return (hi - lo) / (2 * r + 1)


N = args.grid
D = N // 2
xs = np.linspace(-1, 1, N, dtype=np.float32)
zs = np.linspace(-0.55, 0.55, D, dtype=np.float32)
# Grid axes: [y (rows, top first), x (cols), z (depth, front first)]
Y, X, Z = np.meshgrid(-xs, xs, zs, indexing="ij")
dz = float(zs[1] - zs[0])
dy = float(xs[1] - xs[0])

FIRE = args.kind == "fireball"
frames = args.cols * args.cols
tiles = []
for i in range(frames):
    t = i / (frames - 1)
    if FIRE:
        grow = 1.0 - (1.0 - min(t * 1.6, 1.0)) ** 3
        R = 0.2 + 0.4 * grow + 0.1 * t
        cy = -0.4 + 0.45 * t ** 1.3            # rises as it burns
        sx = 1.0 + 0.25 * t                     # spreads a little wider than tall
        flow = t * 2.2
    else:
        grow = 1.0 - (1.0 - t) ** 2
        R = 0.3 + 0.5 * grow
        cy = -0.3 + 0.25 * t
        sx = 1.0 + 0.2 * t
        flow = t * 1.6
    px = X / sx
    py = Y - cy
    r = np.sqrt(px * px + py * py + Z * Z)
    s = 2.6 / max(R, 0.3)
    # Billows: big lumps that churn and drift upwards over time.
    n = fbm(X * s + 11.0, Y * s - flow * 1.5 + 23.0, Z * s + flow * 0.6 + 5.0)
    detail = fbm(X * s * 2.7 + 3.0, Y * s * 2.7 - flow * 3.0, Z * s * 2.7 + 9.0, 3)
    edge = R * (1.0 + 0.55 * n + 0.18 * detail) - r
    dens = np.clip(edge / (0.1 * R + 0.02), 0.0, 1.0)
    dens = dens * np.clip(0.75 + 0.6 * n + 0.3 * detail, 0.15, 1.3)
    if FIRE:
        fade = np.clip(1.0 - (t - 0.55) / 0.45, 0.0, 1.0) if t > 0.55 else 1.0
        dens *= 0.85 + 0.15 * (1 - t)
        dens *= fade ** 1.5
        # Temperature: white-hot core early, cooling from the outside in.
        heat = np.clip(1.25 - r / (R * max(1.5 - 1.25 * t, 0.3)), 0.0, 1.0)
        heat = heat * np.clip(1.3 - t * 1.45, 0.0, 1.0) + 0.3 * detail * heat
        heat = np.clip(heat, 0.0, 1.0)
        emit = ramp(heat, [(0.0, (0, 0, 0)), (0.12, (0.5, 0.05, 0.0)), (0.35, (1.0, 0.3, 0.02)),
                           (0.65, (1.0, 0.62, 0.15)), (1.0, (1.0, 0.95, 0.8))])
        emit *= (heat ** 1.15 * 10.0)[..., None]
        albedo = np.array([0.16, 0.13, 0.11], dtype=np.float32)   # soot
        sigma = dens * 26.0
    else:
        fade = np.clip(1.0 - (t - 0.5) / 0.5, 0.0, 1.0) if t > 0.5 else 1.0
        dens *= fade ** 1.3 * (1.0 - 0.35 * t)
        emit = None
        albedo = np.array([0.85, 0.85, 0.85], dtype=np.float32)
        sigma = dens * 10.0
    # Light from above: how much reaches each voxel through the smoke over it.
    tau_l = np.cumsum(sigma, axis=0) * dy
    tau_l = soften(soften(tau_l, 1, 4), 2, 3)   # soft shadows: no hard shafts under small lumps
    light = np.exp(-tau_l) * 1.05 + 0.45       # sun + sky fill
    scat = albedo[None, None, None, :] * light[..., None]
    src = scat if emit is None else scat + emit
    # March from the front: premultiplied colour and coverage.
    a = 1.0 - np.exp(-sigma * dz)
    trans = np.cumprod(np.concatenate([np.ones_like(a[..., :1]), 1.0 - a[..., :-1]], axis=2), axis=2)
    wgt = (trans * a)[..., None]
    col = np.sum(wgt * src, axis=2)
    alpha = 1.0 - np.prod(1.0 - a, axis=2)
    col = col / (1.0 + col * 0.25)               # soft roll-off so the core stays white, not clipped flat
    # Straight alpha for Godot's normal blending: colour = premultiplied / coverage.
    col = col / np.maximum(alpha, 1e-4)[..., None]
    img = np.concatenate([np.clip(col, 0, 1), np.clip(alpha, 0, 1)[..., None]], axis=2)
    tile = Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").resize((args.size, args.size), Image.BICUBIC)
    tiles.append(tile)
    print("frame", i, flush=True)

sheet = Image.new("RGBA", (args.size * args.cols, args.size * args.cols))
for i, tile in enumerate(tiles):
    sheet.paste(tile, ((i % args.cols) * args.size, (i // args.cols) * args.size))
sheet.save(args.out)
print("saved", args.out)
