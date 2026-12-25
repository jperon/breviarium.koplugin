# Officium cum cantu (gabc.koplugin)

The invitatory of Matins is handled separately (psalm 94 fully chanted): see
`docs/agents/invitatorium.md`.

Menu entry "Officium cum cantu…": the same Office, but each sung piece
(antiphon, hymn, responsory, invitatory) whose score exists in the GregoBase
database is replaced by the image of that score. Without a score, the DO text
is left unchanged.

## Recitation in communi

The sung Office ("Officium cum cantu", `with_cantus`) follows the *in communi*
form of Rubricæ generales 1960, nn. 178 c and 247; the non-sung Office stays
the *a solo* recitation, byte for byte.

- `plugin.moon` passes `in_communi: req.with_cantus and true or false` to
  `office_hours.office`, which sets `result.in_communi` on every hour result
  before its preview builder; the five builders in `render/text.moon` carry it
  in their `ctx` (derived contexts copy it).
- `occurrence.dominusVobiscum(latin, ctx, said)` is the single reader of the
  `[Dominus]` section of `Psalterium/Common/Prayers.txt`. In communi it always
  gives lines 1-2 (`V. Dóminus vobíscum. / R. Et cum spíritu tuo.`), including
  where a solo gives line 5 (`secunda «Domine, exaudi» omittitur`) or lines 3-4
  (`V. Dómine, exáudi oratiónem meam. / R. Et clamor meus ad te véniat.`).
  `occurrence.prayer("Domine exaudi")`, `$Domine exaudi` markers,
  `expandDominusVobiscum`, `secundaDomineExaudi` and the `said` Oratio preamble
  all go through it.
- In communi, `occurrence.prayer` renders `Jube, Dómine, benedícere` as
  `Jube, domne, benedícere`; `psalmodia.fixedKey` recognises that spelling as
  `jube_domne`. `dominus_vobiscum` is engraved at Vespers (fixed GABC with its
  response, `whole`), and left in text at Compline like `domine_exaudi`.
- Literal `Dómine, exáudi oratiónem meam` written in the data (dominical and
  ferial Preces, psalm verses, verses of the day) is unchanged: it is said,
  then followed by `Dóminus vobíscum`.

## Cutting measurement (milestone J1)

Probe: `dev-tools/cantus_probe.moon`. For each date it generates the office
like `plugin.moon:showOfficeForDate` (same `breviarium.office_hours` and SQLite
store), cuts the text, computes each unit's key with `gabc_norm.key_for` and
looks it up in the database exported by `gabc_lookup`.

Ground truth: the singable units that `make office-day DATE=…` of the
gabc repository derives from the same
`data/derived/do_office_*.jsonl.gz` and `do_refs_*.jsonl.gz` files (the probe
reproduces `chantableTexts` of `src/lyrics.coffee` to have the whole text,
since the coffee diagnostic truncates at 90 characters).

Measured dates: 2026-12-25 (Nativity), 2026-04-05 (Easter), 2026-02-18 (Ash
Wednesday), 2026-07-15 (S. Henry), 2026-07-19 (ordinary Sunday).

    genre           expected     key    lookup   recall   missing
    antiphona            90       90       90   100.0%        0
    hymnus                6        6        6   100.0%        0
    invitatorium          2        2        2   100.0%        0
    TOTAL                98       98       98   100.0%        0

98 expected pieces **present in the database and actually rendered** by the
port; 98 keys found, 98 matched. 66 expected have no score (noted in review or
absent: verses, chapters, pieces without a candidate). 42 expected in the
database are not rendered by the port, for reasons independent of the cutting
(see "Limits").

Coverage control (no forgotten line): 63 "Ant." lines → 56
antiphon/invitatory units (the gap is 7: the 9 "Ant." of psalm 94 in the
invitatory are a single piece, the only invitatory antiphon); 8 hymn markers →
8 units.

Real examples supporting each rule:

- **Antiphon** — `Ant. Dóminus dixit * ad me: Fílius meus es tu…` (2026-12-25,
  Matins): chopped without the label, key `fa5edd7d3abdb40d`, six versions.
  The final text after the psalm loses the `*` but `normalize_text` ignores
  it: same key, hence same score (see the echo rule below).
- **Invitatory** — `Ant. Christus natus est nobis: * Veníte, adorémus.`
  (2026-12-25): key `bbc4a55d3dd46994`, four versions. Only the first
  antiphon of the block is the piece; the other "Ant. …" are the refrains of
  psalm 94, sung on the psalm tone, not on the invitatory's score.
- **Hymn** — `v. Jesu, Redémptor ómnium…` (Vespers of the Nativity): the
  stanzas are joined (the `_` lines disappear in normalization) and the final
  V./R. pair ("V. Notum fecit Dóminus / R. Salutáre suum") is excluded,
  otherwise it would contaminate the chopped text; key `ef5d8937571ec05f`,
  identical to the corpus's. Same for `v. A solis ortus cárdine` at Lauds.
- **Responsory** — `R.br. Christe, Fili Dei vivi… V. Qui natus es de María
  Vírgine…` (Prime): the responsory lines are joined except the "V. Glória
  Patri…" that the port inserts when expanding `&Gloria` (the DO
  normalization removes `&Gloria`, so the Gloria does not belong to the key).
  The final "R.", sometimes separated by an empty line (`R. Verbum caro factum
  est…`, Tertia case), is attached by comparing its text with the responses
  already seen.
- **Final antiphon B.M.V.** — section `[Antiphona finalis B.M.V.]`: body up
  to the versicle (`V.`/`R.`/`v.`) that follows it; its internal `_` lines
  separate stanzas and are skipped (the corpus chops it entirely,
  `target_cle=entier`). Cutting at the first `_` only hashed the first half of
  the "Ave Regina cælorum" (key `72adea95f8e37641` instead of
  `39cf56762d9b2a5d`, absent from the base at Compline on 2027-02-02); the
  versicle itself is said, not noted (LU pp. 273-275).

## Architecture

- `lib/breviarium/render/cantus.moon` — pure module: `units(text)` cuts,
  `replace(text, chant)` replaces a piece's lines with a token line when
  `chant(unit)` returns HTML (`unit = {genre, text, hora}`), `""` removing the
  piece, `nil` leaving it intact.
- `lib/breviarium/render/html.moon` — `htmlizeOffice(text, opts)` renders the
  tokens as-is. Without `opts`, output identical to the character.
- `cantus_support.moon` — KOReader adapter: detection of gabc.koplugin
  (neighbouring folders, `plugins/`, `custom_plugins/`, the user's plugin
  folder), persisted settings, cache key, engraving callback.
- `plugin.moon` — conditional menu entry, "Cantus" submenu,
  `showOfficeForDate(day, month, year, with_cantus)`.

## Long press in the calendarium

A long press (`ges_events.Hold` → `onHold`, same gesture as KOReader lists) on
a calendarium cell opens the Office cum cantu of **that date** via
`showOfficeForDate(day, month, year, true)` — the same path as the "Officium
cum cantu…" menu. The short press (`Tap` → `on_pick`) keeps its behaviour: the
day's text Office. `lib/breviarium/calendarium.moon` carries, on each cell, a
`hold_callback` closed over its own date; `plugin.moon` only wires the `Hold`
gesture if the cell has one. The `on_hold` parameter of `buildRows` is `nil`
when `cantus_support.available!` is false (same detection as the menu):
without gabc, no cell has a Hold gesture and the long press does nothing.

Verified under Xvfb (`SMOKE_GABC=1`, throwaway HOME, 2026-12-07): long press on
the 6 December cell → `Officium cum cantu — 2026-12-06`, 88 pages, engraved
scores (`tmp/u-ui-calend-hold/cal-hold-cantus.png`); short press on the same
cell → `Officium — 2026-12-06`, 84 pages, no image
(`tmp/u-ui-calend-tap/cal-short-office.png`); without `SMOKE_GABC`, the long
press leaves the calendarium displayed
(`tmp/u-ui-calend-nogabc/cal-hold-nogabc.png`). All three runs are free of Lua
errors. Targeted spec: `--filter="appui long"` (both grid widths, date per
cell, and the absence of callback when `on_hold` is nil).

## Cutting and rendering

Recognized pieces: antiphon (`Ant.`), invitatory (first antiphon of an
`Invitatorium` section), hymn (body after `[Hymnus…]` or `!Hymnus`),
responsory (`R.br.`, or `R.` whose body carries the `*` mediant on the same
line followed by a verse or on the next line, which excludes
`R. Deo grátias.`, the opening versicle and the Gloria response), final
antiphon B.M.V.

Rendering: the first occurrence of an antiphon in an hour becomes the image;
the following echoes (antiphon repeated after the psalm) are removed — the
Latin text is already in the image, and displaying the same score twice would
double the page. Deduplication is done on the chant identifier, converted to a
string (ljsqlite3 returns a cdata<int64>, of which two exemplars with the same
value are two distinct table keys).

