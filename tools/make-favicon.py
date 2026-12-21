#!/usr/bin/env python3

# /// script
# requires-python = ">=3.9"
# dependencies = ["fonttools==4.69.1", "brotli==1.2.1"]
# ///
"""Makes resources/favicon.svg: "jf" in the site's bold font, as shapes.

Run with: pipx run tools/make-favicon.py
Or, with fontTools and Brotli installed on the system: ./tools/make-favicon.py

A favicon cannot load web fonts, so the letters are stored as outlines, taken
from resources/fonts/body-bold.woff2. Their colors match the site's text in
light and dark mode. The output is committed; run this only to change it.
"""

from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

RESOURCES = Path(__file__).resolve().parent.parent / "resources"
FONT_FILE = RESOURCES / "fonts" / "body-bold.woff2"
OUTPUT_FILE = RESOURCES / "favicon.svg"

TEXT = "jf"
SIZE = 90       # font size, in a 100 by 100 box
BASELINE = 75   # distance from the top of the box to the baseline
LIGHT = "#222"  # the site's text colors, from style.css
DARK = "#ddd"


def main():
    """Writes the favicon."""
    path = get_text_path(TTFont(FONT_FILE), TEXT)
    with open(OUTPUT_FILE, "w") as output:
        output.write(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">\n'
            "  <style>\n"
            f"    path {{ fill: {LIGHT} }}\n"
            "    @media (prefers-color-scheme: dark) {\n"
            f"      path {{ fill: {DARK} }}\n"
            "    }\n"
            "  </style>\n"
            f'  <path d="{path}"/>\n'
            "</svg>\n"
        )


def get_text_path(font, text):
    """Returns the outlines of text, centered in the box, as SVG path data.

    font: a TTFont
    text: the letters to draw
    """
    glyph_set = font.getGlyphSet()
    names = [font.getBestCmap()[ord(letter)] for letter in text]
    scale = SIZE / font["head"].unitsPerEm
    width = sum(glyph_set[name].width for name in names) * scale

    # One decimal place is plenty for a 100 by 100 box.
    pen = SVGPathPen(glyph_set, ntos=lambda n: f"{n:.1f}".removesuffix(".0"))
    x = (100 - width) / 2
    for name in names:
        # Font outlines point up, SVG points down, hence the -scale.
        transform = (scale, 0, 0, -scale, x, BASELINE)
        glyph_set[name].draw(TransformPen(pen, transform))
        x += glyph_set[name].width * scale
    return pen.getCommands()


main()
