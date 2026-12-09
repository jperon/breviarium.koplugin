# 1960: concurrence compares numeric rank instead of class

Version: `Rubrics 1960 - 1960`.

Observed (2391-05-01 and 1940-05-01, Vespers — Easter 24 March, Ascension
2 May): DO says first Vespers of the Ascension with no commemoration; the
port says second Vespers of S. Joseph Artisan (I class) with a commemoration
of the Ascension (I class).

Rubric: Codex Rubricarum 1960 n. 105 — *"quando vero dies liturgici, quorum
Vesperae concurrunt, sunt eiusdem classis, dicuntur integrae secundae
Vesperae de Officio currenti et fit commemoratio sequentis, iuxta rubricas"*;
Tabella concurrentiae (p. 704), "Festum I classis" × "cum festo I classis" =
1, "Vesperae de Off. curr., comm. seq.". Both days are I class (n. 91, nn. 3
and 11), so the current day keeps its second Vespers.

Cause: `web/cgi-bin/horas/horascommon.pl:1373`, `} elsif ($crank > $rank) {`
("tomorrow is outranking today"): `concurrence()` compares DO's numeric
ranks, not liturgical classes. Live trace on a copy of `origin/<reference-branch>`,
`command=prayVespera date1=5-1-2391`: today `Sancti/05-01r.txt` rank 6,
tomorrow `Tempora/Pasc5-4.txt` rank 7 → case 6, Vespers handed to tomorrow.
The rank-7 gate at `specials/orationes.pl:259` additionally suppresses the
commemoration in DO (issue 02) — a separate error.

## Autres manifestations de la même cause (nn. 104-105)

Le port corrige chez l'appelant de `decideACapitulo()` toute fête de
I classe : elle garde toujours ses secondes Vêpres, la classe I n'ayant pas
de supérieure (n. 104) et la classe égale donnant les secondes Vêpres
intégrales du jour courant (n. 105). DO, lui, cède les Vêpres au lendemain
dans trois autres configurations, où les rangs numériques ou la branche
« fête du Seigneur » de `concurrence()` l'emportent à tort :

- fête de I classe un samedi, veille d'un dimanche de I classe (rangs DO 6
  contre 6.9) : S. Joseph 2011-03-19, 2022-03-19, 2039-03-19, 2044-03-19,
  2072-03-19, 4292-03-19 ; Annonciation 2000-03-25, 2017-03-25, 2028-03-25,
  2079-03-25. Attendu : secondes Vêpres de la fête et commémoraison du
  dimanche (n. 109 a) ;
- Épiphanie (I cl., rang DO 6.5) un samedi, veille de la Sainte Famille
  (II cl., fête du Seigneur, rang DO 5) : 1940-01-06, 1968-01-06,
  1996-01-06, 2001-01-06, 2007-01-06, 2024-01-06, 2029-01-06, 2035-01-06,
  2052-01-06, 2057-01-06, 2210-01-06. Attendu : secondes Vêpres de
  l'Épiphanie, sans commémoraison (nn. 104, 111 a, 112 a) ;
- deux fêtes de I classe consécutives : Précieux Sang 2038-07-01 et
  3784-07-01 (veille du Sacré-Cœur, rang DO 6 contre 6, branche « Festum
  Domini ») ; fête de I classe la veille de l'Ascension (rang DO 7), par
  exemple une dédicace d'église les 1964-05-06 et 2043-05-06 (en plus des
  1er mai déjà traités ci-dessus). Attendu : secondes Vêpres du jour.

La commémoraison du suivant n'est retenue que si elle est privilégiée
(nn. 108-109) : au 2011-03-19 le dimanche est commémoré (la férie courante
ne l'est pas) ; au 2024-01-06 la Sainte Famille, II classe, ne l'est pas
(Ordo 2024 : « no commemoration added »). Aux Complies, le n. 167 h donne
« de dominica » pour l'office festif : au 2011-03-19 DO garde la psalmodie
du samedi (Ps. 87 et 102) alors que le port donne celle du dimanche (Ps. 4,
90 et 133) ; à l'Épiphanie, seule la rubrique d'en-tête change.

Règle `erreurs_do.moon` : `03-concurrence-same-class-rank-number`, généralisée
par des prédicats calculés (Pâques + 38, Pâques + 68, samedi veille de
dimanche, 03-19/03-25, 01-06, 07-01) et des signatures textuelles lues du bon
côté de l'écart. L'office entier de l'heure étant remplacé, `classify_day`
classe d'un bloc les Vêpres et, le cas échéant, les Complies, après
vérification des marqueurs des deux offices. Le port, lui, est conforme ; ne
pas l'adapter à DO.
