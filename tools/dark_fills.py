#!/usr/bin/env python3
"""Turns tools/dark_spots.gd output into fill lamps for scripts/art/light_fix.gd.

Groups the dark floor points (light on a standing fighter below the threshold, after
exposure) into pockets about 6 m across, and puts one soft lamp over each pocket big
enough to matter: under the ceiling (or 3 m up outdoors), strong enough to lift the
pocket to the target. Prints GDScript lines to paste into light_fix.gd STYLE.

    python3 tools/dark_fills.py /tmp/dark/office.json [--th 0.3] [--target 0.5] [--max 8]
"""
import argparse
import json
import math

CHEST = 1.25


def att(d, r, decay=1.2):
    if d >= r:
        return 0.0
    nd = (d / r) ** 4
    return max(1 - nd, 0) ** 2 * max(d, 0.5) ** -decay


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("json")
    ap.add_argument("--th", type=float, default=0.3)
    ap.add_argument("--target", type=float, default=0.5)
    ap.add_argument("--max", type=int, default=8)
    ap.add_argument("--min-points", type=int, default=6)
    ap.add_argument("--range", type=float, default=8.0)
    ap.add_argument("--lum", type=float, default=0.85, help="luminance of the fill colour")
    a = ap.parse_args()
    d = json.load(open(a.json))
    amb, ex = d["ambient"], d["exposure"]
    pts = [(p, (p[3] + p[4] + amb) * ex) for p in d["pts"]]
    dark = sorted([q for q in pts if q[1] < a.th], key=lambda q: q[1])
    groups = []
    while dark:
        seed = dark[0][0]
        grp = [q for q in dark if math.dist(q[0][:3], seed[:3]) < 6.0 and abs(q[0][1] - seed[1]) < 2.0]
        dark = [q for q in dark if q not in grp]
        groups.append(grp)
    groups = [g for g in groups if len(g) >= a.min_points]
    groups.sort(key=lambda g: -len(g))
    fills = []
    for g in groups[: a.max]:
        cx = sum(q[0][0] for q in g) / len(g)
        cz = sum(q[0][2] for q in g) / len(g)
        best = min(g, key=lambda q: (q[0][0] - cx) ** 2 + (q[0][2] - cz) ** 2)[0]
        head = best[5] if len(best) > 5 else 99.0
        up = min(head - 0.35, 3.2) if head < 50 else 3.0
        pos = (best[0], best[1] + max(up, 2.0), best[2])
        mean_d = sum(math.dist((q[0][0], q[0][1] + CHEST, q[0][2]), pos) for q in g) / len(g)
        deficit = max(a.target - sum(q[1] for q in g) / len(g), 0.05) / ex
        energy = min(max(deficit / max(att(mean_d, a.range) * a.lum, 1e-3), 0.3), 1.6)
        fills.append((pos, energy, len(g)))
    print("# %s: %d dark points of %d, %d pockets, %d fills" % (d["map"], sum(len(g) for g in groups), len(pts), len(groups), len(fills)))
    print('"fills": [' + ", ".join("[Vector3(%.1f, %.1f, %.1f), %.2f, %.1f]" % (p[0], p[1], p[2], e, a.range) for p, e, _ in fills) + "],")


if __name__ == "__main__":
    main()
