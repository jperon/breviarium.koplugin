-- Recomputes the annual Transfer table (the "translations" of impeded
-- feasts) from the rubrics and the calendar, instead of reading
-- Tabulae/Transfer/<letter>.txt and <Easter MDD>.txt.
--
-- Port of web/cgi-bin/admin/createTransferTables.pl (see
-- docs/agents/translations.md for the algorithm and its quirks), limited to
-- the office side and driven by the port's own precedence engine:
-- occurrence.winnerForDay() supplies the day's winner/rank, exactly as the
-- Perl script's precedence() -> occurrence() does.  The script itself is only a
-- validator/updater for the existing tables: it computes the same queue
-- algorithm but drops any line already present in the table it reads.  Here
-- the annual Transfer tables are suppressed (directorium.ignore_transfers),
-- so the result is the table the script would *produce* from scratch.
--
-- Scope: the annual, Easter-dependent translations only (Annunciation,
-- S. Joseph, Ss. Peter and Paul, the Nativity of St John the Baptist, the
-- Precious Blood, St Joseph the Worker, ...).  Permanent table entries
-- (Christ the King on the last Sunday of October, the Christmas-octave
-- Sundays, suppressed days such as 06-23=X/X, dirge/Hy lines, ...) are NOT
-- translations and are not produced here; see translations.md for the
-- exhaustive list of 1960 entries that the table carries but this module
-- deliberately does not.

date = require "breviarium.date"
directorium = require "breviarium.directorium"
office = require "breviarium.office"
occurrence = require "breviarium.occurrence"

transfers = {}

LETTERS = { "a", "b", "c", "d", "e", "f", "g" }

-- createTransferTables.pl's two rank thresholds, as a function of version.
rankLimits = (version) ->
    lower = version\lower!
    if lower\find("1570", 1, true) or lower\find("1617", 1, true)
        2.2, 2.2
    elseif lower\find("1888", 1, true) or lower\find("1906", 1, true)
        4, 2.2
    elseif lower\find("196", 1, true)
        6, 5
    else
        5, 5

-- The version's Sunday letter and Easter key (MDD), exactly the formula
-- load_transfers() uses to pick the two table files.
yearKey = (year) ->
    easter_day, easter_month = date.getEaster year
    easter_num = easter_month * 100 + easter_day
    letter = (easter_num - 319 + (easter_month == 4 and 1 or 0)) % 7
    letter, easter_num

-- Perl's `$kalentry =~ s/Tempora\///r` followed by prepending the version's
-- Tempora folder (a no-op for the Roman version, "TemporaM/" for monastic).
prefixTemporaEntry = (entry, version) ->
    rest = entry\gsub("Tempora/", "", 1)
    office.subdirname("Tempora", version) .. rest

-- The kalendar entries of a day, before the first one is resolved as the
-- day's Sanctoral office: split on "~", and apply createTransferTables.pl's
-- Tempora-only path fix-up.  Deliberately not occurrence.addSanctiPrefix:
-- the Perl script prefixes the first entry with "Sancti/" even when it
-- already carries a "Tempora/" prefix (checklatinfile then fails, which is
-- why such a day cannot stash a saint).
kalendarEntries = (raw, version) ->
    entries = {}
    for entry in raw\gmatch "[^~]+"
        -- "XXXXX" is the Kalendaria's suppressed-day placeholder (e.g.
        -- 03-20 in the 1906 base, 06-23/08-14 for 1960).  The Perl script
        -- would append it as a "~XXXXX" commemoration; the real tables
        -- never do, so drop it outright.
        continue if entry == "XXXXX"
        if entry\lower!\find("tempora", 1, true)
            entry = prefixTemporaEntry entry, version
        table.insert entries, entry
    entries

-- `$kalFile =~ s/SanctiM?\///` (first occurrence, wherever it is; all real
-- paths begin with it).
bareSancti = (path) -> path\gsub("SanctiM?/", "", 1)

