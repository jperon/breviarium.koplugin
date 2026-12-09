# One-year audit (2026) — chanted vs. text pieces

Working list for "complete sung Office". Historical measurement of 07-12-2026
(production database): 365 dates × 8 hours, 243,683 pieces, 71,209 placeholder
engravings, 303 s (≈ 5 min), no error. Raw output: `tmp/audit-2026.tsv` /
`.err` (throwaway).

Measurement of 07-12-2026 on the **test database**
`…/scratchpad/office-var.sqlite` (contains `invitatorium_indications`,
H450 → 14094, etc.), before/after resolving the indications: 365 dates ×
8 hours, 242,807 pieces, 74,243 then 74,281 placeholder engravings, 288 s then
367 s, no error (`tmp/audit-2026-avant.tsv` / `.err`,
`tmp/audit-2026-apres.tsv` / `.err`, throwaway). The two passes are comparable:
only the invitatory tone choice changed between them.

Method: `dev-tools/cantus_probe.moon --audit` generates each day's office like
`plugin.moon:showOfficeForDate`, runs the **real** three passes of `html.moon`
(invitatory, psalmody, cantus) with a stub at `render_png` (no PNG written),
and counts what the user actually sees: a `<div class="cantus">` token =
chanted, otherwise = text. The causes are leads, to be confirmed on an isolated
date (cf. `docs/agents/verification.md`).

## By genre

Before/after comparison on the test database (the production database lacks
the indications table: it stays at 64,903 / 243,683 chanted, 26.6%,
measurement of the morning of 07-12-2026).

| genre | chanted before | text before | total | % before | chanted after | text after | % after | Δ chanted |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| antiphon | 9,330 | 571 | 9,901 | 94.2 | 9,330 | 571 | 94.2 | 0 |
| hymn | 2,465 | 368 | 2,833 | 87.0 | 2,465 | 368 | 87.0 | 0 |
| invitatory | 966 | 4,440 | 5,406 | 17.9 | 2,664 | 2,742 | 49.3 | **+1,698** |
| short responsory | 1,752 | 19 | 1,771 | 98.9 | 1,752 | 19 | 98.9 | 0 |
| long responsory | 0 | 0 | 0 | 0.0 | 0 | 0 | 0.0 | 0 |
| versicle | 30,284 | 0 | 30,284 | 100.0 | 30,284 | 0 | 100.0 | 0 |
| psalm/canticle | 13,024 | 169,479 | 182,503 | 7.1 | 13,024 | 169,479 | 7.1 | 0 |
| formulas | 10,109 | 0 | 10,109 | 100.0 | 10,109 | 0 | 100.0 | 0 |
| **TOTAL** | **67,930** | **174,877** | **242,807** | **28.0** | **69,628** | **173,179** | **28.7** | **+1,698** |

Per hour (test database): only Matutinum moves, from 14,049 / 63,684 chanted
(22.1%) before to 15,747 / 63,684 (24.7%) after. The seven other hours are
unchanged: Lauds 23.6%, Prime 39.6%, Terce 30.7%, Sext 30.1%, None 29.1%,
Vespers 26.1%, Compline 35.6%.

Reading: the low total comes almost entirely from psalms/canticles, rendered
in pointed text **by choice of the Office** (LU pp. 112-117), not from a gap
in the database. Versicles and formulas are fully chanted; short responsories
at 99%. The gain of the pass after resolving indications is entirely in the
invitatory (966 → 2,664 chanted pieces, +31.4 points): antiphons carrying a
resolved H###/W### code now call their precise tone instead of going through
the mode filter. The other work items remain the unmatched invitatory
(2,742 pieces in text) and the antiphons of Compline / Advent missing from the
database.

## The 30 most frequent texts left in text

Text = normalized incipit (90 characters); `date` = one of the occurrences
(arbitrary when the text recurs every day); `occ.` = number of occurrences in
the year. Likely cause: `absent from the database` (no hit), `variant`
(present in the database but unmatched: invitatory tone undetermined),
`Office choice` (pointed verse, not an expected score). No entry of this top
list comes from the cutting; responsories in parts are covered elsewhere
(`docs/agents/cantus.md`, "Known limits").

