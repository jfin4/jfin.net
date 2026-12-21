#!/usr/bin/env pandoc-lua

-- Builds jfin.net into staging/. See README.md for the rules it follows.
--
--   ./build.lua           builds the site from content/
--   ./build.lua drafts    builds a preview from another dir instead
--
-- The program reads from top to bottom: main() comes first, then the functions
-- it calls, in the order they are called. Any error stops the build with a
-- message.

local path = pandoc.path
local system = pandoc.system

local PANDOC_USED = "3.15"  -- the version this script was written for
local MAX_NOTES = 50        -- the number of note pairs in style.css

local PUBLISHED = "content"           -- the dir of published entries
local CONTENT = arg[1] or PUBLISHED   -- the dir being built
local RESOURCES = "resources"
local STAGING = "staging"
local TEMPLATE = "template.html"      -- the only resource not published
local EDIT_URL =
  "https://github.com/jfin4/jfin.net/edit/main/" .. PUBLISHED .. "/"


-- Builds the whole site. Returns nothing.
function main()
  warn_about_version()
  local template = get_template()
  local entries = get_entries()
  sort_entries(entries)
  empty_staging()  -- only now, so that bad content leaves the last build
  for _, entry in ipairs(entries) do
    write_entry(entry, template)
    copy_linked_files(entry)
  end
  write_index(entries, template)
  copy_resources(RESOURCES, STAGING)
  print_summary(entries)
end


-- Prints a warning if this is not the pandoc the script was written for, since
-- pandoc's HTML can change between versions. Returns nothing.
function warn_about_version()
  local version = tostring(PANDOC_VERSION)
  if version ~= PANDOC_USED then
    print("warning: expected pandoc " .. PANDOC_USED .. ", found " .. version
      .. ". Check the site, then update PANDOC_USED.")
  end
end


-- Returns the page template, compiled.
function get_template()
  return pandoc.template.compile(
    system.read_file(path.join{RESOURCES, TEMPLATE}))
end


-- Returns a list of all entries, in no particular order. Dirs without an
-- index.md are skipped. Stops the build if the content dir does not exist.
function get_entries()
  if not path.exists(CONTENT, "directory") then
    fail("there is no dir called " .. CONTENT)
  end
  local entries = {}
  for _, slug in ipairs(system.list_directory(CONTENT)) do
    if path.exists(path.join{CONTENT, slug, "index.md"}, "file") then
      table.insert(entries, read_entry(slug))
    end
  end
  return entries
end


-- Prints an error and ends the program. Does not return.
--   message: what is wrong
function fail(message)
  io.stderr:write("error: ", message, "\n")
  os.exit(1)
end


-- Reads and checks one entry.
--   slug: the name of the entry dir
-- Returns a table:
--   slug         the same slug
--   doc          the pandoc document
--   plain_title  the title as plain text; doc.meta.title keeps its formatting
--   date         YYYY-MM-DD, or nil if the entry is pinned
--   updated      YYYY-MM-DD, or nil
--   files        paths of the files it links to, relative to the entry dir
function read_entry(slug)
  local text = system.read_file(path.join{CONTENT, slug, "index.md"})
  local ok, doc = pcall(pandoc.read, text, "markdown")
  if not ok then fail_entry(slug, tostring(doc)) end

  local entry = {
    slug = slug,
    doc = doc,
    plain_title = pandoc.utils.stringify(doc.meta.title or ""),
    date = get_date(slug, doc, "date"),
    updated = get_date(slug, doc, "updated"),
    files = get_linked_files(slug, doc),
  }
  check_entry(entry)
  return entry
end


-- Prints an error about an entry and ends the program. Does not return.
--   slug: the entry's slug
--   problem: what is wrong
function fail_entry(slug, problem)
  fail(CONTENT .. "/" .. slug .. ": " .. problem)
end


-- Returns a date from an entry's metadata as YYYY-MM-DD, or nil if there is
-- none. Stops the build if it is not a real date in that format.
--   slug: the entry's slug
--   doc: the pandoc document
--   field: "date" or "updated"
function get_date(slug, doc, field)
  if not doc.meta[field] then return nil end
  local date = pandoc.utils.stringify(doc.meta[field])
  local year, month, day = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  -- os.time turns impossible dates into later ones, eg, February 30 into
  -- March 2, so a real date is one that comes back unchanged.
  if not year or date ~= os.date("%Y-%m-%d",
      os.time{year = year, month = month, day = day, hour = 12}) then
    fail_entry(slug, field .. " is not a YYYY-MM-DD date: " .. date)
  end
  return date
end


-- Checks every link and image in an entry. Returns a list of the files in the
-- entry dir that they point to.
--   slug: the entry's slug
--   doc: the pandoc document
function get_linked_files(slug, doc)
  local files = {}
  local function check(target)
    local file = get_linked_file(slug, target)
    if file then table.insert(files, file) end
  end
  doc:walk{
    Link = function(link) check(link.target) end,
    Image = function(image) check(image.src) end,
  }
  return files
end


