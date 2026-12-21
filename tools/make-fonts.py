#!/usr/bin/env python3

# /// script
# requires-python = ">=3.9"
# dependencies = ["fonttools==4.69.1", "brotli==1.2.1"]
# ///
"""Makes the site's font files in resources/fonts/.

Run with: pipx run tools/make-fonts.py
Or, with fontTools and Brotli installed on the system: ./tools/make-fonts.py

It downloads Adobe's and Noto's releases, checks them against pinned checksums,
and trims and renames the fonts. The output is committed, so the build does not
need this script; run it only to change the fonts. Every run makes identical
files.

The style sheet has a matching unicode-range for the math font. Change both
together.
"""

import hashlib
import io
import urllib.request
import zipfile
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

FONTS_DIR = Path(__file__).resolve().parent.parent / "resources" / "fonts"

# Release zips, with their SHA-256 checksums.
GITHUB = "https://github.com"
SOURCE_SANS = (
    f"{GITHUB}/adobe-fonts/source-sans/releases/download/3.052R/"
    "OTF-source-sans-3.052R.zip",
    "a4ebbdea20b08ccbd7bf3665a9462454eefdd01d9a6307129d3b3d4672981074",
)
SOURCE_CODE = (
    f"{GITHUB}/adobe-fonts/source-code-pro/releases/download/"
    "2.042R-u/1.062R-i/1.026R-vf/OTF-source-code-pro-2.042R-u_1.062R-i.zip",
    "754a2e3ebb945ae905d720ac5896b3b34acc9546dd6551ef9536869788629dae",
)
NOTO_MATH = (
    f"{GITHUB}/notofonts/math/releases/download/NotoSansMath-v3.000/"
    "NotoSansMath-v3.000.zip",
    "ac351837b41f8a897f020b97fb0f075ad574c1e9669fb5839ada1f92fd748356",
)

# Characters to keep, as inclusive ranges. Characters that a font does not
# have are ignored.
LATIN = [
    (0x0020, 0x007E),  # ASCII
    (0x00A0, 0x00FF),  # Western European letters and symbols
    (0x0152, 0x0153),  # OE ligatures
    (0x2010, 0x2027),  # dashes, curly quotes, ellipsis
    (0x2030, 0x203A),  # per mille, primes, angle quotes
    (0x20AC, 0x20AC),  # euro
    (0x2122, 0x2122),  # trademark
]
BOX_DRAWING = [(0x2500, 0x257F)]  # for dir trees in code
GREEK_AND_MATH = [
    (0x0370, 0x03FF),  # Greek
    (0x2070, 0x209F),  # superscripts and subscripts
    (0x2100, 0x214F),  # letterlike symbols, eg, ℝ
    (0x2190, 0x21FF),  # arrows, including ↩, which pandoc puts after notes
    (0x2200, 0x22FF),  # math operators
]

# Zip, file in the zip, output file, new family name, style, characters.
# Browsers download the math font only for pages that use its characters.
FONTS = [
    (SOURCE_SANS, "OTF/SourceSans3-Regular.otf", "body-regular",
     "Jfin Sans", "Regular", LATIN),
    (SOURCE_SANS, "OTF/SourceSans3-Bold.otf", "body-bold",
     "Jfin Sans", "Bold", LATIN),
    (SOURCE_SANS, "OTF/SourceSans3-It.otf", "body-italic",
     "Jfin Sans", "Italic", LATIN),
    (SOURCE_CODE, "OTF/SourceCodePro-Regular.otf", "code-regular",
     "Jfin Code", "Regular", LATIN + BOX_DRAWING),
    # Regular only. Browsers fake bold and italic for it.
    (NOTO_MATH, "NotoSansMath/unhinted/ttf/NotoSansMath-Regular.ttf",
     "math-regular", "Jfin Math", "Regular", GREEK_AND_MATH),
]

# Adobe's zips have no license file, so theirs are committed instead.
LICENSES = [(NOTO_MATH, "OFL.txt", "LICENSE-noto-sans-math.txt")]


def main():
    """Makes every font in FONTS, copies the licenses in LICENSES, and prints
    the file sizes."""
    zips = {}
    for release, _, _, _, _, _ in FONTS:
        if release not in zips:
            zips[release] = download_zip(release)

    # Start from scratch, so that fonts no longer made do not linger.
    for old_font in FONTS_DIR.glob("*.woff2"):
        old_font.unlink()

    total = 0
    for release, original, output, family, style, ranges in FONTS:
        output_file = FONTS_DIR / f"{output}.woff2"
        make_font(zips[release].read(original), output_file, family, style,
                  ranges)
        size = output_file.stat().st_size
        total += size
        print(f"{output_file.name:22} {size:>7,} bytes")
    print(f"{'total':22} {total:>7,} bytes")

    for release, original, output in LICENSES:
        (FONTS_DIR / output).write_bytes(zips[release].read(original))


def download_zip(release):
    """Downloads a release and checks its checksum. Returns it as a ZipFile.
    Stops the program if the checksum does not match.

    release: a (url, checksum) pair
    """
    url, checksum = release
    with urllib.request.urlopen(url) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != checksum:
        raise SystemExit(f"error: checksum does not match: {url}")
    return zipfile.ZipFile(io.BytesIO(data))


def make_font(original, output_file, family, style, ranges):
    """Trims, renames, and saves one font as WOFF2. Returns nothing.

    original: the original font file's contents
    output_file: the Path to write to
    family: the new family name, eg, "Jfin Sans"
    style: the style name, eg, "Bold"
    ranges: a list of (first, last) character codes to keep
    """
    # Keep the original timestamp, so that every run gives the same file.
    font = TTFont(io.BytesIO(original), recalcTimestamp=False)
    trim_font(font, ranges)
    rename_font(font, family, style)
    font.flavor = "woff2"
    font.save(output_file)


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

    Adobe's license does not let modified fonts use the name "Source". Noto's
    reserves no name, but the math font is renamed as well, to keep the rule
    simple.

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

    if "CFF " in font:  # Adobe's fonts keep a second copy of the names here
        cff = font["CFF "].cff
        cff.fontNames = [postscript_name]
        cff.topDictIndex[0].FullName = full_name
        cff.topDictIndex[0].FamilyName = family


main()
