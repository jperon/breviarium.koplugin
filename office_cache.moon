-- Cheap identity of the generated office documents (plugin.moon's
-- showOfficeForDate): a per-date HTML file may only be reused when BOTH the
-- divinum-officium data set it was built from AND the plugin code that
-- built it are unchanged. Both identities must be cheap: opening an office
-- has to stay in the millisecond range on a Kobo, so the 20+ MB SQLite
-- database is never hashed and no plugin source is ever read whole -- only
-- lfs.attributes() metadata, once per source file.

lfs = require "libs/libkoreader-lfs"
logger = require "logger"
md5 = require("ffi/sha2").md5

-- Root directory of this plugin, taken from the path this module was loaded
-- from (office_cache.lua at the plugin root, or its .moon source when
-- running through MoonScript's loader).
PLUGIN_DIR = (debug.getinfo(1, "S").source\match "@(.*/)") or "./"

-- Identity of the active data set: size + modification time of
-- data/current.sqlite3, both from a single stat. fetch.moon replaces that
-- file atomically (write current.tmp.sqlite3, then rename), so a new build
-- always changes at least its mtime. nil when the database is missing (no
-- office may then be reused: the caller regenerates or reports no data).
dataKey = (db_path) ->
    attrs = lfs.attributes db_path
    return nil unless attrs
    "#{attrs.size}:#{attrs.modification}"

-- One manifest line per source file: "<path> <size> <mtime>", path relative
-- to the plugin root so the fingerprint does not depend on where the plugin
-- is installed.
sourceLine = (path, relative) ->
    attrs = lfs.attributes path
    return nil unless attrs and attrs.mode == "file"
    "#{relative} #{attrs.size} #{attrs.modification}"

collectSources = (dir, prefix, lines) ->
    for name in lfs.dir dir
        continue if name == "." or name == ".."
        path = dir .. "/" .. name
        mode = lfs.attributes path, "mode"
        if mode == "directory"
            collectSources path, prefix .. name .. "/", lines
        elseif mode == "file"
            is_source = (name\match "%.lua$") or (name\match "%.moon$")
            continue unless is_source
            line = sourceLine path, prefix .. name
            table.insert lines, line if line

-- Fingerprint of the executed plugin code: md5 of the sorted manifest of
-- every .lua/.moon file at the plugin root plus every one under lib/
-- (recursively). .moon is included on purpose: the committed .lua is what
-- production loads, but main.lua's hash-mismatch fallback compiles and runs
-- the .moon directly -- the key must follow the code that actually ran, and
-- must change as soon as either form is edited.
pluginFingerprint = (dir) ->
    lines = {}
    -- Plugin root: source files only, no recursion (moonscript/, spec/,
    -- dev-tools/, docs/ are not runtime code).
    for name in lfs.dir dir
        continue if name == "." or name == ".."
        is_source = (name\match "%.lua$") or (name\match "%.moon$")
        continue unless is_source
        line = sourceLine dir .. "/" .. name, name
        table.insert lines, line if line
    lib_dir = dir .. "/lib"
    if lfs.attributes(lib_dir, "mode") == "directory"
        collectSources lib_dir, "lib/", lines
    table.sort lines
    md5 table.concat lines, "\n"

cached_plugin_key = nil

-- Fingerprint of this plugin's own sources, computed once per process: the
-- files cannot change while the plugin is loaded, so every later office
-- opening pays nothing. An explicit different dir is always computed (used
-- by the spec).
pluginKey = (dir) ->
    unless dir and dir != PLUGIN_DIR
        cached_plugin_key or= pluginFingerprint PLUGIN_DIR
        return cached_plugin_key
    pluginFingerprint dir

-- Full cache key of one date's office file: data-set identity followed by
-- plugin-code identity. nil when there is no data set at all.
officeKey = (db_path, dir) ->
    data = dataKey db_path
    return nil unless data
    "#{data}:#{pluginKey dir}"

-- The generated document carries its key in a <meta> right after the
-- charset declaration (lib/breviarium/render/html.moon's
-- buildOfficeHtmlDocument), so only the very beginning of the file needs to
-- be read -- never the whole office. A missing, unreadable or truncated
-- file, or one written before this cache key existed, reads as nil, i.e.
-- "regenerate".
HEAD_BYTES = 512

readKey = (path) ->
    f = io.open path, "r"
    return nil unless f
    head = f\read HEAD_BYTES
    f\close!
    return nil unless head
    head\match 'name="breviarium%-key" content="([^"]*)"'

-- True only when `path` exists, is readable and was generated from exactly
-- `key`: the file can then be reopened as is, so ReaderUI restores this
-- file's own last reading position from its .sdr. Anything else means the
-- file must be regenerated and then opened at its beginning.
isFresh = (path, key) ->
    return false unless key
    readKey(path) == key

-- KOReader's per-document sidecar keys that describe where the reader was
-- in the previous document (or state derived from its content), never a
-- display preference. Carrying them over to a freshly generated or
-- regenerated office would open it at the previous office's position.
-- Sources, all in koreader/frontend/:
--   apps/reader/modules/readerrolling.lua    last_xpointer, last_percent,
--                                            last_epubcfi, percent_finished,
--                                            cache_file_path, cre_dom_version
--   apps/reader/modules/readerpaging.lua     last_page, page_positions
--   apps/reader/modules/readergoto.lua       pinned_page
--   apps/reader/modules/readerpagemap.lua    pagemap_current_page_label,
--                                            pagemap_last_page_label,
--                                            pagemap_doc_pages
--   apps/reader/modules/readerannotation.lua annotations*, bookmarks_*,
--                                            highlight_*
--   apps/reader/modules/readerhandmade.lua   handmade_flow_points*,
--                                            handmade_toc*
--   apps/reader/modules/readerstyletweak.lua book_style_tweak_last_edit_pos
--   apps/reader/readerui.lua                 doc_props, doc_pages,
--                                            partial_md5_checksum
--   apps/reader/modules/readerview.lua       tile_cache_validity_ts
--   apps/filemanager/filemanagerutil.lua     summary (reading status)
--   apps/filemanager/filemanagerbookinfo.lua stats (legacy reading status)
POSITION_KEYS = {
    "last_xpointer"
    "last_page"
    "last_percent"
    "last_epubcfi"
    "percent_finished"
    "pinned_page"
    "page_positions"
    "pagemap_current_page_label"
    "pagemap_last_page_label"
    "pagemap_doc_pages"
    "annotations"
    "annotations_paging"
    "annotations_rolling"
    "annotations_externally_modified"
    "bookmarks_paging"
    "bookmarks_rolling"
    "highlight_paging"
    "highlight_rolling"
    "handmade_flow_points"
    "handmade_flow_points_paging"
    "handmade_flow_points_rolling"
    "handmade_toc"
    "handmade_toc_paging"
    "handmade_toc_rolling"
    "book_style_tweak_last_edit_pos"
    "cache_file_path"
    "cre_dom_version"
    "tile_cache_validity_ts"
    "partial_md5_checksum"
    "doc_props"
    "doc_pages"
    "summary"
    "stats"
}

-- Removes every position/session key above from an opened DocSettings
-- object; the caller flushes afterwards. Display/layout settings (font,
-- font size, margins, line spacing, view mode, hyphenation...) are
-- deliberately left untouched.
clearPosition = (settings) ->
    for key in *POSITION_KEYS
        settings\delSetting key
    settings

-- True when the sidecar carries any of the position/session keys above
-- (including one read from a legacy .old backup).
hasPosition = (settings) ->
    for key in *POSITION_KEYS
        return true if settings\has key
    false

-- Prepares `path`'s sidecar after the office file was written (plugin.moon's
-- showOfficeForDate): when this date has no sidecar yet, seed it with the
-- display settings of the office shown last, then strip every position/
-- session key -- the document must open at the beginning, not at the
-- previous office's position. A regenerated file keeps its own display
-- settings but has its old position cleared the same way. DocSettings is
-- injected (the plugin's own KOReader module) so this stays testable
-- outside the reader.
prepareSidecar = (DocSettings, path, last_path) ->
    if last_path and last_path != path and not DocSettings\hasSidecarFile path
        ok, err = pcall DocSettings.updateLocation, last_path, path, true
        logger.warn "breviarium: cannot carry office settings over: #{tostring err}" unless ok
    ok, err = pcall ->
        settings = DocSettings\open path
        if hasPosition settings
            clearPosition settings
            settings\flush!
    logger.warn "breviarium: cannot clear office reading position: #{tostring err}" unless ok

{
  :POSITION_KEYS, :dataKey, :pluginKey, :officeKey, :readKey, :isFresh,
  :clearPosition, :prepareSidecar
}
