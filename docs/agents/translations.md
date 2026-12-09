# Translations (Transfer/Stransfer tables)

## What the upstream does

`web/cgi-bin/admin/createTransferTables.pl` (389 lines, reference branch)
produces the yearly transfer lines for impeded feasts. It writes no file: it
prints the computed table and, for each line differing from the table already
present, a `line;;version` diagnostic. The committed tables
(`web/www/Tabulae/Transfer/<letter>.txt` and `<Easter date MDD>.txt`, same for
`Stransfer`) are then updated by hand or by another tool.

    cd web/cgi-bin/admin
    perl createTransferTables.pl Generale <year> [<version number>]

Inputs:

- `Generale` (or a diocese: `Urbis`, `Ratisbonensis`…), the year, and
  optionally a version number (1..10). Without the latter, the script walks
  the ten versions of the internal list: `Tridentine - 1570/1888/1906`,
  `Divino Afflatu - 1939/1954`, `Rubrics 1960 - 1960/2020 USA`, `Monastic…`.
- Version 1960 corresponds to index 6 and to the `1960` tag of the tables.
- The rank thresholds per version (`$ranklimit`, `$ranklimit2`):
  1570/1617 → 2.2/2.2; 1888/1906 → 4/2.2; 196x → 6/5; others → 5/5.

Algorithm, day by day (1 January → 31 December, 365/366 days):

1. `precedence($date)` — which calls `occurrence()` (the hora is not defined
   in this script, hence no `concurrence()`) — provides the day's winner
   (`$winner`, `%winner`), `@dayname`, `$dayofweek`.
2. `$transfertemp` = the day's `tempora` entry, stripped of any `;;diocese`
   and filtered by the `::<letter>` suffix (dominical-letter rule for
   January/February; no current line uses it). Failing that, `$kalentries`
   comes from the Kalendarium.
3. The first element of `$kalentries` is the day's sanctoral file
   (`$kalFile`, prefixed `Sancti/`); its `Rank` is read by `setupstring()`.
4. If this saint is not the winner, its rank reaches `$ranklimit` (or it is a
   doctor in 1888/1906) and its name is neither `Dominica`, nor `Sabbato`,
   nor `in Octava`, it is **pushed** onto a per-class queue:
   - rank ≥ 6, or 25 March (Annunciation) → `@dpx1` (the Annunciation goes to
     the head of the queue);
   - rank ≥ 5 → `@dpx2`;
   - rank ≥ 4 (except 1570) → `@dxm`;
   - rank ≥ 3 → `@dpx`;
   - otherwise → `@sdx`.
   The other entries of the day remain commemorations and produce a line
   `day=<commemorations>`.
5. Otherwise, if the winner's rank is below `$ranklimit2` (or, in Trident,
   ferial day `infra Octavam Corporis` with a non-empty queue), the highest
   pending feast is **transferred** to that day:
   `day=feast~saint_of_the_day~commemorations`.
6. Otherwise, if the winner is exactly the feast at the head of the first
   non-empty queue, it is removed from the queue (it has found its day).

The script is therefore a **validator/updater**, not a "from scratch"
generator: `precedence()` reads the existing table, so an already present
transfer makes the transferred feast win on its arrival day and the script
merely removes the queue, without reprinting the line. To obtain the
theoretical table, run the script with empty Transfer/Stransfer tables (this
served as the oracle during development; see below).

The final tables are indexed by **dominical letter** (`a`..`g`) and by
**Easter date** (`322`..`331`, `401`..`426`). For a year, the port loads both
files; in a leap year, it additionally loads the next letter and `Easter+1`
for January/February, with the `Hy`/`seant` filter of `load_transfer_file`
(already ported in `directorium.moon`).

## The computation in the port

`transfers.moon` reproduces the algorithm for one year:

    result = transfers.computeYear latin, "Rubrics 1960 - 1960", year
    -- result.lines : { "03-26=03-25", ... } in day order
    -- result.table : { ["03-26"] = "03-25", ... }

- It reuses `occurrence.winnerForDay`, which is `decideDay` stopped right
  after `decideWinner` (same decision as `precedence()`; only the
  commemoration/display work of `finalize` is avoided).
