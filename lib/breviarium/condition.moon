-- Port of the `vero()` conditional-expression evaluator from
-- DivinumOfficium/SetupString.pl: the small boolean mini-language (Latin
-- "aut"/"et"/"nisi" = or/and/unless) used both to pick among same-named
-- [Section] (condition) blocks in an office file, and (later, for full text
-- assembly) to resolve @{...} directives inside running text.
--
-- Scope of this port: vero() itself, plus the two context-derived subjects
-- it depends on (get_tempus_id, get_dayname_for_condition). Not ported:
-- the surrounding stopword/scope machinery (parse_conditional,
-- conditional_regex) used only for resolving directives embedded in
-- running text — that belongs to the text-assembly sub-project.
--
-- ctx (a plain table) replaces Perl's implicit globals:
--   version, month, day, year, dayofweek, hora, missa (bool), missanumber,
--   commune, votive, winner, dayname (1-indexed: dayname[1] == Perl's
--   $dayname[0], dayname[2] == Perl's $dayname[1], etc.)

date = require "breviarium.date"
import trim, collapseSpaces from require "breviarium.fileutil"

condition = {}


vespOrComp = (hora) ->
    hora and (hora\find("Vespera") or hora\find("Completorium")) and true or false

-- get_tempus_id(): the liturgical "tempore" (season) name for @{tempore ...}
-- conditions, derived from dayname[1] (the season/week code, e.g. "Adv1").
condition.getTempusId = (ctx) ->
    -- Perl's own `local $_ = $dayname[0]` (SetupString.pl:170). This
    -- port threads the same value as `ctx.dayname0` nearly everywhere
    -- and only rarely builds a full `dayname` table, so fall back to it
    -- rather than returning "" -- which silently failed EVERY
    -- "(sed tempore ...)" condition in the data, e.g. the Cross hymn's
    -- own Passiontide stanza "Hoc Passiónis témpore" (Major Special.txt
    -- ~1357-1360), where the port kept the default "In hac triúmphi
    -- glória" (2026-03-21/22 Vespera &c.).
    code = (ctx.dayname and ctx.dayname[1]) or ctx.dayname0 or ""
    vc = vespOrComp ctx.hora
    version = ctx.version or ""

    return "Adventus" if code\match "^Adv"

    if code\match "^Nat"
        return (ctx.month == 1 and (ctx.day >= 6 or (ctx.day == 5 and vc))) and "Epiphaniæ" or "Nativitatis"

    if code\match "^Epi"
        return "Epiphaniæ" if ctx.month == 1 and ctx.day <= 13
        return "post Epiphaniam post partum" if ctx.month == 1 or (ctx.month == 2 and (ctx.day == 1 or (ctx.day == 2 and not vc)))
        return "post Epiphaniam" if ctx.month == 2
        return "post Pentecosten"

    n = code\match "^Quadp(%d)"
    if n and (tonumber(n) < 3 or ctx.dayofweek < 3)
        return (ctx.month == 1 or (ctx.month == 2 and (ctx.day == 1 or (ctx.day == 2 and not vc)))) and "Septuagesimæ post partum" or "Septuagesimæ"

    n = code\match "^Quad(%d)"
    return "Quadragesimæ" if n and tonumber(n) < 5
    return "Passionis" if code\match "^Quad"

    return "Octava Paschæ" if code\match "^Pasc0"

    n = code\match "^Pasc(%d)"
    if n and (tonumber(n) < 5 or (tonumber(n) == 5 and (ctx.dayofweek < 3 or (not vc and ctx.dayofweek == 3))))
        return "post Octavam Paschæ"

    -- Parenthèses obligatoires : sans elles MoonScript compile
    -- `code\match "^Pasc6%-5" or code\match "^Pasc6%-6"` en
    -- `code:match("^Pasc6%-5" or code:match(...))`, ne testant que le
    -- premier motif.
    return "post Octavam Ascensionis" if code\match("^Pasc6%-5") or code\match("^Pasc6%-6")

    n = code\match "^Pasc(%d)"
    return "Octava Ascensionis" if n and tonumber(n) < 7
    return "Octava Pentecostes" if code\match "^Pasc"

    return "Corpus Christi post Pentecosten" if code\match("^Pent01") and ctx.dayofweek == 4

    n = code\match "^Pent0(%d)"
    if n and not (version\find("1955", 1, true) or version\find("196", 1, true)) -- covers /19(?:55|6)/
        n = tonumber n
        cond1 = n == 1 and ctx.dayofweek > 4 and not (ctx.dayofweek == 6 and vc)
        cond2 = n == 2 and (ctx.dayofweek < 5 or (ctx.dayofweek == 6 and vc))
        return "Octava Corpus Christi post Pentecosten" if cond1 or cond2

    return "SSmi Cordis post Pentecosten" if code\match("^Pent02") and ctx.dayofweek == 5 and not version\find "1570"

    n = code\match "^Pent0(%d)"
    if n and version\find "Divino"
        n = tonumber n
        cond1 = n == 2 and ctx.dayofweek > 5 and not (ctx.dayofweek == 6 and vc)
        cond2 = n == 3 and (ctx.dayofweek < 6 or (ctx.dayofweek == 6 and vc))
        return "Octava SSmi Cordis post Pentecosten" if cond1 or cond2

    "post Pentecosten"

-- get_dayname_for_condition(): the special day-name subject for @{die ...}
-- conditions.
condition.getDaynameForCondition = (ctx) ->
    vc = vespOrComp ctx.hora
    winner = ctx.winner or ""
    return "Epiphaniæ" if ctx.month == 1 and (ctx.day == 6 or (ctx.day == 5 and vc))
    return "Baptismatis Domini" if ctx.month == 1 and (ctx.day == 13 or (ctx.day == 12 and vc))
    return "in Cœna Domini" if winner\find "Quad6%-4"
    return "in Parasceve" if winner\find "Quad6%-5"
    return "Sabbato Sancto" if winner\find "Quad6%-6"
    if ctx.month == 11
        return "Omnium Defunctorum" if ctx.day == 2
        return "Omnium Defunctorum" if ctx.day == 3 and ctx.dayofweek == 1
        return "Omnium Defunctorum" if ctx.day == 1 and date.dayOfWeek(11, 1, ctx.year) != 6 and vc
        return "Malachiae" if ctx.day == 3
        return "Caroli" if ctx.day == 4
    return "Nicolai" if ctx.month == 12 and ctx.day == 6
    return "Nat28" if ctx.month == 12 and ctx.day == 28
    return "Nat29" if ctx.month == 12 and ctx.day == 29
    d1 = ctx.dayname and ctx.dayname[2]
    d2 = ctx.dayname and ctx.dayname[3]
    return "doctorum" if (d1 and d1\lower!\find "doctor") or (d2 and d2\lower!\find "doctor")
    ""

lowerFind = (value, needle) -> value and value\lower!\find(needle, 1, true) and true or false

SUBJECTS = {
    rubricis: (ctx) -> ctx.version
    rubrica: (ctx) -> ctx.version
    tempore: (ctx) -> condition.getTempusId ctx
    missa: (ctx) -> ctx.missanumber
    communi: (ctx) -> ctx.version
    die: (ctx) -> condition.getDaynameForCondition ctx
    feria: (ctx) -> (ctx.dayofweek or 0) + 1
    commune: (ctx) -> ctx.commune
    votiva: (ctx) -> ctx.votive
    officio: (ctx) -> ctx.dayname and ctx.dayname[2]
    ad: (ctx) -> ctx.missa and "missam" or ctx.hora
    mense: (ctx) -> ctx.month
    -- SetupString.pl:29 -- `anno` => leapyear ? 'bissextili' : 'communi'.
    -- Was missing entirely, so every "(anno communi ...)" / "(anno
    -- bissextili ...)" directive in the corpus silently evaluated false.
    -- The only such directives are the Martyrologium's 02-23/02-24 leap-day
    -- entries (Martyrologium/02-24.txt: "(anno communi omittitur)" on
    -- "@:Bissextili"), where the wrong answer prints the leap-day rubric
    -- "24 aut 25 in anno Bissextili" in every common year.
    anno: (ctx) -> (ctx.year and date.leapyear(ctx.year)) and "bissextili" or "communi"
}

