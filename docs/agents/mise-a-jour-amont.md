# Updating from the Perl upstream

Procedure for bringing divinum-officium changes into the port (the reference
branch of jperon's fork). Measurement details and false positives:
docs/agents/verification.md.

## 1. Fetch and classify the upstream

`DO_DIR` is a local checkout of divinum-officium, `DO_REF` its remote-tracking
ref for the reference branch (`origin/<reference-branch>`).

```sh
git -C "$DO_DIR" fetch
REF=$(cat <previous reference corpus>/REF_COMMIT)
git -C "$DO_DIR" log --oneline "$REF..$DO_REF"
git -C "$DO_DIR" diff --stat "$REF..$DO_REF"
```

Read the upstream read-only — `git show "$DO_REF:path"` or a detached
worktree — never `checkout`/`reset` the user's copy. Classify the commits:

- **data only**: texts and tables (`web/www/Latin/...`, `Tabulae/...`,
  `Martyrologium/...`);
- **Perl code**: `web/cgi-bin/horas/*.pl`, `specials/*.pl`,
  `DivinumOfficium/*.pm` — a code change alters the output without any data
  moving, and it is the most frequent cause of differences.

## 2. Fresh data for the port

The emulator's SQLite database may be stale: never measure with it. Generate
with a private DATADIR and a forced download:

```
GENCORPUS_DATADIR=<datadir> \
GENCORPUS_ZIP_URL=https://github.com/jperon/divinum-officium/archive/refs/heads/<reference-branch>.zip \
GENCORPUS_REFRESH=1
```

## 3. Generate reference and corpus

Reference (detached read-only worktree, `REF_COMMIT` written into the corpus,
2 jobs by default):

```sh
dev-tools/gencorpus_ref.sh <refout> 2026 "$DO_REF" 2
```

Port, under headless Xvfb, at low priority, from the koreader root:

```sh
nix-shell -p xvfb-run --run "xvfb-run -a env GENCORPUS_YEAR=2026 \
  GENCORPUS_OUTDIR=<out> GENCORPUS_DATADIR=<datadir> \
  GENCORPUS_ZIP_URL=https://github.com/jperon/divinum-officium/archive/refs/heads/<reference-branch>.zip \
  GENCORPUS_REFRESH=1 dev-tools/emu-luajit.sh gencorpus.lua"
```

Both scripts already run under `nice -n 19 ionice -c3`; keep parallelism low
(shared machine). A page whose section title is missing produces `ERROR.txt`,
never an empty file.

## 4. Measure and fix

```sh
dev-tools/strictcompare --port <out> --reference <refout> --top 40
```

Handle difference classes by decreasing frequency (one class = one generic
fix, not one date). One branch/worktree per class
(docs/agents/parallel-worktrees.md), exact cause quoted (Perl file and line),
test added to the spec. Regenerate the isolated date before concluding a bug;
a catastrophic difference is first checked by regenerating the reference.

## 5. Merge

Conflicts on compiled `.lua` and `.lua.sha256`: **never merge the text**.
Restart from the merged `.moon`:

```sh
moonc -p occurrence.moon > occurrence.lua
sha256sum occurrence.moon | cut -d' ' -f1 | tr -d '\n' > occurrence.lua.sha256
```

The sidecar is the sha256 of the `.moon` source (not of the `.lua`), 64 hex
digits, no trailing newline. Same for `spec/unit/breviarium_spec.lua`
(recompile from the `.moon`; busted loads the committed `.lua` as-is). Then
`dev-tools/runspec.sh` (full suite), then a new corpus and a new measurement
until zero difference.

## 6. Pitfalls encountered

- Stale emulator SQLite database: it fabricates fake bugs.
- Vespers section title is "Vesperæ", while the identifier and file name stay
  `Vespera`.
- `nix run .#test -- front breviarium` no longer works (spec links removed in
  koreader): use `dev-tools/runspec.sh`.
- SDL: take the one pinned by the flake, not `<nixpkgs>` (incompatible glibc).
- Two simultaneous `runspec.sh` used to step on each other (fixed: `spec/brev-<pid>` link).
- `runspec.sh` launched from a worktree requires `KOREADER_DIR`.
- The martyrology is generated: `Martyrologium/MM-DD.txt` + `Mobile.txt`,
  referenced by `@Martyrologium/MM-DD:key`.
- Uncommitted user work in the main checkout: protect it with `git stash`
  during a merge, and remember that `runspec.sh` tests the working copy.

## 7. Report of the November 2026 update

217 differences at the start, 0 at the end over the 2920 hours of 2026 (365 × 8),
case, accents and punctuation included. Classes settled: martyrology
(generation, `{anticipatur}`, elogia without a title), the "*" mark of
half-verses, Lauds of 17-23 December ("ex Psalterio secundum tempora"),
contracted lessons 4/5/6 of Matins, doxology of Prime. Yearly transfers are now
computable rather than tabulated: see docs/agents/translations.md.
