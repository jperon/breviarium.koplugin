local date = require("breviarium.date")
local cantus_context = { }
local parse
parse = function(office_text)
  local day_name, rank_name = nil, nil
  local titles = { }
  local info = { }
  for line in (tostring(office_text or "")):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      if line:match("^%-%-%- .+ %-%-%-$") then
        _continue_0 = true
        break
      end
      local name, r = line:match("^(.+) ~ (.+)$")
      if name and r then
        if not (day_name) then
          day_name, rank_name = name, r
        end
        titles[#titles + 1] = line
      end
      local label = line:match("^[TSC][^:%s]*:%s+.+$")
      if label then
        info[#info + 1] = label
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return {
    day_name = day_name,
    rank_name = rank_name,
    titles = titles,
    info = table.concat(info, "\n")
  }
end
local rankCondition
rankCondition = function(rank, rank_name)
  local n = tonumber(rank)
  if not (n) then
    if rank_name and (rank_name:match("^IV%.")) then
      return "simplex"
    end
    if rank_name and (rank_name:match("^III%.")) then
      return "minor"
    end
    if rank_name and ((rank_name:match("^I%.")) or (rank_name:match("^II%."))) then
      return "major"
    end
    return nil
  end
  if n < 2 then
    return "simplex"
  end
  if n < 5 then
    return "minor"
  end
  return "major"
end
local easterYdays
easterYdays = function(year)
  local d, m = date.getEaster(year)
  return date.dateToYdays(d, m, year)
end
local conditions
conditions = function(opts)
  opts = opts or { }
  local dow = opts.dow
  if dow == nil and opts.day and opts.month and opts.year then
    dow = date.dayOfWeek(tonumber(opts.day), tonumber(opts.month), tonumber(opts.year))
  end
  local parsed = opts.parsed or parse(opts.office_text)
  local day_name = opts.day_name or parsed.day_name
  local info = parsed.info or ""
  local out = { }
  local temporal = day_name and ((day_name:match("^Dominica")) or (day_name:match("^Feria")) or (day_name:match("^Sabbato")))
  if dow == 0 then
    out.dominica = true
  else
    local rank
    if not (temporal) then
      rank = rankCondition(opts.rank, parsed.rank_name)
    end
    if rank then
      out[rank] = true
    end
    if dow ~= nil then
      if temporal or not rank then
        out.feria = true
      end
    end
  end
  local textual = tostring(day_name or "") .. "\n" .. tostring(info)
  local advent_textual = tostring(day_name or "") .. "\n" .. tostring(table.concat(parsed.titles or { }, "\n")) .. "\n" .. tostring(info)
  local paschal = (textual:match("[Pp]asch")) or (textual:match("[Rr]esurrection")) or (textual:match("[Aa]scension"))
  if not (paschal) then
    for line in textual:gmatch("[^\n]+") do
      if (line:match("[Pp]entecostes")) and not (line:match("[Pp]ost Octavam Pentecostes")) then
        paschal = true
        break
      end
    end
  end
  if paschal then
    out.tempus_paschale = true
  end
  local month, day, year = tonumber(opts.month), tonumber(opts.day), tonumber(opts.year)
  local ydays
  if month and day and year then
    ydays = date.dateToYdays(day, month, year)
  end
  if month and day then
    if year then
      if ydays >= date.getAdvent(year) and ydays < date.dateToYdays(25, 12, year) then
        out.adventus = true
      end
    elseif month == 12 and day <= 24 then
      out.adventus = true
    end
  end
  if advent_textual:match("[Aa]dvent") then
    out.adventus = true
  end
  if month and day then
    if (month == 12 and day >= 25) or (month == 1 and day <= 5) then
      out.nativitas = true
    end
  elseif textual:match("Nativitate Domini") then
    out.nativitas = true
  end
  if month and day then
    if month == 1 and day >= 6 and day <= 13 then
      out.epiphania = true
    end
  elseif (textual:match("Epiphania")) and not (textual:match("post Epiphaniam")) then
    out.epiphania = true
  end
  if ydays then
    local easter = easterYdays(year)
    if ydays >= easter - 46 and ydays < easter - 14 then
      out.quadragesima = true
    end
    if ydays >= easter - 14 and ydays <= easter - 4 then
      out.passio = true
    end
    if ydays >= easter + 39 and ydays < easter + 49 then
      out.ascensio = true
    end
    if ydays >= easter + 49 and ydays <= easter + 55 then
      out.pentecoste = true
    end
  else
    if textual:match("Passion") then
      out.passio = true
    end
    if (textual:match("Quadragesim")) and not out.passio then
      out.quadragesima = true
    end
    if (textual:match("Ascension")) and not (textual:match("post Ascension")) then
      out.ascensio = true
    end
    if (textual:match("Pentecostes")) and not (textual:match("post Octavam Pentecostes")) then
      out.pentecoste = true
    end
  end
  if day_name then
    if day_name:match("Septem Dolorum") then
      out.septem_dolorum = true
    end
    if day_name:match("Sacratissimi Cordis") then
      out.sacrum_cor = true
    end
    if (day_name:match("Corporis Christi")) and not (day_name:match("[Oo]ctav")) then
      out.corpus_christi = true
    end
    if day_name:match("Christi Regis") then
      out.christus_rex = true
    end
    if day_name:match("Transfiguratione") then
      out.transfiguratio = true
    end
    if day_name:match("Sanctæ Familiæ") then
      out.sancta_familia = true
    end
    if day_name:match("Conceptione Immaculata") then
      out.immaculata = true
    elseif (day_name:match("Conceptionis Immaculatæ")) and dow ~= 0 then
      out.immaculata = true
    end
    if (day_name:match("Beatæ Mariæ Virginis")) or (day_name:match("B%.M%.V%.")) then
      out.bmv = true
    end
  end
  if (info:match("^Commemoratio:")) or (day_name and (day_name:match("[Mm]emoria"))) then
    out.memoria = true
  end
  return out
end
cantus_context.parse = parse
cantus_context.rankCondition = rankCondition
cantus_context.conditions = conditions
cantus_context.forOffice = function(office_text, day, month, year, rank)
  return conditions({
    office_text = office_text,
    day = day,
    month = month,
    year = year,
    rank = rank
  })
end
return cantus_context
