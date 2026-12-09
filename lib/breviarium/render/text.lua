local splitAll, rtrim
do
  local _obj_0 = require("breviarium.fileutil")
  splitAll, rtrim = _obj_0.splitAll, _obj_0.rtrim
end
local i18n = require("breviarium.i18n")
local _ = i18n._
local T = i18n.template
local date = require("breviarium.date")
local occurrence = require("breviarium.occurrence")
local text = { }
local VERSION = "Rubrics 1960 - 1960"
local winnerSourceIndex
winnerSourceIndex = function(winnerPath)
  return (winnerPath or ""):find("Sancti", 1, true) and 3 or 2
end
local htmlEscape
htmlEscape = function(s)
  return ((s:gsub("&", "&amp;")):gsub("<", "&lt;")):gsub(">", "&gt;")
end
local normalizeStanzaBreaks
normalizeStanzaBreaks = function(text)
  return text:gsub("\n_\n", "\n\n")
end
local spell1960
spell1960 = function(text)
  return (text:gsub("J", "I")):gsub("j", "i"):gsub("er eúmdem", "er eúndem")
end
local utf8UpperFirst
utf8UpperFirst = function(s)
  local b1, b2 = s:byte(1, 2)
  if b1 == 0xC3 then
    if b2 == 0xA1 then
      return "Á" .. s:sub(3)
    end
    if b2 == 0xA9 then
      return "É" .. s:sub(3)
    end
    if b2 == 0xAD then
      return "Í" .. s:sub(3)
    end
    if b2 == 0xB3 then
      return "Ó" .. s:sub(3)
    end
    if b2 == 0xBA then
      return "Ú" .. s:sub(3)
    end
    if b2 == 0xA6 then
      return "Æ" .. s:sub(3)
    end
  end
  if b1 == 0xC5 and b2 == 0x93 then
    return "Œ" .. s:sub(3)
  end
  return (s:sub(1, 1)):upper() .. s:sub(2)
end
local htmlizeLine
htmlizeLine = function(line)
  line = spell1960(line)
  line = line:gsub("^[$&]%a+$", "")
  line = htmlEscape(line)
  line = line:gsub("{:[^}]*:}", "")
  line = line:gsub(";;%d+%b()$", "")
  line = line:gsub(";;%d+$", "")
  local bang_rest = line:match("^!(.*)")
  if bang_rest then
    local base, counter = bang_rest:match("^(.-) %[(%d+)%]$")
    if counter then
      return "<span class=\"ri\">" .. tostring(base) .. "</span><em> [" .. tostring(counter) .. "]</em>"
    end
    return "<span class=\"ri\">" .. tostring(bang_rest) .. "</span>"
  end
  line = line:gsub("^[vr]%. ", "")
  line = line:gsub("^(V%.) ", "<span class=\"ri\">℣.</span> ")
  line = line:gsub("^(R%.) ", "<span class=\"ri\">℟.</span> ")
  line = line:gsub("^(Absolutio%.) ", "<span class=\"ri\">%1</span> ")
  line = line:gsub("^(Benedictio%.) ", "<span class=\"ri\">%1</span> ")
  line = line:gsub("^R%.br%. ", "<span class=\"ri\">℟.br.</span> ")
  line = line:gsub("^(Ant%.) ", "<span class=\"ri\">%1</span> ")
  line = line:gsub("%f[%a]N%.", "<b>N.</b>")
  line = line:gsub("%+%+%+", "<span class=\"rd\">&#x2719;&#xFE0E;</span>")
  line = line:gsub("%+%+", "<span class=\"rd\">︎+︎</span>")
  line = line:gsub(" %+ ", " <span class=\"rd\">&#10016;</span> ")
  line = line:gsub("^(Fit reverentia, secundum consuetudinem) ", "<span class=\"w\">(%1)</span> ")
  line = line:gsub("^(Sequens versus dicitur flexis genibus) ", "<span class=\"w\">(%1)</span> ")
  line = line:gsub("^(Fit reverentia) ", "<span class=\"w\">(%1)</span> ")
  if line == "Gloria omittitur" then
    return "<span class=\"w\">" .. tostring(line) .. "</span>"
  end
  if line == "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:" then
    return "<span class=\"w\">" .. tostring(line) .. "</span>"
  end
  if line == "Pater Noster dicitur totum secreto." then
    return "<span class=\"w\">" .. tostring(line) .. "</span>"
  end
  line = line:gsub("^(%d+) (.+)", function(num, rest)
    return "<span class=\"w\">" .. tostring(num) .. "</span> " .. tostring(utf8UpperFirst(rest))
  end)
  line = line:gsub("^(%d+) ", "<span class=\"w\">%1</span> ")
  line = line:gsub("/:/%:?(%(%d+[a-z]?%)):?:?/:/", "")
  if line:match("/:.*«.*».*:/") then
    line = line:gsub("«%s?(.-)%s?»", "<span class='nigra'>%1</span>")
  end
  local stripSubverseLetter
  stripSubverseLetter = function(inner)
    return (inner:gsub("^(%d+:%d+)[a-z]$", "%1")):gsub("^%((%d+)[a-z]%)$", "(%1)")
  end
  line = line:gsub("/:(.-):/", function(inner)
    return "<span class=\"w\">" .. tostring(stripSubverseLetter(inner)) .. "</span>"
  end)
  line = line:gsub("/:(.-):/", function(inner)
    return "<span class=\"w\">" .. tostring(stripSubverseLetter(inner)) .. "</span>"
  end)
  line = line:gsub("%[(æm?)%]", "<em>%1</em>")
  return line:gsub("%[([aeiou]m?)%]", "<em>%1</em>")
end
local officeName
officeName = function(rankText, fallbackPath)
  local name = rankText and (splitAll(rtrim(rankText), ";;"))[1]
  return (name and name ~= "" and name) or fallbackPath
