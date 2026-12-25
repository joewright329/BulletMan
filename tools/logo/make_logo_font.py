#!/usr/bin/env python3
"""Makes fonts/BulletManLogo.ttf: Cinzel Black with only the logo's letters, and a
capital B whose two gaps are bullets lying on their side, pointing right.

  pip install fonttools skia-pathops
  python3 tools/logo/make_logo_font.py        (from the project folder)

Cinzel is under the SIL Open Font License, and so is this font (fonts/Cinzel-OFL.txt).
"""
import pathops
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

SRC, OUT, NAME = "fonts/Cinzel.ttf", "fonts/BulletManLogo.ttf", "BulletMan Logo"
LETTERS = "BULETMAN"
# Font units (capitals are 700 tall). Each: left end, nose, middle height, thickness.
BULLETS = [(222, 598, 534, 138), (222, 648, 194, 156)]


def box(pen, x0, x1, y, h):
    pen.moveTo((x0, y - h / 2))
    pen.lineTo((x0, y + h / 2))
    pen.lineTo((x1, y + h / 2))
    pen.lineTo((x1, y - h / 2))
    pen.closePath()


def bullet(pen, x0, x1, y, h):
    """Rim, groove, case, a thin gold line, then the pointed nose."""
    rim, groove, line = 24, 20, 16
    neck = x0 + (x1 - x0) * 0.5
    box(pen, x0, x0 + rim, y, h)
    box(pen, x0 + rim - 1, x0 + rim + groove + 1, y, h * 0.7)
    box(pen, x0 + rim + groove, neck, y, h)
    n, r = neck + line, h / 2 * 0.94
    pen.moveTo((n, y - r))
    pen.lineTo((n, y + r))
    pen.curveTo((n + (x1 - n) * 0.55, y + r), (x1 - 2, y + r * 0.5), (x1, y))
    pen.curveTo((x1 - 2, y - r * 0.5), (n + (x1 - n) * 0.55, y - r), (n, y - r))
    pen.closePath()


def main():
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
    for b in BULLETS:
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
    font.save(OUT)


if __name__ == "__main__":
    main()
