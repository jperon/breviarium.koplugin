-- Ports concurrence()'s first outer decision (horascommon.pl ~849-886):
-- whether tomorrow's winning office is dropped entirely for lack of 1st
-- Vespers, given today's winner. Where concurrence() proper then branches
-- three ways to decide *how* to clear it (differing only in the
-- $officename headline text it produces), all three data outcomes are
-- identical for our 1960/1962-only target (the first two sub-branches are
-- gated by `$version !~ /1955|196/`, always false for us, so only the
-- final "else" is ever live): vespera = 3, tomorrow's office cleared.
-- NOT ported: the two branches that follow this one in the original (the
-- "two concurrent Tempora" case and the "a capitulo" commemoration case,
-- which includes bilingual antecapitulum text assembly) — future work.
--
-- Bug noted in the Perl source (see design doc — not to be published
-- upstream without explicit approval): the `$weekname =~ /Pasc[07]/i`
-- clause reads a global that is never assigned anywhere in horascommon.pl
-- (the rest of the codebase uses `$dayname[0]` for this); it is therefore
-- permanently dead in production. Reproduced faithfully here (this port's
-- `weekname` field only ever comes from `dayname[1]` in our own ctx
-- convention, so callers should simply pass "" until/unless this is
-- resolved upstream).

concurrence = {}

containsAny = (lower_str, needles) ->
    for needle in *needles
        return true if lower_str\find(needle, 1, true)
    false

containsOrdered = (lower_str, first, second) ->
    pos = lower_str\find(first, 1, true)
    pos != nil and lower_str\find(second, pos, true) != nil

-- c: { cRule, cName, cNum, cRankText, winnerRankText, weekname, winnerPath,
--      sanctoraloffice, csanctoraloffice, dayofweek, version }
--   cRule/cName/cNum/cRankText: tomorrow's winning office's Rule text,
--     Rank field[1] (name) and field[3] (numeric rank), and raw Rank text.
--   winnerRankText/winnerPath: today's winning office's raw Rank text and
--     its Sancti/Tempora path (with or without ".txt").
--   weekname: see the bug note above — pass "" until it's resolved.
concurrence.noPrimaVespera = (c) ->
    version = c.version or ""
    lower_version = version\lower!
    cRule = (c.cRule or "")\lower!
    cName = (c.cName or "")\lower!
    cNum = c.cNum or 0
    cRankText = (c.cRankText or "")\lower!
    winnerRankText = (c.winnerRankText or "")\lower!
    weekname = (c.weekname or "")\lower!
    winnerPath = c.winnerPath or ""

    is_1955 = version\find("1955", 1, true) != nil
    is_196 = version\find("196", 1, true) != nil
    is_barroux = version\find("Barroux", 1, true) != nil -- no /i in the original
    is_trident = lower_version\find("trident", 1, true) != nil

    festum_domini = cRule\find("festum domini", 1, true) != nil

    return true if cRule\find("no prima vespera", 1, true)
    return true if is_1955 and cNum < 5

    if is_196 and not is_barroux
        threshold = (cName\find("dominica", 1, true) or (festum_domini and c.dayofweek == 6)) and 5 or 6
        return true if cNum < threshold

    if is_barroux
        return true if cNum < 5 and not cRankText\find("c10", 1, true)

    if containsAny(cRankText, {"feria", "sabbato", "vigilia", "quatuor", "quattuor"})
        return true unless containsAny(cRankText, {"in vigilia epi", "in octava", "infra octavam", "dominica", "c10"})

    if cRankText\find("infra octavam", 1, true) and not cRankText\find("dominica", 1, true)
        if is_trident or c.sanctoraloffice == c.csanctoraloffice
            has_ref = (winnerRankText\find("infra octavam", 1, true) != nil) or containsOrdered(winnerRankText, "quat", "pent") or (winnerRankText\find("dominica resurrectionis", 1, true) != nil) or (winnerRankText\find("dominica pentecostes", 1, true) != nil)
            return true if has_ref

    if weekname\find("pasc0", 1, true) or weekname\find("pasc7", 1, true)
        return true unless cRankText\find("dominica", 1, true)

    return true if winnerPath\find("01-01", 1, true) and not is_trident

    return true if cRankText\find("c10", 1, true) and (winnerRankText\find("c10", 1, true) or winnerRankText\find("c11", 1, true))

    if is_1955 or is_196
        return true if cRankText\find("dominica resurrectionis", 1, true) or cRankText\find("patrocinii s. joseph", 1, true)
        if cRankText\find("octav", 1, true) and not (cRankText\find("dominica", 1, true) or cRankText\find("cum octava", 1, true))
            return true if cNum < 6

    false

-- The collapsed data effect (see module doc comment) when noPrimaVespera
-- returns true: vespera = 3, tomorrow's office cleared.
concurrence.applyNoPrimaVespera = -> vespera: 3, cwinner: "", crank: 0, cvespera: 0, ccommemoentries: {}

