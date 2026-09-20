# jfin.net

The source of [jfin.net](https://jfin.net), a personal blog. A pandoc Lua
script turns markdown into a static site with side notes and dark mode, and no
JavaScript. When a choice is not covered here, pick the simpler option. Simpler
means quicker to understand, not shorter.

## Dependencies

| Tool | Arch package | Needed for |
|------|--------------|------------|
| pandoc 3.15 | `pandoc-bin` (AUR) | building the site |
| git | `git` | deploying |
| rsync, ssh | `rsync`, `openssh` | deploying |
| Python 3 | `python` | previewing |
| pipx | `python-pipx` | remaking fonts and favicon |
| ImageMagick | `imagemagick` | making small copies of photos |

The server needs `rsync` too, but not pandoc. The build warns if the pandoc
version differs from 3.15, since pandoc's HTML can change between versions.

## Writing

The dirs are named as in Hugo. Each entry is a dir in `content/` with an
`index.md`. The dir's name is the entry's address: `content/my-trip/` becomes
`https://jfin.net/my-trip/`, or `https://jfin.net/drafts/my-trip/` if it is a
draft.

```markdown
---
title: My Trip to Ireland
date: 2026-12-20
lastmod: 2026-12-22
draft: true
---

## A heading

Text, with notes.[^1] Link to other entries with a slash at both ends:
[My Garden](/my-garden/).

![Rainfall by month.](rain.svg){alt="Bar chart: rain peaks in November."}

[^1]: Notes appear in the margin on wide screens.
```

- `title` and `date` are required. `lastmod`, the date of the last update, is
  optional. The build stops if either is not a real date, as `YYYY-MM-DD`. The
  home page does not show dates, but lists the newest `date` first.
- `draft: true` puts an entry in `/drafts/` and asks search engines to leave it
  out. Drafts are public, but the home page does not list them. Delete the line
  to publish the entry, which changes its address; the build stops if another
  page still links to the old one.
- The title is the page's top heading, so headings in the text start at `##`.
- HTML comments, `<!-- like this -->`, are not published.
- An entry cannot have the same name as something in `static/`, eg,
  `fonts`, and cannot be called `drafts`.
- Pandoc uses a figure's caption as its alt text unless you give one, as above.

### The home pages

The home page is `content/_index.md`, and the one for drafts is
`content/drafts/_index.md`. Each needs a title, and may have text. The build
adds the list of entries at the end.

### Links and files

Everything in an entry's dir is published with it, except `index.md`. The build
stops if a link or image points to something that is not in the built site. It
does not check URLs, `#fragment` links, or raw HTML. Links to other entries must
end in a slash, since that is the page's real address.

### Figures

In dark mode, CSS inverts every SVG image: black becomes white, and colors
keep roughly the same hue. So draw figures in black or dark gray on a
transparent background. Photos are not changed.

To keep a page light, show a small, square copy of a photo in a note, and link
it to the full one. CSS makes images in notes as wide as the margin, 384 px, and
sharp screens need twice that. This keeps the middle of the photo; to keep
another part, change `center` to, eg, `north`:

```sh
magick photo.jpg -resize '768x768^' -gravity center -extent 768x768 \
    -strip -quality 80 photo-small.jpg
```

```markdown
[^leak]: The caption. [![What the photo shows](photo-small.jpg)](photo.jpg)
```

## Building and previewing

```sh
./build.lua  # builds the site into public/
python3 -m http.server -d public
```

Then open http://localhost:8000. Opening the pages as files will not work,
because they use paths like `/style.css`.

## Deploying

Commit and push to `main` first; the script refuses otherwise, so that "Suggest
an Edit" always shows the text that is live. It also stops if the build fails.

```sh
./deploy.sh            # deploys the site
./deploy.sh --dry-run  # lists what would change on the server
```

It deletes files on the server that are not part of the site, so the live dir
must hold nothing else. The server is the SSH alias `server`, and the live dir
is `/var/www/htdocs/jfin.net/`.

For a missing page, the server shows `static/404.html` only if the site's block
in `/etc/httpd.conf` has the line `errdocs "/htdocs/jfin.net"`. The page's
`<head>` repeats lines from `layouts/all.html`, so change both together.

## Remaking fonts and favicon

Their output is committed, so this is only needed to change them. The scripts
run through pipx, which installs the library versions pinned at the top of each.
The fonts they download are pinned by checksum, so every run makes the same
files.

```sh
./tools/make-fonts.py    # static/fonts/
./tools/make-favicon.py  # static/favicon.svg
```

- Body text is Cabin (regular, semibold as bold, italic) and code is Source
  Code Pro, trimmed to Western European Latin. Greek, math, and the ↩ that ends
  each note come from Noto Sans Math, which browsers download only for pages
  that need it.
- Adobe's license does not let modified fonts use the name "Source", so all the
  trimmed fonts are renamed, eg, "Jfin Sans". Their licenses are published with
  them.
- The favicon is "jf" in the bold font, stored as outlines, because favicons
  cannot load web fonts.

## Side notes

Notes are ordinary pandoc footnotes. On wide screens, CSS puts them in the
margin, beside their references. On narrow screens, in print, and in browsers
without CSS anchor positioning, they are a numbered list at the end. The
comments in `static/style.css` explain how this works.

A long note near the end of an entry may run down past the end of the text.

## Code style

- `build.lua` uses only pandoc's built-in Lua modules.
- It reads top down: `main()` first, then the functions it calls, in the order
  they are called. `main()` runs on the last line.
- Comments give reasons, and describe data that the code does not make plain.
  They do not repeat what a name already says.
- Function names start with verbs (`get_`, `write_`); other names are nouns.

## Not included

On purpose: a feed (until someone asks), tags, search, comments, analytics,
pagination, live reload, incremental builds, syntax highlighting, and
JavaScript.

## Layout

```
build.lua   builds the site
deploy.sh   builds the site and copies it to the server
content/    the home pages and the entries, including the style test page
layouts/    all.html, the template for every page
static/     style sheet, favicon, fonts, and 404 page, copied as they are
tools/      scripts that make the fonts and favicon
public/     build output (ignored by git)
```
