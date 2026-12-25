#!/usr/bin/env python3
"""Makes fonts/BulletManLogo.ttf: Cinzel Black with only the logo's letters, and a
capital B whose two gaps make one upright bullet (or, with "each", hold one each).

  pip install fonttools skia-pathops
  python3 tools/logo/make_logo_font.py [one|each]   (from the project folder)

Cinzel is under the SIL Open Font License, and so is this font (fonts/Cinzel-OFL.txt).
"""
import sys

import pathops
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

SRC, OUT, NAME = "fonts/Cinzel.ttf", "fonts/BulletManLogo.ttf", "BulletMan Logo"
LETTERS = "BULETMAN"
# Font units (capitals are 700 tall): left, right, bottom, top, and how far up the
# case ends. The original gaps run from 312 to 441 (top) and 472 (bottom), and the
# bullets stand in the same place, so the letter keeps its shape.
STYLES = {
    "one": [(312, 474, 51, 652, 366)],  # one bullet: case in the bottom gap, nose in the top gap
    "each": [(312, 436, 398, 652, 520), (312, 464, 51, 352, 206)],  # a bullet in each gap
}


def box(pen, x0, x1, y0, y1):
    pen.moveTo((x0, y0))
    pen.lineTo((x0, y1))
    pen.lineTo((x1, y1))
    pen.lineTo((x1, y0))
    pen.closePath()


def bullet(pen, x0, x1, y0, y1, neck):
    """Standing up: rim, groove, case, a thin gold line, then the pointed nose."""
    rim, groove, line, notch = 24, 18, 16, (x1 - x0) * 0.13
    box(pen, x0, x1, y0, y0 + rim)
    box(pen, x0 + notch, x1 - notch, y0 + rim - 1, y0 + rim + groove + 1)
    box(pen, x0, x1, y0 + rim + groove, neck)
    n, mid, r = neck + line, (x0 + x1) / 2, (x1 - x0) / 2 - 3
    pen.moveTo((mid - r, n))
    pen.curveTo((mid - r, n + (y1 - n) * 0.62), (mid - r * 0.55, y1 - 2), (mid, y1))
    pen.curveTo((mid + r * 0.55, y1 - 2), (mid + r, n + (y1 - n) * 0.62), (mid + r, n))
    pen.closePath()


def main(style="one", out=OUT):
    font = instantiateVariableFont(TTFont(SRC), {"wght": 900})
    glyphs = font.getGlyphSet()
    letter = pathops.Path()
    glyphs["B"].draw(letter.getPen(glyphSet=glyphs))
    letter.simplify()
    # Fill the old gaps: keep only the outside edge of the letter.
    solid = pathops.Path()
    outer = max(letter.contours, key=lambda c: abs(c.area))
    outer.draw(solid.getPen())
    holes = pathops.Path()
    for b in STYLES[style]:
        bullet(holes.getPen(), *b)
    holes.simplify()
    new_b = pathops.op(solid, holes, pathops.PathOp.DIFFERENCE)
    pen = TTGlyphPen(None)
    new_b.draw(Cu2QuPen(pen, 0.5, reverse_direction=False))
    font["glyf"]["B"] = pen.glyph()
    font["glyf"]["B"].recalcBounds(font["glyf"])
    font["hmtx"]["B"] = (font["hmtx"]["B"][0], font["glyf"]["B"].xMin)

    opts = Options()
    opts.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    opts.hinting = False
    sub = Subsetter(opts)
    sub.populate(text=LETTERS)
    sub.subset(font)
    for i, text in {1: NAME, 2: "Regular", 3: NAME, 4: NAME, 6: "BulletManLogo"}.items():
        font["name"].setName(text, i, 3, 1, 0x409)
    font.save(out)


if __name__ == "__main__":
    main(*sys.argv[1:2])