-- Ports the "two concurrent Tempora" branch of concurrence() (horascommon.pl
-- ~944-974): reached only when neither today nor tomorrow has a winning
-- Sanctoral office (both `sanctoraloffice` flags false) and noPrimaVespera
-- above was false. Decides whether tomorrow's Tempora wins 2nd Vespers
-- outright (today's own commemoration either kept or dropped, depending on
-- rank) or whether today's Tempora keeps 2nd Vespers with nothing of
-- tomorrow.
--
-- c: { crank, rank, temporaRule, comrank, ccomrank, cwinnerRule,
--      todayIsPrivileged }
--   crank/rank: tomorrow's/today's Tempora numeric rank.
--   temporaRule: today's %tempora's Rule text.
--   comrank/ccomrank: today's/tomorrow's already-decided commemoration rank
--     (occurrence.decideCommemorationTemporal's second return value).
--   cwinnerRule: tomorrow's winning office's Rule text.
--   todayIsPrivileged: whether today's own office is a privileged
--     commemoration under Codex n. 109 (Sunday, I class day, Christmas
--     octave, September Ember day, Advent/Lent/Passion feria). Computed by
--     occurrence.moon's isPrivilegedOffice.
--
-- Returns a table: { vespera, tvesp, winnerBecomesTomorrow, rank,
--   keepCommemoration }. NOT ported: $dayname[2]/$tomorrowname[2] headline
-- text (out of scope everywhere in this port, as usual).
--   winnerBecomesTomorrow: if true, today's winner/rank are replaced by
--     tomorrow's Tempora (occurrence()'s `winner`/`rank` for the *next*
--     day's occurrence() call, i.e. what the caller already has as
--     tomorrow's `tname`/`crank`).
--   keepCommemoration: if false, today's commemoratio/commemoentries must
--     be cleared regardless of what decideCommemorationTemporal produced.
--     A privileged current day keeps it whatever tomorrow's rank: DO's
--     `$crank != 6`/`!= 6.5` confuses tomorrow's class with the privilege
--     of the commemoration (Codex nn. 104-105, 108-109, 111 a).
concurrence.decideTwoTempora = (c) ->
    cwinnerRule = (c.cwinnerRule or "")\lower!
    temporaRule = (c.temporaRule or "")\lower!
    crank = c.crank or 0
    rank = c.rank or 0

    if crank >= rank or temporaRule\find("no secunda vespera", 1, true)
        keep = not cwinnerRule\find("no commemoratio", 1, true) and (c.todayIsPrivileged or (crank < 7 and crank != 6.5 and crank != 6 and (c.comrank or 0) > 2))
        vespera: 1, tvesp: 1, winnerBecomesTomorrow: true, rank: crank, keepCommemoration: keep
    else
        vespera: 3, tvesp: 3, winnerBecomesTomorrow: false, rank: rank, keepCommemoration: true

-- `str !~ /Dominica|feria|in.*octava/i`: true when NONE of the three
-- alternatives (the third being "in" ... "octava" in that order) match.
-- Also exported for occurrence.moon's Codex n. 112 c test (is a day an
-- office "de Tempore"?).
isDominicaFeriaOrOctava = (lower_str) ->
    containsAny(lower_str, {"dominica", "feria"}) or containsOrdered(lower_str, "in", "octava")
concurrence.isDominicaFeriaOrOctava = isDominicaFeriaOrOctava

