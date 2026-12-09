local date = require("breviarium.date")
local splitAll, splitTwo, splitFirst
do
  local _obj_0 = require("breviarium.fileutil")
  splitAll, splitTwo, splitFirst = _obj_0.splitAll, _obj_0.splitTwo, _obj_0.splitFirst
end
local directorium = { }
directorium.tabulae = nil
directorium.data = nil
directorium.latin = nil
directorium.kalendar_cache = { }
directorium.tempora_cache = { }
directorium.transfer_cache = { }
directorium.computed_transfer_cache = { }
directorium.ignore_transfers = false
directorium.use_computed_transfers = true
directorium.setStore = function(store, latinStore)
  directorium.tabulae = store
  directorium.latin = latinStore
  directorium.data = nil
  directorium.kalendar_cache = { }
  directorium.tempora_cache = { }
  directorium.transfer_cache = { }
  directorium.computed_transfer_cache = { }
end
local is1960TransferVersion
is1960TransferVersion = function(version)
  local entry = directorium.data and directorium.data[version]
  return entry ~= nil and entry.transfer == "1960" and version:match("^Rubrics 1960") ~= nil
end
local computedTransferTable
computedTransferTable = function(version, year)
  if not (directorium.latin) then
    return nil
  end
  local key = version .. ":" .. tostring(year)
  local cached = directorium.computed_transfer_cache[key]
  if cached then
    return cached
  end
  local transfers = require("breviarium.transfers")
  local result = transfers.computeYear(directorium.latin, version, year)
  directorium.computed_transfer_cache[key] = result.table
  return result.table
end
local splitSemi
splitSemi = function(line)
  local s, e = line:find("%s*;;%s*")
  if not (s) then
    return line, nil
  end
  return line:sub(1, s - 1), line:sub(e + 1)
