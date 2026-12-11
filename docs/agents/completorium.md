# Compline: inventory of pieces and tones

J1 measurement then J2 corrections (2026-12-07). Reference: **Liber Usualis
1961** (hereafter LU, printed pages; text read by `pdftotext` from the PDF on
the machine, no Antiphonale 1960 is available here). Only rules explicitly
written in the LU are concluded.

## Method

- Office generated like `plugin.moon`: `office_hours.office` on
  `verif-office/brevdata/data/current.sqlite3`, version "Rubrics 1960 - 1960".
- Usage conditions: `cantus_context.forOffice`, with the numeric rank of
  `occurrence.today(latin, version, j, m, a, "Laudes")` (the rank that
  `showOfficeForDate` passes). Dates: 2026-12-07 (rank 3), 12-08 (6.01),
  12-13 (6.01), 12-10 (2.1), 12-25 (7), 2026-04-05 (7), 07-15 (2.2).
- Lookup: `gabc_lookup` and `gabc_tones` of gabc.koplugin (read-only),
  `gregobase-office.sqlite` database (read-only), default preferences
  (Solesmes 1961, Solesmes, Solesmes 1934, Vatican, then the others).
- Output measured by the real passes (`html.htmlizeOffice`) with a stub engine
  naming each image after the engraved chant; the file
  `tmp-hibreak-2026-12-07-cantus.html` (not versioned, generated on the
  e-reader) carries the observation, not the numbers.

## Hour title: to be checked

On 2026-12-07, the Compline section is titled **"In Conceptione Immaculata
Beatæ Mariæ Virginis ~ I. classis"** while the rank used for the conditions is
**3** (S. Ambrose, III classis, rank of Lauds). The choice of chants therefore
depends on a rank that is not the one in the hour's title. Not fixed here; to
be settled.

## Common pieces (final survey of 2026-12-07)

`Port` = what breviarium actually renders; the identifiers are GregoBase ones
in the exported database.