-- Ports the "a capitulo" outer branch of concurrence() (horascommon.pl
-- ~981-1206): reached when noPrimaVespera was false and at least one of
-- today/tomorrow has a winning Sanctoral office (the complement of
-- decideTwoTempora's case). This is the real heart of 2nd-Vespers
-- concurrence resolution.
--
-- Of the Perl's 7 mutually exclusive sub-cases, only 4 are reachable for a
-- 196x version: the pre-1960 case (`$version !~ /196/`) is dead by
-- construction, and — a finding of this port, verified both by reading the
-- code and empirically (709 real dates, 13 years, every
-- one landing in case 1/2/4/6) — cases 5 ("a capitulo" proper, needing
-- bilingual antiphon text assembly — sub-project 3 territory) and 7 (today
-- outranks, with extra infra-octavam commemoentries filtering) are
-- *structurally* unreachable too: `flrank`/`flcrank` reduce to plain
-- `rank`/`crank` for every non-cist/trident/divino/1906 version (196x
-- included), and case 4's `$version =~ /196/ && $rank >= $crank` and case
-- 6's `$crank > $rank` are exact complements over all reals — between them
-- they already cover every possibility, leaving nothing for case 5 (which
-- needs rank==crank, already claimed by case 4) or case 7 (the final
-- "else", already unreachable once 4 and 6 partition the whole line) to
-- catch. So for 1960/1962, concurrence()'s data-relevant work is fully
-- captured by cases 1, 2, 4 and 6 below.
--
-- c: { rank, crank, dayofweek, version, winnerRankText, cwinnerRankText,
--      winnerRule, cwinnerRule, winnerPath, cwinnerPath, wrank0, cwrank0,
--      dayname0, comrank, trank0 }
--   winnerPath/cwinnerPath: today's/tomorrow's winning office's Sancti/
--     Tempora path (occurrence()'s $winner/$cwinner, not the Rank text).
--   wrank0/cwrank0: today's/tomorrow's own Rank field[1] (name) — distinct
--     from winnerRankText/cwinnerRankText, which come from officestring's
--     Rank *text* section.
--
-- Returns one of:
--   { case: "drop_tomorrow", vespera: 3, cwinnerCleared: true }
--   { case: "vespera_sequenti", vespera: 1, winnerBecomesTomorrow: true,
--     rank: crank, keepCommemoration: bool }
--   { case: "vespera_praecedenti", vespera: 3, commemoratio: "cwinner" }
--   { case: "tomorrow_outranks", vespera: 1, winnerBecomesTomorrow: true,
--     rank: crank, commemoratio: "winner" }
concurrence.decideACapitulo = (c) ->
    version = c.version or ""
    is_196 = version\find("196", 1, true) != nil
    is_cist = version\lower!\find("cist", 1, true) != nil
    rank = c.rank or 0
    crank = c.crank or 0

    winnerRankText = (c.winnerRankText or "")\lower!
    cwinnerRankText = (c.cwinnerRankText or "")\lower!
    winnerRule = (c.winnerRule or "")\lower!
    cwinnerRule = (c.cwinnerRule or "")\lower!
    winnerPath = (c.winnerPath or "")\lower!
    cwinnerPath = (c.cwinnerPath or "")\lower!
    wrank0 = (c.wrank0 or "")\lower!
    cwrank0 = (c.cwrank0 or "")\lower!
    dayname0 = (c.dayname0 or "")\lower!
    trank0 = (c.trank0 or "")\lower!

    -- case 1: drop tomorrow's office entirely ("nihil de sequenti")
    threshold1 = (is_196 and c.dayofweek < 6) and 6 or 7
    cond1a = rank >= threshold1 and crank < 6
    cond1b = is_196 and cwinnerRankText\find("dominica", 1, true) and not dayname0\find("nat1", 1, true) and crank <= 5 and rank >= 5 and winnerRule\find("festum domini", 1, true)
    cond1c = rank >= (is_cist and 7 or 5) and not winnerPath\find("feria", 1, true) and not containsOrdered(winnerPath, "in", "octava") and crank < 2.1
    cond1d = winnerPath\find("pent02-5", 1, true) and cwinnerPath\find("07-01", 1, true)
    return { case: "drop_tomorrow", vespera: 3, cwinnerCleared: true } if cond1a or cond1b or cond1c or cond1d

    -- case 2: tomorrow takes over 2nd Vespers, today's own commemoration
    -- kept only if `keepCommemoration`
    cond2a = rank < 2 and not (rank == 1.15 and winnerPath\find("tempora", 1, true))
    cond2b = is_196 and (cwrank0\find("dominica", 1, true) or cwinnerRule\find("festum domini", 1, true)) and (rank < (crank >= 6 and 6 or 5) or wrank0\find("dominica", 1, true) or winnerRule\find("festum domini", 1, true))
    cond2c = crank >= 6 and not (rank == 1.15 or rank == 2.1 or rank == 2.99 or rank == 3.9 or rank >= 4.2) and not is_cist and not isDominicaFeriaOrOctava(cwrank0)
    cond2d = is_cist and cwinnerPath\find("12-25", 1, true) != nil or (not is_cist and containsAny(cwinnerPath, {"12-25", "01-01"}))
    cond2e = crank >= 5 and not (rank == 1.15 or rank == 2.1 or rank >= 2.99) and not isDominicaFeriaOrOctava(cwrank0)
    if cond2a or cond2b or cond2c or cond2d or cond2e
        keep = (c.comrank == 1.15 or c.comrank == 2.1 or c.comrank == 2.99 or c.comrank == 3.9) and not containsAny(cwinnerPath, {"12-25", "01-01"}) and not (cwinnerPath\find("07-01", 1, true) and containsAny(trank0, {"sangu", "cord", "corp"}))
        return { case: "vespera_sequenti", vespera: 1, winnerBecomesTomorrow: true, rank: crank, keepCommemoration: keep }

    -- case 3 (pre-1960 Sunday-vs-Festum-Domini precedence) is dead for 196x
    -- (`$version !~ /196/`) — never reachable, not ported.

    -- case 4: today keeps 2nd Vespers, commemorates tomorrow (equal ranks
    -- included — see module doc comment on why case 5 never fires)
    return { case: "vespera_praecedenti", vespera: 3, commemoratio: "cwinner" } if is_196 and rank >= crank

    -- case 6 (the only remaining possibility once case 4 is false, for
    -- 196x): tomorrow outranks, wins 2nd Vespers outright
    { case: "tomorrow_outranks", vespera: 1, winnerBecomesTomorrow: true, rank: crank, commemoratio: "winner" }

concurrence
