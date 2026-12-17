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
#
# The script reads top down: main gives the whole process, and each function
# after it is followed by the functions it calls. main runs at the very end,
# once everything is defined.

set -e

# settings ---------------------------------------------------------------------

# site
site_name='jfin.net'
repo_url='https://github.com/jfin4/jfin.net'
content_dir="$(dirname "$0")/content"

# style
font='Source Sans 3'
mono='Source Code Pro'
font_size='20px'
code_bg='#f0f0f0'
code_bg_dark='#2b2b2b'

# main -------------------------------------------------------------------------

main() {
  # build in a staging dir next to the live site; tmp holds files pandoc
  # reads. both are removed on exit, and signals exit so that still happens
  production=$(get_production_dir)
  staging=$production.new
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp" "$staging"' EXIT
  trap 'exit 1' HUP INT TERM
  rm -rf "$staging"
  mkdir -p "$staging"

  # write the files every page shares
  make_favicon > "$staging/favicon.svg"
  make_toc_template
  make_images_filter

  # build the content pages, keeping each one's toc row; rows are captured
  # before use, since a pipeline would hide a failed build
  toc_rows=$(build_pages "$staging")

  # build the home page from the toc rows
  printf '%s\n' "$toc_rows" |
    sort_toc_rows |
    trim_toc_dates |
    make_toc_table |
    render_index "$staging/index.html"

  # go live
  publish "$staging" "$production"
}

# set up -----------------------------------------------------------------------

# prints where the live site goes: the web root on the server, a scratch dir
# anywhere else for previewing
get_production_dir() {
  case $(uname) in
    OpenBSD) echo '/var/www/htdocs/jfin/jfin.net' ;;
    *)       echo '/tmp/jfin.net' ;;
  esac
}

