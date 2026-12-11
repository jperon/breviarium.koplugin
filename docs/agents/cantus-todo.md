# TODO cum cantu : défauts restants

Référence : campagne du 2026-12-11 (36 dates, `campagne_cantus.moon`) :
6 442 pièces notées sur 6 813, 334 en texte, 37 absentes, 1 292 psaumes
psalmodiés sur 1 314 (22 en texte). Mettre à jour après chaque campagne ;
retirer une ligne quand elle est réglée (le détail va dans cantus.md).

## En cours
- [ ] Invitatoires : 111 lignes encore en texte (195 avant le 2026-12-11, fusion invit-ton) : 12-24 aucun ton de mode 8 en base ; 01-10 et 07-10 page de ton absente ; 01-24, 06-04, 08-15 ambigus sans amorce ; 03-14, 03-21 indications contradictoires. Voir invitatorium.md.

## À traiter
- Versicules de Complies en texte (194) : PAS un défaut. LU 1961 p. 273-275
  imprime sans notes Dómine exáudi, l’oraison et les versets de l’antienne
  mariale ; les gardes de cantus_support.moon sont voulues (essai rejeté
  le 2026-12-11).
- [ ] Pièces absentes de la base (classement : gabc/docs/manques-campagne.md) : hymnes 4 → 1 (Auctor beate) après la doxologie ; Ave Regina réglée (coupure au premier « _ ») ; Cum transiret, DO réduit à l incipit ; 5 sans chant dans les sources ; 11 dont le texte diffère réellement, non forcés.
- [ ] Psaumes/cantiques sans ton : 22 (19 par antienne absente de la base
  exportée, 15 antiennes ; 3 par antienne sans mode : 8274, 7735, 7734).
  Détail, sources et mesures dans cantus.md.
- [ ] Grands répons en texte : 18 lignes (9 textes sans chant exact ; 9 où
  seule une formule commune s'appariait, garde ajoutée ; classement et
  corrections de données dans cantus.md) ; répons bref « Christe Fili »
  (variante Sandhofen #10045) : 1. Coquilles #15298 (uiscerribus) et #14259
  (simiilitudinem) corrigées à l'import : aucun grand répons de la campagne
  ne change ; les 9 restants sont de vraies variantes de texte.
- [ ] Capitules en texte : 10 (repli voulu). Formule B du LU p. 123 (fin
  monosyllabique ou hébraïque), interrogation finale et dernière pause
  principale implémentées le 2026-12-11 : 8 des 18 anciens cas sont notés.
  Les 10 restants n'ont qu'une pause principale sur « Fratres: » /
  « Ait enim: », membre de 2-3 syllabes où ni A ni B ne tient ; le LU ne
  donne pas de formule pour un mot latin accentué à cet endroit. Détail
  dans cantus.md.
- [ ] Trier les drapeaux : 587 sans page LU, 222 similarité < 0,9, 7 versions
  non Solesmes 1961.
- [ ] Prime : verset du répons bref aux fêtes de la B.M.V.
- [ ] 8 choix de version qui ne sont pas LU.
- [ ] sile-gabc (hors breviarium) :
  - [ ] adaptateur `load_image` (lettrine image) ;
  - renderer=sile ne dessine pas le débord gauche d'une lettrine image
    (limite de SILE, documentée dans le README) ;
  - l'image de lettrine de jperon a un fond où traînent des pixels d'alpha
    1 à 2 : avec initialthreshold=1, ils comptent comme de l'encre et la 3e
    ligne ne rentre plus ; il faut un seuil d'environ 16 ou plus.
- [ ] Kobo : déployer l'état courant.
- [ ] spec/unit/breviarium_spec.lua.sha256 périmé (antérieur, sans effet).