end
local ruleLimitsOratio
ruleLimitsOratio = function(rule)
  for line in (rule or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      local l = line:lower()
      local idx = l:find("limit", 1, true)
      if not (idx) then
        _continue_0 = true
        break
      end
      if l:find("oratio", idx, true) then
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
local temporaLine
temporaLine = function(latin, ctx, result)
  if result.sanctoraloffice and result.trank0 and result.trank0 ~= "" then
    return T(_("Tempora: %1"), result.trank0)
  end
  if result.scripturaPath and result.scripturaPath ~= "" then
    local rankText = occurrence.readResolvedSection(latin, result.scripturaPath, "Rank", ctx)
    local name = officeName(rankText, result.scripturaPath)
    return T(_("Scriptura: %1"), name)
  end
  return nil
end
local hourTitle
hourTitle = function(latin, ctx, result, winner_name)
  local ok, rankname = pcall(occurrence.decideRankName, latin, ctx, result.winner, result.rank, ctx.dayofweek, ctx.hora)
  rankname = (ok and rankname and rankname ~= "" and rankname) or tostring(result.rank)
  return tostring(winner_name) .. " ~ " .. tostring(rankname)
end
local expandGloria1
expandGloria1 = function(latin, ctx, text, winnerPath, rule)
  if occurrence.triduumGloria1Omitted((ctx and ctx.dayname0), winnerPath, rule) then
    return text:gsub("&Gloria1", "Gloria omittitur")
  end
  local gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
  if not (gloria and gloria ~= "") then
    return text
  end
  return text:gsub("&Gloria1", gloria)
end
local expandDominusVobiscum
expandDominusVobiscum = function(latin, ctx, text)
  if not (text and text:find("&Dominus_vobiscum")) then
    return text
  end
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
  local secunda = dlines[5] or ""
  local de = occurrence.prayer(latin, ctx, "Domine exaudi") or ""
  text = text:gsub("&Dominus_vobiscum2", (secunda ~= "" and (secunda:gsub("%%", "%%%%")) or ""))
  text = text:gsub("&Dominus_vobiscum1", (de ~= "" and (de:gsub("%%", "%%%%")) or ""))
  return text:gsub("&Dominus_vobiscum", (de ~= "" and (de:gsub("%%", "%%%%")) or ""))
end
ruleLimitsOratio = function(rule)
  for line in (rule or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      local l = line:lower()
      local idx = l:find("limit", 1, true)
      if not (idx) then
        _continue_0 = true
        break
      end
      if l:find("oratio", idx, true) then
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
local specialConclusio
specialConclusio = function(latin, ctx, result)
  local rule = result.winnerRule or ""
  if not (rule:lower():find("special conclusio", 1, true)) then
    return nil
  end
  text = occurrence.readResolvedSection(latin, result.winner, "Conclusio", ctx)
  if not (text and text ~= "") then
    return nil
  end
  local requiem = rule:lower():find("requiem gloria", 1, true) ~= nil
  local key = requiem and "Requiem" or "Gloria"
  local gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", key, ctx) or ""
  gloria = (gloria:gsub("%s+$", ""))
  text = text:gsub("&Gloria", (gloria ~= "" and (gloria:gsub("%%", "%%%%")) or ""))
  text = occurrence.resolveDollarMarkers(latin, ctx, text, 0)
  return (text:gsub("%s+$", ""))
end
local appendPrelude
appendPrelude = function(lines, latin, result, hora, ctx)
  local prelude_ok, prelude_text = pcall(occurrence.readResolvedSection, latin, result.winner, "Prelude " .. tostring(hora), ctx)
  if not (prelude_ok and prelude_text and prelude_text ~= "") then
    return 
  end
  prelude_text = (prelude_text:gsub("%s+$", ""))
  if prelude_text == "" then
    return 
  end
  if not (prelude_text:sub(1, 1) == "!") then
    prelude_text = "!" .. tostring(prelude_text)
  end
  table.insert(lines, prelude_text)
  return table.insert(lines, "")
end
local buildMatutinumPreview
buildMatutinumPreview = function(latin, result, weekname, dayofweek, day, month, year)
  occurrence.psalm_counter = 0
  local requiem_gloria = ((result.winnerRule or ""):lower()):find("requiem gloria", 1, true) ~= nil
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    dayname0 = weekname,
    hora = "Matutinum",
    missa = false,
    requiemGloria = requiem_gloria
  }
  local winner_name = officeName(result.winnerRankText, result.winner)
  local lines = {
    hourTitle(latin, ctx, result, winner_name)
  }
  local tempora_line = temporaLine(latin, ctx, result)
  if tempora_line then
    table.insert(lines, tempora_line)
  end
  table.insert(lines, "")
  appendPrelude(lines, latin, result, "Matutinum", ctx)
  local c = {
    winnerPath = result.winner,
    communeType = result.communeType,
    communeFile = result.communeFile,
    version = VERSION,
    followVide = true,
    hora = "Matutinum",
    day = day,
    month = month,
    year = year,
    dayname0 = weekname,
    dayofweek = dayofweek,
    rank = result.rank,
    winnerRule = result.winnerRule,
    votive = "",
    winnerRankText = result.winnerRankText,
    scripturaPath = result.scripturaPath
  }
  local pr
  pr = function(name)
    return occurrence.prayer(latin, ctx, name)
  end
  local parts = { }
  if occurrence.ruleOmits(result.winnerRule, "incipit", "Matutinum") then
    table.insert(parts, "[" .. tostring(_("Incipit")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "incipit", "Matutinum")) then
    local labia = pr("Domine labia")
    local deus = pr("Deus in adjutorium")
    local alle = occurrence.previewAlleluiaVersicle(latin, ctx, weekname)
    local incip = { }
    if labia and labia ~= "" then
      table.insert(incip, labia)
    end
    if deus and deus ~= "" then
      table.insert(incip, deus)
    end
    if alle and alle ~= "" then
      table.insert(incip, alle)
    end
    if #incip > 0 then
      table.insert(parts, "[" .. tostring(_("Incipit")) .. "]\n" .. tostring(table.concat(incip, "\n")))
    end
  end
  local modernstyle = VERSION:find("196", 1, true) ~= nil
  local monthday_ok, monthday_key = pcall(date.monthday, day, month, year, modernstyle, false)
  if not (monthday_ok) then
    monthday_key = nil
  end
  if occurrence.ruleOmits(result.winnerRule, "invitatorium", "Matutinum") then
    table.insert(parts, "[" .. tostring(_("Invitatorium")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "invitatorium", "Matutinum")) then
    local inv_tname = occurrence.gettemporaInvitatorium(weekname, dayofweek, day)
    local inv_index = occurrence.decideInvitatoriumIndex(inv_tname, dayofweek, month, monthday_key)
    local inv_ok, inv_text, inv_src = pcall(occurrence.previewInvitatorium, latin, c, ctx, inv_tname, inv_index)
    local inv_label = occurrence.setcomment(latin, ctx, _("Invitatorium"), "Source", (inv_ok and inv_src or ((inv_tname and inv_tname ~= "") and 1 or 0)), (occurrence.translateTerm(latin, ctx, "Antiphona")))
    table.insert(parts, "[" .. tostring(inv_label) .. "]\n" .. tostring((inv_ok and inv_text and inv_text ~= "" and inv_text) or _("(nulla antiphona hoc die inventa)")))
  end
  if occurrence.ruleOmits(result.winnerRule, "hymnus", "Matutinum") then
    table.insert(parts, "[" .. tostring(_("Hymnus")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "hymnus", "Matutinum")) then
    local hymn_name = "Hymnus Matutinum"
    if not (occurrence.readResolvedSection(latin, result.winner, "Hymnus Matutinum", ctx)) then
      hymn_name = "Hymnus" .. tostring(occurrence.checkMtv(VERSION, result.winnerRule)) .. " Matutinum"
    end
    local hymn_ok, hymn_text = pcall(occurrence.getProprium, latin, hymn_name, c, ctx)
    local hymn_src = (hymn_ok and hymn_text and hymn_text ~= "") and occurrence.lastPropriumSource or 1
    if not (hymn_ok and hymn_text and hymn_text ~= "") then
      local hymn_tname = occurrence.gettemporaHymnusMatutinum(weekname, dayofweek, day)
      local hymn_fallback_name = occurrence.decideHymnusMatutinumFallbackName(hymn_tname, dayofweek, month, monthday_key)
      hymn_ok, hymn_text = pcall(occurrence.previewHymnusMatutinumFallback, latin, hymn_fallback_name, ctx)
    end
    if hymn_ok and hymn_text and hymn_text ~= "" then
      table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Hymnus"), "Source", hymn_src)) .. "]\n" .. tostring(occurrence.stripHymnStar(hymn_text)))
    end
  end
  local ltype = occurrence.gettype1960(result.rank, result.winner, result.winnerRule, result.winnerRankText)
  local is_nine_lesson = occurrence.matinsNineLessonsPath(result.rank, result.winner, result.winnerRule, result.winnerRankText)
  local noct_c = {
    dayofweek = dayofweek,
    dayname0 = weekname,
    laudesScheme = result.laudesScheme,
    winnerPath = result.winner,
    communeType = result.communeType,
    communeFile = result.communeFile,
    version = VERSION,
    followVide = true,
    month = month,
    day = day,
    votive = "",
    rank = result.rank,
    rule = result.winnerRule,
    is_nine_lesson = is_nine_lesson,
    winnerRankText = result.winnerRankText
  }
  local limit_benedictio = ((result.winnerRule or ""):lower()):match("limit.-benedictio")
  local mat_ant, mat_ant_src = occurrence.getAntMatutinum(latin, noct_c, ctx)
  local mat_prefix = occurrence.translateTerm(latin, ctx, "Antiphonae")
  local mat_src = 1
  if mat_ant and mat_ant ~= "" then
    mat_src = mat_ant_src or 1
    mat_prefix = tostring(mat_prefix) .. " " .. tostring(occurrence.translateTerm(latin, ctx, "et Psalmi"))
  end
  table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Psalmi cum lectionibus"), "Source", mat_src, mat_prefix)) .. "]")
  if is_nine_lesson then
    local gospel_ok, gospel_text = pcall(occurrence.previewLectio, latin, 9, c, ctx)
    local lectio9_is_gospel = gospel_ok and gospel_text and (gospel_text:find("!Matt", 1, true) or gospel_text:find("!Marc", 1, true) or gospel_text:find("!Luc", 1, true) or gospel_text:find("!Joannes", 1, true)) ~= nil
    local ben_c = {
      rankText = result.winnerRankText,
      winnerPath = result.winner,
      communeFile = result.communeFile,
      rule = result.winnerRule,
      lectio9IsGospel = lectio9_is_gospel
    }
    for noct = 1, 3 do
      local noct_ok, noct_text = pcall(occurrence.previewNocturn, noct, latin, noct_c, ctx)
      if noct_ok and noct_text and noct_text ~= "" then
        table.insert(parts, noct_text)
      end
      local ben_ok, ben = pcall(occurrence.previewNineLessonBenedictions, latin, noct, ben_c, ctx)
      if not (ben_ok and ben) then
        ben = nil
      end
      if limit_benedictio then
        table.insert(parts, "Pater Noster dicitur totum secreto.")
        local pn_secreto = pr("Pater noster")
        if pn_secreto and pn_secreto ~= "" then
          table.insert(parts, pn_secreto)
        end
      end
      for n = (noct - 1) * 3 + 1, noct * 3 do
        local local_n = n - (noct - 1) * 3
        local lectio_head = nil
        if (not limit_benedictio) and ben and ben.benedictions and ben.benedictions[local_n] then
          local ben_lines = { }
          if local_n == 1 and ben.absolutio and ben.absolutio ~= "" then
            table.insert(ben_lines, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:")
            local pn = pr("Pater noster Et")
            if pn and pn ~= "" then
              table.insert(ben_lines, pn)
            end
            table.insert(ben_lines, "Absolutio. " .. tostring(ben.absolutio))
            table.insert(ben_lines, "R. Amen.")
          end
          if #ben_lines > 0 then
            table.insert(parts, table.concat(ben_lines, "\n"))
          end
          lectio_head = {
            "V. Iube, Dómine, benedícere.",
            "Benedictio. " .. tostring(ben.benedictions[local_n]),
            "R. Amen."
          }
        end
        local lec_ok, lec_text, lec_src = pcall(occurrence.previewLectio, latin, n, c, ctx)
        c.lectioSource = lec_ok and lec_src or nil
        if lec_ok and lec_text and lec_text ~= "" then
          local lectio_body = { }
          if lectio_head then
            for _index_0 = 1, #lectio_head do
              local l = lectio_head[_index_0]
              table.insert(lectio_body, l)
            end
          end
          table.insert(lectio_body, lec_text)
          table.insert(parts, "[Lectio " .. tostring(n) .. "]\n" .. tostring(table.concat(lectio_body, "\n")))
          if not (limit_benedictio) then
            local tu_autem = pr("Tu autem")
            if tu_autem and tu_autem ~= "" then
              table.insert(parts, tu_autem)
            end
          end
          local te_deum_now = occurrence.tedeumRequired(n, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText)
          if not (te_deum_now) then
            local resp_ok, resp_text = pcall(occurrence.previewMatinsResponsory, latin, n, c, ctx)
            if resp_ok and resp_text and resp_text ~= "" then
              local te_deum_after = occurrence.tedeumRequired(n + 1, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText)
              if occurrence.alleluiaRequired(weekname, "") then
                resp_text = occurrence.matinsLectioResponsoryAlleluia(resp_text)
              end
              resp_text = occurrence.responsoryGloria(resp_text, n, VERSION, result.winner, result.winnerRule, te_deum_after)
              resp_text = expandGloria1(latin, ctx, resp_text, result.winner, result.winnerRule)
              resp_text = occurrence.resolveDollarMarkers(latin, ctx, resp_text, 0)
              table.insert(parts, resp_text)
            end
          end
        end
      end
    end
  else
    local noct_ok, noct_text = pcall(occurrence.previewNocturn1, latin, noct_c, ctx)
    if noct_ok and noct_text and noct_text ~= "" then
      table.insert(parts, noct_text)
    end
    if not (noct_text) then
      dayofweek = c.dayofweek
      local laudesScheme = c.laudesScheme or 1
      local key = "Day" .. tostring(dayofweek)
      if laudesScheme == 2 and dayofweek == 3 then
        key = "Day31"
      end
      local psalm_lines = occurrence.readMatinsPsalmiLines(latin, dayofweek, c.dayname0, laudesScheme, ctx)
      if not psalm_lines or #psalm_lines == 0 then
        local _list_0 = {
          "",
          "1",
          "2",
          "3",
          "4",
          "5",
          "6",
          "7",
          "8",
          "9",
          "10",
          "11",
          "31"
        }
        for _index_0 = 1, #_list_0 do
          local alt_key_suffix = _list_0[_index_0]
          local alt_day
          if alt_key_suffix == "" then
            alt_day = dayofweek
          else
            alt_day = ((function()
              if alt_key_suffix == "31" then
                return 3
              else
                return tonumber(alt_key_suffix)
              end
            end)())
          end
          local alt_psalm_lines = occurrence.readMatinsPsalmiLines(latin, alt_day, c.dayname0, laudesScheme, ctx)
          if alt_psalm_lines and #alt_psalm_lines > 0 then
            psalm_lines = alt_psalm_lines
            break
          end
        end
      end
      if psalm_lines and #psalm_lines > 0 then
        local ant_lines = { }
        for _, line in ipairs(psalm_lines) do
          if {
            line = find("Ant%.")
          } then
            table.insert(ant_lines, line)
          end
        end
        if #ant_lines > 0 then
          table.insert(parts, "[Psalmi cum lectionibus]\n" .. table.concat(ant_lines, "\n"))
        end
      end
    end
    local ben_ok, ben = pcall(occurrence.previewNocturn3Benedictions, latin, result.winnerRankText, result.winner, result.communeFile, dayofweek, ctx, result.winnerRule)
    if not ben_ok or not ben then
      local bmv_ok, bmv_lines = pcall(occurrence.previewBmvBenedictions, latin, result.winner, ctx)
      if bmv_ok and bmv_lines and #bmv_lines > 0 then
        ben = {
          absolutio = nil,
          benedictions = bmv_lines
        }
      end
    end
    ben = (ben and ben.benedictions and ben) or nil
    local insert_pater = limit_benedictio or (c.rank == 2 and string.find(c.winnerPath or "", "defunctorum")) or string.find(c.winnerPath or "", "defunctorum")
    if insert_pater then
      table.insert(parts, "Pater Noster dicitur totum secreto.")
      local pn_secreto3 = pr("Pater noster")
      if pn_secreto3 and pn_secreto3 ~= "" then
        table.insert(parts, pn_secreto3)
      end
    end
    ben = (ben and ben.benedictions and ben) or nil
    for n = 1, 3 do
      local lectio_head3 = nil
      if ben and ben.benedictions[n] then
        local bl = { }
        if n == 1 then
          table.insert(bl, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:")
          local pn = pr("Pater noster Et")
          if pn and pn ~= "" then
            table.insert(bl, pn)
          end
          if ben.absolutio then
            table.insert(bl, "Absolutio. " .. tostring(ben.absolutio))
            table.insert(bl, "R. Amen.")
          end
        end
        if #bl > 0 then
          table.insert(parts, table.concat(bl, "\n"))
        end
        lectio_head3 = {
          "V. Iube, Dómine, benedícere.",
          "Benedictio. " .. tostring(ben.benedictions[n]),
          "R. Amen."
        }
      end
      local lec_ok, lec_text, lec_src = pcall(occurrence.previewLectio, latin, n, c, ctx)
      c.lectioSource = lec_ok and lec_src or nil
      if lec_ok and lec_text and lec_text ~= "" then
        local lectio_body3 = { }
        if lectio_head3 then
          for _index_0 = 1, #lectio_head3 do
            local l = lectio_head3[_index_0]
            table.insert(lectio_body3, l)
          end
        end
        table.insert(lectio_body3, lec_text)
        table.insert(parts, "[Lectio " .. tostring(n) .. "]\n" .. tostring(table.concat(lectio_body3, "\n")))
        if not (limit_benedictio) then
          local tu_autem = pr("Tu autem")
          if tu_autem and tu_autem ~= "" then
            table.insert(parts, tu_autem)
          end
        end
        local te_deum_now = occurrence.tedeumRequired(n, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText)
        if not (te_deum_now) then
          local resp_ok, resp_text = pcall(occurrence.previewMatinsResponsory, latin, n, c, ctx)
          if resp_ok and resp_text and resp_text ~= "" then
            local te_deum_after = occurrence.tedeumRequired(n + 1, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText)
            if occurrence.alleluiaRequired(weekname, "") then
              resp_text = occurrence.matinsLectioResponsoryAlleluia(resp_text)
            end
            resp_text = occurrence.responsoryGloria(resp_text, n, VERSION, result.winner, result.winnerRule, te_deum_after)
            resp_text = expandGloria1(latin, ctx, resp_text, result.winner, result.winnerRule)
            resp_text = occurrence.resolveDollarMarkers(latin, ctx, resp_text, 0)
            table.insert(parts, resp_text)
          end
        end
      end
    end
  end
  local te_deum_num = is_nine_lesson and 9 or 3
  local te_deum = occurrence.tedeumRequired(te_deum_num, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText)
  local te_deum_text = occurrence.previewTeDeum(te_deum)
  if te_deum_text and te_deum_text ~= "" then
    table.insert(parts, "!Te Deum\n" .. tostring(te_deum_text))
  end
  table.insert(parts, "!Reliqua omittuntur, nisi Laudes separandæ sint.")
  local orat_text = nil
  local oratio_mat = occurrence.readResolvedSection(latin, result.winner, "Oratio Matutinum", ctx)
  if oratio_mat and oratio_mat ~= "" then
    orat_text = occurrence.resolveDollarMarkers(latin, ctx, oratio_mat, 0)
  else
    local orat_ok, orat_raw = pcall(occurrence.previewOratio, latin, c, ctx)
    if orat_ok and orat_raw and orat_raw ~= "" then
      orat_text = occurrence.resolveDollarMarkers(latin, ctx, orat_raw, 0)
    end
  end
  if orat_text and orat_text ~= "" and orat_text:find("N%.") then
    winner_name = occurrence.readResolvedSection(latin, result.winner, "Name", ctx)
    orat_text = occurrence.replaceNdot(orat_text, winner_name)
  end
  if orat_text and orat_text ~= "" then
    orat_text = expandDominusVobiscum(latin, ctx, orat_text)
    if not (ruleLimitsOratio(result.winnerRule)) then
      local de = pr("Domine exaudi")
      local oremus = pr("Oremus")
      local orat_pre = { }
      if de and de ~= "" then
        table.insert(orat_pre, de)
      end
      if oremus and oremus ~= "" then
        table.insert(orat_pre, oremus)
      end
      if #orat_pre > 0 then
        orat_text = tostring(table.concat(orat_pre, "\n")) .. "\n" .. tostring(orat_text)
      end
    end
    table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Oratio"), "Source", (winnerSourceIndex(result.winner)))) .. "]\n" .. tostring(orat_text))
  end
  if occurrence.ruleOmits(result.winnerRule, "conclusio", "Matutinum") then
    table.insert(parts, "[" .. tostring(_("Conclusio")) .. "{omittitur}]")
  else
    local spec_con = specialConclusio(latin, ctx, result)
    if spec_con then
      table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(spec_con))
    else
      local con = { }
      local de = pr("Domine exaudi")
      if de and de ~= "" then
        table.insert(con, de)
      end
      local bene = pr("Benedicamus Domino")
      if bene and bene ~= "" then
        table.insert(con, bene)
      end
      local fid = pr("Fidelium animae")
      if fid and fid ~= "" then
        table.insert(con, fid)
      end
      if #con > 0 then
        table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(table.concat(con, "\n")))
      end
    end
  end
  if #parts > 0 then
    table.insert(lines, table.concat(parts, "\n\n"))
  end
  return table.concat(lines, "\n")
