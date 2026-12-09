# 1960: vigil of S. Laurence lost on Saturday 9 August

Version: `Rubrics 1960 - 1960`. Witness: 2008-08-09 (Saturday), Matins,
Lauds and the day Hours (Vespers are the first Vespers of the Sunday and
agree on both sides).

## Observed

DO renders saint Mary on Saturday (`Sanctæ Mariæ Sabbato ~ IV. classis`) with
the commemoration `S. Romani Martyris`; the vigil of S. Laurence does not
appear. The port renders the vigil of S. Laurence (III class) and keeps the
commemoration of S. Roman (commit `3a4c5e0`).

## Expected

Codex Rubricarum 1960:

- n. 32: *Vigilia III classis est vigilia S. Laurentii. Haec vigilia
  praefertur diebus liturgicis IV classis; et, si impeditur, commemoratur,
  iuxta rubricas.*
- n. 33: *Vigilia II aut III classis penitus omittitur, si occurrat in
  dominica quavis, aut in festo I classis, vel si festum cui praemittitur in
  alium diem transferri aut ad commemorationem reduci contingat.*

The vigil is III class and none of the n. 33 exceptions applies; n. 78 only
substitutes saint Mary on a IV-class feria, not on this vigil.

## Cause

`web/www/Tabulae/Transfer/e.txt:21` carries `08-09=08-09cc;;1960`: the day's
proper office (`Sancti/08-09t`, the vigil) is replaced by `Sancti/08-09cc`
(S. Roman, `;;Simplex;;1.1;;`), which then falls under the saint-Mary
substitution of `horascommon.pl:423`.

## Proposed fix

Drop the 1960 tag on that Transfer line (or restrict it to promoting
`08-09cc` as a commemoration while keeping `08-09t` as the day's office).
