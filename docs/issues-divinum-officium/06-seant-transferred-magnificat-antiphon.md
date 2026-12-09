# 1960: proper Magnificat antiphon carried over by a `seant` line

Version: `Rubrics 1960 - 1960`. Hour: Vespera. Reproduce:
`command=prayVespera date1=2-25-2011` (also 2011/2095 table 424; 2004/2093
table 412).

## Observed

| date | office | DO antiphon | rubrical antiphon |
|---|---|---|---|
| 2011-02-25 | Friday after Septuagesima | *Non licet mihi, quod volo, facere?* (`Quadp1-4`, Thursday) | *Depósuit Dóminus poténtes de sede…* |
| 2004-02-13 | Friday after Septuagesima | *Hi novíssimi una hora fecérunt…* (`Quadp1-1`, Monday) | *Depósuit Dóminus poténtes de sede…* |
| 2004-02-19 | Thursday after Sexagesima | *Vobis datum est nosse mystérium regni Dei…* (`Quadp2-0`, Sexagesima) | *Fecit Deus poténtiam in brácchio suo…* |
| 2004-02-20 | Friday after Sexagesima | same `Quadp2-0` antiphon | *Depósuit Dóminus poténtes de sede…* |

The proper antiphon of another day of the season is given to a ferial Vespers
which has none of its own. In 2011 the source day (Thursday 24 February) is
displaced by S. Matthias, II class (Codex n. 91); in 2004 the source of
13 February is Monday 9 February, displaced by S. Cyrillus of Alexandria,
III class, and the source of 19/20 February is Sexagesima Sunday itself.

## Rubric

Codex n. 192: « Antiphonae propriæ certis Horis assignatæ, si dici nequeunt,
non transferuntur, sed omittuntur. » By n. 171 b a ferial Vespers takes its
antiphons from the Psalter of the current weekday, except for what is assigned
as proper; n. 26 adds that an impeded IV-class feria is never commemorated.
The Psalter antiphon is therefore due on all four dates.

## Cause

`getantvers()` → `getseant()` (`specials.pl:601-610`) falls back to
`[Ant 3]` of the `Tempora/Quadp…` file named by a `seantMM-JJ` entry when the
winner is a `Quadp[12]` feria with no proper antiphon. Instrumented trace:

- 2011-02-25: `winner=Tempora/Quadp1-5.txt`, `key=seant02-25`,
  `d=Quadp1-4` — `Stransfer/424.txt` has
  `seant02-25=Quadp1-4;;1570 1888 1906 1960 DA Newcal`.
- 2004-02-13: `winner=Tempora/Quadp1-5.txt`, `key=seant02-13`,
  `d=Quadp1-1` — `Stransfer/412.txt` has `seant02-13=Quadp1-1;;1960`.
- 2004-02-19/20: winners `Quadp2-4` / `Quadp2-5`, keys
  `seant02-19` / `seant02-20`, `d=Quadp2-0` — same file has
  `seant02-19=Quadp2-0;;1960 Newcal` and
  `seant02-20=Quadp2-0;;1960 Newcal`.

2004 is bissextile: `Directorium.pm:141-161` loads both `Stransfer/411.txt`
(Easter 11 April) and `412.txt` (Easter + 1, January/February); the three
`seant` entries are in **412**, not 411. Removing those tags from an
instrumented copy makes DO print the Psalter antiphon on all three dates.

## Proposed fix

Drop the `1960` tag from these four `seant` lines (or drop the lines for the
1960 rubrics). More generally, no `seant` entry may carry a displaced day's
proper antiphon over to another day under n. 192.
