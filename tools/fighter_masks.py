#!/usr/bin/env python3
"""Bakes a surface map for each fighter from its own model and texture:
assets/characters/masks/<id>_mask.png  (used by shaders/fighter.gdshader)
  R  ambient occlusion in the rest pose (folds, under the arms, under hat brims)
  G  roughness by what the surface is (skin, cloth, leather, metal, bone, eye ...)
  B  team armband: 0 none, up to 1 across the middle of the band (upper arms)
  A  how much it is cloth or fur (soft sheen and weave) rather than skin or hide
Usage: python3 tools/fighter_masks.py [id ...] [--preview=DIR]
"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from scipy.spatial import cKDTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "characters")
S = 1024

# Each fighter's colours (sRGB, as painted in its texture) and what they are:
# (r, g, b, roughness, cloth)
CLOTH, SUIT, SKIN, LEATHER, FUR = (0.88, 1.0), (0.80, 1.0), (0.50, 0.0), (0.46, 0.15), (0.78, 0.9)
WHITE, BLACK = (244, 241, 233), (19, 18, 14)
PALETTE = {
    "chef": [(*WHITE, *CLOTH), (*BLACK, *CLOTH), (226, 172, 155, *SKIN), (179, 152, 142, *SKIN), (87, 64, 41, *LEATHER), (111, 14, 16, *CLOTH), (156, 16, 24, *CLOTH), (137, 66, 51, *CLOTH), (190, 190, 188, *FUR)],
    "sheriff": [(18, 15, 13, 0.56, 0.35), (45, 36, 30, 0.60, 0.4), (107, 72, 49, *LEATHER), (37, 58, 74, *CLOTH), (60, 76, 89, *CLOTH), (112, 112, 112, *CLOTH), (235, 181, 158, *SKIN), (188, 151, 134, *SKIN), (239, 228, 222, *CLOTH)],
    "fish": [(39, 84, 95, 0.36, 0), (25, 65, 76, 0.36, 0), (71, 109, 115, 0.36, 0), (243, 217, 175, 0.42, 0), (197, 160, 113, 0.42, 0), (172, 177, 173, *CLOTH), (114, 119, 115, *CLOTH), (206, 207, 203, *CLOTH)],
    "ape": [(34, 32, 28, *FUR), (13, 13, 11, *FUR), (73, 64, 55, *FUR), (232, 220, 195, 0.55, 0.1), (177, 147, 122, *SKIN), (131, 106, 87, *SKIN)],
    "businessman": [(17, 23, 32, *SUIT), (57, 38, 31, 0.5, 0.3), (247, 189, 165, *SKIN), (189, 149, 134, *SKIN), (249, 247, 247, *CLOTH), (165, 164, 168, *CLOTH)],
    "skeleton": [(240, 220, 189, 0.62, 0), (181, 157, 122, 0.7, 0), (121, 113, 99, 0.75, 0.2), (36, 35, 34, *CLOTH)],
    "alien": [(25, 44, 62, 0.40, 0), (17, 35, 53, 0.40, 0), (195, 111, 112, 0.3, 0), (227, 214, 207, 0.25, 0), (53, 192, 202, 0.05, 0)],
    "chicken": [(236, 240, 243, *CLOTH), (168, 164, 162, *CLOTH), (244, 193, 12, 0.5, 0), (112, 100, 69, 0.55, 0), (227, 13, 11, 0.48, 0), (199, 84, 75, 0.6, 0.3), (19, 18, 18, *LEATHER)],
    "hitari": [(14, 23, 41, *SUIT), (15, 16, 21, *SUIT), (251, 251, 251, *CLOTH), (194, 189, 184, *CLOTH), (250, 204, 167, *SKIN), (158, 142, 132, *SKIN), (78, 58, 40, *FUR)],
    "wizard": [(41, 35, 49, *CLOTH), (33, 27, 40, *CLOTH), (197, 190, 177, *FUR), (155, 140, 123, *FUR), (247, 209, 180, *SKIN)],
}
SHOES = {"chef": 0.42, "sheriff": 0.42, "businessman": 0.30, "hitari": 0.30, "wizard": 0.5}   # leather feet
EYES = {   # x of each eye, height, radius (model space, rest pose)
    "chef": (-0.0475, 0.04, 1.50, 0.014), "sheriff": (-0.03, 0.03, 1.63, 0.012), "fish": (-0.17, 0.175, 1.685, 0.047),
    "ape": (-0.065, 0.065, 1.535, 0.014), "businessman": (-0.04, 0.05, 1.6475, 0.014), "chicken": (-0.069, 0.05, 1.544, 0.026),
    "hitari": (-0.05, 0.05, 1.48, 0.015), "wizard": (-0.04, 0.04, 1.54, 0.012),
}


def load(cid):
    b = open(os.path.join(ROOT, cid + ".glb"), "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    blob = b[20 + n + 8:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        dt = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[a["componentType"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        st = v.get("byteStride", 0)
        sz = np.dtype(dt).itemsize * k
        if st and st != sz:
            raw = np.frombuffer(blob, np.uint8, st * (a["count"] - 1) + sz, o)
            idx = np.arange(a["count"])[:, None] * st + np.arange(sz)
            return np.frombuffer(raw[idx].tobytes(), dt).reshape(-1, k)
        return np.frombuffer(blob, dt, a["count"] * k, o).reshape(-1, k)

    p = j["meshes"][0]["primitives"][0]
    at = p["attributes"]
    skin = j["skins"][0]
    ibm = acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    names = [j["nodes"][k]["name"] for k in skin["joints"]]
    joints = {nm: np.linalg.inv(m)[:3, 3] for nm, m in zip(names, ibm)}
    img = j["images"][j["textures"][j["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]
    v = j["bufferViews"][img["bufferView"]]
    tex = Image.open(io.BytesIO(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB").resize((S, S), Image.LANCZOS)
    w = acc(at["WEIGHTS_0"]).astype(float)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    full = np.zeros((len(w), len(names)))
    ji = acc(at["JOINTS_0"]).astype(int)
    for c in range(4):
        np.add.at(full, (np.arange(len(w)), ji[:, c]), w[:, c])
    return dict(pos=acc(at["POSITION"]).astype(float), nrm=acc(at["NORMAL"]).astype(float), uv=acc(at["TEXCOORD_0"]).astype(float),
                idx=acc(p["indices"]).reshape(-1, 3).astype(int), w=full, names=names, joints=joints, tex=np.asarray(tex))


def raster(m):
    """Texel -> triangle and barycentrics."""
    tri = np.full((S, S), -1, int)
    bc = np.zeros((S, S, 3), np.float32)
    uv = m["uv"][m["idx"]] * S - 0.5
    for t, q in enumerate(uv):
        lo = np.maximum(np.floor(q.min(0)).astype(int), 0)
        hi = np.minimum(np.ceil(q.max(0)).astype(int), S - 1)
        if (hi < lo).any():
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
        if abs(d) < 1e-12:
            continue
        a = ((q[1, 1] - q[2, 1]) * (x - q[2, 0]) + (q[2, 0] - q[1, 0]) * (y - q[2, 1])) / d
        b = ((q[2, 1] - q[0, 1]) * (x - q[2, 0]) + (q[0, 0] - q[2, 0]) * (y - q[2, 1])) / d
        c = 1 - a - b
        ok = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
        yy, xx = y[ok], x[ok]
        tri[yy, xx] = t
        bc[yy, xx] = np.stack([a[ok], b[ok], c[ok]], 1)
    return tri, bc


def occlusion(P, N, dirs=96, res=300):
    """Share of the sky (all round, cosine weighted) each point sees, from depth maps."""
    rng = np.random.default_rng(3)
    k = np.arange(dirs) + 0.5
    ph, th = np.arccos(1 - 2 * k / dirs), np.pi * (1 + 5 ** 0.5) * k
    D = np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], 1)
    size = np.ptp(P, 0).max()
    P = (P - P.mean(0)) / size
    vis, tot = np.zeros(len(P)), np.zeros(len(P))
    for d in D:
        up = np.array([0, 1, 0]) if abs(d[1]) < 0.9 else np.array([1, 0, 0])
        r = np.cross(up, d); r /= np.linalg.norm(r)
        u = np.cross(d, r)
        x = ((P @ r + 0.9) / 1.8 * res).astype(int)
        y = ((P @ u + 0.9) / 1.8 * res).astype(int)
        z = P @ d
        buf = np.full((res, res), -9.0)
        np.maximum.at(buf, (y, x), z)
        buf = ndi.grey_closing(buf, 3)
        c = np.maximum(N @ d, 0)
        vis += c * (z > buf[y, x] - 0.018)
        tot += c
    return vis / np.maximum(tot, 1e-6)


def main():
    ids = [a for a in sys.argv[1:] if not a.startswith("--")] or ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]
    prev = next((a[10:] for a in sys.argv if a.startswith("--preview=")), None)
    os.makedirs(os.path.join(ROOT, "masks"), exist_ok=True)
    for cid in ids:
        m = load(cid)
        tri, bc = raster(m)
        on = tri >= 0
        T, B = m["idx"][tri[on]], bc[on][..., None]
        P = (m["pos"][T] * B).sum(1)
        N = (m["nrm"][T] * B).sum(1)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        W = (m["w"][T] * B).sum(1)
        col = m["tex"][on].astype(float)
        yield_ = bake(cid, m, P, N, W, col)
        out = np.zeros((S, S, 4), np.float32)
        out[on] = yield_
        # Fill the gaps between UV islands from the nearest island (no seams when filtered).
        ix = ndi.distance_transform_edt(~on, return_distances=False, return_indices=True)
        out = out[ix[0], ix[1]]
        Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(ROOT, "masks", cid + "_mask.png"), optimize=True)
        if prev:
            preview(cid, m, P, N, col, yield_, prev)
        print(cid, "ok", flush=True)


def bake(cid, m, P, N, W, col):
    ao = occlusion(P, N)
    name = m["names"]
    J = m["joints"]
    # What each texel is: the nearest of the fighter's own colours.
    lab = lambda c: np.asarray(c, float) @ np.array([[0.5, 0.35, 0.3], [0.8, -0.6, 0.2], [0.2, 0.25, -0.6]]).T
    pal = PALETTE.get(cid, [(128, 128, 128, 0.7, 0.5)])
    d, k = cKDTree(lab([q[:3] for q in pal])).query(lab(col))
    pal = np.array(pal, float)
    rough, cloth = pal[k, 3], pal[k, 4]
    if cid in SHOES:
        foot = W[:, [i for i, q in enumerate(name) if "Foot" in q or "Toe" in q]].sum(1) > 0.75
        rough = np.where(foot, SHOES[cid], rough); cloth = np.where(foot, 0.1, cloth)
    if cid == "fish":   # only the shorts are cloth
        bare = (cloth > 0.5) & ((P[:, 1] > J["Hips"][1] + 0.10) | (P[:, 1] < J["Hips"][1] - 0.35))
        rough = np.where(bare, 0.42, rough); cloth = np.where(bare, 0, cloth)
    if cid == "sheriff":   # felt hat, not leather
        hat = (P[:, 1] > J["Head"][1] + 0.13) & (rough > 0.45) & (rough < 0.62) & (cloth > 0.1)
        rough = np.where(hat, 0.88, rough); cloth = np.where(hat, 1.0, cloth)
    # Uneven wear: broad patches a little darker and rougher, fixed to the body.
    r = np.random.default_rng(7)
    wear = np.zeros(len(P))
    for f, amp in ((7.0, 0.6), (19.0, 0.4)):
        vol = ndi.zoom(r.random((40, 40, 40)), 1)
        wear += amp * ndi.map_coordinates(vol, ((P - P.min(0)) * f).T % 39, order=1)
    wear = np.clip((wear - 0.5) * 2.2, -1, 1)
    ao = np.clip(ao / np.percentile(ao, 92), 0, 1)
    ao *= 1 - 0.16 * np.clip(wear + 0.2, 0, 1) * (0.4 + 0.6 * cloth)
    rough = rough + 0.07 * wear
    if cid in EYES:
        x0, x1, y, rad = EYES[cid]
        e = (np.minimum(np.hypot(P[:, 0] - x0, P[:, 1] - y), np.hypot(P[:, 0] - x1, P[:, 1] - y)) < rad) & (P[:, 2] > J["Head"][2]) & (N[:, 2] > -0.3)
        if cid == "fish":   # eyeballs only: the dark pupil and orange iris, not the teal lids
            e &= col[:, 0] * 1.15 > col[:, 2]
        rough = np.where(e, 0.04, rough); cloth = np.where(e, 0, cloth); ao = np.where(e, np.maximum(ao, 0.9), ao)
        # The sculpted glasses shade the face behind them, but real lenses let the light in.
        if cid in ("businessman", "hitari", "chicken"):
            lens = (np.minimum(np.hypot(P[:, 0] - x0, P[:, 1] - y), np.hypot(P[:, 0] - x1, P[:, 1] - y)) < 0.075) & (P[:, 2] > J["Head"][2])
            ao = np.where(lens, 1 - (1 - ao) * 0.2, ao)
    # Armband: a ring round each upper arm, square to the bone.
    band = np.zeros(len(P))
    for s in ("Left", "Right"):
        a, b = J[s + "Arm"], J[s + "ForeArm"]
        L = np.linalg.norm(b - a)
        t = ((P - a) @ (b - a)) / L ** 2
        own = W[:, [name.index(s + "Arm"), name.index(s + "ForeArm"), name.index(s + "Shoulder")]].sum(1)
        half = 0.13
        ring = np.clip((half - np.abs(t - 0.52)) / 0.035, 0, 1)
        if cid == "skeleton":   # not the ribs beside the arm
            own *= np.linalg.norm(P - a - t[:, None] * (b - a), axis=1) < 0.06
        band = np.maximum(band, ring * (own > 0.55))
    return np.stack([ao, rough, band, cloth], 1)


def preview(cid, m, P, N, col, r, d):
    from PIL import ImageDraw
    os.makedirs(d, exist_ok=True)
    H = 420
    sz = np.ptp(P[:, 1]); mn = P[:, 1].min()
    sheets = []
    for c in (col / 255 , np.repeat(r[:, :1], 3, 1), np.stack([r[:, 1], r[:, 3], r[:, 2]], 1)):
        for flip in (1, -1):
            im = np.zeros((H, H, 3)); zb = np.full((H, H), -1e9)
            x = (flip * (P[:, 0] - P[:, 0].mean()) / sz * H * 0.95 + H / 2).astype(int)
            y = (H - 4 - (P[:, 1] - mn) / sz * (H - 8)).astype(int)
            ok = (x >= 0) & (x < H)
            z = P[:, 2] * flip
            o = np.argsort(z[ok])
            shade = 1.0
            im[y[ok][o], x[ok][o]] = np.clip(c[ok][o] * shade, 0, 1)
            sheets.append(im)
    Image.fromarray((np.hstack(sheets) * 255).astype(np.uint8)).save(os.path.join(d, cid + ".png"))


if __name__ == "__main__":
    main()
