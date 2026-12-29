---
title: "Resources Hub"
date: 2026-12-29
lastmod: 2026-12-31
draft: true
---

## Problem

Many separate projects need the same data and reference material. When each project keeps its own copy, the copies drift apart, and it becomes hard to tell which one is current or where it came from. Anything worth using again is also easy to lose inside a finished project.

## Plan

Keep one central collection, the hub, that every project reads from.[^names] The hub is a single long-lived folder called `resources`. The official copy lives on one server, and other computers hold copies that are only for reading. Projects are separate folders, each with a goal and an end. They read from the hub and keep their own work to themselves.[^para]

Where no source is given below, the advice is a common habit or my own choice. The names of folders, files, and data sources are only examples.

### Hub Layout

Something belongs in the hub if more than one project uses it, or might. That includes source data as it was downloaded, cleaned data, documents, lookup tables, and reusable code.

Something that matters to only one project stays in that project. That includes data shaped for one analysis, analysis scripts, results, figures, and reports. When something in a project turns out to be useful elsewhere, move it to the hub.

Within the hub, data is grouped by source, then by dataset. Within each dataset, the files you received are kept apart from the files you made from them.[^cookiecutter]

```
resources/
├── README.md
├── data/
│   └── <source>/                eg, an agency database
│       └── <dataset>/           eg, monitoring results
│           ├── README.md
│           ├── raw/             files as received
│           │   └── YYYY-MM-DD/  one folder per download
│           └── processed/       files made from raw
├── docs/                        eg, plans, policies
├── lookups/                     eg, codes and full names
├── code/                        eg, shared functions, scripts that clean data
└── inbox/                       unsorted, cleared out regularly
```

Only lookup tables made by hand go in `lookups/`. A downloaded one is a dataset like any other, so it stays with its source.

### Upkeep

Never edit raw data. Put changes in new files, and make sure each new file can be traced to its raw source and the script that made it. Back up the raw data in more than one place.[^good-enough]

The hub doesn't know which projects will use it, so it has to make sense without any one of them. Give each dataset, or other group of related files, a README. It should say what the data is, where it came from, how and when it was obtained, and what was done to it. It should also explain each column, with units and codes, and note any known problems.[^cornell]

Note any limits on sharing when the data arrives, because working them out later is harder. With good READMEs, a hub can stay private and still be ready to share.[^fair]

Reading a large CSV whole is slow. Convert it to Parquet once, keeping the CSV in `raw/` and the Parquet in `processed/`. Scripts can then use `arrow` or DuckDB to load only the rows and columns they need.

DuckDB can do the conversion with one command, run here from the dataset's folder:

```sql
COPY (SELECT * FROM 'raw/2026-12-29/monitoring.csv')
TO 'processed/monitoring.parquet' (FORMAT parquet);
```

With faster reads, a script can run from the top every time. There is no need to skip a slow read when the data is already in memory, a habit that can leave a script using old data without warning.

### Project Layout

A project folder can be simple. This layout comes from the paper on scientific computing cited above, with one change: shared data stays in the hub, and scripts read it from there.[^project-layout]

```
some-project/
├── README.md
├── data/       raw data only this project uses
├── src/        scripts
├── results/    everything the scripts generate
└── doc/        notes, reports
```

The hub keeps changing, and files in `processed/` may be replaced. If a project must give the same results later, have its scripts read from a dated folder in `raw/`, or at least note which download it used.

### Reading Files

A script should run unchanged on any computer, so it should never contain the hub's location. Instead, each computer has a setting that says how it gets the hub. There are two ways.

A main computer near the server can keep a full mirror, made with `rsync`. It has the whole hub under its real folder names, and is as current as the last time `rsync` ran, by hand or on a timer.

A laptop, or a coworker's computer, can download only the files its scripts ask for. This needs the server to offer the hub at a web address.[^split-dns] If anyone can open that address, offer only data that is cleared to be public.[^login] The R package `pins` does the downloading and keeps the files in a cache.[^pins]

One small function covers both cases:

```r
hub_file <- function(...) {
  path <- file.path(...)
  hub <- Sys.getenv("RESOURCES_HUB")

  # this computer has a full mirror
  if (nzchar(hub)) return(file.path(hub, path))

  # it doesn't, so fetch just this file
  url <- paste0(Sys.getenv("RESOURCES_URL"), path)
  board <- pins::board_url(c(file = url), use_cache_on_failure = TRUE)
  pins::pin_download(board, "file")
}
```

