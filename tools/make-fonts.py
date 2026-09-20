#!/usr/bin/env -S pipx run

# /// script
# requires-python = ">=3.9"
# dependencies = ["fonttools==4.69.1", "brotli==1.2.1"]
# ///
"""Makes the site's font files in static/fonts/.

Run with: ./tools/make-fonts.py

It downloads Cabin, Source Code Pro, and Noto Sans Math, checks them against
pinned checksums, and trims and renames the fonts. The output is committed, so
the build does not need this script; run it only to change the fonts. Every run
makes identical files.

The style sheet has a matching unicode-range for the math font. Change both
together.
"""

import hashlib
import io
import urllib.request
import zipfile
from pathlib import Path
from typing import NamedTuple

from fontTools import subset
from fontTools.ttLib import TTFont

FONTS_DIR = Path(__file__).resolve().parent.parent / "static" / "fonts"

# Release zips, with their SHA-256 checksums. Cabin has no releases, so its zip
# is GitHub's copy of the whole repository at one commit.
GITHUB = "https://github.com"
CABIN_COMMIT = "70efa8c3179359cc50b01ca184fec8a694156140"
CABIN_DIR = f"Cabin-{CABIN_COMMIT}"  # the dir inside the zip
CABIN = (
    f"{GITHUB}/impallari/Cabin/archive/{CABIN_COMMIT}.zip",
    "6b06bf1d8bd2ab93cee372099197c8050fd7f8bd5ff1403ca773af50241215e3",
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


class Font(NamedTuple):
    release: tuple  # one of the releases above
    original: str   # the font file in the release's zip
    output: str     # the name of the new file, without .woff2
    family: str     # the new family name
    style: str
    ranges: list    # the characters to keep


# Browsers download the math font only for pages that use its characters.
FONTS = [
    Font(CABIN, f"{CABIN_DIR}/fonts/OTF/Cabin-Regular.otf", "body-regular",
         "Jfin Sans", "Regular", LATIN),
    # Semibold serves as the site's bold.
    Font(CABIN, f"{CABIN_DIR}/fonts/OTF/Cabin-SemiBold.otf", "body-bold",
         "Jfin Sans", "Bold", LATIN),
    Font(CABIN, f"{CABIN_DIR}/fonts/OTF/Cabin-Italic.otf", "body-italic",
         "Jfin Sans", "Italic", LATIN),
    Font(SOURCE_CODE, "OTF/SourceCodePro-Regular.otf", "code-regular",
         "Jfin Code", "Regular", LATIN + BOX_DRAWING),
    # Regular only. Browsers fake bold and italic for it.
    Font(NOTO_MATH, "NotoSansMath/unhinted/ttf/NotoSansMath-Regular.ttf",
         "math-regular", "Jfin Math", "Regular", GREEK_AND_MATH),
]


def main():
    """Makes every font in FONTS, and copies the licenses in the zips."""
    zips = {release: download_zip(release)
            for release in {font.release for font in FONTS}}

    # Start from scratch, so that fonts no longer made do not linger.
    for old_font in FONTS_DIR.glob("*.woff2"):
        old_font.unlink()

    for font in FONTS:
        make_font(font, zips[font.release])

    # Adobe's zip has no license file, so its license is committed instead.
    (FONTS_DIR / "LICENSE-cabin.txt").write_bytes(
        zips[CABIN].read(f"{CABIN_DIR}/OFL.txt"))
    (FONTS_DIR / "LICENSE-noto-sans-math.txt").write_bytes(
        zips[NOTO_MATH].read("OFL.txt"))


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


def make_font(font, release_zip):
    """Trims, renames, and saves one font as WOFF2.

    font: a Font
    release_zip: the font's release, as a ZipFile
    """
    original = io.BytesIO(release_zip.read(font.original))
    # Keep the original timestamp, so that every run gives the same file.
    ttfont = TTFont(original, recalcTimestamp=False)
    trim_font(ttfont, font.ranges)
    rename_font(ttfont, font.family, font.style)
    ttfont.flavor = "woff2"
    ttfont.save(FONTS_DIR / f"{font.output}.woff2")


def trim_font(ttfont, ranges):
    """Removes all characters of ttfont that are outside ranges.

    ttfont: a TTFont, changed in place
    ranges: a list of (first, last) character codes
    """
    options = subset.Options()
    options.name_IDs = ["*"]  # keep the copyright and license text
    subsetter = subset.Subsetter(options)
    subsetter.populate(
        unicodes=[c for first, last in ranges for c in range(first, last + 1)]
    )
    subsetter.subset(ttfont)


def rename_font(ttfont, family, style):
    """Gives ttfont a new name.

    Adobe's license does not let modified fonts use the name "Source". Cabin's
    and Noto's reserve no name, but those fonts are renamed as well, to keep the
    rule simple.

    ttfont: a TTFont, changed in place
    family: the new family name, eg, "Jfin Sans"
    style: the style name, eg, "Bold"
    """
    full_name = f"{family} {style}"
    postscript_name = f"{family.replace(' ', '')}-{style}"
    new_names = {  # the keys are name IDs, set by the OpenType standard
        1: family,
        3: f"{full_name} (trimmed)",  # the unique identifier
        4: full_name,
        6: postscript_name,
        16: family,  # again, in families with more than the four basic styles
    }
    for record in ttfont["name"].names:
        if record.nameID in new_names:
            record.string = new_names[record.nameID]

    if "CFF " in ttfont:  # OTF fonts keep a second copy of the names here
        cff = ttfont["CFF "].cff
        cff.fontNames = [postscript_name]
        cff.topDictIndex[0].FullName = full_name
        cff.topDictIndex[0].FamilyName = family


main()