end
local loadData
loadData = function()
  if directorium.data then
    return 
  end
  local lines = directorium.tabulae:read("data.txt")
  if #lines == 0 then
    error("Can't open Tabulae/data.txt")
  end
  table.remove(lines, 1)
  directorium.data = { }
  for _index_0 = 1, #lines do
    local _continue_0 = false
    repeat
      local line = lines[_index_0]
      local fields = splitAll(line, ",")
      local version = fields[1]
      if not (version) then
        _continue_0 = true
        break
      end
      directorium.data[version] = {
        kalendar = fields[2],
        transfer = fields[3],
        stransfer = fields[4],
        base = fields[5],
        tbase = fields[6]
      }
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
end
local loadKalendar
loadKalendar = function(version)
  loadData()
  local entry = directorium.data[version]
  if not (entry) then
    error("Can't load kalendar for unknown version " .. tostring(version))
  end
  local filename = "Kalendaria/" .. entry.kalendar .. ".txt"
  local lines = directorium.tabulae:read(filename)
  if #lines == 0 then
    error("Can't open kalendar " .. tostring(filename) .. " for version " .. tostring(version))
  end
  local table_ = { }
  for _index_0 = 1, #lines do
    local _continue_0 = false
    repeat
      local line = lines[_index_0]
      if not (line:find("=")) then
        _continue_0 = true
        break
      end
      local day, file = splitTwo(line, "=")
      table_[day] = file
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  directorium.kalendar_cache[version] = table_
end
local matchesTransferRegexp
matchesTransferRegexp = function(line, alt4)
  local _list_0 = {
    "",
    "Hy",
    "seant"
  }
  for _index_0 = 1, #_list_0 do
    local _continue_0 = false
    repeat
      local prefix = _list_0[_index_0]
      local rest = line
      if prefix ~= "" then
        if not (line:sub(1, #prefix) == prefix) then
          _continue_0 = true
          break
        end
        rest = line:sub(#prefix + 1)
      end
      if rest:match("^01") then
        return true
      end
      if rest:match("^02%-0") then
        return true
      end
      if rest:match("^02%-1") then
        return true
      end
      if rest:match("^02%-2[01239]") then
        return true
      end
      if rest:match("^dirge1") then
        return true
      end
      if alt4 then
        if rest:find("=01") then
          return true
        end
        if rest:find("=02%-0") then
          return true
        end
        if rest:find("=02%-1") then
          return true
        end
        if rest:find("=02%-2[0123]") then
          return true
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return false
end
local loadTransferFile
loadTransferFile = function(name, filter, type_)
  local lines = directorium.tabulae:read(type_ .. "/" .. name .. ".txt")
  if filter == 0 then
    return lines
  end
  local result = { }
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    local keep
    if filter == 2 then
      keep = matchesTransferRegexp(line, false)
    else
      keep = not matchesTransferRegexp(line, true)
    end
    if keep then
      table.insert(result, line)
    end
  end
  return result
end
local loadTempora
loadTempora = function(version)
  loadData()
  local entry = directorium.data[version]
  if not (entry) then
    error("Can't load tempora for unknown version " .. tostring(version))
  end
  local tag_pattern = entry.transfer
  local lines = loadTransferFile("Generale", 0, "Tempora")
  local table_ = { }
  for _index_0 = 1, #lines do
    local _continue_0 = false
    repeat
      local line = lines[_index_0]
      if not (line:find("=")) then
        _continue_0 = true
        break
      end
      local line_part, ver_part = splitSemi(line)
      local applies = (not ver_part) or ver_part == "" or (tag_pattern and ver_part:find(tag_pattern, 1, true))
      if applies then
        local key, val = splitTwo(line_part, "=")
        if val then
          table_[key] = val
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  directorium.tempora_cache[version] = table_
end
local LETTERS = {
  "a",
  "b",
  "c",
  "d",
  "e",
  "f",
  "g"
}
local loadTransfer
loadTransfer = function(version, year, type_)
  if directorium.ignore_transfers then
    return { }
  end
  loadData()
  local entry = directorium.data[version]
  if not (entry) then
    error("Can't load " .. tostring(type_:lower()) .. " for unknown version " .. tostring(version))
  end
  local computed = type_ == "Transfer" and directorium.use_computed_transfers and directorium.latin ~= nil and is1960TransferVersion(version)
  local cache_key = type_:lower() .. ":" .. version .. ":" .. tostring(year) .. (computed and ":computed" or "")
  if directorium.transfer_cache[cache_key] then
    return directorium.transfer_cache[cache_key]
  end
  local is_leap = date.leapyear(year)
  local easter_day, easter_month = date.getEaster(year)
  local easter_num = easter_month * 100 + easter_day
  local letter = (easter_num - 319 + (easter_month == 4 and 1 or 0)) % 7
  local lines = { }
  local filter = is_leap and 1 or 0
  local _list_0 = loadTransferFile(LETTERS[letter + 1], filter, type_)
  for _index_0 = 1, #_list_0 do
    local l = _list_0[_index_0]
    table.insert(lines, l)
  end
  local _list_1 = loadTransferFile(tostring(easter_num), filter, type_)
  for _index_0 = 1, #_list_1 do
    local l = _list_1[_index_0]
    table.insert(lines, l)
  end
  if is_leap then
    easter_num = easter_num + 1
    if easter_num == 332 then
      easter_num = 401
    end
    local alt_letter = LETTERS[((letter + 1) % 7) + 1]
    local _list_2 = loadTransferFile(alt_letter, 2, type_)
    for _index_0 = 1, #_list_2 do
      local l = _list_2[_index_0]
      table.insert(lines, l)
    end
    local _list_3 = loadTransferFile(tostring(easter_num), 2, type_)
    for _index_0 = 1, #_list_3 do
      local l = _list_3[_index_0]
      table.insert(lines, l)
    end
  end
  local tag_pattern = entry[type_:lower()]
  local table_ = { }
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    local line_part, ver_part = splitSemi(line)
    local applies = (not ver_part) or ver_part == "" or (tag_pattern and ver_part:find(tag_pattern, 1, true))
    if applies then
      local key, val = splitFirst(line_part, "=")
      if val then
        table_[key] = val
      end
    end
  end
  if computed then
    local computed_table = computedTransferTable(version, year)
    if computed_table then
      for key, value in pairs(computed_table) do
        table_[key] = value
      end
    end
  end
  directorium.transfer_cache[cache_key] = table_
  return table_
end
directorium.transferTable = function(version, year, type_)
  if type_ == nil then
    type_ = "Transfer"
  end
  return loadTransfer(version, year, type_)
end
directorium.getFromDirectorium = function(subject, version, key, year)
  loadData()
  local table_ = nil
  if subject == "kalendar" then
    if not (directorium.kalendar_cache[version]) then
      loadKalendar(version)
    end
    table_ = directorium.kalendar_cache[version]
  elseif subject == "tempora" then
    if not (directorium.tempora_cache[version]) then
      loadTempora(version)
    end
    table_ = directorium.tempora_cache[version]
  elseif subject == "transfer" then
    table_ = loadTransfer(version, year, "Transfer")
  elseif subject == "stransfer" then
    table_ = loadTransfer(version, year, "Stransfer")
  else
    error("Unsupported directorium subject: " .. tostring(subject))
  end
  local value = table_[key]
  if value and value ~= "" then
    return value
  end
  local entry = directorium.data[version]
  local base_field = subject == "kalendar" and "base" or "tbase"
  local base = entry and entry[base_field]
  if base and base ~= "" then
    return directorium.getFromDirectorium(subject, base, key, year)
  end
  return ""
end
local SANCTI_PREFIXES = {
  "SanctiCist/",
  "SanctiOP/",
  "SanctiM/",
  "Sancti/"
}
local endsWithV
endsWithV = function(val)
  local trimmed = val:gsub("%s+$", "")
  return trimmed ~= "" and trimmed:lower():sub(-1) == "v"
end
directorium.transfered = function(str, year, version)
  if directorium.ignore_transfers then
    return ""
  end
  for _index_0 = 1, #SANCTI_PREFIXES do
    local prefix = SANCTI_PREFIXES[_index_0]
    if str:sub(1, #prefix) == prefix then
      str = str:sub(#prefix + 1)
      break
    end
  end
  if str == "" then
    return ""
  end
  local transfer_table = loadTransfer(version, year, "Transfer")
  if not (directorium.tempora_cache[version]) then
    loadTempora(version)
  end
  local tempora_table = directorium.tempora_cache[version]
  local lower_str = str:lower()
  for key, val in pairs(transfer_table) do
    local _continue_0 = false
    repeat
      if not (val and val ~= "") then
        _continue_0 = true
        break
      end
      local lower_key = key:lower()
      if lower_key:find("dirge", 1, true) or lower_key:find("hy", 1, true) then
        _continue_0 = true
        break
      end
      local lower_val = val:lower()
      if lower_val:find("tempora", 1, true) and not lower_val:find("epi1-0", 1, true) then
        _continue_0 = true
        break
      end
      local val_starts_with_key = val:sub(1, #key) == key
      local matches = lower_str:find(lower_val, 1, true) or lower_val:find(lower_str, 1, true)
      if (not val_starts_with_key) and matches and not endsWithV(val) then
        return key
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  for key, val in pairs(tempora_table) do
    local _continue_0 = false
    repeat
      if key:lower():find("dirge", 1, true) then
        _continue_0 = true
        break
      end
      if not (val) then
        _continue_0 = true
        break
      end
      if val:lower():find(lower_str, 1, true) then
        local tval = transfer_table[key]
        if tval and tval ~= "" and not endsWithV(tval) then
          return key
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return ""
end
directorium.hymnMerge = function(day, month, year, version)
  local sday = date.getSday(month, day, year)
  return directorium.getFromDirectorium("transfer", version, "Hy" .. tostring(sday), year) == "1"
end
directorium.dirge = function(hora, day, month, year, version)
  if not (hora:lower():find("laudes") or hora:lower():find("vespera")) then
    return false
  end
  local sday
  if hora:lower():find("laudes") then
    sday = date.getSday(month, day, year)
  else
    sday = date.nextDay(month, day, year)
  end
  local dirgeline = table.concat({
    directorium.getFromDirectorium("transfer", version, "dirge1", year),
    directorium.getFromDirectorium("transfer", version, "dirge2", year),
    directorium.getFromDirectorium("transfer", version, "dirge3", year)
  }, " ")
  return dirgeline:find(sday, 1, true) ~= nil
end
return directorium