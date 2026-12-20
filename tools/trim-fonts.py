"""Trims and renames the site's fonts. Run by make-fonts.sh.

Usage: trim-fonts.py <dir of original .otf files> <output dir>
"""

import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

# Original file, output file, new family name, style.
FONTS = [
    ("SourceSans3-Regular", "body-regular", "Jfin Sans", "Regular"),
    ("SourceSans3-Bold", "body-bold", "Jfin Sans", "Bold"),
    ("SourceSans3-It", "body-italic", "Jfin Sans", "Italic"),
    ("SourceCodePro-Regular", "code-regular", "Jfin Code", "Regular"),
]

# Characters to keep, as inclusive ranges. Characters that a font does not
# have are ignored.
TEXT_RANGES = [
    (0x0020, 0x007E),  # ASCII
    (0x00A0, 0x00FF),  # Western European letters and symbols
    (0x0152, 0x0153),  # OE ligatures
    (0x2010, 0x2027),  # dashes, curly quotes, ellipsis
    (0x2030, 0x203A),  # per mille, primes, angle quotes
    (0x20AC, 0x20AC),  # euro
    (0x2122, 0x2122),  # trademark
]
CODE_RANGES = TEXT_RANGES + [
    (0x2500, 0x257F),  # box drawing, for dir trees
]


def main():
    """Makes every font in FONTS and prints the file sizes."""
    originals_dir, output_dir = Path(sys.argv[1]), Path(sys.argv[2])
    total = 0
    for original, output, family, style in FONTS:
        ranges = CODE_RANGES if family == "Jfin Code" else TEXT_RANGES
        output_file = output_dir / f"{output}.woff2"

        # Keep the original timestamp, so that every run gives the same file.
        font = TTFont(originals_dir / f"{original}.otf", recalcTimestamp=False)
        trim_font(font, ranges)
        rename_font(font, family, style)
        font.flavor = "woff2"
        font.save(output_file)

        size = output_file.stat().st_size
        total += size
        print(f"{output_file.name:20} {size:>7,} bytes")
    print(f"{'total':20} {total:>7,} bytes")


def trim_font(font, ranges):
    """Removes all characters of font that are outside ranges. Returns nothing.

    font: a TTFont, changed in place
    ranges: a list of (first, last) character codes
    """
    options = subset.Options()
    options.name_IDs = ["*"]  # keep the copyright and license text
    subsetter = subset.Subsetter(options)
    subsetter.populate(
        unicodes=[c for first, last in ranges for c in range(first, last + 1)]
    )
    subsetter.subset(font)


def rename_font(font, family, style):
    """Gives font a new name. Returns nothing.

    Adobe's license reserves the name "Source" for unmodified fonts.

    font: a TTFont, changed in place
    family: the new family name, eg, "Jfin Sans"
    style: the style name, eg, "Bold"
    """
    full_name = f"{family} {style}"
    postscript_name = f"{family.replace(' ', '')}-{style}"
    new_names = {
        1: family,
        3: f"{full_name} (trimmed)",
        4: full_name,
        6: postscript_name,
        16: family,
    }
    for record in font["name"].names:
        if record.nameID in new_names:
            record.string = new_names[record.nameID]

    cff = font["CFF "].cff
    cff.fontNames = [postscript_name]
    cff.topDictIndex[0].FullName = full_name
    cff.topDictIndex[0].FamilyName = family


main()
