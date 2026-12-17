#!/bin/ksh

# Microscopic static site generator built around Pandoc. Provides a TOC
# landing page and an arbitrary number of entry pages. Makes assumptions
# about dir structure and markdown files formatting:
#   1. Entry dir names determine TOC sorting and URL slug
#   2. Markdown file names (one per entry) determine html title tags
#   3. First level 1 header in markdown files determines TOC entry name

# define variables -------------------------------------------------------------
entries_dir="$(dirname $0)/content"
production_dir='/var/www/htdocs/jfin.net'
font_size='20px'
banner_text='John Inman'
favicon_text='🌿'
code_bg='#f0f0f0'
font="Source Sans 3"
mono="Source Code Pro"

# start fresh ------------------------------------------------------------------
rm -rf $production_dir/*

# make favicon -----------------------------------------------------------------
# write file
cat > "$production_dir/favicon.svg" << EOF
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <text y=".9em" font-size="90">$favicon_text</text>
</svg>
EOF

# reference file
cat > /tmp/favicon.h << EOF
<link rel="icon" type="image/svg+xml" href="/favicon.svg">
<link rel="apple-touch-icon" href="/favicon.svg">
EOF

# load google fonts ------------------------------------------------------------
font_url=$(echo "$font" | tr ' ' '+')
mono_url=$(echo "$mono" | tr ' ' '+')
cat > /tmp/googlefonts.h << EOF
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=$font_url:ital,wght@0,200..900;1,200..900&display=swap" rel="stylesheet">
<link href="https://fonts.googleapis.com/css2?family=$mono_url&display=swap" rel="stylesheet">
EOF

# configure pandoc -------------------------------------------------------------
my_pandoc() {
  pandoc\
    --standalone\
    --include-in-header=/tmp/favicon.h\
    --include-in-header=/tmp/googlefonts.h\
    --mathjax\
    -V mainfont="\"$font\", sans-serif"\
    -V monofont="\"$mono\", monospace"\
    -V fontsize=$font_size\
    -V monobackgroundcolor=$code_bg\
    "$@"
}

# render entries ---------------------------------------------------------------
entries=
for dir in $entries_dir/*/; do
  dir=${dir%/}
  date=${dir##*/}

  # first .md file in dir
  source=
  for f in "$dir"/*.md; do
    [ -f "$f" ] && { source=$f; break; }
  done
  [ -n "$source" ] || continue

  out=$production_dir/$date
  mkdir -p "$out"
  my_pandoc -o "$out/index.html" "$source"

  # only assets referenced in source move to production
  sed -n 's/.*!\[.*\](\([^)]*\)).*/\1/p' "$source" |
  while IFS= read -r img; do
    cp "$dir/$img" "$out/"
  done

  title=$(sed -n '/^# /{ s/^# //p;q; }' "$source")
  entries="$entries<tr><td>$date</td><td><a href=\"/$date\">$title</a></td></tr>"
done

# make toc ---------------------------------------------------------------------
cat > '/tmp/John Inman.html' << EOF
<h1>$banner_text</h1>
<table>$entries</table>
EOF
my_pandoc -f html -o $production_dir/index.html '/tmp/John Inman.html'