- `directorium.ignore_transfers` is set during the computation: the
  Transfer/Stransfer tables are not read, otherwise we would only revalidate
  the table to be replaced.
- Kalendarium entries are read with `directorium.getFromDirectorium`
  (`tempora` then `kalendar`) and their `Rank` with
  `occurrence.readSanctoralRank`.
- The `XXXXX` marker (day removed from the Kalendarium, e.g. 03-20 in the 1906
  database, 06-23/08-14 in 1960) is ignored: the raw Perl adds `~XXXXX`, the
  real tables never do.
- Only **yearly** transfers (depending on Easter) are produced. The permanent
  entries of the tables (Christ the King on the last Sunday of October,
  Sundays of the Christmas octave, removed days `X-X`/`X/X`, `dirge`/`Hy`,
  etc.) are not transfers and are not recomputed.

### 1960 commemoration rule (decision)

Codex Rubricarum 1960, nn. 108-111: in an office of **first class**, only
**privileged** commemorations are admitted; a third-class feast impeded by a
first-class transfer is therefore not commemorated.

Verification in the Perl of `origin/<reference-branch>` (commit `9918f8d7ed`):

- `web/cgi-bin/admin/createTransferTables.pl:296-314`: the generator writes
  `$transferTable[-1] .= "~$kalFile"` **without a rank test**; it is what
  fabricates the six superfluous commemorations.
- `web/cgi-bin/horas/horascommon.pl:549-561`: when the sanctoral office wins,
  the first `@commemoentries` (the arrival day's saint, from the `~saint`
  line) is commemorated; in 1960 the code only adds `ad Laudes tantum` if its
  rank is `< 6` — it does not remove it. The reference can therefore be
  rubrical only if the **table** omits the `~`.
- `web/cgi-bin/horas/horascommon.pl:1249-1258`: explicit first-class
  restriction (first Vespers of a Duplex I. cl.) — "only commemoration of
  Feria major, Dominica (major), 8va privilegiata and Duplex II./I. cl".
- `web/cgi-bin/horas/horascommon.pl:664-667` and `1966-1990`
  (`climit1960`): in 1960, at first Vespers of an office of rank `>= 6` whose
  winner is temporal, commemorations of rank `< 5` are emptied; `climit1960`
  only returns 0 (nothing), 1 (whole hour) or 2 (Lauds only), never a rank
  exclusion for a first-class sanctoral office.

Decision: the computation applies the rule itself. `transfers.moon` remembers
the rank of each queued feast (`queuedRanks`) and, when the transferred feast
is first class (rank `>= 6`), does not add the arrival day's saint if it is of
lower class (`< 6`). A rank rule, not a list of dates. It is limited to
versions whose label contains `1960`: earlier versions keep the generator's
`~saint`, their own logic living in the rendering Perl (Trident:
`horascommon.pl:570-575`). Verified on 1951: `Divino Afflatu - 1954` keeps
`04-02=03-25~04-02`, `Rubrics 1960 - 1960` computes `04-02=03-25`.

The six configurations where the table already omitted the commemoration
(`04-02=03-19`, `04-02=03-25`, `04-04=03-19`, `05-02=05-01r`, `06-25=06-24`,
`06-30=06-29`) thus become **exact**. Conversely, four configurations of the
table carry a commemoration that the rubrics exclude; the computation removes
it (see "Intended divergences" below).

### Wiring into the rendering (version 1960)

`directorium.loadTransfer` builds the yearly table as follows:

1. read the files `Tabulae/Transfer/<letter>.txt` and `<Easter date>.txt` as
   before (`Hy`/`seant` filter included);
2. for Roman version 1960 (`Rubrics 1960…` with `transfer` tag `1960`),
   overlay `transfers.computeYear`: recomputed lines override the yearly
   lines of the table, key by key;
3. entries the computation does not produce — the 31 permanent categories
   documented below, `dirge`/`Hy` included — remain those of the table.

The `directorium.use_computed_transfers` switch (true by default) allows
returning to the old rendering; the cache key includes `:computed` so the two
modes coexist without polluting each other. `directorium.setStore(tabulae,
latin)` must receive the `horas/Latin` store: it is the one the computation
queries. Without it (tools, tests that only exercise the table), the rendering
falls back to the table.