# prints the favicon
make_favicon() {
  cat <<- 'EOF'
	<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
	  <style>
	    text { font: bold 90px sans-serif; text-anchor: middle }
	    @media (prefers-color-scheme: dark) { text { fill: #fff } }
	  </style>
	  <text x="50" y="75">jf</text>
	</svg>
	EOF
}

# writes the pandoc template that renders a page as its toc row
make_toc_template() {
  cat <<- 'EOF' > "$tmp/toc.tpl"
	<tr><td style="white-space: nowrap">$date$</td><td><a href="/$slug$">$title$</a></td></tr>
	EOF
}

# writes the pandoc filter that lists the local images a page references, one
# per line; skips urls (https:, data:, ...) and site-absolute paths
make_images_filter() {
  cat <<- 'EOF' > "$tmp/images.lua"
	function Image(img)
	  if not img.src:match('^%a[%w+.-]*:') and not img.src:match('^/') then
	    io.write(img.src, '\n')
	  end
	end
	EOF
}

# build content pages ----------------------------------------------------------

# builds every page that isn't a draft (a dir without index.md) and prints
# their toc rows
#   $1  site dir
build_pages() (
  for dir in "$content_dir"/*/; do
    dir=${dir%/}
    [ -f "$dir/index.md" ] || continue
    build_page "$dir" "$1"
  done
)

# builds one page into the site, under its slug, and prints its toc row
#   $1  page's content dir
#   $2  site dir
build_page() (
  slug=${1##*/}
  out=$2/$slug
  mkdir -p "$out"
  render_page "$1/index.md" "$out/index.html" "$slug"
  copy_images "$1" "$out"
  make_toc_row "$slug" "$1/index.md"
)

# renders a page's markdown source to html, with its footer
#   $1  markdown source
#   $2  html output
#   $3  page slug
render_page() {
  run_pandoc -V include-after="$(make_after_body_include "$3")" -o "$2" "$1"
}

# prints a page's footer, which links to the page's source for edits; about
# gets none
#   $1  page slug
make_after_body_include() {
  [ "$1" = about ] ||
    printf '<p><a href="%s">Suggest an edit</a></p>\n' \
      "$repo_url/edit/main/content/$1/index.md"
}

# copies the images a page references, keeping subdirs; paths that climb out
# of the content dir are skipped
#   $1  page's content dir
#   $2  page's output dir
copy_images() {
  list_images "$1/index.md" |
    while IFS= read -r img; do
      case $img in ../*|*/../*) continue ;; esac
      copy_file "$1/$img" "$2/$img"
    done
}

# prints the local images a page references, one per line
#   $1  markdown source
list_images() {
  pandoc --lua-filter="$tmp/images.lua" -t plain -o /dev/null "$1"
}

# copies a file, making its parent dirs
#   $1  file to copy
#   $2  destination path
copy_file() {
  mkdir -p "$(dirname "$2")"
  cp "$1" "$2"
}

# prints a page's toc row
#   $1  page slug
#   $2  markdown source
make_toc_row() {
  pandoc --template="$tmp/toc.tpl" -V slug="$1" --wrap=none -t html "$2"
}

# build home page --------------------------------------------------------------

# sorts toc rows: undated first, then newest first. every row starts with the
# same markup and then its date, so a plain reverse sort orders them by date
sort_toc_rows() {
  LC_ALL=C sort -r
}

# drops notes like ", updated YYYY-MM-DD" from toc rows' date cells; they only
# matter for sorting
trim_toc_dates() {
  sed 's/\(nowrap">[^,<]*\)[^<]*/\1/'
}

# wraps toc rows in a table
make_toc_table() {
  echo '<table>'
  echo '<tbody style="border: none; vertical-align: top">'
  cat
  echo '</tbody>'
  echo '</table>'
}

# renders the toc table on stdin to the home page
#   $1  home page output
render_index() {
  run_pandoc -f html -M pagetitle="$site_name" -o "$1"
}

# configure pandoc -------------------------------------------------------------

# runs pandoc with what every page and the home page share: standalone html,
# math, the site's fonts and colors, and the head and site header includes.
# includes go in as template variables, which pandoc inserts verbatim, so
# they need no files
#   $@  further pandoc options and input files
#
# `--mathjax` is deprecated in favor of `--math-method=mathjax` in newer
# versions of pandoc but openbsd still ships older version
run_pandoc() {
  pandoc \
    --standalone \
    --mathjax \
    -V header-includes="$(make_in_header_include)" \
    -V include-before="$(make_before_body_include)" \
    -V mainfont="\"$font\", sans-serif" \
    -V monofont="\"$mono\", monospace" \
    -V fontsize="$font_size" \
    -V monobackgroundcolor="$code_bg" \
    -V monobackgroundcolordark="$code_bg_dark" \
    "$@"
}

# prints the head include: favicon and google fonts
make_in_header_include() {
  cat <<- EOF
	<link rel="icon" type="image/svg+xml" href="/favicon.svg">
	<link rel="apple-touch-icon" href="/favicon.svg">
	<link rel="preconnect" href="https://fonts.googleapis.com">
	<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
	<link href="https://fonts.googleapis.com/css2?family=$(urlify "$font"):ital,wght@0,200..900;1,200..900&display=swap" rel="stylesheet">
	<link href="https://fonts.googleapis.com/css2?family=$(urlify "$mono")&display=swap" rel="stylesheet">
	EOF
}

# prints a font family name as google fonts wants it in a url
#   $1  font family name, e.g. "Source Sans 3"
urlify() {
  echo "$1" | tr ' ' '+'
}

# prints the site header include: a nav link home
make_before_body_include() {
  cat <<- EOF
	<nav><a href="/">$site_name</a></nav>
	EOF
}

# publish ----------------------------------------------------------------------

# swaps staging in for the live site; the gap between the two renames is
# instant, unlike rebuilding in place
#   $1  staging dir
#   $2  production dir
publish() {
  rm -rf "$2.old"
  if [ -d "$2" ]; then
    mv "$2" "$2.old"
  fi
  mv "$1" "$2"
  rm -rf "$2.old"
}

# run --------------------------------------------------------------------------

main "$@"
