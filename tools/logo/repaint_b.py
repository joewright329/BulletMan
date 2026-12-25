#!/usr/bin/env python3
"""Repaints the B in the app icon and the download page art with the logo font's B.
Only the inside of the letter changes: its outside edge is the same as Cinzel's.

  pip install pillow numpy
  python3 tools/logo/repaint_b.py             (from the project folder)

Run it after make_logo_font.py, and only on pictures that still have the plain Cinzel B:
it reads the gold and the background from the old gaps. To change the bullets later,
first get those pictures back:
  git checkout d64d81a -- icon.png docs/cover.jpg docs/og.jpg
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

LOGO = "fonts/BulletManLogo.ttf"
CINZEL = "fonts/Cinzel.ttf"
SS = 4  # masks are drawn this much bigger, then shrunk, for smooth edges


def mask(path, size, spot, scale, baseline_x, baseline_y):
    font = ImageFont.truetype(path, scale * SS)
    if path == CINZEL:
        font.set_variation_by_axes([900])
    im = Image.new("L", (spot[0] * SS, spot[1] * SS))
    ImageDraw.Draw(im).text((baseline_x * SS, baseline_y * SS), "B", font=font, fill=255, anchor="ls")
    return im.resize(spot, Image.LANCZOS)


def arr(im):
    return np.asarray(im, dtype=np.float32) / 255


def fill_holes(m):
    """The letter with its gaps filled in."""
    pad = Image.new("L", (m.width + 2, m.height + 2))
    pad.paste(m.point(lambda v: 255 if v > 127 else 0), (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    return pad.point(lambda v: 0 if v == 128 else 255).crop((1, 1, m.width + 1, m.height + 1))


def row_colour(px, where):
    """One colour per row: the middle colour of the chosen pixels, smoothed."""
    rows = [y for y in range(px.shape[0]) if where[y].sum() >= 2]
    cols = np.array([np.median(px[y][where[y]], axis=0) for y in rows])
    full = np.stack([np.interp(np.arange(px.shape[0]), rows, cols[:, c]) for c in range(3)], 1)
    k = np.ones(5) / 5
    return np.stack([np.convolve(np.pad(full[:, c], 2, "edge"), k, "valid") for c in range(3)], 1)[:, None, :]


def repaint(im, scale, x, y):
    """scale = font size in pixels; x, y = where the letter's baseline starts."""
    left, top = int(x) - 4, int(y - scale * 0.72) - 4
    w, h = int(scale * 0.75) + 8, int(scale * 0.74) + 8
    region = im.convert("RGB").crop((left, top, left + w, top + h))
    px = np.asarray(region, dtype=np.float32)
    old = mask(CINZEL, scale, (w, h), scale, x - left, y - top)
    new = mask(LOGO, scale, (w, h), scale, x - left, y - top)
    edge = max(3, int(scale * 0.012) * 2 + 1)
    inside = fill_holes(old).filter(ImageFilter.MinFilter(edge))
    gap = (arr(fill_holes(old)) > 0.5) & (arr(old.filter(ImageFilter.MaxFilter(edge))) < 0.05)
    solid = arr(old.filter(ImageFilter.MinFilter(edge))) > 0.95
    gold, dark = row_colour(px, solid), row_colour(px, gap)
    # The new gaps, with a lit lower lip and a soft shadow at the top like the old ones.
    hole = (1 - arr(new)) * arr(inside)
    step = max(1, round(scale * 0.005))
    lip = np.clip(np.roll(hole, step, 0) - hole, 0, 1)[..., None] * 0.55
    shade = arr(Image.fromarray(np.uint8(np.roll(1 - hole, step * 2, 0) * 255)).filter(
        ImageFilter.GaussianBlur(step * 2)))[..., None] * 0.35
    face = gold + (np.array([255, 240, 205]) - gold) * lip
    hole = hole[..., None]
    letter = face * (1 - hole) + dark * (1 - shade) * hole
    keep = arr(inside.filter(ImageFilter.GaussianBlur(0.6)))[..., None]
    out = Image.fromarray(np.uint8(np.clip(px * (1 - keep) + letter * keep, 0, 255)))
    result = im.copy()
    if im.mode == "RGBA":
        out.putalpha(im.getchannel("A").crop((left, top, left + w, top + h)))
    result.paste(out, (left, top))
    return result


def main():
    icon = repaint(Image.open("icon.png").convert("RGBA"), 634.5, 280, 723.5)
    icon.save("icon.png")
    icon.save("icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    icon.save("icon.icns")
    for path, scale, x, y in (("docs/cover.jpg", 174.5, 335, 193.5), ("docs/og.jpg", 102, 235, 114)):
        repaint(Image.open(path).convert("RGB"), scale, x, y).save(path, quality=93, subsampling=0)


if __name__ == "__main__":
    main()
