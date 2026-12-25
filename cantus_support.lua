local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local _ = require("gettext")
local md5 = require("ffi/sha2").md5
local htmlEscape
htmlEscape = require("breviarium.render.text").htmlEscape
local cantus = require("breviarium.render.cantus")
local psalmodia = require("breviarium.render.psalmodia")
local invitatorium = require("breviarium.render.invitatorium")
local profil = require("breviarium.profil")
local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("@(.*/)")) or "./"
local BASE_RELATIVE = "data/gregobase-office.sqlite"
local HOURS = {
  {
    "Matutinum",
    "Matutinum"
  },
  {
    "Laudes",
    "Laudes"
  },
  {
    "Prima",
    "Prima"
  },
  {
    "Tertia",
    "Tertia"
  },
  {
    "Sexta",
    "Sexta"
  },
  {
    "Nona",
    "Nona"
  },
  {
    "Vespera",
    "Vesperæ"
  },
  {
    "Completorium",
    "Completorium"
  }
}
local HOUR_IDS = { }
for _index_0 = 1, #HOURS do
  local entry = HOURS[_index_0]
  HOUR_IDS[entry[1]] = true
end
local DEFAULT_PREFS = {
  "Solesmes 1961",
  "Solesmes",
  "Solesmes 1934",
  "Vatican"
}
local cantus_support = { }
cantus_support.HOURS = HOURS
local dirOf
dirOf = function(path)
  return ((path:gsub("/+$", "")):match("^(.*)/[^/]+$")) or "."
end
local isDir
isDir = function(path)
  return lfs.attributes(path, "mode") == "directory"
end
local isFile
isFile = function(path)
  return lfs.attributes(path, "mode") == "file"
