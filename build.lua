-- port of build.sh to pandoc's built-in lua, for comparison. run with
--   pandoc lua build.lua
-- same site, same assumptions, same structure: main first, then each
-- function followed by the ones it calls. differences from the shell version
-- are noted where they happen.
--
-- what changes overall:
--   - one process. pandoc parses each page once, in memory; the shell
--     version starts pandoc three times per page
--   - no tmp dir. the row template and image filter were files only because
--     pandoc had to read them from disk; here they're ordinary code
--   - errors stop the build everywhere: error() unwinds through every
--     caller, so the set -e rules have no counterpart
--   - pages are data, not text. rows are sorted on a date field instead of
--     on the html they render to

local path = pandoc.path
local system = pandoc.system

-- settings --------------------------------------------------------------------

-- site
local site_name = 'jfin.net'
local repo_url = 'https://github.com/jfin4/jfin.net'
local content_dir = path.join { path.directory(arg[0]), 'content' }

-- style
local main_font = 'Source Sans 3'
local mono_font = 'Source Code Pro'
local font_size = '20px'
local mono_bg = '#f0f0f0'
local mono_bg_dark = '#2b2b2b'

-- lua needs functions defined before the code that runs them, but not before
-- the functions that mention them, so declaring main's helpers up front lets
-- the file still read top down
local get_live_dir, make_favicon, make_head_tags, make_nav, build_pages,
  make_site_index, render_site_index, publish, remove_if_present

-- main ------------------------------------------------------------------------

local function main()
  local live = get_live_dir()
  local staging = live .. '.new'
  remove_if_present(staging)
  system.make_directory(staging, true)

  -- lua can't trap signals, so an interrupted build leaves staging behind;
  -- the line above clears it on the next run. other failures are caught here
  -- so staging is removed before the error is reported
  local ok, err = pcall(function()
    system.write_file(path.join { staging, 'favicon.svg' }, make_favicon())

    -- a writer template is compiled once and shared, like the head and nav
    local shared = {
      template = pandoc.template.compile(pandoc.template.default('html')),
      html_math_method = 'mathjax',
      variables = {
        -- the command line sets this itself; the lua writer doesn't
        ['pandoc-version'] = tostring(PANDOC_VERSION),
        ['header-includes'] = make_head_tags(),
        ['include-before'] = make_nav(),
        mainfont = ('"%s", sans-serif'):format(main_font),
        monofont = ('"%s", monospace'):format(mono_font),
        fontsize = font_size,
        monobackgroundcolor = mono_bg,
        monobackgroundcolordark = mono_bg_dark,
      },
    }

    local pages = build_pages(staging, shared)
    render_site_index(make_site_index(pages), shared,
                      path.join { staging, 'index.html' })
  end)
  if not ok then
    remove_if_present(staging)
    error(err, 0)
  end

  publish(staging, live)
end

-- set up ----------------------------------------------------------------------

-- returns where the live site goes: the web root on the server, a scratch dir
-- anywhere else for previewing
function get_live_dir()
  if system.os == 'openbsd' then
    return '/var/www/htdocs/jfin/jfin.net'
  end
  return '/tmp/jfin.net'
end