end
local buildOfficePreview
buildOfficePreview = function(latin, result, weekname, dayofweek, day, month, year, hora)
  occurrence.psalm_counter = 0
  local requiem_gloria = ((result.winnerRule or ""):lower()):find("requiem gloria", 1, true) ~= nil
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    dayname0 = (result.winnerIsTomorrow and result.tomorrowWeekname or weekname),
    hora = hora,
    missa = false,
    requiemGloria = requiem_gloria,
    winnerPath = result.winner,
    vespera = result.vespera
  }
  local winner_name = officeName(result.winnerRankText, result.winner)
  local lines = {
    hourTitle(latin, ctx, result, winner_name)
  }
  if result.commemoratio and result.commemoratio ~= "" and not result.commemorationHiddenAtVespers then
    local comm_name = officeName(result.commemoratioRankText, result.commemoratio)
    table.insert(lines, T(_("Commemoratio: %1 (%2)"), comm_name, tostring(result.comrank)))
  else
    local tempora_line = temporaLine(latin, ctx, result)
    if tempora_line then
      table.insert(lines, tempora_line)
    end
  end
  table.insert(lines, "")
  appendPrelude(lines, latin, result, hora, ctx)
  local effective_weekname = result.winnerIsTomorrow and result.tomorrowWeekname or weekname
  local c = {
    winnerPath = result.winner,
    winnerName = result.winnerName,
    communeType = result.communeType,
    communeFile = result.communeFile,
    version = VERSION,
    followVide = true,
    hora = hora,
    vespera = result.vespera,
    day = day,
    month = month,
    year = year,
    dayname0 = effective_weekname,
    dayofweek = dayofweek,
    rank = result.rank,
    winnerRule = result.winnerRule,
    commemoratioPath = result.commemoratio,
    winnerRankText = result.winnerRankText
  }
  local pr
  pr = function(name)
    return occurrence.prayer(latin, ctx, name)
  end
  if occurrence.ruleOmits(result.winnerRule, "incipit", hora) then
    table.insert(lines, "[" .. tostring(_("Incipit")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "incipit", hora)) then
    local deus = pr("Deus in adjutorium")
    local alle = occurrence.previewAlleluiaVersicle(latin, ctx, effective_weekname, result.commemoratio)
    local incip = { }
    if deus and deus ~= "" then
      table.insert(incip, deus)
    end
    if alle and alle ~= "" then
      table.insert(incip, alle)
    end
    if #incip > 0 then
      table.insert(lines, "[" .. tostring(_("Incipit")) .. "]\n" .. tostring(table.concat(incip, "\n")))
    end
    table.insert(lines, "")
  end
  local winner_parts = { }
  local ant_ok, ant_text, ant_src = pcall(occurrence.previewAnt, latin, c, ctx)
  if not (ant_ok and ant_text and ant_text ~= "") then
    ant_ok, ant_text = pcall(occurrence.readResolvedSection, latin, "Psalterium/Laudes", ctx)
  end
  local suffix
  if hora == "Vespera" then
    suffix = "Vespera"
  else
    local scheme = (result.laudesScheme == 1 or result.laudesScheme == 2) and result.laudesScheme or 1
    suffix = "Laudes" .. tostring(scheme)
  end
  local communeRule = ""
  if result.communeFile and result.communeFile ~= "" then
    communeRule = (occurrence.readResolvedSection(latin, (result.communeFile:gsub("%.txt$", "")), "Rule", ctx)) or ""
  end
  local firstAntiphonLine = ant_ok and ant_text and (ant_text:match("^[^\n]*")) or ""
  local hasAntiphon = ant_ok and ant_text and ant_text ~= ""
  local psalm_dayofweek
  if hasAntiphon and occurrence.usesDominicaPsalms(result.winnerRule, communeRule, firstAntiphonLine) then
    psalm_dayofweek = 0
  else
    psalm_dayofweek = dayofweek
  end
  local numbers_ok, numbers = pcall(occurrence.psalmNumbersForDay, latin, psalm_dayofweek, suffix, ctx)
  local psalm_parts = { }
  if numbers_ok and numbers and #numbers > 0 then
    local antiphon_lines = ant_ok and ant_text and (function()
      local _accum_0 = { }
      local _len_0 = 1
      for line in ant_text:gmatch("[^\n]+") do
        _accum_0[_len_0] = line
        _len_0 = _len_0 + 1
      end
      return _accum_0
    end)() or { }
    if #antiphon_lines == 0 and hora == "Laudes" and ctx.month == 12 and ctx.day > 16 and ctx.day < 24 and dayofweek ~= 0 then
      local special_raw = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi major", "Day" .. tostring(dayofweek) .. " Laudes3", ctx)
      antiphon_lines = special_raw and (function()
        local _accum_0 = { }
        local _len_0 = 1
        for line in special_raw:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)() or { }
    end
    if #antiphon_lines == 0 then
      local cursus_raw = occurrence.readResolvedSection(latin, "Psalterium/Psalmi/Psalmi major", "Day" .. tostring(psalm_dayofweek) .. " " .. tostring(suffix), ctx)
      antiphon_lines = cursus_raw and (function()
        local _accum_0 = { }
        local _len_0 = 1
        for line in cursus_raw:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)() or { }
    end
    if occurrence.decideAlleluiaSubstitution(weekname, (ant_ok and ant_text and ant_text ~= ""), result.communeType) then
      local formula_ok, formula = pcall(occurrence.previewAlleluiaAntiphon, latin, ctx)
      if formula_ok and formula then
        antiphon_lines = occurrence.applyAlleluiaSubstitution(antiphon_lines, formula)
      end
    end
    numbers = occurrence.pairAntiphonsWithPsalmNumbers(antiphon_lines, numbers)
    if hora == "Vespera" and numbers[5] then
      local override = occurrence.decidePsalm5Override(result.winnerRule, result.vespera, communeRule, ant_src)
      if override then
        numbers[5] = {
          n = override
        }
      end
    end
    local lastant = nil
    for i, ref in ipairs(numbers) do
      local ant_line = antiphon_lines[i] or ""
      ant_line = rtrim((ant_line:gsub(";;%d+%b()$", "")))
      ant_line = rtrim((ant_line:gsub(";;%d+$", "")))
      local ps_ok, ps_text = pcall(occurrence.previewPsalm, latin, ref.n, ctx, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant_line)
      if ps_ok and ps_text and ps_text ~= "" then
        local block = { }
        if ant_line ~= "" then
          if lastant then
            table.insert(block, "Ant. " .. tostring(lastant))
          end
          table.insert(block, "Ant. " .. tostring(occurrence.antWithCross(ant_line, ps_text)))
          lastant = rtrim((ant_line:gsub("%*%s*", "")))
        end
        table.insert(block, ps_text)
        table.insert(psalm_parts, table.concat(block, "\n"))
      end
    end
    if lastant then
      table.insert(psalm_parts, "Ant. " .. tostring(lastant))
    end
  else
    local psalm_ok, psalm_text = pcall(occurrence.previewPsalmody, latin, psalm_dayofweek, hora, ctx, result.laudesScheme)
    if psalm_ok and psalm_text and psalm_text ~= "" then
      table.insert(psalm_parts, psalm_text)
    end
  end
  if #psalm_parts > 0 then
    local ps_prefix = tostring(occurrence.translateTerm(latin, ctx, "Psalmi et antiphonae")) .. " "
    if hora == "Laudes" and ((weekname or ""):match("^Adv") or (weekname or ""):match("^Quad") or result.isEmberday) then
      ps_prefix = "Laudes:" .. tostring((result.laudesScheme == 1 or result.laudesScheme == 2) and result.laudesScheme or 1) .. " " .. tostring(ps_prefix)
    end
    local ps_src = occurrence.majorPsalmSourceIndex(hora, VERSION, c.month, c.day, dayofweek, (ant_ok and ant_src), result.winnerRule)
    local ps_label = occurrence.setcomment(latin, ctx, _("Psalmi"), "Source", ps_src, ps_prefix)
    table.insert(winner_parts, "[" .. tostring(ps_label) .. "]\n" .. tostring(table.concat(psalm_parts, "\n\n")))
  end
  local cv2, cv2_mute = occurrence.capitulumVersum2Applies(result.winnerRule, hora)
  if cv2 then
    local cv2_ok, cv2_text = pcall(occurrence.getProprium, latin, "Versum 2", c, ctx)
    if cv2_ok and cv2_text and cv2_text ~= "" then
      table.insert(winner_parts, "[" .. tostring(_("Versus (In loco Capituli)")) .. "]\n" .. tostring(cv2_text))
    end
  elseif cv2_mute then
    cv2_mute = true
  elseif occurrence.ruleOmits(result.winnerRule, "capitulum", hora) then
    table.insert(winner_parts, "[" .. tostring(_("Capitulum Hymnus Versus")) .. "{omittitur}]")
  else
    local chv_parts = { }
    local cap_ok, cap_text, cap_src = pcall(occurrence.previewCapitulumMajor, latin, c, ctx)
    if cap_ok and cap_text and cap_text ~= "" then
      cap_text = occurrence.resolveDollarMarkers(latin, ctx, cap_text, 0)
    end
    if cap_ok and cap_text and cap_text ~= "" then
      table.insert(chv_parts, cap_text)
    end
    if not (occurrence.ruleOmits(result.winnerRule, "hymnus", hora)) then
      local hymn_ok, hymn_text, hymn_name = pcall(occurrence.previewHymnusMajor, latin, c, ctx)
      if hymn_ok and hymn_text and hymn_text ~= "" then
        table.insert(chv_parts, "!" .. tostring(_("Hymnus")) .. "\n" .. tostring(occurrence.stripHymnStar(hymn_text)))
        local vers_ind = (hora == "Vespera" and result.vespera or 2)
        local vers_ok, vers_text = pcall(occurrence.previewVersum, latin, vers_ind, c, ctx)
        if not (vers_ok and vers_text and vers_text ~= "") then
          vers_ok, vers_text = pcall(occurrence.previewPsalteriumVersum, latin, vers_ind, ctx, c.dayname0, weekname, dayofweek, day, VERSION)
        end
        if vers_ok and vers_text and vers_text ~= "" then
          table.insert(chv_parts, vers_text)
        end
      end
    end
    local chv_label = occurrence.setcomment(latin, ctx, _("Capitulum Hymnus Versus"), "Source", ((cap_ok and cap_src) or 0))
    if #chv_parts > 0 then
      table.insert(winner_parts, "[" .. tostring(chv_label) .. "]\n" .. tostring(table.concat(chv_parts, "\n")))
    end
  end
  local cant_ind = hora == "Vespera" and result.vespera or 2
  local cant_num = hora == "Vespera" and 232 or 231
  local oant_ok, oant = pcall(occurrence.decideAdventOAntiphon, latin, ctx, day, month, result.winner, hora)
  local cant_ant_ok, cant_ant = nil, nil
  if oant_ok and oant and oant ~= "" then
    cant_ant_ok, cant_ant = true, oant
  else
    cant_ant_ok, cant_ant = pcall(occurrence.previewCanticleAntiphon, latin, cant_ind, c, ctx)
  end
  if cant_ant_ok and cant_ant and cant_ant:find("N%.") then
    winner_name = occurrence.readResolvedSection(latin, result.winner, "Name", ctx)
    cant_ant = occurrence.replaceNdot(cant_ant, winner_name)
  end
  local cant_ok, cant_text = pcall(occurrence.previewMinorHourPsalmN, latin, ctx, cant_num, nil, nil)
  if cant_ok and cant_text and cant_text ~= "" then
    local cant_parts = { }
    if cant_ant_ok and cant_ant and cant_ant ~= "" then
      table.insert(cant_parts, "Ant. " .. tostring(cant_ant))
    end
    table.insert(cant_parts, cant_text)
    if cant_ant_ok and cant_ant and cant_ant ~= "" then
      table.insert(cant_parts, "Ant. " .. tostring(rtrim((cant_ant:gsub("%*%s*", "")))))
    end
    local cant_title = hora == "Vespera" and "Canticum: Magnificat" or "Canticum: Benedictus"
    local cant_label = occurrence.setcomment(latin, ctx, _(cant_title), "Source", (winnerSourceIndex(result.winner)), (occurrence.translateTerm(latin, ctx, "Antiphona")))
    table.insert(winner_parts, "[" .. tostring(cant_label) .. "]\n" .. tostring(table.concat(cant_parts, "\n")))
  end
  local preces_c = {
    winnerPath = result.winner,
    winnerRule = result.winnerRule,
    duplex = result.duplex,
    dayname0 = weekname,
    version = VERSION,
    hora = hora,
    dayofweek = dayofweek,
    isEmberday = result.isEmberday,
    winnerRankText = result.winnerRankText,
    commemoratioPath = result.commemoratio,
    commemoratioRankText = result.commemoratioRankText,
    commemoentries = result.commemoentries
  }
  local said_ok, said = pcall(occurrence.decidePreces, latin, "Feriales", preces_c, ctx)
  said = said_ok and said
  if said then
    table.insert(winner_parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Preces Feriales"), "Preces", 0)) .. "]\n" .. tostring(occurrence.previewPrecesFeriales(said)))
  else
    table.insert(winner_parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Preces Feriales"), "Preces", 1)) .. "]")
  end
  local orat_ok, orat_text = pcall(occurrence.previewOratio, latin, c, ctx)
  if orat_ok and orat_text and orat_text ~= "" and (hora == "Laudes" or hora == "Vespera") then
    local rule_lower = (result.winnerRule or ""):lower()
    if rule_lower:find("sub unica conc", 1, true) then
      local iPer = orat_text:find("%$Per [^\n]*")
      local iQui = orat_text:find("%$Qui [^\n]*")
      local cut = iPer
      if iQui and ((not cut) or iQui < cut) then
        cut = iQui
      end
      if cut then
        local fin = orat_text:find("\n", cut, true)
        orat_text = fin and (orat_text:sub(1, cut - 1) .. orat_text:sub(fin + 1)) or orat_text:sub(1, cut - 1)
      end
    end
  end
  if orat_ok and orat_text and orat_text ~= "" then
    orat_text = occurrence.resolveDollarMarkers(latin, ctx, orat_text, 0)
  end
  if orat_ok and orat_text and orat_text ~= "" and orat_text:find("N%.") then
    winner_name = occurrence.readResolvedSection(latin, result.winner, "Name", ctx)
    orat_text = occurrence.replaceNdot(orat_text, winner_name)
  end
  if orat_ok and orat_text and orat_text ~= "" then
    orat_text = expandDominusVobiscum(latin, ctx, orat_text)
    if not (ruleLimitsOratio(result.winnerRule)) then
      local de
      if said then
        local dominus = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Dominus", ctx) or ""
        de = ((function()
          local _accum_0 = { }
          local _len_0 = 1
          for l in dominus:gmatch("[^\n]+") do
            _accum_0[_len_0] = l
            _len_0 = _len_0 + 1
          end
          return _accum_0
        end)())[5] or ""
      else
        de = pr("Domine exaudi")
      end
      local oremus = pr("Oremus")
      local orat_pre = { }
      if de and de ~= "" then
        table.insert(orat_pre, de)
      end
      if oremus and oremus ~= "" then
        table.insert(orat_pre, oremus)
      end
      if #orat_pre > 0 then
        orat_text = tostring(table.concat(orat_pre, "\n")) .. "\n" .. tostring(orat_text)
      end
    end
    table.insert(winner_parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Oratio"), "Source", (winnerSourceIndex(result.winner)))) .. "]\n" .. tostring(orat_text))
  end
  local stripConclusio
  stripConclusio = function(text)
    local parts = splitAll(text, "\n")
    for i = 1, #parts do
      local _continue_0 = false
      repeat
        do
          local line = parts[i]
          if not (line:sub(1, 1) == "$") then
            _continue_0 = true
            break
          end
          if line:lower():find("^%$oremus") then
            _continue_0 = true
            break
          end
          table.remove(parts, i)
          while parts[i] and (parts[i] == "" or parts[i] == "_") do
            table.remove(parts, i)
          end
          return (rtrim(table.concat(parts, "\n"))), line
        end
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    return text, nil
  end
  local renderCommemoratio
  renderCommemoratio = function(commemPath, commemRankText, comrank, isConcurrent, forcedInd)
    if not (commemPath and commemPath ~= "") then
      return nil
    end
    local crank = splitAll(rtrim(commemRankText or ""), ";;")
    local crank3 = tonumber(crank[3]) or 0
    if crank3 < 2.1 and crank3 ~= 1.15 then
      if (crank[2] or ""):find("Feria") then
        return nil
      end
      if ((crank[1] or ""):lower():find("infra octav")) and (result.rank or 0) >= 5 and (result.winner or ""):find("Sancti") then
        return nil
      end
    end
    local comm_parts = { }
    local commemExtra = (splitAll(rtrim(commemRankText or ""), ";;"))[4] or ""
    local commem_ct, commem_cf = occurrence.extractCommon(commemExtra, comrank, VERSION, (effective_weekname:lower():find("pasc", 1, true) ~= nil), latin)
    local commem_ind = forcedInd or ((hora == "Vespera") and (isConcurrent and (4 - result.vespera) or 3) or 2)
    local cctx = commem_ind == 1 and occurrence.firstVesperaCtx(ctx, commemPath) or ctx
    if hora == "Vespera" and commem_ind == 3 and (result.rank or 0) >= 6 then
      local rank_text = rtrim(commemRankText or "")
      local rank_lower = rank_text:lower()
      local privileged = false
      local _list_0 = {
        "adv",
        "quad",
        "passio",
        "epi",
        "corp",
        "nat",
        "cord",
        "asc",
        "dominica"
      }
      for _index_0 = 1, #_list_0 do
        local word = _list_0[_index_0]
        if rank_lower:find(word, 1, true) then
          privileged = true
        end
      end
      if not (privileged or rank_text:find(";;6")) then
        return nil
      end
    end
    local commem_rule = occurrence.readResolvedSection(latin, commemPath, "Rule", cctx) or ""
    local commem_dayname0 = commemPath:match("([^/]+)%-%d+$")
    local commem_c = {
      winnerPath = commemPath,
      communeType = commem_ct,
      communeFile = commem_cf,
      version = VERSION,
      followVide = true,
      hora = hora,
      vespera = commem_ind,
      day = day,
      month = month,
      year = year,
      dayofweek = dayofweek,
      rank = comrank,
      winnerRule = commem_rule,
      dayname0 = commem_dayname0
    }
    local commem_ant_ok, commem_ant = pcall(occurrence.previewCanticleAntiphon, latin, commem_ind, commem_c, cctx)
    if not (commem_ant_ok and commem_ant and commem_ant ~= "") then
      if commem_ind == 1 then
        commem_ant_ok, commem_ant = pcall(occurrence.previewCanticleAntiphon, latin, 4 - commem_ind, commem_c, cctx)
      end
    end
    local commem_vers_ok, commem_vers = pcall(occurrence.previewVersum, latin, commem_ind, commem_c, cctx)
    if not (commem_vers_ok and commem_vers and commem_vers ~= "") then
      commem_vers_ok, commem_vers = pcall(occurrence.previewPsalteriumVersum, latin, commem_ind, cctx, weekname, commem_dayname0, dayofweek, day, VERSION)
    end
    if not (commem_ant_ok and commem_ant and commem_ant ~= "") then
      return nil
    end
    if commem_ant:find("N%.") then
      commem_ant = occurrence.replaceNdot(commem_ant, (occurrence.readResolvedSection(latin, commemPath, "Name", cctx)))
    end
    if (commemPath or ""):lower():find("tempora", 1, true) and month == 12 and ((hora == "Vespera" and day >= 17 and day <= 23) or (hora == "Laudes" and (day == 21 or day == 23))) then
      local key
      if hora == "Vespera" then
        key = "Adv Ant " .. tostring(day)
      else
        key = "Adv Ant " .. tostring(day) .. "L"
      end
      local oa = occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", key, cctx)
      if oa and oa ~= "" then
        commem_ant = oa
      end
    end
    commem_ant = commem_ant:gsub("%s*%*%s*", " ")
    if occurrence.alleluiaRequired(weekname, "") then
      commem_ant = occurrence.ensureSingleAlleluia(commem_ant)
      if commem_vers_ok and commem_vers and commem_vers ~= "" then
        commem_vers = occurrence.postprocessVr(commem_vers, weekname, "")
      end
    end
    table.insert(comm_parts, "Ant. " .. tostring(commem_ant))
    if commem_vers_ok and commem_vers and commem_vers ~= "" then
      table.insert(comm_parts, commem_vers)
    end
    local commem_orat_ok, commem_orat_text = pcall(occurrence.previewOratio, latin, commem_c, cctx)
    if not (commem_orat_ok and commem_orat_text and commem_orat_text ~= "") then
      return nil
    end
    local commem_conclusio
    commem_orat_text, commem_conclusio = stripConclusio(commem_orat_text)
    commem_orat_text = occurrence.resolveDollarMarkers(latin, cctx, commem_orat_text, 0)
    if commem_orat_text and commem_orat_text:find("N%.") then
      commem_orat_text = occurrence.replaceNdot(commem_orat_text, (occurrence.readResolvedSection(latin, commemPath, "Name", cctx)))
    end
    if not (commem_orat_text and commem_orat_text ~= "") then
      return nil
    end
    local commem_oremus = pr("Oremus")
    if commem_oremus and commem_oremus ~= "" then
      table.insert(comm_parts, commem_oremus)
    end
    table.insert(comm_parts, commem_orat_text)
    return "!" .. tostring(T(_("Commemoratio %1"), officeName(commemRankText, commemPath))) .. "\n" .. tostring(table.concat(comm_parts, "\n\n")), commem_conclusio
  end
  local commem_blocks, commem_conclusio, commem_concls = { }, nil, { }
  if hora == "Vespera" then
    local _list_0 = (result.ccommemoentries or { })
    for _index_0 = 1, #_list_0 do
      local entry = _list_0[_index_0]
      local ectx = occurrence.firstVesperaCtx(ctx, entry)
      local entry_rank_text = rtrim(occurrence.readResolvedSection(latin, entry, "Rank", ectx) or "")
      suffix = occurrence.monthdayNameSuffix(latin, entry, ectx)
      if suffix ~= "" then
        local f = splitAll(entry_rank_text, ";;")
        f[1] = (f[1] or "") .. suffix
        entry_rank_text = table.concat(f, ";;")
      end
      local entry_rank = tonumber((splitAll(entry_rank_text, ";;"))[3]) or 0
      local block, concl = renderCommemoratio(entry, entry_rank_text, entry_rank, false, 1)
      if block then
        table.insert(commem_blocks, block)
        commem_concls[#commem_blocks] = concl
      end
    end
  end
  if result.commemoratio and result.commemoratio ~= "" and not result.commemorationHiddenAtVespers then
    local block, concl = renderCommemoratio(result.commemoratio, result.commemoratioRankText, result.comrank, result.commemoratioIsConcurrentOffice)
    if block then
      table.insert(commem_blocks, block)
      commem_concls[#commem_blocks] = concl
    end
  end
  local is_vespers = hora == "Vespera" or hora == "Completorium"
  local winner_rank2 = tonumber((splitAll(rtrim(result.winnerRankText or ""), ";;"))[3]) or 0
  local winner_rank_lower = (result.winnerRankText or ""):lower()
  local limit1960 = winner_rank2 >= 5 or (winner_rank_lower:find("feria", 1, true) and winner_rank2 >= 4)
  if not (limit1960) then
    local _list_0 = ((result.commemoratio ~= "" and result.commemoentries) or { })
    for _index_0 = 1, #_list_0 do
      local _continue_0 = false
      repeat
        local entry = _list_0[_index_0]
        if entry == result.commemoratio then
          _continue_0 = true
          break
        end
        if is_vespers and not occurrence.commemorationKeptAtVespers(latin, ctx, entry, result.wrank0, result.rank) then
          _continue_0 = true
          break
        end
        local entry_rank_text = occurrence.readResolvedSection(latin, entry, "Rank", ctx) or ""
        local entry_rank = tonumber((splitAll(rtrim(entry_rank_text), ";;"))[3]) or 0
        local block, concl = renderCommemoratio(entry, entry_rank_text, entry_rank, false)
        if block then
          table.insert(commem_blocks, block)
          commem_concls[#commem_blocks] = concl
        end
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
  end
  if #commem_blocks > 1 and (winner_rank2 >= 5 or ((result.trank0 or ""):find("Feria", 1, true) and winner_rank2 >= 4)) then
    commem_blocks = {
      commem_blocks[1]
    }
    commem_concls = {
      commem_concls[1]
    }
  end
  commem_conclusio = nil
  for i = #commem_blocks, 1, -1 do
    if commem_concls[i] then
      commem_conclusio = commem_concls[i]
      break
    end
  end
  if #commem_blocks > 0 and commem_conclusio then
    local last = commem_blocks[#commem_blocks]
    commem_blocks[#commem_blocks] = tostring(last) .. "\n\n" .. tostring(occurrence.resolveDollarMarkers(latin, ctx, commem_conclusio, 0))
  end
  for _index_0 = 1, #commem_blocks do
    local block = commem_blocks[_index_0]
    table.insert(winner_parts, block)
  end
  local litania_triggered = occurrence.litaniaeMaioresTriggered(hora, month, result.winnerRule, result.commemoratioRule, result.scripturaRule, day, dayofweek, weekname)
  if occurrence.ruleOmits(result.winnerRule, "conclusio", hora) then
    table.insert(winner_parts, "[" .. tostring(_("Conclusio")) .. "{omittitur}]")
  else
    local spec_con = specialConclusio(latin, ctx, result)
    if spec_con then
      table.insert(winner_parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(spec_con))
    else
      local con = { }
      local de = pr("Domine exaudi")
      if de and de ~= "" then
        table.insert(con, de)
      end
      local bene = pr("Benedicamus Domino")
      if bene and bene ~= "" then
        bene = occurrence.benedicamusAlleluia(bene, effective_weekname, dayofweek, hora, (pr("Alleluia Duplex")), result.commemoratio, result.vespera)
      end
      if bene and bene ~= "" then
        table.insert(con, bene)
      end
      if not (litania_triggered) then
        local fid = pr("Fidelium animae")
        if fid and fid ~= "" then
          table.insert(con, fid)
        end
      end
      if #con > 0 then
        table.insert(winner_parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(table.concat(con, "\n")))
      end
    end
  end
  if litania_triggered then
    table.insert(winner_parts, "[" .. tostring(_("Litaniæ")) .. "]\n" .. tostring(occurrence.previewLitaniaeMaiores()))
  end
  if #winner_parts > 0 then
    table.insert(lines, table.concat(winner_parts, "\n\n"))
  else
    local winner_ok, winner_text = pcall(occurrence.previewHourText, latin, result.winner, ctx)
    if winner_ok and winner_text and winner_text ~= "" then
      table.insert(lines, winner_text)
    end
  end
  return table.concat(lines, "\n")
end
local buildCompletoriumPreview
buildCompletoriumPreview = function(latin, result, weekname, dayofweek, day, month, year)
  occurrence.psalm_counter = 0
  local effective_weekname = result.winnerIsTomorrow and result.tomorrowWeekname or weekname
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    dayname0 = effective_weekname,
    hora = "Completorium",
    missa = false,
    winnerPath = result.winner,
    vespera = result.vespera
  }
  local winner_name = officeName(result.winnerRankText, result.winner)
  local lines = {
    hourTitle(latin, ctx, result, winner_name)
  }
  local tempora_line = temporaLine(latin, ctx, result)
  if tempora_line then
    table.insert(lines, tempora_line)
  end
  table.insert(lines, "")
  local c = {
    winnerPath = result.winner,
    communeType = result.communeType,
    communeFile = result.communeFile,
    version = VERSION,
    followVide = true,
    hora = "Completorium",
    day = day,
    month = month,
    year = year,
    dayname0 = effective_weekname,
    dayofweek = dayofweek,
    rank = result.rank,
    winnerRule = result.winnerRule,
    winnerName = result.winnerName or result.winner,
    winnerRankText = result.winnerRankText
  }
  local pr
  pr = function(name)
    return occurrence.prayer(latin, ctx, name)
  end
  local special_ok, special_text = pcall(occurrence.previewSpecialCompletorium, latin, ctx, result.winner)
  if special_ok and special_text and special_text ~= "" then
    table.insert(lines, special_text)
    return table.concat(lines, "\n")
  end
  local parts = { }
  local jube = pr("benedictio Completorium")
  if jube and jube ~= "" and not jube:find("R%.%s*Amen%.%s*$") then
    jube = tostring(jube) .. "\nR. Amen."
  end
  table.insert(parts, "[" .. tostring(_("Incipit")) .. "]\n" .. tostring(jube or "Jube, Dómine, benedícere.\nBenedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens.\nR. Amen."))
  local lectio = { }
  local lec_ok, lec = pcall(occurrence.previewCompletoriumLectioBrevis, latin, ctx)
  if lec_ok and lec and lec ~= "" then
    table.insert(lectio, lec)
  end
  local _list_0 = {
    "Adjutorium nostrum",
    "$rubrica examen",
    "Pater noster",
    "Confiteor",
    "Misereatur",
    "Indulgentiam",
    "Converte nos",
    "Deus in adjutorium"
  }
  for _index_0 = 1, #_list_0 do
    local name = _list_0[_index_0]
    local rub = name:match("^%$rubrica (.+)$")
    local t
    if rub then
      t = occurrence.rubric(latin, ctx, rub)
    else
      t = pr(name)
    end
    if t and t ~= "" then
      table.insert(lectio, t)
    end
  end
  local alle = occurrence.previewAlleluiaVersicle(latin, ctx, effective_weekname)
  if alle and alle ~= "" then
    table.insert(lectio, alle)
  end
  if #lectio > 0 then
    table.insert(parts, "[" .. tostring(_("Lectio brevis")) .. "]\n" .. tostring(table.concat(lectio, "\n")))
  end
  local communeRule = ""
  if result.communeFile and result.communeFile ~= "" then
    communeRule = (occurrence.readResolvedSection(latin, (result.communeFile:gsub("%.txt$", "")), "Rule", ctx)) or ""
  end
  local psal_opts = {
    rank = result.rank,
    winnerRule = result.winnerRule,
    communeRule = communeRule,
    winnerPath = result.winner,
    winnerName = result.winnerName or result.winner,
    winnerRankText = result.winnerRankText,
    laudes = result.laudesScheme,
    day = day,
    communeType = result.communeType,
    communeFile = result.communeFile
  }
  local psal_ok, psal, psal_src, psal_feastflag = pcall(occurrence.previewMinorPsalmody, latin, ctx, "Completorium", dayofweek, effective_weekname, psal_opts)
  if psal_ok and psal and psal ~= "" then
    local psal_prefix = psal_feastflag and tostring(occurrence.translateTerm(latin, ctx, "Psalmi Dominica, antiphonae")) .. " " or nil
    table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix)) .. "]\n" .. tostring(psal))
  end
  if not (occurrence.ruleOmits(result.winnerRule, "hymnus", "Completorium")) then
    local hymn_ok, hymn = pcall(occurrence.previewMinorHourHymn, latin, ctx, "Completorium", weekname)
    if hymn_ok and hymn and hymn ~= "" then
      table.insert(parts, "[" .. tostring(_("Hymnus")) .. "]\n" .. tostring(occurrence.stripHymnStar(hymn)))
    end
  else
    table.insert(parts, "[" .. tostring(_("Hymnus")) .. "{omittitur}]")
  end
  local cv2 = ((result.winnerRule or ""):lower()):find("capitulum versum 2", 1, true)
  if not (cv2) then
    local cap_parts = { }
    local cap_ok, cap = pcall(occurrence.previewMinorHourCapitulum, latin, ctx, "Completorium", weekname, dayofweek)
    if cap_ok and cap and cap ~= "" then
      cap = occurrence.resolveDollarMarkers(latin, ctx, cap, 0)
    end
    if cap_ok and cap and cap ~= "" then
      table.insert(cap_parts, cap)
    end
    local resp_ok, resp = pcall(occurrence.previewMinorHourResponsory, latin, ctx, "Completorium", weekname, c)
    if resp_ok and resp and resp ~= "" then
      table.insert(cap_parts, resp)
    end
    local v4 = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Versum 4", ctx)
    if v4 and v4 ~= "" then
      v4 = occurrence.postprocessVr(v4, ctx.dayname0, ctx.votive)
    end
    if v4 and v4 ~= "" then
      table.insert(cap_parts, v4)
    end
    if #cap_parts > 0 then
      table.insert(parts, "[" .. tostring(_("Capitulum Responsorium Versus")) .. "]\n" .. tostring(table.concat(cap_parts, "\n")))
    end
  end
  local cant_ant = occurrence.previewMinorHourCanticleAntiphon(latin, c, ctx, weekname, result.vespera)
  local nunc = occurrence.previewPsalmNuncDimittis(latin, ctx)
  local cant = { }
  local opening = cant_ant and cant_ant.opening
  local closing = (cant_ant and cant_ant.closing) or opening
  if opening and opening ~= "" then
    table.insert(cant, "Ant. " .. opening)
  end
  if nunc and nunc ~= "" then
    table.insert(cant, nunc)
  end
  local closing_text = (closing == opening) and (closing:gsub("%* ", "", 1)) or closing
  if closing and closing ~= "" then
    table.insert(cant, "Ant. " .. closing_text)
  end
  if #cant > 0 then
    table.insert(parts, "[" .. tostring(_("Canticum: Nunc dimittis")) .. "]\n" .. tostring(table.concat(cant, "\n")))
  end
  local oratio = { }
  local de = pr("Domine exaudi")
  if de and de ~= "" then
    table.insert(oratio, de)
  end
  local _list_1 = {
    "Oremus",
    "oratio_Visita",
    "Per Dominum"
  }
  for _index_0 = 1, #_list_1 do
    local name = _list_1[_index_0]
    local t = pr(name)
    if t and t ~= "" then
      table.insert(oratio, t)
    end
  end
  if #oratio > 0 then
    table.insert(parts, "[Oratio]\n" .. tostring(table.concat(oratio, "\n")))
  end
  local spec_con = specialConclusio(latin, ctx, result)
  if spec_con then
    table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(spec_con))
  else
    local con = { }
    local de2 = pr("Domine exaudi")
    if de2 and de2 ~= "" then
      table.insert(con, de2)
    end
    local _list_2 = {
      "Benedicamus Domino",
      "benedictio Completorium Final",
      "Amen"
    }
    for _index_0 = 1, #_list_2 do
      local name = _list_2[_index_0]
      local t = pr(name)
      if t and t ~= "" then
        table.insert(con, t)
      end
    end
    if #con > 0 then
      table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(table.concat(con, "\n")))
    end
  end
  local marian = occurrence.previewMarianAntiphon(latin, ctx, day, month, year, effective_weekname)
  local finales = { }
  table.insert(finales, "[" .. tostring(_("Antiphona finalis B.M.V.")) .. "]")
  if marian and marian ~= "" then
    table.insert(finales, marian)
  end
  local div = pr("Divinum auxilium")
  if div and div ~= "" then
    local div_lines = splitAll(div, "\n")
    local n = #div_lines
    if n >= 2 then
      div_lines[n - 1] = "V. " .. tostring(div_lines[n - 1])
      div_lines[n] = div_lines[n]:gsub("^.*%. ", "")
      div_lines[n] = "R. " .. tostring(div_lines[n])
      div = table.concat(div_lines, "\n")
    end
  end
  if div and div ~= "" then
    table.insert(finales, div)
  end
  if #finales > 1 then
    table.insert(parts, table.concat(finales, "\n"))
  end
  if #parts > 0 then
    table.insert(lines, table.concat(parts, "\n\n"))
  end
  return table.concat(lines, "\n")
