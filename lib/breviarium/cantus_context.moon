-- Conditions d'usage pour gabc_lookup : module PUR, sans KOReader, sans
-- SQLite, sans gabc.koplugin. Il lit les données de l'office du jour et
-- renvoie un ENSEMBLE de conditions vraies ({dominica = true, ...}) que
-- l'appelant passe à lookup(text, genre, prefs, context). Aucun choix de
-- chant ici : la recherche reste générique dans gabc.koplugin.
--
-- Correspondance des conditions (docs/variantes-texte.md de gabc) :
--   dimanche (dayOfWeek = 0) -> dominica ; jour temporel en semaine
--   (« Feria… », « Sabbato… ») ou sans rang de fête -> feria ;
--   rang DO < 2 (Simplex/IV. classis) -> simplex, 2..4 (Semiduplex/III.
--   classis) -> minor, >= 5 (Duplex/I–II. classis) -> major ;
--   texte « Paschæ », « Resurrectionis », « Ascensionis » -> tempus_paschale ;
--   ligne « Commemoratio: » -> memoria.
-- Les conditions de rang ne s'appliquent qu'aux fêtes propres : un dimanche
-- et une férie gardent leur seule condition de jour, même avec un rang élevé.
--
-- S'y ajoutent les saisons et fêtes propres des hymnes de Complies (Te lucis,
-- In manus tuas), d'après le Liber Usualis 1961 : nativitas (pp. 367-368),
-- epiphania (p. 455), sancta_familia (p. 269), quadragesima (p. 540), passio
-- (p. 577), ascensio (p. 844), pentecoste (p. 862), sacrum_cor (p. 966),
-- christus_rex (p. 1704), transfiguratio (p. 269), septem_dolorum (p. 269),
-- bmv (fêtes de la Vierge, p. 327 et Prime p. 1255) et immaculata (exception
-- d'Avent, p. 327). Les bornes de temps se calculent depuis Pâques
-- (date.getEaster) ; le titre de l'office et les lignes Tempora/Commemoratio
-- servent aux fêtes propres et de repli quand l'année manque.

date = require "breviarium.date"

cantus_context = {}

-- Titres du jour (« Dominica III Adventus ~ I. classis ») et lignes
-- d'information (« Tempora: … », « Commemoratio: … »), tels que le moteur
-- d'office les produit. Un même office porte plusieurs titres : le 2026-11-28
-- est « Sanctæ Mariæ Sabbato » jusqu'à None, puis les I Vêpres et Complies du
-- dimanche I de l'Avent (rendu réel du Perl DO : les deux heures affichent
-- « Dominica I Adventus ~ I. classis »). Tous sont conservés ; `day_name` et
-- `rank_name` restent ceux de la première heure, comme avant.
parse = (office_text) ->
    day_name, rank_name = nil, nil
    titles = {}
    info = {}
    for line in (tostring(office_text or ""))\gmatch "[^\n]+"
        continue if line\match "^%-%-%- .+ %-%-%-$"
        name, r = line\match "^(.+) ~ (.+)$"
        if name and r
            unless day_name
                day_name, rank_name = name, r
            titles[#titles + 1] = line
        label = line\match "^[TSC][^:%s]*:%s+.+$"
        info[#info + 1] = label if label
    { :day_name, :rank_name, :titles, info: table.concat info, "\n" }

-- `rank` est le rang numérique de occurrence.today (ex. 2.1 pour une férie
-- d'Avent, 3 pour S. Anselmi, 6.01 pour le dimanche). Le titre lisible est
-- un repli pour un appelant qui n'a que le texte de l'office.
rankCondition = (rank, rank_name) ->
    n = tonumber rank
    unless n
        return "simplex" if rank_name and (rank_name\match "^IV%.")
        return "minor" if rank_name and (rank_name\match "^III%.")
        return "major" if rank_name and
            ((rank_name\match "^I%.") or (rank_name\match "^II%."))
        return nil
    return "simplex" if n < 2
    return "minor" if n < 5
    "major"

-- Dimanche de Pâques en numéro de jour de l'année, pour les bornes du
-- Carême, de la Passion, de l'Ascension et de la Pentecôte.
easterYdays = (year) ->
    d, m = date.getEaster year
    date.dateToYdays d, m, year

conditions = (opts) ->
    opts or= {}
    dow = opts.dow
    if dow == nil and opts.day and opts.month and opts.year
        dow = date.dayOfWeek tonumber(opts.day), tonumber(opts.month), tonumber(opts.year)

    parsed = opts.parsed or parse opts.office_text
    day_name = opts.day_name or parsed.day_name
    info = parsed.info or ""
    out = {}

    -- La férie de Carême/Avent peut porter « III. classis » : ce n'est pas
    -- une fête mineure pour autant. Un jour temporel (« Feria… »,
    -- « Sabbato… ») n'est jamais une fête, même avec un rang élevé.
    temporal = day_name and
        ((day_name\match "^Dominica") or (day_name\match "^Feria") or
         (day_name\match "^Sabbato"))
    if dow == 0
        out.dominica = true
    else
        rank = rankCondition opts.rank, parsed.rank_name unless temporal
        out[rank] = true if rank
        -- Une fête en semaine (tout rang, Simplex compris) n'est pas une
        -- férie : `feria` ne reste que pour un jour temporel ou sans rang
        -- de fête (titre illisible : repli sûr).
        if dow != nil
            out.feria = true if temporal or not rank

    textual = "#{day_name or ""}\n#{info}"
    -- Pour l'Avent seulement, tous les titres comptent : celui des I Vêpres
    -- du samedi soir est le seul à dire « Adventus » quand la journée
    -- elle-même est encore ordinaire (2026-11-28). Les autres temps gardent
    -- la lecture du premier titre, pour ne rien changer à leur comportement.
    advent_textual = "#{day_name or ""}\n#{table.concat parsed.titles or {}, "\n"}\n#{info}"
    paschal = (textual\match "[Pp]asch") or (textual\match "[Rr]esurrection") or
        (textual\match "[Aa]scension")
    unless paschal
        -- « Pentecoste » n'annonce le temps pascal que jusqu'à son octave
        -- (Regina Cæli jusqu'au vendredi après la Pentecôte, LU p. 275) :
        -- « post Octavam Pentecostes », qui couvre la fin de l'année
        -- liturgique, n'en fait pas partie (constaté le 2026-07-15).
        for line in textual\gmatch "[^\n]+"
            if (line\match "[Pp]entecostes") and not (line\match "[Pp]ost Octavam Pentecostes")
                paschal = true
                break
    out.tempus_paschale = true if paschal
    -- Avent : du 1er dimanche de l'Avent à la veille de Noël (LU p. 2446).
    -- La date couvre les fêtes dont le titre ne dit pas « Adventus »
    -- (Immaculée Conception) ; le titre couvre le reste, notamment les
    -- I Vêpres de la veille du 1er dimanche. Le 1er dimanche tombe entre le
    -- 27 novembre et le 3 décembre : décembre peut commencer hors Avent et
    -- la fin novembre y être déjà entrée.
    month, day, year = tonumber(opts.month), tonumber(opts.day), tonumber(opts.year)
    ydays = date.dateToYdays(day, month, year) if month and day and year
    if month and day
        if year
            if ydays >= date.getAdvent(year) and ydays < date.dateToYdays(25, 12, year)
                out.adventus = true
        elseif month == 12 and day <= 24
            -- Sans année, impossible de situer le 1er dimanche : ancienne
            -- borne, que le titre peut encore corriger.
            out.adventus = true
    if advent_textual\match "[Aa]dvent"
        out.adventus = true

    -- Noël : de Noël à la veille de l'Épiphanie (LU pp. 367-368 ; p. 269 la
    -- renvoie à la p. 367). La borne du 5 janvier est celle de la veille :
    -- le passage à l'Épiphanie à ses I Vêpres n'est pas tranché ici.
    if month and day
        if (month == 12 and day >= 25) or (month == 1 and day <= 5)
            out.nativitas = true
    elseif textual\match "Nativitate Domini"
        out.nativitas = true
    -- Épiphanie et son octave, jusqu'au 13 janvier (LU p. 455 : « throughout
    -- the Octave » ; le 13 est le jour octave, Commemoratio Baptismatis).
    if month and day
        if month == 1 and day >= 6 and day <= 13
            out.epiphania = true
    elseif (textual\match "Epiphania") and not (textual\match "post Epiphaniam")
        out.epiphania = true

    -- Bornes des temps depuis Pâques (date.getEaster). Chaque borne est
    -- justifiée par une rubrique du LU, citée dans psalmodia.SEASONAL.
    if ydays
        easter = easterYdays year
        -- Mercredi des Cendres (Pâques - 46) au samedi avant le dimanche de
        -- la Passion : LU p. 540, « until Passion Sunday exclusive ».
        out.quadragesima = true if ydays >= easter - 46 and ydays < easter - 14
        -- Dimanche de la Passion au mercredi saint inclus : LU p. 577.
        out.passio = true if ydays >= easter - 14 and ydays <= easter - 4
        -- Ascension (Pâques + 39) à la veille de la Pentecôte : LU p. 844,
        -- « until Pentecost exclusive ».
        out.ascensio = true if ydays >= easter + 39 and ydays < easter + 49
        -- Pentecôte et son octave jusqu'au samedi (Pâques + 55) : LU p. 862,
        -- « throughout the Octave ».
        out.pentecoste = true if ydays >= easter + 49 and ydays <= easter + 55
    else
        -- Sans année, le titre ne distingue pas toujours les bornes : la
        -- Passion passe avant le Carême.
        out.passio = true if textual\match "Passion"
        out.quadragesima = true if (textual\match "Quadragesim") and not out.passio
        out.ascensio = true if (textual\match "Ascension") and not (textual\match "post Ascension")
        out.pentecoste = true if (textual\match "Pentecostes") and not (textual\match "post Octavam Pentecostes")

    -- Fêtes propres qui ont leur ton aux Complies (LU p. 269 et renvois).
    if day_name
        out.septem_dolorum = true if day_name\match "Septem Dolorum"
        out.sacrum_cor = true if day_name\match "Sacratissimi Cordis"
        -- Fête-Dieu (I classe) ; pas d'octave en 1960.
        if (day_name\match "Corporis Christi") and not (day_name\match "[Oo]ctav")
            out.corpus_christi = true
        out.christus_rex = true if day_name\match "Christi Regis"
        out.transfiguratio = true if day_name\match "Transfiguratione"
        out.sancta_familia = true if day_name\match "Sanctæ Familiæ"
        -- Immaculée Conception : le ton B.M.V. de l'Avent (LU p. 327), sauf
        -- le dimanche dans l'octave et le jour octave tombant un dimanche,
        -- qui reprennent le ton de l'Avent. Le jour de la fête lui-même
        -- garde le ton B.M.V. même s'il tombe un dimanche.
        if day_name\match "Conceptione Immaculata"
            out.immaculata = true
        elseif (day_name\match "Conceptionis Immaculatæ") and dow != 0
            out.immaculata = true
        -- Fête de la Vierge : titre réel « In Assumptione Beatæ Mariæ
        -- Virginis », « Septem Dolorum Beatæ Mariæ Virginis » (ce dernier a
        -- son propre ton, prioritaire dans SEASONAL).
        if (day_name\match "Beatæ Mariæ Virginis") or (day_name\match "B%.M%.V%.")
            out.bmv = true

    if (info\match "^Commemoratio:") or (day_name and (day_name\match "[Mm]emoria"))
        out.memoria = true
    out

cantus_context.parse = parse
cantus_context.rankCondition = rankCondition
cantus_context.conditions = conditions

-- Raccourci utilisé par le sous-processus de l'Office cum cantu.
cantus_context.forOffice = (office_text, day, month, year, rank) ->
    conditions { :office_text, :day, :month, :year, :rank }

cantus_context