- Recursion: `computeYear` sets `directorium.ignore_transfers`; any
  `loadTransfer`/`transfered` triggered by precedence during the computation
  returns empty and therefore does not call the computation again.
- Cost: the result is memoized by `(version, year)` in
  `directorium.computed_transfer_cache`, cleared by `setStore`. A year is
  computed only once (measurement: ~85 ms for 2027 on the real tree).
- `Stransfer` is still read from the table: its 1960 entries
  (`seant02-13=…`, `01-12=Epi1-0a`) are computation rules for `initiaRule`,
  not yearly transfers; `computeYear` produces none.
- `directorium.transfered` now goes through `loadTransfer` (no more cache key
  copied by hand), so it also sees the recomputed transfers.

## Comparison tool

    luajit dev-tools/compare_transfers.lua \
        --data /path/to/web/www [--from 1900] [--to 2100] [-v]

`--data` must point to a **fresh** worktree of `origin/<reference-branch>` (never the
user's checkout after a mere `fetch`). The tool loads the committed `.lua`
files (the MoonScript compiler takes ~20 s to load the whole set): after
editing a `.moon`, regenerate its `.lua` and `.sha256`.

For each year it compares the computed lines with the real table's lines
filtered on `1960` (via `directorium.transferTable`), and classifies the
differences:

- `exact`;
- `table-only` permanent (categories documented below);
- `commemoration`: same transfer, different commemoration list;
- `computed-only`: computed line absent from the table (no permanent category
  in the repository);
- `unexplained`: everything else → exit code 1.

Survey of 2026-11-23, 1900-2100 (201 years, 64 letter × Easter × leap
configurations, 34 of the 35 possible Easter dates — 22 March does not fall in
the range):

| | |
|---|---|
| table lines compared | 1020 |
| exact matches | 113 |
| permanent entries explained | 31 distinct |
| commemoration differences explained | 4 distinct (table too generous, 1960 rubrics) |
| **unexplained differences** | **0** |

## Permanent entries (not computed)

The computation does not produce, and must not produce, the following 31
entries for 1960 (distinct values observed over 1900-2100):

- `01-02/03/04/05=Tempora/Nat2-0` and `12-26..31=Tempora/Nat1-0(a)`:
  Sundays/ferias of the Christmas octave, fixed calendar rule.
- `10-25..31=10-DUr`: Christ the King, fixed on the last Sunday of October.
- `02-02=02-02-quadp`: Purification on a Septuagesima Sunday.
- `06-23=X-X` / `X/X`, `08-14=X-X`: removed days.
- `07-16=07-16sab`: Saturday of the Blessed Virgin on 16 July (1960 rule).
- `08-06=08-06`: Transfiguration outranking a Sunday.
- `08-09=08-09cc`: vigil/commemoration marker.
- `10-20=../Commune/Propagande`: fixed proper.
- `11-02=11-02oct`, `11-03=11-03sec`, `11-09=11-09`,
  `12-24=12-24s`: fixed variants/commemorations.
- `C03-20=`, `C04-05=Votive/Coronatio`: special coronation entries.
- `dirge1/2/3=…` and `Hy…=…` (excluded from the comparison): office of the
  dead and hymns, never tagged `1960` anyway.

## Commemorations: the 1960 rule, not the generator

The table omits the commemoration of the proper saint of the arrival day in
six configurations, and it is the table that is rubrical: the computation now
reproduces them identically (no more `~MM-DD`), so they are "exact" in the
comparison.

| table line | years (examples) | file |
|---|---|---|
| `04-02=03-19` | 1940 | `Transfer/324.txt:20` |
| `04-02=03-25` | 1951, 2035, 2046 | `Transfer/325.txt:7` |
| `04-04=03-19` | 1967, 1978, 1989, 2062… | `Transfer/326.txt:8` |
| `05-02=05-01r` | 1913, 2008, 2011, 2095 | `Transfer/323.txt:34`, `424.txt:6` |
| `06-25=06-24` | 1927, 1938, 1949, 1960… | `Transfer/417.txt:18` |
| `06-30=06-29` | 1962, 1973, 1984… | `Transfer/422.txt:29` |

The `04-04` case was already a manual correction (commit `df6faa01c2`,
"Corrections to the Transfer Tables", 2026-02-26); the five others follow the
same logic (S. Francis de Paul, S. Isidore, S. Athanasius, S. William,
Commemoration of S. Paul: all third class, hereditary since 1570).

Conversely, **four configurations of the table keep the `~`** while the
rubrics exclude it. The computation removes it; the Perl reference, which
reads the table, will therefore keep displaying it
(horascommon.pl:549-561, `ad Laudes tantum` in 1960): intended divergence.

| key | table | computed | years 1900-2100 | of which 2020-2040 | file |
|---|---|---|---|---|---|
| `04-04` | `03-25~04-04` | `03-25` | 1910, 1921, 1932, 2005, 2016 | — | `Transfer/327.txt:6` |
| `04-05` | `03-25~04-05` | `03-25` | 1937, 1948, 2027, 2032, 2100 | 2027, 2032 | `Transfer/328.txt:13` |
| `05-03` | `05-01r~05-03r` | `05-01r` | 1943, 2038 | 2038 | `Transfer/425.txt:4` |
| `06-25` | `06-24~06-25` | `06-24` | 1943, 2038 | 2038 | `Transfer/425.txt:28` |

## Intended divergences from the Perl reference (2020-2040)

The rendering now reads the recomputed table (default switch). Between 2020
and 2040, it differs from the Perl reference — which reads the committed
tables — on the ordinary commemorations that the table keeps under a
first-class transfer:

- **2027 and 2032** (Easter 28 March): `04-05=03-25` — the reference
  commemorates S. Vincent Ferrer (third class) with the Annunciation
  transferred to Monday in albis; the port does not (n. 111 a).
- **2038** (Easter 25 April):
  - `06-25=06-24`: the reference commemorates S. William with the Nativity
    of S. John the Baptist; the port does not;
  - `05-03=05-01r`: the reference commemorates Saints Alexander and
    companions with S. Joseph the Worker; the port does not.

The six commemoration configurations resolved above no longer diverge (table
and computation agree). Full detail 1900-2100 in the tables above.

The 2038 cases (hence also 1943 and 3784, same Easter configuration) and the
5 April one are documented as DO errors, with an issue and a classification
rule: see
`docs/issues-divinum-officium/04-transfer-table-ordinary-commemoration-on-i-class-day.md`
and `docs/agents/verification.md`. The DO table keeps an ordinary
commemoration in a first-class office, contrary to Codex n. 111 a.

Verified against the reference Perl rendering (`EofficiumXhtml.pl`, detached
worktree `origin/<reference-branch>`, `prayLaudes`): 2016-04-04 displays "Commemoratio
ad Laudes tantum: S. Isidori"; 2027-04-05 "S. Vincentii"; 2038-05-03 "Ss.
Alexandri…"; 2038-06-25 "S. Gulielmi". The port adds none of these
commemorations.

## Verification

- Perl oracle: run `createTransferTables.pl Generale <year> 6` on an
  `origin/<reference-branch>` worktree with `DIRECTORIUM_DATA_PATH` pointing to a copy
  of `Tabulae` whose `Transfer/*` and `Stransfer/*` files are emptied (keep
  only the header). For 1900-2100, the Lua computation reproduces these
  outputs with two intended exceptions: `~XXXXX` is removed, and the six
  third-class commemorations under a first-class transfer are no longer
  emitted (1960 rule above).
- Unit tests: `spec/unit/breviarium_spec.moon`, section
  `transfers.computeYear`: 2001 (Annunciation → 26 March), 1905 (S. Joseph →
  20 March), the six cases without commemoration (1940, 1951, 1967, 2008,
  1927, 1962), the switch (`use_computed_transfers`) and the rendering of
  2027-04-05 with/without it. The real table remains readable after the
  computation.
- Full comparison command:

      luajit dev-tools/compare_transfers.lua --data <worktree>/web/www

  must print `Unexpected differences: none` and exit with code 0.
