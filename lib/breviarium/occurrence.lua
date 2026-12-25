local date = require("breviarium.date")
local directorium = require("breviarium.directorium")
local office = require("breviarium.office")
local setupstring = require("breviarium.setupstring")
local concurrence = require("breviarium.concurrence")
local rtrim, splitAll, splitFirst
do
  local _obj_0 = require("breviarium.fileutil")
  rtrim, splitAll, splitFirst = _obj_0.rtrim, _obj_0.splitAll, _obj_0.splitFirst
end
local occurrence = { }
occurrence.psalm_counter = 0
local containsAny
containsAny = function(lower_str, needles)
  for _index_0 = 1, #needles do
    local needle = needles[_index_0]
    if lower_str:find(needle, 1, true) then
      return true
    end
  end
  return false
end
local containsOrdered
containsOrdered = function(lower_str, first, second)
  local pos = lower_str:find(first, 1, true)
  return pos ~= nil and lower_str:find(second, pos, true) ~= nil
end
local monasticFixup
monasticFixup = function(str)
  local s, e = str:find("TemporaM", 1, true)
  if s then
    return str:sub(1, s - 1) .. "TemporaM" .. str:sub(e + 1)
  end
  s, e = str:find("Tempora", 1, true)
  if s then
    return str:sub(1, s - 1) .. "TemporaM" .. str:sub(e + 1)
  end
  return str
end
local addSanctiPrefix
addSanctiPrefix = function(entry, version)
  if not (entry and entry ~= "") then
    return entry
  end
  if not entry:lower():find("tempora", 1, true) then
    return office.subdirname("Sancti", version) .. entry
  elseif version:lower():find("monastic") then
    return monasticFixup(entry)
  else
    return entry
  end
end
occurrence.resolveFiles = function(day, month, year, version, weekname, dayofweek, latin)
  local sday = date.getSday(month, day, year)
  local transfertemp = directorium.getFromDirectorium("tempora", version, sday)
  transfertemp = addSanctiPrefix(transfertemp, version)
  local transfers_raw = directorium.getFromDirectorium("transfer", version, sday, year)
  local transfers
  do
    local _accum_0 = { }
    local _len_0 = 1
    for t in transfers_raw:gmatch("[^~]+") do
      _accum_0[_len_0] = addSanctiPrefix(t, version)
      _len_0 = _len_0 + 1
    end
    transfers = _accum_0
  end
  if transfers_raw == "" then
    transfers = { }
  end
  local transfer = nil
  if transfers[1] and transfers[1]:sub(-1) == "v" and not latin:exists(transfers[1] .. ".txt") then
    if not (date.leapyear(year) and transfers[1]:find("02%-23v")) then
      table.remove(transfers, 1)
    end
    transfer = nil
  else
    transfer = table.remove(transfers, 1)
  end
  local tday = office.subdirname("Tempora", version) .. weekname .. (weekname:lower():find("nat", 1, true) and "" or ("-" .. dayofweek))
  local tfile = directorium.getFromDirectorium("tempora", version, tday)
  if tfile == "" then
    tfile = tday
  end
  if transfertemp and transfertemp:lower():find("tempora", 1, true) and not (directorium.transfered(transfertemp, year, version) ~= "") then
    tfile = transfertemp
  elseif transfer and transfer:lower():find("tempora") then
    tfile = transfer
    transfer = table.remove(transfers, 1)
  elseif directorium.transfered(tfile, year, version) ~= "" then
    tfile = ""
  end
  if (version or ""):find("196", 1, true) and tfile:match("Quad5%-5$") then
    local feriaFile = tfile .. "Feria"
    if latin and latin:exists(feriaFile .. ".txt") then
      tfile = feriaFile
    end
  end
  local kalentries_raw = directorium.getFromDirectorium("kalendar", version, sday)
  local commemoentries
  do
    local _accum_0 = { }
    local _len_0 = 1
    for k in kalentries_raw:gmatch("[^~]+") do
      _accum_0[_len_0] = addSanctiPrefix(k, version)
      _len_0 = _len_0 + 1
    end
    commemoentries = _accum_0
  end
  local sfile = table.remove(commemoentries, 1) or ""
  if transfertemp and transfertemp:find("Sancti") and not (directorium.transfered(transfertemp, year, version) ~= "") then
    sfile = transfertemp
  elseif transfer and transfer:find("Sancti") then
    sfile = transfer
    commemoentries = transfers
  elseif sfile ~= "" and directorium.transfered(sfile, year, version) ~= "" then
    sfile = ""
  elseif transfer and transfer:lower():find("tempora", 1, true) and #transfers > 0 then
    for _index_0 = 1, #transfers do
      local tr = transfers[_index_0]
      table.insert(commemoentries, tr)
    end
  end
  if (day == 23 or day == 22) and month == 2 and date.leapyear(year) then
    if sfile and sfile:find("02%-23o") then
      sfile = ""
    elseif sfile and sfile:find("02%-23") then
      sfile = office.subdirname("Sancti", version) .. "02-23r"
    end
    local filtered = { }
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      if not (e:find("02%-23o")) then
        table.insert(filtered, e)
      end
    end
    commemoentries = filtered
  end
  return tfile, sfile, commemoentries
end
occurrence.decideSanctoralOffice = function(trank, srank, ctx)
  local version = ctx.version or ""
  local dayname0 = ctx.dayname0 or ""
  local festum_domini = ctx.festumDomini
  local missa = ctx.missa
  local tname0 = trank[1] or ""
  local trank2 = tonumber(trank[3]) or 0
  local sname0 = srank[1] or ""
  local srank1 = srank[2] or ""
  local srank2 = tonumber(srank[3]) or 0
  local lower_version = version:lower()
  local has_1955_or_196 = (version:find("1955", 1, true) ~= nil) or (version:find("196", 1, true) ~= nil)
  local has_monastic_divino = false
  local p1 = lower_version:find("monastic")
  if p1 then
    has_monastic_divino = lower_version:find("divino", p1) ~= nil
  end
  local is_19x_family = has_1955_or_196 or has_monastic_divino
  local is_196 = version:find("196", 1, true) ~= nil
  local lower_tname0 = tname0:lower()
  local sanctoraloffice = false
  if srank2 == 0 or (is_19x_family and srank2 <= 1.1) or lower_tname0:find("sanctæ mariæ sabbato", 1, true) then
    sanctoraloffice = false
  elseif srank2 > trank2 then
    sanctoraloffice = true
  elseif lower_tname0:find("dominica", 1, true) and not dayname0:find("Nat1") then
    if is_196 then
      if trank2 <= 5 and (srank2 >= 6 or (srank2 >= 5 and festum_domini)) then
        sanctoraloffice = true
      elseif sname0:find("Conceptione Immaculata") then
        sanctoraloffice = true
      else
        sanctoraloffice = false
      end
    elseif festum_domini and srank2 >= 2 and trank2 <= 5 then
      sanctoraloffice = true
      srank2 = 4.9 + srank2 / 100
    else
      sanctoraloffice = false
    end
  elseif missa and srank1 == "Vigilia" and tname0:find("Advent") and not (tname0:find("Quatuor") or tname0:find("Quattuor")) then
    sanctoraloffice = true
  else
    sanctoraloffice = false
  end
  return sanctoraloffice, srank2
end
local isFeriaThirdOrFourthAdvent
isFeriaThirdOrFourthAdvent = function(rank_text)
  local lower = rank_text:lower()
  local feria_pos = lower:find("feria")
  if not (feria_pos) then
    return false
  end
  return (lower:find("iii adv", feria_pos, true) or lower:find("iv adv", feria_pos, true)) ~= nil
end
local applyAdventFeriaTweak
applyAdventFeriaTweak = function(rank_text, version, day)
  if not (day > 16 and isFeriaThirdOrFourthAdvent(rank_text)) then
    return rank_text
  end
  if version:find("196") then
    return rank_text:gsub(";;2%.1", ";;4.9", 1)
  elseif version:lower():find("cist") then
    return rank_text:gsub(";;1%.15", ";;2.1", 1)
  else
    return rank_text
  end
end
local MAX_INCLUSION_DEPTH = 6
local resolveWholeFileInclusion
resolveWholeFileInclusion = function(latin, sections, ctx, depth)
  local incl = sections.__preamble and sections.__preamble:match("^%s*@([^\n:]+)")
  if not (incl and depth < MAX_INCLUSION_DEPTH) then
    return sections
  end
  local incl_resolved = office.checkLatinFile(latin, incl)
  if not (incl_resolved) then
    return sections
  end
  local incl_sections = setupstring.setupstring((latin:read(incl_resolved .. ".txt")), ctx)
  incl_sections = resolveWholeFileInclusion(latin, incl_sections, ctx, depth + 1)
  for k, v in pairs(incl_sections) do
    sections[k] = sections[k] or v
  end
  return sections
end
local isMonthdayEligible
isMonthdayEligible = function(resolvedPath)
  local name = resolvedPath:match("^Tempora%a*/(.+)$")
  if not (name) then
    return false
  end
  if name:match("^Pent0[1-5]") then
    return false
  end
  return (name:match("^Pent") or name:match("^Epi")) ~= nil
end
local MONTHDAY_MONTHS = {
  "Augusti",
  "Septembris",
  "Octobris",
  "Novembris",
  "Decembris"
}
local MONTHDAY_WEEKS = {
  "I.",
  "II.",
  "III.",
  "IV.",
  "V."
}
local monthdayTomorrowFlag
monthdayTomorrowFlag = function(ctx, resolvedPath)
  return (ctx.vespera == 1) and (ctx.winnerPath == resolvedPath)
end
occurrence.firstVesperaCtx = function(ctx, path)
  local out
  do
    local _tbl_0 = { }
    for k, v in pairs(ctx) do
      _tbl_0[k] = v
    end
    out = _tbl_0
  end
  out.vespera = 1
  out.winnerPath = path
  return out
end
occurrence.monthdayNameSuffix = function(latin, resolvedPath, ctx)
  if not (isMonthdayEligible(resolvedPath)) then
    return ""
  end
  if not (ctx.day and ctx.month and ctx.year) then
    return ""
  end
  local modernstyle = (ctx.version or ""):find("196", 1, true) ~= nil
  local md = date.monthday(ctx.day, ctx.month, ctx.year, modernstyle, monthdayTomorrowFlag(ctx, resolvedPath))
  if md == "" then
    return ""
  end
  local mdResolved = office.checkLatinFile(latin, office.subdirname("Tempora", ctx.version) .. md)
  if mdResolved then
    local mdSections = setupstring.setupstring((latin:read(mdResolved .. ".txt")), ctx)
    if mdSections.Rank then
      return ""
    end
  end
  local m, w = md:match("^(%d%d)(%d)%-%d")
  if not (m) then
    return ""
  end
  local mtext = MONTHDAY_MONTHS[tonumber(m) - 7] or ""
  local wtext = (tonumber(w) > 0 and MONTHDAY_WEEKS[tonumber(w)]) or ""
  return " " .. tostring(wtext) .. " " .. tostring(mtext)
end
local mergeMonthday
mergeMonthday = function(sections, latin, resolvedPath, ctx)
  if not (isMonthdayEligible(resolvedPath)) then
    return sections
  end
  if not (ctx.day and ctx.month and ctx.year) then
    return sections
  end
  local modernstyle = (ctx.version or ""):find("196", 1, true) ~= nil
  local md = date.monthday(ctx.day, ctx.month, ctx.year, modernstyle, monthdayTomorrowFlag(ctx, resolvedPath))
  if md == "" then
    return sections
  end
  local mdResolved = office.checkLatinFile(latin, office.subdirname("Tempora", ctx.version) .. md)
  if not (mdResolved) then
    return sections
  end
  local mdSections = setupstring.setupstring((latin:read(mdResolved .. ".txt")), ctx)
  mdSections = resolveWholeFileInclusion(latin, mdSections, ctx, 0)
  for k, v in pairs(mdSections) do
    if not (k == "__preamble") then
      sections[k] = v
    end
  end
  return sections
end
local loadResolvedSections
loadResolvedSections = function(latin, file, ctx)
  local resolved = office.checkLatinFile(latin, file)
  if not (resolved) then
    return nil
  end
  local sections = setupstring.setupstring((latin:read(resolved .. ".txt")), ctx)
  sections = resolveWholeFileInclusion(latin, sections, ctx, 0)
  return mergeMonthday(sections, latin, resolved, ctx)
end
local applyLineSelector
applyLineSelector = function(text, keep_only_selected, b, e)
  local endi = e or b
  local kept, removed = { }, { }
  local i = 0
  for line in text:gmatch("(.-)\n") do
    i = i + 1
    table.insert((i >= b and i <= endi) and removed or kept, line)
  end
  local result = keep_only_selected and removed or kept
  return table.concat(result, "\n") .. "\n"
end
local splitLines
splitLines = function(text)
  local out = { }
  for line in text:gmatch("(.-)\n") do
    table.insert(out, line)
  end
  return out
