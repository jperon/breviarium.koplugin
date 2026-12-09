# Verification against the Perl reference

## Reference source

- Generation checkout: a local checkout of divinum-officium (`$DO_DIR`).
  Always compare against its `web/www`, never against the reduced set
  `spec/unit/breviarium_fixtures/Latin` (~132/488 real Sancti files): hundreds
  of false "missing file".
- Reference branch = `origin/<reference-branch>` of `jperon/divinum-officium`, NOT
  upstream `master`: the office content may differ there. A downstream effect
  that looks like a port bug may come from that content difference; check the
  branch before concluding.
- Before believing a diff found by a probe: check that the reference
  epubgen2 corpus was generated from the SAME branch (the scratchpad's
  `do_upstream` worktree was on upstream `master`; mixing sources fabricates
  false positives).
- The port reads the zip freshly downloaded from GitHub: it is always at
  `origin/<reference-branch>` HEAD — it is the reference corpus that lags behind.
- Data source of the user's real emulator (*Fons datorum* menu,
  `fetch.setZipUrl`): `https://github.com/jperon/divinum-officium/archive/refs/
  heads/<reference-branch>.zip`, not upstream `master`. A divergence reported
  through this path may be a real content difference of the reference branch
  rather than a port bug: check this branch before concluding, as for upstream.

## Freshness of the checkout and the SQLite

- The local checkout can silently lag behind `origin/<reference-branch>`, and the branch
  was rewritten/force-pushed at least once (`git log --oneline -1` showed a
  commit that became unreachable after `git fetch`).
- A probe on a stale checkout can show data different from a freshly
  downloaded `current.sqlite3` (`fetch.update` pulls the configured zip URL
  from GitHub) — a real false alarm experienced: the Directorium redirect of
  2026-03-27/Quad5-5 was "wrong" against the stale checkout but correct
  against a refetched SQLite and a fresh `git fetch origin <reference-branch>`.
