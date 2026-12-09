local concurrence = { }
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
concurrence.noPrimaVespera = function(c)
  local version = c.version or ""
  local lower_version = version:lower()
  local cRule = (c.cRule or ""):lower()
  local cName = (c.cName or ""):lower()
  local cNum = c.cNum or 0
  local cRankText = (c.cRankText or ""):lower()
  local winnerRankText = (c.winnerRankText or ""):lower()
  local weekname = (c.weekname or ""):lower()
  local winnerPath = c.winnerPath or ""
  local is_1955 = version:find("1955", 1, true) ~= nil
  local is_196 = version:find("196", 1, true) ~= nil
  local is_barroux = version:find("Barroux", 1, true) ~= nil
  local is_trident = lower_version:find("trident", 1, true) ~= nil
  local festum_domini = cRule:find("festum domini", 1, true) ~= nil
  if cRule:find("no prima vespera", 1, true) then
    return true
  end
  if is_1955 and cNum < 5 then
    return true
  end
  if is_196 and not is_barroux then
    local threshold = (cName:find("dominica", 1, true) or (festum_domini and c.dayofweek == 6)) and 5 or 6
    if cNum < threshold then
      return true
    end
  end
  if is_barroux then
    if cNum < 5 and not cRankText:find("c10", 1, true) then
      return true
    end
  end
  if containsAny(cRankText, {
    "feria",
    "sabbato",
    "vigilia",
    "quatuor",
    "quattuor"
  }) then
    if not (containsAny(cRankText, {
      "in vigilia epi",
      "in octava",
      "infra octavam",
      "dominica",
      "c10"
    })) then
      return true
    end
  end
  if cRankText:find("infra octavam", 1, true) and not cRankText:find("dominica", 1, true) then
    if is_trident or c.sanctoraloffice == c.csanctoraloffice then
      local has_ref = (winnerRankText:find("infra octavam", 1, true) ~= nil) or containsOrdered(winnerRankText, "quat", "pent") or (winnerRankText:find("dominica resurrectionis", 1, true) ~= nil) or (winnerRankText:find("dominica pentecostes", 1, true) ~= nil)
      if has_ref then
        return true
      end
    end
  end
  if weekname:find("pasc0", 1, true) or weekname:find("pasc7", 1, true) then
    if not (cRankText:find("dominica", 1, true)) then
      return true
    end
  end
  if winnerPath:find("01-01", 1, true) and not is_trident then
    return true
  end
  if cRankText:find("c10", 1, true) and (winnerRankText:find("c10", 1, true) or winnerRankText:find("c11", 1, true)) then
    return true
  end
  if is_1955 or is_196 then
    if cRankText:find("dominica resurrectionis", 1, true) or cRankText:find("patrocinii s. joseph", 1, true) then
      return true
    end
    if cRankText:find("octav", 1, true) and not (cRankText:find("dominica", 1, true) or cRankText:find("cum octava", 1, true)) then
      if cNum < 6 then
        return true
      end
    end
  end
  return false
end
concurrence.applyNoPrimaVespera = function()
  return {
    vespera = 3,
    cwinner = "",
    crank = 0,
    cvespera = 0,
    ccommemoentries = { }
  }
end
concurrence.decideTwoTempora = function(c)
  local cwinnerRule = (c.cwinnerRule or ""):lower()
  local temporaRule = (c.temporaRule or ""):lower()
  local crank = c.crank or 0
  local rank = c.rank or 0
  if crank >= rank or temporaRule:find("no secunda vespera", 1, true) then
    local keep = not cwinnerRule:find("no commemoratio", 1, true) and (c.todayIsPrivileged or (crank < 7 and crank ~= 6.5 and crank ~= 6 and (c.comrank or 0) > 2))
    return {
      vespera = 1,
      tvesp = 1,
      winnerBecomesTomorrow = true,
      rank = crank,
      keepCommemoration = keep
    }
  else
    return {
      vespera = 3,
      tvesp = 3,
      winnerBecomesTomorrow = false,
      rank = rank,
      keepCommemoration = true
    }
  end