Each computer sets one of these lines in `~/.Renviron`:

```
# full mirror
RESOURCES_HUB=/path/to/resources

# or no mirror (keep the slash at the end)
RESOURCES_URL=https://example.org/resources/
```

Then any script can ask for a file by its place in the hub. This one loads only the dissolved oxygen results:

```r
library(arrow)
library(dplyr)

oxygen <- open_dataset(hub_file("data", "agency", "monitoring", "processed", "monitoring.parquet")) |>
  filter(analyte == "Dissolved Oxygen") |>
  collect()
```

Either way, `hub_file()` returns the path to a file on the computer, and the script reads it from there. With a mirror, that is all it does. Without one, it first downloads the file, unless the cached copy is still current. If the site can't be reached, it uses the cached copy and warns you.

`pins` always fetches whole files, so a small change to a 10 GB file means downloading all 10 GB again. Split very large data into several files.

Every project needs `hub_file()`, but a script can't load it from the hub, because it is what finds the hub. Put it in a small personal package, installed on each computer, along with any other functions that several projects share.[^usethis] The package's source can live in the hub's `code/` folder. Keep large data out of it.

### Optional Tools

Two more tools solve problems you may not have yet, so add each one when its problem shows up.

If old scripts break when packages change, use `renv`, which records the package versions a project uses.[^renv] Start R in the project folder and run `renv::init()` once. Whenever the scripts are working, run `renv::snapshot()` to save the versions in a file called `renv.lock`. On another computer, or years later, `renv::restore()` installs those versions. Give your personal package version numbers too, so that `renv` can record which one a project used.

If slow steps rerun for no reason, use `targets`. It splits a script into named steps and works out which depend on which. When a file or function changes, only the steps that depend on it rerun, and the rest come from saved results.[^targets] If reading data was the only slow step, Parquet may be enough.

[^names]: Other names for this idea are "resource library", "hub and spoke", and "single source of truth". Useful searches include "research data management folder structure", "reference data management", "dataset registry", and "data across multiple R projects".

[^para]: The PARA method makes the same split between projects and resources. Forte T. [The PARA Method](https://fortelabs.com/blog/para/).

[^cookiecutter]: DrivenData. [Cookiecutter Data Science, Opinions](https://cookiecutter-data-science.drivendata.org/opinions/). The split between raw and processed data comes from here. Its middle folder, `interim`, is left out here because half-finished steps belong in projects.

[^good-enough]: Wilson G, Bryan J, Cranston K, Kitzes J, Nederbragt L, Teal TK. 2017. [Good enough practices in scientific computing](https://doi.org/10.1371/journal.pcbi.1005510). PLOS Computational Biology 13(6): e1005510. It is written for single projects, but it also recommends keeping shared code outside any one project. Cookiecutter Data Science, cited above, also says not to edit raw data and to keep results traceable to it.

[^cornell]: Shortened from Cornell Data Services. [Guide to writing "readme" style metadata](https://data.research.cornell.edu/data-management/sharing/readme). The YYYY-MM-DD date format is also from this guide.

[^fair]: The FAIR principles are the usual reference: findable, accessible, interoperable, reusable. Wilkinson MD, et al. 2016. [The FAIR Guiding Principles for scientific data management and stewardship](https://doi.org/10.1038/sdata.2016.18). Scientific Data 3: 160018.

[^project-layout]: Wilson et al. 2017, cited above.

[^split-dns]: The address works on the home network too, though by a longer route. Split DNS shortens it: the home network answers that name with the server's local address. The server then needs its own HTTPS certificate for the name, because the tunnel or proxy that normally provides one is skipped. A full mirror avoids all this.

[^login]: A site behind a login needs extra setup, through the `headers` argument of `board_url()`, described in the next note's source.

[^pins]: Posit. [`board_url()`](https://pins.rstudio.com/reference/board_url.html), in the pins documentation. All projects share the cache, so each file is stored once. On Linux it is in `~/.cache/pins`. Set `PINS_CACHE_DIR` to move it, and use `cache_prune()` to clear old files.

[^usethis]: Posit. [usethis](https://usethis.r-lib.org). `usethis::create_package()` starts a package, and `usethis::use_r()` adds a file for a function.

[^renv]: Posit. [Introduction to renv](https://rstudio.github.io/renv/articles/renv.html). It records the R version too, but doesn't install R itself.

[^targets]: rOpenSci. [The targets R package user manual, walkthrough](https://books.ropensci.org/targets/walkthrough.html).