- Before believing a diff between probe files and the port's SQLite
  behaviour: `git fetch origin <reference-branch>` in the checkout first (never
  `reset`/`checkout` — that is the user's work), then compare against
  `origin/<reference-branch>`, not only the checked-out commit.
- `git fetch` alone does NOT update the working copy's files: running
  `EofficiumXhtml.pl` or reading `.../web/...` after a fetch still reads the
  stale commit, not `origin/<reference-branch>` HEAD. Error reproduced (false alarm on a
  sanctoral entry of 05-08 present only in the stale checkout, already removed
  at `origin/<reference-branch>` HEAD).
- To read/run fresh content: `git show origin/<reference-branch>:path` for a file, or a
  detached worktree (`git worktree add --detach <dir> origin/<reference-branch>`) to run
  `EofficiumXhtml.pl` — never the checkout path after a mere fetch.
- `breviarium/data/current.sqlite3` may drift from the checkout (upstream
  calendar/rank editions). Refresh it (*Renovare data (hodie parata)* menu
  entry, or `fetch.update`) before any comparison: a stale SQLite produced
  several false "bugs".

## Corpus

- Reference: `dev-tools/gencorpus_ref.sh <outdir> [year=2026]
  [ref=origin/<reference-branch>] [jobs=2]` — detached read-only worktree,
  `EofficiumXhtml.pl` via `nix-shell -p perl perlPackages.CGI`, perl launched
  under `nice -n 19 ionice -c3` (shared machine), layout
  `<outdir>/<YYYY-MM-DD>/<Hora>.html`, commit written into `REF_COMMIT`.
- Port: `dev-tools/emu-luajit.sh gencorpus.lua` (`GENCORPUS_YEAR`,
  `GENCORPUS_OUTDIR`, `GENCORPUS_ONLY_DATE`, `GENCORPUS_FROM_DATE`) — see the
  header of `gencorpus.lua`.
- `GENCORPUS_TRANSFERS=tables` makes it read the committed Transfer/Stransfer
  tables instead of the recomputed 1960 transfers (`calcul`, the default);
  any other value is an explicit error.
- A complete reference corpus (365 d × 8 h) was generated in the scratchpad:
  prefer it to any corpus based on upstream `master` for `flatcompare`, and
  regenerate it the same way (detached worktree of the user's checkout at the
  current reference commit, read-only, `EofficiumXhtml.pl`) if it is stale.
- A stale reference corpus fabricates huge false positives: a file of the
  office rewritten in the branch changes the winning office, and the port then
  scores very low against a corpus of unknown age. Re-rendered from a fresh
  `origin/<reference-branch>` worktree, the same output becomes conforming again.
- So: before investigating a date that looks catastrophic, re-render the
  reference of THAT date from a fresh worktree (`git worktree add --detach
  /tmp/do_fresh origin/<reference-branch>`), then compare against that, not against a
  corpus of unknown age.
- `gencorpus.lua` (throwaway tool, not the plugin) sometimes loses content on
  isolated dates during a 365-day pass; regenerating that single date gives
  the right result. Never classify a diff as a real bug without regenerating
  the suspect date in isolation.

## Comparison

- `dev-tools/strictcompare`: STRICT comparison (case, accents and punctuation
  included) — the project's judge. MoonScript tool launched by
  `dev-tools/moonrun` (emulator luajit).
  `dev-tools/strictcompare --port <dir> --reference <dir> --top 40`.
  `ERREURS_DO_EXTRA` designates a `.moon` (or Lua module) returning `RULES`
  and optionally `classify_day` (see `dev-tools/erreurs_do.moon`).
- `dev-tools/flatcompare` (MoonScript; the HTML extraction is built in,
  `dev-tools/structdiff.moon` remains for other uses): flattens the Latin text
  by (date, hour) of both corpora, normalizes the spelling and scores with
  `difflib.SequenceMatcher`. `--port <dir> --reference <dir>` (see its
  `--help`). A ratio < ~0.85 on a date/hour is a lead, not a proof: check both
  HTML directly before concluding — several "holes" were alignment/format
  artifacts of the tool, not missing content.
- Its normalization (case, accents, punctuation, æ/œ, j/i, v/u, ℣/℟ glyphs)
  is an assumed blind spot: a real case bug (`lectio()` and its `\u` per
  verse) survived the whole corpus at ratio 1.000. Hence `strictcompare`.

## Instrumenting the Perl

- Ground-truth HTML: `standalone/tools/epubgen2/EofficiumXhtml.pl` via
  `nix-shell -p perl perlPackages.CGI --run '…'` (e.g. `command=prayVespera
  date1=3-4-1960 version="Rubrics 1960 - 1960" lang2=none`).
- To trace live Perl values (`$rank`, `$comrank`…): add temporary `warn()` in a
  WORKING COPY of the concerned `.pl` — never the user's real checkout — then
  go through the same CGI path; direct calls to functions like `occurrence()`
  are unreliable (fragile `getweek()` bootstrapping).

## Tests

- `dev-tools/runspec.sh [extra busted args]` — private `spec/brev` suite
  rebuilt in the emulator's build folder, run under headless Xvfb. Replaces
  `nix run .#test -- front breviarium`, now unusable: the parent koreader
  repository removed, with its commit 91fbe1ba8, the links
  `spec/unit/breviarium_spec.lua` and `spec/unit/breviarium_fixtures`, hence
  "test name does not match any test"; and `nix run .#test` does not export
  `CUSTOM_PLUGINS=1`, hence `ln: .../plugins: cannot overwrite directory` when
  the emulator was built with the custom plugins.
- The script symlinks the spec and fixtures of the CURRENT repository
  (worktree included), not those of `KOREADER_DIR`: a worktree really tests its
  own code. `KOREADER_DIR` = root of the koreader checkout (default: two levels
  above the plugin, which only holds from `custom_plugins` of the main
  checkout); the emulator must have been built (`nix run .#build`). SDL3 is
  pinned by the flake (`nix build --inputs-from . nixpkgs#sdl3.lib`):
  `nix-build '<nixpkgs>'` would produce an incompatible glibc.
- After editing `spec/unit/breviarium_spec.moon`, recompile
  `moonc -p spec/unit/breviarium_spec.moon > spec/unit/breviarium_spec.lua`
  before `dev-tools/runspec.sh` (and refresh its `.lua.sha256`): busted loads
  the committed `.lua` as-is, so a stale `.lua` runs the old assertions and
  displays a green "OK" silently (experienced: two new tests never executed).
- `main.lua` is **written by hand**, without `main.moon` (removed: it was the
  old loader that recompiled all `.moon` at each startup). Never regenerate
  `main.lua` with `moonc`: it is the source of truth. The spec checks that its
  bootstrap list covers all runtime `.moon` (root + `lib/`, excluding
  `dev-tools/`, `spec/` and `moonscript/`) and that each `.lua.sha256` is
  indeed the sha256 of its `.moon`.
- Same trap for any committed `.lua` sibling of a `.moon` not loaded via
  `main.lua`'s bootstrap list; after `moonc`, check with `git diff --stat`
  that the file really changed before believing a run reflects the edit.
- The `.lua`/`.lua.sha256` cache of `main.lua` is self-invalidated by content
  hash at each load: nothing to regenerate by hand.

## Independent control of the rubrics

- `dev-tools/rubricae_check` (MoonScript) judges the port's output against the
  Codex text alone (`docs/codex-rubricarum-1960.md`), without reading the
  port's code or divinum-officium's data: it recomputes the expected calendar
  (Easter computus, seasons, Sundays, ferias, vigils, octaves, Ember days) and
  checks the class of temporal days, the precedence due to Sundays, ferias and
  vigils, the number and order of commemorations, the concurrence of Vespers,
  the Sunday celebrated on its own day (n. 14), the numbering of Sundays after
  Pentecost (n. 18), the Sunday in the Christmas octave (nn. 68-69), Saint
  Mary on Saturday (n. 78) and the fixed-date commemorations (n. 94) (each
  property carries its article in a comment). It catches the errors the port
  shares with DO, invisible to `strictcompare`. Before reporting a missing
  commemoration, it applies the exclusions of nn. 112 a-b and of the Tabella,
  *Notanda* 3 (two feasts of the Lord, or Sunday and feast of the Lord); church
  dedications are recognized there by their title (`Dedicatio ecclesiae`,
  `Cathedralis`...), the Purification already being one (Variationes n. 45 a),
  but a `Dedicatio S. Michaëlis` or `S. Mariae` remains the feast of the saint
  or of the Virgin.
- `dev-tools/rubricae_check --fast` (years 1994, 2972, 2391, 2032, 2011, ~10 s);
  `--years 1994,2011` to choose; without an option, all the years of
  `verif-office`. Output: one line per violation
  (`date  property  art.  expected / found`), then the total per property;
  exit code 1 if at least one violation. `--limit N` samples. The cases the
  Codex leaves to the Breviary's own rubrics (office of the dead, n. 173) come
  out as diagnostics, never as violations.
- `dev-tools/test_rubricae_check`: fifty-three quick tests on constructed days
  (including defective cases that must be reported), 202 checks in total.
- Since the "occurrence / concurrence / commemorations" batch, the checks also
  cover the occurrence of a first-class feast or of a feast of the Lord on a
  Sunday (n. 91, Tabella occurrentiae and Notanda 1), the transfers of the
  Annunciation and of All Souls (nn. 96 a-b, 99), the ordinary commemoration
  at Vespers (n. 108), the inseparable Peter-Paul (n. 110), the single
  privileged commemoration on a first-class day (n. 111 a), the same saint
  commemorated twice (n. 112 d) and effects 2 and 6-8 of the Tabella
  occurrentiae (`occurrentia-2`, `occurrentia-8`). A local first-class feast
  is judged like any first-class day (n. 111 a), the class being read; a
  Marian commemoration of second/third class is ordinary (n. 109).
- The "structure of the Hours" batch (nn. 27, 34, 79, 115, 138, 158-260) adds
  the structural checks: presence of the eight Hours, extent of ferial, vigil
  and Saint-Mary-on-Saturday offices, number of nocturns, psalms and lessons
  according to the class, Te Deum, invitatory, hymns, chapters and short
  responsories, antiphons of the little Hours, canticles, Athanasian Symbol,
  absolutions and "Tu autem", responsories after the lessons, orations of the
  Hours (including the conclusion of n. 115 and the oration of Lauds at
  Vespers), placement of commemorations, preces, incipit and final formulas,
  final antiphon. Measurement 2011 and 2038: the only remaining violations
  were the real differences 5.6 and 5.7 of `rubricae-couverture.md`
  (Compassion: first-class office instead of the feria; third-class feasts of
  16/19 September: Vespers oration), shared with DO. Both were fixed in batch
  3 (2011 regenerated: 365 days, 0 violation in all properties).
- Saint names are not checked: only the structural properties are. A property
  that fires en masse often hides a faulty reading of the article — reread the
  Codex before concluding.
- `docs/agents/rubricae-couverture.md`: number-by-number coverage table of the
  Codex (Pars I and II, Tabellae and Notanda), associated check or reason for
  non-checkability, and a "Real differences" section; to be read before adding
  or modifying a check.

## Logic traps

- `date.moon`'s `date.dayOfWeek`: 0=Sunday..6=Saturday — never assume it,
  verify it by direct probe (`luajit`, `date.dayOfWeek(day, month, year)` on a
  known real date) before any condition depending on it; inverted, the
  rubrical logic by weekday silently inverts.
- Shared and generic function (e.g. used by Capitulum, Hymnus and
  Invitatorium): an exhaustive fixture test runs it over many real dates; a
  fix aimed at ONE caller can break all the others. Before changing its logic,
  grep all callers and prefer a fix limited to the faulty caller, unless the
  function is wrong for all.

## Confirmed DO errors (do not adapt the port)

- **Martyrology moon age for years ≥ 2300 (DO error, 2026-11-23).**
  `specprima.pl:_luna_day()` has no letter table beyond 2299:
  `main::error('Unreachable')` merely appends to `$error`, so `$letters4aurea`
  stays empty and all dates at the same position in the year receive the same
  moon (e.g. "Luna sexta" on 5 January 2391, 2972 and 3792, instead of "Luna
  vicésima octáva": Gregorian epact 23, letter `D`). Verified by
  instrumenting a detached worktree (warn in a copy of the Perl) and by an
  independent computation of the epact (Clavius/Lilius). Regression from
  `02862738dc` ("code: rewrite luna", 2026-07-30). Issue draft:
  `docs/issues-divinum-officium/luna-years-ge-2300.md`. The port, for its
  part, used the 2200-2299 table for these years; it now substitutes the
  table derived from the epact (`occurrence.moon`), without aligning with
  DO's error. The reference corpus of those years therefore remains divergent
  on this point, and that is expected. The Codex contains no canon fixing the
  epact: n. 126 keeps the Martyrology as a normative book and n. 1378
  presumes its reading at Prime.
- **Final antiphon of the Saturday before Quinquagesima** (1913-02-01,
  2285-01-31, 2972-02-01, Compline): DO gives `Ángelus Dómini` + `Grátiam
  tuam` (`[Advent]` section of `Mariaant.txt`), the port gives `Post partum` +
  `Deus qui salútis` (`[Nativiti]` section) — the port is right. Codex n. 181
  wants the final antiphon *cum suo versu ac oratione*; the Ordinarium
  reserves `Angelus Domini`/`Gratiam tuam` for Advent and gives `Post
  partum`/`Deus qui salutis` from the Nativity to the Purification (DO's
  `Prayers.txt:467-470` data says so too). Saturday after None and Sunday
  from first Vespers on (nn. 27 and 13): this Compline is still of
  Septuagesima. Cause in DO: `SetupString.pl:192-197` returns `Passionis` for
  `Quadp3` on a Saturday, so the `sed ... Septuagesimæ` condition of
  `Prayers.txt:469` fails. See
  `docs/issues-divinum-officium/final-antiphon-sabbato-ante-quinquagesimam.md`.
  The same difference explains `porta`/`Porta` on those dates. Do not fix the
  port to follow DO.

## Years of the exhaustive verification

The `dev-tools/annees_couverture` script (MoonScript, bash launcher + emulator
luajit) selects the years of the exhaustive verification — the 70 Easter ×
leap configurations closest to 2026 within 1900-4400 — and sorts them by risk
order: that is the default body. The command
`dev-tools/annees_couverture --format md` produces the table below
(`--auto-test` validates the calendar and the selection, `--nb N` prints only
the first N rows). The table's tags are translated from the tool's French
output; the numbers are unchanged.

The `--epactae` option adds the 9 years covering the 9 epacts missing from the
configurations (79 years, 30 epacts). The 79-year campaign of 2026-11-25
finished without unexplained difference: those 9 years revealed neither a new
error class nor a new bug — every observed class and every bug is already
reached by the 70 configuration years. The complement is therefore redundant
for the current verification.

`--fast` prints only 1994 2972 2391 2032 2011, in that order: this subset
covers all documented error classes; the displayed ranks remain those of the
full list.

Years beyond 2400 only serve to cover configurations that do not exist earlier:
Easter 03-22, 03-25, 04-24 and 04-25 in a leap year (2972, 3792, 4292 and
3784).

| rank | year | Easter | leap | letter(s) | epact | score | tags |
|---|---|---|---|---|---|---|---|
| 1 | 2972 | 03-22 | yes | ED | 23 | 23 | Easter 03-22, Annunciation Easter octave, S. Joseph Holy Week, 1 Nov. Sunday, 2 February Sunday, leap year, Sunday after Epiphany = 1, Sunday after Pentecost = 28 |
| 2 | 2008 | 03-23 | yes | FE | 22 | 20 | Easter 03-23, Annunciation Easter octave, S. Joseph Holy Week, 29 June Sunday, 24 February Sunday (S. Matthias), Sunday after Epiphany = 1, Sunday after Pentecost = 28 |
| 3 | 1913 | 03-23 | no | E | 22 | 20 | Easter 03-23, Annunciation Easter octave, S. Joseph Holy Week, 29 June Sunday, 2 February Sunday, Sunday after Epiphany = 1, Sunday after Pentecost = 28 |
| 4 | 2285 | 03-22 | no | D | 23 | 20 | Easter 03-22, Annunciation Easter octave, S. Joseph Holy Week, 1 Nov. Sunday, Sunday after Epiphany = 1, Sunday after Pentecost = 28 |
| 5 | 2391 | 03-24 | no | F | 23 | 19 | Easter 03-24, Annunciation Easter octave, S. Joseph Holy Week, Immaculate Conception Sunday, Sunday after Epiphany = 1, Sunday after Pentecost = 28 |
| 6 | 1940 | 03-24 | yes | GF | 21 | 18 | Easter 03-24, Annunciation Easter octave, S. Joseph Holy Week, Immaculate Conception Sunday, leap year, Sunday after Pentecost = 28 |
| 7 | 3792 | 03-25 | yes | AG | 23 | 14 | Annunciation Easter octave, S. Joseph Holy Week, 24 June Sunday, leap year, Sunday after Pentecost = 28 |
| 8 | 2035 | 03-25 | no | G | 21 | 13 | Annunciation Easter octave, S. Joseph Holy Week, 24 June Sunday, Sunday after Pentecost = 28 |
| 9 | 2084 | 03-26 | yes | BA | 22 | 13 | Annunciation Holy Week, S. Joseph Sunday, S. Joseph Holy Week, leap year, Christmas Saturday, Sunday after Pentecost = 28 |
| 10 | 3784 | 04-25 | yes | DC | 25 | 13 | Easter 04-25, 15 August Sunday, leap year, Christmas Monday, Sunday after Epiphany = 6, Sunday after Pentecost = 23 |
| 11 | 2038 | 04-25 | no | C | 24 | 12 | Easter 04-25, 15 August Sunday, Christmas Monday, Sunday after Epiphany = 6, Sunday after Pentecost = 23 |
| 12 | 2062 | 03-26 | no | A | 19 | 12 | Annunciation Holy Week, S. Joseph Sunday, S. Joseph Holy Week, Christmas Saturday, Sunday after Pentecost = 28 |
| 13 | 1964 | 03-29 | yes | ED | 16 | 10 | Annunciation Holy Week, 1 Nov. Sunday, 2 February Sunday, leap year |
| 14 | 4292 | 04-24 | yes | CB | 26 | 10 | Easter 04-24, leap year, Christmas Sunday, Sunday after Epiphany = 6, Sunday after Pentecost = 23 |
| 15 | 2024 | 03-31 | yes | GF | 19 | 9 | Annunciation Holy Week, Immaculate Conception Sunday, leap year |
| 16 | 2032 | 03-28 | yes | DC | 17 | 9 | Annunciation Holy Week, 15 August Sunday, leap year, Christmas Monday |
| 17 | 2011 | 04-24 | no | B | 24 | 9 | Easter 04-24, Christmas Sunday, Sunday after Epiphany = 6, Sunday after Pentecost = 23 |
| 18 | 1997 | 03-30 | no | E | 21 | 9 | Annunciation Holy Week, 29 June Sunday, 2 February Sunday |
| 19 | 2092 | 03-30 | yes | FE | 21 | 9 | Annunciation Holy Week, 29 June Sunday, 24 February Sunday (S. Matthias) |
| 20 | 2027 | 03-28 | no | C | 22 | 8 | Annunciation Holy Week, 15 August Sunday, Christmas Monday |
| 21 | 2016 | 03-27 | yes | CB | 21 | 8 | Annunciation Holy Week, leap year, Christmas Sunday |
| 22 | 2013 | 03-31 | no | F | 17 | 8 | Annunciation Holy Week, Immaculate Conception Sunday |
| 23 | 2040 | 04-01 | yes | AG | 16 | 8 | Annunciation Holy Week, 24 June Sunday, leap year |
| 24 | 2000 | 04-23 | yes | BA | 24 | 8 | S. Joseph Sunday, leap year, Christmas Saturday, Sunday after Epiphany = 6 |
| 25 | 2029 | 04-01 | no | G | 14 | 7 | Annunciation Holy Week, 24 June Sunday |
| 26 | 2043 | 03-29 | no | D | 19 | 7 | Annunciation Holy Week, 1 Nov. Sunday |
| 27 | 2005 | 03-27 | no | B | 19 | 7 | Annunciation Holy Week, Christmas Sunday |
| 28 | 2079 | 04-23 | no | A | 27 | 7 | S. Joseph Sunday, Christmas Saturday, Sunday after Epiphany = 6 |
| 29 | 2028 | 04-16 | yes | BA | 3 | 6 | S. Joseph Sunday, leap year, Christmas Saturday |
| 30 | 2052 | 04-21 | yes | GF | 29 | 6 | Immaculate Conception Sunday, leap year, Sunday after Epiphany = 6 |
| 31 | 2056 | 04-02 | yes | BA | 13 | 6 | S. Joseph Sunday, leap year, Christmas Saturday |
| 32 | 1944 | 04-09 | yes | BA | 5 | 6 | S. Joseph Sunday, leap year, Christmas Saturday |
| 33 | 2023 | 04-09 | no | A | 8 | 5 | S. Joseph Sunday, Christmas Saturday |
| 34 | 2020 | 04-12 | yes | ED | 5 | 5 | 1 Nov. Sunday, 2 February Sunday, leap year |
| 35 | 2017 | 04-16 | no | A | 2 | 5 | S. Joseph Sunday, Christmas Saturday |
| 36 | 2048 | 04-05 | yes | ED | 14 | 5 | 1 Nov. Sunday, 2 February Sunday, leap year |
| 37 | 2051 | 04-02 | no | A | 17 | 5 | S. Joseph Sunday, Christmas Saturday |
| 38 | 1992 | 04-19 | yes | ED | 24 | 5 | 1 Nov. Sunday, 2 February Sunday, leap year |
| 39 | 2068 | 04-22 | yes | AG | 24 | 5 | 24 June Sunday, leap year, Sunday after Epiphany = 6 |
| 40 | 2025 | 04-20 | no | E | 0 | 4 | 29 June Sunday, 2 February Sunday |
| 41 | 2031 | 04-13 | no | E | 6 | 4 | 29 June Sunday, 2 February Sunday |
| 42 | 2036 | 04-13 | yes | FE | 2 | 4 | 29 June Sunday, 24 February Sunday (S. Matthias) |
| 43 | 2042 | 04-06 | no | E | 8 | 4 | 29 June Sunday, 2 February Sunday |
| 44 | 2004 | 04-11 | yes | DC | 8 | 4 | 15 August Sunday, leap year, Christmas Monday |
| 45 | 1996 | 04-07 | yes | GF | 10 | 4 | Immaculate Conception Sunday, leap year |
| 46 | 2057 | 04-22 | no | G | 24 | 4 | 24 June Sunday, Sunday after Epiphany = 6 |
| 47 | 2060 | 04-18 | yes | DC | 27 | 4 | 15 August Sunday, leap year, Christmas Monday |
| 48 | 2064 | 04-06 | yes | FE | 11 | 4 | 29 June Sunday, 24 February Sunday (S. Matthias) |
| 49 | 1968 | 04-14 | yes | GF | 0 | 4 | Immaculate Conception Sunday, leap year |
| 50 | 1924 | 04-20 | yes | FE | 24 | 4 | 29 June Sunday, 24 February Sunday (S. Matthias) |
| 51 | 1920 | 04-04 | yes | DC | 10 | 4 | 15 August Sunday, leap year, Christmas Monday |
| 52 | 2030 | 04-21 | no | F | 24 | 3 | Immaculate Conception Sunday |
| 53 | 2021 | 04-04 | no | C | 16 | 3 | 15 August Sunday, Christmas Monday |
| 54 | 2012 | 04-08 | yes | AG | 6 | 3 | 24 June Sunday, leap year |
| 55 | 2044 | 04-17 | yes | CB | 0 | 3 | leap year, Christmas Sunday |
| 56 | 2047 | 04-14 | no | F | 3 | 3 | Immaculate Conception Sunday |
| 57 | 2049 | 04-18 | no | C | 24 | 3 | 15 August Sunday, Christmas Monday |
| 58 | 1993 | 04-11 | no | C | 6 | 3 | 15 August Sunday, Christmas Monday |
| 59 | 1988 | 04-03 | yes | CB | 11 | 3 | leap year, Christmas Sunday |
| 60 | 1985 | 04-07 | no | F | 8 | 3 | Immaculate Conception Sunday |
| 61 | 2072 | 04-10 | yes | CB | 10 | 3 | leap year, Christmas Sunday |
| 62 | 2096 | 04-15 | yes | AG | 5 | 3 | 24 June Sunday, leap year |
| 63 | 2026 | 04-05 | no | D | 11 | 2 | 1 Nov. Sunday |
| 64 | 2022 | 04-17 | no | B | 27 | 2 | Christmas Sunday |
| 65 | 2039 | 04-10 | no | B | 5 | 2 | Christmas Sunday |
| 66 | 2009 | 04-12 | no | D | 3 | 2 | 1 Nov. Sunday |
| 67 | 2007 | 04-08 | no | G | 11 | 2 | 24 June Sunday |
| 68 | 2001 | 04-15 | no | G | 5 | 2 | 24 June Sunday |
| 69 | 1994 | 04-03 | no | B | 17 | 2 | Christmas Sunday |
| 70 | 1987 | 04-19 | no | D | 0 | 2 | 1 Nov. Sunday |

## Automated campaign
`dev-tools/campagne.sh <root> [nb_years|all] [year...]` chains step 1 (DO tables + `compare_transfers.lua`) and step 2 (corpus `ref`, port `tables`/`calcul`, `strictcompare`) year by year in risk order.
Without an explicit year, `dev-tools/campagne.sh <root> all` runs the 70 years of the default body; for a quick pass, give it the subset: `dev-tools/campagne.sh <root> all 1994 2972 2391 2032 2011` (obtainable with `dev-tools/annees_couverture --fast | tail -n +2 | cut -f2`). The script reads the `year` column of the selector's TSV output; its interface does not change.
`<root>` must be under `/home` (never `/tmp`, full): `TMPDIR=<root>/tmp`, port data in `<root>/brevdata` copied from `BREVDATA_SRC`; each sub-step is resumed if its `DONE` file exists. `CAMPAGNE_JOURS="YYYY-MM-DD …"` restricts steps 2-4 to those days (via `REF_DATES` of `gencorpus_ref.sh` and `GENCORPUS_ONLY_DATE` in a loop), for a quick trial.
Results: `<root>/<year>/tables.txt` (including the `compare_transfers` code), `m1.txt` (port fidelity), `m3.txt` (DO tables) — the last two from `strictcompare --erreurs-do` — and one line per year in `<root>/resultats.tsv` (columns `inexpliques_m1`/`inexpliques_m3` added to the old ones); measurement 2 of the plan (`createTransferTables.pl`) remains manual.

`dev-tools/erreurs_do.moon` classifies each series of differences by predicate on the computed date (Easter, Saturday before Quinquagesima, Ascension and its vigil, third Sunday of September, weekday), the hour and the content of the difference: identifier = name of the issue file in `docs/issues-divinum-officium/`. `strictcompare --erreurs-do` prints at the top `N series, of which K documented DO errors (by identifier), I unexplained`, details only the unexplained ones and exits 0 if `I == 0`. Tests: `dev-tools/test_erreurs_do`.

## Settled differences (campaign 2026-11-23)

Method: instrument a copy of the DO Perl (`git archive origin/<reference-branch>`, `warn()` by line number) and run `EofficiumXhtml.pl` on the date, then confront with the Codex independently of DO and the port.

### DO error — third lesson of Matins on 12 January (years with letter f)

2008-01-12 (and 1913-01-12): DO gives 1 Co 1:1-3 / 1:4-9 / **1:1-3**; the Codex n. 222 b wants three lessons from the Scriptura occurrens, hence 1 Co 1:10-13 as the third (data `Tempora/Epi1-0a`). Cause: `specmatins.pl:1807` (`resolveitable()` passes index 1 to `tferifile` when the transferred initia is placed in the last slot). Issue draft:
`docs/issues-divinum-officium/01-initia-transferred-to-last-slot-repeats-lectio1.md`. The port is conforming; do not adapt it to DO.

### DO error — commemoration of S. Joseph the Worker at Ascension Vespers

2008-05-01 and 2285-04-30: the DO header announces `Commemoratio: S. Joseph Opificis` but no commemoration is rendered. Codex nn. 99, 105, 109 b and 111 a: the commemoration of a first-class day is privileged and only one is admitted even on a first-class day. Cause: `specials/orationes.pl:259`, `if ($horamajor && $rank < 7)` (trace: `horamajor=1 rank=7`). Issue draft:
`docs/issues-divinum-officium/02-privileged-commemoration-suppressed-on-rank7-day.md`. The port is conforming; do not adapt it to DO.

### DO error — first-class concurrence judged on the numeric rank

2391-05-01 and 1940-05-01 Vespers (Easter 24 March, Ascension 2 May): DO gives the first Vespers of the Ascension (rank 7) without commemoration, while the current day is S. Joseph the Worker (I cl., rank 6) and the next day the Ascension (I cl.). Codex n. 105 and Tabella concurrentiae, "Festum I classis" × "cum festo I classis" = 1: these are the second Vespers of the current day with commemoration of the next. Cause in DO: `horascommon.pl:1373` (`elsif ($crank > $rank)`) compares numeric ranks, not classes (trace: `rank=6`, `crank=7`). The port reproduced the error; fixed at the caller of `concurrence.decideACapitulo()` (`occurrence.moon`) by aligning `crank` on `rank` when both days are first class (Sundays and feasts of the Lord excluded). Issue:
`docs/issues-divinum-officium/03-concurrence-same-class-rank-number.md`. Rule `erreurs_do.moon`: `03-concurrence-same-class-rank-number` — Vespers of the eve of the Ascension (Easter + 38) when that day is 1 May, with signature of both offices. Verification: isolated regeneration of the two dates from THIS worktree (`GENCORPUS_ONLY_DATE`, emulator + xvfb, under `verif-office/tmp/joseph2`), then `strictcompare --erreurs-do --dates`:
`30 series, of which 30 documented DO errors (03-…: 29, luna-…: 1), 0 unexplained`.

### DO error — ordinary commemoration kept by the transfer table

3784-05-03 and 3784-06-25 Lauds (Easter 25 April, like 2038 and 1943): the reference renders "Commemoratio ad Laudes tantum: Ss. Alexandri I Papæ, Eventii et Theoduli Mm. ac Iuvenalis Ep. et Conf." / "S. Gulielmi Abbatis", the computed port does not. 1 May (S. Joseph the Worker, I cl.) is impeded by the Easter octave and transferred to 05-03; 24 June (S. John the Baptist, I cl.) is impeded by Corpus Christi and transferred to 06-25 (Codex nn. 96, 99). The saints of the arrival days are third class (DO ranks 1.1 and 3): ordinary commemorations (nn. 107, 109), excluded in a first-class office by n. 111 a and by n. 114. Cause: `createTransferTables.pl:308-317` adds `~$kalFile` without a rank test (trace on emptied tables: `05-03=05-01r~05-03r`, `06-25=06-24~06-25`), and `horascommon.pl:549-561` renders the `~` entry "ad Laudes tantum" for a rank < 6 (trace: `srank=6`, `comrank=1.1` and `3`). Issue draft:
`docs/issues-divinum-officium/04-transfer-table-ordinary-commemoration-on-i-class-day.md`. The port is conforming; do not adapt it to DO. Rule `erreurs_do.moon`: `04-transfer-table-ordinary-commemoration-on-i-class-day` — Lauds on 05-03 (Easter + 8) and 06-25 (Easter + 61) when Easter is 25 April, with the commemoration signature on the REF side and its absence on the PORT side.

### Port errors fixed

- 2008-09-28 Matins (invitatory and hymn): `plugin.moon` passed `modernstyle=false` to `date.monthday`, moving the passage "Nocte surgentes / Dóminum, qui fecit nos" one week early → "Primo die / Adorémus Dóminum" (Codex n. 19 and n. 166 c; Perl trace: `$monthday=094-0` on 28-09, `101-0` on 05-10). Fixed; isolated regeneration: 0 difference.
- 2008-01-19 Vespers (Benedicamus): `occurrence.benedicamusAlleluia` carried only the first branch of `Septuagesima_vesp()` (horas.pl:216-221). The second (`vespera==3` with Septuagesima only commemorated, here S. Melanius I cl.) was added. Isolated regeneration: 0 difference.

## Differences due to a DO error (do not adapt the port)

- **Commemoration of the September Ember-day ferias at Vespers** — e.g.
  2035-09-21 Vespers (PORT has it, REF does not). Codex n. 108 (privileged commemorations "in Laudibus et in Vesperis"), n. 109 d and n. 239 ("si vero impediuntur, commemorari debent"). DO removes the entry at `horascommon.pl:1459-1461` ("Q.T. in Sept. ... have no Vespers") and marks it "ad Laudes tantum" in :548. Issue draft:
  `docs/issues-divinum-officium/september-ember-commemoration-vespers.md`. The port's equivalent filter (`occurrence.commemorationKeptAtVespers`) tests `cr[1]` whereas Perl tests `$trank[0]`: by accident the port keeps the commemoration, which is conforming to the Codex — do not "fix" this field.

## Campaign 3784 (2026-11-24)

### False "PsalmNN not found": corpus artifact, not a DO error

The `ref/3784-03-09/Matutinum.html` of the 3784 corpus carried six `PsalmNN not found` (psalms 34/36/37/38). Regenerated from `origin/<reference-branch>` at the same commit as `REF_COMMIT` (`9918f8d7ed`), it renders the psalms in full; five additional isolated regenerations (`GENCORPUS_ONLY_DATE`, detached worktree) never reproduced the artifact. The cause is a **mixed** reference corpus: `gencorpus_ref.sh` skips pages already present (`[ -s ... ] && return 0`) and `REF_COMMIT` is rewritten at each pass — here 545 pages came from a first interrupted pass (21:24-21:26), the other 2383 from the resumption (23:39-23:48), with no trace of the first pass's commit left. Do not open a DO issue for a non-reproducible `not found`; regenerate the page in isolation.

### Port error fixed — Paschal antiphon of the commemoration (06-09)

3784-06-09 Lauds (Wednesday feria after the Ascension, commemoration of SS. Primus and Felicianus): the port gave `Vestri capílli...` (ordinary Common `C3`), the reference `Fíliæ Ierúsalem...` (Paschal Common `C3p` → `C2p` → `C1p`). The Codex n. 76 bounds Paschal time at None of Saturday of the Pentecost octave, n. 195 adds the Alleluia to the antiphons, nn. 251-252 take the antiphon of the commemoration from the Proper or the Common of the commemorated office: the Paschal wording is therefore the right one. `occurrence.getLoadtimeInclusion()` had not ported the `Commune/Cn` → `Cnp` rewrite of `SetupString.pl:520-530` (guards: outside Missa, calling file outside `C[123]`, section outside Hymnus/Oratio/Lectio/Secreta/Postcommunio/Versum). Fixed at the caller; targeted test `redirects Commune Cn inclusions to their paschal variant`; isolated regeneration: 0 difference except the moon.

### Confirmed DO error — rank-7 gate (24 June)

3784-06-24 Vespers (Corpus Christi, I cl., DO rank 7; next day Nativity of S. John the Baptist transferred, I cl., rank 6): DO announces the commemoration in the header but does not render it. Codex nn. 104-105 and Tabella concurrentiae (`Festum I classis` × `cum festo I classis` = 1): second Vespers of the current day with commemoration of the next; n. 109 b and n. 111 a allow it. Perl trace (`date1=6-24-3784`): `concurrence()` `rank=7 crank=6` correctly chooses the "today wins" branch, then `specials/orationes.pl:259` (`$horamajor && $rank < 7`) suppresses the commemoration. Same cause as issue 02, completed; rule `02-privileged-commemoration-suppressed-on-rank7-day` extended to Corpus Christi on 24 June. The port is conforming; do not adapt it to DO.

## Campaign 4292 (2026-11-24)

### DO error — same rank-7 gate, Nativity on its own date (23 June)

4292-06-23 Vespers (Easter 24 April, Corpus Christi on 23 June, next day = Nativity of S. John the Baptist on its own date of 24 June): same signature as 3784-06-24 — header `Commemoratio: In Nativitate S. Joannis Baptistæ`, no commemoration rendered. Reference regenerated in isolation (`REF_DATES`, detached worktree): same absence, not a corpus artifact. Perl trace on a detached copy, `command=prayVespera date1=6-23-4292`: `horamajor=1 rank=7` at the gate of `specials/orationes.pl:259`. Rule `02-privileged-commemoration-suppressed-on-rank7-day` generalized by a computed predicate: Corpus Christi = Easter + 60, and next day = Nativity of 24 June (on its date, or transferred to 25 when Corpus Christi occupies the 24th) — no hardcoded difference date. The port is conforming; do not adapt it to DO.

### Port error fixed — 3rd lesson of Saturday 16 July

4292-07-16 Matins (Saturday, commemoration of B. M. V. of Mount Carmel): DO gives the office of "Sanctæ Mariæ Sabbato" (IV cl.) with the proper 3rd lesson "Ex Epístola sancti Ambrósii…" (Commune/C10.txt `[Lectio M07]`); the port gave "1 Reg 21:7-9". The Codex n. 78 wants the office of the Blessed Virgin on Saturday where a fourth-class feria occurs; n. 91 (table, no. 27) classes it IV cl. and no. 28 the fourth-class ferias; the *Commemoratio B. Mariae Virg. de Monte Carmelo* is a commemoration, not a third-class feast (n. 5 b of the *Variationes in calendario* and 16 July table), and n. 50 has *Declarationes* expressly prescribing the Saturday office with the proper antiphon and oration of Mount Carmel. n. 221 finally prescribes the proper third lesson of the ordinary office: so DO is right.

Cause: `Transfer/b.txt`'s `07-16=07-16sab;;1960 Newcal` makes `Sancti/07-16sab.txt` win (Rule "Special Benedictio…", without "Special Lectio 3") instead of `Commune/C10`; `occurrence.previewLectio` tested `c.winnerRule` for the "Special Lectio 3" override, whereas the real Perl tests `$commune{Rule}` (`specmatins.pl:1078`). warn() trace on a detached copy: `winner=Sancti/07-16sab.txt commune=Commune/C10.txt`, `communeRule=vide C10 / Special Benedictio / Special Lectio 3`. Fixed at the caller by also reading the `communeFile` Rule; targeted test `takes Special Lectio 3 from the commune Rule when the winner is Sancti/07-16sab`; isolated regeneration: 0 difference except the moon.

### DO error — September Ember days, also on Wednesday

4292-09-21 Vespers (Ember Wednesday, S. Matthew II cl.): the port renders the commemoration of *Feria Quarta Quattuor Temporum Septembris*, DO does not. Reference regenerated in isolation: same absence. Codex nn. 108, 109 d and 239: privileged commemoration due at Lauds **and** at Vespers. Perl trace (`command=prayVespera date1=9-21-4292`): same `next` at `horascommon.pl:1459-1461`, with `trank0=Feria Quarta Quattuor Temporum Septembris vespera=3`. Same cause as Friday: rule `september-ember-commemoration-vespers` extended to the three ferias (Wednesday, Friday, Saturday) following the third Sunday of September. The port is conforming; do not adapt it to DO.

## Campaign 2032 (2026-11-24)

### DO error — ordinary commemoration kept by `~04-05`

5 April (Easter + 8), the Annunciation impeded in Holy Week is transferred to Monday in albis (n. 96 a): S. Vincent Ferrer (third class) is then impeded and no commemoration is due in a first-class office (n. 111 a). The 1960 table nevertheless carries `04-05=03-25~04-05;;1960`: it is the defect already documented in
`docs/issues-divinum-officium/04-transfer-table-ordinary-commemoration-on-i-class-day.md`, extended to this case. Rule `erreurs_do.moon`: `04-transfer-table-ordinary-commemoration-on-i-class-day` (Easter + 8, with the S. Vincent Ferrer signature).

## Campaign 2011 (2026-11-24)

### DO error — Thursday's Magnificat antiphon given to Friday (25 February)

2011-02-25 Vespers (Friday after Septuagesima, Easter 24 April, letter b): REF gives *Non licet mihi, quod volo, fácere?…*, PORT the Psalter's antiphon *Depósuit Dóminus poténtes de sede, et exaltávit húmiles*. Thursday 24 February is S. Matthias (II cl., Codex n. 91): the Thursday feria (`Quadp1-4`) is impeded; Friday (`Quadp1-5`) has no proper Magnificat antiphon. Codex n. 192: "Antiphonæ propriæ certis Horis assignatæ, si dici nequeunt, non transferuntur, sed omittuntur"; nn. 171 b and 26: the antiphon comes from the day's Psalter, the impeded fourth-class feria is never commemorated. So the port is right.

Trace on an instrumented detached worktree (`warn()` in `specials.pl`): `winner=Tempora/Quadp1-5.txt`, `key=seant02-25`, `d=Quadp1-4` — DO reads `Stransfer/424.txt`, `seant02-25=Quadp1-4;;1570 1888 1906 1960 DA Newcal`, through the `getseant()` fallback of `getantvers()`. Removing this line on the copy, DO renders the Psalter's antiphon. Same table and antiphon verified on a reference regenerated in isolation for 2095-02-25. Issue draft:
`docs/issues-divinum-officium/06-seant-transferred-magnificat-antiphon.md`. The port had not ported this fallback (`occurrence.moon`, comment of `previewCanticleAntiphon`); do not add it.

Rule `erreurs_do.moon`: `06-seant-transferred-magnificat-antiphon` — computed predicate (Friday = Easter − 58, with Easter on 24 April), Vespers, and the two antiphon wordings on either side; positive cases (2011, 2095, fragments) and negatives (other hour, other Friday, 4292 leap, inverted texts) in `test_erreurs_do.moon`. Verification: reference and `tables`/`calcul` corpus regenerated in isolation for 2011-02-25 (worktree, emulator + xvfb), then `strictcompare --erreurs-do --dates`: 3 series, 3 documented, 0 unexplained in both modes.

## Campaign 2092 (2026-11-24)

### Port error fixed — Incipit of the Vespers of the Purification (2 February)

2092-02-02 Vespers (Purification, II cl., Saturday **within** the week of Septuagesima): REF `Laus tibi, Dómine, Rex ætérnæ glóriæ.`, PORT a bare `v.`. The Codex n. 77 limits "per annum" time to None of the Saturday **before** Septuagesima and n. 73 starts Septuagesima only at the first Vespers of the following Sunday; n. 195 suppresses the Alleluia from Septuagesima. So `Laus tibi` is indeed right on 2 February (on 1 February, Vespers of the feria, the port already rendered it).

Perl trace on an instrumented detached worktree (`warn()` in `Septuagesima_vesp()`, `horas.pl:216-221`): on 2 February, `dayofweek=6 vespera=3 dayname0=Quadp1 cwinner=`; on 26 January (first Vespers of Septuagesima), `vespera=1 dayname0=Quadp1`. The real condition has TWO branches: `vespera == 1 && dayname[0] =~ /Quadp1/`, or `vespera == 3 && cwinner =~ /Quadp1-0/`. The port only tested "Saturday + hour=Vespera + Quadp1": it took `v. Allelúja.` (first line of `Prayers.txt [Alleluia]`) for an office where that is not the case, and the seasonal suppression (`office_hours.moon`) left only `v.`.

Fixed at the caller and in its predicate: `buildOfficePreview` passes `result.commemoratio` (= Perl `$cwinner`) to `occurrence.previewAlleluiaVersicle`, which now carries both branches with `ctx.vespera`. Four targeted tests (second Vespers of a feast on a Saturday of Septuagesima → Laus tibi; first Vespers → Alleluia; second Vespers with Septuagesima commemorated → Alleluia; other day → Laus tibi). Isolated regeneration (`GENCORPUS_ONLY_DATE`, emulator + xvfb) of both modes: `Laus tibi` in `tables` and `calcul`. `strictcompare --erreurs-do --dates`: `0 series, 0 unexplained` in both modes. No DO error: do not add an `erreurs_do.moon` rule.

## Campaign 2016 (2026-11-24)

### Port error fixed — proper antiphons on Sunday 1 May

2016-05-01 Matins (S. Joseph the Worker, I cl., fifth Sunday after Easter): REF gives the proper antiphons "Exit homo ad opus suum…", "Iesus, cum esset trigínta annórum…", "Nonne hic est fabri fílius…", PORT the Paschal Psalter antiphons "Allelúja, lapis revolútus est…". Codex n. 91 (tables no. 11 and 15): the first-class feast prevails over the second-class Sunday, which is only commemorated (nn. 93, 95); n. 177: proper antiphons are retained; n. 195: the Alleluia is simply added to them (the REF antiphons already carry it). So the port is wrong.

Luajit probe on the emulator (`dev-tools/probe_joseph_2016.lua`, not committed): `winner=Sancti/05-01r`, `winnerRankText=S. Joseph Opificis…`, `commemoratioRankText=Dominica V Post Pascha…`, `dayofweek=0`, `dayname0=Pasc5`. The real "Sunday" branch of `ant_matutinum_paschal()` (`specmatins.pl:1687`) is doubly guarded: `Pasc1-5` **and** `$dayname[1] =~ /Dominica/` — `$dayname[1]` being the rank of the **winning** office (`$officename[1]`, `horascommon.pl:518/649`). The port had not ported the second test. Fixed in `occurrence.applyMatutinumPaschalAlleluia` (`c.winnerRankText`, provided by `buildMatutinumPreview`); three targeted tests; isolated regeneration of both modes: `0 difference` over the eight hours of 1 May. Also verified on the following Sundays of Easter 2016 (0 difference), and on the 1 May Sundays 2005/2022/2033/2039 (corpus `ref` regenerated for 2022/2033/2039: 0 difference in both modes). When the Sunday *in albis* wins (2011, 2095), `winnerRankText` does contain "Dominica" and the Psalter antiphons remain due.

### Confirmed DO error — same defect of table 327, 4 April

2016-04-04 Lauds (`port-calcul` only): REF commemorates S. Isidore (III cl.), PORT nothing. Easter 27 March, the Annunciation (25 March, Holy Week) is transferred to Monday in albis, 4 April (n. 96 a); the table `Transfer/327.txt:6` carries `04-04=03-25~04-04;;1960` and the `~` makes the arrival day's saint render in a first-class office, contrary to nn. 111 a and 114. Perl trace on an instrumented `git archive origin/<reference-branch>` (`warn()` in `horascommon.pl:549/556`): `transferedC=Sancti/04-04 srank2=6`, `comrank=3 comrank0=S. Isidori…`. Same cause as issue 04, completed; the `erreurs_do.moon` rule became computed and generic (Easter + 8 with the Annunciation in Holy Week, signature "Euge, serve bone" common to the two confessors of tables 327/328), with positive cases (2016-04-04 S. Isidore, 2032-04-05 S. Vincent) and negatives in `test_erreurs_do.moon`. Isolated regeneration of 4 April: `1 series, 1 documented DO error, 0 unexplained`.

Final measurement on the two dates (port regenerated from this worktree): `tables`: `0 series, 0 unexplained`; `calcul`: `1 series, of which 1 documented DO error (04-…: 1), 0 unexplained`.

## Campaign 1944 (2026-11-24)

### Port error fixed — Ash Wednesday announcement doubled in the Martyrology (22 February)

1944-02-22 Prime: `port-tables` and `port-calcul` gave **twice** "Dies Cínerum, et inítium ieiúnii sacratíssimæ Quadragésimæ." in the anticipated Martyrology of 23 February, the reference once (the strict difference `REF='' PORT='Dies Cínerum…'` is the second occurrence, at the end of the list, after "In Anglia…"). The Roman Martyrology, as adapted by the Codex (*Variationes in Martyrologio Romano*, Caput I nn. 1-10: one lemma/elogium per movable feast; Caput II n. 20 for 23 February: "Septimo Kalendas Martii (23 febr.). Deleatur primum elogium: Vigilia sancti Matthiae Apostoli. In anno bissextili, legitur tantum: Commemoratio plurimorum…"), announces the movable feast only once, on its date; n. 268 c presupposes this reading at Prime. So DO is right.

Perl trace on a copy of `origin/<reference-branch>` (`git archive` + `warn()` in `specials/specprima.pl`), `command=prayPrima date1=2-22-1944`: `dow=2`, `mobile=[Dies Cínerum, …]` — 23 February is **not** treated as the leap 24th (the 24th is the `02-29` file); the key `Quadp3-3` is indeed found. The trace "underscore lines before: _ || _ " (the default `Separatio` and `[Elogium-7] = "_"` of `Martyrologium/02-23.txt`), "after s/// (no /g): _", "after s/_\n//g: " shows that `specprima.pl:210` replaces only the FIRST `_` (no `/g`) and that `:211` removes the second. The port did `text\gsub "_", "r. #{mobile}"` (global replacement).

Fixed at the caller (`occurrence.previewPrimaMartyrologium`): find the first `_` and concatenate directly (no more `%` escaping needed), before the unchanged `gsub "_\n", ""`. Targeted test `announces the moveable feast once when the day file has a second underscore (1944-02-22)` with a `Martyrologium/02-23.txt` fixture and the `Quadp3-3` entry of `Mobile.txt`; the 9 tests of `previewPrimaMartyrologium` pass. Isolated regeneration of the single date (`GENCORPUS_ONLY_DATE`, emulator luajit + xvfb, from THIS worktree) in both modes: `strictcompare --erreurs-do --dates` gives `0 series, 0 unexplained` and `8 (date, hour) pairs compared; 0 difference runs` in `tables` as in `calcul`. No DO error: do not add an `erreurs_do.moon` rule.

## Campaign 2004 (2026-11-24)

### Confirmed DO error — proper antiphon of the season carried by `seant`

2004-02-13, 02-19 and 02-20 Vespers (Easter 11 April): in `tables` as in `calcul`, REF gives the proper antiphons of another day (*Hi novíssimi una hora fecérunt…* of `Quadp1-1`, then *Vobis datum est nosse mystérium regni Dei…* of `Quadp2-0`), PORT the Psalter antiphons of the day (*Depósuit Dóminus…*, *Fecit Deus poténtiam…*). Codex n. 192: a proper antiphon that cannot be said is not transferred but omitted; nn. 171 b and 26: the ferial office takes the day's Psalter antiphon and the impeded fourth-class feria is never commemorated. So DO is wrong, the port is right.

Perl trace on an instrumented detached worktree (`warn()` in `specials.pl:601-610` and `getseant()`): `winner=Tempora/Quadp1-5.txt`, `key=seant02-13`, `d=Quadp1-1`; `Quadp2-4`/`seant02-19` and `Quadp2-5`/`seant02-20`, `d=Quadp2-0`. 2004 is a leap year: `Directorium.pm:141-161` loads `Stransfer/411.txt` (Easter) and `412.txt` (Easter+1 for January/February); the three lines are in **412**, not 411: `seant02-13=Quadp1-1;;1960`, `seant02-19=Quadp2-0;;1960 Newcal`, `seant02-20=Quadp2-0;;1960 Newcal`. Removing them on the instrumented copy renders the Psalter antiphons. The source of 13 February is Monday 9 February, impeded by S. Cyril of Alexandria (III cl.); those of the 19th/20th are the Sunday of Sexagesima itself. Same defect for the line `seant02-25=Quadp1-4;;… 1960 …` of `Stransfer/424.txt` (2011, 2095), whose source, Thursday 24 February 2011, was impeded by S. Matthias (II cl.).

Rule `erreurs_do.moon` `06-seant-transferred-magnificat-antiphon` **generalized**: it no longer depends on Easter − 58 nor on the sole text of 2011. It requires (a) a date in Septuagesima time (Codex n. 73), (b) a key `(computed Stransfer table, MM-DD)` matching a `seant` line tagged 1960, (c) a fragment of the `[Ant 3]`/`[Ant 2]` of `Tempora/Quadp[123]-*.txt` on the REF side and a fragment of the `[FeriaN Ant 3]/[FeriaN Ant 2]` of the Psalter on the PORT side. Positive cases: 2011-02-25, 2095-02-25, 2004-02-13/19/20, 2093-02-13/19/20 (direct table 412); negatives: other hour, absent key (02-24, 02-12, 2011-02-13), other table in a leap year (4292-02-25), inverted or unsigned texts. Issue 06 completed; the port was not modified.

Reference regenerated in isolation (`REF_DATES`, detached worktree `origin/<reference-branch>` at the same commit as the original corpus) and port corpus regenerated for the three dates from THIS worktree (emulator luajit + xvfb, `tables` and `calcul`): `strictcompare --erreurs-do --dates` gives in the four combinations `11 series, of which 11 documented DO errors (06-…: 11), 0 unexplained`. No regression on 2011-02-25 (`3 series, 3 documented, 0 unexplained` in both modes).

## Campaign 1920 (2026-11-24)

### Port error fixed — 2nd lesson of the fourth week after Easter (2 May)

1920-05-02 Matins (fourth Sunday after Easter, Easter 4 April): in `port-tables` as in `port-calcul`, REF reads `Ias 1:6-11` (+ `1:12-16` joined) as the second lesson, the port read `Ias 1:21-24` (Monday's 2nd lesson). The first lesson on both sides is `Ias 1:17-20`, Monday's, and the third is the Sunday homily: only the second lesson is wrong.

Codex n. 212: the *Scriptura occurrens* is the Scripture assigned to the first nocturn; n. 213: a lesson already said is not repeated, even an *initium* (the only exception, 1 Co on 13 January); n. 220 a: the second lesson of the Sunday is made of the second and third lessons of the proper, joined without an intervening responsory. SS. Philip and James (1 May) having already proclaimed the *initium* of James (`!Jas 1:1-6`), DO is right: lesson 1 comes from Monday (`1:17-20`) through the `StJamesRule` device, lesson 2 remains the Sunday's (`1:6-11` + `1:12-16`).

Perl trace on an instrumented detached worktree of `origin/<reference-branch>` (`warn()` at `specmatins.pl:905` and in `StJamesRule`/`prevdayl1`, ~1883-1932), `date1=5-2-1920`: the winner is `Tempora/Pasc4-0.txt`, the capture is `Jas`, `$latw{Rank}` contains `Dominica`. The Dominica branch of `StJamesRule` only runs for `num=1` (`w1exists=1`, `Ias 1:17-20`); for lessons 2 and 3 `w1exists=0`, i.e. the rule is not filtered by the date or weekday but by a side effect of `prevdayl1()`: its `if ($day = 0)` (assignment instead of comparison, ~1927) zeroes the global `$day` from the first call on, so that the following calls look for `Sancti/05-00.txt` and find nothing. The `Jacobi|Joannis` arm does not read `$day` and keeps applying to all lessons of 11 May (1944/2023/2020).

The port, for its part, applied the Dominica arm to all lessons since `occurrence.stJamesRuleName` (commit 86f2cc1) repaired the Lua capture: the rule, previously dead, now also ran on lesson 2. Fixed in `occurrence.decideStJamesLectio`: the Dominica arm alone receives the `num == 1` guard, with a comment of the trace; two targeted tests (one at `previewLectio` level, one at `decideStJamesLectio` level with the same `Sancti/12-27` probe as the existing tests).

No DO error: do not add an `erreurs_do.moon` rule. Verification: port corpus regenerated in isolation from THIS worktree (emulator luajit + xvfb, `tables` and `calcul`) for 1920-05-02, 1944-05-11, 2023-05-11 and 2020-05-11, grouped comparison of the four references at the same commit `9918f8d7ed`: `strictcompare --erreurs-do --dates` gives in both modes `0 series, 0 unexplained` and `32 (date, hour) pairs compared; 0 difference runs`.

## Campaign 2008/2038 (2026-11-27)

Four deliberate port corrections, conforming to the 1960 Codex and absent from DO, were still "unexplained" by `strictcompare --erreurs-do`: Saint Mary on Saturday, 12 January (n. 23, n. 78; commit `37621b9`), vigil of S. Lawrence on Saturday 9 August (nn. 32-33; commit `3a4c5e0`), Passiontide feria on the Friday after the first Sunday of the Passion with the Vespers and Compline of the eve (Codex calendar, *Variationes in calendario* n. 5 l, n. 108; commit `0376a6d`) and oration of Lauds at Vespers outside Lenten and Passiontide ferias (n. 248; commit `0376a6d`). Their identifiers `07-` to `10-` are now in `dev-tools/erreurs_do.moon` (RULES, IDS) and covered by `dev-tools/test_erreurs_do.moon` (recognized case and neighbouring case).

Measurement: local clones, `DO_REPO` = copy of `divinum-officium`, `DO_REF=origin/<reference-branch>` (`9918f8d7ed`, 2026-11-21), `dev-tools/campagne.sh` on 2008 and 2038, then `strictcompare --erreurs-do --port <year>/port-tables --reference <year>/ref --top 5000`.

| year | series | documented | unexplained | of which 07 | 08 | 09 | 10 |
|---|---|---|---|---|---|---|---|
| 2008 | 670 | 668 | 2 | 60 | 111 | 490 (+1 with 08) | 5 |
| 2038 | 551 | 549 | 2 | 0 | 0 | 491 | 2 |

Without the four rules: 668 unexplained in 2008, 495 in 2038. The two series remaining each year are deliberately not classified: 2008-01-19 and 2038-01-19 Lauds (commemoration of S. Canute omitted) and 2008-09-15 and 2038-09-15 Lauds (commemoration of S. Nicomedes omitted). These are first-class days in the reference-fork data (n. 111 a): a peculiarity of the reference, not a rule of the repository. The other identifiers counted in 2038 are older (`02`: 1, `03`: 53, `04`: 2).