function make_favicon()
  return [[
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <style>
    text { font: bold 90px sans-serif; text-anchor: middle }
    @media (prefers-color-scheme: dark) { text { fill: #fff } }
  </style>
  <text x="50" y="75">jf</text>
</svg>
]]
end

-- returns the tags for the head: favicon and google fonts
local make_font_url
function make_head_tags()
  return table.concat({
    '<link rel="icon" type="image/svg+xml" href="/favicon.svg">',
    '<link rel="apple-touch-icon" href="/favicon.svg">',
    '<link rel="preconnect" href="https://fonts.googleapis.com">',
    '<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>',
    ('<link href="%s" rel="stylesheet">'):format(
      make_font_url(main_font, ':ital,wght@0,200..900;1,200..900')),
    ('<link href="%s" rel="stylesheet">'):format(make_font_url(mono_font)),
  }, '\n')
end

-- returns the google fonts stylesheet url for a font family; google wants
-- spaces in the family name as +. styles default to regular only
function make_font_url(family, styles)
  return ('https://fonts.googleapis.com/css2?family=%s%s&display=swap')
    :format(family:gsub(' ', '+'), styles or '')
end

-- returns the site header: a nav link home
function make_nav()
  return ('<nav><a href="/">%s</a></nav>'):format(site_name)
end

-- build content pages ---------------------------------------------------------

local build_page, is_file

-- builds every page that isn't a draft (a dir without index.md) and returns
-- them as a list of {slug, title, date}. list_directory has no set order, so
-- it's sorted to match the shell glob
function build_pages(site_dir, shared)
  local names = system.list_directory(content_dir)
  table.sort(names)
  local pages = {}
  for _, slug in ipairs(names) do
    local dir = path.join { content_dir, slug }
    if is_file(path.join { dir, 'index.md' }) then
      table.insert(pages, build_page(dir, slug, site_dir, shared))
    end
  end
  return pages
end

local render_page, copy_images, inline_html

-- builds one page into the site, under its slug, and returns what the site
-- index needs from it. the markdown is parsed once and that one document
-- serves the page, the image list and the index entry
function build_page(dir, slug, site_dir, shared)
  local out = path.join { site_dir, slug }
  system.make_directory(out, true)
  local doc = pandoc.read(system.read_file(path.join { dir, 'index.md' }),
                          'markdown')
  render_page(doc, slug, shared, path.join { out, 'index.html' })
  copy_images(doc, dir, out)
  return {
    slug = slug,
    title = inline_html(doc.meta.title),
    date = doc.meta.date and pandoc.utils.stringify(doc.meta.date) or '',
  }
end

local make_footer, with_variables

-- renders a page to html, with its footer
function render_page(doc, slug, shared, output)
  local opts = with_variables(shared, { ['include-after'] = make_footer(slug) })
  system.write_file(output, pandoc.write(doc, 'html', opts))
end

-- returns a page's footer, which links to the page's source for edits; about
-- gets an empty one
function make_footer(slug)
  if slug == 'about' then return '' end
  return ('<p><a href="%s/edit/main/content/%s/index.md">Suggest an edit</a></p>')
    :format(repo_url, slug)
end

-- returns a copy of writer options with extra variables. tables are shared by
-- reference in lua, so adding to shared directly would leak one page's footer
-- into the next
function with_variables(shared, extra)
  local opts, vars = {}, {}
  for k, v in pairs(shared) do opts[k] = v end
  for k, v in pairs(shared.variables) do vars[k] = v end
  for k, v in pairs(extra) do vars[k] = v end
  opts.variables = vars
  return opts
end

-- copies the local images a page references, keeping subdirs. skips urls
-- (https:, data:, ...), site-absolute paths and paths that climb out of the
-- content dir. this was the lua filter; it's now a walk over the parsed page
function copy_images(doc, dir, out)
  doc:walk {
    Image = function(img)
      local src = img.src
      if src:match('^%a[%w+.-]*:') or src:match('^/')
        or src:match('^%.%./') or src:match('/%.%./') then
        return
      end
      local dest = path.join { out, src }
      system.make_directory(path.directory(dest), true)
      system.copy(path.join { dir, src }, dest)
    end,
  }
end

-- returns a metadata value (title, date) rendered as inline html; pandoc
-- handles the markdown and the escaping. this was the row template's job
function inline_html(value)
  if not value then return '' end
  local html = pandoc.write(pandoc.Pandoc { pandoc.Plain(value) }, 'html')
  return (html:gsub('\n$', ''))
end

function is_file(p)
  local f = io.open(p)
  if f then f:close() end
  return f ~= nil
end

-- build site index ------------------------------------------------------------

-- returns the site index table: undated pages first, then newest first. the
-- shell version reverse-sorted the rendered html and then trimmed notes like
-- ", updated YYYY-MM-DD" back out; here the sort uses the date and the cell
-- shows only its first part
function make_site_index(pages)
  table.sort(pages, function(a, b)
    if a.date == b.date then return a.slug > b.slug end
    if a.date == '' or b.date == '' then return a.date == '' end
    return a.date > b.date
  end)
  local rows = {}
  for _, page in ipairs(pages) do
    table.insert(rows, ('<tr><td style="white-space: nowrap">%s</td>'
      .. '<td><a href="/%s">%s</a></td></tr>'):format(
        page.date:match('^[^,]*'), page.slug, page.title))
  end
  return table.concat({
    '<table>',
    '<tbody style="border: none; vertical-align: top">',
    table.concat(rows, '\n'),
    '</tbody>',
    '</table>',
  }, '\n')
end

-- renders the site index table to the home page. the table is read as html,
-- like the shell version, so pandoc's own table markup comes out the same
function render_site_index(table_html, shared, output)
  local doc = pandoc.read(table_html, 'html')
  doc.meta.pagetitle = site_name
  system.write_file(output, pandoc.write(doc, 'html', shared))
end

-- publish ---------------------------------------------------------------------

-- swaps staging in for the live site; the gap between the two renames is
-- instant, unlike rebuilding in place
function publish(staging, live)
  -- clears any .old left by an earlier build that died mid-publish
  remove_if_present(live .. '.old')
  if pcall(system.list_directory, live) then
    system.rename(live, live .. '.old')
  end
  system.rename(staging, live)
  remove_if_present(live .. '.old')
end

-- the lua api has no exists check; listing a missing dir fails, so that
-- stands in for one
function remove_if_present(dir)
  if pcall(system.list_directory, dir) then
    system.remove_directory(dir, true)
  end
end

-- run -------------------------------------------------------------------------

main()