-- `$kalRank[0] !~ /Dominica|Sabbato|in(?:.*)Octava/i`
excludedRankName = (name) ->
    lower = (name or "")\lower!
    return true if lower\find("dominica", 1, true)
    return true if lower\find("sabbato", 1, true)
    pos = lower\find "in"
    pos != nil and lower\find("octava", pos, true) != nil

-- The Perl script's `::<letter>` filter on a Tempora/Generale entry (only
-- relevant to Jan/Feb; no current General table line uses it, but the port
-- keeps it faithful).  Returns the possibly-cleared value.
filterBySundayLetter = (value, sday, year) ->
    s, e, litdom = value\find "::([a-g])"
    return value unless s
    value = value\sub(1, s - 1) .. value\sub(e + 1)

    letter, _ = yearKey year
    early = sday\match("^01") or sday\match("^02%-[01]") or sday\match("^02%-2[01239]")
    letter_index = if date.leapyear(year) and early
        (letter + 1) % 7
    else
        letter
    if litdom\find(LETTERS[letter_index + 1], 1, true)
        value
    else
        ""

-- Trident-only clause of the transfer branch ("Feria ... infra Octavam
-- Corporis" winner while a I/II class feast waits).  Unreachable for 1960,
-- but kept so the port of the algorithm is complete.
tridentInfraOctavam = (winner) ->
    lower = (winner.wrank0 or "")\lower!
    feria = lower\find("feria", 1, true) or lower\find("sabbato", 1, true)
    feria != nil and lower\find("infra octavam corporis", feria, true) != nil

computeYear = (latin, version, year) ->
    ranklimit, ranklimit2 = rankLimits version
    is_trident = version\lower!\find("trident", 1, true) != nil
    -- The I-class commemoration restriction is a 1960-Codex rule; older
    -- versions keep the generator's unconditional `~saint` (the Tridentine
    -- engine has its own conditional at horascommon.pl:570-575).
    is_1960 = version\lower!\find("1960", 1, true) != nil

    -- The five rank-class queues, highest first (createTransferTables.pl's
    -- @dpx1/@dpx2/@dxm/@dpx/@sdx).
    queues = { dpx1: {}, dpx2: {}, dxm: {}, dpx: {}, sdx: {} }
    queueOrder = { "dpx1", "dpx2", "dxm", "dpx", "sdx" }
    -- Numeric rank of each stashed feast, by bare path.  The queues hold bare
    -- paths (the original loses the rank when it filehandles them); the 1960
    -- commemoration rule below needs the arriving feast's class.
    queuedRanks = {}

    lines = {}
    table_ = {}
    record = (key, value) ->
        line = key .. "=" .. value
        table.insert lines, line
        table_[key] = value

    last = date.leapyear(year) and 366 or 365
    for cday = 1, last
        day, month, _ = date.ydaysToDate cday, year
        sday = date.getSday month, day, year
        weekname = date.getWeek day, month, year, false, false
        dayofweek = date.dayOfWeek day, month, year
        ctx = { :version, :day, :month, :year, :dayofweek, hora: "", missa: false, dayname: { weekname, "", "" } }

        -- createTransferTables.pl: $transfertemp comes from the Tempora
        -- (permanent/whole-year) table first, else from the Kalendarium.
        transfertemp = directorium.getFromDirectorium "tempora", version, sday
        transfertemp = transfertemp\gsub(";;.*", "")
        transfertemp = filterBySundayLetter transfertemp, sday, year
        raw = transfertemp != "" and transfertemp or directorium.getFromDirectorium("kalendar", version, sday)

        commemoentries = kalendarEntries raw, version
        kal_full = office.subdirname("Sancti", version) .. (table.remove(commemoentries, 1) or "")
        kalsname, kalRank = occurrence.readSanctoralRank latin, kal_full, ctx
        kal_rank_num = kalRank and tonumber(kalRank[3]) or 0
        kal_rank_name = kalRank and kalRank[1] or ""
        kal_bare = bareSancti kal_full

        -- Optimization, not a behaviour change: when no feast is waiting
        -- and the day's own Sancti office is below the stashing threshold,
        -- this day can neither stash nor receive anything, so the winner is
        -- irrelevant (the Perl script computes it anyway, but only reads it
        -- in the two branches below).  High-rank feasts are rare, so this
        -- keeps the comparison tool from running occurrence() 365 times/year.
        pending = false
        for name in *queueOrder
            pending = true if #queues[name] > 0
        continue unless pending or kal_rank_num >= ranklimit

        winner = occurrence.winnerForDay latin, version, day, month, year, ""
        error "no winner for #{year}-#{month}-#{day}" unless winner
        winner_path = winner.winner or ""
        winner_rank = winner.rank or 0

        if winner_path != (kalsname or "") and kal_rank_num >= ranklimit and not excludedRankName(kal_rank_name)
            -- The day's own saint is impeded: stash it, by class.
            queuedRanks[kal_bare] = kal_rank_num
            if kal_rank_num >= 6 or kal_bare == "03-25"
                if kal_bare == "03-25"
                    table.insert queues.dpx1, 1, kal_bare
                else
                    table.insert queues.dpx1, kal_bare
            elseif kal_rank_num >= 5
                table.insert queues.dpx2, kal_bare
            elseif kal_rank_num >= 4 and not version\lower!\find("1570", 1, true)
                table.insert queues.dxm, kal_bare
            elseif kal_rank_num >= 3
                table.insert queues.dpx, kal_bare
            else
                table.insert queues.sdx, kal_bare

            -- Keep the day's remaining commemorations, if any.
            record sday, table.concat(commemoentries, "~") if #commemoentries > 0
        elseif winner_rank < ranklimit2 or ((is_trident and tridentInfraOctavam(winner)) and (#queues.dpx1 > 0 or #queues.dpx2 > 0))
            -- A low-ranking day receives the highest-class stashed feast.
            transfer = nil
            for name in *queueOrder
                if #queues[name] > 0
                    transfer = table.remove queues[name], 1
                    break

            if transfer
                value = transfer
                -- Codex Rubricarum 1960, nn. 108-111: an office of I class
                -- admits only privileged commemorations.  The impeded day's
                -- own saint is never one when it ranks below I class, so it is
                -- not commemorated.  createTransferTables.pl appends it
                -- unconditionally, which is exactly why its output disagrees
                -- with the (rubrically correct) tables in six configurations
                -- (04-02=03-19, 04-02=03-25, 04-04=03-19, 05-02=05-01r,
                -- 06-25=06-24, 06-30=06-29: all I class transfers).
                transfer_rank = queuedRanks[transfer] or 0
                if kal_bare != "" and not (is_1960 and transfer_rank >= 6 and kal_rank_num < 6)
                    value ..= "~" .. kal_bare
                if #commemoentries > 0
                    value ..= "~" .. table.concat(commemoentries, "~")
                record sday, value
        else
            -- The day's winner may be the stashed feast itself: drop it from
            -- the first non-empty queue only, as the original does.
            for name in *queueOrder
                if #queues[name] > 0
                    if winner_path\find(queues[name][1], 1, true)
                        table.remove queues[name], 1
                    break

    { :lines, table: table_ }

-- Recomputes one year's annual translations.
--
-- latin: a store.moon store rooted at .../horas/Latin.
-- version: e.g. "Rubrics 1960 - 1960".
-- year: Gregorian year.
--
-- The Tabulae store must already have been set with directorium.setStore.
-- Returns { lines: { "MM-DD=...", ... }, table: { ["MM-DD"] = "..." } }.
-- `lines` is in day order and keeps duplicate keys (a later day can override
-- an earlier one, as in the real table files).
transfers.computeYear = (latin, version, year) ->
    previous = directorium.ignore_transfers
    directorium.ignore_transfers = true
    ok, result = pcall computeYear, latin, version, year
    directorium.ignore_transfers = previous
    error result unless ok
    result

transfers
