# Verifying the interface in the KOReader emulator

## Principle

`dev-tools/smoke_ui.sh <output> [steps…]` starts the KOReader emulator
**only** under Xvfb, with the plugin **of the current repository** (worktree
included), executes a sequence of actions, collects the PNG captures and the
log into `<output>`, then fails on any Lua error that occurred during the run.

No window is opened on the user's screen, no e-reader is involved, no
`gencorpus`/campaign is launched. Heavy commands run under
`nice -n 19 ionice -c3`.

The `<output>` directory must be under `verif-office/tmp/u-ui-*` (or any
scratch directory outside the repository): it contains
`koreader/` (isolated copy of the emulator, absolute symlinks, only
`plugins/breviarium.koplugin` pointing at this repository), `home/` (throwaway
HOME), `emulateur.log`, `xvfb.log`, `import.log` and the captures.
`SMOKE_REUSE=1` keeps the existing HOME to test persistence after a restart.
`KOROOT` and `BREVDATA_SRC` override the emulator and the data source.

The liturgical database (`brevdata/data/current.sqlite3`) is **symlinked
read-only**; `office/`, `cache/` and `settings.lua` belong to the throwaway
HOME. `KO_HOME` is essential: without it `DataStorage:getDataDir()` equals `.`
(the emulator's cwd) and the throwaway settings are ignored.

The log must contain
`FM loaded plugin breviarium at plugins/breviarium.koplugin`; combined with
the `readlink -f` check of the `plugins/breviarium.koplugin` link, this
guarantees that the script really tests this worktree and not the shared
installation. All other plugins are disabled in the throwaway settings: a
blank HOME otherwise makes the `statistics` plugin fail to initialize and its
traceback would mask the errors of the tested plugin. `color_rendering = true`
avoids the first-launch dialog.

## Step grammar

| step | action |
|---|---|
| `click X Y` | left click (virtual-screen coordinates, see below) |
| `wait S` | wait S seconds |
| `shot NAME` | root capture → `<output>/NAME.png` |
| `key K` | xdotool key (`Return`, `Escape`, `3`, …) |
| `type TEXT` | type (no space) |
| `hold X Y` | 1.5 s long press |

Exit codes: 0 = run without unknown Lua error, 1 = Lua error, 2 = emulator not
started or wrong plugin loaded. The log is analysed after 8 s of
stabilization, before the cleanup SIGTERM: a deferred-close error is thus
properly attributed to the tested actions.

## Click coordinates (Xvfb 1100×1500, KOReader window 800×1100 at 0,0)

The captures are in root coordinates: the window occupies `x ∈ [0,800[`,
`y ∈ [0,1100[`, the rest is black. The coordinates below are **root pixels
measured on the captures**. The window is reset to (0,0) at startup; with a
different `SMOKE_W/H`, recalibrate.

### Main menu (from the file manager)

| action | click |
|---|---|
| open the menu | `400 50` |
| Tools/More tools tab | `248 25` |
| "More tools" entry | `100 75` |
| "Breviarium" entry | `120 278` (the neighbouring lines are "Developer options" above) |

Breviarium submenu (order from `plugin.moon:addToMainMenu`): `Officium…`,
`Officium cum cantu…` (if gabc), `Officium crastinum…`, `Officium abscondite
parare`, `Calendarium…`, `Cantus` (if gabc), `Renovare data…`, `Fons
datorum…`. Measured with `SMOKE_GABC=1`: `120 108`, `120 177`, `120 246`,
`120 315`, `120 384`, `120 454`, `120 524`, `120 593` (one line ≈ 69 px).
The entries vary with gabc and the configuration: always recalibrate on the
menu capture before a run.

### Background preparation and progress dialog

At startup, 20 s after the plugin loads ("Officium abscondite parare" setting,
enabled by default), the day's Office is generated in the background if its
cache is not valid: text first, then cum cantu, with a single subprocess at a
time. The "Officium conficitur…" dialog only appears if the user opens the
Office during generation: it attaches to the running work (no second
generation), shows the percentage and the `(done/total)` count, and closes on
a touch without stopping the child. At the end, the Office opens if the dialog
was still displayed; otherwise a "… paratum est. / Postea / Aperi" box offers
to open it.

Run verified on 2026-12-08 (`SMOKE_GABC=1`, `SMOKE_FAKETIME="2026-12-08
10:00:00"`, `KOROOT=/tmp/psalmi-emu`): wait 20 s, navigate the menu during
generation, click "Officium cum cantu…" during engraving, dialog "Officium
conficitur… 13 % (1/8)" (and, on a neighbouring more advanced attempt,
"Officium cum cantu conficitur… 37 % (268/726)"), close, then "Officium cum
cantu paratum est. / Postea / Aperi"; `home/breviarium/office/2026-12-08.html`
and `2026-12-08-cantus.html` are both created. Captures:
`verif-office/tmp/u-ui-prefetch4/` (`03-dialog.png`, `04-closed.png`,
`05-done.png`).