-- The upstream regex for 'summorum pontificum' is `194[2-9]]|195[45]|196` —
-- note the stray extra `]` after the first alternative's character class,
-- an apparent upstream typo that makes that branch never match a real
-- version string (no version contains a literal ']'). Ported as-is.
summorumPontificum = (value) ->
    return true if value\find "194[2-9]%]"
    return true if value\find("1954") or value\find("1955")
    return true if value\find "196"
    false

PREDICATES = {
    tridentina: (value) -> value\find("Trident") and true or false
    monastica: (value) -> value\find("Monastic") and true or false
    innovata: (value) -> lowerFind(value, "2020 usa") or lowerFind(value, "newcal")
    innovatis: (value) -> lowerFind(value, "2020 usa") or lowerFind(value, "newcal")
    paschali: (value) -> lowerFind(value, "pasch") or lowerFind(value, "ascensionis") or lowerFind(value, "octava pentecostes")
    ["post septuagesimam"]: (value) -> lowerFind(value, "septua") or lowerFind(value, "quadra") or lowerFind(value, "passio")
    prima: (value) -> tonumber(value) == 1
    secunda: (value) -> tonumber(value) == 2
    tertia: (value) -> tonumber(value) == 3
    longior: (value) -> tonumber(value) == 1
    brevior: (value) -> tonumber(value) == 2
    ["summorum pontificum"]: (value) -> summorumPontificum tostring(value)
    feriali: (value) -> lowerFind(value, "feria") or lowerFind(value, "vigilia")
}

