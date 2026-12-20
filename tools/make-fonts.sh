#!/bin/sh
# Makes the site's font files from Adobe's releases. Run it only to change the
# fonts: its output, resources/fonts/, is committed, and the build does not
# need this script.
#
# Needs python3, curl, and unzip. Everything else is downloaded into a
# temporary dir that is removed at the end. Versions and checksums are pinned
# so that every run makes identical files.

set -eu

sans_url=https://github.com/adobe-fonts/source-sans/releases/download/3.052R/OTF-source-sans-3.052R.zip
sans_sum=a4ebbdea20b08ccbd7bf3665a9462454eefdd01d9a6307129d3b3d4672981074
code_url=https://github.com/adobe-fonts/source-code-pro/releases/download/2.042R-u/1.062R-i/1.026R-vf/OTF-source-code-pro-2.042R-u_1.062R-i.zip
code_sum=754a2e3ebb945ae905d720ac5896b3b34acc9546dd6551ef9536869788629dae

tools_dir=$(cd "$(dirname "$0")" && pwd)
fonts_dir=$tools_dir/../resources/fonts
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

# The trimming tools, kept out of the system's python.
python3 -m venv "$work_dir/venv"
"$work_dir/venv/bin/pip" install --quiet --disable-pip-version-check \
    fonttools==4.69.1 brotli==1.2.1

# The original fonts.
curl -fsSL -o "$work_dir/sans.zip" "$sans_url"
curl -fsSL -o "$work_dir/code.zip" "$code_url"
echo "$sans_sum  $work_dir/sans.zip" | sha256sum --check --quiet
echo "$code_sum  $work_dir/code.zip" | sha256sum --check --quiet
unzip -q "$work_dir/sans.zip" -d "$work_dir/originals"
unzip -qo "$work_dir/code.zip" -d "$work_dir/originals"

mkdir -p "$fonts_dir"
"$work_dir/venv/bin/python" "$tools_dir/trim-fonts.py" \
    "$work_dir/originals/OTF" "$fonts_dir"
