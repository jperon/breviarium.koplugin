# TODO

## State

Both measured years are at zero strict difference against the epubgen2
reference, and the test suite is green:

| check | result |
|---|---|
| `strictcompare` 2026 (2026-11-23) | 0 difference over 2920 pages |
| `strictcompare` 2027, 2028 (September 2026) | 0 difference — measurement predating the November changes (computed 1960 translations, generative martyrology) |
| `dev-tools/runspec.sh` (2026-11-23) | 201 tests, 0 failures |

## What remains

- **Enrich `dev-tools/rubricae_check`** so that it covers each rubric of the
  1960 Codex and of the *Variationes* affecting the Office (calendar,
  occurrence, concurrence, commemorations, Hours). Each check carries in a
  comment the rubric number it applies (e.g. `-- n. 112 a`). Maintain in
  `docs/agents/` a coverage table mapping each number to its check, or to the
  reason why it cannot be checked.
- **Verify on the Kobo that "Depromere data…" succeeds.** The database is now
  built file by file (`store.openBuilder`, `fetch.buildFromZip`): the old
  bulk build failed with "not enough memory". To be confirmed on the device.
- **Confirm an assumed approximation.** `occurrence.decideNatOctaveResponsory`
  redirects the first-nocturn responsory only for the `Tempora/NatDD` branch
  (days ≥ 29 December), whereas `specmatins.pl:805-812` writes
  `$w{\"Responsory$num\"} = $temp{\"Responsory$num\"}` without a branch
  condition. The restriction is empirical: without it, 2028-12-31 is right but
  2027-12-26 breaks. To be replayed by instrumenting the upstream Perl to find
  what, downstream, restores the responsory of 26 December.
- **Codex Rubricarum (`docs/codex-rubricarum-1960.md`): still doubtful
  passages.** n. 247, 263, 308, 418; the accents; the Martyrology and
  pp. 699-705 (to be re-run through PaddleOCR according to the OCR tooling's
  `AGENTS.md`); the empty day of 3 August omitted from
  the reconstructed calendar (pp. 686-698).
- **`.gitignore`: remove the `/gencorpus.lua` line**, since this file is
  tracked by git.

## Exhaustive verification of the Office: plan

Goal: (A) every difference between breviarium and divinum-officium (DO);
(B) every DO error with respect to the rubrics (Codex Rubricarum 1960,
`docs/codex-rubricarum-1960.md`, to be cited by n.); (C) draft issues for DO,
written in `docs/issues-divinum-officium/`, **never posted without jperon's
explicit agreement**. All heavy commands under `nice -n 19 ionice -c3`, at
most two jobs, one year at a time.

### Step 0 — Prerequisites

1. **2038 overflow.** Check that date computation (`date.moon` and its
   callers) does not use `os.time`/`os.date` on future dates: the Kobo is
   32-bit ARM (`time_t` on 32 bits). Otherwise, targeted test in 2038-2100 and
   fix.
2. **Year selection.** Write `dev-tools/annees_couverture` (MoonScript): the
   smallest set of years (close to 2026 preferably) covering
   - the 35 Easter dates (22 March → 25 April), each in a common year and in a
     leap year, i.e. 70 configurations (Easter fixes the dominical letter:
     these are all the configurations of the 1960 calendar);
   - in addition, the 30 epacts, on which the moon age of the generative
     martyrology depends.
   Print the year → (Easter, leap, letter, epact) table and record it in
   `docs/agents/verification.md`.

### Step 1 — DO transfer tables for the selected years

The port computes transfers (`transfers.computeYear`,
`directorium.use_computed_transfers = true`); DO reads written tables
(`web/www/Tabulae/Transfer|Stransfer/<letter>.txt` and `<Easter MDD>.txt`).
For each selected year:

1. Check that the corresponding DO files **exist** (letter(s) and Easter
   date; in a leap year, both letters).
2. Compare the DO table with the computation:
   `dev-tools/compare_transfers.lua`.
3. Where they differ, or if a file is missing, generate the theoretical table
   with `perl createTransferTables.pl Generale <year> 6`
   (`web/cgi-bin/admin/`, cf. `docs/agents/translations.md`) and **commit it
   on a temporary local branch** of the DO checkout (`verif-<year>`, never
   pushed), to be passed as `ref` to `gencorpus_ref.sh`. Delete the branch
   after the measurement.

### Step 2 — (A) breviarium / DO differences, year by year

Three `strictcompare` measurements, each targeting 0 difference:

1. **Port fidelity**: port with `use_computed_transfers = false` against DO
   with its committed tables. Any difference is a port defect: fix it
   (method: "Diagnosis method" below).
2. **Transfer computation**: port computing against DO with the generated
   table from step 1.3. A difference here is a defect of `transfers.moon` or
   of `createTransferTables.pl`: settle it with the Codex.
3. **DO committed tables**: port computing against DO with its committed
   tables. Remaining differences are candidate errors of the DO tables →
   step 3.

