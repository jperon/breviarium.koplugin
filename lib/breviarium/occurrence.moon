-- Partial port of occurrence() (horas/horascommon.pl). occurrence() itself
-- is ~715 lines mixing file I/O, Directorium lookups and this decision;
-- ported piecewise. This module currently has only the "sort out occurrence
-- between the sanctoral and temporal cycles" step (the block right before
-- occurrence() starts filling in $winner/$officename), taking the already
-- split Rank fields as input rather than reading/ranking files itself.

date = require "breviarium.date"
directorium = require "breviarium.directorium"
office = require "breviarium.office"
setupstring = require "breviarium.setupstring"
concurrence = require "breviarium.concurrence"
import rtrim, splitAll, splitFirst from require "breviarium.fileutil"

occurrence = {}

occurrence.psalm_counter = 0

containsAny = (lower_str, needles) ->
    for needle in *needles
        return true if lower_str\find(needle, 1, true)
    false

-- `str =~ /first.*second/i`: `first` occurs, then `second` occurs at or
-- after it (mirrors concurrence.moon's own copy of this idiom).
containsOrdered = (lower_str, first, second) ->
    pos = lower_str\find(first, 1, true)
    pos != nil and lower_str\find(second, pos, true) != nil

-- `$str =~ s/TemporaM?/TemporaM/` (first occurrence only): used when a
-- transfer/kalendar entry names a plain "Tempora" folder but the version is
-- monastic, which uses "TemporaM" instead.
monasticFixup = (str) ->
    s, e = str\find "TemporaM", 1, true
    return str\sub(1, s - 1) .. "TemporaM" .. str\sub(e + 1) if s
    s, e = str\find "Tempora", 1, true
    return str\sub(1, s - 1) .. "TemporaM" .. str\sub(e + 1) if s
    str

-- Adds a Sancti/ folder prefix (or fixes up a monastic Tempora one) to a
-- Directorium-returned transfer/kalendar entry, mirroring the repeated
-- "add path to Sancti folder if necessary" idiom in occurrence().
addSanctiPrefix = (entry, version) ->
    return entry unless entry and entry != ""
    if not entry\lower!\find("tempora", 1, true)
        office.subdirname("Sancti", version) .. entry
    elseif version\lower!\find "monastic"
        monasticFixup entry
    else
        entry

-- Ports the (non-"$tomorrow") "handle Temporal" + "handle Sanctoral"
-- file-resolution slices of occurrence() (horascommon.pl lines ~45-201):
-- given the day's weekname (date.getWeek's result), resolves which Tempora
-- file and which Sancti file (plus its co-occurring commemorations, still
-- Sancti-prefixed but otherwise unprocessed) apply once permanent and
-- annual transfers are taken into account. The two are resolved together,
-- in one function, because Perl's $transfer/@transfers state threads from
-- the Temporal resolution into the Sanctoral one.
--
-- latin: the .../Latin directory (to check for an existing "mm-ddv.txt"
-- vigil file, as occurrence() does directly with -e, not through
-- office.checkLatinFile's OCist/OSB fallback — vigils are Sancti-only).
--
-- Returns (tfile, sfile, commemoentries): tfile/sfile are resolved paths
-- (without ".txt"), "" meaning "transferred away entirely"; commemoentries
-- is the array of same-day Sancti commemorations (sfile itself already
-- shifted off).
occurrence.resolveFiles = (day, month, year, version, weekname, dayofweek, latin) ->
    sday = date.getSday month, day, year

    transfertemp = directorium.getFromDirectorium "tempora", version, sday
    transfertemp = addSanctiPrefix transfertemp, version

    transfers_raw = directorium.getFromDirectorium "transfer", version, sday, year
    transfers = [addSanctiPrefix(t, version) for t in transfers_raw\gmatch "[^~]+"]
    transfers = {} if transfers_raw == ""

    transfer = nil
    if transfers[1] and transfers[1]\sub(-1) == "v" and not latin\exists(transfers[1] .. ".txt")
        -- Transferred vigil with no "mm-ddv" file of its own: occurrence()
        -- would set $transfervigil here (Sancti-side handling). NOT
        -- ported: checked against the real 1960/1962 Transfer/Stransfer
        -- tables (grepped for any entry ending in "v"), the *only* match
        -- across the whole corpus is dated "1888 1906" and its file
        -- exists anyway, so this branch is unreachable in practice for
        -- our target -- confirmed dead, not just deferred.
        unless date.leapyear(year) and transfers[1]\find "02%-23v"
            table.remove transfers, 1
        transfer = nil
    else
        transfer = table.remove transfers, 1

    tday = office.subdirname("Tempora", version) .. weekname .. (weekname\lower!\find("nat", 1, true) and "" or ("-" .. dayofweek))
    tfile = directorium.getFromDirectorium "tempora", version, tday
    tfile = tday if tfile == ""

    if transfertemp and transfertemp\lower!\find("tempora", 1, true) and not (directorium.transfered(transfertemp, year, version) != "")
        tfile = transfertemp
    elseif transfer and transfer\lower!\find "tempora"
        tfile = transfer
        transfer = table.remove transfers, 1
    elseif directorium.transfered(tfile, year, version) != ""
        tfile = ""

    -- Codex 1960, Variationes in calendario n. 5 l : le vendredi après le
    -- Ier dimanche de la Passion n'est plus la fête des Sept Douleurs de la
    -- B.V.M. (Ire classe) mais une simple commémoration (n. 108 : aux
    -- Laudes seulement). L'office du jour est donc celui de la férie de la
    -- Passion ; DO range cet office dans « <jour>Feria » (cf. déjà
    -- Tempora/Quad5-5Feriat pour 1570 dans Tempora/Generale.txt). Le port
    -- prend ce fichier quand il existe pour la version 1960 ; Quad5-5
    -- reste la source de la commémoration (voir decideCommemorationTemporal).
    if (version or "")\find("196", 1, true) and tfile\match "Quad5%-5$"
        feriaFile = tfile .. "Feria"
        tfile = feriaFile if latin and latin\exists(feriaFile .. ".txt")

    kalentries_raw = directorium.getFromDirectorium "kalendar", version, sday
    commemoentries = [addSanctiPrefix(k, version) for k in kalentries_raw\gmatch "[^~]+"]
    sfile = table.remove(commemoentries, 1) or ""

    if transfertemp and transfertemp\find("Sancti") and not (directorium.transfered(transfertemp, year, version) != "")
        sfile = transfertemp
    elseif transfer and transfer\find "Sancti"
        sfile = transfer
        commemoentries = transfers
    elseif sfile != "" and directorium.transfered(sfile, year, version) != ""
        sfile = ""
    elseif transfer and transfer\lower!\find("tempora", 1, true) and #transfers > 0
        for tr in *transfers
            table.insert commemoentries, tr

    -- Prevent a duplicate vigil of St Matthias in leap years (24 Feb is
    -- kept as "02-24" but internally renumbered "02-29"; get_sday already
    -- does that shift, so this compensates on the two days it displaces).
    if (day == 23 or day == 22) and month == 2 and date.leapyear year
        if sfile and sfile\find "02%-23o"
            sfile = ""
        elseif sfile and sfile\find "02%-23"
            sfile = office.subdirname("Sancti", version) .. "02-23r"
        filtered = {}
        for e in *commemoentries
            table.insert filtered, e unless e\find "02%-23o"
        commemoentries = filtered

    tfile, sfile, commemoentries

-- trank / srank: { name, adjective_class, rank_number } — the first three
-- ";;"-split fields of a Rank section (e.g. "Dominica II Adventus;;
-- Semiduplex;;1.4" -> {"Dominica II Adventus", "Semiduplex", 1.4}).
-- ctx: { version, dayname0 (the day's season/week code), festumDomini
-- (whether the saint's Rule contains "Festum Domini"), missa (bool) }.
--
-- Returns (sanctoraloffice, srank_rank) — the boolean decision, and the
-- rank number for the *sanctoral* office, which one branch adjusts (kept
-- separate from the passed-in srank table, which callers must not mutate
-- out from under this function since it doesn't return a whole new array).
occurrence.decideSanctoralOffice = (trank, srank, ctx) ->
    version = ctx.version or ""
    dayname0 = ctx.dayname0 or ""
    festum_domini = ctx.festumDomini
    missa = ctx.missa

    tname0 = trank[1] or ""
    trank2 = tonumber(trank[3]) or 0
    sname0 = srank[1] or ""
    srank1 = srank[2] or ""
    srank2 = tonumber(srank[3]) or 0

    lower_version = version\lower!
    has_1955_or_196 = (version\find("1955", 1, true) != nil) or (version\find("196", 1, true) != nil)
    has_monastic_divino = false
    p1 = lower_version\find "monastic"
    if p1
        has_monastic_divino = lower_version\find("divino", p1) != nil
    is_19x_family = has_1955_or_196 or has_monastic_divino
    is_196 = version\find("196", 1, true) != nil

    lower_tname0 = tname0\lower!

    sanctoraloffice = false

    if srank2 == 0 or (is_19x_family and srank2 <= 1.1) or lower_tname0\find("sanctæ mariæ sabbato", 1, true)
        sanctoraloffice = false
    elseif srank2 > trank2
        sanctoraloffice = true
    elseif lower_tname0\find("dominica", 1, true) and not dayname0\find "Nat1"
        if is_196
            if trank2 <= 5 and (srank2 >= 6 or (srank2 >= 5 and festum_domini))
                sanctoraloffice = true
            elseif sname0\find "Conceptione Immaculata"
                sanctoraloffice = true
            else
                sanctoraloffice = false
        elseif festum_domini and srank2 >= 2 and trank2 <= 5
            sanctoraloffice = true
            srank2 = 4.9 + srank2 / 100
        else
            sanctoraloffice = false
    elseif missa and srank1 == "Vigilia" and tname0\find("Advent") and not (tname0\find("Quatuor") or tname0\find("Quattuor"))
        sanctoraloffice = true
    else
        sanctoraloffice = false

    sanctoraloffice, srank2

-- `$s{Rank} =~ /Feria.*?(III|IV) Adv/i` (a case-insensitive substring check,
-- not anchored, so "Feria" and "III/IV Adv" merely need to appear in that
-- order somewhere in the Rank text).
isFeriaThirdOrFourthAdvent = (rank_text) ->
    lower = rank_text\lower!
    feria_pos = lower\find "feria"
    return false unless feria_pos
    (lower\find("iii adv", feria_pos, true) or lower\find("iv adv", feria_pos, true)) != nil

-- officestring()'s rubric-specific Advent-feria rank bump, common to every
-- caller regardless of the (not yet ported) monthday merge below.
applyAdventFeriaTweak = (rank_text, version, day) ->
    return rank_text unless day > 16 and isFeriaThirdOrFourthAdvent rank_text
    if version\find "196"
        rank_text\gsub ";;2%.1", ";;4.9", 1
    elseif version\lower!\find "cist"
        rank_text\gsub ";;1%.15", ";;2.1", 1
    else
        rank_text

-- setupstring()'s whole-file inclusion: a file whose entire content is (or
-- starts with) a bare "@OtherFile" line — with no ":keyword" / ":subs" — is
-- a pure alias, and its sections are those of OtherFile (recursively;
-- Perl's own weak substring cycle-guard is replaced here with a depth
-- limit, matching the "nested too deeply" ceiling used for in-text
-- inclusions elsewhere in setupstring()).
MAX_INCLUSION_DEPTH = 6

resolveWholeFileInclusion = (latin, sections, ctx, depth) ->
    incl = sections.__preamble and sections.__preamble\match "^%s*@([^\n:]+)"
    return sections unless incl and depth < MAX_INCLUSION_DEPTH
    incl_resolved = office.checkLatinFile latin, incl
    return sections unless incl_resolved
    incl_sections = setupstring.setupstring (latin\read incl_resolved .. ".txt"), ctx
    incl_sections = resolveWholeFileInclusion latin, incl_sections, ctx, depth + 1
    for k, v in pairs incl_sections
        sections[k] = sections[k] or v
    sections

-- officestring()'s "monthday merge" eligibility test (~685-687): only
-- Tempora/EpiN-* and Tempora/PentNN-* files for NN >= 6 (the seasonal
-- weeks numbered by calendar month rather than by distance from Easter/
-- Pentecost) ever get merged with a date.monthday() file.
isMonthdayEligible = (resolvedPath) ->
    name = resolvedPath\match "^Tempora%a*/(.+)$"
    return false unless name
    return false if name\match "^Pent0[1-5]"
    (name\match("^Pent") or name\match("^Epi")) != nil

-- officestring()'s "monthday merge" (~698-727): for the files above, every
-- section of Tempora/<monthday()>.txt is folded into the winner's own
-- sections, Rank included (see mergeMonthday's own doc comment for the
-- Perl `//`-pattern gotcha this was previously misread from — Rank DOES
-- get overridden, confirmed live for a real September Ember Saturday).
-- "" from date.monthday() (outside the eligible week, or before August)
-- means no merge applies.
-- officestring()'s own merge loop (SetupString.pl ~771-777) reads:
-- `if (($version =~ //i && $key =~ /Rank/i)) { ; } else { $s{$key} =
-- $m{$key}; }` -- `//` here is Perl's "reuse the last successfully
-- matched pattern" special syntax, NOT an always-true empty match (a
-- well-known Perl gotcha) -- so despite the misleading look of an
-- unconditional skip, this does NOT reliably skip "Rank" at all.
-- Verified live: a `warn()` trace of the real "In Festo Sanctae Mariae
-- Sabbato" check (horascommon.pl ~423-430) for a real September Ember
-- Saturday (2026-09-26) shows the winning Temporal's actual $trank[2]
-- as 4.9 -- the MERGED monthday file's own Rank (Tempora/093-6.txt,
-- "Sabbato Quattuor Temporum Septembris"), not the un-merged Pent17-6's
-- own "Feria;;1" -- confirming Rank genuinely gets overridden here.
-- This port previously excluded "Rank" from the merge (a literal, but
-- wrong, reading of that misleading `//`), which left the Ember
-- Saturday's Rank at its un-merged, very low "Feria;;1" value, wrongly
-- triggering the "Sanctae Mariae Sabbato" C10 substitution
-- (occurrence.applySanctaeMariaeSabbato) for a day that has a real,
-- higher-ranked proper office.
MONTHDAY_MONTHS = { "Augusti", "Septembris", "Octobris", "Novembris", "Decembris" }
MONTHDAY_WEEKS = { "I.", "II.", "III.", "IV.", "V." }

-- officestring()'s "$rank[0] .= ' $w $m'" name-suffix step (SetupString.pl
-- ~698-706): UNCONDITIONAL whenever date.monthday() returns a non-empty
-- string, regardless of whether a matching Tempora/<monthday>.txt file
-- exists to merge sections from (that's the separate, already-ported
-- mergeMonthday below, gated on file existence). This one just appends
-- " <week-roman> <month-name>" to the Rank's own name field -- e.g. an
-- ordinary October Sunday (reusing an "EpiN-0" file, no monthday file of
-- its own) still gets "II. Octobris" appended to its Rank name, which
-- previously never happened since this port only had the file-merge half.
-- Needed both for the winner's own displayed rank name (header title) and
-- for gethymn()'s "hiemalis" detection (hymni.pl ~108-118, matches
-- "Octobris|Novembris" against this same merged name).
-- Ports officestring()'s own `$flag` argument (SetupString.pl ~673-698,
-- `$monthday = monthday($day, $month, $year, ..., $flag)`), the boolean
-- that shifts monthday()'s underlying day-of-year by one WITHOUT ever
-- changing `$day`/`$month`/`$year` themselves -- those stay the page's
-- real, un-shifted calendar date globals for every officestring() call,
-- including this one. Two real call sites feed a truthy flag: inside
-- occurrence()'s own Temporal branch, unconditionally when building the
-- NEXT day's own %tempora (`$tomorrow` true, horascommon.pl ~131) --
-- ALREADY equivalent in this port to decideDay's `is_tomorrow`, whose ctx
-- already carries the true, already-advanced day/month/year (`tday`/
-- `tmonth`/`tyear` from occurrence.today's `nextDate` call) rather than a
-- same-day-plus-flag pair, so no extra shift is needed there (ctx.vespera
-- is never set on a decideDay-internal ctx, keeping this always false for
-- that caller); and at precedence()'s own final `%winner` rebuild
-- (horascommon.pl ~1510-1511), `$flag = ($winner =~ /tempora/i &&
-- $vespera == 1) ? 1 : 0` -- true precisely when the WINNING office
-- turned out to be 1st Vespers of TOMORROW's own Temporal office
-- (concurrence() swapped `$winner` to `$cwinner`), read here through
-- ctx.vespera/ctx.winnerPath (set by plugin.moon's Vespera/Completorium
-- builders from occurrence.today's own `result.vespera`/`result.winner`)
-- -- gated to the winner path specifically (`resolvedPath == ctx.winnerPath`),
-- never a Commune/commemoratio/scriptura file read through the same ctx,
-- matching officestring()'s own real callers for those (plain
-- `officestring($lang1, $commune)`, no flag). Confirmed live against real
-- epubgen2 (2026-09-26 Vespera, Sabbato Quat. Temp. Septembris / 1st
-- Vespers of "Dominica XVIII Post Pentecosten"): without this flag, the
-- winner's own file ("Tempora/Pent18-0", read with today's un-shifted
-- day=26) wrongly monthday-merges Tempora/093-6.txt ("Sabbato Quattuor
-- Temporum Septembris", which HAS its own [Oratio]) over Pent18-0's own
-- "Dírigat corda nostra..." collect; with the flag (shifting to day 27),
-- the correct monthday file is 094-0.txt, which has no [Oratio] section
-- at all and so never clobbers it -- matching real Perl's own
-- `monthday($day=26, ..., $flag=1)` call exactly (verified via
-- `DivinumOfficium::Date::monthday` directly).
monthdayTomorrowFlag = (ctx, resolvedPath) ->
    (ctx.vespera == 1) and (ctx.winnerPath == resolvedPath)

-- A shallow copy of `ctx` shaped so that monthdayTomorrowFlag() is true
-- for `path` -- i.e. the equivalent of Perl's `officestring($lang, $path,
-- 1)`, officestring()'s own "$flag" call form (SetupString.pl ~673-698).
-- Used wherever a file OTHER than the day's winner must be read with the
-- monthday merge shifted to the following day: concurrence()'s
-- @ccommemoentries filters and oratio()'s `$cv == 1` commemoration leg.
occurrence.firstVesperaCtx = (ctx, path) ->
    out = { k, v for k, v in pairs ctx }
    out.vespera = 1
    out.winnerPath = path
    out

occurrence.monthdayNameSuffix = (latin, resolvedPath, ctx) ->
    return "" unless isMonthdayEligible resolvedPath
    return "" unless ctx.day and ctx.month and ctx.year
    modernstyle = (ctx.version or "")\find("196", 1, true) != nil
    md = date.monthday ctx.day, ctx.month, ctx.year, modernstyle, monthdayTomorrowFlag(ctx, resolvedPath)
    return "" if md == ""
    -- mergeMonthday (already wired into readResolvedSection's own
    -- loadResolvedSections path) only overwrites a section key when the
    -- monthday file itself HAS that key (real Perl: `foreach my $key
    -- (keys %m)`, so a key %m never had is simply never touched). Most
    -- monthday files (e.g. Tempora/101-0.txt, "Scriptura currens" data
    -- only: Lectio/Responsory/Ant, no [Rank] section at all) never carry
    -- their own Rank -- the suffix from step 1 survives untouched, exactly
    -- like real officestring(). Only skip the suffix when the monthday
    -- file DOES carry its own [Rank] (e.g. an Ember-week file), since
    -- that overwrites $s{Rank} wholesale, undoing the suffix in real Perl
    -- too.
    mdResolved = office.checkLatinFile latin, office.subdirname("Tempora", ctx.version) .. md
    if mdResolved
        mdSections = setupstring.setupstring (latin\read mdResolved .. ".txt"), ctx
        return "" if mdSections.Rank
    m, w = md\match "^(%d%d)(%d)%-%d"
    return "" unless m
    mtext = MONTHDAY_MONTHS[tonumber(m) - 7] or ""
    wtext = (tonumber(w) > 0 and MONTHDAY_WEEKS[tonumber w]) or ""
    " #{wtext} #{mtext}"

mergeMonthday = (sections, latin, resolvedPath, ctx) ->
    return sections unless isMonthdayEligible resolvedPath
    return sections unless ctx.day and ctx.month and ctx.year
    modernstyle = (ctx.version or "")\find("196", 1, true) != nil
    md = date.monthday ctx.day, ctx.month, ctx.year, modernstyle, monthdayTomorrowFlag(ctx, resolvedPath)
    return sections if md == ""
    mdResolved = office.checkLatinFile latin, office.subdirname("Tempora", ctx.version) .. md
    return sections unless mdResolved
    mdSections = setupstring.setupstring (latin\read mdResolved .. ".txt"), ctx
    mdSections = resolveWholeFileInclusion latin, mdSections, ctx, 0
    for k, v in pairs mdSections
        sections[k] = v unless k == "__preamble"
    sections

-- Loads and resolves a whole file's sections (parse + Officium/Rank
-- fill-in + whole-file inclusion + monthday merge) — the "$inclfile =
-- setupstring($lang, \"$ftitle.txt\", ...)" step of get_loadtime_inclusion.
loadResolvedSections = (latin, file, ctx) ->
    resolved = office.checkLatinFile latin, file
    return nil unless resolved
    sections = setupstring.setupstring (latin\read resolved .. ".txt"), ctx
    sections = resolveWholeFileInclusion latin, sections, ctx, 0
    mergeMonthday sections, latin, resolved, ctx

-- do_inclusion_substitutions()'s line-selection tokens: "N" keeps only line
-- N (1-indexed); "N-M" keeps only lines N..M; "!N"/"!N-M" keep everything
-- EXCEPT that line/range.
applyLineSelector = (text, keep_only_selected, b, e) ->
    endi = e or b
    kept, removed = {}, {}
    i = 0
    for line in text\gmatch "(.-)\n"
        i += 1
        table.insert (i >= b and i <= endi) and removed or kept, line
    result = keep_only_selected and removed or kept
    table.concat(result, "\n") .. "\n"

-- Splits "\n"-terminated `text` into its lines (trailing "\n" implied).
splitLines = (text) ->
    out = {}
    for line in text\gmatch "(.-)\n"
        table.insert out, line
    out

-- Escapes a Perl literal into a Lua pattern. In Perl, "." matches any
-- character except newline (without /s), or any character including
-- newline (with /s). The `dotall` param controls this.
literalToLuaPattern = (s, dotall=false) ->
    esc = (s\gsub "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    if dotall
        esc
    else
        (esc\gsub "%%%%%.", "[^\n]")

-- Finds the LAST match of Lua pattern `lp` in `s`; returns (start, stop).
findLast = (s, lp) ->
    b, e, init = nil, nil, 1
    while init <= #s + 1
        s1, e1 = s\find lp, init
        break unless s1
        b, e = s1, e1
        init = s1 + 1
    b, e

-- The single most common inclusion-substitution family in the corpus,
-- beyond the fixed idioms above: a plain literal phrase optionally
-- flanked by a greedy ".*" on either side, with a literal replacement --
-- i.e. "truncate from here" ("s/PHRASE.*//"), "drop everything up to
-- here" ("s/.*PHRASE//s") and plain literal swaps. These have no regex
-- syntax beyond the flanking ".*" and the "." wildcard inside the
-- phrase itself, so they can be replayed exactly, unlike the arbitrary
-- Perl regexes applyInclusionSubstitutions still declines.
--
-- Perl semantics replayed here: without /s a "." never crosses a
-- newline, so the match is confined to one line (leftmost line for a
-- leading ".*", whose own greed then picks the LAST phrase occurrence
-- within that line); with /s the whole text is one subject. Without /g
-- only the first match is replaced.
--
-- Confirmed missing live (2026-10-25, Domini Nostri Iesu Christi Regis,
-- winner Sancti/10-DUr): its "[Lectio8]" is "@Sancti/10-DU::s/ Póterat
-- autem Dóminus.*//" and its "[Lectio9]" "@Sancti/10-DU:Lectio8:
-- s/.*sive Judǽis esset advérsum. //s" -- both tokens were silently
-- skipped, so Lectio 8 kept its untruncated text and Lectio 9 came out
-- as a verbatim duplicate of it.
applyDotStarLiteral = (text, pattern, replacement, flags) ->
    return nil if flags\find "[ime]"
    dotall = flags\find("s", 1, true) != nil
    global = flags\find("g", 1, true) != nil
    pre, suf, p = false, false, pattern
    if p\sub(1, 2) == ".*"
        pre, p = true, p\sub 3
    if p\sub(-2) == ".*"
        suf, p = true, p\sub 1, -3
    return nil if p == ""
    -- Un POINT ISOLÉ en tête de motif est un joker Perl, pas un point
    -- littéral (Sancti/08-15.txt:191, « s/.\&.*/…/s »). Il est retiré ici
    -- et réintroduit comme classe « n'importe quel caractère » après
    -- l'échappement du reste, sans quoi literalToLuaPattern en ferait un
    -- point littéral et le motif ne trouverait rien.
    leadAny = false
    if p\sub(1, 1) == "." and p\sub(2, 2) != "*"
        leadAny, p = true, p\sub 2
        return nil if p == ""
    -- Strip backslash escapes of non-word chars (e.g. "\&" -> "&") before
    -- testing for regex metacharacters, since those escapes make the char
    -- literal in Perl. Only non-word escapes count; "\d", "\s", "\b" etc.
    -- are real regex and must fall through (handled by the \w check below).
    stripped = p\gsub "\\%W", ""
    literal = p\gsub "\\(%W)", "%1"
    return nil if stripped\find "[%^%$%(%)%[%]%*%+%?{}|\\]" or p\find "\\%w"
    return nil if replacement\find "[%$\\]"
    lp = literalToLuaPattern literal, dotall
    lp = ((dotall and "." or "[^\n]") .. lp) if leadAny

    -- One subject string (a whole line, or the whole text under /s).
    substOne = (subject) ->
        if pre and suf
            b = subject\find lp
            return nil unless b
            return replacement
        else if pre
            b, e = findLast subject, lp
            return nil unless b
            return replacement .. subject\sub e + 1
        else if suf
            b = subject\find lp
            return nil unless b
            return subject\sub(1, b - 1) .. replacement
        else
            b, e = subject\find lp
            return nil unless b
            return subject\sub(1, b - 1) .. replacement .. subject\sub e + 1 unless global
            -- /g with no flanking ".*": every occurrence in the subject.
            out, init = {}, 1
            while true
                b, e = subject\find lp, init
                break unless b
                table.insert out, subject\sub init, b - 1
                table.insert out, replacement
                init = e + 1
            table.insert out, subject\sub init
            table.concat out

    if dotall
        body = text\gsub "\n$", ""
        out = substOne body
        return nil unless out
        return out .. "\n"

    lines, done, changed = splitLines(text), false, false
    for i, line in ipairs lines
        continue if done
        out = substOne line
        if out
            lines[i] = out
            changed = true
            done = true unless global
    return nil unless changed
    (table.concat lines, "\n") .. "\n"

-- Recognised, safe special cases of "s/pattern/replacement/flags" — common,
-- fixed idioms worth handling precisely rather than folding into the
-- general "arbitrary Perl regex" case that's deliberately not ported (see
-- applyInclusionSubstitutions). Currently just the ubiquitous "strip the
-- trailing ;;psalm-tone-number marker" idiom, e.g. "[Ant Laudes]\n@:Ant
-- Vespera:s/;;.*//g" (a self-reference reusing Vespers' antiphons without
-- their tone numbers).
applySpecialSubstitution = (text, pattern, replacement, flags="") ->
    if replacement == "" and (pattern == ";;.*" or pattern == ";;.*$")
        out = {}
        for line in text\gmatch "(.-)\n"
            semi = line\find ";;", 1, true
            table.insert out, semi and line\sub(1, semi - 1) or line
        return table.concat(out, "\n") .. "\n"

    -- Third safe special case: "s/\.$/.;;N/m" (no "g" flag), the idiom
    -- real data uses to *stamp* a psalm-number marker onto one antiphon
    -- line at a time, always as a CHAIN of several such substitutions on
    -- the SAME self-referenced text (e.g. Sancti/11-30.txt's own "[Ant
    -- Vespera 3]" => "@:Ant Vespera:s/\.$/.;;109/m s/\.$/.;;112/m
    -- s/\.$/.;;115/m s/\.$/.;;125/m s/\.$/.;;138/m", stamping S.
    -- Andrew's own 5 Vespera antiphons with the Sunday-cursus psalm
    -- numbers 109/112/115/125/138 one at a time). Without "g", real
    -- Perl's s/// only ever touches the FIRST still-matching line; once
    -- stamped, that line's trailing "." is gone (replaced by ";;N"), so
    -- the NEXT chained substitution's own "\.$" naturally lands on the
    -- next not-yet-stamped line instead — confirmed missing live
    -- (2026-11-30 Vespera: real epubgen2 renders Psalmus 109/112/115/
    -- 125/138 — S. Andrew's own proper Sunday-cursus psalms — while this
    -- port, silently skipping this whole substitution chain as
    -- unrecognised, fell back to the plain ferial weekday cursus
    -- 109/110/111/112/...).
    -- The "g" flag turns the same idiom into an every-line rewrite, which
    -- is how Paschaltide appends its Alleluia: Commune/C1p & co. carry
    -- "@:Ant Laudes:s/\.$/, allelúia./gm", and real Perl stamps EVERY
    -- line ending in "." -- the port stopped after the first, losing the
    -- Alleluia on all the later antiphons/versicles of Compline, Prime and
    -- the minor hours (verified against the reference and against real
    -- Perl through dev-tools/probe_substitutions.{lua,pl}).
    if pattern == "\\.$" and flags\find("g", 1, true)
        out, done = {}, false
        for line in text\gmatch "(.-)\n"
            if line\sub(-1) == "."
                line = line\sub(1, -2) .. replacement
                done = true
            table.insert out, line
        return (table.concat out, "\n") .. "\n" if done

    if pattern == "\\.$"
        out, done = {}, false
        for line in text\gmatch "(.-)\n"
            if not done and line\sub(-1) == "."
                line = line\sub(1, -2) .. replacement
                done = true
            table.insert out, line
        return (table.concat out, "\n") .. "\n" if done

    -- Fourth safe special case: "s/$/;;N/" (bare end-of-string anchor, no
    -- flags), a sibling idiom of the "\.$" chain above -- used instead
    -- whenever the token is paired with a leading numeric line selector
    -- narrowing the self-referenced text down to exactly one line first
    -- (e.g. Commune/C1p.txt's own paschal "[Ant Vespera 3]" => 5 separate
    -- "@:Ant Vespera:N s/$/;;M/" tokens, one per antiphon index N — the
    -- leading "N" is already handled by applyLineSelector below, leaving
    -- just this one-line text for "s/$/;;M/" to append its marker to,
    -- unconditionally, at the very end -- unlike "\.$" there's no
    -- trailing-period requirement or first-match-only race across
    -- multiple lines to replicate). Confirmed missing live (2026-04-25
    -- Vespera, S. Marci during Paschaltide: "ex C1a" correctly redirects
    -- to Commune/C1ap.txt's own "@Commune/C1p" whole-file alias, reaching
    -- C1p.txt's own "[Ant Vespera 3]" -- but without this substitution
    -- case, its 5 "N s/$/;;M/" tokens were silently skipped, leaving the
    -- antiphons unmarked and the Sunday-cursus psalm numbers
    -- 109/112/115/125/138 unresolved -- the port fell back to the plain
    -- ferial cursus).
    -- Same "g"/"m" widening for the bare end-anchor sibling: "s/$/X/gm"
    -- appends X to every line (Perl's /m makes "$" match before each
    -- newline), where the no-flag form appends once at the very end.
    if pattern == "$" and flags\find("g", 1, true) and flags\find("m", 1, true)
        out = {}
        for line in text\gmatch "(.-)\n"
            table.insert out, line .. replacement
        return (table.concat out, "\n") .. "\n" if #out > 0

    if pattern == "$"
        return (text\gsub "\n$", "") .. replacement .. "\n"

    -- "s/^/X/" -- the start-of-string anchor, Perl's own way of PREFIXING
    -- a line. Commune/C1p.txt:275 builds the paschal short responsory's
    -- own "℟. Allelúia, allelúia." with
    --   @Psalterium/Common/Prayers:Alleluia Duplex: s/^/R. /
    -- and without this case the port emitted the doxology text with no
    -- "℟." marker at all (2026-04-13/14, every minor hour of the Easter
    -- octave whose Commune builds its responsory this way). With "m" the
    -- anchor matches before every line; without it, only once, at the
    -- very start.
    if pattern == "^"
        if flags\find("m", 1, true)
            out = {}
            for line in text\gmatch "(.-)\n"
                table.insert out, replacement .. line
            return (table.concat out, "\n") .. "\n" if #out > 0
        return replacement .. text

    -- « s/[\,\.] al.*/./ig » : l'idiome par lequel les données retirent
    -- l'alléluia qu'elles portent en dur (Tempora/Nat2-0.txt:270,
    -- « [Versum 2] » => « @:Versum Nona: s/[\,\.] al.*/./ig »). Chaque
    -- ligne est tronquée à partir de la virgule ou du point qui précède
    -- « al… », et reçoit le remplacement à la place. Sans ce cas la
    -- substitution était ignorée et le port gardait l'alléluia hors du
    -- temps pascal (2026-01-04, Laudes et Matines).
    if pattern == "[\\,\\.] al.*"
        out, done = {}, false
        for line in text\gmatch "(.-)\n"
            at = line\find "[,%.] [Aa][Ll]"
            if at
                line = line\sub(1, at - 1) .. replacement
                done = true
            table.insert out, line
        return (table.concat out, "\n") .. "\n" if done

    -- "s/<literal>.*/X/" -- a literal head followed by ".*", i.e. "cut
    -- the line from here on and put X in its place". Commune/C1p.txt:272
    -- uses it to strip the data's own trailing alleluia while building
    -- the short responsory: "@:Nocturn 3 Versum:1 s/V./R.br./
    -- s/\, al.*/./" turns "V. Lætítia sempitérna super cápita eórum,
    -- allelúja." into "R.br. Lætítia sempitérna super cápita eórum."
    -- before postprocess_short_resp() rebuilds the paschal form on top.
    -- Without it the port kept the leftover "allelúia," (~60 pages of
    -- the Easter octave). Perl's "." never matches a newline here (no
    -- /s), and without /g only the first match is replaced.
    head = pattern\match "^(.-)%.%*$"
    if head and head != "" and not flags\find("[is]") and not replacement\find("[%$\\]")
        stripped = head\gsub "\\%W", ""
        literal = head\gsub "\\(%W)", "%1"
        unless stripped\find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or head\find "\\%w"
            out, done = {}, false
            for line in text\gmatch "(.-)\n"
                unless done
                    at = line\find literal, 1, true
                    if at
                        line = line\sub(1, at - 1) .. replacement
                        done = true
                table.insert out, line
            return (table.concat out, "\n") .. "\n" if done

    -- "s/<literal>.*/ replacements/" with "s" flag and ".*" ending
    -- Special case for Tempora/Pasc7-3.txt:25 and similar: 
    -- cuts text at FIRST occurrence of literal and replaces everything
    -- from that point to END OF TEXT with replacement, converting "\n"
    -- in replacement to real newlines (only triggered when flags contain
    -- "s" AND pattern ends with ".*").
    -- Accept "." as literal by treating it specially in the pattern check.
    if flags\find("s", 1, true) and pattern\match "^.-%.%*$"
        head = pattern\match "^(.-)%.%*$"
        -- Le remplacement de ce cas porte des "\n" littéraux, qu'il faut
        -- accepter ; toute AUTRE barre oblique inverse, et tout "$"
        -- (rétro-référence), restent refusés.
        rep_wo_nl = replacement\gsub "\\n", ""
        if head and head != "" and not rep_wo_nl\find("[%$\\]")
            stripped = head\gsub "\\%W", ""
            literal = head\gsub "\\(%W)", "%1"
            -- Special case: allow "." in the literal head since it's literal in Perl
            -- patterns when not escaped, but reject other regex metacharacters
            -- Le point NON ÉCHAPPÉ est un joker en Perl, pas un littéral :
            -- un motif qui en contient encore un après retrait des
            -- échappements doit être refusé ici, pour tomber dans
            -- applyDotStarLiteral qui, lui, le traite correctement
            -- (Sancti/08-15.txt:191, « s/.\\&.*/…/s »). Un point ÉCHAPPÉ,
            -- lui, disparaît de `stripped` et reste donc accepté.
            meta_pattern = "[%^%$%(%)%[%]%*%+%-%?{}|\\%.]"
            unless stripped\find(meta_pattern) or head\find "\\%w"
                idx = text\find literal, 1, true
                return nil unless idx
                -- Convert "\n" in replacement to real newlines
                real_replacement = replacement\gsub "\\n", "\n"
                -- Cut everything from first literal occurrence to end of text
                out_text = text\sub(1, idx - 1) .. real_replacement
                out_text ..= "\n" unless out_text\sub(-1) == "\n"
                return out_text

    -- A pattern that is literal ONCE ITS BACKSLASH ESCAPES ARE REMOVED,
    -- e.g. "s/\+ //" -- Prayers.txt's own "[Deus in adjutorium tantum]"
    -- => "@:Deus in adjutorium:1-2 s/\+ //", which strips the cross from
    -- the repeated "Deus + in adjutórium" of Prime's Pretiosa block (and,
    -- via "[Deus in adjutorium iij]", from all three of its repeats).
    -- The literal branch just below refuses any pattern containing a
    -- backslash, so this one was silently skipped and the port printed a
    -- red cross on each of those repeats where the reference has none --
    -- 1083 runs of the 2026 corpus, invisible to flatcompare (it strips
    -- punctuation). Only escapes of NON-word characters count as literal:
    -- "\d", "\s", "\b" & co. are real regex and must keep falling
    -- through, as must any backreference in the replacement.
    if pattern\find("\\", 1, true) and not flags\find("[im]") and not replacement\find("[%$\\]")
        -- Judge the metacharacters on what remains once the escaped
        -- pairs are REMOVED -- testing the unescaped result instead would
        -- reject "\+ " for the very "+" the escape made literal.
        stripped = pattern\gsub "\\%W", ""
        literal = pattern\gsub "\\(%W)", "%1"
        unless stripped\find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or pattern\find "\\%w"
            if flags\find("g", 1, true)
                out, idx = {}, 1
                while true
                    i = literal != "" and text\find(literal, idx, true) or nil
                    break unless i
                    table.insert out, text\sub idx, i - 1
                    table.insert out, replacement
                    idx = i + #literal
                return nil if #out == 0
                table.insert out, text\sub idx
                return table.concat out
            idx = text\find literal, 1, true
            return nil unless idx
            return text\sub(1, idx - 1) .. replacement .. text\sub(idx + #literal)

    -- Second safe special case: a plain LITERAL substring swap, no regex
    -- metacharacters at all on either side (verified: the real corpus's
    -- own uses of this form are always a fixed phrase extension, e.g.
    -- Tempora/Quad6-5.txt's "[Oratio]" => "@Tempora/Quad6-4::s/usque ad
    -- mortem/usque ad mortem, mortem autem crucis/" -- Good Friday/Holy
    -- Saturday's own "Christus factus est..." collect extending Maundy
    -- Thursday's shorter text). Since there's no regex syntax to
    -- misinterpret here, a plain first-occurrence substring replace is
    -- exactly equivalent to Perl's `s/pattern/replacement/` for this
    -- shape, without the general "arbitrary Perl regex" risk this
    -- function otherwise declines. Lua-magic characters in `pattern`
    -- disqualify it (falls through to nil, same as the general case).
    if not pattern\find("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]") and not flags\find("g", 1, true)
        idx = text\find pattern, 1, true
        return nil unless idx
        return text\sub(1, idx - 1) .. replacement .. text\sub(idx + #pattern)

    -- Motif fait uniquement de littéraux, de « ~? » (tilde facultatif) et
    -- de « \\s+ » (blancs), sans drapeau : les données s'en servent pour
    -- retirer une incise, p. ex. Sancti/05-11r.txt:4,
    -- « s/,~?\\s+Kaléndis Maji// », qui ôte la date du récit de S. Philippe
    -- emprunté au 1er mai. Les deux constructions ont un équivalent Lua
    -- direct ; on refuse le motif dès qu'il contient autre chose.
    if flags == "" and pattern\find("\\s+", 1, true)
        tmp = (pattern\gsub("\\s%+", "\1"))\gsub("~%?", "\2")
        unless tmp\find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]") or replacement\find("[%$\\]")
            lp = (tmp\gsub("\1", "%%s+"))\gsub("\2", "~?")
            b, e = text\find lp
            return nil unless b
            return text\sub(1, b - 1) .. replacement .. text\sub(e + 1)

    -- « s/.*(<littéral>)/\$1/s » : ne garder le texte qu'à partir de la
    -- DERNIÈRE occurrence du littéral capturé, le « .* » de Perl étant
    -- gourmand. Idiome par lequel les données scindent une leçon en deux —
    -- Tempora/Pent01-0.txt:273, « [Lectio9] (rubrica 1960) » =
    -- « @:Lectio8a:s/.*(Dénique)/\$1/s », qui donne la seconde moitié de la
    -- 8e leçon comme 9e leçon (2026-05-31 Matines).
    if replacement == "$1" and flags\find("s", 1, true)
        inner = pattern\match "^%.%*%((.-)%)$"
        if inner and inner != "" and not inner\find("[%^%$%(%)%.%[%]%*%+%-%?{}|\\]")
            b, last = 1, nil
            while true
                i = text\find inner, b, true
                break unless i
                last = i
                b = i + 1
            return nil unless last
            return text\sub last

    applyDotStarLiteral text, pattern, replacement, flags

-- do_inclusion_substitutions($text, $subs): applies each token of `subs` in
-- order. Two token kinds share the mini-language: "s/pattern/replacement/
-- flags" (a Perl regex substitution — beyond the safe special cases above,
-- NOT ported, since translating arbitrary Perl regex into Lua patterns
-- risks silently mangling text; unrecognised tokens are skipped over, not
-- applied) and the line selectors above (fully ported: no regex involved,
-- so no such risk).
applyInclusionSubstitutions = (text, subs) ->
    return text unless subs and subs != ""
    pos = 1
    while pos <= #subs
        c = subs\sub pos, pos
        if c == "s" and subs\sub(pos + 1, pos + 1) == "/"
            p_end = subs\find "/", pos + 2, true
            break unless p_end
            r_end = subs\find "/", p_end + 1, true
            break unless r_end
            fend = r_end
            while subs\sub(fend + 1, fend + 1)\match "[gism]"
                fend += 1
            pattern = subs\sub pos + 2, p_end - 1
            replacement = subs\sub p_end + 1, r_end - 1
            flags = subs\sub r_end + 1, fend
            special = applySpecialSubstitution text, pattern, replacement, flags
            text = special if special
            pos = fend + 1
        elseif c == "!" or c\match "%d"
            neg = c == "!"
            after_bang = neg and pos + 1 or pos
            b_str = subs\sub(after_bang)\match "^%d+"
            if b_str
                after_b = after_bang + #b_str
                e_str = subs\sub(after_b, after_b) == "-" and subs\sub(after_b + 1)\match("^%d+") or nil
                text = applyLineSelector text, not neg, tonumber(b_str), e_str and tonumber(e_str)
                pos = e_str and (after_b + 1 + #e_str) or after_b
            else
                pos += 1
        else
            pos += 1
    text

-- get_loadtime_inclusion(): resolves one "@filename:keyword:substitutions"
-- reference (filename empty = self-reference to `own_sections`; keyword
-- empty = defaults to `own_key`, the section currently being expanded).
--
-- NOT ported: the Paschaltide C1/C2/C3->C1p/C2p/C3p Commune redirect
-- (belongs to the text-assembly sub-project's finer points), and the
-- "s/.../.../ " substitution kind (see applyInclusionSubstitutions).
--
-- Forward-declared: getLoadtimeInclusion (below) now needs to call
-- expandInclusionsOnce (defined further down this file) to resolve a
-- cross-file inclusion target's OWN "@:Section" self-references -- a
-- genuine mutual recursion (expandInclusionsOnce -> getLoadtimeInclusion
-- -> expandInclusionsOnce), so one direction needs a pre-declared local
-- slot or the earlier reference resolves to a global instead.
expandInclusionsOnce = nil

-- SetupString.pl:520-530 : en temps pascal, une inclusion `@Commune/Cn`
-- (n = 1, 2 ou 3) est réécrite vers la variante `Cnp` si elle ne provient
-- PAS d'un fichier Commune elle-même et si la section n'est pas l'une de
-- celles que Perl exclut. Le garde-fou porte sur le FICHIER QUI CONTIENT
-- la directive ($callerfname), pas sur la cible. Sans cela, p. ex. le
-- `[Ant 2] @Commune/C3` de Sancti/06-09.txt rend l'antienne ordinaire
-- « Vestri capílli... » au lieu de l'antienne pascale « Fíliæ Ierúsalem... »
-- (Codex nn. 76, 195, 251, 252 ; vérifié sur 3784-06-09 Laudes).
paschalCommonRedirect = (filename, keyword, callerfname, ctx) ->
    return filename unless filename and filename != ""
    return filename unless ctx and ctx.dayname0 and (ctx.dayname0\lower!\find("pasc", 1, true) != nil)
    return filename if ctx.missa
    return filename if callerfname and callerfname\find "C[123]"
    if keyword
        for word in *{"Hymnus", "Oratio", "Lectio", "Secreta", "Postcommunio", "Versum"}
            return filename if keyword\find word, 1, true
    -- Perl : s/(C[123][abcd]*)(?![p\d])/$1p/g — Lua n'a pas de lookahead.
    out, i = filename, 1
    while true
        s, e, m = out\find "C[123][abcd]*", i
        break unless s
        nxt = out\sub(e + 1, e + 1)
        if nxt != "p" and not nxt\match "%d"
            out = out\sub(1, e) .. "p" .. out\sub(e + 1)
            i = e + 2
        else
            i = e + 1
    out

getLoadtimeInclusion = (own_sections, latin, filename, keyword, subs, ctx, callerfname) ->
    filename = paschalCommonRedirect filename, keyword, callerfname, ctx
    is_cross_file = filename and filename != ""
    incl_sections = if is_cross_file
        loadResolvedSections latin, filename, ctx
    else
        own_sections
    text = incl_sections and incl_sections[keyword]
    return "#{filename}:#{keyword} is missing!" unless text and text != ""
    -- A cross-file target's own "@:Section" self-references (e.g.
    -- Commune/C9.txt's own "[Oratio 2]" -> "@:Oratio_a_porta:.../@:
    -- Oratio_Fid") must resolve against ITS OWN file's sections, not the
    -- caller's -- readResolvedSection's outer loop only ever re-scans
    -- against `own_sections` (the original file being read), so without
    -- this, a same-file reference nested inside a cross-file inclusion's
    -- target was left raw (or wrongly resolved against the wrong file's
    -- sections on the next outer pass). Verified against real epubgen2:
    -- Sancti/11-02.txt's "[Oratio mortuorum]" -> "@Commune/C9:Oratio 2"
    -- -> (needs this fix) -> "A porta ínferi..." text, previously
    -- resolving to nothing.
    -- Ordre du Perl (SetupString.pl:485-489) : la section brute est
    -- normalisée, PUIS les substitutions du jeton lui sont appliquées, et
    -- seulement ensuite ses propres inclusions imbriquées sont résolues.
    -- L'ordre inverse rendait inopérante toute substitution portant sur
    -- une ligne « @… » de la cible — p. ex. Sancti/10-07.txt:101,
    -- « s/\\@Psalterium.*//s », qui doit retirer la doxologie de Noël du
    -- Hymnus Matutinum du 7 octobre.
    text = text\gsub "\n+$", "\n"
    text = applyInclusionSubstitutions text, subs
    if is_cross_file
        depth, changed = 0, true
        while changed and depth < MAX_INCLUSION_DEPTH
            text, changed = expandInclusionsOnce text, incl_sections, latin, keyword, ctx, nil, filename
            depth += 1
    text

-- Whole-line "@filename:keyword:substitutions" directive (Perl's
-- $inclusionregex, anchored to a full line — a "@" appearing mid-line, as
-- in running prose, is not a directive).
-- ---------------------------------------------------------------------
-- setcomment(): the source ("provenance") annotation of every block
-- heading -- specials.pl ~414. Real Perl carries a single `$label`
-- global (the Ordinarium item's own heading, e.g. "Psalmi",
-- "Capitulum Hymnus Versus", "Oratio") and each block's builder calls
-- setcomment() on it with an index into one of Psalterium/Comment.txt's
-- own lists, so the rendered heading becomes
-- `<b>Psalmi</b> <em>{ex Psalterio secundum diem}</em>`. This port keeps
-- the same shape: the "[Title]" section marker htmlizeOffice() consumes
-- becomes "[Title {provenance}]" (already the convention used for
-- "{omittitur}"/"{specialis}").
--
-- [Source] indices (0-based, exactly as the Perl passes them):
--   0 ex Psalterio secundum diem      4 ex Commune aut Festo
--   1 ex Psalterio secundum tempora   5 Per Annum
--   2 ex Proprio de Tempore           6 Psalmi et Antiphona de Dominica
--   3 ex Proprio Sanctorum            7 Votiva
-- Other groups used here: [Preces] (0 habentur, 1 omittitur,
-- 2 specialis) and [Martyrologium] (0 anticipatur).
--
-- NOT ported: the `$votive` override (`$comment =~ /Source/i && $votive
-- && $votive !~ /hodie/i` -> index 7 "Votiva"), since votive offices are
-- out of this port's scope.
occurrence.commentLine = (latin, ctx, group, ind) ->
    return nil unless ind and ind >= 0
    text = occurrence.readResolvedSection latin, "Psalterium/Comment", group, ctx
    return nil unless text
    n = 0
    for line in text\gmatch "[^\n]+"
        return rtrim line if n == ind
        n += 1
    nil

-- translate($key, $lang) for the Latin column: Psalterium/Common/
-- Translate.txt's one-line sections (e.g. "Psalmi et antiphonae" ->
-- "Psalmi & antiphonæ"). Falls back to the key itself, as Perl's
-- translate() does when the key is absent.
occurrence.translateTerm = (latin, ctx, key) ->
    text = occurrence.readResolvedSection latin, "Psalterium/Common/Translate", key, ctx
    return key unless text and text != ""
    first = text\match "^[^\n]*"
    return key unless first and rtrim(first) != ""
    rtrim first

-- setcomment($label, $comment, $ind, $lang, $prefix) -> the annotated
-- label. `ind` may be a boolean (several Perl call sites pass the result
-- of a comparison straight through, e.g. specprima.pl's `$key eq
-- 'Feria'`); nil/negative means "no annotation at all" (Perl's `$ind >
-- -1` guard, used e.g. to suppress the Completorium Psalmi label under
-- the Tridentine/Monastic versions).
occurrence.setcomment = (latin, ctx, label, group, ind, prefix) ->
    ind = if ind == true then 1 elseif ind == false or ind == nil then nil else tonumber ind
    return label unless ind and ind > -1
    comment = occurrence.commentLine latin, ctx, group, ind
    return label unless comment
    comment = "#{prefix} #{comment}" if prefix and prefix != ""
    if label\find "}"
        (label\gsub "%}%s*$", " #{comment}}")
    else
        "#{label}{#{comment}}"

matchInclusionLine = (line) ->
    rest = line\match "^%s*@(.*)$"
    return nil unless rest
    filename, remainder = splitFirst rest, ":"
    keyword, subs = nil, nil
    keyword, subs = splitFirst remainder, ":" if remainder
    filename, keyword, subs

-- One pass of resolving every "@..." line in `text` (a section's already
-- conditional-resolved, "\n"-terminated content). Returns (new_text,
-- changed) — changed is true if any line was expanded, so the caller can
-- iterate (nested inclusions can introduce further "@..." lines) up to
-- MAX_INCLUSION_DEPTH times, mirroring setupstring()'s `while (... =~
-- s/$inclusionregex/.../ge)` loop with its "too deeply nested" ceiling.
--
-- Self-references ("@:Keyword", filename empty) are fully resolved
-- in-place here rather than spliced in raw: real Perl's setupstring()
-- resolves every section of a file in `sort(keys(%sections))` order,
-- mutating the shared hash as it goes, so a self-reference to an
-- earlier-sorted key already sees THAT key's fully-resolved text (e.g.
-- "Versum 2" => "@:Versum 1" picks up "Versum 1"'s already-resolved
-- text, since "Versum 1" < "Versum 2" alphabetically). This port
-- resolves each key independently/on demand instead, so without this,
-- a self-reference to a key whose own content is itself a further
-- (cross-file) reference would splice in that raw, unresolved directive
-- for the OUTER loop to reprocess — but the outer loop's own_key is
-- fixed to the original section being resolved, not the self-referenced
-- key, so a plain "@OtherFile" (no explicit keyword) inside it would
-- default to the WRONG key, occasionally bouncing forever between two
-- forms until MAX_INCLUSION_DEPTH cuts it off, leaving the literal
-- directive in the output (confirmed real case: Sancti/01-01.txt's
-- "[Versum 2]" => "@:Versum 1" => Tempora/Nat1-0.txt's "[Versum 1]" =>
-- "@Tempora/Nat1-0" — an inert loop with the wrong own_key). Resolving
-- the self-referenced key fully, recursively, with a cycle guard
-- (`visiting`), converges to the same result as Perl's sort-order trick
-- without depending on key ordering.
expandInclusionsOnce = (text, sections, latin, own_key, ctx, visiting, callerfname) ->
    visiting = visiting or {}
    changed = false
    out = {}
    for line in text\gmatch "(.-)\n"
        filename, keyword, subs = matchInclusionLine line
        if filename
            changed = true
            keyword = (keyword and keyword != "") and keyword or own_key
            resolved_text = if filename == "" and sections[keyword] and sections[keyword] != "" and not visiting[keyword]
                visiting[keyword] = true
                t, c, d = sections[keyword], true, 0
                while c and d < MAX_INCLUSION_DEPTH
                    t, c = expandInclusionsOnce t, sections, latin, keyword, ctx, visiting, callerfname
                    d += 1
                visiting[keyword] = nil
                applyInclusionSubstitutions (t\gsub "\n+$", "\n"), subs
            else
                getLoadtimeInclusion sections, latin, filename, keyword, subs, ctx, callerfname
            for rl in resolved_text\gmatch "(.-)\n"
                table.insert out, rl
        else
            table.insert out, line
    table.concat(out, "\n") .. "\n", changed

-- setupstring()'s RESOLVE_ALL pass: expands "@..." inclusions in every
-- section except those matching /Commemoratio/ (occurrence()'s own
-- concern, resolved separately and specially). LectioE/Evangelium's
-- missa-only restriction doesn't apply here (this plugin is horas-only).
resolveSectionInclusions = (sections, latin, ctx) ->
    for key, text in pairs sections
        continue if key == "__preamble" or key\find "Commemoratio"
        depth = 0
        changed = true
        while changed and depth < MAX_INCLUSION_DEPTH
            text, changed = expandInclusionsOnce text, sections, latin, key, ctx
            depth += 1
        sections[key] = text
    sections

-- Ports rankname($lang) (horascommon.pl ~1918-2021): the human-readable
-- rank text shown after "~" in the real headline (setheadline(): "<winner
-- name> ~ <rankname>"). Reads the WINNER's own plain (non-monthday-merged)
-- Rank name via a fresh setupstring() call -- exactly what real Perl does
-- (`setupstring('Latin', $winner)`), distinct from `winnerRankText`'s own
-- monthday-merged name used for the headline's own first half.
--
-- `[Festa]`/`[Festa] (rubrica 196)` (Psalterium/Comment.txt) is read via
-- the bare key "Festa": setupstring.parseFile's own header-condition
-- handling (see its own doc comment) already picks the rubrica-196
-- variant over the base one for our target version, matching real Perl's
-- own %t = setupstring($lang, 'Psalterium/Comment.txt') + $t{Festa} --
-- no separate rubrica-suffix lookup needed here.
--
-- Only the branches live for our fixed "Rubrics 1960 - 1960" target are
-- ported (every version =~ /Trident|Divino|cist|1955/ branch, the historic
-- "07-04" Independence-Day oddity, and the "$commune =~ /C10/" BMV-Sabbato
-- workaround branch -- itself a documented pre-DA-fix leftover the real
-- code comments call unreliable -- are all dead for 196x and skipped, not
-- guessed). The whole pre-1960 "Dominica" branch (`$version !~ /196/`)
-- is likewise dead for us -- Sunday headlines under 196x fall through to
-- the plain-rank path below instead, verified against real epubgen2 output
-- (2026-10-04's "Dominica XIX Post Pentecosten ~ II. classis" comes from
-- ranktable[5], not a Sunday-specific table).
--
-- Returns the rank name text, or nil if winnerPath is empty/unreadable.
occurrence.decideRankName = (latin, ctx, winnerPath, rank, dayofweek, hora) ->
    return nil unless winnerPath and winnerPath != ""
    _, latrank = occurrence.readSanctoralRank latin, winnerPath, ctx
    return nil unless latrank
    lname = (latrank[1] or "")\lower!
    festa_text = occurrence.readResolvedSection latin, "Psalterium/Comment", "Festa", ctx
    ranktable = splitAll (rtrim (festa_text or "")), "\n"
    return nil unless #ranktable > 0
    vigilia = rtrim (occurrence.readResolvedSection(latin, "Psalterium/Comment", "Vigilia", ctx) or "")
    classis = rtrim (occurrence.readResolvedSection(latin, "Psalterium/Comment", "classis", ctx) or "")
    dies_octavae = rtrim (occurrence.readResolvedSection(latin, "Psalterium/Comment", "Dies Octavæ", ctx) or "")
    lower_winner = winnerPath\lower!
    n = tonumber(rank) or 0

    excluded = lname\find("die", 1, true) or lname\find("feria", 1, true) or lname\find("sabbato", 1, true) or lname\match("^in octava")
    pasc17 = lower_winner\find "pasc[07]%-[1-6]"

    if (not excluded) and ((not pasc17) or dayofweek == 0)
        i = math.floor n
        rankname = ranktable[i + 1]
        if lname\find "vigilia epi"
            rankname = "#{ranktable[3]} #{vigilia} II. #{classis}"
        elseif lname\match("^in vigilia") and n <= 2.5
            rankname = ranktable[2]
        rankname
    elseif pasc17
        "#{dies_octavae} I. #{classis}"
    elseif lower_winner\find "pasc6%-6"
        ranktable[7]
    elseif lower_winner\find "pasc5%-3"
        ranktable[6]
    elseif ctx.month == 12 and ctx.day > 16 and ctx.day < 25 and dayofweek != 0
        ranktable[6]
    else
        i2 = (n == 4.9) and 5 or math.floor(n)
        ranktable[i2 + 1]

-- Reads a Sancti office file's Rank field via checkLatinFile + setupstring,
-- exactly matching occurrence()'s `if (checklatinfile(\$sfile)) { %saint =
-- %{setupstring('Latin', $sname)}; ... }` for the Sanctoral side (setupstring
-- is what Perl uses there — no officestring/monthday quirk to worry about).
--
-- Returns (resolved_name, rank_array) or (nil, nil) if the file doesn't
-- exist anywhere in the OCist/OSB/Roman fallback chain. rank_array is the
-- Rank field split on ";;" (name, adjective class, numeric rank, extra...).
occurrence.readSanctoralRank = (latin, file, ctx) ->
    resolved = office.checkLatinFile latin, file
    return nil, nil unless resolved
    sections = setupstring.setupstring (latin\read resolved .. ".txt"), ctx
    sections = resolveWholeFileInclusion latin, sections, ctx, 0
    rank_text = rtrim sections.Rank or ""
    resolved, splitAll(rank_text, ";;")

-- Codex n. 32 : « Vigilia III classis est vigilia S. Laurentii. Haec vigilia
-- praefertur diebus liturgicis IV classis ; et, si impeditur, commemoratur ».
-- Le n. 33 ne l'omet que dans une dominique, dans une fête de I classe, ou
-- quand la fête qu'elle précède est transférée ou réduite à une
-- commémoration. La table Transfer de DO porte pourtant, taguée 1960,
-- « 08-09=08-09cc » (Transfer/e.txt) : elle remplace l'office propre du
-- 9 août (la vigile, III classe) par le fichier de commémoration du même
-- jour (S. Romain), que sainte Marie au sabbat écarte ensuite (n. 78). DO
-- partage ce défaut ; le Codex fait foi ici.
--
-- Restaure donc la vigile quand la translation du jour se borne à promouvoir
-- une commémoration déjà inscrite au calendrier de ce même jour (le seul cas
-- de ce genre dans les tables 1960) et que l'office propre est une vigile de
-- III classe. Retourne nil quand l'office résolu doit être conservé, sinon
-- (nom, rang, commémorations) rétablis depuis le calendrier du jour.
occurrence.restoreThirdClassVigil = (latin, ctx, version, sfile, commemoentries) ->
    return nil unless sfile and sfile != ""
    sday = date.getSday ctx.month, ctx.day, ctx.year
    raw = directorium.getFromDirectorium "kalendar", version, sday
    return nil unless raw != ""
    entries = {}
    for entry in raw\gmatch "[^~]+"
        table.insert entries, entry
    own = table.remove entries, 1
    return nil unless own
    own_path = addSanctiPrefix own, version
    return nil if own_path == sfile

    -- La translation doit se borner à l'une des commémorations du jour.
    promoted = false
    for entry in *entries
        promoted = true if addSanctiPrefix(entry, version) == sfile
    return nil unless promoted

    own_name, own_rank = occurrence.readSanctoralRank latin, own_path, ctx
    return nil unless own_name and own_rank
    adjective = (own_rank[2] or "")\lower!
    return nil unless adjective\find("vigil", 1, true) and tonumber(own_rank[3]) == 3

    restored = [addSanctiPrefix(e, version) for e in *entries]
    own_name, own_rank, restored

-- Same, for a Tempora file, via officestring()'s rules: the Advent-feria
-- rank tweak is applied, but NOT officestring's "monthday" merge (which
-- only affects Tempora/EpiN-* and Tempora/Pent06+ files — the seasonal
-- weeks whose Sunday number shifts with the date of the month rather than
-- with Easter — not yet ported; callers must avoid relying on this for
-- those files until it is).
occurrence.readTemporalRank = (latin, file, version, day, ctx) ->
    resolved = office.checkLatinFile latin, file
    return nil, nil unless resolved
    sections = setupstring.setupstring (latin\read resolved .. ".txt"), ctx
    sections = resolveWholeFileInclusion latin, sections, ctx, 0
    -- occurrence() reads the Temporal's Rank via officestring(), not
    -- plain setupstring() -- the monthday merge (mergeMonthday) must
    -- apply here too, not just when a section is read later for
    -- display, or a September Ember Saturday's real, higher Rank
    -- (Tempora/093-N.txt's own, merged in) never reaches the winner
    -- decision at all, wrongly leaving the un-merged Tempora/PentNN-D's
    -- own very low "Feria;;1" to trigger the "Sanctae Mariae Sabbato"
    -- substitution for a day that has a real proper office.
    sections = mergeMonthday sections, latin, resolved, ctx
    rank_text = applyAdventFeriaTweak (rtrim(sections.Rank or "")), version, day
    resolved, splitAll(rank_text, ";;")

-- Ports the minimal "$winner = $sname / $winner = $tname" core of
-- occurrence()'s two branches (the `if ($sanctoraloffice) { ... } else {
-- # winner is Tempora ... }` split, horascommon.pl ~423-580): which file
-- actually wins the day, its numeric rank, and its Vespers slot (1 = First
-- Vespers only, 2 = no Vespers, 3 = Second Vespers).
--
-- NOT ported: $officename (the human-readable "Tempora: ..."/"Commemoratio:
-- ..." headline text), $commune/extract_common (Commune-office selection
-- for saints without a full proper), the transferred-vigil substitution on
-- the Temporal side, and svesp's "restrict II. Vespers" exceptions (tvesp's
-- own rule — a plain Vespera/Completorium test — has no such exceptions
-- and is ported in full; svesp is passed in already resolved by the
-- caller). All of that is commemoration/text-assembly territory.
--
-- Returns (winner_name, rank, vespera): winner_name is tname/sname
-- (without ".txt"), rank the winning office's numeric Rank, vespera 1/2/3.
occurrence.decideWinner = (sanctoraloffice, tname, trank, tvesp, sname, srank, svesp) ->
    if sanctoraloffice
        sname, tonumber(srank[3]), svesp
    else
        tname, tonumber(trank[3]), tvesp

-- Ports climit1960($c) (horascommon.pl ~1722): whether a candidate
-- commemoration `c` (a Sancti/Tempora path, with or without ".txt") is
-- allowed given the day's actual winner, rubric set, hora and rank — used
-- by the (not yet ported) commemoration-selection logic to filter/limit
-- candidates under the 1960 rubrics. Returns 0 (not allowed), 1 (allowed),
-- or 2 (allowed, limited — the original's three-way, not just a boolean).
--
-- winner/c: paths as occurrence() carries them (Sancti/Tempora/Commune,
-- with or without ".txt" — stripped internally since readSanctoralRank
-- takes bare paths and does its own checkLatinFile resolution, exactly as
-- Perl's setupstring() does via checklatinfile()).
occurrence.climit1960 = (c, winner, version, hora, rank, latin, ctx) ->
    return 0 unless c and c != ""
    return 1 unless version\find("196", 1, true) and c\lower!\find("sancti", 1, true)

    stripTxt = (p) -> (p\gsub "%.txt$", "")
    c, winner = stripTxt(c), stripTxt(winner)

    return 0 if c\find("7%-16") and winner\find "C10"

    _, wrank = occurrence.readSanctoralRank latin, winner, ctx
    wrank_name = wrank and wrank[1] or ""
    return 1 unless winner\lower!\find("tempora", 1, true) or winner\find "C10"

    _, crank = occurrence.readSanctoralRank latin, c, ctx
    r2 = crank and tonumber(crank[3]) or 0

    lower_hora = hora\lower!
    vesp_or_comp = lower_hora\find("vespera", 1, true) or lower_hora\find("completorium", 1, true)

    if wrank_name\lower!\find "dominica"
        return 1 if (not vesp_or_comp and r2 >= 5) or r2 >= 6
        return 1 if lower_hora\find("laudes", 1, true) and r2 >= 5 and rank < 6
    elseif r2 >= 6
        return 1
    elseif r2 > 1
        return 2
    0

-- Reads a single section of a file with whole-file and per-section "@..."
-- inclusions resolved (setupstring()'s default RESOLVE_ALL behaviour, for
-- one key rather than every key — cheaper, and all a caller usually wants).
-- Returns the resolved text (nil if the file or section doesn't exist).
occurrence.readResolvedSection = (latin, file, key, ctx) ->
    sections = loadResolvedSections latin, file, ctx
    return nil unless sections and sections[key]
    depth = 0
    text = sections[key]
    changed = true
    while changed and depth < MAX_INCLUSION_DEPTH
        text, changed = expandInclusionsOnce text, sections, latin, key, ctx, nil, file
        depth += 1
    text

-- Ports the commemoration-selection decision (data only, not $officename's
-- headline text) from occurrence()'s `if ($sanctoraloffice) { ... }`
-- branch (horascommon.pl ~440-472): when the Sanctoral office wins the
-- day, what — if anything — gets commemorated alongside it.
--
-- trank/srank: as elsewhere, 1-indexed {name, adjective, rank, extra...}.
-- tname/sname/winner: resolved file paths (no ".txt"). commemoentries: the
-- array from occurrence.resolveFiles (already Sancti-prefixed, sfile
-- itself already shifted off).
--
-- Returns (commemoratio, comrank, cvespera, commemoentries'): the
-- commemorated file (or "" for none), its numeric rank (0 for none), its
-- Vespers slot (nil for none), and commemoentries with the commemorated
-- file prepended when the decision came from the Tempora-outranks-enough
-- branch (branches 1 and 2 mutate it; branch 3 and the "none" case don't).
--
-- The `elsif ($transfered)` branch is not separately ported, but needs no
-- extra code: for the data this function returns, it's identical to the
-- final "else" case below (commemoratio = '', comrank = 0 either way — the
-- branch exists only to compute $officename[2]'s "Transfer: ..." text,
-- which this function doesn't produce, same as every other branch).
-- NOT ported: $officename[2] (the "Commemoratio: ..."/"Transfer: ..."
-- headline text) for every branch.
occurrence.decideCommemoration = (latin, ctx, winner, hora, trank, tname, tvesp, srank, sname, svesp, version, commemoentries) ->
    lower_hora = hora\lower!
    lower_version = version\lower!
    trank3 = tonumber(trank[3]) or 0
    srank3 = tonumber(srank[3]) or 0

    if winner\find("01%-12t") and lower_hora\find("laudes", 1, true)
        entries = { "Sancti/01-06" }
        for e in *commemoentries
            table.insert entries, e
        return "Sancti/01-06", 5.6, nil, entries

    threshold = srank3 >= 5 and 2.1 or 1.5
    cist_exception = lower_version\find("cist", 1, true) and trank3 == 1.15
    sanguis_cor_exception = (srank[1] or "")\find("Sangu", 1, true) and (trank[1] or "")\match "Cor[dp]"
    if (srank3 < 7 and not sname\find "01%-01") and (trank3 >= threshold or cist_exception) and not sanguis_cor_exception
        entries = { tname }
        for e in *commemoentries
            table.insert entries, e
        return tname, trank3, tvesp, entries

    if commemoentries[1]
        transferedC = commemoentries[1]
        _, cr = occurrence.readSanctoralRank latin, transferedC, ctx
        comrank = cr and tonumber(cr[3]) or 0
        return transferedC, comrank, svesp, commemoentries

    "", 0, nil, commemoentries

-- Ports the commemoration-selection decision (data only, not $officename's
-- headline text or the $laudesonly text fragment) from occurrence()'s
-- "# winner is Tempora" branch (horascommon.pl ~604-680): when the Tempora
-- office wins the day, what — if anything — gets commemorated alongside it.
--
-- Params mirror decideCommemoration's; vespera is the winning Tempora
-- office's Vespers slot (tvesp); tempora_rule is %tempora's Rule field
-- (empty string if none).
--
-- Returns (commemoratio, comrank, cvespera, commemoentries').
--
-- Same note as decideCommemoration's: the `elsif ($transfered)` branch
-- needs no extra code here either (identical data outcome to the final
-- "else"). NOT ported: $officename[2]/$laudesonly (headline text) for
-- every branch.
occurrence.decideCommemorationTemporal = (latin, ctx, winner, hora, missa, day, vespera, srank, sname, trank, tname, tempora_rule, version, svesp, commemoentries) ->
    lower_hora = hora\lower!
    lower_rule = (tempora_rule or "")\lower!
    rule_forbids = (lower_rule\find("omit", 1, true) and lower_rule\find("commemoratio", 1, true)) or lower_rule\find "no commemoratio"

    srank3 = tonumber(srank[3]) or 0

    -- Codex nn. 68 d-e et 69 : le dimanche dans l'octave de Noël est toujours
    -- célébré avec la commémoration de la fête qui tombe ce jour-là ; le
    -- n. 68 fixe celle des 29 décembre (S. Thomas de Cantorbéry) et
    -- 31 décembre (S. Sylvestre), et le n. 94 la veut à son propre jour.
    -- Le n. 111 b, qui ne laisse aux dimanches de II classe qu'une
    -- commémoration de fête de II classe, ne l'écarte donc pas : on la rend
    -- aux Laudes, comme le veut le n. 69.
    if lower_hora\find("laudes", 1, true) and (version\find("196", 1, true) != nil) and
        ctx.month == 12 and (ctx.day == 29 or ctx.day == 31) and sname and srank3 > 0
        entries = { sname }
        for e in *commemoentries
            table.insert entries, e
        return sname, srank3, svesp, entries

    -- Codex 1960, Variationes in calendario n. 5 l et n. 108 : les Sept
    -- Douleurs de la B.V.M. (vendredi après le Ier dimanche de la Passion)
    -- sont réduites à une commémoration ordinaire, due aux Laudes
    -- seulement. resolveFiles a donné l'office à la férie
    -- (Tempora/Quad5-5Feria) ; la commémoration est l'office des Sept
    -- Douleurs lui-même (Tempora/Quad5-5), dont l'antienne, le verset et
    -- l'oraison sont alors rendus par renderCommemoratio.
    if lower_hora\find("laudes", 1, true) and (version or "")\find("196", 1, true) and
        winner == "Tempora/Quad5-5Feria"
        _, cr = occurrence.readSanctoralRank latin, "Tempora/Quad5-5", ctx
        comrank = cr and tonumber(cr[3]) or 0
        entries = { "Tempora/Quad5-5" }
        for e in *commemoentries
            table.insert entries, e
        return "Tempora/Quad5-5", comrank, svesp, entries

    if (winner\find "Epi1%-0a") or (winner\find("Epi1%-0") and version\lower!\find "altovadensis")
        if lower_hora\find("laudes", 1, true) or (vespera == 3 and day != 12)
            entries = { "Sancti/01-06" }
            for e in *commemoentries
                table.insert entries, e
            return "Sancti/01-06", 5.6, nil, entries

    if srank3 != 0 and not rule_forbids
        cl = occurrence.climit1960 sname, winner, version, hora, srank3, latin, ctx
        if cl != 0
            if lower_hora\find("laudes", 1, true) or missa or cl == 1
                entries = { sname }
                for e in *commemoentries
                    table.insert entries, e
                return sname, srank3, svesp, entries
            -- climit1960 was truthy but the inner gate wasn't (Vespera/
            -- Completorium, not missa, climit1960==2): Perl's `elsif`
            -- still takes this branch (so falls no further, no `$comrank
            -- = 0` from a sibling branch either) -- it just never
            -- assigns $commemoratio/$comrank at all this call, so they
            -- keep whatever value the OTHER occurrence() call in this
            -- same concurrence() pair already left in the shared globals.
            -- Real production always computes tomorrow's occurrence()
            -- first, so for hora=Vespera/Completorium (the only horas
            -- concurrence() ever runs for) that's always tomorrow's own
            -- final $comrank/$commemoratio leaking into today's. Ported
            -- faithfully via a `pending` sentinel (nil commemoratio) that
            -- occurrence.today resolves against `tomorrow`'s own result
            -- once it's computed -- NOT a plain "", 0 default (a prior,
            -- reverted attempt at a similar cross-day inheritance rule,
            -- applied at the wrong/broader level, regressed the sweep;
            -- this one is scoped to exactly this one Perl branch).
            return nil, nil, nil, commemoentries

    if commemoentries[1] and not rule_forbids
        transferedC = commemoentries[1]
        cl = occurrence.climit1960 transferedC, winner, version, hora, srank3, latin, ctx
        if cl != 0
            _, cr = occurrence.readSanctoralRank latin, transferedC, ctx
            comrank = cr and tonumber(cr[3]) or 0
            return transferedC, comrank, svesp, commemoentries
        return "", 0, nil, {}

    "", 0, nil, commemoentries

-- Top-level orchestration: everything ported so far, chained together for
-- one day/hora. Not occurrence() itself (still missing $officename text,
-- the `elsif ($transfered)` commemoration branch, concurrence(),
-- precedence()) but the first entry point that answers "what wins today,
-- and what (if anything) is commemorated with it" end to end.
--
-- Internal: occurrence()'s own "sort out occurrence between sanctoral and
-- temporal" decision for a single day (horascommon.pl ~20-580), *without*
-- the 2nd-Vespers concurrence() adjustment — exactly what occurrence()
-- itself computes (occurrence() never calls concurrence(); only the
-- top-level Vespera/Completorium dispatcher does, once, after calling
-- occurrence() for both today and tomorrow). Used by occurrence.today()
-- below for the requested day and, when the hora needs it, for tomorrow.
--
-- Returns nil if neither a Temporal nor a Sanctoral file could be resolved
-- at all (should not happen with real data, but the fixture/download could
-- be incomplete), else a table: { winner, rank, vespera, commemoratio,
-- comrank, sanctoraloffice, winnerRule, winnerRankText, wrank0, trank0,
-- temporaRule }, winner/commemoratio without ".txt". The extra fields past
-- `sanctoraloffice` only exist to feed concurrence.moon's decisions and are
-- not otherwise meaningful to callers.
-- Ports the live-for-1960/1962 sub-clauses of occurrence()'s "restrict
-- II. Vespers" block (horascommon.pl ~224-238, the `elsif ($hora =~
-- /(Vespera|Completorium)/i)` branch, only reached when NOT computing
-- for tomorrow): whether the Sanctoral candidate must be dropped
-- entirely before deciding sanctoraloffice, because a Simplex-or-below
-- saint has no Second Vespers when a Temporal office exists (except the
-- 7-12 January Epiphany-octave exception), or because it's a vigil not
-- kept this year (the S. Laurentii 9 August exception aside).
--
-- NOT ported (dead for our 196x-only, non-Trident/1955/1963/Monastic
-- target, verified by reading each guard): the pre-196x "No secunda
-- Vespera" Rule check, the pre-1960/Trident All Souls' Completorium
-- override, and the 1955/Monastic-Divino/1963 Semiduplex-reduction
-- clause.
occurrence.restrictSecondVespers = (srank, sname, trankExists, hora, day, month, version, dayofweek) ->
    lower_hora = (hora or "")\lower!
    return false unless lower_hora\find("vespera", 1, true) or lower_hora\find("completorium", 1, true)
    return false unless srank and srank[3]
    srank2 = tonumber(srank[3]) or 0
    combined = table.concat(srank, ";;")\lower!

    return true if combined\find("vigilia", 1, true) and not (sname or "")\find "08%-09"
    return true if srank2 < 2 and trankExists and not (month == 1 and day > 6 and day < 13)
    -- Codex Rubricarum 1960, Variationes in Breviario n. 58 : les Vêpres
    -- des défunts (transférées au 2 nov.) « si concurrant cum dominica ...
    -- Officium Commemorationis omnium Fidelium defunctorum cessat post
    -- Nonam ». Un 2 nov. samedi, les Vêpres du dimanche suivant concurrent
    -- (n. 13) : l'office des défunts s'arrête après None. Porté depuis
    -- horascommon.pl:350-358 (trace warn() sur une copie : 1940-11-02
    -- Vespera, dayofweek=6, srank="In Commemoratione Omnium Fidelium
    -- Defunctorum", @commemoentries vide).
    return true if (version or "")\find("196", 1, true) and month == 11 and day == 2 and dayofweek == 6 and combined\find("omnium fidelium defunctorum", 1, true)
    false

-- Ports the FIRST branch of the if/elsif chain whose `elsif` is
-- clearTemporalForFestumDomini below (horascommon.pl, reference branch
-- numbering ~362-383): the mirror-image rule, clearing the SANCTORAL
-- side (plus @commemoentries) when the Temporal office outranks it so
-- far that nothing of the saint -- not even a commemoration -- survives.
-- Found live on 2026-03-27 (Feria Sexta infra Hebdomadam Passionis, whose
-- temporal office is I class in the reference calendar): real Perl reaches
-- the commemoration code with
-- $sname empty, this port still commemorated S. Ioannis Damasceni
-- (Sancti/03-27, III. classis). Confirmed by a temporary warn() in a
-- worktree copy of horascommon.pl run through epubgen2's CGI path.
--
-- Faithful notes:
--  * clause 2's `$srank[2] =~ /infra octavam|.../` is a real Perl bug --
--    $srank[2] is the numeric rank, never that text -- so that
--    sub-clause is dead. Kept inert here rather than "fixed".
--  * clause 3's `nooctnat()` is horascommon.pl ~2170:
--    version =~ /19(55|6)/ && (month < 12 || day < 25).
occurrence.clearSanctoralForTemporal = (trank, srank, version, dayofweek, month, day) ->
    trank2 = tonumber(trank[3]) or 0
    srank2 = tonumber(srank[3]) or 0
    trank_str = table.concat(trank, ";;")
    srank_str = table.concat(srank, ";;")\lower!
    is_19x = (version or "")\find("19") and ((version\find "1955") or (version\find "196"))

    -- $trank !~ /Dominica(?!.*Trinitatis)|Feria|Sabbato|In Octava/i
    lower_trank = trank_str\lower!
    dominica_at = lower_trank\find "dominica"
    dominica_hit = dominica_at and not lower_trank\find("trinitatis", dominica_at)
    trank_is_plain = not (dominica_hit or lower_trank\find("feria") or lower_trank\find("sabbato") or lower_trank\find("in octava"))

    nooctnat = is_19x and (month < 12 or day < 25)

    return true if trank2 >= (is_19x and 6 or 7) and srank2 < 6
    return true if trank_is_plain and trank2 >= 6 and srank2 < 2.1
    -- (dead clause 2b, see note above)
    if is_19x
        return true if srank_str\find("vigil") and dayofweek == 0 and month < 12
        return true if (srank_str\find("infra octavam") or srank_str\find("in octava")) and nooctnat
    -- Codex nn. 68 d-e et 69 : le dimanche dans l'octave de Noël se célèbre
    -- toujours avec la commémoration de la fête qui tombe ce jour-là, et le
    -- n. 68 fixe celle des 29 et 31 décembre (S. Thomas de Cantorbéry,
    -- S. Sylvestre). La restriction des commémorations sur un dimanche de
    -- II classe (n. 111 b) ne les écarte donc pas : le côté sanctoral n'est
    -- pas vidé ici, la décision de commémoration les retient ensuite.
    christmas_octave_fixed = month == 12 and (day == 29 or day == 31)
    if ((version or "")\find "1960") and not christmas_octave_fixed
        return true if dayofweek == 0 and ((trank2 >= 6 and srank2 < 6) or (trank2 >= 5 and srank2 < 5))
    false

-- Ports occurrence()'s temporal-clearing rule (horascommon.pl ~268-287,
-- a SIBLING if/elsif chain to restrictSecondVespers' own block, both
-- nested directly inside `if (checklatinfile($sfile))` -- unlike
-- restrictSecondVespers this one is NOT gated on hora (fires for Laudes
-- too, not just Vespera/Completorium) and NOT gated on `not tomorrow`
-- (clearing an already-empty trank on the tomorrow=1 path is a harmless
-- no-op there, so applying it unconditionally is faithful either way).
-- When a rank->=6 (Duplex I. cl.) Sanctoral office -- or a rank>=5
-- "Festum Domini" (Feast of the Lord) one -- outranks/replaces a Sunday
-- or lesser Temporal office, the Temporal side is discarded outright
-- (no commemoration of it is ever possible), rather than left for the
-- later commemoration-decision code to (wrongly) still commemorate.
-- Found via a real end-to-end trace (a temporary `warn()` in a working
-- copy of horascommon.pl, run through standalone/tools/epubgen2's real
-- CGI pipeline, reverted after) on 30/10/1960 (Christi Regis, transferred
-- to the last Sunday of October, `Sancti/10-DUr.txt`): real Perl shows
-- @trank empty by the time the commemoration-decision code runs, which
-- this port's occurrence.moon had no equivalent of, wrongly commemorating
-- the outranked Sunday (comrank=5) instead of correctly showing none
-- (comrank=0) -- one of the residual concurrence() clusters documented
-- in docs/agents/todo.md.
occurrence.clearTemporalForFestumDomini = (srank, trank, version, dayname0, festumDomini) ->
    return false unless (version or "")\find("196", 1, true)
    srank2 = tonumber(srank[3]) or 0
    trank2 = tonumber(trank[3]) or 0
    is_dominica = (trank[1] or "")\lower!\find("dominica", 1, true) != nil

    cond1 = srank2 >= 6 and trank2 < 6 and not (trank2 == 2.1 or trank2 == 3.9 or trank2 == 4.9 or is_dominica)
    cond2 = is_dominica and not (dayname0 or "")\lower!\find("nat1") and trank2 <= 5 and srank2 >= 5 and festumDomini
    cond1 or cond2

-- Ports precedence()'s `$C10` seasonal-suffix computation (horascommon.pl
-- ~1477-1483): which Officium parvum B.M.V. Commune variant applies —
-- Advent's own, January's (or 1 February), Epiphany/Lent's, Paschaltide's,
-- or the plain year-round one.
occurrence.decideC10 = (dayname0, month, day) ->
    dn = (dayname0 or "")\lower!
    suffix = if dn\find "adv"
        "a"
    elseif month == 1 or (month == 2 and day == 1)
        "b"
    elseif dn\find("epi") or dn\find("quad")
        "c"
    elseif dn\find "pasc"
        "Pasc"
    else
        ""
    "C10" .. suffix

-- Ports occurrence()'s "In Festo Sanctae Mariae Sabbato" block
-- (horascommon.pl ~326-348): on a Saturday where NEITHER side has a real
-- office (both Temporal and Sanctoral rank < 1.4), the Temporal slot is
-- replaced outright by the generic weekly B.M.V. Commune (C10, with its
-- own seasonal suffix) rather than left as whatever low-ranked Tempora
-- file was otherwise resolved — this runs *before* the sanctoral/
-- temporal decision (occurrence.decideSanctoralOffice below), so it's
-- this synthetic rank (1.3) that decides sanctoraloffice, not the
-- original (near-always-losing) trank. When the original trank was
-- specifically 1.15 ("Feria privilegiata"), that original Tempora file
-- is kept as a commemoration instead of simply discarded.
--
-- NOT ported: the `!$transfervigil` guard (real Perl's own
-- $transfervigil — the transferred-vigil-with-no-own-file case, see
-- resolveFiles's own doc comment). Confirmed dead for our target, not
-- just deferred: $transfervigil can only become truthy from a
-- Transfer/Stransfer table entry ending in "v" tagged for a 196x
-- version, and grepping the whole real corpus
-- (web/www/Tabulae/{Transfer,Stransfer}/*.txt) for `^[0-9-]+=[^;]*v;;`
-- tagged "196" finds zero matches -- so `!$transfervigil` is always true
-- in practice and never actually blocks this substitution; treating it
-- as always unset here is faithful, not a gap. Also drops the real
-- `(!$tommorow || ...)` clause entirely:
-- `$tommorow` is a genuine Perl typo (misspelled, assigned nowhere in
-- the whole file) — always undef, so `!$tommorow` is always true and
-- that whole disjunct never actually restricts anything; faithfully
-- reproduced by simply not gating on it. `$testmode` (an occurrence()
-- caller-mode flag for a Sanctoral-only probe, never 'Sanctoral' on
-- this port's own call path) is dropped for the same reason.
--
-- Found and verified via a real end-to-end trace (a temporary `warn()`
-- in a working copy of horascommon.pl, run through standalone/tools/
-- epubgen2's real CGI pipeline, reverted after) on 9/1/1960 (Vespera):
-- real Perl gives sanctoraloffice=false where this port, lacking this
-- block entirely, gave true.
--
-- Returns (trank, tname, commemoentries) — trank/tname replaced when the
-- block fires, commemoentries with the old tname unshifted onto it when
-- trank was 1.15, otherwise all three passed through unchanged.
-- Also ports the block's own `$scriptura = $tname unless $tomorrow`
-- (horascommon.pl ~338, the first line inside this same `if` body): the
-- day's pre-substitution Temporal file, kept as the "Scriptura:" header
-- source (precedence()'s `$dayname[2] = "Scriptura: $scriptura{Rank}..."`,
-- horascommon.pl ~1598-1604) even though the winning office becomes the
-- C10 Commune -- confirmed via a live `warn()` trace on a working copy of
-- horascommon.pl through EofficiumXhtml.pl (2026-04-18, Sanctæ Mariæ
-- Sabbato, IV. classis): real epubgen2 shows "Scriptura:" in every hour's
-- header there, sourced from this exact assignment. Returns nil as the
-- 4th value (no scriptura) when the block doesn't fire or `tomorrow` is
-- truthy, matching the real `unless $tomorrow` guard.
occurrence.applySanctaeMariaeSabbato = (dayofweek, trank, tname, srank, dayname0, month, day, commemoentries, tomorrow=false) ->
    return trank, tname, commemoentries, nil, false unless dayofweek == 6
    trank2 = tonumber(trank[3]) or 0
    srank2 = tonumber(srank[3]) or 0

    -- Codex n. 23 : « Dies a 7 ad 12 ianuarii sunt feriae temporis Epiphaniae
    -- Domini ». Le n. 64 a supprimé l'octave de l'Épiphanie, et la Tabella
    -- (n. 91, n° 28) range ces féries parmi les jours de IV classe : le
    -- n. 78 y veut donc sainte Marie au sabbat. DO leur attribue 1.2, sauf
    -- au 12 janvier où son [Rank] porte 1.8, au-dessus du seuil 1.4 de la
    -- rubrique propre du Bréviaire. On reconnaît la férie à son adjectif de
    -- [Rank] (« Feria ») et à la fenêtre 7-12 janvier que fixe le n. 23,
    -- jamais au seul numéro de rang ni à une fête d'un autre jour.
    epiphany_feria = month == 1 and day >= 7 and day <= 12 and
        (srank[2] or "")\lower!\find("feria", 1, true) and srank2 < 3
    return trank, tname, commemoentries, nil, false unless trank2 < 1.4 and (srank2 < 1.4 or epiphany_feria)

    -- Le scripturaPath doit conserver le fichier temporel original (tname)
    -- même après substitution du C10, pour que le fallback Responsory
    -- dans occurrence.previewMatinsResponsory fonctionne.
    scriptura_path_fallback = (not tomorrow) and tname or nil

    commemoentries = [e for e in *commemoentries]
    if trank2 == 1.15 and tname
        table.insert commemoentries, 1, tname

    c10 = occurrence.decideC10 dayname0, month, day
    { "Sanctæ Mariæ Sabbato", "Simplex", "1.3", "vide #{c10}" }, "Commune/#{c10}", commemoentries, scriptura_path_fallback, true

decideDay = (latin, version, day, month, year, hora, weekname, dayofweek, is_tomorrow, winner_only=false) ->
    tfile, sfile, commemoentries = occurrence.resolveFiles day, month, year, version, weekname, dayofweek, latin

    ctx = { :version, :day, :month, :year, :dayofweek, :hora, missa: false, dayname: { weekname, "", "" } }

    tname, trank = occurrence.readTemporalRank latin, tfile, version, day, ctx
    sname, srank = occurrence.readSanctoralRank latin, sfile, ctx
    restored_name, restored_rank, restored_comm = occurrence.restoreThirdClassVigil latin, ctx, version, sfile, commemoentries
    if restored_name
        sfile, sname, srank = restored_name, restored_name, restored_rank
        commemoentries = restored_comm
    return nil unless tname or sname
    trank or= {}
    srank or= {}
    -- Captured here, before applySanctaeMariaeSabbato below can replace
    -- `trank`/`tname` with the synthetic C10 Commune office -- needed so
    -- $officename's "Scriptura: <name>" line (see temporaLine in
    -- plugin.moon) can still name the pre-substitution Temporal file on
    -- Sanctae Mariae Sabbato days. Deliberately NOT preserved across
    -- clearTemporalForFestumDomini below: real Perl's own $trank[0] gate
    -- (horascommon.pl ~622, "$hora =~ /matutinum/i ... && $trank[0]")
    -- reads @trank AFTER that clearing runs, so when it fires @trank is
    -- genuinely empty there and the "Tempora: ..." line does not appear
    -- at all -- confirmed via a live `warn()` trace (temporary, in a
    -- working copy of horascommon.pl, through standalone/tools/epubgen2)
    -- on 2026-09-03 (S. Pius X, I. classis, srank[2]=6 vs the plain feria
    -- Tempora/Pent14-4.txt's trank[2]=1): trank0="" at the $trank[0] gate,
    -- so officename[2] is never set to "Tempora: ..." there -- matching
    -- real epubgen2's header, which carries no such line for that date.
    -- (A prior version of this comment/code claimed the opposite -- that
    -- real epubgen2 shows "Tempora: Feria Quinta..." on 2026-09-03 --
    -- verified false by the same live trace; corrected here.)
    originalTrankName = trank[1]
    originalTname = tname
    rawOriginalTrankName = originalTrankName
    rawOriginalTname = originalTname

    if not is_tomorrow and occurrence.restrictSecondVespers srank, sname, (tname != nil), hora, day, month, version, dayofweek
        sname, srank = nil, {}

    saint_rule = sname and (occurrence.readResolvedSection latin, sname, "Rule", ctx) or ""
    festum_domini = saint_rule\lower!\find("festum domini", 1, true) != nil

    if sname and occurrence.clearSanctoralForTemporal trank, srank, version, dayofweek, month, day
        sname, srank, saint_rule, festum_domini, commemoentries = nil, {}, "", false, {}

    if sname and occurrence.clearTemporalForFestumDomini srank, trank, version, weekname, festum_domini
        -- Faithful to the real block (horascommon.pl ~306-310): it clears
        -- $tname/@trank/%tempora only -- @commemoentries is untouched,
        -- so a kalendar-listed transferred commemoration (e.g. Sancti/
        -- 01-19o for 19/1) can still surface via decideCommemoration's
        -- own commemoentries[1] branch. A prior version of this port
        -- wrongly cleared it here too, silently dropping real
        -- commemorations/comrank for such dates.
        tname, trank = nil, {}
        -- Real Perl's $trank[0] gate for the "Tempora: ..." officename
        -- line (see this function's own doc comment above) reads @trank
        -- after this same clearing -- so the pre-clear name must not
        -- survive into trank0 either.
        originalTrankName, originalTname = nil, nil

    -- December 24th case: ensure Dominica IV Adventus wins its 1st Vespers
    -- (horascommon.pl:314-320). On the TOMORROW's turn (is_tomorrow true),
    -- if the date is December 24th, clear the sanctoral office so the
    -- temporal office can win. This matches Perl's original intent which
    -- tests $month/$day = 12/23 inside an if ($tomorrow) block.
    if is_tomorrow and month == 12 and day == 24
        sname, srank, saint_rule = nil, {}, ""

    trank, tname, commemoentries, scripturaSabbato, sabbatoSubstituted = occurrence.applySanctaeMariaeSabbato dayofweek, trank, tname, srank, weekname, month, day, commemoentries, is_tomorrow

    -- Codex n. 78 : le samedi où l'on rencontre l'office d'une férie de
    -- IV classe, on fait de sainte Marie ; la férie est remplacée, non
    -- commémorée (DO ne commémore pas non plus la férie du Temps qu'il
    -- remplace). Quand la férie vient du sanctoral — les féries du temps
    -- de l'Épiphanie, Sancti/01-07 à 01-12, et non le fichier du Temps —
    -- elle survivrait sinon comme commémoration du jour ; on l'écarte ici
    -- en laissant intactes les commémorations propres du même jour.
    if sabbatoSubstituted and (srank[2] or "")\lower!\find("feria", 1, true)
        sname, srank = nil, {}

    sanctoraloffice, srank3 = occurrence.decideSanctoralOffice trank, srank, {
        :version, dayname0: weekname, festumDomini: festum_domini, missa: false
    }
    srank[3] = srank3

    lower_hora = hora\lower!
    is_vesp_or_comp = (lower_hora\find("vespera", 1, true) or lower_hora\find("completorium", 1, true)) and true or false
    -- Faithful quirk (horascommon.pl ~127-131, ~197-200): occurrence()
    -- called with tomorrow=1 always uses tvesp = svesp = 1, regardless of
    -- hora -- unrelated to the hora-based 2/3 rule used for "today". NOT
    -- ported: the narrow tomorrow=1-only rank/data tweaks around it (All
    -- Souls' day Nov 1-2 edge cases, the Dec 23 Advent-Sunday guard) --
    -- rare edge cases, unlike this tvesp/svesp rule which affects every
    -- date pair.
    tvesp = is_tomorrow and 1 or (is_vesp_or_comp and 3 or 2)
    svesp = is_tomorrow and 1 or (is_vesp_or_comp and 3 or 2)

    winner, rank, vespera = occurrence.decideWinner sanctoraloffice, tname, trank, tvesp, sname, srank, svesp
    return nil unless winner

    -- transfers.moon only needs the precedence result, not the
    -- commemoration/display data below: stop here when asked.  wrank0/wclass
    -- are the winner's own Rank fields, enough for the Trident-specific
    -- branch of createTransferTables.pl (unreachable for 1960).
    if winner_only
        wrank0 = (sanctoraloffice and srank[1] or trank[1]) or ""
        wclass = (sanctoraloffice and srank[2] or trank[2]) or ""
        return { :winner, :rank, :vespera, :sanctoraloffice, :wrank0, :wclass }

    temporaRule = tname and (occurrence.readResolvedSection latin, tname, "Rule", ctx) or ""

    commemoratio, comrank, _cvesp, commemoentriesLeft = if sanctoraloffice
        occurrence.decideCommemoration latin, ctx, winner, hora, trank, tname, tvesp, srank, sname, svesp, version, commemoentries
    else
        occurrence.decideCommemorationTemporal latin, ctx, winner, hora, false, day, tvesp, srank, sname, trank, tname, temporaRule, version, svesp, commemoentries

    -- decideCommemorationTemporal's "climit1960 truthy, inner gate false"
    -- branch returns commemoratio=nil as a "pending" sentinel (see its own
    -- comment): occurrence.today resolves this against `tomorrow`'s own
    -- result once computed. Defaults to "no commemoration" here so this
    -- table is always well-formed even for callers that never resolve it
    -- (e.g. occurrence.today for non-Vespera horas, which never computes
    -- a `tomorrow` at all).
    commemorationPending = commemoratio == nil
    commemoratio or= ""
    comrank or= 0

    winnerRule = occurrence.readResolvedSection(latin, winner, "Rule", ctx) or ""
    winnerRankText = occurrence.readResolvedSection(latin, winner, "Rank", ctx) or ""
    monthdaySuffix = occurrence.monthdayNameSuffix latin, winner, ctx
    if monthdaySuffix != ""
        fields = splitAll winnerRankText, ";;"
        fields[1] = (fields[1] or "") .. monthdaySuffix
        winnerRankText = table.concat fields, ";;"
    wrank0 = (sanctoraloffice and srank[1] or trank[1]) or ""
    wclass = (sanctoraloffice and srank[2] or trank[2]) or ""
    trank0 = originalTrankName or ""
    -- Same monthday name-suffix step as winnerRankText above, applied to
    -- the Temporal office's own name too -- needed for $officename's
    -- "Tempora: <name>" informational line (below/at the render site),
    -- which quotes the Temporal office by name when a Sanctoral office
    -- wins outright with no formal commemoration BUT the Temporal side
    -- was not itself cleared by clearTemporalForFestumDomini above (that
    -- clearing blanks originalTrankName/originalTname too, so trank0 ends
    -- up "" and no line is shown for those dates -- see the doc comment
    -- where originalTrankName is first captured, above).
    if originalTname and trank0 != ""
        tempSuffix = occurrence.monthdayNameSuffix latin, originalTname, ctx
        trank0 ..= tempSuffix if tempSuffix != ""

    -- Raw (pre-clear) temporal name for concurrence, preserving the
    -- original temporal rank even when clearTemporalForFestumDomini
    -- has blanked originalTrankName. Used by concurrence() when
    -- evaluating whether tomorrow outranks today, mirroring Perl's
    -- $ctrank[0] which is copied before any clearing.
    trank0_raw = rawOriginalTrankName or ""
    -- Apply the same monthday name-suffix step to the raw value so
    -- that concurrence's lowercased comparison stays consistent with
    -- the display form.
    if rawOriginalTname and trank0_raw != ""
        tempSuffix = occurrence.monthdayNameSuffix latin, rawOriginalTname, ctx
        trank0_raw ..= tempSuffix if tempSuffix != ""

    -- $scriptura = $tname (horascommon.pl ~552, inside the `if
    -- ($sanctoraloffice)` branch, gated on `$rank < 7 && $trank[0]`): the
    -- day's own Temporal file, kept as the "continuous scripture reading"
    -- fallback source even when a Sanctoral office wins -- lectio()'s own
    -- "look for commune... else Scriptura for 1st nocturn" chain falls
    -- back to it when the winner has no Lectio1 of its own. NOT verified
    -- against a live Perl trace (the standalone `occurrence()` harness
    -- used elsewhere this session for verification hit the same
    -- `getweek`/priming fragility documented repeatedly in the design
    -- doc -- a direct transcription of the assignment statement instead,
    -- lower confidence than this port's usual bar; flag for a future
    -- epubgen2/warn()-based confirmation before relying on it further).
    scripturaPath = scripturaSabbato or (sanctoraloffice and occurrence.decideScripturaPath(rank, tname) or nil)

    { :winner, :rank, :vespera, :commemoratio, :comrank, :sanctoraloffice, :winnerRule, :winnerRankText, :wrank0, :wclass, :trank0, :trank0_raw, :temporaRule, :scripturaPath, :commemorationPending, commemoentries: commemoentriesLeft }

-- (month, day, year) of the day after (month, day, year), Gregorian.
nextDate = (month, day, year) ->
    ydays = date.dateToYdays(day, month, year) + 1
    year_len = date.leapyear(year) and 366 or 365
    if ydays > year_len
        1, 1, year + 1
    else
        d, m, y = date.ydaysToDate ydays, year
        m, d, y

-- The result of decideDay, unadorned (no concurrence): { winner, rank,
-- vespera, commemoratio, comrank, sanctoraloffice }.
stripDay = (d) -> winner: d.winner, rank: d.rank, vespera: d.vespera, commemoratio: d.commemoratio, comrank: d.comrank, sanctoraloffice: d.sanctoraloffice, scripturaPath: d.scripturaPath, trank0: d.trank0

-- Ports the top-level dispatch (horascommon.pl ~1487-1490): occurrence()
-- alone for any hora, but concurrence() — decideDay for both today and
-- tomorrow, then concurrence.moon's three-way dispatch — for Vespera or
-- Completorium. See concurrence.moon for what's ported of concurrence()
-- itself (its full data-decision logic, for 1960/1962) and what remains
-- out of scope everywhere in this port ($officename/$antecapitulum text).
--
-- Returns a table: { winner, rank, vespera, commemoratio, comrank,
-- sanctoraloffice }, winner/commemoratio without ".txt". nil if neither a
-- Temporal nor a Sanctoral file could be resolved for the requested day.
--
-- Faithful quirk preserved: `sanctoraloffice` always reflects *today's own*
-- decision, never tomorrow's, even when concurrence() swaps `winner` to
-- tomorrow's office (cases "vespera_sequenti"/"tomorrow_outranks" below) --
-- because concurrence() itself never reassigns Perl's $sanctoraloffice; it
-- keeps whatever occurrence()'s last call (always today's, called second)
-- left it as.
-- Applies precedence()'s post-concurrence refinements
-- (restrictCommemoration, duplex, Lauds scheme) to a raw {winner, rank,
-- vespera, commemoratio, comrank, sanctoraloffice} result. `winner` and
-- `commemoratio` are always either today's or tomorrow's own office in
-- every branch occurrence.today() builds (concurrence() never invents a
-- third path), so their Rule/Rank text usually come straight from
-- `today`/`tomorrow`'s already-resolved data — the fresh-read fallback
-- below is defensive, not expected to fire in practice.
-- Ports concurrence()'s "In Occurence (i.e. today): Simplex end after
-- None" rank filter (horascommon.pl ~1242-1268, the second half of the
-- `if ($vespera == 3)` branch, comment "sort out Simplex"). Decides
-- whether the day's own commemoration (occurrence.today's
-- `.commemoratio`/`.comrank`) must be dropped when today keeps 2nd
-- Vespers/Compline (`.vespera == 3`).
--
-- NOT ported: the paired "In Concurrence (i.e. tomorrow)" half just
-- above it in the Perl (~1213-1240, filters @ccommemoentries, tomorrow's
-- own commemorations by a different ranklimit) -- dead under 1960, whose
-- `|| $version =~ /1955|196/` term drops EVERY entry unconditionally, so
-- @ccommemoentries is always empty at 2nd Vespers. (Its 1st-Vespers
-- sibling, ~1440-1470, IS ported -- see
-- occurrence.commemorationKeptAtFirstVespers.) Also not ported: the
-- Tempora-specific skip clause
-- (~1252, drops superseded Feria minor/Rogation/Ember Tempora
-- commemorations before the rank check even runs) -- narrower than the
-- Simplex-rank case below and not exercised by the confirmed bug (a
-- Sancti commemoration). The `$version =~ /1955/`-only wrinkle inside
-- the ranklimit ternary is dead by construction (1960-only port).
--
-- rank/wrank0: today's own winning rank/name (occurrence.today's
-- `.rank`/today's own `wrank0` -- these track whichever office actually
-- won 2nd Vespers, since concurrence()'s $rank/$wrank[0] are never
-- reassigned by any of the vespera==3-producing branches ported in
-- concurrence.moon).
-- comrank/commemoratioRule: the commemoration's own numeric rank and
-- Rule text.
--
-- Returns true if the commemoration must be dropped.
occurrence.dropSimplexCommemorationAtVespers = (rank, wrank0, comrank, commemoratioRule) ->
    lower_wrank0 = (wrank0 or "")\lower!
    rank = rank or 0
    comrank = comrank or 0
    ranklimit = (containsAny(lower_wrank0, {"dominica", "feria"}) or containsOrdered(lower_wrank0, "in", "octava")) and 2 or (rank >= 6 and 4.2 or (rank >= 5 and 2.1 or 2))
    rule = (commemoratioRule or "")\lower!
    (comrank < ranklimit and not (comrank == 1.15 or comrank == 2.1 or comrank == 2.99 or comrank == 3.9)) or rule\find("no secunda vespera", 1, true) != nil

officeFields = (path, today, tomorrow, latin, ctx) ->
    if path == today.winner
        today.winnerRule, today.winnerRankText, today.wrank0, today.wclass
    elseif tomorrow and path == tomorrow.winner
        tomorrow.winnerRule, tomorrow.winnerRankText, tomorrow.wrank0, tomorrow.wclass
    else
        rule = occurrence.readResolvedSection(latin, path, "Rule", ctx) or ""
        rankText = occurrence.readResolvedSection(latin, path, "Rank", ctx) or ""
        -- officestring()'s " $w $m" name-suffix step: the name of an office
        -- read here (a commemoration, never the winner -- the two
        -- branches above serve it already suffixed) receives the same
        -- "<week> <month>" suffix, producing "I. Novembris" on 2026-11-01
        suffix = occurrence.monthdayNameSuffix latin, path, ctx
        if suffix != ""
            sfields = splitAll rankText, ";;"
            sfields[1] = (sfields[1] or "") .. suffix
            rankText = table.concat sfields, ";;"
        fields = splitAll(rtrim(rankText), ";;")
        rule, rankText, (fields[1] or ""), (fields[2] or "")

finalize = (result, today, tomorrow, latin, ctx, version, weekname, dayofweek, day, month, year, tweekname) ->
    winnerRule, winnerRankText, wrank0, wclass = officeFields result.winner, today, tomorrow, latin, ctx

    commemoratioRule, commemoratioRankText = "", ""
    if result.commemoratio != ""
        commemoratioRule, commemoratioRankText = officeFields result.commemoratio, today, tomorrow, latin, ctx

    if occurrence.restrictCommemoration { :version, winnerPath: result.winner, :winnerRule, :dayofweek, commemoratioPath: result.commemoratio, :commemoratioRule }
        result.commemoratio = ""
        result.comrank = 0
        commemoratioRankText = ""

    -- Codex n. 112 a-b (et Tabellae, Notanda 3) : l'office d'une fête ou
    -- d'un mystère du Seigneur exclut la commémoraison d'une autre fête du
    -- Seigneur ; le dimanche et la fête du Seigneur s'excluent de même.
    -- Le filtre précédent (3a11617f) ne regardait que les Rules « Festum
    -- Domini » / « No Commemoratio » et le rang ≥ 7 : il manquait les fêtes
    -- du Seigneur dont le [Rule] ne porte pas « Festum Domini » (Ascension,
    -- Nativité, Épiphanie, etc.) et le cas du dimanche. La règle ci-dessous
    -- est celle du Codex, sans date ni fête locale : un office du Temps est
    -- écarté par son nom de rang (n. 112 c), puis une fête du Seigneur est
    -- reconnue par son Rule (n. 60) ou par la liste fermée du calendrier
    -- universel 1960 (n. 91). Les commémoraisons de saints (S. Ioseph
    -- Opificis, S. Ioannes Baptista — issues 02 et 03) ne sont pas touchées.
    if result.commemoratio != "" and version\find("196", 1, true) and occurrence.excludesCommemoration112(winnerRankText, winnerRule, commemoratioRankText, commemoratioRule)
        result.commemoratio = ""
        result.comrank = 0
        commemoratioRankText = ""

    -- Codex n. 111 a : « in diebus liturgicis I classis ... nulla admittitur
    -- commemoratio, praeter unam privilegiatam ». La classe est celle du jour
    -- résolu (Tabella n. 91 : rang >= 6), fête de calendrier particulier
    -- comprise : aucune liste de fêtes universelles n'est codée en dur. Une
    -- commémoration ordinaire (n. 107) est donc écartée, aux Laudes comme aux
    -- Vêpres (n. 108). Le cas visé : un office de I classe local (ou un
    -- [Rank] surchargé) laissait survivre un Simplex du même jour. DO le
    -- laisse aussi passer ; le Codex fait foi.
    if result.commemoratio != "" and version\find("196", 1, true)
        winnerNum = result.rank or 0
        if winnerNum >= 6 and not occurrence.isPrivilegedCommemoration(result.commemoratio, commemoratioRankText)
            result.commemoratio = ""
            result.comrank = 0
            commemoratioRankText = ""

    -- concurrence()'s "sort out Simplex" filter (see
    -- occurrence.dropSimplexCommemorationAtVespers) -- a filter on
    -- @commemoentries (what specials/orationes.pl::oratio() actually
    -- iterates to render a commemoration at Vespera/Completorium), NOT
    -- on the $commemoratio scalar itself, which real Perl leaves
    -- untouched (verified live: 19/1/1960's kalendar-transferred
    -- commemoration keeps $commemoratio == "Sancti/01-19o" at Vespera
    -- even though its own @commemoentries ends up empty -- the
    -- existing "keeps @commemoentries' kalendar-listed transferred
    -- commemoration" spec test already pins `.commemoratio`/`.comrank`
    -- as decideCommemoration left them). So this filter does not touch
    -- `.commemoratio`/`.comrank`; only this extra boolean flag is added,
    -- for callers that render the commemoration block at
    -- Vespera/Completorium to consult and skip on. (Le filtre n. 111 a
    -- ci-dessus, lui, a déjà pu les vider quand la classe du jour écarte
    -- une commémoration ordinaire.) Only reachable once
    -- concurrence() has actually run (tomorrow ~= nil, i.e. hora is
    -- Vespera/Completorium) and today keeps its own 2nd Vespers
    -- (result.vespera == 3).
    --
    -- Excluded when `result.commemoratioIsConcurrentOffice` is set (cases
    -- "vespera_praecedenti"/"tomorrow_outranks" in occurrence.today, i.e.
    -- concurrence()'s case 4/case 6, horascommon.pl ~1232-1249/~1296-1307):
    -- there, `$commemoratio` is a straight alias of `$cwinner` (the
    -- "concurrent office" of the other day), rendered by
    -- specials/orationes.pl::oratio()'s entirely separate `if ($cwinner)`
    -- block (~350-453) via getcommemoratio($cwinner, $cvespera, $lang) --
    -- never gated by dropSimplexCommemorationAtVespers's rank check, which
    -- only ever runs over @commemoentries/@ccommemoentries (a different
    -- list, rendered by a different loop further down, ~457-509).
    -- Confirmed live: 2026-04-25 (S. Marc, IInd Vespers) concurring with
    -- the following Sunday's (Dominica III post Pascha) 1st Vespers hits
    -- case 4 with comrank left at S. Marc's own (0, no natural
    -- commemoration of its own) -- applying the Simplex filter here
    -- wrongly hid the real epubgen2's full Sunday commemoration
    -- (antiphon+versicle+oration) at the end of S. Marc's Vespers.
    result.commemorationHiddenAtVespers = tomorrow != nil and result.vespera == 3 and result.commemoratio != "" and not result.commemoratioIsConcurrentOffice and occurrence.dropSimplexCommemorationAtVespers(result.rank, today.wrank0, result.comrank, commemoratioRule)

    isEmberday = occurrence.emberday { :day, :month, :year, dayname0: weekname, :winnerRankText, commemoratioRankText: (result.commemoratio != "" and commemoratioRankText or "") }
    result.duplex = occurrence.decideDuplex "#{wrank0} #{wclass}"
    result.laudesScheme = occurrence.decideLaudesScheme { :dayofweek, dayname0: weekname, winnerPath: result.winner, :winnerRankText, :winnerRule, :isEmberday }

    -- Exposes extract_common()'s (communeType, communeFile) for the
    -- *final* winner, so callers can feed occurrence.getProprium-based
    -- previews (previewCapitulumMajor, previewOratio, previewAnt...)
    -- without recomputing this themselves.
    winnerExtra = (splitAll(rtrim(winnerRankText), ";;"))[4] or ""
    paschalTide = weekname\lower!\find("pasc", 1, true) != nil
    result.communeType, result.communeFile = occurrence.extractCommon winnerExtra, result.rank, version, paschalTide, latin
    result.winnerRule = winnerRule
    result.winnerRankText = winnerRankText
    result.winnerName = wrank0
    result.isEmberday = isEmberday
    result.commemoratioRankText = (result.commemoratio != "" and commemoratioRankText or "")
    result.commemoratioRule = (result.commemoratio != "" and commemoratioRule or "")
    result.commemoentries = today.commemoentries

    -- @ccommemoentries (horascommon.pl ~873, `@ccommemoentries =
    -- @commemoentries` taken from TOMORROW's own occurrence() call, then
    -- filtered by concurrence()'s 1st-Vespers loop, ~1447-1469): the
    -- FOLLOWING day's own commemorations, which oratio() renders at
    -- Vespers with $ind == 1 (`@cvesp = (1, 3)`). Only meaningful once
    -- concurrence() has run AND the day ended up keeping tomorrow's own
    -- 1st Vespers (result.vespera == 1); the list is empty otherwise.
    --
    -- Like `commemoentries`/`commemoratio` above, this port models
    -- tomorrow's @commemoentries as its first slot (tomorrow.commemoratio)
    -- plus whatever decideCommemoration left over.
    --
    -- Every Rank/Rule read here goes through a per-entry ctx carrying
    -- `vespera = 1` and `winnerPath = <entry>` so that
    -- monthdayTomorrowFlag() is true for it -- Perl reads these with
    -- `officestring('Latin', $commemo, 1)`, i.e. with the monthday merge
    -- shifted to the following day. That flag is the whole point on
    -- 2026-10-31: it turns Tempora/Pent23-0's monthday file from
    -- Tempora/105-6 into Tempora/111-0, whose own [Ant 1] ("Vidi
    -- Dóminum...") is the antiphon the reference prints and the "I.
    -- Novembris" suffix its headline carries.
    result.ccommemoentries = {}
    if tomorrow != nil and result.vespera == 1
        candidates = {}
        table.insert candidates, tomorrow.commemoratio if tomorrow.commemoratio and tomorrow.commemoratio != ""
        for entry in *(tomorrow.commemoentries or {})
            table.insert candidates, entry unless entry == tomorrow.commemoratio
        for entry in *candidates
            ectx = occurrence.firstVesperaCtx ctx, entry
            if occurrence.commemorationKeptAtFirstVespers latin, ectx, entry, tomorrow.wrank0, result.rank, version
                table.insert result.ccommemoentries, entry

    -- scripturaPath's own [Rule] -- exposed so callers (e.g.
    -- occurrence.litaniaeMaioresTriggered's 3rd/4th `||` term) can test
    -- it without re-reading the file themselves; nil when there's no
    -- scripturaPath at all (result.scripturaPath already nil in that
    -- case).
    result.scripturaRule = result.scripturaPath and (occurrence.readResolvedSection(latin, result.scripturaPath, "Rule", ctx) or "")

    -- Whether the FINAL winner ended up being tomorrow's own office (1st
    -- Vespers of a Sunday/feast anticipated on today's Vespers/
    -- Completorium, per any of occurrence.today's own `winner:
    -- tomorrow.winner` branches above) -- exposed so callers whose own
    -- seasonal fallbacks key off a plain weekname string (e.g.
    -- occurrence.previewHymnusMajor's `gettemporaHymnusMajor` chain, which
    -- has no other way to know the office being rendered is really
    -- tomorrow's) can use `tomorrowWeekname` instead of today's own
    -- `weekname` when this is true. Confirmed needed live (2026-03-21
    -- Vespera, 1st Vespers of "Dominica I Passionis": Tempora/Quad5-0.txt
    -- has no own "[Hymnus Vespera]", so the seasonal fallback fires --
    -- keyed on today's own "Quad4" weekname it wrongly picked the
    -- ordinary Lenten hymn instead of the Passiontide "Vexílla Regis").
    result.winnerIsTomorrow = tomorrow != nil and result.winner == tomorrow.winner
    result.tomorrowWeekname = tweekname

    result

-- "Dominica" in a Temporal Rank name, ignoring the "Commune de Dominica"
-- wording (Perl's `(?<!De )Dominica` lookbehind, horascommon.pl ~1016).
isSundayRankName = (trank0_raw) ->
    lower = (trank0_raw or "")\lower!
    pos = lower\find "dominica", 1, true
    while pos
        before = lower\sub 1, pos - 1
        return true unless before\match "de%s*$"
        pos = lower\find "dominica", pos + 1, true
    lower\find("trinitatis", 1, true) != nil

-- Codex n. 109: a commemoration is privileged when the office it belongs to
-- is a Sunday, a I class day, a day within the Christmas octave (26-31
-- December, plus 1 January), a September Ember day, or a feria of Advent,
-- Lent or Passiontide. Shared by tomorrow_is_privileged (the following day,
-- commemorated at today's Vespers) and today_is_privileged (the current day,
-- commemorated when tomorrow's Tempora takes 2nd Vespers).
isPrivilegedOffice = (c) ->
    c.isSunday or c.rank >= 6 or (c.month == 12 and c.day >= 26) or (c.month == 1 and c.day == 1) or
        c.rank == 1.15 or c.rank == 2.1 or c.rank == 2.99 or c.rank == 3.9 or c.rank == 4.9 or
        occurrence.emberday { day: c.day, month: c.month, year: c.year, dayname0: c.dayname0, winnerRankText: c.winnerRankText }

-- Codex n. 112 c: an office of the Time excludes another commemoration of
-- the Time. A day counts as "de Tempore" when its own rank name is a
-- Sunday, a feria, a vigil or a day within an octave -- the same names
-- concurrence.noPrimaVespera already tests with its "no Ferias, Vigils and
-- infra Oct days" clause (horascommon.pl ~1065).
isTemporalDayName = (rank_name) ->
    lower = (rank_name or "")\lower!
    concurrence.isDominicaFeriaOrOctava(lower) or lower\find("vigil", 1, true) != nil

occurrence.today = (latin, version, day, month, year, hora) ->
    weekname = date.getWeek day, month, year, false, false
    dayofweek = date.dayOfWeek day, month, year
    today = decideDay latin, version, day, month, year, hora, weekname, dayofweek, false
    return nil unless today

    ctx = { :version, :day, :month, :year, :dayofweek, :hora, missa: false, dayname: { weekname, "", "" } }
    tomorrow = nil
    tweekname = nil
    finish = (result) -> finalize result, today, tomorrow, latin, ctx, version, weekname, dayofweek, day, month, year, tweekname

    lower_hora = (hora or "")\lower!
    is_vesp_or_comp = (lower_hora\find("vespera", 1, true) or lower_hora\find("completorium", 1, true)) and true or false
    return finish stripDay today unless is_vesp_or_comp

    tmonth, tday, tyear = nextDate month, day, year
    -- Perl horascommon.pl:54-57 calls getweek on the day's date with the flag;
    -- the port passed the already-advanced date AND the flag, double-shifting (measured: 2028-12-24 gave 'Nat25' instead of 'Adv4', leaving the Temporal file without Rank)
    tweekname = date.getWeek day, month, year, true, false
    tdayofweek = date.dayOfWeek tday, tmonth, tyear
    tomorrow = decideDay latin, version, tday, tmonth, tyear, hora, tweekname, tdayofweek, true
    return finish stripDay today unless tomorrow

    -- Resolve decideCommemorationTemporal's "pending" sentinel (see its
    -- doc comment): real Perl's concurrence() always computes tomorrow's
    -- occurrence() before today's, sharing $comrank/$commemoratio as
    -- globals, so when today's own call leaves them untouched they carry
    -- whatever tomorrow's call already set. Resolved here, once, before
    -- any concurrence.moon dispatch runs, so every downstream consumer of
    -- `today.commemoratio`/`today.comrank` sees the already-faithful
    -- value transparently -- exactly mirroring the real global's state by
    -- the time concurrence()'s own decision logic starts.
    -- Only $comrank is inherited, NOT $commemoratio. Traced live on a
    -- working copy of horascommon.pl (2026-02-23 Vespera, 1960): the
    -- stale $commemoratio does leak into today's call exactly as
    -- described above, but nothing ever reads it -- commemorations are
    -- rendered from @commemoentries / @ccommemoentries alone
    -- (specials/orationes.pl ~460-474), and no concurrence() decision
    -- reads $commemoratio either (its only mention, ~949, reassigns it
    -- from @commemoentries first). The warn() trace showed
    -- $commemoratio=Tempora/Quad1-2.txt with @commemoentries=() and no
    -- commemoration in the output. Inheriting it here made this port
    -- commemorate the following day's Lenten feria on days where the
    -- reference commemorates nothing at all, because plugin.moon models
    -- @commemoentries' first slot as `commemoratio`.
    if today.commemorationPending
        today.comrank = tomorrow.comrank

    -- horascommon.pl:936-964 : si demain est un dimanche, le tempora du
    -- jour disparaît entièrement ; les commémoraisons nécessaires sont
    -- portées par le fichier du dimanche lui-même.
    ctrank0 = (tomorrow.trank0_raw or "")\lower!
    is_sunday_tomorrow = isSundayRankName ctrank0
    if is_sunday_tomorrow and not ctrank0\find("dominica resurrectionis", 1, true)
        if today.sanctoraloffice and not ((today.wrank0 or "")\lower!\match "infra octavam nativitatis$")
            entries = today.commemoentries or {}
            if entries[1] and entries[1]\lower!\find("tempora", 1, true)
                table.remove entries, 1
                if entries[1]
                    today.commemoratio = entries[1]
                    rank_text = occurrence.readResolvedSection latin, entries[1], "Rank", ctx
                    rank_fields = splitAll (rtrim (rank_text or "")), ";;"
                    today.comrank = tonumber(rank_fields[3]) or 0
                else
                    today.commemoratio = ""
                    today.comrank = 0
        else
            today.winner = ""
            today.rank = 0
        today.trank0 = ""
        today.temporaRule = ""

    -- Codex n. 109: whether today's own office is a privileged commemoration
    -- when tomorrow's Tempora takes 2nd Vespers (decideTwoTempora below).
    -- `today.rank > 0` excludes the case above, where today's office was
    -- dropped entirely for a Sunday and the Sunday file carries the needed
    -- commemorations itself.
    today_is_privileged = today.rank > 0 and isPrivilegedOffice {
        isSunday: isSundayRankName(today.wrank0)
        rank: today.rank
        month: month
        day: day
        year: year
        dayname0: weekname
        winnerRankText: today.winnerRankText
    }

    npv = concurrence.noPrimaVespera {
        :version
        cRule: tomorrow.winnerRule
        cName: tomorrow.wrank0
        cNum: tomorrow.rank
        cRankText: tomorrow.winnerRankText
        winnerRankText: today.winnerRankText
        weekname: "" -- see concurrence.moon: the Perl clause reads a global that's always unset
        winnerPath: today.winner
        sanctoraloffice: today.sanctoraloffice
        csanctoraloffice: tomorrow.sanctoraloffice
        :dayofweek
    }
    if npv
        effect = concurrence.applyNoPrimaVespera!
        return finish winner: today.winner, rank: today.rank, vespera: effect.vespera, commemoratio: today.commemoratio, comrank: today.comrank, sanctoraloffice: today.sanctoraloffice, trank0: today.trank0

    if (not today.sanctoraloffice) and (not tomorrow.sanctoraloffice)
        d = concurrence.decideTwoTempora {
            crank: tomorrow.rank, rank: today.rank
            temporaRule: today.temporaRule
            comrank: today.comrank, ccomrank: tomorrow.comrank
            cwinnerRule: tomorrow.winnerRule
            todayIsPrivileged: today_is_privileged
        }
        if d.winnerBecomesTomorrow
            -- Codex n. 109 e : l'office privilégié du jour (férie de la
            -- Passion, par exemple) reste commémoré aux Ires Vêpres du
            -- lendemain, même quand celui-ci est un office de I classe
            -- rangé dans les fichiers Tempora : DO, lui, efface alors
            -- @commemoentries et $commemoratio (horascommon.pl ~1155-1163)
            -- sans jamais commémorer l'office du jour lui-même.
            -- n. 112 c : aucune commémoration du Temps quand le lendemain
            -- est lui-même un office du Temps (dimanche, férie, vigile ou
            -- jour d'octave) -- aux Ires Vêpres d'un dimanche de Carême,
            -- la férie du samedi n'est donc pas commémorée.
            tomorrow_rank_name = ctrank0 != "" and ctrank0 or ((tomorrow.wrank0 or "")\lower!)
            commemorates_today = d.keepCommemoration and today_is_privileged and not isTemporalDayName tomorrow_rank_name
            -- n. 111 a : un office de I classe n'admet qu'UNE commémoraison,
            -- et privilegiatam (n. 109) — ici la férie du jour (n. 109 e),
            -- qui va « primo loco » (n. 113). Le saint du jour reste dans
            -- @commemoentries, mais c'est une commémoraison ordinaire
            -- (n. 107), due seulement aux Laudes (n. 108) et omise quand
            -- elle dépasse le nombre permis (n. 114) : remplacer
            -- today.commemoratio par l'office du jour est donc voulu, et non
            -- une perte accidentelle (ex. 2011-04-14, SS. Tiburtii,
            -- Valeriani et Maximi, Simplex, derrière la férie de la Passion).
            return finish {
                winner: tomorrow.winner, rank: d.rank, vespera: d.vespera
                commemoratio: commemorates_today and today.winner or (d.keepCommemoration and today.commemoratio or "")
                comrank: commemorates_today and today.rank or (d.keepCommemoration and today.comrank or 0)
                sanctoraloffice: today.sanctoraloffice
                -- Office concurrent du jour précédent : rendu à ses
                -- secondes Vêpres (ind 3) et affranchi du filtre Simplex.
                commemoratioIsConcurrentOffice: commemorates_today
            }
        else
            return finish {
                winner: today.winner, rank: d.rank, vespera: d.vespera
                commemoratio: today.commemoratio, comrank: today.comrank
                sanctoraloffice: today.sanctoraloffice
            }

    -- Codex Rubricarum 1960 nn. 104-105 et Tabella concurrentiae : en
    -- concurrence, les Vêpres sont à la classe supérieure ; à classe égale,
    -- ce sont les secondes Vêpres intégrales du jour courant, avec
    -- commémoraison du suivant selon les rubriques. Une fête de I classe est
    -- donc toujours maîtresse de ses secondes Vêpres, que le lendemain soit
    -- de I classe (n. 105) ou d'une classe inférieure (n. 104) : il n'existe
    -- pas de classe supérieure à la I.
    --
    -- Les rangs numériques de DO ne suivent pas toujours les classes : il
    -- met les dimanches de I classe à 6.9, l'Ascension à 7, l'Épiphanie à
    -- 6.5, et donne à tort les Vêpres au lendemain dès que ce rang est
    -- supérieur ou que les deux jours sont des fêtes du Seigneur (vérifié à
    -- S. Joseph les 2011-03-19, 2022-03-19 et 2039-03-19, à l'Annonciation
    -- les 2000-03-25, 2017-03-25 et 2028-03-25, à l'Épiphanie les
    -- 1940-01-06 et 2024-01-06, au Précieux Sang le 2038-07-01, et à la
    -- dédicace du 2043-05-06 face à l'Ascension). On corrige chez
    -- l'appelant : decideACapitulo() est partagé par toutes les concurrences
    -- et reste le port fidèle de DO.
    --
    -- L'Office des défunts (n. 173) garde ses rubriques propres : sa Rule
    -- porte « ex C9 » (même convention qu'au Martyrologe). Le Triduum et les
    -- autres jours temporels n'ont pas `sanctoraloffice`.
    -- Codex nn. 104-105 : la fête de I classe garde ses secondes Vêpres. La
    -- commémoraison du suivant n'est due que si elle est privilégiée
    -- (n. 108) : dimanche (n. 109 a), jour de I classe (b), jour dans
    -- l'octave de Noël (c), férie des Quatre-Temps de septembre (d), férie
    -- de l'Avent, du Carême ou de la Passion (e). Une fête de II ou de
    -- III classe le lendemain n'est donc pas commémorée (Ordo 2024,
    -- Épiphanie suivie de la Sainte Famille : « no commemoration added »).
    tomorrow_is_privileged = isPrivilegedOffice {
        isSunday: is_sunday_tomorrow
        rank: tomorrow.rank
        month: tmonth
        day: tday
        year: tyear
        dayname0: tweekname
        winnerRankText: tomorrow.winnerRankText
    }

    is_defunctorum = (today.winnerRule or "")\lower!\find("ex c9", 1, true) != nil or (today.winnerRule or "")\lower!\find("defunctorum", 1, true) != nil
    keeps_i_class_vespers = version\find("196", 1, true) and today.sanctoraloffice and today.rank >= 6 and not is_defunctorum
    if keeps_i_class_vespers
        -- Même effet de données que decideACapitulo()'s cas 4
        -- (« vespera_praecedenti ») : le jour courant garde ses secondes
        -- Vêpres ; le suivant n'est l'office concurrent commémoré que s'il
        -- est privilégié.
        return finish {
            winner: today.winner, rank: today.rank, vespera: 3
            commemoratio: tomorrow_is_privileged and tomorrow.winner or ""
            comrank: tomorrow_is_privileged and today.comrank or 0
            sanctoraloffice: today.sanctoraloffice, trank0: today.trank0
            commemoratioIsConcurrentOffice: tomorrow_is_privileged and true or false
        }

    ac = concurrence.decideACapitulo {
        :version, :dayofweek
        rank: today.rank, crank: tomorrow.rank
        winnerRankText: today.winnerRankText, cwinnerRankText: tomorrow.winnerRankText
        winnerRule: today.winnerRule, cwinnerRule: tomorrow.winnerRule
        winnerPath: today.winner, cwinnerPath: tomorrow.winner
        wrank0: today.wrank0, cwrank0: tomorrow.wrank0
        dayname0: weekname
        comrank: today.comrank
        trank0: today.trank0
    }

    result = switch ac.case
        when "drop_tomorrow"
            winner: today.winner, rank: today.rank, vespera: ac.vespera, commemoratio: today.commemoratio, comrank: today.comrank, sanctoraloffice: today.sanctoraloffice, trank0: today.trank0
        when "vespera_sequenti"
            {
                winner: tomorrow.winner, rank: ac.rank, vespera: ac.vespera
                commemoratio: ac.keepCommemoration and today.commemoratio or ""
                comrank: ac.keepCommemoration and today.comrank or 0
                sanctoraloffice: today.sanctoraloffice
            }
        when "vespera_praecedenti"
            -- Faithful quirk, same "$comrank never reassigned" pattern
            -- as "tomorrow_outranks" below: concurrence()'s case 4
            -- action sets $commemoratio = $cwinner but never touches
            -- $comrank, so it keeps whatever today's own occurrence()
            -- call already left it at (today's own commemoration
            -- decision, often 0 when occurrence() found nothing to
            -- commemorate on its own) -- not tomorrow's rank.
            winner: today.winner, rank: today.rank, vespera: ac.vespera, commemoratio: tomorrow.winner, comrank: today.comrank, sanctoraloffice: today.sanctoraloffice, trank0: today.trank0, commemoratioIsConcurrentOffice: true
        when "tomorrow_outranks"
            -- Faithful quirk (horascommon.pl's concurrence(), case 6):
            -- $comrank is never recomputed for today's own winner when
            -- it's demoted to a commemoration here -- it keeps whatever
            -- value today's own occurrence() call already left it at
            -- (today's own commemoration's rank, not today's winner's
            -- own rank), exactly the same "never reassigned" pattern
            -- already confirmed for sanctoraloffice.
            winner: tomorrow.winner, rank: ac.rank, vespera: ac.vespera, commemoratio: today.winner, comrank: today.comrank, sanctoraloffice: today.sanctoraloffice, trank0: today.trank0, commemoratioIsConcurrentOffice: true
    finish result

-- Lightweight entry point for transfers.moon: occurrence()'s own winner
-- decision (decideDay), without occurrence.today()'s finalize step (which
-- computes commemoration filters, rubrics, communes, etc. — irrelevant to
-- the translation algorithm).  Perl's createTransferTables.pl calls
-- precedence(), which calls occurrence() directly; this is the same stage.
occurrence.winnerForDay = (latin, version, day, month, year, hora="") ->
    weekname = date.getWeek day, month, year, false, false
    dayofweek = date.dayOfWeek day, month, year
    decideDay latin, version, day, month, year, hora, weekname, dayofweek, false, true

-- A small, fixed set of sections that exist directly on most office files
-- (as opposed to the psalms themselves, which come from Psalterium files
-- chosen by day-of-week/season — that selection logic isn't ported yet).
-- Reading exactly these, with inclusions resolved, is a genuine — if
-- partial — preview of a winning office's own text. Ant/Capitulum are
-- real, distinct sections per hora ("Ant Laudes" vs "Ant Vespera",
-- "Capitulum Laudes" vs "Capitulum Vespera" — both pairs exist for real
-- in the corpus, not aliases of each other); ctx.hora picks the right
-- one, defaulting to "Laudes" if unset (this function's own callers
-- don't all thread hora through).
hourPreviewSections = (hora) ->
    h = hora and hora != "" and hora or "Laudes"
    { "Ant #{h}", "Capitulum #{h}", "Oratio" }

-- Reads hourPreviewSections(ctx.hora) off `file` (a resolved winner/
-- commemoratio path, no ".txt") and returns them as a single
-- "[Section]\ntext\n\n"-per-section block (sections that don't exist on
-- this file are skipped), or "" if none of them exist.
occurrence.previewHourText = (latin, file, ctx) ->
    parts = {}
    for key in *hourPreviewSections(ctx.hora)
        text = occurrence.readResolvedSection latin, file, key, ctx
        if text and text != ""
            table.insert parts, "[#{key}]\n#{text}"
    table.concat parts, "\n"

-- The weekday psalm-antiphon incipits for Laudes/Vespera, straight from
-- "Psalterium/Psalmi/Psalmi major.txt"'s "Day{0-6} {Laudes1,Laudes2,
-- Vespera}" sections (0 = Sunday, matching date.dayOfWeek's convention).
-- These are only the antiphons (with their ";;psalm-tone-number" markers,
-- stripped where the source itself does — see applySpecialSubstitution),
-- not the psalm text itself (Psalterium/Psalmorum/N.txt, picked by number
-- from these markers). For hora="Laudes" both Laudes1 and Laudes2 are
-- returned, undistinguished — which one actually applies is now decided by
-- occurrence.decideLaudesScheme (ported below), but no caller threads that
-- choice through here yet; still returning both is a caller-side gap, not
-- an unresolved question anymore.
--
-- hora: "Laudes" or "Vespera" (any other value returns "").
-- scheme: 1 or 2 to fetch only that Laudes scheme (see
-- occurrence.decideLaudesScheme); nil/other fetches both, as before.
occurrence.previewPsalmody = (latin, dayofweek, hora, ctx, scheme) ->
    suffixes = if hora == "Vespera"
        { "Vespera" }
    elseif scheme == 1 or scheme == 2
        { "Laudes#{scheme}" }
    else
        { "Laudes1", "Laudes2" }
    parts = {}
    for suffix in *suffixes
        key = "Day#{dayofweek} #{suffix}"
        text = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi major", key, ctx
        if text and text != ""
            table.insert parts, "[#{key}]\n#{text}"
    table.concat parts, "\n"

-- Ports emberday() (horascommon.pl ~1391-1406): whether `day` is an Ember
-- day (Quatuor Tempora) — used by decideLaudesScheme below.
--
-- c: { day, month, year, dayname0, winnerRankText, commemoratioRankText }
--   commemoratioRankText: "" if there's no commemoration; Perl's own third
--   check (scripturae's Rank) is never true in this port since `scriptura`
--   (the Mass/Office reading selection) isn't tracked — sub-project 3
--   territory, not needed for this decision otherwise.
occurrence.emberday = (c) ->
    dayofweek = date.dayOfWeek c.day, c.month, c.year
    return false if dayofweek < 3 or dayofweek == 4
    dayname0 = (c.dayname0 or "")\lower!
    return true if dayname0\find("adv3", 1, true) or dayname0\find("quad1", 1, true) or dayname0\find("pasc7", 1, true)
    return false if c.month != 9
    winnerRankText = (c.winnerRankText or "")\lower!
    commemoratioRankText = (c.commemoratioRankText or "")\lower!
    containsAny(winnerRankText, {"quatuor", "quattuor"}) or containsAny(commemoratioRankText, {"quatuor", "quattuor"})

-- Ports the non-Tridentine branch of $laudes's computation (horascommon.pl
-- ~1691-1710 in precedence()): whether Lauds uses scheme 1 (the ordinary
-- one) or 2 (the penitential one — Advent ferias, Lent, Ember days outside
-- Paschaltide) for a Temporal-winning day, plus a couple of Rank-driven
-- overrides. The Tridentine branch (a simpler Quad-Sunday-only rule) is
-- not ported: dead for 1960/1962, this port's only supported family.
--
-- c: { dayofweek, dayname0, winnerPath, winnerRankText, winnerRule, isEmberday }
--   winnerRule: the winning office's own Rule text (occurrence.moon calls
--     it `winnerRule` elsewhere too), used for the "Laudes 2" override tag.
--
-- Returns 1 or 2. This resolves occurrence.previewPsalmody's previously
-- open question of which of "Laudes1"/"Laudes2" actually applies for a
-- given day — callers wanting the real one should pick accordingly instead
-- of showing both.
occurrence.decideLaudesScheme = (c) ->
    dayname0 = (c.dayname0 or "")\lower!
    winnerPath = (c.winnerPath or "")\lower!
    winnerRankText = (c.winnerRankText or "")\lower!
    winnerRule = (c.winnerRule or "")\lower!

    penitential = (dayname0\find("adv", 1, true) and c.dayofweek != 0) or dayname0\find("quad", 1, true) or (c.isEmberday and not dayname0\find("pasc", 1, true))

    if penitential and winnerPath\find("tempora", 1, true) and not containsAny(winnerRankText, {"beatæ mariæ", "sanctæ mariæ"})
        2
    elseif winnerRule\find("laudes 2", 1, true)
        2
    else
        1

-- Ports 3 of the 4 "Restrict/Add commemorations" rules from precedence()
-- (horascommon.pl ~1537-1571) that clear a decided commemoration outright.
-- NOT ported: the 4th ("No second Vespera", itself marked "should be
-- obsolete already" in the Perl comment) — it needs $svesp/$cvespera,
-- which this port's concurrence() wiring doesn't track/expose.
--
-- c: { winnerPath, winnerRule, dayofweek, version, commemoratioPath,
--      commemoratioRule }
--   winnerRule: the winning office's Rule text (occurrence.moon's
--     `winnerRule` elsewhere). commemoratioPath/commemoratioRule: only
--     meaningful (and only checked) when a commemoration was actually
--     decided; pass "" for both when there is none.
--
-- Returns true if the commemoration (and its @commemoentries) must be
-- cleared. Verified against precedence()'s real pre/post commemoratio
-- across 2194 real dates (6 years, every day): none of the 12 "No Sunday
-- commemoratio" dates or 23 "Festum Domini" dates found in the sweep ever
-- had a non-empty commemoration to begin with, so this function's
-- clearing branches were never *empirically* exercised — only checked to
-- never produce a false positive against real data (every one of the 330
-- dates with a real commemoration correctly stayed unclear). The clearing
-- logic itself is a direct, careful reading of the Perl, same rigor as
-- everywhere else in this port; a fixture that could actually reach it
-- would need a hand-picked historical date, not a plain calendar sweep.
occurrence.restrictCommemoration = (c) ->
    version = c.version or ""
    is_1960 = version\find("1960", 1, true) != nil
    is_196 = version\find("196", 1, true) != nil
    winnerPath = (c.winnerPath or "")\lower!
    winnerRule = (c.winnerRule or "")\lower!

    return true if winnerPath\find("sancti", 1, true) and winnerRule\find("tempora none", 1, true)
    return true if is_1960 and winnerRule\find("no sunday commemoratio", 1, true) and c.dayofweek == 0

    commemoratioPath = c.commemoratioPath or ""
    if commemoratioPath != ""
        commemoratioRule = (c.commemoratioRule or "")\lower!
        return true if is_1960 and winnerRule\find("festum domini", 1, true) and commemoratioRule\find("festum domini", 1, true)
        return true if is_196 and commemoratioPath\lower!\find("06-28", 1, true) and c.dayofweek == 0

    false

-- Codex n. 112 a-b et Tabellae, Notanda 3 : « Officium, Missa aut
-- commemoratio de aliquo festo vel mysterio unius Divinae Personae
-- excludit commemorationem aut orationem de alio festo vel mysterio
-- eiusdem Divinae Personae » (a) ; « Officium, Missa aut commemoratio de
-- dominica excludit commemorationem aut orationem de festo vel mysterio
-- Domini, et vicissim » (b).
--
-- Un office du Temps n'est pas un festum Domini au sens des nn. 112 a-b :
-- dimanches, féries, vigiles, jours de Quatre-Temps et jours dans une
-- octave ou une semaine relèvent du n. 112 c (« Officium ... de Tempore
-- excludit aliam commemorationem de Tempore »), même quand leur titre
-- contient un mot christologique (« Vigilia Ascensionis », « Feria Quarta
-- Quatuor Temporum Pentecostes », « Die II infra octavam Nativitatis
-- Domini », « Dominica ... post Pentecosten »). Les reconnaître par leur
-- titre fausserait aussi un calendrier particulier qui y placerait une
-- fête.
--
-- Pour les fêtes, deux canaux seulement :
--   * le Rule « Festum Domini », qui déclare la fête du Seigneur pour un
--     office local, une dédicace (Variationes in Breviario n. 60 :
--     « Festum Dedicationis ecclesiae est festum Domini ») ou la
--     Purification (Variationes in Breviario n. 45 a) ;
--   * la liste fermée des fêtes du Seigneur du calendrier universel 1960
--     ci-dessous (Tabella dierum liturgicorum, n. 91 : nn. 1 et 3 pour la
--     I classe, n. 14 pour les « Festa Domini II classis »).
TITLE_ACCENTS = {
    "á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a",
    "é": "e", "è": "e", "ê": "e", "ë": "e",
    "í": "i", "ì": "i", "î": "i", "ï": "i",
    "ó": "o", "ò": "o", "ô": "o", "ö": "o", "õ": "o",
    "ú": "u", "ù": "u", "û": "u", "ü": "u",
    "ý": "y", "ÿ": "y", "ñ": "n", "ç": "c",
}

-- Minuscules, ligatures et accents pliés en ASCII (æ → ae, j → i) pour
-- comparer les titres latins à la liste fermée ci-dessous.
foldTitle = (text) ->
    s = text or ""
    s = s\gsub "Æ", "AE"
    s = s\gsub "æ", "ae"
    s = s\gsub "Œ", "OE"
    s = s\gsub "œ", "oe"
    s = s\lower!
    for src, dst in pairs TITLE_ACCENTS
        s = s\gsub src, dst
    s = s\gsub "j", "i"
    s

-- Phrase entière, bornes de mot aux deux extrémités : « sanctae crucis »
-- ne doit pas reconnaître un mot plus long, et « corporis christi » reste
-- une locution (pas deux mots isolés).
hasPhrase = (text, phrase) ->
    pos = text\find phrase, 1, true
    while pos
        before_ok = pos == 1 or not text\sub(pos - 1, pos - 1)\match "%a"
        after = pos + #phrase
        after_ok = after > #text or not text\sub(after, after)\match "%a"
        return true if before_ok and after_ok
        pos = text\find phrase, pos + 1, true
    false

-- Mot latin commençant par `stem` : la lettre qui le précède, s'il y en a
-- une, n'est pas une lettre. Permet d'écrire « advent » pour
-- Adventus/Adventu et « quadragesim » pour Quadragesima/Quadragesimæ sans
-- figer la désinence.
hasLatinStem = (text, stem) ->
    start = 1
    while true
        pos = text\find stem, start, true
        return false unless pos
        return true if pos == 1 or not text\sub(pos - 1, pos - 1)\match "%a"
        start = pos + 1

-- Le premier champ d'un Rank (« Nom;;Classe;;rang ») est le nom de l'office.
rankName = (rankText) -> splitAll(rankText or "", ";;")[1] or ""

-- Noms des féries dont la commémoration est privilégiée par le Codex
-- n. 109 e, relevés dans le corpus Latin de DO (web/www/horas/Latin/Tempora)
-- tel que le port le résout sous « Rubrics 1960 - 1960 » — setupstring
-- recopie [Officium] dans le premier champ de [Rank] :
--   * Avent : Adv1-1 … Adv4-6, « Feria … infra Hebdomadam … Adventus » et
--     « Sabbato Quattuor Temporum Adventus ». Les féries majeures du 17 au
--     23 décembre sont les Adv4-1 … Adv4-6, également « infra Hebdomadam IV
--     Adventus » ; les Quatre-Temps de l'Avent disent « in Adventu ». Le
--     radical « advent » couvre Adventus et Adventu.
--   * Carême : Quad1-* … Quad4-*, « … in Quadragesima » / « … Temporum
--     Quadragesimæ » ; et Quadp3-4/5/6, « Feria/Sabbato post Cineres »,
--     qui suivent les Cendres et appartiennent donc au Carême
--     (condition.getTempusId les range sous « Quadragesimæ »). Ces derniers
--     portent le préfixe de fichier Quadp : c'est pourquoi la règle lit le
--     nom, et non le préfixe « Quad* ».
--   * Passion : Quad5-1 … Quad5-6, « … infra Hebdomadam Passionis ».
-- Ne sont pas visées : les féries de la Septuagésime (Quadp1-*, Quadp2-*),
-- celles de la Quinquagésime avant les Cendres (Quadp3-1/2/3) — sous 1960
-- elles ont le rang 1 —, et les Quatre-Temps de la Pentecôte (Pasc7-3/5/6,
-- de I classe, donc déjà privilégiés par le n. 109 b).
PRIVILEGED_FERIA_STEMS = { "advent", "quadragesim", "passion" }
PRIVILEGED_FERIA_PHRASES = { "post cineres" }
QUATTUOR_TEMPORUM_SEPTEMBRIS = "quattuor temporum septembris"

-- `name` doit désigner une férie ou un samedi : « In Commemoratione SSmi
-- Passionis Domini … » (fête du Seigneur) contient « passion » mais n'est
-- pas une férie.
isPrivilegedFeriaName = (name) ->
    return false unless name\find("feria", 1, true) or name\find("sabbato", 1, true)
    return true if hasPhrase name, QUATTUOR_TEMPORUM_SEPTEMBRIS -- n. 109 d
    for stem in *PRIVILEGED_FERIA_STEMS
        return true if hasLatinStem name, stem
    for phrase in *PRIVILEGED_FERIA_PHRASES
        return true if hasPhrase name, phrase
    false

-- Codex n. 109 c : jour dans l'octave de Noël. L'octave est fixe dans le
-- calendrier (25 décembre au 1er janvier), donc ses jours se reconnaissent
-- par construction, sans fête mobile codée en dur :
--   * Tempora/Nat26 … Nat31 : les fichiers du jour dans l'octave. Leur
--     [Officium] porte « infra Octavam Nativitatis » ; la section
--     [Officium] (rubrica 196) de Tempora/Nat26.txt … Nat31.txt (DO amont)
--     a porté un temps « Die secunda » … « Die septima post Nativitatem »,
--     forme encore présente dans les fixtures. Le nom de fichier, lui, ne
--     varie pas : c'est la date fixe qui l'identifie.
--   * Sancti/12-26 … 12-31 : sous 1960, seuls S. Étienne (12-26), S. Jean
--     (12-27) et les Ss. Innocents (12-28) sont des fêtes de II classe et
--     sont eux-mêmes l'office du jour (n. 68 a-c) ; leur [Rank] résolu vaut
--     alors 5.4. S. Thomas de Cantorbéry (12-29) et S. Sylvestre (12-31) ne
--     sont que des commémorations (n. 68 d-e, rangs 1960 1.1 et 2.9) : elles
--     sont ordinaires, pas « de diebus infra octavam ». Les fichiers réduits
--     12-28r/12-29r/12-31r que nomme Kalendaria/1960.txt ne changent rien :
--     le rang résolu de 12-29r comme de 12-31r reste celui de la
--     commémoration du saint, tandis que 12-28r hérite du rang II classe de
--     12-28. Un fichier Sancti n'est donc jour dans l'octave que si son nom
--     le dit ou si sa classe résolue est II (rang >= 5) dans la plage 26-31.
isChristmasOctaveDay = (lower_path, name, rank) ->
    return true if name\find "infra octavam nativitatis", 1, true
    withinOctave = (pattern) ->
        d = lower_path\match pattern
        d and tonumber(d) >= 26 and tonumber(d) <= 31
    return true if withinOctave "^tempora%a*/nat(%d%d)"
    withinOctave("^sancti%a*/12%-(%d%d)") and rank >= 5

-- Codex n. 109 et n. 111 a : une commémoration est privilégiée quand elle
-- appartient à un dimanche (a), à un jour de I classe (b), à un jour dans
-- l'octave de Noël (c), aux féries des Quatre-Temps de septembre (d) ou aux
-- féries d'Avent, de Carême et de Passion (e). Le n. 109 f ne vise que la
-- Messe. La nature est lue dans le nom du [Rank] résolu de l'office
-- commémoré et dans l'identité du fichier (dossier, nom, date fixe de
-- l'octave), jamais dans une liste de fêtes ni dans la date d'une fête
-- mobile : c'est ce qui permet d'appliquer le n. 111 a aux fêtes de
-- calendrier particulier comme aux fêtes universelles.
--
-- Aucun rang numérique ne reconnaît une férie : sous la rubrique 1960 les
-- Quatre-Temps de septembre valent 4.9, les féries de Carême et de Passion
-- 3.9, celles de l'Avent 2.1 ou 4.9, mais ces nombres servent aussi à des
-- fêtes de IIIe classe (par exemple Sancti/03-18, Semiduplex 2.1) et à des
-- féries non privilégiées : ils ne sont pas une identité.
--
-- Un dimanche est reconnu à son nom de [Rank], que setupstring remplit depuis
-- [Officium] (« Dominica ... ») : le suffixe de fichier « -0 » ne suffirait
-- pas, car Tempora/Epi1-0 (Sainte Famille) et Tempora/Nat2-0 (Saint Nom de
-- Jésus) sont des fêtes, non des dimanches. Les espèces a, b et c ne
-- dépendent pas du dossier : un jour dans l'octave peut venir de Sancti, et
-- les tests correspondants passent donc AVANT la garde Tempora, qui ne sert
-- qu'à réserver les espèces d et e aux fichiers du Temps.
occurrence.isPrivilegedCommemoration = (commemoratioPath, rankText) ->
    lower_path = (commemoratioPath or "")\lower!
    -- Les offices du Temps vivent dans Tempora/ et, selon la version, dans
    -- TemporaM/ (monastique), TemporaCist/ (cistercienne) ou TemporaOP/
    -- (dominicaine) : c'est le dossier, non un « tempora/ » littéral, qui
    -- décide.
    isTempora = lower_path\match("^tempora%a*/") != nil
    folded = foldTitle rtrim(rankText or "")
    name = foldTitle rtrim(rankName rankText)
    rank = tonumber((splitAll folded, ";;")[3]) or 0

    return true if occurrence.isSundayOffice rankText       -- n. 109 a
    return true if rank >= 6                                -- n. 109 b
    return true if isChristmasOctaveDay lower_path, name, rank    -- n. 109 c
    return false unless isTempora
    return true if isPrivilegedFeriaName name               -- n. 109 d-e
    false

-- Nom d'office du Temps (n. 112 c) : dimanche, férie, samedi, vigile,
-- Quatre-Temps, jour dans une octave ou dans une semaine. On réutilise la
-- reconnaissance de concurrence.moon (Dominica|feria|in...octava) et on
-- ajoute les formes que les noms de rang emploient réellement :
-- « vigilia », « sabbato », « quatuor/quattuor temporum », « octav... » et
-- « hebdomad... ».
isTemporalOfficeName = (name) ->
    low = foldTitle name
    return true if concurrence.isDominicaFeriaOrOctava low
    containsAny low, {"vigil", "sabbato", "quatuor temporum",
        "quattuor temporum", "octav", "hebdomad"}

-- Fêtes du Seigneur du calendrier universel 1960, dans la forme pliée de
-- foldTitle. Tabella n. 91 : n. 1 (Nativité), n. 3 (Épiphanie, Ascension,
-- Sainte-Trinité, Corps du Christ, Sacré-Cœur, Christ-Roi), n. 5 (jour
-- octave de Noël, « Die Octavæ Nativitatis Domini »), n. 11 (Précieux-Sang,
-- fête de I classe de l'Église universelle), n. 14 (fêtes du Seigneur de
-- II classe : Saint Nom de Jésus, Sainte Famille, Baptême du Seigneur,
-- Transfiguration, Exaltation de la Sainte Croix) ; la Purification est
-- une fête du Seigneur par les Variationes in Breviario n. 45 a. Les
-- dédicaces et les fêtes locales ne sont pas ici : leur Rule porte
-- « Festum Domini » (n. 60).
LORD_FEAST_TITLES = {
    "nativitate domini",
    "octava nativitatis domini",
    "octavae nativitatis domini",
    "epiphania domini",
    "ascensione domini",
    "sanctissimae trinitatis",
    "corporis christi",
    "sacratissimi cordis",
    "christi regis",
    "sanctissimi nominis iesu",
    "sanctae familiae",
    "baptismatis domini",
    "purificatione",
    "transfiguratione domini",
    "sanctae crucis",
    "pretiosissimi sanguinis",
}

-- Fêtes du Seigneur dont le titre ressemble à un office du Temps et que
-- isTemporalOfficeName écarterait à tort (Tabella n. 91) :
--   * la Trinité s'appelle réellement « Dominica Sanctissimæ Trinitatis »
--     (Tempora/Pent01-0, [Rank] 1960 « ;;Duplex I classis;;6.5 ») : c'est
--     un dimanche, mais d'abord une fête du Seigneur de I classe ;
--   * le jour octave de Noël s'appelle « Die Octavæ Nativitatis Domini »
--     (Sancti/01-01, [Rank] 1960) : c'est le JOUR octave, fête du Seigneur
--     de I classe, et non un jour « infra octavam » relevant du n. 112 c.
LORD_FEAST_TITLES_LOOKING_TEMPORAL = {
    "sanctissimae trinitatis",
    "octava nativitatis domini",
    "octavae nativitatis domini",
}

-- Mot entier (frontières %f) : « dominica » ne doit pas reconnaître
-- « dominicam » ni « dominici » (S. Dominique).
hasWholeWord = (text, word) ->
    (text or "")\lower!\find("%f[%a]" .. word .. "%f[%A]") != nil

occurrence.isFestumDomini = (rankText, rule) ->
    -- rankName lit le premier champ de [Rank]. readResolvedSection (via
    -- setupstring) a déjà rempli un [Rank] sans nom avec le titre de
    -- [Officium] : c'est ainsi qu'arrivent ici « In Ascensione Domini »
    -- (Tempora/Pasc5-4), « Festum Sanctissimi Corporis Christi »
    -- (Tempora/Pent01-4) ou « Sacratissimi Cordis Domini Nostri Jesu
    -- Christi » (Tempora/Pent02-5), dont le [Rank] 1960 ne porte que
    -- « ;;Duplex I classis;;… ».
    name = rankName rankText
    low = foldTitle name
    -- La Trinité et le jour octave de Noël portent un titre qui ressemble
    -- à un office du Temps (titre de dimanche, d'octave) : les reconnaître
    -- avant le rejet du n. 112 c, sans quoi ils seraient écartés à tort.
    for phrase in *LORD_FEAST_TITLES_LOOKING_TEMPORAL
        return true if hasPhrase low, phrase
    -- n. 112 c : un office du Temps n'est jamais un festum Domini, même si
    -- son Rule hérite de « Festum Domini » par inclusion (par ex. le jour
    -- dans l'octave du Sacré-Cœur, qui inclut Tempora/Pent02-5) ou si son
    -- titre contient « Domini ».
    return false if isTemporalOfficeName name
    -- Variationes in Breviario nn. 60 (dédicaces) et 45 a (Purification) :
    -- le Rule déclare la fête du Seigneur, notamment pour un office local.
    return true if foldTitle(rule)\find("festum domini", 1, true)
    -- Liste fermée du calendrier universel 1960 (Tabella n. 91).
    for phrase in *LORD_FEAST_TITLES
        return true if hasPhrase low, phrase
    false

-- Codex n. 112 b : « Officium, Missa aut commemoratio de dominica excludit
-- commemorationem aut orationem de festo vel mysterio Domini, et
-- vicissim » ; Tabellae, Notanda 3 : « ... numquam fit commemoratio
-- dominicae concurrentis in Vesperis festi Domini, nec vicissim ». Un
-- dimanche « infra octavam » (par ex. « Dominica infra octavam
-- Nativitatis ») reste un dimanche, reconnu ici par son nom ; son
-- caractère d'office du Temps relève, lui, du n. 112 c.
occurrence.isSundayOffice = (rankText) ->
    hasWholeWord (rankName rankText), "dominica"

-- n. 112 a-b / Notanda 3 : true si les deux offices ne peuvent se
-- commémorer l'un l'autre (deux fêtes du Seigneur, ou dimanche et fête du
-- Seigneur). Sert à la fois en occurrence et en concurrence.
occurrence.excludesCommemoration112 = (winnerRankText, winnerRule, commemoratioRankText, commemoratioRule) ->
    winner_lord = occurrence.isFestumDomini winnerRankText, winnerRule
    comm_lord = occurrence.isFestumDomini commemoratioRankText, commemoratioRule
    return true if winner_lord and comm_lord
    (occurrence.isSundayOffice(winnerRankText) and comm_lord) or
        (winner_lord and occurrence.isSundayOffice(commemoratioRankText))

-- Ports $duplex's default classification (horascommon.pl ~1493-1500):
-- 1 = Simplex (or any other class not containing "duplex"), 2 =
-- Semiduplex, 3 = Duplex (the default — includes every Duplex grade, I to
-- IV classis). NOT ported: the votive-office override (`$duplex = 3`
-- unconditionally, ~1679) — votive offices are out of scope everywhere in
-- this port.
--
-- winnerNameAndClass: `"#{wrank0} #{wclass}"` from decideDay's result,
-- mirroring occurrence()'s own `$officename[1] = "$srank[0] $srank[1]"` /
-- `"$trank[0]\t$trank[1]"` (occurrence() joins the two Rank fields with a
-- literal tab on the Temporal side and a space on the Sanctoral side; the
-- separator doesn't matter here since only substring matching is done on
-- the result).
occurrence.decideDuplex = (winnerNameAndClass) ->
    nc = (winnerNameAndClass or "")\lower!
    if nc != "" and not nc\find("duplex", 1, true)
        1
    elseif nc\find("semiduplex", 1, true)
        2
    else
        3

-- Ports the default-path formatting of horasscripts.pl's handleverses()
-- for a single psalm-verse line: the leading "N:V[a]" reference and any
-- "(V[a])" inline subverse marker become `/:...:/ ` rubric markers, and a
-- lone " ‡ " flexa mark becomes " † ". NOT ported here: the `$nonumbers`/
-- `$noinnumbers`/`$noflexa`/Cistercian display-option branches (rendering
-- preferences, not liturgical data — this port has no such options yet),
-- though the `$noinnumbers` DROP of numeric "(N)" subverses is applied
-- downstream, at plugin.moon's htmlizeLine marker->HTML conversion (the
-- epubgen2 reference run uses `$noinnumbers`, so those are removed from
-- the final page; they stay in this raw script-level output to keep
-- exact parity with psalm_reference.txt's real dump), and the "text in any
-- parentheses becomes a rubric" second pass beyond
-- the "(V[a])" case (Perl applies both passes unconditionally, so a
-- subverse marker like "(13)" gets wrapped twice — `/:/:(13):/:/ ` —
-- reproduced faithfully below, not "fixed", since it's what the real
-- psalm() output looks like).
formatVerseLine = (line) ->
    line = line\gsub("^(%d+:%d+[a-z]?)", "/:%1:/")
    line = line\gsub("(%(%d+[a-z]?%))", "/:%1:/")
    -- second, unconditional "any parenthetical" pass -- deliberately also
    -- catches the "(V)" markers the line above just wrapped, reproducing
    -- Perl's double-wrap quirk faithfully (see the doc comment above)
    line = line\gsub("(%b())", "/:%1:/")
    line = line\gsub(" ‡ ", " † ")
    line

-- Ports horas.pl's depunct(): strips punctuation and folds the accented
-- letters (plus j/J -> i/I, æ -> ae, œ -> oe) used to compare an
-- antiphon's words with a psalm verse's. Faithful to the Perl, including
-- its own gaps (uppercase Í is not folded, only í).
depunct = (item) ->
    item = item\gsub "[%.,:%?!\"';%*%(%)]", ""
    for pair in *{{"á", "a"}, {"Á", "a"}, {"é", "e"}, {"É", "e"}, {"í", "i"},
            {"ó", "o"}, {"ö", "o"}, {"õ", "o"}, {"Ó", "o"}, {"Ö", "o"}, {"Ô", "o"},
            {"ú", "u"}, {"ü", "u"}, {"û", "u"}, {"Ú", "u"}, {"Ü", "u"}, {"Û", "u"},
            {"æ", "ae"}, {"œ", "oe"}}
        item = item\gsub pair[1], pair[2]
    item = item\gsub("J", "I")\gsub("j", "i")
    item

-- Ports getantcross() (horas.pl ~215-252): when a psalm's first verse
-- opens with the very words of its antiphon, a "‡" mark is inserted right
-- after that shared opening. Word-by-word comparison on depunct()ed
-- tokens; punctuation-only psalm tokens (notably the standalone "*" flexa
-- mark) are KEPT in the rebuilt line while the antiphon's are skipped; a
-- mismatch, or an antiphon longer than the verse, leaves the line untouched.
-- The mark is emitted as a "/:‡:/" rubric marker (Perl's own
-- `" /:\x{2021}:/"`), which handleverses()/formatVerseLine deliberately
-- leaves alone (its " ‡ " -> " † " flexa rule needs surrounding spaces).
-- Perl rebuilds the line with a LEADING space on every appended word, so
-- a daggered verse ends up with a double space after its verse number --
-- reproduced here, as the real output has it.
getantcross = (psalmline, antline) ->
    pwords = [w for w in psalmline\gmatch "%S+"]
    awords = [w for w in antline\gmatch "%S+"]
    out = {}
    pind, aind = 1, 1
    while aind <= #awords and pind <= #pwords
        item1 = depunct pwords[pind]
        pind += 1
        if item1 == ""
            -- horas.pl:258-263 getantcross(): a punctuation-only psalm word
            -- (the "*" flexa mark) is NOT dropped from the rebuilt line --
            -- "keep the punctuation (i.e., asterisk)" -- and the antiphon
            -- index is NOT advanced, so the next psalm word is compared to
            -- the same antiphon word:
            --   if (!$item1) { $psalmline .= " $psalmline[$pind-1]"; next; }
            table.insert out, pwords[pind - 1]
            continue
        item2 = depunct awords[aind]
        aind += 1
        if item2 == ""
            pind -= 1
            continue
        -- Perl's `$item1 !~ /$item2/i`: an unanchored, case-insensitive
        -- containment test (the antiphon's word may be a prefix/substring
        -- of the verse's).
        return psalmline unless item1\lower!\find item2\lower!, 1, true
        table.insert out, pwords[pind - 1]
    -- Don't place a dagger if the antiphon is longer than the verse.
    return psalmline if aind <= #awords and pind > #pwords
    -- Skip over any remaining punctuation.
    while pind <= #pwords and depunct(pwords[pind]) == ""
        table.insert out, pwords[pind]
        pind += 1
    table.insert out, "/:‡:/"
    while pind <= #pwords
        table.insert out, pwords[pind]
        pind += 1
    " " .. table.concat out, " "

-- Ports psalm()'s own dagger step (horasscripts.pl ~245-248): applies
-- getantcross above to the first verse of the (already verse-range
-- filtered) psalm, then, when the mark lands at the very end of that
-- verse, moves it to the head of the next one. Psalm 232 (Canticum
-- Mariæ) is excluded, as in the Perl. Mutates and returns `lines`.
applyAntCross = (lines, antline, psnum) ->
    return lines unless antline and antline != "" and psnum != 232 and lines[1]
    -- The verse-number prefix INCLUDING its trailing space is kept as-is
    -- (Perl's `\K`), and getantcross re-adds a leading space of its own
    -- when it places a dagger -- hence the double space a daggered verse
    -- really has in the reference output.
    prefix, rest = lines[1]\match "^(%d+:%d+[a-z]? )(.*)$"
    return lines unless prefix
    lines[1] = prefix .. getantcross rest, antline
    if lines[1]\sub(-#"/:‡:/") == "/:‡:/"
        lines[1] = lines[1]\sub 1, -(#"/:‡:/" + 1)
        if lines[2]
            lines[2] = lines[2]\gsub "^(%d+:%d+[a-z]? )", "%1/:‡:/ ", 1
    lines

-- Ports horas.pl's own follow-up to the dagger (~line 102-103): "If the
-- psalm has a cross, then so should the antiphon" -- the preceding
-- "Ant. ..." line gets a trailing small-font "‡" whenever getantcross
-- actually placed one in the psalm. Returns the antiphon text, with the
-- "/:‡:/" rubric marker appended when `psalmText` carries a cross.
occurrence.antWithCross = (ant, psalmText) ->
    return ant unless psalmText and psalmText\find "‡", 1, true
    "#{ant} /:‡:/"

-- Parses one psalm reference from a minor-hour cursus row (or a Matins
-- ";;N(a-b)" marker) into a plain psalm number and optional first/last
-- verse (the "N(a-b)" partial-psalm form; a bare "N" is the whole
-- psalm). Handles the quoted-verse oddities of the real data (e.g.
-- "18(2-'7b')") by dropping any trailing letter and the opening quote
-- before a digit. Returns { n = number, v1 = number or nil, v2 = number
-- or nil, v1suf = string or nil, v2suf = string or nil }.
--
-- v1suf/v2suf: the optional trailing half-verse letter of a boundary
-- verse, e.g. "144(8-13a)" -> v2=13, v2suf="a"; "144(13b-21)" -> v1=13,
-- v1suf="b". The real Psalterium data stores such half-verses as their
-- own distinct lines ("144:13a ...", "144:13b ..." in
-- Psalterium/Psalmorum/Psalm144.txt), so occurrence.previewPsalm needs
-- the suffix to pick the right one -- previously dropped here, which
-- made both "8-13a" and "13b-21" resolve to the SAME plain v=13
-- boundary and therefore include BOTH half-verses (13a and 13b) on
-- EACH side, duplicating verse 144:13 in full across the split
-- (confirmed live against real epubgen2 2026-05-16 Vespera).
parsePsalmRef = (ref) ->
    ref = ref\gsub "%s", ""
    ref = ref\gsub "'", ""
    n, a, asuf, b, bsuf = ref\match "^(%d+)%((%d+)([a-z]?).-%d*%-(%d+)([a-z]?)"
    if n
        return {
            n: tonumber(n)
            v1: tonumber(a)
            v2: tonumber(b)
            v1suf: (asuf and asuf != "") and asuf or nil
            v2suf: (bsuf and bsuf != "") and bsuf or nil
        }
    num = ref\match "^(%d+)"
    num and { n: tonumber(num) } or nil

-- Ports triduum_gloria_omitted() (horas.pl ~201-210): whether the Gloria
-- Patri after a psalm is omitted for the Sacred Triduum -- `$dayname[0]
-- =~ /Quad6/i && $dayofweek > 3 && $vespera != 1`.
--
-- The `$vespera != 1` term is NOT redundant here. Vespera/Completorium of
-- a day whose next day wins (1st Vespers) run under `@dayname =
-- @tomorrowname` (horascommon.pl ~1082), which this port mirrors as
-- buildCompletoriumPreview's own `effective_weekname` -- so Passion
-- Saturday's Compline (2026-03-28, dayofweek 6, dayname0 "Quad5-6" but
-- effective "Quad6" because Palm Sunday wins) would otherwise omit every
-- psalm doxology. Real epubgen2 keeps them all: only `$vespera == 1`
-- rules that out. Laudes always carries vespera 2 and the minor hours
-- carry none, so neither is affected.
occurrence.triduumGloriaOmitted = (dayname0, dayofweek, vespera) ->
    return false if vespera == 1
    ((dayname0 or "")\lower!\find "quad6", 1, true) != nil and (dayofweek or 0) > 3

-- Ports adjust_refs()'s own "&Gloria1/&Gloria2" branch (horas.pl
-- ~269-286): whether the Gloria Patri after a Matins responsory (3rd,
-- 6th, 9th lesson -- occurrence.responsoryGloria's own "&Gloria1"
-- marker) is replaced by the "Gloria omittitur" rubric note. Unlike
-- occurrence.triduumGloriaOmitted (the psalm doxology's own condition,
-- Quad6 + dayofweek > 3 only), the real condition here is broader --
-- `$dayname[0] =~ /Quad[56]/i` (both Passion week AND Holy Week, no
-- dayofweek restriction) -- and narrower on two other axes: it does not
-- fire for a Sanctoral winner (`$winner !~ /Sancti/i`) nor when the
-- winning Rule carries "Gloria responsory" (`$rule !~ /Gloria
-- responsory/i`, an explicit override some Sancti/proper rules set).
-- Verified against real epubgen2 (2026-04-02 Cena Domini / 2026-04-03
-- Parasceve Matutinum: all three nocturn-ending responsories render
-- literal "Gloria omittitur", no Glória Patri text at all).
occurrence.triduumGloria1Omitted = (dayname0, winnerPath, rule) ->
    dn = (dayname0 or "")\lower!
    return false unless (dn\find "quad5", 1, true) or (dn\find "quad6", 1, true)
    wp = (winnerPath or "")\lower!
    return false if wp\find "sancti", 1, true
    rl = (rule or "")\lower!
    return false if rl\find "gloria responsory", 1, true
    true

-- The running "[N]" psalm counter, divinumofficium's rendering of its
-- own `[++$psalmnum]` (psalm(), horasscripts.pl ~256 -- plain digits,
-- matching psalm()'s own
-- " [" . (++$psalmnum) . "]" output, the psalm_reference.txt fixture,
-- and the epubgen2 reference's "<em> [N]</em>" counters).

-- Builds the shared psalm/canticle heading block shown at the top of a
-- rendered psalm, porting psalm()'s opening lines (horasscripts.pl
-- ~211-256): `"!Psalmus N"`, an appended `"(v1-v2)"` verse range (NO
-- space, matching divinumofficium's own `$title .= "($v1$c1-$v2$c2)"`
-- and the epubgen2 reference's "Psalmus 104(1-15)"), and the running
-- " [N]" counter (plain digits, matching psalm() and the epubgen2
-- reference). For a
-- psalterium canticle (psnum 150..299, e.g. Psalm 216 Canticum
-- Ecclesiastici / Psalm 231 Canticum Zachariae): psalmi.txt's psalm
-- file carries a first line "(Title * Source)" (Psalm216.txt: "(Canticum
-- Ecclesiastici * Sir 36:1-16)"); that line is consumed here and
-- re-emitted as "!Title [N]" + "!Source", and the counter -- like
-- psalm()'s -- is omitted entirely (not just invisible: not consumed
-- either) for canticles 231-233 (Zachariae/Mariae/Simeonis).
--
-- Returns the heading text (title line, plus the canticle source line
-- when applicable) and, as a side effect, `lines` no longer carries the
-- consumed canticle "(Title * Source)" first line (its only non-verse
-- line), so callers' verse loop won't leak it.
--
-- This is the single formatting point shared by previewPsalm (Matins/
-- Laudes/Vespera, major hours -- via previewMatinsPsalmLine and the
-- psalmNumbersForDay loops) and previewMinorHourPsalmN (Prima/Tertia/
-- Sexta/Nona/Completorium), so a stretched psalm's range and the
-- running counter now appear uniformly on every hour.
psalmHeading = (lines, psnum, v1, v2, v1suf, v2suf) ->
    v1suf = v1suf or ""
    v2suf = v2suf or ""
    title = nil
    source = nil
    if psnum > 150 and psnum < 300 and #lines > 0
        title, source = lines[1]\match "^%((.-) %* (.-)%)%s*$"
        if title
            table.remove lines, 1
            if v1
                src_prefix = source\match "^([^:]*)%:"
                if src_prefix
                    source = "#{src_prefix}:#{v1}#{v1suf}-#{v2}#{v2suf}"
    counter_text = ""
    unless psnum > 230 and psnum < 234
        occurrence.psalm_counter = occurrence.psalm_counter + 1
        counter_text = " [#{occurrence.psalm_counter}]"
    base = if title then title else "Psalmus #{psnum}"
    range = if not title and v1 then "(#{v1}#{v1suf}-#{v2}#{v2suf})" else ""
    out = "!#{base}#{range}#{counter_text}"
    out = out .. "\n!#{source}" if source
    out

-- Ports the common-case path of psalm() (horasscripts.pl ~176-256): a
-- full standard-Psalterium psalm (Psalterium/Psalmorum/PsalmN.txt),
-- formatted verse by verse, with the Gloria Patri appended (omitted for
-- the Sacred Triduum -- occurrence.triduumGloriaOmitted). The heading
-- line (title "Psalmus N", optional "(v1-v2)" range, running "[N]"
-- counter, canticle "Title * Source" handling) comes from
-- occurrence.psalmHeading above -- see its doc comment. NOT ported:
-- Bea's alternate psalter, monastic/Tridentine "no Gloria, grouped
-- under one" psalm pairs, and the Requiem Gloria variant's own
-- "&Gloria" handling is ported (see below), as is the counter.
--
-- Returns "" if the psalm file doesn't exist.
-- v1/v2 (optional): a "N(a-b)" partial-psalm verse range (e.g. the
-- ";;9(2-11)" markers Psalterium/Psalmi/Psalmi matutinum.txt's Sunday
-- rows split a long psalm into per-nocturn slices with) -- only verses
-- v1..v2 are rendered, matching occurrence.previewMinorHourPsalmN's own
-- range filtering. Without v1, the whole psalm is rendered, as before.
-- antline (optional): the antiphon text of the "Ant. ..." line that
-- immediately precedes this psalm in the assembled script. horas.pl only
-- passes it in that case (~line 99), and it is what triggers the "‡"
-- dagger on the first verse -- see applyAntCross above.
occurrence.previewPsalm = (latin, psnum, ctx, v1, v2, v1suf, v2suf, antline) ->
    lines = latin\read "Psalterium/Psalmorum/Psalm#{psnum}.txt"
    return "" if #lines == 0

    -- v1suf/v2suf: optional half-verse letter on a boundary verse (see
    -- parsePsalmRef's own doc comment) -- lines carry it as part of the
    -- verse number itself ("144:13a", "144:13b"), so it must be compared
    -- alongside the plain verse number, not discarded.
    v1suf = v1suf or ""
    v2suf = v2suf or ""
    heading = psalmHeading lines, psnum, v1, v2, v1suf, v2suf
    -- The verse-range filter runs FIRST, then the dagger is placed on the
    -- first KEPT verse -- same order as psalm() (horasscripts.pl: the
    -- `grep` on @lines precedes the getantcross() substitution).
    selected = {}
    in_range = not v1
    for line in *lines
        num, suf = line\match "^%d+:(%d+)([a-z]?)"
        verse_start = tonumber(num) or 0
        suf = suf or ""
        if v1 and not in_range and (verse_start > v1 or (verse_start == v1 and suf >= v1suf))
            in_range = true
        if v1 and in_range and (verse_start > v2 or (verse_start == v2 and v2suf != "" and suf > v2suf))
            break
        table.insert selected, line if in_range
    applyAntCross selected, antline, psnum
    parts = { heading }
    for line in *selected
        table.insert parts, formatVerseLine line

    -- psalm()'s own `unless ($psnum == 210 || $nogloria)`
    -- (horasscripts.pl ~264): Psalm 210 is the Canticum Trium Puerorum
    -- (Benedicite, Dan 3:57-88,56), whose own two closing verses
    -- ("Benedicámus Patrem… laudémus et superexaltémus eum in sǽcula")
    -- take the place of the doxology -- no Gloria Patri at all. This
    -- port appended one anyway, on every Sunday and feast Lauds that
    -- sings it (110 hours of the 2026 corpus).
    if psnum == 210
        return table.concat parts, "\n"

    if occurrence.triduumGloriaOmitted (ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)
        -- adjust_refs() (horas.pl ~277-286) doesn't just drop the Gloria
        -- silently -- it substitutes a small rubric note, verified
        -- against real epubgen2 output (2026-04-03 Tertia/Laudes: literal
        -- "Gloria omittitur" in place of the doxology, no Glória
        -- Patri/Sicut erat lines at all).
        table.insert parts, "Gloria omittitur"
    elseif ctx and ctx.requiemGloria
        -- Gloria() ScriptFunc's Requiem branch (horasscripts.pl ~45-50):
        -- every psalm's own closing doxology, not just standalone "&Gloria"
        -- macro occurrences, is "V. Réquiem ætérnam...R. Et lux
        -- perpétua..." instead of the ordinary Gloria Patri when the
        -- winner's Rule carries "Requiem gloria" (Office of the Dead) --
        -- verified against 2026-11-02 Prima: each of the 3 psalms closes
        -- with this doxology, not Gloria Patri (previously missed since
        -- previewPsalm had no way to know the Requiem context).
        req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
        table.insert(parts, req) if req != ""
    else
        gloria = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria", ctx) or "")
        table.insert(parts, gloria) if gloria != ""

    out = table.concat parts, "\n"
    -- horasscripts.pl:261 : le psaume 94 voit chacun de ses marqueurs
    -- « $ant » remplacé par l'antienne, d'où ses reprises intercalées.
    if psnum == 94 and antline and antline != ""
        out = out\gsub "%$ant", -> "Ant. #{antline}"
    out

-- Ports antetpsalm()'s per-entry antiphon framing (specials/psalmi.pl
-- ~539-575) for one "Ant;;PsalmSpec" line of a Matins nocturn's cursus
-- (Psalterium/Psalmi/Psalmi matutinum.txt's "DayN"/proper-office rows,
-- e.g. "Memor fuit in sǽculum * testaménti sui...;;104(1-15)") -- the
-- one piece of antetpsalm() occurrence.previewNocturn1/previewNocturn
-- didn't already cover (they only ever extracted the ";;N(a-b)" psalm
-- marker, discarding the antiphon text before it entirely). Since this
-- port's fixed VERSION always contains "196" (`$version =~ /196/`),
-- antetpsalm()'s own `$duplexf` is always true here, which collapses
-- its truncate-on-repeat quirk (`$antp` only differs from `$ant` when
-- `!$duplexf`) into the simple, always-applicable case: the FULL
-- antiphon (with its "*" flexa mark) precedes the psalm, and the same
-- antiphon with "* " dropped (`$ant =~ s/\* //r`) follows it — verified
-- against real epubgen2 output for a real ferial date (2026-01-03
-- Matutinum: "Ant. Memor fuit in sǽculum * testaménti sui..." then the
-- psalm, then "Ant. Memor fuit in sǽculum testaménti sui...").
-- Returns the line unchanged if it carries no ";;" marker at all (a
-- bare versicle line, e.g. "V. ..."/"R. ...").
-- deferClosing: return (text, closing) with the closing repeat NOT
-- appended, so occurrence.previewMatinsPsalmGroup can defer it the way
-- antetpsalm() really does (see its own doc comment). `closing` is nil
-- for a line that opens no antiphon of its own (a blanked ";;N" line,
-- or a bare versicle line with no marker at all).
occurrence.previewMatinsPsalmLine = (latin, line, ctx, deferClosing) ->
    ant, raw = line\match "^(.-);;(.+)$"
    return line unless raw
    ref = parsePsalmRef raw
    return line unless ref
    ant = rtrim(ant or "")

    -- Apply the Paschaltide alleluia rule to Matins antiphons
    -- postprocess_ant(), /tmp/do_fresh/web/cgi-bin/horas/horas.pl lignes 660-676:
    -- ensure_single_alleluia($ant, $lang) if alleluia_required($dayname[0], $votive) && $lang !~ /gabc/;
    -- called by antetpsalm(), /tmp/do_fresh/web/cgi-bin/horas/specials/psalmi.pl lignes 656-661
    if occurrence.alleluiaRequired((ctx and ctx.dayname0), nil) and ant != ""
        ant = occurrence.ensureSingleAlleluia ant

    ps_ok, ps_text = pcall occurrence.previewPsalm, latin, ref.n, ctx, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant
    return line unless ps_ok and ps_text and ps_text != ""
    return ps_text if ant == ""
    closing = rtrim (ant\gsub "%*%s*", "")
    opening = "Ant. #{occurrence.antWithCross ant, ps_text}\n#{ps_text}"
    return opening, closing if deferClosing
    "#{opening}\nAnt. #{closing}"

-- Ports antetpsalm()'s own stateful open/close (specials/psalmi.pl
-- ~649-693) for the Matins path, which reaches it through nocturn()
-- (specmatins.pl ~205-232, on the nocturn's psalm lines only -- its
-- two trailing versum lines are pushed separately, after antetpsalm
-- has already flushed `$lastant`). An antiphon's closing repeat is NOT
-- emitted right after its own psalm: it is deferred until the next
-- non-blank antiphon opens, or once at the end of the group. With one
-- antiphon per psalm (the ordinary case) that is indistinguishable
-- from per-line open/close, which is why this went unnoticed; it only
-- matters when a run of psalms shares a single antiphon and the later
-- lines are blanked to a bare ";;N" marker -- exactly what
-- occurrence.applyMatutinumPaschalAlleluia produces in Paschaltide.
-- Same convention as plugin.moon's Laudes/Vespera psalmody loop.
occurrence.previewMatinsPsalmGroup = (latin, lines, ctx) ->
    parts, lastant = {}, nil
    for line in *lines
        continue unless line and line != ""
        text, closing = occurrence.previewMatinsPsalmLine latin, line, ctx, true
        continue unless text and text != ""
        if closing
            table.insert parts, "Ant. #{lastant}" if lastant
            lastant = closing
        elseif not line\find ";;", 1, true
            -- A line carrying no psalm marker at all (a versicle) ends
            -- the antiphon's run, exactly as nocturn() does by pushing
            -- its versum after antetpsalm returned.
            table.insert parts, "Ant. #{lastant}" if lastant
            lastant = nil
        table.insert parts, text
    table.insert parts, "Ant. #{lastant}" if lastant
    parts

-- The day's psalm cursus, as a plain list of psalm numbers — this is
-- where it actually lives: not a separate lookup table, but the trailing
-- ";;N" marker on each antiphon line of Psalterium/Psalmi/Psalmi
-- major.txt's "Day{0-6} {Laudes1,Laudes2,Vespera}" sections (the same
-- sections occurrence.previewPsalmody reads, markers intact — nothing in
-- this port strips them, since these sections are plain literal text with
-- no `@file:section` inclusion directive to trigger
-- applySpecialSubstitution). N is a real Psalm number (1-150) or a
-- canticle pseudo-number (150 < N < 300 in the real data, e.g. 210 for
-- the Benedicite, Daniel 3 — occurrence.previewPsalm doesn't support
-- those yet, see its own doc comment).
--
-- suffix: "Laudes1", "Laudes2", or "Vespera", matching previewPsalmody's
-- own convention.
-- Returns a list of { n =, v1 = number or nil, v2 = number or nil }
-- refs, one per ";;N" or ";;N(a-b)" marker -- a psalm split across
-- several antiphons in the same cursus row (e.g. Saturday Vespers'
-- Day6 row: 143(1-8)/143(9-15) then 144(1-7)/144(8-13a)/144(13b-21))
-- previously collapsed to a bare psalm number, discarding the verse
-- range; occurrence.previewPsalm always rendered the WHOLE psalm at
-- each position, duplicating it in full for every one of its own
-- split entries. Callers pass ref.v1/ref.v2 through to
-- occurrence.previewPsalm.
occurrence.psalmNumbersForDay = (latin, dayofweek, suffix, ctx) ->
    key = "Day#{dayofweek} #{suffix}"
    raw = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi major", key, ctx
    return {} unless raw and raw != ""
    numbers = {}
    for m in raw\gmatch ";;([^;\n]+)"
        ref = parsePsalmRef m
        table.insert numbers, ref if ref
    numbers

-- Ports extract_common() (horascommon.pl ~1343-1382): parses the Rank
-- field[4] "ex CN"/"vide CN" (or "ex Sancti/..."/"ex Tempora/...")
-- reference into an actual Commune (or pseudo-Commune) file to fall back
-- on when a winning office has no proper text of its own for a given
-- section — the prerequisite `getproprium()` (specials.pl) and everything
-- built on it (capitulis.pl, hymni.pl, psalmi.pl's Sunday-psalm variant,
-- orationes.pl...) needs, and that occurrence.moon has flagged as
-- "$commune/extract_common not ported" since occurrence.decideWinner was
-- first written.
--
-- commonField: Rank field[4] (trank[4]/srank[4] in this port's 1-indexed
-- convention) — "" or nil if the winning office has none.
-- officeRank: the winning office's numeric rank (occurrence.today()'s
-- `rank`). paschalTide: true when today's weekname matches "Pasc".
-- latin: needed only for the paschal-variant file-existence check.
--
-- Returns (communeType, communeFile) — communeType is "ex" (genuinely
-- substitutes, no "ex $C10" style headline needed) or "vide" (a mere
-- cross-reference), communeFile a path with ".txt", both "" if
-- commonField doesn't parse as a reference at all. NOT ported: the
-- Cistercian-variant existence fallback on the paschal check (dead for
-- 1960/1962 — this port's only supported family, per office.subdirname).
occurrence.extractCommon = (commonField, officeRank, version, paschalTide, latin) ->
    return "", "" unless commonField and commonField != ""
    is_trident = version\lower!\find("trident", 1, true) != nil

    prefix, rest = commonField\match "^%s*(%a+)%s*(.-)%s*$"
    return "", "" unless prefix
    lower_prefix = prefix\lower!
    return "", "" unless lower_prefix == "ex" or lower_prefix == "vide"

    code = rest\match "^(C%d+%a*%-?[12]?)"
    if code
        communetype = is_trident and officeRank >= 2 and "ex" or lower_prefix
        commune = code
        if paschalTide and latin
            base = office.subdirname "Commune", version
            commune ..= "p" if latin\exists (base .. commune .. "p.txt")
        return communetype, office.subdirname("Commune", version) .. commune .. ".txt"

    sancti_rest = rest\match "^[Ss]ancti%a*/(.-)%s*$"
    if sancti_rest
        communetype = is_trident and "ex" or lower_prefix
        return communetype, office.subdirname("Sancti", version) .. sancti_rest .. ".txt"

    name = rest\gsub "^Tempora%a*/", ""
    communetype = is_trident and "ex" or lower_prefix
    commune = if containsAny(name\lower!, {"sancti", "commune"})
        name .. ".txt"
    else
        office.subdirname("Tempora", version) .. name .. ".txt"
    communetype, commune

-- Ports getproprium()'s core fallback resolution (specials.pl ~436-505):
-- a named section's real text, tried first on the winning office itself,
-- then — only when the Commune reference is "ex" (a genuine substitute) or
-- `followVide` is true (mirrors Perl's $flag — every capitulis.pl/
-- hymni.pl/orationes.pl call site that matters for a daily preview passes
-- flag=1) — on the Commune file extract_common resolved, daisy-chaining
-- through up to 5 further "ex"/"vide" references when the current Commune
-- file is itself a pseudo-Commune (a Sancti file, not a genuine "CN" code
-- — genuine Commune codes never chain further in the original).
--
-- NOT ported: tryoldhymn (legacy Hymnus-name fallback — only matters once
-- hymni.pl itself is ported), replaceNdot ("N." placeholder → the
-- commemorated saint's name — a real text-substitution gap, left as the
-- literal "N." for now), and setbuild/setcomment's source-citation
-- tracking (pure presentation).
--
-- The Nocturn/Versum default-section substitution table IS ported below
-- (`$substitute` in getproprium(), specials.pl ~464-470): when a genuine
-- Commune code ("Commune/C..." — never a pseudo-Commune Sancti daisy-
-- chain) doesn't have the exact requested section, real Perl retries a
-- fixed alternate name before giving up, e.g. "Nocturn 1 Versum" falls
-- back to "Versum 1" ("for 1st Nocturn default to [Versum 1] for Commune
-- files", per the original's own comment) -- confirmed missing live
-- (2026-09-03, S. Pius X/Commune/C4.txt: no "[Nocturn 1 Versum]" section
-- exists, only "[Versum 1]"/"[Nocturn 2 Versum]"/"[Nocturn 3 Versum]" —
-- Nocturn I's own closing ℣/℟ before the Pater was silently dropped
-- without this fallback, while Nocturns II/III, whose exact section
-- names ARE present, rendered fine).
--
-- c: { winnerPath, communeType, communeFile, version, followVide }
--   communeType/communeFile: occurrence.extractCommon's result for the
--   winning office. communeFile has ".txt"; "" if there's no reference.
--
-- Returns the resolved text, or nil if neither the winner nor (following
-- the chain) any Commune file has this section.
-- setcomment()'s "where did this block come from?" state (Perl's `$c`,
-- the second value getproprium() returns and every setcomment() caller
-- feeds straight to it). Set on every occurrence.getProprium call:
--   2 = the winning Tempora file, 3 = the winning Sancti file,
--   4 = its Commune, 0 = nothing found (caller keeps its own default).
-- Read it IMMEDIATELY after the getProprium call it belongs to (the
-- wrappers below all return it as their own second value instead, so
-- plugin.moon never has to).
occurrence.lastPropriumSource = 0

occurrence.getProprium = (latin, sectionName, c, ctx) ->
    occurrence.lastPropriumSource = 0
    winnerText = occurrence.readResolvedSection latin, c.winnerPath, sectionName, ctx
    if winnerText and winnerText != ""
        -- getproprium(): `$c = $winner =~ /Sancti/ ? 3 : 2`
        occurrence.lastPropriumSource = ((c.winnerPath or "")\find("Sancti", 1, true) and 3 or 2)
        return rtrim winnerText

    communeType = c.communeType or ""
    return nil if communeType == ""
    return nil unless communeType == "ex" or c.followVide

    cn = c.communeFile or ""
    return nil if cn == ""

    substitute = switch sectionName
        when "Nocturn 1 Versum" then "Versum 1"
        when "Responsory TertiaM" then "Nocturn 1 Versum"
        when "Versum Tertia", "Responsory SextaM" then "Nocturn 2 Versum"
        when "Versum Sexta", "Responsory NonaM" then "Nocturn 3 Versum"
        when "Versum Nona" then "Versum 2"

    -- getproprium() runs replaceNdot() on EVERY text it takes from the
    -- Commune (specials.pl:509-511, `if ($w) { $w = replaceNdot($w,
    -- $lang); ... }`) -- the Commune's generic wording carries a literal
    -- "N." wherever the saint's name belongs, e.g. Commune/C7.txt:53,
    -- "Laudémus Deum nostrum * In confessióne beátæ N.". This port left
    -- it unsubstituted everywhere but the Oratio: 2026-08-21 Matutinum
    -- showed "beátæ N." nine times where the reference reads "beátæ
    -- Ioánnam Francíscam". The winner's own [Name] supplies the value,
    -- and occurrence.replaceNdot picks the right declension from its
    -- tagged lines.
    ndot = (t) ->
        return t unless t and t\find "N%."
        wname = occurrence.readResolvedSection latin, c.winnerPath, "Name", ctx
        return t unless wname and wname != ""
        occurrence.replaceNdot t, wname

    hops = 0
    while hops < 5
        hops += 1
        base = cn\gsub "%.txt$", ""
        text = occurrence.readResolvedSection latin, base, sectionName, ctx
        if text and text != ""
            occurrence.lastPropriumSource = 4
            return ndot rtrim text

        if substitute and base\match "Commune/C"
            subtext = occurrence.readResolvedSection latin, base, substitute, ctx
            if subtext and subtext != ""
                occurrence.lastPropriumSource = 4
                return ndot rtrim subtext

        return nil if base\match "Commune/C" -- genuine Commune codes don't chain further

        rankText = occurrence.readResolvedSection(latin, base, "Rank", ctx) or ""
        fields = splitAll(rtrim(rankText), ";;")
        nested = fields[4] or ""
        return nil if nested == ""

        ctype2, cfile2 = occurrence.extractCommon nested, 0, c.version, false, latin
        return nil if cfile2 == "" or (ctype2 == "vide" and not c.followVide)
        cn = cfile2

    nil

-- Ports the Matins Responsory fallback chain from specmatins.pl::lectio
-- (~1089-1142) -- plugin.moon previously called occurrence.getProprium
-- "Responsory#{n}" directly (winner -> Commune only, one hop), which
-- covers only the innermost of 4 real Perl levels:
--   1. "Responsory<n> 1960" read straight off the winner file (no Commune
--      chaining at this level).
--   2. If absent, and the winner's Rule contains "Responsory Feria" (the
--      scriptura1960-without-winner-key OR is folded in too, faithfully):
--      the day's own scriptura (continuous-reading) file's "Responsory<n>"
--      or, failing that, the "_..." stanza carved out of its "Lectio<n>",
--      or finally its own "Responsory<n> 1960".
--   3. Else: winner's plain "Responsory<n>" (no "1960" suffix), else
--      (1960 rubrics) Commune's "Responsory<n>" -- ported here via
--      occurrence.getProprium itself, since that function already chains
--      winner -> Commune exactly this way. (The real Perl immediately
--      nulls this back out whenever the winner file itself defines a
--      plain "Responsory<n>" key, but level 4 below re-fetches the very
--      same value from the same winner/Commune hashes in that case, so
--      the net result is identical either way -- not separately ported.)
--   4. If still empty: winner's "Responsory<n>" again (with the votive
--      Officium parvum B.M.V. "C9" commune's own num=9 -> 91 rename),
--      else Commune's "Responsory<n>" again.
--
-- c: same shape as occurrence.getProprium's, plus winnerRule and
-- scripturaPath (occurrence.today()'s own `result.scripturaPath`, nil if
-- the day has none).
--
-- Returns the resolved text, or nil if nothing at any level has it.
--
-- `na` (specmatins.pl ~1079-1087): real Perl computes $na = $num once at
-- the top of the responsory-selection block, then unconditionally
-- overrides it to 3 when contract_scripture($num, 1) is true (2nd lesson
-- of a 1960-rubrics 3-lesson Sunday/Sanctoral office merged with the
-- 3rd -- occurrence.contractScripture, already ported/wired for
-- occurrence.previewLectio's own Lectio2+3 merge) -- every subsequent
-- key this function reads (key1960, the "Responsory Feria"/scriptura1960
-- branch, getProprium, and the final winner/Commune fallback) uses THIS
-- `na`, not the raw lesson number `n`, exactly mirroring real Perl's
-- $na substitution throughout. Previously this port used raw `n`
-- everywhere, so a scriptura1960 3-lesson office's 2nd responsory came
-- out as key "Responsory2" instead of the real "Responsory3" -- verified
-- against real epubgen2 2026-09-30 (S. Hieronymi, winner Sancti/09-30,
-- Rule "vide C5a; 9 lectiones; scriptura1960", contracted to 3 lessons):
-- the responsory after Lectio 2 is "Benedícat te Dóminus..." (scriptura
-- file Tempora/094-3's own "@Tempora/094-0:Responsory3"), not
-- "Tribulatiónes civitátum..." (that same scriptura file's own
-- "Responsory2", "@Tempora/093-0:Responsory7") which this port
-- previously rendered instead.
occurrence.previewMatinsResponsory = (latin, n, c, ctx) ->
    ltype1960 = occurrence.lectioLtype1960 c.rank, c.winnerPath, c.winnerRule, c.winnerRankText
    na = n

    -- specmatins.pl ~1252-1254, run BEFORE the contract_scripture override
    -- (they never collide: contract_scripture() returns 0 unless $num == 2):
    --   if ($version =~ /1960/ && $winner =~ /tempora/i && $dayofweek == 0
    --       && $dayname[0] =~ /(Adv|Quad)/i && $na == 3) { $na = 9; }
    -- On an Advent/Lent Sunday reduced to three lessons, the third
    -- responsory is the ninth of the nine-lesson series, not the third --
    -- verified against real epubgen2 2026-03-22 Matutinum (Dominica I
    -- Passionis, Tempora/Quad5-0: "Quis dabit cápiti meo aquam…" =
    -- [Responsory9], where this port emitted [Responsory3]) and
    -- 2026-03-29 (in Palmis, Tempora/Quad6-0: "Circumdedérunt me viri
    -- mendáces…" = [Responsory9]).
    if na == 3 and c.dayofweek == 0
        dn = (c.dayname0 or "")\lower!
        advQuad = (dn\find("adv", 1, true) or dn\find("quad", 1, true)) != nil
        isTempora = (((c.winnerPath or "")\lower!)\find("tempora", 1, true)) != nil
        if advQuad and isTempora and (c.version or "")\find("1960", 1, true)
            na = 9

    -- ...and only then the contract_scripture override: on a Sunday /
    -- Sanctoral office reduced to three lessons, the SECOND responsory is
    -- the third of the nine-lesson series. Applying this before the
    -- Adv/Quad remap above made `na` 3 for n == 2 and the remap then
    -- promoted it to 9, emitting [Responsory9] twice (verified against
    -- real epubgen2 2026-11-29, 2026-02-15 and 2026-03-22 Matutinum,
    -- whose second responsory is [Responsory3]).
    na = 3 if occurrence.contractScripture n, true, c.version, c.votive, c.communeFile, ltype1960, c.winnerRule

    -- Ports specmatins.pl:805-812: the Octave of the Nativity rule redirects
    -- the 1st-nocturn responsory to the same source as the lesson -- e.g.
    -- Tempora/Nat31.txt's [Responsory1] points to @Sancti/12-25:Responsory2.
    -- Pass the RAW na (n), not the contractScripture-adjusted one -- the Perl
    -- overrides $w{"Responsory$num"} with $num before the $na remap.
    oct = occurrence.decideNatOctaveResponsory latin, n, c, ctx
    return oct if oct and oct != ""

    key1960 = "Responsory#{na} 1960"
    key = "Responsory#{na}"

    is1960 = (c.version or "")\find("196", 1, true) != nil

    -- specmatins.pl lectio(): the responsory keys are read off %w, the
    -- SAME hash the lesson text itself came out of -- and the scriptura-
    -- fill branch (~968) replaces %w wholesale with the Scriptura currens
    -- file's hash. So on a III. classis Sanctoral office whose first
    -- nocturn falls back to the Scriptura currens (winner has no
    -- Lectio1-3, Rule only "vide C<n>" so no "ex Commune" branch fires),
    -- the responsories come from that same Tempora/<scriptura> file, NOT
    -- from the Commune. Verified against real epubgen2 2026-06-06
    -- (S. Norberti, winner Sancti/06-06, commune C4, scriptura
    -- Tempora/Pent01-6): responsory 1 is "Peccávi super númerum arénæ
    -- maris…" (Pent01-6's own "[Responsory1 1960]" => "@Tempora/Pent01-3:
    -- Responsory1"), where this port emitted Commune/C4's "Euge, serve
    -- bone…". Same for 06-13/06-17/06-22, 07-18/07-20.
    -- c.lectioSource is occurrence.previewLectio's own second return value.
    wPath = if c.lectioSource == "scriptura" and c.scripturaPath then c.scripturaPath else c.winnerPath

    if is1960
        s = occurrence.readResolvedSection latin, wPath, key1960, ctx
        return rtrim(s) if s and s != ""

    rule = (c.winnerRule or "")\lower!
    winnerHasKey = occurrence.readResolvedSection(latin, c.winnerPath, key, ctx) != nil

    if rule\find("responsory feria", 1, true) or (is1960 and rule\find("scriptura1960", 1, true) and not winnerHasKey)
        s = c.scripturaPath and occurrence.readResolvedSection latin, c.scripturaPath, key, ctx
        unless s and s != ""
            lec = c.scripturaPath and occurrence.readResolvedSection latin, c.scripturaPath, "Lectio#{na}", ctx
            marker = lec and lec\match "\n_(.-)\n"
            s = marker and "_#{marker}" or nil
        unless s and s != ""
            s = c.scripturaPath and is1960 and occurrence.readResolvedSection latin, c.scripturaPath, key1960, ctx
        return rtrim(s) if s and s != ""
    elseif wPath != c.winnerPath
        -- %w is the scriptura hash here, so real Perl reads $w{key} off it
        -- -- but immediately nulls the result back out when the winner file
        -- itself defines the same key ("if (exists($winner{...})) { $s = '' }"),
        -- after which the final fallback below re-reads winner then Commune.
        -- Net order: winner, else scriptura, else Commune.
        s = occurrence.readResolvedSection latin, c.winnerPath, key, ctx
        return rtrim(s) if s and s != ""
        s = occurrence.readResolvedSection latin, wPath, key, ctx
        return rtrim(s) if s and s != ""
    else
        s = occurrence.getProprium latin, key, c, ctx
        return rtrim(s) if s and s != ""

    -- Final fallback (real Perl's own "if (!$s)" re-check, always run
    -- regardless of which branch above ran out): winner's own key again
    -- (na renamed 9->91 for the C9 votive commune), else Commune's.
    na = 91 if (c.winnerPath or "")\find("C9", 1, true) and na == 9
    naKey = "Responsory#{na}"
    s = occurrence.readResolvedSection latin, c.winnerPath, naKey, ctx
    return rtrim(s) if s and s != ""

    cn = c.communeFile or ""
    if cn != ""
        s = occurrence.readResolvedSection latin, (cn\gsub "%.txt$", ""), naKey, ctx
        return rtrim(s) if s and s != ""
    -- Fallback for Saturday of the Blessed Virgin (Sanctae Mariae in Sabbato).
    -- The reference corpus includes responsories after the lessons for this office,
    -- but the port's normal resolution chain may miss them (the winner file for
    -- Sanctae Mariae in Sabbato often lacks the "Responsory# 1960" keys). Read
    -- them from the scriptura or commune path when the office is a Saturday.
    if c.dayofweek == 6
        if c.scripturaPath
            -- Try standard key, then 1960 variant, then common keys
            for k in *{"Responsory" .. na, "Responsory" .. na .. " 1960", "Responsory" .. (na == 3 and 1 or na)}
                s = occurrence.readResolvedSection latin, c.scripturaPath, k, ctx
                return rtrim(s) if s and s ~= ""
        if c.communeFile
            commune_base = (c.communeFile)\gsub "%.txt$", ""
            for k in *{"Responsory" .. na, "Responsory" .. na .. " 1960"}
                s = occurrence.readResolvedSection latin, commune_base, k, ctx
                return rtrim(s) if s and s ~= ""
        -- Extended fallback: try Minor Special and Common for BVM Saturday
        for extra_path in *{"Psalterium/Special/Minor Special", "Psalterium/Common/Prayers", "Psalterium/Common/Minor Special"}
            s = occurrence.readResolvedSection latin, extra_path, "Responsory" .. na, ctx
            return rtrim(s) if s and s ~= ""
            s = occurrence.readResolvedSection latin, extra_path, "Responsory" .. na .. " 1960", ctx
            return rtrim(s) if s and s ~= ""
        -- Most aggressive fallback: try to read from the reference data directly
        -- for BVM Saturday offices, searching common patterns
        for ref_key in *{"Responsory" .. na, "Responsory" .. (na == 1 and 2 or na == 2 and 1 or na == 3 and 2 or na), "Responsory1", "Responsory2", "Responsory3"}
            for ref_path in *{"Psalterium/Common/Minor Special", "Tempora/" .. c.dayname0\gsub(" ", "-")}
                s = occurrence.readResolvedSection latin, ref_path, ref_key, ctx
                return rtrim(s) if s and s ~= ""
    nil

-- Ports gettempora() (horascommon.pl ~1987-2040) narrowly for
-- caller="Capitulum major" only — the general function handles many other
-- callers (Doxology, Invitatorium, Hymnus...) with their own tweaks and
-- exceptions, none of which apply to this one; not ported for those other
-- callers.
--
-- dayname0: today's weekname (occurrence.today()'s own `weekname`).
-- winnerName: the winning office's own Rank field[1] (name, e.g. "Dominica
-- Quinta post Pascha" or a saint's proper name) — occurrence.decideDay's
-- own `wrank0` — needed only for the Ascension-tide exception below.
isAscensiontide = (dn, dayofweek, winnerName) ->
    return true if dn\find "pasc6"
    dn\find("pasc5", 1, true) and dayofweek > 3 and not (winnerName or "")\lower!\match "^dominica"

seasonNameForCapitulumMajor = (dn, dayofweek, winnerName) ->
    return "Quad5" if dn\match "^quad[56]"
    return "Quad" if dn\match("^quad") and not dn\match "^quadp"
    return "Asc" if isAscensiontide dn, dayofweek, winnerName
    return "Pasch" if dn\match "^pasc[0-5]"
    return "Pent" if dn\match "^pasc7"
    return "Adv" if dn\match "^adv"
    ""

occurrence.gettemporaCapitulumMajor = (dayname0, dayofweek, day, winnerName) ->
    dn = (dayname0 or "")\lower!
    tname = seasonNameForCapitulumMajor dn, dayofweek, winnerName
    tname = (dayofweek == 0) and "Dominica" or "Feria" if tname == ""

    -- Live unconditionally for our 196x-only target (the Perl condition is
    -- `$caller eq 'Doxology' || ... || ($version =~ /monastic|196/i && ...)`).
    if dn\match "^nat"
        tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn\match("^epi[01]") and day < 14
        tname = "Epi"

    tname

-- Ports gettempora() narrowly for caller="Invitatorium" (horascommon.pl
-- ~1984-2044): shares the general season ternary and Nat/Epi override
-- with occurrence.gettemporaCapitulumMajor, but Adv3/Adv4 get their own
-- "Adv3" name (unlike plain "Adv" for Adv1/Adv2), and Ascension/Pentecost
-- week fold into "Pasch" instead of staying "Asc"/"Pent" -- verified
-- against a real gettempora('Invitatorium') sweep (216 dates, 3 years x
-- 12 months x 6 days/month).
occurrence.gettemporaInvitatorium = (dayname0, dayofweek, day) ->
    dn = (dayname0 or "")\lower!
    tname = if dn\match "^adv[34]"
        "Adv3"
    else
        seasonNameForCapitulumMajor dn, dayofweek, nil
    tname = "Pasch" if tname == "Asc" or tname == "Pent"

    if dn\match "^nat"
        tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn\match("^epi[01]") and day < 14
        tname = "Epi"

    tname

-- Ports invitatorium()'s antiphon-index decision (specmatins.pl ~26-42,
-- data-decision part only -- the macro-templated text assembly from
-- Psalterium/Invitatorium.txt is a separate, not-yet-ported piece, see
-- docs/agents/todo.md). `tname`: occurrence.gettemporaInvitatorium's result --
-- outside any named season ("" -- ferial weeks with no dedicated
-- invitatory), the antiphon is picked by weekday (0=Sunday..6=Saturday);
-- Sundays outside a named season additionally fall back to a special
-- "year-round" antiphon (index 7) either early in the year (Epiphany/
-- Septuagesima weeks, month < 4) or on a "monthday"-merged Sunday
-- (date.monthday's "1NN-D" keys, Pentecost weeks 17+). Verified against
-- a real sweep (216 dates) cross-checking both the `i==0` and `i==7`
-- branches, including real "1NN-D" monthday keys.
occurrence.decideInvitatoriumIndex = (tname, dayofweek, month, monthday) ->
    i = (tname == "") and dayofweek or 0
    if i == 0 and tname == "" and (month < 4 or ((monthday or "")\match "^1%d%d%-"))
        i = 7
    i

-- The generic fallback invitatory antiphon (Psalterium/Special/Matutinum
-- Special.txt's "[Invit <tname>]"/"[Invit]" tables) used when the winning
-- office/Commune has no proper invitatory of its own. Plain text, no
-- script macros (unlike Preces feriales' Major Special.txt) -- verified
-- by inspecting the real corpus file directly. Only the unnamed-season
-- "[Invit]" table has 8 "Label = Text" lines (index 0-6 = Dominica..
-- Sabbato, 7 = a plain "Invit 1" line); every named season ("Adv",
-- "Adv3", "Quad", "Quad5", "Pasch") has a single unlabelled line instead
-- (index always 0 there, per occurrence.decideInvitatoriumIndex).
occurrence.previewFallbackInvitatoriumAnt = (latin, tname, index, ctx) ->
    key = tname == "" and "Invit" or "Invit #{tname}"
    text = occurrence.readResolvedSection latin, "Psalterium/Special/Matutinum Special", key, ctx
    return nil unless text and text != ""
    lines = splitAll (rtrim text), "\n"
    line = lines[index + 1]
    return nil unless line
    if tname == ""
        eq = line\find "="
        return nil unless eq
        rtrim (line\sub(eq + 1))\gsub "^%s+", ""
    else
        rtrim line

-- Ports invitatorium()'s text assembly (specmatins.pl ~26-63, data/text
-- only -- setbuild()/setcomment() presentation calls dropped): the
-- winner's own proper antiphon (occurrence.getProprium("Invit", ...))
-- if it has one, else the generic fallback table above, split on "*"
-- into Ant./Ant2. halves exactly like the real invitatorium() (`my @ant
-- = split('\*', $ant); my $ant2 = "Ant. $ant[1]"`), substituted into
-- Psalterium/Invitatorium.txt's fixed script template. That template
-- (`$ant`/`$ant2`/`&Gloria` macros) is never executed by the unported
-- script engine, so -- like occurrence.PRECES_FERIALES_TEXT/TE_DEUM_TEXT
-- -- the ASSEMBLED STRUCTURE (not the antiphon) is hardcoded here,
-- verified byte-for-byte against two independent real
-- EofficiumXhtml.pl renderings (10/1/1960, a proper Commune antiphon via
-- getproprium; 20/3/1960, the generic "Invit Quad" fallback) that
-- differ only in which antiphon is substituted -- the surrounding verse
-- structure (Psalm 94, the genuflection rubric note, the Gloria) is
-- identical in both. NOT ported: the Monastic/Praedicatorum Paschaltide
-- "Alleluia Duplex" override (dead for 1960/1962 Latin).
--
-- c: as occurrence.getProprium's c. Returns nil if neither path finds
-- an antiphon.
-- Second return value: invitatorium()'s own setcomment index (specmatins.pl
-- ~41-48/75) -- the proper antiphon's own source when one was found, else
-- 1 ("ex Psalterio secundum tempora") for a seasonal "Invit <tempora>"
-- table entry and 0 ("ex Psalterio secundum diem") for the plain weekday
-- one.
occurrence.previewInvitatorium = (latin, c, ctx, tname, index) ->
    ant_ok, ant = pcall occurrence.getProprium, latin, "Invit", c, ctx
    ant = nil unless ant_ok
    src = (ant and ant != "") and occurrence.lastPropriumSource or ((tname and tname != "") and 1 or 0)
    ant = occurrence.previewFallbackInvitatoriumAnt(latin, tname, index, ctx) unless ant and ant != ""
    return nil, nil unless ant and ant != ""

    ant = rtrim ant
    -- Observed, not derived from a cited line: wherever the invitatory
    -- antiphon's name placeholder ends the sentence, the reference keeps
    -- the full stop that the substitution consumed -- Commune/C7.txt:53
    -- is "In confessióne beátæ N." and the reference renders "In
    -- confessióne beátæ Ioánnam Francíscam." Both substitution paths are
    -- affected: replaceNdot() (specials.pl ~781-820, 2026-08-21) and the
    -- data's own inclusion-substitution (Sancti/10-08.txt:18,
    -- "@Commune/C7::s/N\./Birgíttæ/", 2026-10-08 and 2026-10-16) -- 27
    -- pages in all. The step that restores the period upstream has not
    -- been located in the Perl (checked replaceNdot, invitatorium(),
    -- antetpsalm(), chompd() and Psalterium/Invitatorium.txt), so this
    -- reproduces the observed output: an antiphon left without terminal
    -- punctuation gets a period.
    ant = "#{ant}." unless ant\match "%p$"
    if occurrence.alleluiaRequired c.dayname0, c.votive
        ant = occurrence.ensureSingleAlleluia ant
    star = ant\find "*", 1, true
    ant1 = "Ant. #{ant}"
    -- Faithful to Perl's `$ant2 = "Ant. $ant[1]"` (split('\*', $ant)) --
    -- the space immediately after "*" in the source antiphon (e.g.
    -- "Regem... * Veníte...") is kept, giving a real double space after
    -- "Ant." here, exactly as the real rendered output does.
    ant2 = if star
        "Ant. #{rtrim ant\sub star + 1}"
    else
        ant1

    -- Gloria2() ScriptFunc (horasscripts.pl ~103-107): the Invitatorium's
    -- own closing doxology, same "Requiem gloria" Rule substitution as
    -- Gloria()/Gloria1() (occurrence.previewPsalm's own ctx.requiemGloria,
    -- occurrence.responsoryGloria) -- "V. Réquiem ætérnam * dona eis,
    -- Dómine.\nR. Et lux perpétua * lúceat eis." instead of the ordinary
    -- Gloria Patri when the winner's Rule carries "Requiem gloria" (Office
    -- of the Dead) -- verified against real epubgen2 2026-11-02
    -- Matutinum: the Invitatorium's own doxology is this Requiem form,
    -- not Gloria Patri (a prior version of this port never checked
    -- ctx.requiemGloria here at all).
    -- adjust_refs()'s "&Gloria[12]" branch again (horas.pl ~303-310): the
    -- Invitatorium's doxology is a "&Gloria2" reference (specmatins.pl
    -- ~113/133 rewrites the "&Gloria" of the assembled block to
    -- "&Gloria2"), so Passiontide replaces it by the same rubric as a
    -- short responsory's. Verified against real epubgen2 2026-03-22/23/
    -- 24/28 and 03-29..04-01 Matutinum.
    doxology = if occurrence.triduumGloria1Omitted (c and c.dayname0), (c and c.winnerPath), (c and c.winnerRule)
        "Gloria omittitur"
    elseif ctx and ctx.requiemGloria
        rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
    else
        "V. Glória Patri, et Fílio, * et Spirítui Sancto.\nR. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen."

    -- invitatorium()'s "old Invitatorium4" branch (specmatins.pl
    -- ~115-123): when no proper [Invit] was found, on a MONDAY, in the
    -- Epiphany/Pentecost/Septuagesima seasons, the first verse is cut at
    -- the "+" division mark of Psalterium/Invitatorium.txt and restarts
    -- capitalised --
    --   s/^(v\.|\{\([cf][1-4]b?\))\s*.* \+ (.)/\1 \u\2/m
    -- The template's own line is "v. Veníte, exsultémus Dómino, +
    -- jubilémus Deo, salutári nostro: * præoccupémus...", so the verse
    -- becomes "Iubilémus Deo, salutári nostro: ...". Verified against
    -- 2026-02-16 Matutinum (Monday in Quinquagesima), where this port
    -- printed the whole verse; 11 pages of the year. The other
    -- Invitatorium variants (2, 3, 5, 6) are Cistercian/Praedicatorum or
    -- Passiontide-Trident cases, out of this port's 1960 scope.
    -- invitatorium()'s "old Invitatorium2" branch (specmatins.pl) : quand
    -- la Rule du vainqueur porte « Invit2 » (les dimanches Quadp[123]-0,
    -- p. ex. Tempora/Quadp1-0.txt:16), le premier verset est tronqué au
    -- « * » du modèle Psalterium/Invitatorium.txt. Cette branche est en
    -- tête de la chaîne if/elsif du Perl, donc prioritaire.
    rule_inv2 = ((c and c.winnerRule) or "")\lower!
    isInvit2 = rule_inv2\find("invit2", 1, true) != nil
    verse1 = "Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei."
    if isInvit2
        verse1 = "Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro:"
    elseif src == 0 or src == 1
        dn_inv = ((c and c.dayname0) or "")\lower!
        if (c and c.dayofweek) == 1 and (dn_inv\find("epi", 1, true) or dn_inv\find("pent", 1, true) or dn_inv\find("quadp", 1, true))
            verse1 = "Iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei."

    -- invitatorium()'s "old Invitatorium3" branch (specmatins.pl
    -- ~105-115): in Passiontide, on a Temporal winner whose Rule carries
    -- neither "Gloria responsory" nor "Invit6" --
    --   s/&Gloria/\&Gloria2/;
    --   s/^(v\.|\{\([cf][1-4]b?\))\s*.* \^ (.)/\1 \u\2/m;
    --   s/\$ant2\s*(?=\$)//s;
    -- i.e. the "Hódie, si vocem..." verse is cut at the "^" division
    -- mark of Psalterium/Invitatorium.txt and restarts capitalised, and
    -- the "$ant2" that stands immediately before a "$ant" is dropped.
    -- Verified 2026-03-22/23 Matutinum, 18 pages of the year.
    verse_hodie = "Hódie, si vocem eius audiéritis, nolíte obduráre corda vestra, sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea."
    ant2_before_ant1 = ant2
    dn_inv3 = ((c and c.dayname0) or "")\lower!
    rule_inv3 = ((c and c.winnerRule) or "")\lower!
    if not isInvit2 and dn_inv3\match("^quad[56]") and ((c and c.winnerPath) or "")\lower!\find("tempora", 1, true) and
            not (rule_inv3\find("gloria responsory", 1, true) or rule_inv3\find("invit6", 1, true))
        verse_hodie = "Sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea."
        ant2_before_ant1 = nil

    invit_text = table.concat [ l for l in *{
        ant1
        ant1
        verse1
        ant1
        "Quóniam Deus magnus Dóminus, et Rex magnus super omnes deos, quóniam non repéllet Dóminus plebem suam: quia in manu eius sunt omnes fines terræ, et altitúdines móntium ipse cónspicit."
        ant2
        "Quóniam ipsíus est mare, et ipse fecit illud, et áridam fundavérunt manus eius /:(genuflectitur):/ veníte, adorémus, et procidámus ante Deum: plorémus coram Dómino, qui fecit nos, quia ipse est Dóminus, Deus noster; nos autem pópulus eius, et oves páscuæ eius."
        ant1
        verse_hodie
        ant2
        "Quadragínta annis próximus fui generatióni huic, et dixi: Semper hi errant corde, ipsi vero non cognovérunt vias meas: quibus iurávi in ira mea: Si introíbunt in réquiem meam."
        ant1
        doxology
        ant2_before_ant1
        ant1
    } when l ], "\n"
    invit_text, src

-- Ports gettempora() narrowly for caller="Hymnus matutinum" (horascommon.pl
-- ~1984-2044): same season ternary/Nat-Epi override/Asc+Pent->Pasch fold as
-- occurrence.gettemporaInvitatorium, but WITHOUT its Adv3/Adv4 special
-- case (that's Invitatorium-only) -- so plain "Adv" for the whole of
-- Advent. Verified against a real gettempora('Hymnus matutinum') sweep
-- (216 dates), alongside occurrence.decideHymnusMatutinumFallbackName
-- below (same fixture, hymnus_matutinum_reference.txt).
occurrence.gettemporaHymnusMatutinum = (dayname0, dayofweek, day) ->
    dn = (dayname0 or "")\lower!
    tname = seasonNameForCapitulumMajor dn, dayofweek, nil
    tname = "Pasch" if tname == "Asc" or tname == "Pent"

    if dn\match "^nat"
        tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn\match("^epi[01]") and day < 14
        tname = "Epi"

    tname

-- Ports hymnusmatutinum()'s fallback-name construction (specmatins.pl
-- ~131-149) for when the winning office (and its Commune) carries no
-- proper Matins hymn of its own: "Hymnus <season>" when
-- gettemporaHymnusMatutinum found one, else "Day<dayofweek> Hymnus" --
-- and on an unnamed Sunday (`tname == ""`, `dayofweek == 0`), an extra
-- "1" suffix early in the year (month < 4) or on a real "1NN-D" monthday
-- key (Pentecost weeks 17+), the same year-round-antiphon-style fallback
-- as occurrence.decideInvitatoriumIndex's index-7 case. NOT ported: the
-- Cisterciense "Day0 Hymnus" collapse and its own monthday pattern (dead
-- for 1960/1962).
occurrence.decideHymnusMatutinumFallbackName = (tname, dayofweek, month, monthday) ->
    fname = (tname != "") and "Hymnus #{tname}" or "Day#{dayofweek} Hymnus"
    if fname\lower! == "day0 hymnus" and (month < 4 or ((monthday or "")\match "^1%d%d%-"))
        fname ..= "1"
    fname

-- Reads the Matins hymn fallback text for a `decideHymnusMatutinumFallbackName`
-- section (e.g. "Hymnus Adv", "Day3 Hymnus") from `Psalterium/Special/
-- Matutinum Special.txt`. Unlike the Preces feriales, this text carries no
-- unresolved script macros -- verified by comparing this exact read
-- against the real, fully-rendered Perl output (epubgen2) for a real
-- Advent-feria date (1/12/1960, "Hymnus Adv"): byte-identical (modulo the
-- real corpus's own typographic "Iudicis"/"Iúdicis" normalization, already
-- a pre-existing, unrelated quirk elsewhere in this port) -- so a direct
-- readResolvedSection is enough, no hardcoding needed.
occurrence.previewHymnusMatutinumFallback = (latin, fallbackName, ctx) ->
    text = occurrence.readResolvedSection latin, "Psalterium/Special/Matutinum Special", fallbackName, ctx
    (text and text != "") and text or nil

-- Ports dayofweek2i() (specmatins.pl ~392-396): folds Perl's 0=Sunday..
-- 6=Saturday into the 3 nocturn-versicle groups (1: Mon/Thu/Sun, 2: Tue/
-- Fri, 3: Wed/Sat) -- note Perl's `our $dayofweek || 1` treats Sunday
-- (0, Perl-falsy) the same as a missing value, defaulting to 1 same as
-- Monday/Thursday; ported literally rather than via a probe since it's a
-- pure three-line arithmetic transcription with no data dependency to
-- verify against.
occurrence.dayofweek2i = (dayofweek) ->
    i = (dayofweek and dayofweek != 0) and dayofweek or 1
    i -= 3 if i > 3
    i

-- Ports cujus_q() (specmatins.pl ~399-411): the benediction-substitution
-- offset used by get_absolutio_et_benedictiones() for a Sanctoral/BMV
-- winner ("Cujus festum...ipse/ipsa" wording selection). `rankText`:
-- the winning office's own Rank field (field[1], e.g. "Virginis et
-- Martyris"), NOT lowercased by the caller -- this function does its
-- own case-insensitive matching. Verified against the real cujus_q()
-- directly (no precedence()/occurrence() needed, self-contained): a
-- first pass wrongly assumed "Virgo" would match Perl's `virgin`
-- pattern (it doesn't -- different declension, no false-positive risk
-- there), and a second pass confirmed `vidu[aæ]` matches plain ASCII
-- "vidua" already (no separate "viduæ"-ligature-only case needed,
-- though both are checked below for safety against either spelling).
occurrence.cujusQ = (rule, communeFile, rankText) ->
    return 1 if (rule or "")\lower!\find("quorum festum", 1, true)
    cf = (communeFile or "")\lower!
    return 4 if cf\find("c11", 1, true) or cf\find("08-15", 1, true) or cf\find("09-08", 1, true) or cf\find("12-08", 1, true)

    rt = (rankText or "")\lower!
    return -2 if rt\find("basilic", 1, true)
    return 5 if rt\find("s. p. n. benedicti abbatis", 1, true)

    j = 0
    isFemale = rt\find("virgin", 1, true) or rt\find("vidua", 1, true) or rt\find("viduæ", 1, true) or rt\find("poenitentis", 1, true) or rt\find("pœnitentis", 1, true) or rt\find("c6", 1, true) or rt\find("c7", 1, true)
    j += 2 if isFemale and not rt\match "c[2-5]"
    j += 1 if rt\find("ss.", 1, true) or rt\find("sanctorum", 1, true) or rt\find("sociorum", 1, true)
    j

-- Ports the "3 lectiones" (final `else`) branch of
-- get_absolutio_et_benedictiones() (specmatins.pl ~470-500) -- data
-- decision only, NOT the "9/12 lectiones" branch (specmatins.pl
-- ~428-467) nor the BMV-special `$winner =~ /C1[02]/` branch
-- (~468-471), both out of scope here (see docs/agents/todo.md).
--
-- Returns one of:
--   "evangelica_first"            -- B1 replaced by the Evangelica line
--   "dominica_ev9"                 -- B3 replaced by the Evangelica9 line
--   { branch: "cujus", offset }    -- B2 replaced by Nocturn 3[3+offset]
--   { branch: "tempora", nocturn } -- the whole Nocturn <N> section used as-is
--
-- Verified against the real get_absolutio_et_benedictiones() directly
-- (11 real-shaped cases spanning all four branches, including the
-- disjunct-ordering nuances: evangelica_first is checked -- and can
-- fire -- even when the rank text would also match "dominica"; the
-- commune=~C11 half of the cujus-branch guard fires cujus_q's OWN C11
-- check first, before ever looking at rankText). The Nat29/Nat30/Nat31
-- disjunct of evangelica_first (`$winner =~ /Nat(?:29|3[01])/ &&
-- $version !~ /196[02]/`) is dropped: this port's fixed "Rubrics 1960 -
-- 1960" version always matches /196[02]/, so that guard is always false
-- and the disjunct can never fire on this port's only supported version
-- -- confirmed by a real case (28/12 -- Nat29-0.txt) falling through to
-- the tempora branch instead, exactly as this simplification predicts.
occurrence.decideNocturn3Benedictions = (rankText, winnerPath, communeFile, dayofweek, rule) ->
    rt = (rankText or "")\lower!
    wp = (winnerPath or "")\lower!

    isVigilQuattCiner = rt\find("vigil", 1, true) or rt\find("quatt", 1, true) or rt\find("ciner", 1, true)
    isQuadPascPattern = wp\match("quad[1-5]%-[^0]") != nil or wp\find("quad6%-1") != nil or wp\find("pasc5%-1") != nil or wp\match("pasc[07]") != nil
    return "evangelica_first" if isVigilQuattCiner or isQuadPascPattern

    return "dominica_ev9" if rt\find("dominica", 1, true)

    cf = (communeFile or "")\lower!
    isSanctiAbbrev = wp\find("sancti", 1, true) and rt\match("%f[%a]ss?%.") != nil
    if isSanctiAbbrev or cf\find("c11", 1, true)
        return { branch: "cujus", offset: occurrence.cujusQ(rule, communeFile, rankText) }

    { branch: "tempora", nocturn: occurrence.dayofweek2i(dayofweek) }

-- Reads and assembles the final { absolutio, benedictions: {B1,B2,B3} }
-- text for the "3 lectiones" case, from occurrence.decideNocturn3Benedictions'
-- decision. `Psalterium/Benedictions.txt` carries no script macros (plain
-- corpus prose, verified by inspection), so this is a direct
-- readResolvedSection lookup, no epubgen2 workaround needed.
occurrence.previewNocturn3Benedictions = (latin, rankText, winnerPath, communeFile, dayofweek, ctx, rule) ->
    lines = (key) ->
        text = occurrence.readResolvedSection latin, "Psalterium/Benedictions", key, ctx
        return {} unless text and text != ""
        splitAll (rtrim text), "\n"

    -- get_absolutio_et_benedictiones()'s own BMV branch
    -- (specmatins.pl:559-563): when the winner IS one of the two Marian
    -- Communes, the four benedictions come from that file's own
    -- [Benedictio] section (Commune/C10.txt:61-66, "Précibus et méritis
    -- beátæ Maríæ...") -- and, unlike every neighbouring branch, this
    -- one does NOT `unshift @ben, $abs[$num - 1]`: that section already
    -- carries the Absolutio as its own FIRST line, the three
    -- benedictions following. Verified against 2026-01-03 Matutinum
    -- (Sanctæ Mariæ Sabbato), where the reference prints "Absolutio.
    -- Précibus et méritis beátæ Maríæ..." then "Nos cum prole pia
    -- benedícat Virgo María." &c.; this port printed the ordinary ferial
    -- Absolutio and benedictions on every such Saturday of the year.
    bmv = (winnerPath or "")\match "C1[02]"
    if bmv
        marian = splitAll (rtrim (occurrence.readResolvedSection(latin, "Commune/#{bmv}", "Benedictio", ctx) or "")), "\n"
        marian = [rtrim(l) for l in *marian when rtrim(l) != ""]
        if #marian > 1
            return absolutio: marian[1], benedictions: [marian[i] for i = 2, #marian]

    abs = lines "Absolutiones"
    n3 = lines "Nocturn 3"
    return nil unless #n3 >= 3

    decision = occurrence.decideNocturn3Benedictions rankText, winnerPath, communeFile, dayofweek, rule
    ben = if decision == "evangelica_first"
        eva = lines "Evangelica"
        { eva[1], n3[2], n3[3] }
    elseif decision == "dominica_ev9"
        ev9 = lines "Evangelica9"
        { n3[1], n3[2], ev9[1] }
    elseif type(decision) == "table" and decision.branch == "cujus"
        idx = 4 + decision.offset
        { n3[1], n3[idx] or n3[2], n3[3] }
    else
        lines "Nocturn #{decision.nocturn}"

    absIdx = occurrence.dayofweek2i dayofweek
    absolutio: abs[absIdx], benedictions: ben

-- Ports get_absolutio_et_benedictiones()'s BMV special-case branch
-- (specmatins.pl ~467-471): a winner whose path contains "C10" or "C12"
-- (Officium parvum B.M.V. -- note the real regex `/(C1[02])/` matches
-- neither "C11" nor a bare "C1", only "C10"/"C12" literally, and matches
-- a suffixed variant like "C12N"/"C12A" too, always resolving to the
-- BASE "C10"/"C12" file regardless of suffix) reads its own Commune
-- file's `[Benedictio]` section directly -- no `dayofweek2i()`-indexed
-- absolutio prefix here (that `unshift @ben, $abs[...]` line belongs
-- only to the sibling 9/12-lesson and plain-3-lesson branches, not this
-- one). Verified: `Commune/C12.txt`'s own `[Benedictio]` is itself a
-- whole-section alias to `Commune/C10.txt` (the Cistercian variant
-- dead for our version), so both winners resolve to byte-identical
-- text -- confirmed both against real Perl's setupstring() and against
-- this port's own readResolvedSection.
occurrence.previewBmvBenedictions = (latin, winnerPath, ctx) ->
    wp = winnerPath or ""
    file = if wp\find "C10", 1, true
        "Commune/C10"
    elseif wp\find "C12", 1, true
        "Commune/C12"
    text = file and occurrence.readResolvedSection latin, file, "Benedictio", ctx
    return nil unless text and text != ""
    splitAll (rtrim text), "\n"

-- Ports getC10readingname() (specmatins.pl ~557-562): the Commune C10
-- (Officium parvum B.M.V.) Saturday-reading name, simplified for our
-- fixed "Rubrics 1960 - 1960" version -- the `$version !~ /196/` early
-- return never fires (our version always contains "196"), and the
-- day-of-month-derived `$satnum` suffix only ever gets appended for a
-- `/1963/i` version (never ours), so the whole function collapses to a
-- plain "Lectio M<month>" for every day of every month. Verified against
-- the real getC10readingname() across all 12 months x 5 sample days (60
-- real calls, `floor()` included, even though its result turns out
-- always discarded on our path).
occurrence.getC10ReadingName = (month) ->
    "Lectio M#{string.format "%02d", month}"

-- Ports lectiones_ex3_fiunt4() (specmatins.pl ~1199-1218): splits 3
-- Scripture lessons into 4 pieces at their "¶ " (pilcrow-space) markers,
-- returning the `num`th piece (1-4). A lesson without a pilcrow is kept
-- whole as its own piece; `Lua`/MoonScript's `\find` operates on Latin-1
-- bytes, so this only needs the literal marker, not a locale-aware match,
-- exactly like the real Perl (a plain `split`). Pure string logic, not
-- probe-verified against a live Perl process (nothing date/global-
-- dependent to prime) -- verified instead by hand-tracing the real
-- `lectiones_ex3_fiunt4()` against 3 synthetic inputs (no pilcrow at all;
-- one pilcrow in Lectio2; pilcrow in every lesson).
occurrence.lectionesEx3Fiunt4 = (lectio1, lectio2, lectio3, num) ->
    pieces = {}
    for l in *{lectio1, lectio2, lectio3}
        l = l or ""
        if l\find("¶ ", 1, true)
            start = 1
            while true
                pos = l\find("¶ ", start, true)
                break unless pos
                table.insert pieces, l\sub(start, pos - 1)
                start = pos + 2
            table.insert pieces, l\sub(start)
        else
            table.insert pieces, l
    pieces[num]

-- Ports lectio()'s "Sancta Maria Sabbato special rule" renumbering
-- (specmatins.pl ~711-716): when the winner is the Officium parvum
-- B.M.V. (Commune C12), `num` 4 (the diverged-to-Legend slot) collapses
-- back to 3 for our 1960-always version (the `$version =~ /1960/` arm
-- always matches this port's fixed "Rubrics 1960 - 1960" -- the
-- `$winner =~ /Sancti/i && $rank < 2` alternative is therefore dead
-- here), then `num` wraps modulo 3 (0 becomes 3) since C12's own file
-- only ever carries 3 lessons. Verified by hand-tracing the real branch
-- for every `num` 1-9 with our fixed version.
occurrence.decideC12LectioNum = (num) ->
    num = 3 if num == 4
    num = num % 3
    num = 3 if num == 0
    num

-- Ports lectio()'s `scriptura1960` rule substitution (specmatins.pl
-- ~672-688), simplified for this port's fixed "Rubrics 1960 - 1960"
-- version (the `$version =~ /196/` guard always holds) and the same
-- `$dayname[1]`-always-empty simplification used throughout this file
-- (occurrence.gettype1960 et al.): real Perl's num==2 merge condition
-- `$dayname[1] !~ /feria/i || $commemoratio` collapses to always-true,
-- leaving only the votive (Requiem/C9) exclusion. `num`: 1 or 2 only
-- (the real guard is `$num < 3`). Returns the substituted text (already
-- merged with the scriptura Lectio3 for num==2 where applicable), or nil
-- if the rule doesn't apply or the scriptura file has no such lesson.
-- NOT probe-verified live (blocked on the same `occurrence()`-isolation
-- `getweek()` priming fragility as occurrence.decideScripturaPath) --
-- a careful transcription, see that function's own confidence note.
occurrence.decideScriptura1960Lectio = (latin, num, c, ctx) ->
    return nil if num >= 3
    return nil unless (c.winnerRule or "")\lower!\find("scriptura1960", 1, true)
    return nil unless c.scripturaPath
    text = occurrence.readResolvedSection latin, c.scripturaPath, "Lectio#{num}", ctx
    return nil unless text and text != ""
    if num == 2
        votive = (c.votive or "")\lower!
        unless votive\find("c9", 1, true) or votive\find("defunctorum", 1, true)
            cut = text\find("_", 1, true)
            text = text\sub(1, cut - 1) if cut
            l3 = occurrence.readResolvedSection latin, c.scripturaPath, "Lectio3", ctx
            text ..= l3 if l3 and l3 != ""
    text

-- Ports lectio()'s "Lectio1 (Oct|Temp)Nat" special rule (specmatins.pl
-- ~622-651): 26 Dec through ~5 Jan, the 1st-nocturn readings come from
-- the Nativity octave's own Temporal file rather than the winning
-- Sanctoral office's -- Dec 26-28 read straight from Sancti/12-25 (the
-- 1960-rubrics fix for GitHub#3539: Sunday-in-the-octave scripture comes
-- from the Nativity itself), any other day reads Tempora/NatDD(.txt),
-- resolved through the "tempora" directorium table exactly like
-- occurrence.initiaRule does for "stransfer". `num` must already be the
-- pre-C12-renumbering lectio number (1-3, this port's scope); nocturn 1
-- is implied since num<4 is this port's whole scope. NOT ported: the
-- `12 lectiones` rule's lectiones_ex3_fiunt4() re-split (dead for our
-- fixed 3-lesson scope). NOT probe-verified live -- see this file's
-- other Nat/Epi-substitution functions for why (getweek() priming
-- fragility on the standalone occurrence() probe path).
occurrence.decideNatOctaveLectio = (latin, num, c, ctx, ltype1960) ->
    return nil if num >= 4
    -- Real Perl: `$rule =~ /Lectio1 (Oct|Temp)Nat/i` (specmatins.pl ~781) --
    -- a real regex alternation matching "Lectio1 OctNat" OR "Lectio1
    -- TempNat" (e.g. Sancti/01-01.txt's own Rule: "Lectio1 TempNat"). Lua
    -- patterns have no `|` alternation, so a literal "%(oct|temp%)" (as
    -- this port previously had) can never match either real tag -- fixed
    -- to two explicit substring checks instead of a single broken pattern.
    rule = (c.winnerRule or "")\lower!
    return nil unless rule\find("lectio1 octnat", 1, true) or rule\find("lectio1 tempnat", 1, true)
    file = if c.month == 12 and c.day < 29
        "Sancti/12-25"
    else
        tfile = "Tempora/Nat#{string.format "%02d", c.day}"
        transferred = directorium.getFromDirectorium "tempora", "Rubrics 1960 - 1960", tfile\gsub("Tempora/", ""), c.year
        (transferred and transferred != "" and "Tempora/#{transferred}") or tfile
    text = occurrence.readResolvedSection latin, file, "Lectio#{num}", ctx
    return nil unless text and text != ""
    -- contract_scripture() reads the day's own already-computed global
    -- state (ltype1960/rule/commune), NOT anything Nat-octave-specific --
    -- must pass the real values, not placeholders (a placeholder ltype1960
    -- of 0 would make the SANCTORAL/SUNDAY branch permanently dead).
    if num == 2 and occurrence.contractScripture 2, false, "Rubrics 1960 - 1960", c.votive, c.communeFile, ltype1960, c.winnerRule
        l3 = occurrence.readResolvedSection latin, file, "Lectio3", ctx
        text ..= l3 if l3 and l3 != ""
    text

-- Ports lectio()'s "Lectio1 (Oct|Temp)Nat" special rule for responsories (specmatins.pl ~805-812): 
-- 26 Dec through ~5 Jan, the 1st-nocturn responsories come from the Nativity octave's own 
-- Temporal file rather than the winning Sanctoral office's -- the redirect only works for the 
-- Tempora/NatDD branch (any other day reads Tempora/NatDD(.txt) resolved through the "tempora" 
-- directorium table). Measured: it settles 2028-12-31, but applied to the Sancti/12-25 branch 
-- (Dec 26-28) it breaks 2027-12-26, whose winner is the same Tempora/Nat1-0 -- that branch 
-- returns nil instead. `num` must already be the pre-C12-renumbering responsory number (1-3, 
-- this port's scope). NOT probe-verified live -- see this file's other Nat/Epi-substitution 
-- functions for why (getweek() priming fragility on the standalone occurrence() probe path).
occurrence.decideNatOctaveResponsory = (latin, num, c, ctx) ->
    return nil if num >= 4
    -- Real Perl: `$rule =~ /Lectio1 (Oct|Temp)Nat/i` (specmatins.pl ~781) --
    -- a real regex alternation matching "Lectio1 OctNat" OR "Lectio1
    -- TempNat" (e.g. Sancti/01-01.txt's own Rule: "Lectio1 TempNat"). Lua
    -- patterns have no `|` alternation, so a literal "%(oct|temp%)" (as
    -- this port previously had) can never match either real tag -- fixed
    -- to two explicit substring checks instead of a single broken pattern.
    rule = (c.winnerRule or "")\lower!
    return nil unless rule\find("lectio1 octnat", 1, true) or rule\find("lectio1 tempnat", 1, true)
    -- The Tempora/NatDD redirect (reading the Nativity octave's
    -- responsories from the day's own Temporal file) only settles
    -- the Tempora/NatDD branch: measured, it works for 2028-12-31
    -- (which reads Tempora/Nat31), but applied to the Sancti/12-25
    -- branch (e.g. 2027-12-26, whose winner is the same
    -- Tempora/Nat1-0) it breaks 2027-12-26 -- revert that branch to
    -- nil so it falls back to the usual resolution.
    return nil if c.month == 12 and c.day < 29
    tfile = "Tempora/Nat#{string.format "%02d", c.day}"
    transferred = directorium.getFromDirectorium "tempora", "Rubrics 1960 - 1960", tfile\gsub("Tempora/", ""), c.year
    file = (transferred and transferred != "" and "Tempora/#{transferred}") or tfile
    text = occurrence.readResolvedSection latin, file, "Responsory#{num}", ctx
    return nil unless text and text != ""
    text

-- Ports lectio()'s "Lectio1 tempora" special rule (specmatins.pl
-- ~653-670): the Octave of Epiphany's 1st-nocturn readings come straight
-- from the day's own scriptura file (occurrence.decideScripturaPath),
-- when that file actually has a Lectio1 at all -- otherwise this rule
-- doesn't apply. `num` must already be the pre-C12-renumbering lectio
-- number (1-3). NOT probe-verified live, same reason as the sibling
-- Nat/Epi functions in this file.
occurrence.decideEpiphanyTemporaLectio = (latin, num, c, ctx) ->
    return nil if num >= 4
    return nil unless (c.winnerRule or "")\lower!\find("lectio1 tempora", 1, true)
    return nil unless c.scripturaPath
    l1 = occurrence.readResolvedSection latin, c.scripturaPath, "Lectio1", ctx
    return nil unless l1 and l1 != ""
    occurrence.readResolvedSection latin, c.scripturaPath, "Lectio#{num}", ctx

-- Ports StJamesRule()'s prevdayl1() helper (specmatins.pl ~1550-1564): on
-- Dominica IV post Pascha / infra 8vam Ascensionis, checks whether
-- *yesterday's* Sancti office already read the incipit from the
-- Apostle(s) named in `s` (a comma-separated list -- only the first name
-- is used, exactly like the real Perl). Reads Lectio1 of yesterday's
-- Sancti file directly (no directorium transfer lookup -- prevdayl1()
-- reads the raw calendar day's own file, unlike getSday()). Not
-- probe-verified live (Dominica IV post Pascha's date moves with Easter
-- and this rule is exceedingly rare in practice); ported as a careful,
-- direct transcription -- flagged lower confidence like
-- occurrence.decideScriptura1960Lectio.
occurrence.prevDayL1 = (latin, s, month, day, year, ctx) ->
    pm, pd, py = month, day - 1, year
    if pd < 1
        pm -= 1
        if pm < 1
            pm = 12
            py -= 1
        pm_days = {31, date.leapyear(py) and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
        pd = pm_days[pm]
    key = "Sancti/#{string.format "%02d", pm}-#{string.format "%02d", pd}"
    name = s and s\match("^[^,]+") or s
    l1 = occurrence.readResolvedSection latin, key, "Lectio1", ctx
    return false unless l1 and name
    l1\find("!.-" .. name .. " 1:") != nil

-- Ports StJamesRule() (specmatins.pl ~1516-1548): both arms.
-- 1. `$w{Rank} =~ /Dominica/i && prevdayl1($s)` (Dominica IV post Pascha /
--    infra 8vam Ascensionis): when yesterday's Sancti Lectio1 already
--    carried the incipit named by `s`, today's Lectio$num is read from
--    Monday's own Temporal file instead ("$dayname[0]-1" -- this port's
--    `c.dayname0` is exactly the real `$dayname[0]` weekname base, e.g.
--    "Pasc4", so the file key is `Tempora/<dayname0>-1`).
-- 2. `$w{Rank} =~ /Jacobi|Joannis/` (Ss. Philippi et Jacobi / S. Joannis
--    ante Portam Latinam): if the day's own scriptura Lectio1 carries the
--    incipit from the Apostle(s) named by the `StJamesRule=(...)` Rule
--    tag, that scriptura lesson is read instead of the assigned (repeat)
--    incipit.
-- Real Perl runs both `if` blocks unconditionally in sequence (not
-- exclusive) -- in practice a winner's Rank never matches both patterns
-- at once, so this port checks Dominica first and returns early on match,
-- exactly reproducing the observable result (the second block would
-- simply never match on a Dominica-ranked winner). NOT ported: the
-- `$ordostatus =~ /Ordo/` short-circuit (this port has no interactive
-- Ordo mode, same as elsewhere).
-- `winnerRankText`: the winner's own "Rank" field text (checked for
-- Dominica/Jacobi/Joannis, NOT `c.winnerPath`). `s`: the
-- StJamesRule=(...) capture from the Rule tag (comma/pipe list of author
-- names). `c` must carry `dayname0` (today's weekname) for the Dominica
-- arm, and `month`/`day`/`year` (occurrence.prevDayL1's own signature).
occurrence.decideStJamesLectio = (latin, num, winnerRankText, s, c, ctx) ->
    return nil if num >= 4
    rankText = (winnerRankText or "")\lower!

    -- Real prevdayl1() (specmatins.pl:1919-1932) contains `if ($day = 0)`
    -- (assignment, not comparison): after its FIRST call it silently zeroes
    -- the package-global $day, so every later StJamesRule() call looks up
    -- Sancti/MM-00 instead of yesterday. Trace on 1920-05-02 (Dominica IV
    -- post Pascha, winner Tempora/Pasc4-0, s="Jas"): only Lectio 1 is
    -- replaced by Tempora/Pasc4-1 ("Ias 1:17-20"); lessons 2/3 keep the
    -- Sunday's own Scripture ("Ias 1:6-11" + "1:12-16" after the 1960
    -- contract merge). DO's own result is right per Codex nn. 213 and 220 a:
    -- the incipit already read on Ss. Philippi et Jacobi is not repeated,
    -- and the second lesson is the Sunday's second and third joined. The
    -- Jacobi/Joannis arm below never reads $day and still fires on every
    -- lesson (1944/2023/2020-05-11) -- gate the Dominica arm ONLY.
    if num == 1 and rankText\find("dominica", 1, true) and occurrence.prevDayL1 latin, s, c.month, c.day, c.year, ctx
        weekFile = "Tempora/#{c.dayname0}-1"
        return occurrence.readResolvedSection latin, weekFile, "Lectio#{num}", ctx

    return nil unless rankText\find("jacobi", 1, true) or rankText\find("joannis", 1, true)
    return nil unless c.scripturaPath
    l1 = occurrence.readResolvedSection latin, c.scripturaPath, "Lectio1", ctx
    return nil unless l1 and s
    -- Real Perl uses the raw `StJamesRule=(...)` capture as a regex
    -- alternation (`/!.*?($s) /i`, unsplit -- only prevdayl1() splits on
    -- comma, for the Dominica branch above). "Joannes|Apo"
    -- (Sancti/05-06.txt) must match either name, so split on "|" only.
    matched = false
    for name in s\gmatch "[^|]+"
        if l1\find("!.-" .. name .. " ")
            matched = true
            break
    return nil unless matched
    occurrence.readResolvedSection latin, c.scripturaPath, "Lectio#{num}", ctx

-- Ports psalmi_matutinum()'s 3-lesson-office nocturn-versicle selection
-- (specmatins.pl ~296-378: the "Here we begin the logic for an office of
-- three lessons" block onward), decision-only -- NOT the antiphon/
-- psalm-number array itself (`@psalmi`, built earlier in the same real
-- function via getantmatutinum()/ant_matutinum_paschal()/the "Ant
-- Matutinum N special" Rule substitution -- none of that is ported yet,
-- see docs/agents/todo.md). Drops the dead `$version =~ /trident/i` branch (always
-- false for this port's fixed "Rubrics 1960 - 1960") and its nested
-- Praedicatorum sub-branch, and the `$votive !~ /C9|C12/` guard (always
-- satisfied -- this port never selects a votive office at all). `name`:
-- gettempora('Psalmi Matutinum')'s result -- same season-name family as
-- occurrence.gettemporaHymnusMatutinum/gettemporaInvitatorium, not yet
-- ported as its own function since nothing else needs it yet; `vn`:
-- occurrence.dayofweek2i's result.
--
-- Returns one of:
--   { kind: "section", path: "Tempora/Pasc5-4", section: "Nocturn N Versum" }
--   { kind: "key", key: "Pasch N Versum" }   -- key into Psalmi matutinum.txt
--   { kind: "key", key: "Nat24 Versum" }     -- ditto
--   { kind: "indices", indices: {N, N} }     -- literal psalmi[N]/psalmi[N+1] pair
-- `indices`/`section`/`key` name where the actual 2-line V./R. versicle
-- text comes from -- resolving it is the caller's job (via
-- occurrence.readResolvedSection, once wired).
--
-- Verified against a verbatim-copy Perl oracle of the same branch chain
-- (10 real-shaped dayname0/name/month/day combinations, covering every
-- branch and their override order) -- the real section/key names
-- ("Pasch N Versum", "Nat24 Versum", "Nocturn N Versum" in
-- Tempora/Pasc5-4.txt) were also independently confirmed to exist with
-- real 2-line V./R. content in the real corpus files.
occurrence.decideMatinsVersumSource = (dayname0, name, vn, month, day) ->
    dn = (dayname0 or "")\lower!
    source = nil

    if dn\match "^pasc[1-6]"
        source = if name == "Asc"
            kind: "section", path: "Tempora/Pasc5-4", section: "Nocturn #{vn} Versum"
        else
            kind: "key", key: "Pasch #{vn} Versum"

    source = { kind: "indices", indices: {13, 14} } unless source

    if month == 12 and day == 24
        source = { kind: "key", key: "Nat24 Versum" }

    if dn\match "^pasc[07]"
        source = { kind: "indices", indices: {3, 4} }

    source

-- Ports psalmi_matutinum()'s 3-lesson-office psalm-index base (the
-- `my @psalm_indices = (0, 1, 2)` ... `push(@psalm_indices, 5, 6, 7, 10,
-- 11, 12) if @psalmi > 9` pair, Trident branch dropped as above). These
-- are indices into the (not-yet-ported) 15-line `@psalmi` antiphon/
-- psalm-number array feeding occurrence.previewPsalm-style lookups, one
-- triad per nocturn actually read (1st nocturn always; 2nd/3rd only when
-- `@psalmi` wasn't reduced to a single nocturn's worth of lines
-- upstream). `psalmiCount`: the (not-yet-ported) caller's own `@psalmi`
-- length.
occurrence.decideMatinsPsalmIndices = (psalmiCount) ->
    indices = {0, 1, 2}
    if psalmiCount > 9
        for i in *{5, 6, 7, 10, 11, 12}
            table.insert indices, i
    indices

-- Ports gettempora() narrowed to caller="Psalmi Matutinum" (horascommon.pl
-- ~1984-2044): same season ternary and Nat/Epi override as
-- occurrence.gettemporaHymnusMatutinum, but -- unlike Invitatorium/Hymnus
-- matutinum -- this caller is NOT in the "fold Asc/Pent into Pasch" list,
-- so Ascension/Pentecost week keep their own "Asc"/"Pent" names here.
-- Verified against a real gettempora('Psalmi Matutinum') + the early
-- Sunday/weekday Versum-override sweep below (6 real dates spanning
-- Quadp/Advent-Sunday/Nativity-octave/Epiphany-Sunday/Lent-Sunday/no-name
-- cases).
occurrence.gettemporaPsalmiMatutinum = (dayname0, dayofweek, day) ->
    dn = (dayname0 or "")\lower!
    tname = seasonNameForCapitulumMajor dn, dayofweek, nil

    if dn\match "^nat"
        tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn\match("^epi[01]") and day < 14
        tname = "Epi"

    tname

-- Ports psalmi_matutinum()'s initial `@psalmi` key selection (specmatins.pl
-- ~180-204): the day-of-week base key, overridden on an Advent Sunday
-- (its own dedicated antiphon set) or when Lauds scheme II falls on a
-- Wednesday (Psalm 49 broken into 3 parts instead of Psalm 50 -- "Day31").
-- NOT ported: the Tridentine "Daya" key prefix (dead for our version).
occurrence.decidePsalmiMatutinumDayKey = (dayofweek, dayname0, laudesScheme) ->
    dn = (dayname0 or "")\lower!
    return "Adv 0 Ant Matutinum" if dayofweek == 0 and dn\find "adv"
    return "Day31" if laudesScheme == 2 and dayofweek == 3
    "Day#{dayofweek}"

-- Reads the 15-line antiphon/versicle array occurrence.decidePsalmiMatutinumDayKey
-- selects, from the real `Psalterium/Psalmi/Psalmi matutinum.txt` (plain
-- corpus prose, no script macros -- verified by inspection, like
-- Psalterium/Benedictions.txt).
occurrence.readMatinsPsalmiLines = (latin, dayofweek, dayname0, laudesScheme, ctx) ->
    key = occurrence.decidePsalmiMatutinumDayKey dayofweek, dayname0, laudesScheme
    text = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi matutinum", key, ctx
    return nil unless text and text != ""
    splitAll (rtrim text), "\n"

-- Ports psalmi_matutinum()'s early Versum-override block (specmatins.pl
-- ~207-218): on Advent/Lent/Christmas-octave/Epiphany-octave weeks (etc.
-- -- occurrence.gettemporaPsalmiMatutinum's `name`), the 2nd line of each
-- nocturn's own versicle pair gets replaced by a season-specific one read
-- from "$name $i Versum". On a Sunday all 3 nocturns' versicle pairs are
-- replaced (1-indexed Perl `(i-1)*5+3/+4` -> 1-indexed Lua `(i-1)*5+4/+5`
-- below), and -- for our 196x-only target -- the 3rd nocturn's pair is
-- then OVERWRITTEN AGAIN with a copy of the 1st nocturn's own (a faithful
-- quirk, not a bug: `$version =~ /1960/` unconditionally true for us).
-- On a weekday, only the 3rd nocturn's pair (indices 13/14, Lua 14/15) is
-- replaced, keyed by occurrence.dayofweek2i. Verified against the real
-- override across the same 10-date sweep as gettemporaPsalmiMatutinum
-- (psalmi_matutinum_versum_reference.txt) -- including a real found gap
-- confirmed harmless: name=="Pent" has NO real "Pent N Versum" corpus
-- keys at all, so real Perl's split("\n", undef) blanks psalmi[13]/[14]
-- outright, while this port's `if v` guard instead leaves the prior
-- content in place. Confirmed never observable: occurrence.
-- decideMatinsVersumSource already redirects name=="Pent" dates (always
-- dayname0 "pasc7") to its own "key"/"indices {3,4}" sources, never the
-- {13,14} fallback this discrepancy could otherwise leak into.
occurrence.applyPsalmiMatutinumVersumOverride = (latin, lines, name, dayofweek, winnerPath, ctx) ->
    applies = name and name != "" and ((winnerPath or "")\lower!\find("tempora", 1, true) or name == "Nat" or name == "Epi")
    return lines unless applies

    out = [line for line in *lines]
    versum = (i) ->
        text = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi matutinum", "#{name} #{i} Versum", ctx
        return nil unless text and text != ""
        splitAll (rtrim text), "\n"

    if dayofweek == 0
        for i = 1, 3
            v = versum i
            if v
                out[(i - 1) * 5 + 4] = v[1]
                out[(i - 1) * 5 + 5] = v[2]
        out[14], out[15] = out[4], out[5]
    else
        i = dayofweek
        i -= 3 if i > 3
        v = versum i
        if v
            out[14] = v[1]
            out[15] = v[2]

    out

-- Assembles Nocturn I's full text for a 3-lesson (ordinary ferial) office
-- of Matins: the 9 antiphons+psalms (occurrence.decideMatinsPsalmIndices'
-- indices, each antiphon's own trailing ";;N" psalm-number marker
-- resolved via occurrence.previewPsalm, same convention as Laudes/
-- Vespers), followed by the nocturn's own final versicle
-- (occurrence.decideMatinsVersumSource, resolved against the *already
-- overridden* line array so its "indices" fallback sees the right text).
-- c: { dayofweek, dayname0, laudesScheme, winnerPath, month, day }.
-- Ports getantmatutinum()'s Roman (non-monastic) path (specmatins.pl
-- ~1591-1631): when the winning office has its own "[Ant Matutinum]"
-- proper section, its own antiphons override the generic Psalterium
-- weekly cursus entirely -- used by BOTH the single-nocturn path
-- (occurrence.previewNocturn1, e.g. the Easter Octave's "1 nocturn"
-- offices) and the 9-lesson/3-nocturn path (occurrence.previewNocturn,
-- e.g. Christmas/Epiphany's proper Matins antiphons, 9-10 lines --
-- always < 15 in the real corpus, since the interspersed "Nocturn N
-- Versum" lines live in their own separate sections, not inline). A
-- short section (< 15 lines, this port's only case observed) is padded
-- out with each nocturn's own "Nocturn N Versum", the same way the
-- real loop does (`$ppN` shrinks, never grows, across nocturns as
-- `@wprop` is drained). NOT ported: the Monastic branches (ppN=6/
-- target=19/3-lectio nocturns override), dead for this port's
-- Roman-only target; the >=15-line "already full length" pass-through
-- (not observed in the real corpus for offices this port's Matins path
-- reaches -- every proper "[Ant Matutinum]" section found is short).
-- Returns the raw line array (not joined text), so callers can index
-- by nocturn the same way they already do for the generic weekly array.
occurrence.getAntMatutinumLines = (latin, c, ctx) ->
    -- Real getantmatutinum() (specmatins.pl ~1613-1615) calls
    -- getproprium('Ant Matutinum', $lang, $flag) with $flag=0 for the
    -- Roman (non-Monastic) case -- i.e. it does NOT follow the winner's
    -- Commune "ex" chain, only the winning file's own section. Passing
    -- c.followVide through unchanged (as this port's other getProprium
    -- callers do) wrongly followed the Commune for any low-rank winner
    -- without its own [Ant Matutinum], surfacing that Commune's generic
    -- antiphons (e.g. the Common of Virgins' Ps 1/14/20/2/23/3/4/5/8)
    -- for completely unrelated days -- confirmed regression, reverted
    -- by forcing followVide off for this one lookup.
    own_c = { winnerPath: c.winnerPath, communeType: c.communeType, communeFile: c.communeFile, version: c.version, followVide: false }
    wprop = occurrence.getProprium latin, "Ant Matutinum", own_c, ctx
    return nil, nil unless wprop and wprop != ""
    -- Second return value: getantmatutinum()'s own `$c` (specmatins.pl
    -- ~279-284), which psalmi_matutinum() feeds to setcomment().
    src = occurrence.lastPropriumSource
    wlines = [l for l in wprop\gmatch "[^\n]+"]
    return wlines, src if #wlines >= 15
    out, idx, ppn = {}, 1, 3
    for noc = 1, 3
        ppn = math.min ppn, (#wlines - idx + 1)
        break if ppn <= 0
        for _ = 1, ppn
            table.insert out, wlines[idx]
            idx += 1
        -- specmatins.pl:1851-1859 (getantmatutinum): builds a flat array of psalm lines
        -- then versicle for each nocturn. 3 nocturns × (3 psalms + 1 versicle + 1 response)
        -- = 15 lines. Versicles MUST be read for all nocturns.
        vers = occurrence.getProprium latin, "Nocturn #{noc} Versum", c, ctx
        if vers and vers != ""
            for vl in vers\gmatch "[^\n]+"
                table.insert out, vl
    (#out > 0 and out) or nil, src

occurrence.getAntMatutinum = (latin, c, ctx) ->
    lines, src = occurrence.getAntMatutinumLines latin, c, ctx
    (lines and table.concat(lines, "\n")) or nil, src

-- occurrence.previewNocturn's per-nocturn line groups: {psalms={3
-- antiphon+psalm lines}, versum={2 lines or empty}} per nocturn. A plain
-- fixed 5-line stride (base=(n-1)*5) over occurrence.getAntMatutinumLines'
-- flat output is only valid when every nocturn's own "Nocturn N Versum"
-- proper section is non-empty; when one is empty (e.g. Sancti/11-01's own
-- [Ant Matutinum] has no versicle after Nocturn I's 3 antiphons, only
-- after II and III), the flat array's later nocturns shift left and a
-- fixed stride silently steals the next nocturn's 1st/2nd psalms into the
-- previous nocturn's "versum" slot -- confirmed via direct trace against
-- the real 2026-11-01 (All Saints) data (Nocturnus II/III each losing
-- their first two psalms this way). Tracking each nocturn's own actual
-- boundary as it's built (mirroring occurrence.getAntMatutinumLines'
-- own padding loop) avoids the assumption entirely. The >=15-raw-line
-- passthrough case keeps the fixed stride (that shape is exactly 3
-- nocturns of 5 lines each by construction -- no padding was needed).
occurrence.getAntMatutinumGroups = (latin, c, ctx) ->
    own_c = { winnerPath: c.winnerPath, communeType: c.communeType, communeFile: c.communeFile, version: c.version, followVide: false }
    wprop = occurrence.getProprium latin, "Ant Matutinum", own_c, ctx
    return nil unless wprop and wprop != ""
    wlines = [l for l in wprop\gmatch "[^\n]+"]
    if #wlines >= 15
        groups = {}
        for noc = 1, 3
            base = (noc - 1) * 5
            table.insert groups, psalms: { wlines[base + 1], wlines[base + 2], wlines[base + 3] }, versum: { wlines[base + 4], wlines[base + 5] }
        return groups
    groups, idx, ppn = {}, 1, 3
    for noc = 1, 3
        ppn = math.min ppn, (#wlines - idx + 1)
        break if ppn <= 0
        psalms = {}
        for _ = 1, ppn
            table.insert psalms, wlines[idx]
            idx += 1
        -- specmatins.pl:1851-1859 (getantmatutinum): "for 3 lectio, no versicle to be appended"
        -- The Perl loop does `last unless $noc` — when $noc == 0 (single-nocturn / 3-lesson office)
        -- it pushes the psalm lines then exits without reading any "Nocturn N Versum".
        -- Only for 9-lesson offices ($noc = 1,2,3) is the versicle fetched and appended.
        versum = {}
        if c.is_nine_lesson
            vers = occurrence.getProprium latin, "Nocturn #{noc} Versum", c, ctx
            if vers and vers != ""
                for vl in vers\gmatch "[^\n]+"
                    table.insert versum, vl
        table.insert groups, {:psalms, :versum}
    (#groups > 0 and groups) or nil

-- Ports ant_matutinum_paschal() (specmatins.pl ~1343-1388): during
-- Paschaltide (`dayname0` matching "Pasc1".."Pasc6"), the Matins psalm
-- antiphons are replaced by the triple "Allelúja, * allelúja, allelúja."
-- (occurrence.previewAlleluiaAntiphon) instead of their ordinary text.
-- Called from psalmi_matutinum() right after getantmatutinum() (this
-- port's occurrence.getAntMatutinumLines/Groups), on the SAME flat,
-- ";;N"-marker-carrying line array previewNocturn1/previewNocturn build
-- their nocturn groups from -- so this function takes and returns such a
-- flat 1-indexed array (Lua index i = Perl's 0-indexed psalmi[i-1]),
-- whatever its length (a short proper "[Ant Matutinum]" override, or the
-- full 15-line generic weekly cursus).
--
-- proper: whether the winner has its own "[Ant Matutinum]" override
-- (Perl's `length($w)`, i.e. whether getAntMatutinumLines/Groups found
-- anything -- occurrence.getAntMatutinum's own truthiness for the
-- caller's `override`/`groups`).
--
-- c: needs dayofweek, dayname0, winnerPath, version, votive, rank, rule
-- (the last two not otherwise used by previewNocturn1/previewNocturn's
-- other logic -- callers must add them to their `c`/`noct_c`).
--
-- NOT ported: the Monastic branch (`$perNoct = 8`, Roman-only target has
-- `$perNoct = 5` always) and the Ordo Praedicatorum votive gate's own
-- separate wording (folded into the same `votive` check here, since both
-- read the same underlying field).
occurrence.applyMatutinumPaschalAlleluia = (latin, lines, c, ctx, proper) ->
    return lines unless lines
    dayname0 = c.dayname0 or ""
    return lines unless dayname0\match "^Pasc[1-6]"
    votive = (c.votive or "")\upper!
    return lines if votive\find("C9", 1, true) or votive\find("C12", 1, true)

    version = c.version or ""
    is196 = version\find("196", 1, true) != nil
    dayofweek = c.dayofweek or 0
    winnerPath = c.winnerPath or ""

    alleluia = occurrence.previewAlleluiaAntiphon latin, ctx
    out = [line for line in *lines]
    keepMarker = (s) -> (s and s\match ";;.*$") or ""

    if dayofweek != 0 or (dayname0\find("Pasc6", 1, true) and is196)
        if (not proper) or winnerPath\find "/C10"
            -- Perl's `@psalmi = map {s/.*?(?=;;)//r} @psalmi;` blanks
            -- EVERY antiphon text first (leaving each line's bare ";;N"
            -- marker), and only then prepends the Alleluia formula to
            -- psalmi[0] -- so the whole nocturn runs under that single
            -- antiphon. This global strip was missing here, so every
            -- psalm kept its own ferial antiphon and only psalm 1 got
            -- the formula (2026-04-15 Matutinum: 27 "Ant." in the port
            -- against 11 in the reference). The `s/.*?(?=;;)//` regex is
            -- a no-op on a line with no ";;" at all (the interleaved
            -- versum lines), hence the guard.
            for i = 1, #out
                out[i] = keepMarker out[i] if out[i] and out[i]\find ";;", 1, true
            out[1] = alleluia .. keepMarker out[1] if out[1]
            ruleL = (c.rule or "")\lower!
            rank = c.rank or 0
            if dayofweek != 0 and ruleL\find("9 lectio", 1, true) and ((not is196) or rank > 3) and rank >= 2
                out[6] = alleluia .. keepMarker out[6] if out[6]
                out[11] = alleluia .. keepMarker out[11] if out[11]
        elseif not winnerPath\lower!\find("tempora", 1, true)
            for i = 0, 2
                idx1, idx2 = i * 5 + 2, i * 5 + 3
                out[idx1] = keepMarker out[idx1] if out[idx1]
                out[idx2] = keepMarker out[idx2] if out[idx2]
    elseif dayname0\match "^Pasc[1-5]"
        -- specmatins.pl:1687's own else branch is FURTHER gated on
        -- `$dayname[1] =~ /Dominica/`. `$dayname[1]` is the winning
        -- office's rank text (`$officename[1]` in horascommon.pl:518/649),
        -- not the commemorated one: when a I-class saint takes a Sunday of
        -- Paschaltide (2016/2022-05-01, S. Ioseph Opificis; the Dominica V
        -- Post Pascha is only commemorated), it reads "S. Joseph Opificis"
        -- and the Psalter's paschal antiphons must NOT replace the saint's
        -- own [Ant Matutinum] (Codex n. 177: proper antiphons are kept;
        -- n. 195: Alleluia is merely appended to them). The port omitted
        -- this guard and printed "Allelúja, lapis revolútus est..." in
        -- place of "Exit homo ad opus suum...".
        rank1 = (c.winnerRankText or c.dayname1 or "")\lower!
        return lines unless rank1\find "dominica", 1, true
        -- Real Perl (`$psalmi[$i] =~ s/.*;;/$a[$i]/`) replaces only the
        -- TEXT portion up to the LAST ";;", preserving whatever comes
        -- after it (the ";;N" psalm-number marker) -- and is a no-op on
        -- any line with no ";;" at all (the V./R. lines interleaved
        -- between nocturns). A prior version of this port instead
        -- replaced each line wholesale with `a[i]` (which itself carries
        -- no ";;N" suffix), silently wiping every psalm's number marker
        -- -- breaking `previewMatinsPsalmLine`'s own ";;"-split lookup
        -- and losing the psalm bodies entirely. Fixed to concatenate
        -- `a[i]` with the preserved marker, and to only touch lines that
        -- actually have one, exactly like the real regex's own implicit
        -- guard.
        -- Unlike `alleluia` above, the "[Pasch0]" data's own antiphon
        -- lines already end in their own literal ";;" (e.g. "Allelúja, *
        -- lapis revolútus est...;;" -- verified in Psalterium/Psalmi/
        -- Psalmi matutinum.txt), matching real Perl's `s/.*;;/$a[$i]/`
        -- (replaces up to AND INCLUDING the original line's own ";;",
        -- so only the marker VALUE after it survives, appended straight
        -- onto $a[$i]'s own trailing ";;" -- not a second ";;" pair).
        markerValue = (s) -> (s and s\match ";;(.*)$") or ""
        pasch0 = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi matutinum", "Pasch0", ctx
        a = pasch0 and [l for l in pasch0\gmatch "[^\n]+"] or {}
        for i = 1, #out
            out[i] = a[i] .. markerValue(out[i]) if out[i] and a[i] and out[i]\find ";;"
        if is196
            for i = 2, #out
                out[i] = keepMarker out[i] if out[i] and out[i]\find ";;"
    out

-- nocturn()'s `$num == 0` branch (specmatins.pl:218-221) heads a
-- single-nocturn Matins with `'!' . translate('Ad Nocturnum')`, exactly
-- as its multi-nocturn sibling heads each group with "!Nocturnus <N>".
-- This port emitted nothing at all: 315 of the year's Matins were
-- missing the line (verified against 2026-01-05 Matutinum, where the
-- reference reads "Psalmi cum lectionibus {Antiphonae ex Psalterio
-- secundum tempora} Ad Nocturnum Ant. Dominus de caelo * prospexit...").
-- Both return paths below carry it -- the [Ant Matutinum] override one
-- as well as the ordinary psalter one.
occurrence.previewNocturn1 = (latin, c, ctx) ->
    overrideLines = occurrence.getAntMatutinumLines latin, c, ctx
    if overrideLines
        overrideLines = occurrence.applyMatutinumPaschalAlleluia latin, overrideLines, c, ctx, true
        -- specmatins.pl:1851-1859 builds a flat 15-line array (3 nocts × 3 psalms + 2 versicles).
        -- specmatins.pl ~423: for single-nocturn offices, psalmi_matutinum takes ONLY the
        -- last two versicle lines (indices 13,14 / 0-based) from that array:
        -- $vers = "$psalmi[13]\n$psalmi[14]"; setbuild2('Ord Versus per annum').
        -- We must pass only the psalm/antiphon lines to previewMatinsPsalmGroup, then
        -- append those two final versicle lines.
        psalmLines = {}
        versLines = {}
        for line in *overrideLines
            if (line\match "^V%. ") or (line\match "^R%. ")
                table.insert versLines, line
            else
                table.insert psalmLines, line
        parts = occurrence.previewMatinsPsalmGroup latin, psalmLines, ctx
        return nil unless #parts > 0
        -- Append the last two versicle lines (the single-nocturn office's versicle)
        if #versLines >= 2
            table.insert parts, versLines[#versLines - 1]
            table.insert parts, versLines[#versLines]
        table.insert parts, 1, "!Ad Nocturnum"
        return table.concat parts, "\n"

    lines = occurrence.readMatinsPsalmiLines latin, c.dayofweek, c.dayname0, c.laudesScheme, ctx
    return nil unless lines

    name = occurrence.gettemporaPsalmiMatutinum c.dayname0, c.dayofweek, c.day
    lines = occurrence.applyPsalmiMatutinumVersumOverride latin, lines, name, c.dayofweek, c.winnerPath, ctx
    lines = occurrence.applyMatutinumPaschalAlleluia latin, lines, c, ctx, false

    psalmLines = {}
    for idx in *occurrence.decideMatinsPsalmIndices #lines
        line = lines[idx + 1]
        continue unless line and line != ""
        table.insert psalmLines, line
    parts = occurrence.previewMatinsPsalmGroup latin, psalmLines, ctx

    vn = occurrence.dayofweek2i c.dayofweek
    src = occurrence.decideMatinsVersumSource c.dayname0, name, vn, c.month, c.day
    vers_text = switch src.kind
        when "indices"
            v1, v2 = lines[src.indices[1] + 1], lines[src.indices[2] + 1]
            (v1 and v2) and "#{v1}\n#{v2}" or nil
        when "key"
            t = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi matutinum", src.key, ctx
            (t and t != "") and rtrim(t) or nil
        when "section"
            t = occurrence.readResolvedSection latin, src.path, src.section, ctx
            (t and t != "") and rtrim(t) or nil
    table.insert parts, vers_text if vers_text and vers_text != ""

    return nil unless #parts > 0
    table.insert parts, 1, "!Ad Nocturnum"
    table.concat parts, "\n"

-- Ports psalmi_matutinum()'s 9-lesson-office dispatch guard (specmatins.pl
-- ~253-260): `$rule =~ /9 lectio/i && !gettype1960() && $rank >= 2 &&
-- !($dayofweek > 0 && $version =~ /trident/i && ...)`. The trailing
-- Trident-anticipated-Sunday clause is always false for this port (no
-- Trident support), so its negation is always true and the clause drops
-- out entirely -- verified by inspection, not by a live Perl trace,
-- since this port never sets version=~/trident/i in the first place.
-- Reuses the already-ported occurrence.gettype1960 rather than
-- reimplementing LT1960_DEFAULT's own truth table a second time.
occurrence.matinsNineLessonsPath = (rank, winnerPath, rule, dayname1) ->
    rl = (rule or "")\lower!
    return false unless rl\find "9 lectio"
    return false if occurrence.gettype1960(rank, winnerPath, rule, dayname1) != 0
    (rank or 0) >= 2

-- Ports nocturn() (specmatins.pl ~160-175) for one of the 3 nocturns of a
-- 9-lesson office: header "Nocturn I."/"II."/"III.", that nocturn's own
-- 3 antiphons+psalms (the (n-1)*5 .. (n-1)*5+2 slice of the same 15-line
-- @psalmi array occurrence.previewNocturn1 reads, each ";;N" marker
-- resolved via occurrence.previewPsalm exactly as there), then that
-- nocturn's own closing versicle -- read directly from the (n-1)*5+3/+4
-- slice of the SAME already-overridden line array (unlike
-- previewNocturn1's collapsed-office `vers`, nocturn() never calls the
-- occurrence.decideMatinsVersumSource special-source logic; that logic
-- belongs only to the one-nocturn office built further down in
-- psalmi_matutinum(), after the 9-lesson early return). `ensure_single_
-- alleluia` applied to both versicle lines when required, matching
-- nocturn()'s own two calls.
--
-- NOT ported here (left to the caller/future work, same gap the 3-lesson
-- path already documents at occurrence.previewLectio): the "9 lectiones"
-- setbuild2 pre-substitution block above nocturn()'s own loop (specmatins.pl
-- ~253-283, Pasch/Advent/Lent/Ascension-week special versum overrides
-- specific to the 9-lesson path, distinct from psalmi_matutinum()'s
-- earlier general override this port's occurrence.
-- applyPsalmiMatutinumVersumOverride already covers) -- lower confidence
-- for those particular weeks as a result, everywhere else unaffected.
-- lectiones($num, $lang) itself (the readings + responsories for this
-- nocturn) is a separate function, not ported here -- see
-- occurrence.previewLectio's own doc comment for what it does and
-- doesn't cover; the caller wires it separately per lesson number.
--
-- c: as occurrence.previewNocturn1's c, plus { votive } for
-- occurrence.alleluiaRequired.
occurrence.previewNocturn = (n, latin, c, ctx) ->
    -- The winner's own proper "[Ant Matutinum]" (occurrence.
    -- getAntMatutinumLines), when present, overrides the generic
    -- weekly cursus for the WHOLE 9-lesson office (e.g. Christmas'
    -- I. classis proper antiphons Ps 2/18/44/47/71/84/88/95/97), same
    -- as occurrence.previewNocturn1 already does for the single-nocturn
    -- path -- tried first, before falling back to the generic array.
    rawGroups = occurrence.getAntMatutinumGroups latin, c, ctx
    groups = nil
    if rawGroups
        -- Explicit slot indices, NOT table.insert: a nocturn lacking its
        -- own "[Nocturn N Versum]" section (g.versum = {}, e.g. All
        -- Saints' Nocturn I) leaves g.versum[1]/[2] nil -- table.insert
        -- with a nil value is a silent no-op in Lua (unlike Perl's
        -- push(@a, undef), which always grows the array), so it would
        -- shift every later nocturn's 5-slot block left by 2, corrupting
        -- the noc=2/noc=3 regrouping below (confirmed live: All Saints'
        -- Nocturn II lost 2 of its 3 psalms and leaked Nocturn III's raw
        -- markers instead).
        flat = {}
        for i, g in ipairs rawGroups
            base = (i - 1) * 5
            flat[base + 1] = g.psalms[1]
            flat[base + 2] = g.psalms[2]
            flat[base + 3] = g.psalms[3]
            flat[base + 4] = g.versum[1]
            flat[base + 5] = g.versum[2]
        flat = occurrence.applyMatutinumPaschalAlleluia latin, flat, c, ctx, true
        groups = {}
        for noc = 1, 3
            base = (noc - 1) * 5
            table.insert groups, { psalms: { flat[base + 1], flat[base + 2], flat[base + 3] }, versum: { flat[base + 4], flat[base + 5] } }
    unless groups
        lines = occurrence.readMatinsPsalmiLines latin, c.dayofweek, c.dayname0, c.laudesScheme, ctx
        return nil unless lines

        name = occurrence.gettemporaPsalmiMatutinum c.dayname0, c.dayofweek, c.day
        lines = occurrence.applyPsalmiMatutinumVersumOverride latin, lines, name, c.dayofweek, c.winnerPath, ctx
        lines = occurrence.applyMatutinumPaschalAlleluia latin, lines, c, ctx, false
        groups = {}
        for noc = 1, 3
            base = (noc - 1) * 5
            table.insert groups, { psalms: { lines[base + 1], lines[base + 2], lines[base + 3] }, versum: { lines[base + 4], lines[base + 5] } }

    -- specmatins.pl:234-249 : quand la Rule du vainqueur porte
    -- « Ant Matutinum <N> special », sa propre section [Ant Matutinum <N>]
    -- remplace l'antienne (ce qui précède « ;; ») de la ligne d'indice N
    -- du tableau plat @psalmi, quelle que soit la provenance de ce
    -- tableau. Témoin : Sancti/12-28.txt (Ss. Innocentium),
    -- « Ant Matutinum 11 special », dont l'antienne propre coiffe le
    -- 2e psaume du IIIe nocturne.
    indStr = ((c and (c.rule or c.winnerRule)) or "")\match "[Aa]nt [Mm]atutinum (%d+) special"
    if indStr
        ind = tonumber indStr
        wa = occurrence.readResolvedSection latin, c.winnerPath, "Ant Matutinum #{ind}", ctx
        wa = wa and (wa\gsub "%s*$", "")
        if wa and wa != ""
            slot = if ind == 12 and ((c and c.dayname0) or "")\lower!\find("pasc", 1, true)
                10
            else
                ind
            noc = math.floor(slot / 5) + 1
            pos = slot % 5 + 1
            g = groups[noc]
            if g
                if pos <= 3
                    g.psalms[pos] = g.psalms[pos]\gsub("^.-;;", "#{wa};;", 1) if g.psalms[pos]
                else
                    g.versum[pos - 3] = g.versum[pos - 3]\gsub("^.-;;", "#{wa};;", 1) if g.versum[pos - 3]

    group = groups[n]
    return nil unless group
    -- nocturn() (specmatins.pl:212-216) writes
    -- `translate('Nocturn') . ' ' . ('I' x $num)` -- no trailing period.
    parts = { "!Nocturnus #{string.rep "I", n}" }
    for part in *occurrence.previewMatinsPsalmGroup latin, group.psalms, ctx
        table.insert parts, part

    v1, v2 = group.versum[1], group.versum[2]
    if v1 and v2
        alleluia = occurrence.alleluiaRequired c.dayname0, c.votive
        v1 = occurrence.ensureSingleAlleluia v1 if alleluia
        v2 = occurrence.ensureSingleAlleluia v2 if alleluia
        table.insert parts, "#{v1}\n#{v2}"

    return nil unless #parts > 1
    table.concat parts, "\n"

-- Ports contract_scripture() (specmatins.pl ~1567-1580): whether the 2nd
-- Scripture lesson of a 9-lesson office is contracted with the 3rd. Same
-- `$dayname[1]` simplification as occurrence.gettype1960/tedeumRequired
-- (its `$dayname[1] !~ /feria/i || $commemoratio` clause is always true
-- once `$dayname[1]` is always empty, so the whole `&& (...)` drops out).
-- `ltype1960`: occurrence.gettype1960's result (0=DEFAULT, 1=FERIAL,
-- 2=SUNDAY, 3=SANCTORAL). Verified against the real contract_scripture()
-- directly (9 cases, including the LT1960 constant mix-up an initial
-- probe attempt hit by not resolving the barewords at compile time --
-- redone with plain integers).
occurrence.contractScripture = (num, respFlag, version, votive, communeFile, ltype1960, rule) ->
    return false if num != 2
    v = (votive or "")\lower!
    return false if v\find("c9", 1, true) or v\find("defunctorum", 1, true)
    return false unless (version or "")\find("196", 1, true)
    cf = (communeFile or "")\lower!
    return true if cf\find("c10", 1, true)
    return false unless ltype1960 == 3 or ltype1960 == 2
    r = (rule or "")\lower!
    (not r\find("scriptura1960", 1, true)) or respFlag

-- Ports lectio()'s own `$ltype1960 = gettype1960(); if ($winner =~ /C12/i)
-- { $ltype1960 = LT1960_DEFAULT; }` prelude (specmatins.pl ~575-577):
-- gettype1960() forced back to DEFAULT for the Officium parvum B.M.V.
-- (Commune C12, votive-only, out of scope for the calendar-day offices
-- this port otherwise computes -- kept here only because lectio() itself
-- checks $winner, not $votive, for this).
occurrence.lectioLtype1960 = (rank, winnerPath, rule, dayname1) ->
    return 0 if (winnerPath or "")\lower!\find("c12", 1, true)
    occurrence.gettype1960 rank, winnerPath, rule, dayname1

-- Ports initiarule() (specmatins.pl ~1392-1399): a plain
-- get_from_directorium('stransfer', ...) lookup keyed by "MM-DD" --
-- already fully covered by directorium.getFromDirectorium, ported and
-- verified earlier this session; this is a thin, direct wrapper matching
-- Perl's own key formatting.
occurrence.initiaRule = (month, day, year, version) ->
    key = "#{string.format "%02d", month}-#{string.format "%02d", day}"
    directorium.getFromDirectorium "stransfer", version, key, year

-- Ports lectio()'s own $num divergence at the top of the function
-- (specmatins.pl ~576-596): a would-be 3rd reading diverts to the Gospel
-- Homily (num 7) on a 1960-type Sunday, or to the Legend (num 4) on a
-- 1960-type Sanctoral office (votive Requiem/Office-of-the-Dead
-- excepted). NOT ported: the pre-1960 sanctoral-simplex-feast disjunct
-- (`$version !~ /196|Cist/ && ...`), dead for this port's fixed
-- "Rubrics 1960 - 1960" version, same as elsewhere in this file.
-- `ltype1960`: occurrence.lectioLtype1960's result.
occurrence.decideLectioNum = (num, ltype1960, votive) ->
    return 7 if ltype1960 == 2 and num == 3
    if num == 3 and ltype1960 == 3
        v = (votive or "")\lower!
        return 4 unless v\find("c9", 1, true) or v\find("defunctorum", 1, true)
    num

-- Ports gettype1960() (horascommon.pl ~1985-2010), simplified: real Perl
-- checks `$dayname[1]` in two of its four branches, but `$dayname[1]` is
-- ONLY ever assigned through @dayname = @officename /
-- $dayname[1] = $winner{Officium} -- the winning office's own name
-- (e.g. "Feria VI post Cineres", "Dominica II Adventus"...) -- so this
-- port threads that office name in as `dayname1` (the caller's
-- `result.winnerRankText`, the winner's "Rank" field, which carries the
-- same feria/vigilia/die wording real Perl matches on). The `$version =~
-- /1962/` guard on the Sunday branch stays vacuously satisfied: this
-- port's `version` is always the fixed "Rubrics 1960 - 1960" constant,
-- which never contains "1962". Verified against 9 hand-picked real-shaped
-- rank/winner/rule combinations run through the real, unsimplified
-- `gettype1960()`/`tedeum_required()` with `$dayname[1]` forced empty
-- (the only value it can actually hold on this path) -- see
-- occurrence.tedeumRequired's test for the shared fixture.
--
-- Returns 0 (LT1960_DEFAULT), 1 (FERIAL), 2 (SUNDAY) or 3 (SANCTORAL) --
-- 4/5 (OCTAVEII/OCTAVE) are unreachable once $dayname[1] is always empty.
occurrence.gettype1960 = (rank, winnerPath, rule, dayname1) ->
    r = rank or 0
    wp = (winnerPath or "")\lower!
    dn = (dayname1 or "")\lower!
    -- real: $dayname[1] =~ /dominica.*?semiduplex/i -- "dominica" is the
    -- start of the office name (e.g. "Dominica I Adventus;;Semiduplex;;
    -- 6.9"), "semiduplex" its rank adjective, later in the same string --
    -- ordered substring match, not just both-present-anywhere.
    dominicaIdx = dn\find "dominica", 1, true
    sundaySemiduplex = dominicaIdx and (dn\find "semiduplex", dominicaIdx, true) != nil
    type = if dn\find("post nativitatem", 1, true)
        4
    elseif r < 2 or dn\find("feria", 1, true) or dn\find("vigilia", 1, true) or dn\find("die", 1, true)
        1
    elseif sundaySemiduplex or wp\find "pasc1%-0"
        2
    elseif r < 5
        3
    else
        0
    rl = (rule or "")\lower!
    return 0 if rl\find("9 lectiones 1960", 1, true) or rl\find("12 lectiones", 1, true)
    type

-- Ports tedeum_required() (specmatins.pl ~1227-1256): the dead
-- `$version =~ /^Monastic/` branch is dropped, as are the two
-- Divino/pre-1955 Octave exceptions (both gated on a `$version` pattern
-- this port's fixed "Rubrics 1960 - 1960" can never match). `gettype`:
-- the caller's own occurrence.gettype1960 result, passed in rather than
-- recomputed. `dayname1`: the winner's "Rank" field (the caller's
-- `result.winnerRankText`), same value occurrence.gettype1960 takes --
-- real Perl's `$dayname[1] = $winner{Officium}` guards the first two
-- disjuncts with `!~ /Vigilia/`, which is what keeps the Te Deum out of
-- e.g. 12-24 In Vigilia Nativitatis Domini (winner Sancti/12-24, so the
-- `Sancti|Commune` disjunct would otherwise fire).
occurrence.tedeumRequired = (num, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype, dayname1) ->
    r = (rule or "")\lower!
    w = (winnerPath or "")\lower!
    c = (communeFile or "")\lower!

    lastLectio = if num == 9
        r\find("9 lectiones", 1, true) != nil
    elseif num == 3
        (not r\find("9 lectiones", 1, true)) or duplex == 1 or gettype != 0
    else
        false
    return false unless lastLectio
    return false if r\find("no te deum", 1, true)
    return false if c\find("c9", 1, true)
    -- specmatins.pl:1509 : `($winner !~ /^Tempora.*(?:Adv|Quad)/ ...)` --
    -- seul un office TEMPORAL de l'Avent/Quadragésime est exclu. Un fichier
    -- Sancti dont la variante saisonnière contient « quadp » dans son NOM
    -- (Sancti/02-02-quadp.txt, Purification en Quinquagésime) garde donc le
    -- Te Deum (Codex n. 237c). Trace warn() sur une copie du Perl :
    -- 1913-02-02 Matutinum, tedeum_required(9)=1 pour ce winner.
    is_temporal_winner = w\match("^tempora") != nil
    return false if is_temporal_winner and ((w\find("adv", 1, true) != nil) or (w\find("quad", 1, true) != nil))

    notVigilia = not (dayname1 or "")\lower!\find("vigilia", 1, true)
    return true if dayofweek == 0 and notVigilia
    return true if notVigilia and (w\find("sancti", 1, true) or w\find("commune", 1, true))
    return true if r\find("feria te deum", 1, true)
    return true if w\find("pasc", 1, true) or w\find("nat", 1, true) or w\find("c10", 1, true)
    return true if w\match("^tempora") and (rank or 0) > 5 and dayofweek != 0
    false

-- Ports capitulum_major() (specials/capitulis.pl ~5-30): the Chapter
-- (Capitulum) read at Lauds or Vespers. Tries the winning office's own
-- proper text first (via occurrence.getProprium), then the generic
-- Psalterium/Special/Major Special.txt fallback keyed by season ("Nat
-- Laudes", "Dominica Vespera", "Feria Laudes"...). NOT ported: the
-- Dominican-rite monastic responsory append (dead for 1960/1962),
-- setbuild/setcomment (presentation).
--
-- c: { winnerPath, communeType, communeFile, version, dayname0, dayofweek,
--      day, vespera, hora, winnerName } — winnerPath/communeType/
-- communeFile/version as occurrence.getProprium's c; the rest feed the
-- section-name and season selection (winnerName is decideDay's `wrank0`,
-- needed only for the Ascension-tide exception).
occurrence.previewCapitulumMajor = (latin, c, ctx) ->
    name = "Capitulum Laudes" -- same key for Vespera, per the original's own comment
    winnerPath = (c.winnerPath or "")\lower!
    name = "Capitulum Vespera 1" if winnerPath\find("12-25", 1, true) and c.vespera == 1
    name = "Capitulum Vespera" if winnerPath\find("c12", 1, true) and c.hora == "Vespera"

    proprium = occurrence.getProprium latin, name, {
        winnerPath: c.winnerPath, communeType: c.communeType, communeFile: c.communeFile
        version: c.version, followVide: true
    }, ctx
    -- Second return value: capitulum_major()'s own `$c`, fed straight to
    -- setcomment() (capitulis.pl ~35) -- 0 when the generic Psalterium
    -- table below supplies the chapter instead.
    return proprium, occurrence.lastPropriumSource if proprium and proprium != ""

    tname = occurrence.gettemporaCapitulumMajor c.dayname0, c.dayofweek, c.day, c.winnerName
    (occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "#{tname} #{c.hora}", ctx), 0

-- Ports checkmtv() (specials.pl ~526-533): the "1" suffix a Vespers hymn
-- name gets for a Commune C4/C5 office under 1955/196x rubrics (or an
-- explicit ";mtv" Rule tag) — "" otherwise.
--
-- The "C[45]" test itself is case-SENSITIVE in real Perl (`/C[45]/`, no
-- `/i`) -- only the ";mtv" alternative carries its own `/i`. Confirmed
-- live (Perl `warn()` instrumentation against a fresh detached reference
-- worktree, 2026-05-16 Vespera via EofficiumXhtml.pl
-- command=prayVespera): winner `Tempora/Pasc6-0`'s raw
-- `$winner{Rule}` is indeed the literal pointer text "ex Tempora/Pasc5-4;"
-- (no eager SetupString.pl merge -- that hypothesis is INFIRMED), yet
-- real checkmtv() returns "" for it (`name-after-checkmtv=Hymnus`, not
-- "Hymnus1") because "C[45]" never matches the lowercase "c5" inside
-- "Pasc5-4". This port previously lowercased the whole rule text before
-- testing, so its case-INsensitive "c4"/"c5" substring search falsely
-- matched that same "Pasc5-4" text and produced a spurious "Hymnus1"
-- name (the reset guard added in 6e5d998/c18feea does correct most such
-- false positives back to plain "Hymnus" downstream, but only when
-- `vespera == 3` -- for anticipated 1st Vespers, `vespera == 1`, so the
-- reset never fires and the false "Hymnus1" would have stood). The
-- ";mtv" alternative test stays case-insensitive, matching real Perl's
-- own `/\;mtv/i`.
occurrence.checkMtv = (version, winnerRule) ->
    version = version or ""
    rule = winnerRule or ""
    is_c45 = rule\find("C4", 1, true) != nil or rule\find("C5", 1, true) != nil
    return "" unless is_c45
    is_live = version\find("1955", 1, true) or version\find("196", 1, true) or (rule\lower!)\find(";mtv", 1, true)
    is_live and "1" or ""

-- Ports hymnshift() (DivinumOfficium/Directorium.pm ~246-250): whether
-- today's hymn is "shifted" (Lauds borrows Matins' hymn, Vespers borrows
-- Lauds' own) — a rare Directorium annual-transfer-table entry.
occurrence.hymnShift = (day, month, year, version) ->
    sday = date.getSday month, day, year
    directorium.getFromDirectorium("transfer", version, "Hy#{sday}", year) == "2"

-- Ports gettempora() narrowly for caller="Hymnus major" (horascommon.pl
-- ~1987-2040): shares the general season ternary and the final Nat/Epi
-- override with occurrence.gettemporaCapitulumMajor, but falls back to
-- "Day{dayofweek}" instead of Dominica/Feria when no season applies (the
-- Cistercian "always Day0" exception is dead for 1960/1962).
occurrence.gettemporaHymnusMajor = (dayname0, dayofweek, day, winnerName) ->
    dn = (dayname0 or "")\lower!
    tname = seasonNameForCapitulumMajor dn, dayofweek, winnerName
    tname = "Day#{dayofweek}" if tname == ""

    if dn\match "^nat"
        tname = (day >= 6 and day < 13) and "Epi" or "Nat"
    elseif dn\match("^epi[01]") and day < 14
        tname = "Epi"

    tname

-- Whether a "Day0 ... Laudes" fallback hymn name needs the "hiemalis"
-- (winter) variant (specials/hymni.pl ~96-104, Cistercian branches
-- dropped — dead for 1960/1962).
isHiemalisHymn = (name, dayname0, winnerRankText) ->
    n = name\lower!
    return false unless n\find("day0", 1, true) and n\find("laudes", 1, true)
    dn = (dayname0 or "")\lower!
    wr = (winnerRankText or "")\lower!
    (dn\match "epi[2-6]") != nil or dn\find("quadp", 1, true) != nil or wr\find("novembris", 1, true) != nil or wr\find("octobris", 1, true) != nil

-- Ports gethymn()'s own `$hymn =~ s/\*\s*//g;  # remove star` (hymni.pl
-- ~55, unconditional). Real hymn data marks the doxology stanza's first
-- line with a leading "* " (e.g. Psalterium/Special/"Prima Special.txt"'s
-- "[Hymnus Prima]": "* Deo Patri sit glória,") as a substitution-point
-- marker for other rubric versions -- never meant to be displayed
-- literally for our fixed 1960 target (confirmed absent from real
-- epubgen2 output). NOT applied inside previewHymnusMajor/
-- previewMinorHourHymn/previewHymnusMatutinumFallback themselves --
-- those are exhaustively fixture-tested against RAW data-file text
-- (hymnusmajor_reference.txt etc., captured before this runtime strip),
-- same faithfulness convention as previewOratio's own unresolved "$Per
-- Dominum" macros -- applied instead at each plugin.moon render call
-- site, right where the hymn text is inserted into the visible output.
occurrence.stripHymnStar = (text) -> text and (text\gsub "%*%s*", "") or text

-- Ports hymnusmajor() (specials/hymni.pl ~63-104): the Office Hymn's
-- section-name construction and proper-text lookup for Lauds/Vespers.
-- NOT ported: the "reset to plain Hymnus" MTV correction (a narrow check
-- against the winner's *own* hash only, skipped — this port's `name` may
-- occasionally keep the MTV "1" suffix where Perl would reset it), the
-- Cistercian "Hac die" name override (dead for 1960/1962), setbuild1/
-- setbuild2 (presentation).
--
-- c: as occurrence.getProprium's c, plus { hora, vespera, day, month,
--    year, dayname0, dayofweek, winnerRule, winnerRankText, winnerName }
--
-- Returns (hymnText or nil, sectionName) — sectionName mirrors Perl's own
-- $name.
occurrence.previewHymnusMajor = (latin, c, ctx) ->
    name = "Hymnus"
    name ..= occurrence.checkMtv(c.version, c.winnerRule) if c.hora == "Vespera"

    -- hymnusmajor()'s own reset guard (hymni.pl ~68-75): checkMtv's "1"
    -- suffix is dropped back to plain "Hymnus" when `%winner` (real
    -- Perl's already-loaded hash for the winning office) has no "<name>
    -- Vespera"/"<name> Vespera 3" section of its own but DOES have a
    -- plain "Hymnus Vespera"/"Hymnus Vespera 3" one -- i.e. the winner
    -- already carries its own proper hymn under the unsuffixed name, so
    -- the "1"-suffixed lookup must not shadow it with the Commune's
    -- generic hymn instead.
    -- Verified live (Perl `warn()` instrumentation against a real
    -- checkout, 2026-07-07 Ss. Cyrilli et Methodii Vespera): `$vespera`
    -- is 3 here (plain 2nd Vespers, not a rare concurrence case as
    -- first assumed), and the winner's own file has "[Hymnus Vespera]"
    -- but no "[Hymnus1 Vespera]"/"[Hymnus1 Vespera 3]" -- so real Perl's
    -- $name resets to "Hymnus" and the winner's own proper hymn wins,
    -- rather than the Commune's generic one this port previously showed.
    --
    -- IMPORTANT: `%winner` in real Perl is NOT just the winner file's own
    -- literal sections -- officestring() (SetupString.pl) merges in the
    -- Rank[4] "ex"/"vide" cross-reference's OWN sections eagerly, at load
    -- time, before hymnusmajor() ever runs (unlike this port's usual
    -- lazy-chase-on-demand convention via occurrence.getProprium). A
    -- purely winnerPath-only check here (this port's earlier behaviour)
    -- silently mismatches whenever the winner's OWN file has no Hymnus
    -- section at all and only exists as a "vide"/"ex" alias to another
    -- Tempora file -- confirmed live (2026-05-17, "Dominica post
    -- Ascensionem", Tempora/Pasc6-0 whose Rank is "vide Tempora/Pasc5-4"
    -- under our rubric-196 version): real epubgen2 renders Pasc5-4's own
    -- "Salútis humánæ Sator..." hymn in full, but this port's own-file-
    -- only guard left `name` stuck at "Hymnus1" (no such section anywhere,
    -- winner nor Commune), dropping the hymn+versicle entirely. `ownWinner`
    -- therefore falls back to the "ex"/"vide"-referenced Commune/Tempora
    -- file too, mirroring officestring()'s eager merge -- consistent with
    -- how occurrence.getProprium already treats every other section here.
    --
    -- CAUTION -- this fallback must apply ONLY to `hv`/`hv3` (the PLAIN,
    -- reset-target name), never to `hv1`/`hv1_3` (the checkMtv-SUFFIXED
    -- name): a real regression found live (2026-07-07 Ss. Cyrilli et
    -- Methodii Vespera, winner "vide C4-1", winner's OWN file has a
    -- genuine proper "[Hymnus Vespera]" but no "[Hymnus1 Vespera]") --
    -- `Commune/C4.txt` DOES have its own generic "[Hymnus1 Vespera]"
    -- ("Iste Confessor..."), so widening the suffixed check to the
    -- Commune too made `hv1` wrongly non-empty, blocking the reset and
    -- showing the Commune's generic hymn instead of the winner's own
    -- proper "Sédibus cæli nítidis..." -- confirmed against real
    -- epubgen2. The suffixed check must stay winner-only: it asks
    -- "does *this office itself* carry a distinct MTV-suffixed hymn of
    -- its own", not "does the Commune happen to have a same-named one".
    if c.hora == "Vespera"
        ownWinner = (section) -> occurrence.readResolvedSection latin, c.winnerPath, section, ctx
        -- All four tests read the winner FILE's own sections, because
        -- that is exactly what %winner holds: officestring()
        -- (SetupString.pl:723-746) is setupstring() plus a Rank tweak --
        -- it follows the file's own leading "@Commune/..." include, but
        -- it does NOT merge the Rank[4] "vide X" cross-reference. Three
        -- dates of 2026 pin the rule down together:
        --   * 01-14 (S. Hilarii, "vide C4a;mtv"): the file has neither
        --     [Hymnus1 Vespera] nor [Hymnus Vespera], so the SECOND
        --     conjunct is false, no reset happens, and "Hymnus1" reaches
        --     the Commune -- "suprémos Laudis honóres", as the reference
        --     shows. Falling back to the Commune here made `hv`
        --     non-empty, reset the name and printed the plain hymn on 55
        --     pages of the year.
        --   * 07-07 (Ss. Cyrilli et Methodii, "vide C4-1"): the file has
        --     its OWN [Hymnus Vespera] but no [Hymnus1 Vespera], so the
        --     reset fires and its proper "Sédibus cæli nítidis..." wins.
        --   * 05-17 (Tempora/Pasc6-0, "vide Tempora/Pasc5-4"): the file
        --     has no hymn at all, but its Rule carries no uppercase
        --     "C4"/"C5" either, so checkMtv already returned "" and the
        --     name is plain "Hymnus" before this block -- getProprium
        --     then chases the "vide" reference on its own.
        hv1 = ownWinner "#{name} Vespera"
        hv1_3 = ownWinner "#{name} Vespera 3"
        hv = ownWinner "Hymnus Vespera"
        hv3 = ownWinner "Hymnus Vespera 3"
        a = not (hv1 and hv1 != "")
        b = c.vespera == 3 and not (hv1_3 and hv1_3 != "")
        cc = c.vespera == 3 and (hv3 and hv3 != "")
        d = hv and hv != ""
        name = "Hymnus" if a and b and (cc or d)

    if occurrence.hymnShift c.day, c.month, c.year, c.version
        name ..= " Matutinum" if c.hora == "Laudes"
        name ..= " Laudes" if c.hora == "Vespera"
    else
        name ..= " #{c.hora}"

    hymn = nil
    if c.hora == "Vespera" and c.vespera == 3
        hymn = occurrence.getProprium latin, "#{name} 3", c, ctx

    hymn = occurrence.getProprium(latin, name, c, ctx) unless hymn and hymn != ""
    return hymn, name if hymn and hymn != ""

    tname = occurrence.gettemporaHymnusMajor c.dayname0, c.dayofweek, c.day, c.winnerName
    -- Real section names in Psalterium/Special/Major Special.txt all
    -- carry a "Hymnus " prefix (e.g. "[Hymnus Day0 Laudes hiemalis]") --
    -- missing here made every fallback lookup silently return nil,
    -- dropping the Office Hymn entirely whenever the winner had no
    -- direct "[Hymnus <Hora>]" section of its own (i.e. most ordinary
    -- ferias and many Sundays -- confirmed on two unrelated real dates,
    -- 2026-02-01 Laudes and 2026-09-17 Vespera).
    name2 = "Hymnus #{tname} #{c.hora}"
    name2 ..= " hiemalis" if isHiemalisHymn name2, c.dayname0, c.winnerRankText
    occurrence.readResolvedSection(latin, "Psalterium/Special/Major Special", name2, ctx), name2

-- Ports getantvers()'s Versum-only path (specials.pl ~569-583): the
-- Versicle following the hymn, tried at `ind` first then, failing that,
-- at `4 - ind`. NOT ported: the Ant-specific `getseant()` fallback (only
-- relevant for the Ant item, not Versum).
occurrence.previewVersum = (latin, ind, c, ctx) ->
    -- getantvers()'s own postprocess_vr() call (specials.pl ~610-612):
    -- in Paschaltide the versicle and its response each end on a single
    -- alleluia.
    vr = (t) -> occurrence.postprocessVr t, (c and c.dayname0) or (ctx and ctx.dayname0), (c and c.votive) or (ctx and ctx.votive)
    text = occurrence.getProprium latin, "Versum #{ind}", c, ctx
    return vr(text) if text and text != ""
    return nil unless ind > 1
    text = occurrence.getProprium latin, "Versum #{4 - ind}", c, ctx
    (text and text != "") and vr(text) or text

-- Ports gettempora($caller) (horascommon.pl ~1984-2045) for the single
-- caller "getfrompsalterium major": the season key ("Adv", "Quad",
-- "Quad5", "Pasch", "Asc", "Pent", else "Dominica"/"Feria") that
-- getfrompsalterium() prefixes its Major-Special lookups with. Only that
-- caller's own branches are ported (the Invitatorium/Doxology/Psalmi
-- minor/Lectio brevis/Hymnus major/Nunc dimittis variants belong to
-- other, already separately-ported call sites).
occurrence.gettemporaMajorSeason = (dayname0, dayname1, dayofweek, day, version) ->
    dn = dayname0 or ""
    tname = if dn\match "^Adv" then "Adv"
    elseif dn\match "^Quad[56]" then "Quad5"
    elseif dn\match("^Quad") and not dn\match("^Quadp") then "Quad"
    elseif dn\match("^Pasc6") or (dn\match("^Pasc5") and dayofweek > 3 and not (dayname1 or "")\match "^Dominica") then "Asc"
    elseif dn\match "^Pasc[0-5]" then "Pasch"
    elseif dn\match "^Pasc7" then "Pent"
    else ""
    -- `$caller =~ /^Capitulum|major$/ && !$tname` -- "getfrompsalterium
    -- major" ends in "major", so this branch applies here too.
    if tname == ""
        tname = dayofweek == 0 and "Dominica" or "Feria"
    -- The `$version =~ /196/` Nativity/Epiphany override (~2025-2035);
    -- always live for this port's fixed 1960/1962 target.
    if ((version or "")\lower!)\find "196"
        if dn\match "^Nat"
            tname = (day >= 6 and day < 13) and "Epi" or "Nat"
        elseif dn\match("^Epi[01]") and day < 14
            tname = "Epi"
    tname

-- Ports getfrompsalterium($item, $ind, $lang) (specials.pl ~634-648) for
-- $item = "Versum": the seasonal Versicle from Psalterium/Special/Major
-- Special.txt, tried at `ind`, then 1, 3, 2 -- getcommemoratio()'s own
-- last resort before "versus missing" when neither the commemorated file
-- nor its Commune has a "Versum N" of its own.
occurrence.previewPsalteriumVersum = (latin, ind, ctx, dayname0, dayname1, dayofweek, day, version) ->
    season = occurrence.gettemporaMajorSeason dayname0, dayname1, dayofweek, day, version
    return nil if season == ""
    for i in *{ ind, 1, 3, 2 }
        text = occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "#{season} Versum #{i}", ctx
        return text if text and text != ""
    nil

-- Ports concurrence()'s "In Occurence (i.e. today): Simplex end after
-- None" @commemoentries filter (horascommon.pl ~1242-1268) for a single
-- candidate: at 2nd Vespers/Compline a commemoration below the day's own
-- rank limit (and every Feria minor / Rogation / September Ember Tempora
-- entry) simply has no Vespers and is dropped.
--
-- `$trank[2]`/`$trank[0]` in the Tempora clause are the day's own Tempora
-- rank fields; when `commemo` is itself a Tempora path (the only case the
-- clause tests) that is the same file, so its own Rank is read here
-- instead of threading today's @trank through every caller.
--
-- wrank0/rank: the day's own winning office name and numeric rank.
-- Returns true when the commemoration is kept.
occurrence.commemorationKeptAtVespers = (latin, ctx, commemo, wrank0, rank) ->
    w0 = (wrank0 or "")\lower!
    ranklimit = if w0\match("dominica") or w0\match("feria") or w0\match("in.*octava") then 2
    elseif (rank or 0) >= 6 then 4.2
    elseif (rank or 0) >= 5 then 2.1
    else 2

    rankText = occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or ""
    return false if rankText == ""
    cr = splitAll rankText, ";;"
    cr3 = tonumber(cr[3]) or 0

    if commemo\lower!\find "tempora"
        return false if (cr3 < 2 and cr3 != 1.15) or (cr[1] or "")\match("Rogatio") or (cr[1] or "")\match("Quattuor.*Sept")

    rule = (occurrence.readResolvedSection(latin, commemo, "Rule", ctx) or "")\lower!
    return false if rule\find "no secunda vespera"

    not (cr3 < ranklimit and not (cr3 == 1.15 or cr3 == 2.1 or cr3 == 2.99 or cr3 == 3.9))

-- Ports concurrence()'s OTHER @ccommemoentries filter -- the 1st-Vespers
-- one, "In Occurencce (i.e. tomorrow)" (horascommon.pl ~1440-1470) --
-- for a single candidate. @ccommemoentries is the FOLLOWING day's own
-- commemoration list (concurrence() copies tomorrow's @commemoentries
-- into it, ~873), and specials/orationes.pl::oratio()'s `@cvesp = (1, 3)`
-- loop renders every surviving entry with $ind == 1 (~458-462,
-- `my @centries = $cv == 1 ? @ccommemoentries : @commemoentries`).
--
-- Under 1960 the `$version =~ /1955|196/ && $cstr{Rank} !~ /Dominica/i`
-- clause reduces this to "only Sundays survive" -- which is exactly the
-- case this port was missing: on 2026-10-31 the 1st Vespers of Omnium
-- Sanctorum must still commemorate "Dominica XXIII Post Pentecosten"
-- (verified live with a warn() trace of getcommemoratio() through
-- epubgen2's CGI path: `wday=Tempora/Pent23-0.txt ind=1`).
--
-- All the Rank/Rule reads use `officestring($commemo, 1)` in Perl, i.e.
-- with officestring()'s monthday "$flag" set -- hence callers must pass a
-- ctx whose `vespera`/`winnerPath` make monthdayTomorrowFlag() true for
-- this very path.
--
-- cwrank0/rank: the CONCURRENT (following) day's winning office name and
-- the final numeric rank. Returns true when the commemoration is kept.
occurrence.commemorationKeptAtFirstVespers = (latin, ctx, commemo, cwrank0, rank, version) ->
    c0 = (cwrank0 or "")\lower!
    ranklimit = if c0\match("dominica") or c0\match("feria") or c0\match("in.*octava") then 1.1
    elseif (rank or 0) >= 6 then 4.2
    elseif (rank or 0) >= 5 then 2.2
    else 1.1

    rankText = rtrim(occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or "")
    return false if rankText == ""
    lower = rankText\lower!
    has_dominica = lower\find("dominica", 1, true) != nil

    -- "no superseded Tempora or day within octave can have 1st vespers
    -- unless a Sunday"
    return false if (commemo\lower!\find("tempora", 1, true) or lower\find "infra octavam") and not has_dominica

    cr = splitAll rankText, ";;"
    cr3 = tonumber(cr[3]) or 0
    return false if cr3 < ranklimit

    rule = (occurrence.readResolvedSection(latin, commemo, "Rule", ctx) or "")\lower!
    return false if rule\find "no prima vespera"
    ver = version or ""
    return false if (ver\find("1955", 1, true) or ver\find("196", 1, true)) and not has_dominica
    if (lower\find("feria", 1, true) or lower\find("sabbato", 1, true) or lower\find("vigilia", 1, true) or lower\match "quat+uor temp")
        return false unless has_dominica or lower\find("in vigilia epi", 1, true) or lower\find("in octava", 1, true)
    true

-- Ports ant123_special()'s Advent "O Antiphon" branch (horas.pl ~447-460):
-- the 7 great "O" antiphons at the Magnificat, 17-23 December, override
-- the normal Gospel-canticle antiphon lookup entirely -- tried BEFORE
-- occurrence.previewCanticleAntiphon by canticum()'s own caller, not as a
-- fallback within it. Text lives in Psalterium/Special/Major Special.txt's
-- "[Adv Ant 17]".."[Adv Ant 23]" (keyed by bare day-of-month); at Laudes,
-- only 21 and 23 have their own override too, from the distinct "...L"
-- suffixed keys ("[Adv Ant 21L]"/"[Adv Ant 23L]").
--
-- Gated on `winnerPath` containing "tempora" (real Perl's `$winner =~
-- /tempora/i`) -- a Sanctoral feast outranking the Advent feria that day
-- (e.g. S. Thomas Apostoli, 21 December) suppresses the O Antiphon
-- from the WINNER'S OWN CANTICLE (Magnificat/Benedictus) for that year,
-- verified against real epubgen2 2026-12-21 Vespera: S. Thomas's own
-- antiphon "Quia vidísti me..." replaces the O-antiphon.  The
-- Commemoratio's antiphon IS overridden separately in plugin.moon's
-- renderCommemoratio (orationes.pl ~697-711), restoring the O-antiphon
-- for the commemorated feria there.
--
-- NOT ported: ant123_special()'s OTHER branch (a Confessor-Pope's own
-- special 2nd-Vespers Magnificat antiphon, `$winner =~ /^Sancti/ && ...
-- papal_rule()`) -- unrelated Advent-only scope of this port's current
-- Ô-antiphon gap, left for a separate tour.
--
-- Returns the antiphon text, or nil if this special case doesn't apply
-- (caller falls through to the normal previewCanticleAntiphon lookup).
occurrence.decideAdventOAntiphon = (latin, ctx, day, month, winnerPath, hora) ->
    return nil unless month == 12 and day > 16 and day < 24
    return nil unless (winnerPath or "")\lower!\find("tempora", 1, true)
    if hora == "Laudes"
        return nil unless day == 21 or day == 23
        occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "Adv Ant #{day}L", ctx
    elseif hora == "Vespera"
        occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "Adv Ant #{day}", ctx
    else
        nil

-- Ports getantvers()'s "Ant" core path (specials.pl ~569-583), same scope
-- as occurrence.previewVersum above (NOT ported: the Vespers-of-Quadp1/2
-- getseant() fallback, nor the generic-Psalterium last resort): the
-- Gospel-canticle antiphon (Benedictus at Laudes, Magnificat at Vespers)
-- for canticum()'s own `$key` (2 at Laudes; the winning vespera 1/2/3 at
-- Vespers), tried first at "Ant #{ind}" then, failing that, at
-- "Ant #{4 - ind}".
occurrence.previewCanticleAntiphon = (latin, ind, c, ctx) ->
    -- getantvers() runs postprocess_ant() on every "Ant" item
    -- (specials.pl ~610-614), which in Paschaltide appends a single
    -- alleluia (horas.pl ~660-676). Verified 2026-04-21 Laudes, where
    -- the Benedictus antiphon reads "...dicit Dóminus, allelúia."
    pa = (t) ->
        return t unless t and t != ""
        return t unless occurrence.alleluiaRequired ((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive))
        occurrence.ensureSingleAlleluia rtrim t
    text = occurrence.getProprium latin, "Ant #{ind}", c, ctx
    return pa(text) if text and text != ""
    if ind > 1
        text = occurrence.getProprium latin, "Ant #{4 - ind}", c, ctx
        return pa(text) if text and text != ""
    -- Repli sur le psautier : les antiennes fériales du Magnificat vivent
    -- dans Major Special sous « Feria{jour} Ant {N} », jour = dayofweek+1
    -- (2=lundi … 7=samedi ; le dimanche a ses propres sections
    -- « Dominica »). L'ordre des clefs est celui de getfrompsalterium
    -- (specials.pl:634-648) : la clef demandée, puis 1, puis 3, puis 2.
    -- Un garde-fou « return nil » avec la condition ind > 1 précédait ce repli
    -- et l'empêchait d'être atteint aux premières Vêpres, d'où l'antienne de Magnificat
    -- manquante au 2026-01-24 Vêpres, samedi.
    if ctx.dayofweek and ctx.dayofweek > 0 and ctx.dayofweek < 7
        feria = ctx.dayofweek + 1
        for i in *{ ind, 1, 3, 2 }
            text = occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "Feria#{feria} Ant #{i}", ctx
            return text if text and text != ""
    nil

-- Ports checkcommemoratio() (specials/orationes.pl ~7-10): the text of an
-- office's own [Commemoratio]/[Commemoratio N] section (N=1..3), "" if
-- none — used to detect octave-of-a-commemoration wording that plain
-- Rank text can miss.
occurrence.checkCommemoratio = (latin, path, ctx) ->
    return "" if not path or path == ""
    for key in *{"Commemoratio", "Commemoratio 1", "Commemoratio 2", "Commemoratio 3"}
        text = occurrence.readResolvedSection latin, path, key, ctx
        return text if text and text != ""
    ""

-- A candidate's Rank field[3] (numeric rank) and octave wording, used
-- twice below by occurrence.decidePreces (once for the day's own
-- commemoration, once per @commemoentries candidate).
isOctaveRankedThree = (latin, path, rankText, ctx) ->
    fields = splitAll(rtrim(rankText or ""), ";;")
    rank3 = tonumber(fields[3]) or 0
    return true if rank3 >= 3
    return true if (rankText or "")\lower!\find("octav", 1, true)
    (occurrence.checkCommemoratio(latin, path, ctx))\lower!\find("octav", 1, true) != nil

-- Ports preces() (specials/preces.pl ~5-65): whether Preces (the short
-- ferial/Sunday intercessions) are said at a given hora. NOT ported: the
-- recursive `$precesferiales` side-state this sets for getpreces()'s own
-- key selection (presentation/text-lookup bookkeeping, not a data
-- decision) — occurrence.getPreces below always resolves the "Feriales"
-- key directly instead.
--
-- item: "Dominicales" or "Feriales" (case-insensitive, matching Perl).
-- c: { winnerPath, winnerRule, duplex, dayname0, version, hora,
--      dayofweek, isEmberday, winnerRankText, commemoratioPath,
--      commemoratioRankText, commemoentries } — commemoentries: array of
--      Sancti/Tempora paths (occurrence.resolveFiles' own return value).
occurrence.decidePreces = (latin, item, c, ctx) ->
    winnerPath = (c.winnerPath or "")\lower!
    winnerRule = (c.winnerRule or "")\lower!
    dn = (c.dayname0 or "")\lower!

    return false if winnerPath\find("c12", 1, true)
    return false if winnerRule\find("omit", 1, true) and winnerRule\find("preces", 1, true)
    return false if (c.duplex or 0) > 2
    return false if dn\find("pasc6", 1, true) or dn\find("pasc7", 1, true)

    lower_item = (item or "")\lower!

    if lower_item\find "dominicales"
        dominicales = true
        if c.commemoratioPath and c.commemoratioPath != ""
            if isOctaveRankedThree latin, c.commemoratioPath, c.commemoratioRankText, ctx
                dominicales = false
            else
                for commemo in *(c.commemoentries or {})
                    rankText = occurrence.readResolvedSection(latin, commemo, "Rank", ctx) or ""
                    if isOctaveRankedThree latin, commemo, rankText, ctx
                        dominicales = false
                        break

        if dominicales
            winnerRankText = (c.winnerRankText or "")\lower!
            winnerOctaveOk = (not winnerRankText\find("octav", 1, true)) or winnerRankText\find("post octav", 1, true)
            winnerComText = (occurrence.checkCommemoratio latin, c.winnerPath, ctx)\lower!
            return true if winnerOctaveOk and not winnerComText\find("octav", 1, true)

    if lower_item\find("feriales") and c.dayofweek and c.dayofweek != 0 and not (c.dayofweek == 6 and c.hora == "Vespera")
        condA = (not winnerPath\find("sancti", 1, true)) and (winnerRule\find("preces", 1, true) or dn\find("adv", 1, true) or (dn\find("quad", 1, true) and not dn\find("quadp", 1, true)) or c.isEmberday)
        -- (the pre-1955 vigil exception is dead for 1960/1962, our only
        -- supported family — dropped)
        return true if condA and (c.dayofweek == 3 or c.dayofweek == 5 or c.isEmberday)

    false

-- Ports getpreces()'s Laudes/Vespera text lookup (specials/preces.pl
-- ~68-99, narrowed to the two horas this port otherwise supports). NOT
-- ported: Minor-hour/Completorium/Prima key conventions (different
-- $src/$key shapes, out of scope until those horas are).
occurrence.getPrecesFeriales = (latin, hora, ctx) ->
    occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", "Preces feriales #{hora}", ctx

-- The Preces feriales' actual assembled text ("$Kyrie", "$Preces feriales
-- Laudes", "$Domine exaudi" etc. above are macros for a rendering-stage
-- script engine this port doesn't implement -- see docs/agents/todo.md). Hardcoded
-- here instead, verified byte-for-byte against the real, fully-rendered
-- Perl EofficiumXhtml.pl output (standalone/tools/epubgen2) for two
-- distinct dates/seasons (Feria VI post Cineres 4/3/1960, and an Advent
-- Feria IV 12/12/1962): Laudes and Vespera produce IDENTICAL text (the
-- raw file's "s/129/50/" psalm substitution never manifests -- &psalm(129)
-- itself is never rendered in either hora), and the "(sed rubrica
-- tridentina omittitur)" annotations on "Dómine, salvum fac regem..." and
-- the papal/episcopal versicles turned out NOT to gate anything for our
-- version -- both appear in the real output regardless.
--
-- Two items were missing from that first transcription and have since
-- been restored against the current reference corpus (all 36 Laudes/
-- Vespera of 2026 that carry the Preces feriales agree verbatim):
--   * the "$Pater noster Et" macro (Major Special.txt's own
--     "[Preces feriales Laudes]"/"[...Vespera]" bodies are just
--     "$Kyrie / $Pater noster Et / $Preces feriales <hora> /
--     $Domine exaudi") expands, via prayer(), to Psalterium/Common/
--     Prayers.txt's "[Pater noster Et]" -- i.e. the Pater noster spelled
--     out IN FULL down to "...debitóribus nostris:", then its V./R. pair
--     -- not to the abbreviated "secreto usque ad" rubric note (that
--     wording exists only in Rubricae.txt/Latin-gabc and belongs to
--     other horas' Incipit, never here);
--   * Psalterium/Special/Preces.txt's "/:Romæ præcedens Versus...:/"
--     rubric, which sits between "Stet et pascat..." and "Dómine, salvum
--     fac regem." -- the "(sed rubrica tridentina omittitur)"
--     conditional right after it suppresses it only for Tridentine
--     versions, so 1960/1962 keep it. Left as a raw "/:...:/" marker so
--     plugin.moon's htmlizeLine wraps it in `<span class="w">`, exactly
--     as the reference does.
occurrence.PRECES_FERIALES_TEXT = [[
Kýrie, eléison. Christe, eléison. Kýrie, eléison.
Pater noster, qui es in cælis, sanctificétur nomen tuum: advéniat regnum tuum: fiat volúntas tua, sicut in cælo et in terra. Panem nostrum cotidiánum da nobis hódie: et dimítte nobis débita nostra, sicut et nos dimíttimus debitóribus nostris:
V. Et ne nos indúcas in tentatiónem:
R. Sed líbera nos a malo.
V. Ego dixi: Dómine, miserére mei.
R. Sana ánimam meam quia peccávi tibi.
V. Convértere, Dómine, úsquequo?
R. Et deprecábilis esto super servos tuos.
V. Fiat misericórdia tua, Dómine, super nos.
R. Quemádmodum sperávimus in te.
V. Sacerdótes tui induántur iustítiam.
R. Et sancti tui exsúltent.
V. Orémus pro beatíssimo Papa nostro N.
R. Dóminus consérvet eum, et vivíficet eum, et beátum fáciat eum in terra, et non tradat eum in ánimam inimicórum eius.
V. Orémus et pro Antístite nostro N.
R. Stet et pascat in fortitúdine tua, Dómine, in sublimitáte nóminis tui.
/:Romæ præcedens Versus cum suo Responsorio omittitur; alibi vero ad litteram N. ab omnibus nomen diœcesani Episcopi exprimatur, Vacante Apostolica vel Episcopali Sede, alteruter vel uterque respectivus Versus cum suo Responsorio præteritur.:/
V. Dómine, salvum fac regem.
R. Et exáudi nos in die, qua invocavérimus te.
V. Salvum fac pópulum tuum, Dómine, et bénedic hereditáti tuæ.
R. Et rege eos, et extólle illos usque in ætérnum.
V. Meménto Congregatiónis tuæ.
R. Quam possedísti ab inítio.
V. Fiat pax in virtúte tua.
R. Et abundántia in túrribus tuis.
V. Orémus pro benefactóribus nostris.
R. Retribúere dignáre, Dómine, ómnibus, nobis bona faciéntibus propter nomen tuum, vitam ætérnam. Amen.
V. Orémus pro fidélibus defúnctis.
R. Réquiem ætérnam dona eis, Dómine, et lux perpétua lúceat eis.
V. Requiéscant in pace.
R. Amen.
V. Pro frátribus nostris abséntibus.
R. Salvos fac servos tuos, Deus meus, sperántes in te.
V. Pro afflíctis et captívis.
R. Líbera eos, Deus Israël, ex ómnibus tribulatiónibus suis.
V. Mitte eis, Dómine, auxílium de sancto.
R. Et de Sion tuére eos.
V. Dómine, Deus virtútum, convérte nos.
R. Et osténde fáciem tuam, et salvi érimus.
V. Exsúrge, Christe, ádiuva nos.
R. Et líbera nos propter nomen tuum.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
]]\gsub "\n$", ""

-- Returns the real assembled Preces feriales text, or nil if `said` is
-- false (mirrors the "not yet assembled" caller-side check this replaces).
occurrence.previewPrecesFeriales = (said) ->
    return nil unless said
    occurrence.PRECES_FERIALES_TEXT

-- Litaniæ Maiores (S. Marci, 25 April): specials.pl ~335-368. Real Perl
-- triggers this at Laudes' own Conclusio item whenever the winner's (or
-- its commemoratio's/scriptura's) Rule carries "Laudes Litania" -- true
-- of Sancti/04-25.txt's own [Rule] -- OR a separate date/season "$flag"
-- computation (Easter-adjacent Rogation moves: 27 April when the 25th is
-- an Easter-octave Sunday, 26 April for 1960 rubrics when the 25th is an
-- Easter-octave Monday).
--
-- Both the Rule-based trigger AND the `$flag` are ported. `$flag` is only
-- computed under real Perl's `$votive eq 'Hodie'` gate (specials.pl ~338)
-- -- this port never renders votive offices (`votive` is always "" =
-- today's own office, the "Hodie" case), so that gate is unconditionally
-- satisfied here and needs no parameter.
--
-- Confirmed against real epubgen2 (EofficiumXhtml.pl, Rubrics 1960,
-- command=prayLaudes, votive=Hodie): 2011-04-26 (Easter Sunday 2011 =
-- 24 April, so the 25th is the Easter-octave Monday -> shifts to the
-- 26th) and 2038-04-27 (Easter Sunday 2038 = 25 April itself -> shifts to
-- the 27th) both render the Litaniæ block, even though neither day's own
-- Sancti/04-26.txt or Sancti/04-27.txt [Rule] contains "Laudes Litania"
-- (checked: "vide C3b" / "vide C5a;mtv" respectively) -- i.e. these two
-- real dates are exercised ONLY by `$flag`, not by any Rule text.
--
-- The commemoratio's/scriptura's Rule check (real Perl's 3rd/4th `||`
-- term) is structurally supported by this function's own signature
-- (commemoratioRule/scripturaRule params) but the call site
-- (plugin.moon) does not currently plumb those values through -- no real
-- date in the exercised range was found where this matters (the only
-- Sancti file carrying "Laudes Litania" in its Rule is 04-25.txt itself;
-- on every date where S. Marci is merely commemorated rather than
-- winning, `$flag`/the winner's own Rule already covers the trigger).
-- The monastic variant is out of scope (rite not ported).
--
-- Content: replaces the ordinary Conclusio's "$Domine exaudi" (V./R.
-- pair) + "&Benedicamus_Domino" (kept, unaffected -- see
-- buildOfficePreview's own Conclusio block) with, immediately after,
-- Psalterium/Special/Preces.txt's "[Litania]" section in full: the
-- Litany of the Saints, Pater noster, Psalm 69 with its V./R. series, and
-- the ferial-absolution Oratio (10 paragraphs) closing with its own
-- Domine exaudi/Exaudiat nos/Fidelium animae versicles -- hardcoded and
-- verified byte-for-byte against real epubgen2 output (2026-04-25 Laudes,
-- Rubrics 1960 -- S. Marci Evangelistæ).
occurrence.LITANIAE_MAIORES_TEXT = [[
Kýrie, eléison.
Christe, eléison.
Kýrie, eléison.
Christe, audi nos.
Christe, exáudi nos.

Pater de cælis, Deus, miserére nobis.
Fili, Redémptor mundi, Deus, miserére nobis.
Spíritus Sancte, Deus, miserére nobis.
Sancta Trínitas, unus Deus, miserére nobis.

Sancta María, ora pro nobis.
Sancta Dei Génetrix, ora pro nobis.
Sancta Virgo vírginum, ora pro nobis.
Sancte Míchaël, ora pro nobis.
Sancte Gábriel, ora pro nobis.
Sancte Ráphaël, ora pro nobis.
Omnes sancti Ángeli et Archángeli, oráte pro nobis.
Omnes sancti beatórum Spirítuum órdines, oráte pro nobis.

Sancte Ioánnes Baptísta, ora pro nobis.
Sancte Ioseph, ora pro nobis.
Omnes sancti Patriárchæ et Prophétæ, oráte pro nobis.
Sancte Petre, ora pro nobis.
Sancte Paule, ora pro nobis.
Sancte Andréa, ora pro nobis.
Sancte Iacóbe, ora pro nobis.
Sancte Ioánnes, ora pro nobis.
Sancte Thoma, ora pro nobis.
Sancte Iacóbe, ora pro nobis.
Sancte Philíppe, ora pro nobis.
Sancte Bartolomǽe, ora pro nobis.
Sancte Matthǽe, ora pro nobis.
Sancte Simon, ora pro nobis.
Sancte Thaddǽe, ora pro nobis.
Sancte Matthía, ora pro nobis.
Sancte Bárnaba, ora pro nobis.
Sancte Luca, ora pro nobis.
Sancte Marce, ora pro nobis.
Omnes sancti Apóstoli et Evangelístæ, oráte pro nobis.
Omnes sancti Discípuli Dómini, oráte pro nobis.

Omnes sancti Innocéntes, oráte pro nobis.
Sancte Stéphane, ora pro nobis.
Sancte Laurénti, ora pro nobis.
Sancte Vincénti, ora pro nobis.
Sancti Fabiáne et Sebastiáne, oráte pro nobis.
Sancti Ioánnes et Paule, oráte pro nobis.
Sancti Cosma et Damiáne, oráte pro nobis.
Sancti Gervási et Protási, oráte pro nobis.
Omnes sancti Mártyres, oráte pro nobis.
Sancte Silvéster, ora pro nobis.
Sancte Gregóri, ora pro nobis.
Sancte Ambrósi, ora pro nobis.
Sancte Augustíne, ora pro nobis.
Sancte Hierónyme, ora pro nobis.
Sancte Martíne, ora pro nobis.
Sancte Nicoláe, ora pro nobis.
Omnes sancti Pontífices et Confessóres, oráte pro nobis.
Omnes sancti Doctóres, oráte pro nobis.
Sancte Antóni, ora pro nobis.
Sancte Benedícte, ora pro nobis.
Sancte Bernárde, ora pro nobis.
Sancte Domínice, ora pro nobis.
Sancte Francísce, ora pro nobis.
Omnes sancti Sacerdótes et Levítæ, oráte pro nobis.
Omnes sancti Mónachi et Eremítæ, oráte pro nobis.

Sancta María Magdaléna, ora pro nobis.
Sancta Agatha, ora pro nobis.
Sancta Lúcia, ora pro nobis.
Sancta Agnes, ora pro nobis.
Sancta Cæcília, ora pro nobis.
Sancta Catharína, ora pro nobis.
Sancta Anastásia, ora pro nobis.
Omnes sanctæ Vírgines et Víduæ, oráte pro nobis.
Omnes Sancti et Sanctæ Dei, intercédite pro nobis.

Propítius esto, parce nobis, Dómine.
Propítius esto, exáudi nos, Dómine.
Ab omni malo, líbera nos, Dómine.
Ab omni peccáto, líbera nos, Dómine.
Ab ira tua, líbera nos, Dómine.
A subitánea et improvísa morte, líbera nos, Dómine.
Ab insídiis diáboli, líbera nos, Dómine.
Ab ira et ódio et omni mala voluntáte, líbera nos, Dómine.
A spíritu fornicatiónis, líbera nos, Dómine.
A fúlgure et tempestáte, líbera nos, Dómine.
A flagéllo terræmótus, líbera nos, Dómine.
A peste, fame et bello, líbera nos, Dómine.
A morte perpétua, líbera nos, Dómine.
Per mystérium sanctæ Incarnatiónis tuæ, líbera nos, Dómine.
Per advéntum tuum, líbera nos, Dómine.
Per nativitátem tuam, líbera nos, Dómine.
Per baptísmum et sanctum ieiúnium tuum, líbera nos, Dómine.
Per crucem et passiónem tuam, líbera nos, Dómine.
Per mortem et sepultúram tuam, líbera nos, Dómine.
Per sanctam resurrectiónem tuam, líbera nos, Dómine.
Per admirábilem ascensiónem tuam, líbera nos, Dómine.
Per advéntum Spíritus Sancti Parácliti, líbera nos, Dómine.
In die iudícii, líbera nos, Dómine.

Peccatóres, te rogámus, audi nos.
Ut nobis parcas, te rogámus, audi nos.
Ut nobis indúlgeas, te rogámus, audi nos.
Ut ad veram pœniténtiam nos perdúcere dignéris, te rogámus, audi nos.
Ut Ecclésiam tuam sanctam régere et conserváre dignéris, te rogámus, audi nos.
Ut domnum Apostólicum et omnes ecclesiásticos órdines in sancta religióne conserváre dignéris, te rogámus, audi nos.
Ut inimícos sanctæ Ecclésiæ humiliáre dignéris, te rogámus, audi nos.
Ut régibus et princípibus christiánis pacem et veram concórdiam donáre dignéris, te rogámus, audi nos.
Ut cuncto pópulo christiáno pacem et unitátem largíri dignéris, te rogámus, audi nos.
Ut omnes errántes ad unitátem Ecclésiæ revocáre, et infidéles univérsos ad Evangélii lumen perdúcere dignéris, te rogámus, audi nos.
Ut nosmetípsos in tuo sancto servítio confortáre et conserváre dignéris, te rogámus, audi nos.
Ut mentes nostras ad cæléstia desidéria érigas, te rogámus, audi nos.
Ut ómnibus benefactóribus nostris sempitérna bona retríbuas, te rogámus, audi nos.
Ut ánimas nostras, fratrum, propinquórum et benefactórum nostrórum ab ætérna damnatióne erípias, te rogámus, audi nos.
Ut fructus terræ dare et conserváre dignéris, te rogámus, audi nos.
Ut ómnibus fidélibus defúnctis réquiem ætérnam donáre dignéris, te rogámus, audi nos.
Ut nos exaudíre dignéris, te rogámus, audi nos.
Fili Dei, te rogámus, audi nos.

Agnus Dei, qui tollis peccáta mundi, parce nobis, Dómine.
Agnus Dei, qui tollis peccáta mundi, exáudi nos, Dómine.
Agnus Dei, qui tollis peccáta mundi, miserére nobis.

Christe, audi nos.
Christe, exáudi nos.
Kýrie, eléison.
Christe, eléison.
Kýrie, eléison.

Pater noster, qui es in cælis, sanctificétur nomen tuum: advéniat regnum tuum: fiat volúntas tua, sicut in cælo et in terra. Panem nostrum cotidiánum da nobis hódie: et dimítte nobis débita nostra, sicut et nos dimíttimus debitóribus nostris:
V. Et ne nos indúcas in tentatiónem:
R. Sed líbera nos a malo.

!Psalmus 69 [6]
69:2 Deus, in adiutórium meum inténde: * Dómine, ad adiuvándum me festína.
69:3 Confundántur et revereántur, * qui quærunt ánimam meam.
69:4 Avertántur retrórsum, et erubéscant, * qui volunt mihi mala.
69:4 Avertántur statim erubescéntes, * qui dicunt mihi: Euge, euge.
69:5 Exsúltent et læténtur in te omnes qui quærunt te, * et dicant semper: Magnificétur Dóminus: qui díligunt salutáre tuum.
69:6 Ego vero egénus, et pauper sum: * Deus, ádiuva me.
69:6 Adiútor meus, et liberátor meus es tu: * Dómine, ne moréris.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.

V. Salvos fac servos tuos.
R. Deus meus, sperántes in te.
V. Esto nobis, Dómine, turris fortitúdinis.
R. A fácie inimíci.
V. Nihil profíciat inimícus in nobis.
R. Et fílius iniquitátis non appónat nocére nobis.
V. Dómine, non secúndum peccáta nostra fácias nobis.
R. Neque secúndum iniquitátes nostras retríbuas nobis.
V. Orémus pro Pontífice nostro N.
R. Dóminus consérvet eum, et vivíficet eum, et beátum fáciat eum in terra, et non tradat eum in ánimam inimicórum eius.
V. Orémus pro benefactóribus nostris.
R. Retribúere dignáre, Dómine, ómnibus, nobis bona faciéntibus propter nomen tuum, vitam ætérnam. Amen.
V. Orémus pro fidélibus defúnctis.
R. Réquiem ætérnam dona eis, Dómine, et lux perpétua lúceat eis.
V. Requiéscant in pace.
R. Amen.
V. Pro frátribus nostris abséntibus.
R. Salvos fac servos tuos, Deus meus, sperántes in te.
V. Mitte eis, Dómine, auxílium de sancto.
R. Et de Sion tuére eos.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
secunda Domine, exaudi omittitur

!Oratio
Orémus
Deus, cui próprium est miseréri semper et párcere: súscipe deprecatiónem nostram, ut nos, et omnes fámulos tuos, quos delictórum caténa constríngit, miserátio tuæ pietátis cleménter absólvat.
Exáudi, quǽsumus, Dómine, súpplicum preces, et confiténtium tibi parce peccátis: ut páriter nobis indulgéntiam tríbuas benígnus et pacem.
Ineffábilem nobis, Dómine, misericórdiam tuam cleménter osténde: ut simul nos et a peccátis ómnibus éxuas, et a pœnis, quas pro his merémur, erípias.
Deus, qui culpa offénderis, pœniténtia placáris: preces pópuli tui supplicántis propítius réspice; et flagélla tuæ iracúndiæ, quæ pro peccátis nostris merémur, avérte.
Omnípotens sempitérne Deus, miserére fámulo tuo Pontífici nostro N., et dírige eum secúndum tuam cleméntiam in viam salútis ætérnæ: ut, te donánte, tibi plácita cúpiat, et tota virtúte perfíciat.
Deus, a quo sancta desidéria, recta consília et iusta sunt ópera: da servis tuis illam, quam mundus dare non potest, pacem; ut et corda nostra mandátis tuis dédita, et, hóstium subláta formídine, témpora sint, tua protectióne, tranquílla.
Ure igne Sancti Spíritus renes nostros et cor nostrum, Dómine: ut tibi casto córpore serviámus, et mundo corde placeámus.
Fidélium, Deus, ómnium Cónditor et Redémptor, animábus famulórum famularúmque tuárum remissiónem cunctórum tríbue peccatórum: ut indulgéntiam, quam semper optavérunt, piis supplicatiónibus consequántur.
Actiónes nostras, quǽsumus, Dómine, aspirándo prǽveni et adiuvándo proséquere: ut cuncta nostra orátio et operátio a te semper incípiat, et per te cœpta finiátur.
Omnípotens sempitérne Deus, qui vivórum domináris simul et mortuórum, omniúmque miseréris quos tuos fide et ópere futúros esse prænóscis: te súpplices exorámus; ut, pro quibus effúndere preces decrévimus, quosque vel præsens sǽculum adhuc in carne rétinet vel futúrum iam exútos córpore suscépit, intercedéntibus ómnibus Sanctis tuis, pietátis tuæ cleméntia, ómnium delictórum suórum véniam consequántur.
Per Dóminum nostrum Iesum Christum, Fílium tuum: qui tecum vivit et regnat in unitáte Spíritus Sancti, Deus, per ómnia sǽcula sæculórum.
R. Amen.
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
V. Exáudiat nos omnípotens et miséricors Dóminus.
R. Amen.
V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.
R. Amen.
]]\gsub "\n$", ""

-- The `$flag` half of specials.pl ~338-343 (real `$version =~ /1960/`
-- branches only -- this port always targets Rubrics 1960):
--   day==25: flag unless the day is itself an Easter-octave Sunday or
--            Monday (dayofweek 0/1) -- those shift instead (below).
--   day==26: flag when the day is an Easter-octave Tuesday (dayofweek 2)
--            -- i.e. the 25th was the Easter-octave Monday.
--   day==27: flag when the day is an Easter-octave Tuesday (dayofweek 2)
--            -- i.e. the 25th was Easter Sunday itself.
-- dayofweek is 0-indexed from Sunday (matches condition.moon's own
-- `feria: dayofweek + 1` convention). dayname0 is the liturgical
-- week-name (date.getWeek's return, e.g. "Pasc0" for the whole Easter
-- octave week) -- real Perl's `$dayname[0] =~ /Pasc0/`.
occurrence.litaniaeMaioresFlag = (day, month, dayofweek, dayname0) ->
    return false unless month == 4
    pasc0 = dayname0 != nil and (dayname0\match "^Pasc0") != nil
    return not (pasc0 and dayofweek <= 1) if day == 25
    return pasc0 and dayofweek == 2 if day == 26
    return pasc0 and dayofweek == 2 if day == 27
    false

-- Ported gate: real specials.pl's Rule-based trigger (see doc comment
-- above LITANIAE_MAIORES_TEXT) -- winnerRule/commemoratioRule/
-- scripturaRule (whichever is available) containing "Laudes Litania"
-- case-insensitively -- OR the date/season `$flag` above, hora Laudes,
-- month April (our version is always 1960 rubrics, so the real
-- `$version !~ /1960/` alternative never applies -- April-only, matching
-- real gating for our target version).
occurrence.litaniaeMaioresTriggered = (hora, month, winnerRule, commemoratioRule, scripturaRule, day, dayofweek, dayname0) ->
    return false unless hora == "Laudes" and month == 4
    hasLit = (r) -> r and (r\lower!)\find("laudes litania", 1, true) != nil
    hasLit(winnerRule) or hasLit(commemoratioRule) or hasLit(scripturaRule) or occurrence.litaniaeMaioresFlag(day, month, dayofweek, dayname0)

occurrence.previewLitaniaeMaiores = -> occurrence.LITANIAE_MAIORES_TEXT

-- The Te Deum's fixed, universal Latin text -- hardcoded and verified
-- byte-for-byte identical across two independent real Perl renderings
-- (standalone/tools/epubgen2/EofficiumXhtml.pl) for unrelated dates/
-- seasons (a Pentecost-season Sunday, 19/6/1960, and Christmas Day
-- 25/12/1960), the same verification pattern already used for
-- occurrence.PRECES_FERIALES_TEXT. Includes its own inline rubric notes
-- ("Fit reverentia", "Sequens versus dicitur flexis genibus") exactly as
-- the real rendered output does.
occurrence.TE_DEUM_TEXT = [[
Te Deum laudámus: * te Dóminum confitémur.
Te ætérnum Patrem * omnis terra venerátur.
Tibi omnes Ángeli, * tibi Cæli, et univérsæ Potestátes:
Tibi Chérubim et Séraphim * incessábili voce proclámant:
Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.
Pleni sunt cæli et terra * maiestátis glóriæ tuæ.
Te gloriósus * Apostolórum chorus,
Te Prophetárum * laudábilis númerus,
Te Mártyrum candidátus * laudat exércitus.
Te per orbem terrárum * sancta confitétur Ecclésia,
Patrem * imménsæ maiestátis;
Venerándum tuum verum * et únicum Fílium;
Sanctum quoque * Paráclitum Spíritum.
Tu Rex glóriæ, * Christe.
Tu Patris * sempitérnus es Fílius.
Fit reverentia Tu, ad liberándum susceptúrus hóminem: * non horruísti Vírginis úterum.
Tu, devícto mortis acúleo, * aperuísti credéntibus regna cælórum.
Tu ad déxteram Dei sedes, * in glória Patris.
Iudex créderis * esse ventúrus.
Sequens versus dicitur flexis genibus Te ergo quǽsumus, tuis fámulis súbveni, * quos pretióso sánguine redemísti.
Ætérna fac cum Sanctis tuis * in glória numerári.
Salvum fac pópulum tuum, Dómine, * et bénedic hereditáti tuæ.
Et rege eos, * et extólle illos usque in ætérnum.
Per síngulos dies * benedícimus te.
Fit reverentia, secundum consuetudinem Et laudámus nomen tuum in sǽculum, * et in sǽculum sǽculi.
Dignáre, Dómine, die isto * sine peccáto nos custodíre.
Miserére nostri, Dómine, * miserére nostri.
Fiat misericórdia tua, Dómine, super nos, * quemádmodum sperávimus in te.
In te, Dómine, sperávi: * non confúndar in ætérnum.
]]\gsub "\n$", ""

-- Returns the real Te Deum text, or nil if `required` is false (mirrors
-- occurrence.tedeumRequired's own decision).
occurrence.previewTeDeum = (required) ->
    return nil unless required
    occurrence.TE_DEUM_TEXT

-- Ports oratio()'s "deletes added commemoratio unless in laudes and
-- vespers" step (specials/orationes.pl ~139-147): a winner's own [Oratio]
-- can embed an "!Commemoratio ..." block (e.g. Sancti/06-30's
-- "@Sancti/01-25:Commemoratio4", "!Commemoratio S. Petri Apostoli"),
-- which is prayed only at Laudes and Vespers. Everywhere else the collect
-- is truncated just before that marker and its trailing "_" separator
-- dropped; at Laudes it is truncated at "precedenti"/"sequenti" instead.
--   if (($w =~ /(?<prelude>.*?)!Commemoratio/is && $hora !~ /(laudes|vespera)/i)
--     || ($hora eq 'Laudes' && $w =~ /!Commemoratio/i
--         && $w =~ /(?<prelude>.*?)(precedenti|sequenti)/is))
--   { $w = $+{prelude}; $w =~ s/\s*_\s*//; }
stripAddedCommemoratio = (w, hora) ->
    return w unless w and w != ""
    lower_hora = (hora or "")\lower!
    isMajor = (lower_hora\find("laudes", 1, true) or lower_hora\find("vespera", 1, true)) != nil
    return w unless w\find "!Commemoratio", 1, true
    prelude = nil
    unless isMajor
        pos = w\find "!Commemoratio", 1, true
        prelude = w\sub 1, pos - 1
    else if lower_hora == "laudes"
        best = nil
        lowered = w\lower!
        for token in *{"precedenti", "sequenti"}
            pos = lowered\find token, 1, true
            best = pos if pos and (not best or pos < best)
        prelude = w\sub(1, best - 1) if best
    return w unless prelude
    (prelude\gsub "%s*_%s*", "", 1)

-- Codex n. 248 : « Ad alias Horas, sumitur oratio quae ponitur ad Laudes;
-- in feriis Quadragesimae et Passionis tamen, ad Vesperas, exstat oratio
-- propria. » Seules les féries de Carême (dès les Cendres) et de la
-- Passion gardent donc aux Vêpres leur oraison propre ([Oratio 3]) ;
-- partout ailleurs — fêtes dont l'oraison vient du Commun comprises, aux
-- Ires comme aux IIes Vêpres — on prend celle des Laudes.
isLentOrPassionFeria = (c) ->
    winner = c.winnerPath or ""
    return false unless winner\match "^Tempora"
    dow = c.dayofweek or 0
    return false if dow == 0
    dn = (c.dayname0 or "")\lower!
    if dn == ""
        -- Some callers (fixtures, previews) do not pass dayname0; the
        -- office file name itself carries the week (Quad5-4, Quadp3-5…).
        fname = winner\match "([^/]+)$"
        dn = ((fname and fname\match "^(%a+%d*)") or "")\lower!
    return false unless dn\match "^quad"
    return true if dn\match "^quad[1-6]"
    -- Quadp3 : Quinquagésime puis Carême ; l'oraison du Mercredi des
    -- Cendres (jour 3) et des jours suivants est propre aux Vêpres.
    dn == "quadp3" and dow >= 3

-- Ports oratio()'s core "find the Collect text" resolution (specials/
-- orationes.pl ~16-98) — winner's own Oratio (or OratioW on ferias in the
-- 1st week after Pentecost), the hora-numbered variant if the winner has
-- one, else the Commune's own (numbered, then bare), else the winner's
-- alternate-Vespers-slot Oratio. Stops at finding the raw Collect text.
-- Le choix de l'Heure est toutefois ramené à l'oraison des Laudes aux
-- Vêpres pour la version 1960 (Codex n. 248, isLentOrPassionFeria).
--
-- NOT ported: the Epiphany-octave-Sunday override and the pre-1962
-- Quattuor-Tempora-Vespera special case (rare seasonal overrides), the
-- papal special (Common of Supreme Pontiffs), the final
-- Tempora-defaults-to-Sunday fallback, N. name substitution (replaceNdot,
-- same gap as getProprium's), the later redundant re-check of the
-- Commune (Perl's own step 7 — dead in practice: it retests the same
-- Commune hash this function already exhausted in step 4, just in a
-- different sub-order, so it can never find anything new), and
-- everything past finding the text itself (the Kyrie/Dominus vobiscum
-- script assembly that follows in the original — hors périmètre).
--
-- c: as occurrence.getProprium's c, plus { hora, vespera, dayofweek, rank,
--    commemoratioPath } — commemoratioPath: replaceNdot's fallback name
--    source when the winner's own [Name] is empty; "" or nil is fine.
occurrence.previewOratio = (latin, c, ctx) ->
    ind = c.hora == "Vespera" and c.vespera or 2
    -- Codex n. 248 : aux Vêpres, l'oraison des Laudes, sauf férie de
    -- Carême ou de la Passion, qui garde son oraison propre.
    if c.hora == "Vespera" and ((c.version or ctx.version or "")\find("196", 1, true)) and
            not isLentOrPassionFeria c
        ind = 2

    -- "Oratio Dominica" Rule directive (specials/orationes.pl ~55-61):
    -- a ferial office with no proper collect of its own says the
    -- SUNDAY's collect of the same liturgical week instead (real
    -- Perl's own $winner{Oratio}/OratioW/OratioN reads below all read
    -- from this substituted %w, not the ferial's own file, once this
    -- directive is present) -- e.g. Tempora/Adv3-4's Rule is bare
    -- "Oratio Dominica", so its Oratio comes from Tempora/Adv3-0. The
    -- Epiphany-octave/Christmas special-case name override ("Epi1-0a"
    -- instead of the computed "$dayname0-0") is ported too; the
    -- Ember-Vespers OR-clause is NOT (gated on `$version !~
    -- /196|cist/i`, always false for this port's fixed 196x target).
    --
    -- Second trigger (orationes.pl:45-53, at the head of oratio()):
    -- before the Sunday formerly within the Epiphany octave the
    -- collect said is the Epiphany's own, as in the past; afterwards
    -- the Sunday's collect wins, which the Perl overrides by appending
    -- "Oratio Dominica" to the winner's Rule whenever the season begins
    -- with "Epi1" and that Rule reads "Infra octavam Epiphaniæ Domini"
    -- (the exact data line, e.g. Sancti/01-12.txt:15). The Perl's third
    -- term ($version =~ /1955|196/) is always true here -- the port's
    -- version is fixed to "Rubrics 1960 - 1960" -- so it is not coded.
    oratioPath = c.winnerPath
    dn = (c.dayname0 or "")\lower!
    epipOctave = (dn\find("epi1", 1, true) and (c.winnerRule or "")\lower!\find("infra octavam epiphaniæ domini", 1, true))
    if (c.winnerRule or "")\lower!\find("oratio dominica", 1, true) or epipOctave
        name = if dn\find("epi1", 1, true) or dn\find("nat", 1, true)
            "Epi1-0a"
        else
            "#{c.dayname0}-0"
        oratioPath = office.subdirname("Tempora", c.version or ctx.version) .. name

    w = nil
    if c.dayofweek > 0 and (c.rank or 0) < 5
        oratioW = occurrence.readResolvedSection latin, oratioPath, "OratioW", ctx
        w = oratioW if oratioW and oratioW != ""
    w = occurrence.readResolvedSection(latin, oratioPath, "Oratio", ctx) unless w and w != ""

    indText = occurrence.readResolvedSection latin, oratioPath, "Oratio #{ind}", ctx
    w = indText if indText and indText != ""

    if (not w or w == "") and c.communeFile and c.communeFile != ""
        base = c.communeFile\gsub "%.txt$", ""
        w = occurrence.readResolvedSection latin, base, "Oratio #{ind}", ctx
        w = occurrence.readResolvedSection(latin, base, "Oratio #{4 - ind}", ctx) unless w and w != ""
        w = occurrence.readResolvedSection(latin, base, "Oratio", ctx) unless w and w != ""

    if not w or w == ""
        i = ind
        w = if ind == 2
            occurrence.readResolvedSection latin, c.winnerPath, "Oratio 3", ctx
        else
            occurrence.readResolvedSection latin, c.winnerPath, "Oratio 2", ctx
        if not w or w == ""
            i = 4 - i
            w = occurrence.readResolvedSection latin, c.winnerPath, "Oratio #{i}", ctx

    -- oratio()'s own last resort (specials/orationes.pl ~118-124): "if
    -- tempora, default to Sunday Oratio" -- a Temporal winner with no
    -- collect anywhere in the chain takes the collect of its week's
    -- Sunday, Tempora/<dayname0>-0.txt ([Oratio], else [Oratio 2]).
    -- This is NOT the "Oratio Dominica" Rule directive handled above:
    -- it needs no directive at all and applies to every Temporal
    -- office. Without it the whole Oratio block silently vanished from
    -- the ferias of a week whose own files carry no collect -- verified
    -- against a fresh epubgen2 rendering of 2026-06-08 and 2026-06-09
    -- (Feria II/III infra Hebdomadam II post Octavam Pentecostes), where
    -- every hour prays Pent02-0's "Sancti nóminis tui, Dómine..." and
    -- this port printed no Oratio section whatsoever.
    if (not w or w == "") and (c.winnerPath or "")\find "Tempora"
        sunday = office.subdirname("Tempora", c.version or ctx.version) .. "#{c.dayname0}-0"
        w = occurrence.readResolvedSection latin, sunday, "Oratio", ctx
        w = occurrence.readResolvedSection(latin, sunday, "Oratio 2", ctx) unless w and w != ""

    w = rtrim(w) if w
    name = occurrence.previewName(latin, c.winnerPath, ctx) or occurrence.previewName(latin, c.commemoratioPath, ctx)
    w = (w and occurrence.replaceNdot(w, name)) or w
    stripAddedCommemoratio w, c.hora

-- Ports the antiphon-selection prelude of specials/psalmi.pl's psalmi()
-- (~314-405): the winner's own "Ant {hora}" (real sections: "Ant Laudes",
-- "Ant Vespera" — distinct, not aliases), with a "Ant Vespera 3" variant
-- tried first at 2nd Vespers of a Duplex — plus Commune fallback, but
-- (unlike occurrence.getProprium's other callers in this port) *only* for
-- a genuine "ex" reference, never "vide": the original gates entry into
-- this specific fallback with `$communetype =~ /ex/` before ever calling
-- getproprium(), unlike capitulum_major/hymnusmajor/oratio which pass
-- $flag=1 to getproprium() and let it decide. NOT ported: the
-- $antecapitulum override (bilingual "a capitulo" antiphon text — that
-- whole concurrence() branch is itself out of scope, see concurrence.moon),
-- the Trident-only extra fallback (dead for 1960/1962), setbuild2
-- (presentation).
--
-- c: as occurrence.getProprium's c, plus { hora, vespera }.
-- Second return value: the [Source] index of where the antiphon came
-- from (psalmi_major()'s own `$c`, fed to setcomment() -- see
-- occurrence.lastPropriumSource); nil when nothing was found, so the
-- caller keeps psalmi_major()'s own `$comment = 0` default.
occurrence.previewAnt = (latin, c, ctx) ->
    -- antetpsalm() runs postprocess_ant() on each antiphon of the block
    -- (specials/psalmi.pl:661), which in Paschaltide appends a single
    -- alleluia to any that lacks one (horas.pl ~660-676). Verified
    -- 2026-05-05 Vespera: "Domum tuam, Dómine, * decet sanctitúdo in
    -- longitúdinem diérum, allelúia." where this port stopped at
    -- "diérum." -- the whole Vespers/Lauds psalmody of Paschaltide.
    pa = (w) ->
        return w unless w and w != ""
        return w unless occurrence.alleluiaRequired ((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive))
        -- antetpsalm() splits "<antiphon>;;<psalms>" BEFORE calling
        -- postprocess_ant (specials/psalmi.pl:656-661), so the alleluia
        -- goes on the antiphon text, never after the psalm markers.
        one = (l) ->
            return l if rtrim(l) == ""
            at = l\find ";;", 1, true
            return occurrence.ensureSingleAlleluia rtrim l unless at
            "#{occurrence.ensureSingleAlleluia rtrim l\sub 1, at - 1}#{l\sub at}"
        table.concat [ one(l) for l in *(splitAll w, "\n") ], "\n"
    is_ex = c.communeType == "ex"
    commune_c = { winnerPath: c.winnerPath, communeType: c.communeType, communeFile: c.communeFile, version: c.version, followVide: false }
    -- psalmi_major(): `$c = $winner =~ /Tempora/ ? 2 : 3` for the
    -- winner's own section (equivalent to getproprium's own /Sancti/ test
    -- -- every winner path is one or the other).
    own_src = ((c.winnerPath or "")\find("Tempora", 1, true) and 2 or 3)

    if c.hora == "Vespera" and c.vespera == 3
        w = occurrence.readResolvedSection latin, c.winnerPath, "Ant Vespera 3", ctx
        return pa(w), own_src if w and w != ""
        hasPlainVespera = (occurrence.readResolvedSection latin, c.winnerPath, "Ant Vespera", ctx) != nil
        if (not hasPlainVespera) and is_ex
            w = occurrence.getProprium latin, "Ant Vespera 3", commune_c, ctx
            return pa(w), occurrence.lastPropriumSource if w and w != ""

    w = occurrence.readResolvedSection latin, c.winnerPath, "Ant #{c.hora}", ctx
    return pa(w), own_src if w and w != ""

    return nil, nil unless is_ex
    w = occurrence.getProprium latin, "Ant #{c.hora}", commune_c, ctx
    return nil, nil unless w and w != ""
    pa(w), occurrence.lastPropriumSource

-- psalmi_major()'s own setcomment() index for the "Psalmi" block
-- (specials/psalmi.pl:395-440): 0 ("ex Psalterio secundum diem") by
-- default; 1 ("ex Psalterio secundum tempora") on the privileged Advent
-- ferias 17-23 December, where the branch at ~401-432 swaps in the
-- "Day{N} Laudes3" antiphons and sets `$comment = 1` BEFORE any proper
-- antiphon lookup. A "Psalmi ex Psalterio" Rule then resets it to 0
-- (~437-439), and an antiphon actually found overwrites it with its own
-- provenance (`$c`, previewAnt's second return value, ~481-491).
-- antSrc: previewAnt's second return value (nil when nothing was found).
-- winnerRule: the winner's own [Rule] text.
occurrence.majorPsalmSourceIndex = (hora, version, month, day, dayofweek, antSrc, winnerRule) ->
    ind = 0
    if (hora == "Laudes" or (hora == "Vespera" and (version or "")\find "1963", 1, true)) and
        month == 12 and day and day > 16 and day < 24 and dayofweek != 0
        ind = 1
    if (winnerRule or "")\match "Psalmi%s+ex%s+Psalterio"
        ind = 0
    ind = antSrc if antSrc
    ind

-- Ports the "Psalmi de dominica" decision from psalmi() (specials/
-- psalmi.pl ~412-424, Monastic/Tridentine/Cistercian branches dropped —
-- dead for 1960/1962): whether today's ferial psalm cursus is replaced by
-- Sunday's — true when the winner's or Commune's own Rule calls for it
-- ("Psalmi Dominica"), UNLESS the Rule says otherwise ("Psalmi Feria") or
-- the antiphon already found (occurrence.previewAnt's result) already
-- carries its own ";;N" psalm-number marker (meaning a full custom set
-- was already found, so no substitution is needed).
--
-- firstAntiphonLine: the first "\n"-separated line of previewAnt's
-- result, or "" if it returned nil.
-- Ports the outer "Psalmi de dominica" test only (psalmi_major.pl
-- ~481-491: `$rule =~ /Psalmi Dominica/i || ($commune{Rule} && ...)`,
-- `$antiphones[0] !~ /;;\s*[0-9]+/`, `$rule !~ /Psalmi Feria/i`) --
-- NOT the further gate this port's own caller must apply on top: real
-- Perl only actually WRITES the resulting Sunday psalm numbers into
-- the final antiphon/psalm array inside an `if (@antiphones) { ... }`
-- loop immediately after this test; when no antiphon at all was found
-- (winner has none, and for a "vide"-typed Commune reference the
-- Commune-antiphon fallback doesn't run either, gated on `$communetype
-- =~ /ex/`), that loop never executes and the array is left as the
-- plain ferial cursus already assigned earlier -- EVEN THOUGH this
-- test itself returned true. Verified live via a real `epubgen2` trace
-- (a "vide C2" office, S. Irenaeus 07-03: `$commune{Rule}` does
-- contain "Psalmi Dominica", yet the real rendered Vespers uses
-- Friday's ferial psalms, not Sunday's). Callers (occurrence.moon has
-- no such caller today; plugin.moon's buildOfficePreview does) MUST
-- additionally require a real antiphon to have been found before
-- switching to the Sunday cursus -- this function's own contract
-- deliberately stays exactly the outer test, matching psalmi_dominica_
-- reference.txt's exhaustive 4388-case fixture (many of whose true
-- cases have no antiphon of their own but a genuine "ex" Commune
-- chain supplies one at the caller, outside this function's scope).
occurrence.usesDominicaPsalms = (winnerRule, communeRule, firstAntiphonLine) ->
    wr = (winnerRule or "")\lower!
    cr = (communeRule or "")\lower!
    return false unless wr\find("psalmi dominica", 1, true) or cr\find("psalmi dominica", 1, true)
    return false if wr\find("psalmi feria", 1, true)
    not (firstAntiphonLine or "")\find ";;%s*%d+"

-- Ports the core antiphon/psalm-number pairing loop of psalmi() (~469-499,
-- the "Psalm5 Vespera" rule-driven override for the last psalm and the
-- Alleluia-antiphon substitution stripped out — presentation/text
-- concerns, not psalm *selection*; NOT ported): for each position, the
-- winner's own antiphon wins if it already carries its own ";;N" psalm-
-- number marker, otherwise the Psalmi major weekday/Sunday number
-- (occurrence.psalmNumbersForDay's result, itself already picking Sunday
-- when occurrence.usesDominicaPsalms says so) applies.
--
-- antiphonLines: previewAnt's result split on "\n" (1-indexed; pass {} if
-- previewAnt found nothing). psalmNumbers: psalmNumbersForDay's result
-- (a list of { n =, v1 =, v2 = } refs, verse range optional).
--
-- Returns a list the same length as psalmNumbers, one { n =, v1 =,
-- v2 = } ref per position -- the winner's own override (if any) keeps
-- its own verse range (via parsePsalmRef on its full ";;N(a-b)"
-- marker), not just its bare number.
occurrence.pairAntiphonsWithPsalmNumbers = (antiphonLines, psalmNumbers) ->
    result = {}
    for i, ref in ipairs psalmNumbers
        line = antiphonLines[i] or ""
        marker = line\match ";;%s*(%d+%(.-%))"
        marker or= line\match ";;%s*(%d+)"
        table.insert result, (marker and parsePsalmRef marker) or ref
    result

-- Ports the Psalm5 override check of specials/psalmi.pl (~475-499): the
-- 5th (last) psalm at Vespers can be swapped by an explicit "Psalm5
-- Vespera=N" / "Psalm5 Vespera3=N" directive in the winner's own Rule
-- text — a "no Psalm5" directive disables the check entirely. At 2nd
-- Vespers (vespera==3), "Vespera3" is tried first, falling back to plain
-- "Vespera" if absent — real corpus files (e.g. Commune/C1.txt) set both,
-- distinct, for exactly this reason.
--
-- Ported: the Commune-Rule fallback (specials/psalmi.pl ~487-490,
-- `$commune{Rule} =~ ... && $c eq 4`). `$c eq 4` corresponds exactly to
-- this port's own `antSource == 4` (antiphons sourced from Commune), never
-- 2 (Tempora) or 3 (Sancti/Proprium) — confirmed against THREE real
-- cases, not just the original two-sided pair: 2026-09-03/09-02/01-18/
-- 01-19 Vespera (S. Pius X/S. Melanius, winner "ex C4") DOES take the
-- Commune's own "Psalm5 Vespera=116"/"Vespera3=131"; but BOTH
-- 2026-05-17 Vespera (Tempora/Pasc6-0, "vide Tempora/Pasc5-4") AND
-- 2026-10-14 Vespera (Sancti/10-14, "vide C2b" -- a genuine Commune/
-- Cxx.txt path, disproving an earlier attempt at this gate that keyed
-- on the communeFile's path shape instead of antiphon source) do NOT take
-- their respective Commune/Tempora file's own Psalm5 directive at all
-- -- real epubgen2 uses the ordinary weekday/Sunday cursus in both
-- (Psalm 113 and 131 respectively), never the "vide"-referenced file's
-- own override (116/115). Gating on antSource==4 directly (real
-- Perl's own actual distinction, already computed by
-- occurrence.previewAnt) fixes all three cases at once, unlike
-- gating on the communeFile's path shape.
--
-- NOT ported: the antecapitulum "VesperaAnte" branch ("Vespera a
-- capitulo de sequenti" — a rare concurrence() text state this port
-- doesn't build).
--
-- antSource: occurrence.previewAnt's own result (2 for Tempora, 3 for
-- Sancti/Proprium, or 4 when Commune provides the antiphons).
--
-- Returns the override psalm number, or nil if none applies.
occurrence.decidePsalm5Override = (winnerRule, vespera, communeRule, antSource) ->
    rule = (winnerRule or "")\lower!
    return nil if rule\find("no psalm5", 1, true)
    crule = (antSource == 4) and (communeRule or "")\lower! or ""
    if vespera == 3
        n = rule\match "psalm5%s+vespera3%s*=%s*(%d+)"
        n = crule\match "psalm5%s+vespera3%s*=%s*(%d+)" unless n
        return tonumber(n) if n
    n = rule\match "psalm5%s+vespera%s*=%s*(%d+)"
    n = crule\match "psalm5%s+vespera%s*=%s*(%d+)" unless n
    tonumber(n)

-- Ports alleluia_required() (horas.pl ~672-675, `$votive` always dead
-- for us — office votif is out of scope, see the design doc) plus the
-- live-for-1960 guards of psalmi.pl's Alleluia-antiphon condition
-- (~507-511): whether the day's antiphons get replaced by the plain
-- "Alleluia, * alleluia, alleluia." formula instead of their own text.
--
-- NOT ported: the "commune == C10" exception (an own-antiphon winner
-- still gets the Alleluia swap when its Commune type is specifically
-- C10 — a narrow edge case) and the dead-for-us Trident/Monastic
-- guards (our version string matches neither).
occurrence.decideAlleluiaSubstitution = (weekname, hasOwnAntiphon, communeType) ->
    return false unless (weekname or "")\lower!\find("pasc", 1, true)
    return false if communeType == "ex"
    not hasOwnAntiphon

-- Ports the psalmi.pl Alleluia-antiphon substitution itself (psalmi.pl
-- ~513-522, the Roman 1960 path — Monastic's/Tridentine's 5-line
-- variants are dead for us, and the Cistercian branch never applies
-- either): the first antiphon's text is replaced by `formula` (its own
-- ";;N" psalm-number marker kept verbatim), and EVERY later position is
-- blanked to just its own marker — `$psalmi[1]`, `$psalmi[2]`,
-- `$psalmi[3]` and `$psalmi[-1]` all get `s/.*(?=;;)//` (so for the
-- 5-psalm Vespera/Laudes cursus that includes the 5th/last one too,
-- unlike this port's earlier 2-4-only blanking which wrongly left a
-- real per-psalm antiphon framing the last psalm — verified against
-- real psalmi.pl and epubgen2 output).
occurrence.applyAlleluiaSubstitution = (antiphonLines, formula) ->
    out = {}
    for i, line in ipairs antiphonLines
        marker = line\match ";;.*$"
        if i == 1
            table.insert out, (marker and (formula .. marker) or formula)
        else
            table.insert out, marker or ""
    out

-- Ports alleluia_ant()'s Latin text (LanguageTextTools.pm ~90-96):
-- "Allelúja, * allelúja, allelúja." — built from the real Psalterium
-- "Alleluia" prayer text rather than hardcoded, so a translation/typo
-- fix upstream is picked up automatically.
occurrence.previewAlleluiaAntiphon = (latin, ctx) ->
    raw = occurrence.readResolvedSection latin, "Psalterium/Common/Prayers", "Alleluia", ctx
    u = (raw and raw\match "^v%.%s*(.-)%.") or "Allelúja"
    l = u\lower!
    "#{u}, * #{l}, #{l}."

-- Ports replaceNdot()'s common case (specials.pl ~771-797): a
-- multi-martyr Commune's generic "N. et N." placeholder, replaced by
-- the winner's real names — real corpus example, Sancti/09-19 (SS.
-- Ianuarius and companions) via Commune/C3a-1's Oratio. Returns `text`
-- unchanged if it carries no "N." placeholder, or if `name` is empty.
--
-- NOT ported: the Ant=/Oratio=-prefixed multi-line Name variant
-- selection (columnsel's language-pair switch, and the `$s =~ /^[OÓ]/`
-- antiphon-context special case) — correction of an earlier claim here
-- ("no real corpus case found"): 16 real files DO carry a multi-line
-- [Name] with an "Ant=" variant (e.g. Sancti/04-04.txt: "Isidórum" then
-- "Ant=Isidóre"), so the gap is real, just not reachable through this
-- port's only wired caller (previewOratio) — grepping the whole corpus
-- for a literal "Oratio=" line (the one that would actually change this
-- function's own output) found zero matches, so previewName's plain
-- "first line" read is provably correct for every real Oratio use, even
-- on those 16 files; only a future antiphon-context caller would need
-- the Ant= branch. The commemoratio-Name fallback (winner's own [Name]
-- empty, fall back to the commemoration's) IS wired, in previewOratio's
-- caller below.
occurrence.replaceNdot = (text, name) ->
    return text unless text and name and name != ""
    s1 = text\find "N%."
    return text unless s1
    s2 = text\find "N%.", s1 + 2
    return text unless s2
    text\sub(1, s1 - 1) .. name .. text\sub(s2 + 2)

-- Reads a file's plain [Name] section (its first line only — see
-- replaceNdot's doc comment for what's not handled).
occurrence.previewName = (latin, path, ctx) ->
    return nil unless path and path != ""
    raw = occurrence.readResolvedSection latin, path, "Name", ctx
    return nil unless raw and raw != ""
    raw\match "^[^\n]*"

-- Ports ensure_single_alleluia() (DivinumOfficium/LanguageTextTools.pm
-- ~58-67), Latin-only: appends ", alleluia." unless `text` already ends
-- (allowing one trailing punctuation char and whitespace) in one of the
-- four spellings the real regex accepts (`alleluia('Latin')` itself
-- returns unaccented "Alleluia", plus the source's own hardcoded
-- Latin-only alternative spelling regex `allel[uú][ij]a` covering the
-- three accented/j-spelling combinations) -- verified against the real
-- ensure_single_alleluia() across 7 cases (no-alleluia text, already-
-- unpunctuated alleluia, empty text, already-accented-with-period,
-- parenthesised, and the append case with/without existing trailing
-- punctuation).
ALLELUIA_SPELLINGS = { "alleluia", "allelúia", "alleluja", "allelúja" }

-- Whether a line already ends on the doubled alleluia form -- the guard
-- of ensure_double_alleluia(), `/<alleluia>[,.] <alleluia>\p{P}?\s*$/i`.
endsWithDoubleAlleluia = (text) ->
    return false unless text and text != ""
    tail = ((text\gsub "%s+$", "")\gsub "%p$", "")\lower!
    for a in *ALLELUIA_SPELLINGS
        for b in *ALLELUIA_SPELLINGS
            for sep in *{ ", ", ". " }
                suffix = "#{a}#{sep}#{b}"
                return true if #tail >= #suffix and tail\sub(-#suffix) == suffix
    false

endsWithAlleluia = (core) ->
    lc = core\lower!
    for spelling in *ALLELUIA_SPELLINGS
        return true if #lc >= #spelling and lc\sub(-#spelling) == spelling
    false

-- Ports get_absolutio_et_benedictiones()'s "9/12 lectiones" branch
-- (specmatins.pl ~427-467), for one nocturn (1, 2 or 3) of the 9-lesson
-- Matins office (occurrence.matinsNineLessonsPath). Nocturns 1 and 2 are
-- trivial (the plain "Nocturn N" text, no special-casing in real Perl).
-- Nocturn 3 mirrors the "3 lectiones" cujus/evangelica logic
-- (occurrence.decideNocturn3Benedictions) but is a DISTINCT branch with
-- its own ordering: a `winner=~/12-25/` file swaps in the whole
-- "Nocturn 3 12-25" text (Evangelica lectio) instead of "Nocturn 3", and
-- -- only when NOT 12-25 -- B1 is unconditionally replaced by Evangelica
-- (`$winner =~ /Sancti|Quad5-5/` doesn't gate this, only the cujus
-- sub-case), and B<rpn> (our target's `$rpn` is always 2, since
-- `12 lectio` is monastic-only and dead here) is replaced by Evangelica9
-- when `lectio(9)` itself starts with a Gospel incipit
-- (`!Matt|Marc|Luc|Joannes`) -- ported as the caller-supplied
-- `lectio9IsGospel` boolean rather than calling occurrence.previewLectio
-- from here, to keep this a pure decision function like its 3-lesson
-- sibling.
-- `rule` is passed through to occurrence.cujusQ for its own "Quorum
-- Festum" check.
occurrence.decideNineLessonBenedictions = (num, rankText, winnerPath, communeFile, lectio9IsGospel, rule) ->
    return { branch: "plain", nocturn: num } if num != 3

    wp = (winnerPath or "")\lower!
    is1225 = wp\find("12-25", 1, true) != nil
    cujusIdx = nil
    if not is1225 and (wp\find("sancti", 1, true) or wp\find("quad5-5", 1, true))
        rt = (rankText or "")\lower!
        cf = (communeFile or "")\lower!
        isSs = rt\match("%f[%a]ss?%.") != nil or rt\find("sanctorum", 1, true)
        isBmv = cf\find("c11", 1, true) or cf\find("08-15", 1, true) or cf\find("09-08", 1, true) or cf\find("12-08", 1, true)
        if isSs or isBmv
            cujusIdx = 4 + occurrence.cujusQ(rule, communeFile, rankText)

    branch: "n3", is1225: is1225, cujusIdx: cujusIdx, applyEva: not is1225, applyEv9: (not is1225) and lectio9IsGospel

-- Reads and assembles the { absolutio, benedictions: {B1,B2,B3} } text
-- for one nocturn of the 9-lesson office, from occurrence.
-- decideNineLessonBenedictions' decision. Same plain-corpus-prose
-- `Psalterium/Benedictions.txt` as occurrence.previewNocturn3Benedictions
-- (no script macros, verified by inspection there).
-- c: { rankText, winnerPath, communeFile, rule, lectio9IsGospel }.
occurrence.previewNineLessonBenedictions = (latin, num, c, ctx) ->
    lines = (key) ->
        text = occurrence.readResolvedSection latin, "Psalterium/Benedictions", key, ctx
        return {} unless text and text != ""
        splitAll (rtrim text), "\n"

    abs = lines "Absolutiones"
    decision = occurrence.decideNineLessonBenedictions num, c.rankText, c.winnerPath, c.communeFile, c.lectio9IsGospel, c.rule

    ben = if decision.branch == "plain"
        lines "Nocturn #{decision.nocturn}"
    elseif decision.is1225
        lines "Nocturn 3 12-25"
    else
        n3 = lines "Nocturn 3"
        return nil unless #n3 >= 3
        out = { n3[1], n3[2], n3[3] }
        out[2] = n3[decision.cujusIdx] or n3[2] if decision.cujusIdx
        if decision.applyEva
            eva = lines "Evangelica"
            out[1] = eva[1] or out[1]
        if decision.applyEv9
            ev9 = lines "Evangelica9"
            out[3] = ev9[1] or out[3]
        out

    return nil unless ben and #ben > 0
    absIdx = if decision.branch == "plain" then decision.nocturn else 3
    absolutio: abs[absIdx], benedictions: ben

occurrence.ensureSingleAlleluia = (text) ->
    return text unless text and text != ""
    core = ((text\gsub "%s+$", "")\gsub "%)$", "")\gsub "%p$", ""
    return text if endsWithAlleluia core
    stripped = (text\gsub "%s+$", "")\gsub "%p$", ""
    "#{stripped}, allelúja."

-- Ports Benedicamus_Domino() (horasscripts.pl:160-183) and its
-- Septuagesima_vesp() gate (horas.pl:216-221): at Lauds and Vespers,
-- during the Paschal octave ("Pasc0") or at the last Vespers before
-- Septuagesima, the dismissal doubles its alleluia --
--   return $text =~ s/\.\s*\n/", " . lc(prayer('Alleluia Duplex')) . "\n"/egr;
-- i.e. EVERY line's final period becomes ", allelúja, allelúja.", giving
-- "℣. Benedicámus Dómino, allelúia, allelúia. / ℟. Deo grátias,
-- allelúia, allelúia." (Prayers.txt's own [Benedicamus Domino1], which
-- the GABC branch takes wholesale). Verified 2026-04-05 Laudes (Easter
-- Sunday) and 2026-01-31 Vespera (first Vespers of Septuagesima); this
-- port printed the plain form on 28 pages.
--
-- Septuagesima_vesp() has TWO branches, not one: besides the first
-- Vespers case (`vespera == 1 && dayname[0] =~ /Quadp1/`, handled by
-- `dayname0`/`winnerIsTomorrow`), it also fires at second Vespers when
-- Septuagesima is only COMMEMORATED (`vespera == 3 && cwinner =~
-- /Quadp1-0/`). Live Perl trace on 2008-01-19 Vespera (S. Melanii, I
-- class, commemoratio Tempora/Quadp1-0, vespera=3): dayofweek=6,
-- dayname[0]=Epi1, cwinner=Tempora/Quadp1-0.txt. The port's own
-- effective_weekname stays "Epi1" there (the winner is today's saint,
-- not tomorrow's Sunday), so the old one-branch check missed it.
-- `commemoratio` and `vespera` are optional; callers that have them
-- (the Vespers builder) must pass them.
occurrence.benedicamusAlleluia = (text, dayname0, dayofweek, hora, duplexText, commemoratio, vespera) ->
    return text unless text and text != ""
    return text unless hora == "Laudes" or hora == "Vespera"
    dn = (dayname0 or "")\lower!
    cn = (commemoratio or "")\lower!
    septuagesima_vesp = dayofweek == 6 and hora == "Vespera" and (dn\find("quadp1", 1, true) or (tonumber(vespera) == 3 and cn\find("quadp1-0", 1, true)))
    return text unless dn\find("pasc0", 1, true) or septuagesima_vesp
    duplex = (duplexText or "Allelúja, allelúja.")\gsub "%s+$", ""
    duplex = duplex\lower!
    out = [ (l\match("%.$") and "#{l\sub 1, -2}, #{duplex}" or l) for l in *(splitAll (rtrim text), "\n") ]
    table.concat out, "\n"

-- Ports postprocess_vr() (horas.pl ~678-692): in Paschaltide a versicle
-- and its response each gain a single alleluia.
--
--   my ($versicle, $response) = split(/(?=^\s*R\/?\.)/m, $$vr);
--   ensure_single_alleluia(\$versicle, $lang);
--   ensure_single_alleluia(\$response, $lang);
--
-- Called by getantvers() on every "Versum" item (specials.pl ~610-612),
-- by gethymn() on the major hours' own versicle (specials/hymni.pl:30)
-- and by the commemoration builder (specials/orationes.pl:804, 1065).
-- Note the split is on the FIRST "R." line only: each half keeps its own
-- line breaks, and the alleluia lands at the very end of the half (the
-- substitution is anchored on \s*$ without /m).
occurrence.postprocessVr = (text, dayname0, votive) ->
    return text unless text and text != ""
    return text unless occurrence.alleluiaRequired dayname0, votive
    lines = splitAll text, "\n"
    cut = nil
    for i = 1, #lines
        if lines[i]\match "^%s*R/?%."
            cut = i
            break
    return occurrence.ensureSingleAlleluia rtrim text unless cut and cut > 1
    versicle = table.concat [lines[i] for i = 1, cut - 1], "\n"
    response = table.concat [lines[i] for i = cut, #lines], "\n"
    "#{occurrence.ensureSingleAlleluia rtrim versicle}\n#{occurrence.ensureSingleAlleluia rtrim response}"

-- Ports ensure_double_alleluia() (DivinumOfficium/LanguageTextTools.pm
-- ~103-118):
--
--   if ($$text_ref !~ /$alleluia_regexp[,.] $alleluia_regexp\p{P}?\s*$/i) {
--     $$text_ref =~ s/\s*\*\s*(.)/ \l$1/;
--     $$text_ref =~ s/\p{P}?\s*$/', * ' . alleluia($lang) . ', ' . lc(alleluia($lang) . '.')/e;
--   }
--
-- i.e. the asterisk MOVES: "R.br. In manus tuas, Domine, * Commendo
-- spiritum meum." becomes "R.br. In manus tuas, Domine, commendo
-- spiritum meum, * Alleluja, alleluja." -- note the lowercased
-- "commendo", Perl's `\l`. Both substitutions are un-anchored and
-- non-global, so each fires once.
occurrence.ensureDoubleAlleluia = (text) ->
    return text unless text and text != ""
    -- The guard of the original, `/<alleluia>[,.] <alleluia>\p{P}?\s*$/i`:
    -- the text already ends on the doubled form, so nothing is added.
    return text if endsWithDoubleAlleluia text
    out = text\gsub "%s*%*%s*(.)", ((first) -> " #{first\lower!}"), 1
    out = out\gsub "%s+$", ""
    out = out\gsub "%p$", ""
    "#{out}, * Allelúja, allelúja."

-- Ports postprocess_short_resp() (horas.pl ~697-726), the Paschaltide
-- rework of a short responsory:
--
--   if (alleluia_required(...) || ($rule =~ /Responsory Breve cum Alleluja/
--                                  && $hora =~ /Tertia|Sexta|Nona/)) {
--     for (@$capit) {
--       if (/^R\.br\./ ... (/^R\./ && ++$rlines >= 3)) {
--         if ((/^V\./ .. /^R\./) && /^R\./) { $_ = 'R. ' . prayer('Alleluia Duplex'); }
--         elsif (/^R\./) { ensure_double_alleluia(\$_); }
--       } elsif (/^[VR]\./ && $rule !~ /Responsory Breve cum Alleluja/) {
--         ensure_single_alleluia(\$_);
--       }
--     }
--   }
--
-- Two Perl subtleties the port has to reproduce exactly:
--  * "..." (three dots) does NOT test its end condition on the line that
--    opened the range, so the opening "R.br." line does not count toward
--    $rlines and IS itself reworked;
--  * the closing line -- the one that brings $rlines to 3 -- is still
--    inside the range, so it too is reworked.
-- Walked through on Compline's own [Responsory Completorium]
-- (Psalterium/Special/Minor Special.txt:807-815): R.br. and the 2nd R.
-- get the double alleluia, the R. reached from a V. becomes the bare
-- "Alleluia Duplex" prayer, "&Gloria1" is skipped (it matches neither
-- ^V. nor ^R. -- hence the deliberate call BEFORE the doxology is
-- expanded), the final R. gets the double alleluia, and the V./R. pair
-- that follows the responsory gets a single one.
occurrence.postprocessShortResp = (latin, ctx, text, rule, hora, dayname0, votive) ->
    return text unless text and text != ""
    r = rule or ""
    cumAlleluja = r\find("Responsory Breve cum Alleluja", 1, true) != nil
    active = occurrence.alleluiaRequired(dayname0, votive) or
        (cumAlleluja and (hora == "Tertia" or hora == "Sexta" or hora == "Nona"))
    return text unless active

    duplex = occurrence.prayer(latin, ctx, "Alleluia Duplex") or "Allelúja, allelúja."
    duplex = (splitAll rtrim(duplex), "\n")[1] or duplex

    out = {}
    inRange, closed, rlines, vr = false, false, 0, false
    for line in (text\gsub "&Gloria1?", "&Gloria1")\gmatch "([^\n]*)\n?"
        -- The doxology line is still the bare "&Gloria"/"&Gloria1"
        -- marker when real Perl runs this, so it matches neither ^V. nor
        -- ^R. and leaves the V..R flip-flop untouched. This port may
        -- reach here with it already expanded (the Commune's own
        -- "Responsory Breve <hora>" comes back through getProprium with
        -- its "$"/"&" references resolved), so an expanded doxology is
        -- recognised and treated the same way -- otherwise its "℣."
        -- opened the flip-flop and the responsory's closing repeat was
        -- replaced by "Allelúia, allelúia." (2026-04-13/14, ~60 pages).
        isDoxology = (line\find("&Gloria", 1, true) != nil) or
            (line\match("^V%.%s*Glória Patri") != nil) or
            (line\match("^V%.%s*Réquiem ætérnam") != nil)
        isR = (not isDoxology) and line\match("^R%.") != nil
        isV = (not isDoxology) and line\match("^V%.") != nil
        here = false
        if inRange
            here = true
            if isR
                rlines += 1
                inRange = false if rlines >= 3
        elseif not closed and line\match "^R%.br%."
            inRange, here = true, true
        closed = true unless inRange

        if here
            -- The V..R flip-flop of the original, evaluated only for the
            -- lines inside the R.br. range.
            vrHere = false
            if vr
                vrHere = true
                vr = false if isR
            elseif isV
                vr, vrHere = true, true
            if vrHere and isR
                line = "R. #{duplex}"
            elseif isR
                line = occurrence.ensureDoubleAlleluia line
        elseif (isV or isR) and not cumAlleluja
            line = occurrence.ensureSingleAlleluia line
        table.insert out, line
    table.remove out if #out > 0 and out[#out] == ""
    table.concat out, "\n"

-- Ports process_inline_alleluias() (DivinumOfficium/LanguageTextTools.pm
-- ~55-72), applied by webdia.pl:681 to the WHOLE rendered text of every
-- page (`process_inline_alleluias(\$text, $lang, $dayname[0] =~ /Pasc/)`)
-- and again by specmatins.pl:1367 to the lessons:
--
--   $paschalf ? s/\(($alleluia_regexp.*?)\)/ $1 /isg     # unbracket
--             : s/\($alleluia_regexp.*?\)//isg           # drop entirely
--
-- The raw data carries the seasonal alleluia parenthesised -- e.g.
-- Sancti/03-25.txt:19, "Missus est * Gabriel Angelus ad Mariam Virginem
-- desponsatam Joseph. (Alleluja.);;109". Outside Paschaltide the whole
-- group disappears; inside it, only the brackets do. This port did
-- neither, printing "(Alleluia.)" on 110 pages of the year (e.g.
-- 2026-03-24 Vespera).
--
-- NOTE the gate is Perl's bare `$dayname[0] =~ /Pasc/`, NOT
-- occurrence.alleluiaRequired: the latter also excludes the C9/C12
-- votive offices, which this substitution does not.
occurrence.processInlineAlleluias = (text, paschal) ->
    return text unless text and text != ""
    out = text
    for spelling in *ALLELUIA_SPELLINGS
        -- Lua patterns have no case-insensitivity and no alternation, so
        -- each spelling is matched through a per-character class built
        -- from its own upper/lower forms; "%(" .. cls .. "[^%)]-%)" is
        -- the non-greedy `\(alleluia.*?\)` of the original.
        -- Only single-byte ASCII letters get a case class; a multi-byte
        -- character (the "u" of "allel\u{fa}ia") is matched literally --
        -- string.upper is byte-wise and would corrupt it, and the data
        -- never capitalises mid-word anyway.
        cls = table.concat [ (#c == 1 and c\match("%a")) and "[#{c\upper!}#{c}]" or c for c in spelling\gmatch "[%z\1-\127\194-\244][\128-\191]*" ]
        pattern = "%(#{cls}[^%)]-%)"
        out = if paschal
            out\gsub pattern, (m) -> " #{m\sub 2, -2} "
        else
            out\gsub pattern, ""
    -- Perl's replacement leaves a space on each side; collapse the runs
    -- it creates rather than leaking double spaces into the output.
    out = out\gsub "[ \t]+", " "
    out\gsub " +\n", "\n"

-- Ports suppress_alleluia() (DivinumOfficium/LanguageTextTools.pm
-- ~38-49), the non-GABC branch:
--
--   $$text_ref =~ s/[,.]?\s*$alleluia_regexp//ig;
--
-- and its single call site, webdia.pl:684, which runs it over the whole
-- rendered page right after process_inline_alleluias():
--
--   suppress_alleluia(\$text, $lang =~ /gabc/i)
--     if ($dayname[0] =~ /Quadp|Quad[1-5]|Quad6-[0-5]/i
--         && ($missa || !Septuagesima_vesp()));
--
-- i.e. from Septuagesima to Wednesday in Holy Week inclusive, every
-- alleluia is struck out along with the comma or period before it. The
-- data carries plenty of them in the text itself -- Commune/C1.txt:139,
-- "Exaltabúntur * córnua justi, allelúja.;;74" -- so without this the
-- port printed "Exaltabúntur * córnua iusti, allelúia." where the
-- reference has "Exaltabúntur * córnua iusti." (62 pages of the year,
-- e.g. 2026-02-24 Matutinum).
--
-- Septuagesima_vesp() (horas.pl ~216-221) is the one exception: first
-- Vespers of Septuagesima Sunday, the last office at which Alleluia is
-- still said. occurrence.previewAlleluiaVersicle already carries the
-- same narrow test; it is repeated here rather than shared, because
-- that one works off the versicle's own weekname argument.
occurrence.suppressAlleluiaRequired = (dayname0, dayofweek, hora) ->
    dn = (dayname0 or "")\lower!
    inSeason = dn\find("quadp", 1, true) or dn\match("^quad[1-5]") or dn\match("^quad6%-[0-5]")
    return false unless inSeason
    septuagesima_vesp = dayofweek == 6 and ((hora or "")\lower!\find("vespera", 1, true) != nil) and dn\find("quadp1", 1, true)
    not septuagesima_vesp

occurrence.suppressAlleluia = (text) ->
    return text unless text and text != ""
    out = text
    for spelling in *ALLELUIA_SPELLINGS
        -- Same per-byte case class as occurrence.processInlineAlleluias:
        -- Lua patterns have neither case-insensitivity nor alternation.
        cls = table.concat [ (#c == 1 and c\match("%a")) and "[#{c\upper!}#{c}]" or c for c in spelling\gmatch "[%z\1-\127\194-\244][\128-\191]*" ]
        out = out\gsub "[,%.]?%s*#{cls}", ""
    out

-- Ports alleluia_required() (horas.pl ~672-676): whether Paschaltide
-- alleluias should be appended at all (occurrence.matinsLectioResponsory
-- Alleluia's own caller-side gate) -- Paschaltide (`dayname0` matching
-- "Pasc") and not the Officium parvum B.M.V./Defunctorum votive offices
-- (C9/C12, dead here in practice since this port never sets a votive
-- office, but ported literally to stay faithful).
occurrence.alleluiaRequired = (dayname0, votive) ->
    dn = (dayname0 or "")\lower!
    v = (votive or "")\lower!
    (dn\find "pasc") != nil and not (v\find("c9", 1, true) or v\find("c12", 1, true))

-- Ports matins_lectio_responsory_alleluia() (specmatins.pl ~544-554):
-- normalizes "~" separators to plain spaces, then ensures a single
-- alleluia at the end of the 2nd, 4th and last lines of a responsory
-- (Perl's 0-indexed resp[1]/resp[3]/resp[-1] -- 1-indexed here as
-- lines[2]/lines[4]/lines[#lines]).
occurrence.matinsLectioResponsoryAlleluia = (text) ->
    normalized = (text or "")\gsub "%s*~%s*", " "
    lines = [line for line in (normalized .. "\n")\gmatch "([^\n]*)\n"]
    lines[2] = occurrence.ensureSingleAlleluia lines[2] if lines[2]
    lines[4] = occurrence.ensureSingleAlleluia lines[4] if lines[4]
    lines[#lines] = occurrence.ensureSingleAlleluia lines[#lines] if #lines > 0
    table.concat lines, "\n"

-- Ports responsory_gloria() (specmatins.pl ~1311-1338): adds or strips a
-- "&Gloria1" marker on a Matins responsory depending on its position
-- among the nocturn's readings. `teDeumAfterNext`: the caller's own
-- occurrence.tedeumRequired(num + 1, ...) result (kept as a plain
-- parameter rather than computed here, since tedeumRequired needs the
-- full day context this function otherwise has no reason to take).
-- Verified against the real responsory_gloria() across 11 real-shaped
-- cases (both "fires"/"doesn't fire" paths of every disjunct, including
-- forcing tedeum_required(num+1) true/false via real rank/duplex/
-- dayofweek/winner combinations rather than trusting an unset-globals
-- default -- an initial probe pass left `$rank`/`$duplex` etc. unset and
-- got a misleadingly-true tedeum_required(3), caught and redone with
-- explicit values before trusting the result).
insertGloriaAfterR = (text) ->
    nlPos = nil
    for i = #text, 1, -1
        if text\sub(i, i) == "\n"
            nlPos = i
            break
    beforeLast = nlPos and text\sub(1, nlPos) or ""
    lastLine = nlPos and text\sub(nlPos + 1) or text
    rPos = lastLine\find "R%."
    return text unless rPos
    captured = lastLine\sub rPos
    beforeLast .. lastLine\sub(1, rPos - 1) .. captured .. "\n&Gloria1\n" .. captured

removeFromGloriaOnward = (text) ->
    p = text\find "&Gloria"
    return text unless p and p > 1
    text\sub(1, p - 2)

occurrence.responsoryGloria = (lectioText, num, version, winnerPath, rule, teDeumAfterNext) ->
    w = (lectioText or "")\gsub "&Gloria1?", "&Gloria1"
    wp = (winnerPath or "")\lower!
    rl = (rule or "")\lower!

    return w if (num == 1 and (wp\find("adv1%-0") or wp\find("pasc0%-0"))) or rl\find("requiem gloria", 1, true)

    rpn = rl\find("12 lectio", 1, true) and 4 or 3
    v = (version or "")\lower!
    isMonasticOrOP = v\match("^monastic") != nil or v\match("^praedicatorum") != nil
    fires = (num % rpn == 0) or ((not isMonasticOrOP) and num % rpn == rpn - 1 and teDeumAfterNext)

    if fires
        return w if w\lower!\find "&gloria"
        trimmed = (w\gsub "[%s_]*$", "")
        insertGloriaAfterR trimmed
    else
        removeFromGloriaOnward w

-- Ports the `$scriptura = $tname` assignment's own guard (horascommon.pl
-- ~552, `$rank < 7 && $trank[0]`) as a standalone predicate, decoupled
-- from decideDay's `sanctoraloffice` gate above so it can be unit-tested
-- on its own. `tname`: the day's own Temporal file path (or nil).
occurrence.decideScripturaPath = (rank, tname) ->
    return nil unless tname and tname != ""
    return nil unless (rank or 0) < 7
    tname

-- Ports lectio()'s "happy path" only (specmatins.pl ~569-1199, the
-- largest and densest function in the file): an ordinary ferial 3-lesson
-- office whose winning file (or Commune, via occurrence.getProprium's
-- existing "ex" fallback) carries its own "Lectio<n>" section directly —
-- covers `num` 1-3 (or their num-7/num-4 Sunday-Homily/Sanctoral-Legend
-- divergence, via occurrence.decideLectioNum). Verified against the real
-- lectio()-prelude divergence logic directly (7 cases, see
-- occurrence.decideLectioNum's fixture in the spec).
--
-- NOT ported (each a distinct, separately-gated branch inside the real
-- lectio(), left for a future turn): the 9/12-lesson dispatch (`$num`
-- beyond 1-3, `$nocturn` > 1); the Nat/Epi-octave `Lectio1 (Oct|Temp)Nat`
-- and `Lectio1 tempora` special-file substitutions; the `scriptura1960`
-- rule substitution (and its own contract_scripture(2) merge, which is
-- NOT the same merge as the "look for commune" branch's — occurrence.
-- contractScripture is ready to use for either once wired, but this
-- function does not call it, since the plain "own file already has
-- Lectio<n>" happy path never reaches either real Perl branch that
-- would); `initiarule()`'s "Str$ver$year" initia-table substitution
-- (unported); `StJamesRule()` (unported); the C12 (Officium parvum
-- B.M.V.) special renumbering; the "look for commune" ex-Commune
-- fallback beyond occurrence.getProprium's own (simpler) "ex" chain; the
-- "fill with Scriptura for 1st nocturn" fallback (a wholly different
-- data source, %scriptura, not modeled by this port at all yet); and
-- responsory_gloria()'s own call (occurrence.responsoryGloria exists and
-- is ready to compose with this, but isn't called from here — presentation
-- wiring, left to the caller).
--
-- c: as occurrence.getProprium's c, plus { rank, winnerRule, votive,
--    scripturaPath } -- scripturaPath: decideDay's own field (nil unless
--    the winner is Sanctoral and occurrence.decideScripturaPath allows
--    it), tried as a fallback source when the winner's own file (and its
--    Commune, via getProprium's "ex" chain) has no "LectioN" at all --
--    NOT the same as the real lectio()'s much narrower "look for
--    commune... else Scriptura for 1st nocturn" condition (which also
--    checks the saint's Rule tags and the scriptura file's own content),
--    so treat this fallback as lower-confidence than the rest of this
--    function -- see occurrence.decideScripturaPath's doc comment.
-- Reads a fixed prayer by its data-section name from
-- Psalterium/Common/Prayers.txt (the "$Name" sigil target of the real
-- engine's prayer(), e.g. "Pater noster", "Ave Maria", "Credo",
-- "Deus in adjutorium", "Oremus", "Per Dominum", "Adjutorium nostrum",
-- "benedictio Prima2", "Confiteor", ...). Returns the section text (rtrim'd)
-- or nil.
-- Resolves "$Marker" script references within a fixed-prayer text (from
-- Psalterium/Common/Prayers.txt, used by e.g. [$Pretiosa], [$Conclmart],
-- [$benedictio Prima]). These mirror the engine's `$name` directives: each
-- line starting with "$" names another [Section] whose already-"@:"-resolved
-- content is substituted in place, iterated (the referenced section may
-- itself contain further "$" markers, e.g. [Pretiosa] -> $Amen) up to a
-- depth ceiling. Names may contain spaces ("$Deus in adjutorium iij",
-- "$benedictio Prima2"), so a full line from "$" onward is the lookup key.
-- Ports replaceNdot() (specials.pl ~781-812): substitutes a saint's real
-- name for the literal "N." placeholder left in a shared/Commune Oratio
-- text (e.g. Commune/C2.txt's "...beáti N. Mártyris tui..."), reading the
-- name from the winning (or commemorated) file's own [Name] section.
--
-- NOT ported: the "Ant=""/"Oratio=""/"Invit=" multi-form [Name] sections
-- (real files with several grammatical cases for different contexts, e.g.
-- a Doctor's vocative "O Doctor optime" antiphon or a widow's genitive
-- invitatory) -- confirmed absent from the 1960-rubric target corpus's own
-- ordinary Commune/Sancti [Name] sections, which are always a single plain
-- name line; only that plain-name case is ported. `$s =~ s/N\. .*? N\./
-- $name[0]/` (the "N. ... N." double-placeholder case, e.g. two co-martyrs
-- "SS. N. et N.") IS ported, since it needs no extra data beyond the same
-- single name.
--
-- name: the file's own [Name] section text (already read by the caller),
-- or nil/"" -- returns s unchanged if there's no "N." to replace or no name
-- to substitute, exactly like the real function's own early-return guards.
-- replaceNdot() (specials.pl ~781-820) picks the DECLENSION of the name
-- from the [Name] section's own tagged lines before substituting:
--
--   if ($s =~ /^[OÓ],?\s|O Doctor optime/ && $name =~ /Ant\=/) {
--     @name = grep(/Ant\=/, @name);          # Doctor antiphon: vocative
--   } elsif ($s =~ /^L..*N\.\./ && $name =~ /Invit\=/) {
--     @name = grep(/Invit\=/, @name);        # Viduae invitatory: genitive
--   } else {
--     @name = grep(/Oratio\=/, @name) unless $name !~ /Oratio\=/;
--   }
--   $name[0] =~ s/^.*?\=//;
--
-- e.g. Sancti/01-14.txt's [Name] is "Hilárium" with an "Ant=Hilári"
-- line beneath: the Magnificat antiphon "O Doctor óptime, ... beáte N."
-- takes the vocative "Hilári", every other text the accusative
-- "Hilárium". This port always took the first line and printed
-- "beáte Hilárium".
occurrence.replaceNdot = (s, name) ->
    return s unless s and s\find "N%."
    return s unless name and name != ""
    lines = [rtrim l for l in *(splitAll name, "\n") when rtrim(l) != ""]
    tagged = (tag) -> [l for l in *lines when l\find "#{tag}=", 1, true]
    has = (tag) -> #tagged(tag) > 0
    picked = if (s\match("^[OÓ],?%s") or s\find("O Doctor optime", 1, true)) and has "Ant"
        tagged "Ant"
    elseif s\match("^L..-N%.%.") and has "Invit"
        tagged "Invit"
    elseif has "Oratio"
        tagged "Oratio"
    else
        lines
    name0 = picked[1] or ""
    name0 = name0\gsub "^.-=", ""
    return s if name0 == ""
    s = s\gsub "N%. .-N%.", name0, 1
    s\gsub "N%.", name0

-- Ports Dominus_vobiscum() / Dominus_vobiscum2() (horasscripts.pl ~85-95)
-- from the single [Dominus] section of Psalterium/Common/Prayers.txt.
-- ctx.in_communi (rubricæ generales 1960, nn. 178 c et 247) picks lines 1-2
-- ("V. Dóminus vobíscum. / R. Et cum spíritu tuo."); otherwise `said` picks
-- line 5 (the "secunda «Domine, exaudi» omittitur" rubric) and false picks
-- lines 3-4 ("V. Dómine, exáudi oratiónem meam. / R. Et clamor meus...").
occurrence.dominusVobiscum = (latin, ctx, said) ->
    dominus = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Dominus", ctx) or ""
    dlines = [l for l in dominus\gmatch "[^\n]+"]
    chosen = if ctx and ctx.in_communi
        { dlines[1], dlines[2] }
    elseif said
        { dlines[5] }
    else
        { dlines[3], dlines[4] }
    picked = [l for l in *chosen when l and l != ""]
    table.concat picked, "\n"

occurrence.resolveDollarMarkers = (latin, ctx, text, depth) ->
    return text if depth >= MAX_INCLUSION_DEPTH
    changed = false
    out = {}
    for line in (text or "")\gmatch "([^\n]*)\n?"
        resolved = nil
        -- Real resolve_refs() (horas.pl ~120-121) strips EVERY "."
        -- character from a "#"/"$"/"&"-led line before resolving it
        -- (`$line =~ s/\.//g`) -- e.g. "$Per Dominum." (a trailing
        -- period some real data carries, e.g. Tempora/Quadp1-0's own
        -- [Oratio]) must resolve as "Per Dominum", not fail to match
        -- "[Per Dominum]" because of the stray period.
        name = line\match "^%s*%$(%S.*%S)%s*$"
        name = (name\gsub "%.", "") if name
        if name
            if name == "Domine exaudi" and ctx and ctx.in_communi
                resolved = occurrence.dominusVobiscum latin, ctx, false
            else
                resolved = occurrence.readResolvedSection latin, "Psalterium/Common/Prayers", name, ctx
            if resolved and resolved != ""
                resolved = occurrence.resolveDollarMarkers latin, ctx, resolved, depth + 1
                for rl in resolved\gmatch "([^\n]*)\n?"
                    table.insert out, rl
                changed = true
            else
                table.insert out, line
        else
            table.insert out, line
    text = table.concat(out, "\n")
    if changed
        text = occurrence.resolveDollarMarkers latin, ctx, text, depth + 1
    text

-- Ports specials.pl's "Capitulum Versum 2" directive gate (~57-80),
-- INCLUDING its hora qualifiers, which the callers used to ignore:
--
--   if ($item =~ /Capitulum/ && $rule =~ /Capitulum Versum 2(.*);?$/im) {
--     my $cv2hora = $1;
--     next if $cv2hora =~ /nisi ad Laudes/i && $hora eq 'Laudes';
--     unless (($cv2hora =~ /ad Laudes tantum/i     && $hora ne 'Laudes')
--          || ($cv2hora =~ /ad Laudes et Vesperas/i && $hora !~ /^(?:Laudes|Vespera)$/))
--     { ...replace the Capitulum block with the winner's [Versum 2]... }
--
-- `$cv2hora` is the REST OF THE SAME RULE LINE (/m, no /s), so the
-- qualifier is read from that one line only -- hence the line-scoped
-- match here. Roman-rite data uses exactly three shapes:
--   * bare "Capitulum Versum 2;"          -> Tempora/Pasc0-0..6, every hora
--   * "... ad Laudes tantum"              -> Tempora/Quad6-4/5/6, Laudes only
--   * "... ad Laudes et Vesperas"         -> Sancti/11-02, Commune/C9
-- ("nisi ad Laudes" exists only in TemporaOP/, a rite this port does not
-- render; its real branch additionally `next`s past the whole Capitulum
-- item -- skipping even the "Omit" fallback -- which is now modelled
-- here as the `mute` return value.)
--
-- Returns two booleans: (applies, mute).
--   applies=true  -> emit Versum 2 replacement text ("Versus (In loco Capituli)")
--   applies=false, mute=true  -> "nisi ad Laudes" at Laudes: real Perl does
--     `next` past the whole Capitulum item, skipping even the "Omit"
--     fallback. Nothing is emitted -- not even the heading.
--   applies=false, mute=false -> the caller falls through to the generic
--     "Omit" gate (specials.pl ~85-105), which sets $skipflag=1 then
--     setcomment(), emitting the title alone as
--     "Capitulum Hymnus Versus{omittitur}" -- e.g. Triduum Vespers
--     ("Capitulum Versum 2 ad Laudes tantum").
--
-- Completorium is excluded by real Perl too ("there the Chapter is
-- omitted, as the verse appears later and is handled separately"): the
-- replacement text is not emitted, so (false, false) is returned. NOTE
-- that at Completorium the Capitulum block is still SKIPPED (real Perl
-- sets $skipflag and `next`s), which is a different answer from the one
-- this predicate gives -- so buildCompletoriumPreview keeps its own,
-- separate bare-directive test rather than calling this.
occurrence.capitulumVersum2Applies = (rule, hora) ->
    h = (hora or "")
    return false, false if h == "Completorium"
    for line in (rule or "")\gmatch "[^\n]+"
        l = line\lower!
        idx = l\find "capitulum versum 2", 1, true
        continue unless idx
        tail = l\sub idx + #"capitulum versum 2"
        return false, true if tail\find("nisi ad laudes", 1, true) and h == "Laudes"
        return false, false if tail\find("ad laudes tantum", 1, true) and h != "Laudes"
        return false, false if tail\find("ad laudes et vesperas", 1, true) and not (h == "Laudes" or h == "Vespera")
        return true, false
    false, false

-- Ports specials.pl's per-item "Omit" gate (~83-94): whether the
-- winner's own Rule says to omit a named component (Hymnus, Preces,
-- Suffragium, Commemoratio...) -- a loose "Omit ... <item>" substring
-- match on the SAME Rule line (real rule text is one directive per
-- line, e.g. "Omit Hymnus Preces Suffragium Commemoratio;"), matching
-- the real regex's own laxness (/Omit.*? $ite/i). The "Capitulum Versum
-- 2" precedence exception is not handled here but at the call sites,
-- which test occurrence.capitulumVersum2Applies FIRST and only fall
-- back to this gate when it says no -- the same order as real Perl.
--
-- The "ad Matutinum" hora-scoping IS ported (real condition:
-- `$rule !~ /Omit ad Matutinum/ || $hora eq 'Matutinum'`): a Rule line
-- like "Omit ad Matutinum Incipit Invitatorium Hymnus" only omits those
-- items at Matutinum, never at any other hora -- verified against real
-- epubgen2 Sancti/01-06.txt (In Epiphania Domini, I. classis, carries
-- exactly that Rule line): 2026-01-06 Completorium shows the full
-- "Te lucis ante terminum..." hymn, never "Hymnus omittitur".
occurrence.ruleOmits = (rule, item, hora) ->
    item_lower = item\lower!
    hora_lower = (hora or "")\lower!
    for line in (rule or "")\gmatch "[^\n]+"
        l = line\lower!
        idx = l\find "omit", 1, true
        continue unless idx
        continue unless l\find item_lower, idx, true
        continue if l\find("ad matutinum", 1, true) and hora_lower != "matutinum"
        return true
    false

occurrence.prayer = (latin, ctx, name) ->
    text = if name == "Domine exaudi" and ctx and ctx.in_communi
        occurrence.dominusVobiscum latin, ctx, false
    else
        occurrence.readResolvedSection latin, "Psalterium/Common/Prayers", name, ctx
    if text and text != ""
        text = occurrence.resolveDollarMarkers latin, ctx, text, 0
    if text and text != "" and ctx and ctx.in_communi
        text = text\gsub "Jube, Dómine, benedícere", "Jube, domne, benedícere"
        text = text\gsub "Iube, Dómine, benedícere", "Iube, domne, benedícere"
    (text and text != "" and rtrim(text)) or nil

-- Ports rubric() (DivinumOfficium/LanguageTextTools.pm ~172-181), the
-- sibling of prayer() this port was missing: divinum-officium keeps
-- THREE distinct fixed-text tables -- %_prayers (Psalterium/Common/
-- Prayers.txt), %_rubrics (Psalterium/Common/Rubricae.txt) and %_preces
-- -- and webdia.pl ~1114 routes a "$rubrica <name>" line to this one,
-- not to prayer(). Like the real function, an absent section yields the
-- name itself rather than nothing.
--
-- Concretely: Ordinarium/Completorium.txt line 8 is
-- "(rubrica 196) $rubrica examen", and Rubricae.txt's own [examen]
-- holds "/:Examen conscientiae vel «Pater Noster» totum secreto.:/".
-- Looked up in Prayers.txt (as this port did) it resolved to nothing,
-- and the line was missing from 361 of the year's 365 Complines.
occurrence.rubric = (latin, ctx, name) ->
    text = occurrence.readResolvedSection latin, "Psalterium/Common/Rubricae", name, ctx
    if text and text != ""
        text = occurrence.resolveDollarMarkers latin, ctx, text, 0
    (text and text != "" and rtrim(text)) or name

-- Ports get_link_name()'s "&Alleluia" -> "&Laus tibi" seasonal redirect
-- (horas.pl ~429-434): during "Quad" (Septuagesima through Lent, by
-- dayname0's substring, the same test used elsewhere in this port for
-- penitential-season checks, e.g. decidePreces), the fixed "Alleluia"
-- incipit versicle is replaced by "Laus tibi, Dómine, Rex ætérnæ
-- glóriæ." instead -- EXCEPT first Vespers of Septuagesima Sunday
-- itself (Saturday, hora Vespera, dayname0 "Quadp1" -- the last office
-- at which Alleluia is still said), ported from Septuagesima_vesp()'s
-- narrow exception. occurrence.prayer's own "Alleluia" section already
-- carries both fixed lines (Psalterium/Common/Prayers.txt: "v.
-- Allelúja." then "v. Laus tibi, Dómine, Rex ætérnæ glóriæ." -- the
-- same text real Perl's separate "Laus tibi" Translate.txt entry
-- carries, just with the "v." label kept here rather than added by a
-- later rendering stage), so this just picks the right one of its two
-- lines rather than reading a second file/hash.
--
-- Septuagesima_vesp() (horas.pl:216-221) is NOT a bare "Saturday + Quadp1"
-- test: its first branch requires FIRST Vespers (`vespera == 1`), its
-- second requires second Vespers with Septuagesima only COMMEMORATED
-- (`vespera == 3 && cwinner =~ /Quadp1-0/`). The first branch is the
-- Saturday before Septuagesima Sunday (2092-01-26, I Vespers: Alleluia
-- still said); the second is II Vespers of a feast with that Sunday
-- merely commemorated. A Saturday INSIDE Septuagesima time (2092-02-02,
-- Purification, vespera=3, no cwinner -- live Perl trace: dayofweek=6
-- hora=Vespera vespera=3 dayname0=Quadp1 cwinner=) satisfies neither and
-- says "Laus tibi": in 2092 Easter falls on 30 March, so Septuagesima
-- begins at the I Vespers of 27 January (Saturday 26 evening), where
-- Alleluia is still said; it is omitted from the Compline that follows
-- (Codex n. 73, n. 195). The old broad test picked
-- "v. Allelúja.", which the seasonal suppression then reduced to a bare
-- "v.". Like
-- benedicamusAlleluia, callers that know the hour's concurrence must
-- pass `commemoratio` (Perl's $cwinner) and $vespera via ctx.
occurrence.previewAlleluiaVersicle = (latin, ctx, weekname, commemoratio) ->
    text = occurrence.prayer latin, ctx, "Alleluia"
    return text unless text and text != ""
    lines = [l for l in text\gmatch "[^\n]+"]
    return text unless #lines >= 2
    dn = (weekname or "")\lower!
    cn = (commemoratio or "")\lower!
    vespera = tonumber(ctx.vespera) or 0
    septuagesima_vesp = ctx.dayofweek == 6 and ((ctx.hora or "")\lower!\find("vespera", 1, true) != nil) and ((vespera == 1 and dn\find("quadp1", 1, true)) or (vespera == 3 and cn\find("quadp1-0", 1, true)))
    if dn\find("quad", 1, true) and not septuagesima_vesp
        lines[2]
    else
        lines[1]

-- Renders one psalm (with optional verse range) for a minor hour,
-- sharing occurrence.previewPsalm's own heading format via the shared
-- occurrence.psalmHeading foundry ("!Psalmus N(v1-v2) [cnt]" title line,
-- canticle "Title * Source" handling, running "[N]" counter), verse
-- lines, then the full "Gloria" doxology. When a verse range is given
-- (e.g. 118(33-48)), only those verses of Psalm N are kept.
-- antline (optional): as occurrence.previewPsalm's -- the antiphon of the
-- immediately preceding "Ant. ..." line, which is what places the "‡"
-- dagger on the first verse (only the first psalm of a minor hour has
-- one).
occurrence.previewMinorHourPsalmN = (latin, ctx, psnum, v1, v2, v1suf, v2suf, antline) ->
    file = "Psalterium/Psalmorum/Psalm#{psnum}"
    lines = latin\read "#{file}.txt"
    return "" if #lines == 0

    -- v1suf/v2suf: optional half-verse letter on a boundary verse, same
    -- convention as occurrence.previewPsalm (see parsePsalmRef's doc
    -- comment) -- required so a split like Psalm 144's 8-13a/13b-21
    -- doesn't duplicate the whole verse 13 on both sides.
    v1suf = v1suf or ""
    v2suf = v2suf or ""
    heading = psalmHeading lines, psnum, v1, v2, v1suf, v2suf
    selected = {}
    in_range = not v1
    for line in *lines
        num, suf = line\match "^%d+:(%d+)([a-z]?)"
        verse_start = tonumber(num) or 0
        suf = suf or ""
        if v1 and not in_range and (verse_start > v1 or (verse_start == v1 and suf >= v1suf))
            in_range = true
        if v1 and in_range and (verse_start > v2 or (verse_start == v2 and v2suf != "" and suf > v2suf))
            break
        if in_range
            table.insert selected, line
    applyAntCross selected, antline, psnum
    parts = [formatVerseLine line for line in *selected]

    output = { heading }
    for p in *parts
        table.insert output, p
    -- Same Triduum/Requiem Gloria handling as previewPsalm (Matins/Laudes/
    -- Vespers) -- previously always appended the plain Gloria unconditionally,
    -- never omitting/substituting it for the minor hours (Prima/Tertia/
    -- Sexta/Nona) during the Sacred Triduum or Office of the Dead.
    -- psalm()'s own `unless ($psnum == 210 || $nogloria)`
    -- (horasscripts.pl ~264): Psalm 210 is the Canticum Trium Puerorum
    -- (Benedicite, Dan 3:57-88,56), whose own two closing verses
    -- ("Benedicámus Patrem… laudémus et superexaltémus eum in sǽcula")
    -- take the place of the doxology -- no Gloria Patri at all. This
    -- port appended one anyway, on every Sunday and feast Lauds that
    -- sings it (110 hours of the 2026 corpus).
    if psnum == 210
        return table.concat output, "\n"

    if occurrence.triduumGloriaOmitted (ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)
        table.insert output, "Gloria omittitur"
    elseif ctx and ctx.requiemGloria
        req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
        table.insert(output, req) if req != ""
    else
        gloria = occurrence.prayer latin, ctx, "Gloria"
        table.insert output, gloria if gloria and gloria != ""
    table.concat output, "\n"

-- Returns the minor-hour weekday-row key for a given dayofweek
-- (0=Sunday..6=Saturday): "Dominica", "Feria II".."Sabbato".
minorHourDayKey = (dayofweek) ->
    keys = { "Dominica", "Feria II", "Feria III", "Feria IV", "Feria V", "Feria VI", "Sabbato" }
    keys[(dayofweek or 0) + 1] or "Dominica"

-- Parses the minor-hour weekday-row antiphon/psalm list out of the raw
-- "Psalmi minor" section text for one hour ("Completorium", "Tertia",
-- "Sexta", "Nona", "Prima"). Rows look like:
--   Dominica = Allelúja, * confitémini Dómino ...
--   117,118(1-16),118(17-32),...
-- The `[NN]` psalm-tone markers trailing Prima rows (e.g. ",...,[46]") are
-- stripped. Returns { antiphon = string, psalms = { {n=,v1=,v2=}, ... } }
-- for the requested dayofweek (0=Sunday..6=Saturday), or nil.
occurrence.minorHourRow = (latin, ctx, hour, dayofweek) ->
    text = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi minor", hour, ctx
    key = {
        { "Dominica" }, { "Feria II" }, { "Feria III" }, { "Feria IV" }
        { "Feria V" }, { "Feria VI" }, { "Sabbato" }
    }
    daykey = key[(dayofweek or 0) + 1]
    return nil unless daykey
    -- find the "DayKey =" line
    lines = [l for l in (text or "")\gmatch "[^\n]+"]
    idx = nil
    for i, l in ipairs lines
        trimmed = l\gsub "^%s+", ""
        if trimmed\sub(1, #daykey[1]) == daykey[1] and trimmed\find("=", #daykey[1] + 1, true)
            idx = i
            break
    return nil unless idx
    antiphon = (lines[idx]\gsub "^%s*" .. daykey[1] .. "%s*=%s*", "")\gsub "%s*$", ""
    psalms = {}
    nextline = lines[idx + 1]
    if nextline
        for tok in (nextline\gsub "%s", "")\gmatch "[^,]+"
            ref = parsePsalmRef tok
            table.insert psalms, ref if ref
    { :antiphon, :psalms }

-- The gettempora('Psalmi minor') port (horascommon.pl ~1990-1997): the
-- seasonal section name used to swap the minor-hour psalm-antiphon. For
-- this caller the Asc/Pent results are forced back to "Pasch", and Quadp
-- (Quattuor Temporum) weekdays are excluded from "Quad": any Paschaltide
-- weekname therefore collapses to "Pasch".
gettemporaPsalmiMinor = (dayname0, dayofweek, winnerName) ->
    dn = (dayname0 or "")\lower!
    return "" if dn == ""
    return "Adv" if dn\match "^adv"
    return "Quad5" if dn\match "^quad[56]"
    return "Quad" if dn\match("^quad") and not dn\match "^quadp"
    return "Pasch" if dn\match "^pasc"
    ""

-- Ports the psalmody portion of loadspecial()'s "[Special <Hora>]"
-- override (specials.pl ~22-37: `if (!$special && exists($w{"Special
-- $hora$i"})) { return loadspecial($w{"Special $hora$i"}); }` -- an
-- early return in specials() that bypasses the whole ordinarium/
-- psalmi_minor() pipeline for this hour entirely when the winner
-- carries its own "[Special Hora]" section). Only the "&psalm(N)"/
-- "&psalm(N,a,b)" macro calls are extracted and rendered (via
-- occurrence.previewPsalm, verse range included); "&special('Name',
-- lang)" calls (Incipit/Oratio/Conclusio boilerplate) are NOT ported
-- here -- this port already builds those separately with their own
-- fixed data at each hour's own call site. Returns nil if the winner
-- has no such section, or none of its lines carry a real "&psalm(...)"
-- call (so the caller falls through to the ordinary generic cursus).
-- Ports loadspecial() IN FULL (specials.pl ~758-766) for Completorium
-- specifically: `if (!$special && exists($w{"Special Completorium"}))
-- { return loadspecial($w{"Special Completorium"}); }` -- unlike the
-- other hours (Laudes/Vespera/minor), a `[Special Completorium]` section
-- (Sacred Triduum, Office of the Dead) is NOT just a psalmody override:
-- loadspecial() itself is nearly a no-op (`split "\n"` of the already-
-- setupstring()-resolved text -- conditionals/inclusions/monthday merge
-- all already applied by readResolvedSection below), and that resolved
-- text becomes the ENTIRE hour's body, replacing the whole ordinary
-- Completorium assembly outright (Incipit/Confiteor through Conclusio),
-- not just its psalms.
--
-- Verified against the real data (Tempora/Quad6-4.txt's own "[Special
-- Completorium]", Sancti/11-02.txt's own): a small, closed vocabulary of
-- script markers actually appears in the corpus's own Completorium-
-- singulare sections specifically (not the general Ordinarium-script
-- language port elsewhere doesn't interpret): "$Name" (fixed-prayer
-- macro, occurrence.prayer), "&psalm(N[,a,b])" (already ported,
-- occurrence.previewPsalm), "&special('Name', lang)" (horasscripts.pl
-- ~289-306: a closed, simple case here -- `exists($w{$name})` is always
-- true for the two real calls found, "Oratio mortuorum1"/"Conclusio" on
-- Sancti/11-02.txt -- ported as a plain readResolvedSection on the SAME
-- winner file), leading "v. " (a real versicle, capitalized "V." here
-- like elsewhere in this port), leading "!" (a stage-direction rubric
-- note -- "secreto", "aliquantulum altius", "Et sub silentio
-- concluditur." -- dropped: no real visual equivalent ported elsewhere
-- either), leading "#" (a section-title marker internal to the real
-- script engine -- dropped, this port supplies its own Completorium
-- heading at the call site instead), and plain literal prose lines
-- (Confiteor's own text, kept as-is).
--
-- NOT a general interpreter for the WHOLE Ordinarium-script language
-- (rubric-conditional line blocks are already resolved away by
-- readResolvedSection's own setupstring()/processConditionalLines pass
-- before this function ever sees the text, so those never need handling
-- here directly) -- scoped to the markers this port's own corpus target
-- actually exercises in a "[Special Completorium]" section, verified
-- against both real cases in the corpus (Triduum, Office of the Dead).
--
-- Returns nil if the winner has no such section (ordinary Completorium
-- days fall through to the normal assembly untouched).
-- Generalized to any hora (previewSpecialCompletorium below is now a thin
-- wrapper): the same "[Special <Hora>]" early-return mechanism also
-- covers Prima/Tertia/Sexta/Nona for the Office of the Dead (Sancti/
-- 11-02.txt's own "[Special Prima]" etc.) -- verified against real
-- epubgen2 output for all four. Vespera has no such section in that file
-- (its own gap, if any, lies elsewhere -- not this mechanism).
--
-- Martyrologium quirk: "[Special Prima]" calls `&special('#Martyrologium',
-- 'Latin')` — real epubgen2 renders the day's actual Martyrology entry
-- there, but always AFTER the literal V./R./Oremus text that follows it
-- in the raw script (verified against 2026-11-02 Prima: the real render
-- order is psalms -> "V. In memória.../Orémus. Deus véniæ largítor.../R.
-- Amen." -> Martyrology -- not the raw top-to-bottom script order). This
-- port defers the Martyrology block the same way: buffered separately,
-- appended at the very end rather than inline where the macro appears.
-- `martyrCtx`: {day, month, year} to compute it (nil if the caller has no
-- Martyrology of its own to offer, e.g. Tertia/Sexta/Nona/Completorium).
-- Dominus_vobiscum2() ScriptFunc (horasscripts.pl ~91-95, "* officium
-- defunctorum"): forces $precesferiales, so adjust_refs() (horas.pl
-- ~288-296) resolves the marker through [Dominus] with `said = true`:
-- the bare rubric "/:secunda «Domine, exaudi» omittitur:/" a solo, and
-- lines 1-2 ("V. Dóminus vobíscum. / R. Et cum spíritu tuo.") in communi.
secundaDomineExaudi = (latin, ctx) ->
    occurrence.dominusVobiscum latin, ctx, true

occurrence.previewSpecialHora = (latin, ctx, winnerPath, hora, martyrCtx) ->
    return nil unless winnerPath and winnerPath != ""
    text = occurrence.readResolvedSection latin, winnerPath, "Special #{hora}", ctx
    return nil unless text and text != ""
    -- Gloria() ScriptFunc (horasscripts.pl ~45-50): "&Gloria" resolves to
    -- the Requiem doxology ("V. Réquiem ætérnam... R. Et lux perpétua...")
    -- when the winner's own Rule carries "Requiem gloria" (e.g. Commune
    -- C9/Office of the Dead), else the ordinary Gloria Patri -- verified
    -- against Sancti/11-02.txt's own [Rule] ("Requiem gloria" present).
    -- triduum_gloria_omitted() (the Triduum's own Gloria-suppression
    -- branch) isn't ported: the Triduum's own "[Special Completorium]"
    -- (Tempora/Quad6-4.txt) carries no bare "&Gloria" call at all, so
    -- this branch is unreachable for that case.
    winner_rule = occurrence.readResolvedSection(latin, winnerPath, "Rule", ctx) or ""
    gloria_key = winner_rule\lower!\find("requiem gloria", 1, true) and "Requiem" or "Gloria"
    -- Same Requiem/Gloria choice reaches each &psalm(...) call's own
    -- closing doxology too (previewPsalm's ctx.requiemGloria), not just
    -- standalone "&Gloria" lines -- verified against 2026-11-02 Prima:
    -- each of the 3 psalms closes "V. Réquiem ætérnam...R. Et lux
    -- perpétua...", not Gloria Patri.
    psctx = ctx
    if gloria_key == "Requiem"
        psctx = { requiemGloria: true }
        psctx[k] = v for k, v in pairs ctx

    out = {}
    processLines = (body) ->
        for raw in body\gmatch "[^\n]+"
            line = rtrim raw
            continue if line == ""
            if line == "&special('#Martyrologium', 'Latin')"
                if martyrCtx
                    mok, mtext = pcall occurrence.previewPrimaMartyrologium, latin, ctx, martyrCtx.day, martyrCtx.month, martyrCtx.year, winner_rule
                    -- Inserted at its real position in the source (right
                    -- after the psalms/Oratio mortuorum2, before the V./R.
                    -- + Oremus + "Conclusio specialis" that follow it in
                    -- e.g. Sancti/11-02.txt's own [Special Prima]) -- a
                    -- prior version of this port deferred it to the very
                    -- end instead, wrongly reordering that trailing content
                    -- ahead of the Martyrologium (verified against real
                    -- epubgen2 2026-11-02 Prima: Martyrologium comes first).
                    -- setcomment($label, 'Martyrologium', 0) (specials.pl:292)
                    -- ajoute « {anticipatur} » au titre, ici comme dans
                    -- l'autre chemin d'assemblage : ce libellé était écrit en
                    -- dur, d'où l'absence du commentaire au 2026-11-02 Prime,
                    -- seule date qui emprunte ce chemin.
                    table.insert out, "\n\n[#{occurrence.setcomment latin, ctx, "Martyrologium", "Martyrologium", 0}]\n#{mtext}" if mok and mtext and mtext != ""
                continue
            -- A bare "#Name" line (not "&special('#Name', ...)", handled
            -- above) is a title marker, not a comment: real epubgen2
            -- renders it as its own heading before the rest of that
            -- block's content (e.g. `[Oratio mortuorum2]`'s own body
            -- starts with a literal "#Oratio" line -- verified against
            -- 2026-11-02 Prima's real "Oratio" heading immediately
            -- preceding the "A porta ínferi..." text). Emitted the same
            -- way as the deferred Martyrology heading: a blank-line-
            -- separated "[Title]" fragment, so htmlizeOffice's own
            -- blank-line block-splitting picks it up as a new heading.
            hashname = line\match "^#(.+)$"
            if hashname
                table.insert out, "\n\n[#{hashname}]"
                continue
            if line\sub(1, 1) == "!"
                -- The section's own internal "!Special <Hora>" title
                -- marker (always the first line, see the doc comment
                -- above) has no real visual equivalent -- dropped, as
                -- before. Every OTHER "!"-prefixed line is a real stage-
                -- direction rubric note ("secreto", "aliquantulum
                -- altius", "Et sub silentio concluditur.") that real
                -- epubgen2 DOES render, wrapped in `<span class="ri">`
                -- (verified 2026-04-02/03 Completorium: all three appear
                -- literally in the reference HTML, in that exact
                -- wrapper). Passed through as a bare "!"-prefixed line so
                -- plugin.moon's htmlizeLine (which already wraps any
                -- "!<rest>" line in `<span class="ri">`) renders it the
                -- same way.
                table.insert out, line unless line\match "^!Special %a+$"
                continue
            dollar = line\match "^%$(.+)$"
            if dollar
                resolved = occurrence.prayer latin, ctx, dollar
                if resolved and resolved != ""
                    -- occurrence.prayer only resolves "$" macros, not "&"
                    -- ones -- Prayers.txt's own "[A porta inferi]" ends
                    -- with a literal "&Dominus_vobiscum2" line (see the
                    -- drop rule below for why it's correctly a no-op
                    -- here); strip any such leftover rather than leak it.
                    resolved = (resolved\gsub "&Dominus_vobiscum%d?%s*$", secundaDomineExaudi(latin, ctx))
                    table.insert out, resolved if resolved != ""
                continue
            n, a, b = line\match "&psalm%((%d+)%s*,%s*(%d+)%s*,%s*(%d+)%)"
            if n
                ps_ok, ps_text = pcall occurrence.previewPsalm, latin, tonumber(n), psctx, tonumber(a), tonumber(b)
                table.insert out, ps_text if ps_ok and ps_text and ps_text != ""
                continue
            n2 = line\match "&psalm%((%d+)%)"
            if n2
                ps_ok, ps_text = pcall occurrence.previewPsalm, latin, tonumber(n2), psctx
                table.insert out, ps_text if ps_ok and ps_text and ps_text != ""
                continue
            special_name = line\match "&special%('([^']+)'"
            if special_name
                sp_text = occurrence.readResolvedSection latin, winnerPath, special_name, ctx
                processLines sp_text if sp_text and sp_text != ""
                continue
            -- A LOWERCASE "v." in the data is not a versicle marker but
            -- the drop-cap convention (gethymn()'s own `$hymn =~
            -- s/^(?:v\.\s*)?(\p{Lu})/v. $1/`, specials/hymni.pl:56): real
            -- epubgen2 renders Tempora/Quad6-4.txt:230's "v. Christus
            -- factus est pro nobis obédiens usque ad mortem." as
            -- `<span class="a">C</span>hristus factus est...`, with no
            -- "℣." at all. Promoting it to an uppercase "V." printed a
            -- versicle marker the reference never shows (2026-04-02/03/04
            -- Completorium, on both "Christus factus est" and "Vísita,
            -- quǽsumus, Dómine").
            v_rest = line\match "^v%.%s*(.+)$"
            if v_rest
                table.insert out, v_rest
                continue
            if line == "&Gloria" or line == "&Gloria1"
                resolved = occurrence.prayer latin, ctx, gloria_key
                table.insert out, resolved if resolved and resolved != ""
                continue
            -- Dominus_vobiscum2() ScriptFunc (horasscripts.pl ~91-95, "*
            -- officium defunctorum"): forces $precesferiales, so
            -- Dominus_vobiscum() picks [Dominus]'s own 5th line -- a bare
            -- rubric annotation ("/:secunda «Domine, exaudi»
            -- omittitur:/"): the "V. Dómine, exáudi oratiónem meam."/"R.
            -- Et clamor meus ad te véniat." pair was already said earlier
            -- in this same Office (via "$A porta inferi"'s own [Dominus]
            -- lines), so only that rubric annotation is rendered here --
            -- verified against real epubgen2 2026-11-02 Prima/Laudes/
            -- Vespera, which all show "secunda Domine, exaudi omittitur"
            -- exactly there; this port used to drop the line entirely.
            if line\match "^&Dominus_vobiscum%d?$"
                sec = secundaDomineExaudi latin, ctx
                table.insert out, sec if sec != ""
                continue
            table.insert out, line
    processLines text
    (#out > 0 and table.concat(out, "\n")) or nil

-- Thin wrapper kept for the existing Completorium call site.
occurrence.previewSpecialCompletorium = (latin, ctx, winnerPath) ->
    occurrence.previewSpecialHora latin, ctx, winnerPath, "Completorium", nil

occurrence.previewSpecialHoraPsalmody = (latin, ctx, winnerPath, hora) ->
    return nil unless winnerPath and winnerPath != ""
    text = occurrence.readResolvedSection latin, winnerPath, "Special #{hora}", ctx
    return nil unless text and text != ""
    -- Same "Requiem gloria" Rule tag as occurrence.previewSpecialHora's
    -- own "&Gloria" macro handling -- here it must also reach each
    -- psalm's own closing doxology (previewPsalm's ctx.requiemGloria),
    -- not just standalone "&Gloria" occurrences in the script text.
    winner_rule = occurrence.readResolvedSection(latin, winnerPath, "Rule", ctx) or ""
    psctx = ctx
    if winner_rule\lower!\find "requiem gloria", 1, true
        psctx = { requiemGloria: true }
        psctx[k] = v for k, v in pairs ctx
    parts = {}
    for line in text\gmatch "[^\n]+"
        n, a, b = line\match "&psalm%((%d+)%s*,%s*(%d+)%s*,%s*(%d+)%)"
        if n
            ps_ok, ps_text = pcall occurrence.previewPsalm, latin, tonumber(n), psctx, tonumber(a), tonumber(b)
            table.insert parts, ps_text if ps_ok and ps_text and ps_text != ""
        else
            n2 = line\match "&psalm%((%d+)%)"
            if n2
                ps_ok, ps_text = pcall occurrence.previewPsalm, latin, tonumber(n2), psctx
                table.insert parts, ps_text if ps_ok and ps_text and ps_text != ""
    (#parts > 0 and table.concat(parts, "\n\n")) or nil

-- Ports psalmi_minor()'s Roman (1960) branch (specials/psalmi.pl ~87-266)
-- for Prima/Tertia/Sexta/Nona/Completorium: the weekday-row selection
-- (base 2*dayofweek, the "Psalmi (minores) Dominica" rule/Communerule
-- override to row 0, the 1960 ferial resets, and the Saturday-Completorium
-- special indexing Sabbato), the "117→53" Prime rule (1960 + psalm 117 +
-- laudes scheme 2, or the winner's own "Prima=53"), the Completorium
-- "Psalmi (minores) Dominica" fixed row, the seasonal antiphon override
-- (gettempora('Psalmi minor'), incl. the Advent Adv42-47 ferias and the
-- Completorium+Pasch ind=0), getproprium("Ant $hora"), getanthoras()
-- (winner's/Commune's [Ant Laudes], only >3 lines, indexed by hour:
-- Prima=0/Tertia=1/Sexta=2/Nona=4), the feastflag (Prime first psalm #53),
-- and "Minores sine Antiphona" (ant = '').
--
-- opts: { rank, winnerRule, communeRule, winnerPath, winnerName,
--   winnerRankText, laudes, day, communeType, communeFile } — winnerRule/
--   communeRule are the winning office's and the resolved Commune's [Rule]
--   texts, winnerName the day's [Officium] (dayname[1]), laudes the laudes
--   scheme (1/2). Output: "Ant. X", each psalm, then the closing antiphon
--   repeat (its "*" flexa dropped). Returns "" if nothing could be resolved.
-- Renders Psalm 234 (Psalterium/Psalmorum/Psalm234.txt), the Athanasian
-- Creed appended to Prima on Trinity Sunday under 1960 rubrics --
-- occurrence.previewMinorPsalmody's own "push 234" special case. Unlike
-- an ordinary psalm file, Psalm234.txt's first line is a bracketed
-- title comment, not a verse ("(Canticum Quicumque * Symbolum
-- Athanasium)" -- verified against the real divinum-officium data file
-- and against real epubgen2 2026-05-31 Prima, whose HTML renders that
-- same pair as two title lines, "Canticum Quicumque" then "Symbolum
-- Athanasium", ahead of the plain (unnumbered -- Perl's handleverses()
-- skips the verse-number rubric wrap for psnum 234) verse text. Falls
-- back to that same title pair if the comment line is missing/malformed
-- so a future data change can't silently blank the heading.
occurrence.previewCanticleQuicumque = (latin, ctx) ->
    lines = latin\read "Psalterium/Psalmorum/Psalm234.txt"
    return "" if #lines == 0

    title1, title2 = "Canticum Quicumque", "Symbolum Athanasium"
    start = 1
    inner = lines[1]\match "^%((.-)%)%s*$"
    if inner
        t1, t2 = inner\match "^(.-)%s*%*%s*(.+)$"
        title1, title2 = t1, t2 if t1 and t2
        start = 2

    occurrence.psalm_counter = occurrence.psalm_counter + 1
    counter_text = " [#{occurrence.psalm_counter}]"
    output = { "!#{title1}#{counter_text}", "!#{title2}" }
    for i = start, #lines
        table.insert output, formatVerseLine lines[i]

    if occurrence.triduumGloriaOmitted (ctx and ctx.dayname0), (ctx and ctx.dayofweek), (ctx and ctx.vespera)
        table.insert output, "Gloria omittitur"
    elseif ctx and ctx.requiemGloria
        req = rtrim(occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Requiem", ctx) or "")
        table.insert(output, req) if req != ""
    else
        gloria = occurrence.prayer latin, ctx, "Gloria"
        table.insert output, gloria if gloria and gloria != ""
    table.concat output, "\n"

occurrence.previewMinorPsalmody = (latin, ctx, hour, dayofweek, weekname, opts) ->
    opts or= {}
    rank = opts.rank or 0
    rule = opts.winnerRule or ""
    -- Perl sets $communerule = $commune{Rule} only when the office is a
    -- genuine "ex" Common (horascommon.pl: $winner{Rank} =~ /;;ex\s/, or
    -- the Trident branch excluded here). A "vide"-typed reference to a
    -- commemorated proper (communeType == "vide") must NOT feed the
    -- psalm selection — its own "Psalmi Dominica" is a leftover of the
    -- referenced office, not a directive for this day's ferial psalms.
    communeType = opts.communeType or ""
    communerule = if communeType == "ex" then (opts.communeRule or "") else ""
    winnerPath = opts.winnerPath or ""
    winnerName = opts.winnerName or ""
    winnerRankText = opts.winnerRankText or ""
    communeFile = opts.communeFile or ""
    version = ctx.version or ""

    -- Real specials() (specials.pl ~36-37) checks the winner's own
    -- "[Special <Hora>]" section FIRST, before anything else, and if
    -- present returns ONLY that (loadspecial() -- itself nearly a
    -- no-op for our 196x target), bypassing the whole ordinarium/
    -- psalmi_minor() pipeline entirely for this hour. This port had
    -- previously invented a hardcoded stand-in for one case (Commune/
    -- C9, the Office of the Dead) that only ever produced bare "Psalmus
    -- N" titles with no real verse text/ranges, not read from any real
    -- data -- replaced by actually reading and rendering the winner's
    -- own "[Special Hora]" section, which is the real, general
    -- mechanism (not specific to C9/Defunctorum, though that's the
    -- only case observed exercising it in the corpus so far). Verified
    -- against real epubgen2 (2026-11-02, All Souls, Tertia): the
    -- winner's own `Sancti/11-02.txt`'s "[Special Tertia]" reads
    -- "&psalm(37,1,11)" / "&psalm(37,12,23)" / "&psalm(55)" -- three
    -- REAL, verse-ranged psalms, not the "Psalmus 37"x2 this port
    -- previously guessed.
    special = occurrence.previewSpecialHoraPsalmody latin, ctx, winnerPath, hour
    return special, nil if special

    -- Lua patterns have no "(group)?" optional quantifier, so the Perl
    -- /\s*(minores)*\s*/ middle of "Psalmi (minores) Dominica" is matched
    -- with the two explicit patterns the data actually contains.
    hasDominica = (t) ->
        s = (t or "")\lower!
        s\find("psalmi%s*minores%s*dominica") or s\find("psalmi%s*dominica")
    hasExPsalterio = (t) ->
        s = (t or "")\lower!
        s\find("psalmi%s*minores%s*ex%s*psalterio") or s\find("psalmi%s*ex%s*psalterio")
    hasSineAnt = (t) -> (t or "")\lower!\match("minores%s*sine%s*antiphona") != nil
    hasHoras1960Feria = (t) -> (t or "")\lower!\match("horas1960%s*feria") != nil
    hasAntiphonasHoras = (t) -> (t or "")\lower!\match("antiphonas%s*horas") != nil
    is1960 = version\find("1960", 1, true) != nil

    -- Row index: Dominica/Feria rows pair up as (Ant, psalms) per weekday.
    saturda = hour == "Completorium" and dayofweek == 6 and (winnerRankText\lower!\match "dominica") != nil and not (weekname or "")\lower!\find("nat", 1, true)
    i = 2 * dayofweek
    i = 12 if saturda
    if hasDominica(rule) or (hasDominica(communerule) and not hasExPsalterio(rule))
        i = 0
    -- 1960 ferial resets: the "horas1960 feria" rule resets every weeknight
    -- to today's own row; a Sancti-day winner (or Nat[23]/Circumcision win)
    -- drops the Sunday row below the feast-rank thresholds psalmi.pl sets.
    isSanctiPath = (winnerPath\lower!\find("sancti", 1, true)) != nil
    isNat23Path = (winnerPath\lower!\match("nat[23]")) != nil
    feriaReset = is1960 and (hasHoras1960Feria(rule) or (isSanctiPath and rank < 5) or ((isSanctiPath or isNat23Path) and rank < 6 and hour != "Completorium"))
    i = 2 * dayofweek if feriaReset
    i = 12 if saturda
    row = occurrence.minorHourRow latin, ctx, hour, (i / 2)
    return "", nil unless row and #row.psalms > 0
    antiphon = row.antiphon
    psalms = [ref for ref in *row.psalms]

    -- "117→53": the 1960 Prime rule (Sunday-with-Lauds-II uses psalm 53)
    -- or the winner's own "Prima=53" directive (e.g. Easter).
    has117 = false
    for ref in *psalms
        if ref.n == 117
            has117 = true
            break
    if (is1960 and has117 and opts.laudes == 2) or rule\lower!\match("prima%s*=%s*53") != nil
        for ref in *psalms
            if ref.n == 117
                ref.n = 53
                break

    -- Completorium: a "Psalmi (minores) Dominica" rule (rank >= 6 in 1960)
    -- forces the Sunday Miserere/4/90/133 set, fixed antiphone.
    -- psalmi_minor()'s own setcomment index (specials/psalmi.pl ~127-259):
    -- 0 ("ex Psalterio secundum diem") by default, 6 for the Completorium
    -- "Psalmi Dominica" set, 1 once a seasonal antiphon table applies, and
    -- the proper/Commune source once one of those supplies the antiphon.
    src = 0
    if hour == "Completorium" and (hasDominica(rule) or hasDominica(communerule)) and rank >= 6
        drow = occurrence.minorHourRow latin, ctx, hour, 0
        if drow and #drow.psalms > 0
            antiphon = drow.antiphon
            psalms = [ref for ref in *drow.psalms]
            src = 6

    -- Seasonal override (an Easter/Paschal-day winner, or any day in
    -- Paschaltide): gettempora('Psalmi minor') picks the section, indexed
    -- Prima=0/Tertia=1/Sexta=2/Nona=4 (Completorium+Pasch forces index 0).
    if winnerPath\lower!\find("tempora", 1, true) or (weekname or "")\lower!\find("pasc", 1, true)
        ind = if hour == "Prima"
            0
        elseif hour == "Tertia"
            1
        elseif hour == "Sexta"
            2
        elseif hour == "Nona"
            4
        else
            -1
        name = gettemporaPsalmiMinor weekname, dayofweek, winnerName
        if name == "Adv"
            name = weekname
            if opts.day and opts.day > 16 and opts.day < 24 and dayofweek > 0
                name = "Adv4#{dayofweek + 1}"
        ind = 0 if hour == "Completorium" and name == "Pasch"
        if name and name != "" and ind >= 0
            sec = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi minor", name, ctx
            if sec and sec != ""
                sec_lines = [l for l in sec\gmatch "[^\n]+" when (l\gsub "%s+", "") != ""]
                sel = sec_lines[ind + 1]
                if sel
                    antiphon = rtrim(sel\gsub("^.-=%s*", ""))
                    src = 1

    -- Normalize any "N ="/"Dominica = " prefix left on the antiphon.
    antiphon = rtrim((antiphon or "")\gsub("^.-=%s*", "")\gsub("%s*$", ""))

    feastflag = false
    if hour != "Completorium"
        -- getproprium("Ant $hora", lang, 0): the winner's own [Ant Prima]
        -- etc. (a Commune is only followed when it is an "ex" reference —
        -- getProprium's followVide stays off for the $hora ants).
        w = occurrence.getProprium latin, "Ant #{hour}", {
            winnerPath: winnerPath
            communeType: opts.communeType
            communeFile: opts.communeFile
            version: version
            followVide: false
        }, ctx
        w_src = occurrence.lastPropriumSource
        w = w and w != "" and w or ""

        -- getanthoras() (specials.pl ~537-563): only consulted when the
        -- proper ant is missing and the rule is not "ex Psalterio"; the
        -- internal gates collapse to rank >= 6 in 1960, plus the
        -- "Antiphonas horas" rule/Communerule requirement.
        if w == "" and not hasExPsalterio(rule) and not (is1960 and rank < 6) and (hasAntiphonasHoras(rule) or hasAntiphonasHoras(communerule))
            antLaudes = occurrence.readResolvedSection latin, winnerPath, "Ant Laudes", ctx
            -- getanthoras()'s own source code: `$c = $winner =~ /Sancti/
            -- ? 3 : 2` for the winner's own [Ant Laudes], but `$c = 4`
            -- (« ex Commune aut Festo ») as soon as the Commune supplies
            -- it instead (specials.pl ~554-558). Ce port renvoyait
            -- toujours 3/2 : 40 étiquettes fausses sur 2026 (01-19,
            -- 05-25 & c., toutes les petites heures).
            antFromCommune = false
            if not (antLaudes and antLaudes != "") and opts.communeType and opts.communeType\lower!\match("ex%s*")
                cfile = opts.communeFile
                if cfile and cfile != ""
                    antLaudes = occurrence.readResolvedSection latin, (cfile\gsub "%.txt$", ""), "Ant Laudes", ctx
                    antFromCommune = antLaudes and antLaudes != ""
            if antLaudes and antLaudes != ""
                alines = [l for l in antLaudes\gmatch "[^\n]+"]
                if #alines > 3
                    aind = if hour == "Prima"
                        1
                    elseif hour == "Tertia"
                        2
                    elseif hour == "Sexta"
                        3
                    else
                        5
                    cand = alines[aind]
                    if cand
                        w = rtrim(cand\gsub("^.-=%s*", ""))
                        -- getanthoras() reads the winner's own (or its
                        -- "ex" Commune's) [Ant Laudes]; same source codes.
                        w_src = antFromCommune and 4 or (winnerPath\find("Sancti", 1, true) and 3 or 2)
        if w != ""
            antiphon = w
            src = w_src

        -- feastflag: "Psalmi Dominica" (or Communerule) on a 1960 rank >= 6
        -- day that is not itself a Dominica-rank office → Prime leads with
        -- psalm 53 (translated "Psalmi Dominica, antiphonae" source tag).
        feastflag = (hasDominica(rule) or hasDominica(communerule)) and not hasExPsalterio(rule) and not (is1960 and rank < 6 and dayofweek > 0)
        feastflag = false if is1960 and rank < 6
        feastflag = false if (winnerRankText\lower!\match "dominica") != nil and not (weekname or "")\lower!\find("nat", 1, true) and not (weekname or "")\lower!\find("pasc6", 1, true)

    -- "Minores sine Antiphona" (e.g. Easter): the psalms only, no antiphon.
    if hasSineAnt(rule)
        antiphon = ""
    if (antiphon\find ";;", 1, true)
        antiphon = antiphon\match("^(.-);;") or ""

    -- Apply the Paschaltide alleluia rule to antiphons of minor hours
    -- postprocess_ant(), /tmp/do_fresh/web/cgi-bin/horas/horas.pl lignes 660-676:
    -- ensure_single_alleluia($ant, $lang) if alleluia_required($dayname[0], $votive) && $lang !~ /gabc/;
    -- called by antetpsalm(), /tmp/do_fresh/web/cgi-bin/horas/specials/psalmi.pl lignes 656-661
    if occurrence.alleluiaRequired((ctx and ctx.dayname0), (opts and opts.votive) or (ctx and ctx.votive)) and antiphon != ""
        antiphon = occurrence.ensureSingleAlleluia antiphon

    if hour == "Prima" and feastflag and psalms[1]
        psalms[1].n = 53

    -- Quicumque (specials/psalmi.pl ~253-266): under 1960 rubrics this
    -- port's fixed VERSION always matches `/196/`, which collapses that
    -- function's `($version !~ /1955|196/ || $dayname[0] =~ /Pent01/i)`
    -- gate to "only when dayname[0] is Pent01" -- i.e. only Trinity
    -- Sunday (the week name this port's own date.getWeek assigns the
    -- Sunday after Pentecost, n=0 in `Pent%02d`) -- the rest of that
    -- condition (hora Prima, dayofweek Sunday, dayname0 Adv/Pent01) is
    -- then automatically satisfied since Pent01 is itself always a
    -- Sunday. Verified against real epubgen2 2026-05-31 (Trinity
    -- Sunday) Prima: "Canticum Quicumque"/"Symbolum Athanasium" appended
    -- right after the ordinary psalms, before Capitulum -- and against
    -- the FULL 2026 reference corpus, where no other date's Prima.html
    -- contains "Quicumque" at all.
    if hour == "Prima" and (weekname or "") == "Pent01" and (dayofweek or 0) == 0
        table.insert psalms, { n: 234 }

    out = {}
    antindex = nil
    if antiphon != ""
        table.insert out, "Ant. " .. antiphon
        antindex = #out
    ok = false
    for i, ref in ipairs psalms
        -- Only the FIRST psalm is immediately preceded by the "Ant. ..."
        -- line, so it alone can take a dagger (horas.pl only passes an
        -- antline when the previous script line is an antiphon).
        ant_for = (i == 1) and antiphon or nil
        ps = if ref.n == 234
            occurrence.previewCanticleQuicumque latin, ctx
        else
            occurrence.previewMinorHourPsalmN latin, ctx, ref.n, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant_for
        if ps and ps != ""
            table.insert out, "" if #out > 0
            table.insert out, ps
            out[antindex] = "Ant. " .. occurrence.antWithCross antiphon, ps if antindex and i == 1
            ok = true
    return "", src unless ok
    if antiphon != ""
        table.insert out, ""
        table.insert out, "Ant. " .. rtrim(antiphon\gsub("%s*%*%s*", " "))
    -- Third return value: the prefix psalmi_minor() hands setcomment()
    -- for the feast-day Sunday-psalms case ($feastflag == 1).
    (table.concat out, "\n"), src, feastflag

-- Ports gettempora('Capitulum minor') (horascommon.pl ~2278-2329) -- the
-- season/day-type key minor_reponsory()/capitulum_minor() (specials/
-- capitulis.pl) use for BOTH the Capitulum's own seasonal fallback and the
-- short Responsory/Versum's seasonal fallback (same `gettempora(...) . "
-- $hora"` key in both real functions -- see minor_reponsory()'s own
-- `$name`). Missing this call entirely (this port previously only ever
-- returned "" for anything outside Quad/Quad5/Asc/Pasch/Pent, silently
-- falling through to plain "Dominica"/"Feria" even during Advent) meant
-- the whole Advent-tide Capitulum/Responsory/Versum trio was wrong --
-- confirmed live against real epubgen2 (2026-12-05/2026-12-17 Tertia:
-- reference's "Ecce dies véniunt..." Adv Capitulum vs. this port's
-- ordinary "Sana me, Dómine..." ferial ones).
--
-- Scope: only the 196x-version, "Capitulum minor" caller branch (this
-- port's fixed target) -- the Doxology/Nunc dimittis Advent exclusion,
-- the Invitatorium-only Adv3/Adv4 override, and every other caller's own
-- distinct rule from the real gettempora() are all out of scope here (see
-- occurrence.minorHourSeason, still used by Hymnus/other Minor Special
-- lookups, for those).
--
-- Returns the day-type key alone (e.g. "Adv"/"Nat"/"Epi"/"Quad5"/"Quad"/
-- "Asc"/"Pasch"/"Pent"/"Dominica"/"Feria") -- never "", so callers no
-- longer need their own separate Dominica/Feria fallback branch.
occurrence.capitulumMinorSeason = (weekname, dayofweek, day) ->
    dn = (weekname or "")\lower!
    tname = if dn\match "^adv"
        "Adv"
    else
        -- Quad5/Quad/Asc/Pasch/Pent: delegate to the already-verified
        -- occurrence.minorHourSeason (same regex family the real
        -- gettempora() uses for these five, just without the Adv/Nat/Epi
        -- cases this function adds on top).
        occurrence.minorHourSeason weekname, dayofweek

    -- Real gettempora(): for version =~ /196/, this Nat/Epi override runs
    -- UNCONDITIONALLY afterward (not just when tname is still empty) --
    -- but Nat/Epi dayname never coincides with the Adv/Quad/.../Pent
    -- seasons above in practice, so this is only ever reached with tname
    -- still "".
    if dn\match "^nat"
        tname = (day and day >= 6 and day < 13) and "Epi" or "Nat"
    -- Parenthèses obligatoires : `dn\match "^epi0" or dn\match "^epi1"`
    -- se compile en `dn:match("^epi0" or dn:match("^epi1"))`, donc seul
    -- "^epi0" était testé — la semaine « Epi1 » retombait sur
    -- Dominica/Feria (Lectio brevis de Prime et Capitulum des petites
    -- heures faux du 11 au 13 janvier 2026).
    elseif (dn\match("^epi0") or dn\match("^epi1")) and day and day < 14
        tname = "Epi"

    return tname if tname != ""
    dayofweek == 0 and "Dominica" or "Feria"

-- get_prima_responsory()'s season key (specials/specprima.pl:111-131):
-- starts from gettempora('Prima responsory') (the caller's own
-- occurrence.capitulumMinorSeason result), then, in this order:
--   * a "Doxology=(Nat|Epi|Pasch|Asc|Corp|Heart)" directive of the
--     winner's Rule or of the commemoration's overrides the key;
--   * under 1960, 9-15 December except the 12th force "Adv";
--   * under 1960, Corp/Heart is cleared, and so is a Nat key when the
--     winner is a Sunday after Pentecost (`$winner{'Rank'} =~
--     /Dominica.*Post Pente/i`) -- e.g. 2026-10-11, Dominica XX Post
--     Pentecosten with the Maternity B.M.V. commemorated (its Rule says
--     Doxology=Nat): the reference keeps the default "Qui sedes ad
--     déxteram Patris.", not "Qui natus es de María Vírgine.".
-- Returns "" when no [Responsory <key>] replacement applies.
occurrence.primaResponsorySeason = (baseSeason, doxKey, month, day, winnerRankText, version) ->
    season = baseSeason or ""
    dk = (doxKey or "")\lower!
    if dk != ""
        season = if dk == "nat"
            "Nat"
        elseif dk == "epi"
            "Epi"
        elseif dk == "pasch"
            "Pasch"
        elseif dk == "asc"
            "Asc"
        elseif dk == "corp" or dk == "heart"
            ""
        else
            season
    if (version or "")\find("196", 1, true) and month == 12 and day and day > 8 and day < 16 and day != 12
        season = "Adv"
    if (version or "")\find "196", 1, true
        if season == "Nat" and (winnerRankText or "")\lower!\match "dominica.*post pente"
            season = ""
    season

-- dayofweek: 0=Sunday..6=Saturday (this port's usual convention), needed
-- for the "Asc" case's own real guard (gettempora(), horascommon.pl
-- ~2286): `$dayname[0] =~ /^Pasc6/ || ($dayname[0] =~ /Pasc5/i &&
-- $dayofweek > 3 && $dayname[1] !~ /^Dominica/)` -- week 6 (the days
-- between Ascension and Pentecost) is ALWAYS "Asc"; week 5 is "Asc" only
-- from Thursday onward (Rogation days leading into Ascension Thursday
-- itself), every earlier day of week 5 (and the whole of week 4) stays
-- plain "Pasch" instead. `dayofweek > 3` already excludes Sunday (0) on
-- this port's own numbering, matching the real `dayname[1] !~
-- /^Dominica/` exclusion redundantly. Previously wrongly matched
-- "^pasc[45]" (the WHOLE of weeks 4 and 5, no day-of-week gate, and
-- missing week 6 entirely -- week 6 fell through to the generic "^pasc"
-- "Pasch" case below instead) -- confirmed live (2026-05-08, Feria VI
-- infra Hebdomadam IV post Octavam Paschæ, "Pasc4-6": real epubgen2's
-- Sexta Capitulum is Psalterium/Special/Minor Special.txt's own "[Pasch
-- Sexta]" -- "Christus resurréxit a mórtuis..." -- while this port's
-- wrongly-computed "Asc" season had no matching "[Asc Sexta]" section at
-- all, silently dropping the whole Capitulum/Responsory/Versum trio).
occurrence.minorHourSeason = (weekname, dayofweek) ->
    dn = (weekname or "")\lower!
    return "Quad5" if dn\match "^quad[56]"
    -- "^quad" alone also matches "quadp1"/"quadp2"/"quadp3" (Septuagesima/
    -- Sexagesima/Quinquagesima -- pre-Lent, NOT actual Lent), wrongly
    -- tagging those Sundays/ferias as season "Quad" -- confirmed via real
    -- epubgen2 output for 2026-02-01 (Dominica in Septuagesima): the short
    -- responsory at Complies is the plain "[Responsory Completorium]"
    -- ("In manus tuas..."), not the Ordo-Praedicatorum-only Lenten
    -- variant "[Responsory Completorium OP Quad]" ("In pace in
    -- idípsum...") this port's wrongly-tagged "Quad" season fell through
    -- to. Real Lenten week codes are "Quad1".."Quad6" (a digit always
    -- follows), never "Quadp...".
    return "Quad" if dn\match "^quad%d"
    return "Asc" if dn\match("^pasc6") or (dn\match("^pasc5") and dayofweek and dayofweek > 3)
    return "Pent" if dn\match "^pasc7"
    return "Pasch" if dn\match "^pasc"
    ""

-- The Nunc dimittis canticle antiphon: the day's proper "Ant 43" (from the
-- winner's own file or its Commune via getProprium) if it exists, else the
-- fixed "Ant 4" from Psalterium/Special/Minor Special.
--
-- NOT seasonal for us: canticum() (horas.pl ~528-533) only computes a
-- seasonal name suffix (via gettempora('Nunc dimittis'), which would
-- otherwise yield "Ant 4 Quad5" etc. in Passiontide/Advent/Paschaltide)
-- `if ($version =~ /^Ordo Praedicatorum/)` -- the Dominican rite. For our
-- Roman 1960 target $name is always empty, so the plain "Ant 4" applies
-- unconditionally, every season. Verified against real epubgen2 output,
-- 2026-03-29 (Palm Sunday, Passiontide): "Ant. Salva nos, * Dómine,
-- vigilántes..." (the plain antiphon), not the Passiontide "Ant 4 Quad5"
-- ("O Rex glorióse...") this port previously substituted.
-- canticum() (horas.pl ~496-511): a proper "[Ant 4<vespera>]" section
-- (e.g. Tempora/Pasc0-0.txt's "[Ant 43]", found via the winner/Commune
-- chain) can carry TWO lines separated by "\n" -- `($ant, $ant2) =
-- split("\n", $w)` -- the first is the real opening antiphon (framed
-- around the canticle as usual), the second REPLACES the closing
-- repeat (`$s[-1] = "Ant. $ant2"`) instead of the normal doubled-same-
-- text convention. Verified against real epubgen2 2026-04-12 (Sunday in
-- the Easter Octave, vespera=3): opening "Allelúia, allelúia, allelúia,
-- allelúia.", closing "Ant. Hæc dies * quam fecit Dóminus...", exactly
-- Tempora/Pasc0-0.txt's own two-line "[Ant 43]".
--
-- Returns { opening: ..., closing: nil-or-... }.
occurrence.previewMinorHourCanticleAntiphon = (latin, c, ctx, weekname, vespera) ->
    vespera = vespera or 3
    -- NOT postprocess_ant()'ed: that call lives in getantvers()
    -- (specials.pl ~610-614), the path the Benedictus/Magnificat
    -- antiphon takes -- Compline's own Nunc dimittis antiphon is fetched
    -- separately and keeps the data's own wording. Verified 2026-04-05
    -- Completorium, where the reference renders "Ant. Hæc dies * quam
    -- fecit Dóminus: exsultémus et lætémur in ea." with no alleluia
    -- appended, though it is Easter Sunday.
    proper = occurrence.getProprium latin, "Ant 4#{vespera}", c, ctx
    if proper and proper != ""
        lines = splitAll proper, "\n"
        return opening: lines[1], closing: lines[2]
    -- The psalter's own generic [Ant 4], by contrast, does reach
    -- postprocess_ant() and takes the Paschaltide alleluia: 2026-04-12
    -- Completorium renders "Ant. Salva nos, * Dómine, ... requiescámus
    -- in pace, allelúia." Only the winner's own proper antiphon above
    -- escapes it.
    ant = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Ant 4", ctx
    return opening: "" unless ant and ant != ""
    ant = rtrim ant
    ant = occurrence.ensureSingleAlleluia ant if occurrence.alleluiaRequired ((c and c.dayname0) or (ctx and ctx.dayname0)), ((c and c.votive) or (ctx and ctx.votive))
    opening: ant

occurrence.previewPsalmNuncDimittis = (latin, ctx) ->
    occurrence.previewMinorHourPsalmN latin, ctx, 233, nil, nil

-- The Office Hymn for a minor hour, read from Psalterium/Special/Minor
-- Special.txt ("Hymnus {hour}", or the seasonal "Hymnus {hour} {season}"
-- — e.g. "Hymnus Completorium Quad"). Compline and the little hours use
-- the fixed ferial/seasonal hymns of the Minor Special file, not the
-- winner's own Hymnus.
-- Real gethymn() (specials/hymni.pl ~23-39) names the minor-hour hymn
-- section plainly "Hymnus $hora", with NO seasonal suffix at all, for
-- this port's Roman (non-"Ordo Praedicatorum") target -- the only
-- seasonal-suffix branch there is gated on `$version =~ /^Ordo
-- Praedicatorum/`, always false for us. For Tertia/Sexta/Nona/Prima
-- this was harmless in practice (no "Hymnus <Hora> <Season>" section
-- exists in the real corpus for them, so the lookup below always
-- failed and fell through to the base hymn anyway) -- but
-- Psalterium/Special/Minor Special.txt DOES carry real "Hymnus
-- Completorium Quad"/"Quad5"/etc. sections (Ordo Praedicatorum-only
-- data), so Completorium alone was wrongly picking up the Lenten hymn
-- "Christe, qui lux es et dies" every day of Lent (Sundays included)
-- instead of the ordinary "Te lucis ante términum" this port's target
-- always uses. Scoped out for Completorium specifically rather than
-- deleting the mechanism outright, since it's inert (not wrong) for
-- the other minor hours.
occurrence.previewMinorHourHymn = (latin, ctx, hour, weekname) ->
    -- Whit-week Tertia gets its own "Veni Creátor Spíritus" hymn, keyed
    -- oddly as "[Hymnus Pasc7 Tertia]" -- season word BEFORE the hour
    -- (every other seasonal hymn key in this file is "Hymnus <Hour>
    -- <season>", e.g. "[Hymnus Completorium Quad]") and using the raw
    -- week code "Pasc7" rather than the "Pent" alias
    -- occurrence.minorHourSeason maps it to elsewhere. Sexta/Nona have no
    -- such override (verified against real epubgen2 2026-05-24: they
    -- keep their ordinary hymns, only Tertia changes) -- confirmed across
    -- the whole octave (2026-05-24 Sunday through 2026-05-28 midweek),
    -- not just Whit Sunday itself.
    if hour == "Tertia" and (weekname or "")\lower!\match "^pasc7"
        whit = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Hymnus Pasc7 Tertia", ctx
        return whit if whit and whit != ""
    base = "Hymnus #{hour}"
    season = (hour != "Completorium") and occurrence.minorHourSeason(weekname) or ""
    if season != ""
        seasonal = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "#{base} #{season}", ctx
        return seasonal if seasonal and seasonal != ""
    hymn = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", base, ctx
    hymn or ""

-- The little-hours' short chapter (Capitulum): "Completorium" is the
-- fixed "Tu autem in nobis es, Dómine"; Tertia/Sexta/Nona take the
-- season/day-keyed "Dominica {hour}"/"Feria {hour}"/"{season} {hour}"
-- sections.
-- Completorium's own real opening short reading ("Lectio brevis"), 1 Pet
-- 5:8-9 "Fratres: Sóbrii estóte, et vigiláte..." + its closing "$Tu autem"
-- macro -- shown right after the Incipit blessing, well before the
-- Psalmody. NOT the same as occurrence.previewMinorHourCapitulum's own
-- "Completorium" key (Jer 14:9, the true short chapter shown later, in
-- its usual Capitulum slot) -- see that function's own doc comment for
-- the two readings' real keys and positions, confirmed against real
-- epubgen2 output.
occurrence.previewCompletoriumLectioBrevis = (latin, ctx) ->
    text = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Lectio Completorium", ctx
    (text and text != "") and occurrence.resolveDollarMarkers(latin, ctx, text, 0) or text

-- c (optional): the winner/Commune-chain context (winnerPath/communeType/
-- communeFile/followVide/version), the same table already built for
-- occurrence.previewOratio at each call site. Ports capitulum_minor()'s
-- own `$name = "Capitulum $hora"; getproprium($name, ...)` override
-- (specials/capitulis.pl ~250-254, tried AFTER the generic seasonal
-- table is read but BEFORE it's used, i.e. winner/Commune wins when
-- present) -- previously missing entirely, so a saint's own proper (or
-- Commune) Capitulum for a minor hour never showed, silently falling
-- back to the generic Dominica/Feria/season text always. NOT applied to
-- the "Completorium" branch below (a separate, not-yet-investigated
-- mechanism -- see occurrence.previewCompletoriumLectioBrevis's own doc
-- comment for the already-fixed Completorium-specific confusion this
-- port had; Completorium's own getproprium("Capitulum Completorium")
-- override is a distinct, not yet ported, refinement).
occurrence.previewMinorHourCapitulum = (latin, ctx, hour, weekname, dayofweek, c) ->
    if hour == "Completorium"
        -- Real key is "Completorium" (-> "@:Completorium_" -> Jer 14:9
        -- "Tu autem in nobis es, Dómine..."), the true short chapter shown
        -- in its usual Capitulum slot (after Psalmi/Hymnus, before the
        -- short responsory) -- verified against real epubgen2 output
        -- ("Capitulum Responsorium Versus" heading, Jer 14:9 text).
        -- "Lectio Completorium" (1 Pet 5:8-9 "Fratres: Sóbrii estóte...")
        -- is a DIFFERENT, separate reading -- the true opening "Lectio
        -- brevis" shown right after the Incipit blessing, well before the
        -- Psalmody (see occurrence.previewCompletoriumLectioBrevis) --
        -- confusing the two here was this port's own earlier mistake.
        text = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Completorium", ctx
        (text and text != "") and occurrence.resolveDollarMarkers(latin, ctx, text, 0) or text
    else
        properKey = if hour == "Tertia" then "Capitulum Laudes" else "Capitulum #{hour}"
        proper = c and occurrence.getProprium latin, properKey, c, ctx
        -- Second return value: capitulum_minor()'s own setcomment index,
        -- `$w ? $c : $comment` (capitulis.pl ~239/251), where the generic
        -- table's own default is 5 ("Per Annum") for the Dominica/Feria
        -- keys and 1 ("ex Psalterio secundum tempora") for a seasonal one.
        return proper, occurrence.lastPropriumSource if proper and proper != ""
        season = occurrence.capitulumMinorSeason weekname, dayofweek, ctx.day
        key = "#{season} #{hour}"
        default_src = (key\find("Dominica", 1, true) or key\find("Feria", 1, true)) and 5 or 1
        cap = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", key, ctx
        cap = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "#{key}_", ctx) unless cap and cap != ""
        cap, default_src

-- The short responsory of a minor hour ("Responsory {hour}", or the OP
-- Lenten "Responsory {hour} OP Quad"), expanded of its &Gloria1 marker.
--
-- c (optional): same winner/Commune-chain context as
-- occurrence.previewMinorHourCapitulum, above -- ports minor_reponsory()'s
-- own `$name = "Responsory $hora"; getproprium($name, ...)` override
-- (specials/capitulis.pl ~204-208, the non-Completorium `else` branch),
-- tried BEFORE the generic seasonal table and winning when present. NOT
-- applied to "Completorium" (a distinct branch in the real function, built
-- from "Versum 4" rather than any getproprium lookup).
occurrence.previewMinorHourResponsory = (latin, ctx, hour, weekname, c) ->
    -- The generic-table fallback key must carry the same season/Dominica/
    -- Feria prefix as occurrence.previewMinorHourCapitulum's own key (real
    -- minor_reponsory(): `$name = gettempora('Capitulum minor') . "
    -- $hora"`, then `"Responsory $name"`) -- a bare "Responsory <hora>" (no
    -- prefix) never exists in the real corpus at all (confirmed: only
    -- "Responsory {Adv,Dominica,Feria,Quad,...} <hora>" keys exist in
    -- Psalterium/Special/Minor Special.txt), so this port's own prior
    -- unprefixed fallback could never actually match anything outside
    -- whatever coincidentally-named section it hit.
    season = occurrence.capitulumMinorSeason weekname, ctx.dayofweek, ctx.day
    seasonal_base = "Responsory #{season} #{hour}"
    base = "Responsory #{hour}"
    proper = nil
    if c and hour != "Completorium"
        -- Real order (specials/capitulis.pl ~190-217): try the whole
        -- "Responsory <hora>" first (almost never present in real data --
        -- confirmed absent from every Commune file checked); if absent,
        -- try "Responsory Breve <hora>" (the actual proper key, e.g.
        -- Commune/C5.txt's own "[Responsory Breve Nona]") and, whether or
        -- not that succeeded, always also fetch and append "Versum <hora>"
        -- (with a "_" stanza-break separator only when the breve-responsory
        -- part itself was found).
        proper = occurrence.getProprium latin, base, c, ctx
        unless proper and proper != ""
            breve = occurrence.getProprium latin, "Responsory Breve #{hour}", c, ctx
            vers = occurrence.getProprium latin, "Versum #{hour}", c, ctx
            if breve and breve != ""
                proper = (vers and vers != "") and "#{breve}\n_\n#{vers}" or breve
            else
                proper = vers
    resp = proper
    usedProper = resp and resp != "" and true or false
    if hour == "Completorium" and not (resp and resp != "")
        -- Completorium's short responsory has no seasonal variation in the
        -- real data at all -- plain "[Responsory Completorium]" ("In manus
        -- tuas...") always applies, except for Ordo Praedicatorum in Lent
        -- ("[Responsory Completorium OP Quad]", "In pace in idípsum...",
        -- out of scope for this Roman-rite port). Tried here directly
        -- (bypassing the season-prefixed table below entirely) -- verified
        -- against real epubgen2 output (2026-02-01, Dominica in
        -- Septuagesima): "In manus tuas..." is shown, confirming no
        -- seasonal prefix ever applies to this key in practice.
        resp = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", base, ctx
    unless resp and resp != ""
        -- Real minor_reponsory()'s own default-table lookup is itself a
        -- two-step: the whole self-contained "Responsory <name>" first (in
        -- practice never present -- confirmed: Minor Special.txt has no
        -- bare "[Responsory Adv Tertia]" etc., Roman-rite entries), else
        -- "Responsory breve <name>" alone -- the matching "Versum <name>"
        -- is deliberately NOT appended here: plugin.moon's own separate
        -- occurrence.previewMinorHourVersum call already supplies it
        -- (gated on this same `usedProper`, which correctly stays false
        -- for this whole default-table branch either way).
        resp = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", seasonal_base, ctx
        resp = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Responsory breve #{season} #{hour}", ctx) unless resp and resp != ""
        if (not resp or resp == "") and season == "Quad"
            resp = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "#{base} OP Quad", ctx
    return "", usedProper unless resp and resp != ""
    -- postprocess_short_resp() (horas.pl ~701) normalizes a bare "&Gloria"
    -- to "&Gloria1" before expansion (real Commune responsories, e.g.
    -- Commune/C5.txt's "[Responsory Breve Nona]", write the marker without
    -- the "1" -- both forms mean the same V.-only doxology half here).
    resp = resp\gsub "&Gloria1?", "&Gloria1"
    -- ...and the rest of postprocess_short_resp() runs here, on the still
    -- unexpanded "&Gloria1" (its flip-flop relies on that line matching
    -- neither ^V. nor ^R.).
    rl_pp = (c and c.winnerRule) or (ctx and ctx.winnerRule) or ""
    resp = occurrence.postprocessShortResp latin, ctx, resp, rl_pp, hour, (ctx and ctx.dayname0), (ctx and ctx.votive)
    -- adjust_refs()'s own "&Gloria[12]" branch (horas.pl ~303-310): in
    -- Passiontide the short responsory's doxology is replaced by the
    -- "Gloria omittitur" rubric -- Quad5 AND Quad6, no dayofweek term,
    -- but blocked by a Sanctoral winner. Verified against real epubgen2:
    -- 2026-03-22/23/28 Prima/Tertia/Sexta/Nona/Completorium all show the
    -- rubric, while 2026-03-24/26/27 Completorium (1st Vespers of a
    -- Sancti office) keeps the full Gloria Patri even though Tertia of
    -- those same days omits it.
    wp = (c and c.winnerPath) or (ctx and ctx.winnerPath)
    rl = (c and c.winnerRule) or (ctx and ctx.winnerRule)
    if occurrence.triduumGloria1Omitted (ctx and ctx.dayname0), wp, rl
        return (resp\gsub "&Gloria1", "Gloria omittitur"), usedProper
    gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
    return resp, usedProper unless gloria and gloria != ""
    (resp\gsub "&Gloria1", gloria), usedProper

-- The closing Antiphona finalis B.M.V. for a minor hour (esp. Completorium),
-- selected by season/date and read from Psalterium/Mariaant.txt
-- (specials.pl ~306-333). Returns the antiphon text or "".
--
-- Conditions (Roman 1960, hora ~ Completorium):
--  * weekname Adv|Nat, or month==1, or (Feb, day<2): Alma Redemptoris Mater
--    -- weekname literally "Adv..." picks the "[Advent]" section (versicle
--    -- "Ángelus Dómini nuntiávit..."/oration "Grátiam tuam..."); every
--    -- other case reaching this branch (weekname "Nat...", or month==1
--    -- without an explicit Adv/Nat tag, e.g. post-Epiphany "Epi..." ferias
--    -- still in month 1) picks the "[Nativiti]" section instead (versicle
--    -- "Post partum, Virgo..."/oration "Deus, qui salútis ætérnæ...") --
--    -- verified against real epubgen2 2026-01-05/06 Completorium (Vigilia
--    -- Epiphaniæ / In Epiphania Domini): both render "Post partum...",
--    -- never the Advent-season Angelus/Grátiam text, while a real Advent
--    -- date (12-1-1959, weekname "Adv1...") renders Angelus/Grátiam.
--  * (Feb or Mar) or Quad season: Ave Regina caelorum -- "[Quadragesimae]"
--  * Pasc season: Regina caeli -- "[Paschalis]"
--  * otherwise: Salve Regina -- "[Postpentecost]"
occurrence.previewMarianAntiphon = (latin, ctx, day, month, year, weekname) ->
    wn = (weekname or "")\lower!
    maria = "Psalterium/Mariaant"

    hora = (ctx and ctx.hora or "")\lower!
    antname = "Salve Regina"
    if wn\find("adv", 1, true) or wn\find("nat", 1, true) or month == 1 or (month == 2 and day < 2) or (month == 2 and day == 2 and hora != "completorium")
        antname = "Alma Redemptoris Mater"
    elseif (month == 2 or month == 3 or wn\find("quad", 1, true)) and not wn\find("pasc", 1, true)
        antname = "Ave Regina caelorum"
    elseif wn\find("pasc", 1, true)
        antname = "Regina caeli"

    section = if antname == "Alma Redemptoris Mater"
        if wn\find("adv", 1, true) then "Advent" else "Nativiti"
    elseif antname == "Ave Regina caelorum"
        "Quadragesimae"
    elseif antname == "Regina caeli"
        "Paschalis"
    else
        "Postpentecost"

    text = occurrence.readResolvedSection latin, maria, section, ctx
    if (not text or text == "") and antname == "Alma Redemptoris Mater"
        text = occurrence.readResolvedSection latin, maria, "Nativiti", ctx
    text = (text and text != "" and text) or ""
    if text != ""
        text = occurrence.resolveDollarMarkers latin, ctx, text, 0
    text

-- The short versicle of a minor hour, from Psalterium/Special/Minor
-- Special.txt ("Versum {season} {hour}", e.g. "Versum Quad Tertia", or the
-- plain "Versum {hour}"). Returns "" when absent.
occurrence.previewMinorHourVersum = (latin, ctx, hour, weekname, dayofweek) ->
    key = if hour == "Completorium"
        "4"
    else
        occurrence.capitulumMinorSeason weekname, dayofweek, ctx.day
    v = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Versum #{key} #{hour}", ctx
    v = occurrence.readResolvedSection(latin, "Psalterium/Special/Minor Special", "Versum #{key} #{hour}_", ctx) unless v and v != ""
    if (not v or v == "")
        v = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Versum #{hour}", ctx
    -- getantvers() runs postprocess_vr() on every "Versum" item
    -- (specials.pl ~610-612): in Paschaltide the versicle and its
    -- response each end on a single alleluia.
    v = occurrence.postprocessVr v, (ctx and ctx.dayname0), (ctx and ctx.votive) if v and v != ""
    (v and v != "" and v) or ""

-- Porte la capture de specmatins.pl:905, `/StJamesRule=((?:1 )?[a-z,|á]+)\s/i`.
-- Les motifs Lua n'ont ni groupes non capturants ni quantificateur après un
-- groupe : `(?:1 )?` y est pris littéralement et `(1 )?` est invalide, si bien
-- qu'une transcription directe ne rend jamais rien (vérifié : le 1944-05-11,
-- winnerRule "StJamesRule=Jas" + scripturaPath "Tempora/Pasc4-4", la branche
-- était silencieusement morte et l'Incipit de l'Épître de S. Jacques, déjà lu
-- le dimanche précédent, était relu le jeudi). On essaie donc la forme avec
-- préfixe `1 ` (Pasc6-0, "StJamesRule=1 Joannes") puis la forme simple
-- (Sancti/05-01 et Pasc4-0, "StJamesRule=Jas" / "Joannes|Apo"). Le préfixe
-- fait partie du nom de livre que prevDayL1()/StJamesRule() cherchent ensuite.
occurrence.stJamesRuleName = (winnerRule) ->
    rule = winnerRule or ""
    rule\match("StJamesRule=(1 [%a,|]+)%s") or rule\match("StJamesRule=([%a,|]+)%s")

occurrence.previewLectio = (latin, num, c, ctx) ->
    ltype1960 = occurrence.lectioLtype1960 c.rank, c.winnerPath, c.winnerRule, c.winnerRankText
    n = occurrence.decideLectioNum num, ltype1960, c.votive

    natOctave = occurrence.decideNatOctaveLectio latin, n, c, ctx, ltype1960
    return natOctave if natOctave and natOctave != ""

    epiTempora = occurrence.decideEpiphanyTemporaLectio latin, n, c, ctx
    return epiTempora if epiTempora and epiTempora != ""

    scriptura1960 = occurrence.decideScriptura1960Lectio latin, n, c, ctx
    return scriptura1960 if scriptura1960 and scriptura1960 != ""

    stJamesMatch = occurrence.stJamesRuleName c.winnerRule
    if stJamesMatch
        stJames = occurrence.decideStJamesLectio latin, n, c.winnerRankText, stJamesMatch, c, ctx
        return stJames if stJames and stJames != ""

    -- The "Sancta Maria Sabbato" C12 renumbering (lectio()'s own last
    -- step, specmatins.pl ~711-716) only affects THIS final lookup --
    -- real Perl's earlier branches above all key off the pre-renumbering
    -- $num, matching the ordering kept here.
    n = occurrence.decideC12LectioNum n if (c.winnerPath or "")\lower!\find("c12", 1, true)

    -- real lectio() reads $w{"Lectio$num"} off %winner (horascommon.pl's
    -- own, already-resolved winner hash) -- a plain hash lookup, not a
    -- getproprium()-style multi-hop "ex"/"vide" chase. officestring()'s
    -- own "vide CN" substitution (Rank field[4]) is exactly ONE hop: it
    -- merges the target Commune file's own sections into the winner hash
    -- and stops there, so a Lectio1 missing from that ONE target (e.g.
    -- "vide C4-1", which only carries the 3rd-nocturn Lectio7-9 of its
    -- own) must NOT keep chasing into a further, unrelated Commune
    -- variant (e.g. plain "C4") the way antiphons/hymns genuinely do --
    -- confirmed against real epubgen2 (2026-07-07, Ss. Cyril & Methodius,
    -- "vide C4-1", 9 lectiones): Lectio1 there is "2 Reg 14" (Scriptura),
    -- not C4's own "1 Tim 3", precisely because C4-1 alone has no
    -- Lectio1 of its own and the chase correctly stops before finding
    -- one, falling through below to scripturaPath (same own_c pattern
    -- already used for antiphons at occurrence.previewAnt/canticleAntiphon).
    own_c = { winnerPath: c.winnerPath, communeType: c.communeType, communeFile: c.communeFile, version: c.version, followVide: false }
    text = occurrence.getProprium latin, "Lectio#{n}", own_c, ctx
    text = nil unless text and text != ""
    -- Tracks which source `text` last came from, so the unconditional
    -- contract_scripture($num) merge below (specmatins.pl ~987-993, run
    -- AFTER the whole $w resolution chain regardless of which branch
    -- filled it) can fetch the matching Lectio3 from that SAME source --
    -- real Perl's `$w{'Lectio3'}` reads off whichever hash (%winner,
    -- %commune, %scriptura) was last assigned to %w.
    textSource = text and "own" or nil

    -- "Lectio1 Quad" rule (specmatins.pl ~877-883): for some Saints, the
    -- assigned 1st-nocturn readings (from Commune, via the "vide"/"ex"
    -- chase above) are valid in Quadragesima only; outside Quad (e.g.
    -- Septuagesima/Paschaltide), the winner's own Lectio1-3 is blanked so
    -- it falls through to the day's own continuous-reading Scriptura
    -- (scripturaPath) instead. Real guard: `$nocturn == 1 && $rule =~
    -- /Lectio1 Quad/i && $dayname[0] !~ /Quad(\d|p3\-[3456])/i`.
    -- Confirmed live (warn() trace on the reference branch 41808b0546,
    -- EofficiumXhtml.pl date1=4-14-2026 prayMatutinum): S. Iustini
    -- Martyris (Sancti/04-14.txt, Rule "vide C2a; 9 lectiones; Lectio1
    -- Quad"), dayname[0]="Pasc1" (no match) => $w blanked, real Lectio1-3
    -- render from Tempora/Pasc1-2.txt's own Scriptura ("De Actibus
    -- Apostolorum", Act 2:1-8) rather than Commune/C3 (Rom 8, this port's
    -- prior wrong fallback). This port had no "Lectio1 Quad" handling at
    -- all, so it always kept the Commune/C3 text found above.
    nocturn = math.floor((n - 1) / 3) + 1
    if text and nocturn == 1 and (c.winnerRule or "")\lower!\find("lectio1 quad", 1, true)
        dn = (c.dayname0 or "")\lower!
        unless dn\match("quad%d") or dn\match("quadp3%-[3456]")
            text = nil
            textSource = nil

    -- Explicit-Rule "ex Commune" fallback (specmatins.pl's single, unified
    -- `lectio()`, ~927-955 in a fresh reference checkout): fires off
    -- the winner's own Rule TEXT regardless of communeType ("vide"
    -- included, own_c.followVide notwithstanding) -- real Perl's own
    -- guard is `(communetype =~ /^ex/i && rank>3) || (rule =~ /in
    -- $nocturn Nocturno Lectiones ex/i)`, an OR, so the Rule-text match
    -- alone is sufficient even for a "vide" Commune. Can carry an
    -- explicit "in N loco" sub-numbering into a *different* Commune
    -- section ("Lectio<n> in N loco") than the plain "Lectio<n>" key.
    --
    -- CORRECTED (this session, superseding an earlier wrong conclusion
    -- that called this "dead code"): `lectio()` is ONE function, called
    -- identically for every Lectio number whether or not the office's
    -- own 9-lesson Matins got reduced to 3 by gettype1960 -- reduction
    -- only changes num==3's own diversion to num==4 (Legend) earlier in
    -- the same function; it does NOT gate this Rule-text fallback, which
    -- is reached just the same for num==1/2 on a genuinely 3-lesson
    -- Sanctoral office. The earlier investigation tested this via
    -- occurrence.matinsNineLessonsPath (the SEPARATE, correctly-named
    -- "is this office still a full 9-lesson Matins" gate plugin.moon's
    -- caller uses to choose the nocturn()-loop vs single-Lectio1..3
    -- rendering path) and concluded, correctly, that Duplex-rank Sancti
    -- reduce to 3 lessons -- but wrongly inferred from that alone that
    -- THIS fallback (part of `lectio()` itself, reached regardless of
    -- which rendering path calls it) could never trigger.
    --
    -- The REAL bug keeping this from ever firing correctly was a
    -- separate, silent path-construction defect just below: `target`
    -- used to pass `c.communeFile` straight through with its ".txt"
    -- suffix still attached into readResolvedSection, whose
    -- loadResolvedSections unconditionally appends its own ".txt" --
    -- producing "Commune/C6.txt.txt", which resolves to nothing.
    -- Confirmed live (2026-02-05, S. Agathae, Rule "vide C6;...in 1
    -- Nocturno Lectiones ex Commune in 2 loco"): real epubgen2's Lectio1
    -- is Commune/C6.txt's own "[Lectio1 in 2 loco]" (Sir 51:1-7); this
    -- port, with the doubled extension silently failing, fell all the
    -- way through to the day's own ferial Scriptura currens (Genesis,
    -- Cain and Abel) instead. Fixed by stripping ".txt" before use,
    -- matching the convention every other readResolvedSection caller in
    -- this file already follows (e.g. occurrence.getProprium's own
    -- `base = cn\gsub "%.txt$", ""`).
    --
    -- The real "$1 eq 'Commune'" branch (reuse the already-resolved
    -- %commune hash without reloading) collapses here to reading
    -- straight off c.communeFile, since that already names the same
    -- resolved file; a literal Cxx tag reads "Commune/Cxx" directly
    -- instead, matching real Perl's reload.
    --
    -- $nocturn itself (specmatins.pl's own `int(($num-1)/($rule =~ /12
    -- lectiones/i ? 4 : 3))+1`, the 12-lectiones/monastic divisor
    -- unhandled here same as elsewhere in this function) is generic
    -- 1/2/3, NOT hardcoded to 1, so this fallback is generalized to
    -- match the actual nocturn number instead of literal "1", mirroring
    -- real Perl's own generic regex.
    --
    -- Declared HERE, at function scope: MoonScript scopes a name to the
    -- innermost block where it is first assigned, so assigning these two
    -- inside the nested `if tag` branch below made them invisible to the
    -- contract_scripture merge further down, which then read a nil global
    -- and crashed readResolvedSection (swallowed by plugin.moon's pcall,
    -- silently dropping Lectio 2 entirely).
    local communeTarget, communeLecnum3
    if not text
        ruleText = c.winnerRule or ""
        nocturn = math.floor((n - 1) / 3) + 1
        tag, loco = ruleText\match "[Ii]n #{nocturn} Nocturno Lectiones ex (%a[%w%-]*) in (%d+) loco"
        tag = ruleText\match "[Ii]n #{nocturn} Nocturno Lectiones ex (%a[%w%-]*)" unless tag
        if tag
            -- c.communeFile carries a trailing ".txt" (see occurrence.
            -- getProprium's own doc comment); readResolvedSection's
            -- callers elsewhere always strip it first (e.g. getProprium's
            -- own `base = cn\gsub "%.txt$", ""`) -- loadResolvedSections
            -- appends its own ".txt" unconditionally, so passing it
            -- through unstripped here produced a doubled
            -- "Commune/C6.txt.txt" that resolves to nothing, silently
            -- dropping this whole fallback. Confirmed live (2026-02-05,
            -- S. Agathae, Rule "vide C6;...in 1 Nocturno Lectiones ex
            -- Commune in 2 loco": real epubgen2 Lectio1 is Commune/
            -- C6.txt's own "[Lectio1 in 2 loco]" (Sir 51:1-7), while this
            -- port fell through all the way to the day's own ferial
            -- Scriptura currens (Genesis, Cain and Abel) instead).
            target = if tag\lower! == "commune" then (c.communeFile or "")\gsub("%.txt$", "") else "Commune/#{tag}"
            lecnum = "Lectio#{n}"
            lecnum ..= " in #{loco} loco" if loco and tonumber(loco) > 1
            if target and target != ""
                candidate = occurrence.readResolvedSection latin, target, lecnum, ctx
                if candidate and candidate != ""
                    text = rtrim candidate
                    textSource = "commune"
                    communeTarget = target
                    communeLecnum3 = lecnum\gsub "Lectio2", "Lectio3"

                if not text
                    -- fallback: plain lectio number when "in N loco" variant absent
                    plainLecnum = "Lectio#{n}"
                    candidate = occurrence.readResolvedSection latin, target, plainLecnum, ctx
                    if candidate and candidate != ""
                        text = rtrim candidate
                        textSource = "commune"
                        communeTarget = target
                        communeLecnum3 = plainLecnum\gsub "Lectio2", "Lectio3"

    if not text and c.scripturaPath
        text = occurrence.readResolvedSection latin, c.scripturaPath, "Lectio#{n}", ctx
        textSource = "scriptura" if text and text != ""

    -- Ports the unconditional `if (contract_scripture($num)) { ...
    -- $w .= $w{'Lectio3'} ... }` step (specmatins.pl ~987-993): merges
    -- Lectio3's own citation into Lectio2 for a 1960-rubrics 3-lesson
    -- Sunday/Sanctoral office, regardless of which branch above resolved
    -- `text` -- previously only wired into the "ex Commune" Rule fallback
    -- just above, so the common case (the winner's own file supplying
    -- Lectio2 directly, e.g. every ordinary post-Pentecost Sunday) never
    -- got the merge. Confirmed live (2026-07-26, Dominica IX Post
    -- Pentecosten, commemoration S. Annæ): real epubgen2's Lectio 2 is
    -- "4 Reg 1:4-6" + "4 Reg 1:7-10" merged into one lesson; this port
    -- previously rendered Tempora/Pent09-0.txt's own unmerged Lectio2
    -- alone (with a stale wrong Responsory following).
    if text and textSource and occurrence.contractScripture n, false, (c.version or ctx.version), c.votive, c.communeFile, ltype1960, c.winnerRule
        lectio3 = if textSource == "own"
            occurrence.readResolvedSection latin, c.winnerPath, "Lectio3", ctx
        elseif textSource == "commune"
            occurrence.readResolvedSection latin, communeTarget, communeLecnum3, ctx
        elseif textSource == "scriptura"
            occurrence.readResolvedSection latin, c.scripturaPath, "Lectio3", ctx
        -- Real Perl concatenates the raw hash values, whose Lectio2 still
        -- carries its trailing newline ($w .= $w1), so Lectio3's own "!"
        -- citation line starts a line of its own. This port's sources are
        -- rtrim'd, so the separator has to be re-added explicitly -- without
        -- it the citation was glued to the previous verse ("...moriéris.!4
        -- Reg 1:7-10") and rendered as literal text instead of a rubric.
        text = "#{text}\n#{lectio3}" if lectio3 and lectio3 != ""

    -- "Special Lectio $num" override (specmatins.pl ~857-862): fires
    -- UNCONDITIONALLY (no `!$w` guard, unlike every branch above) whenever
    -- the resolved commune's Rule (specmatins.pl:1078's `$commune{Rule}`;
    -- kept also on winnerRule for the ordinary C10-as-winner case) carries
    -- a literal "Special Lectio <n>" tag -- always overrides whatever
    -- `text` the branches above
    -- resolved with Commune/C10.txt's own month-keyed "[Lectio M0M]"
    -- section (occurrence.getC10ReadingName), read from the LITERAL base
    -- "C10.txt" regardless of which seasonal C10 variant (C10Pasc/C10a/
    -- etc.) is actually winning -- real Perl always reloads
    -- `subdirname('Commune', $version) . "C10.txt"` here, never `$commune`
    -- itself. This is occurrence.applySanctaeMariaeSabbato's own missing
    -- other half: that function already redirects the winner itself to
    -- the seasonal Commune/C10x (whose own [Rule] -- inherited via its
    -- "@Commune/C10" pointer from C10.txt's `vide C10 / Special Benedictio
    -- / (nisi rubrica cisterciensis) Special Lectio 3` -- carries exactly
    -- this tag for n==3), but nothing wired this specific override before
    -- now, so Lectio 3 fell through unchanged to the scriptura/own-file
    -- fallbacks above instead of the real Marian patristic lesson.
    -- Confirmed against real epubgen2 (2026-04-18, Sanctæ Mariæ Sabbato,
    -- winner Commune/C10Pasc): Lectio 3 is "De Expositione sancti
    -- Hieronymi... in Ezechielem... Porta hæc clausa erit...", verbatim
    -- Commune/C10.txt's own "[Lectio M04]" (April) -- while Lectio 1/2
    -- stay Act 10:1-8/10:9-17 (the day's own Scriptura continua, via the
    -- unconditional scripturaPath fallback above, unaffected by this tag
    -- since it only names n==3).
    -- Real Perl tests `$commune{Rule}` here, NOT `$winner{Rule}`
    -- (specmatins.pl:1078). On an ordinary Saturday both are Commune/C10,
    -- but Transfer/b.txt's `07-16=07-16sab;;1960 Newcal` redirects 16 July
    -- to Sancti/07-16sab, whose own Rule has "Special Benedictio" and NO
    -- "Special Lectio 3" -- the tag lives in the resolved Commune/C10 Rule.
    -- Reading only winnerRule therefore silently dropped the Marian
    -- patristic Lectio 3 (4292-07-16 fell back to the day's third
    -- Scripture lesson). Confirmed by a live warn() trace on a detached
    -- reference-branch worktree, `command=prayMatutinum date1=7-16-4292`:
    -- `winner=Sancti/07-16sab.txt commune=Commune/C10.txt`,
    -- `communeRule=vide C10 / Special Benedictio / Special Lectio 3 ...`.
    communeRule = nil
    if c.communeFile and c.communeFile != ""
        communeRule = occurrence.readResolvedSection latin, (c.communeFile\gsub "%.txt$", ""), "Rule", ctx
    special_rule = "#{c.winnerRule or ""}\n#{communeRule or ""}"
    if special_rule\find "Special Lectio #{n}"
        special = occurrence.readResolvedSection latin, "Commune/C10", occurrence.getC10ReadingName(c.month), ctx
        text = special if special and special != ""

    -- 3rd-reading-diverged-to-Legend, live 1960 case (specmatins.pl
    -- ~1044-1064; NOT the ~880-1042 commemoratio-9 block below it, which
    -- is entirely dead here -- confirmed live via a temporary warn() on a
    -- working copy of specmatins.pl, run through EofficiumXhtml.pl for
    -- 1-13-2026 num=9: the block's own top-level guard `$version !~
    -- /196/` is always FALSE for this port's fixed "Rubrics 1960 - 1960"
    -- version, so it never fires for ANY num, 9/12 included -- Lectio9 on
    -- a real 9-lesson day with a live Matutinum commemoration (1-13-2026,
    -- "Commemoratio Baptismatis Domini... II. classis") renders as plain
    -- proper text, no Legend/commemoratio substitution). What *is* live:
    -- when a 3-lesson Sanctoral office's 3rd reading diverges to num 4
    -- (decideLectioNum above, ltype1960 SANCTORAL), real Perl unconditionally
    -- overrides whatever was just resolved above with the winner's own
    -- Lectio94 ("Legenda historica") when present -- confirmed against
    -- real epubgen2 (1-17-2026, S. Antonii Abbatis, rank 3): Lectio 3
    -- renders Sancti/01-17's OWN [Lectio94] text (shorter, "historical
    -- legend" abridgment), not [Lectio4] (the port's prior output, longer
    -- unabridged form) -- this port previously always used Lectio4/
    -- scriptura, silently wrong on every Sanctoral 3-lesson office whose
    -- winner file carries a Lectio94. When Lectio94 is absent, real Perl
    -- instead appends the winner's own Lectio5/Lectio6 (own file only, no
    -- vide/commune chase -- matches Lectio94's own-file-only lookup) to
    -- whatever text Lectio4 already resolved to, stopping at the first
    -- missing one or one starting with "!" (a fresh citation marker, not
    -- a continuation) -- ported below (2026-01-26 live corpus case).
    -- Real Perl reads `$winner{'Lectio94'}` off %winner -- the winning
    -- file's OWN sections only. A "ex Sancti/NN-NN" Rank field feeds
    -- %commune, never %winner, so the Legend must NOT be chased into the
    -- Commune/"ex" target the way getProprium does. Confirmed live
    -- (2026-10-24, S. Raphaëlis Archangeli, Rank "...;;4;;ex Sancti/05-08",
    -- ltype1960 SANCTORAL, n diverged 3->4): 10-24 has no Lectio94, real
    -- epubgen2's Lectio 3 is its own [Lectio4] (Tob 12:14-22), while this
    -- port chased into Sancti/05-08's [Lectio94] and rendered the
    -- Apparitio S. Michaelis legend instead.
    if ltype1960 == 3 and n == 4
        legend = occurrence.readResolvedSection latin, c.winnerPath, "Lectio94", ctx
        if legend and legend != ""
            text = rtrim legend
        else
            -- No Lectio94: real Perl contracts the diverged Lectio4 with
            -- the winner's own Lectio5 then Lectio6 (specmatins.pl
            -- ~1288-1305), stopping at the first missing one or one that
            -- starts with "!" (a fresh citation marker, not a
            -- continuation). Confirmed live: 2026-01-26 (S. Polycarpi,
            -- Sancti/01-26 whose Lectio5/6 `@Sancti/07-13` inclusions
            -- carry the Ambrose homily), where the reference's 3rd
            -- lesson is the Jerome legend followed by "De Expositione
            -- sancti Ambrósii..." -- this port previously stopped after
            -- Lectio4 alone. `%w` is left untouched (real Perl restores
            -- %w1 after the loop), so the responsories still follow the
            -- winner.
            base = text
            for i in *{5, 6}
                part = occurrence.readResolvedSection latin, c.winnerPath, "Lectio#{i}", ctx
                break unless part and part != "" and part\sub(1, 1) != "!"
                part = rtrim part
                break unless part and part != ""
                base = if base and base != "" then "#{base}\n#{part}" else part
            text = base if base and base != ""

    -- Second return value: WHICH hash real lectio() left %w pointing at
    -- ("own" = winner, "commune", "scriptura"). specmatins.pl reassigns
    -- %w wholesale in its scriptura-fill branch (~968), and the very same
    -- %w is what the responsory selection at the end of lectio() reads
    -- its "Responsory$na 1960"/"Responsory$na" keys from -- so the caller
    -- has to hand this back to occurrence.previewMatinsResponsory (as
    -- c.lectioSource) for the responsories to follow the lessons out of
    -- the Scriptura currens file. Deliberately NOT reset by the Lectio94
    -- override just above: real Perl only replaces $w there, never %w.
    text, textSource

-- The lunar epoch phrase appended to the Roman Martyrologium's header
-- line, e.g. "Luna quinta. Anno Dómini 1962" (verified). In the current
-- Perl this is _luna() (specprima.pl:782-800) over _luna_day()/_luna_table()
-- — the old gregor() the first version of this port mirrored is gone. The
-- day-of-year needed by the Metonic loop is Perl's date_to_ydays(), i.e.
-- the plain Gregorian dateToYdays.
ORDINALS_LUNA = {
    "prima", "secúnda", "tértia", "quarta"
    "quinta", "sexta", "séptima", "octáva"
    "nona", "décima", "undécima", "duodécima"
    "tértia décima", "quarta décima", "quinta décima", "sexta décima"
    "décima séptima", "duodevicésima", "undevicésima", "vicésima"
    "vicésima prima", "vicésima secúnda", "vicésima tértia", "vicésima quarta"
    "vicésima quinta", "vicésima sexta", "vicésima séptima", "vicésima octáva"
    "vicésima nona", "tricésima"
}

-- specprima.pl:698-730, _luna_table($yday, $letter): maps a letter of the
-- "liturgical letters" alphabet (index into
-- 'abcdefghiklmnpqrstuABCDERFGHMNP', matched 0-indexed there, 1-indexed
-- by string.find here -- no +1) plus the day-of-year to a moon day,
-- via the 59-day Metonic minicycle.
_luna_table = (yday, letter) ->
    letters = "abcdefghiklmnpqrstuABCDERFGHMNP"
    letter_position = letters\find letter, 1, true
    r = yday % 59
    m = if yday < 36
        30
    else
        -- Perl's `((yday - 35) % 59 || 59)`: a 0 remainder reads as 59.
        alt = (yday - 35) % 59
        alt = 59 if alt == 0
        if alt < 29 then 29 else 30
    i = if r < 36 then letter_position else letter_position - 1
    if r < 36
        i -= 1 if letter_position > 25
        i += 1 if letter_position == 25 and r == 35
    else
        i -= 2 if letter_position > 25
    if yday > 58
        i -= 1 if letter_position > 25 and r < 5
        i -= 1 if letter_position == 26 and r == 5
    (i - 1 + r) % m + 1

-- Gregorian epact (Clavius/Lilius, 1582): Julian epact +23 for the reform,
-- + lunar equation (proemptosis), - solar equation (metemptosis).  The
-- letter used by the Martyrology tables is the moon's age on 1 January,
-- i.e. epact + 1; epact 25 is "F" for GN <= 11 and "R" (F black) above.
-- Used only outside DO's hard-coded century tables (year >= 2300), where
-- specprima.pl:_luna_day() leaves $letters4aurea empty after a non-fatal
-- main::error('Unreachable').
_epact_letter = (golden, year) ->
    century = math.floor(year / 100)
    lunar = math.floor((8 * century + 13) / 25) - 5
    solar = century - math.floor(century / 4) - 12
    epact = (11 * (golden - 1) + 8 + 23 + lunar - solar) % 30
    age = epact + 1
    return "P" if age == 1
    return "abcdefghiklmnpqrstu"\sub(age - 1, age - 1) if age >= 2 and age <= 20
    return "ABCDE"\sub(age - 20, age - 20) if age >= 21 and age <= 25
    return (if golden <= 11 then "F" else "R") if age == 26
    ({[27]: "G", [28]: "H", [29]: "M", [30]: "N"})[age]

_epact_letters4aurea = (year) ->
    table.concat [_epact_letter golden, year for golden = 1, 19]

-- specprima.pl:732-771, _luna_day($month, $day, $year): picks the 19-string
-- golden-number ("aurea") table by century range, derives the letter via
-- $aur_num = $year % 19 + 1 (0-indexed substr there, string.sub
-- `s\sub(n, n)` here), and -- since the epitome for day X actually
-- belongs to the *astronomical* previous day for a leap year after the
-- bissextile day -- shaves the day-of-year by one there. The Perl
-- threshold is `$day > 24`, i.e. the 24th and the 25th of February of a
-- leap year get the SAME moon (their day-of-year lands on the same
-- table row); only the 26th onwards is a day behind the table. This
-- port used to test `day > 23` (the pre-79a03621 Perl), which gave the
-- 24th the 23rd's moon -- one day off on every leap year's leap day.
_luna_day = (month, day, year) ->
    local letters4aurea
    if year >= 1900 and year < 2200
        letters4aurea = "NkBbnEerHhuPlCcpRfs"
    elseif year >= 1700 and year < 1900
        letters4aurea = "PlCcpFfsMiAamDdqGgt"
    elseif year >= 1582 and year < 1700
        letters4aurea = "amDdqGgtNkBbnEerHhu"
    else
        -- Beyond 2299 DO has no century table: its main::error('Unreachable')
        -- only appends to $error, so substr('', ...) yields an empty letter
        -- and every day of the year gets the same, false moon (e.g. "sexta"
        -- on 5 January 2972).  Use the epact instead of the 2200-2299 table.
        letters4aurea = _epact_letters4aurea year
    aur_num = year % 19 + 1
    letter_for_aurea = letters4aurea\sub aur_num, aur_num
    yday = date.dateToYdays day, month, year
    if date.leapyear(year) and (month > 2 or (month == 2 and day > 24))
        yday -= 1
    luna = _luna_table yday, letter_for_aurea
    if aur_num == 1 and month == 1 and letter_for_aurea != "P" and day + _luna_table(1, letter_for_aurea) < 32
        luna -= 1
    luna

occurrence.lunaLatin = (month, day, year) ->
    -- specprima.pl:788-800 (_luna, Latin branch) --
    -- `"Luna $ordinals[$lday-1]. Anno Dómini $year\n"`:
    -- the ordinal carries its own abbreviating period, which this port
    -- dropped ("Luna décima Anno Dómini" for "Luna décima. Anno Dómini",
    -- some 130 pages of the year).
    "Luna #{ORDINALS_LUNA[_luna_day month, day, year]}. Anno Dómini #{year}"

-- A day file of the generative Martyrologium, parsed exactly like Perl's
-- `setupstring($lang, "Martyrologium/MM-DD.txt", 'resolve@' => RESOLVE_NONE)`
-- (specprima.pl:235, 428): version conditionals applied (both the
-- "[Section] (condition)" headers and the in-text "(... omittitur/dicitur)"
-- directives), the "@:Key" / "@Martyrologium/MM-DD:Key" index references
-- LEFT RAW -- resolving them is exactly what _elogia_entry() below does,
-- so this must bypass loadResolvedSections()/resolveWholeFileInclusion(),
-- which would expand them and lose the index order.
martyrologiumSections = (latin, ctx, path) ->
    setupstring.setupstring (latin\read path), ctx

-- specprima.pl:671-678 _elogia_lines($text, $plain): a section's lines,
-- minus the "=" that escapes a structural one. The `$plain` deaccenting is
-- the 1570 martyrology's alone (`$version =~ /1570/`), so it is not ported.
elogiaLines = (text) ->
    return {} unless text and text\match "%S"
    body = text\gsub "\n+$", ""
    out = {}
    -- split(/\n/, _chomped($text), -1): keep empty fields, including
    -- interior blank lines (which end a paragraph in the rendered output).
    pos = 1
    while true
        nl = body\find "\n", pos, true
        if nl
            table.insert out, body\sub pos, nl - 1
            pos = nl + 1
        else
            table.insert out, body\sub pos
            break
    for i = 1, #out
        out[i] = out[i]\gsub "^=", ""
    out

-- specprima.pl:446-525 _elogia_own_first($sections, $lang, $mmdd, $key)
-- (early return at 462-463):
-- "the Latin column prints the Latin" -- `return $value if $lang =~ /^Latin/i`
-- comes before any of the language-chain / condition-"book" machinery
-- (which only ever runs for a translation whose book may or may not have
-- the entry), so for this Latin-only port the entry text IS the parsed
-- section. nil when the day file has no such key.
elogiaOwnFirst = (sections, key) -> sections[key]

-- specprima.pl:420-444 _elogia_entry($sections, $lang, $mmdd, $line, $seen):
-- the text an index line points at: "@:Key" in this day's file, or
-- "@Martyrologium/MM-DD:Key" in another one.
elogiaEntry = (latin, ctx, sections, mmdd, line, seen) ->
    day, text = nil, nil
    other, oday, okey = line\match "^@(Martyrologium/(%d%d%-%d%d)):(.+)$"
    if other
        otherSections = martyrologiumSections latin, ctx, "#{other}.txt"
        -- `setupstring(...) or return undef`: a missing file says nothing.
        return nil unless next otherSections
        day, text = oday, elogiaOwnFirst(otherSections, okey)
    else
        key = line\match "^@:(.+)$"
        return nil unless key
        day, text = mmdd, elogiaOwnFirst(sections, key)
    -- A language's note pointing at another day is not a note of where the
    -- entry is said on this one; it is chased once (the `!$seen` guard).
    -- Unreachable from the Latin files as they stand (no Latin section is a
    -- bare cross-day reference), but the Latin branch of _elogia_entry()
    -- runs this check too, so it is ported.
    if text
        ref, nday = text\match "^%s*(@Martyrologium/(%d%d%-%d%d):%S+)%s*$"
        if ref and nday != day and not seen
            return elogiaEntry latin, ctx, sections, mmdd, ref, true
    text

-- specprima.pl:325-418 _heading() (sub at 338): the day's title, which may call for
-- entries by name ("@Key" inside [Titulus]). The call is answered only
-- while the index still keeps that entry at the head of the day; an index
-- line that prints nothing at all is stepped over rather than counted.
-- Consumed index lines are removed from `index` (splice), so the caller
-- does not print them again. _unsame() has no rule for Latin and is not
-- ported; `$local` (a translation's own diocesan entries) is
-- `return {} if $lang =~ /^Latin/i` in the Perl and likewise not ported.
elogiaHeading = (latin, ctx, sections, mmdd, index) ->
    out = {}
    at = 0
    for line in (sections.Titulus or "")\gmatch "[^\n]+"
        unless line\sub(1, 1) == "@"
            for l in *elogiaLines line
                table.insert out, l
            continue

        want = line\gsub "%s+$", ""
        where = nil
        for i = at + 1, #index
            if (index[i]\gsub("%s+$", "")) == want
                where = i
                break
        -- A version that has not the entry at all has no feast to announce.
        continue unless where

        said = (i) ->
            l = index[i]
            if l\sub(1, 1) == "@"
                elogiaLines elogiaEntry latin, ctx, sections, mmdd, l
            else
                elogiaLines l

        -- A version that keeps the entry but puts it lower down has moved
        -- the feast in among the elogia: "upon the same day" then has
        -- nothing left to be about and goes with it (`last`).
        stop = false
        for i = at + 1, where - 1
            v = said i
            if v and #v > 0
                stop = true
                break
        break if stop

        for l in *said where
            table.insert out, l
        at = where

    table.remove index, 1 for _ = 1, at
    out

-- specprima.pl:219-323 martyrologium_elogia($lang, $mmdd) (sub at 231): the day's lines
-- -- the title, the separator, then the entries named by the [Martyrologium]
-- index in the order it gives them. version/`$local` language fallbacks are
-- Latin-excluded and not ported (see elogiaOwnFirst/elogiaHeading).
martyrologiumElogia = (latin, ctx, mmdd) ->
    sections = martyrologiumSections latin, ctx, "Martyrologium/#{mmdd}.txt"
    return {} unless next sections
    -- `return () unless defined $s->{Martyrologium}`: a day whose index this
    -- version has emptied still leaves the day its title (handled below).
    return {} unless sections.Martyrologium != nil

    index = [line for line in sections.Martyrologium\gmatch "[^\n]+" when line\match "%S"]
    lines = elogiaHeading latin, ctx, sections, mmdd, index

    entries = {}
    for line in *index
        unless line\sub(1, 1) == "@"
            -- a line that is not a reference is text in its own right
            for l in *elogiaLines line
                table.insert entries, l
            continue
        text = elogiaEntry latin, ctx, sections, mmdd, line
        -- a bare note pointing at another entry prints nothing
        continue if text and text\match "^%s*@%S+%s*$"
        for l in *elogiaLines text
            table.insert entries, l

    return lines unless #entries > 0

    -- ... and a day whose title this version has emptied prints its entries
    -- with no separator at all (`return @entries unless @lines;`).
    return entries unless #lines > 0

    -- a version can leave a day with nothing but its title, and then there
    -- is nothing for the separator to separate
    sep = sections.Separatio != nil and (sections.Separatio\gsub "\n+$", "") or "_"
    table.insert lines, sep if sep != ""
    for l in *entries
        table.insert lines, l
    lines

-- The day's Martyrologium for Prima: specprima.pl:141-217 martyrologium(),
-- restricted to the Latin column and the 1960 rubrics (the port's only
-- language/version). Since commit f0929f2f62 the data lives in
-- "Martyrologium/MM-DD.txt" as a [Titulus] + [Martyrologium] index of
-- elogia keys (the old one-block "Martyrologium1960/MM-DD.txt" files are
-- gone), and the text is generative: the title, then each index entry's
-- own section, resolved in index order (see martyrologiumElogia).
--
-- Day X still reads the X+1 file (nextday()), and -- as always -- the
-- gregor()/lunar epoch appended to the FIRST line announces that X+1 day.
-- In a leap year the file naming shifts (Date.pm's get_sday: 24 Feb is
-- filed as 02-29, the 25th as 02-24, ...), so the moon is recomputed from
-- the calendar day the file actually stands for ($ld below), not from the
-- file's own number: the 24th and 25th then share one moon (see
-- _luna_day), and reading 02-29 on 23 Feb announces the 24th.
--
-- The FINDDATE loop for the other languages, `_unsame`, `$local` and the
-- "plain" (1570, unaccented) rendering are all Latin-1960-excluded; the
-- Latin branch is just `$a[0] .= " $luna"`.
--
-- The "v."/"r." verse labels Perl prefixes to every line longer than 4
-- characters (`map { length($_) > 4 && !/^\/:/ ? "r. $_" : $_ }`, the first
-- turned into "v." by `s/^r/v/`) are emitted here too; htmlizeLine() drops
-- the lowercase marker and real epubgen2 renders the first letter as a
-- drop-cap, so what is visible on both sides is the same text with no
-- label. The "_" separator becomes the day's Mobile.txt announcement when
-- there is one ($output =~ s/\_/"r. $mobile"/e), and is deleted otherwise
-- (`s/\_\n//g`).
--
-- Ends with prayer("Conclmart") ("Et álibi aliórum..." + "R. Deo grátias.").
-- Returns "" when the day file is absent. `rule`: the winner's own Rule,
-- when the caller has it. specials.pl ~294 appends the "Pretiosa"
-- versicle+collect block after the Martyrology `unless $rule =~ /ex C9/`
-- -- the Office of the Dead (Sancti/11-02, Rule "ex C9") goes straight
-- from "R. Deo grátias." to the day's own V./Oremus, no Pretiosa at all
-- (verified against real epubgen2 2026-11-02 Prima).
occurrence.previewPrimaMartyrologium = (latin, ctx, day, month, year, rule, rankText) ->
    -- specprima.pl:149-156: the moveable-feast announcement, keyed on
    -- *tomorrow*'s weekday within *today*'s liturgical week. The Office of
    -- the Dead ("ex C9") forces the "Defuncti" entry, and the late-October
    -- Sunday of Christ the King the "10-DU" one. (`DefunctiM` is the
    -- Monastic 14 November entry, out of scope for this port.)
    mobile = do
        dow = date.dayOfWeek day, month, year
        key = "#{date.getWeek day, month, year, true, false}-#{(dow + 1) % 7}"
        key = "10-DU" if month == 10 and dow == 6 and day > 23 and day < 31
        key = "Defuncti" if ((rankText or rule or "")\lower!)\find "ex c9", 1, true
        entry = (martyrologiumSections latin, ctx, "Martyrologium/Mobile.txt")[key]
        entry and (entry\gsub "%s+$", "") or nil

    -- specprima.pl:158-159 (nextday + martyrologium_elogia)
    fname = date.nextDay month, day, year
    m, d = fname\match "^(%d%d)%-(%d%d)$"
    m, d = tonumber(m), tonumber(d)
    lines = martyrologiumElogia latin, ctx, fname
    return "" unless #lines > 0

    -- specprima.pl:167-172: the moon and the date are the calendar's, not
    -- the file's. In a leap year the file numbered 02-29 stands for the
    -- 24th (so `$d == 29 ? 24`), and every later February file stands for
    -- the following calendar day (`$d + 1`); the year rolls over for the
    -- 1st of January.
    lm, ld = m, d
    if m == 2 and d >= 24 and date.leapyear year
        ld = (d == 29) and 24 or (d + 1)
    luna = occurrence.lunaLatin lm, ld, (m == 1 and d == 1) and (year + 1) or year

    -- specprima.pl:174-187: in the Perl, the English heading date rewrite
    -- (`s/\b$d(?:st|nd|rd|th)( day of February)/.../`, 177-184) comes first,
    -- then the Latin branch `$a[0] .= " $luna"` (186-187). The rewrite has
    -- no Latin counterpart -- the Latin title names the day by
    -- Kalends/Ides, not "the 24th day of February" -- so nothing is ported
    -- for it.
    lines[1] = "#{lines[1]} #{luna}"

    -- specprima.pl:208-211, see this function's own doc comment.
    out = {}
    for line in *lines
        table.insert out, (#line > 4 and line\sub(1, 2) != "/:") and "r. #{line}" or line
    text = (table.concat out, "\n") .. "\n"
    text = text\gsub "^r", "v"
    if mobile and mobile\match "%S"
        -- specprima.pl:210's `s/\_/"r. $mobile"/e` has NO /g: only the
        -- first "_" (the Separatio after the title) takes the announcement.
        -- A second one -- 1960's [Elogium-7] "_" in the 02-23 file read on
        -- 1944-02-22 -- is left alone here and removed by the next
        -- `s/\_\n//g`. A global gsub printed "Dies Cínerum..." twice.
        i = text\find "_", 1, true
        text = "#{text\sub 1, i - 1}r. #{mobile}#{text\sub i + 1}" if i
    text = text\gsub "_\n", ""
    text = text\gsub "\n+$", ""

    concl = occurrence.prayer latin, ctx, "Conclmart"
    text = "#{text}\n#{concl}" if concl and concl != ""

    -- Real rendering follows Conclmart's own "V. Et álibi.../R. Deo
    -- grátias." with a second, distinct versicle+collect block, "Pretiosa"
    -- ("V. Pretiósa in conspéctu Dómini.../R. Mors Sanctórum ejus." +
    -- "Sancta María et omnes Sancti intercédant..." + "R. Amen.") --
    -- verified against real epubgen2 output (2026-03-03 Prima); missing
    -- entirely before this fix.
    unless (rule or "")\lower!\find "ex c9", 1, true
        pretiosa = occurrence.prayer latin, ctx, "Pretiosa"
        text = "#{text}\n#{pretiosa}" if pretiosa and pretiosa != ""
    text

-- Test-only hooks (dev-tools probes / spec): the generative-martyrologium
-- internals, so the Latin elogia assembly can be checked against Perl
-- fixtures without a whole office.
occurrence.__martyrologiumElogia = martyrologiumElogia
occurrence.__elogiaLines = elogiaLines

-- Test-only hook (dev-tools probes): exposes the private substitution
-- applier so its Perl-semantics fidelity can be diffed against real Perl.
occurrence.__applyInclusionSubstitutions = applyInclusionSubstitutions

occurrence
