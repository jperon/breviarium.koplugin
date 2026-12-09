local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local LuaSettings = require("luasettings")
local Archiver = require("ffi/archiver")
local logger = require("logger")
local _ = require("gettext")
local net = require("breviarium_net")
local fetch = { }
fetch.ZIP_URL = "https://github.com/DivinumOfficium/divinum-officium/archive/refs/heads/master.zip"
fetch.getBaseDir = function()
  local dir = DataStorage:getDataDir() .. "/breviarium"
  if not (lfs.attributes(dir, "mode")) then
    lfs.mkdir(dir)
  end
  return dir
end
fetch.getCacheDir = function()
  local dir = fetch.getBaseDir() .. "/cache"
  if not (lfs.attributes(dir, "mode")) then
    lfs.mkdir(dir)
  end
  return dir
end
fetch.getDataParentDir = function()
  local dir = fetch.getBaseDir() .. "/data"
  if not (lfs.attributes(dir, "mode")) then
    lfs.mkdir(dir)
  end
  return dir
end
fetch.getOfficeDir = function()
  local dir = fetch.getBaseDir() .. "/office"
  if not (lfs.attributes(dir, "mode")) then
    lfs.mkdir(dir)
  end
  return dir
end
fetch.purgeOldOffices = function(office_dir, now, max_age_s, keep)
  if not (office_dir) then
    return 
  end
  now = now or os.time()
  max_age_s = max_age_s or (3 * 24 * 3600)
  keep = keep or { }
  local ok, err = pcall(function()
    local ffiutil = require("ffi/util")
    local remove
    remove = function(path)
      local mode = lfs.attributes(path, "mode")
      if not (mode) then
        return 
      end
      local removed, remove_err = nil, nil
      if mode == "directory" then
        removed, remove_err = ffiutil.purgeDir(path)
      else
        removed, remove_err = os.remove(path)
      end
      if not (removed) then
        return logger.warn("breviarium: office non supprimé (" .. tostring(path) .. ") : " .. tostring(tostring(remove_err)))
      end
    end
    local sidecarDir
    sidecarDir = function(path)
      local loaded, docsettings = pcall(require, "docsettings")
      if loaded and docsettings and docsettings.getSidecarDir then
        local called, dir = pcall(function()
          return docsettings:getSidecarDir(path)
        end)
        if called and dir and dir ~= "" then
          return dir
        end
      end
      return ((path:match("(.*)%.")) or path) .. ".sdr"
    end
    local stale = { }
    for name in lfs.dir(office_dir) do
      local _continue_0 = false
      repeat
        if name == "." or name == ".." or keep[name] then
          _continue_0 = true
          break
        end
        local is_html = name:match("^%d%d%d%d%-%d%d%-%d%d.*%.html$")
        local is_files = name:match("^%d%d%d%d%-%d%d%-%d%d%-cantus.*%.files$")
        if not (is_html or is_files) then
          _continue_0 = true
          break
        end
        local path = office_dir .. "/" .. name
        local attrs = lfs.attributes(path)
        if not (attrs and attrs.modification) then
          _continue_0 = true
          break
        end
        if not (now - attrs.modification > max_age_s) then
          _continue_0 = true
          break
        end
        stale[#stale + 1] = {
          name = name,
          path = path,
          is_html = is_html
        }
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    for _index_0 = 1, #stale do
      local entry = stale[_index_0]
      if entry.is_html then
        local sdr = sidecarDir(entry.path)
        if sdr and sdr ~= entry.path and lfs.attributes(sdr, "mode") then
          remove(sdr)
        end
      end
      remove(entry.path)
    end
  end)
  if not (ok) then
    return logger.warn("breviarium: purge des offices impossible (" .. tostring(office_dir) .. ") : " .. tostring(tostring(err)))
  end
end
fetch.getSettings = function()
  return LuaSettings:open(fetch.getBaseDir() .. "/settings.lua")
end
fetch.getZipUrl = function()
  local settings = fetch.getSettings()
  local url = settings:readSetting("repo_zip_url")
  return (url and url ~= "") and url or fetch.ZIP_URL
end
fetch.setZipUrl = function(url)
  local settings = fetch.getSettings()
  if url and url:match("%S") then
    settings:saveSetting("repo_zip_url", url)
  else
    settings:delSetting("repo_zip_url")
  end
  return settings:flush()
end
fetch.getPrefetchEnabled = function()
  local settings = fetch.getSettings()
  return settings:readSetting("prefetch_office", true) and true or false
end
fetch.setPrefetchEnabled = function(enabled)
  local settings = fetch.getSettings()
  settings:saveSetting("prefetch_office", enabled and true or false)
  return settings:flush()