### Calendarium

| action | click |
|---|---|
| previous / next fortnight | `42 78` / `660 65` |
| close | `755 65` |
| cells | columns centred at `x=200` and `x=600`; rows at `y=160, 304, 448, 592, 736, 880, 1024` |

Wait 2 to 3 s after each fortnight change: the widget is closed/reopened and
generating the 28 entries is not instantaneous.

### Reader (produced document)

| action | click |
|---|---|
| reader menu | `400 50` |
| "Table of contents" | `130 108` |
| "Go to page" | `200 451`, then type the digits and `key Return` |
| next TOC page | `550 1070` |

In the TOC, click the **page number** at `x≈555`: clicking an hour's label
expands/collapses its children instead of navigating there. The hour pages
(2026-11-24) are Matutinum 1, Laudes 23, Prima 35, Tertia 44, Sexta 50, Nona
56, Vesperae 62, Completorium 70. The TOC reopens in a different expansion
state depending on the current hour: `Go to page` is more reliable for an
automated run.

Clean close of the reader: `key Escape` twice then click `570 700` ("Exit" in
the confirmation dialog). xdotool's `Home` key does not work: the emulator maps
it to `KeyHome`, not to KOReader's `Home` event.

## Verified run

1. `00-start.png`: file manager, menu, Tools tab, "More tools", Breviarium
   submenu (`breviarium-menu.png`).
2. `Officium…` (`01-office.png`) and `Officium crastinum…` (`crastinum.png`):
   document opens, 78/79 pages, Latin header.
3. Each hour via "Go to page": `02-laudes.png` … `08-completorium.png`.
4. `Calendarium…`: current fortnight, previous/next fortnight
   (`cal-prev.png`, `cal-next.png`), then picking a Sunday (29 November,
   `office-sunday-29nov.png`), a first-class feast (8 December,
   `office-feast-8dec.png`), 2 November (`office-2nov.png`) and Holy Week
   (3 April 2026, `office-holyweek.png`).
5. `Fons datorum…`: URL dialog (`fons-dialog.png`), typing, "Serva", then
   restart with `SMOKE_REUSE=1`: the URL is read back from
   `home/breviarium/settings.lua` (`relance-persist.png`).
6. `Renovare data…`: displays "Data depromuntur…" (never left running until
   the download: the throwaway HOME is killed with the emulator).
7. TOC, "Go to page", clean close of the reader, emulator restart.

The plugin exposes **no** setting for language, rubrical version or transfer
mode: only the repository/zip URL is configurable in the interface. Latin and
the 1960 rubrics are fixed (`VERSION` in plugin.moon).

## Defects looked for / found

- **Build mismatch, not a defect**: the local frontend (commit `0deae5003`,
  2026-10-09) calls `getEPubCFIFromXPointer()`, absent from the emulator's
  `libkoreader-cre.so` (built on 17 Sept., older `base` submodule); on a
  consistently built KOReader, the method exists.
- The script ignores **only** `attempt to call method 'getEPubCFIFromXPointer'
  (a nil value)` and its stack traceback when `strings libs/libkoreader-cre.so
  | grep -q getEPubCFIFromXPointer` fails, displaying it as a warning; any
  other Lua error remains a failure.
- Do not neutralize this method in the plugin: that would mask the EPUB-CFI
  position of documents; the commit `51f44fe` that did so was reverted by
  `bcbea7e`.
- Looked for without success: `(x) =>` callbacks called as plain functions,
  hidden dialog, `scheduleIn` in seconds instead of ms, called undefined
  methods, MoonScript variables assigned in only one branch, widgets lacking
  the assumed methods, cut-off texts, raw gettext keys.
- Office opening time measured in the log: about 2-3 s between "Officium
  conficitur…" and the first refresh of the document (computation in a
  Trapper subprocess, then CRE loading/rendering ~0.1 s). No abnormal
  slowness.
- False positives not to pursue: the `statistics` stacktrace from a blank
  HOME (plugins disabled by the script), the closing error above (emulator
  build mismatch), and navigation clicks that are too fast in the calendarium
  (wait 3 s).
