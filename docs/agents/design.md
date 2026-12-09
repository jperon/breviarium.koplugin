# breviarium.koplugin — design

## Objective

KOReader plugin (`custom_plugins/breviarium.koplugin`, MoonScript, same
convention as `vatican.koplugin` / `corpusthomisticum.koplugin`) generating
offline the day's breviary (Roman rite, Latin, 1960/1962 rubrics only — no
multi-rubric handling and no other languages), from the data of the
[DivinumOfficium/divinum-officium](https://github.com/DivinumOfficium/divinum-officium)
repository, with no Perl dependency.

## Scale observation

The reference Perl engine is not limited to the 7 modules
`web/cgi-bin/DivinumOfficium/*.pm` (~1100 lines): the real business logic
(calendar computation, precedence, Easter computus, commemorations, octaves,
votive offices, vespers concurrence, hour assembly) lives in
`web/cgi-bin/horas/*.pl` and `web/cgi-bin/missa/*.pl`, i.e. **~13000 lines of
Perl**. Full parity is a multi-week port. This document splits the work into
independently deliverable sub-projects, each functional and testable, with an
explicit roadmap for the rest.

## Sub-projects

1. **Data retrieval and caching** (implemented).
2. **Computation of the day's liturgical calendar** — port of `kalendar.pl` +
   precedence/Easter computus logic of `horascommon.pl`: for a given date,
   determine the day's office (temporal, sanctoral, commemorations, class).
   - **2a. `Date.pm` (Easter computus, liturgical week)**: implemented
     (`date.moon`), tested by exhaustive comparison with the original Perl
     module (46 years for `geteaster`, 300 date/month combinations for
     `getweek`, fixture generated directly from
     `perl -Mutf8 -e '...DivinumOfficium::Date...'`).
   - **2c. `Directorium.pm` (kalendrier/tempora/transfer/stransfer tables)**:
     implemented (`directorium.moon`) — the four subjects of
     `get_from_directorium` (database version string included), tested
     identically to the original Perl on >300 calendar keys, the permanent
     temporal transfer keys (`Tabulae/Tempora/1960.txt`), and 325 key/year
     combinations 1990-2050 for `transfer`/`stransfer` (covering leap and
     non-leap years, and both branches of the regex filter of
     `load_transfer_file`). A real bug was found and fixed during this
     verification (MoonScript `cond and a or b` idiom broken when `a` can be
     `false` — classic trap). **Freshness note**: `transfered()` and
     `hymnshift()` are now ported (`directorium.transfered`, used by
     `occurrence.resolveFiles`; `occurrence.hymnShift`, ported in
     `occurrence.moon` rather than `directorium.moon` — logically a precedence
     rule, not a raw table), as are `hymnmerge()` and `dirge()` in
     `directorium.moon`. Fixtures Tabulae copied into
     `spec/unit/breviarium_fixtures/Tabulae/`.
   - **2d. `office.moon` (file utilities)**: `subdirname()` (folder name per
     rite family) and `checklatinfile()` (resolution with OCist → OSB/"M" →
     Roman fallback, port of `DivinumOfficium/SetupString.pl`, minus the
     `$redirect` handling specific to missa.pl since this plugin only covers
     the office, not the mass): implemented and verified against the original
     Perl (including a real data file for the fallback cases). A second real
     bug found and fixed here: the Cist→M substitution had been coded as a
     simple suffix removal (like M/OP→Roman) instead of a replacement by "M".
   - **2e. `condition.moon` (`vero()`, condition engine)**: implemented —
     port of `vero()`/`get_tempus_id()`/`get_dayname_for_condition()` in
     `DivinumOfficium/SetupString.pl`: the Latin boolean mini-language
     (aut/et/nisi = or/and/unless) that chooses between several
     `[Section] (condition)` blocks of the same name in an office file, and
     that will also serve to resolve the `@{...}` directives of the running
     text (sub-project 3). Verified on 170 combinations (10 real liturgical
     contexts × 17 conditions) against the original Perl. A third real bug
     found and fixed: a Lua pattern `"19[56]"` meant to cover `/19(?:55|6)/`
     actually matched "195" alone (hence "1954" wrongly) instead of "1955" or
     "196" precisely. **Not ported**: `parse_conditional`/`conditional_regex`
     (the "sed/vero/atque" filler-word machinery and line/block/nesting
     scope) that surrounds `vero()` to resolve directives in the text — needed
     only for sub-project 3.
   - **2f. `setupstring.moon` + `processconditional.moon`** (splitting an
     office file into `[Section] (condition)` sections and resolving the
     conditional directives embedded in the text): implemented — port of
     `setupstring_parse_file`/`process_conditional_lines`/`parse_conditional`/
     `conditional_regex` (`DivinumOfficium/SetupString.pl`). Verified on 84
     `[Rank]` sections (43 real files × 2 rites) and, more significantly, on
     **887** complete sections (the 15 corpus files densest in directives
     `(sed/vero/si/deinde/atque/attamen ...)`, × 3 rites), compared character
     for character with the original Perl. **Three real bugs** found and fixed
     during this verification (see "Bugs noted in the Perl source" below):
     phantom line from `fileutil.doRead` (gmatch trap on a pattern that can
     match the empty string), incomplete truncation of trailing empty lines
     (Perl's `split` removes several, not just one), and missing removal of
     the filler-word prefix ("sed"...) on section *header* conditions (not
     only directives internal to the text). **Not ported**: the cross-file
     inclusion mechanism `@file:section` — needed for sub-project 3, not
     before.

   - **2b. `occurrence()`/precedence (`horascommon.pl`)**: port **started, very
     partial at first**. `occurrence()` alone is ~715 lines (20-735),
     `precedence()` ~285 more (1437-1722); `concurrence()` (735-1343!) and
     `precedence()` remained entirely to port. First slice delivered
     (`occurrence.moon`): `decideSanctoralOffice(trank, srank, ctx)`, the
     core of the "does the sanctoral office win over the temporal today?"
     decision (numeric rank comparison with its many rubric exceptions),
     taking as input the already-split Rank fields rather than reading and
     classifying the files itself. Verified on 5040 combinations (temporal
     name/rank × sanctoral name/rank/class × version × Festum Domini
     indicator × missa indicator) against a Perl wrapper around the original
     code block **copied verbatim** (not reimplemented) as oracle.
     **Not ported**: everything before this block in `occurrence()`
     (Sancti/Tempora file resolution via Directorium+`checkLatinFile`,
     pre-decision rank adjustments such as Sancta-Maria-Sabbato or the
     Duplex-I-classis clamp in Advent/Lent) and everything after (winner/
     officename computation, commemorations, `extract_common`).
     **`Directorium.pm`'s `transfered()`** (2c, now complete) is also ported
     — verified on 854 combinations (14 realistic Sancti/Tempora paths ×
     1990-2050) against the original Perl. **`occurrence.resolveFiles()`**
     (combined Temporal+Sanctoral resolution with transfers) verified on 1080
     real dates. **`occurrence.read*Rank()`** (reading the Rank field via
     `setupstring()`, including Rank[0] filling from `[Officium]` — an
     undocumented behaviour of `setupstring()` discovered and ported during
     this verification) and the Advent-feria adjustment of
     `officestring()`, verified on 1097 real cases — **including** whole-file
     inclusion `@other/file` (9 corpus files are nothing but this kind of
     pure redirection) via `resolveWholeFileInclusion`, wired into
     `readTemporalRank`/`readSanctoralRank` and already covered by those 1097
     cases (correction of an earlier note here, now stale: it was *not* yet
     wired when it was written, it is now). **Not ported** in
     `readTemporalRank` at that time: the "monthday" merge of
     `officestring()` (Epi*/Pent06+ files, whose Sunday number depends on the
     day of the month rather than Easter; `date.monthday()` itself was
     subsequently ported and verified, and the merge was later wired into
     `occurrence.loadResolvedSections`, see below) and the
     `@file:section:subs` inclusion *within the text itself* of a section
     (`get_loadtime_inclusion` — different from the whole-file inclusion
     above, itself already ported elsewhere — `occurrence.readResolvedSection`/
     `getLoadtimeInclusion`, sub-project 3 — but not applied inside the Rank
     field itself) — requires reading and recursively analysing other files,
     so it was reserved for that sub-project.

     - **Candidate investigated and discarded for the ~29% gap**:
       `$transfervigil` (`horascommon.pl` ~89-92 — transferred vigil without
       its own "mm-ddv" file), flagged in `occurrence.resolveFiles` as "not
       yet ported". Verified by a direct Perl probe (`occurrence()` called on
       2015-2025, all days): **never triggered** — `count=0`. Confirmed
       secondly by grepping the real `Transfer`/`Stransfer` tables of the
       corpus for any entry ending in "v": only one found in the whole corpus
       ("08-16bmv", restricted to 1888/1906 by its own suffix `;;1888 1906`,
       well outside our 1960/1962 target) and its file exists anyway, so even
       it would never trigger the `!(-e file)` condition. **Dead in practice
       for 1960/1962**, not just deferred — code comment updated accordingly.
       No behaviour change, 68/68 unchanged.
     - **Real bug found and fixed**: in `occurrence.today()`, the
       `:festumDomini` shortcut (MoonScript sugar `festumDomini:
       festumDomini`) referenced a non-existent variable instead of
       `festum_domini` — so the "Festum Domini" branch of
       `decideSanctoralOffice()` was silently always inactive once called from
       the real orchestration (it worked in unit tests, which pass
       `festumDomini` directly in the `ctx`).
     - **`concurrence()` — start of the investigation**: its very first block
       (`wrank`/`cwrank` adjustment before the big `$vespera` decision tree) is
       almost entirely guarded by version conditions (`$version !~ /196[03]/`,
       `trident`, `divino`, `cist`) that are dead for our 1960/1962 Latin
       target — only the final clause (rank forced to 4.99 for an "In Octava"
       office of rank > 5 or named Asc/Nat/Cord) is theoretically active.
       Empirical verification on 2194 real dates (years 1960, 1962, 1990,
       2000, 2020, 2024, day by day) via a Perl wrapper calling the real
       `occurrence()`: **this clause never triggers** — the files whose name
       literally contains "In Octava" (`Pasc3-3`, `Pasc6-4`, `Pent02-4`,
       `Pent02-4o`, `Pent03-5`) are not selected by `resolveFiles()` in the
       tested cases (days in the octave rather use "infra octavam", which does
       not match the regex). This first block is therefore treated as a no-op
       for our target and deliberately **not ported**.
     - **Ported**: the first branch of the big `$vespera` tree,
       `concurrence.noPrimaVespera(c)` (`horascommon.pl` ~849-886) — the
       mega-condition deciding whether tomorrow's winning office is simply
       abandoned for lack of first Vespers. The three Perl sub-branches that
       follow (how to empty it) differ only in their `$officename` text: the
       first two are guarded by `$version !~ /1955|196/` (always false for
       us), so for 1960/1962 the data result is **always** the same —
       `vespera = 3`, tomorrow's office emptied — collapsed in
       `concurrence.applyNoPrimaVespera()`. Verified on 2194 real dates (6
       years, day by day) against a Perl wrapper that textually replays the
       preamble of `concurrence()` (two real `occurrence()` calls) then
       evaluates the mega-condition **copied verbatim**, not reimplemented.
       **Perl bug noted** (see the dedicated section below): the clause
       `$weekname =~ /Pasc[07]/i` reads a global never assigned anywhere in
       `horascommon.pl` — dead in production. Remaining to port in
       `concurrence()`: the big "a capitulo" case (commemoration with
       bilingual text), which follows this branch.
     - **Ported too**: `concurrence.decideTwoTempora(c)`
       (`horascommon.pl` ~944-974), the "two competing Tempora" case (neither
       today nor tomorrow has a winning sanctoral office) — decides whether
       second Vespers go back to tomorrow (keeping or not the day's
       commemoration according to rank) or stay with today. Verified on 1047
       real dates (13 years) against the Perl condition copied verbatim.
       Honest note: the sample never triggers `keepCommemoration = true` (a
       purely Tempora day on both sides with `comrank > 2` today did not occur
       in the swept years) — the branch is coded from reading the Perl but not
       empirically exercised; to watch if a counter-example appears later.
     - **Ported this time**: `concurrence.decideACapitulo(c)`
       (`horascommon.pl` ~981-1206), the "a capitulo" block — the last big
       branch of `concurrence()`, handling cases where at least one of the two
       days has a winning sanctoral office. **Major discovery,
       double-verified** (code reading AND 709 real dates over 13 years, each
       falling into one of the 4 cases): of the 7 Perl sub-cases (7-branch
       if/elsif), only 4 are reachable for a 196x version — the "pre-1960"
       sub-case is dead by construction (`$version !~ /196/`), and above all
       sub-cases 5 ("a capitulo" in the strict sense, requiring bilingual
       assembly of the antiphon text — sub-project 3 territory) and 7 (the
       final `else`, with additional filtering of `@ccommemoentries`) are
       **structurally unreachable**: `flrank`/`flcrank` reduce to raw
       `rank`/`crank` for any non-cist/trident/divino/1906 version (196x
       included), and the condition of case 4 (`$version =~ /196/ && $rank >=
       $crank`) and that of case 6 (`$crank > $rank`) are exact complements
       over all reals — together they already cover everything, leaving
       nothing for cases 5 and 7. **Consequence**: for 1960/1962, all the
       data-decision work of `concurrence()` is now covered (cases 1, 2, 4, 6
       of this block + the two previous branches) — only the
       `$officename`/`$antecapitulum` text (out of scope everywhere) and the
       wiring into `occurrence.today()` remain. Methodology bug noted along
       the way (fixed, not a Perl bug): the first version of the verification
       script built `%cwinner` before assigning `%ctempora`/`%csaint` instead
       of after — produced a false negative, detected and fixed before final
       validation; and an erroneous simplification of mine
       (`$cwinner =~ /12-25|01-01/` wrongly reduced to just `"12-25"`) was
       detected by the same test and fixed.
     - **Wiring done**: `occurrence.today()` now calls `decideDay()` (new
       internal function, factored out of the old `occurrence.today()` body)
       for today and, when `hora` is Vespera/Completorium (like the Perl
       dispatcher `horascommon.pl` ~1487-1490), for tomorrow too, then chains
       `noPrimaVespera`→`decideTwoTempora`/`decideACapitulo`. Two real bugs
       found and fixed during the wiring: (1) `$sanctoraloffice` is **never**
       reassigned in `concurrence()` — it stays throughout the one of the
       last `occurrence()` call, always today's, even when `$winner` switches
       to tomorrow; faithfully reproduced (the port wrongly used
       `tomorrow.sanctoraloffice` in the cases where the winner changes,
       fixed to `today.sanctoraloffice` everywhere); (2) a real crash
       (`winner` nil) on some dates, fixed by a guard.
     - **Honest gap, partially explained**: end-to-end verification against a
       real Perl wrapper (2194 dates, 6 years) matched ~66% of comparable
       dates at first. Investigation: identified and confirmed a real
       production Perl bug (see the dedicated section below — the
       `@dayname`/`$weekname` aliasing between the two internal
       `occurrence()` calls of `concurrence()`) affecting the temporal file
       resolution of the **day itself**, not just tomorrow. This port already
       does the right thing by construction (`decideDay` computes the week
       name fresh at each call); comparing against a local copy of
       `horascommon.pl` fixed for this precise bug (rather than against the
       raw production, which reproduces it), the match rate goes from 66% to
       71%. Fixture and non-regression guard of the test updated accordingly
       (65%, not a claim of full parity). The remaining ~29% remained to
       investigate at that point; it was later largely explained by fixture
       corpus gaps and brought to 97.4% against the real corpus (see below).
     - **`precedence()`** (`horascommon.pl` 1437-1718, the real entry point
       used by production — `officium.pl`/`horas.pl` call it directly, not
       `concurrence()`): **started**. Its first half (up to ~1490) is the
       `occurrence()`/`concurrence()` dispatcher already ported in
       `occurrence.today()` (discovered a posteriori — the lines read around
       the `concurrence()` wiring were in fact already inside
       `precedence()`). Ported, from the remainder (text/commune/votive
       excluded, out of scope): `occurrence.emberday(c)` (Ember days,
       ~1391-1406) and `occurrence.decideLaudesScheme(c)` (Lauds scheme I/II
       according to the day — penitential Advent/Lent/Ember days vs ordinary,
       non-Tridentine branch only, ~1691-1710), both verified end to end
       against the real `$laudes`/`emberday()` of `precedence()` on 2194 real
       dates (6 years, day by day) — 100% match. Settles the until-then open
       question of `occurrence.previewPsalmody` ("Laudes1 or Laudes2?") on the
       decision side, even if no caller branched on that choice at that time
       (UI wiring done later, see below).
     - **Ported also**: 3 of the 4 post-`concurrence()` commemoration
       restriction rules (`occurrence.restrictCommemoration(c)`, ~1537-1571)
       — Sancti whose Rule forbids any Tempora commemoration, Sunday without
       commemoration (1960), Festum Domini/Festum Domini clash, concurrence
       of 28 June on a Sunday. Not ported (the 4th, "No second Vespera"):
       marked "should be obsolete already" in the Perl itself, needs
       `$svesp`/`$cvespera` not exposed by the `concurrence()` wiring. Honest
       gap: over the 2194 real dates swept, none of the 330 dates with a real
       commemoration ever triggers these rules (no real case where an
       existing commemoration AND a clash condition coincide) — verified only
       in the absence of false positives; the erasing branches themselves are
       tested with synthetic cases built by hand to match each condition, not
       with real Perl data (clearly stated as such in the test).
     - **Ported**: `occurrence.decideDuplex(winnerNameAndClass)`
       (Simplex/Semiduplex/Duplex classification by default, ~1493-1500; the
       votive-office override to `$duplex=3` remains unported, out of scope).
       Verified on 2194 real dates, 100% match. Added along the way to
       `occurrence.decideDay`: the `wclass` field (adjective class of the
       winning Rank), needed by this decision. Remaining unported from
       `precedence()`: `$commune`/votive office. Re-examined by rereading
       `precedence()` (`horascommon.pl` ~1437-1526): this block is only
       reached if `$missa` (Mass, never in scope of this port — Lauds/Vespers
       only) or `$votive` (votive office, an *interactive* user selection, not
       data derived from the date) is active. Our "today" never sets either.
       **Reclassified from "remaining to port" to "out of scope"** — not a
       postponement, a real scope finding: nothing to port here for the day's
       Lauds/Vespers without an explicit votive selection. Note: on the
       user's suggestion, dates 2010/2011 (1 July, then 28 June) were
       explored as potential candidates for a real case of the "06-28" clash
       rule of `restrictCommemoration` (never empirically triggered so far,
       cf. above) — a 1990-2030 sweep of 28-30 June found no date where
       `$commemoratio` literally becomes "06-28"/"06-28r"; the synthetic case
       therefore remains the only verification of this branch for now.
     - **Wiring**: `occurrence.today()` applies these three decisions
       (`restrictCommemoration`, `decideDuplex`, `decideLaudesScheme`) at a
       single point (`finalize()`, factored for all return paths — simple
       Lauds as well as the 4 concurrence cases) instead of leaving them as
       unconnected isolated functions; the result gains two fields, `duplex`
       and `laudesScheme`. `occurrence.previewPsalmody` accepts an optional
       `scheme` parameter (1 or 2) to fetch only the Lauds scheme actually
       applicable instead of both; `plugin.moon` passes `result.laudesScheme`.
       No new Perl verification for this wiring itself (the three functions
       were already verified separately); the whole test suite (45 tests,
       including the 2194-date sweep via `concurrence_e2e_reference.txt`)
       passes again without regression after the change, which exercises
       `finalize()` indirectly on real data without making it a dedicated
       targeted verification.

3. **Text assembly engine** — port of the templating routines of
   `horascommon.pl`/`specmatins.pl`/`altovadum.pl` (`@file:section`
   inclusions, `%…%` substitutions, psalm/antiphon choice) to produce the
   complete text of an hour. `setupstring.moon`/`processconditional.moon`
   (2f) are already its foundation; the cross-file inclusion and the
   hour-specific routines remain.
   **Survey made** (no code, just the inventory — the size justifies scoping
   before attacking, as for occurrence/concurrence/precedence):
   - **Entry point**: `horas.pl::getordinarium($lang, $command)` reads
     `Ordinarium/{Laudes,Vespera,Matutinum,Minor,Prima,Completorium}.txt` (one
     script per hour, independent of language and version — same file for
     all), applies `process_conditional_lines()` on it — **already ported**
     in `processconditional.moon`, directly reusable foundation.
   - **Grammar of the mini-DSL** decoded from `Ordinarium/Laudes.txt`
     (55 lines): `(condition)` gates the next line (already ported via
     `condition.vero`); `#SectionName` pulls a section from the
     winning/commune office text (the inclusion mechanism
     `setupstring`/section resolution already exists, just not wired here);
     `$name` a fixed prayer (static prayer table, never encountered in the
     port so far); `&name` or `&name(args)` a script function dispatched
     dynamically.
   - **Dispatch of script functions**: `DivinumOfficium/Scripting.pm`
     (133 lines) — a name→subroutine registry filled via the Perl attribute
     `:ScriptFunc`, invoked by name from the script. Only **20 functions
     registered in total** in the whole repository (`horasscripts.pl`:
     `psalm`, `Alleluia`, `Gloria`, `Dominus_vobiscum`, `teDeum`,
     `Benedicamus_Domino`, etc.; `specmatins.pl`: `lectio`; `altovadum.pl`:
     4 functions specific to the Altovadensis rite, out of scope) —
     tractable inventory, but each function encapsulates real liturgical
     formatting rules (e.g. `psalm()` alone: verse bounding, asterisk
     pointing, antiphon dagger handling, numbering, conditional Gloria
     — ~90 dense lines).
   - **Total volume**: `specials.pl` (800 lines, the main dispatcher
     `specials()` that walks the script line by line) +
     `specials/{capitulis,hymni,orationes,preces,psalmi,specprima}.pl`
     (2374 lines for the six, of which `orationes.pl` alone = 994 and
     `psalmi.pl` = 586) + `horasscripts.pl` (309) + `Scripting.pm` (133)
     ≈ **3600+ lines** — more than double `occurrence()`+`concurrence()`+
     `precedence()` together (~1950 lines, ~10 turns for a substantial data
     port). A complete port is therefore a sub-project in itself, to be
     re-split into slices at the start (natural candidates by increasing
     size: `psalm()` first — bounding/gloria/numbering on a psalm already
     identified by `previewPsalmody`, direct heart of what is most visibly
     missing today — then `capitulis.pl`/`hymni.pl`, small and autonomous,
     then `specials()` the general dispatcher, `preces.pl`, and finally
     `orationes.pl`/`psalmi.pl` the two largest).
   - **First piece ported**: `occurrence.previewPsalm(latin, psnum, ctx)` —
     the current path of `psalm()` (`horasscripts.pl` ~176-256) for a
     complete standard psalm of the Psalter
     (`Psalterium/Psalmorum/PsalmN.txt`), with verse-by-verse formatting
     (rubric markers `/:...:/` for numbering and sub-verses in parentheses
     — including a real Perl quirk faithfully reproduced: the
     double-wrapping of a marker `(13)` into `/:/:(13):/:/`, because Perl
     unconditionally applies a generic pass after the specific pass) and the
     Gloria Patri (read directly via `Psalterium/Common/Prayers.txt`, same
     `setupstring`/`readResolvedSection` mechanism as everywhere else — no
     new reading infrastructure needed). Verified against the real
     `dispatch_script_function('psalm', N, ...)` for 10 real psalm numbers
     covering the usual Lauds repertoire (50, 148-150, 92, 99, 62, 1, 4, 90).
     **Not ported** (documented in the code): verse-range selection,
     canticles (psnum > 150), Bea's alternative psalter,
     monastic/tridentine variants without separate Gloria, Gloria omission
     at the Triduum/Requiem (always the standard Gloria here), `[N]`
     psalm-instance counter (global Perl state, meaningless for an isolated
     preview).
   - **Correction and wiring done**: the day→psalm-number mapping does NOT
     live in a `#Psalmi` section of the winning office as previously assumed
     (wrong lead corrected) — it lives directly in the `;;N` marker at the
     end of each antiphon line of `Psalterium/Psalmi/Psalmi major.txt` (the
     same file already read by `previewPsalmody`, markers never actually
     removed — the earlier formulation above was inaccurate on this point).
     `occurrence.psalmNumbersForDay(latin, dayofweek, suffix, ctx)` extracts
     this list; verified by direct reuse of the already existing fixture
     `psalmody_reference.txt` (no new Perl wrapper needed, only a new
     assertion on it). `plugin.moon` now uses it to display the complete
     text of each Lauds psalm (via `previewPsalm`) rather than only the
     antiphon incipit, with fallback to the old preview if extraction fails.
   - **Cutting correction** (investigation `capitulis.pl`/`hymni.pl`):
     contrary to the initial estimate ("small autonomous pieces"), these two
     files — like in reality almost all the rest of the engine —
     systematically go through `getproprium()` (`specials.pl` ~436-505),
     which itself needs the Commune selection (`$commune`/`$communetype`, so
     far unported — flagged since the very first rounds of
     `occurrence.moon`). `getproprium()` itself decomposes cleanly: its
     "winner's proper text" path is already covered by our existing
     `readResolvedSection`; its Commune fallback path was not.
     **Ported this time**: `occurrence.extractCommon(commonField, officeRank,
     version, paschalTide, latin)`, port of `extract_common()`
     (`horascommon.pl` ~1343-1382) — parses the 4th Rank field ("ex
     CN"/"vide CN"/"ex Sancti/..."/"ex Tempora/...") into a real Commune file
     (or pseudo-Commune), including the Paschal variant ("Cp.txt" if it
     exists). Verified on 2194 real dates (1191 with a real reference to
     resolve, of which 237 in Paschal time exercising the "p" file
     existence test in both directions) — 100% match on the first run. This
     port unlocks the Commune path of `getproprium()`, hence in practice
     `capitulis.pl`/`hymni.pl`/the rest.
     **Ported this time**: `occurrence.getProprium(latin, sectionName, c,
     ctx)`, port of the fallback-resolution heart of `getproprium()`
     (`specials.pl` ~436-505): winner's proper text first, otherwise (only
     if the Commune reference is "ex", or "vide" with `followVide` — Perl's
     `$flag` parameter, always 1 in the `capitulis.pl`/`hymni.pl` calls that
     matter for a daily preview) the Commune file resolved by
     `extractCommon`, chaining up to 5 additional "ex"/"vide" references when
     the current Commune file is itself a pseudo-Commune (a Sancti file, not
     a real "CN" code — real Commune codes never chain further in the
     original). **Not ported**: `tryoldhymn` (legal Hymn fallback — relevant
     only once `hymni.pl` itself is ported), `replaceNdot` (substitution of
     the "N." placeholder by the commemorated saint's name — real text gap,
     left as is for now), the Nocturn/Default-Verse substitution of the
     little hours, `setbuild`/`setcomment` (source traceability, pure
     presentation). Verified against the real
     `getproprium('Capitulum Laudes'/'Oratio', 'Latin', 1)` on 2194 real
     dates × 2 sections (4388 lines) — the local fixture corpus (limited,
     ~400 files, dominated by January) does not cover all a real date can
     touch, so only a match rate is verified (non-regression guard at 25%,
     real observed rate ~32%), same honest principle as the `concurrence()`
     sweep.
     **Ported this time**: `occurrence.previewCapitulumMajor(latin, c, ctx)`
     and its auxiliary `occurrence.gettemporaCapitulumMajor(...)`, port of
     `capitulum_major()`/`gettempora('Capitulum major')`
     (`specials/capitulis.pl` ~5-30, `horascommon.pl` ~1987-2040 reduced to
     the single "Capitulum major" caller) — the Chapter read at
     Lauds/Vespers: winner's proper text via `getProprium`, otherwise
     generic seasonal fallback ("Nat Laudes", "Dominica Vespera", "Feria
     Laudes"...). Verified against the real `capitulum_major()`/
     `gettempora()` on 2194 dates × 2 hours (4388 lines): season name 100%
     (`dayname[1]` — including its already documented "expiry" quirk for
     `sanctoraloffice`, faithfully reproduced by passing it as is rather
     than recomputed), complete text at the same honest ~25-32% rate as
     `getProprium` alone (same corpus limits). **Real porting bug found and
     fixed** while verifying: `getProprium` kept a parasitic end-of-line
     artifact (2 bytes, end-of-section blank) on the resolved text — missing
     `rtrim`, added to both branches (winner and Commune); masked until then
     in the isolated `getProprium` test by its broad match threshold (25%),
     revealed only when chaining to a real caller.
     **Ported this time**: `hymni.pl` —
     `occurrence.previewHymnusMajor(latin, c, ctx)` (port of
     `hymnusmajor()`, ~63-104) and `occurrence.previewVersum(latin, ind, c,
     ctx)` (port of the Versum path of `getantvers()`, ~569-583), plus their
     small auxiliaries `checkMtv`, `hymnShift` (a rare entry of the
     Directorium's yearly transfer table — already ported, reused
     directly), `gettemporaHymnusMajor`, `isHiemalisHymn`. Covers the Hymn
     of Lauds/Vespers and its following Versicle. **Not ported**: the MTV
     "back to simple Hymn" correction (narrow check on the winner's hash
     alone, without Commune fallback — left aside; `name` may occasionally
     keep the MTV suffix "1" where Perl would have reset it), the
     Cistercian "Hac die" override (dead for 1960/1962), the text cleanup
     of `gethymn()` (initial capital "v. ", asterisk removal, stanza red
     letter — pure presentation), the doxology substitution (`gethymn()`
     guards it with `$version !~ /1960/` — **dead for our target**,
     legitimate simplification). Verified against the real
     `hymnusmajor()`/`getantvers()` on 2194 dates × 2 hours — same honest
     ~25% rate as the previous functions of this chain (same corpus limits).
     **Ported this time**: `preces.pl` entirely for Lauds/Vespers —
     `occurrence.decidePreces(latin, item, c, ctx)` (port of `preces()`,
     ~5-65) and its auxiliary `occurrence.checkCommemoratio` (port of
     `checkcommemoratio()`, `orationes.pl` ~7-10), plus
     `occurrence.getPrecesFeriales` for the text. Unlike the previous
     functions of this chain, `preces()` **does not need `getProprium`** —
     entirely autonomous (just direct section reads) — so verified by
     **exact equality** over the whole sweep (2194 dates × 2 hours, 4388
     lines, 100% match on the first run), not just an honest rate.
     **Not ported**: the `$precesferiales` state that `preces()` leaves as
     output for `getpreces()`'s key choice (presentation library, no effect
     on the decision itself), the pre-1955 vigil exception (dead for
     1960/1962).
     **Ported this time**: `orationes.pl` —
     `occurrence.previewOratio(latin, c, ctx)`, port of the heart "find the
     Collect text" of `oratio()` (~16-98): winner's proper Oratio (or
     `OratioW` on a feria of the first week after Pentecost), the
     hour-numbered variant if it exists, otherwise fallback to the Commune
     (numbered then raw), otherwise the winner's alternate-Vespers variant.
     **Not ported**: the Epiphany-octave-Sunday override and the pre-1962
     special Ember-day-at-Vespers case (rare seasonal overrides), the papal
     special case (Common of Supreme Pontiffs), the final "Tempora →
     Sunday" fallback, the "N." name substitution (`replaceNdot`, same gap
     as for `getProprium`), and a redundant second Commune pass of the
     original (it re-tests the same hash already exhausted at the previous
     step, in a different order — can never find anything new, hence
     authentically dead, not just deferred). Verified against a faithful
     copy of `oratio()`'s "find $w" (not the call to the real subroutine,
     which pushes script/rubric elements into a global array out of scope)
     on 2194 dates × 2 hours — same honest ~25% rate as the rest of this
     chain. **Real porting bug found and fixed**: same missing `rtrim` as
     for `getProprium` the previous turn — here on ALL paths of
     `previewOratio` (not only winner and Commune), because this function
     does not call `getProprium` and does its own direct reads; without the
     fix, the match rate fell to 21/4388 (0.5%) instead of ~25%.
   - **Real wiring done**, rather than opening a new piece of `psalmi.pl`:
     `occurrence.today()` now exposes `communeType`/`communeFile`
     (`extract_common` on the final winner, computed once in `finalize()`);
     new small function `occurrence.previewAntLaudes` (trivial composition
     on `getProprium`, no new Perl port to verify since `getProprium`
     already is); `plugin.moon` now uses
     `previewAntLaudes`/`previewCapitulumMajor`/`previewOratio` (with real
     Commune fallback) instead of the simple winner-only
     `previewHourText` — first time the on-screen preview really benefits
     from the Commune fallback built over the last turns, with fallback to
     `previewHourText` if none of the three finds anything (covers
     Matins/little hours, out of scope of these functions).
   - **Real wiring done, again without new Perl porting**: factored the
     construction of an hour preview into `buildOfficePreview(latin,
     result, ...)` (local function in `plugin.moon`, reusable) and called
     the *Today's office…* menu for **Lauds AND Vespers** (each with its own
     `concurrence()` resolution, via two separate calls to
     `occurrence.today()`) instead of Lauds alone as until then — first
     time the visible rendering covers the two major hours this port knows
     how to decide. Fixed along the way: `vespera` in the `c` passed to
     `previewCapitulumMajor`/`previewOratio` was hardcoded to `2` (only
     valid for Lauds); now uses `result.vespera`, the real 1/2/3 value
     decided by `concurrence()` for the current hour. Not visually verified
     (no screen available in that environment) — only the automated test
     suite (56/56, including the "plugin loads and compiles" test) could be
     run; to be confirmed on the real device. **Real bug found and fixed
     right after**: the Vespers wiring above revealed that
     `occurrence.previewAntLaudes` was hardwired to the "Ant Laudes"
     section, called for both Lauds and Vespers — whereas "Ant Laudes" and
     "Ant Vespera" are two *distinct* sections in the real files. Renamed
     `occurrence.previewAnt(latin, c, ctx)`, now reads `"Ant #{c.hora}"`.
     New test explicitly checking that the two hours give different texts
     on the same test Commune file (`Sancti/12-25`, which indeed has both
     sections with different content) — would have caught this bug
     immediately had it existed in the previous turn.
   - **Extended this time**: `occurrence.previewAnt` now carries the real
     antiphon-selection prelude of `psalmi()` (`specials/psalmi.pl`
     ~377-405, not the whole `psalmi()` function — see below what remains)
     — attempt "Ant Vespera 3" in priority at second Vespers of a Duplex,
     then Commune fallback **but only for a real "ex" reference**, never
     "vide": unlike `capitulum_major`/`hymnusmajor`/`previewOratio` (which
     pass `followVide=true` to `getProprium` and let it decide), the
     original at this precise point conditions the call to `getproprium()`
     on `$communetype =~ /ex/` before even calling it — nuance spotted
     while reading and reproduced with a dedicated `followVide=false`.
     Verified against a faithful copy of the prelude on 2194 dates × 2
     hours (including 3640 lines with `vespera==3`, strongly exercising the
     special branch) — same honest ~25% rate as the rest of the chain.
     Remains unported from `psalmi()` (the biggest remaining piece of the
     text engine): the Monastic/Tridentine branches (dead for our target),
     `$antecapitulum` (bilingual text of `concurrence()`'s "a capitulo"
     branch, out of scope), and the final antiphon+psalm assembly
     (line-by-line association).
   - **Ported and wired this time**: the "Psalmi Dominica" substitution
     itself — `occurrence.usesDominicaPsalms(winnerRule, communeRule,
     firstAntiphonLine)` (~412-424) decides whether the day's ferial psalm
     set must be replaced by the Sunday one (`Day0` instead of
     `Day{dayofweek}` in `Psalmi major.txt`); entirely autonomous, verified
     by **exact equality** on 2194 dates × 2 hours (4388 lines, 100% match
     on the first run — same rigour as `decidePreces`). `occurrence.today()`
     now exposes `winnerRule` (already computed in `finalize()`, just not
     returned) so that `plugin.moon` can call this decision and switch the
     day number used for `psalmNumbersForDay`/`previewPsalmody` between
     today and Sunday according to the result — first time this real and
     frequent substitution rule (57% of the sweep's lines) has a visible
     effect on the displayed text.
   - **Ported and wired this time**:
     `occurrence.pairAntiphonsWithPsalmNumbers` (~469-499, "Psalm5
     Vespera" override and Alleluia substitution set aside — presentation,
     not selection) — for each position, the winner's proper antiphon
     prevails if it already carries its own `;;N` marker, otherwise the
     Psalmi major number applies. Verified with synthetic cases rather than
     a real sweep: an attempt at a real Perl fixture revealed two
     test-encoding traps (not porting bugs) — the Latin text of antiphons
     commonly contains literal semicolons (breaking a `;` join), and the
     Psalmi major number field may carry a verse-range annotation like
     `138(1-13)` (not a raw integer — but `psalmNumbersForDay` already
     handles this case correctly by capturing only the digits). Wired in
     `plugin.moon`: the numbers of `psalmNumbersForDay` now go through this
     function before the full-psalm preview, taking the winner antiphon's
     own number into account when it exists.
   - **Wiring bug found and fixed**: `occurrence.previewHymnusMajor`/
     `previewVersum` were already ported and verified (previous turn) but
     never called from `plugin.moon` — spotted by rereading `README.md` to
     update it, not via a test that should have caught it (no e2e test
     covers `buildOfficePreview` itself). Fixed: `buildOfficePreview` now
     calls both right after the Chapter, before the Oratio — the on-screen
     preview finally contains the Hymn and its Versicle. Full suite rerun
     afterwards: 62/62, no regression.
   - **Real wiring done**: `occurrence.decidePreces`/`getPrecesFeriales`
     (ported and verified by exact equality two turns earlier) were never
     called from `plugin.moon`. Fixed: `decideDay`/`finalize` now expose the
     fields `decidePreces` requires and that `result` did not carry yet
     (`isEmberday`, `winnerRankText`, `commemoratioRankText`,
     `commemoentries` — the latter retrieved as 4th return value, so far
     discarded, of `decideCommemoration`/`decideCommemorationTemporal`,
     always today's — same freezing quirk as `sanctoraloffice`).
     `plugin.moon` tries "Dominicales" then "Feriales" (the text displayed
     at Lauds/Vespers is identical in both cases — `getpreces()` routes both
     to the same "feriales $hora" key, verified in `preces.pl` ~82-98 — so
     the trial order has no incidence on the text, only on the decision to
     display it). 62/62, no regression.
   - **Ported and wired this time**: `occurrence.decidePsalm5Override`
     (`psalmi.pl` ~475-499) — the 5th (last) psalm of Vespers can be
     replaced by an explicit directive "Psalm5 Vespera=N"/"Psalm5
     Vespera3=N" in the winner's Rule ("no Psalm5" disables the check); at
     second Vespers (vespera==3), "Vespera3" is tried first, with fallback to
     plain "Vespera" if absent — seen in real corpus files (`Commune/C1.txt`
     carries both, distinct, exactly for this reason). Verified with
     synthetic cases taken verbatim from real Latin corpus files
     (`Commune/C1.txt`, `Commune/C8.txt`, `Sancti/12-28.txt` for "no
     Psalm5") rather than a Perl sweep: a simple three-form text pattern
     filter does not justify setting up a Perl probe. **Not ported**: the
     fallback to the Commune Rule (only tried at a precise depth of the
     recursive `getproprium` chain, `$c eq 4`, not followed by this port)
     and the "VesperaAnte" antecapitulum branch (rare state of
     `concurrence()`, "Vespera a capitulo de sequenti", which this port does
     not build). Wired in `plugin.moon` just after
     `pairAntiphonsWithPsalmNumbers`, only at Vespers and only if a 5th
     position exists. 67/67, no regression.
   - **Ported this time**: `date.monthday(day, month, year, modernstyle,
     tomorrow)` (`DivinumOfficium/Date.pm` ~168-223) — the "MMW-D" key
     (month/week/day) of the end-of-year Sundays numbered by calendar month
     rather than by distance to Easter (Epiphany from August, post-Pentecost
     from October), with the two peculiarities of the 1960 rubrics (the 3rd
     week of October disappears some years, the 2nd of November almost
     always, counted backwards from Advent). Verified by **exact equality**
     against the real `monthday()` on 2214 real samples (1990-2030, all
     months August-December, 9 days of the month per month): 100% match on
     the first run. **Still unwired at that time**: `officestring()`'s
     "monthday merge" that this function feeds merges the text sections
     (Ant/Capitulum/Oratio/...) of the file `Tempora/<monthday>.txt` into
     those of the winner, and adds a "week month" suffix to the displayed
     *name* — but touches no numeric field of the Rank, so affects no
     precedence decision. In other words: it is **not** a candidate to fill
     the honest ~29% gap of `concurrence()` (which is measured on
     winner/rank/vespers, not on text) — rather a piece of sub-project 3
     (text assembly), to be wired into `getProprium`/the previewers a future
     turn, once it is decided where to apply the multi-file merge cleanly
     (it only concerns Epi*/Pent06+ files from August).
   - **Wired this time**: the "monthday" merge above, in
     `occurrence.loadResolvedSections` (hence `readResolvedSection`/
     `getProprium`/all the previewers that depend on it) via two new
     private functions, `isMonthdayEligible` (the `^Tempora[^/]*/(Pent|Epi)`
     test minus `Pent0[1-5]` of `officestring()`) and `mergeMonthday`
     (computes `date.monthday`, loads `Tempora/<monthday>.txt`, copies each
     section except `Rank` into those of the requested file). Deliberately
     **not** wired in `readTemporalRank`/`readSanctoralRank` (which only
     read the Rank field, never concerned by this merge). Verified against
     the real `officestring()` on a real end-to-end case: 22/09/1990,
     `Tempora/Pent15-6` (`date.monthday(22,9,1990,true,false)` = "093-6",
     verified separately) — this file itself has neither `[Oratio]` nor
     `[Ant 2]` (verified by reading the file), so the 10 non-Rank sections
     of the result indeed come from the merge. **Trap encountered and
     solved along the way**: the first attempt gave an empty `Responsory1`
     — dug until finding that the merged section itself contained an
     inclusion `@Tempora/093-0: Responsory7` towards a *second* "monthday"
     file absent from the repository's partial fixture corpus (not a
     porting bug, one more corpus hole, this time at two inclusion levels
     — file copied). 69/69, no regression.

   - **Investigation of the ~29% gap of `concurrence()`**: an autonomous
     Lua script (outside the test suite, `/tmp`, never committed) loading the
     compiled modules directly (without the KOReader harness) categorized the
     sweep's disagreements by nature (winner, rank, vespers, commemoration,
     sanctoraloffice) rather than globally. Result on the 1657 actually
     comparable dates: 1173 matches (70.8%, consistent with the 71% already
     documented), the largest batch of disagreements being "different
     winner" (324/484, ~67% of disagreements). **Dug into one concrete
     example** (30/01/1960, Vespers): our port kept `Sancti/01-30`
     (Ste Martine, Semiduplex 2.2) whereas the real Perl keeps
     `Tempora/Epi4-0(5)` — which could have looked like a real
     `noPrimaVespera`/`decideACapitulo` bug (the next day's Epi4 Sunday
     should normally win at second Vespers). **Root cause found: it is not a
     porting bug** — `occurrence.readTemporalRank` on "Tempora/Epi4-0"
     returns `nil` because this file simply does not exist in the
     repository's partial fixture corpus (~474 files, dominated by January
     — already documented as limited), not in the real corpus. Without
     tomorrow's real rank, `trank2` falls back to 0, which flips
     `decideSanctoralOffice` and skews the rest of the chain for this
     precise date in the probe. **Important conclusion for the future**: the
     ~29% rate of the fixture sweep is confounded by corpus holes (Tempora
     files missing for some weekdays/years), not only by real porting
     differences — any fine categorization of the disagreements must be done
     against the **real complete corpus** (available locally outside the
     repository, in a local checkout of divinum-officium), not
     against the repository's partial fixture, on pain of chasing fixture
     artifacts rather than real bugs. No code change; 68/68 unchanged.
   - **Major correction, direct follow-up to the previous investigation**:
     the same categorized sweep was rerun, but this time with the **real
     complete local corpus** (a local checkout of divinum-officium, `web/www`,
     `Latin` and `Tabulae`) instead of the repository's partial fixture,
     reusing the already committed reference file
     (`concurrence_e2e_reference.txt`, generated against the corrected
     oracle) for expected values. **Result: 2069/2194 dates match exactly
     (94.3%)**, far from the ~29% honest gap documented so far — confirming
     that this figure mostly measured fixture-corpus holes, not real porting
     differences. Remaining real disagreements, categorized: "different
     commemoration" (94), "different rank, winner/vespers ok" (24),
     "different winner" (5, including 3 examples on 8 May of various years
     — probably related to an uncovered Rogation/Ascension), "sanctoraloffice
     alone" (2). Concrete lead not resolved: the 4 "different rank" cases in
     December 1960 (Adv4-1/2/4/5, fourth week of Advent after the 16th) show
     `applyAdventFeriaTweak` applied by our port (giving 4.9) — and an
     isolated Perl probe on `officestring()` for this file/date confirms that
     `officestring()` alone returns **also** 4.9 (so not a bug of
     `applyAdventFeriaTweak` itself) — but the real final result of
     `concurrence()`/`occurrence()` for that day is nevertheless 2.1
     (untweaked) according to the reference fixture. Root cause not yet
     found at that point (a direct `concurrence()` probe failed without a
     clear error — silently empty winner, probably a probe
     environment/globals problem rather than real code).
   - **Root cause of the "rank different" cluster found — and it is our port
     that is right, not the fixture.** `officestring()`'s Advent tweak reads
     `$day`/`$month`/`$year` as **globals** (`our`), never as the local
     parameters of `occurrence($day, $month, $year, ...)` (`my`, hence
     distinct from those globals). In real production, `precedence()`
     assigns these globals (`our ($month, $day, $year) = split('-', $date1)`)
     *before* calling `occurrence()`/`concurrence()`, so the tweak does
     apply. Confirmed by direct probe: `occurrence()` alone, without these
     globals set, returns `2.1`; the same call with the globals set as
     `precedence()` does returns `4.9` — exactly our result. The fixture
     `concurrence_e2e_reference.txt` was therefore manifestly generated by a
     wrapper calling `occurrence()`/`concurrence()` directly, without going
     through `precedence()`, hence without ever setting these globals — an
     oracle-generation artifact, not a reflection of real production
     behaviour. Our port takes `day`/`month`/`year` as explicit parameters
     everywhere (no hidden global), so applies the tweak correctly —
     conforming to the "port, not servile copy" spirit: aim at the real
     production behaviour rather than imitate an oracle artifact. The
     cluster of 24 "different rank" cases is very probably of this nature
     (all Advent week-IV dates after the 16th, pattern verified on the
     typical example, not yet one by one on the 24). No code change — the
     port was already correct; investigation only.
   - **Real porting bug found and fixed**, in the batch of 5 "different
     winner" (the recurring 8 May example): `occurrence()` restricts second
     Vespers (`horascommon.pl` ~224-238, branch `elsif ($hora =~
     /(Vespera|Completorium)/i)`, reached only for today, never for
     tomorrow) — a Simplex office (`srank[2]<2`) has **no** second Vespers
     as soon as a temporal office exists, except the 7-12 January exception
     (Epiphany octave), nor an unguarded "Vigilia" office that year
     (exception of the vigil of S. Lawrence, 9 August). Our port did not
     apply it at all: `decideSanctoralOffice` always compared `srank2` vs
     `trank2` without first emptying `srank` for this case. Confirmed by
     direct probe on the real `occurrence()` (8 May 1962: Lauds keeps
     S. Michael `Sancti/05-08` rank 1.2, sanctoraloffice=1; Vespers switches
     to `Tempora/Pasc2-2` rank 1, sanctoraloffice=0) — our port gave
     `sanctoraloffice=1` at both hours before the fix. Ported
     `occurrence.restrictSecondVespers(srank, sname, trankExists, hora, day,
     month)`, called in `decideDay` just before `decideSanctoralOffice`, only
     when `not is_tomorrow`. **Not ported** (dead for our pure 196x target,
     non-Trident/1955/1963/Monastic, verified by reading each guard): the
     pre-196x "No secunda Vespera" check, the special All Saints case
     pre-1960/Trident at Compline, the Semiduplex 1955/Monastic-Divino/1963
     reduction. Tested with 6 synthetic cases taken from the real case
     (S. Michael/Pasc2-2) plus cases built for each guard (January
     exception, vigil of S. Lawrence, absence of temporal file, Duplex not
     concerned). **Impact measured on the real sweep** (script outside the
     repository, complete corpus): 2069→2094/2194 exact matches
     (94.3%→95.4%). 75/75, no regression.
   - **Investigation on the "different commemoration" batch**: a
     categorized sweep restricted to cases where winner/rank/vespers already
     match (so the difference really concerns the commemoration alone) finds
     **75** cases on the real complete corpus (close to the ~94 estimated the
     previous turn against the partial fixture). Examining about fifteen real
     examples, at least three distinct sub-patterns emerge, none resolved
     yet: (1) **apparent dead field** — empty commemoration path on both
     sides, only `comrank` differs (e.g. 09/01/1960: `1.2` vs `0`) — without
     observable effect since there is no real commemoration to display,
     hence benign in practice but signalling a real computation difference
     somewhere; (2) **different commemoration rank, same path** (e.g.
     19/03/1960, S. Joseph `Sancti/03-19` commemorated on both sides but
     rank `6` for us vs `3.9` for the real Perl) — probable lead:
     `concurrence()` carries a whole set of specific rank adjustments
     ("gives way at 2nd Vespers to a Duplex...", `horascommon.pl` ~777-815)
     on `$rank`/`$wrank[2]`/`$crank`/`$cwrank[2]` that `concurrence.moon`
     does not port at all today — to check whether one of these branches
     (guarded by `divino`/`cist`/`trident` in the version text, to re-check
     whether our "Rubrics 1960 - 1960" string satisfies them) explains this
     precise case; (3) **commemoration present for us, absent for the real
     Perl** (e.g. 24/06/1960, winner `Tempora/Pent02-5`, we commemorate
     `Sancti/06-24` rank 6, the real Perl commemorates nothing) —
     unverified lead, hypothesis of an additional unported restriction
     (perhaps related to the same ~777-815 lines, or to a distinct rule
     still to identify).
   - **Follow-up on precise case (2) (S. Joseph `Sancti/03-19`, comrank `6`
     for us vs `3.9` for the real Perl)**: setupstring/`processconditional`
     hypothesis **ruled out by direct proof** — `Sancti/03-19.txt` indeed has
     3 `[Rank]` lines with different conditions (`;;Duplex I classis;;6.1;;`
     under condition "rubrica 1570 aut rubrica 1617", `;;Duplex;;3;;` under
     "rubrica 1960 aut rubrica innovata", `;;Duplex I classis;;6;;` without
     condition) — enough to legitimately doubt the right branch is chosen.
     Direct probe on the real `setupstring('Latin', 'Sancti/03-19.txt')`
     with `$version = "Rubrics 1960 - 1960"`: returns exactly `;;Duplex I
     classis;;6;;` — **identical to our port**. So the raw Rank reading is
     already correct on both sides; the `6` vs `3.9` difference necessarily
     happens further down the pipeline (`occurrence()`'s own commemoration
     decision, or the `concurrence()` adjustment set already spotted at
     lines ~777-815 but not yet verified branch by branch against our
     version string). **No code change** — lead narrowed (setupstring
     excluded), exact root cause still not found.
   - **Real porting bug found and fixed**, resolving sub-case (2) of the
     previous investigation (S. Joseph `Sancti/03-19`, comrank `6` for us vs
     `3.9` for the real Perl). Root cause: direct probe on the real
     `occurrence()` alone (without `concurrence()`) for 19/03/1960 — S. Joseph
     wins the day itself (`sanctoraloffice=1`, rank 6), commemorating the
     feria `Tempora/Quad2-6` at `comrank=3.9`. `concurrence()` then switches
     the second-Vespers winner to tomorrow's Sunday (`Tempora/Quad3-0`,
     case 6 "tomorrow_outranks" of `decideACapitulo`), demoting S. Joseph to
     a simple commemoration — but the Perl `$comrank` is **never
     recomputed** in that branch: it keeps the value already left by the
     day's `occurrence()` call (3.9, the rank of the day's commemoration,
     not S. Joseph's own rank) — exactly the same "never reassigned" pattern
     already confirmed for `sanctoraloffice`. Our port wrongly recomputed
     `comrank: today.rank` (S. Joseph's rank, 6) instead of `today.comrank`
     (3.9, the frozen value). Fixed in `occurrence.today`'s dispatch of the
     "tomorrow_outranks" case. Tested with a real end-to-end case (real files
     `Sancti/03-19`, `Tempora/Quad2-6`, `Tempora/Quad3-0` copied into the
     fixture). **Impact measured on the real sweep**: 2094→2101/2194
     (95.4%→95.8%). 76/76, no regression.
   - **Deep investigation but not concluded**, on sub-pattern (3)
     (commemoration produced for us, absent for the real Perl — e.g.
     24/06/1960, winner `Tempora/Pent02-5`, Sacred Heart displaced, rank 6; we
     commemorate `Sancti/06-24` (Nativity of S. John the Baptist, Duplex I
     classis, rank 6 too) at rank 6, the real Perl commemorates nothing).
     Traced the real `occurrence()` with temporary debug prints on a working
     copy of the reference file (never committed, fully restored at the end
     — `git diff` verified empty after restoration). Confirmed dynamically
     that `$sname`/`@srank` are **already empty** when the Temporal branch
     computes `climit1960($sname)` — so the `climit1960` reading itself
     (already verified identical to our port a turn earlier) is not the
     cause: something *before* empties `$sname`/`@srank`. But the static
     rereading of the most probable candidate block (`horascommon.pl`
     ~269-297, the big `if/elsif` that empties `$sname`/`@srank` under
     several conditions) with the real values of this case (`trank[2]=6`,
     `srank[2]=6`, Rank text containing neither
     Dominica/Feria/Sabbato/In Octava, `dayofweek=5` not Sunday) gives **all
     four alternatives false** — a contradiction with the dynamic proof. A
     debug print placed just before this precise block (`PRECHECK`) **never
     triggered either** — so either this whole block is not reached for this
     case (gated by a broader condition not identified, e.g.
     `checklatinfile($sfile)` or a mode test further upstream), or my line
     numbers shifted between two successive edits. **Root cause not found**.
     No code change (the external reference file was restored identically).
   - **Follow-up on the 24/06/1960 case — scope narrowed, root cause still
     not found.** Resumed with a single-pass instrumentation (lesson of the
     previous turn). Established with certainty, by direct probe, that:
     (1) `occurrence()` alone, for today (24/6) AND for tomorrow (25/6,
     `tomorrow=1`), gives **identical** results between our port and the real
     Perl (`winner`/`rank`/`sanctoraloffice` — today: `Tempora/Pent02-5`
     rank 6, sanctoraloffice=0; tomorrow: `Sancti/06-24` rank 6,
     sanctoraloffice=1, the feast being transferred by one day by the
     `transfer` table — `directorium.transfered` verified identical two turns
     earlier); (2) the real `concurrence()` finally keeps `Sancti/06-24` as
     second-Vespers winner (`vespera=1`, empty `commemoratio`) — so the
     difference is **entirely located** in the `decideACapitulo` dispatcher /
     the big `if/elsif` of `concurrence()` (`horascommon.pl` ~1014-1100), not
     in `occurrence()`. Trying to spot which of the "case 2" conditions
     (`vespera_sequenti`, tomorrow takes second Vespers) is true with the
     real values (`rank=crank=6`, neither Rule contains "Festum Domini" for
     the concerned candidate), none of the six alternatives seemed true by
     static reading — a debug print just before this `elsif` **never
     triggered either**, so neither case 1 ("nihil de sequenti") nor case 2
     is reached as I spotted them: either an earlier block of the same
     `if/elsif` (not yet precisely identified) captures the case first, or my
     exact block boundaries are still off. **No code change** — complete
     cleanup verified (clean `git status` on the external repository).
   - **Root cause finally localized** for 24/06/1960 — different
     instrumentation technique: rather than inserting `print`s between the
     blocks (fragile, Perl `if/elsif` string syntax), injected a
     `(print STDERR "TRYCASEn...\n"),` as first operand of each condition
     (comma operator, valid in boolean context) on a single copy in one pass.
     Clear result: **case 2** (`vespera_sequenti`, the one that makes
     tomorrow win) triggered — not case 4 the static reading led to expect.
     Dumping the variables really seen by its condition: **`$rank` is empty
     (`""`)**, not `6` as computed by `occurrence()` alone a few lines
     earlier in the same run! `"" < 2` is true in Perl (empty string coerced
     to 0 numerically), which makes the first alternative of case 2 pass
     ("No 2nd Vespers of a Simplex") — a **false positive due to `$rank` not
     reassigned** when `concurrence()` reaches this point, not a real
     precedence rule. `$winner` is also empty at the same instant — so
     `$rank`/`$winner` (the two globals `occurrence()` has just filled for
     TODAY) are apparently cleared or never reassigned between the day's
     `occurrence()` call and this point of the dispatcher — an
     execution-order/reassignment mechanism of globals **not yet precisely
     identified** (candidate: the second internal `occurrence()` call for
     TOMORROW, in which `$rank`/`$winner` are perhaps never reassigned for
     TODAY for lack of dedicated code — consistent with the "never
     reassigned" pattern already met three times for
     `sanctoraloffice`/`comrank`). **Not yet decided how/whether to
     reproduce this in our port**: our port never leaves `rank`/`winner`
     empty at this stage (always explicit numeric values), so either it is a
     real quirk to reproduce faithfully (like the previous ones), or it is a
     sign that our dispatch should rather use a different state at this
     precise point — to be settled before coding anything. **No code change
     this turn**.
   - **Real porting bug found and fixed, resolving 24/06/1960 (and very
     probably most of the remaining batch).** The breakthrough: my previous
     probes of `concurrence()` alone called the function **without ever
     setting `$dayname[0]` beforehand** — in real production, it is always
     `precedence()` that does it (`@dayname = (getweek(...), '', '')`) before
     calling `concurrence()`. Without that, `concurrence()` gave
     inconsistent results (case 2 wrongly triggered, empty `$rank`) that
     cost several turns chasing a false problem. Once `$dayname[0]` is set
     correctly before the call (faithfully reproducing the real contract of
     `concurrence()`), the result becomes clear again:
     `winner=Tempora/Pent02-5, rank=6, vespera=3, commemoratio=Sancti/06-24,
     comrank=0` — case 4 ("vespera_praecedenti", ranks equal) does trigger
     as our port already does, and the ONLY real difference is `comrank`:
     the real Perl gives `0`, our port gave `tomorrow.rank` (6). Root cause:
     the action block of case 4 in `concurrence()` (`horascommon.pl`
     ~1108-1125) assigns `$commemoratio = $cwinner` but **never touches
     `$comrank`** — it keeps the value already left by the day's
     `occurrence()` call (0, since the day's office commemorated nothing by
     itself) — exactly the same "never reassigned" pattern already fixed for
     "tomorrow_outranks" two turns earlier. Fixed: `comrank: today.comrank`
     instead of `tomorrow.rank` in the "vespera_praecedenti" dispatch.
     Verified with the real end-to-end case (real files `Sancti/06-24`,
     `Tempora/Pent02-5` added to the fixture). **Impact measured on the real
     sweep**: 2101→2138/2194 (95.8%→97.4%) — a much bigger jump than
     expected, consistent with the hypothesis that this same bug explained
     most of the remaining "different commemoration" batch. 77/77, no
     regression.
   - **Categorization of the remainder (56 cases, 2.6%) and one fix attempt
     tried then discarded.** On the "different commemoration" batch (31
     cases), found an example (18/03/1960) where the mechanism is the exact
     mirror of the bug fixed the previous turn, but one level deeper:
     `concurrence()` calls `occurrence()` for TOMORROW first, then for
     TODAY; today (`Tempora/Quad2-5`, a simple feria) commemorates nothing
     by itself, and `occurrence()` **never** resets `$comrank` to 0 in that
     case — it therefore keeps the value left by the TOMORROW call (3.9,
     S. Joseph's own commemoration) rather than 0. Confirmed by direct probe
     (with `$dayname[0]` correctly set, lesson of the previous turn):
     `concurrence()` indeed returns `comrank=3.9` for this case. **Tried a
     fix** (`today.comrank` inheriting from `tomorrow.comrank` when nothing
     is found) — **net negative result** on the real sweep (2138→2133, then
     2133 even restricted to the two concerned dispatch branches): the real
     Perl staleness does not follow such a simple rule, and leaks into cases
     where it should not apply (at least one direct counter-example found:
     18/03/1962, where the real Perl expects `comrank=0` but where the same
     rule would have given 3.9). **Fix reverted** (`git checkout` on
     `occurrence.moon`, diff verified empty) rather than committing a net
     regression — in line with the project principle of never fabricating a
     result that "passes" without being truly correct. **No net code change
     this turn.** The real staleness mechanism of `$comrank` remains to be
     pinned down more precisely (perhaps it depends on which branch of
     `concurrence()`'s big `if/elsif` was traversed for TOMORROW, not only
     on whether TODAY found something) — left for a future turn rather than
     forcing a rule that does not hold. The rest of the remainder (the Advent
     ferial "rank" cluster, already confirmed 4 turns earlier as a fixture
     generation artifact — not a real bug) remains stable and needs no
     action.
   - **Identified the only remaining "different winner" case (1/2194)**:
     23/12/2000 — 24/12/2000 falls on a Sunday that year, a rare Advent IV /
     Christmas Eve collision (25 December being a Monday). Our port keeps
     `Tempora/Adv3-6` (Saturday Ember day of Advent) as winner; the real Perl
     makes `Tempora/Adv4-0` (tomorrow's Sunday) win at first Vespers instead.
     A special "Dominica IV Adventus coincides with Christmas Eve" handling
     does exist in the Perl (`horascommon.pl`, `elsif ($month==12 &&
     $day==23)` — but in the `if ($tomorrow)` branch, hence for a completely
     different trigger than ours); the Dec24-is-Sunday collision recurs only
     every 5-6 years. **Scope decision**: left aside for now — a single case
     out of 2194 (0.05%), a real rare calendar collision rather than a
     systemic bug, and fixing it would require finding then porting a very
     narrow specific rule. Not enough value for a turn's budget, compared to
     the 55 other remaining cases (the Advent cluster already confirmed as a
     fixture artifact, and the deeply unstable comrank cluster already
     explored and discarded the previous turn). No code change.
   - **Ported and wired this time** (pivot to a different piece of
     `psalmi.pl`, rather than continuing to dig into `concurrence()`): the
     Alleluia substitution of antiphons in Paschal time (~507-514) —
     `occurrence.decideAlleluiaSubstitution(weekname, hasOwnAntiphon,
     communeType)` (ports `alleluia_required()` + the living guards for
     1960: Paschal time, no genuine "ex" Commune, no proper antiphon of the
     winner — the "Commune == C10" exception and the Trident/Monastic
     guards, dead for our target, not ported),
     `occurrence.applyAlleluiaSubstitution(antiphonLines, formula)` (first
     antiphon replaced by the formula, the 3 following ones emptied to
     their single `;;N` marker, the rest unchanged — the 5-line Monastic
     variant is dead for us), `occurrence.previewAlleluiaAntiphon` (builds
     "Allelúja, * allelúja, allelúja." from the real
     `Psalterium/Common/Prayers` text, not hardcoded — verified identical to
     the real text). Wired in `plugin.moon` just before
     `pairAntiphonsWithPsalmNumbers`. 84/84, no regression.
   - **Ported and wired this time**: `replaceNdot()` (specials.pl ~771-797)
     — the generic "N. and N." placeholder of a Common of several martyrs
     (families C3/C3a/C6b/C7b), replaced by the winner's real names. First
     attempted a "dead in practice" diagnosis (the first 10 grep results all
     fell in an Oratio variant "communi Summorum Pontificum", out of scope)
     — **corrected by rejecting it** after a wider grep: ~15 real corpus
     files (families C3/C3a/C6b/C7b outside the papal variant) do use this
     mechanism, with a simple one-line `[Name]` section on the winner's file
     (e.g. `Sancti/09-19`, "Januárii et Sociórum ejus"). Ported
     `occurrence.replaceNdot(text, name)` (replaces the whole "N. ... N."
     segment by `name`) and `occurrence.previewName(latin, path, ctx)` (reads
     the first line of the `[Name]` section). **Not ported**: the
     `Ant=`/`Oratio=` variant selection on a multi-line `[Name]`. Verified
     end to end on a real case (`Sancti/09-19` + `Commune/C3a-1`, copied
     into the fixture): the substituted text matches the real expected text.
     Wired in `previewOratio` (the only on-screen field where "N. and N."
     appears in practice). 89/89, no regression.
   - **Wired this turn**: the fallback to the commemoration's `[Name]` when
     the winner's is empty (specified above as not wired): `previewOratio`'s
     `c` now also carries `commemoratioPath` (filled by `plugin.moon` from
     `result.commemoratio`); `name = previewName(winnerPath) or
     previewName(commemoratioPath)`. Verified that `previewName` indeed
     returns `nil` (not an empty string) for a file without a `[Name]`
     section (`Sancti/01-01`), a necessary condition for the `or` to fall
     correctly on the fallback. 90/90, no regression.

4. **KOReader rendering** — menu, date/hour selection, display of the
   assembled text. **Started**: `Breviarium.onShowToday` factored into
   `Breviarium.showOfficeForDay(dayOffset, title)`, reused by two new menu
   entries, *Yesterday's office…*/*Tomorrow's office…* (`dayOffset` ±1,
   computed via `os.time!`/`os.date` — pure calendar arithmetic for
   presentation, outside the ported engine, which continues to receive only
   an explicit day/month/year as before). No new unit test written (nothing
   new to verify against the Perl: the underlying engine, already tested, is
   called identically for a different date); full suite rerun for
   non-regression: 84/84.
   - **Continued**: extracted the common core into
     `Breviarium.showOfficeForDate(day, month, year, title)`, of which
     `showOfficeForDay` is now only a small offset computation around it;
     added *Choose a date…*, using KOReader's already provided
     `DateTimeWidget` (`ui/widget/datetimewidget`, no custom component to
     write or maintain) to enter a free date. No new test (same reasoning as
     above); full suite 84/84 after recompilation.
   - **Small improvement**: the `TextViewer` title now includes the effective
     date ("Today's office — 2026-08-30" instead of just "Today's office"),
     useful for *Yesterday's/Tomorrow's office…* and *Choose a date…* where
     guessing the displayed date otherwise required computing the offset
     yourself. `os.date("%Y-%m-%d", os.time{day,month,year,hour:12})` — noon
     chosen to avoid any DST/timezone side effect on the conversion.
     90/90, no regression.
   - **Real rendering gap found and fixed**: the commemoration text, in
     `buildOfficePreview`, went through `occurrence.previewHourText` alone —
     which reads "Ant Laudes" (never "Ant Vespera", not hour-aware) and
     "Oratio" **directly on the commemoration's file, without any Commune
     fallback**. Now the oration is the only part of a commemoration actually
     prayed, and a commemoration candidate coming from a Common (`ex`/`vide`)
     often has no proper `[Oratio]`. Added a second call,
     `occurrence.previewOratio` with a `c` built for the commemoration (its
     own `extract_common` on the 4th field of `commemoratioRankText`,
     already computed by `finalize` — no new Perl port needed, just the right
     composition of already verified functions), added only if
     `previewHourText` did not already find an `[Oratio]` itself (no
     duplicate). Manually verified on a real case (`Sancti/03-19` as
     commemoration of 19/03/1960) that the `commemoratioRankText` field and
     the call chain without error. No new unit test (composition of already
     tested functions, `plugin.moon` side only, same convention as previous
     turns); 90/90 after recompilation.
   - **Real bug found and fixed**, spotted while digging into
     `previewHourText` during the previous review: the function hard-read
     "Ant Laudes"/"Capitulum Laudes", whatever `ctx.hora` — whereas "Ant
     Vespera"/"Capitulum Vespera" are real distinct sections of the corpus
     (verified: `Capitulum Vespera` exists in 6 real files of the complete
     corpus). Concrete result: the Vespers preview of the winner (fallback
     when none of the rich previewers finds anything) and of the
     commemoration silently displayed the Lauds text, or nothing at all if
     Lauds had none. Fixed: `hourPreviewSections(hora)` now builds
     `{"Ant #{hora}", "Capitulum #{hora}", "Oratio"}`, with fallback to
     `"Laudes"` if `ctx.hora` is absent (an existing caller does not always
     pass it). Verified with a real file of the complete corpus
     (`Sancti/12-12r-america.txt`, copied into the fixture) which indeed has
     the two distinct Ant/Capitulum pairs — new test confirming that at
     Vespers, `Capitulum Vespera` appears and `Capitulum Laudes` does not.
     91/91, no regression. Remaining: rich layout (beyond the current simple
     concatenated text).
   - **Small defensive bug fixed**: `preces_c` (the `c` passed to
     `decidePreces`) used the MoonScript shortcut `:version`, which
     references a local `version` — non-existent in `buildOfficePreview`
     (only the constant `VERSION`, uppercase, exists); `preces_c.version` was
     therefore silently `nil` since its introduction. Without observable
     consequence today (`decidePreces` never reads `c.version`) but a real
     latent trap if the function were to use it one day. Fixed to
     `version: VERSION`. No other orphan `:version` found in `plugin.moon`.
     91/91, no regression (unchanged behaviour, dead field before and after).
   - **Small layout change**: the `TextViewer` displaying the office now
     passes `text_type: "book_info"` — one of the widget's known native keys
     (text justified by default, unlike `"general"`) rather than a custom key
     (the widget indexes `text_type` without a net from the first display,
     so an unknown key crashes). Assumed and documented compromise: this
     shares the justified/font-size setting remembered with the other "book
     info" viewers of KOReader if the user modifies it via the gear icon —
     acceptable for a simple display setting. 91/91, no regression.
   - **Correction of an inaccurate statement**, on `previewName` (ported two
     turns earlier): the comment said "no real case found in the corpus" for
     the `Ant=` variant, whereas a wider grep indeed finds **16**
     (e.g. `Sancti/04-04.txt`: `[Name]` carries "Isidórum" then
     "Ant=Isidóre"). Verified that this does **not** call the already
     written code into question: a grep for a literal `Oratio=` line (the one
     that would really change `previewName`'s output in the Oratio context,
     the only wired one) gives **zero** results in the whole corpus — so the
     "first line" reading remains proven correct for any real Oratio usage,
     including on these 16 files; the `Ant=` variant would only concern a
     future caller in antiphon context, not yet wired. Comment corrected
     (code unchanged, no test to rerun).
   - **Lead "wire `Ant=` into `previewAnt`" definitively closed, without
     wiring — verified useless.** Grep on the whole complete corpus for an
     `[Ant Laudes]`/`[Ant Vespera]` section (or any other `[Ant ...]`)
     containing "N. ... N.": **zero result**. The placeholder "N. and N."
     appears, in the whole real database, **only** in
     `Oratio`/`Responsory` sections — never in an antiphon. Wiring
     `replaceNdot` into `previewAnt` would therefore have strictly no
     observable effect on a real file: the `Ant=` variant of the 16
     multi-line `[Name]` exists in the corpus, but nothing would ever trigger
     it via this path. Closed without code modification — the lead
     identified the previous turn was not a real priority, just a
     theoretical gap never met in practice.
   - **Real information displayed**, until then computed but never shown:
     `result.duplex` (Simplex/Semiduplex/Duplex, `decideDuplex`) and
     `result.isEmberday` (`emberday`) are used internally by `decidePreces`
     for several turns but appeared nowhere in the text displayed on screen
     — real basic liturgical information (the day's class) totally absent
     from the preview. Added to the "Winner: ... (rank N, class)" title via
     `DUPLEX_LABELS`, and an "Ember day (Quatuor Tempora)" line when
     `isEmberday` is true. No new test (pure presentation of already
     computed and already verified fields — `decideDuplex`/`emberday` have
     their own tests in `occurrence.moon`). 91/91 after recompilation, no
     regression.
   - **Other real information displayed**: the header showed until then the
     raw file path of the winner/commemoration (e.g. "Winner:
     Tempora/Quad3-0") instead of the real liturgical name ("Dominica III
     in Quadragesima") — yet already present in
     `result.winnerRankText`/`commemoratioRankText`'s first field
     (`Name;;Class;;Rank;;Extra`, convention already used everywhere else in
     `occurrence.moon`), just never extracted on the `plugin.moon` side.
     Added `officeName(rankText, fallbackPath)` (fallback to the path if the
     name field is empty), used for the winner, the commemoration and the
     "--- Commemoration: ... ---" section header. Manually verified on a real
     case (19/03/1960: `Tempora/Quad3-0` → "Dominica III in
     Quadragesima"). No new test (same reasoning: pure presentation of an
     already verified field). 91/91, no regression.
   - **Correctness question verified, no change required**:
     `result.vespera == 2` means "no second Vespers at all" for the winning
     office — if `plugin.moon` nevertheless displayed a Vespers section in
     that case, it would be misleading (liturgical text for an hour
     canonically not said that day). Verified on the real sweep
     `concurrence_e2e_reference.txt` (2194 real dates, `hora="Vespera"`):
     **zero** occurrence of `vespera == 2`. Consistent with `concurrence()`'s
     logic: called for Vespers, it always resolves *who* has second Vespers
     (`vespera` ends at 1 — the winner becomes tomorrow's — or 3 — the
     winner keeps its own); `vespera == 2` is only possible for
     `occurrence()` alone, never as the final result of `concurrence()`. So
     nothing to fix in `plugin.moon` for this case — dead in practice for
     this entry point, not just not yet encountered. No code change.
   - **Presentation cleanup, in two stages (this turn and the previous
     one).** First spotted that each psalm's text starts with a literal
     "!Psalmus N" — an internal marker of the Perl scripting engine
     (faithfully reproduced in `occurrence.previewPsalm`, verified against a
     real `psalm()` probe, so **do not touch** this function), which real
     production cleans in a final rendering step this port does not
     implement. Generalizing: spotted the same kind of leak for the oration
     ("$Per Dominum."/"$Qui tecum..." — the conclusio of `orationes.pl`'s
     `delconclusio()`, not ported: this port shows each oration's own
     conclusion as is rather than deduplicating consecutive conclusions as a
     fully assembled hour would) and for the chapter (the scriptural
     citations "!Prov 8:34-35" of the real corpus, seen earlier this
     session). **Replaced the previous turn's targeted fix** by a single
     general cleanup, `stripScriptMarkers`, applied once at the very end of
     `buildOfficePreview` on the complete assembled text rather than
     scattered per field — removes `!`/`$`/`&` at line start (never
     legitimate Latin prose), without touching the already verified
     functions of `occurrence.moon`, which keep producing this faithful
     intermediate text. Manually verified on a text combining the three
     markers. 91/91, no regression.
   - **More serious discovery**, digging into why `&` deserved to be in
     `stripScriptMarkers`: the file `Psalterium/Special/Major Special.txt`
     (the one read by `occurrence.getPrecesFeriales`) shows that the
     `[Preces feriales Laudes]`/`[Preces feriales Vespera]` sections contain
     **almost only macros** (`$Kyrie`, `$rubrica Pater secreto`,
     `$Pater noster Et`, `$Preces feriales Laudes`, `$Domine exaudi` — five
     lines, all prefixed `$`, no real prayer text).
     `occurrence.getPrecesFeriales` reads this text faithfully (correctly
     ported, verified — the problem is not there): the source content itself
     is only a list of directives for a script execution engine this port
     never built. Even removing the `$` (via `stripScriptMarkers`), the
     result would remain directive names ("Kyrie", "Pater noster Et"...),
     not real Preces text — unlike the Oratio/Chapter, where real Latin
     prose remains once the marker is isolated and removed. **Fixed
     honestly**: `plugin.moon` no longer tries to display this
     non-functional text — just a mention "Preces (said today — full text
     not yet assembled by this port)" when the decision says the Preces are
     said, without pretending to have the real content.
     `occurrence.decidePreces` (the decision) remains unchanged and correct;
     it was `occurrence.getPrecesFeriales`'s direct use as final text that
     was the real design error, silent until this turn. 91/91, no
     regression.
   - **Yet another leaked marker found and added to `stripScriptMarkers`**:
     real hymns of the corpus often carry an anchor tag `{:un-id:}` stuck
     directly in front of their own first verse (e.g. `Commune/C1.txt`:
     `{:H-AeternaChristi:}v. Ætérna Christi múnera,...` — 24 real files
     touched in the whole corpus). Not covered by the existing "line-start
     marker" pattern since stuck to the text, without a newline. Added
     removal of `{:[^}]*:}` anywhere in the assembled text (not only at line
     start). Manually verified on a real example. 91/91, no regression.
   - **The biggest of the series, found this turn: the "/:X:/" marker of
     `handleverses()` (`horasscripts.pl` ~145-151) — present on ALMOST EVERY
     VERSE of EVERY displayed psalm**, not a rare case like the previous
     ones. `formatVerseLine` (already ported and verified, faithful to
     `handleverses()`) wraps the verse number/parenthetical rubric in this
     marker — a hint for the real web rendering layer (verse numbers in
     superscript), without equivalent in this text-only port. Verified on
     the real fixture (`psalm_reference.txt`): every psalm is riddled with
     it, e.g. `/:50:3a:/ Miserére mei...`. Unwrapped to plain text rather
     than shown with its raw delimiters: `"/:50:3a:/ Text"` becomes
     `"50:3a Text"`. **Two passes necessary**: `handleverses()` deliberately
     double-wraps the sub-verse markers `(N)` (quirk already documented
     elsewhere in this port as faithfully reproduced) — a single pass would
     have left an internal `/:...:/` on those cases; verified with the real
     example `/:/:(13):/:/ quia exaltátum...` → `(13) quia exaltátum...`
     after the two passes. Overall much more readable result: a displayed
     psalm now looks like real liturgical text with verse markers, rather
     than raw markup. 91/91, no regression.
   - **Another real marker found and fixed**: real hymns use a line
     containing only `_` as stanza separator (e.g. `Commune/C1.txt`,
     "Hymnus Vespera": four lines, `_` alone, four lines, `_`... — 25 files
     in `Commune/` alone). Displayed as is, it looks like stray punctuation;
     turned into an empty line instead — which is what it structurally
     means. `\n_\n` → `\n\n`. Manually verified that the stanzas of a real
     hymn now display well separated. 91/91, no regression.
   - **Last marker found and fixed, in the antiphons**: a real antiphon
     often carries its own `;;N` (or `;;N(range)`) psalm-number marker at the
     end of the line — e.g. `Sancti/01-01.txt`'s "Ant Laudes": "O admirábile
     commércium: ...;;109". `occurrence.pairAntiphonsWithPsalmNumbers`
     already reads this marker to choose the day's real psalm number (intact
     logic, applied BEFORE this cleanup, on raw `ant_text`) — but the marker
     remained visible in the antiphon block shown to the user. Removed at
     end of line (`;;digits/parentheses/hyphen` up to the newline or the end
     of the text). Manually verified, including the case with verse-range
     annotation (`;;138(1-13)`). 91/91, no regression.
   - **Closing pass on the cleanup series.** Verified three things before
     stopping this lead: (1) the `Name` field of the `Rank` (the one
     `officeName` uses for the header) is clean over the whole corpus —
     grep for any field name starting with `!`/`{`/`$`/`&`/`_`: zero result;
     (2) the commemoration text (`comm_parts`, assembled separately) indeed
     goes through the same final `stripScriptMarkers` call as the rest — no
     code path bypassing it; (3) no other
     `!`/`{:...:}`/`/:...:/`/`_`/`;;N` marker found during a new pass over
     the already covered sections (Ant, Capitulum, Oratio, Hymnus, Versum).
     Lead closed for now, for lack of a new real case to fix — no code
     change.
   - **Office title invisible in night mode (reported by the user),
     reproduced and fixed.** Reproduced with the emulator under Xvfb
     (private KO_HOME, `night_mode = true`): `<span
     class="c">Completorium` displays in `#800000` on black (1.9:1). Cause,
     in KOReader and not in the plugin: `frontend/document/credocument.lua:835`
     passes night-mode inversion as "invert images"; `base/cre.cpp:3794-3796`
     derives `invert_colors` from it (the 7th argument never being provided)
     and `:3812` applies it to the colour buffer; crengine then pre-inverts
     every non-grey colour (`lvtextfm.cpp:6619`, `invertNonGrayscaleColor`
     defined `lvdrawbuf.h:457-466`) so that the full-screen inversion
     (`base/ffi/framebuffer.lua:476-490`) renders the original colour.
     Coloured text therefore keeps its *declared* colour: a dark brown stays
     dark on black. The 8 bpp path (e-ink) does not call `setInvertColors`
     (`else` branch of `cre.cpp:3834`) and inverts normally — but a single
     stylesheet serves both, hence a set of medium-luminance colours rather
     than those of `s.css`: `.c`/`.m` `maroon` (#800000, relative luminance
     0.046) → `#c05050` (0.176 → ≈4.6:1 on white, ≈4.5:1 on black), `.rb`
     `blue` → `#6b6bd6` (class never emitted, safety net). `red` (#FF0000,
     0.21) and `gray` (0.21) are already readable at night and remain
     unchanged — verified by measuring the pixels of the captures (red
     `#F40000` on black, ≈5.2:1). Test added (spec/unit, "office styling"):
     every colour of `OFFICE_CSS` must keep a relative luminance ≥ 0.15;
     verified it indeed fails on `maroon`. Before/after day/night captures in
     the scratchpad (`sonde-nuit/`).

## Bugs noted in the Perl source (to be dealt with later — never published without agreement)

The goal of this port is a *correct* breviary, not bug-for-bug compatibility
with the Perl. The following bugs, spotted in the reference code during
porting, are recorded here for later decision (fix them in our port and/or
propose a fix upstream) — **nothing is opened/published on the upstream
repository without explicit prior validation**.

- **`DivinumOfficium/SetupString.pl`, predicate `summorum pontificum`**:
  `shift =~ /194[2-9]]|195[45]|196/` — the first alternative term contains a
  superfluous `]` outside a character class, which becomes an unwanted
  literal character. Observable result: this branch ("1942" to "1949") never
  matches any real version (none contains a `]`), only the "1954/1955" and
  "196x" branches remain operative. Current port (`condition.moon`,
  `summorumPontificum`): reproduces this behaviour **identically** (the
  mini-sample of versions concerned by this predicate anyway includes no
  1942-1949 version in the retained scope — 1960/1962 rite only — so no
  impact on the target output; to fix if/when a pre-1954 version is ever
  supported).
- **`horas/horascommon.pl`, `concurrence()`, clause `$weekname =~
  /Pasc[07]/i`** (line ~875): `$weekname` is assigned **nowhere** in all of
  `horascommon.pl` (grep verified) — the rest of the file systematically
  uses `$dayname[0]` for this notion. This clause is therefore dead in
  production (always `undef`, never "Pasc0"/"Pasc7"). Current port
  (`concurrence.moon`, `noPrimaVespera`): reproduces this behaviour
  identically (the port's `weekname` field is never filled by callers for
  now); to fix upstream probably by replacing `$weekname` by `$dayname[0]` —
  real impact to be assessed (potentially changes the result for the days of
  the Paschal/Pentecost octave).
- **`horas/horascommon.pl`, `occurrence()`, `my $weekname = $dayname[0]`
  on the "today" side** (line ~58, not to be confused with the bug above —
  here it is indeed the *local* variable `my $weekname` of `occurrence()`,
  correctly used just after to build `$tday`/`$tfile`). Found while tracing
  why this turn's `concurrence()` wiring matched only ~66% of real dates:
  `concurrence()` calls `occurrence(...,tomorrow=1)` **before**
  `occurrence(...,tomorrow=0)`; the `$tomorrow` branch computes `$weekname`
  by a fresh `getweek()`, but the "today" branch reads it from `$dayname[0]`
  — and `occurrence()` reassigns `@dayname = @officename` at the end of
  execution (line ~727). Result: the FIRST call (tomorrow) overwrites
  `@dayname` with **tomorrow's** week name just before the SECOND call
  (today) reads it back — so the temporal file of the day itself is resolved
  with tomorrow's week name as soon as the two differ (not only at week
  boundaries). **Confirmed as a real production bug** (not an artifact of my
  isolated test harness): the `@dayname` pre-filling done by `officium.pl`
  before calling `concurrence()` suffers exactly the same overwrite by the
  first internal call. Current port (`occurrence.decideDay` in
  `occurrence.moon`): computes the week name freshly and correctly for each
  day handled (never this confusion) — verified by patching a local copy of
  `horascommon.pl` (`$weekname = getweek($day,$month,$year,0)` instead of
  `$dayname[0]`) and re-comparing: the match rate goes from 66% to 71% on
  2194 real dates. Probable upstream fix: replace `$weekname =
  $dayname[0];` by a fresh `getweek()` call, as the `$tomorrow` branch
  already does.

## Architectural improvement considered for later: occurrence/concurrence table

`occurrence()`/`concurrence()` (`horascommon.pl`) rely in places on special
cases written "by hand" per year/date (e.g. the special vigil of S. Matthias
case in a leap year already ported in `occurrence.resolveFiles`, or the
Advent/Lent adjustments in `officestring`) rather than on a generic computed
occurrence/concurrence table. Eventually, consider designing a clean generic
data structure (rather than reproducing these patches one by one during
porting) that would cover these cases by construction. If so, note along the
way any upstream improvement that would follow, for later proposal as
issue/PR — **never published without explicit prior validation**, as for the
bugs above. Not yet investigated in detail; to dig when
`concurrence()`/`precedence()` are addressed (they have been since; the idea
remains open).

Each sub-project 2+ will have its own design/plan when reaching it; they will
rely on the Perl fixtures (`t/`, `regress/`) of the source repository as
correctness oracle.

## Sub-project 1: data retrieval and caching

### Source and method

Download of the zip archive of the repository branch:
`https://github.com/DivinumOfficium/divinum-officium/archive/refs/heads/master.zip`
by default (`fetch.ZIP_URL`), configurable at runtime
(`fetch.setZipUrl`, stored in `settings.lua` as `repo_zip_url`; the user's
emulator points it at jperon's fork, see
`docs/agents/verification.md`) — one HTTP request, no git dependency.
Extraction via `ffi/archiver.lua` (libarchive binding already embedded in
KOReader — no external dependency).

**Revision (30/08): SQLite storage, not loose files.** The complete corpus
contains several thousand small files; extracting such a number onto an
e-reader's storage is slow (direct experience on another "calendar" plugin).
The zip entries are therefore read directly in memory
(`Reader:extractToMemory`, never written loose to disk) and inserted into a
single SQLite database (`store.sqlite`, via `lua-ljsqlite3`, already embedded
by KOReader and used by `frontend/cachesqlite.lua`) — one `(path, content)`
row per file. The database is now built file by file
(`store_sqlite.openBuilder`, `fetch.buildFromZip`) rather than in bulk: the
old bulk build failed with "not enough memory" on the Kobo
(`store_sqlite.buildSqlite(db_path, entries)` remains the in-memory variant).

**`store.moon` abstraction**: all data accesses (`office.checkLatinFile`,
`directorium`, `occurrence`) go through a small interface
`{ :read(path), :exists(path) }` rather than raw directory paths — two
implementations: `store.fs(dir)` (filesystem, used in test/dev) and
`store.sqlite(db_path)` (production). The deliberate purpose of this
indirection: a future storage-backend change (finer relational schema,
custom binary format, etc.) must never again require reworking
`office.moon`/`directorium.moon`/`occurrence.moon` — only `store.moon` and
`fetch.moon` change.

**Track kept for later (not implemented)**: the current schema
(`files(path, content)`) remains a key→blob storage — each read re-triggers
the full `setupstring.parseFile` parsing of the whole file. A
`directorium_entries(subject, version_or_file, key, value)` table
pre-parsed at fetch time (for the Kalendaria/Tempora/Transfer/Stransfer
files of `Tabulae/`, which are already simple key=value tables) would avoid
re-parsing text at runtime for these precise lookups, really using SQLite as
an indexed database rather than a simple blob store. Not done for now so as
not to mix this refactor with the SQLite migration itself.

### Location

```
DataStorage:getDataDir!/breviarium/
├── cache/download.zip       -- downloaded archive (deleted after reading)
├── data/current.sqlite3     -- active SQLite database (path TEXT PRIMARY KEY, content TEXT),
│                                replaced atomically (built in
│                                data/current.tmp.sqlite3 then renamed)
└── settings.lua              -- { fetched_at = ..., content_length = ... } via LuaSettings
```

### Interface of the `fetch.moon` module

- `fetch.currentDbPath!` → path of `data/current.sqlite3`, or `nil` if no
  local data.
- `fetch.status!` → `{ fetched_at, content_length }` or `nil`.
- `fetch.update(progress_callback)` → downloads the zip to
  `cache/download.zip`, reads each entry in memory (`ffi/archiver`
  `Reader:iterate!` + `extractToMemory`), builds
  `data/current.tmp.sqlite3` via `store_sqlite.openBuilder`/
  `fetch.buildFromZip`, then replaces `data/current.sqlite3` by an atomic
  rename once the build is complete, returns `true` or `nil, message`. Uses
  `Trapper` to allow cancellation and show progress, like
  `vatican.koplugin`.
- Network handling: checks `NetworkMgr`, timeouts via `net.moon` (reused/
  adapted from the `vatican.koplugin`/`corpusthomisticum.koplugin` pattern).

### Menu

A *Breviarium* menu item with a data sub-item (*Depromere data…* when no
data is present, then *Renovare data (hodie parata)* and its variants;
manual download only, no automatic background task) showing the date of the
last synchronization and triggering `fetch.update`.

### Tests

Busted spec (`spec/`, following the repository convention — cf.
`custom_plugins/*/spec`):
- mock HTTP responses (`net.get` stubbed) for `fetch.update` (success,
  network failure, corrupt zip, extraction).
- test that `fetch.currentDir!` returns `nil` without local data and the
  right path after a simulated `fetch.update` on a real small test zip.

### Out of scope (sub-project 1)

No reading/interpretation of the extracted content — only bringing it onto
disk reliably and verifiably offline. That is sub-project 2's object.

## Sub-project 5: Office of Matins (lessons, responsories, invitatory) — step-by-step plan

Decided (2026-08-30, on explicit instruction): Matins enters the current
scope rather than staying indefinitely out of scope. Survey done: the real
engine (`specmatins.pl`, 1634 lines, ~25 functions: `invitatorium`,
`hymnusmatutinum`, `nocturn`, `psalmi_matutinum`, `lectio` (~650 lines
alone), `responsory_gloria`, `tedeum_required`, etc.) is of a magnitude
comparable to everything already ported for Lauds/Vespers
(`occurrence`/`concurrence` + `specials.pl`) — **not a minor addition**.
Another constraint discovered: as for the Preces feriales, several pieces
depend on a macro template (`Psalterium/Invitatorium.txt`, substitutions
`$ant`/`$ant2`/`&Gloria`) that the unported script engine must normally
resolve — so each function touching such a template will have to be verified
by the same method as `previewPrecesFeriales`: real output rendered via
`standalone/tools/epubgen2/EofficiumXhtml.pl` (see above,
`nix-shell -p perl perlPackages.CGI`), not only by an isolated Perl probe.

Planned steps (to be handled one at a time, each verified against the real
Perl before moving to the next — no "big bang"):

1. **Invitatory** (`invitatorium`, ~86 lines) — the most autonomous:
   choice of the antiphon (`Ant.`/`Ant2.`) and of psalm 94 according to the
   liturgical day, without depending on the lessons. Data decision directly
   portable (like `decideDay`); assembly of the final text will go through
   the `Psalterium/Invitatorium.txt` template, hence epubgen2 verification
   needed for the text part.
2. **Hymn of Matins** (`hymnusmatutinum`) — probably largely reusable via
   the already ported `previewHymnusMajor` infrastructure (same
   section-name/Commune-fallback patterns).
3. **Nocturns and psalms of Matins** (`nocturn`, `psalmi_matutinum`, ~213
   lines) — psalm selection per nocturn (1 on ferias, 3 on Sundays/nine-lesson
   feasts), probably the piece closest to what already exists for
   Lauds/Vespers (`psalmNumbersForDay`/`previewPsalm`).
4. **Lessons** (`lectio`, ~650 lines, `lectiones`,
   `matins_lectio_responsory_alleluia`, `lectiones_ex3_fiunt4`) — the heart of
   the sub-project: selection of the 3 or 9 lessons according to the day's
   rank (Scripture on ferias; Scripture + patristic homily + hagiography on
   Sundays/feasts), handling of the special Christmas/Epiphany lessons,
   contraction for Semiduplex (`lectiones_ex3_fiunt4`). The riskiest piece:
   will probably need several turns, each verified.
5. **Responsories** (`responsory_gloria`,
   `matins_lectio_responsory_alleluia`) — selection of the responsory
   associated with each lesson, Paschal alleluia, conditional Gloria Patri.
6. **Te Deum** (`tedeum_required`) — simple condition (day of sufficient
   rank, outside Advent/Lent except exceptions), fixed text (candidate for a
   verified hardcoding like `PRECES_FERIALES_TEXT`, invariant universal
   text).
7. **Absolutions and blessings** (`get_absolutio_et_benedictiones`) — text
   largely fixed per lesson (1 to 9), also a candidate for verified
   hardcoding rather than a complete port of the template.
8. **Wiring into `plugin.moon`**: new "Matutinum" tab/section in
   `buildOfficePreview` or separate preview, once bricks 1-7 are available.

Each step follows the already established method: port the decision logic
into `occurrence.moon` (or a new `matutinum.moon` module if the size
justifies it — to be settled at step 1 according to how many functions
accumulate), write busted tests against real Perl fixtures (throwaway probe
or `epubgen2`), honestly document what is/is not ported at each turn, never
a guessed value.




