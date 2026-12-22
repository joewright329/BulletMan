#!/usr/bin/env python3
"""Evens out the wall and floor textures (graphics swarm, 2026-12-22).
The photographic tiles had big black blotches, stains and lighter halves baked in; on a long
wall those are what you see repeating. This takes the large soft light/dark shapes out of each
tile (keeping its bricks, cracks and grain) and leaves average brightness as it was.
real_world.gdshader then adds large-scale dirt that never repeats.
  python3 tools/flatten_textures.py SRC_TEXTURES_DIR DST_TEXTURES_DIR
Run it on the original pictures only: running it twice flattens twice."""
import os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

# name: [(blur in pixels of 1024, how much of the large shapes to keep), ...], saturation
SET = {
 "steel_mill/brick": ([(45, .15), (18, .6)], .72), "steel_mill/concrete": ([(34, .12), (13, .45)], 1),
 "steel_mill/dark": ([(50, .3)], 1), "steel_mill/rust": ([(45, .15), (14, .35)], .55),
 "space/floor": ([(34, .1), (12, .25)], .45), "space/hull": ([(40, .25), (14, .6)], 1),
 "space/panel": ([(45, .3)], 1), "space/dark": ([(45, .4)], 1),
 "underwater/hull": ([(60, .45), (20, .75)], 1), "underwater/floor": ([(30, .12), (13, .5)], 1),
 "underwater/rock": ([(50, .45)], 1), "underwater/sand": ([(45, .4)], 1),
 "data_centre/dark": ([(35, .1)], 1), "data_centre/tile": ([(50, .3)], 1),
 "data_centre/wall": ([(45, .15)], 1), "data_centre/pipe": ([(50, .5)], 1),
 "office/wall": ([(35, .1)], 1), "office/frame": ([(35, .1)], 1), "office/ceiling": ([(40, .2)], 1),
 "office/carpet": ([(40, .2)], 1), "office/concrete": ([(45, .4)], 1), "office/partition": ([(45, .4)], 1),
 "casino/gold": ([(40, .2)], 1), "casino/dark": ([(45, .3)], 1), "casino/wall": ([(50, .4)], 1),
 "casino/felt": ([(45, .4)], 1),
 "desert/adobe": ([(55, .45)], 1), "desert/sandstone": ([(50, .4)], 1), "desert/canvas": ([(40, .3)], 1),
 "desert/slabs": ([(50, .5)], 1), "desert/rock": ([(60, .6)], 1),
 "wet_market/tiles": ([(45, .35)], 1), "wet_market/plaster": ([(50, .35)], 1),
 "wet_market/plaster2": ([(55, .5)], 1), "wet_market/steel": ([(45, .25)], 1),
 "wet_market/tarp_r": ([(50, .4)], 1), "wet_market/tarp_b": ([(50, .4)], 1),
 "haunted_house/stone": ([(55, .45)], 1), "haunted_house/siding": ([(55, .5)], 1),
 "haunted_house/dirt": ([(45, .4)], 1), "haunted_house/wallpaper": ([(50, .4)], 1),
 "haunted_house/wallpaper2": ([(50, .35)], 1),
 "rainforest/mud": ([(40, .3)], 1), "rainforest/stone": ([(55, .45)], 1),
 "beach/rock": ([(50, .35)], 1), "beach/wetsand": ([(45, .2)], 1), "beach/wood": ([(50, .5)], 1),
 "mine/iron": ([(45, .4)], 1), "mine/rock": ([(60, .5)], 1),
 "antarctica/ice": ([(50, .45)], 1), "antarctica/hut": ([(60, .6)], 1),
}
W = np.array([.3, .5, .2])


def lum(a):
    return float(((a ** 2.2) @ W).mean())


def flatten(a, passes, sat):
    want = lum(a)
    for px, keep in passes:
        s = px * a.shape[0] / 1024.
        blur = np.stack([gaussian_filter(a[..., c], s, mode="wrap") for c in range(3)], -1)
        a = np.clip(a - (1 - keep) * (blur - blur.mean((0, 1))), .015, 1)
    g = (a @ W)[..., None]
    a = np.clip(g + (a - g) * sat, 0, 1)
    for _ in range(4):   # same average brightness as before
        a = np.clip(a * (want / lum(a)) ** (1 / 2.2), 0, 1)
    return a


if __name__ == "__main__":
    src, dst = sys.argv[1:3]
    for name, (passes, sat) in SET.items():
        a = np.asarray(Image.open(f"{src}/{name}.jpg").convert("RGB")) / 255.
        os.makedirs(os.path.dirname(f"{dst}/{name}.jpg"), exist_ok=True)
        Image.fromarray((flatten(a, passes, sat) * 255 + .5).astype("uint8")).save(f"{dst}/{name}.jpg", quality=92)
