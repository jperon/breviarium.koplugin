# Coverage of the 1960 Codex by `dev-tools/rubricae_check`

Goal: associate each number of the Codex Rubricarum (1960) affecting the
Divine Office with a check of `dev-tools/rubricae_check`, or with the reason
why it cannot be checked on the HTML corpus. The judge is the text of
`docs/codex-rubricarum-1960.md`, never the port nor DO.

Status legend:

- **covered**: the check verifies the rule on the corpus; the function or
  property is named, with the number quoted in a comment in the code.
- **partial**: only part of the rule is verified on the corpus; the rest is
  stated.
- **to cover**: the rule is checkable on the HTML, but no check carries it yet
  (later batch).
- **not checkable**: the HTML does not carry the information, or the rule
  belongs to a particular calendar, the Missal or a recitation condition.

Ranges (`142-147`, etc.) cover each of the numbers they enumerate. The same
row can therefore stand for several numbers when their status and subject are
identical.

## 1. Pars prima — Rubricae generales (nn. 1-137)

| n. | Latin summary | status |
|---|---|---|
| 1 | Rubricae ritum romanum respiciunt | not checkable (definition) |
| 2 | Calendarium universale et particulare | not checkable (definition) |
| 3 | Rubricae valent pro Breviario et Missali | not checkable (definition) |
| 4 | Dies liturgicus a media nocte ad mediam noctem | covered indirectly: `day_rubric` |
| 5 | Celebratio a Matutino ad Completorium ; dies solemniores a I Vesperis | partial: `has_first_vespers` (nn. 13, 37, 103) |
| 6 | Singulis diebus fit de dominica, feria, vigilia, festo aut octava | covered: `day_rubric`, `kind_of_title`, `kind_of_comm` |
| 7 | Praecedentia unice per tabellam (n. 91) | covered via n. 91 |
| 8 | Dies liturgici I-IV classis | covered: `day_rubric`, `classe-temporelle` |
| 9-10 | Dominica ; dominicae I aut II classis | covered: `day_rubric` |
| 11-12 | Dominicae I/II classis | covered: `day_rubric`, `dimanche-ier`, `dimanche-iie` |
| 13 | Officium dominicae incipit a I Vesperis | covered: `has_first_vespers`, `concurrence` |
| 14 | Dominica suo die ; impedia nec anticipatur nec resumitur | covered: `dimanche-jour-propre` (n. 14) |
| 15 | Dominica I classis praefertur ; exceptio Immaculatae Conceptionis | covered: `dimanche-ier`, `occurrence-dimanche` |
| 16 | Dominica II classis praefertur festis II classis ; exceptio festi Domini | covered: `dimanche-iie`, `occurrence-dimanche` |
| 17 | Dominica excludit assignationem perpetuam ; exceptiones | not checkable (particular calendar) |
| 18 | Dominicae post Epiphaniam transferuntur post XXIII Pentecostes | covered: `dimanche-epiphanie` (n. 18) |
| 19 | Prima et ultima dominica mensis | not checkable (the designation of first/last week of the month is not in the HTML; it only determines the lessons, not checked; the last of October is fixed by n. 17 d and covered by `fetes-table`) |
| 20 | Prima dominica Adventus | covered: `day_rubric` (`advent_first_sunday`) |
| 21-22 | Feria ; feriae I-IV classis | covered: `day_rubric` |
| 23 | Feriae I classis | covered: `day_rubric`, `feries-ier` |
| 24 | Feriae II classis | covered: `day_rubric`, `precedence-feria`, commemorations |
| 25 | Feriae III classis | covered: `day_rubric`, `precedence-feria` |
| 26 | Feriae IV classis numquam commemorantur | covered: `commemoration-iv` |
| 27 | Officium feriae incipit/explicit | covered: `extension-ferie` (n. 27) |
| 28-29 | Vigilia ; vigiliae I-III classis | covered: `day_rubric` |
| 30 | Vigiliae I classis | covered: `day_rubric`, `commemoration-vigile` |
| 31 | Vigiliae II classis | covered: `day_rubric`, `precedence-feria` |
| 32 | Vigilia III classis | covered: `day_rubric`, `precedence-feria` |
| 33 | Vigilia II/III omittitur in dominica aut festo I classis | covered: `vigil_omitted`, `commemoration-vigile` |
| 34 | Officium vigiliae incipit/explicit | covered: `extension-vigile` (n. 34) |
| 35-36 | Festum ; festa I-III classis | covered: `day_rubric`, `kind_of_title` |
| 37 | Celebratio festorum ; I Vesperae ; festum Domini II classis | partial: `has_first_vespers`, `concurrence` |
| 38-39 | Festa universalia/particularia | not checkable (definition, calendar) |
| 40-47 | Festa particularia propria/indulta | not checkable (particular calendars) |
| 48-58 | Calendarium universale/particulare | not checkable (particular calendars) |
| 59 | Festa eo die quo in calendario inscripta | not checkable (the inscription date of each feast is not in the HTML; the dates the Codex fixes by a number — nn. 17 d, 20, 68, 91 — are already covered by `fetes-table`, `day_rubric`, `octaves`, `dimanche-octave-noel` and `commemoration-fixe`) |
| 60-61 | Nova festa assignanda | not checkable (legislation) |
| 62 | Sancti unico festo simul celebrantur | not checkable (inscribing several saints under a single festum is calendar data absent from the HTML; the resulting title does not distinguish a joined feast from a proper one; the duplicate commemoration is covered by `commemoration-doublon`, n. 112 d) |
| 63-65 | Octava ; octavae I/II classis | covered: `day_rubric`, `octaves` |
| 66 | Octavae Paschatis et Pentecostes | covered: `octaves` |
| 67 | Octava Nativitatis ; dies octavus I classis | covered: `octaves` |
| 68 | Octava Nativitatis modo peculiari ; festa 26-31 decembris | covered: `octaves` (class of the days), `dimanche-octave-noel` (26-28, 29, 31) and `commemoration-fixe` (29 and 31) |
| 69 | Dominica infra octavam Nativitatis | covered: `dimanche-octave-noel` (nn. 68-69) |
| 70 | Normae peculiares pro octava Nativitatis | not checkable (cross-reference to the proper rubrics of the Breviary and Missal, which the Codex does not reproduce; the HTML does not allow judging them) |
| 71-77 | Tempora Adventus, natalicium, Septuagesimae, quadragesimale, paschale, per annum | partial: `day_rubric` delimits the seasons and their classes; the season name is not checked |
| 78 | Sabbato de sancta Maria | covered: `sainte-marie-sabbat` (n. 78; n. 33 for transferred vigils) |
| 79 | Officium sanctae Mariae in sabbato incipit/explicit | covered: `extension-sainte-marie` (n. 79) |
| 80-86 | Litaniae maiores | not checkable (Missal, procession; n. 81: nihil in Officio) |
| 87-90 | Litaniae minores seu Rogationes | not checkable (Missal, procession; n. 88: nihil in Officio) |
| 91 | Praecedentia ; Tabella dierum liturgicorum | covered: `fetes-table`, `precedence-feria`, `occurrence-dimanche`, `concurrence`; ranks not exercised by the corpus: partial |
| 92 | Occurrentia definitur | not checkable (definition) |
| 93 | Effectus occurrentiae | covered indirectly: `occurrence-dimanche`, `translation`, `concurrence` |
| 94 | Commemoratio die fixo statuta non transfertur | covered: `commemoration-fixe` (nn. 68 d-e, 94), limited to the two fixed commemorations the Codex names (S. Thomas of Canterbury, 29 December; S. Sylvester, 31 December) |
| 95 | Ius translationis solum festis I classis | partial: `translation`; the other omissions/commemorations belong to the commemoration checks |
| 96 | Festum I classis impeditum transfertur ; a) Annuntiatio, b) Fidelium defunctorum | covered: `translation` |
| 97 | Plura festa I classis eodem die | not checkable (the precedence order between two first-class feasts and the transfer of the second are not observable: the HTML does not carry the list of feasts nor the transfer destinations; only the prohibition to commemorate the second is checked by `occurrentia-8`) |
| 98 | Ordo translationum | not checkable (the order of transfers is not in the HTML; same limit as n. 97) |
| 99 | Festa translata eiusdem gradus | covered: `translation` |
| 100-102 | Repositio ; festa perpetuo impedita | not checkable (particular calendars) |
| 103 | Concurrentia definitur | covered: `expected_vespers_owner`, `vespers_owner` |
| 104 | Vesperae diei classis superioris praeferuntur | covered: `concurrence` |
| 105 | Eiusdem classis : secundae Vesperae currentis, commemoratio sequentis | covered: `concurrence` |
| 106 | Normae valent pro Missa et Officio | covered indirectly (rules applied to the Office) |
| 107 | Commemorationes privilegiatae/ordinariae | covered: `is_privileged_commemoration` (class read from `data-rank`) |
| 108 | Privilegiatae in Laudibus et Vesperis ; ordinariae tantum in Laudibus | covered: `commemoration-vespres` (class read) |
| 109 | List of privileged commemorations | covered: `is_privileged_commemoration` (n. 109 a-e); the class and nature of the day are read, never guessed from the label |
| 110 | S. Petri/S. Pauli commemoratio inseparabilis | covered: `commemoration-inseparable`, `is_inseparable`, `apostle_of` (closed title phrases) |
| 111 | Ratio admittendi commemorationes (a-d) | covered: `nb-commemorations` (a-d), `commemoration-ordinaire-ier` (a, any first-class day, local feasts included); b/c not checked beyond the count (the class of the commemorated is now known) |
| 112 a-b | Officium de aliquo mysterio/dominica excludit commemorationem alterius | covered: `commemoration-personne`, `no_commemoration_112`; the church dedication is settled by the `Rule` (`data-festum-domini`) or closed phrases |
| 112 c | Officium de Tempore excludit aliam commemorationem de Tempore | covered: `commemoration-tempore` |
| 112 d | Idem Sanctus/Beata Virgo non commemoratur bis | partial: `commemoration-doublon` (identical label or at least two significant proper names; a variant with a single proper name can escape) |
| 113 | Commemoratio de Tempore primo loco ; ordo tabellae | covered: `ordre-commemorations` (Temporal first); order of the others not checked |
| 114 | Commemoratio numerum superans omittitur | covered: `nb-commemorations` |
| 115 | Conclusio orationum | covered: `conclusion-oraisons` (formula of nn. 115 a-e for the day's oration; the oration of one Apostle joined to the other's under a single conclusion belongs to n. 110 c) |
| 116 | Conclusiones peculiares | not checkable (the Codex does not enumerate them; they are noted in the liturgical books) |
| 117-137 | Colores et paramenta | not checkable on the HTML (Missal, ceremonial) |

