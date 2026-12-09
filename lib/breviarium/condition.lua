local date = require("breviarium.date")
local trim, collapseSpaces
do
  local _obj_0 = require("breviarium.fileutil")
  trim, collapseSpaces = _obj_0.trim, _obj_0.collapseSpaces
end
local condition = { }
local vespOrComp
vespOrComp = function(hora)
  return hora and (hora:find("Vespera") or hora:find("Completorium")) and true or false
end
condition.getTempusId = function(ctx)
  local code = (ctx.dayname and ctx.dayname[1]) or ctx.dayname0 or ""
  local vc = vespOrComp(ctx.hora)
  local version = ctx.version or ""
  if code:match("^Adv") then
    return "Adventus"
  end
  if code:match("^Nat") then
    return (ctx.month == 1 and (ctx.day >= 6 or (ctx.day == 5 and vc))) and "Epiphaniæ" or "Nativitatis"
  end
  if code:match("^Epi") then
    if ctx.month == 1 and ctx.day <= 13 then
      return "Epiphaniæ"
    end
    if ctx.month == 1 or (ctx.month == 2 and (ctx.day == 1 or (ctx.day == 2 and not vc))) then
      return "post Epiphaniam post partum"
    end
    if ctx.month == 2 then
      return "post Epiphaniam"
    end
    return "post Pentecosten"
  end
  local n = code:match("^Quadp(%d)")
  if n and (tonumber(n) < 3 or ctx.dayofweek < 3) then
    return (ctx.month == 1 or (ctx.month == 2 and (ctx.day == 1 or (ctx.day == 2 and not vc)))) and "Septuagesimæ post partum" or "Septuagesimæ"
  end
  n = code:match("^Quad(%d)")
  if n and tonumber(n) < 5 then
    return "Quadragesimæ"
  end
  if code:match("^Quad") then
    return "Passionis"
  end
  if code:match("^Pasc0") then
    return "Octava Paschæ"
  end
  n = code:match("^Pasc(%d)")
  if n and (tonumber(n) < 5 or (tonumber(n) == 5 and (ctx.dayofweek < 3 or (not vc and ctx.dayofweek == 3)))) then
    return "post Octavam Paschæ"
  end
  if code:match("^Pasc6%-5") or code:match("^Pasc6%-6") then
    return "post Octavam Ascensionis"
  end
  n = code:match("^Pasc(%d)")
  if n and tonumber(n) < 7 then
    return "Octava Ascensionis"
  end
  if code:match("^Pasc") then
    return "Octava Pentecostes"
  end
  if code:match("^Pent01") and ctx.dayofweek == 4 then
    return "Corpus Christi post Pentecosten"
  end
  n = code:match("^Pent0(%d)")
  if n and not (version:find("1955", 1, true) or version:find("196", 1, true)) then
    n = tonumber(n)
    local cond1 = n == 1 and ctx.dayofweek > 4 and not (ctx.dayofweek == 6 and vc)
    local cond2 = n == 2 and (ctx.dayofweek < 5 or (ctx.dayofweek == 6 and vc))
    if cond1 or cond2 then
      return "Octava Corpus Christi post Pentecosten"
    end
  end
  if code:match("^Pent02") and ctx.dayofweek == 5 and not version:find("1570") then
    return "SSmi Cordis post Pentecosten"
  end
  n = code:match("^Pent0(%d)")
  if n and version:find("Divino") then
    n = tonumber(n)
    local cond1 = n == 2 and ctx.dayofweek > 5 and not (ctx.dayofweek == 6 and vc)
    local cond2 = n == 3 and (ctx.dayofweek < 6 or (ctx.dayofweek == 6 and vc))
    if cond1 or cond2 then
      return "Octava SSmi Cordis post Pentecosten"
    end
  end
  return "post Pentecosten"
end
condition.getDaynameForCondition = function(ctx)
  local vc = vespOrComp(ctx.hora)
  local winner = ctx.winner or ""
  if ctx.month == 1 and (ctx.day == 6 or (ctx.day == 5 and vc)) then
    return "Epiphaniæ"
  end
  if ctx.month == 1 and (ctx.day == 13 or (ctx.day == 12 and vc)) then
    return "Baptismatis Domini"
  end
  if winner:find("Quad6%-4") then
    return "in Cœna Domini"
  end
  if winner:find("Quad6%-5") then
    return "in Parasceve"
  end
  if winner:find("Quad6%-6") then
    return "Sabbato Sancto"
  end
  if ctx.month == 11 then
    if ctx.day == 2 then
      return "Omnium Defunctorum"
    end
    if ctx.day == 3 and ctx.dayofweek == 1 then
      return "Omnium Defunctorum"
    end
    if ctx.day == 1 and date.dayOfWeek(11, 1, ctx.year) ~= 6 and vc then
      return "Omnium Defunctorum"
    end
    if ctx.day == 3 then
      return "Malachiae"
    end
    if ctx.day == 4 then
      return "Caroli"
    end
  end
  if ctx.month == 12 and ctx.day == 6 then
    return "Nicolai"
  end
  if ctx.month == 12 and ctx.day == 28 then
    return "Nat28"
  end
  if ctx.month == 12 and ctx.day == 29 then
    return "Nat29"
  end
  local d1 = ctx.dayname and ctx.dayname[2]
  local d2 = ctx.dayname and ctx.dayname[3]
  if (d1 and d1:lower():find("doctor")) or (d2 and d2:lower():find("doctor")) then
    return "doctorum"
  end
  return ""
