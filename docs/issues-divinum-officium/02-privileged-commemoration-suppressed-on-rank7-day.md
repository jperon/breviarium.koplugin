# 1960: privileged commemoration suppressed on a highest-class day

Version: `Rubrics 1960 - 1960`.

Observed (2008-05-01 and 2285-04-30, Vespers): the header announces
`Commemoratio: S. Joseph Opificis`, but no commemoration is rendered.
Expected: second Vespers of the Ascension (I class) with the commemoration
of S. Joseph Artisan (I class, transferred to the next day by n. 96).

Same cause, 4292-06-23 Vespers (Easter 24 April, Corpus Christi on 23 June,
Nativity of S. John the Baptist on its own day, 24 June): the header again
announces `Commemoratio: In Nativitate S. Joannis Baptistæ` and no
commemoration is rendered. Live trace on a detached `origin/<reference-branch>`
worktree, `command=prayVespera date1=6-23-4292`: `horamajor=1 rank=7` — the
same gate. The freshly regenerated reference page still omits it, so this is
not a stale-corpus artefact. This is the same concurrence as the 3784 case
below, with the Nativity in its proper seat rather than transferred.

Same cause, 3784-06-24 Vespers (Easter 25 April, Corpus Christi on 24 June):
the header announces `Commemoratio: In Nativitate S. Joannis Baptistæ`,
but no commemoration is rendered. Today is Corpus Christi (I class, DO rank
7), tomorrow is the transferred Nativity of S. John the Baptist (I class,
DO rank 6); per n. 105 and the Tabella concurrentiae, the current day keeps
its second Vespers and commemorates the next. Live trace on a copy of
`origin/<reference-branch>`, `command=prayVespera date1=6-24-3784`:
`concurrence()`: `rank=7` (Tempora/Pent01-4.txt), `crank=6`
(Sancti/06-24.txt), so the "today outranks tomorrow" branch is correctly
taken; `orationes.pl`: `hora=Vespera horamajor=1 rank=7` — the rank-7 gate
then suppresses the commemoration. The port does render it.

Rubric: Codex Rubricarum 1960 n. 105 — *"quando vero dies liturgici,
quorum Vesperae concurrunt, sunt eiusdem classis, dicuntur integrae
secundae Vesperae de Officio currenti et fit commemoratio sequentis,
iuxta rubricas"*; n. 109 b lists *"de die liturgico I classis"* among the
privileged commemorations; n. 111 a — *"in diebus liturgicis I classis
… nulla admittitur commemoratio, praeter unam privilegiatam"*; n. 99 —
*"Festa translata sunt eiusdem gradus ac in sede propria"*. One privileged
commemoration is therefore admissible, even on this day.

Cause: `web/cgi-bin/horas/specials/orationes.pl:259`,
`if ($horamajor && $rank < 7) {` — the whole SET COMMEMORATIONS block is
skipped for rank 7 (Ascension). Live trace on `command=prayVespera
date1=5-1-2008`: `horamajor=1 rank=7`, `cwinner=Sancti/05-01r.txt`.
For comparison, 2008-03-31 (rank 6, `Pasc0`) does render its I-class
commemoration, so the loss is specific to the rank-7 gate.

Proposed fix: admit one privileged commemoration on rank-7 days too —
e.g. do not skip the block when the commemorated office is itself I class
(`$commemoratio` rank >= 6), keeping the one-commemoration limit of n. 111.
