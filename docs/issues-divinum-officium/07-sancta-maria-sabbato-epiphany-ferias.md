# 1960: no saint Mary on Saturday when 12 January falls on a Saturday

Version: `Rubrics 1960 - 1960`. Witness: 2008-01-12 (Saturday), all Hours.

## Observed

DO keeps the IV-class feria of the time after the Epiphany: the page reads
`Die Duodecima Januarii ~ IV. classis` and gives the Saturday psalter with
the Epiphany antiphons and collect (`Tempora/Epi1-0a`, `Sancti/01-12`). Saint
Mary on Saturday is never rendered. The port renders saint Mary on Saturday
(`Commune/C10`) and drops the feria without commemorating it (commit
`37621b9`).

## Expected

Codex Rubricarum 1960:

- n. 23: *Dies a 7 ad 12 ianuarii sunt feriae temporis Epiphaniae Domini.*
- n. 64: *Celebrantur tantum octavae Nativitatis Domini, Paschatis et
  Pentecostes…* — the octave of the Epiphany is suppressed, so these days are
  IV-class ferias (n. 91, Tabella dierum liturgicorum).
- n. 78: *In sabbatis, in quibus occurrit Officium de feria IV classis, fit de
  sancta Maria in sabbato.*

## Cause

`web/www/horas/Latin/Sancti/01-12.txt` gives the day, under `(rubrica 196 aut
rubrica 1955)`, the rank `Die Duodecima Januarii;;Feria;;1.8`, whereas
`Sancti/01-07.txt` … `01-11.txt` give `1.2`. `horascommon.pl:423` substitutes
saint Mary on Saturday only when `$trank[2] < 1.4`, so the 12 January feria
can never be replaced. The other days of the period would pass the test, but
in the measured years only 12 January can be a Saturday.

## Proposed fix

Give 01-12 the same `1.2` feria rank as the other days of the period, or key
the saint-Mary substitution on the n. 23 window (7–12 January) rather than on
the numeric rank.
