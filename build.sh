#!/bin/sh

# Microscopic static site generator built around Pandoc. Provides a site
# index home page and an arbitrary number of content pages. Makes assumptions
# about dir structure and markdown files formatting:
#   1. content dir names determine URL slug; each holds an index.md
#   2. YAML date in index.md determines site index sorting; undated pages (like
#      about) go first
#   3. YAML title in index.md determines site index entry name and html title
#      tag
#   4. only images referenced in index.md are published
# The site is built in a staging dir and swapped in only if the whole build
# succeeds, so a failed build leaves the live site untouched.
#
# The script also models a few rules, applied everywhere rather than case by
# case so they can be checked by reading; comments mark any exception:
#   - read top down: main first, each function followed by the ones it calls
#   - pandoc reads markdown and yaml, through its templates and lua filters;
#     shell tools handle files, processes and text the script itself made.
#     A second parser for the same format could disagree with pandoc
#   - functions print; the caller picks the destination. Only file writers
#     (pandoc -o, cp) write, and they take the path as an argument
#   - data lives in variables; tmp holds only what pandoc must read from disk
#   - functions that set variables use ( ), not { }, since sh has no `local`
#   - comments give reasons and arguments, not a retelling of the code

# set -e stops the build on failure, except where it can't see:
#   - `a | b` reports only b, and `cmd "$(a)"` drops a's status entirely.
#     So anything that can fail is first captured on its own, `x=$(a)`,
#     which keeps its status, and only then piped or passed on. Commands
#     that can't plausibly fail (printf, sort, sed, tr) can go anywhere
#   - functions called as conditions (`if f`, `f || g`) run without it
#   - bash outside POSIX mode drops it inside $( ), so run this with sh
# pipefail is avoided: it also fails pipelines that stop reading early on
# purpose (`| head`), and capturing first keeps each check in view
set -e

# settings ---------------------------------------------------------------------

# site
site_name='jfin.net'
repo_url='https://github.com/jfin4/jfin.net'
content_dir="$(dirname "$0")/content"

# style
main_font='Source Sans 3'
mono_font='Source Code Pro'
font_size='20px'
mono_bg='#f0f0f0'
mono_bg_dark='#2b2b2b'

# main -------------------------------------------------------------------------

main() {
  # build in a staging dir next to the live site; tmp holds the files pandoc
  # must read from disk. both are removed on exit, and signals exit so that
  # still happens. these variables are the script's only globals
  live=$(get_live_dir)
  staging=$live.new
  tmp=$(mktemp -d)
  site_index_row_template=$tmp/site_index_row.tpl
  images_filter=$tmp/images.lua
  trap 'rm -rf "$tmp" "$staging"' EXIT
  trap 'exit 1' HUP INT TERM
  rm -rf "$staging"
  mkdir -p "$staging"

  # write the files every page shares
  make_favicon > "$staging/favicon.svg"
  make_site_index_row_template > "$site_index_row_template"
  make_images_filter > "$images_filter"

  # build the html every page shares, once rather than per page
  head_tags=$(make_head_tags)
  nav=$(make_nav)

  # build the content pages, keeping each one's site index row; rows are
  # captured before use, since a pipeline would hide a failed build
  site_index_rows=$(build_pages "$staging")

  # build the home page, the site index, from its rows
  printf '%s\n' "$site_index_rows" |
    sort_site_index_rows |
    trim_site_index_dates |
    make_site_index_table |
    render_site_index "$staging/index.html"

  # go live
  publish "$staging" "$live"
}

# set up -----------------------------------------------------------------------

# prints where the live site goes: the web root on the server, a scratch dir
# anywhere else for previewing
get_live_dir() {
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

# prints the pandoc template that renders a page as its site index row
make_site_index_row_template() {
  cat <<- 'EOF'
	<tr><td style="white-space: nowrap">$date$</td><td><a href="/$slug$">$title$</a></td></tr>
	EOF
}

# prints the pandoc filter that lists the local images a page references, one
# per line; skips urls (https:, data:, ...) and site-absolute paths
make_images_filter() {
  cat <<- 'EOF'
	function Image(img)
	  if not img.src:match('^%a[%w+.-]*:') and not img.src:match('^/') then
	    io.write(img.src, '\n')
	  end
	end
	EOF
}

# build content pages ----------------------------------------------------------

# builds every page that isn't a draft (a dir without index.md) and prints
# their site index rows
#   $1  site dir
build_pages() (
  for dir in "$content_dir"/*/; do
    dir=${dir%/}
    [ -f "$dir/index.md" ] || continue
    build_page "$dir" "$1"
  done
)

# builds one page into the site, under its slug, and prints its site index row
#   $1  page's content dir
#   $2  site dir
build_page() (
  slug=${1##*/}
  out=$2/$slug
  mkdir -p "$out"
  render_page "$1/index.md" "$out/index.html" "$slug"
  copy_images "$1" "$out"
  make_site_index_row "$slug" "$1/index.md"
)

# renders a page's markdown source to html, with its footer
#   $1  markdown source
#   $2  html output
#   $3  page slug
render_page() (
  footer=$(make_footer "$3")
  run_pandoc -V include-after="$footer" -o "$2" "$1"
)