-- Splits str at every whole-word occurrence of any of `words`, returning a
-- flat list alternating text segments and the matched separator word(s) —
-- Perl's `split /\b(w1|w2)\b/` (capturing split keeps the separators).
splitOnWords = (str, words) ->
    result = {}
    pos = 1
    len = #str
    while true
        best_start, best_end, best_word = nil, nil, nil
        for w in *words
            search_from = pos
            while true
                s, e = str\find w, search_from, true
                break unless s
                before_ok = s == 1 or not str\sub(s - 1, s - 1)\match "%a"
                after_ok = e == len or not str\sub(e + 1, e + 1)\match "%a"
                if before_ok and after_ok
                    if not best_start or s < best_start
                        best_start, best_end, best_word = s, e, w
                    break
                search_from = s + 1
        unless best_start
            table.insert result, str\sub pos
            break
        table.insert result, str\sub pos, best_start - 1
        table.insert result, best_word
        pos = best_end + 1
    result

-- One subject/predicate clause, e.g. "rubrica tridentina" or "196" (bare
-- predicate, subject defaults to "tempore").
evaluateClause = (text, ctx) ->
    text = collapseSpaces trim text
    return true if text == ""

    space = text\find " "
    subject, predicate = nil, nil
    if space
        subject, predicate = text\sub(1, space - 1), text\sub(space + 1)
    else
        subject, predicate = nil, text

    if subject and not SUBJECTS[subject\lower!]
        predicate = subject .. " " .. predicate
        subject = nil
    subject or= "tempore"

    subject_fn = SUBJECTS[subject\lower!]
    return false unless subject_fn

    predicate_fn = PREDICATES[predicate\lower!]
    unless predicate_fn
        needle = (predicate or "")\lower!
        predicate_fn = (value) -> needle == "" or lowerFind tostring(value), needle

    value = subject_fn ctx
    predicate_fn(value) and true or false

-- vero($condition): true/false for a condition string like
-- "rubrica tridentina et feria prima aut rubrica 196".
condition.vero = (cond, ctx) ->
    cond = collapseSpaces trim (cond or "")
    return true if cond == ""

    for aut_clause in *splitOnWords cond, { "aut" }
        continue if aut_clause == "aut"

        negation = false
        ok = true
        for part in *splitOnWords aut_clause, { "et", "nisi" }
            if part == "nisi"
                negation = true
                continue
            continue if part == "et"

            result = evaluateClause part, ctx
            unless result != negation
                ok = false
                break
        return true if ok
    false

condition