end
local isDominicaFeriaOrOctava
isDominicaFeriaOrOctava = function(lower_str)
  return containsAny(lower_str, {
    "dominica",
    "feria"
  }) or containsOrdered(lower_str, "in", "octava")
end
concurrence.isDominicaFeriaOrOctava = isDominicaFeriaOrOctava
concurrence.decideACapitulo = function(c)
  local version = c.version or ""
  local is_196 = version:find("196", 1, true) ~= nil
  local is_cist = version:lower():find("cist", 1, true) ~= nil
  local rank = c.rank or 0
  local crank = c.crank or 0
  local winnerRankText = (c.winnerRankText or ""):lower()
  local cwinnerRankText = (c.cwinnerRankText or ""):lower()
  local winnerRule = (c.winnerRule or ""):lower()
  local cwinnerRule = (c.cwinnerRule or ""):lower()
  local winnerPath = (c.winnerPath or ""):lower()
  local cwinnerPath = (c.cwinnerPath or ""):lower()
  local wrank0 = (c.wrank0 or ""):lower()
  local cwrank0 = (c.cwrank0 or ""):lower()
  local dayname0 = (c.dayname0 or ""):lower()
  local trank0 = (c.trank0 or ""):lower()
  local threshold1 = (is_196 and c.dayofweek < 6) and 6 or 7
  local cond1a = rank >= threshold1 and crank < 6
  local cond1b = is_196 and cwinnerRankText:find("dominica", 1, true) and not dayname0:find("nat1", 1, true) and crank <= 5 and rank >= 5 and winnerRule:find("festum domini", 1, true)
  local cond1c = rank >= (is_cist and 7 or 5) and not winnerPath:find("feria", 1, true) and not containsOrdered(winnerPath, "in", "octava") and crank < 2.1
  local cond1d = winnerPath:find("pent02-5", 1, true) and cwinnerPath:find("07-01", 1, true)
  if cond1a or cond1b or cond1c or cond1d then
    return {
      case = "drop_tomorrow",
      vespera = 3,
      cwinnerCleared = true
    }
  end
  local cond2a = rank < 2 and not (rank == 1.15 and winnerPath:find("tempora", 1, true))
  local cond2b = is_196 and (cwrank0:find("dominica", 1, true) or cwinnerRule:find("festum domini", 1, true)) and (rank < (crank >= 6 and 6 or 5) or wrank0:find("dominica", 1, true) or winnerRule:find("festum domini", 1, true))
  local cond2c = crank >= 6 and not (rank == 1.15 or rank == 2.1 or rank == 2.99 or rank == 3.9 or rank >= 4.2) and not is_cist and not isDominicaFeriaOrOctava(cwrank0)
  local cond2d = is_cist and cwinnerPath:find("12-25", 1, true) ~= nil or (not is_cist and containsAny(cwinnerPath, {
    "12-25",
    "01-01"
  }))
  local cond2e = crank >= 5 and not (rank == 1.15 or rank == 2.1 or rank >= 2.99) and not isDominicaFeriaOrOctava(cwrank0)
  if cond2a or cond2b or cond2c or cond2d or cond2e then
    local keep = (c.comrank == 1.15 or c.comrank == 2.1 or c.comrank == 2.99 or c.comrank == 3.9) and not containsAny(cwinnerPath, {
      "12-25",
      "01-01"
    }) and not (cwinnerPath:find("07-01", 1, true) and containsAny(trank0, {
      "sangu",
      "cord",
      "corp"
    }))
    return {
      case = "vespera_sequenti",
      vespera = 1,
      winnerBecomesTomorrow = true,
      rank = crank,
      keepCommemoration = keep
    }
  end
  if is_196 and rank >= crank then
    return {
      case = "vespera_praecedenti",
      vespera = 3,
      commemoratio = "cwinner"
    }
  end
  return {
    case = "tomorrow_outranks",
    vespera = 1,
    winnerBecomesTomorrow = true,
    rank = crank,
    commemoratio = "winner"
  }
end
return concurrence