end
local lowerFind
lowerFind = function(value, needle)
  return value and value:lower():find(needle, 1, true) and true or false
end
local SUBJECTS = {
  rubricis = function(ctx)
    return ctx.version
  end,
  rubrica = function(ctx)
    return ctx.version
  end,
  tempore = function(ctx)
    return condition.getTempusId(ctx)
  end,
  missa = function(ctx)
    return ctx.missanumber
  end,
  communi = function(ctx)
    return ctx.version
  end,
  die = function(ctx)
    return condition.getDaynameForCondition(ctx)
  end,
  feria = function(ctx)
    return (ctx.dayofweek or 0) + 1
  end,
  commune = function(ctx)
    return ctx.commune
  end,
  votiva = function(ctx)
    return ctx.votive
  end,
  officio = function(ctx)
    return ctx.dayname and ctx.dayname[2]
  end,
  ad = function(ctx)
    return ctx.missa and "missam" or ctx.hora
  end,
  mense = function(ctx)
    return ctx.month
  end,
  anno = function(ctx)
    return (ctx.year and date.leapyear(ctx.year)) and "bissextili" or "communi"
  end
}
local summorumPontificum
summorumPontificum = function(value)
  if value:find("194[2-9]%]") then
    return true
  end
  if value:find("1954") or value:find("1955") then
    return true
  end
  if value:find("196") then
    return true
  end
  return false
end
local PREDICATES = {
  tridentina = function(value)
    return value:find("Trident") and true or false
  end,
  monastica = function(value)
    return value:find("Monastic") and true or false
  end,
  innovata = function(value)
    return lowerFind(value, "2020 usa") or lowerFind(value, "newcal")
  end,
  innovatis = function(value)
    return lowerFind(value, "2020 usa") or lowerFind(value, "newcal")
  end,
  paschali = function(value)
    return lowerFind(value, "pasch") or lowerFind(value, "ascensionis") or lowerFind(value, "octava pentecostes")
  end,
  ["post septuagesimam"] = function(value)
    return lowerFind(value, "septua") or lowerFind(value, "quadra") or lowerFind(value, "passio")
  end,
  prima = function(value)
    return tonumber(value) == 1
  end,
  secunda = function(value)
    return tonumber(value) == 2
  end,
  tertia = function(value)
    return tonumber(value) == 3
  end,
  longior = function(value)
    return tonumber(value) == 1
  end,
  brevior = function(value)
    return tonumber(value) == 2
  end,
  ["summorum pontificum"] = function(value)
    return summorumPontificum(tostring(value))
  end,
  feriali = function(value)
    return lowerFind(value, "feria") or lowerFind(value, "vigilia")
  end
}
local splitOnWords
splitOnWords = function(str, words)
  local result = { }
  local pos = 1
  local len = #str
  while true do
    local best_start, best_end, best_word = nil, nil, nil
    for _index_0 = 1, #words do
      local w = words[_index_0]
      local search_from = pos
      while true do
        local s, e = str:find(w, search_from, true)
        if not (s) then
          break
        end
        local before_ok = s == 1 or not str:sub(s - 1, s - 1):match("%a")
        local after_ok = e == len or not str:sub(e + 1, e + 1):match("%a")
        if before_ok and after_ok then
          if not best_start or s < best_start then
            best_start, best_end, best_word = s, e, w
          end
          break
        end
        search_from = s + 1
      end
    end
    if not (best_start) then
      table.insert(result, str:sub(pos))
      break
    end
    table.insert(result, str:sub(pos, best_start - 1))
    table.insert(result, best_word)
    pos = best_end + 1
  end
  return result
end
local evaluateClause
evaluateClause = function(text, ctx)
  text = collapseSpaces(trim(text))
  if text == "" then
    return true
  end
  local space = text:find(" ")
  local subject, predicate = nil, nil
  if space then
    subject, predicate = text:sub(1, space - 1), text:sub(space + 1)
  else
    subject, predicate = nil, text
  end
  if subject and not SUBJECTS[subject:lower()] then
    predicate = subject .. " " .. predicate
    subject = nil
  end
  subject = subject or "tempore"
  local subject_fn = SUBJECTS[subject:lower()]
  if not (subject_fn) then
    return false
  end
  local predicate_fn = PREDICATES[predicate:lower()]
  if not (predicate_fn) then
    local needle = (predicate or ""):lower()
    predicate_fn = function(value)
      return needle == "" or lowerFind(tostring(value), needle)
    end
  end
  local value = subject_fn(ctx)
  return predicate_fn(value) and true or false
end
condition.vero = function(cond, ctx)
  cond = collapseSpaces(trim((cond or "")))
  if cond == "" then
    return true
  end
  local _list_0 = splitOnWords(cond, {
    "aut"
  })
  for _index_0 = 1, #_list_0 do
    local _continue_0 = false
    repeat
      local aut_clause = _list_0[_index_0]
      if aut_clause == "aut" then
        _continue_0 = true
        break
      end
      local negation = false
      local ok = true
      local _list_1 = splitOnWords(aut_clause, {
        "et",
        "nisi"
      })
      for _index_1 = 1, #_list_1 do
        local _continue_1 = false
        repeat
          local part = _list_1[_index_1]
          if part == "nisi" then
            negation = true
            _continue_1 = true
            break
          end
          if part == "et" then
            _continue_1 = true
            break
          end
          local result = evaluateClause(part, ctx)
          if not (result ~= negation) then
            ok = false
            break
          end
          _continue_1 = true
        until true
        if not _continue_1 then
          break
        end
      end
      if ok then
        return true
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return false
end
return condition