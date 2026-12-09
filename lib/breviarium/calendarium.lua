local i18n = require("breviarium.i18n")
local calendarium = { }
calendarium.MONTH_NAMES = {
  i18n._("Ianuarius"),
  i18n._("Februarius"),
  i18n._("Martius"),
  i18n._("Aprilis"),
  i18n._("Maius"),
  i18n._("Iunius"),
  i18n._("Iulius"),
  i18n._("Augustus"),
  i18n._("September"),
  i18n._("October"),
  i18n._("November"),
  i18n._("December")
}
calendarium.WEEKDAY_LABELS = {
  i18n._("D"),
  i18n._("II"),
  i18n._("III"),
  i18n._("IV"),
  i18n._("V"),
  i18n._("VI"),
  i18n._("VII")
}
calendarium.daysInMonth = function(month, year)
  local leap = (year % 4 == 0) and (year % 100 ~= 0 or year % 400 == 0)
  local days = {
    31,
    leap and 29 or 28,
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
  return days[month]
end
calendarium.prevMonth = function(month, year)
  if month == 1 then
    return 12, year - 1
  else
    return month - 1, year
  end
end
calendarium.nextMonth = function(month, year)
  if month == 12 then
    return 1, year + 1
  else
    return month + 1, year
  end
end
local dayCellParts
dayCellParts = function(day, info)
  if not (info and info.name) then
    return {
      top = tostring(day),
      degree = "",
      commem = ""
    }
  end
  return {
    top = tostring(day) .. " " .. tostring(info.name),
    degree = (info.degree and info.degree ~= "" and info.degree) or "",
    commem = (info.commem and info.commem ~= "" and info.commem) or ""
  }
end
calendarium.buildGrid = function(year, month, n_days, dow_first)
  local pmonth, pyear = calendarium.prevMonth(month, year)
  local p_n_days = calendarium.daysInMonth(pmonth, pyear)
  local nmonth, nyear = calendarium.nextMonth(month, year)
  local cells = { }
  for i = 1, dow_first do
    table.insert(cells, {
      day = p_n_days - dow_first + i,
      month = pmonth,
      year = pyear,
      current = false
    })
  end
  for day = 1, n_days do
    table.insert(cells, {
      day = day,
      month = month,
      year = year,
      current = true
    })
  end
  local remainder = #cells % 7
  if remainder > 0 then
    for day = 1, 7 - remainder do
      table.insert(cells, {
        day = day,
        month = nmonth,
        year = nyear,
        current = false
      })
    end
  end
  return cells
end
calendarium.buildBiweeklyGrid = function(start_day, start_month, start_year, ref_month, ref_year)
  local cells = { }
  for offset = 0, 13 do
    local d = start_day + offset
    local m = start_month
    local y = start_year
    while true do
      local dim = calendarium.daysInMonth(m, y)
      if d <= dim then
        break
      end
      d = d - dim
      m = m + 1
      if m > 12 then
        m = 1
        y = y + 1
      end
    end
    table.insert(cells, {
      day = d,
      month = m,
      year = y,
      current = (m == ref_month and y == ref_year)
    })
  end
  return cells
end
calendarium.prevBiweekly = function(day, month, year)
  local d = day - 14
  local m = month
  local y = year
  while d <= 0 do
    m = m - 1
    if m < 1 then
      m = 12
      y = y - 1
    end
    d = d + calendarium.daysInMonth(m, y)
  end
  return {
    day = d,
    month = m,
    year = y
  }
end
calendarium.nextBiweekly = function(day, month, year)
  local d = day + 14
  local m = month
  local y = year
  while d > calendarium.daysInMonth(m, y) do
    d = d - calendarium.daysInMonth(m, y)
    m = m + 1
    if m > 12 then
      m = 1
      y = y + 1
    end
  end
  return {
    day = d,
    month = m,
    year = y
  }
end
calendarium.buildRows = function(year, month, cells, day_infos, on_pick, on_prev, on_next, n_cols, on_hold)
  if n_cols == nil then
    n_cols = 7
  end
  if on_hold == nil then
    on_hold = nil
  end
  local nav = {
    prev = {
      text = "◄",
      callback = on_prev
    },
    title = {
      text = i18n.template("%1 %2", calendarium.MONTH_NAMES[month], year)
    },
    next = {
      text = "►",
      callback = on_next
    }
  }
  local weekday_row
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = calendarium.WEEKDAY_LABELS
    for _index_0 = 1, #_list_0 do
      local wd = _list_0[_index_0]
      _accum_0[_len_0] = {
        text = wd
      }
      _len_0 = _len_0 + 1
    end
    weekday_row = _accum_0
  end
  local holdFor
  holdFor = function(cell)
    if not (on_hold) then
      return nil
    end
    return function()
      return on_hold(cell.day, cell.month, cell.year)
    end
  end
  if n_cols == 2 then
    local week_columns = { }
    for col = 0, n_cols - 1 do
      local column = { }
      for row = 0, 6 do
        local idx = col * 7 + row + 1
        local cell = cells[idx]
        local parts = dayCellParts(cell.day, day_infos[idx])
        table.insert(column, {
          day = cell.day,
          month = cell.month,
          year = cell.year,
          top = parts.top,
          degree = parts.degree,
          commem = parts.commem,
          current = cell.current,
          callback = function()
            return on_pick(cell.day, cell.month, cell.year)
          end,
          hold_callback = holdFor(cell)
        })
      end
      table.insert(week_columns, column)
    end
    return {
      nav = nav,
      weekday_row = weekday_row,
      week_columns = week_columns,
      n_cols = n_cols
    }
  else
    local week_rows = { }
    local row = { }
    for i, cell in ipairs(cells) do
      local parts = dayCellParts(cell.day, day_infos[i])
      table.insert(row, {
        day = cell.day,
        month = cell.month,
        year = cell.year,
        top = parts.top,
        degree = parts.degree,
        commem = parts.commem,
        current = cell.current,
        callback = function()
          return on_pick(cell.day, cell.month, cell.year)
        end,
        hold_callback = holdFor(cell)
      })
      if #row == 7 then
        table.insert(week_rows, row)
        row = { }
      end
    end
    return {
      nav = nav,
      weekday_row = weekday_row,
      week_rows = week_rows
    }
  end
end
return calendarium
