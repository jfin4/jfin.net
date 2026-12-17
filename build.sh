#!/bin/sh

# Microscopic static site generator built around Pandoc. Provides a TOC
# home page and an arbitrary number of content pages. Makes assumptions
# about dir structure and markdown files formatting:
#   1. content dir names determine URL slug; each holds an index.md
#   2. YAML date in index.md determines TOC sorting; undated pages (like
#      about) go first
#   3. YAML title in index.md determines TOC entry name and html title tag
#   4. only images referenced in index.md are published
# The site is built in a staging dir and swapped in only if the whole build
# succeeds, so a failed build leaves the live site untouched.

set -e

# define variables -------------------------------------------------------------
case $(uname) in
  OpenBSD) production_dir='/var/www/htdocs/jfin/jfin.net' ;;
  *)       production_dir='/tmp/jfin.net' ;;
esac
font_size='20px'
site_name='jfin.net'
repo_url='https://github.com/jfin4/jfin.net'
code_bg='#f0f0f0'
code_bg_dark='#2b2b2b'
font="Source Sans 3"
mono="Source Code Pro"

# start fresh ------------------------------------------------------------------
staging=$production_dir.new
tmp=$(mktemp -d)
trap 'rm -rf "$tmp" "$staging"' EXIT
trap 'exit 1' HUP INT TERM
rm -rf "$staging"
mkdir -p "$staging"

# make includes ----------------------------------------------------------------

# # favicon
cat > "$staging/favicon.svg" << EOF
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <style>
    text { fill: #000 }
    @media (prefers-color-scheme: dark) {
      text { fill: #fff }
    }
  </style>
  <text x="20" y="80" font-size="90" font-family="sans-serif" font-weight="bold">jf</text>
</svg>
EOF

# head: favicon and google fonts
font_url=$(echo "$font" | tr ' ' '+')
mono_url=$(echo "$mono" | tr ' ' '+')
cat > "$tmp/head.h" << EOF
<link rel="icon" type="image/svg+xml" href="/favicon.svg">
<link rel="apple-touch-icon" href="/favicon.svg">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=$font_url:ital,wght@0,200..900;1,200..900&display=swap" rel="stylesheet">
<link href="https://fonts.googleapis.com/css2?family=$mono_url&display=swap" rel="stylesheet">
EOF

# site header
cat > "$tmp/siteheader.h" << EOF
<nav><a href="/">$site_name</a></nav>
EOF

# template that prints a document's toc row
cat > "$tmp/toc.tpl" << 'EOF'
<tr><td style="white-space: nowrap">$date$</td><td><a href="/$slug$">$title$</a></td></tr>
EOF

# filter that prints the local images a document references, one per line;
# skips urls (https:, data:, ...) and site-absolute paths
cat > "$tmp/images.lua" << 'EOF'
function Image(img)
  if not img.src:match('^%a[%w+.-]*:') and not img.src:match('^/') then
    io.write(img.src, '\n')
  end
end
EOF

# configure pandoc -------------------------------------------------------------
    # --math-method=mathjax\
my_pandoc() {
  pandoc\
    --standalone\
    --include-in-header="$tmp/head.h"\
    --include-before-body="$tmp/siteheader.h"\
    --mathjax\
    -V mainfont="\"$font\", sans-serif"\
    -V monofont="\"$mono\", monospace"\
    -V fontsize=$font_size\
    -V monobackgroundcolor=$code_bg\
    -V monobackgroundcolordark=$code_bg_dark\
    "$@"
}

# process content --------------------------------------------------------------

# exists even with no content, so sort below always has a file
: > "$tmp/toc-row"

for dir in "$(dirname "$0")/content"/*/; do
  dir=${dir%/}
  slug=${dir##*/}
  source=$dir/index.md

  # skip drafts
  [ -f "$source" ] || continue

  # define out path
  out=$staging/$slug
  mkdir -p "$out"

  # footer, per page since the link points at this page's source;
  # about gets none
  if [ "$slug" != about ]; then
    printf '<p><a href="%s">Suggest an edit</a></p>\n' \
      "$repo_url/edit/main/content/$slug/index.md" > "$tmp/sitefooter.h"
  else
    : > "$tmp/sitefooter.h"
  fi

  # convert content
  my_pandoc --include-after-body="$tmp/sitefooter.h" -o "$out/index.html" "$source"

  # copy images, only those referenced in source, keeping subdirs;
  # paths that climb out of the content dir are skipped
  pandoc --lua-filter="$tmp/images.lua" -t plain -o /dev/null "$source" |
  while IFS= read -r img; do
    case $img in ../*|*/../*) continue ;; esac
    mkdir -p "$out/$(dirname "$img")"
    cp "$dir/$img" "$out/$img"
  done

  # make toc row
  pandoc --template="$tmp/toc.tpl" -V slug="$slug" --wrap=none -t html "$source" \
    >> "$tmp/toc-row"
done

# make toc ---------------------------------------------------------------------
# rows start alike, so they sort by date: undated first, then newest first;
# sed drops notes like ", updated YYYY-MM-DD" from the date cell
{
  echo '<table>'
  echo '<tbody style="border: none; vertical-align: top">'
  LC_ALL=C sort -r "$tmp/toc-row" | sed 's/\(nowrap">[^,<]*\)[^<]*/\1/'
  echo '</tbody>'
  echo '</table>'
} > "$tmp/toc.html"
my_pandoc -f html -M pagetitle="$site_name" -o "$staging/index.html" "$tmp/toc.html"

# publish ----------------------------------------------------------------------
# swap staging in for the live site; the gap between the two renames is
# instant, unlike rebuilding in place
rm -rf "$production_dir.old"
if [ -d "$production_dir" ]; then
  mv "$production_dir" "$production_dir.old"
fi
mv "$staging" "$production_dir"
rm -rf "$production_dir.old"
