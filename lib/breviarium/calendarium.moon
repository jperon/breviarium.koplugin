-- Calendarium: the "Elige diem" replacement — a full-screen monthly
-- grid where each day shows the winning office's name/degree (and any
-- commemoration), with full weeks (leading/trailing days borrowed from
-- the adjacent months, dimmed but still tappable) and prev/next month
-- navigation. Pure layout/data-shaping module (no UIManager/store
-- access here) so it stays testable with moonc alone; plugin.moon owns
-- the SQLite/occurrence lookups and the actual full-screen widget
-- lifecycle (opening a fresh one on navigation, closing on day-pick),
-- per the doc comment on Breviarium.showCalendarium.

i18n = require "breviarium.i18n"

calendarium = {}

-- 1-based, matches date.moon's month numbering.
calendarium.MONTH_NAMES = {
    i18n._("Ianuarius"), i18n._("Februarius"), i18n._("Martius"), i18n._("Aprilis"), i18n._("Maius"), i18n._("Iunius")
    i18n._("Iulius"), i18n._("Augustus"), i18n._("September"), i18n._("October"), i18n._("November"), i18n._("December")
}

-- date.dayOfWeek(1, month, year) is 0=Sunday..6=Saturday; this table is
-- indexed the same way (index 1 = Sunday) for the header row and the
-- leading-blank-cells count in buildRows below.
calendarium.WEEKDAY_LABELS = { i18n._("D"), i18n._("II"), i18n._("III"), i18n._("IV"), i18n._("V"), i18n._("VI"), i18n._("VII") }

