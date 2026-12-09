local floor = math.floor
local date = { }
local MONTHSUP = {
  0,
  31,
  59,
  90,
  120,
  151,
  181,
  212,
  243,
  273,
  304,
  334
}
date.leapyear = function(year)
  return (year % 4 == 0) and (year % 100 ~= 0 or year % 400 == 0)
end
date.dateToYdays = function(day, month, year)
  local leap_bonus = (month > 2) and (date.leapyear(year) and 1 or 0) or 0
  return MONTHSUP[month] + day + leap_bonus
end
date.ydaysToDate = function(days, year)
  local months = {
    0,
    31,
    28,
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
  if date.leapyear(year) then
    local _update_0 = 3
    months[_update_0] = months[_update_0] + 1
  end
  local month = 1
  local day = days
  while day > months[month + 1] and month < 13 do
    day = day - months[month + 1]
    month = month + 1
  end
  return day, month, year
end
date.dayOfWeek = function(day, month, year)
  return (year * 365 + floor((year - 1) / 4) - floor((year - 1) / 100) + floor((year - 1) / 400) - 1 + date.dateToYdays(day, month, year)) % 7
end
date.getEaster = function(year)
  local g = year % 19
  local c = floor(year / 100)
  local h = (c - floor(c / 4) - floor((8 * c + 13) / 25) + 19 * g + 15) % 30
  local i = h - floor(h / 28) * (1 - floor(h / 28) * floor(29 / (h + 1)) * floor((21 - g) / 11))
  local j = (year + floor(year / 4) + i + 2 - c + floor(c / 4)) % 7
  local l = i - j
  local month = 3 + floor((l + 40) / 44)
  local day = l + 28 - (31 * floor(month / 4))
  return day, month, year
end
date.getAdvent = function(year)
  local christmas = date.dateToYdays(25, 12, year)
  local christmas_dow = date.dayOfWeek(25, 12, year)
  if christmas_dow == 0 then
    christmas_dow = 7
  end
  return christmas - christmas_dow - 21
end
date.getWeek = function(day, month, year, tomorrow, missa)
  local t = date.dateToYdays(day, month, year)
  if tomorrow then
    t = t + 1
  end
  local tDay = tomorrow and (day + 1) or day
  local advent1 = date.getAdvent(year)
  local christmas = date.dateToYdays(25, 12, year)
  if t >= advent1 then
    if t < christmas then
      local n = 1 + floor((t - advent1) / 7)
      if month == 11 or day < 25 then
        return "Adv" .. tostring(n)
      end
    end
    return "Nat" .. tostring(tDay)
  end
  local ordtime = 6 + 7 - date.dayOfWeek(6, 1, year)
  if month == 1 and t < ordtime then
    return string.format("Nat%02d", tDay)
  end
  local easter = date.dateToYdays(date.getEaster(year))
  if t < easter - 63 then
    local n = floor((t - ordtime) / 7) + 1
    return "Epi" .. tostring(n)
  end
  if t < easter - 56 then
    return "Quadp1"
  end
  if t < easter - 49 then
    return "Quadp2"
  end
  if t < easter - 42 then
    return "Quadp3"
  end
  if t < easter then
    local n = 1 + floor((t - (easter - 42)) / 7)
    return "Quad" .. tostring(n)
  end
  if t < easter + 56 then
    local n = floor((t - easter) / 7)
    return "Pasc" .. tostring(n)
  end
  local n = floor((t - (easter + 49)) / 7)
  if n < 23 then
    return string.format("Pent%02d", n)
  end
  local wdist = floor((advent1 - t + 6) / 7)
  if wdist < 2 then
    return "Pent24"
  end
  if n == 23 then
    return "Pent23"
  end
  if missa then
    return string.format("PentEpi%d", 8 - wdist)
  else
    return string.format("Epi%d", 8 - wdist)
  end
end
date.getSday = function(month, day, year)
  if date.leapyear(year) and month == 2 then
    if day == 24 then
      day = 29
    elseif day > 24 then
      day = day - 1
    end
  end
  return string.format("%02d-%02d", month, day)
end
date.monthday = function(day, month, year, modernstyle, tomorrow)
  if month < 7 then
    return ""
  end
  local leap = date.leapyear(year) and 1 or 0
  local dayOfYear = date.dateToYdays(day, month, year)
  if tomorrow then
    dayOfYear = dayOfYear + 1
  end
  local litMonth = 0
  local firstSundayOfMonth = { }
  for m = 8, 12 do
    local firstOfMonth = MONTHSUP[m] + 1 + leap
    local dow = date.dayOfWeek(1, m, year)
    local fs = firstOfMonth - dow
    if dow >= 4 or (dow ~= 0 and modernstyle) then
      fs = fs + 7
    end
    firstSundayOfMonth[m] = fs
    if dayOfYear >= fs then
      litMonth = m
    else
      break
    end
  end
  if litMonth == 0 then
    return ""
  end
  local advent = nil
  if litMonth > 10 then
    advent = date.getAdvent(year)
    if dayOfYear >= advent then
      return ""
    end
  end
  local week = floor((dayOfYear - firstSundayOfMonth[litMonth]) / 7)
  if litMonth == 10 and modernstyle and week >= 2 then
    local octFirstSundayDay, _m, _y = date.ydaysToDate(firstSundayOfMonth[10], year)
    if octFirstSundayDay >= 4 then
      week = week + 1
    end
  end
  if litMonth == 11 and (week > 0 or modernstyle) then
    week = 4 - floor((advent - dayOfYear - 1) / 7)
    if modernstyle and week == 1 then
      week = 0
    end
  end
  local dow = date.dayOfWeek(day, month, year)
  if tomorrow then
    dow = (dow + 1) % 7
  end
  return string.format("%02d%d-%d", litMonth, week + 1, dow)
end
date.nextDay = function(month, day, year)
  local time = date.dateToYdays(day, month, year) + 1
  if time > 365 and (not date.leapyear(year) or time == 367) then
    return date.getSday(1, 1, year + 1)
  else
    local d, m, y = date.ydaysToDate(time, year)
    return date.getSday(m, d, y)
  end
end
return date