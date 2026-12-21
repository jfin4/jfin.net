# jfin.net

The source of [jfin.net](https://jfin.net), a personal blog. A pandoc Lua
script turns markdown into a static site with side notes and dark mode, and no
JavaScript. When a choice is not covered here, pick the simpler option.

## Dependencies

| Tool | Arch package | Needed for |
|------|--------------|------------|
| pandoc 3.15 | `pandoc-bin` (AUR) | building the site |
| git | `git` | deploying |
| rsync, ssh | `rsync`, `openssh` | deploying |
| Python 3 | `python` | previewing; remaking fonts and favicon |
| pipx, or fontTools and Brotli | `python-pipx`, or `python-fonttools` and `python-brotli` | remaking fonts and favicon |

The server needs `rsync` too, but not pandoc. The build warns if the pandoc
version differs from 3.15, since pandoc's HTML can change between versions.

## Writing

Each entry is a dir in `content/` with an `index.md`. The dir's name is the
entry's URL: `content/my-trip/` becomes `https://jfin.net/my-trip/`.

```markdown
---
title: My Trip to Ireland
date: 2026-12-20
updated: 2026-12-22
---

## A heading

Text, with notes.[^1] Link to other entries with a trailing slash:
[About](../about/).

![Rainfall by month.](rain.svg){alt="Bar chart: rain peaks in November."}

[^1]: Notes appear in the margin on wide screens.
```

- `title` is required. `date` and `updated` are optional, as `YYYY-MM-DD`.
  The index shows only `date`.
- An entry without a `date` is pinned to the top of the index, eg, About.
  Pinned entries have no dates and no "Suggest an edit" link.
- The title is the page's top heading, so headings in the text start at `##`.
- Pandoc uses a figure's caption as its alt text unless you give one, as above.
- Drafts are entry dirs in `drafts/`, which git ignores, so back them up
  separately. To publish one, move its dir to `content/`.

### Links and files

The build checks every link and image:

| Target | Result |
|--------|--------|
| a URL, `#fragment`, or `/path` | left alone |
| another entry, eg, `../about/` | must exist, and end in a slash |
| a file in the entry dir, eg, `rain.svg` | published with the entry |
| anything else relative | error |

Other files in an entry dir, such as the R scripts behind a figure, are not
published. Files used only in raw HTML are not detected.

### Figures

In dark mode, CSS inverts every SVG image: black becomes white, and colors
keep roughly the same hue. So draw figures in black or dark gray on a
transparent background. Photos are not changed.

### Errors

The build stops, naming the entry, if an entry has no title, a malformed date,
`updated` without `date`, a broken link, more than 50 notes, or the same name
as a file in `resources/`, eg, `fonts`.

## Building and previewing

```sh
./build.lua                       # builds content/ into staging/
./build.lua drafts                # builds drafts/ into staging/ instead
./build.lua tests                 # builds the style test page
python3 -m http.server -d staging # then open http://localhost:8000
```

Opening the pages as files will not work, because they use paths like
`/style.css`. If an entry has an error, the build stops before touching
`staging/`, so the last good build stays.

## Deploying

Commit and push to `main` first; the script refuses otherwise, so that "Suggest
an edit" always shows the text that is live.

```sh
./deploy.sh --dry-run   # lists what would change on the server
./deploy.sh             # builds and copies the site to the server
```

It deletes files on the server that are not part of the site, so the live dir
must hold only this site. The server is the SSH alias `server`.

## Remaking fonts and favicon

Their output is committed, so this is only needed to change them. Run the
scripts with pipx, which uses the library versions pinned at the top of each
script:

```sh
pipx run tools/make-fonts.py     # resources/fonts/
pipx run tools/make-favicon.py   # resources/favicon.svg
```

Or, with fontTools and Brotli installed on the system, run them directly:

```sh
./tools/make-fonts.py
./tools/make-favicon.py
```

The fonts they download are pinned by checksum either way. Only pipx pins the
libraries, though, so with system libraries the output may change slightly
after a library update, and show as changed in git.

- Body text is Source Sans 3 (regular, bold, italic) and code is Source Code
  Pro, trimmed to Western European Latin. Greek, math, and the ↩ that ends
  each note come from Noto Sans Math, which browsers download only for pages
  that need it.
- Adobe's license does not let modified fonts use the name "Source", so the
  trimmed fonts are renamed, eg, "Jfin Sans". Their licenses are published with
  them.
- The favicon is "jf" in the bold font, stored as outlines, because favicons
  cannot load web fonts.

## How side notes work

Notes are ordinary pandoc footnotes; only CSS moves them. On wide screens, in
browsers with CSS anchor positioning, each note sits in the margin beside its
reference, or just below the previous note. Elsewhere, and in print, they stay
a numbered list at the end.

Pandoc numbers notes the same way in every entry, so `style.css` pairs each
reference with its note in a fixed list of 50 rules. To allow more notes,
extend that list and raise `MAX_NOTES` in `build.lua`. A long note near the end
of an entry may run down beside the footer.

## Code style

- `build.lua` uses only pandoc's built-in Lua modules.
- It reads top down: `main()` first, then the functions it calls, in the order
  they are called. `main()` runs on the last line.
- Each function does one thing, and a comment says what it takes and returns.
  A function over 48 lines needs a stated reason.
- Function names start with verbs (`get_`, `write_`); other names are nouns.

## Not included

On purpose: a feed (until someone asks), tags, search, comments, analytics,
pagination, live reload, incremental builds, syntax highlighting, and
JavaScript.

## Layout

```
build.lua      builds the site
deploy.sh      builds, checks, and copies the site to the server
content/       published entries
drafts/        unpublished entries (ignored by git)
tests/         the style test page
resources/     template, style sheet, favicon, fonts
tools/         scripts that make the fonts and favicon
staging/       build output (ignored by git)
```
