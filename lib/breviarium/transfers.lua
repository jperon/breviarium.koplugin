local date = require("breviarium.date")
local directorium = require("breviarium.directorium")
local office = require("breviarium.office")
local occurrence = require("breviarium.occurrence")
local transfers = { }
local LETTERS = {
  "a",
  "b",
  "c",
  "d",
  "e",
  "f",
  "g"
}
local rankLimits
rankLimits = function(version)
  local lower = version:lower()
  if lower:find("1570", 1, true) or lower:find("1617", 1, true) then
    return 2.2, 2.2
  elseif lower:find("1888", 1, true) or lower:find("1906", 1, true) then
    return 4, 2.2
  elseif lower:find("196", 1, true) then
    return 6, 5
  else
    return 5, 5
  end
end
local yearKey
yearKey = function(year)
  local easter_day, easter_month = date.getEaster(year)
  local easter_num = easter_month * 100 + easter_day
  local letter = (easter_num - 319 + (easter_month == 4 and 1 or 0)) % 7
  return letter, easter_num
end
local prefixTemporaEntry
prefixTemporaEntry = function(entry, version)
  local rest = entry:gsub("Tempora/", "", 1)
  return office.subdirname("Tempora", version) .. rest
end
local kalendarEntries
kalendarEntries = function(raw, version)
  local entries = { }
  for entry in raw:gmatch("[^~]+") do
    local _continue_0 = false
    repeat
      if entry == "XXXXX" then
        _continue_0 = true
        break
      end
      if entry:lower():find("tempora", 1, true) then
        entry = prefixTemporaEntry(entry, version)
      end
      table.insert(entries, entry)
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return entries
end
local bareSancti
bareSancti = function(path)
  return path:gsub("SanctiM?/", "", 1)
end
local excludedRankName
excludedRankName = function(name)
  local lower = (name or ""):lower()
  if lower:find("dominica", 1, true) then
    return true
  end
  if lower:find("sabbato", 1, true) then
    return true
  end
  local pos = lower:find("in")
  return pos ~= nil and lower:find("octava", pos, true) ~= nil
end
local filterBySundayLetter
filterBySundayLetter = function(value, sday, year)
  local s, e, litdom = value:find("::([a-g])")
  if not (s) then
    return value
  end
  value = value:sub(1, s - 1) .. value:sub(e + 1)
  local letter, _ = yearKey(year)
  local early = sday:match("^01") or sday:match("^02%-[01]") or sday:match("^02%-2[01239]")
  local letter_index
  if date.leapyear(year) and early then
    letter_index = (letter + 1) % 7
  else
    letter_index = letter
  end
  if litdom:find(LETTERS[letter_index + 1], 1, true) then
    return value
  else
    return ""
  end
end
local tridentInfraOctavam
tridentInfraOctavam = function(winner)
  local lower = (winner.wrank0 or ""):lower()
  local feria = lower:find("feria", 1, true) or lower:find("sabbato", 1, true)
  return feria ~= nil and lower:find("infra octavam corporis", feria, true) ~= nil