end
local lastOfficeKey
lastOfficeKey = function(for_cantus)
  return for_cantus and "last_cantus_office_path" or "last_office_path"
end
fetch.getLastOfficePath = function(for_cantus)
  local settings = fetch.getSettings()
  local path = settings:readSetting(lastOfficeKey(for_cantus))
  if for_cantus then
    if path and path ~= "" then
      return path
    end
    local legacy = settings:readSetting("last_office_path")
    if legacy and legacy:match("%-cantus%.html$") then
      return legacy
    end
    return nil
  end
  if not (path and path ~= "") then
    return nil
  end
  if path:match("%-cantus%.html$") then
    return nil
  end
  return path
end
fetch.setLastOfficePath = function(path, for_cantus)
  local settings = fetch.getSettings()
  settings:saveSetting(lastOfficeKey(for_cantus), path)
  return settings:flush()
end
fetch.status = function()
  local settings = fetch.getSettings()
  local fetched_at = settings:readSetting("fetched_at")
  if not (fetched_at) then
    return nil
  end
  return {
    fetched_at = fetched_at,
    content_length = settings:readSetting("content_length")
  }
end
fetch.currentDbPath = function()
  local path = fetch.getDataParentDir() .. "/current.sqlite3"
  if lfs.attributes(path, "mode") then
    return path
  end
  return nil
end
local buildFromZip
buildFromZip = function(zip_path, db_path)
  local reader = Archiver.Reader:new()
  if not (reader:open(zip_path)) then
    return nil, reader.err or _("Archivium depromptum aperiri non potuit")
  end
  local sqlite = require("breviarium_store_sqlite")
  local builder = sqlite.openBuilder(db_path)
  local ok = true
  local root_prefix = nil
  for entry in reader:iterate() do
    local _continue_0 = false
    repeat
      if not (entry.mode == "file") then
        _continue_0 = true
        break
      end
      local relative = entry.path
      if not (root_prefix) then
        local slash = relative:find("/")
        root_prefix = slash and relative:sub(1, slash) or ""
      end
      if root_prefix ~= "" and relative:sub(1, #root_prefix) == root_prefix then
        relative = relative:sub(#root_prefix + 1)
      end
      if relative == "" then
        _continue_0 = true
        break
      end
      if not (relative:match("%.txt$")) then
        _continue_0 = true
        break
      end
      local content = reader:extractToMemory(entry.path)
      if not (content) then
        ok = false
        break
      end
      local add_ok, add_err = pcall(builder.add, builder, relative, content)
      if not (add_ok) then
        reader:close()
        builder:abort()
        return nil, tostring(add_err)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local err = ok and nil or (reader.err or _("Extractio defecit"))
  reader:close()
  if not (ok) then
    builder:abort()
    return nil, err
  end
  builder:finish()
  return true
end
local freeMemory
freeMemory = function()
  local before = collectgarbage("count")
  local ok, DocCache = pcall(require, "document/doccache")
  if ok and type(DocCache) == "table" and DocCache.clear then
    pcall(DocCache.clear, DocCache)
  end
  collectgarbage()
  collectgarbage()
  return logger.info(string.format("breviarium: freed memory before build (Lua heap %.1f -> %.1f MiB)", before / 1024, (collectgarbage("count")) / 1024))
end
fetch.update = function(progress_callback)
  local notify
  notify = function(msg)
    return progress_callback and progress_callback(msg)
  end
  local zip_path = fetch.getCacheDir() .. "/download.zip"
  os.remove(zip_path)
  notify(_("Data depromuntur…"))
  local ok, err = net.getToFile(fetch.getZipUrl(), zip_path)
  if not (ok) then
    return nil, err
  end
  local zip_attrs = lfs.attributes(zip_path)
  local content_length = zip_attrs and zip_attrs.size
  freeMemory()
  notify(_("Archivium legitur…"))
  local tmp_path = fetch.getDataParentDir() .. "/current.tmp.sqlite3"
  os.remove(tmp_path)
  local call_ok, built, build_err = pcall(buildFromZip, zip_path, tmp_path)
  os.remove(zip_path)
  if not (call_ok and built) then
    os.remove(tmp_path)
    return nil, tostring(call_ok and build_err or built)
  end
  local current_path = fetch.getDataParentDir() .. "/current.sqlite3"
  os.remove(current_path)
  if not (os.rename(tmp_path, current_path)) then
    os.remove(tmp_path)
    return nil, _("Data deprompta activari non potuerunt")
  end
  local settings = fetch.getSettings()
  settings:saveSetting("fetched_at", os.time())
  settings:saveSetting("content_length", content_length)
  settings:flush()
  return true
end
return fetch
