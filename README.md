# breviarium.koplugin

The daily Roman breviary on your KOReader e-reader, offline: the Office of
the day (1960/1962 rubrics, in Latin), computed on the device from the
[divinum-officium](https://github.com/DivinumOfficium/divinum-officium)
liturgical data. No Perl, no network needed once the data is downloaded.

## What it does

- Shows the Office of any day: Lauds and Vespers with the real liturgical
  text (winner and commemoration, antiphons, complete psalms, chapter, hymn
  and versicle, oration, preces), and a partial Matins (invitatory, lessons,
  responsories in progress).
- Browses the liturgical calendar: pick a Sunday or feast, go to yesterday,
  today or tomorrow, or choose any date.
- With [gabc.koplugin](https://github.com/jperon/gabc.koplugin) installed,
  can also display the **sung** Office ("Officium cum cantu"): antiphons,
  hymns, responsories and the invitatory are engraved from the GregoBase
  chant database, and the psalm verses are pointed.

Everything is computed locally on the e-reader; the plugin never goes
online by itself. The liturgical text is Latin; the interface is in Latin
as well.

## Install

Custom plugins live outside KOReader's `plugins/` directory:

1. Copy the `breviarium.koplugin` folder into a `custom_plugins` folder.
2. On the e-reader: *Menu → Settings → Plugin management → (long press) →
   additional plugin paths*.
3. Add the `custom_plugins` folder, then enable *Breviarium*.

For the sung Office, install `gabc.koplugin` the same way.

## Use

- *Breviarium → Depromere data…* (download data) downloads the
  divinum-officium archive and builds the local database. Once data is
  present, the entry reads *Renovare data (hodie parata)*, *Renovare data
  (heri parata)* or *Renovare data (parata ante %1 dies)* (update data, with
  the elapsed days). Updates are always manual.
- *Breviarium → Officium…* (today's Office) or *Officium crastinum…*
  (tomorrow's) displays the day's Office.
- *Breviarium → Calendarium…* shows the liturgical calendar; picking a day
  opens its Office.
- With gabc: *Officium cum cantu…* for the sung version, *Cantus* for the
  chant settings, and a long press on a calendar cell opens the sung Office
  of that date.

## Settings

- Data source URL (*Fons datorum (repositorium/ramus)…*): by default the
  divinum-officium archive; can point to a fork or branch.
- With gabc: which Hours get chant (*Horæ cum cantu*), the order of the
  chant-book versions tried (*Ordo versionum…*; *Ordinem restituere* resets
  it), and whether to chant the recitative pieces (*Versus et recitativa
  notare*: versicles, chapter, short lesson, Adjutorium).

## Limits

- Not every Hour is fully assembled yet: Lauds and Vespers are the most
  complete; Matins is partial (see *Development* below).
- Pieces with no chant in the database stay as text; the tone is sometimes
  undecidable and then falls back to the mode's final, reported in the log.
- The rank used for chant conditions is that of Lauds, not of the hour's own
  title (a known open point for Compline).
- Latin and the 1960 rubrics are fixed; there is no language or
  rubrical-version setting.

## Data

The downloaded corpus is stored in
`DataStorage:getDataDir!/breviarium/`: `data/current.sqlite3` (the active
database) and `settings.lua`. A successful update is swapped in atomically —
a partial download is never used.

## Development

Source, architecture, tests and the ongoing porting work are documented for
agents and contributors in [AGENTS.md](AGENTS.md) and
[docs/agents/](docs/agents/). In short: MoonScript compiled to Lua, tests with
`dev-tools/runspec.sh`, strict comparison against the reference Perl with
`dev-tools/strictcompare`.

## Credits

- Liturgical texts, calendar and rubrics: the
  [divinum-officium](https://github.com/DivinumOfficium/divinum-officium)
  project and jperon's fork of divinum-officium.
- Chant: the [GregoBase](https://gregobase.selapa.net/) database, the
  *Liber Usualis* (1961) and the *Antiphonale Romanum* (1960) as references;
  engraving by `gabc.koplugin`.
- Codex Rubricarum 1960 text included in `docs/` as the rubrical authority.

## License

MIT, Copyright (c) 2026 jperon: see [LICENSE](LICENSE). Third-party
attributions (divinum-officium texts, the embedded MoonScript compiler, the
Codex Rubricarum 1960 transcription) are in [NOTICE](NOTICE).

## Contributing

Issues and fixes are welcome. Keep the strict comparison against the Perl
reference green, add a targeted test for every fix, and never invent a
liturgical or musical rule: cite the source (LU 1961 page, Codex article,
`file:line`). See [AGENTS.md](AGENTS.md) for the exact commands.