end
local computeYear
computeYear = function(latin, version, year)
  local ranklimit, ranklimit2 = rankLimits(version)
  local is_trident = version:lower():find("trident", 1, true) ~= nil
  local is_1960 = version:lower():find("1960", 1, true) ~= nil
  local queues = {
    dpx1 = { },
    dpx2 = { },
    dxm = { },
    dpx = { },
    sdx = { }
  }
  local queueOrder = {
    "dpx1",
    "dpx2",
    "dxm",
    "dpx",
    "sdx"
  }
  local queuedRanks = { }
  local lines = { }
  local table_ = { }
  local record
  record = function(key, value)
    local line = key .. "=" .. value
    table.insert(lines, line)
    table_[key] = value
  end
  local last = date.leapyear(year) and 366 or 365
  for cday = 1, last do
    local _continue_0 = false
    repeat
      local day, month, _ = date.ydaysToDate(cday, year)
      local sday = date.getSday(month, day, year)
      local weekname = date.getWeek(day, month, year, false, false)
      local dayofweek = date.dayOfWeek(day, month, year)
      local ctx = {
        version = version,
        day = day,
        month = month,
        year = year,
        dayofweek = dayofweek,
        hora = "",
        missa = false,
        dayname = {
          weekname,
          "",
          ""
        }
      }
      local transfertemp = directorium.getFromDirectorium("tempora", version, sday)
      transfertemp = transfertemp:gsub(";;.*", "")
      transfertemp = filterBySundayLetter(transfertemp, sday, year)
      local raw = transfertemp ~= "" and transfertemp or directorium.getFromDirectorium("kalendar", version, sday)
      local commemoentries = kalendarEntries(raw, version)
      local kal_full = office.subdirname("Sancti", version) .. (table.remove(commemoentries, 1) or "")
      local kalsname, kalRank = occurrence.readSanctoralRank(latin, kal_full, ctx)
      local kal_rank_num = kalRank and tonumber(kalRank[3]) or 0
      local kal_rank_name = kalRank and kalRank[1] or ""
      local kal_bare = bareSancti(kal_full)
      local pending = false
      for _index_0 = 1, #queueOrder do
        local name = queueOrder[_index_0]
        if #queues[name] > 0 then
          pending = true
        end
      end
      if not (pending or kal_rank_num >= ranklimit) then
        _continue_0 = true
        break
      end
      local winner = occurrence.winnerForDay(latin, version, day, month, year, "")
      if not (winner) then
        error("no winner for " .. tostring(year) .. "-" .. tostring(month) .. "-" .. tostring(day))
      end
      local winner_path = winner.winner or ""
      local winner_rank = winner.rank or 0
      if winner_path ~= (kalsname or "") and kal_rank_num >= ranklimit and not excludedRankName(kal_rank_name) then
        queuedRanks[kal_bare] = kal_rank_num
        if kal_rank_num >= 6 or kal_bare == "03-25" then
          if kal_bare == "03-25" then
            table.insert(queues.dpx1, 1, kal_bare)
          else
            table.insert(queues.dpx1, kal_bare)
          end
        elseif kal_rank_num >= 5 then
          table.insert(queues.dpx2, kal_bare)
        elseif kal_rank_num >= 4 and not version:lower():find("1570", 1, true) then
          table.insert(queues.dxm, kal_bare)
        elseif kal_rank_num >= 3 then
          table.insert(queues.dpx, kal_bare)
        else
          table.insert(queues.sdx, kal_bare)
        end
        if #commemoentries > 0 then
          record(sday, table.concat(commemoentries, "~"))
        end
      elseif winner_rank < ranklimit2 or ((is_trident and tridentInfraOctavam(winner)) and (#queues.dpx1 > 0 or #queues.dpx2 > 0)) then
        local transfer = nil
        for _index_0 = 1, #queueOrder do
          local name = queueOrder[_index_0]
          if #queues[name] > 0 then
            transfer = table.remove(queues[name], 1)
            break
          end
        end
        if transfer then
          local value = transfer
          local transfer_rank = queuedRanks[transfer] or 0
          if kal_bare ~= "" and not (is_1960 and transfer_rank >= 6 and kal_rank_num < 6) then
            value = value .. ("~" .. kal_bare)
          end
          if #commemoentries > 0 then
            value = value .. ("~" .. table.concat(commemoentries, "~"))
          end
          record(sday, value)
        end
      else
        for _index_0 = 1, #queueOrder do
          local name = queueOrder[_index_0]
          if #queues[name] > 0 then
            if winner_path:find(queues[name][1], 1, true) then
              table.remove(queues[name], 1)
            end
            break
          end
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return {
    lines = lines,
    table = table_
  }
end
transfers.computeYear = function(latin, version, year)
  local previous = directorium.ignore_transfers
  directorium.ignore_transfers = true
  local ok, result = pcall(computeYear, latin, version, year)
  directorium.ignore_transfers = previous
  if not (ok) then
    error(result)
  end
  return result
end
return transfers