end
local buildLittleHourPreview
buildLittleHourPreview = function(latin, result, weekname, dayofweek, day, month, year, hora)
  occurrence.psalm_counter = 0
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    dayname0 = weekname,
    hora = hora,
    missa = false
  }
  local winner_name = officeName(result.winnerRankText, result.winner)
  local lines = {
    hourTitle(latin, ctx, result, winner_name)
  }
  local tempora_line = temporaLine(latin, ctx, result)
  if tempora_line then
    table.insert(lines, tempora_line)
  end
  table.insert(lines, "")
  local c = {
    winnerPath = result.winner,
    communeType = result.communeType,
    communeFile = result.communeFile,
    version = VERSION,
    followVide = true,
    hora = hora,
    day = day,
    month = month,
    year = year,
    dayname0 = weekname,
    dayofweek = dayofweek,
    rank = result.rank,
    winnerRule = result.winnerRule,
    winnerName = result.winnerName or result.winner,
    winnerRankText = result.winnerRankText
  }
  local pr
  pr = function(name)
    return occurrence.prayer(latin, ctx, name)
  end
  local special_ok, special_text = pcall(occurrence.previewSpecialHora, latin, ctx, result.winner, hora, nil)
  if special_ok and special_text and special_text ~= "" then
    table.insert(lines, special_text)
    return table.concat(lines, "\n")
  end
  local parts = { }
  if occurrence.ruleOmits(result.winnerRule, "incipit", hora) then
    table.insert(parts, "[" .. tostring(_("Incipit")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "incipit", hora)) then
    local deus = pr("Deus in adjutorium")
    local alle = occurrence.previewAlleluiaVersicle(latin, ctx, weekname)
    local incip = { }
    if deus and deus ~= "" then
      table.insert(incip, deus)
    end
    if alle and alle ~= "" then
      table.insert(incip, alle)
    end
    if #incip > 0 then
      table.insert(parts, "[" .. tostring(_("Incipit")) .. "]\n" .. tostring(table.concat(incip, "\n")))
    end
  end
  if occurrence.ruleOmits(result.winnerRule, "hymnus", hora) then
    table.insert(parts, "[" .. tostring(_("Hymnus")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "hymnus", hora)) then
    local hymn_ok, hymn = pcall(occurrence.previewMinorHourHymn, latin, ctx, hora, weekname)
    if hymn_ok and hymn and hymn ~= "" then
      table.insert(parts, "[" .. tostring(_("Hymnus")) .. "]\n" .. tostring(occurrence.stripHymnStar(hymn)))
    end
  end
  local communeRule = ""
  if result.communeFile and result.communeFile ~= "" then
    communeRule = (occurrence.readResolvedSection(latin, (result.communeFile:gsub("%.txt$", "")), "Rule", ctx)) or ""
  end
  local psal_opts = {
    rank = result.rank,
    winnerRule = result.winnerRule,
    communeRule = communeRule,
    winnerPath = result.winner,
    winnerName = result.winnerName or result.winner,
    winnerRankText = result.winnerRankText,
    laudes = result.laudesScheme,
    day = day,
    communeType = result.communeType,
    communeFile = result.communeFile
  }
  local psal_ok, psal, psal_src, psal_feastflag = pcall(occurrence.previewMinorPsalmody, latin, ctx, hora, dayofweek, weekname, psal_opts)
  if psal_ok and psal and psal ~= "" then
    local psal_prefix = psal_feastflag and tostring(occurrence.translateTerm(latin, ctx, "Psalmi Dominica, antiphonae")) .. " " or nil
    table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix)) .. "]\n" .. tostring(psal))
  end
  if occurrence.ruleOmits(result.winnerRule, "capitulum", hora) then
    table.insert(parts, "[" .. tostring(_("Capitulum Responsorium Versus")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "capitulum", hora)) then
    local cv2 = occurrence.capitulumVersum2Applies(result.winnerRule, hora)
    if cv2 then
      local cv2_ok, cv2_text = pcall(occurrence.getProprium, latin, "Versum 2", c, ctx)
      if cv2_ok and cv2_text and cv2_text ~= "" then
        table.insert(parts, "[" .. tostring(_("Versus (In loco Capituli)")) .. "]\n" .. tostring(cv2_text))
      end
    else
      local cap_parts = { }
      local cap_ok, cap, cap_src = pcall(occurrence.previewMinorHourCapitulum, latin, ctx, hora, weekname, dayofweek, c)
      if cap_ok and cap and cap ~= "" then
        cap = occurrence.resolveDollarMarkers(latin, ctx, cap, 0)
      end
      if cap_ok and cap and cap ~= "" then
        table.insert(cap_parts, cap)
      end
      local resp_ok, resp, resp_used_proper = pcall(occurrence.previewMinorHourResponsory, latin, ctx, hora, weekname, c)
      if resp_ok and resp and resp ~= "" then
        table.insert(cap_parts, resp)
      end
      if not (resp_ok and resp_used_proper) then
        local vers_ok, vers = pcall(occurrence.previewMinorHourVersum, latin, ctx, hora, weekname, dayofweek)
        if vers_ok and vers and vers ~= "" then
          table.insert(cap_parts, vers)
        end
      end
      if #cap_parts > 0 then
        table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Capitulum Responsorium Versus"), "Source", ((cap_ok and cap_src) or 0))) .. "]\n" .. tostring(table.concat(cap_parts, "\n")))
      end
    end
  end
  local orat_ok, orat = pcall(occurrence.previewOratio, latin, c, ctx)
  if orat_ok and orat and orat ~= "" then
    orat = occurrence.resolveDollarMarkers(latin, ctx, orat, 0)
    if orat:find("N%.") then
      winner_name = occurrence.readResolvedSection(latin, result.winner, "Name", ctx)
      orat = occurrence.replaceNdot(orat, winner_name)
    end
    orat = expandDominusVobiscum(latin, ctx, orat)
    if not (ruleLimitsOratio(result.winnerRule)) then
      local de = pr("Domine exaudi")
      local oremus = pr("Oremus")
      local orat_pre = { }
      if de and de ~= "" then
        table.insert(orat_pre, de)
      end
      if oremus and oremus ~= "" then
        table.insert(orat_pre, oremus)
      end
      if #orat_pre > 0 then
        orat = tostring(table.concat(orat_pre, "\n")) .. "\n" .. tostring(orat)
      end
    end
    table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Oratio"), "Source", (winnerSourceIndex(result.winner)))) .. "]\n" .. tostring(orat))
  end
  if occurrence.ruleOmits(result.winnerRule, "conclusio", hora) then
    table.insert(parts, "[" .. tostring(_("Conclusio")) .. "{omittitur}]")
  else
    local spec_con = specialConclusio(latin, ctx, result)
    if spec_con then
      table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(spec_con))
    else
      local con = { }
      local de = pr("Domine exaudi")
      if de and de ~= "" then
        table.insert(con, de)
      end
      local bene = pr("Benedicamus Domino")
      if bene and bene ~= "" then
        table.insert(con, bene)
      end
      local fid = pr("Fidelium animae")
      if fid and fid ~= "" then
        table.insert(con, fid)
      end
      if #con > 0 then
        table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(table.concat(con, "\n")))
      end
    end
  end
  if #parts > 0 then
    table.insert(lines, table.concat(parts, "\n\n"))
  end
  return table.concat(lines, "\n")