Lookup: `gabc_lookup.lookup(text, genre, prefs, conditions)` then, if the genre
gives nothing, fallback to `lookup(text, nil, prefs, conditions)` — the same
piece can be indexed under another genre (the Easter invitatory "Surréxit
Dóminus vere" is registered as `antiphona` in the export).

### Usage conditions (same text, melody of the day)

`lib/breviarium/cantus_context.moon` is a pure module: it reads the day's
title, the `Tempora:`/`Commemoratio:` line and the numeric rank resolved by
`occurrence.today`, and returns a set of true conditions. Mapping
(`docs/variantes-texte.md` of the gabc project): Sunday (`dayOfWeek = 0`) →
`dominica`; temporal day on a weekday (`Feria…`, `Sabbato…`) or without a
feast rank → `feria`; DO rank < 2 → `simplex`, 2-4 → `minor`, ≥ 5 → `major`
(the title "III. classis" alone does not distinguish a semiduplex from a
duplex, hence the numeric rank); Paschal time → `tempus_paschale`;
`Commemoratio:` → `memoria`. A feast on a weekday (any rank, simplex included)
is not a feria; rank conditions are discarded for Sundays and temporal days.
The context is computed once per date in the `showOfficeForDate` subprocess
and passed to `makeChant` and `makePsalmChant`; an old `gabc_lookup` or a
database without `match_conditions` ignores it.

Verified (probe `GABC_SRC=/tmp/gabc-worktrees/cond KOREADER_DIR=… dev-tools/
moonrun dev-tools/cantus_conditions_probe.moon`, read-only) with
`Solesmes 2000s` first in the preferences — so the condition indeed applies
before the version: 2026-12-13 → **#14108** (`dominica`), 2026-12-14 →
**#14109** (`feria`), 2026-12-06 → **#14106** (`dominica`, "Regem venturum"),
2026-04-21 → **#16903** (`minor` + `tempus_paschale`) and **#16905** with
`tempus_paschale` alone. Specs: `--filter="render cantus conditions"` (3/3,
including the two Advent III dates and the two other real conditions),
`--filter="render cantus"` 14/14, `--filter="makePsalmChant"` 1/1.

Confirmed in the interface under Xvfb (`SMOKE_GABC=1`,
`GABC_SRC=/tmp/gabc-worktrees/cond`, `KOROOT=/tmp/psalmi-emu`, `SMOKE_FAKETIME`,
throwaway HOME; links of the two plugins checked with `readlink -f`, log
without unknown Lua error): the same invitatory "Prope est iam Dóminus" is
engraved in mode 4 on 13/12 (`u-ui-cond-1213/02-matin.png`, #14108 *in
Dominicis*) and in mode 6 on 14/12 (`u-ui-cond-1214/02-matin.png`, #14109 *in
Feriis*); the following pages are in `03-page2.png` of each folder, under
`verif-office/tmp/`.

### Responsory in parts

A responsory goes through `lookup_responsory(text, prefs)` as soon as the
database has the `response_parts`/`segments` tables. `cantus.units` provides
the DO text of the responsory (with the `&Gloria1` marker, and not the line
expanded by the port) and the group of real lines: body (`℟.br.` and its
doubled `℟.`), verse, repeat, Gloria, final body. Each part having a segment is
engraved separately in its place; a part without a segment keeps its original
`℟./℣.` line — never the normalized text returned by the API. A single chant
is chosen for the whole responsory, without going back for a missing part.
Without the responsory tables (v1 database), `lookup_responsory` returns `nil`
(or is absent): the whole lookup and the single image remain the previous
behaviour. Verified under Xvfb with the miniature
`gabc.koplugin/test/fixtures/response_mini.sqlite`: 2026-12-25, Prime, page
53, five scores in order (body, verse "Qui natus es de María Vírgine", repeat,
Gloria, body), initial only on the two bodies; production databases did not
yet have these tables on 06-12-2026 (cf. Limits), the exported database used
here (08-12-2026) has them.

### Short responsories engraved as one piece

A short responsory (`R.br.`) of Prime, Terce, Sext, None, Lauds and Vespers is
engraved as a single continuous piece, like `In manus tuas` at Compline (LU
1961 pp. 269-270): body with its mediant, choir repeat, verse, repeat of the
second half, Gloria, repeat of the body. `lookup_responsory` returns the
ordered parts; engraved separately they gave one staff per part, each with
its own clef and leading half bar, and no ℣/℟. `psalmodia.responsoryGabc` joins
them into one GABC: the first part keeps the header and the clef, the following
ones lose their clef, leading bar and end mark, `(::)` separates two parts, and
each part takes the office sign of its DO line (℣ for the verse and the
Gloria, ℟ for the repeats). No melody is invented: each part engraves its
segment; the first repeat of the body has no part of its own in the plan (the
`R.` after `R.br.` belongs to the `corpus` group), so it reuses the body
segment, like the final repeat. When a part has no segment the assembly is
abandoned and the previous part-by-part rendering keeps that line in text.
Compline is unchanged (its `In manus tuas` is already a whole chant, resolved
by identifier or by lookup), and a great responsory of Matins (`R.`) keeps its
parts.

Measured on 2026-12-14: Sext `Osténde nobis` (#3070) and Terce `Veni ad
liberándum` (#3159), five staves before, a single piece after, with ℣/℟ and no
leading half bar. The responsory engravings of six dates (2026-12-14, 12-25,
04-05, 02-18, 04-21, 05-05; 121 pieces or parts, Matins included) are engraved
without error by the real gabc engine. Specs: `--filter="pièce continue"`,
`--filter="garde les parties d'un grand répons"`.

### Great responsories of Matins

A responsory of Matines starts with `R.` alone (the brief responsories of the
little hours use `R.br.`), and its body is divided by the `*` mediant on the
next line. `is_resp_start` used `^R%.br?%.`, which requires a `b` after the
dot: no great responsory was ever cut, hence never noted (2026-12-13: 0 of 3).
An `R.` now opens a responsory only when the mediant is present, so the
opening versicle (`R. Et os meum… / V. Deus…`) and the Gloria response
(`R. Sicut erat…`) are not pieces.

`psalmodia.units` runs before the cantus pass and now excludes every line of
a great responsory, through its Gloria and the final `R.` of the next block
included, with the same `cantus.is_resp_start` / `collect_responsory`
definition as `R.br.`. Those lines therefore produce no `versicle` and no
psalm `gloria`; opening and nocturnal versicles and psalm Glorias still do,
including after a responsory in the same block. When the database has no
responsory, its lines stay in text.

With `lookup_responsory`, a great responsory whose parts all have a GABC is
engraved as ONE continuous piece: body; ℣. verse; ℟. repeat; then, when
present, ℣. Gloria; ℟. repeat. `psalmodia.responsoryGabc(parts, false)`
omits the choir repeat of the body that belongs to the short responsory
(default `true`, byte-for-byte unchanged). If one part has no GABC, the
part-by-part rendering remains, the missing part keeps its text line, and
engraved parts after the first receive their ℣./℟. sign through
`RESPONSORY_LABELS` / `hasOfficeLabel` (no duplicate). When a verse GABC
ends, after its first `(::)`, with the incipit of the following repeat
(chant 16479, `<sp>+</sp> Quóniam.`), that incipit is removed if its
normalized text is a prefix of the repeat; otherwise the verse is untouched.

Measured with `cantus_probe --audit` (six dates: 12-13, 12-25, 04-05, 02-18,
07-15, 07-19, all hours): 20 great responsories, **17 noted**, 3 left in text.
The three have a text entry but no scored segment for their body or verse
(one, "Qui ventúrus est" of 12-13, is not even in `texts`): the piece has no
score, the text rightly remains. 2026-12-13 alone: before the fix 0 of 3 cut
and noted; after, 3 cut, 2 noted (the third responsory fully, #16484
Sandhofe; the first on its verse only, #16108 having the only matching
segment), 1 in text. Specs: `--filter="grand répons"` (cutting, Gloria and
final `R.` in the next block, psalmodia exclusion, continuous engraving,
missing-part labels, repeat incipit, full office with both passes) and
`--filter="versicule d'ouverture"`.

### 1962 spelling in the text

Engraved chants go through `gabc_ortho` (setting `gabc_orthography_1962`, on
by default), but the text only got j → i (`htmlizeLine`), and the pointed
verses of `psalmodia` nothing at all ("ejus"). `htmlizeOffice` therefore
applies `opts.convertWord` (`cantus_support.orthography`) to every word of
the sung office's HTML, pointed `<b>`/`<i>` syllables included, tags and
attributes untouched. The setting is part of `cacheKey`. The text-only office
keeps the j → i rule alone.

### Grands répons restés en texte : classement (2026-12-11)

Campagne du 2026-12-11 (36 dates) : 18 lignes « grand répons » non notées,
pour 11 textes distincts (« Et lux perpétua » revient aux huit heures de
l'office des morts). Chaque texte a été croisé avec `response_parts`,
`segments`, `segment_matches` de la base exportée et avec les paroles des
chants de la base de travail. Deux classes :

1. **Aucun chant exact (9 textes, 9 lignes)** : le corps du répons n'existe
   dans aucun chant ; la garde de `build_segments` refuse de plus les parties
   communes d'un chant qui ne porte pas le corps. Meilleur chant du même
   répons cité par son titre, Dice sur les ensembles de mots :

   | date | incipit | meilleur chant | Dice | écart |
   |---|---|---|---|---|
   | 2026-12-26 | Stéphanus autem… | #16528 Sandhofe | 0.962 | GABC « ueritate », DO « fortitudine » |
   | 2026-12-26 | Lapidábant Stéphanum… | #16531 Sandhofe | 0.870 | GABC « ad Stéphanus orabat », DO « clamávit voce magna » |
   | 2026-12-26 | Impetum fecérunt… | #16532 Sandhofe | 0.909 | GABC « unanimes uocatur », DO « unanimiter Iesu uocabatur » |
   | 2027-01-01 | Confirmátum est cor Vírginis… | #15298 Dominican | 0.937 | GABC « uiscerribus » (coquille), DO « uisceribus » ; « tunc » manque au GABC |
   | 2027-01-24 | In princípio creávit Deus… | #14259 Sandhofe | 0.939 | GABC « simiilitudinem » (coquille), DO « similitúdinem » ; verset DO « Deus », GABC « Dóminus » |
   | 2027-01-24 | Formávit Dóminus hóminem… | #14261 Sandhofe | 0.862 | GABC « ígitur » en plus et paroles « key change » (rubrique anglaise) |
   | 2027-02-02 | Símeon justus… | #17253 Sandhofe | 0.863 | GABC « exspectans acceperat prius dóminum », DO « exspectábat accépit Dómini » |
   | 2027-03-29 | Surréxit pastor bonus… | #10063 Sandhofe | 0.898 | ordre « pósuit ánimam »/« ánimam pósuit », « pro suo grege »/« pro grege suo » |
   | 2027-11-01 | Isti sunt qui vivéntes… | #16640 Sandhofe | 0.702 | GABC a en plus « non de terris córpora… » et omet « cálicem Dómini bibérunt, amíci Dei facti » |

   Aucune correction de breviarium n'est possible sans forcer un appariement :
   la clé exacte n'existe pas. Corrections de données à porter côté
   gabc/GregoBase, jamais faites ici : corriger les coquilles de paroles de
   #15298 (« uiscerribus »), #14259 (« simiilitudinem ») et retirer la
   rubrique « key change » des paroles de #14261 ; les autres écarts sont de
   vraies variantes d'édition (mots ou ordre différents), à traiter par une
   édition exacte ou un `match_overrides.tsv` après vérification au Liber.

2. **Formule commune seule (2 textes, 9 lignes)** : le chant apparié ne
   couvre que la doxologie ou l'Amen.
   - « Móvens Abram… » (2027-02-10) : seule la Gloria a un segment, celui de
     **#10045** « Expurgate vetus fermentum » (Pâques) ; le ton du Gloria
     dépend du répons (gabc, `gloriaPartKey`).
   - « Et lux perpétua… » (2027-11-02, 8 heures) : seul l'Amen a un segment,
     celui de **#14335** « Dómine puer meus ». Le LU 1961 p. 1737 imprime
     « Et lux perpétua * lúceat eis » comme verset final des psaumes et
     « Requiéscant in pace. ℟. Amen » à genoux, sans notes : l'Amen n'est
     même pas chanté.

   **Correction (breviarium)** : `cantus_support.chantResponsory` n'accepte
   les parties que si le chant couvre au moins le corps ou le verset du
   répons. Un chant qui ne couvre que la doxologie ou l'Amen n'est pas
   identifié : le répons entier reste en texte au lieu de graver une formule
   empruntée à un autre chant. Un verset couvert reste gravé (le chant peut
   n'avoir qu'un corps variant : Signum magnum, Senex Púerum…). Spec :
   `--filter="doxologie"`.

   Effet sur la campagne : aucune pièce notée ne change (6 433 avant et
   après) ; les 9 lignes de la classe 1 passent de « texte seul » à
   « absente de la base », la garde rendant la main au lookup entier qui ne
   trouve rien : c'est le classement exact, auparavant masqué par la table de
   parties vide (toujours vraie en Lua). Les 9 lignes de la classe 2 restent
   « texte seul » ; le TSV y garde le `chant_id` de la tentative, mais rien
   n'est gravé.

### Te Deum at Matins

`!Te Deum` followed by the fixed text (`occurrence.TE_DEUM_TEXT`,
`occurrence.moon`) is cut as a `hymnus` unit, like any hymn: the rubric label
stays displayed, and the body is replaced by the score image when the
database has one. The hashed text is exactly the body that gabc extracts (the
port's text, line by line); with `gabc_norm.normalize_text`/`text_key` its key
is **`ba9df264b2c40869`**, the key the gabc extraction indexes. No other unit
changes: compared before/after on the text office of 2026-12-11 (Te Deum
present) and 2026-03-02 (none), only the Te Deum unit appears. Spec:
`--filter="Te Deum"`.

## Settings

Persisted in `<base>/settings.lua` (the file of `fetch`):

- `cantus_hours` — hour → boolean; absent = checked. An unchecked hour is not
  illustrated, its text remains.
- `cantus_prefs` — order of the versions tried by `lookup`. By default
  Solesmes 1961, Solesmes, Solesmes 1934, Vatican, then the database versions
  by decreasing number of chants (empty versions are ignored). "Ordo
  versionum…" opens KOReader's sorting dialog (SortWidget); "Ordinem
  restituere" clears the saved order.
- `cantus_recitativa` — chant versicles on their versicle tone
  (festivus/simplex/funebris/solemnis), chapter, short lesson and
  Adjutorium: unchecked by default, part of the cache key.

## Cache key

`office_cache.officeKey(db)` (size+mtime of the liturgical database,
fingerprint of the plugin sources) followed by an md5 of: gabc code
fingerprint (`cantus_support.gabcCodeKey`, sorted concatenation of the
`*.lua.sha256` sidecars of the gabc plugin read once per process; failing
that, size and mtime of `gabc_tones.lua` and `gabc_engine.lua`),
`build_date`/`do_label` of the gabc database, checked hours, version order,
`gabc_note_scale`/`gabc_text_scale`/`gabc_nabc_scale` scales, engraving width.
Any change regenerates `%04d-%02d-%02d-cantus.html`. The gabc fingerprint also
enters the name of the images folder (`cantus_support.filesName`,
`%04d-%02d-%02d-cantus-<fingerprint>.files`): gabc reuses a PNG by its name
(sha1 of the GABC, the options and the engine), so a gabc fix without a change
to the GABC or the options must write elsewhere.

## Images

Width = `Screen:getWidth!` minus `Screen:scaleBySize(left/right)` of the
`copt_h_page_margins` margins (values in dp, converted by KOReader like
`readertypeset.onSetPageMargins`; 772 px on the 800×1100 emulator at 160 dpi).
The PNGs are written directly into the images folder
(`<date>-cantus[-<gabc fingerprint>].files/`, see "Cache key") via the
`cache_dir` of `gabc_api.render_png` (name = sha1 of the content, the options
and the engine). `renderUnit` requests `split_lines: true`: the API returns
one image **per system** (staff line), all of the same width and at the same
zoom as the whole rendering. The `<div class="cantus">` block then contains
one `<img src="…" style="width:100%"/>` per system, contiguous: no text or
margin between them, so crengine paginates between the lines instead of
shrinking a whole score to make it fit on a page. If the API does not split
(old version), it returns a single path and the block keeps a single image —
previous behaviour, without error.

The block is emitted outside the text `<p>`s and OFFICE_CSS cancels
`text-indent` and the margins there: otherwise the `p { text-indent: 1.2em }`
of `htm.css` (crengine's stylesheet for `.html` documents) reduces the width
of the first line and shifts the score to the right. `.cantus img` is a
full-width block, `height:auto`, without `max-height`: nothing shrinks or
crops a line. With default margins the scale is 1:1, hence no blurry
enlargement.

Verified under Xvfb on 2026-12-06 (Vespers, hymn "Creator alme siderum"). At
800×1100, the old rendering put the whole hymn on a single image (page 78,
after a page 77 ending early); split, it occupies pages 76-77, two systems
then six, at native scale. At 800×900, the single image was reduced to ≈ 60%
(eight systems crammed into ≈ 570 px, page 93); with the split, pages 91-92
keep each system at its size (≈ 110 px).

## Score size and text font

The score must have the same scale as the office's running text. This text is
rendered by crengine at the reader's font size: `copt_font_size` (default 22,
global setting or document sidecar), converted to px by `Screen:scaleBySize`
(factor `(min(width, height)/600 + dpi/160)/2`, i.e. 1 at 600×800/160 dpi and
4/3 on the 800×1100 emulator). `OFFICE_CSS` only gives relative sizes
(`.w` 82%, `.c` 113%…): the body text is 100% of that size.

On the gabc side, `gabc_engine.render` starts from `BASE_STAFF_INTERVAL`
(12 dp) and `BASE_TEXT_SIZE` (18 dp), converted by `Screen:scaleBySize`: at
100% the lyric text is 0.9 × 18 × scale. The image is inserted at
`width:100%` in the usable column (772 px on the emulator) and engraved at
that width: it is displayed 1:1, without enlargement.

Before the fix, no font size entered the rendering: the lyric text stayed at
21.6 px on the emulator while the running text was 30 px (font 22), and the
score never changed with the font.

`cantus_support.fontSize` now reads the effective font of the document that
will display the office, with the same priority as `prepareSidecar`: its own
sidecar if it already exists (regeneration), otherwise that of the last office
of the same kind (whose display settings `prepareSidecar` copies), otherwise
the global `copt_font_size`, otherwise 22. `fontPx` converts it by
`Screen:scaleBySize`; `context.font` carries it, `cacheKey` includes it and
`renderUnit` passes it to `gabc_api.render_png` as `text_size_px`. On the gabc
side, `sizes` multiplies the three scales (notes, text, NABC) by the same
factor so that the lyric text reaches exactly that size: the note/text ratio
chosen by the user is preserved, and the rendering remains justified to the
real width. The factor enters `cache_name` (gabc) and the size enters the
office cache key (breviarium): changing the font regenerates the office on
the next display.

The lyric text is moreover engraved with the **office font**: at equal em,
the x-height is then identical by construction (before, Times for the score
versus Noto Serif for the office left a residue of about 18%).

### Lyric text font

MuPDF only draws generic families in an SVG (serif → Times, sans-serif →
Helvetica, monospace → Courier): a named `font-family` is ignored
(`source/svg/svg-run.c`, `svg_load_font`). `gabc_font` therefore converts the
text into `<path>` outlines with FreeType, measuring and drawing the same
file; italic/bold variants are used when they exist, otherwise the roman
(italic slanted synthetically).

`gabc_api.render_png` accepts `text_font`:
`{ family, faces = { Regular = { path, index }, Italic = …, Bold = …,
BoldItalic = … }, key }` (or a simple family name). The font enters the PNG
cache fingerprint; a missing font is logged and the rendering falls back to
the current font, without failure.

On the breviarium side, `cantus_support.fontFace` follows the same priority as
`fontSize`: `font_face` of the office sidecar, otherwise of the last office of
the same kind, otherwise global `cre_font`, otherwise Noto Serif (crengine
default). Each face is resolved by
`cre.getFontFaceFilenameAndFaceIndex` (fallback `FontList`: resources/fonts,
user fonts, Android). The font is passed to gabc and included in `cacheKey`:
changing the font regenerates the office.

Xvfb measurements (800×1100 emulator, `SMOKE_GABC=1`, office of 2026-12-06,
text at 30 em): "running text" = x-height measured on the office capture
(column profile, threshold 200); "under the notes" = x-height of the outline
produced by `gabc_font` at the same size.

| office font | running text (capture) | text under the notes (outline) | difference |
|---|---|---|---|
| Noto Serif | 16.75 px | 16.08 px | 4.2% |
| FreeSerif | 13.77 px | 13.50 px | 2.0% |

Captures: `verif-office/tmp/u-ui-police-noto/page70.png` (Noto Serif) and
`verif-office/tmp/u-ui-police-free/free-page70.png` (FreeSerif, sidecar
`font_face = "FreeSerif"`). Control: Times/Nimbus measures 13.50 px; if the
score had stayed in Times under Noto Serif, the difference would be 19%.
FreeSerif has the same x-height as Times: only the Noto Serif case really
distinguishes the two fonts.

## Errors, tolerance and subprocess (Android)

The office computation runs in a `fork()` child (Trapper,
`dismissableRunInSubprocess`, `task_returns_simple_string`): only a string can
return to the parent. The body is therefore wrapped in an `xpcall` and returns
`"OK\n<html>"` or `"ERR\n<traceback>"`; if the child dies without writing
(native crash, signal, OOM), `result` is `nil`, which is logged separately. The
parent logs everything via `logger.warn` (prefix `breviarium cantus:`, hence
visible in logcat) and displays in the InfoMessage the Latin message followed
by the first line of the traceback ("Subprocessus sine exitu." for a child
killed without a result).

Each piece is rendered under `xpcall`: a lookup or engraving error leaves the
piece in TEXT and logs it — it never makes the whole office fail. This is
verified by the spec "makeChant leaves a piece in text whose rendering fails"
(lookup that raises, engine that raises, `render_png` returning nil).

**Android trap**: `gabc_api.render_png` calls `os.execute "mkdir -p"`
(`ensure_dir`) before writing the PNG. On Android, `os.execute` is
reimplemented by the KOReader launcher
(`platform/android/luajit-launcher/assets/android.lua`, `android.execute`) and
goes through the JVM; a `fork()` child cannot call JNI, hence a child that
died without a result and an "Officium huius diei definiri non potuit" with no
error in logcat. The rendering must therefore NEVER go through `os.execute`:
`cantus_support.renderPng` intercepts the single form `mkdir -p '<dir>'` for
the duration of the call and creates the folder with `lfs` (`mkdirP`), then
restores `os.execute`. On Android, any other shell command encountered during
a rendering fails in Lua (piece in text + warning) instead of reaching JNI and
killing the child; outside Android it is passed through as-is. Test that the
`mkdir -p` of gabc_api is indeed intercepted (spec above) and do not
reintroduce a shell call in the rendering path. The underlying fix belongs to
gabc.koplugin (`ensure_dir` in `lfs` rather than `os.execute`); as long as it
is not there, the breviarium-side shim remains necessary, and any other gabc
API called in a forked subprocess would have the same defect.

Measurement on 2026-12-06 with `os.execute` made fatal (as in an Android fork
child): the old `makeChant` fails on all 29 pieces to engrave (0 engraved,
`gabc_api.lua:65`), the new one engraves 29 and has no error. 2026-12-06
(first Sunday of Advent) and 2026-12-07 work in the emulator under Xvfb with
`SMOKE_GABC=1` and `SMOKE_FAKETIME`: it is not a piece of those dates that
fails. To simulate a body failure, temporarily insert `error "SIMULATION"` at
the beginning of the `xpcall` of `plugin.moon`; to simulate a native crash,
`require("ffi").C._exit 0` (note: `os.exit` on the contrary makes the parent
wait indefinitely). A real failed rendering produces one warning per piece;
`smoke_ui.sh` then reports a Lua error because of the logged traceback, but the
text office must open (verified: 80 pages, no image).

## Memory of the generation child (Kobo, 255 MB)

Symptom on a Kobo with 255 MB of RAM: during "Officium cum cantu" the forked
generation child grows by about 2 MB every 10 s up to ~80 MB while the main
process climbs from 85 to 125 MB; the OOM killer then kills both the child and
KOReader's touch-input child, so the screen stops responding and the office
fails with "Officium huius diei definiri non potuit".

Measurement: the emulator under Xvfb, one run at a time (the script's flock),
started under `sh -c 'ulimit -v 3000000; exec dev-tools/emulateur_office.sh
2026-12-10 <out>'`, sampling `VmRSS` of every descendant from
`/proc/<pid>/status` every 0.5 s (1072x1448, `GABC_DB` = the exported database).
The generation child is the `luajit` process whose parent is the `reader.lua`
one; the office of 2026-12-10 has 679 units over the three passes.

| generation child, RSS (MB) | start | 25% | 50% | 75% | max | Lua heap after `collectgarbage()`, start → max |
|---|---|---|---|---|---|---|
| before | 57 | 110 | 132 | 157 | **187** | 12 → 45 |
| after (cache released; gabc `90ddea8`) | 78 | 84 | 87 | 90 | **91** | ~12, flat |

The absolute start varies between runs (it includes the parent's
copy-on-write pages), hence the plateau after warm-up matters more than the
first sample: after the fix the child stays at ~88-91 MB. With per-piece
logging and a forced collection, the after-GC Lua heap stays at ~12 MB and
RSS at 84-88 MB from unit 40 to the end (under 5 MB of growth). The remaining
growth is C memory (MuPDF's store cache, capped at 32 MB, and glibc arenas),
not Lua garbage.

Cause corrected in gabc `90ddea8` (`lineLayoutInputs` is now carried by the
score instead of a module-level strong table).

Breviarium-side measures kept here:

- a full `collectgarbage()` every 50 units (`MEMORY_GC_INTERVAL`).
- OOM guard: `cantus_support.protectFromOom` is called first in the forked
  child; it writes 1000 to `/proc/self/oom_score_adj`, or 15 to
  `/proc/self/oom_adj` on old Kobo kernels without the former. Errors are
  ignored. The generation child is then the first OOM victim, before the
  touch-input process.
- parent check: during the generation the main process's RSS stays flat
  (166.6 MB constant before the fork, +5 MB at the fork for page tables); it
  only holds the request/cantus context and the small progress buffer, never
  the office text or HTML.

Spec: `--filter="OOM"` (score, fallback, both impossible).

## Campaign against the authority sources

`dev-tools/campagne_cantus.moon` is the sung-office counterpart of the
porting campaign: for each date and every hour it generates the office like
the plugin and runs the same three rendering passes as `cantus_probe --audit`
(invitatory, psalmody, cantus), so the rows are what the user sees, then
writes one TSV line per singable piece. Psalm and canticle verses are grouped:
one line per psalm or canticle, not one per verse (see below).

    LD_LIBRARY_PATH=<sqlite nix>/lib KOREADER_DIR=<koreader> \
      BREVIARIUM_DB=<current.sqlite3> GABC_SRC=<gabc.koplugin> \
      GABC_DB=<gregobase-office.sqlite> \
      dev-tools/moonrun dev-tools/campagne_cantus.moon \
      [--dates 2026-12-08,2027-03-28] [--dates-file F] [--out office.tsv]

`--dates` takes a comma-separated list; `--dates-file` takes one date per
line (`#` starts a comment) and defaults to
`dev-tools/campagne_cantus_dates.txt` (the 36 significant days of 2026-2027).
The TSV goes to stdout or `--out`; the per-date and global summary goes to
stderr. `GABC_WORK` (required, no default; e.g.
`<gabc repo>/data/gregobase.sqlite`) is the working
GregoBase database, opened read-only: it provides the `chants.sources`
column (LU 1961 page) and `chant_lyrics` for the similarity. All other
databases are read-only too.

Columns: `date`, `hora`, `genre` (antienne, hymne, répons bref, grand répons,
invitatoire, versicule, capitule, leçon brève, psaume/cantique, formules),
`incipit` (60 characters of the normalized DO text; the first verse for a
psalm/canticle), `statut` (`notée`, `texte seul`, `absente de la base`; for a
psalm/canticle line, `psalmodié` or `texte seul`), `chant_id`, `version`,
`mode`, `ton_psalmique` (the tone actually rendered for the antiphon
governing a psalm, e.g. `8G`), `similarite` (0-1: Dice coefficient of the
sets of normalized words of the DO text and of the GABC lyrics, duplicates
removed; for responsories, the coverage of the distinct GABC words by the DO
text too, and the best of the two measures is kept; empty where no
independent GABC text exists) and `lu_1961` (page read from `chants.sources`,
empty when absent).

Psalm and canticle verses are not counted one by one: they are sung on the
antiphon's tone, not noted individually. For each psalm or canticle the
campaign writes ONE line, genre `psaume/cantique`, incipit the first verse,
status `psalmodié` when a tone was actually rendered (non-empty
`ton_psalmique`) and `texte seul` otherwise, with a single flag only when no
tone was rendered. The summary counts these lines apart from the pieces.

Summary flags, one line each with its motive:

- `texte seul` or `absente de la base`;
- the retained version is neither Solesmes 1961 nor Solesmes while another
  version of the same DO text key, with an LU 1961 page, exists in the
  working database (`do_matches` joined to `chants`);
- text similarity below 0.9 (EUOUAE stripped from the GABC lyrics first;
  sets of words without duplicates, best of Dice and, for responsories, of
  the GABC-lyrics coverage), printing the words missing on each side (at
  most 10 each);
- no LU 1961 page for the retained piece (information, not an error);
- the antiphon mode disagrees with the rendered psalm tone, or the antiphon
  used by a psalm has no resolved tone;
- a psalm/canticle without a rendered psalm tone (one flag per psalm, never
  one per verse).

Status flags are repeated per rendered unit (as in the audit); a psalm line
carries only its no-tone flag; the other flags are attached once per piece
(date, hour, chant, text key).

Targeted run on 2026-12-08 (under `ulimit -v 4000000`, nice): 217 pieces
(211 noted, 6 in text) plus 37 psalm/canticle lines, all `psalmodié`;
summary flags: 22 without an LU 1961 page, 6 similarity, 6 text only. The
pieces and their statuses are the same as before the psalm verses were
grouped (740 rendered units, 523 of them psalm verses).

### Psalms without a tone: campaign of 2026-12-11 (36 dates)

The campaign left 37 psalm/canticle lines `texte seul` (1 277 `psalmodié`
out of 1 314). Each line was crossed with the real `makePsalmChant`
callback (one line per psalm group) and with its antiphon lookups; three
classes come out, each checked against the exported database:

1. **Measurement artifact, 9 psalms** (fixed in `campagne_cantus.moon`):
   when the antiphon covers the whole first verse, `makeP` does the tone
   lookup and then returns `""` for that verse; the following verses
   inherit the plugin's tone cache and produce no lookup event, so the
   campaign recorded no tone. The tone is now remembered before the early
   return of a non-emitted verse. Example: 2027-01-24, Vespers, "Donec
   ponam" (Ps 109) was `texte seul`, now `psalmodié` (tone 7c2). The 9
   cases are exactly the psalms whose verse 1 is skipped (Ps 109 at Sunday
   Vespers, Ps 68 at Matins of 12-17/12-24, Ps 145 at Vespers of 07-10…).
2. **Antiphon absent from the exported database, 20 psalms** (not fixable
   in the plugin): the exact text key is not in `texts`, and no chant of
   the 8 206 comes close (Dice over normalized lyrics < 0.55) for these 16
   antiphons. Example: 2026-11-29, Terce, "Jucundáre, * fília Sion…" (key
   `40242b10dd94b9f5`) governs three psalms under one antiphon (Ps
   118:33-48, 49-64, 65-80): one missing antiphon costs three psalms.
   Same at Matins of 08-15 for "Gloriósa…", "Cæli annúntiant…", "Cantáte
   Dómino…". Without a score no tone can be read; the psalms rightly stay
   in text.
3. **Antiphon present but no mode, 8 psalms** (4 chants):
   - chant **2882** ("Deus autem noster", Sunday Vespers, 5 psalms):
     **fixed**. Neither the GABC nor the `mode` column gives a mode; the
     Liber Usualis 1961 p. 254 prints "Pereg. T." (Tonus peregrinus), the
     two other versions of the same text (7702, 12366) carry `mode = p`,
     and the EUOUAE of 2882 matches only the peregrine termination.
     `psalmodia` now reads `p`/`per`/`peregrinus` as the `per` tone (LU
     p. 117) and `MODE_BY_TEXT` carries this documented case.
   - chants **8274** ("Ímmola Deo", Sandhofe), **7735** ("Dum anxiarétur")
     and **7734** ("Dedísti hereditátem"): **left in text**. No mode is
     printed anywhere; their EUOUAE gives modes 2 and 4 (8274), 5 alone
     (7735), 2, 4 and 8 (7734), and none of them is in the LU. Nothing can
     be chosen safely.

After the two fixes the campaign gives 23 `texte seul` (1 291
`psalmodié`) instead of 37.

## Tests

- Measurement probe (read-only):
  `LD_LIBRARY_PATH=<sqlite nix>/lib KOREADER_DIR=<shim> dev-tools/moonrun
  dev-tools/cantus_probe.moon` — the emulator does not provide
  `libsqlite3.so.0` and its `luajit` points to a glibc absent from the store:
  use a `patchelf --set-interpreter` copy in a shim (see below).
- Spec: `dev-tools/runspec.sh --filter="render cantus"` (cutting, text
  unchanged without callback, replacement, identity with/without opts on three
  real dates).
- Interface: `SMOKE_GABC=1 dev-tools/smoke_ui.sh <output> …` links
  gabc.koplugin (original installation + exported database linked in a local
  `data/`, never modified); `SMOKE_FAKETIME="2026-12-25 10:00:00"` starts the
  emulator at that date (libfaketime in `LD_PRELOAD`,
  `FAKETIME_DONT_FAKE_MONOTONIC=1`). Without `SMOKE_GABC`, the run checks that
  the "Officium cum cantu…" entry does not appear.

Shim for this machine (the emulator does not start as-is): copy
`base/build/x86_64-unknown-linux-gnu-debug/luajit`, then
`patchelf --set-interpreter <glibc>/ld-linux-x86-64.so.2 --set-rpath
"<glibc>:<build>:$ORIGIN:$ORIGIN/libs"`, and rebuild a `KOREADER_DIR` whose
`koreader-emulator-…/koreader/` takes the emulator's entries with this
`luajit`. `FONTDIR=<emulator>/fonts` is needed for engraving outside KOReader
(the gabc module otherwise falls back to `./fonts` or `FontList.fontdir`).

## Known limits

- **Composite responsories** (J1 measurement, before the segments were
  added): the database indexed the *generic* body of responsories (`V. Qui
  sedes ad déxteram Patris`), while the port renders the day's substitution
  (`V. Qui natus es de María Vírgine`, `V. Surréxit Dóminus…`): no key matched,
  so the responsory stayed in text — rightly so, the generic body's score does
  not carry the day's words. Over the five measured dates, the 16 responsories
  expected in the database were in this case. The solution is now the
  splitting into parts ("Responsory in parts" above): the exported database
  must still contain the segment tables, which was not the case of the two
  production databases as of 06-12-2026 (the exported database used on
  08-12-2026 has them).
- **Variants and rules**: `make office-day` lists the sections of the DO file
  (first *and* second Vespers, psalter antiphons that the "Antiphonas Horas"
  rule replaces, hymns omitted at Easter); the port renders only part of them.
  These pieces are counted as "not rendered" and excluded from recall.
- **Long hymns**: solved by splitting into one image per system
  (`split_lines`); crengine paginates between the lines without shrinking the
  score. An exceptionally tall line would still be shrunk by crengine, like
  any oversized image.
- **Missing database**: without `<gabc folder>/data/gregobase-office.sqlite`,
  the menu entry and the submenu are not offered (the text Office remains
  available).
- The gabc status is memoized once per process: installing gabc.koplugin
  after KOReader starts requires a restart.
- **Undecidable antiphon modes**: measured on the offices of 2026-12-07,
  12-08, 12-10 and 12-13 with `dev-tools/cantus_probe.moon --modes` (gabc
  header, database `mode` column, annotation, EUOUAE): no antiphon without a
  mode, no disagreement between these sources. What remains undecidable is
  the tone difference when neither the annotation nor the last note of the
  body gives a printed termination of the mode: the port takes the mode's
  final and reports it (`fallback`). Real cases outside the final B.M.V.
  antiphon (#2238, without psalm tone): 12-07 Lauds #12483 (mode 1) and
  #12604 (7); 12-10 Lauds #13266 (7) and #15782 (7). No sourced rule allows
  choosing another termination: nothing is fixed.

## Hymns with varying text: "Iste Confessor" (measurement of 07-12-2026)

Matins of S. Ambrose (Sancti/12-07, `vide C4a`, rank 3), Office cum cantu
with the e-reader database (`office-var.sqlite`, `build_date`
2026-12-07T06:44, 6,415 chants, 2,572 texts, 6,204 matches): the hymn stays
in text, without rendering error. The `cantus_probe` counts only one singable
unit without a score (70/71), and it is this hymn.

- **Produced unit**: `hymnus`, full text from
  `{:H-Isteconfessor:}v. Iste Conféssor Dómini, coléntes` to
  "Trinus et unus. / Amen." (644 characters), key **`1d6abb7cf4a50885`**.
  The cutting is correct (the `{:H-…:}` marker, the `_` stanzas and the
  doxology are those of the corpus); it is neither a cutting nor a
  normalization problem.
- **Database**: a single "Iste Confessor" entry in the export, **#18952**
  (Solesmes 1961, mode 8, not reviewed), whose words carry "Hac die lætus
  méruit beátas / Scándere sedes". It is indexed under the key
  **`4e54c7433d51342b`** (the one the standard corpus derives from
  `Commune/C4a:Hymnus Matutinum`). No `texts`/`matches` line for
  `1d6abb7cf4a50885`: the lookup can only return nil.
- **Real cause**: the text displayed by the port is not the standard
  corpus's, and it is the port that follows DO. `Sancti/12-07.txt` carries
  `[Rule] vide C4a;mtv`; `Commune/C4.txt` defines
  `[Hymnus1 Vespera] @:Hymnus Vespera:s/beátas/suprémos/ s/Scándere sedes/Laudis honóres/`
  and `[Hymnus1 Matutinum] @:Hymnus1 Vespera`. The real Perl
  (`specials.pl:535 checkmtv`, `specmatins.pl:158`) does apply `mtv` to
  Matins: the standard rendering `EofficiumXhtml.pl command=prayMatutinum
  date1=12-07-2026` displays "Hac die lætus méruit suprémos". The `do_refs`
  corpus, for its part, derives the `Hymnus Matutinum` section without the
  `Hymnus1` substitution, hence `beátas` and the key `4e54c7…`. It is
  therefore not the "Iste Confessor Domini sacratus" variant (#9107/#20330):
  it is the `mtv` substitution of the first stanza, in the hymn "colentes".
- **GregoBase contains the exact text of the port**: **#2334** (Solesmes
  1961, mode 8, title "Iste Confessor (Conf. Bishop, mtv)", LU 1961 p. 1177 /
  LA 1960 p. [49]) has words strictly equal to the DO text `1d6abb…` (544
  characters, verified by SQL equality). Five other chants also have this
  exact text, in the same Solesmes 1961 version: #1919 (mode 8), #2084
  (mode 1), #2407 (mode 2), #2417 (mode 1), #18629 (mode 1). The current
  matching examines them but rejects all six: "contradictory candidates
  (different modes in the same version)" (re-ingestion on a copy, same
  `do_office`/`do_refs`, 07-12-2026). The earlier review before this exact-words
  recourse said "no accepted candidate (coverage < 0.9)" and listed only
  #9107/#20330 ("sacratus", coverage 0.523/0.471).

**Correction to make on the gabc side (this repository modifies neither gabc
nor the database).** Two levels, the first suffices for this hymn:

1. `data-src/match_overrides.tsv` (format
   `key<TAB>id<TAB>comment`): add `1d6abb7cf4a50885<TAB>2334<TAB>Iste
   Confessor (Conf. Bishop, mtv): Sancti/12-07 [Rule] vide C4a;mtv,
   Commune/C4 [Hymnus1] substitutes beátas→suprémos and Scándere
   sedes→Laudis honóres; identical words (544 char.), LU 1961 p. 1177 / LA
   1960 p. [49].` Then `make office` and `make export`, and redeploy
   `gregobase-office.sqlite`.
2. General rule, for the six other hymns of the same case: read `mtv` in the
   GregoBase title (`usageConditions`, `src/gregobase.coffee:708`) as a usage
   condition, and add it to the breviarium context when the winner's `[Rule]`
   contains `;mtv` and `C[45]` (same test as `checkmtv`). The #2334 group
   (condition `mtv`) is then alone, the five others remain in the group
   without a condition, whose modes contradict each other and which is
   discarded. Failing that, a page of `source_pages.tsv` (LU 1961 p. 1177 /
   LA 1960 p. [49]) would settle it by rank and hour.
3. Latent defect to fix along the way: `src/gregobase.coffee:1006-1008`
   builds `loadChantIndex`/`loadExactLyricsIndex` **before** recomputing
   `chant_lyrics` (lines 1031-1035). A stale `chant_lyrics` therefore makes
   the exact-words recourse miss; build the index after the recomputation
   (or refresh before `loadChantIndex`).

Measured extent: seven hymn texts are in this contradictory-mode case —
"Iste Confessor" (six exact chants in the same version, including #2334) and
six other texts: "Jesu corona celsior", "O sol salutis", "Exsultet orbis
gaudiis", "Ad regias Agni dapes", "Ecce jam noctis", "Decora lux". None is
indexed in the e-reader database. Occurrences in 2026 (counted on
`do_office`/`do_refs`, `mtv` rule applied): 209 in total, of which **90 for
"Iste Confessor"** (56 Vespers + 34 Matins `mtv`, the latter wrongly derived
as `beátas` by the standard corpus) and 119 for the six others (42, 26, 16,
16, 17, 2). See the journal below: each absent piece is now visible.

## Journal of pieces absent from the database

`cantus_support.makeChant` logs once per piece and per office, with the prefix
`breviarium cantus:`:

    breviarium cantus: pièce absente de la base (Matutinum hymnus) : {:H-Isteconfessor:}v. Iste Conféssor Dómini, coléntes Quem pie laudant pópul…

Deduplication is done on `hour + genre + text` (asterisk, `{:…:}` markers and
`V./R.` removed): the echo of an antiphon after the psalm does not produce a
second line. Verified on the real office of 2026-12-07: a single line, the
hymn's. Targeted spec: `--filter="pièce absente"` (1/1),
`--filter="render cantus"` (15/15).

## Measured classification of the 42 "expected and not rendered" pieces (J1, 06-12-2026)

Reference: real rendering of the **standard DO** Perl (`do-upstream-master`,
commit `d1daf5948fb5fd455f5e43230170e6ad284dd68f`, never the
reference-fork checkout), `standalone/tools/epubgen2/EofficiumXhtml.pl command=pray<Hora>
date1=<m>-<j>-2026 "version=Rubrics 1960 - 1960" lang2=none`, 40 pages (5
dates × 8 hours), plus `date1=12-24-2026` to identify first Vespers. The port
is the text of `breviarium.office_hours.office` read from `current.sqlite3`
(reference-fork data). No liturgical rule is assumed: only the two renderings are
quoted.

| # | date | hour | section (extraction) | incipit | key | DO rendering = port | category |
|---|---|---|---|---|---|---|---|
| 1 | 2026-12-25 | Tertia | Ant Tertia | Éxcita, Dómine, * poténtiam tuam, ut sal… | `f3d22de240283d18` | N1 | a · psalter replaced |
| 2 | 2026-12-25 | Sexta | Ant Sexta | Beáti, qui hábitant * in domo tua, Dómin… | `dbcb89187b653247` | N1 | a · psalter replaced |
| 3 | 2026-12-25 | Nona | Responsory Breve Nona | R.br. Vidérunt omnes fines terræ, * Alle… | `802e5779ab3e48ec` | N3 | a · responsory block |
| 4 | 2026-12-25 | Nona | Ant Nona | Misericórdia et véritas * præcédent fáci… | `614a4819fc73f881` | N1 | a · psalter replaced |
| 5 | 2026-12-25 | Vespera | Ant Vespera | Rex pacíficus * magnificátus est, cujus… | `44487ad25603ab1a` | N2 | a · first Vespers |
| 6 | 2026-12-25 | Vespera | Ant Vespera | Magnificátus est * Rex pacíficus super o… | `f42bc0cb9d5df613` | N2 | a · first Vespers |
| 7 | 2026-12-25 | Vespera | Ant Vespera | Compléti sunt * dies Maríæ, ut páreret F… | `9276eb0b892fbd1d` | N2 | a · first Vespers |
| 8 | 2026-12-25 | Vespera | Ant Vespera | Scitóte * quia prope est regnum Dei: ame… | `ff543ae1d5260bcd` | N2 | a · first Vespers |
| 9 | 2026-12-25 | Prima | Ant Prima | Ne discédas a me, * Dómine: quóniam trib… | `b7626317707ef20c` | N1 | a · psalter replaced |
| 10 | 2026-12-25 | Prima | Responsory Prima | R.br. Christe, Fili Dei vivi, * Miserére… | `10f0f2891fca6f9a` | N3 | a · responsory block |
| 11 | 2026-04-05 | Tertia | Responsory Tertia | R.br. Surréxit Dóminus de sepúlcro, * Al… | `444c46fe8707d41c` | P1 | a · Easter |
| 12 | 2026-04-05 | Sexta | Responsory Sexta | R.br. Surréxit Dóminus vere, * Allelúja,… | `b4c293c615877eaf` | P1 | a · Easter |
| 13 | 2026-04-05 | Nona | Responsory Nona | R.br. Gavísi sunt discípuli, * Allelúja,… | `1e3bccf5e88dd2bf` | P1 | a · Easter |
| 14 | 2026-04-05 | Matutinum | Hymnus Matutinum | {:H-MatDom1:}v. Nocte surgéntes vigilému… | `47e4224affd8e987` | P1 | a · Easter |
| 15 | 2026-04-05 | Laudes | Ant 41 | Véspere autem sábbati * quæ lucéscit in… | `13bfac6a2c70387c` | P1 | a · Easter |
| 16 | 2026-04-05 | Laudes | Hymnus Laudes | {:H-Auroracoelum:}v. Auróra cælum púrpur… | `371e4112fc3cfec5` | P1 | a · Easter |
| 17 | 2026-04-05 | Prima | Responsory Prima | R.br. Christe, Fili Dei vivi, * Miserére… | `10f0f2891fca6f9a` | P1 | a · Easter |
| 18 | 2026-02-18 | Tertia | Responsory Tertia | R.br. Sana ánimam meam, * Quia peccávi t… | `00a939b9a915b2ce` | C1 | a · responsory block |
| 19 | 2026-02-18 | Nona | Responsory Nona | R.br. Rédime me, Dómine, * Et miserére m… | `2234ded0f56b8b0b` | C1 | a · responsory block |
| 20 | 2026-02-18 | Prima | Responsory Prima | R.br. Christe, Fili Dei vivi, * Miserére… | `10f0f2891fca6f9a` | C1 | a · responsory block |
| 21 | 2026-07-15 | Tertia | Responsory Tertia | R.br. Sana ánimam meam, * Quia peccávi t… | `00a939b9a915b2ce` | C2 | a · proper responsory |
| 22 | 2026-07-15 | Nona | Responsory Nona | R.br. Rédime me, Dómine, * Et miserére m… | `2234ded0f56b8b0b` | C2 | a · proper responsory |
| 23 | 2026-07-15 | Vespera | Ant Vespera | Dómine, quinque talénta * tradidísti mih… | `5832ff736784fe40` | H1 | a · vide C5 not rendered |
| 24 | 2026-07-15 | Vespera | Ant Vespera | Fidélis servus * et prudens, quem constí… | `fc6ef9a504849b86` | H1 | a · vide C5 not rendered |
| 25 | 2026-07-15 | Vespera | Ant Vespera | Beátus ille servus, * quem, cum vénerit… | `5d5bfadc85e18d0f` | H1 | a · vide C5 not rendered |
| 26 | 2026-07-15 | Vespera | Ant Vespera | Serve bone * et fidélis, intra in gáudiu… | `4aaeea87e078554c` | H1 | a · vide C5 not rendered |
| 27 | 2026-07-15 | Matutinum | Ant Matutinum | Beátus vir, * qui in lege Dómini meditát… | `8b1c5bd74b497c96` | H1 | a · vide C5 not rendered |
| 28 | 2026-07-15 | Matutinum | Ant Matutinum | Beátus iste Sanctus, * qui confísus est… | `b0b78ae9c5020dcc` | H1 | a · vide C5 not rendered |
| 29 | 2026-07-15 | Matutinum | Ant Matutinum | Tu es glória mea, * tu es suscéptor meus… | `46b6e3b4893a7bfd` | H1 | a · vide C5 not rendered |
| 30 | 2026-07-15 | Matutinum | Ant Matutinum | Dómine, Dóminus noster, * quam admirábil… | `c85edac90b203e6d` | H1 | a · vide C5 not rendered |
| 31 | 2026-07-15 | Matutinum | Ant Matutinum | Dómine, * iste Sanctus habitábit in tabe… | `6a4eb83a2f228c4a` | H1 | a · vide C5 not rendered |
| 32 | 2026-07-15 | Matutinum | Ant Matutinum | Vitam pétiit * a te, et tribuísti ei, Dó… | `42365902f7bac9c3` | H1 | a · vide C5 not rendered |
| 33 | 2026-07-15 | Matutinum | Ant Matutinum | Hic accípiet * benedictiónem a Dómino, e… | `32feb0990eb4543c` | H1 | a · vide C5 not rendered |
| 34 | 2026-07-15 | Laudes | Ant Laudes | Dómine, quinque talénta * tradidísti mih… | `5832ff736784fe40` | H1 | a · vide C5 not rendered |
| 35 | 2026-07-15 | Laudes | Ant Laudes | Fidélis servus * et prudens, quem constí… | `fc6ef9a504849b86` | H1 | a · vide C5 not rendered |
| 36 | 2026-07-15 | Laudes | Ant Laudes | Beátus ille servus, * quem, cum vénerit… | `5d5bfadc85e18d0f` | H1 | a · vide C5 not rendered |
| 37 | 2026-07-15 | Laudes | Ant Laudes | Serve bone * et fidélis, intra in gáudiu… | `4aaeea87e078554c` | H1 | a · vide C5 not rendered |
| 38 | 2026-07-15 | Prima | Responsory Prima | R.br. Christe, Fili Dei vivi, * Miserére… | `10f0f2891fca6f9a` | C1 | a · responsory block |
| 39 | 2026-07-19 | Tertia | Responsory Tertia | R.br. Inclína cor meum, Deus, * In testi… | `ec5b346baa4a7b96` | C1 | a · responsory block |
| 40 | 2026-07-19 | Sexta | Responsory Sexta | R.br. In ætérnum, Dómine, * Pérmanet ver… | `61ff2973e2178366` | C1 | a · responsory block |
| 41 | 2026-07-19 | Nona | Responsory Nona | R.br. Clamávi in toto corde meo: * Exáud… | `81c04dfff919d92c` | C1 | a · responsory block |
| 42 | 2026-07-19 | Prima | Responsory Prima | R.br. Christe, Fili Dei vivi, * Miserére… | `10f0f2891fca6f9a` | C1 | a · responsory block |

Legend — in **each** row, "DO rendering = port" means that the standard DO Perl
and breviarium display the same text; the real excerpts that replace the
extraction's expectation are referred to there:

- **N1** (rows 1-2, 4, 9) — 12-25, Prime/Terce/Sext/None: DO and port display
  the proper antiphons of `Sancti/12-25:[Ant Laudes_]`: `Ant. Quem vidístis, *
  pastóres?…`, `Ant. Génuit puérpera *…`, `Ant. Angelus ad pastóres * ait…`,
  `Ant. Párvulus fílius *…`. The ferial antiphons `Psalterium/Psalmi/Psalmi
  minor / … / Feria VI` are nowhere.
- **N2** (5-8) — 12-25 Vespers: DO and port display second Vespers (`Ant.
  Tecum princípium…`, `Redemptiónem…`, `Exórtum est…`, `Apud Dóminum…`, `De
  fructu…`, `Hódie Christus natus est…`). The four `Rex pacíficus…` are those
  of first Vespers: the Perl with `date1=12-24-2026` displays all four, not
  the one of the 25th.
- **N3** (3, 10) — 12-25 None/Prime: DO and port have `℟.br. Vidérunt omnes
  fines terræ… / ℣. Salutáre Dei nostri.` and `℟.br. Christe, Fili Dei vivi… /
  ℣. Qui natus es de María Vírgine.`; the extraction gives a block `R.br. …
  R. … V. … &Gloria R. …` with the generic verse `Qui sedes ad déxteram
  Patris` at Prime.
- **P1** (11-17) — 04-05: the Perl displays `Hymnus{omittitur}` at Matins and
  Lauds, `Versus (In loco Capituli) Ant. Hæc dies…` at the little hours and no
  short response; the port is identical. At Lauds, antiphons `Angelus autem
  Dómini…`, `Et ecce terræmótus…`, `Erat autem…`, `Præ timóre…`, `Respóndens
  autem Angelus…`, `Et valde mane…`, `Hæc dies…`: no `Véspere autem sábbati…`
  (section `[Ant 41]` of the DO file).
- **C1** (18-20, 38-42) — DO and port display `℟.br. <body> * …` then `℣.
  <day's verse>`: `Sana ánimam meam… / Ego dixi…`, `Rédime me… / Pes enim
  meus…`, `Inclína cor meum… / Avérte óculos meos…`, `In ætérnum… / In sǽculum
  sǽculi…`, `Clamávi… / Justificatiónes tuas…`, `Christe, Fili Dei vivi… / Qui
  sedes…`. The expectation is the complete block (`R.br. … R. … V. … &Gloria
  R. …`): the score indexes the body alone.
- **C2** (21-22) — 07-15 Terce/None: DO and port display `℟.br. Amávit eum
  Dóminus… / ℣. Stolam glóriæ índuit eum.` and `℟.br. Lex Dei eius… / ℣. Et non
  supplantabúntur gressus eius.` (Common), not the ferial responsories of the
  extraction.
- **H1** (23-37) — 07-15 (S. Henry, III cl., `vide C5`): DO and port take the
  Psalter's antiphons. Matins `Speciósus forma…`, `Confitebúntur tibi…`,
  `Adjútor in tribulatiónibus…`, `Magnus Dóminus…`, `Os meum loquétur…`, `Ne
  timúeris…`, `Deus deórum…`, `Intellégite…`, `Acceptábis…`; Lauds `Dóminus
  regnávit…`, `Te decet hymnus…`, `Tibi, Dómine, psallam…`, `Dómine, magnus es
  tu…`, `Laudábo Deum meum…`, `Euge, serve bone…`; Vespers `Beáti omnes…`,
  `Confundántur…`, `De profúndis…`, `Dómine, non est exaltátum…`, `Elégit
  Dóminus…`, `Hic vir despíciens…`. None of the antiphons of `Commune/C5` is
  displayed.

Counts: **(a) 42** (5 first Vespers/unused section, 19 replaced psalter
antiphons, 2 omitted hymns, 16 badly extracted responsories); **(b) 0**
breviarium/DO divergence; **(c) 0** difference attributable to the reference-fork
data; **(d) 0**. Independent control: after normalization (case, accents,
j/i, ℣/℟), no `Ant.` or `R.br.` line of the port is absent from the DO
rendering over the 25 concerned (date, hour) pairs.

### Correction to carry into the gabc extraction (outside this repository, unmodified)

Everything is in `tools/do_extract.moon` of the gabc repository:

1. In `main`, the `hasAntGroup` test is written without parentheses. The
   compiled Lua is `if section:match("^Ant Laudes" or section:match("^Ant
   Vespera"))`: the `or` is evaluated before the second call, the pattern
   becomes `^Ant Laudes` and `hasAntGroup` stays **false** even when `Ant
   Vespera 3 (1)`… exists. Write `(section\match "^Ant Laudes") or
   (section\match "^Ant Vespera")`, then require the variant equal to
   `res.vespera` (3 on 25-12). This removes the `Sancti/12-25:[Ant Vespera]`
   reference (rows 5-8); same fallback defect elsewhere when the proper group
   exists.
2. `sectionPlacement` puts every `Ant <n>` into Lauds (row 15): keep only the
   numbers really used by DO for the hour (e.g. `[Ant 41]` is not rendered at
   Lauds on 05-04).
3. `minorAntSource` reads `Psalmi minor / … / Feria VI` directly for 25-12
   (rows 1-2, 4, 9): query first the proper group DO uses for the little
   hours (`Sancti/12-25:[Ant Laudes_]`, hence `Quem vidístis…`, `Génuit
   puérpera…`, `Angelus ad pastóres…`, `Párvulus fílius…`), before the psalter
   fallback.
4. `hymnSource`/`matinsHymnSource` emit a hymn even when DO displays
   `Hymnus{omittitur}` (rows 14, 16): do not emit a singable unit when that
   is the DO rendering of the hour.
5. `resolvePropriumSource` with `followVide: true` follows `vide C5` for the
   antiphon groups of 15-07 (rows 23-37), whereas DO takes the Psalter: align
   this fallback with the source really rendered by DO for these hours.
6. `minorResponsorySource` takes the generic ferial responsories (rows
   18-22, 38-42, and 3/10/11-13/17): read the responsory rendered by DO for
   the hour; emit as a unit only the body `℟.br. … * …` (score of the body),
   with the day's verse as a separate piece, without `&Gloria` or duplicated
   `R.`.

### J2

No divergence (b): no plugin file was modified, no spec added, text mode
remains unchanged. The probe re-run after the report gives the same figures:
98 expected present in the database and rendered, 98 keys, 98 matched (100%);
66 outside the database, 42 expected in the database not rendered.

## Generic psalmody (J4, 2026-12-07)

`lib/breviarium/render/psalmodia.moon`: pure module (no KOReader, no
database, no gabc `require`), registered in `main.lua`. API:

- `toneOf(gabc, mode)`/`tone(tones, gabc, mode)`: header mode (or the hit's
  `mode` column) + difference = last note of the antiphon **body** before the
  first `(::)`, not the one of the Euouae; annotation takes priority; difference
  absent from the tone table -> mode final, reported as `fallback`.
- `context(text)`, `fixedKey(line, ctx)`, `benedicamusKey(ctx)`: rank/season/
  hour read from the `Dominica II Adventus ~ I. classis` line of the office.
  Benedicamus (Antiphonale 1960 pp. 58*-62*, LU pp. 124-127 and 240): little
  hours and Compline -> 9847; feria outside Paschal time -> 15741 (p. 62*,
  "In Feriis"); Advent/Lent Sundays -> 9841 (p. 62*); first/second/third-class
  feasts -> 4567/7866/15698 at Vespers (pp. 59*-61*) and 612/10336/10172 at
  Lauds; Easter -> 8121 (p. 127). The first/second Vespers distinction of the
  Antiphonale is not readable in the office text (identical): the port keeps
  the first Vespers formula. `Deus in adjutorium` festive (7417, p. 250) or
  simple (8235, p. 263).
- `units(text)`/`replace(text, chant)`: line-by-line units, tokens
  `\1psalmodia:N\1` (prefix distinct from `\1cantus:`), via the pure helper
  `cantus.replaceUnits`. `pointedHtml` puts accents in `<b>`, the preparatory
  syllables in `<i>`, one verse per `<p>`. Each verse unit carries
  `verse_number`, the number displayed by the simple Office (`verseNumber`:
  `/:109:1a:/` and `/:109:1b:/` give "109:1", sub-verse letter removed like
  `htmlizeLine`).
- `fixed(key, tones)`: GregoBase GABCs absent from `gabc_tones.FIXED`, cited
  with their LU page (4567, 7866, 15698, 8121, excerpt of 9847 for `Fidelium
  animæ`, 4487 for `Dominus vobiscum`).
- `adjutoriumGabc(text, tones)`: Adjutorium nostrum of Compline on the form
  given by the user (2026-12-08) — c3 clef, all on h, cadence of the last word
  of each part (proparoxytone `fr` then `f`, paroxytone `f`), V. and R.
  engraved together without initial; without syllabification, nil + reason and
  the piece stays in text.

Rendering: the psalmody pass runs **before** `cantus.replace` (the tone is read
in the antiphon still present); `html.moon` merges the two token tables.
`cantus_support.makePsalmChant` injects `gabc_tones` (public API) and rejects
any Office formula: first verse of a psalm with `intone` (LU p. 112),
following verses of a psalm and Gloria in text pointed on the same tone,
intonation at each verse of the three evangelical canticles (Benedictus,
Magnificat, Nunc dimittis), Benedictus/Magnificat of first/second classes with
`solemn` (LU pp. 113, 213-218), engraved fixed formulas, `Jube
domne`/`Convérte nos`/`Domine exaudi` and the versicles on their versicle
tone (`tones.versicle`, four tones: festivus, simplex, funebris, solemnis; see below).
Without an
antiphon score, the psalm stays in text. Text mode unchanged.

Numbering: when a verse is replaced, its `verse_number` is rendered in the same
`<span class="w">` as the simple Office and at the same place, before the first
word: in the `<p>` of the pointed text, or in its own `<p>` just before the
`.cantus` block for an image score (the GABC does not carry the number, and
gabc.koplugin is not modified). The Gloria is never numbered, as in text mode;
without a matched tone, the original line stays in text and already keeps its
number. Verified on 2026-12-08, Vespers, Ps 109: verse 1a chanted and 1b
pointed both carry "109:1", like the text. The `<p>` of number and of pointed
text, as well as the `.cantus` of a psalm/canticle verse, carry the class
`psalm-verse`: `OFFICE_CSS` gives them `margin-top:0`, so that a whole psalm
(chanted and pointed verses) forms a block without leading, the 0.45 em
leading remaining between pieces (antiphon, hymn, next psalm).

Canticle rule (LU p. 113, `psalmodia.solemnCanticle`): the solemn mediation is
used only for Benedictus and Magnificat, on first- and second-class feasts
read in the hour title ("~ I. classis"), never for Nunc dimittis nor the other
canticles; the intonation, for its part, remains that of the three
evangelical canticles (even in the office of the dead), carried by the
composite of verse 1 (see below), whereas a psalm has it only on the first
verse. gabc limit: `psalm_verse` always applies `tone.intonation`, even with
`opts.solemn` (the ornate prefix of `tone.solemn` is discarded); the ornate
intonation of the Liber would require a dedicated option on the gabc side
(`solemn_intonation`). Measurement: 2026-12-14 (third-class feria), 2026-12-07
(III cl.) → ordinary mediation; 2026-12-08 (Immaculate Conception, I cl.),
2027-01-19 (S. Mélanius, I cl.; the date is not a feria in the database) and
2027-01-10 (Holy Family, II cl.) → solemn; Nunc dimittis ordinary on all these
dates. Specs: `--filter="lit la classe"`.

### Composite staff of verse 1 of the evangelical canticles (LU 1961 p. 271)

User decision (2026-12-09), based on the Nunc dimittis of the Liber usualis
1961 p. 271: do not chant every verse. Only verse 1 is engraved (solemn or
ordinary formula according to the rule above) and its GABC carries moreover,
on the same staff:

- the **intonation of verse 2**, preceded by its number and followed by
  "...";
- for **each following verse whose first member** (text before `*`) has
  **fewer syllables than the tokens of the intonation + mediation formula
  used**, that whole first member, preceded by its number and followed by
  "*...".

The criterion is not invented: in gabc_tones, the `mediant` string (or
`solemn`, or `mediant_alt`) already contains the intonation at its head (mode
8: intonation "g h", mediation "g h jr 'k jr j. "); its number of tokens
(`parse_notes`) is therefore exactly the number of syllables `psalm_verse`
consumes to place the intonation then the mediation cadence. Below that, one
of the two formulas would be truncated: the Liber then engraves the whole
first member (`psalm_verse` compresses it onto its syllables). A verse is
never engraved twice: if verse 2 is short, it receives its first member, not
the intonation alone. The solemn mediation (Benedictus/Magnificat on I/II
classes) changes the threshold, since it has more tokens.

Verses 2..end (Gloria included) remain displayed in numbered pointed text,
like the psalms: the number is the one of the simple Office (`verseNumber`,
"2:30"), reused in the GABC fragments. A single initial: the one of verse 1;
the following fragments have neither initial nor repeated clef. A suffix
without notes ("...", "*...") is written in the last noted syllable of the
fragment, before its note group: otherwise the engine would attach it to the
next syllable, or lose it at the end of the piece.

Probe (Compline of 2026-12-09, Nunc dimittis on tone 3, and Magnificat of the
same date's Vespers): GABC of verse 1, then

    (c4)Nunc(g) … (::)
    2:30 Qui(g)a...(hj)
    2:31 <b>Quod</b>(g) pa(hj)<b>rás</b>(ih)ti*...(j) (;)

and, at the Magnificat: `1:47 Et(i) ex...(hi)`. The HTML keeps, for verse 1,
the paragraph of the number then the `.cantus` block, and renders the following
verses as numbered `<p class="psalm-verse">`. Specs: `--filter="cantique"`,
`--filter="portée du verset"`, `--filter="médiante employée"`, `--filter="fragments au GABC"`.

Verified: `dev-tools/runspec.sh --filter="render psalmodia"` **7/7** (tones,
rules, 420 verses of 06-12, Lauds, Christmas, dummy engraving);
`--filter="render cantus"` 11/11. Xvfb `SMOKE_GABC=1`,
`SMOKE_FAKETIME="2026-12-06 10:00:00"`, 95 pages, no Lua error: Vespers p. 74
(`tmp/u-ui-psalmi-pret/02-1er-verset.png`, first verse of Ps. 109 chanted),
p. 75 (`03-texte-point.png`, following verses in bold/italic), p. 85
(`04-benedicamus.png`, Benedicamus and Fidelium chanted). On this machine the
emulator of the main checkout has an outdated glibc interpreter: shim
`KOROOT=/tmp/psalmi-emu` (luajit patchelf'ed to glibc 2.42) and explicit
`GABC_SRC`; `dev-tools/smoke_ui.sh` touches neither the e-reader nor the
installed gabc/breviarium repositories.

### Versicle tones (LU 1961 pp. 118-119)

The Liber has four versicle tones: *festivus*, *simplex*, *funebris* and
*solemnis* (`tones.versicle(text, kind)`). `psalmodia.versicleTone(u, ctx)`
chooses the `kind`; it returns nil, keeping the old `in_dir` call, when the
text carries a mediant (` * `, e.g. « Réquiem ætérnam * dona eis, Dómine. »).
A response, `Dómine, exáudi`, and « Et ne nos indúcas in tentatiónem » /
« Sed líbera nos a malo » are always *simplex* (LU pp. 119, 374). Only at a
versicle place is the day's tone used: Matins under `Psalmi cum lectionibus`
or `Lectio 3` / `Lectio 6` (not `Lectio 9`), Lauds and Vespers under
`Capitulum Hymnus Versus` or `Versus (In loco Capituli)`, Prime, Terce, Sext
and None under `Capitulum Responsorium Versus`; elsewhere (commemorations
under `Oratio`, final antiphon B.M.V., Prime after the Martyrologium, preces,
Compline) *simplex*. At a versicle place, *funebris* for the Dead, Maundy
Thursday, Good Friday and Holy Saturday (LU pp. 630, 658, 1785, 1804);
*festivus* in the Easter octave (`Dies Octavæ`), for Sundays and feasts of
classes I-III (Matins of Christmas, LU pp. 374, 381, 389); *simplex* for
Ferias, Vigils and Saturdays.

The fourth tone, *solemnis*, is the ornate Vespers versicle of certain feasts
of greater solemnity (LU p. 119: "On certain feasts of greater solemnity, the
Versicle at Vespers is sung in a more ornate tone, as noted in the respective
places"). `psalmodia.solemnVersicle(u, ctx)` matches the Vespers versicle text
against the closed table `SOLEMN_VERSICLES`, keyed by the exact day name (the
feast itself only, never its octave): Nativity (pp. 366, 413), Epiphany
(p. 466), St Joseph (pp. 1437, 1449), Ascension (pp. 844, 853), Pentecost
(pp. 862, 886), Corpus Christi (p. 959), Sacred Heart (pp. 966, 979),
Assumption (p. 1607) and All Saints (pp. 1721, 1731). It returns the text
with its ` | ` caesura, ignoring the initial V./R., punctuation, multiple
spaces and the allelúia/allelúja spelling; the LU prints all the other Vespers
versicles without notes. The text is passed to `tones.versicle(text,
"solemnis")`; when an older gabc returns nil for this kind, the adapter falls
back to `tones.versicle(text, "festivus")` without warning. Without
`tones.versicle` (older gabc), the previous `psalm_verse … "in_dir"` call is
kept. Specs: `--filter="ton des versicules"`,
`--filter="transmet le ton du versicule"`.

### Chapter tone (capitule): LU 1961 p. 123

`psalmodia.capitulumGabc` follows the whole page:

- **Metrum A**: `g f` on the two syllables before the ictus (accent of the
  last word), `h` on the ictus and the following ones, `h.` on the pause.
  Confirmed by the Antiphonale Romanum 1912 p. 192 (chant 4672):
  `sé(hr0)mi(g)tis(f) e(h)jus,(h)`.
- **Metrum B**: for a monosyllabic ending or a Hebrew word whose accent is
  not determinable, the cadence is anchored at the end of the member: `g`
  and `f` on the two syllables before the pause, `h.` on the pause (ictus =
  last syllable). Read on the page: column A is `h g f h h h`, column B
  `h h h g f h`; the AR p. 192 gives the monosyllabic case
  `mit(hr0)tén(g)dus(f) est:(h)`. If the member is too short even for B,
  the capitule stays in text: the page gives no formula for a short
  accented Latin word, and that fallback is wanted.
- **Full stop**: for monosyllabic/Hebrew endings, the ordinary ending
  cadence `f e f`, anchored at the end (`chapterPunctum`); same for a final
  `?`/`!` ("the ordinary modulation ... unless it occurs at the ending").
- **Principal pause**: the last colon or semicolon of the sentence (the AR
  p. 192 puts the metrum on semicolons: `Jacob, †;`, `ejus, *;`, then
  `est: *;`); a later semicolon is no longer masked by an earlier colon.
- **Flex**: omitted when it cannot be placed (unchanged).

Classification of the 18 capitules left in text by the 2026-12-11 campaign
(36 dates), after these rules: **8 noted**, **10 still in text**. Noted:
"O Altitúdo…!" (2027-05-23 ×3, 2027-07-10), "Si enim sanguis… vivénti?"
(2027-03-14), "Fratres: Mihi… Christi; …" (2027-06-04 ×3; the metrum moves
to the semicolon). Still in text: 2026-12-19 Vespers, 2027-01-24 ×3,
2027-02-14 ×3, 2027-10-31 ×3, all "Fratres: …" (or "Ait enim: …"): the only
principal pause is the colon after the first word, a 2-syllable member
where neither A nor B fits.

## Pointing of the verses: measured difference against jgabc (2026-12-07)

Requested comparison on the eight verses of Ps. 109, the Gloria of Ps. 109
and the Magnificat of Vespers of 06-12, **on the antiphon tone** "Ecce in
núbibus cæli…" (mode 1, difference `d`, hence `1D`). Reproducible method:

1. Extract the real verses of `brevdata/data/current.sqlite3` via
   `2026-12-06-cantus.html` and pass them through `psalmodia.cleanVerse` of
   the worktree without `noted` (formatting artifacts removed, `*`/`†` marks
   and punctuation kept): the same text is submitted to both engines;
2. reference: `git clone --depth 1 https://github.com/bbloomf/jgabc
   /tmp/psalmi-jgabc`, then `npm install jquery hypher` and
   `addBoldItalic(half, accents, prep, afterLastAccent, "html", …)` of
   `psalmtone.js` loaded in a Node `vm` (the two halves separately, like
   `propers.js:2779-2786`). `getGabcTones(g_tones['1.'].mediant)` gives
   `accents=2, prep=0`; the `1.D` termination gives `accents=1, prep=2`;
3. port: `gabc_tones.pointed_text(text, "1D")` of the installed
   gabc.koplugin, rendered as `<b>`/`<i>` by `psalmodia.pointedHtml`.

Expected rule (LU pp. 112-117, jgabc `addBoldItalic`): **bold** = the single
accented syllable of each cadence (2 accents at the mediation of tone 1, 1 at
the termination), **italic** = the `prep` syllables preceding it, everything
else in roman.

### Differences

Over the 10 compared verses, **all 10 show a difference**. Examples
(input → jgabc expected / gabc_tones obtained):

| input | jgabc (expected) | gabc_tones (obtained) |
|---|---|---|
| `Glória Patri, et Fílio * …` | `Glória <b>Pa</b>tri, et <b>Fí</b>lio` | `Glória Pa<i>tri, </i><b>et </b><b>Fí</b>lio` |
| `… et nunc, et semper * …` | `et <b>nunc</b>, et <b>sem</b>per` | `et nunc, <b>et </b><b>sem</b>per` |
| `… Dóminus ex Sion * …` | `Dómi<b>nus</b> ex <b>Si</b>on` | `Dómi<i>nus </i><b>ex </b><b>Si</b>on` |
| `… génui te.` (Gloria) | `<b>i</b> te.` | `<b>te.</b>` |
| `… sǽculórum. Amen.` | `sæcu<b>ló</b>rum. <b>A</b>men.` | `sæ<i>cu</i>ló<i>rum. </i><b>A</b>men.` |
| `Dixit … meo * Sede …` | `… <b>me</b>o * Sede …` | `… <b>me</b>o *  Se<i>de </i>…` |

Exact cause, **in gabc.koplugin (not fixed here)**:

- `gabc_latin.moon:280-294` grants a default accent to monosyllables and to
  words whose last three syllables have only one vowel. The probe shows it:
  `et` and `ex` have `accent=true` in `gabc_latin.syllables`, whereas `jgabc
  getSyllables("Glória Patri, et Fílio")` gives `accent=false` to `et` and
  `true` to `Pa`. The second accent of the cadence is therefore consumed by
  `et`/`ex`/`A`/`te` instead of `Pa`/`nus`/`ló`/`i`.
- `gabc_latin.moon:314-332` (`mark`) tests `s.accent or s.implicit` and the
  fallback `i == last - 2`; jgabc `addBoldItalic` takes only `s.accent` (with
  its own fallback `lastAccentI - 2`) and does not add the implicit accents of
  `_getSyllables` at this stage. Hence the bold on `et`, `ex`, `A`, `te` and
  the italics shifted onto neighbouring syllables.
- `gabc_tones.moon:65` declares `med_cad = { accents: 2, prep: 1 }` for tone
  1, whereas jgabc's `getGabcTones` reads `prep=0` in the same formula `f gh hr
  'ixi hr 'g hr h.`. An extra preparatory syllable is therefore put in italic
  at each mediation.
- `gabc_latin.moon:338-347` (`segments`) inserts the mark after the
  punctuation and leaves two spaces after `*`; jgabc places `* ` as the single
  separator between the two halves.

Fixes carried **only in breviarium**: `psalmodia.cleanVerse` removes doubly
wrapped sub-verses `/:/:(5a):/:/`, the rubrical `+`, the punctuation stuck to
the `*` / `†` marks and the final punctuation of engraved verses; the marks
themselves remain passed to `gabc_tones.psalm_verse` (which uses them to place
mediation and flex). The remaining wrong pointing is therefore attributable
to gabc.koplugin, not to the verse cutting.

### Xvfb verification after fixes (2026-12-07)

Run `SMOKE_GABC=1`, `SMOKE_FAKETIME="2026-12-06 10:00:00"`,
`KOROOT=/tmp/psalmi-emu`, `GABC_SRC=…/custom_plugins/gabc.koplugin`, throwaway
HOME, no Lua error; output `tmp/u-ui-psalmi-final-fix/` (plugin link verified
by `readlink -f`):

- `02-1er-verset-p73.png` (73/94): the first chanted verse of Ps. 109 reads
  "me-o* Sede a dextris me-is-" : neither a `:` stuck to the mediation, nor an
  empty syllable carrying the termination. Also verified on the first verses
  of Ps. 110-113 and on the Magnificat (GABC generated by
  `gabc_tones.psalm_verse` after `cleanVerse`): the termination always falls
  on the last Latin syllable.
- `03-texte-point-p74.png` (74/94): the `*` and `†` marks and the DO
  punctuation are kept in the pointed text; the bold/italic remains
  consistent with the gabc module (defect documented above, not fixed in this
  repository).
- `04-benedicamus-p84.png` (84/94): "Dómine, exáudi" **and** "Et clamor meus
  ad te véniat." are engraved; this verification predates the versicle tones,
  when the response was on the `in_dir` tone (it is now the simple versicle
  tone, LU p. 119).

The document goes from 95 to 94 pages: removing the stuck colons reduces the
line break at the end of the chanted verse. The five psalms of Vespers and the
Magnificat keep their antiphon, their tone and their first intonation image.
Specs: `--filter="render psalmodia"` 8/8, `--filter="render cantus"` 14/14
since the conditions were added, `.lua`/`.sha256` recompiled.