Record each measured year (date, commit, number of differences) in
`docs/agents/verification.md`. Start with the extreme configurations:
Easter on 22 March and 25 April, Annunciation and St Joseph in Holy Week or
the Easter octave, Immaculate Conception on an Advent Sunday, 2 February /
24 February in a leap year. If a difference appears at Paschal-tide Vespers,
the lead is the `agent-paschal-vs` tag (commits 821aca4 and 05c44ff)
(September, Sunday Paschal Vespers: hymn and next day's `dayofweek`),
abandoned without merging.

### Step 3 — (B) DO conformity to the rubrics

Independently of DO (the port is only a mirror of it), confront the day-by-day
computation with the Codex tables, for all the years of step 0.2:

1. **Calendar**: DO's 1960 Kalendarium against the printed calendar
   (pp. 686-698): saint, date, class.
2. **Precedence**: table of n. 91; for each day, the computed winner must be
   the one the table gives.
3. **Occurrence and concurrence**: Codex tables (Caput XII and following):
   winning office, admitted or excluded commemorations (nn. 108-111: first
   class), Vespers (de præcedenti / de sequenti / a capitulo).
4. **Transfers** (nn. 95 and following): check the differences of step 2.3
   and the computation rules.
5. Write these checks as a script (`dev-tools/`), output: list
   date → Codex rule (n.) → expected → obtained. Each difference confirmed by
   hand against the Codex text.

### Step 4 — (C) Draft issues for DO

One file per defect: `docs/issues-divinum-officium/NNN-<subject>.md`, in
English, terse: version (Rubrics 1960), affected date(s), hour, observed,
expected, Codex reference (n., with the Latin quotation), DO file and line,
proposed fix. Group dates that share the same cause. Before writing, check
that no open or closed DO issue already covers the case. Present the list to
jperon; post nothing without his agreement.

### Stop criterion

The 70 configurations measured in the three measurements of step 2, all
differences explained (fixed in the port, or attached to an issue from step
4), and the step 3 checks passed for the same years.

## Measurement

Tool: `dev-tools/strictcompare` — **strict** comparison, case, accents and
punctuation included. `flatcompare` normalizes them and is therefore
structurally blind to a whole class of defects.

Regenerate the port corpus in two stages, a safeguard killing the full
generation in a single call:

    GENCORPUS_YEAR=<year> GENCORPUS_OUTDIR=/tmp/port_corpus_<year> \
      GENCORPUS_FROM_DATE=<year>-01-06 dev-tools/emu-luajit.sh gencorpus.lua
    then the first five days one by one with GENCORPUS_ONLY_DATE

Up-to-date commands: `docs/agents/verification.md` (reference via
`dev-tools/gencorpus_ref.sh`, port via `dev-tools/emu-luajit.sh gencorpus.lua`
under `xvfb-run`, comparison via `dev-tools/strictcompare`).

After any merge, ALSO run `nice -n 19 ionice -c3 dev-tools/runspec.sh`: corpus
comparison only covers the generated years and lets regressions on other dates
through.

## Diagnosis method

Do not diagnose a difference from reading the upstream Perl alone: instrument
a COPY with `warn()` and run it via `EofficiumXhtml.pl`. Place the traces by
line number, not by pattern — a pattern often hits the first occurrence in the
file, in another subroutine. Read the error file in full rather than filtering
it with `grep -o`, at the risk of believing a trace is absent.

A difference may require two **inseparable** fixes: do not conclude that a
lead failed from a single measurement.

## Traps not to reintroduce

- **`nil` as a branch body**: MoonScript compiles it to `_ = nil`, which
  overwrites the module's gettext `_` and breaks everything at runtime, with
  no warning from `moonc`. Always check
  `moonc -p <file> | grep -c '^ _ = nil'`.
- **`a\match "x" or b\match "y"`**: compiled to
  `a:match("x" or b:match("y"))` — only the first pattern is tested.
  Always parenthesize.
- **Pass order on the alleluia**: `process_inline_alleluias`
  (webdia.pl:681) BEFORE `suppress_alleluia` (:684), otherwise the
  parenthesized group is gutted into "(.)".
- **The Perl sources are under `web/cgi-bin/horas/`**, NOT under
  `web/www/horas/` (the liturgical data, for its part, is under
  `web/www/horas/Latin/`).
- `applySpecialSubstitution` only handles a whitelist of substitutions; any
  absent idiom is ignored SILENTLY, without error. Facing an unexplained
  difference, first check whether the source section goes through an
  unrecognized `@:Section: s/…/…/`.
- The context passed to `occurrence.previewNocturn` carries the field `rule`,
  not `winnerRule`.
- **The date condition of `decideNatOctaveLectio`** (`c.month == 12 and
  c.day < 29`) faithfully mirrors `specmatins.pl:785`: do not widen it; this
  has already been tried and is wrong.
