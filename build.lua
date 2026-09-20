#!/usr/bin/env pandoc-lua

-- Builds the site into public/. Run it without arguments: ./build.lua
--
-- The program reads from top to bottom: main() comes first, then the functions
-- it calls, in the order they are called. Any error stops the build with a
-- message.

local path = pandoc.path
local system = pandoc.system

local PANDOC_USED = "3.15"  -- the version this script was written for
local EDIT_URL = "https://github.com/jfin4/jfin.net/edit/main/"


function main()
  warn_about_version()
  local template = pandoc.template.compile(system.read_file("layouts/all.html"))
  local home = read_page("content/_index.md", "")
  local drafts_home = read_page("content/drafts/_index.md", "drafts")
  local entries = read_entries()
  local published = entries:filter(function(page) return not page.draft end)
  local drafts = entries:filter(function(page) return page.draft end)

  if path.exists("public") then system.remove_directory("public", true) end
  copy_dir("static", "public")
  system.make_directory("public/drafts")
  write_page(home, template, published)
  write_page(drafts_home, template, drafts)
  for _, page in ipairs(entries) do
    local output = path.join{"public", page.slug}
    if path.exists(output) then
      fail(page.source .. ": the site already has something with this name")
    end
    copy_dir(path.directory(page.source), output)
    system.remove(path.join{output, "index.md"})
    write_page(page, template)
  end

  -- Only now, when every file that a link can point to is in place.
  for _, page in ipairs{home, drafts_home, table.unpack(entries)} do
    check_links(page)
  end
  print("built public/, entries: " .. #published .. ", drafts: " .. #drafts)
end


function fail(message)
  io.stderr:write("error: ", message, "\n")
  os.exit(1)
end


-- Pandoc's HTML can change between versions.
function warn_about_version()
  local version = tostring(PANDOC_VERSION)
  if version ~= PANDOC_USED then
    print("warning: expected pandoc " .. PANDOC_USED .. ", found " .. version
      .. ". Check the site, then update PANDOC_USED.")
  end
end


-- Reads a page's markdown file. Returns a table:
--   source  the same file
--   slug    the page's address and its dir in public/, eg, drafts/my-trip
--   blocks  the text, as pandoc blocks
--   title   the title, with its formatting
--   date    the date as text, or "" if there is none
--   lastmod the date of the last update, likewise
--   draft   true for a draft. Any value but false counts, so that "draft: yes",
--           which is text to pandoc, works too.
function read_page(source, slug)
  local text = system.read_file(source)
  local ok, doc = pcall(pandoc.read, text, "markdown", {strip_comments = true})
  if not ok then fail(source .. ": " .. tostring(doc)) end
  if pandoc.utils.stringify(doc.meta.title or "") == "" then
    fail(source .. ": title is missing")
  end

  return {
    source = source,
    slug = slug,
    blocks = doc.blocks,
    title = doc.meta.title,
    date = pandoc.utils.stringify(doc.meta.date or ""),
    lastmod = pandoc.utils.stringify(doc.meta.lastmod or ""),
    draft = doc.meta.draft ~= nil and doc.meta.draft ~= false,
  }
end


-- Returns all entries, in the order the home pages list them: newest first, and
-- by dir name if they have the same date.
function read_entries()
  local entries = pandoc.List()
  for _, name in ipairs(system.list_directory("content")) do
    local source = path.join{"content", name, "index.md"}
    if path.exists(source, "file") then
      local page = read_page(source, name)
      check_dates(page)
      if page.draft then page.slug = "drafts/" .. name end
      table.insert(entries, page)
    end
  end
  table.sort(entries, function(a, b)
    if a.date == b.date then return a.slug < b.slug end
    return a.date > b.date
  end)
  return entries
end


-- Stops the build unless an entry has a date, and its dates are real ones in the
-- form YYYY-MM-DD. That form sorts correctly as text.
function check_dates(page)
  local function is_valid(date)
    return pandoc.utils.normalize_date(date) == date
  end
  if not is_valid(page.date) then
    fail(page.source .. ": date must be a real date, as YYYY-MM-DD")
  end
  if page.lastmod ~= "" and not is_valid(page.lastmod) then
    fail(page.source .. ": lastmod must be a real date, as YYYY-MM-DD")
  end
end


-- Copies a dir and everything in it. The copy must not exist yet.
function copy_dir(from, to)
  local failed, _, message = system.command("cp", {"-R", from, to})
  if failed then fail(message) end
end


-- Writes a page's index.html.
--   entries: only for a home page, the entries to list
function write_page(page, template, entries)
  -- For the template. Its lists must be pandoc.List: pandoc takes an empty Lua
  -- table for a map, and the template would show it.
  local metadata = {
    title = page.title,
    draft = page.draft,
    notes = get_note_numbers(page.blocks),
  }
  if entries then
    metadata.entries = pandoc.List()
    for _, entry in ipairs(entries) do
      table.insert(metadata.entries, {slug = entry.slug, title = entry.title})
    end
  else
    metadata.dates = format_dates(page)
    metadata["edit-url"] = EDIT_URL .. page.source
  end

  local html = pandoc.write(pandoc.Pandoc(page.blocks, metadata), "html", {
    template = template,
    highlight_method = "none",
    wrap_text = "none",
  })
  system.write_file(path.join{"public", page.slug, "index.html"}, html)
end


-- Returns a list with a number for each note, as text: "1", "2", ...
function get_note_numbers(blocks)
  local numbers = pandoc.List()
  blocks:walk{
    Note = function() table.insert(numbers, tostring(#numbers + 1)) end,
  }
  return numbers
end


-- Returns an entry's dates for readers, eg, "December 23, 2026", or with a
-- lastmod, "December 23–December 28, 2026".
function format_dates(page)
  local function format(date, style)
    local year, month, day = date:match("(%d+)-(%d+)-(%d+)")
    return os.date(style, os.time{year = year, month = month, day = day})
  end
  local first, last = page.date, page.lastmod
  if last == "" then return format(first, "%B %e, %Y") end
  local same_year = first:sub(1, 4) == last:sub(1, 4)
  local first_style = same_year and "%B %e" or "%B %e, %Y"
  return format(first, first_style) .. "–" .. format(last, "%B %e, %Y")
end


-- Stops the build if a link or image in a page points to something that is not
-- a file in the built site. Links to other sites are not checked.
function check_links(page)
  local function check(target)
    local is_external = target:match("^%a[%w+.-]*:")  -- eg, https: or mailto:
    if is_external or target:match("^#") then return end

    -- Drop any ?query or #fragment. A link to a dir means its index.html.
    local file = target:gsub("[?#].*$", ""):gsub("/$", "/index.html")
    local base = file:match("^/") and "public" or "public/" .. page.slug
    if not path.exists(base .. "/" .. file, "file") then
      fail(page.source .. ": broken link: " .. target)
    end
  end
  page.blocks:walk{
    Link = function(link) check(link.target) end,
    Image = function(image) check(image.src) end,
  }
end


-- Run from the project root, wherever the script was started.
system.with_working_directory(path.directory(arg[0]), main)
