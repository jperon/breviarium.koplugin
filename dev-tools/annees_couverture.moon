-- -*- moonscript -*-
-- Choix des années d'une vérification exhaustive de l'Office romain (1960).
--
-- Calendrier grégorien : Pâques (Meeus/Butcher), bissextilité, lettre(s)
-- dominicale(s), épacte lilienne. Pour chaque configuration (date de Pâques ×
-- bissextilité), on retient l'année la plus proche de 2026 (égalité : la plus
-- tardive), puis on classe par score de risque. --epactae ajoute les années qui
-- complètent la couverture des 30 épactes ; --fast ne garde que cinq années.
--
-- Port MoonScript de dev-tools/annees_couverture.py ; mêmes options, même sortie.

import floor, abs from math
import concat, sort from table

CIBLE = 2026
LETTRES = "ABCDEFG"
RAPIDE = {1994, 2972, 2391, 2032, 2011}
DATES_PAQUES = [{3, j} for j=22,31]
for t in *[{4, j} for j=1,25]
    DATES_PAQUES[#DATES_PAQUES + 1] = t

-- ---------------------------------------------------------------------------
-- Dates (algorithme civil <-> ordinal, calendrier grégorien proleptique)
-- ---------------------------------------------------------------------------

days_from_civil = (y, m, d) ->
    y -= 1 if m <= 2
    era = floor y / 400
    yoe = y - era * 400
    mp = m + (if m > 2 then -3 else 9)
    doy = floor((153 * mp + 2) / 5) + d - 1
    doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    era * 146097 + doe - 719468

civil_from_days = (z) ->
    z += 719468
    era = floor z / 146097
    doe = z - era * 146097
    a1 = floor doe / 1460
    a2 = floor doe / 36524
    a3 = floor doe / 146096
    yoe = floor((doe - a1 + a2 - a3) / 365)
    y = yoe + era * 400
    doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
    mp = floor((5 * doy + 2) / 153)
    d = doy - floor((153 * mp + 2) / 5) + 1
    m = mp + (if mp < 10 then 3 else -9)
    y += 1 if m <= 2
    y, m, d

Date = (y, m, d) ->
    {year: y, month: m, day: d, n: days_from_civil y, m, d}

add_days = (dt, n) ->
    y, m, d = civil_from_days dt.n + n
    Date y, m, d

between = (x, lo, hi) -> lo.n <= x.n and x.n <= hi.n

dow0 = (dt) -> (dt.n + 4) % 7  -- 0 = dimanche, comme dans le port

iso = (dt) -> string.format "%04d-%02d-%02d", dt.year, dt.month, dt.day

bissextile = (annee) ->
    annee % 4 == 0 and (annee % 100 ~= 0 or annee % 400 == 0)

paques = (annee) ->
    a = annee % 19
    b = floor annee / 100
    c = annee % 100
    d = floor b / 4
    e = b % 4
    f = floor((b + 8) / 25)
    g = floor((b - f + 1) / 3)
    h = (19 * a + b - d - g + 15) % 30
    i = floor c / 4
    k = c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = floor((a + 11 * h + 22 * l) / 451)
    total = h + l - 7 * m + 114
    floor(total / 31), total % 31 + 1

lettres_dominicales = (annee) ->
    premiere = (7 - dow0(Date(annee, 1, 1))) % 7
    first = LETTRES\sub(premiere + 1, premiere + 1)
    unless bissextile annee
        return first
    second = LETTRES\sub(((premiere - 1) % 7) + 1, ((premiere - 1) % 7) + 1)
    first .. second

nombre_dor = (annee) -> annee % 19 + 1

epacte = (annee) ->
    julienne = (11 * (annee % 19) + 8) % 30
    lunaire = floor((8 * floor(annee / 100) + 13) / 25) - 5
    solaire = floor(annee / 100) - floor(floor(annee / 100) / 4) - 12
    valeur = (julienne + 23 + lunaire - solaire) % 30
    if valeur == 25 and nombre_dor(annee) > 11
        return 24
    valeur

dimanches_apres_epiphanie = (annee, p) ->
    septuagesime = add_days p, -63
    jour = Date annee, 1, 7
    compte = 0
    while jour.n < septuagesime.n
        compte += 1 if dow0(jour) == 0
        jour = add_days jour, 1
    compte

dimanches_apres_pentecote = (annee, p) ->
    pentecote = add_days p, 49
    avent = Date annee, 12, 3
    while dow0(avent) ~= 0
        avent = add_days avent, -1
    jour = add_days pentecote, 1
    compte = 0
    while jour.n < avent.n
        compte += 1 if dow0(jour) == 0
        jour = add_days jour, 1
    compte

-- ---------------------------------------------------------------------------
-- Score de risque
-- ---------------------------------------------------------------------------

score_et_etiquettes = (annee) ->
    mois_p, jour_p = paques annee
    p = Date annee, mois_p, jour_p
    score = 0
    etiquettes = {}

    ajouter = (points, ...) ->
        score += points
        for libelle in *{...}
            etiquettes[#etiquettes + 1] = libelle

    paques_fmt = string.format "%02d-%02d", mois_p, jour_p
    if mois_p == 3 and jour_p == 22
        ajouter 5, "Pâques 03-22"
    elseif mois_p == 4 and jour_p == 25
        ajouter 5, "Pâques 04-25"
    elseif (mois_p == 3 and (jour_p == 23 or jour_p == 24)) or (mois_p == 4 and jour_p == 24)
        ajouter 3, "Pâques #{paques_fmt}"

    annonciation = Date annee, 3, 25
    if between(annonciation, add_days(p, -7), add_days(p, 7))
        if annonciation.n < p.n
            ajouter 5, "Annonciation Semaine sainte"
        else
            ajouter 5, "Annonciation octave Pâques"

    joseph = Date annee, 3, 19
    joseph_dimanche = dow0(joseph) == 0
    joseph_semaine_sainte = between(joseph, add_days(p, -7), add_days(p, -1))
    if joseph_dimanche or joseph_semaine_sainte
        libelles = {}
        libelles[#libelles + 1] = "S. Joseph dimanche" if joseph_dimanche
        libelles[#libelles + 1] = "S. Joseph Semaine sainte" if joseph_semaine_sainte
        score += 4
        for libelle in *libelles
            etiquettes[#etiquettes + 1] = libelle

    ajouter 3, "Immaculée dimanche" if dow0(Date(annee, 12, 8)) == 0

    for t in *{{6, 24, "24 juin dimanche"}, {6, 29, "29 juin dimanche"},
               {8, 15, "15 août dimanche"}, {11, 1, "1 nov. dimanche"}}
        ajouter 2, t[3] if dow0(Date(annee, t[1], t[2])) == 0

    ajouter 2, "2 février dimanche" if dow0(Date(annee, 2, 2)) == 0
    if bissextile annee
        if dow0(Date(annee, 2, 24)) == 0
            ajouter 2, "24 février dimanche (S. Matthias)"
        else
            ajouter 1, "année bissextile"

    if dow0(Date(annee, 12, 25)) == 0
        ajouter 2, "Noël dimanche"
    elseif dow0(Date(annee, 12, 24)) == 0
        ajouter 1, "Noël samedi"
    elseif dow0(Date(annee, 12, 26)) == 0
        ajouter 1, "Noël lundi"

    for t in *{{6, 24, "24 juin octave Pentecôte"}, {6, 29, "29 juin octave Pentecôte"}}
        fete = Date annee, t[1], t[2]
        ajouter 2, t[3] if between(fete, add_days(p, 49), add_days(p, 55))

    n_epiphanie = dimanches_apres_epiphanie annee, p
    if n_epiphanie == 1 or n_epiphanie == 6
        ajouter 2, "dim. après Épiphanie = #{n_epiphanie}"
    n_pentecote = dimanches_apres_pentecote annee, p
    if n_pentecote == 23 or n_pentecote == 28
        ajouter 2, "dim. après Pentecôte = #{n_pentecote}"

    score, etiquettes

-- ---------------------------------------------------------------------------
-- Sélection des années
-- ---------------------------------------------------------------------------

proximite = (annee) -> abs(annee - CIBLE), -annee

-- tri total : distance à 2026, préférence pour le futur, puis ordre d'entrée
-- (table.sort n'étant pas stable, on explicite le dernier critère).
sort_proximite = (list) ->
    for i, t in ipairs list
        t.idx = i
    sort list, (a, b) ->
        da, na = proximite a.year
        db, nb = proximite b.year
        return true if da < db
        return false if da > db
        return true if na < nb
        return false if na > nb
        a.idx < b.idx

minimum_proximite = (list) ->
    copy = [{year: y, idx: i} for i, y in ipairs list]
    sort_proximite copy
    copy[1].year

selectionner = (debut, fin, avec_epactes=false) ->
    donnees = {}
    ordre = {}
    configurations = {}
    for annee = debut, fin
        mois, jour = paques annee
        donnees[annee] = {
            paques: {mois, jour},
            bissextile: bissextile(annee),
            lettres: lettres_dominicales(annee),
            epacte: epacte(annee),
        }
        ordre[#ordre + 1] = annee
        cle = "#{mois}-#{jour}-#{donnees[annee].bissextile and 1 or 0}"
        configurations[cle] or= {}
        configurations[cle][#configurations[cle] + 1] = annee

    selection = {}
    selection_ordre = {}
    introuvables = {}
    for t in *DATES_PAQUES
        for leap in *{false, true}
            cle = "#{t[1]}-#{t[2]}-#{leap and 1 or 0}"
            candidats = configurations[cle]
            if candidats and #candidats > 0
                annee = minimum_proximite candidats
                selection[annee] = "configuration"
                selection_ordre[#selection_ordre + 1] = annee
            else
                introuvables[#introuvables + 1] = {t[1], t[2], leap}

    manquantes = {}
    n_manquantes = 0
    if avec_epactes
        couvertes = {}
        for annee in *selection_ordre
            couvertes[donnees[annee].epacte] = true
        for e = 0, 29
            unless couvertes[e]
                manquantes[e] = true
                n_manquantes += 1
        while n_manquantes > 0
            candidats = {}
            for annee in *ordre
                if not selection[annee] and manquantes[donnees[annee].epacte]
                    candidats[#candidats + 1] = annee
            break if #candidats == 0
            annee = minimum_proximite candidats
            selection[annee] = "épacte"
            selection_ordre[#selection_ordre + 1] = annee
            manquantes[donnees[annee].epacte] = nil
            n_manquantes -= 1

    donnees, selection, selection_ordre, introuvables, manquantes

classer = (donnees, selection, selection_ordre) ->
    lignes = {}
    for i, annee in ipairs selection_ordre
        motif = selection[annee]
        score, etiquettes = score_et_etiquettes annee
        etiquettes[#etiquettes + 1] = "épacte" if motif == "épacte"
        d = donnees[annee]
        lignes[#lignes + 1] = {
            annee: annee,
            paques: string.format("%02d-%02d", d.paques[1], d.paques[2]),
            bissextile: d.bissextile and "oui" or "non",
            lettres: d.lettres,
            epacte: d.epacte,
            score: score,
            etiquettes: concat(etiquettes, ", "),
            idx: i,
        }
    sort lignes, (a, b) ->
        return true if a.score > b.score
        return false if a.score < b.score
        da, na = proximite a.annee
        db, nb = proximite b.annee
        return true if da < db
        return false if da > db
        return true if na < nb
        return false if na > nb
        a.idx < b.idx
    for i, ligne in ipairs lignes
        ligne.rang = i
    lignes

-- ---------------------------------------------------------------------------
-- Sortie et contrôles
-- ---------------------------------------------------------------------------

COLONNES = {"rang", "année", "Pâques", "bissextile", "lettre(s)", "épacte", "score", "étiquettes"}
CLES = {"rang", "annee", "paques", "bissextile", "lettres", "epacte", "score", "etiquettes"}

imprimer = (lignes, format_sortie, nb) ->
    if nb ~= nil
        tronque = {}
        for i = 1, math.min(nb, #lignes)
            tronque[i] = lignes[i]
        lignes = tronque
    if format_sortie == "tsv"
        print concat COLONNES, "\t"
        for ligne in *lignes
            print concat [tostring(ligne[k]) for k in *CLES], "\t"
    else
        print "| #{concat COLONNES, ' | '} |"
        print "|#{concat ['---' for _ in *COLONNES], '|'}|"
        for ligne in *lignes
            print "| #{concat [tostring(ligne[k]) for k in *CLES], ' | '} |"

py_bool = (v) -> v and "True" or "False"

set_repr = (selection) ->
    vus = {}
    mots = {}
    for _, motif in pairs selection
        unless vus[motif]
            vus[motif] = true
            mots[#mots + 1] = "'#{motif}'"
    table.sort mots
    "{#{concat mots, ', '}}"

auto_test = ->
    controles = {
        {"Pâques 2026", string.format("%02d-%02d", paques(2026)), "04-05"},
        {"Pâques 2027", string.format("%02d-%02d", paques(2027)), "03-28"},
        {"Pâques 2038", string.format("%02d-%02d", paques(2038)), "04-25"},
        {"Pâques 2285", string.format("%02d-%02d", paques(2285)), "03-22"},
        {"lettre 2026", lettres_dominicales(2026), "D"},
        {"lettres 2028", lettres_dominicales(2028), "BA"},
    }
    donnees, selection, selection_ordre = selectionner 1900, 4400
    _, _, selection_epactes = selectionner 1900, 4400, true
    controles[#controles + 1] = {"années de configuration", #selection_ordre, #DATES_PAQUES * 2}
    controles[#controles + 1] = {"motifs par défaut", set_repr(selection), "{'configuration'}"}
    controles[#controles + 1] = {"années --epactae", #selection_epactes, #DATES_PAQUES * 2 + 9}
    couvertes = {}
    for a in *selection_epactes
        couvertes[donnees[a].epacte] = true
    n_couvertes = 0
    for _ in pairs couvertes
        n_couvertes += 1
    controles[#controles + 1] = {"épactes couvertes --epactae", n_couvertes, 30}
    presents = true
    for a in *RAPIDE
        presents = false unless selection[a]
    controles[#controles + 1] = {"rapide dans la sélection", py_bool(presents), "True"}

    reussis = 0
    for t in *controles
        nom, obtenu, attendu = unpack t
        ok = tostring(obtenu) == tostring(attendu)
        reussis += 1 if ok
        detail = if ok then "OK" else "ÉCHEC (attendu #{attendu})"
        print "#{nom} = #{obtenu} : #{detail}"
    print "#{reussis}/#{#controles} contrôles passés"
    return if reussis == #controles then 0 else 1

die = (msg) ->
    io.stderr\write "annees_couverture: #{msg}\n"
    os.exit 2

parse_args = ->
    args = {de: 1900, a: 4400, format: "tsv", nb: nil,
            epactae: false, fast: false, auto_test: false}
    i = 1
    while i <= #arg
        opt = arg[i]
        switch opt
            when "--de"
                i += 1
                args.de = tonumber arg[i] or die "valeur entière attendue après --de"
            when "--a"
                i += 1
                args.a = tonumber arg[i] or die "valeur entière attendue après --a"
            when "--format"
                i += 1
                args.format = arg[i] or die "valeur attendue après --format"
                unless args.format == "tsv" or args.format == "md"
                    die "format inconnu : #{args.format} (tsv ou md)"
            when "--nb"
                i += 1
                args.nb = tonumber arg[i] or die "valeur entière attendue après --nb"
            when "--epactae"
                args.epactae = true
            when "--fast"
                args.fast = true
            when "--auto-test"
                args.auto_test = true
            when "--help"
                io.write "Choix des années de vérification (voir l'en-tête du .moon).\n"
                io.write "Options : --de N --a N --format tsv|md --nb N --epactae --fast --auto-test\n"
                os.exit 0
            else
                m = opt\match "^%-%-de=(.+)$"
                if m
                    args.de = tonumber m or die "valeur entière attendue après --de="
                else
                    m = opt\match "^%-%-a=(.+)$"
                    if m
                        args.a = tonumber m or die "valeur entière attendue après --a="
                    else
                        m = opt\match "^%-%-format=(.+)$"
                        if m
                            args.format = m
                            unless args.format == "tsv" or args.format == "md"
                                die "format inconnu : #{m} (tsv ou md)"
                        else
                            m = opt\match "^%-%-nb=(.+)$"
                            if m
                                args.nb = tonumber m or die "valeur entière attendue après --nb="
                            else
                                die "option inconnue : #{opt}"
        i += 1
    args

main = ->
    args = parse_args!
    return auto_test! if args.auto_test
    die "--de doit être inférieur ou égal à --a" if args.de > args.a
    die "--nb doit être positif ou nul" if args.nb ~= nil and args.nb < 0

    donnees, selection, selection_ordre, introuvables, manquantes = selectionner args.de, args.a, args.epactae
    for t in *introuvables
        io.stderr\write "Configuration introuvable : Pâques #{string.format('%02d-%02d', t[1], t[2])}, année #{t[3] and 'bissextile' or 'commune'}\n"
    if next manquantes
        e = {}
        for k in pairs manquantes
            e[#e + 1] = k
        table.sort e
        io.stderr\write "Épactes non couvertes : #{concat [tostring(k) for k in *e], ', '}\n"

    lignes = classer donnees, selection, selection_ordre
    if args.fast
        par_annee = {}
        for ligne in *lignes
            par_annee[ligne.annee] = ligne
        rapide = {}
        for annee in *RAPIDE
            unless par_annee[annee]
                die "année rapide #{annee} absente de la fenêtre #{args.de}–#{args.a}"
            rapide[#rapide + 1] = par_annee[annee]
        lignes = rapide
    imprimer lignes, args.format, args.nb
    0

main!