| # | text | genre | hour | date | occ. | likely cause |
|---:|---|---|---|---|---:|---|
| 1 | gloria patri et filio et spiritui sancto | psalm/canticle | Matutinum | 2026-09-29 | 16355 | Office choice (pointed text) |
| 2 | sicut erat in principio et nunc et semper et in secula seculorum amen | psalm/canticle | Matutinum | 2026-09-26 | 13884 | Office choice (pointed text) |
| 3 | alleluia alleluia alleluia | antiphon | Completorium | 2026-05-21 | 616 | absent from the database |
| 4 | salua nos domine uigilantes custodi nos dormientes ut uigilemus cum christo et requiescamu | antiphon | Completorium | 2026-09-26 | 612 | absent from the database |
| 5 | ant uenite adoremus | invitatory | Matutinum | 2026-09-26 | 519 | variant (invitatory tone undetermined) |
| 6 | ad dandam scientiam salutis plebi eius in remissionem peccatorum eorum | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 7 | ad faciendam misericordiam cum patribus nostris et memorari testamenti sui sancti | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 8 | deposuit potentes de sede et exaltauit humiles | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 9 | esurientes impleuit bonis et diuites dimisit inanes | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 10 | et erexit cornu salutis nobis in domo dauid pueri sui | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 11 | et exsultauit spiritus meus in deo salutari meo | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 12 | et misericordia eius a progenie in progenies timentibus eum | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 13 | et tu puer propheta altissimi uocaberis preibis enim ante faciem domini parare uias eius | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 14 | fecit potentiam in bracchio suo dispersit superbos mente cordis sui | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 15 | illuminare his qui in tenebris et in umbra mortis sedent ad dirigendos pedes nostros in ui | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 16 | in sanctitate et iustitia coram ipso omnibus diebus nostris | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 17 | iusiurandum quod iurauit ad abraham patrem nostrum daturum se nobis | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 18 | lumen ad reuelationem gentium et gloriam plebis tue isrel | psalm/canticle | Completorium | 2026-09-26 | 365 | absent from the database (antiphon without tone) |
| 19 | per uiscera misericordie dei nostri in quibus uisitauit nos oriens ex alto | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 20 | quia fecit mihi magna qui potens est et sanctum nomen eius | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 21 | quia respexit humilitatem ancille sue ecce enim ex hoc beatam me dicent omnes generationes | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 22 | quia uiderunt oculi mei salutare tuum | psalm/canticle | Completorium | 2026-09-26 | 365 | absent from the database (antiphon without tone) |
| 23 | quod parasti ante faciem omnium populorum | psalm/canticle | Completorium | 2026-09-26 | 365 | absent from the database (antiphon without tone) |
| 24 | salutem ex inimicis nostris et de manu omnium qui oderunt nos | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 25 | sicut locutus est ad patres nostros abraham et semini eius in secula | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 26 | sicut locutus est per os sanctorum qui a seculo sunt prophetarum eius | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 27 | suscepit isrel puerum suum recordatus misericordie sue | psalm/canticle | Vespera | 2026-09-26 | 365 | Office choice (pointed text) |
| 28 | ut sine timore de manu inimicorum nostrorum liberati seruiamus illi | psalm/canticle | Laudes | 2026-09-26 | 365 | Office choice (pointed text) |
| 29 | nunc dimittis seruum tuum domine secundum uerbum tuum in pace | psalm/canticle | Completorium | 2026-09-26 | 362 | absent from the database (antiphon without tone) |
| 30 | quadraginta annis proximus fui generationi huic et dixi semper hi errant corde ipsi uero n | invitatory | Matutinum | 2026-09-26 | 317 | variant (invitatory tone undetermined) |

The probe also prints a second top, "missing texts outside pointed verses",
which precisely sets aside the 22 `Office choice` rows: it leads with
`alleluia alleluia alleluia` (616), `salua nos domine…` (612), `ant uenite
adoremus` (519), then the antiphons of the *Nunc dimittis* (365/day) and the
verses of psalm 94 as invitatory (317). It is this second list, not the first,
that is the working list of scores to add/match.

The occurrences above come from the historical pass on the production
database. After resolving indications on the test database, the second top
changes: `ant uenite adoremus` goes from 519 to 330 occurrences, the verses of
psalm 94 (quadraginta annis…) from 317 to 195, and `ant regem confessorum
dominum uenite adoremus` (310, antiphon 16902 carrying H450) disappears
entirely. The first top remains dominated by pointed verses (16,243 and 13,884
occurrences), unchanged by this fix.

## Re-running

From this repository. The sqlite `LD_LIBRARY_PATH` is described in
`docs/agents/cantus.md`, "Tests". **Do not use the `/tmp/cantus-emu` /
`/tmp/psalmi-emu` shims for this probe**: their `luajit` does not expose
`ffi.libc` and `ffi/posix_h.lua` fails; the 07-12 measurements use the luajit
of the installed koreader root (`KOREADER_DIR=<checkout koreader>`).

```sh
cd /tmp/breviarium-worktrees/hind
SQ=$(ls -d /nix/store/*-sqlite-3.45.3/lib | head -1)
DB=<scratchpad>/office-var.sqlite
LD_LIBRARY_PATH=$SQ KOREADER_DIR=<checkout koreader> \
  nice -n 19 ionice -c3 timeout 1200 prlimit --as=2000000000 \
  dev-tools/moonrun dev-tools/cantus_probe.moon --audit --gregobase "$DB" \
  > tmp/audit-2026-apres.tsv 2> tmp/audit-2026-apres.err
```

Without `--gregobase`, the probe reads the production database
(`$GABC_DB`, the exported GregoBase database): that is the
historical 26.6% measurement. Variants: `--year YYYY`, `--audit-dates A,B,…`
(short measurement, ~12 s including ~10 s startup), `--top N`. The
`timeout 1200` leaves margin over the measured 288-367 s; do not run it in
parallel with another heavy pass.
