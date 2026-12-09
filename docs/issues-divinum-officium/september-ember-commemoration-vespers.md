# September Ember feria commemoration missing at Vespers (Rubrics 1960)

**Draft only — not posted (needs jperon's approval).**

## Observed

Version `Rubrics 1960 - 1960`, 2035-09-21 (Friday, S. Matthæi Apostoli et
Evangelistæ, II classis), Vespers: no commemoration of *Feria Sexta Quattuor
Temporum Septembris*. Lauds of the same day does have it; the HTML header says
`Commemoratio ad Laudes tantum: Feria Sexta Quattuor Temporum Septembris`.

Same error on the other two Ember feriae: 4292-09-21 (Wednesday of the
third week of September, also S. Matthæi, II classis), Vespers: no
commemoration of *Feria Quarta Quattuor Temporum Septembris*; the port has
it. A live `warn()` trace on a detached `origin/<reference-branch>` worktree,
`command=prayVespera date1=9-21-4292`, hits the same drop at
`horascommon.pl:1459-1461` with
`commemo=Tempora/Pent14-3.txt trank0=Feria Quarta Quattuor Temporum
Septembris vespera=3`. The filter is not Friday-specific, so Saturday is
affected as well.

## Expected

The commemoration is also made at Vespers. Codex Rubricarum 1960:

- n. 108: *Commemorationes privilegiatae fiunt in Laudibus et in Vesperis
  necnon in omnibus Missis; commemorationes vero ordinariae fiunt tantum in
  Laudibus...*
- n. 109 d: *Commemorationes privilegiatae, sunt commemorationes: ... d) de
  feriis Quatuor Temporum mensis septembris...*
- n. 239: *Hae feriae praeferuntur festis particularibus II classis; si vero
  impediuntur, commemorari debent.*

The September Ember feria is impeded by S. Matthew (precedence table n. 91:
rank 16 vs rank 18), so its privileged commemoration belongs at both Lauds
and Vespers; n. 111 c allows one commemoration on this II-class day, and this
is the only one. The rule covers all three feriae, not just Friday.

## Cause in the Perl

Live `warn()` trace on a copy of `origin/<reference-branch>` (9918f8d7ed), run through
`EofficiumXhtml.pl` with `command=prayVespera date1=9-21-2035`:

```
TR[hc548] ... trank0=Feria Sexta Quattuor Temporum Septembris
          officename2=Commemoratio ad Laudes tantum: Feria Sexta Quattuor Temporum Septembris
TR[DROP-VESP] commemo=Tempora/Pent18-5.txt trank0=Feria Sexta Quattuor Temporum Septembris vespera=3
```

- `web/cgi-bin/horas/horascommon.pl:548` tags the September Ember commemoration
  `ad Laudes tantum` (`$officename[2] =~ s/:/ ad Laudes tantum:/ if $trank[0]
  =~ /Quattuor.*Sept/`).
- `web/cgi-bin/horas/horascommon.pl:1459-1461` drops it from `@commemoentries`
  at second Vespers: `if ($commemo =~ /tempora/i && (... || $trank[0] =~
  /Rogatio|Quattuor.*Sept/i)) { next; # ... Q.T. in Sept., and Vigils have no
  Vespers if superseded }`.

## Proposed fix

At 2nd Vespers do not drop a September Ember feria that was reduced to a
commemoration (remove `Quattuor.*Sept` from the 1459 filter and the 548
`ad Laudes tantum` rewrite for Rubrics 1960). Its `[Ant 3]`/`[Versum 3]` and
`[Oratio]` (the latter reads `(nisi ad vesperam aut rubrica 196)`, which is
true under 1960) already render the commemoration correctly with `ind = 3`.

## Related

No open or closed issue found in `jperon/divinum-officium` searching for
"Ember", "Quattuor Temporum Septembris" or "commemoration vespers".
