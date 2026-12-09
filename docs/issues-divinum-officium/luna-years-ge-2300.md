# Martyrology lunar age is wrong for years >= 2300

Version: Rubrics 1960 - 1960. Hour: Prima (Martyrologium header).

## Observed

For every year >= 2300 the "Luna ..." prefix is independent of the Golden
Number. Example, 5 January (announced at Prime on 4 January):

| date | observed | expected |
|---|---|---|
| 2391-01-05 | Luna sexta | Luna vicésima octáva |
| 2972-01-05 | Luna sexta | Luna vicésima octáva |
| 3792-01-05 | Luna sexta | Luna vicésima octáva |

All three years have Gregorian epact 23 (Clavius/Lilius: Julian epact +23,
+ proemptosis, - metemptosis); the Martyrology letter for GN 17/9/12 is
therefore `D`, i.e. moon 28 on 5 January. Years < 2300 are correct.

## Rubric

The 1960 Codex does not print the epact tables: it keeps the Roman
Martyrology as the normative book (Codex n. 126: *"...rubricarum codici
adduntur « Variationes » Breviariis et Missalibus necnon Martyrologio
aptandis"*) and presupposes its reading at Prime (n. 1378: *"dum legitur
Martyrologium, ad Primam"*). Its printed lunar-age tables follow the
Gregorian epact; an age that does not vary with the Golden Number is not
those tables.

## Cause

`web/cgi-bin/horas/specials/specprima.pl`, `_luna_day()` (lines 737-752):
the century dispatch has no branch for `$year >= 2300` and calls
`main::error('Unreachable')`. `main::error()` (`horascommon.pl:15-18`) only
appends to `$error`, it does not die, so execution continues with
`$letters4aurea = ''`; `substr('', $aur_num - 1, 1)` yields `''` and
`index($all_martyrologium_letters, '') + 1` yields 1, i.e. the letter `a`.
Hence the constant moon. Introduced by commit 02862738dc ("code: rewrite
luna", 2026-07-30).

## Proposed fix

Either add the per-century letter tables for 2300+ (2300-2399
`HhuPlCcpFfsMiAamDdq`, 2400-2499 `MiAamDdqGgtNkBbnEer`, ...), or derive
the 19-letter table from the Gregorian epact as in breviarium's
`occurrence.moon` (`_epact_letters4aurea`). Do **not** make
`main::error()` fatal here without also supplying a table.
