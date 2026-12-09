# 1960: transfer table keeps an ordinary commemoration on a I-class day

Version: `Rubrics 1960 - 1960`. Hour: Laudes.

## Observed

With Easter on 25 April (e.g. 3784, 2038, 1943), the reference renders at
Laudes:

| date | rendered | rubrically |
|---|---|---|
| 05-03 | `Commemoratio ad Laudes tantum: Ss. Alexandri I Papæ, Eventii et Theoduli Mm. ac Juvenalis Ep. et Conf.` | nothing |
| 06-25 | `Commemoratio ad Laudes tantum: S. Gulielmi Abbatis` | nothing |

With Easter on 28 March (e.g. 2027, 2032), the same defect appears on 04-05:
`Commemoratio ad Laudes tantum: S. Vincentii Ferrerii Confessoris` where
nothing is due. With Easter on 27 March (2016, 2157), it appears on 04-04:
`Commemoratio ad Laudes tantum: S. Isidori Episcopi Confessoris et Ecclesiæ
Doctoris`, likewise where nothing is due.

## Rubric

On 05-01 S. Ioseph Opificis (I class, rank 6) is impeded by the Easter octave
and transferred to 05-03 (n. 96); on 06-24 the Nativity of S. Ioannes
Baptista (I class, rank 6) is impeded by Corpus Christi and transferred to
06-25. When Easter falls on 28 March, the Annunciation (25 March, Holy Week)
is transferred « post Pascha » to the Monday after the *dominica in albis*,
i.e. 04-05, as if to its own see (n. 96 a). Transferred feasts keep their
grade (n. 99). The proper saints of the arrival days are III class (rank 1.1,
3 and 3), hence *ordinary* commemorations
(nn. 107, 109). On a I-class day only one *privileged* commemoration is
admitted (n. 111 a); a surplus one is omitted (n. 114). N. 94 does not rescue
it: a fixed-day commemoration is made on its own day or omitted "iuxta
rubricas". The six other configurations where the table omits the `~` are
rubrically right (e.g. `06-25=06-24` in `Transfer/417.txt`).

## Cause

`web/cgi-bin/admin/createTransferTables.pl:308-317` appends `~$kalFile` without
a rank test (traced with emptied tables: `05-03=05-01r~05-03r`,
`06-25=06-24~06-25`; for Easter 328, `04-05=03-25~04-05`).
`Transfer/425.txt:4,28` carry the first two 1960 lines;
`Transfer/328.txt:13` carries `04-05=03-25~04-05;;1960`, and
`Transfer/327.txt:6` carries `04-04=03-25~04-04;;1960`. A live trace at
Laudes on 4-4-2016 shows `transferedC=Sancti/04-04 srank2=6` and
`comrank=3 comrank0=S. Isidori ...`, rendered `ad Laudes tantum`.
`web/cgi-bin/horas/horascommon.pl:549-561` then renders the first `~` entry as
`ad Laudes tantum` for rank < 6 (live trace: winning feast `srank=6`,
commemorated `comrank=1.1` and `comrank=3`).

## Proposed fix

Do not append `~$kalFile` when the transferred feast is I class (rank >= 6)
and the impeded saint is below I class; correct the two 1960 lines of
`Transfer/425.txt`, the 1960 line of `Transfer/328.txt` and the one of
`Transfer/327.txt` accordingly.
Rendering the reference from a copy where `~04-05` is removed reproduces the
computed office exactly.