end
local buildPrimaPreview
buildPrimaPreview = function(latin, result, weekname, dayofweek, day, month, year)
  occurrence.psalm_counter = 0
  local hora = "Prima"
  local ctx = {
    version = VERSION,
    day = day,
    month = month,
    year = year,
    dayofweek = dayofweek,
    dayname0 = weekname,
    hora = hora,
    missa = false
  }
  local winner_name = officeName(result.winnerRankText, result.winner)
  local lines = {
    hourTitle(latin, ctx, result, winner_name)
  }
  local tempora_line = temporaLine(latin, ctx, result)
  if tempora_line then
    table.insert(lines, tempora_line)
  end
  table.insert(lines, "")
  local pr
  pr = function(name)
    return occurrence.prayer(latin, ctx, name)
  end
  local stripV
  stripV = function(t)
    return (select(1, t:gsub("^[vVrR]%.%s*", "")))
  end
  local addLines
  addLines = function(target, text)
    for tl in text:gmatch("[^\n]+") do
      local line = (select(1, tl:gsub("%s+$", "")))
      if line ~= "" then
        table.insert(target, line)
      end
    end
  end
  local special_ok, special_text = pcall(occurrence.previewSpecialHora, latin, ctx, result.winner, "Prima", {
    day = day,
    month = month,
    year = year
  })
  if special_ok and special_text and special_text ~= "" then
    table.insert(lines, special_text)
    return table.concat(lines, "\n")
  end
  local parts = { }
  if occurrence.ruleOmits(result.winnerRule, "incipit", "Prima") then
    table.insert(parts, "[" .. tostring(_("Incipit")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "incipit", "Prima")) then
    local incip = { }
    local deus = pr("Deus in adjutorium")
    if deus and deus ~= "" then
      local n = 0
      for dl in deus:gmatch("[^\n]+") do
        n = n + 1
        if n <= 2 then
          table.insert(incip, (select(1, dl:gsub("%s+$", ""))))
        end
      end
    end
    local gloria = pr("Gloria")
    if gloria and gloria ~= "" then
      for gl in gloria:gmatch("[^\n]+") do
        addLines(incip, stripV(gl))
      end
    end
    local alle = occurrence.previewAlleluiaVersicle(latin, ctx, weekname)
    table.insert(incip, (alle and alle ~= "" and alle) or "Laus tibi, Dómine, Rex ætérnæ glóriæ.")
    if #incip > 0 then
      table.insert(parts, "[" .. tostring(_("Incipit")) .. "]\n" .. tostring(table.concat(incip, "\n")))
    end
  end
  if occurrence.ruleOmits(result.winnerRule, "hymnus", "Prima") then
    table.insert(parts, "[" .. tostring(_("Hymnus")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "hymnus", "Prima")) then
    local hymn = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", "Hymnus Prima", ctx)
    if hymn and hymn ~= "" then
      table.insert(parts, "[" .. tostring(_("Hymnus")) .. "]\n" .. tostring(occurrence.stripHymnStar(hymn)))
    end
  end
  local communeRule = ""
  if result.communeFile and result.communeFile ~= "" then
    communeRule = (occurrence.readResolvedSection(latin, (result.communeFile:gsub("%.txt$", "")), "Rule", ctx)) or ""
  end
  local psal_opts = {
    rank = result.rank,
    winnerRule = result.winnerRule,
    communeRule = communeRule,
    winnerPath = result.winner,
    winnerName = result.winnerName or result.winner,
    winnerRankText = result.winnerRankText,
    laudes = result.laudesScheme,
    day = day,
    communeType = result.communeType,
    communeFile = result.communeFile
  }
  local psal_ok, psal, psal_src, psal_feastflag = pcall(occurrence.previewMinorPsalmody, latin, ctx, hora, dayofweek, weekname, psal_opts)
  if psal_ok and psal and psal ~= "" then
    local psal_prefix = psal_feastflag and tostring(occurrence.translateTerm(latin, ctx, "Psalmi Dominica, antiphonae")) .. " " or nil
    table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix)) .. "]\n" .. tostring(psal))
  end
  local primaCv2 = occurrence.capitulumVersum2Applies(result.winnerRule, "Prima")
  if primaCv2 then
    local cv2_ok, cv2_text = pcall(occurrence.getProprium, latin, "Versum 2", {
      winnerPath = result.winner,
      communeType = result.communeType,
      communeFile = result.communeFile,
      version = VERSION,
      followVide = true,
      hora = hora,
      day = day,
      month = month,
      year = year,
      dayname0 = weekname,
      dayofweek = dayofweek,
      rank = result.rank,
      winnerRule = result.winnerRule,
      winnerName = result.winnerName or result.winner,
      winnerRankText = result.winnerRankText
    }, ctx)
    if cv2_ok and cv2_text and cv2_text ~= "" then
      table.insert(parts, "[" .. tostring(_("Versus (In loco Capituli)")) .. "]\n" .. tostring(cv2_text))
    end
  end
  if not primaCv2 and occurrence.ruleOmits(result.winnerRule, "capitulum", "Prima") then
    table.insert(parts, "[" .. tostring(_("Capitulum Responsorium Versus")) .. "{omittitur}]")
  end
  if not primaCv2 and not occurrence.ruleOmits(result.winnerRule, "capitulum", "Prima") then
    local cap = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", "Dominica", ctx)
    local cap_parts = { }
    local cap_label = occurrence.setcomment(latin, ctx, _("Capitulum Responsorium Versus"), "Source", 0)
    if cap and cap ~= "" then
      for cl in cap:gmatch("[^\n]+") do
        local _continue_0 = false
        repeat
          local cval = cl:gsub("%s+$", "")
          if cval == "" then
            _continue_0 = true
            break
          end
          if cl:match("^!") then
            table.insert(cap_parts, cval)
          end
          local c2 = stripV(cval)
          if not cl:match("^!") and c2 ~= "" then
            table.insert(cap_parts, (select(1, c2:gsub("%s+$", ""))))
          end
          _continue_0 = true
        until true
        if not _continue_0 then
          break
        end
      end
      table.insert(cap_parts, "R. Deo grátias.")
    end
    local resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", "Responsory", ctx)
    if resp and resp ~= "" then
      local gloria1 = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
      local season = occurrence.capitulumMinorSeason(weekname, dayofweek, day)
      local dox_key = ((result.winnerRule or ""):match("[Dd]oxology=(%a+)")) or ((result.commemoratioRule or ""):match("[Dd]oxology=(%a+)"))
      season = occurrence.primaResponsorySeason(season, dox_key, month, day, result.winnerRankText, VERSION)
      local seasonal_versum = nil
      if season == "Adv" or season == "Nat" or season == "Epi" or season == "Pasch" or season == "Asc" or season == "Pent" then
        seasonal_versum = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", "Responsory " .. tostring(season), ctx)
      end
      local winner_versum = occurrence.readResolvedSection(latin, result.winner, "Versum Prima", ctx)
      if winner_versum and winner_versum ~= "" then
        winner_versum = winner_versum:gsub("^[Vv]%.%s*", "")
        if winner_versum ~= "" then
          seasonal_versum = winner_versum
        end
      end
      local resp_lines = { }
      for rl in resp:gmatch("[^\n]+") do
        local _continue_0 = false
        repeat
          local rs = rl:gsub("%s+$", "")
          if rs == "" then
            _continue_0 = true
            break
          end
          if rs:find("sed rubrica", 1, true) or rs:find("Ordo Praedicatorum", 1, true) then
            _continue_0 = true
            break
          end
          if rs:find("Jesu Christ", 1, true) then
            _continue_0 = true
            break
          end
          if seasonal_versum and seasonal_versum ~= "" and rs:match("^V%.") then
            rs = "V. " .. tostring(seasonal_versum)
          end
          table.insert(resp_lines, rs)
          _continue_0 = true
        until true
        if not _continue_0 then
          break
        end
      end
      local resp_text = occurrence.postprocessShortResp(latin, ctx, (table.concat(resp_lines, "\n")), result.winnerRule, "Prima", ctx.dayname0, ctx.votive)
      for rs in resp_text:gmatch("[^\n]+") do
        if rs == "&Gloria1" then
          if occurrence.triduumGloria1Omitted((ctx and ctx.dayname0), result.winner, result.winnerRule) then
            table.insert(cap_parts, "Gloria omittitur")
          else
            if gloria1 and gloria1 ~= "" then
              addLines(cap_parts, gloria1)
            end
          end
        else
          table.insert(cap_parts, rs)
        end
      end
    end
    local vers = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", "Versum", ctx)
    if vers and vers ~= "" then
      vers = occurrence.postprocessVr(vers, ctx.dayname0, ctx.votive)
    end
    if vers and vers ~= "" then
      addLines(cap_parts, vers)
    end
    if #cap_parts > 0 then
      table.insert(parts, "[" .. tostring(cap_label) .. "]\n" .. tostring(table.concat(cap_parts, "\n")))
    end
  end
  local ruleLower = (result.winnerRule or ""):lower()
  local hasLimitOratio = ruleLower:find("limit", 1, true) and ruleLower:find("oratio", 1, true)
  local oratio = { }
  if hasLimitOratio then
    local specialC = {
      winnerPath = result.winner,
      communeType = result.communeType,
      communeFile = result.communeFile,
      version = VERSION,
      followVide = true,
      hora = hora,
      day = day,
      month = month,
      year = year,
      dayname0 = weekname,
      dayofweek = dayofweek,
      rank = result.rank,
      winnerRule = result.winnerRule
    }
    local orat_ok, orat_text = pcall(occurrence.previewOratio, latin, specialC, ctx)
    if orat_ok and orat_text and orat_text ~= "" then
      orat_text = occurrence.resolveDollarMarkers(latin, ctx, orat_text, 0)
    end
    if orat_ok and orat_text and orat_text ~= "" then
      addLines(oratio, orat_text)
      table.insert(parts, "[" .. tostring(_("Oratio")) .. " {specialis}]\n" .. tostring(table.concat(oratio, "\n")))
    end
  end
  if not (hasLimitOratio and #oratio > 0) then
    table.insert(oratio, "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.")
    local oremus = pr("Oremus")
    if oremus and oremus ~= "" then
      table.insert(oratio, stripV(oremus))
    end
    local collect = pr("oratio_Domine")
    if collect and collect ~= "" then
      table.insert(oratio, stripV(collect))
    end
    local perdom = pr("Per Dominum")
    if perdom and perdom ~= "" then
      local firstl = true
      for pl in perdom:gmatch("[^\n]+") do
        table.insert(oratio, (firstl and stripV(pl) or pl))
        firstl = false
      end
    end
    table.insert(oratio, "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.")
    local bene = pr("Benedicamus Domino")
    if bene and bene ~= "" then
      table.insert(oratio, bene)
    end
    if #oratio > 0 then
      table.insert(parts, "[" .. tostring(_("Oratio")) .. "]\n" .. tostring(table.concat(oratio, "\n")))
    end
  end
  if occurrence.ruleOmits(result.winnerRule, "martyrologium", "Prima") then
    table.insert(parts, "[" .. tostring(_("Martyrologium")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "martyrologium", "Prima")) then
    local martyr = occurrence.previewPrimaMartyrologium(latin, ctx, day, month, year, result.winnerRule, result.winnerRankText)
    if martyr and martyr ~= "" then
      table.insert(parts, "[" .. tostring(occurrence.setcomment(latin, ctx, _("Martyrologium"), "Martyrologium", 0)) .. "]\n" .. tostring(martyr))
    end
  end
  if occurrence.ruleOmits(result.winnerRule, "de officium capituli", "Prima") then
    table.insert(parts, "[" .. tostring(_("De Officio Capituli")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "de officium capituli", "Prima")) then
    local off = { }
    local iij = pr("Deus in adjutorium iij")
    if iij and iij ~= "" then
      addLines(off, iij)
    end
    local gloria = pr("Gloria")
    if gloria and gloria ~= "" then
      addLines(off, gloria)
    end
    local kyr = pr("Kyrie")
    if kyr and kyr ~= "" then
      table.insert(off, stripV(kyr))
    end
    table.insert(off, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:")
    local pn = pr("Pater noster Et")
    if pn and pn ~= "" then
      local firstl = true
      for pl in pn:gmatch("[^\n]+") do
        table.insert(off, (firstl and stripV(pl) or pl))
        firstl = false
      end
    end
    local respice = pr("respice")
    if respice and respice ~= "" then
      addLines(off, respice)
    end
    gloria = pr("Gloria")
    if gloria and gloria ~= "" then
      addLines(off, gloria)
    end
    local oremus = pr("Oremus")
    if oremus and oremus ~= "" then
      table.insert(off, stripV(oremus))
    end
    local dir = pr("dirigere")
    if dir and dir ~= "" then
      table.insert(off, stripV(dir))
    end
    local amen = pr("Amen")
    if amen and amen ~= "" then
      table.insert(off, amen)
    end
    if #off > 0 then
      table.insert(parts, "[" .. tostring(_("De Officio Capituli")) .. "]\n" .. tostring(table.concat(off, "\n")))
    end
  end
  if occurrence.ruleOmits(result.winnerRule, "lectio", "Prima") then
    table.insert(parts, "[" .. tostring(_("Lectio brevis")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "lectio", "Prima")) then
    local lectio = { }
    table.insert(lectio, "V. Iube, Dómine, benedícere.")
    local ben = pr("benedictio Prima_")
    if ben and ben ~= "" then
      addLines(lectio, ben)
    end
    local pa_season = occurrence.capitulumMinorSeason(weekname, dayofweek, day)
    local pa_key = (pa_season ~= "Dominica" and pa_season ~= "Feria") and pa_season or "Per Annum"
    local pa = occurrence.readResolvedSection(latin, "Psalterium/Special/Prima Special", pa_key, ctx)
    if pa and pa ~= "" then
      for pl in pa:gmatch("[^\n]+") do
        local _continue_0 = false
        repeat
          local pval = pl:gsub("%s+$", "")
          if pval == "" then
            _continue_0 = true
            break
          end
          if pl:match("^!") then
            table.insert(lectio, pval)
          end
          local p2 = stripV(pval)
          if not pl:match("^!") and p2 ~= "" then
            table.insert(lectio, (select(1, p2:gsub("%s+$", ""))))
          end
          _continue_0 = true
        until true
        if not _continue_0 then
          break
        end
      end
    end
    local tu = pr("Tu autem")
    if tu and tu ~= "" then
      addLines(lectio, tu)
    end
    local lb_label = occurrence.setcomment(latin, ctx, _("Lectio brevis"), "Source", (pa_key == "Per Annum" and 5 or 1))
    if #lectio > 0 then
      table.insert(parts, "[" .. tostring(lb_label) .. "]\n" .. tostring(table.concat(lectio, "\n")))
    end
  end
  local con = { }
  if occurrence.ruleOmits(result.winnerRule, "conclusion", "Prima") then
    table.insert(parts, "[" .. tostring(_("Conclusio")) .. "{omittitur}]")
  end
  if not (occurrence.ruleOmits(result.winnerRule, "conclusion", "Prima")) then
    local adj = pr("Adjutorium nostrum")
    if adj and adj ~= "" then
      addLines(con, adj)
    end
    local benedicite = pr("Benedicite")
    if benedicite and benedicite ~= "" then
      addLines(con, benedicite)
    end
    local ben2 = pr("benedictio Prima2")
    if ben2 and ben2 ~= "" then
      addLines(con, ben2)
    end
    local amen = pr("Amen")
    if amen and amen ~= "" then
      table.insert(con, amen)
    end
    if #con > 0 then
      table.insert(parts, "[" .. tostring(_("Conclusio")) .. "]\n" .. tostring(table.concat(con, "\n")))
    end
  end
  if #parts > 0 then
    table.insert(lines, table.concat(parts, "\n\n"))
  end
  return table.concat(lines, "\n")
end
return {
  winnerSourceIndex = winnerSourceIndex,
  htmlEscape = htmlEscape,
  normalizeStanzaBreaks = normalizeStanzaBreaks,
  spell1960 = spell1960,
  utf8UpperFirst = utf8UpperFirst,
  htmlizeLine = htmlizeLine,
  officeName = officeName,
  ruleLimitsOratio = ruleLimitsOratio,
  temporaLine = temporaLine,
  hourTitle = hourTitle,
  expandGloria1 = expandGloria1,
  expandDominusVobiscum = expandDominusVobiscum,
  specialConclusio = specialConclusio,
  appendPrelude = appendPrelude,
  buildMatutinumPreview = buildMatutinumPreview,
  buildOfficePreview = buildOfficePreview,
  buildCompletoriumPreview = buildCompletoriumPreview,
  buildLittleHourPreview = buildLittleHourPreview,
  buildPrimaPreview = buildPrimaPreview
}