end
local literalToLuaPattern
literalToLuaPattern = function(s, dotall)
  if dotall == nil then
    dotall = false
  end
  local esc = (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
  if dotall then
    return esc
  else
    return (esc:gsub("%%%%%.", "[^\n]"))
  end
end
local findLast
findLast = function(s, lp)
  local b, e, init = nil, nil, 1
  while init <= #s + 1 do
    local s1, e1 = s:find(lp, init)
    if not (s1) then
      break
    end
    b, e = s1, e1
    init = s1 + 1
  end
  return b, e
end
local applyDotStarLiteral
applyDotStarLiteral = function(text, pattern, replacement, flags)
  if flags:find("[ime]") then
    return nil
  end
  local dotall = flags:find("s", 1, true) ~= nil
  local global = flags:find("g", 1, true) ~= nil
  local pre, suf, p = false, false, pattern
  if p:sub(1, 2) == ".*" then
    pre, p = true, p:sub(3)
  end
  if p:sub(-2) == ".*" then
    suf, p = true, p:sub(1, -3)
  end
  if p == "" then
    return nil
  end
  local leadAny = false
  if p:sub(1, 1) == "." and p:sub(2, 2) ~= "*" then
    leadAny, p = true, p:sub(2)
    if p == "" then
      return nil
    end
  end
  local stripped = p:gsub("\\%W", "")
  local literal = p:gsub("\\(%W)", "%1")
  if stripped:find("[%^%$%(%)%[%]%*%+%?{}|\\]" or p:find("\\%w")) then
    return nil
  end
  if replacement:find("[%$\\]") then
    return nil
  end
  local lp = literalToLuaPattern(literal, dotall)
  if leadAny then
    lp = ((dotall and "." or "[^\n]") .. lp)
  end
  local substOne
  substOne = function(subject)
    if pre and suf then
      local b = subject:find(lp)
      if not (b) then
        return nil
      end
      return replacement
    else
      if pre then
        local b, e = findLast(subject, lp)
        if not (b) then
          return nil
        end
        return replacement .. subject:sub(e + 1)
      else
        if suf then
          local b = subject:find(lp)
          if not (b) then
            return nil
          end
          return subject:sub(1, b - 1) .. replacement
        else
          local b, e = subject:find(lp)
          if not (b) then
            return nil
          end
          if not (global) then
            return subject:sub(1, b - 1) .. replacement .. subject:sub(e + 1)
          end
          local out, init = { }, 1
          while true do
            b, e = subject:find(lp, init)
            if not (b) then
              break
            end
            table.insert(out, subject:sub(init, b - 1))
            table.insert(out, replacement)
            init = e + 1
          end
          table.insert(out, subject:sub(init))
          return table.concat(out)
        end
      end
    end
  end
  if dotall then
    local body = text:gsub("\n$", "")
    local out = substOne(body)
    if not (out) then
      return nil
    end
    return out .. "\n"
  end
  local lines, done, changed = splitLines(text), false, false
  for i, line in ipairs(lines) do
    local _continue_0 = false
    repeat
      if done then
        _continue_0 = true
        break
      end
      local out = substOne(line)
      if out then
        lines[i] = out
        changed = true
        if not (global) then
          done = true
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if not (changed) then
    return nil
  end
  return (table.concat(lines, "\n")) .. "\n"
end
local applySpecialSubstitution
applySpecialSubstitution = function(text, pattern, replacement, flags)
  if flags == nil then
    flags = ""
  end
  if replacement == "" and (pattern == ";;.*" or pattern == ";;.*$") then
    local out = { }
    for line in text:gmatch("(.-)\n") do
      local semi = line:find(";;", 1, true)
      table.insert(out, semi and line:sub(1, semi - 1) or line)
    end
    return table.concat(out, "\n") .. "\n"
  end
  if pattern == "\\.$" and flags:find("g", 1, true) then
    local out, done = { }, false
    for line in text:gmatch("(.-)\n") do
      if line:sub(-1) == "." then
        line = line:sub(1, -2) .. replacement
        done = true
      end
      table.insert(out, line)
    end
    if done then
      return (table.concat(out, "\n")) .. "\n"
    end
  end
  if pattern == "\\.$" then
    local out, done = { }, false
    for line in text:gmatch("(.-)\n") do
      if not done and line:sub(-1) == "." then
        line = line:sub(1, -2) .. replacement
        done = true
      end
      table.insert(out, line)
    end
    if done then
      return (table.concat(out, "\n")) .. "\n"
    end
  end
  if pattern == "$" and flags:find("g", 1, true) and flags:find("m", 1, true) then
    local out = { }
    for line in text:gmatch("(.-)\n") do
      table.insert(out, line .. replacement)
    end
    if #out > 0 then
      return (table.concat(out, "\n")) .. "\n"
    end
  end
  if pattern == "$" then
    return (text:gsub("\n$", "")) .. replacement .. "\n"
  end
  if pattern == "^" then
    if flags:find("m", 1, true) then
      local out = { }
      for line in text:gmatch("(.-)\n") do
        table.insert(out, replacement .. line)
      end
      if #out > 0 then
        return (table.concat(out, "\n")) .. "\n"
      end
    end
    return replacement .. text
  end
  if pattern == "[\\,\\.] al.*" then
    local out, done = { }, false
    for line in text:gmatch("(.-)\n") do
      local at = line:find("[,%.] [Aa][Ll]")
      if at then
        line = line:sub(1, at - 1) .. replacement
        done = true
      end
      table.insert(out, line)
    end
    if done then
      return (table.concat(out, "\n")) .. "\n"
    end
  end
  local head = pattern:match("^(.-)%.%*$")
  if head and head ~= "" and not flags:find("[is]") and not replacement:find("[%$\\]") then
    local stripped = head:gsub("\\%W", "")
    local literal = head:gsub("\\(%W)", "%1")
    if not (stripped:find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or head:find("\\%w")) then
      local out, done = { }, false
      for line in text:gmatch("(.-)\n") do
        if not (done) then
          local at = line:find(literal, 1, true)
          if at then
            line = line:sub(1, at - 1) .. replacement
            done = true
          end
        end
        table.insert(out, line)
      end
      if done then
        return (table.concat(out, "\n")) .. "\n"
      end
    end
  end
  if flags:find("s", 1, true) and pattern:match("^.-%.%*$") then
    head = pattern:match("^(.-)%.%*$")
    local rep_wo_nl = replacement:gsub("\\n", "")
    if head and head ~= "" and not rep_wo_nl:find("[%$\\]") then
      local stripped = head:gsub("\\%W", "")
      local literal = head:gsub("\\(%W)", "%1")
      local meta_pattern = "[%^%$%(%)%[%]%*%+%-%?{}|\\%.]"
      if not (stripped:find(meta_pattern) or head:find("\\%w")) then
        local idx = text:find(literal, 1, true)
        if not (idx) then
          return nil
        end
        local real_replacement = replacement:gsub("\\n", "\n")
        local out_text = text:sub(1, idx - 1) .. real_replacement
        if not (out_text:sub(-1) == "\n") then
          out_text = out_text .. "\n"
        end
        return out_text
      end
    end
  end
  if pattern:find("\\", 1, true) and not flags:find("[im]") and not replacement:find("[%$\\]") then
    local stripped = pattern:gsub("\\%W", "")
    local literal = pattern:gsub("\\(%W)", "%1")
    if not (stripped:find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or pattern:find("\\%w")) then
      if flags:find("g", 1, true) then
        local out, idx = { }, 1
        while true do
          local i = literal ~= "" and text:find(literal, idx, true) or nil
          if not (i) then
            break
          end
          table.insert(out, text:sub(idx, i - 1))
          table.insert(out, replacement)
          idx = i + #literal
        end
        if #out == 0 then
          return nil
        end
        table.insert(out, text:sub(idx))
        return table.concat(out)
      end
      local idx = text:find(literal, 1, true)
      if not (idx) then
        return nil
      end
      return text:sub(1, idx - 1) .. replacement .. text:sub(idx + #literal)
    end
  end
  if not pattern:find("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]") and not flags:find("g", 1, true) then
    local idx = text:find(pattern, 1, true)
    if not (idx) then
      return nil
    end
    return text:sub(1, idx - 1) .. replacement .. text:sub(idx + #pattern)
  end
  if flags == "" and pattern:find("\\s+", 1, true) then
    local tmp = (pattern:gsub("\\s%+", "\1")):gsub("~%?", "\2")
    if not (tmp:find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or replacement:find("[%$\\]")) then
      local lp = (tmp:gsub("\1", "%%s+")):gsub("\2", "~?")
      local b, e = text:find(lp)
      if not (b) then
        return nil
      end
      return text:sub(1, b - 1) .. replacement .. text:sub(e + 1)
    end
  end
  if replacement == "$1" and flags:find("s", 1, true) then
    local inner = pattern:match("^%.%*%((.-)%)$")
    if inner and inner ~= "" and not inner:find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") then
      local b, last = 1, nil
      while true do
        local i = text:find(inner, b, true)
        if not (i) then
          break
        end
        last = i
        b = i + 1
      end
      if not (last) then
        return nil
      end
      return text:sub(last)
    end
  end
  return applyDotStarLiteral(text, pattern, replacement, flags)
end
local applyInclusionSubstitutions
applyInclusionSubstitutions = function(text, subs)
  if not (subs and subs ~= "") then
    return text
  end
  local pos = 1
  while pos <= #subs do
    local c = subs:sub(pos, pos)
    if c == "s" and subs:sub(pos + 1, pos + 1) == "/" then
      local p_end = subs:find("/", pos + 2, true)
      if not (p_end) then
        break
      end
      local r_end = subs:find("/", p_end + 1, true)
      if not (r_end) then
        break
      end
      local fend = r_end
      while subs:sub(fend + 1, fend + 1):match("[gism]") do
        fend = fend + 1
      end
      local pattern = subs:sub(pos + 2, p_end - 1)
      local replacement = subs:sub(p_end + 1, r_end - 1)
      local flags = subs:sub(r_end + 1, fend)
      local special = applySpecialSubstitution(text, pattern, replacement, flags)
      if special then
        text = special
      end
      pos = fend + 1
    elseif c == "!" or c:match("%d") then
      local neg = c == "!"
      local after_bang = neg and pos + 1 or pos
      local b_str = subs:sub(after_bang):match("^%d+")
      if b_str then
        local after_b = after_bang + #b_str
        local e_str = subs:sub(after_b, after_b) == "-" and subs:sub(after_b + 1):match("^%d+") or nil
        text = applyLineSelector(text, not neg, tonumber(b_str), e_str and tonumber(e_str))
        pos = e_str and (after_b + 1 + #e_str) or after_b
      else
        pos = pos + 1
      end
    else
      pos = pos + 1
    end
  end
  return text
end
local expandInclusionsOnce = nil
local paschalCommonRedirect
paschalCommonRedirect = function(filename, keyword, callerfname, ctx)
  if not (filename and filename ~= "") then
    return filename
  end
  if not (ctx and ctx.dayname0 and (ctx.dayname0:lower():find("pasc", 1, true) ~= nil)) then
    return filename
  end
  if ctx.missa then
    return filename
  end
  if callerfname and callerfname:find("C[123]") then
    return filename
  end
  if keyword then
    local _list_0 = {
      "Hymnus",
      "Oratio",
      "Lectio",
      "Secreta",
      "Postcommunio",
      "Versum"
    }
    for _index_0 = 1, #_list_0 do
      local word = _list_0[_index_0]
      if keyword:find(word, 1, true) then
        return filename
      end
    end
  end
  local out, i = filename, 1
  while true do
    local s, e, m = out:find("C[123][abcd]*", i)
    if not (s) then
      break
    end
    local nxt = out:sub(e + 1, e + 1)
    if nxt ~= "p" and not nxt:match("%d") then
      out = out:sub(1, e) .. "p" .. out:sub(e + 1)
      i = e + 2
    else
      i = e + 1
    end
  end
  return out
end
local getLoadtimeInclusion
getLoadtimeInclusion = function(own_sections, latin, filename, keyword, subs, ctx, callerfname)
  filename = paschalCommonRedirect(filename, keyword, callerfname, ctx)
  local is_cross_file = filename and filename ~= ""
  local incl_sections
  if is_cross_file then
    incl_sections = loadResolvedSections(latin, filename, ctx)
  else
    incl_sections = own_sections
  end
  local text = incl_sections and incl_sections[keyword]
  if not (text and text ~= "") then
    return tostring(filename) .. ":" .. tostring(keyword) .. " is missing!"
  end
  text = text:gsub("\n+$", "\n")
  text = applyInclusionSubstitutions(text, subs)
  if is_cross_file then
    local depth, changed = 0, true
    while changed and depth < MAX_INCLUSION_DEPTH do
      text, changed = expandInclusionsOnce(text, incl_sections, latin, keyword, ctx, nil, filename)
      depth = depth + 1
    end
  end
  return text
end
occurrence.commentLine = function(latin, ctx, group, ind)
  if not (ind and ind >= 0) then
    return nil
  end
  local text = occurrence.readResolvedSection(latin, "Psalterium/Comment", group, ctx)
  if not (text) then
    return nil
  end
  local n = 0
  for line in text:gmatch("[^\n]+") do
    if n == ind then
      return rtrim(line)
    end
    n = n + 1
  end
  return nil
end
occurrence.translateTerm = function(latin, ctx, key)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Common/Translate", key, ctx)
  if not (text and text ~= "") then
    return key
  end
  local first = text:match("^[^\n]*")
  if not (first and rtrim(first) ~= "") then
    return key
  end
  return rtrim(first)
end
occurrence.setcomment = function(latin, ctx, label, group, ind, prefix)
  if ind == true then
    ind = 1
  elseif ind == false or ind == nil then
    ind = nil
  else
    ind = tonumber(ind)
  end
  if not (ind and ind > -1) then
    return label
  end
  local comment = occurrence.commentLine(latin, ctx, group, ind)
  if not (comment) then
    return label
  end
  if prefix and prefix ~= "" then
    comment = tostring(prefix) .. " " .. tostring(comment)
  end
  if label:find("}") then
    return (label:gsub("%}%s*$", " " .. tostring(comment) .. "}"))
  else
    return tostring(label) .. "{" .. tostring(comment) .. "}"
  end
end
local matchInclusionLine
matchInclusionLine = function(line)
  local rest = line:match("^%s*@(.*)$")
  if not (rest) then
    return nil
  end
  local filename, remainder = splitFirst(rest, ":")
  local keyword, subs = nil, nil
  if remainder then
    keyword, subs = splitFirst(remainder, ":")
  end
  return filename, keyword, subs
end
expandInclusionsOnce = function(text, sections, latin, own_key, ctx, visiting, callerfname)
  visiting = visiting or { }
  local changed = false
  local out = { }
  for line in text:gmatch("(.-)\n") do
    local filename, keyword, subs = matchInclusionLine(line)
    if filename then
      changed = true
      keyword = (keyword and keyword ~= "") and keyword or own_key
      local resolved_text
      if filename == "" and sections[keyword] and sections[keyword] ~= "" and not visiting[keyword] then
        visiting[keyword] = true
        local t, c, d = sections[keyword], true, 0
        while c and d < MAX_INCLUSION_DEPTH do
          t, c = expandInclusionsOnce(t, sections, latin, keyword, ctx, visiting, callerfname)
          d = d + 1
        end
        visiting[keyword] = nil
        resolved_text = applyInclusionSubstitutions((t:gsub("\n+$", "\n")), subs)
      else
        resolved_text = getLoadtimeInclusion(sections, latin, filename, keyword, subs, ctx, callerfname)
      end
      for rl in resolved_text:gmatch("(.-)\n") do
        table.insert(out, rl)
      end
    else
      table.insert(out, line)
    end
  end
  return table.concat(out, "\n") .. "\n", changed
end
local resolveSectionInclusions
resolveSectionInclusions = function(sections, latin, ctx)
  for key, text in pairs(sections) do
    local _continue_0 = false
    repeat
      if key == "__preamble" or key:find("Commemoratio") then
        _continue_0 = true
        break
      end
      local depth = 0
      local changed = true
      while changed and depth < MAX_INCLUSION_DEPTH do
        text, changed = expandInclusionsOnce(text, sections, latin, key, ctx)
        depth = depth + 1
      end
      sections[key] = text
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return sections
end
occurrence.decideRankName = function(latin, ctx, winnerPath, rank, dayofweek, hora)
  if not (winnerPath and winnerPath ~= "") then
    return nil
  end
  local _, latrank = occurrence.readSanctoralRank(latin, winnerPath, ctx)
  if not (latrank) then
    return nil
  end
  local lname = (latrank[1] or ""):lower()
  local festa_text = occurrence.readResolvedSection(latin, "Psalterium/Comment", "Festa", ctx)
  local ranktable = splitAll((rtrim((festa_text or ""))), "\n")
  if not (#ranktable > 0) then
    return nil
  end
  local vigilia = rtrim((occurrence.readResolvedSection(latin, "Psalterium/Comment", "Vigilia", ctx) or ""))
  local classis = rtrim((occurrence.readResolvedSection(latin, "Psalterium/Comment", "classis", ctx) or ""))
  local dies_octavae = rtrim((occurrence.readResolvedSection(latin, "Psalterium/Comment", "Dies Octavæ", ctx) or ""))
  local lower_winner = winnerPath:lower()
  local n = tonumber(rank) or 0
  local excluded = lname:find("die", 1, true) or lname:find("feria", 1, true) or lname:find("sabbato", 1, true) or lname:match("^in octava")
  local pasc17 = lower_winner:find("pasc[07]%-[1-6]")
  if (not excluded) and ((not pasc17) or dayofweek == 0) then
    local i = math.floor(n)
    local rankname = ranktable[i + 1]
    if lname:find("vigilia epi") then
      rankname = tostring(ranktable[3]) .. " " .. tostring(vigilia) .. " II. " .. tostring(classis)
    elseif lname:match("^in vigilia") and n <= 2.5 then
      rankname = ranktable[2]
    end
    return rankname
  elseif pasc17 then
    return tostring(dies_octavae) .. " I. " .. tostring(classis)
  elseif lower_winner:find("pasc6%-6") then
    return ranktable[7]
  elseif lower_winner:find("pasc5%-3") then
    return ranktable[6]
  elseif ctx.month == 12 and ctx.day > 16 and ctx.day < 25 and dayofweek ~= 0 then
    return ranktable[6]
  else
    local i2 = (n == 4.9) and 5 or math.floor(n)
    return ranktable[i2 + 1]
  end
end
occurrence.readSanctoralRank = function(latin, file, ctx)
  local resolved = office.checkLatinFile(latin, file)
  if not (resolved) then
    return nil, nil
  end
  local sections = setupstring.setupstring((latin:read(resolved .. ".txt")), ctx)
  sections = resolveWholeFileInclusion(latin, sections, ctx, 0)
  local rank_text = rtrim(sections.Rank or "")
  return resolved, splitAll(rank_text, ";;")
end
occurrence.restoreThirdClassVigil = function(latin, ctx, version, sfile, commemoentries)
  if not (sfile and sfile ~= "") then
    return nil
  end
  local sday = date.getSday(ctx.month, ctx.day, ctx.year)
  local raw = directorium.getFromDirectorium("kalendar", version, sday)
  if not (raw ~= "") then
    return nil
  end
  local entries = { }
  for entry in raw:gmatch("[^~]+") do
    table.insert(entries, entry)
  end
  local own = table.remove(entries, 1)
  if not (own) then
    return nil
  end
  local own_path = addSanctiPrefix(own, version)
  if own_path == sfile then
    return nil
  end
  local promoted = false
  for _index_0 = 1, #entries do
    local entry = entries[_index_0]
    if addSanctiPrefix(entry, version) == sfile then
      promoted = true
    end
  end
  if not (promoted) then
    return nil
  end
  local own_name, own_rank = occurrence.readSanctoralRank(latin, own_path, ctx)
  if not (own_name and own_rank) then
    return nil
  end
  local adjective = (own_rank[2] or ""):lower()
  if not (adjective:find("vigil", 1, true) and tonumber(own_rank[3]) == 3) then
    return nil
  end
  local restored
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #entries do
      local e = entries[_index_0]
      _accum_0[_len_0] = addSanctiPrefix(e, version)
      _len_0 = _len_0 + 1
    end
    restored = _accum_0
  end
  return own_name, own_rank, restored
end
occurrence.readTemporalRank = function(latin, file, version, day, ctx)
  local resolved = office.checkLatinFile(latin, file)
  if not (resolved) then
    return nil, nil
  end
  local sections = setupstring.setupstring((latin:read(resolved .. ".txt")), ctx)
  sections = resolveWholeFileInclusion(latin, sections, ctx, 0)
  sections = mergeMonthday(sections, latin, resolved, ctx)
  local rank_text = applyAdventFeriaTweak((rtrim(sections.Rank or "")), version, day)
  return resolved, splitAll(rank_text, ";;")
end
occurrence.decideWinner = function(sanctoraloffice, tname, trank, tvesp, sname, srank, svesp)
  if sanctoraloffice then
    return sname, tonumber(srank[3]), svesp
  else
    return tname, tonumber(trank[3]), tvesp
  end
end
occurrence.climit1960 = function(c, winner, version, hora, rank, latin, ctx)
  if not (c and c ~= "") then
    return 0
  end
  if not (version:find("196", 1, true) and c:lower():find("sancti", 1, true)) then
    return 1
  end
  local stripTxt
  stripTxt = function(p)
    return (p:gsub("%.txt$", ""))
  end
  c, winner = stripTxt(c), stripTxt(winner)
  if c:find("7%-16") and winner:find("C10") then
    return 0
  end
  local _, wrank = occurrence.readSanctoralRank(latin, winner, ctx)
  local wrank_name = wrank and wrank[1] or ""
  if not (winner:lower():find("tempora", 1, true) or winner:find("C10")) then
    return 1
  end
  local crank
  _, crank = occurrence.readSanctoralRank(latin, c, ctx)
  local r2 = crank and tonumber(crank[3]) or 0
  local lower_hora = hora:lower()
  local vesp_or_comp = lower_hora:find("vespera", 1, true) or lower_hora:find("completorium", 1, true)
  if wrank_name:lower():find("dominica") then
    if (not vesp_or_comp and r2 >= 5) or r2 >= 6 then
      return 1
    end
    if lower_hora:find("laudes", 1, true) and r2 >= 5 and rank < 6 then
      return 1
    end
  elseif r2 >= 6 then
    return 1
  elseif r2 > 1 then
    return 2
  end
  return 0
end
occurrence.readResolvedSection = function(latin, file, key, ctx)
  local sections = loadResolvedSections(latin, file, ctx)
  if not (sections and sections[key]) then
    return nil
  end
  local depth = 0
  local text = sections[key]
  local changed = true
  while changed and depth < MAX_INCLUSION_DEPTH do
    text, changed = expandInclusionsOnce(text, sections, latin, key, ctx, nil, file)
    depth = depth + 1
  end
  return text
end
occurrence.decideCommemoration = function(latin, ctx, winner, hora, trank, tname, tvesp, srank, sname, svesp, version, commemoentries)
  local lower_hora = hora:lower()
  local lower_version = version:lower()
  local trank3 = tonumber(trank[3]) or 0
  local srank3 = tonumber(srank[3]) or 0
  if winner:find("01%-12t") and lower_hora:find("laudes", 1, true) then
    local entries = {
      "Sancti/01-06"
    }
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      table.insert(entries, e)
    end
    return "Sancti/01-06", 5.6, nil, entries
  end
  local threshold = srank3 >= 5 and 2.1 or 1.5
  local cist_exception = lower_version:find("cist", 1, true) and trank3 == 1.15
  local sanguis_cor_exception = (srank[1] or ""):find("Sangu", 1, true) and (trank[1] or ""):match("Cor[dp]")
  if (srank3 < 7 and not sname:find("01%-01")) and (trank3 >= threshold or cist_exception) and not sanguis_cor_exception then
    local entries = {
      tname
    }
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      table.insert(entries, e)
    end
    return tname, trank3, tvesp, entries
  end
  if commemoentries[1] then
    local transferedC = commemoentries[1]
    local _, cr = occurrence.readSanctoralRank(latin, transferedC, ctx)
    local comrank = cr and tonumber(cr[3]) or 0
    return transferedC, comrank, svesp, commemoentries
  end
  return "", 0, nil, commemoentries
end
occurrence.decideCommemorationTemporal = function(latin, ctx, winner, hora, missa, day, vespera, srank, sname, trank, tname, tempora_rule, version, svesp, commemoentries)
  local lower_hora = hora:lower()
  local lower_rule = (tempora_rule or ""):lower()
  local rule_forbids = (lower_rule:find("omit", 1, true) and lower_rule:find("commemoratio", 1, true)) or lower_rule:find("no commemoratio")
  local srank3 = tonumber(srank[3]) or 0
  if lower_hora:find("laudes", 1, true) and (version:find("196", 1, true) ~= nil) and ctx.month == 12 and (ctx.day == 29 or ctx.day == 31) and sname and srank3 > 0 then
    local entries = {
      sname
    }
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      table.insert(entries, e)
    end
    return sname, srank3, svesp, entries
  end
  if lower_hora:find("laudes", 1, true) and (version or ""):find("196", 1, true) and winner == "Tempora/Quad5-5Feria" then
    local _, cr = occurrence.readSanctoralRank(latin, "Tempora/Quad5-5", ctx)
    local comrank = cr and tonumber(cr[3]) or 0
    local entries = {
      "Tempora/Quad5-5"
    }
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      table.insert(entries, e)
    end
    return "Tempora/Quad5-5", comrank, svesp, entries
  end
  if (winner:find("Epi1%-0a")) or (winner:find("Epi1%-0") and version:lower():find("altovadensis")) then
    if lower_hora:find("laudes", 1, true) or (vespera == 3 and day ~= 12) then
      local entries = {
        "Sancti/01-06"
      }
      for _index_0 = 1, #commemoentries do
        local e = commemoentries[_index_0]
        table.insert(entries, e)
      end
      return "Sancti/01-06", 5.6, nil, entries
    end
  end
  if srank3 ~= 0 and not rule_forbids then
    local cl = occurrence.climit1960(sname, winner, version, hora, srank3, latin, ctx)
    if cl ~= 0 then
      if lower_hora:find("laudes", 1, true) or missa or cl == 1 then
        local entries = {
          sname
        }
        for _index_0 = 1, #commemoentries do
          local e = commemoentries[_index_0]
          table.insert(entries, e)
        end
        return sname, srank3, svesp, entries
      end
      return nil, nil, nil, commemoentries
    end
  end
  if commemoentries[1] and not rule_forbids then
    local transferedC = commemoentries[1]
    local cl = occurrence.climit1960(transferedC, winner, version, hora, srank3, latin, ctx)
    if cl ~= 0 then
      local _, cr = occurrence.readSanctoralRank(latin, transferedC, ctx)
      local comrank = cr and tonumber(cr[3]) or 0
      return transferedC, comrank, svesp, commemoentries
    end
    return "", 0, nil, { }
  end
  return "", 0, nil, commemoentries
end
occurrence.restrictSecondVespers = function(srank, sname, trankExists, hora, day, month, version, dayofweek)
  local lower_hora = (hora or ""):lower()
  if not (lower_hora:find("vespera", 1, true) or lower_hora:find("completorium", 1, true)) then
    return false
  end
  if not (srank and srank[3]) then
    return false
  end
  local srank2 = tonumber(srank[3]) or 0
  local combined = table.concat(srank, ";;"):lower()
  if combined:find("vigilia", 1, true) and not (sname or ""):find("08%-09") then
    return true
  end
  if srank2 < 2 and trankExists and not (month == 1 and day > 6 and day < 13) then
    return true
  end
  if (version or ""):find("196", 1, true) and month == 11 and day == 2 and dayofweek == 6 and combined:find("omnium fidelium defunctorum", 1, true) then
    return true
  end
  return false
end
occurrence.clearSanctoralForTemporal = function(trank, srank, version, dayofweek, month, day)
  local trank2 = tonumber(trank[3]) or 0
  local srank2 = tonumber(srank[3]) or 0
  local trank_str = table.concat(trank, ";;")
  local srank_str = table.concat(srank, ";;"):lower()
  local is_19x = (version or ""):find("19") and ((version:find("1955")) or (version:find("196")))
  local lower_trank = trank_str:lower()
  local dominica_at = lower_trank:find("dominica")
  local dominica_hit = dominica_at and not lower_trank:find("trinitatis", dominica_at)
  local trank_is_plain = not (dominica_hit or lower_trank:find("feria") or lower_trank:find("sabbato") or lower_trank:find("in octava"))
  local nooctnat = is_19x and (month < 12 or day < 25)
  if trank2 >= (is_19x and 6 or 7) and srank2 < 6 then
    return true
  end
  if trank_is_plain and trank2 >= 6 and srank2 < 2.1 then
    return true
  end
  if is_19x then
    if srank_str:find("vigil") and dayofweek == 0 and month < 12 then
      return true
    end
    if (srank_str:find("infra octavam") or srank_str:find("in octava")) and nooctnat then
      return true
    end
  end
  local christmas_octave_fixed = month == 12 and (day == 29 or day == 31)
  if ((version or ""):find("1960")) and not christmas_octave_fixed then
    if dayofweek == 0 and ((trank2 >= 6 and srank2 < 6) or (trank2 >= 5 and srank2 < 5)) then
      return true
    end
  end
  return false
end
occurrence.clearTemporalForFestumDomini = function(srank, trank, version, dayname0, festumDomini)
  if not ((version or ""):find("196", 1, true)) then
    return false
  end
  local srank2 = tonumber(srank[3]) or 0
  local trank2 = tonumber(trank[3]) or 0
  local is_dominica = (trank[1] or ""):lower():find("dominica", 1, true) ~= nil
  local cond1 = srank2 >= 6 and trank2 < 6 and not (trank2 == 2.1 or trank2 == 3.9 or trank2 == 4.9 or is_dominica)
  local cond2 = is_dominica and not (dayname0 or ""):lower():find("nat1") and trank2 <= 5 and srank2 >= 5 and festumDomini
  return cond1 or cond2
end
occurrence.decideC10 = function(dayname0, month, day)
  local dn = (dayname0 or ""):lower()
  local suffix
  if dn:find("adv") then
    suffix = "a"
  elseif month == 1 or (month == 2 and day == 1) then
    suffix = "b"
  elseif dn:find("epi") or dn:find("quad") then
    suffix = "c"
  elseif dn:find("pasc") then
    suffix = "Pasc"
  else
    suffix = ""
  end
  return "C10" .. suffix
end
occurrence.applySanctaeMariaeSabbato = function(dayofweek, trank, tname, srank, dayname0, month, day, commemoentries, tomorrow)
  if tomorrow == nil then
    tomorrow = false
  end
  if not (dayofweek == 6) then
    return trank, tname, commemoentries, nil, false
  end
  local trank2 = tonumber(trank[3]) or 0
  local srank2 = tonumber(srank[3]) or 0
  local epiphany_feria = month == 1 and day >= 7 and day <= 12 and (srank[2] or ""):lower():find("feria", 1, true) and srank2 < 3
  if not (trank2 < 1.4 and (srank2 < 1.4 or epiphany_feria)) then
    return trank, tname, commemoentries, nil, false
  end
  local scriptura_path_fallback = (not tomorrow) and tname or nil
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #commemoentries do
      local e = commemoentries[_index_0]
      _accum_0[_len_0] = e
      _len_0 = _len_0 + 1
    end
    commemoentries = _accum_0
  end
  if trank2 == 1.15 and tname then
    table.insert(commemoentries, 1, tname)
  end
  local c10 = occurrence.decideC10(dayname0, month, day)
  return {
    "Sanctæ Mariæ Sabbato",
    "Simplex",
    "1.3",
    "vide " .. tostring(c10)
  }, "Commune/" .. tostring(c10), commemoentries, scriptura_path_fallback, true
end
local decideDay
decideDay = function(latin, version, day, month, year, hora, weekname, dayofweek, is_tomorrow, winner_only)
  if winner_only == nil then
    winner_only = false
  end
  local tfile, sfile, commemoentries = occurrence.resolveFiles(day, month, year, version, weekname, dayofweek, latin)
  local ctx = {
    version = version,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    hora = hora,
    missa = false,
    dayname = {
      weekname,
      "",
      ""
    }
  }
  local tname, trank = occurrence.readTemporalRank(latin, tfile, version, day, ctx)
  local sname, srank = occurrence.readSanctoralRank(latin, sfile, ctx)
  local restored_name, restored_rank, restored_comm = occurrence.restoreThirdClassVigil(latin, ctx, version, sfile, commemoentries)
  if restored_name then
    sfile, sname, srank = restored_name, restored_name, restored_rank
    commemoentries = restored_comm
  end
  if not (tname or sname) then
    return nil
  end
  trank = trank or { }
  srank = srank or { }
  local originalTrankName = trank[1]
  local originalTname = tname
  local rawOriginalTrankName = originalTrankName
  local rawOriginalTname = originalTname
  if not is_tomorrow and occurrence.restrictSecondVespers(srank, sname, (tname ~= nil), hora, day, month, version, dayofweek) then
    sname, srank = nil, { }
  end
  local saint_rule = sname and (occurrence.readResolvedSection(latin, sname, "Rule", ctx)) or ""
  local festum_domini = saint_rule:lower():find("festum domini", 1, true) ~= nil
  if sname and occurrence.clearSanctoralForTemporal(trank, srank, version, dayofweek, month, day) then
    sname, srank, saint_rule, festum_domini, commemoentries = nil, { }, "", false, { }
  end
  if sname and occurrence.clearTemporalForFestumDomini(srank, trank, version, weekname, festum_domini) then
    tname, trank = nil, { }
    originalTrankName, originalTname = nil, nil
  end
  if is_tomorrow and month == 12 and day == 24 then
    sname, srank, saint_rule = nil, { }, ""
  end
  local scripturaSabbato, sabbatoSubstituted
  trank, tname, commemoentries, scripturaSabbato, sabbatoSubstituted = occurrence.applySanctaeMariaeSabbato(dayofweek, trank, tname, srank, weekname, month, day, commemoentries, is_tomorrow)
  if sabbatoSubstituted and (srank[2] or ""):lower():find("feria", 1, true) then
    sname, srank = nil, { }
  end
  local sanctoraloffice, srank3 = occurrence.decideSanctoralOffice(trank, srank, {
    version = version,
    dayname0 = weekname,
    festumDomini = festum_domini,
    missa = false
  })
  srank[3] = srank3
  local lower_hora = hora:lower()
  local is_vesp_or_comp = (lower_hora:find("vespera", 1, true) or lower_hora:find("completorium", 1, true)) and true or false
  local tvesp = is_tomorrow and 1 or (is_vesp_or_comp and 3 or 2)
  local svesp = is_tomorrow and 1 or (is_vesp_or_comp and 3 or 2)
  local winner, rank, vespera = occurrence.decideWinner(sanctoraloffice, tname, trank, tvesp, sname, srank, svesp)
  if not (winner) then
    return nil
  end
  if winner_only then
    local wrank0 = (sanctoraloffice and srank[1] or trank[1]) or ""
    local wclass = (sanctoraloffice and srank[2] or trank[2]) or ""
    return {
      winner = winner,
      rank = rank,
      vespera = vespera,
      sanctoraloffice = sanctoraloffice,
      wrank0 = wrank0,
      wclass = wclass
    }
  end
  local temporaRule = tname and (occurrence.readResolvedSection(latin, tname, "Rule", ctx)) or ""
  local commemoratio, comrank, _cvesp, commemoentriesLeft
  if sanctoraloffice then
    commemoratio, comrank, _cvesp, commemoentriesLeft = occurrence.decideCommemoration(latin, ctx, winner, hora, trank, tname, tvesp, srank, sname, svesp, version, commemoentries)
  else
    commemoratio, comrank, _cvesp, commemoentriesLeft = occurrence.decideCommemorationTemporal(latin, ctx, winner, hora, false, day, tvesp, srank, sname, trank, tname, temporaRule, version, svesp, commemoentries)
  end
  local commemorationPending = commemoratio == nil
  commemoratio = commemoratio or ""
  comrank = comrank or 0
  local winnerRule = occurrence.readResolvedSection(latin, winner, "Rule", ctx) or ""
  local winnerRankText = occurrence.readResolvedSection(latin, winner, "Rank", ctx) or ""
  local monthdaySuffix = occurrence.monthdayNameSuffix(latin, winner, ctx)
  if monthdaySuffix ~= "" then
    local fields = splitAll(winnerRankText, ";;")
    fields[1] = (fields[1] or "") .. monthdaySuffix
    winnerRankText = table.concat(fields, ";;")
  end
  local wrank0 = (sanctoraloffice and srank[1] or trank[1]) or ""
  local wclass = (sanctoraloffice and srank[2] or trank[2]) or ""
  local trank0 = originalTrankName or ""
  if originalTname and trank0 ~= "" then
    local tempSuffix = occurrence.monthdayNameSuffix(latin, originalTname, ctx)
    if tempSuffix ~= "" then
      trank0 = trank0 .. tempSuffix
    end
  end
  local trank0_raw = rawOriginalTrankName or ""
  if rawOriginalTname and trank0_raw ~= "" then
    local tempSuffix = occurrence.monthdayNameSuffix(latin, rawOriginalTname, ctx)
    if tempSuffix ~= "" then
      trank0_raw = trank0_raw .. tempSuffix
    end
  end
  local scripturaPath = scripturaSabbato or (sanctoraloffice and occurrence.decideScripturaPath(rank, tname) or nil)
  return {
    winner = winner,
    rank = rank,
    vespera = vespera,
    commemoratio = commemoratio,
    comrank = comrank,
    sanctoraloffice = sanctoraloffice,
    winnerRule = winnerRule,
    winnerRankText = winnerRankText,
    wrank0 = wrank0,
    wclass = wclass,
    trank0 = trank0,
    trank0_raw = trank0_raw,
    temporaRule = temporaRule,
    scripturaPath = scripturaPath,
    commemorationPending = commemorationPending,
    commemoentries = commemoentriesLeft
  }
end
local nextDate
nextDate = function(month, day, year)
  local ydays = date.dateToYdays(day, month, year) + 1
  local year_len = date.leapyear(year) and 366 or 365
  if ydays > year_len then
    return 1, 1, year + 1
  else
    local d, m, y = date.ydaysToDate(ydays, year)
    return m, d, y
  end
end
local stripDay
stripDay = function(d)
  return {
    winner = d.winner,
    rank = d.rank,
    vespera = d.vespera,
    commemoratio = d.commemoratio,
    comrank = d.comrank,
    sanctoraloffice = d.sanctoraloffice,
    scripturaPath = d.scripturaPath,
    trank0 = d.trank0
  }
end
occurrence.dropSimplexCommemorationAtVespers = function(rank, wrank0, comrank, commemoratioRule)
  local lower_wrank0 = (wrank0 or ""):lower()
  rank = rank or 0
  comrank = comrank or 0
  local ranklimit = (containsAny(lower_wrank0, {
    "dominica",
    "feria"
  }) or containsOrdered(lower_wrank0, "in", "octava")) and 2 or (rank >= 6 and 4.2 or (rank >= 5 and 2.1 or 2))
  local rule = (commemoratioRule or ""):lower()
  return (comrank < ranklimit and not (comrank == 1.15 or comrank == 2.1 or comrank == 2.99 or comrank == 3.9)) or rule:find("no secunda vespera", 1, true) ~= nil
end
local officeFields
officeFields = function(path, today, tomorrow, latin, ctx)
  if path == today.winner then
    return today.winnerRule, today.winnerRankText, today.wrank0, today.wclass
  elseif tomorrow and path == tomorrow.winner then
    return tomorrow.winnerRule, tomorrow.winnerRankText, tomorrow.wrank0, tomorrow.wclass
  else
    local rule = occurrence.readResolvedSection(latin, path, "Rule", ctx) or ""
    local rankText = occurrence.readResolvedSection(latin, path, "Rank", ctx) or ""
    local suffix = occurrence.monthdayNameSuffix(latin, path, ctx)
    if suffix ~= "" then
      local sfields = splitAll(rankText, ";;")
      sfields[1] = (sfields[1] or "") .. suffix
      rankText = table.concat(sfields, ";;")
    end
    local fields = splitAll(rtrim(rankText), ";;")
    return rule, rankText, (fields[1] or ""), (fields[2] or "")
  end
end
local finalize
finalize = function(result, today, tomorrow, latin, ctx, version, weekname, dayofweek, day, month, year, tweekname)
  local winnerRule, winnerRankText, wrank0, wclass = officeFields(result.winner, today, tomorrow, latin, ctx)
  local commemoratioRule, commemoratioRankText = "", ""
  if result.commemoratio ~= "" then
    commemoratioRule, commemoratioRankText = officeFields(result.commemoratio, today, tomorrow, latin, ctx)
  end
  if occurrence.restrictCommemoration({
    version = version,
    winnerPath = result.winner,
    winnerRule = winnerRule,
    dayofweek = dayofweek,
    commemoratioPath = result.commemoratio,
    commemoratioRule = commemoratioRule
  }) then
    result.commemoratio = ""
    result.comrank = 0
    commemoratioRankText = ""
  end
  if result.commemoratio ~= "" and version:find("196", 1, true) and occurrence.excludesCommemoration112(winnerRankText, winnerRule, commemoratioRankText, commemoratioRule) then
    result.commemoratio = ""
    result.comrank = 0
    commemoratioRankText = ""
  end
  if result.commemoratio ~= "" and version:find("196", 1, true) then
    local winnerNum = result.rank or 0
    if winnerNum >= 6 and not occurrence.isPrivilegedCommemoration(result.commemoratio, commemoratioRankText) then
      result.commemoratio = ""
      result.comrank = 0
      commemoratioRankText = ""
    end
  end
  result.commemorationHiddenAtVespers = tomorrow ~= nil and result.vespera == 3 and result.commemoratio ~= "" and not result.commemoratioIsConcurrentOffice and occurrence.dropSimplexCommemorationAtVespers(result.rank, today.wrank0, result.comrank, commemoratioRule)
  local isEmberday = occurrence.emberday({
    day = day,
    month = month,
    year = year,
    dayname0 = weekname,
    winnerRankText = winnerRankText,
    commemoratioRankText = (result.commemoratio ~= "" and commemoratioRankText or "")
  })
  result.duplex = occurrence.decideDuplex(tostring(wrank0) .. " " .. tostring(wclass))
  result.laudesScheme = occurrence.decideLaudesScheme({
    dayofweek = dayofweek,
    dayname0 = weekname,
    winnerPath = result.winner,
    winnerRankText = winnerRankText,
    winnerRule = winnerRule,
    isEmberday = isEmberday
  })
  local winnerExtra = (splitAll(rtrim(winnerRankText), ";;"))[4] or ""
  local paschalTide = weekname:lower():find("pasc", 1, true) ~= nil
  result.communeType, result.communeFile = occurrence.extractCommon(winnerExtra, result.rank, version, paschalTide, latin)
  result.winnerRule = winnerRule
  result.winnerRankText = winnerRankText
  result.winnerName = wrank0
  result.isEmberday = isEmberday
  result.commemoratioRankText = (result.commemoratio ~= "" and commemoratioRankText or "")
  result.commemoratioRule = (result.commemoratio ~= "" and commemoratioRule or "")
  result.commemoentries = today.commemoentries
  result.ccommemoentries = { }
  if tomorrow ~= nil and result.vespera == 1 then
    local candidates = { }
    if tomorrow.commemoratio and tomorrow.commemoratio ~= "" then
      table.insert(candidates, tomorrow.commemoratio)
    end
    local _list_0 = (tomorrow.commemoentries or { })
    for _index_0 = 1, #_list_0 do
      local entry = _list_0[_index_0]
      if not (entry == tomorrow.commemoratio) then
        table.insert(candidates, entry)
      end
    end
    for _index_0 = 1, #candidates do
      local entry = candidates[_index_0]
      local ectx = occurrence.firstVesperaCtx(ctx, entry)
      if occurrence.commemorationKeptAtFirstVespers(latin, ectx, entry, tomorrow.wrank0, result.rank, version) then
        table.insert(result.ccommemoentries, entry)
      end
    end
  end
  result.scripturaRule = result.scripturaPath and (occurrence.readResolvedSection(latin, result.scripturaPath, "Rule", ctx) or "")
  result.winnerIsTomorrow = tomorrow ~= nil and result.winner == tomorrow.winner
  result.tomorrowWeekname = tweekname
  return result
end
local isSundayRankName
isSundayRankName = function(trank0_raw)
  local lower = (trank0_raw or ""):lower()
  local pos = lower:find("dominica", 1, true)
  while pos do
    local before = lower:sub(1, pos - 1)
    if not (before:match("de%s*$")) then
      return true
    end
    pos = lower:find("dominica", pos + 1, true)
  end
  return lower:find("trinitatis", 1, true) ~= nil
end
local isPrivilegedOffice
isPrivilegedOffice = function(c)
  return c.isSunday or c.rank >= 6 or (c.month == 12 and c.day >= 26) or (c.month == 1 and c.day == 1) or c.rank == 1.15 or c.rank == 2.1 or c.rank == 2.99 or c.rank == 3.9 or c.rank == 4.9 or occurrence.emberday({
    day = c.day,
    month = c.month,
    year = c.year,
    dayname0 = c.dayname0,
    winnerRankText = c.winnerRankText
  })
end
local isTemporalDayName
isTemporalDayName = function(rank_name)
  local lower = (rank_name or ""):lower()
  return concurrence.isDominicaFeriaOrOctava(lower) or lower:find("vigil", 1, true) ~= nil
end
occurrence.today = function(latin, version, day, month, year, hora)
  local weekname = date.getWeek(day, month, year, false, false)
  local dayofweek = date.dayOfWeek(day, month, year)
  local today = decideDay(latin, version, day, month, year, hora, weekname, dayofweek, false)
  if not (today) then
    return nil
  end
  local ctx = {
    version = version,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    hora = hora,
    missa = false,
    dayname = {
      weekname,
      "",
      ""
    }
  }
  local tomorrow = nil
  local tweekname = nil
  local finish
  finish = function(result)
    return finalize(result, today, tomorrow, latin, ctx, version, weekname, dayofweek, day, month, year, tweekname)
  end
  local lower_hora = (hora or ""):lower()
  local is_vesp_or_comp = (lower_hora:find("vespera", 1, true) or lower_hora:find("completorium", 1, true)) and true or false
  if not (is_vesp_or_comp) then
    return finish(stripDay(today))
  end
  local tmonth, tday, tyear = nextDate(month, day, year)
  tweekname = date.getWeek(day, month, year, true, false)
  local tdayofweek = date.dayOfWeek(tday, tmonth, tyear)
  tomorrow = decideDay(latin, version, tday, tmonth, tyear, hora, tweekname, tdayofweek, true)
  if not (tomorrow) then
    return finish(stripDay(today))
  end
  if today.commemorationPending then
    today.comrank = tomorrow.comrank
  end
  local ctrank0 = (tomorrow.trank0_raw or ""):lower()
  local is_sunday_tomorrow = isSundayRankName(ctrank0)
  if is_sunday_tomorrow and not ctrank0:find("dominica resurrectionis", 1, true) then
    if today.sanctoraloffice and not ((today.wrank0 or ""):lower():match("infra octavam nativitatis$")) then
      local entries = today.commemoentries or { }
      if entries[1] and entries[1]:lower():find("tempora", 1, true) then
        table.remove(entries, 1)
        if entries[1] then
          today.commemoratio = entries[1]
          local rank_text = occurrence.readResolvedSection(latin, entries[1], "Rank", ctx)
          local rank_fields = splitAll((rtrim((rank_text or ""))), ";;")
          today.comrank = tonumber(rank_fields[3]) or 0
        else
          today.commemoratio = ""
          today.comrank = 0
        end
      end
    else
      today.winner = ""
      today.rank = 0
    end
    today.trank0 = ""
    today.temporaRule = ""
  end
  local today_is_privileged = today.rank > 0 and isPrivilegedOffice({
    isSunday = isSundayRankName(today.wrank0),
    rank = today.rank,
    month = month,
    day = day,
    year = year,
    dayname0 = weekname,
    winnerRankText = today.winnerRankText
  })
  local npv = concurrence.noPrimaVespera({
    version = version,
    cRule = tomorrow.winnerRule,
    cName = tomorrow.wrank0,
    cNum = tomorrow.rank,
    cRankText = tomorrow.winnerRankText,
    winnerRankText = today.winnerRankText,
    weekname = "",
    winnerPath = today.winner,
    sanctoraloffice = today.sanctoraloffice,
    csanctoraloffice = tomorrow.sanctoraloffice,
    dayofweek = dayofweek
  })
  if npv then
    local effect = concurrence.applyNoPrimaVespera()
    return finish({
      winner = today.winner,
      rank = today.rank,
      vespera = effect.vespera,
      commemoratio = today.commemoratio,
      comrank = today.comrank,
      sanctoraloffice = today.sanctoraloffice,
      trank0 = today.trank0
    })
  end
  if (not today.sanctoraloffice) and (not tomorrow.sanctoraloffice) then
    local d = concurrence.decideTwoTempora({
      crank = tomorrow.rank,
      rank = today.rank,
      temporaRule = today.temporaRule,
      comrank = today.comrank,
      ccomrank = tomorrow.comrank,
      cwinnerRule = tomorrow.winnerRule,
      todayIsPrivileged = today_is_privileged
    })
    if d.winnerBecomesTomorrow then
      local tomorrow_rank_name = ctrank0 ~= "" and ctrank0 or ((tomorrow.wrank0 or ""):lower())
      local commemorates_today = d.keepCommemoration and today_is_privileged and not isTemporalDayName(tomorrow_rank_name)
      return finish({
        winner = tomorrow.winner,
        rank = d.rank,
        vespera = d.vespera,
        commemoratio = commemorates_today and today.winner or (d.keepCommemoration and today.commemoratio or ""),
        comrank = commemorates_today and today.rank or (d.keepCommemoration and today.comrank or 0),
        sanctoraloffice = today.sanctoraloffice,
        commemoratioIsConcurrentOffice = commemorates_today
      })
    else
      return finish({
        winner = today.winner,
        rank = d.rank,
        vespera = d.vespera,
        commemoratio = today.commemoratio,
        comrank = today.comrank,
        sanctoraloffice = today.sanctoraloffice
      })
    end
  end
  local tomorrow_is_privileged = isPrivilegedOffice({
    isSunday = is_sunday_tomorrow,
    rank = tomorrow.rank,
    month = tmonth,
    day = tday,
    year = tyear,
    dayname0 = tweekname,
    winnerRankText = tomorrow.winnerRankText
  })
  local is_defunctorum = (today.winnerRule or ""):lower():find("ex c9", 1, true) ~= nil or (today.winnerRule or ""):lower():find("defunctorum", 1, true) ~= nil
  local keeps_i_class_vespers = version:find("196", 1, true) and today.sanctoraloffice and today.rank >= 6 and not is_defunctorum
  if keeps_i_class_vespers then
    return finish({
      winner = today.winner,
      rank = today.rank,
      vespera = 3,
      commemoratio = tomorrow_is_privileged and tomorrow.winner or "",
      comrank = tomorrow_is_privileged and today.comrank or 0,
      sanctoraloffice = today.sanctoraloffice,
      trank0 = today.trank0,
      commemoratioIsConcurrentOffice = tomorrow_is_privileged and true or false
    })
  end
  local ac = concurrence.decideACapitulo({
    version = version,
    dayofweek = dayofweek,
    rank = today.rank,
    crank = tomorrow.rank,
    winnerRankText = today.winnerRankText,
    cwinnerRankText = tomorrow.winnerRankText,
    winnerRule = today.winnerRule,
    cwinnerRule = tomorrow.winnerRule,
    winnerPath = today.winner,
    cwinnerPath = tomorrow.winner,
    wrank0 = today.wrank0,
    cwrank0 = tomorrow.wrank0,
    dayname0 = weekname,
    comrank = today.comrank,
    trank0 = today.trank0
  })
  local result
  local _exp_0 = ac.case
  if "drop_tomorrow" == _exp_0 then
    result = {
      winner = today.winner,
      rank = today.rank,
      vespera = ac.vespera,
      commemoratio = today.commemoratio,
      comrank = today.comrank,
      sanctoraloffice = today.sanctoraloffice,
      trank0 = today.trank0
    }
  elseif "vespera_sequenti" == _exp_0 then
    result = {
      winner = tomorrow.winner,
      rank = ac.rank,
      vespera = ac.vespera,
      commemoratio = ac.keepCommemoration and today.commemoratio or "",
      comrank = ac.keepCommemoration and today.comrank or 0,
      sanctoraloffice = today.sanctoraloffice
    }
  elseif "vespera_praecedenti" == _exp_0 then
    result = {
      winner = today.winner,
      rank = today.rank,
      vespera = ac.vespera,
      commemoratio = tomorrow.winner,
      comrank = today.comrank,
      sanctoraloffice = today.sanctoraloffice,
      trank0 = today.trank0,
      commemoratioIsConcurrentOffice = true
    }
  elseif "tomorrow_outranks" == _exp_0 then
    result = {
      winner = tomorrow.winner,
      rank = ac.rank,
      vespera = ac.vespera,
      commemoratio = today.winner,
      comrank = today.comrank,
      sanctoraloffice = today.sanctoraloffice,
      trank0 = today.trank0,
      commemoratioIsConcurrentOffice = true
    }
  end
  return finish(result)
end
occurrence.winnerForDay = function(latin, version, day, month, year, hora)
  if hora == nil then
    hora = ""
  end
  local weekname = date.getWeek(day, month, year, false, false)
  local dayofweek = date.dayOfWeek(day, month, year)
  return decideDay(latin, version, day, month, year, hora, weekname, dayofweek, false, true)
end
local hourPreviewSections
hourPreviewSections = function(hora)
  local h = hora and hora ~= "" and hora or "Laudes"
  return {
    "Ant " .. tostring(h),
    "Capitulum " .. tostring(h),
    "Oratio"
  }
end
occurrence.previewHourText = function(latin, file, ctx)
  local parts = { }
  local _list_0 = hourPreviewSections(ctx.hora)
  for _index_0 = 1, #_list_0 do
    local key = _list_0[_index_0]
    local text = occurrence.readResolvedSection(latin, file, key, ctx)
    if text and text ~= "" then
      table.insert(parts, "[" .. tostring(key) .. "]\n" .. tostring(text))
    end
  end
  return table.concat(parts, "\n")
end
occurrence.previewPsalmody = function(latin, dayofweek, hora, ctx, scheme)
  local suffixes
  if hora == "Vespera" then
    suffixes = {
      "Vespera"
    }
  elseif scheme == 1 or scheme == 2 then
    suffixes = {
      "Laudes" .. tostring(scheme)
    }
  else
    suffixes = {
      "Laudes1",
      "Laudes2"
    }
  end
  local parts = { }
  for _index_0 = 1, #suffixes do
    local suffix = suffixes[_index_0]
    local key = "Day" .. tostring(dayofweek) .. " " .. tostring(suffix)
    local text = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi major", key, ctx)
    if text and text ~= "" then
      table.insert(parts, "[" .. tostring(key) .. "]\n" .. tostring(text))
    end
  end
  return table.concat(parts, "\n")
end
occurrence.emberday = function(c)
  local dayofweek = date.dayOfWeek(c.day, c.month, c.year)
  if dayofweek < 3 or dayofweek == 4 then
    return false
  end
  local dayname0 = (c.dayname0 or ""):lower()
  if dayname0:find("adv3", 1, true) or dayname0:find("quad1", 1, true) or dayname0:find("pasc7", 1, true) then
    return true
  end
  if c.month ~= 9 then
    return false
  end
  local winnerRankText = (c.winnerRankText or ""):lower()
  local commemoratioRankText = (c.commemoratioRankText or ""):lower()
  return containsAny(winnerRankText, {
    "quatuor",
    "quattuor"
  }) or containsAny(commemoratioRankText, {
    "quatuor",
    "quattuor"
  })
end
occurrence.decideLaudesScheme = function(c)
  local dayname0 = (c.dayname0 or ""):lower()
  local winnerPath = (c.winnerPath or ""):lower()
  local winnerRankText = (c.winnerRankText or ""):lower()
  local winnerRule = (c.winnerRule or ""):lower()
  local penitential = (dayname0:find("adv", 1, true) and c.dayofweek ~= 0) or dayname0:find("quad", 1, true) or (c.isEmberday and not dayname0:find("pasc", 1, true))
  if penitential and winnerPath:find("tempora", 1, true) and not containsAny(winnerRankText, {
    "beatæ mariæ",
    "sanctæ mariæ"
  }) then
    return 2
  elseif winnerRule:find("laudes 2", 1, true) then
    return 2
  else
    return 1
  end
end
occurrence.restrictCommemoration = function(c)
  local version = c.version or ""
  local is_1960 = version:find("1960", 1, true) ~= nil
  local is_196 = version:find("196", 1, true) ~= nil
  local winnerPath = (c.winnerPath or ""):lower()
  local winnerRule = (c.winnerRule or ""):lower()
  if winnerPath:find("sancti", 1, true) and winnerRule:find("tempora none", 1, true) then
    return true
  end
  if is_1960 and winnerRule:find("no sunday commemoratio", 1, true) and c.dayofweek == 0 then
    return true
  end
  local commemoratioPath = c.commemoratioPath or ""
  if commemoratioPath ~= "" then
    local commemoratioRule = (c.commemoratioRule or ""):lower()
    if is_1960 and winnerRule:find("festum domini", 1, true) and commemoratioRule:find("festum domini", 1, true) then
      return true
    end
    if is_196 and commemoratioPath:lower():find("06-28", 1, true) and c.dayofweek == 0 then
      return true
    end
  end
  return false
end
local TITLE_ACCENTS = {
  ["á"] = "a",
  ["à"] = "a",
  ["â"] = "a",
  ["ä"] = "a",
  ["ã"] = "a",
  ["å"] = "a",
  ["é"] = "e",
  ["è"] = "e",
  ["ê"] = "e",
  ["ë"] = "e",
  ["í"] = "i",
  ["ì"] = "i",
  ["î"] = "i",
  ["ï"] = "i",
  ["ó"] = "o",
  ["ò"] = "o",
  ["ô"] = "o",
  ["ö"] = "o",
  ["õ"] = "o",
  ["ú"] = "u",
  ["ù"] = "u",
  ["û"] = "u",
  ["ü"] = "u",
  ["ý"] = "y",
  ["ÿ"] = "y",
  ["ñ"] = "n",
  ["ç"] = "c"
}
local foldTitle
foldTitle = function(text)
  local s = text or ""
  s = s:gsub("Æ", "AE")
  s = s:gsub("æ", "ae")
  s = s:gsub("Œ", "OE")
  s = s:gsub("œ", "oe")
  s = s:lower()
  for src, dst in pairs(TITLE_ACCENTS) do
    s = s:gsub(src, dst)
  end
  s = s:gsub("j", "i")
  return s
end
local hasPhrase
hasPhrase = function(text, phrase)
  local pos = text:find(phrase, 1, true)
  while pos do
    local before_ok = pos == 1 or not text:sub(pos - 1, pos - 1):match("%a")
    local after = pos + #phrase
    local after_ok = after > #text or not text:sub(after, after):match("%a")
    if before_ok and after_ok then
      return true
    end
    pos = text:find(phrase, pos + 1, true)
  end
  return false
end
local hasLatinStem
hasLatinStem = function(text, stem)
  local start = 1
  while true do
    local pos = text:find(stem, start, true)
    if not (pos) then
      return false
    end
    if pos == 1 or not text:sub(pos - 1, pos - 1):match("%a") then
      return true
    end
    start = pos + 1
  end
end
local rankName
rankName = function(rankText)
  return splitAll(rankText or "", ";;")[1] or ""
end
local PRIVILEGED_FERIA_STEMS = {
  "advent",
  "quadragesim",
  "passion"
}
local PRIVILEGED_FERIA_PHRASES = {
  "post cineres"
}
local QUATTUOR_TEMPORUM_SEPTEMBRIS = "quattuor temporum septembris"
local isPrivilegedFeriaName
isPrivilegedFeriaName = function(name)
  if not (name:find("feria", 1, true) or name:find("sabbato", 1, true)) then
    return false
  end
  if hasPhrase(name, QUATTUOR_TEMPORUM_SEPTEMBRIS) then
    return true
  end
  for _index_0 = 1, #PRIVILEGED_FERIA_STEMS do
    local stem = PRIVILEGED_FERIA_STEMS[_index_0]
    if hasLatinStem(name, stem) then
      return true
    end
  end
  for _index_0 = 1, #PRIVILEGED_FERIA_PHRASES do
    local phrase = PRIVILEGED_FERIA_PHRASES[_index_0]
    if hasPhrase(name, phrase) then
      return true
    end
  end
  return false
end
local isChristmasOctaveDay
isChristmasOctaveDay = function(lower_path, name, rank)
  if name:find("infra octavam nativitatis", 1, true) then
    return true
  end
  local withinOctave
  withinOctave = function(pattern)
    local d = lower_path:match(pattern)
    return d and tonumber(d) >= 26 and tonumber(d) <= 31
  end
  if withinOctave("^tempora%a*/nat(%d%d)") then
    return true
  end
  return withinOctave("^sancti%a*/12%-(%d%d)") and rank >= 5
end
occurrence.isPrivilegedCommemoration = function(commemoratioPath, rankText)
  local lower_path = (commemoratioPath or ""):lower()
  local isTempora = lower_path:match("^tempora%a*/") ~= nil
  local folded = foldTitle(rtrim(rankText or ""))
  local name = foldTitle(rtrim(rankName(rankText)))
  local rank = tonumber((splitAll(folded, ";;"))[3]) or 0
  if occurrence.isSundayOffice(rankText) then
    return true
  end
  if rank >= 6 then
    return true
  end
  if isChristmasOctaveDay(lower_path, name, rank) then
    return true
  end
  if not (isTempora) then
    return false
  end
  if isPrivilegedFeriaName(name) then
    return true
  end
  return false
end
local isTemporalOfficeName
isTemporalOfficeName = function(name)
  local low = foldTitle(name)
  if concurrence.isDominicaFeriaOrOctava(low) then
    return true
  end
  return containsAny(low, {
    "vigil",
    "sabbato",
    "quatuor temporum",
    "quattuor temporum",
    "octav",
    "hebdomad"
  })
end
local LORD_FEAST_TITLES = {
  "nativitate domini",
  "octava nativitatis domini",
  "octavae nativitatis domini",
  "epiphania domini",
  "ascensione domini",
  "sanctissimae trinitatis",
  "corporis christi",
  "sacratissimi cordis",
  "christi regis",
  "sanctissimi nominis iesu",
  "sanctae familiae",
  "baptismatis domini",
  "purificatione",
  "transfiguratione domini",
  "sanctae crucis",
  "pretiosissimi sanguinis"
}
local LORD_FEAST_TITLES_LOOKING_TEMPORAL = {
  "sanctissimae trinitatis",
  "octava nativitatis domini",
  "octavae nativitatis domini"
}
local hasWholeWord
hasWholeWord = function(text, word)
  return (text or ""):lower():find("%f[%a]" .. word .. "%f[%A]") ~= nil
end
occurrence.isFestumDomini = function(rankText, rule)
  local name = rankName(rankText)
  local low = foldTitle(name)
  for _index_0 = 1, #LORD_FEAST_TITLES_LOOKING_TEMPORAL do
    local phrase = LORD_FEAST_TITLES_LOOKING_TEMPORAL[_index_0]
    if hasPhrase(low, phrase) then
      return true
    end
  end
  if isTemporalOfficeName(name) then
    return false
  end
  if foldTitle(rule):find("festum domini", 1, true) then
    return true
  end
  for _index_0 = 1, #LORD_FEAST_TITLES do
    local phrase = LORD_FEAST_TITLES[_index_0]
    if hasPhrase(low, phrase) then
      return true
    end
  end
  return false
end
occurrence.isSundayOffice = function(rankText)
  return hasWholeWord((rankName(rankText)), "dominica")
end
occurrence.excludesCommemoration112 = function(winnerRankText, winnerRule, commemoratioRankText, commemoratioRule)
  local winner_lord = occurrence.isFestumDomini(winnerRankText, winnerRule)
  local comm_lord = occurrence.isFestumDomini(commemoratioRankText, commemoratioRule)
  if winner_lord and comm_lord then
    return true
  end
  return (occurrence.isSundayOffice(winnerRankText) and comm_lord) or (winner_lord and occurrence.isSundayOffice(commemoratioRankText))
end
occurrence.decideDuplex = function(winnerNameAndClass)
  local nc = (winnerNameAndClass or ""):lower()
  if nc ~= "" and not nc:find("duplex", 1, true) then
    return 1
  elseif nc:find("semiduplex", 1, true) then
    return 2
  else
    return 3
  end
end
local formatVerseLine
formatVerseLine = function(line)
  line = line:gsub("^(%d+:%d+[a-z]?)", "/:%1:/")
  line = line:gsub("(%(%d+[a-z]?%))", "/:%1:/")
  line = line:gsub("(%b())", "/:%1:/")
  line = line:gsub(" ‡ ", " † ")
  return line
end
local depunct
depunct = function(item)
  item = item:gsub("[%.,:%?!\"';%*%(%)]", "")
  local _list_0 = {
    {
      "á",
      "a"
    },
    {
      "Á",
      "a"
    },
    {
      "é",
      "e"
    },
    {
      "É",
      "e"
    },
    {
      "í",
      "i"
    },
    {
      "ó",
      "o"
    },
    {
      "ö",
      "o"
    },
    {
      "õ",
      "o"
    },
    {
      "Ó",
      "o"
    },
    {
      "Ö",
      "o"
    },
    {
      "Ô",
      "o"
    },
    {
      "ú",
      "u"
    },
    {
      "ü",
      "u"
    },
    {
      "û",
      "u"
    },
    {
      "Ú",
      "u"
    },
    {
      "Ü",
      "u"
    },
    {
      "Û",
      "u"
    },
    {
      "æ",
      "ae"
    },
    {
      "œ",
      "oe"
    }
  }
  for _index_0 = 1, #_list_0 do
    local pair = _list_0[_index_0]
    item = item:gsub(pair[1], pair[2])
  end
  item = item:gsub("J", "I"):gsub("j", "i")
  return item
end
local getantcross
getantcross = function(psalmline, antline)
  local pwords
  do
    local _accum_0 = { }
    local _len_0 = 1
    for w in psalmline:gmatch("%S+") do
      _accum_0[_len_0] = w
      _len_0 = _len_0 + 1
    end
    pwords = _accum_0
  end
  local awords
  do
    local _accum_0 = { }
    local _len_0 = 1
    for w in antline:gmatch("%S+") do
      _accum_0[_len_0] = w
      _len_0 = _len_0 + 1
    end
    awords = _accum_0
  end
  local out = { }
  local pind, aind = 1, 1
  while aind <= #awords and pind <= #pwords do
    local _continue_0 = false
    repeat
      local item1 = depunct(pwords[pind])
      pind = pind + 1
      if item1 == "" then
        table.insert(out, pwords[pind - 1])
        _continue_0 = true
        break
      end
      local item2 = depunct(awords[aind])
      aind = aind + 1
      if item2 == "" then
        pind = pind - 1
        _continue_0 = true
        break
      end
      if not (item1:lower():find(item2:lower(), 1, true)) then
        return psalmline
      end
      table.insert(out, pwords[pind - 1])
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if aind <= #awords and pind > #pwords then
    return psalmline
  end
  while pind <= #pwords and depunct(pwords[pind]) == "" do
    table.insert(out, pwords[pind])
    pind = pind + 1
  end
  table.insert(out, "/:‡:/")
  while pind <= #pwords do
    table.insert(out, pwords[pind])
    pind = pind + 1
  end
  return " " .. table.concat(out, " ")
end
local applyAntCross
applyAntCross = function(lines, antline, psnum)
  if not (antline and antline ~= "" and psnum ~= 232 and lines[1]) then
    return lines
  end
  local prefix, rest = lines[1]:match("^(%d+:%d+[a-z]? )(.*)$")
  if not (prefix) then
    return lines
  end
  lines[1] = prefix .. getantcross(rest, antline)
  if lines[1]:sub(-#"/:‡:/") == "/:‡:/" then
    lines[1] = lines[1]:sub(1, -(#"/:‡:/" + 1))
    if lines[2] then
      lines[2] = lines[2]:gsub("^(%d+:%d+[a-z]? )", "%1/:‡:/ ", 1)
    end
  end
  return lines
end
occurrence.antWithCross = function(ant, psalmText)
  if not (psalmText and psalmText:find("‡", 1, true)) then
    return ant
  end
  return tostring(ant) .. " /:‡:/"
end
local parsePsalmRef
parsePsalmRef = function(ref)
  ref = ref:gsub("%s", "")
  ref = ref:gsub("'", "")
  local n, a, asuf, b, bsuf = ref:match("^(%d+)%((%d+)([a-z]?).-%d*%-(%d+)([a-z]?)")
  if n then
    return {
      n = tonumber(n),
      v1 = tonumber(a),
      v2 = tonumber(b),
      v1suf = (asuf and asuf ~= "") and asuf or nil,
      v2suf = (bsuf and bsuf ~= "") and bsuf or nil
    }
  end
  local num = ref:match("^(%d+)")
  return num and {
    n = tonumber(num)
  } or nil
end
occurrence.triduumGloriaOmitted = function(dayname0, dayofweek, vespera)
  if vespera == 1 then
    return false
  end
  return ((dayname0 or ""):lower():find("quad6", 1, true)) ~= nil and (dayofweek or 0) > 3
end
occurrence.triduumGloria1Omitted = function(dayname0, winnerPath, rule)
  local dn = (dayname0 or ""):lower()
  if not ((dn:find("quad5", 1, true)) or (dn:find("quad6", 1, true))) then
    return false
  end
  local wp = (winnerPath or ""):lower()
  if wp:find("sancti", 1, true) then
    return false
  end
  local rl = (rule or ""):lower()
  if rl:find("gloria responsory", 1, true) then
    return false
  end
  return true
end
local psalmHeading
psalmHeading = function(lines, psnum, v1, v2, v1suf, v2suf)
  v1suf = v1suf or ""
  v2suf = v2suf or ""
  local title = nil
  local source = nil
  if psnum > 150 and psnum < 300 and #lines > 0 then
    title, source = lines[1]:match("^%((.-) %* (.-)%)%s*$")
    if title then
      table.remove(lines, 1)
      if v1 then
        local src_prefix = source:match("^([^:]*)%:")
        if src_prefix then
          source = tostring(src_prefix) .. ":" .. tostring(v1) .. tostring(v1suf) .. "-" .. tostring(v2) .. tostring(v2suf)
        end
      end
    end
  end
  local counter_text = ""
  if not (psnum > 230 and psnum < 234) then
    occurrence.psalm_counter = occurrence.psalm_counter + 1
    counter_text = " [" .. tostring(occurrence.psalm_counter) .. "]"
  end
  local base
  if title then
    base = title
  else
    base = "Psalmus " .. tostring(psnum)
  end
  local range
  if not title and v1 then
    range = "(" .. tostring(v1) .. tostring(v1suf) .. "-" .. tostring(v2) .. tostring(v2suf) .. ")"
  else
    range = ""
  end
  local out = "!" .. tostring(base) .. tostring(range) .. tostring(counter_text)
  if source then
    out = out .. "\n!" .. tostring(source)
  end
  return out
end
occurrence.previewPsalm = function(latin, psnum, ctx, v1, v2, v1suf, v2suf, antline)
  local lines = latin:read("Psalterium/Psalmorum/Psalm" .. tostring(psnum) .. ".txt")
  if #lines == 0 then
    return ""
  end
  v1suf = v1suf or ""
  v2suf = v2suf or ""
  local heading = psalmHeading(lines, psnum, v1, v2, v1suf, v2suf)
  local selected = { }
  local in_range = not v1
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    local num, suf = line:match("^%d+:(%d+)([a-z]?)")
    local verse_start = tonumber(num) or 0
    suf = suf or ""
    if v1 and not in_range and (verse_start > v1 or (verse_start == v1 and suf >= v1suf)) then
      in_range = true
    end
    if v1 and in_range and (verse_start > v2 or (verse_start == v2 and v2suf ~= "" and suf > v2suf)) then
      break
    end
    if in_range then
      table.insert(selected, line)
    end
  end
  applyAntCross(selected, antline, psnum)
  local parts = {
    heading
  }
  for _index_0 = 1, #selected do
    local line = selected[_index_0]
    table.insert(parts, formatVerseLine(line))
  end
  if psnum == 210 then
    return table.concat(parts, "\n")
  end
  if occurrence.triduumGloriaOmitted((ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)) then
    table.insert(parts, "Gloria omittitur")
  elseif ctx and ctx.requiemGloria then
    local req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
    if req ~= "" then
      table.insert(parts, req)
    end
  else
    local gloria = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria", ctx) or "")
    if gloria ~= "" then
      table.insert(parts, gloria)
    end
  end
  local out = table.concat(parts, "\n")
  if psnum == 94 and antline and antline ~= "" then
    out = out:gsub("%$ant", function()
      return "Ant. " .. tostring(antline)
    end)
  end
  return out
end
occurrence.previewMatinsPsalmLine = function(latin, line, ctx, deferClosing)
  local ant, raw = line:match("^(.-);;(.+)$")
  if not (raw) then
    return line
  end
  local ref = parsePsalmRef(raw)
  if not (ref) then
    return line
  end
  ant = rtrim(ant or "")
  if occurrence.alleluiaRequired((ctx and ctx.dayname0), nil) and ant ~= "" then
    ant = occurrence.ensureSingleAlleluia(ant)
  end
  local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, ref.n, ctx, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant)
  if not (ps_ok and ps_text and ps_text ~= "") then
    return line
  end
  if ant == "" then
    return ps_text
  end
  local closing = rtrim((ant:gsub("%*%s*", "")))
  local opening = "Ant. " .. tostring(occurrence.antWithCross(ant, ps_text)) .. "\n" .. tostring(ps_text)
  if deferClosing then
    return opening, closing
  end
  return tostring(opening) .. "\nAnt. " .. tostring(closing)
end
occurrence.previewMatinsPsalmGroup = function(latin, lines, ctx)
  local parts, lastant = { }, nil
  for _index_0 = 1, #lines do
    local _continue_0 = false
    repeat
      local line = lines[_index_0]
      if not (line and line ~= "") then
        _continue_0 = true
        break
      end
      local text, closing = occurrence.previewMatinsPsalmLine(latin, line, ctx, true)
      if not (text and text ~= "") then
        _continue_0 = true
        break
      end
      if closing then
        if lastant then
          table.insert(parts, "Ant. " .. tostring(lastant))
        end
        lastant = closing
      elseif not line:find(";;", 1, true) then
        if lastant then
          table.insert(parts, "Ant. " .. tostring(lastant))
        end
        lastant = nil
      end
      table.insert(parts, text)
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if lastant then
    table.insert(parts, "Ant. " .. tostring(lastant))
  end
  return parts
end
occurrence.psalmNumbersForDay = function(latin, dayofweek, suffix, ctx)
  local key = "Day" .. tostring(dayofweek) .. " " .. tostring(suffix)
  local raw = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi major", key, ctx)
  if not (raw and raw ~= "") then
    return { }
  end
  local numbers = { }
  for m in raw:gmatch(";;([^;\n]+)") do
    local ref = parsePsalmRef(m)
    if ref then
      table.insert(numbers, ref)
    end
  end
  return numbers
end
occurrence.extractCommon = function(commonField, officeRank, version, paschalTide, latin)
  if not (commonField and commonField ~= "") then
    return "", ""
  end
  local is_trident = version:lower():find("trident", 1, true) ~= nil
  local prefix, rest = commonField:match("^%s*(%a+)%s*(.-)%s*$")
  if not (prefix) then
    return "", ""
  end
  local lower_prefix = prefix:lower()
  if not (lower_prefix == "ex" or lower_prefix == "vide") then
    return "", ""
  end
  local code = rest:match("^(C%d+%a*%-?[12]?)")
  if code then
    local communetype = is_trident and officeRank >= 2 and "ex" or lower_prefix
    local commune = code
    if paschalTide and latin then
      local base = office.subdirname("Commune", version)
      if latin:exists((base .. commune .. "p.txt")) then
        commune = commune .. "p"
      end
    end
    return communetype, office.subdirname("Commune", version) .. commune .. ".txt"
  end
  local sancti_rest = rest:match("^[Ss]ancti%a*/(.-)%s*$")
  if sancti_rest then
    local communetype = is_trident and "ex" or lower_prefix
    return communetype, office.subdirname("Sancti", version) .. sancti_rest .. ".txt"
  end
  local name = rest:gsub("^Tempora%a*/", "")
  local communetype = is_trident and "ex" or lower_prefix
  local commune
  if containsAny(name:lower(), {
    "sancti",
    "commune"
  }) then
    commune = name .. ".txt"
  else
    commune = office.subdirname("Tempora", version) .. name .. ".txt"
  end
  return communetype, commune
end
occurrence.lastPropriumSource = 0
occurrence.getProprium = function(latin, sectionName, c, ctx)
  occurrence.lastPropriumSource = 0
  local winnerText = occurrence.readResolvedSection(latin, c.winnerPath, sectionName, ctx)
  if winnerText and winnerText ~= "" then
    occurrence.lastPropriumSource = ((c.winnerPath or ""):find("Sancti", 1, true) and 3 or 2)
    return rtrim(winnerText)
  end
  local communeType = c.communeType or ""
  if communeType == "" then
    return nil
  end
  if not (communeType == "ex" or c.followVide) then
    return nil
  end
  local cn = c.communeFile or ""
  if cn == "" then
    return nil
  end
  local substitute
  local _exp_0 = sectionName
  if "Nocturn 1 Versum" == _exp_0 then
    substitute = "Versum 1"
  elseif "Responsory TertiaM" == _exp_0 then
    substitute = "Nocturn 1 Versum"
  elseif "Versum Tertia" == _exp_0 or "Responsory SextaM" == _exp_0 then
    substitute = "Nocturn 2 Versum"
  elseif "Versum Sexta" == _exp_0 or "Responsory NonaM" == _exp_0 then
    substitute = "Nocturn 3 Versum"
  elseif "Versum Nona" == _exp_0 then
    substitute = "Versum 2"
  end
  local ndot
  ndot = function(t)
    if not (t and t:find("N%.")) then
      return t
    end
    local wname = occurrence.readResolvedSection(latin, c.winnerPath, "Name", ctx)
    if not (wname and wname ~= "") then
      return t
    end
    return occurrence.replaceNdot(t, wname)
  end
  local hops = 0
  while hops < 5 do
    hops = hops + 1
    local base = cn:gsub("%.txt$", "")
    local text = occurrence.readResolvedSection(latin, base, sectionName, ctx)
    if text and text ~= "" then
      occurrence.lastPropriumSource = 4
      return ndot(rtrim(text))
    end
    if substitute and base:match("Commune/C") then
      local subtext = occurrence.readResolvedSection(latin, base, substitute, ctx)
      if subtext and subtext ~= "" then
        occurrence.lastPropriumSource = 4
        return ndot(rtrim(subtext))
      end
    end
    if base:match("Commune/C") then
      return nil
    end
    local rankText = occurrence.readResolvedSection(latin, base, "Rank", ctx) or ""
    local fields = splitAll(rtrim(rankText), ";;")
    local nested = fields[4] or ""
    if nested == "" then
      return nil
    end
    local ctype2, cfile2 = occurrence.extractCommon(nested, 0, c.version, false, latin)
    if cfile2 == "" or (ctype2 == "vide" and not c.followVide) then
      return nil
    end
    cn = cfile2
  end
  return nil
end
occurrence.previewMatinsResponsory = function(latin, n, c, ctx)
  local ltype1960 = occurrence.lectioLtype1960(c.rank, c.winnerPath, c.winnerRule, c.winnerRankText)
  local na = n
  if na == 3 and c.dayofweek == 0 then
    local dn = (c.dayname0 or ""):lower()
    local advQuad = (dn:find("adv", 1, true) or dn:find("quad", 1, true)) ~= nil
    local isTempora = (((c.winnerPath or ""):lower()):find("tempora", 1, true)) ~= nil
    if advQuad and isTempora and (c.version or ""):find("1960", 1, true) then
      na = 9
    end
  end
  if occurrence.contractScripture(n, true, c.version, c.votive, c.communeFile, ltype1960, c.winnerRule) then
    na = 3
  end
  local oct = occurrence.decideNatOctaveResponsory(latin, n, c, ctx)
  if oct and oct ~= "" then
    return oct
  end
  local key1960 = "Responsory" .. tostring(na) .. " 1960"
  local key = "Responsory" .. tostring(na)
  local is1960 = (c.version or ""):find("196", 1, true) ~= nil
  local wPath
  if c.lectioSource == "scriptura" and c.scripturaPath then
    wPath = c.scripturaPath
  else
    wPath = c.winnerPath
  end
  if is1960 then
    local s = occurrence.readResolvedSection(latin, wPath, key1960, ctx)
    if s and s ~= "" then
      return rtrim(s)
    end
  end
  local rule = (c.winnerRule or ""):lower()
  local winnerHasKey = occurrence.readResolvedSection(latin, c.winnerPath, key, ctx) ~= nil
  if rule:find("responsory feria", 1, true) or (is1960 and rule:find("scriptura1960", 1, true) and not winnerHasKey) then
    local s = c.scripturaPath and occurrence.readResolvedSection(latin, c.scripturaPath, key, ctx)
    if not (s and s ~= "") then
      local lec = c.scripturaPath and occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio" .. tostring(na), ctx)
      local marker = lec and lec:match("\n_(.-)\n")
      s = marker and "_" .. tostring(marker) or nil
    end
    if not (s and s ~= "") then
      s = c.scripturaPath and is1960 and occurrence.readResolvedSection(latin, c.scripturaPath, key1960, ctx)
    end
    if s and s ~= "" then
      return rtrim(s)
    end
  elseif wPath ~= c.winnerPath then
    local s = occurrence.readResolvedSection(latin, c.winnerPath, key, ctx)
    if s and s ~= "" then
      return rtrim(s)
    end
    s = occurrence.readResolvedSection(latin, wPath, key, ctx)
    if s and s ~= "" then
      return rtrim(s)
    end
  else
    local s = occurrence.getProprium(latin, key, c, ctx)
    if s and s ~= "" then
      return rtrim(s)
    end
  end
  if (c.winnerPath or ""):find("C9", 1, true) and na == 9 then
    na = 91
  end
  local naKey = "Responsory" .. tostring(na)
  local s = occurrence.readResolvedSection(latin, c.winnerPath, naKey, ctx)
  if s and s ~= "" then
    return rtrim(s)
  end
  local cn = c.communeFile or ""
  if cn ~= "" then
    s = occurrence.readResolvedSection(latin, (cn:gsub("%.txt$", "")), naKey, ctx)
    if s and s ~= "" then
      return rtrim(s)
    end
  end
  if c.dayofweek == 6 then
    if c.scripturaPath then
      local _list_0 = {
        "Responsory" .. na,
        "Responsory" .. na .. " 1960",
        "Responsory" .. (na == 3 and 1 or na)
      }
      for _index_0 = 1, #_list_0 do
        local k = _list_0[_index_0]
        s = occurrence.readResolvedSection(latin, c.scripturaPath, k, ctx)
        if s and s ~= "" then
          return rtrim(s)
        end
      end
    end
    if c.communeFile then
      local commune_base = (c.communeFile):gsub("%.txt$", "")
      local _list_0 = {
        "Responsory" .. na,
        "Responsory" .. na .. " 1960"
      }
      for _index_0 = 1, #_list_0 do
        local k = _list_0[_index_0]
        s = occurrence.readResolvedSection(latin, commune_base, k, ctx)
        if s and s ~= "" then
          return rtrim(s)
        end
      end
    end
    local _list_0 = {
      "Psalterium/Special/Minor Special",
      "Psalterium/Common/Prayers",
      "Psalterium/Common/Minor Special"
    }
    for _index_0 = 1, #_list_0 do
      local extra_path = _list_0[_index_0]
      s = occurrence.readResolvedSection(latin, extra_path, "Responsory" .. na, ctx)
      if s and s ~= "" then
        return rtrim(s)
      end
      s = occurrence.readResolvedSection(latin, extra_path, "Responsory" .. na .. " 1960", ctx)
      if s and s ~= "" then
        return rtrim(s)
      end
    end
    local _list_1 = {
      "Responsory" .. na,
      "Responsory" .. (na == 1 and 2 or na == 2 and 1 or na == 3 and 2 or na),
      "Responsory1",
      "Responsory2",
      "Responsory3"
    }
    for _index_0 = 1, #_list_1 do
      local ref_key = _list_1[_index_0]
      local _list_2 = {
        "Psalterium/Common/Minor Special",
        "Tempora/" .. c.dayname0:gsub(" ", "-")
      }
      for _index_1 = 1, #_list_2 do
        local ref_path = _list_2[_index_1]
        s = occurrence.readResolvedSection(latin, ref_path, ref_key, ctx)
        if s and s ~= "" then
          return rtrim(s)
        end
      end
    end
  end
  return nil
end
local isAscensiontide
isAscensiontide = function(dn, dayofweek, winnerName)
  if dn:find("pasc6") then
    return true
  end
  return dn:find("pasc5", 1, true) and dayofweek > 3 and not (winnerName or ""):lower():match("^dominica")
end
local seasonNameForCapitulumMajor
seasonNameForCapitulumMajor = function(dn, dayofweek, winnerName)
  if dn:match("^quad[56]") then
    return "Quad5"
  end
  if dn:match("^quad") and not dn:match("^quadp") then
    return "Quad"
  end
  if isAscensiontide(dn, dayofweek, winnerName) then
    return "Asc"
  end
  if dn:match("^pasc[0-5]") then
    return "Pasch"
  end
  if dn:match("^pasc7") then
    return "Pent"
  end
  if dn:match("^adv") then
    return "Adv"
  end
  return ""
end
occurrence.gettemporaCapitulumMajor = function(dayname0, dayofweek, day, winnerName)
  local dn = (dayname0 or ""):lower()
  local tname = seasonNameForCapitulumMajor(dn, dayofweek, winnerName)
  if tname == "" then
    tname = (dayofweek == 0) and "Dominica" or "Feria"
  end
  if dn:match("^nat") then
    tname = (day >= 6 and day < 13) and "Epi" or "Nat"
  elseif dn:match("^epi[01]") and day < 14 then
    tname = "Epi"
  end
  return tname
end
occurrence.gettemporaInvitatorium = function(dayname0, dayofweek, day)
  local dn = (dayname0 or ""):lower()
  local tname
  if dn:match("^adv[34]") then
    tname = "Adv3"
  else
    tname = seasonNameForCapitulumMajor(dn, dayofweek, nil)
  end
  if tname == "Asc" or tname == "Pent" then
    tname = "Pasch"
  end
  if dn:match("^nat") then
    tname = (day >= 6 and day < 13) and "Epi" or "Nat"
  elseif dn:match("^epi[01]") and day < 14 then
    tname = "Epi"
  end
  return tname
end
occurrence.decideInvitatoriumIndex = function(tname, dayofweek, month, monthday)
  local i = (tname == "") and dayofweek or 0
  if i == 0 and tname == "" and (month < 4 or ((monthday or ""):match("^1%d%d%-"))) then
    i = 7
  end
  return i
end
occurrence.previewFallbackInvitatoriumAnt = function(latin, tname, index, ctx)
  local key = tname == "" and "Invit" or "Invit " .. tostring(tname)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Special/Matutinum Special", key, ctx)
  if not (text and text ~= "") then
    return nil
  end
  local lines = splitAll((rtrim(text)), "\n")
  local line = lines[index + 1]
  if not (line) then
    return nil
  end
  if tname == "" then
    local eq = line:find("=")
    if not (eq) then
      return nil
    end
    return rtrim((line:sub(eq + 1)):gsub("^%s+", ""))
  else
    return rtrim(line)
  end
end
occurrence.previewInvitatorium = function(latin, c, ctx, tname, index)
  local ant_ok, ant = pcall(occurrence.getProprium, latin, "Invit", c, ctx)
  if not (ant_ok) then
    ant = nil
  end
  local src = (ant and ant ~= "") and occurrence.lastPropriumSource or ((tname and tname ~= "") and 1 or 0)
  if not (ant and ant ~= "") then
    ant = occurrence.previewFallbackInvitatoriumAnt(latin, tname, index, ctx)
  end
  if not (ant and ant ~= "") then
    return nil, nil
  end
  ant = rtrim(ant)
  if not (ant:match("%p$")) then
    ant = tostring(ant) .. "."
  end
  if occurrence.alleluiaRequired(c.dayname0, c.votive) then
    ant = occurrence.ensureSingleAlleluia(ant)
  end
  local star = ant:find("*", 1, true)
  local ant1 = "Ant. " .. tostring(ant)
  local ant2
  if star then
    ant2 = "Ant. " .. tostring(rtrim(ant:sub(star + 1)))
  else
    ant2 = ant1
  end
  local doxology
  if occurrence.triduumGloria1Omitted((c and c.dayname0), (c and c.winnerPath), (c and c.winnerRule)) then
    doxology = "Gloria omittitur"
  elseif ctx and ctx.requiemGloria then
    doxology = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
  else
    doxology = "V. Glória Patri, et Fílio, * et Spirítui Sancto.\nR. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen."
  end
  local rule_inv2 = ((c and c.winnerRule) or ""):lower()
  local isInvit2 = rule_inv2:find("invit2", 1, true) ~= nil
  local verse1 = "Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei."
  if isInvit2 then
    verse1 = "Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro:"
  elseif src == 0 or src == 1 then
    local dn_inv = ((c and c.dayname0) or ""):lower()
    if (c and c.dayofweek) == 1 and (dn_inv:find("epi", 1, true) or dn_inv:find("pent", 1, true) or dn_inv:find("quadp", 1, true)) then
      verse1 = "Iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei."
    end
  end
  local verse_hodie = "Hódie, si vocem eius audiéritis, nolíte obduráre corda vestra, sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea."
  local ant2_before_ant1 = ant2
  local dn_inv3 = ((c and c.dayname0) or ""):lower()
  local rule_inv3 = ((c and c.winnerRule) or ""):lower()
  if not isInvit2 and dn_inv3:match("^quad[56]") and ((c and c.winnerPath) or ""):lower():find("tempora", 1, true) and not (rule_inv3:find("gloria responsory", 1, true) or rule_inv3:find("invit6", 1, true)) then
    verse_hodie = "Sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea."
    ant2_before_ant1 = nil
  end
  local invit_text = table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = {
      ant1,
      ant1,
      verse1,
      ant1,
      "Quóniam Deus magnus Dóminus, et Rex magnus super omnes deos, quóniam non repéllet Dóminus plebem suam: quia in manu eius sunt omnes fines terræ, et altitúdines móntium ipse cónspicit.",
      ant2,
      "Quóniam ipsíus est mare, et ipse fecit illud, et áridam fundavérunt manus eius /:(genuflectitur):/ veníte, adorémus, et procidámus ante Deum: plorémus coram Dómino, qui fecit nos, quia ipse est Dóminus, Deus noster; nos autem pópulus eius, et oves páscuæ eius.",
      ant1,
      verse_hodie,
      ant2,
      "Quadragínta annis próximus fui generatióni huic, et dixi: Semper hi errant corde, ipsi vero non cognovérunt vias meas: quibus iurávi in ira mea: Si introíbunt in réquiem meam.",
      ant1,
      doxology,
      ant2_before_ant1,
      ant1
    }
    for _index_0 = 1, #_list_0 do
      local l = _list_0[_index_0]
      if l then
        _accum_0[_len_0] = l
        _len_0 = _len_0 + 1
      end
    end
    return _accum_0
  end)(), "\n")
  return invit_text, src
end
occurrence.gettemporaHymnusMatutinum = function(dayname0, dayofweek, day)
  local dn = (dayname0 or ""):lower()
  local tname = seasonNameForCapitulumMajor(dn, dayofweek, nil)
  if tname == "Asc" or tname == "Pent" then
    tname = "Pasch"
  end
  if dn:match("^nat") then
    tname = (day >= 6 and day < 13) and "Epi" or "Nat"
  elseif dn:match("^epi[01]") and day < 14 then
    tname = "Epi"
  end
  return tname
end
occurrence.decideHymnusMatutinumFallbackName = function(tname, dayofweek, month, monthday)
  local fname = (tname ~= "") and "Hymnus " .. tostring(tname) or "Day" .. tostring(dayofweek) .. " Hymnus"
  if fname:lower() == "day0 hymnus" and (month < 4 or ((monthday or ""):match("^1%d%d%-"))) then
    fname = fname .. "1"
  end
  return fname
end
occurrence.previewHymnusMatutinumFallback = function(latin, fallbackName, ctx)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Special/Matutinum Special", fallbackName, ctx)
  return (text and text ~= "") and text or nil
end
occurrence.dayofweek2i = function(dayofweek)
  local i = (dayofweek and dayofweek ~= 0) and dayofweek or 1
  if i > 3 then
    i = i - 3
  end
  return i
end
occurrence.cujusQ = function(rule, communeFile, rankText)
  if (rule or ""):lower():find("quorum festum", 1, true) then
    return 1
  end
  local cf = (communeFile or ""):lower()
  if cf:find("c11", 1, true) or cf:find("08-15", 1, true) or cf:find("09-08", 1, true) or cf:find("12-08", 1, true) then
    return 4
  end
  local rt = (rankText or ""):lower()
  if rt:find("basilic", 1, true) then
    return -2
  end
  if rt:find("s. p. n. benedicti abbatis", 1, true) then
    return 5
  end
  local j = 0
  local isFemale = rt:find("virgin", 1, true) or rt:find("vidua", 1, true) or rt:find("viduæ", 1, true) or rt:find("poenitentis", 1, true) or rt:find("pœnitentis", 1, true) or rt:find("c6", 1, true) or rt:find("c7", 1, true)
  if isFemale and not rt:match("c[2-5]") then
    j = j + 2
  end
  if rt:find("ss.", 1, true) or rt:find("sanctorum", 1, true) or rt:find("sociorum", 1, true) then
    j = j + 1
  end
  return j
end
occurrence.decideNocturn3Benedictions = function(rankText, winnerPath, communeFile, dayofweek, rule)
  local rt = (rankText or ""):lower()
  local wp = (winnerPath or ""):lower()
  local isVigilQuattCiner = rt:find("vigil", 1, true) or rt:find("quatt", 1, true) or rt:find("ciner", 1, true)
  local isQuadPascPattern = wp:match("quad[1-5]%-[^0]") ~= nil or wp:find("quad6%-1") ~= nil or wp:find("pasc5%-1") ~= nil or wp:match("pasc[07]") ~= nil
  if isVigilQuattCiner or isQuadPascPattern then
    return "evangelica_first"
  end
  if rt:find("dominica", 1, true) then
    return "dominica_ev9"
  end
  local cf = (communeFile or ""):lower()
  local isSanctiAbbrev = wp:find("sancti", 1, true) and rt:match("%f[%a]ss?%.") ~= nil
  if isSanctiAbbrev or cf:find("c11", 1, true) then
    return {
      branch = "cujus",
      offset = occurrence.cujusQ(rule, communeFile, rankText)
    }
  end
  return {
    branch = "tempora",
    nocturn = occurrence.dayofweek2i(dayofweek)
  }
end
occurrence.previewNocturn3Benedictions = function(latin, rankText, winnerPath, communeFile, dayofweek, ctx, rule)
  local lines
  lines = function(key)
    local text = occurrence.readResolvedSection(latin, "Psalterium/Benedictions", key, ctx)
    if not (text and text ~= "") then
      return { }
    end
    return splitAll((rtrim(text)), "\n")
  end
  local bmv = (winnerPath or ""):match("C1[02]")
  if bmv then
    local marian = splitAll((rtrim((occurrence.readResolvedSection(latin, "Commune/" .. tostring(bmv), "Benedictio", ctx) or ""))), "\n")
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #marian do
        local l = marian[_index_0]
        if rtrim(l) ~= "" then
          _accum_0[_len_0] = rtrim(l)
          _len_0 = _len_0 + 1
        end
      end
      marian = _accum_0
    end
    if #marian > 1 then
      return {
        absolutio = marian[1],
        benedictions = (function()
          local _accum_0 = { }
          local _len_0 = 1
          for i = 2, #marian do
            _accum_0[_len_0] = marian[i]
            _len_0 = _len_0 + 1
          end
          return _accum_0
        end)()
      }
    end
  end
  local abs = lines("Absolutiones")
  local n3 = lines("Nocturn 3")
  if not (#n3 >= 3) then
    return nil
  end
  local decision = occurrence.decideNocturn3Benedictions(rankText, winnerPath, communeFile, dayofweek, rule)
  local ben
  if decision == "evangelica_first" then
    local eva = lines("Evangelica")
    ben = {
      eva[1],
      n3[2],
      n3[3]
    }
  elseif decision == "dominica_ev9" then
    local ev9 = lines("Evangelica9")
    ben = {
      n3[1],
      n3[2],
      ev9[1]
    }
  elseif type(decision) == "table" and decision.branch == "cujus" then
    local idx = 4 + decision.offset
    ben = {
      n3[1],
      n3[idx] or n3[2],
      n3[3]
    }
  else
    ben = lines("Nocturn " .. tostring(decision.nocturn))
  end
  local absIdx = occurrence.dayofweek2i(dayofweek)
  return {
    absolutio = abs[absIdx],
    benedictions = ben
  }
end
occurrence.previewBmvBenedictions = function(latin, winnerPath, ctx)
  local wp = winnerPath or ""
  local file
  if wp:find("C10", 1, true) then
    file = "Commune/C10"
  elseif wp:find("C12", 1, true) then
    file = "Commune/C12"
  end
  local text = file and occurrence.readResolvedSection(latin, file, "Benedictio", ctx)
  if not (text and text ~= "") then
    return nil
  end
  return splitAll((rtrim(text)), "\n")
end
occurrence.getC10ReadingName = function(month)
  return "Lectio M" .. tostring(string.format("%02d", month))
end
occurrence.lectionesEx3Fiunt4 = function(lectio1, lectio2, lectio3, num)
  local pieces = { }
  local _list_0 = {
    lectio1,
    lectio2,
    lectio3
  }
  for _index_0 = 1, #_list_0 do
    local l = _list_0[_index_0]
    l = l or ""
    if l:find("¶ ", 1, true) then
      local start = 1
      while true do
        local pos = l:find("¶ ", start, true)
        if not (pos) then
          break
        end
        table.insert(pieces, l:sub(start, pos - 1))
        start = pos + 2
      end
      table.insert(pieces, l:sub(start))
    else
      table.insert(pieces, l)
    end
  end
  return pieces[num]
end
occurrence.decideC12LectioNum = function(num)
  if num == 4 then
    num = 3
  end
  num = num % 3
  if num == 0 then
    num = 3
  end
  return num
end
occurrence.decideScriptura1960Lectio = function(latin, num, c, ctx)
  if num >= 3 then
    return nil
  end
  if not ((c.winnerRule or ""):lower():find("scriptura1960", 1, true)) then
    return nil
  end
  if not (c.scripturaPath) then
    return nil
  end
  local text = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio" .. tostring(num), ctx)
  if not (text and text ~= "") then
    return nil
  end
  if num == 2 then
    local votive = (c.votive or ""):lower()
    if not (votive:find("c9", 1, true) or votive:find("defunctorum", 1, true)) then
      local cut = text:find("_", 1, true)
      if cut then
        text = text:sub(1, cut - 1)
      end
      local l3 = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio3", ctx)
      if l3 and l3 ~= "" then
        text = text .. l3
      end
    end
  end
  return text
end
occurrence.decideNatOctaveLectio = function(latin, num, c, ctx, ltype1960)
  if num >= 4 then
    return nil
  end
  local rule = (c.winnerRule or ""):lower()
  if not (rule:find("lectio1 octnat", 1, true) or rule:find("lectio1 tempnat", 1, true)) then
    return nil
  end
  local file
  if c.month == 12 and c.day < 29 then
    file = "Sancti/12-25"
  else
    local tfile = "Tempora/Nat" .. tostring(string.format("%02d", c.day))
    local transferred = directorium.getFromDirectorium("tempora", "Rubrics 1960 - 1960", tfile:gsub("Tempora/", ""), c.year)
    file = (transferred and transferred ~= "" and "Tempora/" .. tostring(transferred)) or tfile
  end
  local text = occurrence.readResolvedSection(latin, file, "Lectio" .. tostring(num), ctx)
  if not (text and text ~= "") then
    return nil
  end
  if num == 2 and occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", c.votive, c.communeFile, ltype1960, c.winnerRule) then
    local l3 = occurrence.readResolvedSection(latin, file, "Lectio3", ctx)
    if l3 and l3 ~= "" then
      text = text .. l3
    end
  end
  return text
end
occurrence.decideNatOctaveResponsory = function(latin, num, c, ctx)
  if num >= 4 then
    return nil
  end
  local rule = (c.winnerRule or ""):lower()
  if not (rule:find("lectio1 octnat", 1, true) or rule:find("lectio1 tempnat", 1, true)) then
    return nil
  end
  if c.month == 12 and c.day < 29 then
    return nil
  end
  local tfile = "Tempora/Nat" .. tostring(string.format("%02d", c.day))
  local transferred = directorium.getFromDirectorium("tempora", "Rubrics 1960 - 1960", tfile:gsub("Tempora/", ""), c.year)
  local file = (transferred and transferred ~= "" and "Tempora/" .. tostring(transferred)) or tfile
  local text = occurrence.readResolvedSection(latin, file, "Responsory" .. tostring(num), ctx)
  if not (text and text ~= "") then
    return nil
  end
  return text
end
occurrence.decideEpiphanyTemporaLectio = function(latin, num, c, ctx)
  if num >= 4 then
    return nil
  end
  if not ((c.winnerRule or ""):lower():find("lectio1 tempora", 1, true)) then
    return nil
  end
  if not (c.scripturaPath) then
    return nil
  end
  local l1 = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio1", ctx)
  if not (l1 and l1 ~= "") then
    return nil
  end
  return occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio" .. tostring(num), ctx)
end
occurrence.prevDayL1 = function(latin, s, month, day, year, ctx)
  local pm, pd, py = month, day - 1, year
  if pd < 1 then
    pm = pm - 1
    if pm < 1 then
      pm = 12
      py = py - 1
    end
    local pm_days = {
      31,
      date.leapyear(py) and 29 or 28,
      31,
      30,
      31,
      30,
      31,
      31,
      30,
      31,
      30,
      31
    }
    pd = pm_days[pm]
  end
  local key = "Sancti/" .. tostring(string.format("%02d", pm)) .. "-" .. tostring(string.format("%02d", pd))
  local name = s and s:match("^[^,]+") or s
  local l1 = occurrence.readResolvedSection(latin, key, "Lectio1", ctx)
  if not (l1 and name) then
    return false
  end
  return l1:find("!.-" .. name .. " 1:") ~= nil
end
occurrence.decideStJamesLectio = function(latin, num, winnerRankText, s, c, ctx)
  if num >= 4 then
    return nil
  end
  local rankText = (winnerRankText or ""):lower()
  if num == 1 and rankText:find("dominica", 1, true) and occurrence.prevDayL1(latin, s, c.month, c.day, c.year, ctx) then
    local weekFile = "Tempora/" .. tostring(c.dayname0) .. "-1"
    return occurrence.readResolvedSection(latin, weekFile, "Lectio" .. tostring(num), ctx)
  end
  if not (rankText:find("jacobi", 1, true) or rankText:find("joannis", 1, true)) then
    return nil
  end
  if not (c.scripturaPath) then
    return nil
  end
  local l1 = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio1", ctx)
  if not (l1 and s) then
    return nil
  end
  local matched = false
  for name in s:gmatch("[^|]+") do
    if l1:find("!.-" .. name .. " ") then
      matched = true
      break
    end
  end
  if not (matched) then
    return nil
  end
  return occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio" .. tostring(num), ctx)
end
occurrence.decideMatinsVersumSource = function(dayname0, name, vn, month, day)
  local dn = (dayname0 or ""):lower()
  local source = nil
  if dn:match("^pasc[1-6]") then
    if name == "Asc" then
      source = {
        kind = "section",
        path = "Tempora/Pasc5-4",
        section = "Nocturn " .. tostring(vn) .. " Versum"
      }
    else
      source = {
        kind = "key",
        key = "Pasch " .. tostring(vn) .. " Versum"
      }
    end
  end
  if not (source) then
    source = {
      kind = "indices",
      indices = {
        13,
        14
      }
    }
  end
  if month == 12 and day == 24 then
    source = {
      kind = "key",
      key = "Nat24 Versum"
    }
  end
  if dn:match("^pasc[07]") then
    source = {
      kind = "indices",
      indices = {
        3,
        4
      }
    }
  end
  return source
end
occurrence.decideMatinsPsalmIndices = function(psalmiCount)
  local indices = {
    0,
    1,
    2
  }
  if psalmiCount > 9 then
    local _list_0 = {
      5,
      6,
      7,
      10,
      11,
      12
    }
    for _index_0 = 1, #_list_0 do
      local i = _list_0[_index_0]
      table.insert(indices, i)
    end
  end
  return indices
end
occurrence.gettemporaPsalmiMatutinum = function(dayname0, dayofweek, day)
  local dn = (dayname0 or ""):lower()
  local tname = seasonNameForCapitulumMajor(dn, dayofweek, nil)
  if dn:match("^nat") then
    tname = (day >= 6 and day < 13) and "Epi" or "Nat"
  elseif dn:match("^epi[01]") and day < 14 then
    tname = "Epi"
  end
  return tname
end
occurrence.decidePsalmiMatutinumDayKey = function(dayofweek, dayname0, laudesScheme)
  local dn = (dayname0 or ""):lower()
  if dayofweek == 0 and dn:find("adv") then
    return "Adv 0 Ant Matutinum"
  end
  if laudesScheme == 2 and dayofweek == 3 then
    return "Day31"
  end
  return "Day" .. tostring(dayofweek)
end
occurrence.readMatinsPsalmiLines = function(latin, dayofweek, dayname0, laudesScheme, ctx)
  local key = occurrence.decidePsalmiMatutinumDayKey(dayofweek, dayname0, laudesScheme)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi matutinum", key, ctx)
  if not (text and text ~= "") then
    return nil
  end
  return splitAll((rtrim(text)), "\n")
end
occurrence.applyPsalmiMatutinumVersumOverride = function(latin, lines, name, dayofweek, winnerPath, ctx)
  local applies = name and name ~= "" and ((winnerPath or ""):lower():find("tempora", 1, true) or name == "Nat" or name == "Epi")
  if not (applies) then
    return lines
  end
  local out
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #lines do
      local line = lines[_index_0]
      _accum_0[_len_0] = line
      _len_0 = _len_0 + 1
    end
    out = _accum_0
  end
  local versum
  versum = function(i)
    local text = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi matutinum", tostring(name) .. " " .. tostring(i) .. " Versum", ctx)
    if not (text and text ~= "") then
      return nil
    end
    return splitAll((rtrim(text)), "\n")
  end
  if dayofweek == 0 then
    for i = 1, 3 do
      local v = versum(i)
      if v then
        out[(i - 1) * 5 + 4] = v[1]
        out[(i - 1) * 5 + 5] = v[2]
      end
    end
    out[14], out[15] = out[4], out[5]
  else
    local i = dayofweek
    if i > 3 then
      i = i - 3
    end
    local v = versum(i)
    if v then
      out[14] = v[1]
      out[15] = v[2]
    end
  end
  return out
end
occurrence.getAntMatutinumLines = function(latin, c, ctx)
  local own_c = {
    winnerPath = c.winnerPath,
    communeType = c.communeType,
    communeFile = c.communeFile,
    version = c.version,
    followVide = false
  }
  local wprop = occurrence.getProprium(latin, "Ant Matutinum", own_c, ctx)
  if not (wprop and wprop ~= "") then
    return nil, nil
  end
  local src = occurrence.lastPropriumSource
  local wlines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for l in wprop:gmatch("[^\n]+") do
      _accum_0[_len_0] = l
      _len_0 = _len_0 + 1
    end
    wlines = _accum_0
  end
  if #wlines >= 15 then
    return wlines, src
  end
  local out, idx, ppn = { }, 1, 3
  for noc = 1, 3 do
    ppn = math.min(ppn, (#wlines - idx + 1))
    if ppn <= 0 then
      break
    end
    for _ = 1, ppn do
      table.insert(out, wlines[idx])
      idx = idx + 1
    end
    local vers = occurrence.getProprium(latin, "Nocturn " .. tostring(noc) .. " Versum", c, ctx)
    if vers and vers ~= "" then
      for vl in vers:gmatch("[^\n]+") do
        table.insert(out, vl)
      end
    end
  end
  return (#out > 0 and out) or nil, src
end
occurrence.getAntMatutinum = function(latin, c, ctx)
  local lines, src = occurrence.getAntMatutinumLines(latin, c, ctx)
  return (lines and table.concat(lines, "\n")) or nil, src
end
occurrence.getAntMatutinumGroups = function(latin, c, ctx)
  local own_c = {
    winnerPath = c.winnerPath,
    communeType = c.communeType,
    communeFile = c.communeFile,
    version = c.version,
    followVide = false
  }
  local wprop = occurrence.getProprium(latin, "Ant Matutinum", own_c, ctx)
  if not (wprop and wprop ~= "") then
    return nil
  end
  local wlines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for l in wprop:gmatch("[^\n]+") do
      _accum_0[_len_0] = l
      _len_0 = _len_0 + 1
    end
    wlines = _accum_0
  end
  if #wlines >= 15 then
    local groups = { }
    for noc = 1, 3 do
      local base = (noc - 1) * 5
      table.insert(groups, {
        psalms = {
          wlines[base + 1],
          wlines[base + 2],
          wlines[base + 3]
        },
        versum = {
          wlines[base + 4],
          wlines[base + 5]
        }
      })
    end
    return groups
  end
  local groups, idx, ppn = { }, 1, 3
  for noc = 1, 3 do
    ppn = math.min(ppn, (#wlines - idx + 1))
    if ppn <= 0 then
      break
    end
    local psalms = { }
    for _ = 1, ppn do
      table.insert(psalms, wlines[idx])
      idx = idx + 1
    end
    local versum = { }
    if c.is_nine_lesson then
      local vers = occurrence.getProprium(latin, "Nocturn " .. tostring(noc) .. " Versum", c, ctx)
      if vers and vers ~= "" then
        for vl in vers:gmatch("[^\n]+") do
          table.insert(versum, vl)
        end
      end
    end
    table.insert(groups, {
      psalms = psalms,
      versum = versum
    })
  end
  return (#groups > 0 and groups) or nil
end
occurrence.applyMatutinumPaschalAlleluia = function(latin, lines, c, ctx, proper)
  if not (lines) then
    return lines
  end
  local dayname0 = c.dayname0 or ""
  if not (dayname0:match("^Pasc[1-6]")) then
    return lines
  end
  local votive = (c.votive or ""):upper()
  if votive:find("C9", 1, true) or votive:find("C12", 1, true) then
    return lines
  end
  local version = c.version or ""
  local is196 = version:find("196", 1, true) ~= nil
  local dayofweek = c.dayofweek or 0
  local winnerPath = c.winnerPath or ""
  local alleluia = occurrence.previewAlleluiaAntiphon(latin, ctx)
  local out
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #lines do
      local line = lines[_index_0]
      _accum_0[_len_0] = line
      _len_0 = _len_0 + 1
    end
    out = _accum_0
  end
  local keepMarker
  keepMarker = function(s)
    return (s and s:match(";;.*$")) or ""
  end
  if dayofweek ~= 0 or (dayname0:find("Pasc6", 1, true) and is196) then
    if (not proper) or winnerPath:find("/C10") then
      for i = 1, #out do
        if out[i] and out[i]:find(";;", 1, true) then
          out[i] = keepMarker(out[i])
        end
      end
      if out[1] then
        out[1] = alleluia .. keepMarker(out[1])
      end
      local ruleL = (c.rule or ""):lower()
      local rank = c.rank or 0
      if dayofweek ~= 0 and ruleL:find("9 lectio", 1, true) and ((not is196) or rank > 3) and rank >= 2 then
        if out[6] then
          out[6] = alleluia .. keepMarker(out[6])
        end
        if out[11] then
          out[11] = alleluia .. keepMarker(out[11])
        end
      end
    elseif not winnerPath:lower():find("tempora", 1, true) then
      for i = 0, 2 do
        local idx1, idx2 = i * 5 + 2, i * 5 + 3
        if out[idx1] then
          out[idx1] = keepMarker(out[idx1])
        end
        if out[idx2] then
          out[idx2] = keepMarker(out[idx2])
        end
      end
    end
  elseif dayname0:match("^Pasc[1-5]") then
    local rank1 = (c.winnerRankText or c.dayname1 or ""):lower()
    if not (rank1:find("dominica", 1, true)) then
      return lines
    end
    local markerValue
    markerValue = function(s)
      return (s and s:match(";;(.*)$")) or ""
    end
    local pasch0 = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi matutinum", "Pasch0", ctx)
    local a = pasch0 and (function()
      local _accum_0 = { }
      local _len_0 = 1
      for l in pasch0:gmatch("[^\n]+") do
        _accum_0[_len_0] = l
        _len_0 = _len_0 + 1
      end
      return _accum_0
    end)() or { }
    for i = 1, #out do
      if out[i] and a[i] and out[i]:find(";;") then
        out[i] = a[i] .. markerValue(out[i])
      end
    end
    if is196 then
      for i = 2, #out do
        if out[i] and out[i]:find(";;") then
          out[i] = keepMarker(out[i])
        end
      end
    end
  end
  return out
end
occurrence.previewNocturn1 = function(latin, c, ctx)
  local overrideLines = occurrence.getAntMatutinumLines(latin, c, ctx)
  if overrideLines then
    overrideLines = occurrence.applyMatutinumPaschalAlleluia(latin, overrideLines, c, ctx, true)
    local psalmLines = { }
    local versLines = { }
    for _index_0 = 1, #overrideLines do
      local line = overrideLines[_index_0]
      if (line:match("^V%. ")) or (line:match("^R%. ")) then
        table.insert(versLines, line)
      else
        table.insert(psalmLines, line)
      end
    end
    local parts = occurrence.previewMatinsPsalmGroup(latin, psalmLines, ctx)
    if not (#parts > 0) then
      return nil
    end
    if #versLines >= 2 then
      table.insert(parts, versLines[#versLines - 1])
      table.insert(parts, versLines[#versLines])
    end
    table.insert(parts, 1, "!Ad Nocturnum")
    return table.concat(parts, "\n")
  end
  local lines = occurrence.readMatinsPsalmiLines(latin, c.dayofweek, c.dayname0, c.laudesScheme, ctx)
  if not (lines) then
    return nil
  end
  local name = occurrence.gettemporaPsalmiMatutinum(c.dayname0, c.dayofweek, c.day)
  lines = occurrence.applyPsalmiMatutinumVersumOverride(latin, lines, name, c.dayofweek, c.winnerPath, ctx)
  lines = occurrence.applyMatutinumPaschalAlleluia(latin, lines, c, ctx, false)
  local psalmLines = { }
  local _list_0 = occurrence.decideMatinsPsalmIndices(#lines)
  for _index_0 = 1, #_list_0 do
    local _continue_0 = false
    repeat
      local idx = _list_0[_index_0]
      local line = lines[idx + 1]
      if not (line and line ~= "") then
        _continue_0 = true
        break
      end
      table.insert(psalmLines, line)
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local parts = occurrence.previewMatinsPsalmGroup(latin, psalmLines, ctx)
  local vn = occurrence.dayofweek2i(c.dayofweek)
  local src = occurrence.decideMatinsVersumSource(c.dayname0, name, vn, c.month, c.day)
  local vers_text
  local _exp_0 = src.kind
  if "indices" == _exp_0 then
    local v1, v2 = lines[src.indices[1] + 1], lines[src.indices[2] + 1]
    vers_text = (v1 and v2) and tostring(v1) .. "\n" .. tostring(v2) or nil
  elseif "key" == _exp_0 then
    local t = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi matutinum", src.key, ctx)
    vers_text = (t and t ~= "") and rtrim(t) or nil
  elseif "section" == _exp_0 then
    local t = occurrence.readResolvedSection(latin, src.path, src.section, ctx)
    vers_text = (t and t ~= "") and rtrim(t) or nil
  end
  if vers_text and vers_text ~= "" then
    table.insert(parts, vers_text)
  end
  if not (#parts > 0) then
    return nil
  end
  table.insert(parts, 1, "!Ad Nocturnum")
  return table.concat(parts, "\n")
end
occurrence.matinsNineLessonsPath = function(rank, winnerPath, rule, dayname1)
  local rl = (rule or ""):lower()
  if not (rl:find("9 lectio")) then
    return false
  end
  if occurrence.gettype1960(rank, winnerPath, rule, dayname1) ~= 0 then
    return false
  end
  return (rank or 0) >= 2
end
occurrence.previewNocturn = function(n, latin, c, ctx)
  local rawGroups = occurrence.getAntMatutinumGroups(latin, c, ctx)
  local groups = nil
  if rawGroups then
    local flat = { }
    for i, g in ipairs(rawGroups) do
      local base = (i - 1) * 5
      flat[base + 1] = g.psalms[1]
      flat[base + 2] = g.psalms[2]
      flat[base + 3] = g.psalms[3]
      flat[base + 4] = g.versum[1]
      flat[base + 5] = g.versum[2]
    end
    flat = occurrence.applyMatutinumPaschalAlleluia(latin, flat, c, ctx, true)
    groups = { }
    for noc = 1, 3 do
      local base = (noc - 1) * 5
      table.insert(groups, {
        psalms = {
          flat[base + 1],
          flat[base + 2],
          flat[base + 3]
        },
        versum = {
          flat[base + 4],
          flat[base + 5]
        }
      })
    end
  end
  if not (groups) then
    local lines = occurrence.readMatinsPsalmiLines(latin, c.dayofweek, c.dayname0, c.laudesScheme, ctx)
    if not (lines) then
      return nil
    end
    local name = occurrence.gettemporaPsalmiMatutinum(c.dayname0, c.dayofweek, c.day)
    lines = occurrence.applyPsalmiMatutinumVersumOverride(latin, lines, name, c.dayofweek, c.winnerPath, ctx)
    lines = occurrence.applyMatutinumPaschalAlleluia(latin, lines, c, ctx, false)
    groups = { }
    for noc = 1, 3 do
      local base = (noc - 1) * 5
      table.insert(groups, {
        psalms = {
          lines[base + 1],
          lines[base + 2],
          lines[base + 3]
        },
        versum = {
          lines[base + 4],
          lines[base + 5]
        }
      })
    end
  end
  local indStr = ((c and (c.rule or c.winnerRule)) or ""):match("[Aa]nt [Mm]atutinum (%d+) special")
  if indStr then
    local ind = tonumber(indStr)
    local wa = occurrence.readResolvedSection(latin, c.winnerPath, "Ant Matutinum " .. tostring(ind), ctx)
    wa = wa and (wa:gsub("%s*$", ""))
    if wa and wa ~= "" then
      local slot
      if ind == 12 and ((c and c.dayname0) or ""):lower():find("pasc", 1, true) then
        slot = 10
      else
        slot = ind
      end
      local noc = math.floor(slot / 5) + 1
      local pos = slot % 5 + 1
      local g = groups[noc]
      if g then
        if pos <= 3 then
          if g.psalms[pos] then
            g.psalms[pos] = g.psalms[pos]:gsub("^.-;;", tostring(wa) .. ";;", 1)
          end
        else
          if g.versum[pos - 3] then
            g.versum[pos - 3] = g.versum[pos - 3]:gsub("^.-;;", tostring(wa) .. ";;", 1)
          end
        end
      end
    end
  end
  local group = groups[n]
  if not (group) then
    return nil
  end
  local parts = {
    "!Nocturnus " .. tostring(string.rep("I", n))
  }
  local _list_0 = occurrence.previewMatinsPsalmGroup(latin, group.psalms, ctx)
  for _index_0 = 1, #_list_0 do
    local part = _list_0[_index_0]
    table.insert(parts, part)
  end
  local v1, v2 = group.versum[1], group.versum[2]
  if v1 and v2 then
    local alleluia = occurrence.alleluiaRequired(c.dayname0, c.votive)
    if alleluia then
      v1 = occurrence.ensureSingleAlleluia(v1)
    end
    if alleluia then
      v2 = occurrence.ensureSingleAlleluia(v2)
    end
    table.insert(parts, tostring(v1) .. "\n" .. tostring(v2))
  end
  if not (#parts > 1) then
    return nil
  end
  return table.concat(parts, "\n")
end
occurrence.contractScripture = function(num, respFlag, version, votive, communeFile, ltype1960, rule)
  if num ~= 2 then
    return false
  end
  local v = (votive or ""):lower()
  if v:find("c9", 1, true) or v:find("defunctorum", 1, true) then
    return false
  end
  if not ((version or ""):find("196", 1, true)) then
    return false
  end
  local cf = (communeFile or ""):lower()
  if cf:find("c10", 1, true) then
    return true
  end
  if not (ltype1960 == 3 or ltype1960 == 2) then
    return false
  end
  local r = (rule or ""):lower()
  return (not r:find("scriptura1960", 1, true)) or respFlag
end
occurrence.lectioLtype1960 = function(rank, winnerPath, rule, dayname1)
  if (winnerPath or ""):lower():find("c12", 1, true) then
    return 0
  end
  return occurrence.gettype1960(rank, winnerPath, rule, dayname1)
end
occurrence.initiaRule = function(month, day, year, version)
  local key = tostring(string.format("%02d", month)) .. "-" .. tostring(string.format("%02d", day))
  return directorium.getFromDirectorium("stransfer", version, key, year)
end
occurrence.decideLectioNum = function(num, ltype1960, votive)
  if ltype1960 == 2 and num == 3 then
    return 7
  end
  if num == 3 and ltype1960 == 3 then
    local v = (votive or ""):lower()
    if not (v:find("c9", 1, true) or v:find("defunctorum", 1, true)) then
      return 4
    end
  end
  return num
end
occurrence.gettype1960 = function(rank, winnerPath, rule, dayname1)
  local r = rank or 0
  local wp = (winnerPath or ""):lower()
  local dn = (dayname1 or ""):lower()
  local dominicaIdx = dn:find("dominica", 1, true)
  local sundaySemiduplex = dominicaIdx and (dn:find("semiduplex", dominicaIdx, true)) ~= nil
  local type
  if dn:find("post nativitatem", 1, true) then
    type = 4
  elseif r < 2 or dn:find("feria", 1, true) or dn:find("vigilia", 1, true) or dn:find("die", 1, true) then
    type = 1
  elseif sundaySemiduplex or wp:find("pasc1%-0") then
    type = 2
  elseif r < 5 then
    type = 3
  else
    type = 0
  end
  local rl = (rule or ""):lower()
  if rl:find("9 lectiones 1960", 1, true) or rl:find("12 lectiones", 1, true) then
    return 0
  end
  return type
end
occurrence.tedeumRequired = function(num, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype, dayname1)
  local r = (rule or ""):lower()
  local w = (winnerPath or ""):lower()
  local c = (communeFile or ""):lower()
  local lastLectio
  if num == 9 then
    lastLectio = r:find("9 lectiones", 1, true) ~= nil
  elseif num == 3 then
    lastLectio = (not r:find("9 lectiones", 1, true)) or duplex == 1 or gettype ~= 0
  else
    lastLectio = false
  end
  if not (lastLectio) then
    return false
  end
  if r:find("no te deum", 1, true) then
    return false
  end
  if c:find("c9", 1, true) then
    return false
  end
  local is_temporal_winner = w:match("^tempora") ~= nil
  if is_temporal_winner and ((w:find("adv", 1, true) ~= nil) or (w:find("quad", 1, true) ~= nil)) then
    return false
  end
  local notVigilia = not (dayname1 or ""):lower():find("vigilia", 1, true)
  if dayofweek == 0 and notVigilia then
    return true
  end
  if notVigilia and (w:find("sancti", 1, true) or w:find("commune", 1, true)) then
    return true
  end
  if r:find("feria te deum", 1, true) then
    return true
  end
  if w:find("pasc", 1, true) or w:find("nat", 1, true) or w:find("c10", 1, true) then
    return true
  end
  if w:match("^tempora") and (rank or 0) > 5 and dayofweek ~= 0 then
    return true
  end
  return false
end
occurrence.previewCapitulumMajor = function(latin, c, ctx)
  local name = "Capitulum Laudes"
  local winnerPath = (c.winnerPath or ""):lower()
  if winnerPath:find("12-25", 1, true) and c.vespera == 1 then
    name = "Capitulum Vespera 1"
  end
  if winnerPath:find("c12", 1, true) and c.hora == "Vespera" then
    name = "Capitulum Vespera"
  end
  local proprium = occurrence.getProprium(latin, name, {
    winnerPath = c.winnerPath,
    communeType = c.communeType,
    communeFile = c.communeFile,
    version = c.version,
    followVide = true
  }, ctx)
  if proprium and proprium ~= "" then
    return proprium, occurrence.lastPropriumSource
  end
  local tname = occurrence.gettemporaCapitulumMajor(c.dayname0, c.dayofweek, c.day, c.winnerName)
  return (occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", tostring(tname) .. " " .. tostring(c.hora), ctx)), 0
end
occurrence.checkMtv = function(version, winnerRule)
  version = version or ""
  local rule = winnerRule or ""
  local is_c45 = rule:find("C4", 1, true) ~= nil or rule:find("C5", 1, true) ~= nil
  if not (is_c45) then
    return ""
  end
  local is_live = version:find("1955", 1, true) or version:find("196", 1, true) or (rule:lower()):find(";mtv", 1, true)
  return is_live and "1" or ""
end
occurrence.hymnShift = function(day, month, year, version)
  local sday = date.getSday(month, day, year)
  return directorium.getFromDirectorium("transfer", version, "Hy" .. tostring(sday), year) == "2"
end
occurrence.gettemporaHymnusMajor = function(dayname0, dayofweek, day, winnerName)
  local dn = (dayname0 or ""):lower()
  local tname = seasonNameForCapitulumMajor(dn, dayofweek, winnerName)
  if tname == "" then
    tname = "Day" .. tostring(dayofweek)
  end
  if dn:match("^nat") then
    tname = (day >= 6 and day < 13) and "Epi" or "Nat"
  elseif dn:match("^epi[01]") and day < 14 then
    tname = "Epi"
  end
  return tname
end
local isHiemalisHymn
isHiemalisHymn = function(name, dayname0, winnerRankText)
  local n = name:lower()
  if not (n:find("day0", 1, true) and n:find("laudes", 1, true)) then
    return false
  end
  local dn = (dayname0 or ""):lower()
  local wr = (winnerRankText or ""):lower()
  return (dn:match("epi[2-6]")) ~= nil or dn:find("quadp", 1, true) ~= nil or wr:find("novembris", 1, true) ~= nil or wr:find("octobris", 1, true) ~= nil
end
occurrence.stripHymnStar = function(text)
  return text and (text:gsub("%*%s*", "")) or text
end
occurrence.previewHymnusMajor = function(latin, c, ctx)
  local name = "Hymnus"
  if c.hora == "Vespera" then
    name = name .. occurrence.checkMtv(c.version, c.winnerRule)
  end
  if c.hora == "Vespera" then
    local ownWinner
    ownWinner = function(section)
      return occurrence.readResolvedSection(latin, c.winnerPath, section, ctx)
    end
    local hv1 = ownWinner(tostring(name) .. " Vespera")
    local hv1_3 = ownWinner(tostring(name) .. " Vespera 3")
    local hv = ownWinner("Hymnus Vespera")
    local hv3 = ownWinner("Hymnus Vespera 3")
    local a = not (hv1 and hv1 ~= "")
    local b = c.vespera == 3 and not (hv1_3 and hv1_3 ~= "")
    local cc = c.vespera == 3 and (hv3 and hv3 ~= "")
    local d = hv and hv ~= ""
    if a and b and (cc or d) then
      name = "Hymnus"
    end
  end
  if occurrence.hymnShift(c.day, c.month, c.year, c.version) then
    if c.hora == "Laudes" then
      name = name .. " Matutinum"
    end
    if c.hora == "Vespera" then
      name = name .. " Laudes"
    end
  else
    name = name .. " " .. tostring(c.hora)
  end
  local hymn = nil
  if c.hora == "Vespera" and c.vespera == 3 then
    hymn = occurrence.getProprium(latin, tostring(name) .. " 3", c, ctx)
  end
  if not (hymn and hymn ~= "") then
    hymn = occurrence.getProprium(latin, name, c, ctx)
  end
  if hymn and hymn ~= "" then
    return hymn, name
  end
  local tname = occurrence.gettemporaHymnusMajor(c.dayname0, c.dayofweek, c.day, c.winnerName)
  local name2 = "Hymnus " .. tostring(tname) .. " " .. tostring(c.hora)
  if isHiemalisHymn(name2, c.dayname0, c.winnerRankText) then
    name2 = name2 .. " hiemalis"
  end
  return occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", name2, ctx), name2
end
occurrence.previewVersum = function(latin, ind, c, ctx)
  local vr
  vr = function(t)
    return occurrence.postprocessVr(t, (c and c.dayname0) or (ctx and ctx.dayname0), (c and c.votive) or (ctx and ctx.votive))
  end
  local text = occurrence.getProprium(latin, "Versum " .. tostring(ind), c, ctx)
  if text and text ~= "" then
    return vr(text)
  end
  if not (ind > 1) then
    return nil
  end
  text = occurrence.getProprium(latin, "Versum " .. tostring(4 - ind), c, ctx)
  return (text and text ~= "") and vr(text) or text
end
occurrence.gettemporaMajorSeason = function(dayname0, dayname1, dayofweek, day, version)
  local dn = dayname0 or ""
  local tname
  if dn:match("^Adv") then
    tname = "Adv"
  elseif dn:match("^Quad[56]") then
    tname = "Quad5"
  elseif dn:match("^Quad") and not dn:match("^Quadp") then
    tname = "Quad"
  elseif dn:match("^Pasc6") or (dn:match("^Pasc5") and dayofweek > 3 and not (dayname1 or ""):match("^Dominica")) then
    tname = "Asc"
  elseif dn:match("^Pasc[0-5]") then
    tname = "Pasch"
  elseif dn:match("^Pasc7") then
    tname = "Pent"
  else
    tname = ""
  end
  if tname == "" then
    tname = dayofweek == 0 and "Dominica" or "Feria"
  end
  if ((version or ""):lower()):find("196") then
    if dn:match("^Nat") then
      tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn:match("^Epi[01]") and day < 14 then
      tname = "Epi"
    end
  end
  return tname
end
occurrence.previewPsalteriumVersum = function(latin, ind, ctx, dayname0, dayname1, dayofweek, day, version)
  local season = occurrence.gettemporaMajorSeason(dayname0, dayname1, dayofweek, day, version)
  if season == "" then
    return nil
  end
  local _list_0 = {
    ind,
    1,
    3,
    2
  }
  for _index_0 = 1, #_list_0 do
    local i = _list_0[_index_0]
    local text = occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", tostring(season) .. " Versum " .. tostring(i), ctx)
    if text and text ~= "" then
      return text
    end
  end
  return nil
end
occurrence.commemorationKeptAtVespers = function(latin, ctx, commemo, wrank0, rank)
  local w0 = (wrank0 or ""):lower()
  local ranklimit
  if w0:match("dominica") or w0:match("feria") or w0:match("in.*octava") then
    ranklimit = 2
  elseif (rank or 0) >= 6 then
    ranklimit = 4.2
  elseif (rank or 0) >= 5 then
    ranklimit = 2.1
  else
    ranklimit = 2
  end
  local rankText = occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or ""
  if rankText == "" then
    return false
  end
  local cr = splitAll(rankText, ";;")
  local cr3 = tonumber(cr[3]) or 0
  if commemo:lower():find("tempora") then
    if (cr3 < 2 and cr3 ~= 1.15) or (cr[1] or ""):match("Rogatio") or (cr[1] or ""):match("Quattuor.*Sept") then
      return false
    end
  end
  local rule = (occurrence.readResolvedSection(latin, commemo, "Rule", ctx) or ""):lower()
  if rule:find("no secunda vespera") then
    return false
  end
  return not (cr3 < ranklimit and not (cr3 == 1.15 or cr3 == 2.1 or cr3 == 2.99 or cr3 == 3.9))
end
occurrence.commemorationKeptAtFirstVespers = function(latin, ctx, commemo, cwrank0, rank, version)
  local c0 = (cwrank0 or ""):lower()
  local ranklimit
  if c0:match("dominica") or c0:match("feria") or c0:match("in.*octava") then
    ranklimit = 1.1
  elseif (rank or 0) >= 6 then
    ranklimit = 4.2
  elseif (rank or 0) >= 5 then
    ranklimit = 2.2
  else
    ranklimit = 1.1
  end
  local rankText = rtrim(occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or "")
  if rankText == "" then
    return false
  end
  local lower = rankText:lower()
  local has_dominica = lower:find("dominica", 1, true) ~= nil
  if (commemo:lower():find("tempora", 1, true) or lower:find("infra octavam")) and not has_dominica then
    return false
  end
  local cr = splitAll(rankText, ";;")
  local cr3 = tonumber(cr[3]) or 0
  if cr3 < ranklimit then
    return false
  end
  local rule = (occurrence.readResolvedSection(latin, commemo, "Rule", ctx) or ""):lower()
  if rule:find("no prima vespera") then
    return false
  end
  local ver = version or ""
  if (ver:find("1955", 1, true) or ver:find("196", 1, true)) and not has_dominica then
    return false
  end
  if (lower:find("feria", 1, true) or lower:find("sabbato", 1, true) or lower:find("vigilia", 1, true) or lower:match("quat+uor temp")) then
    if not (has_dominica or lower:find("in vigilia epi", 1, true) or lower:find("in octava", 1, true)) then
      return false
    end
  end
  return true
end
occurrence.decideAdventOAntiphon = function(latin, ctx, day, month, winnerPath, hora)
  if not (month == 12 and day > 16 and day < 24) then
    return nil
  end
  if not ((winnerPath or ""):lower():find("tempora", 1, true)) then
    return nil
  end
  if hora == "Laudes" then
    if not (day == 21 or day == 23) then
      return nil
    end
    return occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", "Adv Ant " .. tostring(day) .. "L", ctx)
  elseif hora == "Vespera" then
    return occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", "Adv Ant " .. tostring(day), ctx)
  else
    return nil
  end
end
occurrence.previewCanticleAntiphon = function(latin, ind, c, ctx)
  local pa
  pa = function(t)
    if not (t and t ~= "") then
      return t
    end
    if not (occurrence.alleluiaRequired(((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive)))) then
      return t
    end
    return occurrence.ensureSingleAlleluia(rtrim(t))
  end
  local text = occurrence.getProprium(latin, "Ant " .. tostring(ind), c, ctx)
  if text and text ~= "" then
    return pa(text)
  end
  if ind > 1 then
    text = occurrence.getProprium(latin, "Ant " .. tostring(4 - ind), c, ctx)
    if text and text ~= "" then
      return pa(text)
    end
  end
  if ctx.dayofweek and ctx.dayofweek > 0 and ctx.dayofweek < 7 then
    local feria = ctx.dayofweek + 1
    local _list_0 = {
      ind,
      1,
      3,
      2
    }
    for _index_0 = 1, #_list_0 do
      local i = _list_0[_index_0]
      text = occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", "Feria" .. tostring(feria) .. " Ant " .. tostring(i), ctx)
      if text and text ~= "" then
        return text
      end
    end
  end
  return nil
end
occurrence.checkCommemoratio = function(latin, path, ctx)
  if not path or path == "" then
    return ""
  end
  local _list_0 = {
    "Commemoratio",
    "Commemoratio 1",
    "Commemoratio 2",
    "Commemoratio 3"
  }
  for _index_0 = 1, #_list_0 do
    local key = _list_0[_index_0]
    local text = occurrence.readResolvedSection(latin, path, key, ctx)
    if text and text ~= "" then
      return text
    end
  end
  return ""
end
local isOctaveRankedThree
isOctaveRankedThree = function(latin, path, rankText, ctx)
  local fields = splitAll(rtrim(rankText or ""), ";;")
  local rank3 = tonumber(fields[3]) or 0
  if rank3 >= 3 then
    return true
  end
  if (rankText or ""):lower():find("octav", 1, true) then
    return true
  end
  return (occurrence.checkCommemoratio(latin, path, ctx)):lower():find("octav", 1, true) ~= nil
end
occurrence.decidePreces = function(latin, item, c, ctx)
  local winnerPath = (c.winnerPath or ""):lower()
  local winnerRule = (c.winnerRule or ""):lower()
  local dn = (c.dayname0 or ""):lower()
  if winnerPath:find("c12", 1, true) then
    return false
  end
  if winnerRule:find("omit", 1, true) and winnerRule:find("preces", 1, true) then
    return false
  end
  if (c.duplex or 0) > 2 then
    return false
  end
  if dn:find("pasc6", 1, true) or dn:find("pasc7", 1, true) then
    return false
  end
  local lower_item = (item or ""):lower()
  if lower_item:find("dominicales") then
    local dominicales = true
    if c.commemoratioPath and c.commemoratioPath ~= "" then
      if isOctaveRankedThree(latin, c.commemoratioPath, c.commemoratioRankText, ctx) then
        dominicales = false
      else
        local _list_0 = (c.commemoentries or { })
        for _index_0 = 1, #_list_0 do
          local commemo = _list_0[_index_0]
          local rankText = occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or ""
          if isOctaveRankedThree(latin, commemo, rankText, ctx) then
            dominicales = false
            break
          end
        end
      end
    end
    if dominicales then
      local winnerRankText = (c.winnerRankText or ""):lower()
      local winnerOctaveOk = (not winnerRankText:find("octav", 1, true)) or winnerRankText:find("post octav", 1, true)
      local winnerComText = (occurrence.checkCommemoratio(latin, c.winnerPath, ctx)):lower()
      if winnerOctaveOk and not winnerComText:find("octav", 1, true) then
        return true
      end
    end
  end
  if lower_item:find("feriales") and c.dayofweek and c.dayofweek ~= 0 and not (c.dayofweek == 6 and c.hora == "Vespera") then
    local condA = (not winnerPath:find("sancti", 1, true)) and (winnerRule:find("preces", 1, true) or dn:find("adv", 1, true) or (dn:find("quad", 1, true) and not dn:find("quadp", 1, true)) or c.isEmberday)
    if condA and (c.dayofweek == 3 or c.dayofweek == 5 or c.isEmberday) then
      return true
    end
  end
  return false
end
occurrence.getPrecesFeriales = function(latin, hora, ctx)
  return occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", "Preces feriales " .. tostring(hora), ctx)
end
occurrence.PRECES_FERIALES_TEXT = ([[Kýrie, eléison. Christe, eléison. Kýrie, eléison.
Pater noster, qui es in cælis, sanctificétur nomen tuum: advéniat regnum tuum: fiat volúntas tua, sicut in cælo et in terra. Panem nostrum cotidiánum da nobis hódie: et dimítte nobis débita nostra, sicut et nos dimíttimus debitóribus nostris:
V. Et ne nos indúcas in tentatiónem:
R. Sed líbera nos a malo.
V. Ego dixi: Dómine, miserére mei.
R. Sana ánimam meam quia peccávi tibi.
V. Convértere, Dómine, úsquequo?
R. Et deprecábilis esto super servos tuos.
V. Fiat misericórdia tua, Dómine, super nos.
R. Quemádmodum sperávimus in te.
V. Sacerdótes tui induántur iustítiam.
R. Et sancti tui exsúltent.
V. Orémus pro beatíssimo Papa nostro N.
R. Dóminus consérvet eum, et vivíficet eum, et beátum fáciat eum in terra, et non tradat eum in ánimam inimicórum eius.
V. Orémus et pro Antístite nostro N.
R. Stet et pascat in fortitúdine tua, Dómine, in sublimitáte nóminis tui.
/:Romæ præcedens Versus cum suo Responsorio omittitur; alibi vero ad litteram N. ab omnibus nomen diœcesani Episcopi exprimatur, Vacante Apostolica vel Episcopali Sede, alteruter vel uterque respectivus Versus cum suo Responsorio præteritur.:/
V. Dómine, salvum fac regem.
R. Et exáudi nos in die, qua invocavérimus te.
V. Salvum fac pópulum tuum, Dómine, et bénedic hereditáti tuæ.
R. Et rege eos, et extólle illos usque in ætérnum.
V. Meménto Congregatiónis tuæ.
R. Quam possedísti ab inítio.
V. Fiat pax in virtúte tua.
R. Et abundántia in túrribus tuis.
V. Orémus pro benefactóribus nostris.
R. Retribúere dignáre, Dómine, ómnibus, nobis bona faciéntibus propter nomen tuum, vitam ætérnam. Amen.
V. Orémus pro fidélibus defúnctis.
R. Réquiem ætérnam dona eis, Dómine, et lux perpétua lúceat eis.
V. Requiéscant in pace.
R. Amen.
V. Pro frátribus nostris abséntibus.
R. Salvos fac servos tuos, Deus meus, sperántes in te.
V. Pro afflíctis et captívis.
R. Líbera eos, Deus Israël, ex ómnibus tribulatiónibus suis.
V. Mitte eis, Dómine, auxílium de sancto.
R. Et de Sion tuére eos.
V. Dómine, Deus virtútum, convérte nos.
R. Et osténde fáciem tuam, et salvi érimus.
V. Exsúrge, Christe, ádiuva nos.
R. Et líbera nos propter nomen tuum.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
]]):gsub("\n$", "")
occurrence.previewPrecesFeriales = function(said)
  if not (said) then
    return nil
  end
  return occurrence.PRECES_FERIALES_TEXT
end
occurrence.LITANIAE_MAIORES_TEXT = ([[Kýrie, eléison.
Christe, eléison.
Kýrie, eléison.
Christe, audi nos.
Christe, exáudi nos.

Pater de cælis, Deus, miserére nobis.
Fili, Redémptor mundi, Deus, miserére nobis.
Spíritus Sancte, Deus, miserére nobis.
Sancta Trínitas, unus Deus, miserére nobis.

Sancta María, ora pro nobis.
Sancta Dei Génetrix, ora pro nobis.
Sancta Virgo vírginum, ora pro nobis.
Sancte Míchaël, ora pro nobis.
Sancte Gábriel, ora pro nobis.
Sancte Ráphaël, ora pro nobis.
Omnes sancti Ángeli et Archángeli, oráte pro nobis.
Omnes sancti beatórum Spirítuum órdines, oráte pro nobis.

Sancte Ioánnes Baptísta, ora pro nobis.
Sancte Ioseph, ora pro nobis.
Omnes sancti Patriárchæ et Prophétæ, oráte pro nobis.
Sancte Petre, ora pro nobis.
Sancte Paule, ora pro nobis.
Sancte Andréa, ora pro nobis.
Sancte Iacóbe, ora pro nobis.
Sancte Ioánnes, ora pro nobis.
Sancte Thoma, ora pro nobis.
Sancte Iacóbe, ora pro nobis.
Sancte Philíppe, ora pro nobis.
Sancte Bartolomǽe, ora pro nobis.
Sancte Matthǽe, ora pro nobis.
Sancte Simon, ora pro nobis.
Sancte Thaddǽe, ora pro nobis.
Sancte Matthía, ora pro nobis.
Sancte Bárnaba, ora pro nobis.
Sancte Luca, ora pro nobis.
Sancte Marce, ora pro nobis.
Omnes sancti Apóstoli et Evangelístæ, oráte pro nobis.
Omnes sancti Discípuli Dómini, oráte pro nobis.

Omnes sancti Innocéntes, oráte pro nobis.
Sancte Stéphane, ora pro nobis.
Sancte Laurénti, ora pro nobis.
Sancte Vincénti, ora pro nobis.
Sancti Fabiáne et Sebastiáne, oráte pro nobis.
Sancti Ioánnes et Paule, oráte pro nobis.
Sancti Cosma et Damiáne, oráte pro nobis.
Sancti Gervási et Protási, oráte pro nobis.
Omnes sancti Mártyres, oráte pro nobis.
Sancte Silvéster, ora pro nobis.
Sancte Gregóri, ora pro nobis.
Sancte Ambrósi, ora pro nobis.
Sancte Augustíne, ora pro nobis.
Sancte Hierónyme, ora pro nobis.
Sancte Martíne, ora pro nobis.
Sancte Nicoláe, ora pro nobis.
Omnes sancti Pontífices et Confessóres, oráte pro nobis.
Omnes sancti Doctóres, oráte pro nobis.
Sancte Antóni, ora pro nobis.
Sancte Benedícte, ora pro nobis.
Sancte Bernárde, ora pro nobis.
Sancte Domínice, ora pro nobis.
Sancte Francísce, ora pro nobis.
Omnes sancti Sacerdótes et Levítæ, oráte pro nobis.
Omnes sancti Mónachi et Eremítæ, oráte pro nobis.

Sancta María Magdaléna, ora pro nobis.
Sancta Agatha, ora pro nobis.
Sancta Lúcia, ora pro nobis.
Sancta Agnes, ora pro nobis.
Sancta Cæcília, ora pro nobis.
Sancta Catharína, ora pro nobis.
Sancta Anastásia, ora pro nobis.
Omnes sanctæ Vírgines et Víduæ, oráte pro nobis.
Omnes Sancti et Sanctæ Dei, intercédite pro nobis.

Propítius esto, parce nobis, Dómine.
Propítius esto, exáudi nos, Dómine.
Ab omni malo, líbera nos, Dómine.
Ab omni peccáto, líbera nos, Dómine.
Ab ira tua, líbera nos, Dómine.
A subitánea et improvísa morte, líbera nos, Dómine.
Ab insídiis diáboli, líbera nos, Dómine.
Ab ira et ódio et omni mala voluntáte, líbera nos, Dómine.
A spíritu fornicatiónis, líbera nos, Dómine.
A fúlgure et tempestáte, líbera nos, Dómine.
A flagéllo terræmótus, líbera nos, Dómine.
A peste, fame et bello, líbera nos, Dómine.
A morte perpétua, líbera nos, Dómine.
Per mystérium sanctæ Incarnatiónis tuæ, líbera nos, Dómine.
Per advéntum tuum, líbera nos, Dómine.
Per nativitátem tuam, líbera nos, Dómine.
Per baptísmum et sanctum ieiúnium tuum, líbera nos, Dómine.
Per crucem et passiónem tuam, líbera nos, Dómine.
Per mortem et sepultúram tuam, líbera nos, Dómine.
Per sanctam resurrectiónem tuam, líbera nos, Dómine.
Per admirábilem ascensiónem tuam, líbera nos, Dómine.
Per advéntum Spíritus Sancti Parácliti, líbera nos, Dómine.
In die iudícii, líbera nos, Dómine.

Peccatóres, te rogámus, audi nos.
Ut nobis parcas, te rogámus, audi nos.
Ut nobis indúlgeas, te rogámus, audi nos.
Ut ad veram pœniténtiam nos perdúcere dignéris, te rogámus, audi nos.
Ut Ecclésiam tuam sanctam régere et conserváre dignéris, te rogámus, audi nos.
Ut domnum Apostólicum et omnes ecclesiásticos órdines in sancta religióne conserváre dignéris, te rogámus, audi nos.
Ut inimícos sanctæ Ecclésiæ humiliáre dignéris, te rogámus, audi nos.
Ut régibus et princípibus christiánis pacem et veram concórdiam donáre dignéris, te rogámus, audi nos.
Ut cuncto pópulo christiáno pacem et unitátem largíri dignéris, te rogámus, audi nos.
Ut omnes errántes ad unitátem Ecclésiæ revocáre, et infidéles univérsos ad Evangélii lumen perdúcere dignéris, te rogámus, audi nos.
Ut nosmetípsos in tuo sancto servítio confortáre et conserváre dignéris, te rogámus, audi nos.
Ut mentes nostras ad cæléstia desidéria érigas, te rogámus, audi nos.
Ut ómnibus benefactóribus nostris sempitérna bona retríbuas, te rogámus, audi nos.
Ut ánimas nostras, fratrum, propinquórum et benefactórum nostrórum ab ætérna damnatióne erípias, te rogámus, audi nos.
Ut fructus terræ dare et conserváre dignéris, te rogámus, audi nos.
Ut ómnibus fidélibus defúnctis réquiem ætérnam donáre dignéris, te rogámus, audi nos.
Ut nos exaudíre dignéris, te rogámus, audi nos.
Fili Dei, te rogámus, audi nos.

Agnus Dei, qui tollis peccáta mundi, parce nobis, Dómine.
Agnus Dei, qui tollis peccáta mundi, exáudi nos, Dómine.
Agnus Dei, qui tollis peccáta mundi, miserére nobis.

Christe, audi nos.
Christe, exáudi nos.
Kýrie, eléison.
Christe, eléison.
Kýrie, eléison.

Pater noster, qui es in cælis, sanctificétur nomen tuum: advéniat regnum tuum: fiat volúntas tua, sicut in cælo et in terra. Panem nostrum cotidiánum da nobis hódie: et dimítte nobis débita nostra, sicut et nos dimíttimus debitóribus nostris:
V. Et ne nos indúcas in tentatiónem:
R. Sed líbera nos a malo.

!Psalmus 69 [6]
69:2 Deus, in adiutórium meum inténde: * Dómine, ad adiuvándum me festína.
69:3 Confundántur et revereántur, * qui quærunt ánimam meam.
69:4 Avertántur retrórsum, et erubéscant, * qui volunt mihi mala.
69:4 Avertántur statim erubescéntes, * qui dicunt mihi: Euge, euge.
69:5 Exsúltent et læténtur in te omnes qui quærunt te, * et dicant semper: Magnificétur Dóminus: qui díligunt salutáre tuum.
69:6 Ego vero egénus, et pauper sum: * Deus, ádiuva me.
69:6 Adiútor meus, et liberátor meus es tu: * Dómine, ne moréris.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.

V. Salvos fac servos tuos.
R. Deus meus, sperántes in te.
V. Esto nobis, Dómine, turris fortitúdinis.
R. A fácie inimíci.
V. Nihil profíciat inimícus in nobis.
R. Et fílius iniquitátis non appónat nocére nobis.
V. Dómine, non secúndum peccáta nostra fácias nobis.
R. Neque secúndum iniquitátes nostras retríbuas nobis.
V. Orémus pro Pontífice nostro N.
R. Dóminus consérvet eum, et vivíficet eum, et beátum fáciat eum in terra, et non tradat eum in ánimam inimicórum eius.
V. Orémus pro benefactóribus nostris.
R. Retribúere dignáre, Dómine, ómnibus, nobis bona faciéntibus propter nomen tuum, vitam ætérnam. Amen.
V. Orémus pro fidélibus defúnctis.
R. Réquiem ætérnam dona eis, Dómine, et lux perpétua lúceat eis.
V. Requiéscant in pace.
R. Amen.
V. Pro frátribus nostris abséntibus.
R. Salvos fac servos tuos, Deus meus, sperántes in te.
V. Mitte eis, Dómine, auxílium de sancto.
R. Et de Sion tuére eos.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
secunda Domine, exaudi omittitur

!Oratio
Orémus
Deus, cui próprium est miseréri semper et párcere: súscipe deprecatiónem nostram, ut nos, et omnes fámulos tuos, quos delictórum caténa constríngit, miserátio tuæ pietátis cleménter absólvat.
Exáudi, quǽsumus, Dómine, súpplicum preces, et confiténtium tibi parce peccátis: ut páriter nobis indulgéntiam tríbuas benígnus et pacem.
Ineffábilem nobis, Dómine, misericórdiam tuam cleménter osténde: ut simul nos et a peccátis ómnibus éxuas, et a pœnis, quas pro his merémur, erípias.
Deus, qui culpa offénderis, pœniténtia placáris: preces pópuli tui supplicántis propítius réspice; et flagélla tuæ iracúndiæ, quæ pro peccátis nostris merémur, avérte.
Omnípotens sempitérne Deus, miserére fámulo tuo Pontífici nostro N., et dírige eum secúndum tuam cleméntiam in viam salútis ætérnæ: ut, te donánte, tibi plácita cúpiat, et tota virtúte perfíciat.
Deus, a quo sancta desidéria, recta consília et iusta sunt ópera: da servis tuis illam, quam mundus dare non potest, pacem; ut et corda nostra mandátis tuis dédita, et, hóstium subláta formídine, témpora sint, tua protectióne, tranquílla.
Ure igne Sancti Spíritus renes nostros et cor nostrum, Dómine: ut tibi casto córpore serviámus, et mundo corde placeámus.
Fidélium, Deus, ómnium Cónditor et Redémptor, animábus famulórum famularúmque tuárum remissiónem cunctórum tríbue peccatórum: ut indulgéntiam, quam semper optavérunt, piis supplicatiónibus consequántur.
Actiónes nostras, quǽsumus, Dómine, aspirándo prǽveni et adiuvándo proséquere: ut cuncta nostra orátio et operátio a te semper incípiat, et per te cœpta finiátur.
Omnípotens sempitérne Deus, qui vivórum domináris simul et mortuórum, omniúmque miseréris quos tuos fide et ópere futúros esse prænóscis: te súpplices exorámus; ut, pro quibus effúndere preces decrévimus, quosque vel præsens sǽculum adhuc in carne rétinet vel futúrum iam exútos córpore suscépit, intercedéntibus ómnibus Sanctis tuis, pietátis tuæ cleméntia, ómnium delictórum suórum véniam consequántur.
Per Dóminum nostrum Iesum Christum, Fílium tuum: qui tecum vivit et regnat in unitáte Spíritus Sancti, Deus, per ómnia sǽcula sæculórum.
R. Amen.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
V. Exáudiat nos omnípotens et miséricors Dóminus.
R. Amen.
V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.
R. Amen.
]]):gsub("\n$", "")
occurrence.litaniaeMaioresFlag = function(day, month, dayofweek, dayname0)
  if not (month == 4) then
    return false
  end
  local pasc0 = dayname0 ~= nil and (dayname0:match("^Pasc0")) ~= nil
  if day == 25 then
    return not (pasc0 and dayofweek <= 1)
  end
  if day == 26 then
    return pasc0 and dayofweek == 2
  end
  if day == 27 then
    return pasc0 and dayofweek == 2
  end
  return false
end
occurrence.litaniaeMaioresTriggered = function(hora, month, winnerRule, commemoratioRule, scripturaRule, day, dayofweek, dayname0)
  if not (hora == "Laudes" and month == 4) then
    return false
  end
  local hasLit
  hasLit = function(r)
    return r and (r:lower()):find("laudes litania", 1, true) ~= nil
  end
  return hasLit(winnerRule) or hasLit(commemoratioRule) or hasLit(scripturaRule) or occurrence.litaniaeMaioresFlag(day, month, dayofweek, dayname0)
end
occurrence.previewLitaniaeMaiores = function()
  return occurrence.LITANIAE_MAIORES_TEXT
end
occurrence.TE_DEUM_TEXT = ([[Te Deum laudámus: * te Dóminum confitémur.
Te ætérnum Patrem * omnis terra venerátur.
Tibi omnes Ángeli, * tibi Cæli, et univérsæ Potestátes:
Tibi Chérubim et Séraphim * incessábili voce proclámant:
Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.
Pleni sunt cæli et terra * maiestátis glóriæ tuæ.
Te gloriósus * Apostolórum chorus,
Te Prophetárum * laudábilis númerus,
Te Mártyrum candidátus * laudat exércitus.
Te per orbem terrárum * sancta confitétur Ecclésia,
Patrem * imménsæ maiestátis;
Venerándum tuum verum * et únicum Fílium;
Sanctum quoque * Paráclitum Spíritum.
Tu Rex glóriæ, * Christe.
Tu Patris * sempitérnus es Fílius.
Fit reverentia Tu, ad liberándum susceptúrus hóminem: * non horruísti Vírginis úterum.
Tu, devícto mortis acúleo, * aperuísti credéntibus regna cælórum.
Tu ad déxteram Dei sedes, * in glória Patris.
Iudex créderis * esse ventúrus.
Sequens versus dicitur flexis genibus Te ergo quǽsumus, tuis fámulis súbveni, * quos pretióso sánguine redemísti.
Ætérna fac cum Sanctis tuis * in glória numerári.
Salvum fac pópulum tuum, Dómine, * et bénedic hereditáti tuæ.
Et rege eos, * et extólle illos usque in ætérnum.
Per síngulos dies * benedícimus te.
Fit reverentia, secundum consuetudinem Et laudámus nomen tuum in sǽculum, * et in sǽculum sǽculi.
Dignáre, Dómine, die isto * sine peccáto nos custodíre.
Miserére nostri, Dómine, * miserére nostri.
Fiat misericórdia tua, Dómine, super nos, * quemádmodum sperávimus in te.
In te, Dómine, sperávi: * non confúndar in ætérnum.
]]):gsub("\n$", "")
occurrence.previewTeDeum = function(required)
  if not (required) then
    return nil
  end
  return occurrence.TE_DEUM_TEXT
end
local stripAddedCommemoratio
stripAddedCommemoratio = function(w, hora)
  if not (w and w ~= "") then
    return w
  end
  local lower_hora = (hora or ""):lower()
  local isMajor = (lower_hora:find("laudes", 1, true) or lower_hora:find("vespera", 1, true)) ~= nil
  if not (w:find("!Commemoratio", 1, true)) then
    return w
  end
  local prelude = nil
  if not (isMajor) then
    local pos = w:find("!Commemoratio", 1, true)
    prelude = w:sub(1, pos - 1)
  else
    if lower_hora == "laudes" then
      local best = nil
      local lowered = w:lower()
      local _list_0 = {
        "precedenti",
        "sequenti"
      }
      for _index_0 = 1, #_list_0 do
        local token = _list_0[_index_0]
        local pos = lowered:find(token, 1, true)
        if pos and (not best or pos < best) then
          best = pos
        end
      end
      if best then
        prelude = w:sub(1, best - 1)
      end
    end
  end
  if not (prelude) then
    return w
  end
  return (prelude:gsub("%s*_%s*", "", 1))
end
local isLentOrPassionFeria
isLentOrPassionFeria = function(c)
  local winner = c.winnerPath or ""
  if not (winner:match("^Tempora")) then
    return false
  end
  local dow = c.dayofweek or 0
  if dow == 0 then
    return false
  end
  local dn = (c.dayname0 or ""):lower()
  if dn == "" then
    local fname = winner:match("([^/]+)$")
    dn = ((fname and fname:match("^(%a+%d*)")) or ""):lower()
  end
  if not (dn:match("^quad")) then
    return false
  end
  if dn:match("^quad[1-6]") then
    return true
  end
  return dn == "quadp3" and dow >= 3
end
occurrence.previewOratio = function(latin, c, ctx)
  local ind = c.hora == "Vespera" and c.vespera or 2
  if c.hora == "Vespera" and ((c.version or ctx.version or ""):find("196", 1, true)) and not isLentOrPassionFeria(c) then
    ind = 2
  end
  local oratioPath = c.winnerPath
  local dn = (c.dayname0 or ""):lower()
  local epipOctave = (dn:find("epi1", 1, true) and (c.winnerRule or ""):lower():find("infra octavam epiphaniæ domini", 1, true))
  if (c.winnerRule or ""):lower():find("oratio dominica", 1, true) or epipOctave then
    local name
    if dn:find("epi1", 1, true) or dn:find("nat", 1, true) then
      name = "Epi1-0a"
    else
      name = tostring(c.dayname0) .. "-0"
    end
    oratioPath = office.subdirname("Tempora", c.version or ctx.version) .. name
  end
  local w = nil
  if c.dayofweek > 0 and (c.rank or 0) < 5 then
    local oratioW = occurrence.readResolvedSection(latin, oratioPath, "OratioW", ctx)
    if oratioW and oratioW ~= "" then
      w = oratioW
    end
  end
  if not (w and w ~= "") then
    w = occurrence.readResolvedSection(latin, oratioPath, "Oratio", ctx)
  end
  local indText = occurrence.readResolvedSection(latin, oratioPath, "Oratio " .. tostring(ind), ctx)
  if indText and indText ~= "" then
    w = indText
  end
  if (not w or w == "") and c.communeFile and c.communeFile ~= "" then
    local base = c.communeFile:gsub("%.txt$", "")
    w = occurrence.readResolvedSection(latin, base, "Oratio " .. tostring(ind), ctx)
    if not (w and w ~= "") then
      w = occurrence.readResolvedSection(latin, base, "Oratio " .. tostring(4 - ind), ctx)
    end
    if not (w and w ~= "") then
      w = occurrence.readResolvedSection(latin, base, "Oratio", ctx)
    end
  end
  if not w or w == "" then
    local i = ind
    if ind == 2 then
      w = occurrence.readResolvedSection(latin, c.winnerPath, "Oratio 3", ctx)
    else
      w = occurrence.readResolvedSection(latin, c.winnerPath, "Oratio 2", ctx)
    end
    if not w or w == "" then
      i = 4 - i
      w = occurrence.readResolvedSection(latin, c.winnerPath, "Oratio " .. tostring(i), ctx)
    end
  end
  if (not w or w == "") and (c.winnerPath or ""):find("Tempora") then
    local sunday = office.subdirname("Tempora", c.version or ctx.version) .. tostring(c.dayname0) .. "-0"
    w = occurrence.readResolvedSection(latin, sunday, "Oratio", ctx)
    if not (w and w ~= "") then
      w = occurrence.readResolvedSection(latin, sunday, "Oratio 2", ctx)
    end
  end
  if w then
    w = rtrim(w)
  end
  local name = occurrence.previewName(latin, c.winnerPath, ctx) or occurrence.previewName(latin, c.commemoratioPath, ctx)
  w = (w and occurrence.replaceNdot(w, name)) or w
  return stripAddedCommemoratio(w, c.hora)
end
occurrence.previewAnt = function(latin, c, ctx)
  local pa
  pa = function(w)
    if not (w and w ~= "") then
      return w
    end
    if not (occurrence.alleluiaRequired(((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive)))) then
      return w
    end
    local one
    one = function(l)
      if rtrim(l) == "" then
        return l
      end
      local at = l:find(";;", 1, true)
      if not (at) then
        return occurrence.ensureSingleAlleluia(rtrim(l))
      end
      return tostring(occurrence.ensureSingleAlleluia(rtrim(l:sub(1, at - 1)))) .. tostring(l:sub(at))
    end
    return table.concat((function()
      local _accum_0 = { }
      local _len_0 = 1
      local _list_0 = (splitAll(w, "\n"))
      for _index_0 = 1, #_list_0 do
        local l = _list_0[_index_0]
        _accum_0[_len_0] = one(l)
        _len_0 = _len_0 + 1
      end
      return _accum_0
    end)(), "\n")
  end
  local is_ex = c.communeType == "ex"
  local commune_c = {
    winnerPath = c.winnerPath,
    communeType = c.communeType,
    communeFile = c.communeFile,
    version = c.version,
    followVide = false
  }
  local own_src = ((c.winnerPath or ""):find("Tempora", 1, true) and 2 or 3)
  if c.hora == "Vespera" and c.vespera == 3 then
    local w = occurrence.readResolvedSection(latin, c.winnerPath, "Ant Vespera 3", ctx)
    if w and w ~= "" then
      return pa(w), own_src
    end
    local hasPlainVespera = (occurrence.readResolvedSection(latin, c.winnerPath, "Ant Vespera", ctx)) ~= nil
    if (not hasPlainVespera) and is_ex then
      w = occurrence.getProprium(latin, "Ant Vespera 3", commune_c, ctx)
      if w and w ~= "" then
        return pa(w), occurrence.lastPropriumSource
      end
    end
  end
  local w = occurrence.readResolvedSection(latin, c.winnerPath, "Ant " .. tostring(c.hora), ctx)
  if w and w ~= "" then
    return pa(w), own_src
  end
  if not (is_ex) then
    return nil, nil
  end
  w = occurrence.getProprium(latin, "Ant " .. tostring(c.hora), commune_c, ctx)
  if not (w and w ~= "") then
    return nil, nil
  end
  return pa(w), occurrence.lastPropriumSource
end
occurrence.majorPsalmSourceIndex = function(hora, version, month, day, dayofweek, antSrc, winnerRule)
  local ind = 0
  if (hora == "Laudes" or (hora == "Vespera" and (version or ""):find("1963", 1, true))) and month == 12 and day and day > 16 and day < 24 and dayofweek ~= 0 then
    ind = 1
  end
  if (winnerRule or ""):match("Psalmi%s+ex%s+Psalterio") then
    ind = 0
  end
  if antSrc then
    ind = antSrc
  end
  return ind
end
occurrence.usesDominicaPsalms = function(winnerRule, communeRule, firstAntiphonLine)
  local wr = (winnerRule or ""):lower()
  local cr = (communeRule or ""):lower()
  if not (wr:find("psalmi dominica", 1, true) or cr:find("psalmi dominica", 1, true)) then
    return false
  end
  if wr:find("psalmi feria", 1, true) then
    return false
  end
  return not (firstAntiphonLine or ""):find(";;%s*%d+")
end
occurrence.pairAntiphonsWithPsalmNumbers = function(antiphonLines, psalmNumbers)
  local result = { }
  for i, ref in ipairs(psalmNumbers) do
    local line = antiphonLines[i] or ""
    local marker = line:match(";;%s*(%d+%(.-%))")
    marker = marker or line:match(";;%s*(%d+)")
    table.insert(result, (marker and parsePsalmRef(marker)) or ref)
  end
  return result
end
occurrence.decidePsalm5Override = function(winnerRule, vespera, communeRule, antSource)
  local rule = (winnerRule or ""):lower()
  if rule:find("no psalm5", 1, true) then
    return nil
  end
  local crule = (antSource == 4) and (communeRule or ""):lower() or ""
  if vespera == 3 then
    local n = rule:match("psalm5%s+vespera3%s*=%s*(%d+)")
    if not (n) then
      n = crule:match("psalm5%s+vespera3%s*=%s*(%d+)")
    end
    if n then
      return tonumber(n)
    end
  end
  local n = rule:match("psalm5%s+vespera%s*=%s*(%d+)")
  if not (n) then
    n = crule:match("psalm5%s+vespera%s*=%s*(%d+)")
  end
  return tonumber(n)
end
occurrence.decideAlleluiaSubstitution = function(weekname, hasOwnAntiphon, communeType)
  if not ((weekname or ""):lower():find("pasc", 1, true)) then
    return false
  end
  if communeType == "ex" then
    return false
  end
  return not hasOwnAntiphon
end
occurrence.applyAlleluiaSubstitution = function(antiphonLines, formula)
  local out = { }
  for i, line in ipairs(antiphonLines) do
    local marker = line:match(";;.*$")
    if i == 1 then
      table.insert(out, (marker and (formula .. marker) or formula))
    else
      table.insert(out, marker or "")
    end
  end
  return out
end
occurrence.previewAlleluiaAntiphon = function(latin, ctx)
  local raw = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Alleluia", ctx)
  local u = (raw and raw:match("^v%.%s*(.-)%.")) or "Allelúja"
  local l = u:lower()
  return tostring(u) .. ", * " .. tostring(l) .. ", " .. tostring(l) .. "."
end
occurrence.replaceNdot = function(text, name)
  if not (text and name and name ~= "") then
    return text
  end
  local s1 = text:find("N%.")
  if not (s1) then
    return text
  end
  local s2 = text:find("N%.", s1 + 2)
  if not (s2) then
    return text
  end
  return text:sub(1, s1 - 1) .. name .. text:sub(s2 + 2)
end
occurrence.previewName = function(latin, path, ctx)
  if not (path and path ~= "") then
    return nil
  end
  local raw = occurrence.readResolvedSection(latin, path, "Name", ctx)
  if not (raw and raw ~= "") then
    return nil
  end
  return raw:match("^[^\n]*")
end
local ALLELUIA_SPELLINGS = {
  "alleluia",
  "allelúia",
  "alleluja",
  "allelúja"
}
local endsWithDoubleAlleluia
endsWithDoubleAlleluia = function(text)
  if not (text and text ~= "") then
    return false
  end
  local tail = ((text:gsub("%s+$", "")):gsub("%p$", "")):lower()
  for _index_0 = 1, #ALLELUIA_SPELLINGS do
    local a = ALLELUIA_SPELLINGS[_index_0]
    for _index_1 = 1, #ALLELUIA_SPELLINGS do
      local b = ALLELUIA_SPELLINGS[_index_1]
      local _list_0 = {
        ", ",
        ". "
      }
      for _index_2 = 1, #_list_0 do
        local sep = _list_0[_index_2]
        local suffix = tostring(a) .. tostring(sep) .. tostring(b)
        if #tail >= #suffix and tail:sub(-#suffix) == suffix then
          return true
        end
      end
    end
  end
  return false
end
local endsWithAlleluia
endsWithAlleluia = function(core)
  local lc = core:lower()
  for _index_0 = 1, #ALLELUIA_SPELLINGS do
    local spelling = ALLELUIA_SPELLINGS[_index_0]
    if #lc >= #spelling and lc:sub(-#spelling) == spelling then
      return true
    end
  end
  return false
end
occurrence.decideNineLessonBenedictions = function(num, rankText, winnerPath, communeFile, lectio9IsGospel, rule)
  if num ~= 3 then
    return {
      branch = "plain",
      nocturn = num
    }
  end
  local wp = (winnerPath or ""):lower()
  local is1225 = wp:find("12-25", 1, true) ~= nil
  local cujusIdx = nil
  if not is1225 and (wp:find("sancti", 1, true) or wp:find("quad5-5", 1, true)) then
    local rt = (rankText or ""):lower()
    local cf = (communeFile or ""):lower()
    local isSs = rt:match("%f[%a]ss?%.") ~= nil or rt:find("sanctorum", 1, true)
    local isBmv = cf:find("c11", 1, true) or cf:find("08-15", 1, true) or cf:find("09-08", 1, true) or cf:find("12-08", 1, true)
    if isSs or isBmv then
      cujusIdx = 4 + occurrence.cujusQ(rule, communeFile, rankText)
    end
  end
  return {
    branch = "n3",
    is1225 = is1225,
    cujusIdx = cujusIdx,
    applyEva = not is1225,
    applyEv9 = (not is1225) and lectio9IsGospel
  }
end
occurrence.previewNineLessonBenedictions = function(latin, num, c, ctx)
  local lines
  lines = function(key)
    local text = occurrence.readResolvedSection(latin, "Psalterium/Benedictions", key, ctx)
    if not (text and text ~= "") then
      return { }
    end
    return splitAll((rtrim(text)), "\n")
  end
  local abs = lines("Absolutiones")
  local decision = occurrence.decideNineLessonBenedictions(num, c.rankText, c.winnerPath, c.communeFile, c.lectio9IsGospel, c.rule)
  local ben
  if decision.branch == "plain" then
    ben = lines("Nocturn " .. tostring(decision.nocturn))
  elseif decision.is1225 then
    ben = lines("Nocturn 3 12-25")
  else
    local n3 = lines("Nocturn 3")
    if not (#n3 >= 3) then
      return nil
    end
    local out = {
      n3[1],
      n3[2],
      n3[3]
    }
    if decision.cujusIdx then
      out[2] = n3[decision.cujusIdx] or n3[2]
    end
    if decision.applyEva then
      local eva = lines("Evangelica")
      out[1] = eva[1] or out[1]
    end
    if decision.applyEv9 then
      local ev9 = lines("Evangelica9")
      out[3] = ev9[1] or out[3]
    end
    ben = out
  end
  if not (ben and #ben > 0) then
    return nil
  end
  local absIdx
  if decision.branch == "plain" then
    absIdx = decision.nocturn
  else
    absIdx = 3
  end
  return {
    absolutio = abs[absIdx],
    benedictions = ben
  }
end
occurrence.ensureSingleAlleluia = function(text)
  if not (text and text ~= "") then
    return text
  end
  local core = ((text:gsub("%s+$", "")):gsub("%)$", "")):gsub("%p$", "")
  if endsWithAlleluia(core) then
    return text
  end
  local stripped = (text:gsub("%s+$", "")):gsub("%p$", "")
  return tostring(stripped) .. ", allelúja."
end
occurrence.benedicamusAlleluia = function(text, dayname0, dayofweek, hora, duplexText, commemoratio, vespera)
  if not (text and text ~= "") then
    return text
  end
  if not (hora == "Laudes" or hora == "Vespera") then
    return text
  end
  local dn = (dayname0 or ""):lower()
  local cn = (commemoratio or ""):lower()
  local septuagesima_vesp = dayofweek == 6 and hora == "Vespera" and (dn:find("quadp1", 1, true) or (tonumber(vespera) == 3 and cn:find("quadp1-0", 1, true)))
  if not (dn:find("pasc0", 1, true) or septuagesima_vesp) then
    return text
  end
  local duplex = (duplexText or "Allelúja, allelúja."):gsub("%s+$", "")
  duplex = duplex:lower()
  local out
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = (splitAll((rtrim(text)), "\n"))
    for _index_0 = 1, #_list_0 do
      local l = _list_0[_index_0]
      _accum_0[_len_0] = (l:match("%.$") and tostring(l:sub(1, -2)) .. ", " .. tostring(duplex) or l)
      _len_0 = _len_0 + 1
    end
    out = _accum_0
  end
  return table.concat(out, "\n")
end
occurrence.postprocessVr = function(text, dayname0, votive)
  if not (text and text ~= "") then
    return text
  end
  if not (occurrence.alleluiaRequired(dayname0, votive)) then
    return text
  end
  local lines = splitAll(text, "\n")
  local cut = nil
  for i = 1, #lines do
    if lines[i]:match("^%s*R/?%.") then
      cut = i
      break
    end
  end
  if not (cut and cut > 1) then
    return occurrence.ensureSingleAlleluia(rtrim(text))
  end
  local versicle = table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    for i = 1, cut - 1 do
      _accum_0[_len_0] = lines[i]
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end)(), "\n")
  local response = table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    for i = cut, #lines do
      _accum_0[_len_0] = lines[i]
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end)(), "\n")
  return tostring(occurrence.ensureSingleAlleluia(rtrim(versicle))) .. "\n" .. tostring(occurrence.ensureSingleAlleluia(rtrim(response)))
end
occurrence.ensureDoubleAlleluia = function(text)
  if not (text and text ~= "") then
    return text
  end
  if endsWithDoubleAlleluia(text) then
    return text
  end
  local out = text:gsub("%s*%*%s*(.)", (function(first)
    return " " .. tostring(first:lower())
  end), 1)
  out = out:gsub("%s+$", "")
  out = out:gsub("%p$", "")
  return tostring(out) .. ", * Allelúja, allelúja."
end
occurrence.postprocessShortResp = function(latin, ctx, text, rule, hora, dayname0, votive)
  if not (text and text ~= "") then
    return text
  end
  local r = rule or ""
  local cumAlleluja = r:find("Responsory Breve cum Alleluja", 1, true) ~= nil
  local active = occurrence.alleluiaRequired(dayname0, votive) or (cumAlleluja and (hora == "Tertia" or hora == "Sexta" or hora == "Nona"))
  if not (active) then
    return text
  end
  local duplex = occurrence.prayer(latin, ctx, "Alleluia Duplex") or "Allelúja, allelúja."
  duplex = (splitAll(rtrim(duplex), "\n"))[1] or duplex
  local out = { }
  local inRange, closed, rlines, vr = false, false, 0, false
  for line in (text:gsub("&Gloria1?", "&Gloria1")):gmatch("([^\n]*)\n?") do
    local isDoxology = (line:find("&Gloria", 1, true) ~= nil) or (line:match("^V%.%s*Glória Patri") ~= nil) or (line:match("^V%.%s*Réquiem ætérnam") ~= nil)
    local isR = (not isDoxology) and line:match("^R%.") ~= nil
    local isV = (not isDoxology) and line:match("^V%.") ~= nil
    local here = false
    if inRange then
      here = true
      if isR then
        rlines = rlines + 1
        if rlines >= 3 then
          inRange = false
        end
      end
    elseif not closed and line:match("^R%.br%.") then
      inRange, here = true, true
    end
    if not (inRange) then
      closed = true
    end
    if here then
      local vrHere = false
      if vr then
        vrHere = true
        if isR then
          vr = false
        end
      elseif isV then
        vr, vrHere = true, true
      end
      if vrHere and isR then
        line = "R. " .. tostring(duplex)
      elseif isR then
        line = occurrence.ensureDoubleAlleluia(line)
      end
    elseif (isV or isR) and not cumAlleluja then
      line = occurrence.ensureSingleAlleluia(line)
    end
    table.insert(out, line)
  end
  if #out > 0 and out[#out] == "" then
    table.remove(out)
  end
  return table.concat(out, "\n")
end
occurrence.processInlineAlleluias = function(text, paschal)
  if not (text and text ~= "") then
    return text
  end
  local out = text
  for _index_0 = 1, #ALLELUIA_SPELLINGS do
    local spelling = ALLELUIA_SPELLINGS[_index_0]
    local cls = table.concat((function()
      local _accum_0 = { }
      local _len_0 = 1
      for c in spelling:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        _accum_0[_len_0] = (#c == 1 and c:match("%a")) and "[" .. tostring(c:upper()) .. tostring(c) .. "]" or c
        _len_0 = _len_0 + 1
      end
      return _accum_0
    end)())
    local pattern = "%(" .. tostring(cls) .. "[^%)]-%)"
    if paschal then
      out = out:gsub(pattern, function(m)
        return " " .. tostring(m:sub(2, -2)) .. " "
      end)
    else
      out = out:gsub(pattern, "")
    end
  end
  out = out:gsub("[ \t]+", " ")
  return out:gsub(" +\n", "\n")
end
occurrence.suppressAlleluiaRequired = function(dayname0, dayofweek, hora)
  local dn = (dayname0 or ""):lower()
  local inSeason = dn:find("quadp", 1, true) or dn:match("^quad[1-5]") or dn:match("^quad6%-[0-5]")
  if not (inSeason) then
    return false
  end
  local septuagesima_vesp = dayofweek == 6 and ((hora or ""):lower():find("vespera", 1, true) ~= nil) and dn:find("quadp1", 1, true)
  return not septuagesima_vesp
end
occurrence.suppressAlleluia = function(text)
  if not (text and text ~= "") then
    return text
  end
  local out = text
  for _index_0 = 1, #ALLELUIA_SPELLINGS do
    local spelling = ALLELUIA_SPELLINGS[_index_0]
    local cls = table.concat((function()
      local _accum_0 = { }
      local _len_0 = 1
      for c in spelling:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        _accum_0[_len_0] = (#c == 1 and c:match("%a")) and "[" .. tostring(c:upper()) .. tostring(c) .. "]" or c
        _len_0 = _len_0 + 1
      end
      return _accum_0
    end)())
    out = out:gsub("[,%.]?%s*" .. tostring(cls), "")
  end
  return out
end
occurrence.alleluiaRequired = function(dayname0, votive)
  local dn = (dayname0 or ""):lower()
  local v = (votive or ""):lower()
  return (dn:find("pasc")) ~= nil and not (v:find("c9", 1, true) or v:find("c12", 1, true))
end
occurrence.matinsLectioResponsoryAlleluia = function(text)
  local normalized = (text or ""):gsub("%s*~%s*", " ")
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for line in (normalized .. "\n"):gmatch("([^\n]*)\n") do
      _accum_0[_len_0] = line
      _len_0 = _len_0 + 1
    end
    lines = _accum_0
  end
  if lines[2] then
    lines[2] = occurrence.ensureSingleAlleluia(lines[2])
  end
  if lines[4] then
    lines[4] = occurrence.ensureSingleAlleluia(lines[4])
  end
  if #lines > 0 then
    lines[#lines] = occurrence.ensureSingleAlleluia(lines[#lines])
  end
  return table.concat(lines, "\n")
end
local insertGloriaAfterR
insertGloriaAfterR = function(text)
  local nlPos = nil
  for i = #text, 1, -1 do
    if text:sub(i, i) == "\n" then
      nlPos = i
      break
    end
  end
  local beforeLast = nlPos and text:sub(1, nlPos) or ""
  local lastLine = nlPos and text:sub(nlPos + 1) or text
  local rPos = lastLine:find("R%.")
  if not (rPos) then
    return text
  end
  local captured = lastLine:sub(rPos)
  return beforeLast .. lastLine:sub(1, rPos - 1) .. captured .. "\n&Gloria1\n" .. captured
end
local removeFromGloriaOnward
removeFromGloriaOnward = function(text)
  local p = text:find("&Gloria")
  if not (p and p > 1) then
    return text
  end
  return text:sub(1, p - 2)
end
occurrence.responsoryGloria = function(lectioText, num, version, winnerPath, rule, teDeumAfterNext)
  local w = (lectioText or ""):gsub("&Gloria1?", "&Gloria1")
  local wp = (winnerPath or ""):lower()
  local rl = (rule or ""):lower()
  if (num == 1 and (wp:find("adv1%-0") or wp:find("pasc0%-0"))) or rl:find("requiem gloria", 1, true) then
    return w
  end
  local rpn = rl:find("12 lectio", 1, true) and 4 or 3
  local v = (version or ""):lower()
  local isMonasticOrOP = v:match("^monastic") ~= nil or v:match("^praedicatorum") ~= nil
  local fires = (num % rpn == 0) or ((not isMonasticOrOP) and num % rpn == rpn - 1 and teDeumAfterNext)
  if fires then
    if w:lower():find("&gloria") then
      return w
    end
    local trimmed = (w:gsub("[%s_]*$", ""))
    return insertGloriaAfterR(trimmed)
  else
    return removeFromGloriaOnward(w)
  end
end
occurrence.decideScripturaPath = function(rank, tname)
  if not (tname and tname ~= "") then
    return nil
  end
  if not ((rank or 0) < 7) then
    return nil
  end
  return tname
end
occurrence.replaceNdot = function(s, name)
  if not (s and s:find("N%.")) then
    return s
  end
  if not (name and name ~= "") then
    return s
  end
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = (splitAll(name, "\n"))
    for _index_0 = 1, #_list_0 do
      local l = _list_0[_index_0]
      if rtrim(l) ~= "" then
        _accum_0[_len_0] = rtrim(l)
        _len_0 = _len_0 + 1
      end
    end
    lines = _accum_0
  end
  local tagged
  tagged = function(tag)
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #lines do
      local l = lines[_index_0]
      if l:find(tostring(tag) .. "=", 1, true) then
        _accum_0[_len_0] = l
        _len_0 = _len_0 + 1
      end
    end
    return _accum_0
  end
  local has
  has = function(tag)
    return #tagged(tag) > 0
  end
  local picked
  if (s:match("^[OÓ],?%s") or s:find("O Doctor optime", 1, true)) and has("Ant") then
    picked = tagged("Ant")
  elseif s:match("^L..-N%.%.") and has("Invit") then
    picked = tagged("Invit")
  elseif has("Oratio") then
    picked = tagged("Oratio")
  else
    picked = lines
  end
  local name0 = picked[1] or ""
  name0 = name0:gsub("^.-=", "")
  if name0 == "" then
    return s
  end
  s = s:gsub("N%. .-N%.", name0, 1)
  return s:gsub("N%.", name0)
end
occurrence.dominusVobiscum = function(latin, ctx, said)
  local dominus = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Dominus", ctx) or ""
  local dlines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for l in dominus:gmatch("[^\n]+") do
      _accum_0[_len_0] = l
      _len_0 = _len_0 + 1
    end
    dlines = _accum_0
  end
  local chosen
  if ctx and ctx.in_communi then
    chosen = {
      dlines[1],
      dlines[2]
    }
  elseif said then
    chosen = {
      dlines[5]
    }
  else
    chosen = {
      dlines[3],
      dlines[4]
    }
  end
  local picked
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #chosen do
      local l = chosen[_index_0]
      if l and l ~= "" then
        _accum_0[_len_0] = l
        _len_0 = _len_0 + 1
      end
    end
    picked = _accum_0
  end
  return table.concat(picked, "\n")
end
occurrence.resolveDollarMarkers = function(latin, ctx, text, depth)
  if depth >= MAX_INCLUSION_DEPTH then
    return text
  end
  local changed = false
  local out = { }
  for line in (text or ""):gmatch("([^\n]*)\n?") do
    local resolved = nil
    local name = line:match("^%s*%$(%S.*%S)%s*$")
    if name then
      name = (name:gsub("%.", ""))
    end
    if name then
      if name == "Domine exaudi" and ctx and ctx.in_communi then
        resolved = occurrence.dominusVobiscum(latin, ctx, false)
      else
        resolved = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", name, ctx)
      end
      if resolved and resolved ~= "" then
        resolved = occurrence.resolveDollarMarkers(latin, ctx, resolved, depth + 1)
        for rl in resolved:gmatch("([^\n]*)\n?") do
          table.insert(out, rl)
        end
        changed = true
      else
        table.insert(out, line)
      end
    else
      table.insert(out, line)
    end
  end
  text = table.concat(out, "\n")
  if changed then
    text = occurrence.resolveDollarMarkers(latin, ctx, text, depth + 1)
  end
  return text
end
occurrence.capitulumVersum2Applies = function(rule, hora)
  local h = (hora or "")
  if h == "Completorium" then
    return false, false
  end
  for line in (rule or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      do
        local l = line:lower()
        local idx = l:find("capitulum versum 2", 1, true)
        if not (idx) then
          _continue_0 = true
          break
        end
        local tail = l:sub(idx + #"capitulum versum 2")
        if tail:find("nisi ad laudes", 1, true) and h == "Laudes" then
          return false, true
        end
        if tail:find("ad laudes tantum", 1, true) and h ~= "Laudes" then
          return false, false
        end
        if tail:find("ad laudes et vesperas", 1, true) and not (h == "Laudes" or h == "Vespera") then
          return false, false
        end
        return true, false
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return false, false
end
occurrence.ruleOmits = function(rule, item, hora)
  local item_lower = item:lower()
  local hora_lower = (hora or ""):lower()
  for line in (rule or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      do
        local l = line:lower()
        local idx = l:find("omit", 1, true)
        if not (idx) then
          _continue_0 = true
          break
        end
        if not (l:find(item_lower, idx, true)) then
          _continue_0 = true
          break
        end
        if l:find("ad matutinum", 1, true) and hora_lower ~= "matutinum" then
          _continue_0 = true
          break
        end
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
occurrence.prayer = function(latin, ctx, name)
  local text
  if name == "Domine exaudi" and ctx and ctx.in_communi then
    text = occurrence.dominusVobiscum(latin, ctx, false)
  else
    text = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", name, ctx)
  end
  if text and text ~= "" then
    text = occurrence.resolveDollarMarkers(latin, ctx, text, 0)
  end
  if text and text ~= "" and ctx and ctx.in_communi then
    text = text:gsub("Jube, Dómine, benedícere", "Jube, domne, benedícere")
    text = text:gsub("Iube, Dómine, benedícere", "Iube, domne, benedícere")
  end
  return (text and text ~= "" and rtrim(text)) or nil
end
occurrence.rubric = function(latin, ctx, name)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Common/Rubricae", name, ctx)
  if text and text ~= "" then
    text = occurrence.resolveDollarMarkers(latin, ctx, text, 0)
  end
  return (text and text ~= "" and rtrim(text)) or name
end
occurrence.previewAlleluiaVersicle = function(latin, ctx, weekname, commemoratio)
  local text = occurrence.prayer(latin, ctx, "Alleluia")
  if not (text and text ~= "") then
    return text
  end
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for l in text:gmatch("[^\n]+") do
      _accum_0[_len_0] = l
      _len_0 = _len_0 + 1
    end
    lines = _accum_0
  end
  if not (#lines >= 2) then
    return text
  end
  local dn = (weekname or ""):lower()
  local cn = (commemoratio or ""):lower()
  local vespera = tonumber(ctx.vespera) or 0
  local septuagesima_vesp = ctx.dayofweek == 6 and ((ctx.hora or ""):lower():find("vespera", 1, true) ~= nil) and ((vespera == 1 and dn:find("quadp1", 1, true)) or (vespera == 3 and cn:find("quadp1-0", 1, true)))
  if dn:find("quad", 1, true) and not septuagesima_vesp then
    return lines[2]
  else
    return lines[1]
  end
end
occurrence.previewMinorHourPsalmN = function(latin, ctx, psnum, v1, v2, v1suf, v2suf, antline)
  local file = "Psalterium/Psalmorum/Psalm" .. tostring(psnum)
  local lines = latin:read(tostring(file) .. ".txt")
  if #lines == 0 then
    return ""
  end
  v1suf = v1suf or ""
  v2suf = v2suf or ""
  local heading = psalmHeading(lines, psnum, v1, v2, v1suf, v2suf)
  local selected = { }
  local in_range = not v1
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    local num, suf = line:match("^%d+:(%d+)([a-z]?)")
    local verse_start = tonumber(num) or 0
    suf = suf or ""
    if v1 and not in_range and (verse_start > v1 or (verse_start == v1 and suf >= v1suf)) then
      in_range = true
    end
    if v1 and in_range and (verse_start > v2 or (verse_start == v2 and v2suf ~= "" and suf > v2suf)) then
      break
    end
    if in_range then
      table.insert(selected, line)
    end
  end
  applyAntCross(selected, antline, psnum)
  local parts
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #selected do
      local line = selected[_index_0]
      _accum_0[_len_0] = formatVerseLine(line)
      _len_0 = _len_0 + 1
    end
    parts = _accum_0
  end
  local output = {
    heading
  }
  for _index_0 = 1, #parts do
    local p = parts[_index_0]
    table.insert(output, p)
  end
  if psnum == 210 then
    return table.concat(output, "\n")
  end
  if occurrence.triduumGloriaOmitted((ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)) then
    table.insert(output, "Gloria omittitur")
  elseif ctx and ctx.requiemGloria then
    local req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
    if req ~= "" then
      table.insert(output, req)
    end
  else
    local gloria = occurrence.prayer(latin, ctx, "Gloria")
    if gloria and gloria ~= "" then
      table.insert(output, gloria)
    end
  end
  return table.concat(output, "\n")
end
local minorHourDayKey
minorHourDayKey = function(dayofweek)
  local keys = {
    "Dominica",
    "Feria II",
    "Feria III",
    "Feria IV",
    "Feria V",
    "Feria VI",
    "Sabbato"
  }
  return keys[(dayofweek or 0) + 1] or "Dominica"
end
occurrence.minorHourRow = function(latin, ctx, hour, dayofweek)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi minor", hour, ctx)
  local key = {
    {
      "Dominica"
    },
    {
      "Feria II"
    },
    {
      "Feria III"
    },
    {
      "Feria IV"
    },
    {
      "Feria V"
    },
    {
      "Feria VI"
    },
    {
      "Sabbato"
    }
  }
  local daykey = key[(dayofweek or 0) + 1]
  if not (daykey) then
    return nil
  end
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for l in (text or ""):gmatch("[^\n]+") do
      _accum_0[_len_0] = l
      _len_0 = _len_0 + 1
    end
    lines = _accum_0
  end
  local idx = nil
  for i, l in ipairs(lines) do
    local trimmed = l:gsub("^%s+", "")
    if trimmed:sub(1, #daykey[1]) == daykey[1] and trimmed:find("=", #daykey[1] + 1, true) then
      idx = i
      break
    end
  end
  if not (idx) then
    return nil
  end
  local antiphon = (lines[idx]:gsub("^%s*" .. daykey[1] .. "%s*=%s*", "")):gsub("%s*$", "")
  local psalms = { }
  local nextline = lines[idx + 1]
  if nextline then
    for tok in (nextline:gsub("%s", "")):gmatch("[^,]+") do
      local ref = parsePsalmRef(tok)
      if ref then
        table.insert(psalms, ref)
      end
    end
  end
  return {
    antiphon = antiphon,
    psalms = psalms
  }
end
local gettemporaPsalmiMinor
gettemporaPsalmiMinor = function(dayname0, dayofweek, winnerName)
  local dn = (dayname0 or ""):lower()
  if dn == "" then
    return ""
  end
  if dn:match("^adv") then
    return "Adv"
  end
  if dn:match("^quad[56]") then
    return "Quad5"
  end
  if dn:match("^quad") and not dn:match("^quadp") then
    return "Quad"
  end
  if dn:match("^pasc") then
    return "Pasch"
  end
  return ""
end
local secundaDomineExaudi
secundaDomineExaudi = function(latin, ctx)
  return occurrence.dominusVobiscum(latin, ctx, true)
end
occurrence.previewSpecialHora = function(latin, ctx, winnerPath, hora, martyrCtx)
  if not (winnerPath and winnerPath ~= "") then
    return nil
  end
  local text = occurrence.readResolvedSection(latin, winnerPath, "Special " .. tostring(hora), ctx)
  if not (text and text ~= "") then
    return nil
  end
  local winner_rule = occurrence.readResolvedSection(latin, winnerPath, "Rule", ctx) or ""
  local gloria_key = winner_rule:lower():find("requiem gloria", 1, true) and "Requiem" or "Gloria"
  local psctx = ctx
  if gloria_key == "Requiem" then
    psctx = {
      requiemGloria = true
    }
    for k, v in pairs(ctx) do
      psctx[k] = v
    end
  end
  local out = { }
  local processLines
  processLines = function(body)
    for raw in body:gmatch("[^\n]+") do
      local _continue_0 = false
      repeat
        local line = rtrim(raw)
        if line == "" then
          _continue_0 = true
          break
        end
        if line == "&special('#Martyrologium', 'Latin')" then
          if martyrCtx then
            local mok, mtext = pcall(occurrence.previewPrimaMartyrologium, latin, ctx, martyrCtx.day, martyrCtx.month, martyrCtx.year, winner_rule)
            if mok and mtext and mtext ~= "" then
              table.insert(out, "\n\n[" .. tostring(occurrence.setcomment(latin, ctx, "Martyrologium", "Martyrologium", 0)) .. "]\n" .. tostring(mtext))
            end
          end
          _continue_0 = true
          break
        end
        local hashname = line:match("^#(.+)$")
        if hashname then
          table.insert(out, "\n\n[" .. tostring(hashname) .. "]")
          _continue_0 = true
          break
        end
        if line:sub(1, 1) == "!" then
          if not (line:match("^!Special %a+$")) then
            table.insert(out, line)
          end
          _continue_0 = true
          break
        end
        local dollar = line:match("^%$(.+)$")
        if dollar then
          local resolved = occurrence.prayer(latin, ctx, dollar)
          if resolved and resolved ~= "" then
            resolved = (resolved:gsub("&Dominus_vobiscum%d?%s*$", secundaDomineExaudi(latin, ctx)))
            if resolved ~= "" then
              table.insert(out, resolved)
            end
          end
          _continue_0 = true
          break
        end
        local n, a, b = line:match("&psalm%((%d+)%s*,%s*(%d+)%s*,%s*(%d+)%)")
        if n then
          local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, tonumber(n), psctx, tonumber(a), tonumber(b))
          if ps_ok and ps_text and ps_text ~= "" then
            table.insert(out, ps_text)
          end
          _continue_0 = true
          break
        end
        local n2 = line:match("&psalm%((%d+)%)")
        if n2 then
          local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, tonumber(n2), psctx)
          if ps_ok and ps_text and ps_text ~= "" then
            table.insert(out, ps_text)
          end
          _continue_0 = true
          break
        end
        local special_name = line:match("&special%('([^']+)'")
        if special_name then
          local sp_text = occurrence.readResolvedSection(latin, winnerPath, special_name, ctx)
          if sp_text and sp_text ~= "" then
            processLines(sp_text)
          end
          _continue_0 = true
          break
        end
        local v_rest = line:match("^v%.%s*(.+)$")
        if v_rest then
          table.insert(out, v_rest)
          _continue_0 = true
          break
        end
        if line == "&Gloria" or line == "&Gloria1" then
          local resolved = occurrence.prayer(latin, ctx, gloria_key)
          if resolved and resolved ~= "" then
            table.insert(out, resolved)
          end
          _continue_0 = true
          break
        end
        if line:match("^&Dominus_vobiscum%d?$") then
          local sec = secundaDomineExaudi(latin, ctx)
          if sec ~= "" then
            table.insert(out, sec)
          end
          _continue_0 = true
          break
        end
        table.insert(out, line)
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
  end
  processLines(text)
  return (#out > 0 and table.concat(out, "\n")) or nil
end
occurrence.previewSpecialCompletorium = function(latin, ctx, winnerPath)
  return occurrence.previewSpecialHora(latin, ctx, winnerPath, "Completorium", nil)
end
occurrence.previewSpecialHoraPsalmody = function(latin, ctx, winnerPath, hora)
  if not (winnerPath and winnerPath ~= "") then
    return nil
  end
  local text = occurrence.readResolvedSection(latin, winnerPath, "Special " .. tostring(hora), ctx)
  if not (text and text ~= "") then
    return nil
  end
  local winner_rule = occurrence.readResolvedSection(latin, winnerPath, "Rule", ctx) or ""
  local psctx = ctx
  if winner_rule:lower():find("requiem gloria", 1, true) then
    psctx = {
      requiemGloria = true
    }
    for k, v in pairs(ctx) do
      psctx[k] = v
    end
  end
  local parts = { }
  for line in text:gmatch("[^\n]+") do
    local n, a, b = line:match("&psalm%((%d+)%s*,%s*(%d+)%s*,%s*(%d+)%)")
    if n then
      local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, tonumber(n), psctx, tonumber(a), tonumber(b))
      if ps_ok and ps_text and ps_text ~= "" then
        table.insert(parts, ps_text)
      end
    else
      local n2 = line:match("&psalm%((%d+)%)")
      if n2 then
        local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, tonumber(n2), psctx)
        if ps_ok and ps_text and ps_text ~= "" then
          table.insert(parts, ps_text)
        end
      end
    end
  end
  return (#parts > 0 and table.concat(parts, "\n\n")) or nil
end
occurrence.previewCanticleQuicumque = function(latin, ctx)
  local lines = latin:read("Psalterium/Psalmorum/Psalm234.txt")
  if #lines == 0 then
    return ""
  end
  local title1, title2 = "Canticum Quicumque", "Symbolum Athanasium"
  local start = 1
  local inner = lines[1]:match("^%((.-)%)%s*$")
  if inner then
    local t1, t2 = inner:match("^(.-)%s*%*%s*(.+)$")
    if t1 and t2 then
      title1, title2 = t1, t2
    end
    start = 2
  end
  occurrence.psalm_counter = occurrence.psalm_counter + 1
  local counter_text = " [" .. tostring(occurrence.psalm_counter) .. "]"
  local output = {
    "!" .. tostring(title1) .. tostring(counter_text),
    "!" .. tostring(title2)
  }
  for i = start, #lines do
    table.insert(output, formatVerseLine(lines[i]))
  end
  if occurrence.triduumGloriaOmitted((ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)) then
    table.insert(output, "Gloria omittitur")
  elseif ctx and ctx.requiemGloria then
    local req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
    if req ~= "" then
      table.insert(output, req)
    end
  else
    local gloria = occurrence.prayer(latin, ctx, "Gloria")
    if gloria and gloria ~= "" then
      table.insert(output, gloria)
    end
  end
  return table.concat(output, "\n")
end
occurrence.previewMinorPsalmody = function(latin, ctx, hour, dayofweek, weekname, opts)
  opts = opts or { }
  local rank = opts.rank or 0
  local rule = opts.winnerRule or ""
  local communeType = opts.communeType or ""
  local communerule
  if communeType == "ex" then
    communerule = (opts.communeRule or "")
  else
    communerule = ""
  end
  local winnerPath = opts.winnerPath or ""
  local winnerName = opts.winnerName or ""
  local winnerRankText = opts.winnerRankText or ""
  local communeFile = opts.communeFile or ""
  local version = ctx.version or ""
  local special = occurrence.previewSpecialHoraPsalmody(latin, ctx, winnerPath, hour)
  if special then
    return special, nil
  end
  local hasDominica
  hasDominica = function(t)
    local s = (t or ""):lower()
    return s:find("psalmi%s*minores%s*dominica") or s:find("psalmi%s*dominica")
  end
  local hasExPsalterio
  hasExPsalterio = function(t)
    local s = (t or ""):lower()
    return s:find("psalmi%s*minores%s*ex%s*psalterio") or s:find("psalmi%s*ex%s*psalterio")
  end
  local hasSineAnt
  hasSineAnt = function(t)
    return (t or ""):lower():match("minores%s*sine%s*antiphona") ~= nil
  end
  local hasHoras1960Feria
  hasHoras1960Feria = function(t)
    return (t or ""):lower():match("horas1960%s*feria") ~= nil
  end
  local hasAntiphonasHoras
  hasAntiphonasHoras = function(t)
    return (t or ""):lower():match("antiphonas%s*horas") ~= nil
  end
  local is1960 = version:find("1960", 1, true) ~= nil
  local saturda = hour == "Completorium" and dayofweek == 6 and (winnerRankText:lower():match("dominica")) ~= nil and not (weekname or ""):lower():find("nat", 1, true)
  local i = 2 * dayofweek
  if saturda then
    i = 12
  end
  if hasDominica(rule) or (hasDominica(communerule) and not hasExPsalterio(rule)) then
    i = 0
  end
  local isSanctiPath = (winnerPath:lower():find("sancti", 1, true)) ~= nil
  local isNat23Path = (winnerPath:lower():match("nat[23]")) ~= nil
  local feriaReset = is1960 and (hasHoras1960Feria(rule) or (isSanctiPath and rank < 5) or ((isSanctiPath or isNat23Path) and rank < 6 and hour ~= "Completorium"))
  if feriaReset then
    i = 2 * dayofweek
  end
  if saturda then
    i = 12
  end
  local row = occurrence.minorHourRow(latin, ctx, hour, (i / 2))
  if not (row and #row.psalms > 0) then
    return "", nil
  end
  local antiphon = row.antiphon
  local psalms
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = row.psalms
    for _index_0 = 1, #_list_0 do
      local ref = _list_0[_index_0]
      _accum_0[_len_0] = ref
      _len_0 = _len_0 + 1
    end
    psalms = _accum_0
  end
  local has117 = false
  for _index_0 = 1, #psalms do
    local ref = psalms[_index_0]
    if ref.n == 117 then
      has117 = true
      break
    end
  end
  if (is1960 and has117 and opts.laudes == 2) or rule:lower():match("prima%s*=%s*53") ~= nil then
    for _index_0 = 1, #psalms do
      local ref = psalms[_index_0]
      if ref.n == 117 then
        ref.n = 53
        break
      end
    end
  end
  local src = 0
  if hour == "Completorium" and (hasDominica(rule) or hasDominica(communerule)) and rank >= 6 then
    local drow = occurrence.minorHourRow(latin, ctx, hour, 0)
    if drow and #drow.psalms > 0 then
      antiphon = drow.antiphon
      do
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = drow.psalms
        for _index_0 = 1, #_list_0 do
          local ref = _list_0[_index_0]
          _accum_0[_len_0] = ref
          _len_0 = _len_0 + 1
        end
        psalms = _accum_0
      end
      src = 6
    end
  end
  if winnerPath:lower():find("tempora", 1, true) or (weekname or ""):lower():find("pasc", 1, true) then
    local ind
    if hour == "Prima" then
      ind = 0
    elseif hour == "Tertia" then
      ind = 1
    elseif hour == "Sexta" then
      ind = 2
    elseif hour == "Nona" then
      ind = 4
    else
      ind = -1
    end
    local name = gettemporaPsalmiMinor(weekname, dayofweek, winnerName)
    if name == "Adv" then
      name = weekname
      if opts.day and opts.day > 16 and opts.day < 24 and dayofweek > 0 then
        name = "Adv4" .. tostring(dayofweek + 1)
      end
    end
    if hour == "Completorium" and name == "Pasch" then
      ind = 0
    end
    if name and name ~= "" and ind >= 0 then
      local sec = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi minor", name, ctx)
      if sec and sec ~= "" then
        local sec_lines
        do
          local _accum_0 = { }
          local _len_0 = 1
          for l in sec:gmatch("[^\n]+") do
            if (l:gsub("%s+", "")) ~= "" then
              _accum_0[_len_0] = l
              _len_0 = _len_0 + 1
            end
          end
          sec_lines = _accum_0
        end
        local sel = sec_lines[ind + 1]
        if sel then
          antiphon = rtrim(sel:gsub("^.-=%s*", ""))
          src = 1
        end
      end
    end
  end
  antiphon = rtrim((antiphon or ""):gsub("^.-=%s*", ""):gsub("%s*$", ""))
  local feastflag = false
  if hour ~= "Completorium" then
    local w = occurrence.getProprium(latin, "Ant " .. tostring(hour), {
      winnerPath = winnerPath,
      communeType = opts.communeType,
      communeFile = opts.communeFile,
      version = version,
      followVide = false
    }, ctx)
    local w_src = occurrence.lastPropriumSource
    w = w and w ~= "" and w or ""
    if w == "" and not hasExPsalterio(rule) and not (is1960 and rank < 6) and (hasAntiphonasHoras(rule) or hasAntiphonasHoras(communerule)) then
      local antLaudes = occurrence.readResolvedSection(latin, winnerPath, "Ant Laudes", ctx)
      local antFromCommune = false
      if not (antLaudes and antLaudes ~= "") and opts.communeType and opts.communeType:lower():match("ex%s*") then
        local cfile = opts.communeFile
        if cfile and cfile ~= "" then
          antLaudes = occurrence.readResolvedSection(latin, (cfile:gsub("%.txt$", "")), "Ant Laudes", ctx)
          antFromCommune = antLaudes and antLaudes ~= ""
        end
      end
      if antLaudes and antLaudes ~= "" then
        local alines
        do
          local _accum_0 = { }
          local _len_0 = 1
          for l in antLaudes:gmatch("[^\n]+") do
            _accum_0[_len_0] = l
            _len_0 = _len_0 + 1
          end
          alines = _accum_0
        end
        if #alines > 3 then
          local aind
          if hour == "Prima" then
            aind = 1
          elseif hour == "Tertia" then
            aind = 2
          elseif hour == "Sexta" then
            aind = 3
          else
            aind = 5
          end
          local cand = alines[aind]
          if cand then
            w = rtrim(cand:gsub("^.-=%s*", ""))
            w_src = antFromCommune and 4 or (winnerPath:find("Sancti", 1, true) and 3 or 2)
          end
        end
      end
    end
    if w ~= "" then
      antiphon = w
      src = w_src
    end
    feastflag = (hasDominica(rule) or hasDominica(communerule)) and not hasExPsalterio(rule) and not (is1960 and rank < 6 and dayofweek > 0)
    if is1960 and rank < 6 then
      feastflag = false
    end
    if (winnerRankText:lower():match("dominica")) ~= nil and not (weekname or ""):lower():find("nat", 1, true) and not (weekname or ""):lower():find("pasc6", 1, true) then
      feastflag = false
    end
  end
  if hasSineAnt(rule) then
    antiphon = ""
  end
  if (antiphon:find(";;", 1, true)) then
    antiphon = antiphon:match("^(.-);;") or ""
  end
  if occurrence.alleluiaRequired((ctx and ctx.dayname0), (opts and opts.votive) or (ctx and ctx.votive)) and antiphon ~= "" then
    antiphon = occurrence.ensureSingleAlleluia(antiphon)
  end
  if hour == "Prima" and feastflag and psalms[1] then
    psalms[1].n = 53
  end
  if hour == "Prima" and (weekname or "") == "Pent01" and (dayofweek or 0) == 0 then
    table.insert(psalms, {
      n = 234
    })
  end
  local out = { }
  local antindex = nil
  if antiphon ~= "" then
    table.insert(out, "Ant. " .. antiphon)
    antindex = #out
  end
  local ok = false
  for i, ref in ipairs(psalms) do
    local ant_for = (i == 1) and antiphon or nil
    local ps
    if ref.n == 234 then
      ps = occurrence.previewCanticleQuicumque(latin, ctx)
    else
      ps = occurrence.previewMinorHourPsalmN(latin, ctx, ref.n, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant_for)
    end
    if ps and ps ~= "" then
      if #out > 0 then
        table.insert(out, "")
      end
      table.insert(out, ps)
      if antindex and i == 1 then
        out[antindex] = "Ant. " .. occurrence.antWithCross(antiphon, ps)
      end
      ok = true
    end
  end
  if not (ok) then
    return "", src
  end
  if antiphon ~= "" then
    table.insert(out, "")
    table.insert(out, "Ant. " .. rtrim(antiphon:gsub("%s*%*%s*", " ")))
  end
  return (table.concat(out, "\n")), src, feastflag
end
occurrence.capitulumMinorSeason = function(weekname, dayofweek, day)
  local dn = (weekname or ""):lower()
  local tname
  if dn:match("^adv") then
    tname = "Adv"
  else
    tname = occurrence.minorHourSeason(weekname, dayofweek)
  end
  if dn:match("^nat") then
    tname = (day and day >= 6 and day < 13) and "Epi" or "Nat"
  elseif (dn:match("^epi0") or dn:match("^epi1")) and day and day < 14 then
    tname = "Epi"
  end
  if tname ~= "" then
    return tname
  end
  return dayofweek == 0 and "Dominica" or "Feria"
end
occurrence.primaResponsorySeason = function(baseSeason, doxKey, month, day, winnerRankText, version)
  local season = baseSeason or ""
  local dk = (doxKey or ""):lower()
  if dk ~= "" then
    if dk == "nat" then
      season = "Nat"
    elseif dk == "epi" then
      season = "Epi"
    elseif dk == "pasch" then
      season = "Pasch"
    elseif dk == "asc" then
      season = "Asc"
    elseif dk == "corp" or dk == "heart" then
      season = ""
    else
      season = season
    end
  end
  if (version or ""):find("196", 1, true) and month == 12 and day and day > 8 and day < 16 and day ~= 12 then
    season = "Adv"
  end
  if (version or ""):find("196", 1, true) then
    if season == "Nat" and (winnerRankText or ""):lower():match("dominica.*post pente") then
      season = ""
    end
  end
  return season
end
occurrence.minorHourSeason = function(weekname, dayofweek)
  local dn = (weekname or ""):lower()
  if dn:match("^quad[56]") then
    return "Quad5"
  end
  if dn:match("^quad%d") then
    return "Quad"
  end
  if dn:match("^pasc6") or (dn:match("^pasc5") and dayofweek and dayofweek > 3) then
    return "Asc"
  end
  if dn:match("^pasc7") then
    return "Pent"
  end
  if dn:match("^pasc") then
    return "Pasch"
  end
  return ""
end
occurrence.previewMinorHourCanticleAntiphon = function(latin, c, ctx, weekname, vespera)
  vespera = vespera or 3
  local proper = occurrence.getProprium(latin, "Ant 4" .. tostring(vespera), c, ctx)
  if proper and proper ~= "" then
    local lines = splitAll(proper, "\n")
    return {
      opening = lines[1],
      closing = lines[2]
    }
  end
  local ant = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Ant 4", ctx)
  if not (ant and ant ~= "") then
    return {
      opening = ""
    }
  end
  ant = rtrim(ant)
  if occurrence.alleluiaRequired(((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive))) then
    ant = occurrence.ensureSingleAlleluia(ant)
  end
  return {
    opening = ant
  }
end
occurrence.previewPsalmNuncDimittis = function(latin, ctx)
  return occurrence.previewMinorHourPsalmN(latin, ctx, 233, nil, nil)
end
occurrence.previewMinorHourHymn = function(latin, ctx, hour, weekname)
  if hour == "Tertia" and (weekname or ""):lower():match("^pasc7") then
    local whit = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Hymnus Pasc7 Tertia", ctx)
    if whit and whit ~= "" then
      return whit
    end
  end
  local base = "Hymnus " .. tostring(hour)
  local season = (hour ~= "Completorium") and occurrence.minorHourSeason(weekname) or ""
  if season ~= "" then
    local seasonal = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", tostring(base) .. " " .. tostring(season), ctx)
    if seasonal and seasonal ~= "" then
      return seasonal
    end
  end
  local hymn = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", base, ctx)
  return hymn or ""
end
occurrence.previewCompletoriumLectioBrevis = function(latin, ctx)
  local text = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Lectio Completorium", ctx)
  return (text and text ~= "") and occurrence.resolveDollarMarkers(latin, ctx, text, 0) or text
end
occurrence.previewMinorHourCapitulum = function(latin, ctx, hour, weekname, dayofweek, c)
  if hour == "Completorium" then
    local text = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Completorium", ctx)
    return (text and text ~= "") and occurrence.resolveDollarMarkers(latin, ctx, text, 0) or text
  else
    local properKey
    if hour == "Tertia" then
      properKey = "Capitulum Laudes"
    else
      properKey = "Capitulum " .. tostring(hour)
    end
    local proper = c and occurrence.getProprium(latin, properKey, c, ctx)
    if proper and proper ~= "" then
      return proper, occurrence.lastPropriumSource
    end
    local season = occurrence.capitulumMinorSeason(weekname, dayofweek, ctx.day)
    local key = tostring(season) .. " " .. tostring(hour)
    local default_src = (key:find("Dominica", 1, true) or key:find("Feria", 1, true)) and 5 or 1
    local cap = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", key, ctx)
    if not (cap and cap ~= "") then
      cap = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", tostring(key) .. "_", ctx)
    end
    return cap, default_src
  end
end
occurrence.previewMinorHourResponsory = function(latin, ctx, hour, weekname, c)
  local season = occurrence.capitulumMinorSeason(weekname, ctx.dayofweek, ctx.day)
  local seasonal_base = "Responsory " .. tostring(season) .. " " .. tostring(hour)
  local base = "Responsory " .. tostring(hour)
  local proper = nil
  if c and hour ~= "Completorium" then
    proper = occurrence.getProprium(latin, base, c, ctx)
    if not (proper and proper ~= "") then
      local breve = occurrence.getProprium(latin, "Responsory Breve " .. tostring(hour), c, ctx)
      local vers = occurrence.getProprium(latin, "Versum " .. tostring(hour), c, ctx)
      if breve and breve ~= "" then
        proper = (vers and vers ~= "") and tostring(breve) .. "\n_\n" .. tostring(vers) or breve
      else
        proper = vers
      end
    end
  end
  local resp = proper
  local usedProper = resp and resp ~= "" and true or false
  if hour == "Completorium" and not (resp and resp ~= "") then
    resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", base, ctx)
  end
  if not (resp and resp ~= "") then
    resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", seasonal_base, ctx)
    if not (resp and resp ~= "") then
      resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Responsory breve " .. tostring(season) .. " " .. tostring(hour), ctx)
    end
    if (not resp or resp == "") and season == "Quad" then
      resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", tostring(base) .. " OP Quad", ctx)
    end
  end
  if not (resp and resp ~= "") then
    return "", usedProper
  end
  resp = resp:gsub("&Gloria1?", "&Gloria1")
  local rl_pp = (c and c.winnerRule) or (ctx and ctx.winnerRule) or ""
  resp = occurrence.postprocessShortResp(latin, ctx, resp, rl_pp, hour, (ctx and ctx.dayname0), (ctx and ctx.votive))
  local wp = (c and c.winnerPath) or (ctx and ctx.winnerPath)
  local rl = (c and c.winnerRule) or (ctx and ctx.winnerRule)
  if occurrence.triduumGloria1Omitted((ctx and ctx.dayname0), wp, rl) then
    return (resp:gsub("&Gloria1", "Gloria omittitur")), usedProper
  end
  local gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
  if not (gloria and gloria ~= "") then
    return resp, usedProper
  end
  return (resp:gsub("&Gloria1", gloria)), usedProper
end
occurrence.previewMarianAntiphon = function(latin, ctx, day, month, year, weekname)
  local wn = (weekname or ""):lower()
  local maria = "Psalterium/Mariaant"
  local hora = (ctx and ctx.hora or ""):lower()
  local antname = "Salve Regina"
  if wn:find("adv", 1, true) or wn:find("nat", 1, true) or month == 1 or (month == 2 and day < 2) or (month == 2 and day == 2 and hora ~= "completorium") then
    antname = "Alma Redemptoris Mater"
  elseif (month == 2 or month == 3 or wn:find("quad", 1, true)) and not wn:find("pasc", 1, true) then
    antname = "Ave Regina caelorum"
  elseif wn:find("pasc", 1, true) then
    antname = "Regina caeli"
  end
  local section
  if antname == "Alma Redemptoris Mater" then
    if wn:find("adv", 1, true) then
      section = "Advent"
    else
      section = "Nativiti"
    end
  elseif antname == "Ave Regina caelorum" then
    section = "Quadragesimae"
  elseif antname == "Regina caeli" then
    section = "Paschalis"
  else
    section = "Postpentecost"
  end
  local text = occurrence.readResolvedSection(latin, maria, section, ctx)
  if (not text or text == "") and antname == "Alma Redemptoris Mater" then
    text = occurrence.readResolvedSection(latin, maria, "Nativiti", ctx)
  end
  text = (text and text ~= "" and text) or ""
  if text ~= "" then
    text = occurrence.resolveDollarMarkers(latin, ctx, text, 0)
  end
  return text
end
occurrence.previewMinorHourVersum = function(latin, ctx, hour, weekname, dayofweek)
  local key
  if hour == "Completorium" then
    key = "4"
  else
    key = occurrence.capitulumMinorSeason(weekname, dayofweek, ctx.day)
  end
  local v = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Versum " .. tostring(key) .. " " .. tostring(hour), ctx)
  if not (v and v ~= "") then
    v = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Versum " .. tostring(key) .. " " .. tostring(hour) .. "_", ctx)
  end
  if (not v or v == "") then
    v = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Versum " .. tostring(hour), ctx)
  end
  if v and v ~= "" then
    v = occurrence.postprocessVr(v, (ctx and ctx.dayname0), (ctx and ctx.votive))
  end
  return (v and v ~= "" and v) or ""
end
occurrence.stJamesRuleName = function(winnerRule)
  local rule = winnerRule or ""
  return rule:match("StJamesRule=(1 [%a,|]+)%s") or rule:match("StJamesRule=([%a,|]+)%s")
end
occurrence.previewLectio = function(latin, num, c, ctx)
  local ltype1960 = occurrence.lectioLtype1960(c.rank, c.winnerPath, c.winnerRule, c.winnerRankText)
  local n = occurrence.decideLectioNum(num, ltype1960, c.votive)
  local natOctave = occurrence.decideNatOctaveLectio(latin, n, c, ctx, ltype1960)
  if natOctave and natOctave ~= "" then
    return natOctave
  end
  local epiTempora = occurrence.decideEpiphanyTemporaLectio(latin, n, c, ctx)
  if epiTempora and epiTempora ~= "" then
    return epiTempora
  end
  local scriptura1960 = occurrence.decideScriptura1960Lectio(latin, n, c, ctx)
  if scriptura1960 and scriptura1960 ~= "" then
    return scriptura1960
  end
  local stJamesMatch = occurrence.stJamesRuleName(c.winnerRule)
  if stJamesMatch then
    local stJames = occurrence.decideStJamesLectio(latin, n, c.winnerRankText, stJamesMatch, c, ctx)
    if stJames and stJames ~= "" then
      return stJames
    end
  end
  if (c.winnerPath or ""):lower():find("c12", 1, true) then
    n = occurrence.decideC12LectioNum(n)
  end
  local own_c = {
    winnerPath = c.winnerPath,
    communeType = c.communeType,
    communeFile = c.communeFile,
    version = c.version,
    followVide = false
  }
  local text = occurrence.getProprium(latin, "Lectio" .. tostring(n), own_c, ctx)
  if not (text and text ~= "") then
    text = nil
  end
  local textSource = text and "own" or nil
  local nocturn = math.floor((n - 1) / 3) + 1
  if text and nocturn == 1 and (c.winnerRule or ""):lower():find("lectio1 quad", 1, true) then
    local dn = (c.dayname0 or ""):lower()
    if not (dn:match("quad%d") or dn:match("quadp3%-[3456]")) then
      text = nil
      textSource = nil
    end
  end
  local communeTarget, communeLecnum3
  if not text then
    local ruleText = c.winnerRule or ""
    nocturn = math.floor((n - 1) / 3) + 1
    local tag, loco = ruleText:match("[Ii]n " .. tostring(nocturn) .. " Nocturno Lectiones ex (%a[%w%-]*) in (%d+) loco")
    if not (tag) then
      tag = ruleText:match("[Ii]n " .. tostring(nocturn) .. " Nocturno Lectiones ex (%a[%w%-]*)")
    end
    if tag then
      local target
      if tag:lower() == "commune" then
        target = (c.communeFile or ""):gsub("%.txt$", "")
      else
        target = "Commune/" .. tostring(tag)
      end
      local lecnum = "Lectio" .. tostring(n)
      if loco and tonumber(loco) > 1 then
        lecnum = lecnum .. " in " .. tostring(loco) .. " loco"
      end
      if target and target ~= "" then
        local candidate = occurrence.readResolvedSection(latin, target, lecnum, ctx)
        if candidate and candidate ~= "" then
          text = rtrim(candidate)
          textSource = "commune"
          communeTarget = target
          communeLecnum3 = lecnum:gsub("Lectio2", "Lectio3")
        end
        if not text then
          local plainLecnum = "Lectio" .. tostring(n)
          candidate = occurrence.readResolvedSection(latin, target, plainLecnum, ctx)
          if candidate and candidate ~= "" then
            text = rtrim(candidate)
            textSource = "commune"
            communeTarget = target
            communeLecnum3 = plainLecnum:gsub("Lectio2", "Lectio3")
          end
        end
      end
    end
  end
  if not text and c.scripturaPath then
    text = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio" .. tostring(n), ctx)
    if text and text ~= "" then
      textSource = "scriptura"
    end
  end
  if text and textSource and occurrence.contractScripture(n, false, (c.version or ctx.version), c.votive, c.communeFile, ltype1960, c.winnerRule) then
    local lectio3
    if textSource == "own" then
      lectio3 = occurrence.readResolvedSection(latin, c.winnerPath, "Lectio3", ctx)
    elseif textSource == "commune" then
      lectio3 = occurrence.readResolvedSection(latin, communeTarget, communeLecnum3, ctx)
    elseif textSource == "scriptura" then
      lectio3 = occurrence.readResolvedSection(latin, c.scripturaPath, "Lectio3", ctx)
    end
    if lectio3 and lectio3 ~= "" then
      text = tostring(text) .. "\n" .. tostring(lectio3)
    end
  end
  local communeRule = nil
  if c.communeFile and c.communeFile ~= "" then
    communeRule = occurrence.readResolvedSection(latin, (c.communeFile:gsub("%.txt$", "")), "Rule", ctx)
  end
  local special_rule = tostring(c.winnerRule or "") .. "\n" .. tostring(communeRule or "")
  if special_rule:find("Special Lectio " .. tostring(n)) then
    local special = occurrence.readResolvedSection(latin, "Commune/C10", occurrence.getC10ReadingName(c.month), ctx)
    if special and special ~= "" then
      text = special
    end
  end
  if ltype1960 == 3 and n == 4 then
    local legend = occurrence.readResolvedSection(latin, c.winnerPath, "Lectio94", ctx)
    if legend and legend ~= "" then
      text = rtrim(legend)
    else
      local base = text
      local _list_0 = {
        5,
        6
      }
      for _index_0 = 1, #_list_0 do
        local i = _list_0[_index_0]
        local part = occurrence.readResolvedSection(latin, c.winnerPath, "Lectio" .. tostring(i), ctx)
        if not (part and part ~= "" and part:sub(1, 1) ~= "!") then
          break
        end
        part = rtrim(part)
        if not (part and part ~= "") then
          break
        end
        if base and base ~= "" then
          base = tostring(base) .. "\n" .. tostring(part)
        else
          base = part
        end
      end
      if base and base ~= "" then
        text = base
      end
    end
  end
  return text, textSource
end
local ORDINALS_LUNA = {
  "prima",
  "secúnda",
  "tértia",
  "quarta",
  "quinta",
  "sexta",
  "séptima",
  "octáva",
  "nona",
  "décima",
  "undécima",
  "duodécima",
  "tértia décima",
  "quarta décima",
  "quinta décima",
  "sexta décima",
  "décima séptima",
  "duodevicésima",
  "undevicésima",
  "vicésima",
  "vicésima prima",
  "vicésima secúnda",
  "vicésima tértia",
  "vicésima quarta",
  "vicésima quinta",
  "vicésima sexta",
  "vicésima séptima",
  "vicésima octáva",
  "vicésima nona",
  "tricésima"
}
local _luna_table
_luna_table = function(yday, letter)
  local letters = "abcdefghiklmnpqrstuABCDERFGHMNP"
  local letter_position = letters:find(letter, 1, true)
  local r = yday % 59
  local m
  if yday < 36 then
    m = 30
  else
    local alt = (yday - 35) % 59
    if alt == 0 then
      alt = 59
    end
    if alt < 29 then
      m = 29
    else
      m = 30
    end
  end
  local i
  if r < 36 then
    i = letter_position
  else
    i = letter_position - 1
  end
  if r < 36 then
    if letter_position > 25 then
      i = i - 1
    end
    if letter_position == 25 and r == 35 then
      i = i + 1
    end
  else
    if letter_position > 25 then
      i = i - 2
    end
  end
  if yday > 58 then
    if letter_position > 25 and r < 5 then
      i = i - 1
    end
    if letter_position == 26 and r == 5 then
      i = i - 1
    end
  end
  return (i - 1 + r) % m + 1
end
local _epact_letter
_epact_letter = function(golden, year)
  local century = math.floor(year / 100)
  local lunar = math.floor((8 * century + 13) / 25) - 5
  local solar = century - math.floor(century / 4) - 12
  local epact = (11 * (golden - 1) + 8 + 23 + lunar - solar) % 30
  local age = epact + 1
  if age == 1 then
    return "P"
  end
  if age >= 2 and age <= 20 then
    return ("abcdefghiklmnpqrstu"):sub(age - 1, age - 1)
  end
  if age >= 21 and age <= 25 then
    return ("ABCDE"):sub(age - 20, age - 20)
  end
  if age == 26 then
    return ((function()
      if golden <= 11 then
        return "F"
      else
        return "R"
      end
    end)())
  end
  return ({
    [27] = "G",
    [28] = "H",
    [29] = "M",
    [30] = "N"
  })[age]
end
local _epact_letters4aurea
_epact_letters4aurea = function(year)
  return table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    for golden = 1, 19 do
      _accum_0[_len_0] = _epact_letter(golden, year)
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end)())
end
local _luna_day
_luna_day = function(month, day, year)
  local letters4aurea
  if year >= 1900 and year < 2200 then
    letters4aurea = "NkBbnEerHhuPlCcpRfs"
  elseif year >= 1700 and year < 1900 then
    letters4aurea = "PlCcpFfsMiAamDdqGgt"
  elseif year >= 1582 and year < 1700 then
    letters4aurea = "amDdqGgtNkBbnEerHhu"
  else
    letters4aurea = _epact_letters4aurea(year)
  end
  local aur_num = year % 19 + 1
  local letter_for_aurea = letters4aurea:sub(aur_num, aur_num)
  local yday = date.dateToYdays(day, month, year)
  if date.leapyear(year) and (month > 2 or (month == 2 and day > 24)) then
    yday = yday - 1
  end
  local luna = _luna_table(yday, letter_for_aurea)
  if aur_num == 1 and month == 1 and letter_for_aurea ~= "P" and day + _luna_table(1, letter_for_aurea) < 32 then
    luna = luna - 1
  end
  return luna
end
occurrence.lunaLatin = function(month, day, year)
  return "Luna " .. tostring(ORDINALS_LUNA[_luna_day(month, day, year)]) .. ". Anno Dómini " .. tostring(year)
end
local martyrologiumSections
martyrologiumSections = function(latin, ctx, path)
  return setupstring.setupstring((latin:read(path)), ctx)
end
local elogiaLines
elogiaLines = function(text)
  if not (text and text:match("%S")) then
    return { }
  end
  local body = text:gsub("\n+$", "")
  local out = { }
  local pos = 1
  while true do
    local nl = body:find("\n", pos, true)
    if nl then
      table.insert(out, body:sub(pos, nl - 1))
      pos = nl + 1
    else
      table.insert(out, body:sub(pos))
      break
    end
  end
  for i = 1, #out do
    out[i] = out[i]:gsub("^=", "")
  end
  return out
end
local elogiaOwnFirst
elogiaOwnFirst = function(sections, key)
  return sections[key]
end
local elogiaEntry
elogiaEntry = function(latin, ctx, sections, mmdd, line, seen)
  local day, text = nil, nil
  local other, oday, okey = line:match("^@(Martyrologium/(%d%d%-%d%d)):(.+)$")
  if other then
    local otherSections = martyrologiumSections(latin, ctx, tostring(other) .. ".txt")
    if not (next(otherSections)) then
      return nil
    end
    day, text = oday, elogiaOwnFirst(otherSections, okey)
  else
    local key = line:match("^@:(.+)$")
    if not (key) then
      return nil
    end
    day, text = mmdd, elogiaOwnFirst(sections, key)
  end
  if text then
    local ref, nday = text:match("^%s*(@Martyrologium/(%d%d%-%d%d):%S+)%s*$")
    if ref and nday ~= day and not seen then
      return elogiaEntry(latin, ctx, sections, mmdd, ref, true)
    end
  end
  return text
end
local elogiaHeading
elogiaHeading = function(latin, ctx, sections, mmdd, index)
  local out = { }
  local at = 0
  for line in (sections.Titulus or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      if not (line:sub(1, 1) == "@") then
        local _list_0 = elogiaLines(line)
        for _index_0 = 1, #_list_0 do
          local l = _list_0[_index_0]
          table.insert(out, l)
        end
        _continue_0 = true
        break
      end
      local want = line:gsub("%s+$", "")
      local where = nil
      for i = at + 1, #index do
        if (index[i]:gsub("%s+$", "")) == want then
          where = i
          break
        end
      end
      if not (where) then
        _continue_0 = true
        break
      end
      local said
      said = function(i)
        local l = index[i]
        if l:sub(1, 1) == "@" then
          return elogiaLines(elogiaEntry(latin, ctx, sections, mmdd, l))
        else
          return elogiaLines(l)
        end
      end
      local stop = false
      for i = at + 1, where - 1 do
        local v = said(i)
        if v and #v > 0 then
          stop = true
          break
        end
      end
      if stop then
        break
      end
      local _list_0 = said(where)
      for _index_0 = 1, #_list_0 do
        local l = _list_0[_index_0]
        table.insert(out, l)
      end
      at = where
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  for _ = 1, at do
    table.remove(index, 1)
  end
  return out
end
local martyrologiumElogia
martyrologiumElogia = function(latin, ctx, mmdd)
  local sections = martyrologiumSections(latin, ctx, "Martyrologium/" .. tostring(mmdd) .. ".txt")
  if not (next(sections)) then
    return { }
  end
  if not (sections.Martyrologium ~= nil) then
    return { }
  end
  local index
  do
    local _accum_0 = { }
    local _len_0 = 1
    for line in sections.Martyrologium:gmatch("[^\n]+") do
      if line:match("%S") then
        _accum_0[_len_0] = line
        _len_0 = _len_0 + 1
      end
    end
    index = _accum_0
  end
  local lines = elogiaHeading(latin, ctx, sections, mmdd, index)
  local entries = { }
  for _index_0 = 1, #index do
    local _continue_0 = false
    repeat
      local line = index[_index_0]
      if not (line:sub(1, 1) == "@") then
        local _list_0 = elogiaLines(line)
        for _index_1 = 1, #_list_0 do
          local l = _list_0[_index_1]
          table.insert(entries, l)
        end
        _continue_0 = true
        break
      end
      local text = elogiaEntry(latin, ctx, sections, mmdd, line)
      if text and text:match("^%s*@%S+%s*$") then
        _continue_0 = true
        break
      end
      local _list_0 = elogiaLines(text)
      for _index_1 = 1, #_list_0 do
        local l = _list_0[_index_1]
        table.insert(entries, l)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if not (#entries > 0) then
    return lines
  end
  if not (#lines > 0) then
    return entries
  end
  local sep = sections.Separatio ~= nil and (sections.Separatio:gsub("\n+$", "")) or "_"
  if sep ~= "" then
    table.insert(lines, sep)
  end
  for _index_0 = 1, #entries do
    local l = entries[_index_0]
    table.insert(lines, l)
  end
  return lines
end
occurrence.previewPrimaMartyrologium = function(latin, ctx, day, month, year, rule, rankText)
  local mobile
  do
    local dow = date.dayOfWeek(day, month, year)
    local key = tostring(date.getWeek(day, month, year, true, false)) .. "-" .. tostring((dow + 1) % 7)
    if month == 10 and dow == 6 and day > 23 and day < 31 then
      key = "10-DU"
    end
    if ((rankText or rule or ""):lower()):find("ex c9", 1, true) then
      key = "Defuncti"
    end
    local entry = (martyrologiumSections(latin, ctx, "Martyrologium/Mobile.txt"))[key]
    mobile = entry and (entry:gsub("%s+$", "")) or nil
  end
  local fname = date.nextDay(month, day, year)
  local m, d = fname:match("^(%d%d)%-(%d%d)$")
  m, d = tonumber(m), tonumber(d)
  local lines = martyrologiumElogia(latin, ctx, fname)
  if not (#lines > 0) then
    return ""
  end
  local lm, ld = m, d
  if m == 2 and d >= 24 and date.leapyear(year) then
    ld = (d == 29) and 24 or (d + 1)
  end
  local luna = occurrence.lunaLatin(lm, ld, (m == 1 and d == 1) and (year + 1) or year)
  lines[1] = tostring(lines[1]) .. " " .. tostring(luna)
  local out = { }
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    table.insert(out, (#line > 4 and line:sub(1, 2) ~= "/:") and "r. " .. tostring(line) or line)
  end
  local text = (table.concat(out, "\n")) .. "\n"
  text = text:gsub("^r", "v")
  if mobile and mobile:match("%S") then
    local i = text:find("_", 1, true)
    if i then
      text = tostring(text:sub(1, i - 1)) .. "r. " .. tostring(mobile) .. tostring(text:sub(i + 1))
    end
  end
  text = text:gsub("_\n", "")
  text = text:gsub("\n+$", "")
  local concl = occurrence.prayer(latin, ctx, "Conclmart")
  if concl and concl ~= "" then
    text = tostring(text) .. "\n" .. tostring(concl)
  end
  if not ((rule or ""):lower():find("ex c9", 1, true)) then
    local pretiosa = occurrence.prayer(latin, ctx, "Pretiosa")
    if pretiosa and pretiosa ~= "" then
      text = tostring(text) .. "\n" .. tostring(pretiosa)
    end
  end
  return text
end
occurrence.__martyrologiumElogia = martyrologiumElogia
occurrence.__elogiaLines = elogiaLines
occurrence.__applyInclusionSubstitutions = applyInclusionSubstitutions
return occurrence