| order | piece | port | source (LU 1961) | verdict |
|---|---|---|---|---|
| 1 | `V. Jube, Dómine, benedícere.` | 900206 (image) | p. 262: chanted, on the lesson tone | **fixed** (J3): Roman melody imported (AR 1912 p. 29*) |
| 2 | `Benedictio. Noctem quiétam…` + `R. Amen.` | 900207 (one image, the text's `R. Amen.` removed) | p. 262, recto tono | **fixed** (J3): MRoth1910, Vesperale-Romanum |
| 3 | Short lesson `Fratres: Sóbrii…` + `V. Tu autem… R. Deo grátias.` | generated GABC (`psalmodia.lessonGabc`) | p. 262: chanted | **fixed** (J3): chapter cadences (p. 123), lesson punctum |
| 4 | `V. Adjutórium nostrum… R. Qui fecit…` | text | p. 262: simple tone, recto tono, third at the end | partial difference: formula missing, left as text |
| 5 | Pater noster, Confíteor, Misereátur, Indulgéntiam | text | p. 263: silence or recto tono | conforming |
| 6 | `V. Convérte nos… R. Et avérte…` | 900205 (one image) | p. 263: proper melody | **fixed** (J3): AR 1912 p. 45 |
| 7 | `V. Deus in adjutórium…` + Gloria + Alleluia | `deus_simple` 8235 | p. 263: "Ferial Tone", even on Sunday | **fixed** (festive tone 7417 before) |
| 8 | `Ant. Miserére…` + Ps 4, 90, 133 | antiphon 1896 (mode 8); tone 8G; 1st verse chanted, following ones pointed | pp. 264-266 | conforming to the antiphon's tone |
| 9 | Hymn `Te lucis ante términum` | see date table | pp. 266-269, 326-327, 367 | variable, see below |
| 10 | Chapter `Tu autem in nobis es…` | generated GABC (`psalmodia.capitulumGabc`) | p. 269: chanted; chapter tone p. 123 | **fixed** (J4): chapter tone, response included |
| 11 | Short responsory `In manus tuas` (body, R., V., R., Gloria, R.) | one chant for all parts | pp. 269-270 | variable; the Gloria was pointed in 8G before J2 |
| 12 | `V. Custódi nos… R. Sub umbra…` | 900203 (one image; 900204 in Paschal time) | p. 270: proper melody | **fixed** (J3): Lib. ant. 1960 pp. 62-63; **J4**: response chanted |
| 13 | `Ant. Salva nos…` + Nunc dimittis | antiphon 2924 (mode 3), tone 3a | p. 271 | conforming |
| 14 | `V. Dómine, exáudi… R. Et clamor…` | text | pp. 272-273; oration tone p. 124 | **fixed** (was chanted `in_dir`) |
| 15 | `V. Dóminus vobíscum…` | absent from the DO text, so nothing | p. 273 | to note: omission in DO |
| 16 | Oration `Vísita, quǽsumus…` | text | p. 273; ferial oration tone p. 124 | partial: not chanted (accepted choice) |
| 17 | `V. Benedicámus Dómino…` | `benedicamus_completorium`: simple tone | p. 273; same formula as the little hours p. 240, without Fidelium | **fixed** (rank tone before) |
| 18 | `Benedictio. Benedícat et custódiat…` | text | p. 273: recto tono | conforming |
| 19 | `Ant. Alma Redemptóris…` + `V. Ángelus Dómini…` | antiphon 2238 (mode 5); versicle text | pp. 273-274 | antiphon conforming; **versicles fixed** (were `in_dir`) |
| 20 | `V. Divínum auxílium…` | text | p. 277: recto tono | conforming |

## Date-dependent pieces (final state)

| date | Compline title | Te lucis | In manus tuas | Salva nos | Marian antiphon | Benedicamus |
|---|---|---|---|---|---|---|
| 12-07 | Immaculate Conception, I cl. (rank 3) | 4659 *In Adventu*, m2 | 9764 *in Adventu*, m4 | 2924 m3 | Alma Redemptoris | simple |
| 12-08 | Immaculate Conception, I cl. | 4659 *In Adventu* | 9764 | 2924 | Alma Redemptoris | simple |
| 12-13 | Dominica III Adventus, I cl. | 4659 *In Adventu* | 9764 | 2924 | Alma Redemptoris | simple |
| 12-10 | Feria V Adv. II, III cl. | 4659 *In Adventu* | 9764 | 2924 | Alma Redemptoris | simple |
| 12-25 | Nativity, I cl. | 1843 *in dominicis per annum*, m8 | 7667, parts m6 | 2924 | Alma Redemptoris | simple |
| 04-05 | Resurrection, I cl. | hymn omitted (Easter octave, p. 277) | responsory absent (same exception) | antiphon `Allelúja` 7836 (Solesmes 1934, no mode) | Regina cæli | simple |
| 07-15 | S. Henry, III cl. | 1843 *in dominicis per annum*, m8 | 7667, parts m6 | 2924 | Salve Regina | simple |

### Te lucis

- p. 266: "On Ordinary Sundays and Minor Feasts" = 8th mode; "On Solemn
  Feasts" = 4th mode.
- p. 269: seasonal cross-references: Advent p. 326, Christmas p. 367, Lent
  p. 540, Passion p. 577, Ascension-Pentecost p. 844, Pentecost p. 862.
- p. 327: Advent tone "all during Advent until Christmas Eve exclusive,
  **even on Feasts**"; exception: Immaculate Conception and its octave, the
  ordinary tone of B.M.V. feasts; Sunday within the octave and octave day (if
  Sunday): Advent tone.
- p. 367-368: Christmas tone (8th mode), until the eve of Epiphany.

The port chooses by identifier when the season is known
(`psalmodia.SEASONAL`): Advent → 4659, Paschal time → 1845, otherwise 1843.
Verdicts: 12-10, 12-13 and 07-15 correct; 12-07/12-08 should take the B.M.V.
tone (missing from the database); 12-25 the Christmas tone (missing from the
database).

### In manus tuas

LU p. 269 (ordinary time), p. 270 (Advent), p. 270 (Paschal time). The port
chooses 9764 in Advent, 12649 in Paschal time, and leaves the normal lookup
otherwise (7667). The seasonal variants are in the database but without a
condition distinguishing them.

## Corrections made (J2)

One cause per commit, each with a targeted spec:

1. `psalmodia: ferial tone of Deus in adjutorium at Compline` — LU p. 263.
2. `cantus_context: "post Octavam Pentecostes" is not Paschal time` —
   2026-07-15 triggered `tempus_paschale`; Paschal time ends on the Friday
   after Pentecost (LU p. 275).
3. `psalmodia: the lines of the short responsory are not versicles` — the
   psalmody pass pointed the Gloria of the responsory on the psalm tone (8G)
   and diverted V. Redemísti / R. Comméndo.
4. `cantus: Jube domne and Converte nos stay in text without a formula`.
5. `cantus_context: adventus condition (date and title)`.
6. `psalmodia: Benedicamus and seasonal Compline melodies` —
   `benedicamus_completorium` (LU p. 273) and `seasonalId` (LU pp. 326-327,
   268, 270).
7. `cantus: Compline - unchanted texts and seasonal melodies by identifier` —
   Adjutorium, conclusion, Marian versicles in text; identifier resolution in
   the database.

## Verified clarifications from the user

| clarification | verification | state |
|---|---|---|
| Jube domne on the lesson tone, not the versicle tone | LU p. 262: chanted with the lesson; `in_dir` is the oration tone (LU p. 124) | lesson tone absent from gabc/database → text |
| Adjutorium nostrum: simple, recto tono + third, or text | LU p. 262 | formula absent → text |
| Deus in adjutorium of Compline ≠ Vespers | LU p. 263 "Ferial Tone" vs p. 250 | fixed (8235) |
| Te lucis: proper tone for feasts of the Blessed Virgin / by season | LU pp. 266-269, 326-327, 367 | Advent and Paschal chosen by id; B.M.V. and Christmas missing from the database |
| Conclusion Domine exaudi / Et clamor not chanted | LU pp. 272-273 | fixed (text) |
| Benedicamus of Compline on its own tone | LU p. 273; same formula as p. 240, without Fidelium | fixed (`benedicamus_completorium`) |
| Versicles of the Marian antiphons not chanted | LU pp. 273-275 | fixed (text) |

## Corrections to carry into gabc (outside this repository, unmodified)

1. **Missing Roman melodies**: the tones of Jube domne, Converte nos, Noctem
   quietam and Custodi nos are now imported (900203-900207, see §5 of
   complies-melodies.md) and the port chooses them by identifier. Still
   missing: simple Adjutorium (p. 262), responsory `Qui fecit cælum et terram`
   (p. 262). For the chapter `Tu autem`, generic chants exist (e.g. 12367,
   Solesmes, mode 1) but the port now handles the chapter (J4 below): the
   chapter tone is generated from the text, the generic chant is not used.
2. **Season conditions**: `match_conditions` only knows `dominica, feria,
   simplex, minor, major, tempus_paschale, memoria`. Add `adventus` (Te lucis
   4659, In manus 9764/12702) and the Christmas (p. 367), B.M.V. (p. 327),
   Lent (p. 540), Passion (p. 577), Ascension (p. 844), Pentecost (p. 862)
   tones with their condition; the port could then leave its `SEASONAL` table.
3. **Easter antiphon `Allelúja`**: only 7836 (Solesmes 1934, no mode, "in
   feriis ad Tertiam TP") is matched; no proper Compline melody in the
   database.

## J3 (2026-12-08): pieces chanted by identifier

- **Jube domne**: 900206 (AR 1912 p. 29*), one image.
- **Blessing**: 900207, a single image for `Noctem quiétam…` and
  `R. Amen.` (the GABC carries the response; the text line is removed).
- **Short lesson**: GABC generated by `psalmodia.lessonGabc` from
  `gabc_tones.parse_verse` (public API): recitation `h`, flex `f.` on a member
  of ≥ 4 syllables, metrum `g f h h h.` at the last colon, punctum `d.`, then
  `Tu autem…` (`h g f`, `h.`, `d.`) and `Deo grátias` (`h h h d d.`). LU p. 262
  formula reproduced; without `parse_verse`, the piece stays in text with a
  warning.
- **Converte nos**: 900205 (AR 1912 p. 45), one image for the V. and the R.
- **Custódi nos**: 900203 (Lib. ant. p. 62) or 900204 in Paschal time
  (p. 63, with Alleluia), one image for the V. and the R.
- **Remaining in text**: Adjutorium nostrum, the verses of the Marian
  antiphon, the conclusion and the oration.

Verified under Xvfb (`SMOKE_GABC=1`, `SMOKE_FAKETIME="2026-12-08 10:00:00"`,
captures in `verif-office/tmp/u-ui-complpieces-1/`): Jube and blessing p. 138,
lesson + Tu autem + Deo grátias p. 139, Converte nos p. 140, Custódi nos
pp. 147-148, no Lua error. Specs: `--filter="render psalmodia"` 28/28 and
`--filter="render cantus"` 28/28.

## J4 (2026-12-08): chapter chanted and response of Custódi nos

- **Chapter**: `psalmodia.units` recognizes, in a `[Capitulum…]` section, the
  chapter line (with or without `v.`) followed by `R. Deo grátias`, at all
  Hours except Matins (Codex n. 240). `psalmodia.capitulumGabc` generates the
  GABC on the chapter tone (LU 1961 pp. 123-124, formulae transcribed in
  gabc's complies-melodies.md § "Exact chapter formula"): recitation `h`;
  metrum at the main pause (last colon, else semicolon), `h` on the tonic
  accent of the last word (a monosyllable takes its own syllable), `g f`
  before and `h` up to the pause (`h.`); the alternative formula B of the
  Liber for monosyllabic or Hebrew endings is not placed (its anchor is not
  fixed safely), so a member too short for A leaves the chapter in text;
  flex on the last comma of a long member, before the metrum or between
  metrum and point (the accent stays on `h`; the final takes `f.`; the first
  of two post-tonics takes the hollow `fr`; `f.` alone for a monosyllabic or
  unresolved final; an impossible flex never sends the chapter back to
  text); point `f e f` anchored on the last
  word's accent; response `h h f e e f`. Without a main pause: recitation and
  point only. A text that cannot be placed reliably (undeterminable accent,
  missing final period, no syllabification) stays in text with a warning.
- **Custódi nos**: the Roman GABC 900203/900204 chants the V. but leaves the
  response "Sub umbra…" without notes. `psalmodia.completeCustodi` chants it
  in memory on the V.'s formula (recitation `f`, final cadence of the V.),
  without touching the database. Roman witness: `veromary__roman-compline`
  (`common/custodi.gabc`, read-only) sings the response on the same formula;
  it has no identifier in the export. `900003` (bbloomf/compline, GitHub)
  chants V. and R. but on the Advent tone. No database modified.
- Specs: `--filter="render psalmodia"` 31/31, `--filter="render cantus"`
  28/28. Xvfb run `SMOKE_GABC=1`, `SMOKE_FAKETIME="2026-12-08 10:00:00"`,
  `KOROOT=/tmp/psalmi-emu`, captures in `verif-office/tmp/u-ui-capit-1/`: the
  Office cum cantu opens without Lua error; the chapter and Custódi pages
  appear blank in the emulator (unexplained page-rendering defect), but the
  engraved images from the cache (`2026-12-08-cantus.files/e0c22be8…-01..03.png`
  for the chapter, `ceefec9d…-01..02.png` for Custódi) do carry notes and
  words.

## Visual verification (Xvfb, 2026-12-07 and 2026-12-08)

`smoke_ui.sh`, `SMOKE_GABC=1`, `SMOKE_FAKETIME`, throwaway HOME, `KOROOT` of
the local shim; no unknown Lua error in the log in either run.

- 2026-12-07: document "Officium cum cantu — 2026-12-07", Compline pp.
  120-132; captures in `verif-office/tmp/u-ui-compl-1207g/` (120-125) and
  `u-ui-compl-1207h/` (126-132): hymn p. 127, `In manus tuas` p. 128,
  `Salva nos`/Nunc dimittis p. 129, `Alma Redemptóris` p. 132.
- 2026-12-08: 149-page document, Compline pp. 137-149; captures in
  `verif-office/tmp/u-ui-compl-1208c/` (137-149): hymn p. 144, `In manus
  tuas` p. 145, `Salva nos` p. 146, conclusion/Benedicamus p. 148,
  `Alma Redemptóris` p. 149.

Copies of the captures in `tmp/complies-1207/` and `tmp/complies-1208/` of the
worktree (not versioned).

## Limits

- The rank used for the conditions is that of Lauds, not that of the Compline
  hour title (see above).
- The B.M.V. tone of Te lucis and the Christmas tone are not in the database:
  the port documents them, it does not invent them.
- Pieces the database does not carry remain in text.