end
local candidateDirs
candidateDirs = function()
  local root = dirOf(PLUGIN_DIR)
  local plugins_dir = dirOf(root)
  local koreader = dirOf(plugins_dir)
  local dirs = {
    root .. "/gabc.koplugin",
    plugins_dir .. "/gabc.koplugin",
    koreader .. "/plugins/gabc.koplugin",
    koreader .. "/custom_plugins/gabc.koplugin"
  }
  local ok, DataStorage = pcall(require, "datastorage")
  if ok and DataStorage and DataStorage.getDataDir then
    local data_dir = DataStorage:getDataDir()
    if data_dir and data_dir ~= "." then
      dirs[#dirs + 1] = data_dir .. "/plugins/gabc.koplugin"
    end
  end
  return dirs
end
local findGabc
findGabc = function()
  local _list_0 = candidateDirs()
  for _index_0 = 1, #_list_0 do
    local dir = _list_0[_index_0]
    if isDir(dir) and isFile(dir .. "/gabc_api.lua") then
      return dir
    end
  end
  return nil
end
local readFile
readFile = function(path)
  local f = io.open(path, "rb")
  if not (f) then
    return nil
  end
  local content = f:read("*a")
  f:close()
  return content
end
local GABC_NON_RUNTIME = { }
local _list_0 = {
  "dev-tools",
  "docs",
  "spec",
  "test"
}
for _index_0 = 1, #_list_0 do
  local name = _list_0[_index_0]
  GABC_NON_RUNTIME[name] = true
end
local collectGabcHashes
collectGabcHashes = function(dir, prefix, entries)
  for name in lfs.dir(dir) do
    local _continue_0 = false
    repeat
      if name == "." or name == ".." or name:match("^%.") then
        _continue_0 = true
        break
      end
      local path = dir .. "/" .. name
      local mode = lfs.attributes(path, "mode")
      if mode == "directory" then
        if GABC_NON_RUNTIME[name] then
          _continue_0 = true
          break
        end
        collectGabcHashes(path, prefix .. name .. "/", entries)
      elseif mode == "file" and name:match("%.lua%.sha256$") then
        local hash = (readFile(path) or ""):match("^%x+")
        if hash then
          entries[prefix .. name] = hash
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
end
local gabcCodeFingerprint
gabcCodeFingerprint = function(dir)
  if not (isDir(dir)) then
    return nil
  end
  local entries = { }
  pcall(collectGabcHashes, dir, "", entries)
  local _list_1 = {
    "gabc_engine.lua",
    "gabc_tones.lua"
  }
  for _index_0 = 1, #_list_1 do
    local _continue_0 = false
    repeat
      local name = _list_1[_index_0]
      if entries[name .. ".sha256"] then
        _continue_0 = true
        break
      end
      local attrs = lfs.attributes(dir .. "/" .. name)
      if attrs and attrs.mode == "file" then
        entries[name] = tostring(attrs.size) .. ":" .. tostring(attrs.modification)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for name, value in pairs(entries) do
      _accum_0[_len_0] = tostring(name) .. ":" .. tostring(value)
      _len_0 = _len_0 + 1
    end
    lines = _accum_0
  end
  if #lines == 0 then
    return nil
  end
  table.sort(lines)
  return md5(table.concat(lines, "\n"))
end
local cached_gabc_code_key = nil
cantus_support.gabcCodeKey = function(dir)
  if dir then
    return gabcCodeFingerprint(dir)
  end
  if not (cached_gabc_code_key) then
    local found = findGabc()
    cached_gabc_code_key = (found and gabcCodeFingerprint(found)) or ""
  end
  return cached_gabc_code_key
end
local loaded_api = nil
local loadApi
loadApi = function(dir)
  if loaded_api then
    return loaded_api
  end
  local handle = profil.start("modules", "gabc_api")
  package.path = dir .. "/?.lua;" .. dir .. "/?/init.lua;" .. dir .. "/engine/?.lua;" .. dir .. "/engine/?/init.lua;" .. package.path
  local ok, api = pcall(require, "gabc_api")
  if handle then
    profil.stop(handle, ok and "ok" or tostring(api))
  end
  if not (ok and api) then
    return nil
  end
  handle = profil.start("modules", "gabc_engine")
  local available
  ok, available = pcall(api.available)
  if handle then
    profil.stop(handle, (ok and available) and "ok" or tostring(available))
  end
  if not (ok and available) then
    return nil
  end
  loaded_api = api
  return api
end
local checked_status = false
local cached_status = nil
cantus_support.status = function()
  if checked_status then
    return cached_status
  end
  checked_status = true
  local dir = findGabc()
  if not (dir) then
    return nil
  end
  local base = dir .. "/" .. BASE_RELATIVE
  if not (isFile(base)) then
    return nil
  end
  local api = loadApi(dir)
  if not (api) then
    return nil
  end
  cached_status = {
    dir = dir,
    base = base,
    api = api
  }
  return cached_status
end
cantus_support.available = function()
  return cantus_support.status() ~= nil
end
local fetch = nil
local settings
settings = function()
  fetch = fetch or require("breviarium_fetch")
  return fetch.getSettings()
end
cantus_support.getHours = function()
  local saved = settings():readSetting("cantus_hours")
  local hours = { }
  for _index_0 = 1, #HOURS do
    local entry = HOURS[_index_0]
    local id = entry[1]
    hours[id] = (saved == nil) or (saved[id] ~= false)
  end
  return hours
end
cantus_support.setHours = function(hours)
  local s = settings()
  s:saveSetting("cantus_hours", hours)
  return s:flush()
end
cantus_support.toggleHour = function(id)
  local hours = cantus_support.getHours()
  hours[id] = not hours[id]
  cantus_support.setHours(hours)
  return hours
end
cantus_support.hoursKey = function(hours)
  local ids
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #HOURS do
      local entry = HOURS[_index_0]
      if hours[entry[1]] then
        _accum_0[_len_0] = entry[1]
        _len_0 = _len_0 + 1
      end
    end
    ids = _accum_0
  end
  return table.concat(ids, ",")
end
cantus_support.getRecitativa = function()
  return settings():readSetting("cantus_recitativa", false) and true or false
end
cantus_support.setRecitativa = function(enabled)
  local s = settings()
  s:saveSetting("cantus_recitativa", enabled and true or false)
  return s:flush()
end
cantus_support.toggleRecitativa = function()
  local value = not cantus_support.getRecitativa()
  cantus_support.setRecitativa(value)
  return value
end
cantus_support.getPrefs = function()
  local saved = settings():readSetting("cantus_prefs")
  if type(saved) == "table" and #saved > 0 then
    return saved
  end
  return {
    unpack(DEFAULT_PREFS)
  }
end
cantus_support.setPrefs = function(prefs)
  local s = settings()
  if prefs and #prefs > 0 then
    s:saveSetting("cantus_prefs", prefs)
  else
    s:delSetting("cantus_prefs")
  end
  return s:flush()
end
local availableVersions
availableVersions = function(base)
  local ok, lookup = pcall(require, "gabc_lookup")
  if not (ok and lookup) then
    return { }
  end
  local db = lookup.open(base)
  if not (db) then
    return { }
  end
  local versions = db:versions()
  db:close()
  table.sort(versions, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.version < b.version
  end)
  local _accum_0 = { }
  local _len_0 = 1
  for _index_0 = 1, #versions do
    local v = versions[_index_0]
    if v.version ~= "" then
      _accum_0[_len_0] = v.version
      _len_0 = _len_0 + 1
    end
  end
  return _accum_0
end
cantus_support.orderedVersions = function()
  local status = cantus_support.status()
  if not (status) then
    return cantus_support.getPrefs()
  end
  local prefs = cantus_support.getPrefs()
  local seen = { }
  local ordered = { }
  for _index_0 = 1, #prefs do
    local _continue_0 = false
    repeat
      local version = prefs[_index_0]
      if seen[version] then
        _continue_0 = true
        break
      end
      seen[version] = true
      ordered[#ordered + 1] = version
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local _list_1 = availableVersions(status.base)
  for _index_0 = 1, #_list_1 do
    local _continue_0 = false
    repeat
      local version = _list_1[_index_0]
      if seen[version] then
        _continue_0 = true
        break
      end
      seen[version] = true
      ordered[#ordered + 1] = version
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return ordered
end
cantus_support.moveVersionUp = function(version)
  local list = cantus_support.orderedVersions()
  for i = 2, #list do
    if list[i] == version then
      list[i], list[i - 1] = list[i - 1], list[i]
      break
    end
  end
  cantus_support.setPrefs(list)
  return list
end
cantus_support.resetPrefs = function()
  cantus_support.setPrefs(nil)
  cantus_support.setRecitativa(false)
  return cantus_support.getPrefs()
end
cantus_support.widthPx = function()
  local Screen = require("device").screen
  local width = Screen:getWidth()
  local left, right = 10, 10
  local settings_obj = _G.G_reader_settings
  if settings_obj and settings_obj.readSetting then
    local margins = settings_obj:readSetting("copt_h_page_margins")
    if type(margins) == "table" then
      left = tonumber(margins[1]) or left
      right = tonumber(margins[2]) or right
    end
  end
  local usable = width - Screen:scaleBySize(left) - Screen:scaleBySize(right)
  return math.max(120, math.min(width, usable))
end
cantus_support.DEFAULT_FONT_SIZE = 22
cantus_support.fontSize = function(DocSettings, path, last_path)
  local _list_1 = {
    path,
    last_path
  }
  for _index_0 = 1, #_list_1 do
    local _continue_0 = false
    repeat
      local candidate = _list_1[_index_0]
      if not (candidate and DocSettings:hasSidecarFile(candidate)) then
        _continue_0 = true
        break
      end
      local doc_settings = DocSettings:open(candidate)
      if doc_settings then
        local size = tonumber(doc_settings:readSetting("copt_font_size"))
        if size then
          return size
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local settings_obj = _G.G_reader_settings
  if settings_obj and settings_obj.readSetting then
    local size = tonumber(settings_obj:readSetting("copt_font_size"))
    if size then
      return size
    end
  end
  return cantus_support.DEFAULT_FONT_SIZE
end
cantus_support.fontPx = function(DocSettings, path, last_path)
  local Screen = require("device").screen
  return Screen:scaleBySize(cantus_support.fontSize(DocSettings, path, last_path))
end
cantus_support.DEFAULT_FONT_FACE = "Noto Serif"
local FONT_STYLES = {
  {
    "Regular",
    false,
    false
  },
  {
    "Italic",
    false,
    true
  },
  {
    "Bold",
    true,
    false
  },
  {
    "BoldItalic",
    true,
    true
  }
}
local fontFaceName
fontFaceName = function(DocSettings, path, last_path)
  local _list_1 = {
    path,
    last_path
  }
  for _index_0 = 1, #_list_1 do
    local _continue_0 = false
    repeat
      local candidate = _list_1[_index_0]
      if not (candidate and DocSettings:hasSidecarFile(candidate)) then
        _continue_0 = true
        break
      end
      local doc_settings = DocSettings:open(candidate)
      if doc_settings then
        local value = doc_settings:readSetting("font_face")
        value = value or doc_settings:readSetting("copt_font_face")
        if type(value) == "string" and value ~= "" then
          return value
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local settings_obj = _G.G_reader_settings
  if settings_obj and settings_obj.readSetting then
    local value = settings_obj:readSetting("cre_font")
    value = value or settings_obj:readSetting("copt_font_face")
    if type(value) == "string" and value ~= "" then
      return value
    end
  end
  return cantus_support.DEFAULT_FONT_FACE
end
cantus_support.fontFaceName = fontFaceName
local styleOfFace
styleOfFace = function(face)
  if face.bold and face.italic then
    return "BoldItalic"
  elseif face.bold then
    return "Bold"
  elseif face.italic then
    return "Italic"
  else
    return "Regular"
  end
end
local resolveFontFaces
resolveFontFaces = function(family)
  local faces = { }
  local ok, CreDocument = pcall(require, "document/credocument")
  if ok and CreDocument then
    local ok2, cre = pcall(CreDocument.engineInit, CreDocument)
    if ok2 and cre and cre.getFontFaceFilenameAndFaceIndex then
      for _index_0 = 1, #FONT_STYLES do
        local entry = FONT_STYLES[_index_0]
        local style, bold, italic = entry[1], entry[2], entry[3]
        local ok3, filename, index = pcall(cre.getFontFaceFilenameAndFaceIndex, family, bold, italic)
        if ok3 and filename then
          faces[style] = {
            path = filename,
            index = tonumber(index) or 0
          }
        end
      end
    end
  end
  if not (faces.Regular) then
    local FontList
    ok, FontList = pcall(require, "fontlist")
    if ok and FontList then
      pcall(function()
        return FontList:getFontList()
      end)
      for path, list in pairs(FontList.fontinfo or { }) do
        for _index_0 = 1, #list do
          local _continue_0 = false
          repeat
            local face = list[_index_0]
            if not (face.name == family) then
              _continue_0 = true
              break
            end
            local style = styleOfFace(face)
            if not (faces[style]) then
              faces[style] = {
                path = path,
                index = face.index or 0
              }
            end
            _continue_0 = true
          until true
          if not _continue_0 then
            break
          end
        end
      end
    end
  end
  return faces
end
local faceKey
faceKey = function(family, faces)
  local parts = {
    tostring(family)
  }
  for _index_0 = 1, #FONT_STYLES do
    local entry = FONT_STYLES[_index_0]
    local style = entry[1]
    local face = faces[style]
    if face then
      parts[#parts + 1] = tostring(style) .. "=" .. tostring(face.path) .. "#" .. tostring(face.index or 0)
    else
      parts[#parts + 1] = tostring(style) .. "=-"
    end
  end
  return table.concat(parts, "|")
end
cantus_support.fontFace = function(DocSettings, path, last_path)
  local family = fontFaceName(DocSettings, path, last_path)
  local handle = profil.start("fonts", "resolve")
  local faces = resolveFontFaces(family)
  if handle then
    local count = 0
    for _ in pairs(faces) do
      count = count + 1
    end
    profil.stop(handle, tostring(family) .. " : " .. tostring(count) .. " visages")
  end
  return {
    family = family,
    faces = faces,
    key = faceKey(family, faces)
  }
end
local scaleOf
scaleOf = function(key, default)
  local settings_obj = _G.G_reader_settings
  local value = nil
  if settings_obj and settings_obj.readSetting then
    local ok, read = pcall(settings_obj.readSetting, settings_obj, key)
    if ok then
      value = read
    end
  end
  local number = tonumber(value)
  return (number or default) / 100
end
cantus_support.context = function()
  local status = cantus_support.status()
  if not (status) then
    return nil
  end
  local hours = cantus_support.getHours()
  local prefs = cantus_support.orderedVersions()
  local api = status.api
  return {
    api = api,
    dir = status.dir,
    base = status.base,
    gabc_key = cantus_support.gabcCodeKey(),
    hours = hours,
    prefs = prefs,
    recitativa = cantus_support.getRecitativa(),
    width = cantus_support.widthPx(),
    note = scaleOf(api.NOTE_KEY, 100),
    text = scaleOf(api.TEXT_KEY, 100),
    nabc = scaleOf(api.NABC_KEY, 100)
  }
end
cantus_support.filesName = function(day, month, year, gabc_key)
  local tag = (gabc_key and gabc_key ~= "") and "-" .. gabc_key or ""
  return string.format("%04d-%02d-%02d-cantus%s.files", year, month, day, tag)
end
cantus_support.purgeStaleFiles = function(office_dir, day, month, year, keep_name)
  if not (office_dir and keep_name) then
    return 
  end
  local prefix = (string.format("%04d-%02d-%02d-cantus", year, month, day)):gsub("%-", "%%-")
  local legacy = "^" .. prefix .. "%.files$"
  local tagged = "^" .. prefix .. "%-%x+%.files$"
  local ok, err = pcall(function()
    local ffiutil = require("ffi/util")
    local stale = { }
    for name in lfs.dir(office_dir) do
      local _continue_0 = false
      repeat
        if name == "." or name == ".." or name == keep_name then
          _continue_0 = true
          break
        end
        if not ((name:match(legacy)) or (name:match(tagged))) then
          _continue_0 = true
          break
        end
        local path = office_dir .. "/" .. name
        if isDir(path) then
          stale[#stale + 1] = path
        end
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    for _index_0 = 1, #stale do
      local path = stale[_index_0]
      local removed, remove_err = ffiutil.purgeDir(path)
      if not (removed) then
        logger.warn("breviarium cantus: dossier d'images non supprimé (" .. tostring(path) .. ") : " .. tostring(tostring(remove_err)))
      end
    end
  end)
  if not (ok) then
    return logger.warn("breviarium cantus: purge des images impossible (" .. tostring(office_dir) .. ") : " .. tostring(tostring(err)))
  end
end
local ORTHO_KEY = "gabc_orthography_1962"
cantus_support.orthography = function()
  local settings_obj = _G.G_reader_settings
  if settings_obj and settings_obj:readSetting(ORTHO_KEY) == false then
    return nil
  end
  local ok, ortho = pcall(require, "gabc_ortho")
  return ok and type(ortho) == "table" and ortho.convert_word or nil
end
cantus_support.cacheKey = function(office_key, ctx)
  local meta = { }
  local ok, lookup = pcall(require, "gabc_lookup")
  if ok and lookup then
    local db = lookup.open(ctx.base)
    if db then
      meta = db:meta()
      db:close()
    end
  end
  local parts = {
    tostring(office_key),
    "cantus",
    tostring(ctx.gabc_key or cantus_support.gabcCodeKey()),
    tostring(meta.build_date or ""),
    tostring(meta.do_label or ""),
    cantus_support.hoursKey(ctx.hours),
    table.concat(ctx.prefs, "|"),
    tostring(ctx.recitativa),
    tostring(ctx.note) .. ":" .. tostring(ctx.text) .. ":" .. tostring(ctx.nabc),
    tostring(ctx.width),
    tostring(ctx.font or ""),
    tostring(ctx.font_face and ctx.font_face.key or ""),
    cantus_support.orthography() and "ortho1962" or "source"
  }
  return tostring(office_key) .. ":" .. tostring(md5(table.concat(parts, "\0")))
end
local mkdirP
mkdirP = function(path)
  path = (path or ""):gsub("/+$", "")
  if path == "" then
    return true
  end
  if isDir(path) then
    return true
  end
  local parent = path:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= path then
    mkdirP(parent)
  end
  if not (isDir(path)) then
    lfs.mkdir(path)
  end
  return isDir(path)
end
local renderPng
renderPng = function(api, gabc, opts)
  local saved = os.execute
  local is_android = package.loaded.android ~= nil
  os.execute = function(command)
    local dir = type(command) == "string" and command:match("^mkdir %-p '(.*)'$")
    if dir then
      mkdirP(dir)
      return 0
    end
    if is_android then
      error("os.execute interdit dans le sous-processus : " .. tostring(tostring(command)))
    end
    return saved(command)
  end
  local ok, res, render_err = pcall(api.render_png, gabc, opts)
  os.execute = saved
  if not (ok) then
    return nil, res
  end
  return res, render_err
end
local renderUnit
renderUnit = function(log, ctx, files_dir, files_name, hit, unit, extra_class)
  local handle = nil
  if profil.enabled then
    handle = profil.start("render", tostring(unit.hora or '?') .. " " .. tostring(unit.genre or '?'))
  end
  local gabc = psalmodia.paschalTail(hit.gabc, ctx.conditions and ctx.conditions.tempus_paschale)
  gabc = psalmodia.normalizeOfficeLabels(gabc)
  local result, render_err = renderPng(ctx.api, gabc, {
    width_px = ctx.width,
    note_scale = ctx.note,
    text_scale = ctx.text,
    nabc_scale = ctx.nabc,
    text_size_px = ctx.font,
    text_font = ctx.font_face,
    cache_dir = files_dir,
    split_lines = true
  })
  if not (result) then
    log.warn("breviarium cantus: pièce laissée en texte (" .. tostring(unit.hora) .. " " .. tostring(unit.genre) .. ") : " .. tostring(render_err))
    if handle then
      profil.stop(handle, "échec : " .. tostring(tostring(render_err)))
    end
    return nil
  end
  local images
  if type(result) == "table" then
    images = result
  else
    images = {
      result
    }
  end
  local blocks = { }
  for _index_0 = 1, #images do
    local _continue_0 = false
    repeat
      local file = images[_index_0]
      local name = file:match("([^/]+)$")
      if not (name) then
        _continue_0 = true
        break
      end
      blocks[#blocks + 1] = "<img src=\"" .. tostring(files_name) .. "/" .. tostring(name) .. "\" style=\"width:100%\"/>"
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if #blocks == 0 then
    if handle then
      profil.stop(handle, "aucune image")
    end
    return nil
  end
  local cls = "cantus"
  if extra_class then
    cls = cls .. " " .. tostring(extra_class)
  end
  if handle then
    local detail = tostring(#blocks) .. " image(s)"
    if hit.id then
      detail = detail .. " id=" .. tostring(hit.id)
    end
    if hit.kind then
      detail = detail .. " " .. tostring(hit.kind)
    end
    profil.stop(handle, detail)
  end
  return ("<div class=\"" .. tostring(cls) .. "\">") .. table.concat(blocks) .. "</div>"
end
cantus_support.openLookup = function(ctx)
  if ctx.lookup_db then
    return ctx.lookup_db
  end
  local ok, lookup = pcall(require, "gabc_lookup")
  if not (ok and lookup) then
    return nil
  end
  ctx.lookup_db = lookup.open(ctx.base)
  return ctx.lookup_db
end
cantus_support.closeLookup = function(ctx)
  if ctx.lookup_db then
    ctx.lookup_db:close()
    ctx.lookup_db = nil
  end
  if ctx.by_id_db then
    ctx.by_id_db:close()
    ctx.by_id_db = nil
  end
  ctx.by_id_stmt = nil
end
local chantByIdResolver
chantByIdResolver = function(ctx)
  local by_id_cache = { }
  local chantById = ctx.chantById
  return function(id)
    id = tonumber(id)
    if not (id) then
      return nil
    end
    if by_id_cache[id] ~= nil then
      return by_id_cache[id]
    end
    local hit = nil
    if chantById then
      hit = chantById(id)
    else
      local handle = profil.start("sqlite", "chant_by_id")
      if not (ctx.by_id_db) then
        local SQ3 = require("lua-ljsqlite3/init")
        ctx.by_id_db = SQ3.open(ctx.base)
        ctx.by_id_stmt = ctx.by_id_db:prepare("SELECT gabc, version, mode FROM chants WHERE id = ?")
      end
      local row = ctx.by_id_stmt:reset():bind(id):step()
      if row then
        hit = {
          id = id,
          gabc = row[1],
          version = row[2],
          mode = row[3]
        }
      end
      if handle then
        profil.stop(handle, "id=" .. tostring(id) .. " " .. tostring(row and 'trouvé' or 'absent'))
      end
    end
    by_id_cache[id] = hit or false
    return hit or nil
  end
end
local writeProcFile
writeProcFile = function(path, value)
  local f = io.open(path, "w")
  if not (f) then
    return false
  end
  local ok = f:write(value)
  f:close()
  return ok and true or false
end
cantus_support.protectFromOom = function(dir)
  dir = dir or "/proc/self"
  if writeProcFile(dir .. "/oom_score_adj", "1000") then
    return true
  end
  return writeProcFile(dir .. "/oom_adj", "15")
end
local pieceDetail
pieceDetail = function(value)
  if value == nil then
    return "nil"
  end
  if type(value) == "table" then
    return tostring(#value) .. " parties"
  end
  local s = tostring(value)
  if s == "" then
    return "retirée"
  end
  if s:find("<div class=\"cantus\"", 1, true) then
    return "image"
  end
  return "texte"
end
local MEMORY_GC_INTERVAL = 50
cantus_support.wrapProgress = function(text, callbacks, report)
  local total = #invitatorium.units(text) + #psalmodia.units(text) + #cantus.units(text)
  local done = 0
  local wrap
  wrap = function(fn, pass)
    if not (fn) then
      return fn
    end
    return function(unit)
      done = done + 1
      if report then
        report(done, total)
      end
      local handle = nil
      if profil.enabled then
        handle = profil.start("piece", tostring(pass) .. " " .. tostring(unit.hora or '?') .. " " .. tostring(unit.genre or unit.kind or '?'))
      end
      local value = fn(unit)
      if handle then
        profil.stop(handle, pieceDetail(value))
        local loaded = profil.newModules()
        if loaded ~= "" then
          profil.event("modules", "loaded", loaded)
        end
      end
      if done % MEMORY_GC_INTERVAL == 0 then
        collectgarbage("collect")
      end
      return value
    end
  end
  return {
    total = total,
    invitatoriumChant = wrap(callbacks.invitatoriumChant, "invit"),
    psalmChant = wrap(callbacks.psalmChant, "psalm"),
    chant = wrap(callbacks.chant, "cantus")
  }
end
cantus_support.makeChant = function(ctx, files_dir, files_name)
  local log = logger
  local ok, lookup = pcall(require, "gabc_lookup")
  if not (ok and lookup) then
    log.warn("breviarium cantus: recherche gabc absente : " .. tostring(tostring(lookup)))
    return function()
      return nil
    end
  end
  local handle = profil.start("sqlite", "open cantus")
  local db = ctx.lookup_db
  if not (db) then
    local err
    db, err = lookup.open(ctx.base)
    if handle then
      profil.stop(handle, db and "ok" or tostring(err))
    end
  end
  if not (db) then
    log.warn("breviarium cantus: base cantus illisible : " .. tostring(tostring(err)))
    return function()
      return nil
    end
  end
  local lookup_parts = type(db.lookup_responsory) == "function"
  local seen = { }
  local seen_hora = nil
  local getById = chantByIdResolver(ctx)
  local ok_norm, norm = pcall(require, "gabc_norm")
  if not (ok_norm and norm) then
    norm = nil
  end
  local lookup_cache = { }
  local cachedLookup
  cachedLookup = function(text, genre)
    local key
    if norm then
      key = tostring(genre or '') .. "\0" .. tostring(norm.text_key(norm.normalize_text(text)))
    else
      key = tostring(genre or '') .. "\0" .. tostring(tostring(text))
    end
    local cached = lookup_cache[key]
    if cached then
      return cached.value
    end
    local hit = db:lookup(text, genre, ctx.prefs, ctx.conditions)
    lookup_cache[key] = {
      value = hit or false
    }
    return hit or nil
  end
  local missing_key
  missing_key = function(text)
    local s = tostring(text or ""):lower()
    s = s:gsub("{:[^}]*}", " ")
    s = s:gsub("%*", " ")
    s = s:gsub("^%s*[vr]%.%s+", "")
    s = s:gsub("[^%w]+", " ")
    s = s:gsub("^%s+", "")
    return (s:gsub("%s+$", "")):gsub("%s+", " ")
  end
  local missing = { }
  local logMissing
  logMissing = function(unit)
    local text = tostring(unit.text or "")
    local id = tostring(unit.hora) .. "\0" .. tostring(unit.genre) .. "\0" .. tostring(missing_key(text))
    if missing[id] then
      return 
    end
    missing[id] = true
    local incipit = (text:gsub("%s+", " ")):sub(1, 80)
    return log.warn("breviarium cantus: pièce absente de la base (" .. tostring(unit.hora) .. " " .. tostring(unit.genre) .. ") : " .. tostring(incipit))
  end
  local chantResponsory
  chantResponsory = function(unit)
    if not (lookup_parts and unit.groups) then
      return nil
    end
    local parts = db:lookup_responsory(unit.raw, ctx.prefs, ctx.conditions)
    if not (parts and #parts > 0) then
      return nil
    end
    local proper = false
    for _index_0 = 1, #parts do
      local part = parts[_index_0]
      if part.gabc and (part.kind == "corpus" or part.kind == "versus") then
        proper = true
        break
      end
    end
    if not (proper) then
      return nil
    end
    local raw = unit.raw or ""
    local short = (unit.hora ~= "Completorium") and ((raw:match("^R%.br%.")) ~= nil)
    local great = (raw:match("^R%. ")) ~= nil
    if short or great then
      local whole
      if short then
        whole = psalmodia.responsoryGabc(parts)
      else
        whole = psalmodia.responsoryGabc(parts, false)
      end
      if whole then
        local html = renderUnit(log, ctx, files_dir, files_name, {
          kind = "responsorium",
          text = unit.text,
          gabc = whole
        }, unit)
        if html then
          return html
        end
      end
    end
    local out = { }
    for i, part in ipairs(parts) do
      local _continue_0 = false
      repeat
        if not (part.gabc) then
          _continue_0 = true
          break
        end
        local gabc = part.gabc
        if i > 1 then
          gabc = psalmodia.withoutInitial(gabc)
          local label = psalmodia.RESPONSORY_LABELS[part.kind]
          if label then
            gabc = psalmodia.ensureOfficeLabel(gabc, label)
          end
        end
        out[i] = renderUnit(log, ctx, files_dir, files_name, {
          kind = part.kind,
          text = part.text,
          gabc = gabc
        }, unit)
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    return out
  end
  local isRepeat
  isRepeat = function(unit, hit)
    if not (hit and hit.id) then
      return false
    end
    local key = tostring(unit.genre) .. "\0" .. tostring(tostring(hit.id))
    if seen[key] then
      return true
    end
    seen[key] = true
    return false
  end
  local paschal = ctx.conditions and ctx.conditions.tempus_paschale
  local renderChant
  renderChant = function(unit, hit)
    local piece = { }
    for k, v in pairs(hit) do
      piece[k] = v
    end
    piece.gabc = psalmodia.paschalTail(hit.gabc, paschal)
    if unit.genre == "antiphona" and isRepeat(unit, hit) then
      piece.gabc = psalmodia.antiphonRepeat(piece.gabc)
    end
    return renderUnit(log, ctx, files_dir, files_name, piece, unit)
  end
  local chantUnit
  chantUnit = function(unit)
    if not (ctx.hours[unit.hora]) then
      return nil
    end
    if unit.hora ~= seen_hora then
      seen = { }
      seen_hora = unit.hora
    end
    local seasonal = psalmodia.seasonalId(unit, ctx.conditions)
    if seasonal then
      local hit = getById(seasonal)
      if hit then
        return renderChant(unit, hit)
      end
    end
    if unit.genre == "responsorium" then
      local parts_html = chantResponsory(unit)
      if parts_html then
        return parts_html
      end
    end
    local hit = cachedLookup(unit.text, unit.genre)
    if not (hit) then
      hit = cachedLookup(unit.text, nil)
    end
    if not (hit) then
      logMissing(unit)
      return nil
    end
    if unit.genre == "invitatorium" and isRepeat(unit, hit) then
      return ""
    end
    return renderChant(unit, hit)
  end
  return function(unit)
    local value
    ok, value = xpcall((function()
      return chantUnit(unit)
    end), function(e)
      return debug.traceback(tostring(e), 2)
    end)
    if not (ok) then
      log.warn("breviarium cantus: pièce laissée en texte (" .. tostring(unit.hora) .. " " .. tostring(unit.genre) .. ") : " .. tostring(value))
      return nil
    end
    return value
  end
end
local loadTones
loadTones = function()
  local handle = profil.start("modules", "gabc_tones")
  local ok, tones = pcall(require, "gabc_tones")
  if handle then
    profil.stop(handle, ok and "ok" or tostring(tones))
  end
  if not (ok and tones) then
    return nil
  end
  return tones
end
cantus_support.makePsalmChant = function(ctx, files_dir, files_name)
  local log = logger
  local tones = loadTones()
  if not (tones) then
    log.warn("breviarium cantus: gabc_tones absent : psalmodie laissée en texte")
    return function()
      return nil
    end
  end
  local ok, lookup = pcall(require, "gabc_lookup")
  if not (ok and lookup) then
    log.warn("breviarium cantus: recherche gabc absente : " .. tostring(tostring(lookup)))
    return function()
      return nil
    end
  end
  local handle = profil.start("sqlite", "open psalm")
  local db = ctx.lookup_db
  if not (db) then
    local err
    db, err = lookup.open(ctx.base)
    if handle then
      profil.stop(handle, db and "ok" or tostring(err))
    end
  end
  if not (db) then
    log.warn("breviarium cantus: base cantus illisible : " .. tostring(tostring(err)))
    return function()
      return nil
    end
  end
  local getById = chantByIdResolver(ctx)
  local tones_cache = { }
  local getTone
  getTone = function(u)
    local key = tostring(u.hora) .. "\0" .. tostring(tostring(u.antiphon or ''))
    if tones_cache[key] ~= nil then
      return tones_cache[key]
    end
    local hit = db:lookup(u.antiphon, "antiphona", ctx.prefs, ctx.conditions)
    if not (hit) then
      hit = db:lookup(u.antiphon, nil, ctx.prefs, ctx.conditions)
    end
    local mode = psalmodia.modeFor((hit and hit.mode), u.antiphon)
    local tone = hit and psalmodia.tone(tones, hit.gabc, mode, {
      hora = u.hora,
      day_name = u.day_name
    })
    if tone and tone.euouae_unmatched then
      log.warn("breviarium cantus: EUOUAE sans terminaison connue (chant " .. tostring(tostring(hit.id)) .. ", mode " .. tostring(tone.mode) .. ") : " .. tostring(tone.euouae) .. " ; règle actuelle " .. tostring(tone.name))
    end
    tones_cache[key] = tone or false
    return tone or false
  end
  local stripLabel
  stripLabel = function(text)
    return (tostring(text or ""):gsub("^[VRvr]%.%s*", ""))
  end
  local songText
  songText = function(text, noted)
    return psalmodia.cleanVerse(stripLabel(text), noted and {
      noted = noted
    } or nil)
  end
  local verseClass
  verseClass = function(u)
    if u.genre == "psalm_versus" or u.genre == "canticle_versus" then
      return "psalm-verse"
    else
      return nil
    end
  end
  local verseNumberHtml
  verseNumberHtml = function(u)
    if not (u.verse_number) then
      return ""
    end
    local cls = verseClass(u)
    local attr = cls and " class=\"" .. tostring(cls) .. "\"" or ""
    return "<p" .. tostring(attr) .. "><span class=\"w\">" .. tostring(htmlEscape(u.verse_number)) .. "</span></p>"
  end
  local isVerse
  isVerse = function(u)
    return u.genre == "psalm_versus" or u.genre == "canticle_versus" or u.genre == "gloria"
  end
  local noted
  noted = function(u, gabc)
    if not (gabc) then
      return nil
    end
    if isVerse(u) then
      gabc = psalmodia.withoutInitial(gabc)
    end
    local html = renderUnit(log, ctx, files_dir, files_name, {
      gabc = gabc
    }, u, verseClass(u))
    if not (html) then
      return nil
    end
    return verseNumberHtml(u) .. html
  end
  local labeled
  labeled = function(u, gabc)
    if not (gabc) then
      return nil
    end
    local label = psalmodia.officeLabel(u.text)
    if label then
      gabc = psalmodia.ensureOfficeLabel(gabc, label)
    end
    return noted(u, gabc)
  end
  local pointed
  pointed = function(u, tone)
    local segments = tones.pointed_text(songText(u.text), tone.name)
    if not (segments) then
      return nil
    end
    return psalmodia.pointedHtml(segments, htmlEscape, u.verse_number)
  end
  local recitativa = ctx.recitativa ~= false
  local intone_next = false
  local chantUnit
  chantUnit = function(u)
    if not (ctx.hours[u.hora]) then
      return nil
    end
    if u.hora == "Completorium" and (u.key == "domine_exaudi" or u.key == "dominus_vobiscum") then
      return nil
    end
    if u.key == "adjutorium_nostrum" then
      if not (recitativa) then
        return nil
      end
      local adj_gabc, adj_err = psalmodia.adjutoriumGabc(u.text, tones)
      if not (adj_gabc) then
        log.warn("breviarium cantus: Adjutorium nostrum laissé en texte : " .. tostring(tostring(adj_err)))
        return nil
      end
      return labeled(u, psalmodia.withoutInitial(adj_gabc))
    end
    if u.section == "Antiphona finalis B.M.V." and (u.genre == "versicle" or u.genre == "versicle_response") then
      return nil
    end
    if u.genre == "psalm_versus" or u.genre == "canticle_versus" or u.genre == "gloria" then
      local tone = getTone(u)
      if not (tone) then
        return nil
      end
      if u.genre == "psalm_versus" and u.verse_index == 2 and intone_next then
        intone_next = false
        local opts = {
          intone = true,
          difference = tone.difference,
          euouae = tone.antiphon_gabc
        }
        return noted(u, tones.psalm_verse(songText(u.text, true), tone.name, opts))
      end
      if u.genre == "gloria" or u.verse_index ~= 1 then
        return pointed(u, tone)
      end
      local opening = nil
      if u.genre == "psalm_versus" then
        opening = psalmodia.psalmOpening(u.antiphon, songText(u.text, true), {
          paschal = ctx.conditions and ctx.conditions.tempus_paschale
        })
        if opening and opening.skip then
          intone_next = true
          return ""
        end
        intone_next = false
      end
      local opts = {
        intone = not (opening and opening.intone == false),
        difference = tone.difference,
        euouae = tone.antiphon_gabc,
        solemn = psalmodia.solemnCanticle(u.section, u.rank_name)
      }
      local text = opening and opening.text or songText(u.text, true)
      local gabc = tones.psalm_verse(text, tone.name, opts)
      if gabc and opening and opening.cut then
        gabc = psalmodia.cutFirstMember(gabc, opening.cut)
      end
      return noted(u, gabc)
    end
    if u.genre == "lectio_brevis" then
      if not (recitativa) then
        return nil
      end
      local gabc, lesson_err = psalmodia.lessonGabc(u.text, tones)
      if not (gabc) then
        log.warn("breviarium cantus: leçon brève laissée en texte : " .. tostring(tostring(lesson_err)))
        return nil
      end
      return noted(u, gabc)
    end
    if u.genre == "capitulum" then
      if not (recitativa) then
        return nil
      end
      local gabc, cap_err = psalmodia.capitulumGabc(u.text, tones)
      if not (gabc) then
        log.warn("breviarium cantus: capitule laissé en texte : " .. tostring(tostring(cap_err)))
        return nil
      end
      return noted(u, gabc)
    end
    if u.genre == "versicle" then
      local id = psalmodia.versicleId(u.text, ctx.conditions)
      if id then
        local hit = getById(id)
        if not (hit) then
          return nil
        end
        return labeled(u, psalmodia.withoutInitial(psalmodia.completeCustodi(hit.gabc)))
      end
    end
    if u.genre == "versicle" or u.genre == "versicle_response" or u.key == "domine_exaudi" then
      if not (recitativa) then
        return nil
      end
      local versicle_ctx = {
        rank = u.rank_name,
        day_name = u.day_name
      }
      local kind = psalmodia.versicleTone(u, versicle_ctx)
      if kind and tones.versicle then
        local gabc, err = nil, nil
        if kind == "solemnis" then
          gabc, err = tones.versicle(psalmodia.solemnVersicle(u, versicle_ctx), "solemnis")
          if not (gabc) then
            gabc, err = tones.versicle(songText(u.text, true), "festivus")
          end
        else
          gabc, err = tones.versicle(songText(u.text, true), kind)
        end
        if not (gabc) then
          log.warn("breviarium cantus: versicule laissé en texte (" .. tostring(u.hora) .. " " .. tostring(u.genre) .. ") : " .. tostring(tostring(err)))
          return nil
        end
        return labeled(u, psalmodia.withoutInitial(gabc))
      end
      local gabc = tones.psalm_verse(songText(u.text, true), "in_dir", {
        intone = false
      })
      return labeled(u, psalmodia.withoutInitial(gabc))
    end
    local gabc = psalmodia.fixed(u.key, tones)
    if gabc and u.cut_fidelium then
      gabc = psalmodia.cutFidelium(gabc)
    end
    if gabc and u.incipit_ending and type(db.lookup_incipit) == "function" then
      local entry = tones.FIXED and tones.FIXED[u.key]
      local seg = entry and db:lookup_incipit(entry.id, u.incipit_ending)
      gabc = seg and seg.gabc
      if not (gabc) then
        local variant_err
        gabc, variant_err = tones.fixed(u.key, {
          ending = u.incipit_ending
        })
        if not (gabc) then
          log.warn("breviarium cantus: fin d'Incipit non gravable (" .. tostring(u.hora) .. " " .. tostring(u.key) .. " " .. tostring(u.incipit_ending) .. ") : " .. tostring(tostring(variant_err)))
        end
      end
    end
    if not (gabc) then
      local id = psalmodia.idOf(u.key)
      local hit = id and getById(id)
      if not (hit) then
        return nil
      end
      return labeled(u, psalmodia.withoutInitial(hit.gabc))
    end
    return labeled(u, gabc)
  end
  return function(u)
    local value
    ok, value = xpcall((function()
      return chantUnit(u)
    end), function(e)
      return debug.traceback(tostring(e), 2)
    end)
    if not (ok) then
      log.warn("breviarium cantus: verset laissé en texte (" .. tostring(u.hora) .. " " .. tostring(u.genre) .. ") : " .. tostring(value))
      return nil
    end
    return value
  end
end
cantus_support.makeInvitatoriumChant = function(ctx, files_dir, files_name)
  local log = logger
  local ok, lookup = pcall(require, "gabc_lookup")
  if not (ok and lookup) then
    log.warn("breviarium cantus: recherche gabc absente : " .. tostring(tostring(lookup)))
    return function()
      return nil
    end
  end
  local handle = profil.start("sqlite", "open invitatorium")
  local db = ctx.lookup_db
  if not (db) then
    local err
    db, err = lookup.open(ctx.base)
    if handle then
      profil.stop(handle, db and "ok" or tostring(err))
    end
  end
  if not (db) then
    log.warn("breviarium cantus: base cantus illisible : " .. tostring(tostring(err)))
    return function()
      return nil
    end
  end
  if not (type(db.list_invitatorium_tones) == "function" and type(db.lookup_invitatorium) == "function" and type(db.lookup_invitatorium_reprise) == "function") then
    return function()
      return nil
    end
  end
  local ant_cache = { }
  local tone_cache = { }
  local reprise_cache = { }
  local render_cache = { }
  local segments_cache = { }
  local segmentsOf
  segmentsOf = function(chant_id)
    local id = tonumber(chant_id)
    if not (id) then
      return nil
    end
    if segments_cache[id] ~= nil then
      return segments_cache[id]
    end
    local segs = db:lookup_invitatorium(id)
    segments_cache[id] = segs or false
    return segs or false
  end
  local getAntiphon
  getAntiphon = function(text)
    local key = tostring(text or "")
    if ant_cache[key] ~= nil then
      return ant_cache[key]
    end
    local hit = db:lookup(key, "invitatorium", ctx.prefs, ctx.conditions)
    if not (hit) then
      hit = db:lookup(key, "antiphona", ctx.prefs, ctx.conditions)
    end
    if not (hit) then
      hit = db:lookup(key, nil, ctx.prefs, ctx.conditions)
    end
    ant_cache[key] = hit or false
    return hit or false
  end
  local validTone
  validTone = function(segs)
    if not (segs and #segs == 6) then
      return false
    end
    for i, seg in ipairs(segs) do
      if not (seg.idx == i - 1 and seg.gabc) then
        return false
      end
      if not (seg.kind == (i < 6 and "versus" or "gloria")) then
        return false
      end
    end
    return true
  end
  local getTone
  getTone = function(u)
    local key = tostring(u.antiphon or "") .. "\0" .. tostring(u.psalm_text or "")
    if tone_cache[key] ~= nil then
      return tone_cache[key]
    end
    local ant = getAntiphon(u.antiphon)
    if not (ant) then
      tone_cache[key] = false
      return false
    end
    local tones_api = loadTones()
    local resolveIndication
    resolveIndication = function(gabc)
      if not (tones_api and type(tones_api.indication_of) == "function") then
        return nil
      end
      if not (type(db.lookup_invitatorium_indication) == "function") then
        return nil
      end
      local code = tones_api.indication_of(gabc)
      return code and db:lookup_invitatorium_indication(code)
    end
    local indication = resolveIndication(ant.gabc)
    local hint = invitatorium.toneHint(ant.gabc, ant.mode)
    local tones = nil
    if not (indication or not (hint and hint.mode)) then
      tones = db:list_invitatorium_tones(hint.mode, {
        prefs = ctx.prefs
      })
    end
    local amorce = invitatorium.incipitOf(ant.gabc)
    local matches = nil
    if amorce then
      matches = function(candidate)
        local segs = segmentsOf(candidate.chant_id)
        if not (segs and segs[1] and segs[1].gabc) then
          return false
        end
        return invitatorium.incipitMatches(amorce, segs[1].gabc)
      end
    end
    local tone = invitatorium.chooseTone(tones, hint, ant.version, ctx.prefs, indication, matches)
    if not (tone) then
      if amorce then
        local candidates
        do
          local _accum_0 = { }
          local _len_0 = 1
          local _list_1 = (tones or { })
          for _index_0 = 1, #_list_1 do
            local t = _list_1[_index_0]
            _accum_0[_len_0] = tostring(t.chant_id)
            _len_0 = _len_0 + 1
          end
          candidates = _accum_0
        end
        if indication then
          table.insert(candidates, 1, tostring(indication.chant_id))
        end
        log.warn("breviarium cantus: amorce d'invitatoire sans ton correspondant pour « " .. tostring(u.antiphon) .. " » (amorce " .. tostring(invitatorium.incipitText(amorce)) .. " ; candidats " .. tostring(table.concat(candidates, ", ")) .. ") : texte laissé")
      else
        log.warn("breviarium cantus: ton d'invitatoire indéterminé pour « " .. tostring(u.antiphon) .. " » (" .. tostring(tostring(hint and hint.mode or "—")) .. ") : texte laissé")
      end
      tone_cache[key] = false
      return false
    end
    local segs = segmentsOf(tone.chant_id)
    if not (validTone(segs)) then
      log.warn("breviarium cantus: ton d'invitatoire " .. tostring(tone.chant_id) .. " sans segments complets : texte laissé")
      tone_cache[key] = false
      return false
    end
    tone_cache[key] = {
      tone = tone,
      segs = segs
    }
    return tone_cache[key]
  end
  local getReprise
  getReprise = function(u, ant)
    local key = "rep:" .. tostring(ant.id)
    if reprise_cache[key] ~= nil then
      return reprise_cache[key]
    end
    local text = invitatorium.partialText(u.antiphon)
    local rep = text ~= "" and db:lookup_invitatorium_reprise(text, {
      chant_id = tonumber(ant.id)
    })
    reprise_cache[key] = rep or {
      gabc = invitatorium.firstPhrase(ant.gabc),
      fallback = true
    }
    return reprise_cache[key]
  end
  local referenceOf
  referenceOf = function(u, kind)
    if kind == "echo_full" then
      return invitatorium.firstWord(u.antiphon)
    elseif kind == "echo_partial" then
      return invitatorium.firstWord(invitatorium.partialText(u.antiphon))
    else
      return invitatorium.firstWord(invitatorium.stripMarks(u.text))
    end
  end
  local renderSegment
  renderSegment = function(u, source_id, gabc, idx, reference)
    if not (gabc) then
      return nil
    end
    local key = tostring(source_id) .. ":" .. tostring(idx) .. ":" .. tostring(reference or "")
    if render_cache[key] ~= nil then
      return render_cache[key]
    end
    local value = renderUnit(log, ctx, files_dir, files_name, {
      gabc = invitatorium.withoutInitial(gabc, reference)
    }, u)
    render_cache[key] = value or false
    return value or nil
  end
  local chantUnit
  chantUnit = function(u)
    if not (ctx.hours[u.hora]) then
      return nil
    end
    local ant = getAntiphon(u.antiphon)
    if not (ant) then
      return nil
    end
    local picked = getTone(u)
    if not (picked) then
      return nil
    end
    if u.kind == "echo_full" then
      return renderSegment(u, "ant:" .. tostring(tostring(ant.id)), invitatorium.firstPhrase(ant.gabc), "ant-pleine", referenceOf(u, u.kind))
    end
    if u.kind == "echo_partial" then
      local rep = getReprise(u, ant)
      return renderSegment(u, "rep:" .. tostring(tostring(ant.id)), rep.gabc, "ant-partielle", referenceOf(u, u.kind))
    end
    local idx = (u.kind == "gloria") and 6 or (u.verse_index or 0)
    local seg = picked.segs[idx]
    if not (seg) then
      return nil
    end
    return renderSegment(u, "ton:" .. tostring(tostring(picked.tone.chant_id)), seg.gabc, "ton-" .. tostring(idx), referenceOf(u, u.kind))
  end
  return function(u)
    local value
    ok, value = xpcall((function()
      return chantUnit(u)
    end), function(e)
      return debug.traceback(tostring(e), 2)
    end)
    if not (ok) then
      log.warn("breviarium cantus: invitatoire laissé en texte (" .. tostring(u.hora) .. " " .. tostring(u.kind) .. ") : " .. tostring(value))
      return nil
    end
    return value
  end
end
return cantus_support
