# 1960: transferred initia placed in the last slot repeats Lectio 1

Version: `Rubrics 1960 - 1960`.

Observed (2008-01-12, Matutinum, Saturday in the Epiphany octave):
lessons are 1 Cor 1:1-3, 1:4-9, **1:1-3 again**.
Expected: 1 Cor 1:1-3, 1:4-9, **1:10-13** (`Tempora/Epi1-0a`,
`[Lectio3]`). Same on 1913-01-12 (letter f, Stransfer `01-12=Epi1-0a;;1960`).

Rubric: Codex Rubricarum 1960 n. 222 b — *"si agitur de Officio feriae
sine homilia, leguntur tres lectiones de Scriptura occurrenti, prout in
Breviario exhibentur"* (and n. 220 a for the Sunday-shaped office). Three
distinct Scripture lessons are prescribed; repeating the first is not.

Cause: interaction of `Stransfer/f.txt:2` (`01-12=Epi1-0a;;1960`) with
`web/cgi-bin/horas/specmatins.pl:1807` inside `resolveitable()`:
`%w = tferifile(\%w, \%winit, $start, 1, $lang);`
`Tempora/Nat12.txt` already resolves its own L1/L2 to `Epi1-0a` via its
`(rubrica 1960)` sections; the redundant transfer then puts the same
file's **Lectio 1** into slot 3 (line 1796 sets `$start = $lim` for a
single transferred initia after an own one). Live trace (`warn` in a
copy, `EofficiumXhtml.pl command=prayMatutinum date1=1-12-2008`):
`tferifile start=3 i=1 val=Incipit Epístola prima…`, while
`%scriptura{Tempora/Nat12.txt}` itself holds the correct L1/L2/L3.
The day therefore gets L1, L2, L1 instead of L1, L2, L3.

Proposed fix: either drop the redundant 1960 Stransfer entry for 01-12
(the day's own 1960 data already supplies those lessons), or make the
single-initia-at-last slot use the matching lesson (`Lectio$start`)
instead of hardcoding 1.
