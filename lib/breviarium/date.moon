-- Faithful port of DivinumOfficium/Date.pm (Gregorian calendar arithmetic and
-- the liturgical week-name computation). Pure functions, no I/O, no globals —
-- ported as-is from Perl rather than redesigned, so it can be checked line by
-- line against the original.

floor = math.floor

date = {}

MONTHSUP = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }

date.leapyear = (year) ->
    (year % 4 == 0) and (year % 100 != 0 or year % 400 == 0)

-- Day number within the year (1-based), Perl's date_to_ydays.
date.dateToYdays = (day, month, year) ->
    leap_bonus = (month > 2) and (date.leapyear(year) and 1 or 0) or 0
    MONTHSUP[month] + day + leap_bonus

date.ydaysToDate = (days, year) ->
    months = { 0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    months[3] += 1 if date.leapyear year

    month = 1
    day = days
    while day > months[month + 1] and month < 13
        day -= months[month + 1]
        month += 1
    day, month, year

date.dayOfWeek = (day, month, year) ->
    (year * 365 + floor((year - 1) / 4) - floor((year - 1) / 100) +
        floor((year - 1) / 400) - 1 + date.dateToYdays(day, month, year)) % 7

-- Easter Sunday (Gregorian), the algorithm from CPAN's Date::Easter, as used
-- upstream. Returns day, month, year.
date.getEaster = (year) ->
    g = year % 19
    c = floor year / 100
    h = (c - floor(c / 4) - floor((8 * c + 13) / 25) + 19 * g + 15) % 30
    i = h - floor(h / 28) * (1 - floor(h / 28) * floor(29 / (h + 1)) * floor((21 - g) / 11))
    j = (year + floor(year / 4) + i + 2 - c + floor(c / 4)) % 7
    l = i - j
    month = 3 + floor((l + 40) / 44)
    day = l + 28 - (31 * floor(month / 4))
    day, month, year

-- First Sunday of Advent (as a year-day number).
date.getAdvent = (year) ->
    christmas = date.dateToYdays 25, 12, year
    christmas_dow = date.dayOfWeek(25, 12, year)
    christmas_dow = 7 if christmas_dow == 0
    christmas - christmas_dow - 21

-- The liturgical week/season name (e.g. "Adv1", "Quad3", "Pasc2", "Pent05",
-- "Epi3"), matching the Tempora/ file-name prefixes. tomorrow: compute for
-- the following day (used for First Vespers lookups). missa: Mass calendar
-- naming differs from the Office's for the late Sundays after Pentecost.
date.getWeek = (day, month, year, tomorrow, missa) ->
    t = date.dateToYdays day, month, year
    t += 1 if tomorrow
    tDay = tomorrow and (day + 1) or day

    advent1 = date.getAdvent year
    christmas = date.dateToYdays 25, 12, year

    if t >= advent1
        if t < christmas
            n = 1 + floor((t - advent1) / 7)
            return "Adv#{n}" if month == 11 or day < 25
        return "Nat#{tDay}"

    ordtime = 6 + 7 - date.dayOfWeek(6, 1, year)

    if month == 1 and t < ordtime
        return string.format "Nat%02d", tDay

    easter = date.dateToYdays date.getEaster year

    if t < easter - 63
        n = floor((t - ordtime) / 7) + 1
        return "Epi#{n}"
    return "Quadp1" if t < easter - 56
    return "Quadp2" if t < easter - 49
    return "Quadp3" if t < easter - 42

    if t < easter
        n = 1 + floor((t - (easter - 42)) / 7)
        return "Quad#{n}"

    if t < easter + 56
        n = floor (t - easter) / 7
        return "Pasc#{n}"

    n = floor (t - (easter + 49)) / 7
    return string.format "Pent%02d", n if n < 23

    wdist = floor (advent1 - t + 6) / 7
    return "Pent24" if wdist < 2
    return "Pent23" if n == 23

    if missa
        string.format "PentEpi%d", 8 - wdist
    else
        string.format "Epi%d", 8 - wdist

-- "mm-dd" key used to look up the Sancti folder, with the Gregorian leap day
-- (24 Feb) folded so subsequent February dates keep their usual office.
date.getSday = (month, day, year) ->
    if date.leapyear(year) and month == 2
        if day == 24
            day = 29
        elseif day > 24
            day -= 1
    string.format "%02d-%02d", month, day

-- Ports Date.pm's monthday() (~168-223): the "MMW-D" key (month, week,
-- weekday) used for the late-year Sundays (Epiphany-numbered from August,
-- post-Pentecost numbered by month from October) whose text is looked up
-- by calendar month/week rather than by count from Easter/Pentecost --
-- officestring()'s "monthday merge" that folds this file's sections (Rank
-- excluded) into the winner's own. "" means the date doesn't fall in one
-- of these month-numbered Sundays' week at all (before August, or past
-- Advent).
date.monthday = (day, month, year, modernstyle, tomorrow) ->
    return "" if month < 7

    leap = date.leapyear(year) and 1 or 0
    dayOfYear = date.dateToYdays day, month, year
    dayOfYear += 1 if tomorrow

    litMonth = 0
    firstSundayOfMonth = {}
    for m = 8, 12
        firstOfMonth = MONTHSUP[m] + 1 + leap
        dow = date.dayOfWeek 1, m, year
        fs = firstOfMonth - dow
        fs += 7 if dow >= 4 or (dow != 0 and modernstyle)
        firstSundayOfMonth[m] = fs
        if dayOfYear >= fs
            litMonth = m
        else
            break
    return "" if litMonth == 0

    advent = nil
    if litMonth > 10
        advent = date.getAdvent year
        return "" if dayOfYear >= advent

    week = floor (dayOfYear - firstSundayOfMonth[litMonth]) / 7

    -- 1960 rubrics: October's 3rd week vanishes when its Sunday would
    -- otherwise fall on the 18th-21st (first Sunday of October on the
    -- 4th-7th).
    if litMonth == 10 and modernstyle and week >= 2
        octFirstSundayDay, _m, _y = date.ydaysToDate firstSundayOfMonth[10], year
        week += 1 if octFirstSundayDay >= 4

    -- November's 2nd week vanishes most years (always under the 1960
    -- rubrics): counted backwards from Advent instead of forwards.
    if litMonth == 11 and (week > 0 or modernstyle)
        week = 4 - floor((advent - dayOfYear - 1) / 7)
        week = 0 if modernstyle and week == 1

    dow = date.dayOfWeek day, month, year
    dow = (dow + 1) % 7 if tomorrow

    string.format "%02d%d-%d", litMonth, week + 1, dow

date.nextDay = (month, day, year) ->
    time = date.dateToYdays(day, month, year) + 1
    if time > 365 and (not date.leapyear(year) or time == 367)
        date.getSday 1, 1, year + 1
    else
        d, m, y = date.ydaysToDate time, year
        date.getSday m, d, y

date
