# 1960: Compassion kept as a I-class feast on the Friday after Passion Sunday

Version: `Rubrics 1960 - 1960`. Witnesses: 2008-03-14 and 2038-04-16 (Friday
after the first Sunday of the Passion), all Hours; 2008-03-13 and 2038-04-15
(the eve), Vespers and Compline.

## Observed

DO renders `Beatæ Mariæ Virginis de Compassione ~ I. classis`: the proper
antiphons (`Vadam ad montem myrrhæ…`), the *Stabat Mater* hymn, and first
Vespers on the preceding Thursday. The port renders the Passion feria
(III class) with the commemoration of the Seven Sorrows at Lauds only; the
Thursday keeps its second Vespers (commit `0376a6d`).

## Expected

- Codex calendar (February): *Feria VI post Dominicam I Passionis :
  Commemoratio Septem Dolorum B. Mariae Virg. — Comm.*
- *Variationes in calendario* n. 5 l reduces *festum septem dolorum B. Mariae
  Virg. (feria VI post dominicam I Passionis)* to a commemoration.
- n. 108: ordinary commemorations are made at Lauds only, hence not at
  Vespers.
- nn. 226 and 238: ferial ninth responsory and no *Te Deum*.

## Cause

`web/www/horas/Latin/Tempora/Quad5-5.txt` still carries
`[Rank] (rubrica 196)` `Beatæ Mariæ Virginis de Compassione;;Duplex I
classis;;6`. The ferial office is available as `Tempora/Quad5-5Feria.txt` but
DO never selects it under the 1960 rubrics.

## Proposed fix

Under Rubrics 1960, choose `Tempora/Quad5-5Feria` for the day and add
`Tempora/Quad5-5` as a commemoration at Lauds (for example by giving it a
1960 rank line that reduces it to a commemoration).
