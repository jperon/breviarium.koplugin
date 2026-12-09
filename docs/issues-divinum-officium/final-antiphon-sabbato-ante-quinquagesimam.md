# Final Marian antiphon: Advent versicle on the Saturday before Quinquagesima

Version: Rubrics 1960 - 1960. Hour: Completorium.

Observed (2285-01-31; same class on 1913-02-01 and 2972-02-01): final
antiphon is *Alma Redemptoris Mater*, but followed by the Advent versicle
`Ángelus Dómini nuntiávit Maríæ` / `Grátiam tuam...` and the lowercase
`porta` (Psalterium/Mariaant `[Advent]`). Expected from first Vespers of the
Nativity until the Purification: `Post partum, Virgo, invioláta
permansísti` / `Deus, qui salútis ætérnæ...` and the `[Nativiti]` text.

Rubric: Codex Rubricarum 1960 n. 181 requires the final antiphon *cum suo
versu ac oratione*; the Breviary Ordinary gives `Angelus Domini` /
`Gratiam tuam` in Advent only, and `Post partum` / `Deus qui salutis` from
the Nativity to the Purification. DO encodes this itself in
`web/www/horas/Latin/Psalterium/Common/Prayers.txt:467-470`. The Saturday
office ends after None (n. 27) and the Sunday office begins at first
Vespers on Saturday (n. 13), so this Saturday Compline is still in the
Septuagesima season.

Cause: `web/cgi-bin/DivinumOfficium/SetupString.pl:192-197`,
`get_tempus_id()`: `/^Quadp(\d)/ && ($1 < 3 || $dayofweek < 3)` is false
for `Quadp3` on a Saturday (`dayofweek=6`), so `/^Quad/ ? 'Passionis'`
wins. The conditional at `Prayers.txt:469`
`(sed tempore Nativitatis aut ... aut tempore Septuagesimæ dicitur)` is
then false and the default `[Advent]` section is kept. The same `Quadp3`
with `dayofweek` 0-2 (or month 2, day 1) correctly yields
`Septuagesimæ post partum` and the `[Nativiti]` versicle.

Fix: return `Septuagesimæ post partum` / `Septuagesimæ` for every `Quadp3`
(e.g. add `$vesp_or_comp` to the test at line 192), instead of falling
through to `Passionis`.