## 2. Pars secunda — Rubricae Breviarii Romani (nn. 138-268)

| n. | Latin summary | status |
|---|---|---|
| 138 | Horae canonicae Breviarii | covered: `heures-canoniques` (the eight Hours present) |
| 139-141 | Obligatio ; choro, communi, a solo | not checkable (recitation condition) |
| 142-147 | Tempus dicendi Horas canonicas | not checkable (the corpus does not carry the recitation time) |
| 148-157 | Calendarium adhibendum | not checkable (the corpus follows a given calendar) |
| 158-160 | Ordinatio Officii ; Ordinarium | 158 covered indirectly (`extension-ferie`, `extension-vigile`, `extension-sainte-marie`, `has_first_vespers`; cross-reference to nn. 13, 27, 34, 37); 159 covered indirectly (structure of nn. 165-177 by `nocturnes-et-lecons`, `te-deum`, `hymnes`, `capitules`, `invitatoire`...); 160 not checkable (the Ordinarium is not in the corpus) |
| 161-163 | Nocturnes et leçons selon la classe | covered: `nocturnes-et-lecons` (nocturns, psalms, lessons); n. 164 partial: `has_first_vespers` |
| 165-171 | Officium dominicale, festivum, semifestivum, ordinarium, feriale | partial: the clear structural elements (nocturns and lessons, Te Deum, hymns, chapters, invitatory) are checked; the origin of the pieces (Proper, Common, Psalter) and the assigned psalms cannot be checked from the HTML |
| 172-177 | Peculiaritates in ordinando Officio | 175-176 covered via `nocturnes-et-lecons` (nine psalms and three lessons in the Christmas octave; octave day with nine lessons); 172, 174 and 177 not checkable (assigned psalms and antiphons, proper rubrics of the Breviary); 173 not checkable (the Codex refers to the Breviary's own rubrics) |
| 178-181 | Initium et finis Horarum ; antienne finale | 178 `initium-horarum`; 179 `finis-horarum`; 180 not checkable (initium and end specific to the Triduum, the dead and the morning of Epiphany, referred to the Breviary); 181 `antienne-finale` |
| 182-184 | Invitatorium | 182 `invitatoire` (presence, except Triduum and Epiphany); 183 partial: the Paschal Alleluia of the invitatory is not checked; 184 not checkable (source depending on the day) |
| 185-189 | Hymni | 185-186 `hymnes` (presence and omissions); 187-189 not checkable (transfer, proper conclusion and doxology of hymns: text) |
| 190-195 | Antiphonae | 190-191 partial: `antiennes-heures` checks the presence at the little Hours and Compline, and the absence at the Triduum and in the office of the dead; the repetition in the Easter octave cannot be distinguished; 192-195 not checkable (text and transfer of antiphons) |
| 196-202 | Psalmi et cantica | 200 covered: `cantiques` (Benedictus, Magnificat, Nunc dimittis in their place); 196-199, 201-202 not checkable (schemes, sources, Gloria Patri and asterisk: text) |
| 203 | Symbolum athanasianum | covered: `symbole-athanase` (Prime, Trinity day only) |
| 204-207 | Versus | not checkable (the place of the versicle in each Hour cannot be distinguished from the text; the Paschal Alleluia is textual) |
| 208-210 | Absolutiones et benedictiones | 208 `absolutions` (one per nocturn; omitted at the Triduum and for the dead); 209 partial: proper absolutions are not enumerated; 210 not checkable (fixed blessings) |
| 211-225 | Lectiones ad Matutinum | 211 `nocturnes-et-lecons` (three lessons per nocturn); 216 `tu-autem` (conclusion of each lesson, omitted at the Triduum and for the dead); 212-215 and 217-225 not checkable (content, source and combination of lessons: text) |
| 226-236 | Responsoria post lectiones | 226 `repons-lecons` (one responsory after each lesson, except the last with Te Deum); 227-236 not checkable (sources, omission, Paschal Alleluia, Gloria Patri and particularities: text) |
| 237-239 | Hymnus Te Deum | covered: `te-deum` (presence and omission depending on the day; nn. 166 c, 167 c, 169 a, 171 a) |
| 240-245 | Capitula et responsoria brevia | 240-241 and 243 `capitules` (chapter at all Hours except Matins, short responsory at the little Hours and Compline; omissions); 242, 244-245 not checkable (short lesson of the Temporal and text of the responsories) |
| 246-249 | Orationes | 246 and 248 `oraisons-heures` (oration at each Hour, oration of Lauds at the other Hours; proper oration of Vespers on Lenten and Passiontide ferias); 247 not checkable (Dominus vobiscum or Domine exaudi depending on the recitation mode); 249 partial: the conclusion of the day's oration is checked by `conclusion-oraisons`, the single conclusion of the commemorations is not |
| 250 | Commemorationes iuxta nn. 106-114 | covered indirectly (cross-reference) |
| 251-252 | Placement et source des commémorations | 251 `commemorations-placement` (after the day's oration); 252 not checkable (Proper/Common/Psalter source) |
| 253-259 | Détails des commémorations (antiennes, versets, oraisons) | not checkable (the rules compare texts and their sources in the Common, absent from the corpus) |
| 260 | Preces | covered: `preces` (prescribed days and Hours, offices of the Temporal only) |
| 261-268 | Sign of the cross, station, genuflection, session | not checkable on the HTML |

## 3. Tabellae and Notanda

### 3.1. Tabella dierum liturgicorum (n. 91)

The universal first-class feasts are checked by `fetes-table` (class I) and
`occurrence-dimanche` (Sunday occurrence). The precedence ranks themselves are
not all exercised by the corpus: the table serves as reference for
`precedence-feria` and `concurrence`, but a rank that never produces a
conflict in the measured years is not checked directly. Second- and third-class
feasts are not listed by the checker: their class is read from the port's
title.

### 3.2. Tabella occurrentiae

| effect | rule | status |
|---|---|---|
| 1 | Officium de 1°, nihil de 2° | covered indirectly: `commemoration-ordinaire-ier` (n. 111 a) — effect 1 is the case of a first-class feast, where every ordinary commemoration is excluded |
| 2 | Officium de 2°, nihil de 1° | covered: `occurrentia-2` (second-class Sunday and third-class feast; n. 111 b); the other cells 2 are covered by n. 111 a (first-class day) and n. 33 (vigil) |
| 3 | Officium de 1°, commemoratio de 2° in Laudibus et Vesperis | covered: `occurrence-dimanche` (first-class feast or second-class feast of the Lord on a second-class Sunday) |
| 4 | Officium de 1°, commemoratio de 2° in Laudibus | partial: the absence at Vespers is covered by `commemoration-vespres` (n. 108); the presence due at Lauds cannot be checked without the calendar of fixed feasts |
| 5 | Officium de 2°, commemoratio de 1° in Laudibus | partial: same, and n. 111 b for the second-class Sunday; presence at Lauds not checkable |
| 6 | Officium de 1°, translatio de 2° | partial: `translation` (Annunciation case, n. 96 a) |
| 7 | Officium de 2°, translatio de 1° | partial: `dimanche-ier` checks that the first-class Sunday wins; the transfer of the feast is not followed |
| 8 | Officium de nobiliori, translatio de alio | covered: `occurrentia-8` (no commemoration of a second first-class feast; it is transferred). The order of transfers (nn. 97-98) is not observable |
| 9 | Officium de festo mobili, commemoratio de alio in Laudibus | partial: the absence at Vespers is covered by `commemoration-vespres` (n. 108); the presence at Lauds is not checkable |

### 3.3. Tabella concurrentiae

Cases 1, 2 and 3 of the table are covered by `concurrence` (nn. 104-105),
`occurrence-dimanche` (following Sunday privileged) and `commemoration-vespres`
(n. 108). The `0` cells correspond to combinations with no concurrence (same
class, or following day without first Vespers): `has_first_vespers` and
`expected_vespers_owner` handle them. The transfer cases (6-8 of the Tabella
occurrentiae) refer to nn. 95-99.

### 3.4. Notanda in tabellas occurrentiae et concurrentiae

| Notanda | rule | status |
|---|---|---|
| 1 | Festum Domini I/II classis in dominica locum tenet dominicae ; nulla commemoratio dominicae | covered: `occurrence-dimanche` (feast of the Lord), `dimanche-iie`, `is_church_dedication` distinguishes a church dedication from a saint's feast |
| 2 | Two feasts of the same divine Person or the same saint: the higher wins, the other is omitted | covered: `fete-meme-sujet` (n. 95, 2nd paragraph, Notanda 2) for two feasts of the same saint; the "same divine Person" part is covered by `commemoration-personne` (n. 112 a) |
| 3 | Festum Domini I/II classis et dominica : never a commemoration of the other at Vespers | covered: `no_commemoration_112`, `occurrence-dimanche` |

## 4. Checks and numbers

| check | numbers |
|---|---|
| `day_rubric` | 4-8, 11-12, 20, 22-26, 29-32, 36, 66-67, 71-77 |
| `classe-temporelle` | 11-12, 22-26, 30-32, 66-67 |
| `dimanche-ier` | 15 |
| `dimanche-iie` | 16-17 |
| `nb-commemorations` | 111, 114 |
| `commemoration-iv` | 26 |
| `commemoration-vigile` | 30, 33 |
| `commemoration-tempore` | 112 c |
| `ordre-commemorations` | 113 |
| `feries-ier` | 23 |
| `octaves` | 66-69 |
| `concurrence` | 103-105, 108-109 |
| `precedence-feria` | 24-25, 30-33, 91 |
| `fetes-table` | 91 |
| `commemoration-personne` | 112 a-b |
| `occurrence-dimanche` | 15-16, 91 (Tabella occurrentiae, effect 3; Notanda 1) |
| `translation` | 96 a-b, 99 |
| `commemoration-vespres` | 108 |
| `commemoration-inseparable` | 110 a, 110 c |
| `commemoration-ordinaire-ier` | 111 a |
| `commemoration-doublon` | 112 d |
| `dimanche-jour-propre` | 14 |
| `dimanche-epiphanie` | 18 |
| `dimanche-octave-noel` | 68-69 |
| `sainte-marie-sabbat` | 78, 33 |
| `commemoration-fixe` | 68 d-e, 94 |
| `occurrentia-2` | 91 Tabella occurrentiae 2, 111 b |
| `occurrentia-8` | 91 Tabella occurrentiae 6-8, 95-97 |
| `fete-meme-sujet` | 95 (2nd paragraph), Notanda 2 |
| `is_privileged_commemoration` | 107-109 (class read from `data-rank`; without class: diagnostic, never a guess) |
| `no_commemoration_112` | 112 a-b, Notanda 3 |
| `vigil_omitted` | 33 |
| `has_first_vespers` | 13, 37, 103 |
| `expected_vespers_owner`, `vespers_owner` | 103-105 |
| `heures-canoniques` | 138 |
| `extension-ferie` | 27 |
| `extension-vigile` | 34 |
| `extension-sainte-marie` | 79 |
| `nocturnes-et-lecons` | 161-163, 175-176, 211 |
| `te-deum` | 166 c, 167 c, 169 a, 171 a, 237-239 |
| `invitatoire` | 182-184 |
| `hymnes` | 185-186 |
| `capitules` | 240-241, 243 |
| `antiennes-heures` | 190-191 |
| `cantiques` | 200 |
| `symbole-athanase` | 203 |
| `absolutions` | 208 |
| `tu-autem` | 216 |
| `repons-lecons` | 226 |
| `oraisons-heures` | 246, 248 |
| `commemorations-placement` | 251 |
| `preces` | 260 |
| `initium-horarum` | 178 |
| `finis-horarum` | 179 |
| `antienne-finale` | 181 |
| `conclusion-oraisons` | 115 |

## 5. Real differences

The violations below are differences between the port and the Codex text; the
port was **not** fixed in this batch. Unless stated otherwise, the DO
reference gives the same result: the difference is shared with DO.

### 5.1. Privileged commemoration of a Passiontide feria omitted at first Vespers of a first-class feast

Measured dates: 1994-03-24, 2011-04-14, 2032-03-18, 2038-04-15.

Corpus note: the corpora of `verif-office/<year>/port-calcul` predate the Compassion correction (master 737544d). The 2011 corpus regenerated for this batch includes that correction: the date 2011-04-14 is therefore no longer a defect there. The other quoted dates come from earlier corpora and remain to be checked after regeneration.

Note (correction of 5.6): since the Seven Sorrows are no longer a first-class feast but a commemoration of the Friday, these dates are no longer first Vespers of a feast: Friday is a Passiontide feria and Thursday keeps its second Vespers, without commemoration. The case therefore no longer arises through that feast; rule n. 109 e remains covered by the other tests.

The current day is a Passiontide feria (third class); Vespers are the first Vespers of the feast of the Compassion (first class, next day). The feria is a privileged commemoration (n. 109 e), due at Vespers (n. 108) and admitted on a first-class day (n. 111 a). The port and DO render none.

Verdict: **real port defect** (shared with DO), to be recorded without fixing it in this batch.

### 5.2. Equal-class concurrence: first Vespers of the next day instead of second Vespers of the day

Measured dates: 2011-03-19, 2038-07-01.

- 2011-03-19: S. Joseph (first class) and, the next day, the second Sunday of Lent (first class). n. 105: at equal class, second Vespers of the current day and commemoration of the next. The port and DO give the Sunday's first Vespers.
- 2038-07-01: Precious Blood (first class) and, the next day, Sacred Heart (first class). n. 105: second Vespers of the Precious Blood; n. 112 a forbids commemorating the Sacred Heart (same divine Person). The port and DO give the first Vespers of the Sacred Heart.

Verdict: **real port defect** (shared with DO), to be recorded without fixing it in this batch.

### 5.3. Ordinary commemoration on a local first-class feast

Once the class of the commemoration is read from `data-rank`, n. 111 a applies to **every** first-class day, local feasts included: only a privileged commemoration (n. 109) is admitted there.

The eight first-class days of the 2011 corpus carrying a commemoration are settled as follows:

| date | day's office (I cl.) | commemoration | rank read | verdict |
|---|---|---|---|---|
| 2011-01-19 | S. Melani | S. Canuti | 1.1 | **real defect** (ordinary) |
| 2011-03-19 | S. Joseph | Sabbato Quattuor Temporum | 4.9 | admitted (n. 109 d-e) |
| 2011-03-25 | Annunciation | Feria VI in Quadragesima | 3.9 | admitted (n. 109 e) |
| 2011-05-01 | Dominica in Albis | S. Joseph Opificis | 6 | admitted (n. 109 b) |
| 2011-06-23 | Corpus Christi | Nativity of S. John the Baptist | 6 | admitted (n. 109 b) |
| 2011-09-03 | S. Pius X | Dominica XII Post Pentecosten | Sunday | admitted (n. 109 a) |
| 2011-09-15 | Seven Sorrows | S. Nicomède | 1.1 | **real defect** (ordinary) |
| 2011-12-08 | Immaculate Conception | Feria V infra Hebdomadam II Adventus | 2.1 | admitted (n. 109 e) |

Verdict: **two real port defects** (2011-01-19 and 2011-09-15), to be recorded without fixing them in this batch. The six other cases are conforming. S. Joseph the Worker (05-01) is first class under the 1960 rubrics (`[Rank]` `;;Duplex I classis;;6;;`; the "optional classis" variant is reserved for the 1960 rubrics): it is therefore privileged, not a defect.

Correction (batch n. 111 a): `occurrence.isPrivilegedCommemoration` (n. 109) is now applied by `occurrence.moon`'s `finalize` to every day whose resolved rank is ≥ 6 (Tabella n. 91), local feasts included; an ordinary commemoration there is discarded at Lauds as well as at Vespers.

Verification after the correction: the 2011 and 2038 corpora regenerated for batch 2, with `data-rank` (`GENCORPUS_OUTDIR=tmp/lot2-<year>`, emulator luajit under Xvfb, same `brevdata`), no longer carry any `commemoration-ordinaire-ier` violation (365 days checked per year, 0 violation in total). The two defects of the table above are therefore observations on the corpus predating the correction, not remaining differences. `gencorpus.lua` signalled no ambiguous class; five commemorations remain without `data-rank` in 2011, all inseparable (n. 110) and added by the port itself, without reading `[Rank]`: S. Petri Apostoli at the Conversion of S. Paul (2011-01-25, Lauds and Vespers) and at the Commemoration of S. Paul (2011-06-30, Lauds), S. Pauli Apostoli at the Chair of S. Peter (2011-02-22, Lauds and Vespers). Their admission is settled by `is_inseparable`, before any class reading.

### 5.4. Patterns observed on the full pass

The full pass (`dev-tools/rubricae_check` over all the years of `verif-office`) reveals the patterns above, with the same signatures: missing privileged commemorations and inverted equal-class concurrences. The figures of the 2026-11-26 pass (75 and 25, limited to 100 lines per property) predate the `data-rank` reading and the Compassion correction (master 737544d): corpora predating that correction must not be qualified as "Compassion" defects without noting it. No violation is produced by `occurrence-dimanche`, `translation`, `commemoration-vespres`, `commemoration-inseparable` nor `commemoration-doublon`. The properties added in batch 2 are handled in 5.5.

### 5.5. Differences revealed by the batch-2 checks (outside the 2011/2038 measurement)

The 2011 and 2038 corpora regenerated for batch 2 are clean (0 violation). The regression pass over the other existing corpora reveals three patterns, all confirmed by an isolated regeneration of one date with this worktree's port; the DO reference gives the same result, the difference is shared.

| pattern | dates found | verdict |
|---|---|---|
| nn. 68 d-e, 94 — Sunday 29 or 31 December (Christmas octave): the fixed commemoration of S. Thomas of Canterbury or S. Sylvester is omitted at Lauds | 1940-12-29, 1944-12-31, 1968-12-29, 1985-12-29, 1996-12-29, 2000-12-31, 2013-12-29, 2017-12-31, 2023-12-31, 2024-12-29, 2028-12-31, 2030-12-29, 2047-12-29, 2051-12-31, 2052-12-29, 2056-12-31, 2062-12-31, 2079-12-31, 2084-12-31, 2205-12-29, 2211-12-29, 2391-12-29 | real defect (shared with DO), verified on 2024-12-29 and 1944-12-31 |
| n. 78 (and n. 32) — Saturday 9 August (vigil of S. Lawrence, third class) rendered as Saturday of the Blessed Virgin | 1913-08-09, 1924-08-09, 1997-08-09, 2008-08-09, 2025-08-09, 2031-08-09, 2036-08-09, 2042-08-09, 2064-08-09, 2092-08-09, 2206-08-09 | real defect (shared with DO), verified on 1913-08-09 |
| n. 78 — Saturday 12 January (fourth-class feria) rendered as a feria instead of Saturday of the Blessed Virgin | 1924-01-12, 1985-01-12, 2008-01-12, 2013-01-12, 2030-01-12, 2036-01-12, 2047-01-12, 2064-01-12, 2092-01-12, 2205-01-12, 2211-01-12, 2391-01-12 | real defect (shared with DO), verified on 1924-01-12 |

The first pattern does not stem from an exception for Sunday: n. 69 wants the Sunday "cum commemoratione festi forte occurrentis", and n. 68 d-e fixes the commemoration on 29 and 31 December. The Breviary's own norms (n. 70) are not in the Codex and therefore cannot be invoked against this text. For the second pattern, n. 32 gives the vigil of S. Lawrence as a third-class vigil, which n. 78 does not allow to be replaced by Saturday of the Blessed Virgin. For the third, 12 January is no longer an octave day since n. 64 (only the octaves of Christmas, Easter and Pentecost remain): it is a fourth-class feria, and n. 78 wants the Blessed Virgin there.

None of these three patterns is fixed in this batch: `lib/` is not touched.

### 5.6. Variationes n. 5 l, nn. 108, 226, 237 c and 238 — office of the Friday after the first Sunday of the Passion

Measured dates: 1994-03-25, 2011-04-15, 2032-03-19, 2038-04-16, 2391-03-15, 2972-03-13 (Friday after Passion Sunday).

The Codex calendar (February) says: "Feria VI post Dominicam I Passionis: Commemoratio Septem Dolorum B. Mariae Virg. — Comm.", and the *Variationes in calendario* n. 5 l expressly reduce the "festum septem dolorum B. Mariae Virg. (feria VI post dominicam I Passionis)" to a commemoration. The day's office is therefore the Passiontide feria (third class); the commemoration of the Seven Sorrows is ordinary, hence due at Lauds only (n. 108). The Te Deum is omitted and the ninth responsory rendered (nn. 226 and 238 a: office of the Temporal), and the first Vespers of Thursday are no longer those of a feast.

The port previously took `Tempora/Quad5-5`, whose `[Rank] (rubrica 196)` gives the Compassion as first class: the defect was not the absence of the Te Deum (a correct consequence of the class), but the office's class itself. Fixed in this batch: `occurrence.resolveFiles` keeps `Tempora/Quad5-5Feria` (the ferial office the DO data already makes available) and `occurrence.decideCommemorationTemporal` adds the commemoration `Tempora/Quad5-5` there at Lauds only. DO still gives the old result (Compassion, first class): the port now follows the Codex.

Verification: 2011-04-15 and 2038-04-16 regenerated in the emulator (feria "III. classis", commemoration at Lauds, none at Vespers, no Te Deum); full 2011 corpus submitted to `rubricae_check`: 0 violation.

### 5.7. n. 248 — Vespers oration of a third-class feast

Measured dates: 1994-09-16, 1994-09-19, 2011-09-16, 2011-09-19, 2038-09-16, 2391-09-16, 2391-09-19, 2972-09-16 (SS. Cornelius and Cyprian, 16 September; S. Januarius and his companions, 19 September, third class).

n. 248 wants the oration of Lauds to be taken at the other Hours; only Lenten and Passiontide ferias have a proper oration at Vespers. For these feasts, the port gave the proper oration of the Proper at Lauds and the Common's oration at Vespers ("Da quǽsumus, omnípotens Deus : ut, qui beatórum Mártyrum tuórum… sollémnia cólimus…").

Cause: `occurrence.previewOratio` chose the oration by the Hour (`$ind = $vespera`, here 3), including in the fallback to the Common, taking its `[Oratio 3]` instead of its `[Oratio]`. Fixed in this batch: at Vespers, version 1960 takes the oration of Lauds, except for a Lenten or Passiontide feria (from Ash Wednesday on), which keeps its proper oration. DO still gives the old result: the port now follows the Codex.

Verification: 2011-09-16 and 2011-09-19 regenerated in the emulator (Vespers oration identical to Lauds); full 2011 corpus submitted to `rubricae_check`: 0 violation.

## 6. Known limits

- The checker reads the eight Hours of `port-calcul/<date>/` and extracts the office titles, the commemorations, the number of nocturns, psalms and lessons, the presence of hymns, chapters, antiphons, canticles, invitatories, absolutions, preces, the Te Deum and the Symbol, the incipits and conclusion formulas, as well as the text of the day's oration. Pieces whose identity or source matters (assigned psalms, proper hymns and antiphons, responsories, lessons) are not checked: see the "not checkable" statuses of the table.
- The structural checks only judge an Hour if it is actually rendered (presence of `<h3>` titles); a test miniature or a special office whose rubrics the Codex refers to the Breviary (nn. 173, 180) is not judged.
- The class of a commemoration is read from the `data-rank` attribute that `gencorpus.lua` writes on each commemoration `<span class="ri">`: it repeats the numeric field of the `[Rank]` resolved by the port (>= 6 = first class, >= 5 = second class, >= 3 = third class; Tabella n. 91 thresholds). It is neither a title nor a heuristic. Corpora predating this attribute have no class: the check abstains and emits a "unknown commemoration class" diagnostic instead of guessing. The 2011 and 2038 corpora regenerated for batch 2 have it; the other years of `verif-office` remain partial for n. 108, n. 111 a, `occurrentia-2` and `occurrentia-8`.
- n. 111 a applies to every first-class day, local feasts included: no list of "universal" feasts is hardcoded. The two local cases of the 2011 corpus predating the correction are recorded in 5.3 (historical); the regenerated 2011 and 2038 corpora no longer carry them.
- There is no Marian privilege distinct from n. 109: a commemoration of the Blessed Virgin of second or third class is ordinary. The earlier fallback that deemed it privileged for lack of class is removed.
- `is_church_dedication` distinguishes a church dedication (feast of the Lord, Variationes n. 60) from a "Dedicatio S. Michaëlis", which is the saint's feast. `gencorpus.lua` writes `data-festum-domini` on the title, read from the resolved `Rule` (inclusions included, e.g. `ex C8`); failing that, the checker only uses complete and closed title phrases ("dedicatione ecclesiae", "dedicatione basilic"...), never the single word "dedicatio".
- `apostle_of` (n. 110) recognizes S. Peter and S. Paul by complete and closed phrases of the title ("petri apostoli", "petri ad vincula", "pauli apostoli", "petri et pauli"), never by the isolated words "Petri" / "Pauli" / "Apostoli": S. Peter Nolasco, S. Peter Canisius, S. Paul of the Cross and S. Paul the Hermit are not the Apostles.
- The office of the dead is recognized by the complete phrase "omnium fidelium defunctorum", never by the single word "defunctorum".
- `commemoration-doublon` (n. 112 d) recognizes the same subject by an identical label or by at least two significant proper names contained one in the other; a label variant reduced to a single proper name, or different spellings of æ/ae, may escape. The same subject between the day's office and a commemoration is judged by `fete-meme-sujet` (n. 95, Notanda 2), with the same recognition limit.
- `dimanche-jour-propre` (n. 14) recognizes Sunday only by the kind read from the title (`kind_of_title`: "Dominica...") and by the kind read from a commemoration; it excludes the commemoration of the following Sunday at the eve's Vespers (nn. 104-105).
- `dimanche-epiphanie` (n. 18) reads the Roman numeral and the season named in the title of the Sundays after Pentecost; the number of these Sundays is computed between Pentecost and the first Sunday of Advent (counted from the first Sunday after Pentecost). The office of the Trinity (n. 77), recognized by its own title, is excluded from the computation. No movable date is hardcoded.
- `dimanche-octave-noel` and `commemoration-fixe` (nn. 68-69, 94) recognize only the fixed commemorations the Codex names (S. Thomas of Canterbury, 29 December; S. Sylvester, 31 December) and the saints of the Christmas octave (26-28 December). A fixed commemoration of a particular calendar cannot be enumerated and remains outside these checks.
- `sainte-marie-sabbat` (n. 78) recognizes the office of Saturday of the Blessed Virgin by complete and closed phrases ("sanct mari sabbato", "sanctae mariae in sabbato"...), and not by the single word "Maria"; `kind_of_title` now classes it as a ferial office (the old two-space test was ineffective after whitespace normalization). For the vigils of S. John the Baptist and of SS. Peter and Paul, whose feast may be transferred, it reads the next day's title (n. 33): the Blessed Virgin is admitted only if the feast is not celebrated. It does not know the other fixed feasts: on a Saturday of fourth-class feria where the port omitted a fixed feast, it reports the feria as faulty under n. 78, while the expected office is that feast.
- `occurrentia-2` and `occurrentia-8` read the class of the commemoration from `data-rank`: without this attribute, they do not decide. Effect 2 is only checked for the second-class Sunday and the third-class feast, effect 8 only for a first-class feast commemoration at Lauds (at Vespers, the next day's commemoration belongs to concurrence). Effects 4, 5 and 9 are only covered where observable (absence at Vespers, by `commemoration-vespres`, n. 108): the presence due at Lauds would require the calendar of fixed feasts.
- The concurrence of the office of the dead (n. 173) remains a diagnostic, never a violation.
