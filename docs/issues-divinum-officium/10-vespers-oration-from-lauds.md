# 1960: Vespers collect of a III-class feast taken from the Commune's [Oratio 3]

Version: `Rubrics 1960 - 1960`. Witnesses: 2008-09-16 (Ss. Cornelius and
Cyprian), 2008-09-19 (S. Januarius and companions), 2038-09-16, at Vespers.

## Observed

DO prints the Commune's second-Vespers collect. On 16 September:
`Da, quǽsumus, omnípotens Deus: ut, qui beatórum Mártyrum tuórum Cornélii et
Cypriáni solémnia cólimus…` (the `[Oratio 3]` of `Commune/C3`, with the names
substituted). The port prints the Lauds collect, e.g. `Beatórum Mártyrum
paritérque Pontíficum Cornélii et Cypriáni nos, quǽsumus, Dómine, festa
tueántur` (the `[Oratio]` of `Commune/C3`), and likewise the proper Lauds
collect on 19 September (commit `0376a6d`).

## Expected

Codex Rubricarum 1960 n. 248: *Ad alias Horas, sumitur oratio quae ponitur ad
Laudes; in feriis Quadragesimae et Passionis tamen, ad Vesperas, exstat
oratio propria.* These are III-class feasts, not Lent or Passion ferias, so
the Lauds collect is due at Vespers.

## Cause

`web/cgi-bin/horas/specials/orationes.pl:36`:
`my $ind = $hora eq 'Vespera' ? $vespera : 2;` — for second Vespers
`$ind = 3`. `Sancti/09-16.txt` and `Sancti/09-19.txt` have no `[Oratio]`, and
`Commune/C3a-1` imports `Commune/C3`, whose `[Oratio 3]` is therefore present;
the commune fallback (`orationes.pl:90-96`) takes `$c{"Oratio $ind"}` before
the bare `[Oratio]`.

## Proposed fix

For Rubrics 1960 use the Lauds collect (`Oratio 2`) at Vespers, except for
Lent and Passion ferias: set `$ind = 2` in that case, or ignore a numbered
`Oratio 3` coming from the Commune.
