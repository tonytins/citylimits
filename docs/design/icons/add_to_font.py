# /// script
# dependencies = ["fonttools"]
# ///
"""Draws player.svg and agent.svg into the game's fonts, so they go wherever text does.

    uv run docs/design/icons/add_to_font.py

Run it again after changing either. They're drawn from filled shapes alone, and a hole goes round
the other way from the shape it's in, as a font has no strokes and no even-odd filling.
"""
from pathlib import Path

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib import SVGPath
from fontTools.ttLib import TTFont

HERE = Path(__file__).parent
FONTS = HERE / "../../../src/citylimits-client/Sources/CityLimits/Resources/Interface/fonts"
# Characters for private use, which `RegionRole.icon` in the game writes.
ICONS = {"player": 0xE000, "agent": 0xE001}
GRID = 24
SIZE = 0.92  # Of the font's size, with the foot a little under the line as a round letter's is.
FOOT = -0.1
SPACE = 0.03

for path in sorted(FONTS.glob("*.ttf")):
    font = TTFont(path)
    em = font["head"].unitsPerEm
    scale = em * SIZE / GRID
    for name, code in ICONS.items():
        pen = TTGlyphPen(None)
        transform = (scale, 0, 0, -scale, em * SPACE, em * (SIZE + FOOT))
        SVGPath(HERE / f"{name}.svg", transform=transform).draw(Cu2QuPen(pen, max_err=1, reverse_direction=False))
        glyph = pen.glyph()
        if name not in font.getGlyphOrder():
            font.setGlyphOrder(font.getGlyphOrder() + [name])
        font["glyf"][name] = glyph
        glyph.recalcBounds(font["glyf"])
        font["hmtx"][name] = (round(em * (SIZE + 2 * SPACE)), glyph.xMin)
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[code] = name
    font.save(path)
