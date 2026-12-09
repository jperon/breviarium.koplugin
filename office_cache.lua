local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("@(.*/)")) or "./"
local dataKey
dataKey = function(db_path)
  local attrs = lfs.attributes(db_path)
  if not (attrs) then
    return nil
  end
  return tostring(attrs.size) .. ":" .. tostring(attrs.modification)
end
local sourceLine
sourceLine = function(path, relative)
  local attrs = lfs.attributes(path)
  if not (attrs and attrs.mode == "file") then
    return nil
  end
  return tostring(relative) .. " " .. tostring(attrs.size) .. " " .. tostring(attrs.modification)
end
local collectSources
collectSources = function(dir, prefix, lines)
  for name in lfs.dir(dir) do
    local _continue_0 = false
    repeat
      if name == "." or name == ".." then
        _continue_0 = true
        break
      end
      local path = dir .. "/" .. name
      local mode = lfs.attributes(path, "mode")
      if mode == "directory" then
        collectSources(path, prefix .. name .. "/", lines)
      elseif mode == "file" then
        local is_source = (name:match("%.lua$")) or (name:match("%.moon$"))
        if not (is_source) then
          _continue_0 = true
          break
        end
        local line = sourceLine(path, prefix .. name)
        if line then
          table.insert(lines, line)
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
end
local pluginFingerprint
pluginFingerprint = function(dir)
  local lines = { }
  for name in lfs.dir(dir) do
    local _continue_0 = false
    repeat
      if name == "." or name == ".." then
        _continue_0 = true
        break
      end
      local is_source = (name:match("%.lua$")) or (name:match("%.moon$"))
      if not (is_source) then
        _continue_0 = true
        break
      end
      local line = sourceLine(dir .. "/" .. name, name)
      if line then
        table.insert(lines, line)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local lib_dir = dir .. "/lib"
  if lfs.attributes(lib_dir, "mode") == "directory" then
    collectSources(lib_dir, "lib/", lines)
  end
  table.sort(lines)
  return md5(table.concat(lines, "\n"))
end
local cached_plugin_key = nil
local pluginKey
pluginKey = function(dir)
  if not (dir and dir ~= PLUGIN_DIR) then
    cached_plugin_key = cached_plugin_key or pluginFingerprint(PLUGIN_DIR)
    return cached_plugin_key
  end
  return pluginFingerprint(dir)
end
local officeKey
officeKey = function(db_path, dir)
  local data = dataKey(db_path)
  if not (data) then
    return nil
  end
  return tostring(data) .. ":" .. tostring(pluginKey(dir))
end
local HEAD_BYTES = 512
local readKey
readKey = function(path)
  local f = io.open(path, "r")
  if not (f) then
    return nil
  end
  local head = f:read(HEAD_BYTES)
  f:close()
  if not (head) then
    return nil
  end
  return head:match('name="breviarium%-key" content="([^"]*)"')
end
local isFresh
isFresh = function(path, key)
  if not (key) then
    return false
  end
  return readKey(path) == key
end
local POSITION_KEYS = {
  "last_xpointer",
  "last_page",
  "last_percent",
  "last_epubcfi",
  "percent_finished",
  "pinned_page",
  "page_positions",
  "pagemap_current_page_label",
  "pagemap_last_page_label",
  "pagemap_doc_pages",
  "annotations",
  "annotations_paging",
  "annotations_rolling",
  "annotations_externally_modified",
  "bookmarks_paging",
  "bookmarks_rolling",
  "highlight_paging",
  "highlight_rolling",
  "handmade_flow_points",
  "handmade_flow_points_paging",
  "handmade_flow_points_rolling",
  "handmade_toc",
  "handmade_toc_paging",
  "handmade_toc_rolling",
  "book_style_tweak_last_edit_pos",
  "cache_file_path",
  "cre_dom_version",
  "tile_cache_validity_ts",
  "partial_md5_checksum",
  "doc_props",
  "doc_pages",
  "summary",
  "stats"
}
local clearPosition
clearPosition = function(settings)
  for _index_0 = 1, #POSITION_KEYS do
    local key = POSITION_KEYS[_index_0]
    settings:delSetting(key)
  end
  return settings
end
local hasPosition
hasPosition = function(settings)
  for _index_0 = 1, #POSITION_KEYS do
    local key = POSITION_KEYS[_index_0]
    if settings:has(key) then
      return true
    end
  end
  return false
end
local prepareSidecar
prepareSidecar = function(DocSettings, path, last_path)
  if last_path and last_path ~= path and not DocSettings:hasSidecarFile(path) then
    local ok, err = pcall(DocSettings.updateLocation, last_path, path, true)
    if not (ok) then
      logger.warn("breviarium: cannot carry office settings over: " .. tostring(tostring(err)))
    end
  end
  local ok, err = pcall(function()
    local settings = DocSettings:open(path)
    if hasPosition(settings) then
      clearPosition(settings)
      return settings:flush()
    end
  end)
  if not (ok) then
    return logger.warn("breviarium: cannot clear office reading position: " .. tostring(tostring(err)))
  end
end
return {
  POSITION_KEYS = POSITION_KEYS,
  dataKey = dataKey,
  pluginKey = pluginKey,
  officeKey = officeKey,
  readKey = readKey,
  isFresh = isFresh,
  clearPosition = clearPosition,
  prepareSidecar = prepareSidecar
}