-- Returns the file that a link target points to, relative to the entry dir, or
-- nil if the target is not a file in the entry dir. Stops the build if the
-- target is relative but does not exist.
--   slug: the entry's slug
--   target: the link target, eg, "img.svg"
function get_linked_file(slug, target)
  local is_external = target:match("^%a[%w+.-]*:")  -- eg, https: or mailto:
  if is_external or target:match("^[/#]") then return nil end

  local file = target:gsub("[?#].*$", "")
  file = file:gsub("%%(%x%x)", function(hex)        -- eg, %20 is a space
    return string.char(tonumber(hex, 16))
  end)

  -- Links to other entries must end in a slash, eg, ../about/. That is the
  -- page's real address; without the slash, the web server has to redirect.
  -- A preview of drafts may link to published entries.
  local other_slug = file:match("^%.%./([^/]+)/$")
  if other_slug then
    if path.exists(path.join{CONTENT, other_slug, "index.md"})
        or path.exists(path.join{PUBLISHED, other_slug, "index.md"}) then
      return nil
    end
    fail_entry(slug, "links to an entry that does not exist: " .. target)
  end

  if file:match("%.%.") then
    fail_entry(slug,
      "link is not a file in the entry dir or ../entry/ (with slash): "
      .. target)
  end
  if not path.exists(path.join{CONTENT, slug, file}, "file") then
    fail_entry(slug, "links to a file that does not exist: " .. target)
  end
  return file
end


-- Stops the build if an entry breaks a rule that does not fit elsewhere.
-- Returns nothing.
--   entry: the entry, as read_entry makes it
function check_entry(entry)
  local slug = entry.slug
  if entry.plain_title == "" then fail_entry(slug, "title is missing") end
  if entry.updated and not entry.date then
    fail_entry(slug, "updated needs a date as well")
  end
  -- The site root holds the resources and its own index.html, so an entry
  -- with one of those names would overwrite it.
  if path.exists(path.join{RESOURCES, slug}) or slug == "index.html" then
    fail_entry(slug, "the site has a file or dir with the same name")
  end
  check_note_count(slug, entry.doc)
end


-- Stops the build if an entry has more notes than style.css can place in the
-- margin. Returns nothing.
--   slug: the entry's slug
--   doc: the pandoc document
function check_note_count(slug, doc)
  local count = 0
  doc:walk{Note = function() count = count + 1 end}
  if count > MAX_NOTES then
    fail_entry(slug, count .. " notes, but style.css has pairs for "
      .. MAX_NOTES .. ". Add pairs there and raise MAX_NOTES.")
  end
end


-- Sorts entries in place: pinned ones first, then newest to oldest. Pinned
-- entries, and entries with the same date, are sorted by title. Returns
-- nothing.
--   entries: the list of entries
function sort_entries(entries)
  table.sort(entries, function(a, b)
    if a.date == b.date then
      return a.plain_title:lower() < b.plain_title:lower()
    end
    if not a.date then return true end
    if not b.date then return false end
    return a.date > b.date
  end)
end


-- Deletes the previous build and makes a new, empty staging dir. Returns
-- nothing.
function empty_staging()
  if path.exists(STAGING) then
    system.remove_directory(STAGING, true)
  end
  system.make_directory(STAGING)
end


-- Writes an entry's page. Returns nothing.
--   entry: the entry
--   template: the compiled template
function write_entry(entry, template)
  local page = pandoc.Pandoc(entry.doc.blocks, {
    pagetitle = entry.plain_title,
    title = entry.doc.meta.title,
    date = entry.date,
    updated = entry.updated,
    ["edit-url"] = entry.date and EDIT_URL .. entry.slug .. "/index.md",
  })
  write_page(page, path.join{STAGING, entry.slug}, template)
end


-- Writes a document as index.html in a dir. Returns nothing.
--   page: a pandoc document whose metadata fills in the template
--   dir: the dir to write to, made if needed
--   template: the compiled template
function write_page(page, dir, template)
  local html = pandoc.write(page, "html", {
    template = template,
    highlight_method = "none",
    wrap_text = "none",
  })
  system.make_directory(dir, true)
  system.write_file(path.join{dir, "index.html"}, html)
end


-- Copies the files that an entry links to into its dir on the site. Returns
-- nothing.
--   entry: the entry
function copy_linked_files(entry)
  for _, file in ipairs(entry.files) do
    local copy = path.join{STAGING, entry.slug, file}
    system.make_directory(path.directory(copy), true)
    system.copy(path.join{CONTENT, entry.slug, file}, copy)
  end
end


-- Writes the site root, which lists all entries. Returns nothing.
--   entries: the sorted list of entries
--   template: the compiled template
function write_index(entries, template)
  local rows = {}
  for _, entry in ipairs(entries) do
    table.insert(rows, {
      slug = entry.slug,
      title = entry.doc.meta.title,
      date = entry.date,
    })
  end
  local page = pandoc.Pandoc({}, {pagetitle = "jfin.net", entries = rows})
  write_page(page, STAGING, template)
end


-- Copies everything in a dir except the template, including the dirs inside
-- it. Returns nothing.
--   from: the dir to copy
--   to: the dir to copy into, made if needed
function copy_resources(from, to)
  system.make_directory(to, true)
  for _, name in ipairs(system.list_directory(from)) do
    local source, copy = path.join{from, name}, path.join{to, name}
    if path.exists(source, "directory") then
      copy_resources(source, copy)
    elseif name ~= TEMPLATE then
      system.copy(source, copy)
    end
  end
end


-- Prints the number of entries and the pinned ones, so that a forgotten date
-- gets noticed. Returns nothing.
--   entries: the sorted list of entries
function print_summary(entries)
  print("built " .. #entries .. " entries from " .. CONTENT .. "/")
  for _, entry in ipairs(entries) do
    if not entry.date then print("pinned (no date): " .. entry.slug) end
  end
end


-- Run from the project root, wherever the script was started.
system.with_working_directory(path.directory(arg[0]), main)