# prints a page's footer, which links to the page's source for edits; about
# gets none
#   $1  page slug
make_footer() {
  [ "$1" = about ] ||
    printf '<p><a href="%s">Suggest an edit</a></p>\n' \
      "$repo_url/edit/main/content/$1/index.md"
}

# copies the images a page references, keeping subdirs. the list is captured
# before the loop so a failed pandoc stops the build. skips paths that climb
# out of the content dir, and the blank line a page with no images gives
#   $1  page's content dir
#   $2  page's output dir
copy_images() (
  images=$(list_images "$1/index.md")
  printf '%s\n' "$images" |
    while IFS= read -r img; do
      case $img in ''|../*|*/../*) continue ;; esac
      copy_file "$1/$img" "$2/$img"
    done
)

# prints the local images a page references, one per line
#   $1  markdown source
list_images() {
  pandoc --lua-filter="$images_filter" -t plain -o /dev/null "$1"
}

# copies a file, making its parent dirs
#   $1  file to copy
#   $2  destination path
copy_file() {
  mkdir -p "$(dirname "$2")"
  cp "$1" "$2"
}

# prints a page's site index row
#   $1  page slug
#   $2  markdown source
make_site_index_row() {
  pandoc --template="$site_index_row_template" -V slug="$1" --wrap=none \
    -t html "$2"
}

# build site index -------------------------------------------------------------

# sorts site index rows: undated first, then newest first. every row starts
# with the same markup and then its date, so a plain reverse sort orders them
# by date
sort_site_index_rows() {
  LC_ALL=C sort -r
}

# drops notes like ", updated YYYY-MM-DD" from site index rows' date cells;
# they only matter for sorting
trim_site_index_dates() {
  sed 's/\(nowrap">[^,<]*\)[^<]*/\1/'
}

# wraps site index rows in a table
make_site_index_table() {
  echo '<table>'
  echo '<tbody style="border: none; vertical-align: top">'
  cat
  echo '</tbody>'
  echo '</table>'
}

# renders the site index table on stdin to the home page
#   $1  home page output
render_site_index() {
  run_pandoc -f html -M pagetitle="$site_name" -o "$1"
}

# configure pandoc -------------------------------------------------------------

# runs pandoc with what every page and the home page share: standalone html,
# math, the site's fonts and colors, and the head tags and nav built in main.
# html goes in as template variables (-V), which pandoc inserts verbatim, so
# it needs no files, unlike --include-in-header and friends
#   $@  further pandoc options and input files
#
# `--mathjax` is deprecated in favor of `--math-method=mathjax` in newer
# versions of pandoc but openbsd still ships older version
run_pandoc() {
  pandoc \
    --standalone \
    --mathjax \
    -V header-includes="$head_tags" \
    -V include-before="$nav" \
    -V mainfont="\"$main_font\", sans-serif" \
    -V monofont="\"$mono_font\", monospace" \
    -V fontsize="$font_size" \
    -V monobackgroundcolor="$mono_bg" \
    -V monobackgroundcolordark="$mono_bg_dark" \
    "$@"
}

# prints the tags for the head: favicon and google fonts. the font urls are
# built first, so a failure would stop the build (see set -e)
make_head_tags() (
  main_font_url=$(make_font_url "$main_font" ':ital,wght@0,200..900;1,200..900')
  mono_font_url=$(make_font_url "$mono_font")
  cat <<- EOF
	<link rel="icon" type="image/svg+xml" href="/favicon.svg">
	<link rel="apple-touch-icon" href="/favicon.svg">
	<link rel="preconnect" href="https://fonts.googleapis.com">
	<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
	<link href="$main_font_url" rel="stylesheet">
	<link href="$mono_font_url" rel="stylesheet">
	EOF
)

# prints the google fonts stylesheet url for a font family. google wants
# spaces in the family name as +
#   $1  font family name, e.g. "Source Sans 3"
#   $2  optional styles to load, e.g. ":ital,wght@0,200..900"; default is
#       regular only
#
# printf, not echo, for anything held in a variable: depending on the shell,
# echo treats backslashes or a leading - as options. echo is fine for fixed
# text, as in make_site_index_table
make_font_url() (
  family=$(printf '%s\n' "$1" | tr ' ' '+')
  printf 'https://fonts.googleapis.com/css2?family=%s%s&display=swap\n' \
    "$family" "$2"
)

# prints the site header: a nav link home
make_nav() {
  cat <<- EOF
	<nav><a href="/">$site_name</a></nav>
	EOF
}

# publish ----------------------------------------------------------------------

# swaps staging in for the live site; the gap between the two renames is
# instant, unlike rebuilding in place
#   $1  staging dir
#   $2  live dir
publish() {
  # clears any .old left by an earlier build that died mid-publish
  rm -rf "$2.old"
  if [ -d "$2" ]; then
    mv "$2" "$2.old"
  fi
  mv "$1" "$2"
  rm -rf "$2.old"
}

# run --------------------------------------------------------------------------

main
