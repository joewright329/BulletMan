#!/usr/bin/env python3
"""Bakes the first-person wear map of each gun: assets/weapons/wear/<id>.webp, in the gun's own UVs.
R = outer edges (where paint rubs off), G = ambient occlusion (dark in corners and under parts),
B = patchy 3D noise (breaks up wear and grime without seams). Read by shaders/viewmodel.gdshader.
  python3 tools/gun_wear.py [id ...]        needs numpy, scipy, PIL; no network, no paid tools
"""
import glob, json, os, struct, sys
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

SIZE = 1024
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "weapons")


def load(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + n])
    blob = d[20 + n + 8:]
    P, U, F = [], [], []
    base = 0

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a["componentType"]]
        w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", 0) or w * dt().nbytes
        raw = np.frombuffer(blob, np.uint8, count=(a["count"] - 1) * step + w * dt().nbytes, offset=off)
        idx = np.arange(a["count"])[:, None] * step + np.arange(w * dt().nbytes)[None]
        return raw[idx].copy().view(dt).reshape(a["count"], w)

    for m in j["meshes"]:
        for p in m["primitives"]:
            v = acc(p["attributes"]["POSITION"])
            P.append(v); U.append(acc(p["attributes"]["TEXCOORD_0"]))
            F.append(acc(p["indices"]).reshape(-1, 3).astype(np.int64) + base)
            base += len(v)
    return np.concatenate(P).astype(float), np.concatenate(U).astype(float), np.concatenate(F)


def raster(uv, F, size):
    """Per texel: triangle index (-1 outside) and barycentrics."""
    tri = np.full((size, size), -1, np.int64)
    bar = np.zeros((size, size, 3), np.float32)
    t = uv[F] * size - 0.5
    for i, (a, b, c) in enumerate(t):
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9 or x1 < x0 or y1 < y0:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / den
        l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / den
        l2 = 1 - l0 - l1
        ok = (l0 > -0.02) & (l1 > -0.02) & (l2 > -0.02)
        tri[Y[ok], X[ok]] = i
        bar[Y[ok], X[ok]] = np.stack([l0[ok], l1[ok], l2[ok]], 1)
    return tri, bar


def noise(p, seed):
    g = np.random.default_rng(seed).random((32, 32, 32))
    return map_coordinates(g, (p % 32).T, order=1, mode="grid-wrap")


def bake(gid):
    P, U, F = load(os.path.join(ROOT, gid + ".glb"))
    P = P / (np.ptp(P, 0).max()) * 1.9
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    fn = np.cross(b - a, c - a)
    area = np.linalg.norm(fn, axis=1)
    fn /= np.maximum(area, 1e-12)[:, None]
    rng = np.random.default_rng(1)
    pick = rng.choice(len(F), 260000, p=area / area.sum())
    r1, r2 = np.sqrt(rng.random(len(pick))), rng.random(len(pick))
    S = a[pick] * (1 - r1)[:, None] + b[pick] * (r1 * (1 - r2))[:, None] + c[pick] * (r1 * r2)[:, None]
    tree = cKDTree(S)
    tri, bar = raster(U, F, SIZE)
    m = tri >= 0
    t = tri[m]
    q = (P[F[t]] * bar[m][:, :, None]).sum(1)
    n = fn[t]
    # outer edges: the surface around falls away behind the face
    R = 0.014
    d, k = tree.query(q, k=28, distance_upper_bound=R, workers=-1)
    ok = np.isfinite(d)
    k[~ok] = 0
    h = ((S[k] - q[:, None]) * n[:, None]).sum(2) * ok
    edge = np.clip(-h.sum(1) / np.maximum(ok.sum(1), 1) / R * 6.0 - 0.25, 0, 1)
    # ambient occlusion: march through voxels of the surface
    V = 0.0125
    lo = P.min(0) - 0.4
    dim = np.ceil((P.max(0) + 0.4 - lo) / V).astype(int)
    occ = np.zeros(dim, bool)
    occ[tuple(((S - lo) / V).astype(int).T)] = True
    gold = np.arange(24) + 0.5
    ph, th = np.arccos(1 - gold / 12.0), np.pi * (1 + 5 ** 0.5) * gold
    dirs = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], 1)
    free = np.zeros(len(q)); wsum = np.zeros(len(q))
    for v in dirs:
        w = np.maximum(n @ v, 0)
        live = w > 0.05
        ql = q[live] + n[live] * V * 1.9
        hit = np.ones(live.sum())
        for s in range(1, 15):
            x = ((ql + v * V * 1.6 * s - lo) / V).astype(int)
            hit = np.where(occ[x[:, 0], x[:, 1], x[:, 2]], np.minimum(hit, s / 22.0), hit)
        free[live] += hit * w[live]; wsum[live] += w[live]
    ao = free / np.maximum(wsum, 1e-6)
    nz = noise(q * 22, 3) * 0.5 + noise(q * 55, 4) * 0.3 + noise(q * 130, 5) * 0.2
    nz = np.clip((nz - 0.5) * 2.2 + 0.5, 0, 1)
    out = np.zeros((SIZE, SIZE, 3), np.float32)
    out[m] = np.stack([edge, ao, nz], 1)
    # spread past the UV islands' borders, soften a touch inside
    idx = distance_transform_edt(~m, return_distances=False, return_indices=True)
    out = out[idx[0], idx[1]]
    for ch, sg in ((0, 0.6), (1, 1.5)):
        out[..., ch] = gaussian_filter(out[..., ch], sg)
    os.makedirs(os.path.join(ROOT, "wear"), exist_ok=True)
    f = os.path.join(ROOT, "wear", gid + ".webp")
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(f, quality=82)
    print(gid, "edge %.2f ao %.2f" % (edge.mean(), ao.mean()), os.path.getsize(f) // 1024, "KB", flush=True)


ids = sys.argv[1:] or [os.path.basename(f)[:-4] for f in sorted(glob.glob(ROOT + "/*.glb"))
                       if os.path.basename(f)[:-4] not in ("frag", "sticky", "prox", "remote")]
for g in ids:
    bake(g)