calendarium.daysInMonth = (month, year) ->
    leap = (year % 4 == 0) and (year % 100 != 0 or year % 400 == 0)
    days = { 31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    days[month]

-- prevMonth/nextMonth: plain month/year rollover, no date.moon
-- dependency needed (calendarium.moon only ever deals in whole months).
calendarium.prevMonth = (month, year) ->
    if month == 1 then 12, year - 1 else month - 1, year

calendarium.nextMonth = (month, year) ->
    if month == 12 then 1, year + 1 else month + 1, year

-- Splits one day cell's content into three independently-rendered
-- parts so the caller (plugin.moon) can give the degree its own fixed
-- reserved line and truncate only the name/commem "rest" if it
-- overflows: `top` ("<day> <name>", or just the bare day number when
-- info couldn't be resolved -- pcall failure upstream, still shown so
-- the grid never has a silently missing day), `degree` (the feast's
-- class/rank text, "" when none -- always rendered as its own line so
-- every cell stays vertically aligned), `commem` (the commemoration
-- name, "" when none, appended after `top` by the caller).
dayCellParts = (day, info) ->
    return top: tostring(day), degree: "", commem: "" unless info and info.name
    {
      top: "#{day} #{info.name}"
      degree: (info.degree and info.degree != "" and info.degree) or ""
      commem: (info.commem and info.commem != "" and info.commem) or ""
    }

-- Builds one full-weeks grid of day cells for the month being shown:
-- leading cells from the previous month (to fill the first week up to
-- dow_first) plus every day of the current month plus trailing cells
-- from the next month (to round the last week out to 7), so the caller
-- never has to render a blank/disabled filler cell -- every cell is a
-- real, tappable day. n_days: calendarium.daysInMonth's result for
-- (month, year). dow_first: date.dayOfWeek(1, month, year) (0=Sun).
-- Returns a flat array (always a multiple of 7 long) of
-- {day, month, year, current} where `current` is true only for cells
-- belonging to the month being shown.
calendarium.buildGrid = (year, month, n_days, dow_first) ->
    pmonth, pyear = calendarium.prevMonth month, year
    p_n_days = calendarium.daysInMonth pmonth, pyear
    nmonth, nyear = calendarium.nextMonth month, year

    cells = {}

    for i = 1, dow_first
        table.insert cells, { day: p_n_days - dow_first + i, month: pmonth, year: pyear, current: false }

    for day = 1, n_days
        table.insert cells, { day: day, month: month, year: year, current: true }

    remainder = #cells % 7
    if remainder > 0
        for day = 1, 7 - remainder
            table.insert cells, { day: day, month: nmonth, year: nyear, current: false }

    cells

-- Builds a 2-week (14-day) grid starting from a given Sunday. Returns a
-- flat array of {day, month, year, current} where `current` is true only
-- for days belonging to `ref_month`/`ref_year`.
calendarium.buildBiweeklyGrid = (start_day, start_month, start_year, ref_month, ref_year) ->
    cells = {}
    for offset = 0, 13
        d = start_day + offset
        m = start_month
        y = start_year
        while true
            dim = calendarium.daysInMonth m, y
            if d <= dim
                break
            d -= dim
            m += 1
            if m > 12
                m = 1
                y += 1
        table.insert cells, {
            day: d, month: m, year: y
            current: (m == ref_month and y == ref_year)
        }
    cells

-- Returns the Sunday 14 days before the given date.
calendarium.prevBiweekly = (day, month, year) ->
    d = day - 14
    m = month
    y = year
    while d <= 0
        m -= 1
        if m < 1
            m = 12
            y -= 1
        d += calendarium.daysInMonth m, y
    {day: d, month: m, year: y}

-- Returns the Sunday 14 days after the given date.
calendarium.nextBiweekly = (day, month, year) ->
    d = day + 14
    m = month
    y = year
    while d > calendarium.daysInMonth m, y
        d -= calendarium.daysInMonth m, y
        m += 1
        if m > 12
            m = 1
            y += 1
    {day: d, month: m, year: y}

-- Builds the plain-data layout for the calendar screen: a nav row
-- (prev/title/next), a weekday-label row, and the week rows (each 7
-- cells wide) for `cells` (as returned by buildGrid). day_infos is an
-- array parallel to `cells` of {name, degree, commem} or nil, one per
-- cell (including the leading/trailing other-month cells, which the
-- caller must also have resolved). on_pick(day, month, year)/on_prev!/
-- on_next!: plain callbacks -- this module doesn't touch UIManager
-- itself, so callers (plugin.moon) decide the actual widget/dialog
-- lifecycle. Each week-row cell is {day, month, year, top, degree,
-- commem, current, callback} (see dayCellParts above); `current` is
-- false for cells outside the month being shown, so the caller can
-- render those dimmed while keeping them tappable.
-- `on_hold(day, month, year)`, when given, gets the SAME date as the
-- short-press `on_pick` and is exposed as the cell's `hold_callback`;
-- plugin.moon turns it into a KOReader `Hold` gesture. Callers pass
-- nil when gabc is unavailable, so no cell changes behaviour.
calendarium.buildRows = (year, month, cells, day_infos, on_pick, on_prev, on_next, n_cols=7, on_hold=nil) ->
    nav = {
        prev: { text: "◄", callback: on_prev }
        title: { text: i18n.template("%1 %2", calendarium.MONTH_NAMES[month], year) }
        next: { text: "►", callback: on_next }
    }

    weekday_row = [{ text: wd } for wd in *calendarium.WEEKDAY_LABELS]

    -- Un callback par cellule, fermé sur SA date (et non sur la variable
    -- de boucle partagée) : l'appui long ouvre l'office de ce jour-là.
    holdFor = (cell) ->
        return nil unless on_hold
        -> on_hold cell.day, cell.month, cell.year

    if n_cols == 2
        week_columns = {}
        for col = 0, n_cols - 1
            column = {}
            for row = 0, 6
                idx = col * 7 + row + 1
                cell = cells[idx]
                parts = dayCellParts cell.day, day_infos[idx]
                table.insert column, {
                    day: cell.day, month: cell.month, year: cell.year
                    top: parts.top, degree: parts.degree, commem: parts.commem
                    current: cell.current
                    callback: -> on_pick cell.day, cell.month, cell.year
                    hold_callback: holdFor cell
                }
            table.insert week_columns, column
        :nav, :weekday_row, :week_columns, :n_cols
    else
        week_rows = {}
        row = {}
        for i, cell in ipairs cells
            parts = dayCellParts cell.day, day_infos[i]
            table.insert row, {
                day: cell.day, month: cell.month, year: cell.year
                top: parts.top, degree: parts.degree, commem: parts.commem
                current: cell.current
                callback: -> on_pick cell.day, cell.month, cell.year
                hold_callback: holdFor cell
            }
            if #row == 7
                table.insert week_rows, row
                row = {}

        :nav, :weekday_row, :week_rows

calendarium
