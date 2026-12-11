# breviarium.koplugin (KOReader, MoonScript)

## Mission
Offline daily Roman breviary (1960/1962 rubrics, Latin) for KOReader, ported
from the divinum-officium Perl. The output must match the Perl reference
exactly (case, accents, punctuation): strict comparison, no tolerance.

## Layout
Standalone git repository nested at `custom_plugins/breviarium.koplugin`,
not tracked by koreader. Never commit from the koreader root.

## Commands
- Tests: `dev-tools/runspec.sh [busted args]` (works from a worktree; set
  `KOREADER_DIR` if the koreader root differs). Run only targeted specs, each
  under `timeout 60`; never the full suite unless asked.
- After editing `spec/unit/breviarium_spec.moon`:
  `moonc -p spec/unit/breviarium_spec.moon > spec/unit/breviarium_spec.lua`,
  otherwise new tests silently do not run.
- After editing any `X.moon`: `moonc -p X.moon > X.lua` then
  `printf %s "$(sha256sum X.moon|cut -c1-64)" > X.lua.sha256`.
- `main.lua` is written by hand (there is no `main.moon`): never regenerate
  it with `moonc`.
- Port corpus: `dev-tools/emu-luajit.sh gencorpus.lua` (`GENCORPUS_YEAR`,
  `GENCORPUS_OUTDIR`, `GENCORPUS_ONLY_DATE`, `GENCORPUS_FROM_DATE`).
- Reference: `dev-tools/gencorpus_ref.sh <outdir> [year] [ref] [jobs]`.
- Compare: `dev-tools/strictcompare --port <dir> --reference <dir> --top 40`.
- Heavy commands: `nice -n 19 ionice -c3`, low parallelism (shared machine);
  `runspec.sh` and `gencorpus_ref.sh` already do it.

## Rules
- MoonScript: never a `class`; never an explicit `end`; parenthesize
  `(a\match "x") or (b\match "y")`.
- Never edit generated data by hand (sqlite, exported GABC, HTML).
- Never invent a liturgical or musical rule: cite the source (LU 1961 page,
  file:line); if unproven, report it instead.
- Shared function: fix the caller, not the function, unless it is wrong for
  everyone.
- Parallel worktrees are created in THIS repository:
  `git worktree add -b agent-<x> /tmp/breviarium-worktrees/<x> master`, not
  through the Agent tool's isolation.

## Silent traps
- Reference = the reference branch of jperon's fork, NOT upstream master.
  Read data via its remote-tracking ref (`git show <ref>:<path>` or a detached
  worktree), never the working copy after a mere fetch; never
  reset/checkout the user's checkout.
- A catastrophic difference: first regenerate the reference for that date.
- Regenerate an isolated date before concluding there is a bug.
- `dayOfWeek`: 0=Sunday; verify it by probe.
- A stale committed `.lua` silently runs the old assertions: after `moonc`,
  check `git diff --stat`.

## Index
- docs/agents/design.md — architecture, sub-projects, porting decisions and measurements: before touching the engine.
- docs/agents/todo.md — what remains, the exhaustive-verification plan, measurement commands, known traps: at the start of a campaign.
- docs/agents/verification.md — reference corpus, comparison tools, Perl instrumentation, tests, rubric checks, settled differences: before any measurement.
- docs/agents/verification-ui.md — Xvfb emulator, `dev-tools/smoke_ui.sh`, click coordinates, UI walkthrough, pitfalls: before any interface test.
- docs/agents/emulateur.md — sung office captured under Xvfb (`dev-tools/emulateur_office.sh`): before checking the visual rendering of chant.
- docs/agents/parallel-worktrees.md — parallel agents, worktrees, merge, cleanup: before parallelizing.
- docs/agents/translations.md — Transfer/Stransfer tables, createTransferTables.pl, transfers.moon, comparison: before touching transfers.
- docs/agents/mise-a-jour-amont.md — procedure to update from the Perl upstream: before any pull of divinum-officium.
- docs/agents/separation-lib.md — library (Lua 5.1-5.5/LuaJIT, MoonScript) / KOReader UI separation, EPUB CLI, redbean: before any splitting work.
- docs/agents/cantus.md — "Officium cum cantu": scores, cutting, psalmody (tone read in the antiphon, first verse chanted, rest pointed, fixed formulas), settings, cache, images, Xvfb tests, limits: before any work on chant.
- docs/agents/cantus-todo.md — remaining sung-office defects (TODO list): before picking a chant task.
- docs/agents/invitatorium.md — GregoBase/LU invitatory tones, matching to the antiphon's mode/variant, fully chanted rendering at Matins: before any work on the invitatory.
- docs/agents/audit-annee.md — 2026 audit: chanted/text genres, top texts left in text and causes, re-run command: before working on the complete sung Office.
- docs/agents/completorium.md — Compline: pieces, port and LU 1961 tones, fixed differences and corrections to carry into gabc: before touching Compline tones.
- docs/agents/rubricae-couverture.md — number-by-number coverage of the 1960 Codex by `dev-tools/rubricae_check`, and real differences: before adding or changing a rubric check.
- docs/agents/moonscript.md — MoonScript reference: before writing MoonScript.
- docs/codex-rubricarum-1960.md — official Latin text of the Codex Rubricarum (1960); cite it (n.) to justify any liturgical rule.
- docs/issues-divinum-officium/ — draft issues for divinum-officium (English): never post without jperon's explicit agreement.
