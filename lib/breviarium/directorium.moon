-- Port of DivinumOfficium/Directorium.pm: the version/kalendar/tempora/
-- transfer lookup tables that occurrence() (horascommon.pl) consults to know
-- which Sancti office is assigned to a given day, and which transfer (if
-- any) applies to it.
--
-- Covers all four get_from_directorium subjects: 'kalendar', 'tempora'
-- (whole-year files, no filtering needed) and 'transfer'/'stransfer'
-- (annual tables keyed by the date of Easter and the Sunday letter, with
-- Perl's leap-year regex filtering of load_transfer_file); and transfered().
-- Also covers hymnmerge() and dirge(). hymnshift() ended up ported as
-- occurrence.hymnShift in occurrence.moon instead of here — it's a
-- precedence-adjacent rule (hymn-transfer-date lookup), not a raw table
-- lookup like the rest of this module.

date = require "breviarium.date"
import splitAll, splitTwo, splitFirst from require "breviarium.fileutil"

directorium = {}

directorium.tabulae = nil
directorium.data = nil
directorium.latin = nil
directorium.kalendar_cache = {}
directorium.tempora_cache = {}
directorium.transfer_cache = {}
directorium.computed_transfer_cache = {}

-- Set by transfers.moon while it recomputes the annual translation table:
-- precedence() must then behave as if no Transfer/Stransfer entry existed
-- (otherwise the computation would merely re-validate the very table it is
-- meant to replace). Not for general use; single-threaded Lua, and callers
-- restore the previous value after their loop.
directorium.ignore_transfers = false

-- When true (the default), the annual translation table used by the renderer
-- for the 1960 rubrics is the one recomputed by transfers.computeYear instead
-- of the committed Transfer table: the calculation is what the rubrics say,
-- whereas the tables carry manual corrections and a few omissions (see
-- docs/agents/translations.md).  Permanent table entries (Christmas octave,
-- Christ the King, dirge/Hy, suppressed days...) are still read from the
-- tables and are never produced by the calculation.  Set to false to compare
-- against the old table-driven rendering (the spec does this for the raw
-- directorium lookups).
directorium.use_computed_transfers = true

-- store: a store.moon store rooted at the .../Tabulae directory.  latinStore
-- (optional) is the .../horas/Latin store needed to recompute the annual
-- translations; without it, the committed tables are used.
directorium.setStore = (store, latinStore) ->
    directorium.tabulae = store
    directorium.latin = latinStore
    directorium.data = nil
    directorium.kalendar_cache = {}
    directorium.tempora_cache = {}
    directorium.transfer_cache = {}
    directorium.computed_transfer_cache = {}

-- True for the Roman 1960 rule set only: other rites/calendars may share the
-- "1960" transfer tag (e.g. Ordo Praedicatorum - 1962) or use a different
-- calendar (Newcal), and must keep their own tables.  loadData() must have
-- run (loadTransfer calls it first).
is1960TransferVersion = (version) ->
    entry = directorium.data and directorium.data[version]
    entry != nil and entry.transfer == "1960" and version\match("^Rubrics 1960") != nil

-- The annual translations recomputed for (version, year), memoized: rendering
-- one year must compute it once, however many lookups it makes.
computedTransferTable = (version, year) ->
    return nil unless directorium.latin
    key = version .. ":" .. tostring year
    cached = directorium.computed_transfer_cache[key]
    return cached if cached
    transfers = require "breviarium.transfers"
    result = transfers.computeYear directorium.latin, version, year
    directorium.computed_transfer_cache[key] = result.table
    result.table

-- Mirrors `split(/\s*;;\s*/, $line)`, taking only the first split point
-- (transfer-table lines carry at most one ";;").
splitSemi = (line) ->
    s, e = line\find "%s*;;%s*"
    return line, nil unless s
    line\sub(1, s - 1), line\sub(e + 1)

loadData = ->
    return if directorium.data
    lines = directorium.tabulae\read "data.txt"
    error "Can't open Tabulae/data.txt" if #lines == 0
    table.remove lines, 1

    directorium.data = {}
    for line in *lines
        fields = splitAll line, ","
        version = fields[1]
        continue unless version
        directorium.data[version] = {
            kalendar: fields[2]
            transfer: fields[3]
            stransfer: fields[4]
            base: fields[5]
            tbase: fields[6]
        }

loadKalendar = (version) ->
    loadData!
    entry = directorium.data[version]
    error "Can't load kalendar for unknown version #{version}" unless entry
    filename = "Kalendaria/" .. entry.kalendar .. ".txt"
    lines = directorium.tabulae\read filename
    error "Can't open kalendar #{filename} for version #{version}" if #lines == 0

    table_ = {}
    for line in *lines
        continue unless line\find "="
        day, file = splitTwo line, "="
        table_[day] = file
    directorium.kalendar_cache[version] = table_

-- Ports Perl's $regexp ("Jan + Feb 23", alt4 = false) and $regexp2 ("Feb 24 -
-- Dec" exclusion test, alt4 = true) from horascommon... no, from
-- Directorium.pm's load_transfer_file: ^(?:Hy|seant)?(?:01|02-[01]|
-- 02-2[01239]|[.*=(...) when alt4]|dirge1). Tried once per optional prefix.
matchesTransferRegexp = (line, alt4) ->
    for prefix in *{ "", "Hy", "seant" }
        rest = line
        if prefix != ""
            continue unless line\sub(1, #prefix) == prefix
            rest = line\sub(#prefix + 1)
        return true if rest\match "^01"
        return true if rest\match "^02%-0"
        return true if rest\match "^02%-1"
        return true if rest\match "^02%-2[01239]"
        return true if rest\match "^dirge1"
        if alt4
            return true if rest\find "=01"
            return true if rest\find "=02%-0"
            return true if rest\find "=02%-1"
            return true if rest\find "=02%-2[0123]"
    false

-- filter: 0 = whole file, 1 = "Feb 24 - Dec" (exclude regexp2 matches),
-- 2 = "Jan + Feb 23" (keep only regexp matches).
loadTransferFile = (name, filter, type_) ->
    lines = directorium.tabulae\read type_ .. "/" .. name .. ".txt"
    return lines if filter == 0
    result = {}
    for line in *lines
        keep = if filter == 2
            matchesTransferRegexp line, false
        else
            not matchesTransferRegexp line, true
        table.insert result, line if keep
    result

-- load_tempora($version) (Directorium.pm ~101-126): NOT keyed by a
-- per-version filename (there is no "Tempora/1960.txt" upstream — only a
-- non-standard leftover file happened to exist under that name in one
-- local checkout used to develop this port, which masked this bug during
-- earlier manual verification). The real table always lives in
-- "Tempora/Generale.txt" (the default dioecesis), one whole-file read, with
-- each line's own ";;"-tagged version list filtered against the version's
-- `transfer` tag (exactly like loadTransfer's tag_pattern matching below) --
-- e.g. "Tempora/Pent03-0=Tempora/Pent03-0r;;1960 Newcal" only applies for
-- versions whose `transfer` field matches "1960"/"Newcal".
loadTempora = (version) ->
    loadData!
    entry = directorium.data[version]
    error "Can't load tempora for unknown version #{version}" unless entry
    tag_pattern = entry.transfer
    lines = loadTransferFile "Generale", 0, "Tempora"

    table_ = {}
    for line in *lines
        continue unless line\find "="
        line_part, ver_part = splitSemi line
        applies = (not ver_part) or ver_part == "" or (tag_pattern and ver_part\find(tag_pattern, 1, true))
        if applies
            key, val = splitTwo line_part, "="
            table_[key] = val if val
    directorium.tempora_cache[version] = table_

LETTERS = { "a", "b", "c", "d", "e", "f", "g" }

loadTransfer = (version, year, type_) ->
    return {} if directorium.ignore_transfers
    loadData!
    entry = directorium.data[version]
    error "Can't load #{type_\lower!} for unknown version #{version}" unless entry

    computed = type_ == "Transfer" and directorium.use_computed_transfers and directorium.latin != nil and is1960TransferVersion(version)
    cache_key = type_\lower! .. ":" .. version .. ":" .. tostring(year) .. (computed and ":computed" or "")
    return directorium.transfer_cache[cache_key] if directorium.transfer_cache[cache_key]

    is_leap = date.leapyear year
    easter_day, easter_month = date.getEaster year
    easter_num = easter_month * 100 + easter_day
    letter = (easter_num - 319 + (easter_month == 4 and 1 or 0)) % 7

    lines = {}
    filter = is_leap and 1 or 0
    for l in *loadTransferFile LETTERS[letter + 1], filter, type_
        table.insert lines, l
    for l in *loadTransferFile tostring(easter_num), filter, type_
        table.insert lines, l

    if is_leap
        easter_num += 1
        easter_num = 401 if easter_num == 332
        alt_letter = LETTERS[((letter + 1) % 7) + 1]
        for l in *loadTransferFile alt_letter, 2, type_
            table.insert lines, l
        for l in *loadTransferFile tostring(easter_num), 2, type_
            table.insert lines, l

    tag_pattern = entry[type_\lower!]
    table_ = {}
    for line in *lines
        line_part, ver_part = splitSemi line
        applies = (not ver_part) or ver_part == "" or (tag_pattern and ver_part\find(tag_pattern, 1, true))
        if applies
            key, val = splitFirst line_part, "="
            table_[key] = val if val

    -- The recomputed annual translations override the table's (possibly stale
    -- or manually patched) lines, key by key; everything the calculation does
    -- not produce -- the permanent entries -- stays as read above.
    if computed
        computed_table = computedTransferTable version, year
        if computed_table
            for key, value in pairs computed_table
                table_[key] = value

    directorium.transfer_cache[cache_key] = table_
    table_

-- Annual translation table accessor for tooling/tests: the same map
-- getFromDirectorium consults (with the recomputed annual translations merged
-- in when directorium.use_computed_transfers is on), not a single key.
-- Includes the file headers under a "#" key and the dirge/Hy lines; callers
-- that only want translations must filter those out.  Set
-- directorium.use_computed_transfers = false to read the committed table
-- alone (the transfers comparison tool does).
directorium.transferTable = (version, year, type_="Transfer") ->
    loadTransfer version, year, type_

-- get_from_directorium(subject, version, key, year)
-- subject: 'kalendar' | 'tempora' | 'transfer' | 'stransfer'. year is
-- required for 'transfer'/'stransfer'. Returns the looked-up value, falling
-- back through the version's base ('kalendar') or tbase (others) chain, or
-- '' if nothing matches anywhere.
directorium.getFromDirectorium = (subject, version, key, year) ->
    loadData!
    table_ = nil
    if subject == "kalendar"
        loadKalendar version unless directorium.kalendar_cache[version]
        table_ = directorium.kalendar_cache[version]
    elseif subject == "tempora"
        loadTempora version unless directorium.tempora_cache[version]
        table_ = directorium.tempora_cache[version]
    elseif subject == "transfer"
        table_ = loadTransfer version, year, "Transfer"
    elseif subject == "stransfer"
        table_ = loadTransfer version, year, "Stransfer"
    else
        error "Unsupported directorium subject: #{subject}"

    value = table_[key]
    return value if value and value != ""

    entry = directorium.data[version]
    base_field = subject == "kalendar" and "base" or "tbase"
    base = entry and entry[base_field]
    return directorium.getFromDirectorium subject, base, key, year if base and base != ""
    ""

-- transfered($str, $year, $version): '' unless $str's office has been
-- transferred away to another day, in which case the day it moved to (a
-- Directorium key, e.g. "10-DUr"). $str is a Sancti/Tempora path like
-- "Sancti/03-19" (a "Sancti(M|Cist|OP)?/" prefix is stripped first, mirroring
-- the original — it's Tempora offices that get looked up here).
SANCTI_PREFIXES = { "SanctiCist/", "SanctiOP/", "SanctiM/", "Sancti/" }

endsWithV = (val) ->
    trimmed = val\gsub "%s+$", ""
    trimmed != "" and trimmed\lower!\sub(-1) == "v"

directorium.transfered = (str, year, version) ->
    return "" if directorium.ignore_transfers
    for prefix in *SANCTI_PREFIXES
        if str\sub(1, #prefix) == prefix
            str = str\sub(#prefix + 1)
            break
    return "" if str == ""

    transfer_table = loadTransfer version, year, "Transfer"

    loadTempora version unless directorium.tempora_cache[version]
    tempora_table = directorium.tempora_cache[version]

    lower_str = str\lower!

    for key, val in pairs transfer_table
        continue unless val and val != ""
        lower_key = key\lower!
        continue if lower_key\find("dirge", 1, true) or lower_key\find("hy", 1, true)
        lower_val = val\lower!
        continue if lower_val\find("tempora", 1, true) and not lower_val\find("epi1-0", 1, true)
        val_starts_with_key = val\sub(1, #key) == key
        matches = lower_str\find(lower_val, 1, true) or lower_val\find(lower_str, 1, true)
        return key if (not val_starts_with_key) and matches and not endsWithV(val)

    for key, val in pairs tempora_table
        continue if key\lower!\find("dirge", 1, true)
        continue unless val
        if val\lower!\find(lower_str, 1, true)
            tval = transfer_table[key]
            return key if tval and tval != "" and not endsWithV(tval)

    ""

-- hymnmerge($version, $day, $month, $year) (Directorium.pm ~237-241): true
-- if Matutinum's hymn should be merged with Vesperas (Rule XX.3).
directorium.hymnMerge = (day, month, year, version) ->
    sday = date.getSday month, day, year
    directorium.getFromDirectorium("transfer", version, "Hy#{sday}", year) == "1"

-- dirge($version, $hora, $day, $month, $year) (Directorium.pm ~218-232):
-- true if the day's office is superseded by a "Dirge" (Office of the Dead)
-- entry in the annual transfer table. hora must be "Laudes" or "Vespera"
-- (anything else returns false, as in Perl); Vespera looks at tomorrow's
-- sday, since Vespers of one day belongs liturgically to the next.
directorium.dirge = (hora, day, month, year, version) ->
    return false unless hora\lower!\find("laudes") or hora\lower!\find("vespera")
    sday = if hora\lower!\find "laudes"
        date.getSday month, day, year
    else
        date.nextDay month, day, year
    dirgeline = table.concat {
        directorium.getFromDirectorium("transfer", version, "dirge1", year)
        directorium.getFromDirectorium("transfer", version, "dirge2", year)
        directorium.getFromDirectorium("transfer", version, "dirge3", year)
    }, " "
    dirgeline\find(sday, 1, true) != nil

directorium
