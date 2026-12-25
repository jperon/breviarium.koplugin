-- Psalmodie générique de l'Office : module PUR, sans KOReader, sans SQLite,
-- sans gabc.koplugin. Toutes les règles d'Office (rang, temps, heure ->
-- formule, ton lu dans l'antienne appariée) vivent ici ; le moteur gabc ne
-- reçoit que du texte et un ton/paramètres, par son API publique.
--
-- Décision d'affichage (validée en J3 du chantier gabc) : jamais un psaume
-- entièrement noté. Le premier verset porte l'intonation et la formule du ton
-- (LU p. 112) ; les versets suivants et le Gloria sont du texte pointé
-- (syllabes d'accent en <b>, préparatoires en <i>). Pour les trois cantiques
-- évangéliques (Benedictus, Magnificat, Nunc dimittis), seul le verset 1 est
-- gravé ; le reste du cantique est du texte pointé. Benedictus et
-- Magnificat prennent en outre la médiation solennelle aux fêtes de 1re et 2e
-- classe (LU p. 113, 213–218). Sans antienne notée, tous les versets restent
-- en texte.
--
-- Dépendances injectées : `tones` (gabc_tones), `escape` (htmlEscape), et le
-- callback de recherche d'antienne côté adaptateur. Aucun `require` de gabc.

cantus = require "breviarium.render.cantus"

psalmodia = {}

-- ---------------------------------------------------------------------------
-- Ton de l'antienne appariée : mode + différence lus dans son GABC.
-- ---------------------------------------------------------------------------

-- Dernière note du CORPS de l'antienne (avant le premier `(::)`, donc hors
-- Euouae). Les groupes de notes `(…)` peuvent contenir des ornements (`r`,
-- `v`, `~`, chiffres) et des annotations `[…]` : seules les lettres a–m
-- comptent, la dernière est la finale qui donne la différence.
lastNote = (gabc) ->
    body = (gabc\match "^(.-)%(::%)") or gabc
    last = nil
    for grp in body\gmatch "%(([^%)]*)%)"
        clean = (grp\gsub "%b[]", "")
        for c in clean\gmatch "[a-m]"
            last = c
    last

-- { mode, difference ( lettre lue ), tone (nom lisible par gabc_tones ) }.
-- `hit_mode` est la colonne `mode` du chant gabc, plus fiable qu'un en-tête
-- absent. L'annotation `8g`, quand elle existe, est prioritaire.
--
-- Mode lisible par gabc_tones : chiffre initial (8, 4…), ou peregrinus (p,
-- per, peregrinus : gabc_tones « per », LU p. 117, ton de psalmodie romaine).
modeKey = (value) ->
    s = tostring(value or "")
    (s\match "^(%d)") or ((s\match "^[Pp]") and "per") or nil

toneOf = (gabc, hit_mode) ->
    return nil unless gabc
    header = gabc\match "mode:%s*([%w%.%-]+)"
    mode = (modeKey header) or (modeKey hit_mode)
    return nil unless mode
    _, ann = gabc\match "annotation:%s*(%d)([a-zA-Z%*]+)"
    diff = ann or lastNote gabc
    return nil unless diff
    { :mode, difference: diff, tone: "#{mode}#{diff}" }

psalmodia.modeKey = modeKey

-- Adapte la différence lue aux clés réellement présentes dans la table du ton
-- ( Transcription « 8g » vs clé « G » ; différence hors table -> finale du
-- mode, signalée par `fallback`). `tones` est injecté.
--
-- `opts` porte l'heure et le titre de l'office de l'unité (psalmodia.units) :
-- aux Matines de Noël seulement, les psaumes du ton 3 prennent le ton 3
-- monastique (« 3m », dominante si) au lieu du ton 3 romain (dominante do).
-- Source : gabc_tones.moon, entrée « 3m » (jgabc psalmtone.js g_tones
-- ['3. antiquo'] ; « L'Office romain ne l'emploie qu'aux Matines de Noël
-- (Antiphonale de Noël) ; partout ailleurs le ton 3 ordinaire s'emploie »),
-- et LU p. 114 (Tonus III).
--
-- L'EUOUAE de l'antienne (notes après le premier `(::)`, syllabes E-u-o-u-a-e)
-- désigne la terminaison du psaume : quand gabc expose `difference_of`, sa
-- correspondance passe avant l'annotation et la dernière note du corps. Si
-- l'EUOUAE ne correspond à aucune terminaison imprimée, on ne devine pas :
-- ancienne règle, et `euouae_unmatched` prévient l'appelant (qui journalise).
tone = (tones, gabc, hit_mode, opts) ->
    raw = toneOf gabc, hit_mode
    return nil unless raw
    mode_key = raw.mode
    if opts and opts.hora == "Matutinum" and mode_key == "3" and
        opts.day_name and (opts.day_name\match "^In Nativitate Domini")
        mode_key = "3m"
    base = tones.resolve mode_key
    return nil unless base
    euouae = nil
    if tones.euouae_tokens
        toks = tones.euouae_tokens gabc
        euouae = table.concat toks, " " if toks and #toks > 0
    euouae_diff = nil
    if tones.difference_of
        euouae_diff = tones.difference_of gabc, mode_key
    key = euouae_diff
    unless key
        for k in pairs base.terminations
            key = k if (k\lower!) == (raw.difference\lower!)
    euouae_unmatched = false
    if euouae and tones.difference_of and not euouae_diff
        euouae_unmatched = true
    if key
        return {
            name: mode_key == raw.mode and "#{raw.mode}#{key}" or mode_key
            mode: raw.mode
            difference: key
            read: raw.difference
            antiphon_gabc: gabc
            :euouae
            :euouae_diff
            :euouae_unmatched
        }
    {
        name: mode_key
        mode: raw.mode
        difference: base.final
        read: raw.difference
        fallback: true
        antiphon_gabc: gabc
        :euouae
        :euouae_diff
        :euouae_unmatched
    }

psalmodia.lastNote = lastNote
psalmodia.toneOf = toneOf
psalmodia.tone = tone

-- ---------------------------------------------------------------------------
-- Règles d'Office : quelle formule, selon le rang, le temps, l'heure.
-- ---------------------------------------------------------------------------

-- Temps liturgique d'un titre d'office, ou nil hors des temps nommés.
seasonOf = (name) ->
    return "Adventus" if (name\match "Advent")
    return "Quadragesima" if (name\match "Quadragesim") or (name\match "Passion")
    return "Pascha" if (name\match "Pasch") or (name\match "Resurrection") or (name\match "Ascension") or (name\match "Pentecost")
    return "Nativitas" if name\match "Nativitate"
    nil

-- Le rang et le temps sont lus dans la vraie donnée de l'office produite par
-- breviarium (la ligne qui suit `--- Hora ---`, p. ex. « Dominica II Adventus
-- ~ I. classis »), jamais devinés depuis le texte d'une pièce.
context = (text) ->
    for line in (text or "")\gmatch "[^\n]+"
        continue if line\match "^%-%-%- .+ %-%-%-$"
        name, r = line\match "^(.+) ~ (.+)$"
        if name and r
            return { rank: r, season: seasonOf(name), day_name: name }
    {}

-- Contexte de CHAQUE heure, par le titre qui suit son en-tête
-- `--- Hora ---`. Un même office porte plusieurs titres : le 2026-11-28 est
-- « Sanctæ Mariæ Sabbato » jusqu'à None, puis les I Vêpres et Complies du
-- dimanche I de l'Avent (Perl DO : « Dominica I Adventus ~ I. classis » aux
-- deux heures). Un seul titre pour toutes les heures ferait chanter les
-- Vêpres du soir avec le contexte du matin.
hourContexts = (text) ->
    out = {}
    hora = nil
    for line in (text or "")\gmatch "[^\n]+"
        header = line\match "^%-%-%- (.+) %-%-%-$"
        if header
            hora = header == "Vesperæ" and "Vespera" or header
        else
            name, r = line\match "^(.+) ~ (.+)$"
            if hora and name and r and not out[hora]
                out[hora] = { day_name: name, rank: r, season: seasonOf name }
    out

-- Canticules évangéliques et classe du jour (LU p. 113) ---------------------
-- Le Liber ne nomme que Benedictus, Magnificat et Nunc dimittis : seul leur
-- verset 1 est gravé ; la médiation ornée ne vaut que pour
-- Benedictus et Magnificat, aux fêtes de 1re et 2e classe. La section d'une
-- unité reprend le titre DO (« Canticum: Magnificat{...} ») et son rang celui
-- de la ligne « Nom ~ I. classis » de la même heure, que cantus_context.parse
-- lit aussi (occurrence décide le gagnant et son rang).
GOSPEL_CANTICLES = { Benedictus: true, Magnificat: true, ["Nunc dimittis"]: true }

canticleName = (section) ->
    name = tostring(section or "")\match "^Canticum:%s*([^{]+)"
    return nil unless name
    (name\gsub "%s+$", "")

isGospelCanticle = (section) -> GOSPEL_CANTICLES[canticleName section] or false

-- Rang lisible -> classe : « I. classis » … « IV. classis », y compris
-- « Dies Octavæ I. classis ». nil quand le titre ne donne pas de classe.
CLASS_RANK = { I: 1, II: 2, III: 3, IV: 4 }
classOf = (rank_name) ->
    roman = tostring(rank_name or "")\match "([IVX]+)%.%s*classis"
    roman and CLASS_RANK[roman] or nil

-- Versicules solennels : quatrième ton du versicule, chanté aux Vêpres de
-- certaines fêtes de plus grande solennité (LU 1961 p. 119 : « On certain
-- feasts of greater solemnity, the Versicle at Vespers is sung in a more
-- ornate tone, as noted in the respective places »). Table fermée : les
-- textes sont ceux du Liber (la césure du texte noté est marquée ` | `), et
-- le jour est exactement celui de la fête, jamais son octave.
SOLEMN_VERSICLES = {
    ["In Nativitate Domini"]: {
        "Crástina die delébitur | iníquitas terræ."
        "Et regnábit super nos | Salvátor mundi."
        "Notum fecit Dóminus, | allelúja."
        "Salutáre suum, | allelúja."
    }
    ["In Epiphania Domini"]: {
        "Reges Tharsis et ínsulæ | múnera ófferent."
        "Reges Arabum et Saba | dona addúcent."
    }
    ["S. Joseph Opificis"]: {
        "Solémnitas est hódie sancti Joseph, | allelúja."
        "Qui mánibus suis Fílio Dei ministrávit, | allelúja."
        "Ora pro nobis, sancte Joseph, | allelúja."
        "Labórum nostrórum protéctor fidélis, | allelúja."
    }
    ["In Ascensione Domini"]: {
        "Ascéndit Deus in jubilatióne, | allelúja."
        "Et Dóminus in voce tubæ, | allelúja."
    }
    ["Dominica Pentecostes"]: {
        "Repléti sunt omnes Spíritu Sancto, | allelúja."
        "Et cœpérunt loqui, | allelúja."
        "Loquebántur váriis linguis Apóstoli, | allelúja."
        "Magnália Dei, | allelúja."
    }
    ["Festum Sanctissimi Corporis Christi"]: {
        "Panem de cælo præstitísti eis, | allelúja."
        "Omne delectaméntum in se habéntem, | allelúja."
    }
    ["Sacratissimi Cordis Domini Nostri Jesu Christi"]: {
        "Tóllite jugum meum super vos | et díscite a me."
        "Quia mitis sum | et húmilis Corde."
        "Hauriétis | aquas in gáudio."
        "De fóntibus | Salvatóris."
    }
    ["In Assumptione Beatæ Mariæ Virginis"]: {
        "Exaltáta est | sancta Dei Génetrix."
        "Super choros Angelórum | ad cæléstia regna."
    }
    ["Omnium Sanctorum"]: {
        "Lætámini in Dómino, | et exsultáte justi."
        "Et gloriámini | omnes recti corde."
        "Exsultábunt Sancti | in glória."
        "Lætabúntur | in cubílibus suis."
    }
}

-- Forme comparable d'un versicule : sans « V. »/« R. » initial, sans la
-- ponctuation ASCII `, . ; :`, sans espaces multiples ni la césure ` | `, et
-- avec l'orthographe allelúia/allelúja unifiée. Les lettres accentuées sont
-- de l'UTF-8 : on ne retire que ces signes ASCII.
normalizeVersicle = (text) ->
    s = tostring text or ""
    s = (s\gsub "^%s+", "")
    s = (s\gsub "%s+$", "")
    s = (s\gsub "^[VvRr]%.%s*", "")
    s = (s\gsub "allelúja", "allelúia")
    s = (s\gsub "[,.;:]", "")
    s = (s\gsub "|", " ")
    s = (s\gsub "%s+", " ")
    s = (s\gsub "^%s+", "")\gsub "%s+$", ""
    s

-- Texte à césure du versicule solennel de cette unité, ou nil. Conditions :
-- Vêpres, section `Capitulum Hymnus Versus…`, genre versicule, jour exact de
-- la table, texte égal (à la forme comparable près) à une entrée.
solemnVersicle = (u, ctx) ->
    return nil unless u
    return nil unless u.hora == "Vespera"
    section = tostring u.section or ""
    return nil unless (section\find "Capitulum Hymnus Versus", 1, true) == 1
    return nil unless u.genre == "versicle"
    raw_day = ctx and ctx.day_name or ""
    day = (tostring raw_day)\match "^%s*(.-)%s*$"
    list = SOLEMN_VERSICLES[day]
    return nil unless list
    want = normalizeVersicle u.text
    for entry in *list
        return entry if normalizeVersicle(entry) == want
    nil

-- Ton d'un versicule (LU p. 118-119 ; quatre tons : festivus, simplex,
-- funebris, solemnis). Rend le `kind` attendu par gabc_tones.versicle, ou nil
-- pour garder l'ancien ton in directum :
--   - un texte à médiane ` * ` (p. ex. « V. Réquiem ætérnam * dona eis,
--     Dómine. ») n'est pas un versicule ;
--   - une réponse, « Dómine, exáudi », « Et ne nos indúcas… » / « Sed líbera
--     nos a malo » (LU p. 119, 374) sont toujours sur le ton simple ;
--   - hors d'une place de versicule (commémoration sous « Oratio »,
--     antienne finale B.M.V., Prime après le martyrologe, preces, Complies),
--     ton simple ;
--   - à une place de versicule : versicule solennel des Vêpres d'une fête de
--     la table (LU p. 119) ; jours funebres (défunts, Cène, Vendredi saint,
--     Samedi saint) sur le ton funebre ; octave de Pâques (Dies Octavæ)
--     festif ; férie, vigile et samedi simple ; dimanches et fêtes de 1re à
--     3e classe festif.
-- `u` porte genre, key, hora, section, text (et rank_name/day_name), `ctx`
-- le contexte de l'heure (day_name, rank).
versicleTone = (u, ctx) ->
    return nil unless u
    text = tostring u.text or ""
    return nil if (text\find " * ", 1, true)
    return nil if (text\find "R. Et lux perpétua * lúceat eis.", 1, true)
    if u.genre == "versicle_response" or u.key == "domine_exaudi"
        return "simplex"
    if (text\find "Et ne nos indúcas in tentatiónem", 1, true) or
        (text\find "Sed líbera nos a malo", 1, true)
        return "simplex"
    hora = u.hora or ""
    section = tostring u.section or ""
    place = false
    if hora == "Matutinum"
        place = ((section\find "Psalmi cum lectionibus", 1, true) == 1) or
            section == "Lectio 3" or section == "Lectio 6"
    elseif hora == "Laudes" or hora == "Vespera"
        place = ((section\find "Capitulum Hymnus Versus", 1, true) == 1) or
            ((section\find "Versus (In loco Capituli)", 1, true) == 1)
    elseif hora == "Prima" or hora == "Tertia" or hora == "Sexta" or hora == "Nona"
        place = ((section\find "Capitulum Responsorium Versus", 1, true) == 1)
    unless place
        return "simplex"
    ctx or= {}
    day = tostring ctx.day_name or ""
    rank = tostring ctx.rank or ""
    if solemnVersicle u, ctx
        return "solemnis"
    if (day\find "Defunctorum", 1, true) or (day\find "in Cena Domini", 1, true) or
        (day\find "in Parasceve", 1, true) or (day\find "Sabbato Sancto", 1, true)
        return "funebris"
    if (rank\find "Dies Octavæ", 1, true)
        return "festivus"
    if (day\find "Feria", 1, true) or (day\find "Vigilia", 1, true) or
        ((day\find "Sabbato", 1, true) == 1) or (day\sub(-7) == "Sabbato")
        return "simplex"
    return "simplex" unless rank != ""
    n = classOf rank
    if n and n <= 3
        return "festivus"
    "simplex"

-- Médiation solennelle : Benedictus et Magnificat seulement, aux fêtes de
-- 1re et 2e classe (LU p. 113 ; Nunc dimittis n'est pas nommé par la règle
-- ornée). La classe vient du titre de l'heure, jamais du texte du cantique.
solemnCanticle = (section, rank_name) ->
    name = canticleName section
    return false unless name == "Benedictus" or name == "Magnificat"
    n = classOf rank_name
    n != nil and n <= 2

psalmodia.GOSPEL_CANTICLES = GOSPEL_CANTICLES
psalmodia.SOLEMN_VERSICLES = SOLEMN_VERSICLES
psalmodia.canticleName = canticleName
psalmodia.isGospelCanticle = isGospelCanticle
psalmodia.classOf = classOf
psalmodia.solemnVersicle = solemnVersicle
psalmodia.versicleTone = versicleTone
psalmodia.solemnCanticle = solemnCanticle

-- Clé du ton de Benedicamus Domino. Sections de l'Antiphonale 1960
-- (LA) pp. 58*-62* et Liber Usualis (LU) pp. 124-127, 240 :
--   heures mineures et Complies  LA p. 58* (VIII, in fine Horarum), LU p. 240 ;
--   férie hors temps pascal    LA p. 62* (VII, In Feriis) ;
--   dimanches d'Avent/Carême  LA p. 62* (VIII), LU p. 127 ;
--   fêtes de I/II/III classe  LA pp. 59*-61*, avec une formule propre à
--                             Laudes (LU pp. 124-126).
-- En Vêpres, LA distingue encore I et II Vêpres ; le texte de l'office ne dit
-- pas laquelle des deux il contient, donc le port garde la formule des
-- I Vêpres (documenté dans docs/agents/cantus.md).
benedicamusKey = (ctx) ->
    rank, season, hora = ctx.rank or "", ctx.season or "", ctx.hora or ""
    day = ctx.day_name or ""
    -- Complies : ton simple imprimé p. 273 (même formule qu'aux heures
    -- mineures, LU p. 240, sans le Fidelium qui est omis aux Complies).
    -- Master rangeait Completorium avec les petites heures ; la mélodie des
    -- Complies est celle de la p. 273.
    if hora == "Completorium"
        return "benedicamus_completorium"
    -- Les heures mineures ont leur ton propre (LU p. 240), même dans un
    -- temps d'Avent/Carême ou une fête de I classe.
    if (hora\match "^Prima$") or (hora\match "^Tertia$") or (hora\match "^Sexta$") or (hora\match "^Nona$")
        return "benedicamus_minor"
    laudes = (hora == "Laudes")
    -- Une férie hors temps pascal garde le ton des fériés, quelle que soit
    -- sa classe : « In Feriis » (LA p. 62*) n'est pas « In Festis ».
    if (day\match "Feria") and season != "Pascha"
        return "benedicamus_feria"
    -- Dimanches d'Avent et de Carême (LU p. 127 ; LA p. 62*, « si fiunt de
    -- Dominica »). Un dimanche d'Avent/Carême garde la mélodie propre de ces
    -- temps, même si le rang est I. classis.
    if (season == "Adventus" or season == "Quadragesima") and (day\match "Dominica")
        return "benedicamus_advent"
    if season == "Pascha"
        return "benedicamus_pascha"
    if (rank\match "^I%.")
        return laudes and "benedicamus_1_laudes" or "benedicamus_1"
    if (rank\match "^II%.")
        return laudes and "benedicamus_2_laudes" or "benedicamus_2"
    if (rank\match "^III%.")
        return laudes and "benedicamus_3_laudes" or "benedicamus_3"
    "benedicamus_minor"

-- Formule fixe d'une ligne, ou nil si la ligne n'en est pas une. Les signes
-- « + » du texte DO (marques de médiation) sont retirés avant la recherche.
fixedKey = (line, ctx) ->
    plain = (((tostring(line or "")\gsub "%+", "")\gsub "%s+", " "))
    ctx or= {}
    if (plain\match "^V%.? Deus in adjutórium") or (plain\match "^V%.? Deus, in adjutórium")
        -- Complies : le Liber Usualis (p. 263, « Sunday at Compline ») porte
        -- explicitement « Ferial Tone » pour le Deus in adjutorium, même les
        -- dimanches et fêtes : c'est le ton simple (GregoBase 8235), jamais
        -- le ton festif des autres heures (LU p. 250).
        return "deus_simple" if ctx.hora == "Completorium"
        rank, season = ctx.rank or "", ctx.season or ""
        festal = (rank\match "Dominica") or (rank\match "^I%.") or (rank\match "^II%.") or (rank\match "^III%.") or season != ""
        return festal and "deus_festal" or "deus_simple"
    if (plain\match "^V%.? Dómine, lábia") or (plain\match "^V%.? Dómine lábia")
        return "domine_labia"
    if (plain\match "^V%.? Convérte nos")
        return "converte_nos"
    if (plain\match "^V%.? Jube, Dómine, benedícere") or (plain\match "^V%.? Jube Dómine, benedícere")
        return "jube_domne"
    if (plain\match "^V%.? [JI]ube,? domne, benedícere") or (plain\match "^V%.? [JI]ube, Dómine, benedícere")
        return "jube_domne"
    -- Bénédiction du lecteur aux Complies : le GABC de la base porte aussi
    -- la réponse « R. Amen. » (GregoBase 900207), retirée du texte par
    -- l'unité (`whole`, voir units).
    if (plain\match "^Benedictio%.%s*Noctem")
        return "noctem_quietam"
    if (plain\match "^V%.? Adjutórium nostrum")
        return "adjutorium_nostrum"
    if (plain\match "^V%.? Benedicámus Dómino")
        return benedicamusKey ctx
    if (plain\match "^V%.? Fidélium ánim")
        return "fidelium_animae"
    if (plain\match "^V%.? Dómine, exáudi oratiónem meam")
        return "domine_exaudi"
    if (plain\match "^V%.? Dóminus vobíscum")
        return "dominus_vobiscum"
    nil

psalmodia.context = context
psalmodia.hourContexts = hourContexts
psalmodia.fixedKey = fixedKey
psalmodia.benedicamusKey = benedicamusKey

-- Identifiants GregoBase des pièces de Complies dont la mélodie est dans la
-- base exportée mais qu'aucune condition de `match_conditions` ne distingue
-- (ou qui ne sont pas indexées par leur texte) : Jube domne, bénédiction, et
-- Converte nos. Le port les choisit donc lui-même, comme les mélodies
-- saisonnières de la psalmodie (psalmodia.SEASONAL) :
--   900206 Jube domne benedicere            (AR 1912 p. 29*)
--   900207 Noctem quietam ... R. Amen.      (MRoth1910, Vesperale-Romanum)
--   900205 Converte nos Deus ... et averte (AR 1912 p. 45)
-- La résolution de l'identifiant dans la base est faite par l'adaptateur
-- (cantus_support), pas ici : ce module reste pur.
ID_BY_KEY =
    jube_domne: 900206
    noctem_quietam: 900207
    converte_nos: 900205

idOf = (key) -> ID_BY_KEY[key]

psalmodia.idOf = idOf

-- Custódi nos, verset des Complies (LU p. 270) : deux mélodies romaines dans
-- la base, distinguées par le temps et non par une condition de la base :
--   900203 Custódi nos … Sub umbra (Lib. ant. 1960 p. 62)
--   900204 le même avec Alléluia (temps pascal, Lib. ant. 1960 p. 63)
-- Le GABC porte aussi la réponse « R. Sub umbra… », retirée du texte par
-- l'unité ; sans temps pascal connu, la version ordinaire.
versicleId = (text, conditions) ->
    return nil unless text
    s = tostring text
    return nil unless (s\find "Custódi nos", 1, true) or (s\find "Custodi nos", 1, true)
    if conditions and conditions.tempus_paschale
        return 900204
    900203

psalmodia.versicleId = versicleId

-- Custódi nos (LU p. 270) : les GABC romains 900203/900204 notent le V. mais
-- laissent la réponse « Sub umbra… » sans notes (groupes vides), alors que la
-- ligne R. est retirée du texte quand la pièce est gravée : la réponse
-- disparaîtrait. Le témoin romain veromary/roman-compline
-- (common/custodi.gabc, lecture seule) chante la réponse sur la même formule
-- que le V. : récitation sur la note du V. et même cadence finale. On
-- complète donc le GABC en mémoire, sans jamais toucher la base ; un GABC
-- déjà noté est rendu tel quel.
completeCustodi = (gabc) ->
    return gabc unless gabc
    v_part, r_part = gabc\match "^(.-<sp>R/</sp>%.?)(.*)$"
    return gabc unless v_part and r_part
    cadence = nil
    for grp in v_part\gmatch "%(([^%)]*)%)"
        cadence = grp if (grp\match "[a-mA-M]")
    return gabc unless cadence
    -- Groupe du label ℟. : laissé tel quel (aucune note).
    label, rest = r_part\match "^(%s*%(%s*%))(%s*.-)$"
    unless label
        label, rest = "", r_part
    -- Une réponse déjà notée, même partiellement, n'est jamais retouchée.
    for grp in rest\gmatch "%(([^%)]*)%)"
        return gabc if (grp\match "[a-mA-M]")
    -- Groupes vides finaux (après la ponctuation) : sans syllabe, retirés.
    -- Seul un groupe précédé d'un espace est orphelin ; `nos.()` reste la
    -- finale chantée de la réponse.
    trimmed = rest
    while true
        t = trimmed\gsub "%s+%(%s*%)%s*$", ""
        break if t == trimmed
        trimmed = t
    groups = 0
    for _ in trimmed\gmatch "%(%s*%)"
        groups += 1
    return gabc if groups == 0
    i = 0
    filled = trimmed\gsub "%(%s*%)", ->
        i += 1
        (i == groups) and "(#{cadence})" or "(f)"
    v_part .. label .. filled

psalmodia.completeCustodi = completeCustodi


-- ---------------------------------------------------------------------------
-- Découpage ligne par ligne (le remplacement est délégué à cantus, module
-- pur lui aussi, qui tient la comptabilité des blocs et des jetons).
-- ---------------------------------------------------------------------------

-- Un verset de psaume/cantique : `/:109:1a:/ Dixit Dóminus…`. Le marqueur
-- est NUMÉRIQUE (référence de verset) : une rubrique `/:Prima stropha…:/`
-- n'est pas un verset, même quand une antienne est ouverte (Vêpres du
-- 2026-12-07 : elle était rendue en `<p></p>` par la psalmodie).
verse_line = (line) -> line\match "^/:%d+:%d+[a-z]?:/%s+(.+)$"

-- Numéro du verset tel que l'Office simple l'affiche : le marqueur DO sans
-- la lettre de sous-versus (`/:109:1a:/` et `/:109:1b:/` donnent tous deux
-- « 109:1 », comme stripSubverseLetter dans htmlizeLine).
verse_number = (line) -> tostring(line or "")\match "^/:(%d+:%d+)[a-z]?:/"

psalmodia.verseNumber = verse_number

-- Texte DO -> texte chantable. Les deux pièges sont réels sur les Vêpres du
-- 06-12 : `/:/:(5a):/:/ escam…` (sous-versus doublé, voir render/text.moon,
-- htmlizeLine) et `meo: * Sede… ` (ponctuation collée à la médiation, et
-- ponctuation de fin après la dernière syllabe). Le moteur gabc place la
-- ponctuation APRÈS les notes : sans ce nettoyage il grave `me-o*: ` puis
-- une syllabe vide portant la terminaison. Les marques `*`/`†` restent,
-- elles, transmises au ton : c'est ainsi que psalm_verse situe médiation
-- et flexe. `opts.noted` retire en plus la ponctuation terminale, que le
-- texte pointé garde normalement.
cleanVerse = (text, opts) ->
    s = tostring text or ""
    -- Même double emballage que htmlizeLine : une passe ne suffit pas.
    s = s\gsub "/:/%:?(%(%d+[a-z]?%)):?:?/:/", ""
    s = s\gsub "/:(.-):/", ""
    s = s\gsub "/:(.-):/", ""
    -- Signe rubrical, non chanté : « Magníficat + * ánima mea Dóminum ».
    s = s\gsub "%+", ""
    if opts and opts.noted
        -- Gravure : le moteur place la ponctuation APRÈS les notes, donc
        -- « meo: * » -> « meo * », « suórum, † » -> « suórum † », et la
        -- ponctuation de fin disparaît. Le † est UTF-8 : jamais dans une
        -- classe [%p], qui mangerait ses octets.
        for p in *{ "%.", ",", ";", ":", "!", "%?" }
            s = s\gsub "#{p}%s*%*", " *"
            s = s\gsub "#{p}%s*†", " †"
        s = s\gsub "[%p]+%s*$", ""
    s = s\gsub "%s*%*%s*", " * "
    s = s\gsub "%s*†%s*", " † "
    s = s\gsub "%s%s+", " "
    s = s\gsub("^%s+", "")
    (s\gsub("%s+$", ""))

psalmodia.cleanVerse = cleanVerse

-- ---------------------------------------------------------------------------
-- Verset 1 précédé de son antienne (LU 1961, rubriques p. LXI, « e) Psalms and
-- canticles ») : « When a psalm or canticle begins with the same words as
-- those of the antiphon, these words are not repeated, and the psalm or
-- canticle is begun with the word that follows those of the antiphon;
-- provided alleluia is not to be added to the antiphon. »
--
-- La comparaison se fait sur les mots seuls : accents, casse, ponctuation,
-- astérisque et croix ignorés. L'antienne doit être un préfixe EXACT par mots
-- du verset ; sinon rien ne change. Si elle couvre tout le verset, c'est le
-- verset suivant qui reçoit l'intonation (LU p. LXXII, « After the antiphon
-- Dixit Dominus the cantor intones the verse Donec ponam to the intonation
-- assigned to verse 1 »). Au temps pascal, l'Alléluia s'ajoute à l'antienne :
-- la rubrique ne s'applique pas.
-- ---------------------------------------------------------------------------

-- Accents latins repliés en ASCII ; les ligatures sont écrites en deux
-- lettres, comme le fait déjà occurrence.foldTitle pour les titres.
FOLD_ACCENTS = {
    "á": "a", "à": "a", "â": "a", "ä": "a", "ã": "a", "å": "a", "ā": "a", "ă": "a", "ą": "a",
    "Á": "a", "À": "a", "Â": "a", "Ä": "a", "Ã": "a", "Å": "a", "Ā": "a", "Ă": "a", "Ą": "a",
    "é": "e", "è": "e", "ê": "e", "ë": "e", "ē": "e", "ĕ": "e", "ę": "e", "ě": "e",
    "É": "e", "È": "e", "Ê": "e", "Ë": "e", "Ē": "e", "Ĕ": "e", "Ę": "e", "Ě": "e",
    "í": "i", "ì": "i", "î": "i", "ï": "i", "ī": "i", "ĭ": "i", "į": "i",
    "Í": "i", "Ì": "i", "Î": "i", "Ï": "i", "Ī": "i", "Ĭ": "i", "Į": "i",
    "ó": "o", "ò": "o", "ô": "o", "ö": "o", "õ": "o", "ō": "o", "ŏ": "o", "ǫ": "o",
    "Ó": "o", "Ò": "o", "Ô": "o", "Ö": "o", "Õ": "o", "Ō": "o", "Ŏ": "o", "Ǫ": "o",
    "ú": "u", "ù": "u", "û": "u", "ü": "u", "ū": "u", "ŭ": "u", "ů": "u",
    "Ú": "u", "Ù": "u", "Û": "u", "Ü": "u", "Ū": "u", "Ŭ": "u", "Ů": "u",
    "ý": "y", "ÿ": "y", "Ý": "y", "Ÿ": "y",
    "ñ": "n", "Ñ": "n", "ç": "c", "Ç": "c",
    "ś": "s", "š": "s", "Ś": "s", "Š": "s", "ź": "z", "ż": "z", "Ź": "z", "Ż": "z",
    "ł": "l", "Ł": "l", "ř": "r", "Ř": "r",
}

foldLatin = (text) ->
    s = tostring(text or "")
    s = s\gsub "Æ", "AE"
    s = s\gsub "æ", "ae"
    s = s\gsub "Œ", "OE"
    s = s\gsub "œ", "oe"
    for src, dst in pairs FOLD_ACCENTS
        s = s\gsub src, dst
    s\lower!

-- Jetons du texte pour la comparaison : `word` est le mot replié (nil pour un
-- jeton sans lettres : astérisque, croix, ponctuation seule). Les marqueurs de
-- sous-versus et ancres du texte DO ne sont pas chantés et sont retirés.
comparisonTokens = (text) ->
    s = tostring(text or "")
    s = s\gsub "{:[^}]*:}", ""
    s = s\gsub "/:(.-):/", ""
    s = s\gsub "/:(.-):/", ""
    toks = {}
    for raw in s\gmatch "%S+"
        word = (foldLatin raw)\gsub "[^a-z]", ""
        toks[#toks + 1] = { :raw, word: word != "" and word or nil }
    toks

-- { words = { { word, token (index du jeton) }, … }, tokens, star (index du
-- dernier jeton portant l'astérisque de médiation) }.
comparisonWords = (text) ->
    tokens = comparisonTokens text
    words = {}
    star = nil
    for i, t in ipairs tokens
        words[#words + 1] = { word: t.word, token: i } if t.word
        star = i if t.raw\find "*", 1, true
    { :words, :tokens, :star }

-- Jetons à partir de `first`, espaces normalisés.
joinFrom = (tokens, first) ->
    out = {}
    for i = first, #tokens
        out[#out + 1] = tokens[i].raw
    table.concat out, " "

-- Mots seuls d'un texte, repliés (mêmes jetons que psalmOpening).
textWords = (text) ->
    out = {}
    for t in *comparisonTokens text
        out[#out + 1] = t.word if t.word
    table.concat out, " "

-- Mode d'une antienne que ni son GABC ni la colonne `mode` de la base ne
-- portent, mais qu'une source qui fait foi donne. Clé : mots repliés de
-- l'antienne. Un seul cas mesuré :
--   « Deus autem noster in cælo… » (chant 2882, dimanches à Vêpres) :
--   LU 1961 p. 254, « Pereg. T. » (ton peregrinus) ; les versions 7702 et
--   12366 de la base portent mode p ; l'EUOUAE de 2882 (g g g d f ed) ne
--   coïncide qu'avec la terminaison du ton peregrinus (LU p. 117, gabc_tones).
MODE_BY_TEXT = {}
MODE_BY_TEXT[textWords "Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit."] = "per"

modeForText = (text) -> MODE_BY_TEXT[textWords text]

-- Mode effectif d'un chant : celui du GABC ou de la colonne mode s'il est
-- lisible (chiffre, peregrinus), sinon celui que la source qui fait foi donne
-- pour l'antienne. Jamais inventé : sans entrée, hit_mode est rendu tel quel.
modeFor = (hit_mode, antiphon) ->
    return hit_mode if modeKey hit_mode
    modeForText(antiphon) or hit_mode

psalmodia.textWords = textWords
psalmodia.MODE_BY_TEXT = MODE_BY_TEXT
psalmodia.modeForText = modeForText
psalmodia.modeFor = modeFor

-- Décision d'entrée du verset 1 : nil si l'antienne ne commence pas le verset
-- (ou au temps pascal), sinon
--   { skip: true } : l'antienne couvre tout le verset ; le suivant reçoit
--       l'intonation et devient le verset gravé ;
--   { text, intone, cut } : texte à graver. `intone` false = reprise sur la
--       teneur, sans intonation. `cut` = "first"/"last" : le GABC est gravé
--       entier puis coupé après la barre de médiation (première ou dernière
--       `(;)`), pour ne garder que le second hémistiche.
psalmOpening = (antiphon, verse, opts) ->
    return nil if opts and opts.paschal
    ant = [w.word for w in *comparisonWords(antiphon).words]
    return nil if #ant == 0
    v = comparisonWords verse
    return nil if #v.words == 0
    for i, w in ipairs ant
        return nil unless v.words[i] and v.words[i].word == w
    n = #ant
    first_half = #v.words
    if v.star
        first_half = 0
        for w in *v.words
            first_half += 1 if w.token <= v.star
    -- L'antienne couvre tout le verset : on passe au suivant.
    return { skip: true } if n >= #v.words
    if n < first_half
        -- Préfixe arrêté dans le premier hémistiche : on chante la suite sur
        -- la teneur, sans intonation, puis la médiation et la terminaison.
        return { text: joinFrom(v.tokens, v.words[n + 1].token), intone: false }
    if n == first_half
        -- Tout le premier hémistiche est dans l'antienne : seul le second
        -- reste à graver (teneur puis terminaison, sans intonation).
        return { text: verse, cut: "last" }
    -- Préfixe arrêté dans le second hémistiche (signalé par l'appelant) : un
    -- premier membre factice d'une syllabe force la terminaison sur la suite,
    -- puis il est coupé du GABC.
    rest = joinFrom v.tokens, v.words[n + 1].token
    { text: "a * " .. rest, intone: false, cut: "first" }

psalmodia.foldLatin = foldLatin
psalmodia.comparisonWords = comparisonWords
psalmodia.psalmOpening = psalmOpening

-- Coupe un GABC après la barre de médiation : "first" pour la première
-- `(;)`, "last" pour la dernière. La clef initiale est conservée.
cutFirstMember = (gabc, which) ->
    return gabc unless gabc
    first, last = nil, nil
    pos = 1
    while true
        s, e = gabc\find "%(;%)", pos
        break unless s
        first or= { s, e }
        last = { s, e }
        pos = e + 1
    chosen = which == "first" and first or last
    return gabc unless chosen
    clef = gabc\match "^%s*(%b())"
    body = gabc\sub chosen[2] + 1
    (clef or "") .. body

psalmodia.cutFirstMember = cutFirstMember

-- Minuscules latines UTF-8 : string.lower n'abaisse que l'ASCII, or une
-- capitale accentuée de GABC (« VÉni ») doit perdre sa capitale sans perdre
-- son accent (« Véni », pas « Veni »).
LATIN_LOWER = {
    "Á": "á", "À": "à", "Â": "â", "Ä": "ä", "Ã": "ã", "Å": "å", "Ā": "ā", "Ă": "ă", "Ą": "ą",
    "É": "é", "È": "è", "Ê": "ê", "Ë": "ë", "Ē": "ē", "Ĕ": "ĕ", "Ę": "ę", "Ě": "ě",
    "Í": "í", "Ì": "ì", "Î": "î", "Ï": "ï", "Ī": "ī", "Ĭ": "ĭ", "Į": "į",
    "Ó": "ó", "Ò": "ò", "Ô": "ô", "Ö": "ö", "Õ": "õ", "Ō": "ō", "Ŏ": "ŏ", "Ǫ": "ǫ",
    "Ú": "ú", "Ù": "ù", "Û": "û", "Ü": "ü", "Ū": "ū", "Ŭ": "ŭ", "Ů": "ů",
    "Ý": "ý", "Ÿ": "ÿ", "Ñ": "ñ", "Ç": "ç",
    "Ś": "ś", "Š": "š", "Ź": "ź", "Ż": "ż", "Ł": "ł", "Ř": "ř",
    "Æ": "æ", "Œ": "œ",
}

CLOSING = { "<": ">", "(": ")", "[": "]" }

-- Lettre à la position i de s : ASCII ou lettre latine UTF-8 (les symboles
-- ℣, ℟, † ne sont pas des lettres de mot). Renvoie la lettre et sa longueur
-- en octets, ou nil.
letterAt = (s, i) ->
    b = s\byte i
    return nil unless b
    if b < 0x80
        c = s\sub i, i
        return c, 1 if c\match "^%a$"
        return nil
    n = 2
    n = 3 if b >= 0xe0
    n = 4 if b >= 0xf0
    c = s\sub i, i + n - 1
    return c, n if FOLD_ACCENTS[c] or c == "Æ" or c == "æ" or c == "Œ" or c == "œ"
    nil

lowerLetter = (ch) ->
    return ch\lower! if #ch == 1
    LATIN_LOWER[ch] or ch

-- Le premier mot de paroles est-il chanté, c'est-à-dire suivi d'un groupe de
-- notes après une de ses lettres ? Une lettrine GregoBase ne se rencontre que
-- sur un mot noté ; un corps qui n'est pas du GABC de texte (marqueur, clé,
-- identifiant) ne doit pas être pris pour une lettrine. Les groupes `(…)`
-- d'avant la première lettre sont des clefs ou des custos, pas des notes de
-- mot ; balises, annotations et commentaires sont traversés comme dans
-- lowerFirstWord.
firstWordHasNotes = (body) ->
    i = 1
    started = false
    while i <= #body
        c = body\sub i, i
        if CLOSING[c] or c == "%"
            close = c == "%" and "\n" or CLOSING[c]
            stop = body\find close, i, true
            return true if c == "(" and started and stop
            i = (stop or #body) + 1
        else
            letter, n = letterAt body, i
            if letter
                started = true
                i += n
            elseif started and c\match "%s"
                return false
            else
                i += 1
    false

-- Premier mot du corps, capitales de lettrine abaissées après sa première
-- lettre : GregoBase grave « CHri(f)ste » pour que le C seul porte la
-- lettrine ; quand `withoutInitial` la supprime, le H resterait une capitale
-- isolée (« CHriste, Fili Dei vivi »). Le LU imprime la reprise en minuscules
-- (« Christe, Fili Dei vivi », LU 1961 pp. 229-230, répons brefs de Prime).
-- Groupes de notes `(…)`, balises `<…>`, annotations `[…]` et commentaires
-- `%…` sont traversés sans être touchés ; une espace termine le premier mot,
-- donc les mots suivants (et les noms propres du texte) gardent leur casse.
lowerFirstWord = (body) ->
    return body unless firstWordHasNotes body
    out = {}
    i = 1
    first = true
    while i <= #body
        c = body\sub i, i
        if c == "<" or c == "(" or c == "[" or c == "%"
            close = c == "%" and "\n" or CLOSING[c]
            stop = body\find close, i, true
            stop = #body unless stop
            out[#out + 1] = body\sub i, stop
            i = stop + 1
            continue
        letter, n = letterAt body, i
        if letter
            if first
                first = false
                out[#out + 1] = letter
            else
                out[#out + 1] = lowerLetter letter
            i += n
            continue
        if not first and c\match "%s"
            out[#out + 1] = body\sub i
            break
        out[#out + 1] = c
        i += 1
    table.concat out

-- GABC d'une pièce courte (bénédiction, versicule) : jamais de lettrine.
-- gabc_engine lit `initial-style` dans l'en-tête (avant le premier %%) et en
-- fait la hauteur de la lettrine (0 = aucune, 1/2 = lignes) ; sans en-tête le
-- défaut est 1. Une bénédiction ou un versicule n'est pas l'incipit d'une
-- pièce : la lettrine y est un défaut de mise en page (constaté sur la
-- bénédiction 900207 des Complies). La valeur existante est remplacée sur
-- place, sinon la ligne est ajoutée en fin d'en-tête. Un GABC sans %% reçoit
-- un en-tête minimal : la ligne seule serait lue comme notation.
--
-- Sans lettrine, les capitales qu'elle portait dans le premier mot restent :
-- elles sont abaissées (lowerFirstWord) en même temps.
withoutInitial = (gabc) ->
    return gabc unless gabc
    source = tostring gabc
    has_header = (source\match "^[ \t]*%%") or (source\match "\n[ \t]*%%")
    return "initial-style: 0;\n%%\n" .. lowerFirstWord(source) unless has_header
    out = {}
    body = {}
    in_header = true
    replaced = false
    for line in (source .. "\n")\gmatch "([^\n]*)\n"
        if in_header and (line\match "^[ \t]*%%+[ \t\r]*$")
            out[#out + 1] = "initial-style: 0;" unless replaced
            out[#out + 1] = line
            replaced = true
            in_header = false
        elseif in_header and (line\match "^[ \t]*initial%-style[ \t]*:")
            unless replaced
                out[#out + 1] = "initial-style: 0;"
                replaced = true
        elseif in_header
            out[#out + 1] = line
        else
            body[#body + 1] = line
    out[#out + 1] = lowerFirstWord(table.concat body, "\n") if #body > 0
    table.concat out, "\n"

psalmodia.withoutInitial = withoutInitial

-- ---------------------------------------------------------------------------
-- Reprise d'une antienne : la seconde gravure du même chant dans la même
-- heure. Le LU n'imprime l'astérisque d'intonation et la terminaison EUOUAE
-- qu'à la première occurrence : « The asterisk after the opening words of the
-- antiphons shows how far the intonation continues » (LU 1961 p. LXI), et
-- l'EUOUAE ne sert qu'à indiquer le ton du psaume. La reprise garde le corps
-- entier et finit sur sa double barre normale ; rien d'autre ne change.
-- ---------------------------------------------------------------------------

-- En-tête (champs puis ligne %%) et corps. L'astérisque des références
-- bibliographiques de l'en-tête ne doit jamais partir.
headerAndBody = (source) ->
    for pat in *{ "\n[ \t]*%%[ \t]*\n", "^[ \t]*%%[ \t]*\n",
        "\n[ \t]*%%[ \t]*$", "^[ \t]*%%[ \t]*$" }
        first, last = source\find pat
        return source\sub(1, last), source\sub(last + 1) if first
    cut = source\find "%%", 1, true
    return source\sub(1, cut + 1), source\sub(cut + 2) if cut
    "", source

-- Signes d'office gravés : ℣./℟. ---------------------------------------------
-- Le texte non chanté rend les glyphes ℣./℟. (U+2123/U+211F, text.moon). Les
-- GABC, eux, mélangent <sp>V/</sp>/<sp>R/</sp> (souvent en capitales, parfois
-- <sp>r/</sp>), les mêmes lettres nues V./R./r. et déjà les caractères
-- Unicode. On normalise tout en notation GABC standard <sp>V/</sp>. et
-- <sp>R/</sp>. : le moteur gabc dessine le signe d'office lui-même (glyphe
-- ℣/℟ de la police du texte s'il existe, sinon V/R barré), dans le rouge
-- rubrical.
LABEL_V = "<sp>V/</sp>."
LABEL_R = "<sp>R/</sp>."

labelFor = (letter) ->
    (tostring(letter)\lower! == "v") and LABEL_V or LABEL_R

-- Étiquette de genre en tête du corps : l'Antiphonarium O.P. écrit
-- « <i>Ant.</i>() » avant la première syllabe (24 chants de la base
-- exportée). Ce n'est pas une parole : le moteur la grave comme première
-- syllabe et la prend pour la lettrine (« A » de « nt. Exsultávit »). Elle
-- part avec son groupe de notes vide, après la clé.
stripGenreLabel = (body) ->
    prefix, rest = body\match "^(%s*%b()%s*)(.*)$"
    unless prefix
        prefix, rest = "", body
    for pattern in *{ "^<i>%s*Ant%.%s*</i>%s*%(%)%s*",
        "^<i>%s*Ant%.%s*</i>%s*", "^Ant%.%s*%(%)%s*" }
        rest = rest\gsub pattern, ""
    prefix .. rest

-- Toutes les écritures d'un signe d'office deviennent <sp>V/</sp>./<sp>R/</sp>.
normalizeOfficeLabels = (gabc) ->
    return gabc unless gabc
    header, body = headerAndBody tostring gabc
    body = stripGenreLabel body
    -- Le `$` éventuel (échappement GABC d'un ℣/℟ littéral) tombe avec le
    -- signe : laissé devant `<sp>`, il échapperait le `<` et casserait la balise.
    body = body\gsub "%$?℣%.?", LABEL_V
    body = body\gsub "%$?℟%.?", LABEL_R
    body = body\gsub "<sp>%s*([VvRr])%s*/?%s*</sp>%.?", labelFor
    body = body\gsub "([VvRr])/%.", labelFor
    -- Groupe de notes vide écrit « ( ) » juste après le signe : le rendu le
    -- perd (Converte nos, 900205, ℣ disparaissait) ; « () » le garde.
    body = body\gsub "(<sp>[VR]/</sp>%.%s*)%( %s*%)", "%1()"
    header .. body

psalmodia.normalizeOfficeLabels = normalizeOfficeLabels

-- Signe d'office donné par le texte DO : ℣ pour une ligne V., ℟ pour R.
-- Rien d'autre n'est déduit (ni le genre, ni le contenu latin).
officeLabel = (text) ->
    s = tostring text or ""
    return "℣" if s\match "^%s*[Vv]%."
    return "℟" if s\match "^%s*[Rr]%."
    nil

psalmodia.officeLabel = officeLabel

-- Texte de la première syllabe gravée : ce qui suit la clé et précède le
-- premier groupe de notes.
firstSyllable = (body) ->
    rest = body\gsub "^%s*%b()%s*", ""
    rest\match("^(.-)%([^%)]*%)") or rest

-- Vrai si la première syllabe porte déjà un signe d'office, quelle que soit
-- son écriture (les balises de style ouvrantes sont sautées).
hasOfficeLabel = (body) ->
    first = firstSyllable body
    while true
        stripped = first\gsub "^%s*<[cbi]>%s*", ""
        break if stripped == first
        first = stripped
    return true if first\match "^%s*[℣℟]"
    return true if first\match "^%s*<sp>%s*[VvRr]%s*/?%s*</sp>"
    (first\match "^%s*[VvRr]%.") != nil

-- Vrai si la pièce ouvre sur une lettrine : en-tête qui ne la supprime pas
-- (initial-style: 0) et première syllabe commençant par une lettre (exsurge
-- grave une lettrine de tout premier caractère alphabétique, majuscule ou
-- non : il le met en capitale).
hasInitial = (header, body) ->
    return false if header\match "initial%-style%s*:%s*0%s*;"
    first = (firstSyllable body)\gsub "<[^>]->", ""
    (first\match "^%s*%a") != nil

-- Ajoute <sp>V/</sp>./<sp>R/</sp>. en tête du corps si le GABC n'en porte pas
-- déjà un : le signe vient du texte DO (officeLabel), jamais du contenu.
-- Insertion après la clé, sur la première syllabe, comme Ad(h)ju... des GABC
-- de la base. Jamais devant une lettrine : le signe n'est pas une syllabe
-- latine et prendrait la place de l'initiale (Incipit « Deus in adjutórium »
-- perdait son D ; le ℟. de « Dómine ad adjuvándum » est dans le GABC).
ensureOfficeLabel = (gabc, label) ->
    return gabc unless gabc and label
    -- officeLabel rend le glyphe (« ℣ ») : le signe inséré est sa notation
    -- GABC normalisée, <sp>V/</sp>.
    label = normalizeOfficeLabels tostring label
    header, body = headerAndBody tostring gabc
    return gabc if hasOfficeLabel body
    return gabc if hasInitial header, body
    prefix, rest = body\match "^(%s*%b()%s*)(.*)$"
    unless prefix
        prefix, rest = "", body
    header .. prefix .. label .. " " .. rest

psalmodia.ensureOfficeLabel = ensureOfficeLabel

-- Syllabes du corps : texte lyrique précédant chaque groupe de notes
-- (balises retirées, lettres seules, minuscules) et position de ce texte.
lyricSyllables = (body) ->
    syllables = {}
    pos = 1
    while true
        open = body\find "(", pos, true
        break unless open
        close = body\find ")", open + 1, true
        break unless close
        text = body\sub pos, open - 1
        text = text\gsub "<[^>]->", ""
        word = text\gsub "[^%a]", ""
        word = word\lower!
        syllables[#syllables + 1] = { start: pos, word: word } if word != ""
        pos = close + 1
    syllables

EUOUAE_LYRIC = { "e", "u", "o", "u", "a", "e" }

-- Début de l'EUOUAE finale : dernière balise <eu>, sinon les six dernières
-- syllabes E-u-o-u-a-e (même lecture que gabc_tones.euouae_tokens, mais on
-- garde la position pour pouvoir couper).
euouaeStart = (body) ->
    tagged = nil
    for found in body\gmatch "()<eu>"
        tagged = found
    return tagged if tagged
    syllables = lyricSyllables body
    return nil if #syllables < 6
    first = #syllables - 5
    for i = 1, 6
        return nil if syllables[first + i - 1].word != EUOUAE_LYRIC[i]
    syllables[first].start

-- Fin sur la double barre normale : si le corps en contient encore une, on
-- s'arrête après son groupe (un signe ou une rubrique qui suivait l'EUOUAE
-- s'en va avec elle) ; sinon on la met, en remplaçant la barre simple qui ne
-- servait qu'à séparer l'EUOUAE.
finishAtDoubleBar = (body) ->
    last = nil
    for pos in body\gmatch "()::"
        last = pos
    if last
        close = body\find ")", last + 1, true
        return body\sub(1, close) if close
    body = body\gsub "%s+$", ""
    replaced = body\gsub "%(([:;,]?)%)$", "(::)"
    return replaced if replaced != body
    body .. " (::)"

-- Astérisque d'intonation : `*` (parfois groupé `{*}` ou dans <sp>…</sp>) et
-- son équivalent monastique <v>\greheightstar</v>. Rien d'autre ne part : les
-- barres qui l'accompagnent restent.
withoutIntonationStar = (body) ->
    body = body\gsub "<v>\\greheightstar</v>", ""
    body = body\gsub "%{%*%}", ""
    body\gsub "%*", ""

-- GABC d'une antienne reprise : corps seul, sans astérisque d'intonation ni
-- EUOUAE, finissant sur la double barre. La première occurrence garde tout.
-- Une pièce réelle peut porter plusieurs EUOUAE à la suite (id 19601) : la
-- boucle les retire toutes, ce qui rend aussi la fonction idempotente.
antiphonRepeat = (gabc) ->
    return gabc unless gabc
    header, body = headerAndBody tostring gabc
    while true
        start = euouaeStart body
        break unless start
        body = finishAtDoubleBar body\sub(1, start - 1)
    header .. withoutIntonationStar body

psalmodia.antiphonRepeat = antiphonRepeat

-- ---------------------------------------------------------------------------
-- Queue pascale « T. P. Allelúia » d'une antienne (LU 1961) : hors du temps
-- pascal, l'antienne s'arrête à la barre qui précède « T. P. » ; au temps
-- pascal, elle est chantée, sans le libellé « T. P. ».
-- ---------------------------------------------------------------------------

-- Groupe réduit à des barres et à leurs modificateurs (`(::)`, `(:)`,
-- `(::Z-)`) : c'est la barre qui précède le marqueur et qui part avec lui.
isBarGroup = (group) ->
    content = group\match "^%((.*)%)$"
    return false unless content
    return false unless content\match "[:;,]"
    (content\match "^[%s:;,.%-%+Zz]*$") != nil

-- Dernier libellé marqueur d'une queue pascale : « T. P. » seulement. Un
-- répons peut porter plusieurs marqueurs (« Extra T. P. » avant la doxologie,
-- puis « T. P. » final) : seul le dernier compte. « Extra T. P. » introduit la
-- partie chantée HORS temps pascal : s'il est le dernier marqueur, il n'y a
-- pas de queue pascale. Formes réelles de la base : `<i>T. P.</i>`,
-- `<i>T. P.:</i>`, `<i>T. P. :</i>`, `<i>Extra T. P.</i>`.
findPaschalLabel = (source) ->
    found = nil
    for start, label, stop in source\gmatch "()<i%s*>([^<]*)</i%s*>()"
        if label\match "^%s*Extra%.?%s+T%.%s*P%.%s*[:%.]?%s*$"
            found = nil
        elseif label\match "^%s*T%.%s*P%.%s*[:%.]?%s*$"
            found = { :start, :stop }
    found

-- Queue pascale d'un GABC : hors du temps pascal, tout part depuis le
-- marqueur (barre comprise) et l'antienne se termine sur `(::)` ; au temps
-- pascal, seul le libellé « T. P. » est retiré. L'EUOUAE finale suit la queue
-- et est conservée telle quelle : elle donne le ton du psaume et doit suivre
-- l'antienne coupée. Sans marqueur, le GABC est rendu inchangé.
paschalTail = (gabc, paschal) ->
    return gabc unless gabc
    source = tostring gabc
    marker = findPaschalLabel source
    return source unless marker
    before = source\sub 1, marker.start - 1
    after = source\sub marker.stop + 1
    if paschal
        -- Le libellé seul part ; l'espace qui le séparait du texte suivant
        -- est déjà celui d'avant quand il en restait un.
        after = after\gsub "^%s+", "" if before\match "%s$"
        return before .. after
    euouae_start = euouaeStart after
    euouae = euouae_start and after\sub(euouae_start) or ""
    head = before\gsub "%s+$", ""
    head = head\gsub "(%s*)(%b())(%s*)$", (space, group, trail) ->
        if isBarGroup group
            ""
        else
            space .. group .. trail
    head = head\gsub "%s+$", ""
    if (head\match "(%(%s*[:;,.%-%+Zz]*%s*%))$")
        head = head\gsub "%(%s*[:;,.%-%+Zz]*%s*%))$", "(::)"
    else
        head ..= " (::)"
    if euouae != ""
        head .. " " .. euouae
    else
        head

psalmodia.isBarGroup = isBarGroup
psalmodia.findPaschalLabel = findPaschalLabel
psalmodia.paschalTail = paschalTail

-- ---------------------------------------------------------------------------
-- Répons brefs : un seul GABC à partir des segments de lookup_responsory
-- ---------------------------------------------------------------------------
-- Un répons bref (R.br.) se grave d'un seul tenant, comme In manus tuas aux
-- Complies (LU 1961 pp. 269-270) : corps avec sa médiante, reprise du chœur,
-- verset, reprise de la seconde moitié, Gloria, reprise du corps. La base le
-- découpe en parties (response_parts/segments) ; gravées séparément, elles
-- donnent une portée par partie, chacune avec sa clef et sa demi-barre
-- initiale, et sans signe ℣./℟. On les recolle ici en un seul GABC :
--   * la première partie garde seule l'en-tête et la clef ;
--   * chaque partie suivante perd sa clef, sa barre de tête et sa marque de
--     fin ;
--   * une barre (::) sépare deux parties ;
--   * le signe d'office de chaque partie est celui de sa ligne DO (℣ pour le
--     verset et le Gloria, ℟ pour les reprises).
-- Aucune mélodie n'est inventée : chaque partie grave son segment. La
-- première reprise du corps n'a pas d'entrée propre au plan (le R. qui suit
-- le R.br. appartient au groupe « corpus ») : elle réemploie le segment du
-- corps, comme la reprise finale.

-- Groupe GABC sans parole : clef, barre, custos, groupe vide ou marque de fin.
isDecorationGroup = (group) ->
    content = group\match "^%((.*)%)$"
    return false unless content
    return true if isBarGroup group
    return true if content\match "^%s*$"
    return true if content\match "^%s*[cf]b?%d%s*$"
    return true if content\match "^%s*[a-mA-M]%+%s*$"
    (content\match "^%s*[Zz]%s*$") != nil

stripLeadingDecoration = (body) ->
    body = body\gsub "^%s+", ""
    while true
        group, rest = body\match "^(%b())(.*)$"
        break unless group and isDecorationGroup group
        body = rest\gsub "^%s+", ""
    body

stripTrailingDecoration = (body) ->
    body = body\gsub "%s+$", ""
    while true
        head, group = body\match "^(.-)%s*(%b())%s*$"
        break unless group
        content = group\match "^%((.*)%)$"
        break unless content and (content\match "^%s*$" or
            content\match "^%s*[Zz]%s*$" or content\match "^%s*[a-mA-M]%+%s*$")
        body = head\gsub "%s+$", ""
    body

endsWithBar = (body) ->
    _, group = body\match "^(.-)%s*(%b())%s*$"
    group and isBarGroup group

RESPONSORY_LABELS =
    versus: LABEL_V
    gloria: LABEL_V
    repetitio: LABEL_R
    corpus: LABEL_R

psalmodia.RESPONSORY_LABELS = RESPONSORY_LABELS

-- L'astérisque de médiante n'a de sens qu'à l'intérieur du corps : à la
-- jonction entre deux parties, celui que la base laisse en tête ou en queue
-- de segment part (« *(::) » à la fin du verset de Prime du 2026-12-14,
-- « Christe, Fili Dei vivi », gravé avant le ℟. de la reprise ; « *() » au
-- début de certaines reprises). En queue, la barre qui le suit reste le
-- séparateur (::) de la jonction ; en tête, elle part avec lui. Seule la
-- médiante intérieure du corps et de sa reprise complète est conservée.
stripJunctionStar = (body) ->
    body = body\gsub "%s*%*%s*$", ""
    head, group = body\match "^(.-)%s*%*%s*(%b())%s*$"
    if group and isBarGroup group
        body = (head\gsub "%s+$", "") .. " " .. group
    if body\match "^%s*%*"
        body = stripLeadingDecoration (body\gsub "^%s*%*%s*", "")
    body

-- Ajoute une partie au GABC en cours ; false si son corps est vide.
appendResponsoryPart = (out, gabc, label) ->
    _, body = headerAndBody withoutInitial gabc
    body = stripJunctionStar stripTrailingDecoration stripLeadingDecoration body
    return false unless body\match "%S"
    if label and not hasOfficeLabel body
        body = label .. " " .. body
    last = out[#out]
    out[#out] = last .. " (::)" unless endsWithBar last
    out[#out + 1] = body
    true

-- Texte lyrique d'un corps GABC : groupes de notes, balises et commentaires
-- retirés, le contenu des accolades « {ia} » conservé.
gabcLyricText = (body) ->
    out = {}
    i = 1
    while i <= #body
        c = body\sub i, i
        if c == "(" or c == "<" or c == "[" or c == "%"
            close = c == "%" and "\n" or CLOSING[c]
            stop = body\find close, i + 1, true
            i = (stop or #body) + 1
        elseif c == "{" or c == "}"
            i += 1
        else
            out[#out + 1] = c
            i += 1
    table.concat out

-- Normalisation de comparaison (mêmes replis que gabc_norm : accents, æ/œ,
-- j/i, v/u, xpist) : sert à reconnaître une amorce de reprise.
normalizeWords = (text) ->
    s = foldLatin text
    s = s\gsub "ae", "e"
    s = s\gsub "oe", "e"
    s = s\gsub "j", "i"
    s = s\gsub "v", "u"
    s = s\gsub "xpist", "christ"
    s = s\gsub "[^a-z0-9]+", " "
    s = s\gsub "^%s+", ""
    (s\gsub("%s+$", ""))\gsub "%s+", " "

-- Certains versets de la base finissent, après leur première « (::) », par
-- l'amorce de la reprise qui suit (chant 16479 : « <sp>+</sp> Quóniam. »).
-- Quand cette amorce est, une fois normalisée, un début de la reprise, elle
-- est retirée ; sinon le GABC n'est pas touché.
stripRepeatIncipit = (gabc, repeat_text) ->
    return gabc unless gabc and repeat_text
    header, body = headerAndBody tostring gabc
    pos = body\find "(::)", 1, true
    return gabc unless pos
    incipit = normalizeWords gabcLyricText body\sub(pos + 4)
    return gabc if incipit == ""
    repeat_norm = normalizeWords repeat_text
    return gabc unless repeat_norm == incipit or
        repeat_norm\sub(1, #incipit) == incipit
    header .. body\sub 1, pos + 3

-- Assemble les parties d'un répons rendues par lookup_responsory en un seul
-- GABC continu. Par défaut (répons bref), le corps est répété après lui-même
-- par le chœur ; `repeat_corpus = false` ne le répète pas (grand répons de
-- Matines, dont la reprise est une partie distincte du plan). Renvoie nil si
-- une partie manque : une pièce incomplète ne doit pas faire disparaître les
-- lignes qu'elle ne grave pas (elles restent en texte par le chemin partie
-- par partie).
responsoryGabc = (parts, repeat_corpus = true) ->
    return nil unless parts and #parts > 0
    for part in *parts
        return nil unless part.gabc and (tostring(part.gabc)\match "%S")
    header, body = headerAndBody parts[1].gabc
    body = stripTrailingDecoration body
    return nil unless body\match "%S"
    out = { header, body }
    seen_corpus = false
    for i, part in ipairs parts
        if i > 1
            gabc = part.gabc
            nxt = parts[i + 1]
            if part.kind == "versus" and nxt and
                (nxt.kind == "repetitio" or nxt.kind == "corpus")
                gabc = stripRepeatIncipit gabc, nxt.text
            return nil unless appendResponsoryPart out, gabc, RESPONSORY_LABELS[part.kind]
        if repeat_corpus and part.kind == "corpus" and not seen_corpus
            seen_corpus = true
            return nil unless appendResponsoryPart out, part.gabc, LABEL_R
    table.concat out, " "

psalmodia.responsoryGabc = responsoryGabc

-- Lignes V./R. qui ne sont PAS des versicules à noter : répons courts,
-- oraisons, leçons et capitules restent en texte (recit.md, « Restent en
-- texte »).
is_plain_response = (line) ->
    -- Lua n'a PAS d'alternance `|` dans ses motifs : trois tests séparés.
    return true if (line\match "^R%. Deo grátias") or (line\match "^R%. Amen") or (line\match "^R%. Et cum spíritu tuo")
    return true if line\match "^[vr]%. "
    false

-- Deus in adjutorium de l'Officium Capituli de Prime (LU 1961 p. 233) :
-- « This Versicle and its Response are said three times. Then : Gloria
-- Patri… ». Le Liber n'en donne aucune notation (contrairement à l'Incipit
-- de tête d'heure, une seule paire) : une paire encadrée, à deux lignes, par
-- une autre paire est une répétition et reste en texte. Sans cela chaque
-- répétition gravait l'Incipit entier, Gloria et Alléluia (ou Laus tibi)
-- compris.
repeated_deus = (lines, i, ctx) ->
    for k in *{ i - 2, i + 2 }
        other = lines[k]
        if other
            other_key = fixedKey other, ctx
            return true if other_key and (other_key\match "^deus")
    false

units = (text) ->
    ctx = context text
    hour_ctx = hourContexts text
    blocks = [b for b in (text .. "\n\n")\gmatch "(.-)\n\n" when b\match "%S"]
    out = {}
    hora = nil
    section = nil
    antiphon = nil
    psalm_n = 0
    canticle = false
    bi = 0
    pending_resp = nil
    for block in *blocks
        lines = [line for line in block\gmatch "[^\n]+"]
        continue if #lines == 0
        bi += 1
        -- « R. » final d'un répons dont le Gloria terminait le bloc précédent :
        -- il appartient encore au répons (comme dans cantus.units).
        start = 1
        if pending_resp
            first_line = lines[1]
            if first_line and (first_line\match "^R%. ") and pending_resp.responses[first_line]
                -- Sauter, sans retirer : les unités suivantes gardent leurs indices.
                start = lines[2] == "_" and 3 or 2
            pending_resp = nil
        i = start
        while i <= #lines
            line = lines[i]
            hname = line\match "^%-%-%- (.+) %-%-%-$"
            if hname
                hora = hname == "Vesperæ" and "Vespera" or hname
                ctx = hour_ctx[hora] or ctx
                ctx.hora = hora
                i += 1
                continue
            sname = line\match "^%[(.+)%]$"
            if sname
                section = sname
                i += 1
                continue
            ant = line\match "^Ant%. (.+)$"
            if ant
                antiphon = ant
                i += 1
                continue
            if (line\match "^!Psalmus") or (line\match "^!Canticum")
                psalm_n = 0
                canticle = ((line\match "^!Canticum") != nil) or (((section or "")\match "^Canticum") != nil)
                i += 1
                continue

            -- Capitule (toutes les Heures sauf Matines, Codex n. 240) : la
            -- ligne du chapitre, avec ou sans « v. », suivie de la réponse
            -- « R. Deo grátias. ». Une seule unité : le GABC généré porte le
            -- chapitre ET sa réponse, et la ligne R. est retirée du texte
            -- quand la pièce est gravée (`extra`).
            if ((section or "")\match "^Capitulum") and lines[i + 1] and
                (lines[i + 1]\match "^R%. Deo grátias")
                out[#out + 1] = {
                    :hora
                    genre: "capitulum"
                    text: line .. "\n" .. lines[i + 1]
                    :section
                    extra: { { block: bi, first: i + 1, last: i + 1 } }
                    block: bi
                    first: i
                    last: i
                }
                i += 2
                continue

            -- Leçon brève des Complies : la leçon, sa conclusion « Tu
            -- autem… » et la réponse « R. Deo grátias. » forment une seule
            -- pièce (le GABC généré les comprend toutes) ; les deux lignes
            -- suivantes sont donc retirées du texte quand la pièce est
            -- gravée. `extra` n'est appliqué que si le chant est rendu.
            if hora == "Completorium" and section == "Lectio brevis" and
                (line\match "^v%. ") and lines[i + 1] and (lines[i + 1]\match "^V%. Tu autem")
                body = { line }
                extra = {}
                k = i + 1
                while k <= #lines and ((lines[k]\match "^V%. Tu autem") or (lines[k]\match "^R%. Deo grátias"))
                    body[#body + 1] = lines[k]
                    extra[#extra + 1] = { block: bi, first: k, last: k }
                    k += 1
                out[#out + 1] = {
                    :hora
                    genre: "lectio_brevis"
                    text: table.concat body, "\n"
                    :section
                    :extra
                    block: bi
                    first: i
                    last: i
                }
                i = k
                continue

            -- Lignes d'un répons (R.br. ou grand répons de Matines) : elles
            -- appartiennent au chant du répons, rendu par la passe cantus
            -- (response_parts/segments) ; le pointage de psaume ne doit pas
            -- les prendre pour des versicules ni pointer son Gloria sur le
            -- ton du psaume (Complies du 2026-12-07 ; grands répons de
            -- Matines). La reconnaissance est celle de cantus.moon.
            if cantus.is_resp_start lines, i
                got = cantus.collect_responsory lines, i
                gloria_group, versus_group, repetitio_group = nil, nil, nil
                for g in *got.groups
                    gloria_group = g if g.kind == "gloria"
                    versus_group = g if g.kind == "versus"
                    repetitio_group = g if g.kind == "repetitio" and not repetitio_group
                base_last = nil
                if repetitio_group and versus_group
                    base_last = repetitio_group.first
                    while lines[base_last + 1] and
                        ((lines[base_last + 1]\sub(1, 1) == "*") or lines[base_last + 1] == "_")
                        base_last += 1
                elseif versus_group
                    base_last = versus_group.last
                skip_last = base_last or (i - 1)
                if got.gloria and gloria_group and gloria_group.first == (base_last or gloria_group.first - 1) + 1
                    skip_last = gloria_group.last
                    nxt = lines[skip_last + 1]
                    if nxt and (nxt\match "^R%. ")
                        skip_last += 1
                    elseif skip_last >= #lines
                        pending_resp = { responses: got.responses }
                elseif not base_last
                    last_group = got.groups[#got.groups]
                    skip_last = last_group and last_group.last or (i - 1)
                i = math.max(i, skip_last + 1)
                continue

            verse = verse_line line
            if verse and antiphon
                psalm_n += 1
                out[#out + 1] = {
                    :hora
                    genre: canticle and "canticle_versus" or "psalm_versus"
                    text: line
                    :antiphon
                    verse_index: psalm_n
                    verse_number: verse_number(line)
                    :canticle
                    :section
                    day_name: ctx.day_name
                    rank_name: ctx.rank
                    block: bi
                    first: i
                    last: i
                    ctx_key: fixedKey(line, ctx)
                }
                i += 1
                continue

            -- Gloria Patri / Sicut erat d'un psaume : même ton, texte pointé.
            if (line\match "^V%.? Glória Patri") or (line\match "^R%. Sicut erat")
                if antiphon and psalm_n > 0
                    out[#out + 1] = {
                        :hora
                        genre: "gloria"
                        text: line
                        :antiphon
                        verse_index: 0
                        :canticle
                        :section
                        day_name: ctx.day_name
                        block: bi
                        first: i
                        last: i
                    }
                i += 1
                continue

            key = fixedKey line, ctx
            if key
                -- LU 1961 p. 233 (Prime, Officium Capituli) : le Deus in
                -- adjutorium y est dit trois fois sans notation. Ses paires
                -- répétées restent en texte (le Gloria qui suit aussi) ;
                -- seul l'Incipit de tête d'heure, une paire, est gravé.
                if (key\match "^deus") and repeated_deus lines, i, ctx
                    i += 1
                    continue
                -- Une formule dont le GABC contient déjà sa réponse : on ne
                -- grave qu'une image et on retire la ligne R. suivante.
                whole = key == "deus_festal" or key == "deus_simple" or
                    key == "domine_labia" or key == "benedicamus_advent" or
                    key == "benedicamus_minor" or key == "benedicamus_1" or
                    key == "benedicamus_2" or key == "benedicamus_3" or
                    key == "benedicamus_1_laudes" or key == "benedicamus_2_laudes" or
                    key == "benedicamus_3_laudes" or key == "benedicamus_feria" or
                    key == "benedicamus_pascha" or key == "benedicamus_completorium" or
                    key == "fidelium_animae" or key == "dominus_vobiscum" or
                    key == "converte_nos" or key == "noctem_quietam"
                extra = {}
                unit_text = line
                if (whole or key == "adjutorium_nostrum") and
                    lines[i + 1] and lines[i + 1]\match "^R%. "
                    extra[#extra + 1] = { block: bi, first: i + 1, last: i + 1 }
                    -- L'Adjutorium nostrum est noté avec sa réponse sur une
                    -- seule image (forme de l'utilisateur, 2026-12-08 ; le
                    -- GABC de l'Office est le même à toutes les heures, et le
                    -- LU le note à Prime p. 234 comme aux Complies p. 262) :
                    -- la ligne R. entre dans le texte de l'unité.
                    if key == "adjutorium_nostrum"
                        unit_text = line .. "\n" .. lines[i + 1]
                incipit_ending = nil
                if whole and key\match "^deus"
                    -- Le GABC de l'Incipit contient déjà Gloria/Sicut erat
                    -- et l'Alléluia (ou « Laus tibi ») qui suivent. La fin
                    -- lue ici permet de ne graver que la variante du jour
                    -- (Avent : Alléluia ; Septuagésime–Carême : Laus tibi).
                    for j = i + 2, math.min(i + 4, #lines)
                        nxt = lines[j]
                        -- Prime retire les étiquettes V./R. de son Gloria
                        -- (buildPrimaPreview, stripV) : la ligne y est nue,
                        -- « Glória Patri… », et doit partir comme les autres.
                        if (nxt\match "^[vr]%.%s*Glória Patri") or (nxt\match "^Glória Patri") or
                            (nxt\match "^[vr]%. Allelúja") or
                            (nxt\match "^[vr]%. Laus tibi") or (nxt\match "^Sicut erat")
                            extra[#extra + 1] = { block: bi, first: j, last: j }
                        if nxt\match "^[vr]%. Allelúja"
                            incipit_ending = "alleluia"
                        elseif nxt\match "^[vr]%. Laus tibi"
                            incipit_ending = "laus"
                -- Le GABC romain du Benedicamus peut réunir le Fidélium qui
                -- suit (chant 9847, LU p. 240) : quand la ligne V. Fidélium
                -- est présente et sera gravée à part (fidelium_animae), le
                -- Benedicamus doit en être coupé, sinon deux gravures de la
                -- même ligne. Sans cette ligne, la partie incluse reste.
                cut_fidelium = false
                if key\match "^benedicamus"
                    j = i + 1
                    j += 1 if lines[j] and lines[j]\match "^R%. "
                    cut_fidelium = lines[j] != nil and (lines[j]\match "^V%.? Fidélium ánim") != nil
                out[#out + 1] = {
                    :hora
                    genre: "fixed"
                    :key
                    text: unit_text
                    :section
                    :extra
                    :incipit_ending
                    cut_fidelium: cut_fidelium or nil
                    block: bi
                    first: i
                    last: i
                }
                -- Le GABC de « Dómine, exáudi » ne contient pas sa réponse :
                -- la ligne R. suivante doit être gravée sur le ton du versicule
                -- (ton simple, LU p. 119), sinon elle reste en texte (Vêpres 06-12).
                if key == "domine_exaudi" and lines[i + 1] and lines[i + 1]\match "^R%. "
                    out[#out + 1] = {
                        :hora
                        genre: "versicle_response"
                        key: "domine_exaudi"
                        text: lines[i + 1]
                        :section
                        day_name: ctx.day_name
                        rank_name: ctx.rank
                        block: bi
                        first: i + 1
                        last: i + 1
                    }
                i += 1
                continue

            -- Versicule propre du jour : V. suivi d'un R. court, ni réponse
            -- liturgique déjà notée, ni leçon, ni oraison (laissées en texte).
            if (line\match "^V%. ") and lines[i + 1] and (lines[i + 1]\match "^R%. ")
                nxt = lines[i + 1]
                unless is_plain_response(nxt) or #line > 160 or #nxt > 160
                    -- Custódi nos (LU p. 270) : le GABC 900203/900204 porte
                    -- aussi la réponse « R. Sub umbra… » ; une seule image
                    -- remplace les deux lignes (la réponse est retirée du
                    -- texte par `extra`).
                    if versicleId line
                        out[#out + 1] = {
                            :hora
                            genre: "versicle"
                            key: "versicle"
                            text: line
                            :section
                            day_name: ctx.day_name
                            rank_name: ctx.rank
                            block: bi
                            first: i
                            last: i
                            extra: { { block: bi, first: i + 1, last: i + 1 } }
                        }
                        i += 2
                        continue
                    for j = i, i + 1
                        out[#out + 1] = {
                            :hora
                            genre: "versicle"
                            key: "versicle"
                            text: lines[j]
                            :section
                            day_name: ctx.day_name
                            rank_name: ctx.rank
                            block: bi
                            first: j
                            last: j
                        }
            i += 1
    out

-- Remplace les lignes d'unités par des jetons ; chant(u) renvoie du HTML,
-- nil (ligne inchangée) ou "" (ligne supprimée). Le préfixe distinct évite
-- toute collision avec les jetons des antiennes/hymnes/répons.
replace = (text, chant) ->
    cantus.replaceUnits text, units(text), chant, "\1psalmodia:"

-- HTML du texte pointé : segments {text, role}, role = accent | prep | nil.
-- `number` (facultatif) est le numéro de verset de l'Office simple, rendu dans
-- le même <span class="w"> et à la même place, avant le premier mot.
pointedHtml = (segments, escape, number) ->
    esc = escape or (s) -> s
    out = {}
    for seg in *segments
        s = esc(seg.text or "")
        if seg.role == "accent"
            out[#out + 1] = "<b>#{s}</b>"
        elseif seg.role == "prep"
            out[#out + 1] = "<i>#{s}</i>"
        else
            out[#out + 1] = s
    prefix = number and "<span class=\"w\">#{esc number}</span> " or ""
    -- Un verset = un paragraphe : sans <p>, crengine collerait les versets
    -- pointés les uns aux autres en une seule masse de texte. La classe
    -- `psalm-verse` annule l'interligne entre versets d'un même psaume
    -- (OFFICE_CSS : p{margin-top:0.45em}), tout en gardant l'espace avant
    -- l'antienne ou le psaume suivant.
    "<p class=\"psalm-verse\">#{prefix}#{table.concat out}</p>"

psalmodia.units = units
psalmodia.replace = replace
psalmodia.pointedHtml = pointedHtml

-- ---------------------------------------------------------------------------
-- Formules fixes absentes de gabc_tones.FIXED, relevées dans GregoBase et
-- citées avec leur page de LU (recit.md, « Références mélodiques »). Le
-- moteur gabc ne les connaît pas : ce sont des données de l'Office, elles
-- appartiennent donc à breviarium. Les autres clés viennent de tones.fixed.
-- ---------------------------------------------------------------------------

FIXED = {
    benedicamus_1:
        id: 4567
        page: "LU p. 124 (Benedicamus Domino, I classe, I Vesperis)"
        gabc: [[(f3) BE(fc)ne(ef)di(f)cá(f)mus(f_e) Dó(fhF'Ef.)(,)(hif/ge/fgf.)(,)(hjI//F'hvG'EC'ef)mi(fe)no.(fhG'Ef.) (::)
<sp>R/</sp>. De(fc/ef)o(f_e) grá(fhF'Ef.)(,)(hif/ge/fgf.)(,)(hjI//F'hvG'EC'ef)ti(fe)as.(fhG'Ef.) (::)]]
    benedicamus_1_laudes:
        id: 612
        page: "LU p. 124 (Benedicamus Domino, I classe, ad Laudes) ; LA 1960 p. 59*"
        gabc: [[(c4) BE(j')ne(i)di(g')cá(h)mus(g.) Dó(ef!gvv//deDC.)(,)(jvIG'hg.ef!gvv//deDC.)(,)(cdefe)mi(dc)no.(c.) (::) (z-)
<sp>R/</sp>. De(jvIG'h)o(gv.ef!gvv//deDC.) (,) (jvIG'hg.ef!gvv//deDC.) (,) grá(cdefe)ti(dc)as.(c.) (::)]]
    benedicamus_2:
        id: 7866
        page: "LU p. 125 (Benedicamus Domino, II classe, I Vesperis)"
        gabc: [[(f3) BE(fe)ne(f)di(hg)cá(hiHF'E)mus(f.) (,) Dó(j_ijvIH'GF.ghf)mi(ef)no.(f.) (::) (Z-)
<sp>R/</sp>. De(fefhg/hiHF'E)o(f.) (,) grá(j_ijvIH'GF.ghf)ti(ef)as.(f.) (::)]]
    benedicamus_2_laudes:
        id: 10336
        page: "LU p. 125 (Benedicamus Domino, II classe, ad Laudes) ; LA 1960 p. 60*"
        gabc: [[(c4) BE(j)ne(hgh')di(ixi)cá(hvGF'g)mus(f.) (,) Dó(ixjkJH'ij./f!gwh/ih)mi(gf)no.(f.) (::) (Z-)
<sp>R/</sp>. De(j)o(ixhgh'ivH'GF'gf.0) (,) grá(ixjkJH'ij./f!gwh/ih)ti(gf)as.(f.) (::)]]
    benedicamus_3:
        id: 15698
        page: "LU p. 126 (Benedicamus Domino, III classe, ad vesperas)"
        gabc: [[(c4) BE(h)ne(g')di(h)cá(gf)mus(e_[oh:h][ll:1]d) Dó(gh!jvIH')mi(g)no.(h.) (::)
<sp>R/</sp>. De(h_ghvGF)o(e_[oh:h][ll:1]d) grá(gh!jvIH')ti(g)as.(h.) (::)]]
    benedicamus_3_laudes:
        id: 10172
        page: "LA 1960 p. 61* (Benedicamus Domino, III classe, ad Laudes)"
        gabc: [[(c4)
Be(ixfg@hi)ne(h)di(gh)cá(fe)mus(d) Dó(fvED'e)mi(cd)no.(d.) (::) <sp>R/</sp>. De(ixfg@hi)o(h/ghF'ED) grá(fvED'e)ti(cd)as.(d.) (::)]]
    benedicamus_feria:
        id: 15741
        page: "LA 1960 p. 62* (Benedicamus Domino, in Feriis extra Tempus Paschale)"
        gabc: [[(c4) BE(h')ne(h)di(h)cá(fh)mus(h.) Dó(gh)mi(g)no.(gvFE.) (::)
<sp>R/</sp>. De(h')o(h) grá(gh)ti(g)as.(gvFE.) (::)]]
    benedicamus_pascha:
        id: 8121
        page: "LU p. 127 (Benedicamus Domino, tempore Paschali)"
        gabc: [[(c3) BE(e)ne(g')di(h)cá(i)mus(i.) Dó(hi_/ji__ig.ivHG'FEfgf')mi(f)no.(e.) (::) (Z-)
<sp>R/</sp>. De(e.g!hwi)o(hi_/ji__ig.ivHG'FE) grá(fgf')ti(f)as.(e.) (::)]]
    fidelium_animae:
        id: 9847
        page: "LU p. 240 (Fidelium animæ, extrait du même GABC que le Benedicamus des heures mineures)"
        gabc: [[(c3) Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
    dominus_vobiscum:
        id: 4487
        page: "LU p. 98 (Dominus vobiscum, tonus festivus orationum)"
        gabc: [[(c3) DO(h)mi(h)nus(h) vo(h)bís(h)cum.(h.) (::)
<sp>R/</sp>. Et(h) cum(h) spí(h)ri(h)tu(h) tu(h)o.(h.) (::)]]
}

psalmodia.FIXED = FIXED

-- Le Benedicamus romain des heures mineures réunit dans la base le Fidélium
-- qui le suit (chant 9847, LU p. 240) : le même GABC porte les deux pièces.
-- Quand le port grave le Fidélium à part (pièce fidelium_animae, avec sa
-- lettrine), la partie incluse dans le Benedicamus doit être coupée, sinon la
-- même ligne de texte est gravée deux fois.
fideliumIncipit = (gabc) ->
    return nil unless gabc
    source = tostring gabc
    -- Signe d'office (V., ℣., <sp>V/</sp>.) puis incipit, avec ou sans accent.
    for pattern in *{ "<sp>[Vv]/</sp>%.%s*[Ff]i", "V%.%s*[Ff]i", "℣%.?%s*[Ff]i" }
        pos = source\find pattern
        return pos if pos
    nil

cutFidelium = (gabc) ->
    return gabc unless gabc
    source = tostring gabc
    cut = fideliumIncipit source
    return source unless cut
    -- Jusqu'à la dernière double barre avant la coupe : le guidon (e+Z-) qui
    -- annonce le Fidélium part avec lui.
    body = source\sub(1, cut - 1)\match "^(.*%(::%))"
    body or source

psalmodia.cutFidelium = cutFidelium

-- GABC complet d'une formule fixe ; les clés de gabc_tones sont passées à
-- l'appelant (injection), celles de FIXED sont portées ici.
fixed = (key, tones) ->
    entry = FIXED[key]
    if entry
        return entry.gabc, entry.id, entry.page
    if key == "benedicamus_completorium" and tones and tones.fixed
        -- Ton simple des Complies (LU p. 273) : celui des heures mineures
        -- (LU p. 240), sans la partie « Fidelium », omise aux Complies.
        gabc, id = tones.fixed "benedicamus_minor"
        if gabc
            body = cutFidelium gabc
            if body != gabc
                page = "LU p. 273 (Benedicamus des Complies ; ton simple, LU p. 240, sans Fidelium)"
                return body, id, page
    if tones and tones.fixed
        return tones.fixed key
    nil, nil, nil

psalmodia.fixed = fixed

-- ---------------------------------------------------------------------------
-- Ton de la leçon brève de Complies (LU p. 262), généré à partir des
-- formules documentées : cadences de flexe et de metrum du capitule (LU
-- p. 123), point de la leçon ordinaire. Aucune formule inventée : les notes
-- sont celles transcrites dans complies-melodies.md (MRoth1910, Vesperale-
-- Romanum, `Ad_compl_Lectio_Brevis.gabc`) et les règles ci-dessous
-- reproduisent cet exemple :
--   * récitation h partout ;
--   * deux-points : metrum sur le dernier membre (les cinq dernières
--     syllabes : g f h h h.), flexe f sur les membres précédents assez longs
--     (≥ 4 syllabes), simple mora h. sur un membre court (LU p. 123 : « le
--     flexe est omis si la phrase est très courte ») ;
--   * point final : d sur la dernière syllabe ;
--   * « Tu autem, Dómine… » : h g f sur les trois premières syllabes, h. sur
--     le dernier mot suivi d'une virgule, h ailleurs, d final ;
--   * « Deo grátias » : h h h d d.
-- ---------------------------------------------------------------------------

splitTail = (tail) ->
    cleaned = tail or ""
    (cleaned\gsub("%s+", "")), (cleaned\gsub("[^%s]", ""))

-- Ponctuation terminale de la syllabe (« : », « , », « . », …), sans espace.
tailPunctuation = (s) -> (tostring(s.tail or "")\gsub "%s+", "")

gabcSyllables = (syls) ->
    out = {}
    for s in *syls
        punc, space = splitTail s.tail
        out[#out + 1] = "#{s.text or ""}#{s.mark or ""}#{punc}(#{s.notes or "h"})#{space}"
    table.concat out

recite = (syls) ->
    for s in *syls
        s.notes = "h"

-- Metrum du capitule (LU p. 123) : g f h, puis h jusqu'à la fin du membre.
-- Ancré sur la fin : h. (dernière), h, h, f, g. Partagé par la leçon brève
-- (qui l'emprunte au capitule) et le capitule lui-même.
metrumCadence = (syls, last) ->
    metrum = { "h.", "h", "h", "f", "g" }
    for off = 1, math.min(5, last)
        syls[last - off + 1].notes = metrum[off]

-- Corps de la leçon : metrum au dernier deux-points, flexe avant, point final.
lessonBody = (syls) ->
    recite syls
    colons = {}
    period = nil
    for i, s in ipairs syls
        punc = tailPunctuation s
        colons[#colons + 1] = i if punc\find ":", 1, true
        period = i if punc\find ".", 1, true
    if #colons > 0
        last = colons[#colons]
        metrumCadence syls, last
        for c = 1, #colons - 1
            idx = colons[c]
            member = idx - (colons[c - 1] or 0)
            syls[idx].notes = (member >= 4) and "f." or "h."
    if period
        syls[period].notes = "d."

-- « Tu autem, Dómine, miserére nobis. » : cadence documentée.
tuAutem = (syls) ->
    recite syls
    cadence = { "h", "g", "f" }
    for i = 1, math.min(3, #syls)
        syls[i].notes = cadence[i]
    last_comma = nil
    for i, s in ipairs syls
        last_comma = i if tailPunctuation(s)\find ",", 1, true
    syls[last_comma].notes = "h." if last_comma
    syls[#syls].notes = "d." if #syls > 0

-- « R. Deo grátias. » : h h h d d.
deoGratias = (syls) ->
    recite syls
    n = #syls
    if n >= 2
        syls[n - 1].notes = "d"
        syls[n].notes = "d."
    elseif n == 1
        syls[n].notes = "d."

-- GABC de la leçon brève de Complies (texte multi-lignes : leçon, « Tu
-- autem… », « R. Deo grátias. »). Renvoie nil, raison si le texte ne peut
-- pas être syllabé : la pièce reste alors en texte, jamais une formule
-- inventée. `tones` est gabc_tones (API publique : parse_verse).
lessonGabc = (text, tones) ->
    return nil, "gabc_tones sans parse_verse" unless tones and type(tones.parse_verse) == "function"
    body, tu, deo = nil, nil, nil
    for line in (tostring(text or ""))\gmatch "[^\n]+"
        plain = ((line\gsub "^%s+", "")\gsub "^[vVrR]%.%s*", "")
        continue unless plain\match "%S"
        if plain\match "^Tu autem"
            tu = plain
        elseif plain\match "^Deo grátias"
            deo = plain
        elseif not body
            body = plain
    return nil, "leçon absente" unless body
    parsed = tones.parse_verse body
    return nil, "leçon non syllabée" unless parsed and parsed.syls and #parsed.syls > 0
    lessonBody parsed.syls
    gabc = "(c3) " .. gabcSyllables(parsed.syls) .. " (::) "
    if tu
        t = tones.parse_verse tu
        if t and t.syls and #t.syls > 0
            tuAutem t.syls
            gabc ..= gabcSyllables(t.syls) .. " <sp>R/</sp>(::) "
    if deo
        d = tones.parse_verse deo
        if d and d.syls and #d.syls > 0
            deoGratias d.syls
            gabc ..= gabcSyllables(d.syls) .. " (::)"
    gabc

psalmodia.lessonGabc = lessonGabc

-- ---------------------------------------------------------------------------
-- Capitule : ton du chapitre (LU 1961 pp. 123-124, « Tone for the Chapter »),
-- formulae transcrites dans gabc/docs/complies-melodies.md (« Formule exacte
-- du capitule ») d'après MRoth1910/Vesperale-Romanum :
--   * récitation h ;
--   * flexe sur une pause secondaire d'un membre long (virgule), avant le
--     metrum ou entre le metrum et le point : l'accent du dernier mot reste
--     sur h, la finale prend f., et la première de deux post-toniques
--     (proparoxyton) prend la note creuse fr ; f. seule quand la finale est
--     monosyllabique ou sans accent déterminable (mot hébreu non résolu) ;
--   * metrum à la pause principale (deux-points, sinon point-virgule) : h sur
--     l'ictus du dernier mot, f et g sur les deux syllabes qui précèdent, puis
--     h jusqu'à la pause, h. sur la pause ; pour une finale monosyllabique ou
--     hébraïque (accent non déterminable), formule B ancrée sur la fin du
--     membre : g et f sur les deux syllabes avant la pause, h. sur la pause ;
--   * point : f sur l'ictus, e sur les syllabes suivantes, e.f. sur la finale ;
--     finale monosyllabique ou hébraïque : cadence ordinaire du point (f e f
--     ancrés sur la fin) ; interrogation ou exclamation finale : même cadence
--     de fin (LU p. 123, « unless it occurs at the ending ») ;
--   * réponse « Deo grátias » : h h f e e f.
-- Sans pause principale, la phrase est récitée et ne reçoit que son point (le
-- metrum n'a pas de place), comme une phrase courte. Le ton est celui du
-- chapitre à toutes les Heures (LU p. 123) ; le texte et sa réponse forment
-- une seule pièce, comme la leçon brève. Ce qui ne peut pas être calé de
-- façon sûre (accent indéterminable, point final absent) renvoie nil et une
-- raison : la pièce reste en texte.
-- ---------------------------------------------------------------------------

-- Bornes du mot d'une syllabe. gabc_latin fournit `word` (même numéro pour
-- toutes les syllabes d'un mot) ; un texte de test peut l'omettre : on
-- retombe alors sur les blancs de `tail`, qui terminent chaque mot.
wordStart = (syls, i) ->
    w = syls[i].word
    if w != nil
        first = i
        while first > 1 and syls[first - 1].word == w
            first -= 1
        return first
    first = i
    while first > 1
        break if (tostring syls[first - 1].tail or "")\match "%s"
        first -= 1
    first

wordEnd = (syls, i) ->
    w = syls[i].word
    if w != nil
        last = i
        while last < #syls and syls[last + 1].word == w
            last += 1
        return last
    last = i
    while last < #syls and not ((tostring syls[last].tail or "")\match "%s")
        last += 1
    last

-- Accent tonique d'un mot : accent explicite du texte ou défaut calculé par
-- gabc_latin. Les accents implicites (« tous les deux ») sont une convention
-- mélodique, pas un accent de mot : jamais retenus. Un mot sans accent
-- déterminable échoue (le capitule reste en texte).
wordAccent = (syls, first, last) ->
    found = nil
    for i = first, last
        s = syls[i]
        if s.accent and not s.implicit
            return nil, "plusieurs accents dans le dernier mot" if found
            found = i
    return found, nil if found
    nil, "dernier mot sans accent déterminable"

-- Ictus du dernier mot du membre : son accent ; pour un monosyllabe, sa
-- syllabe unique (règle du Liber pour les finales monosyllabiques ou
-- hébraïques). Un mot polysyllabique sans accent (hébreu non résolu) échoue.
lastIctus = (syls, stop) ->
    first = wordStart syls, stop
    last = wordEnd syls, first
    accent, err = wordAccent syls, first, last
    return accent, nil if accent
    return last, nil if last == first
    nil, err

-- Metrum du chapitre (LU p. 123) : h sur l'ictus, f et g avant, puis h
-- jusqu'à la pause, h. sur la pause (formule A). Pour une finale
-- monosyllabique ou hébraïque, le Liber donne aussi la formule B, ancrée sur
-- la fin du membre : g à la pause moins deux, f à la pause moins un, h. sur la
-- pause (l'ictus est alors la syllabe finale, l'accent du mot hébreu n'étant
-- pas déterminable). Sans place pour la formule A ni pour la B, le capitule
-- reste en texte.
chapterMetrum = (syls, pause, first) ->
    ictus, err = lastIctus syls, pause
    if ictus and ictus - 2 >= first
        syls[ictus - 2].notes = "g"
        syls[ictus - 1].notes = "f"
        for i = ictus, pause
            syls[i].notes = "h"
        syls[pause].notes = "h."
        return nil
    -- Formule B : mot hébreu sans accent résolu (lastIctus n'a pas d'ictus).
    if not ictus
        return "metrum impossible sur un membre trop court" if pause - 2 < first
        syls[pause - 2].notes = "g"
        syls[pause - 1].notes = "f"
        syls[pause].notes = "h."
        return nil
    "metrum impossible sur un membre trop court"

-- Point du chapitre : f sur l'ictus, e ensuite, e.f. sur la finale. Finale
-- monosyllabique ou sans accent résolu (mot hébreu) : cadence ordinaire du
-- point, ancrée sur la fin (f e f), comme le Liber (LU p. 123 : « With
-- monosyllabic or Hebrew endings, the ordinary cadence for the full stop is
-- used »).
chapterPunctum = (syls, stop, first) ->
    ictus, err = lastIctus syls, stop
    if ictus and ictus < stop
        syls[ictus].notes = "f"
        for i = ictus + 1, stop - 1
            syls[i].notes = "e"
        syls[stop].notes = "e.f."
        return nil
    start = math.max first, stop - 2
    syls[start].notes = "f" if start < stop
    syls[start + 1].notes = "e" if start + 1 < stop
    syls[stop].notes = "e.f."
    nil

-- Flexe du chapitre (LU p. 123) : l'accent du dernier mot reste sur la
-- récitation h ; seules les syllabes post-toniques descendent. La finale
-- prend f. ; quand il y a deux post-toniques (proparoxyton), la première
-- prend la note creuse fr. Monosyllabe ou mot hébreu sans accent résolu :
-- f. seule (comme « Jacob. », « est. »). La flexe est facultative : jamais
-- d'erreur, une flexe impossible est simplement omise.
chapterFlex = (syls, pause) ->
    wfirst = wordStart syls, pause
    accent = wordAccent syls, wfirst, pause
    if accent and accent < pause
        syls[accent + 1].notes = "fr" if pause - accent >= 2
        syls[pause].notes = "f."
    else
        syls[pause].notes = "f."
    nil

-- Flexe : sur la dernière pause secondaire d'un membre long (8 syllabes au
-- moins), d'abord avant le metrum, sinon entre le metrum et le point. Une
-- seule flexe par phrase, et jamais sur des notes déjà posées.
placeFlex = (syls, first, main, stop) ->
    ranges = {}
    if main
        ranges[1] = { first, main - 1 }
        ranges[2] = { main + 1, stop - 1 }
    else
        ranges[1] = { first, stop - 1 }
    for range in *ranges
        lo, hi = range[1], range[2]
        continue unless hi - lo + 1 >= 8
        for i = hi, lo, -1
            continue unless (tailPunctuation syls[i])\find ",", 1, true
            continue if i - 1 < lo
            continue if syls[i - 1].notes != "h" or syls[i].notes != "h"
            chapterFlex syls, i
            return nil
    nil

-- « R. Deo grátias » du capitule : h h f e e f.
deoGratiasCapitulum = (syls) ->
    recite syls
    n = #syls
    if n >= 3
        syls[n - 2].notes = "f"
        syls[n - 1].notes = "e"
        syls[n].notes = "e.f."
    elseif n == 2
        syls[n - 1].notes = "e"
        syls[n].notes = "e.f."
    elseif n == 1
        syls[n].notes = "e.f."

-- GABC du capitule (texte multi-lignes : chapitre, « R. Deo grátias »).
-- Renvoie nil, raison si le texte ne peut pas être noté de façon fiable :
-- la pièce reste alors en texte, jamais une formule inventée. `tones` est
-- gabc_tones (API publique : parse_verse).
capitulumGabc = (text, tones) ->
    return nil, "gabc_tones sans parse_verse" unless tones and type(tones.parse_verse) == "function"
    body, deo = nil, nil
    for line in (tostring(text or ""))\gmatch "[^\n]+"
        plain = ((line\gsub "^%s+", "")\gsub "^[vVrR]%.%s*", "")
        continue unless plain\match "%S"
        if plain\match "^Deo grátias"
            deo = plain
        elseif not body
            body = plain
    return nil, "capitule absent" unless body
    parsed = tones.parse_verse body
    return nil, "capitule non syllabé" unless parsed and parsed.syls and #parsed.syls > 0
    syls = parsed.syls
    recite syls
    -- Fins de phrase : le point. Une lettre seule ponctuée (« S. » d'un nom
    -- de saint) n'en est pas une.
    ends = {}
    for i, s in ipairs syls
        p = tailPunctuation s
        if p\find ".", 1, true
            alone = #(s.text or "") <= 1 and wordStart(syls, i) == i and wordEnd(syls, i) == i
            ends[#ends + 1] = i unless alone and i < #syls
        elseif i == #syls and ((p\find "?", 1, true) or (p\find "!", 1, true))
            -- Interrogation ou exclamation finale : la cadence ordinaire de la
            -- fin est employée (LU p. 123, « unless it occurs at the ending »).
            ends[#ends + 1] = i
    return nil, "point final absent" if #ends == 0 or ends[#ends] != #syls
    previous = 0
    for stop in *ends
        first = previous + 1
        -- Pause principale : la dernière de la phrase, deux-points ou
        -- point-virgule (le Liber chante le metrum sur l'un comme sur l'autre,
        -- p. ex. Antiphonale Romanum 1912, p. 192 : « Jacob, †; … ejus, *; »,
        -- puis « est: *; »).
        colon, semicolon = nil, nil
        for i = first, stop - 1
            p = tailPunctuation syls[i]
            colon = i if p\find ":", 1, true
            semicolon = i if p\find ";", 1, true
        main = math.max(colon or 0, semicolon or 0)
        main = nil if main == 0
        if main
            err = chapterMetrum syls, main, first
            return nil, err if err
        err = chapterPunctum syls, stop, first
        return nil, err if err
        err = placeFlex syls, first, main, stop
        return nil, err if err
        previous = stop
    gabc = "(c3) " .. gabcSyllables(syls) .. " (::) "
    if deo
        d = tones.parse_verse deo
        if d and d.syls and #d.syls > 0
            deoGratiasCapitulum d.syls
            gabc ..= gabcSyllables(d.syls) .. " (::)"
    gabc

psalmodia.capitulumGabc = capitulumGabc

-- Adjutorium nostrum des Complies : forme donnée par l'utilisateur le
-- 2026-12-08. Clé c3 ; récitation h partout ; à la fin de chaque partie
-- (V. puis R.), cadence du dernier mot : syllabe accentuée sur h, puis
-- post-toniques fr, f (proparoxyton) ou f (paroxyton). La syllabation et
-- l'accent viennent de gabc_tones.parse_verse (API publique), comme la leçon
-- brève et le capitule ; sans syllabation ou sans accent, nil + raison : la
-- pièce reste en texte, jamais une formule inventée.
-- double barre entre V. et R. (demande de l'utilisateur, 2026-12-09).
adjutoriumGabc = (text, tones) ->
    return nil, "gabc_tones sans parse_verse" unless tones and type(tones.parse_verse) == "function"
    parts = {}
    for line in (tostring(text or ""))\gmatch "[^\n]+"
        label, body = line\match "^%s*([vVrR])%.%s*(.+)$"
        unless body
            label, body = "V", line
        plain = cleanVerse body
        continue unless plain\match "%S"
        parsed = tones.parse_verse plain
        unless parsed and parsed.syls and #parsed.syls > 0
            return nil, "partie non syllabée : #{plain}"
        syls = parsed.syls
        for s in *syls
            s.notes = "h"
        -- Dernier mot de la partie : accent réel (jamais l'accent implicite
        -- de la règle « tous les deux »), puis post-toniques.
        last_word = 0
        for s in *syls
            last_word = s.word if (s.word or 0) > last_word
        accent = nil
        for i, s in ipairs syls
            if (s.word or 0) == last_word and s.accent and not s.implicit
                return nil, "plusieurs accents dans le dernier mot : #{plain}" if accent
                accent = i
        return nil, "dernier mot sans accent : #{plain}" unless accent
        post = {}
        for i = accent + 1, #syls
            post[#post + 1] = i if (syls[i].word or 0) == last_word
        if #post == 1
            syls[post[1]].notes = "f"
        elseif #post == 2
            syls[post[1]].notes = "fr"
            syls[post[2]].notes = "f"
        else
            return nil, "cadence finale non donnée (#{#post} post-toniques) : #{plain}"
        parts[#parts + 1] = "<sp>#{label\upper!}/</sp>. " .. gabcSyllables(syls)
    return nil, "aucune partie V./R." if #parts == 0
    "(c3) " .. table.concat(parts, " (::) ") .. " (::)"

psalmodia.adjutoriumGabc = adjutoriumGabc


-- Mélodies saisonnières et propres choisies par identifiant GregoBase : la
-- base ne porte pas de condition de temps pour elles (match_conditions se
-- limite à dominica, feria, simplex, minor, major, tempus_paschale,
-- memoria). Les conditions viennent de cantus_context. `cases` est une liste
-- ORDONNÉE (la première condition vraie l'emporte), puis `default` : l'ordre
-- de `pairs` sur une table à clés nommées n'est pas garanti.
--
-- Te lucis ante términum, Liber Usualis 1961 :
--   p. 266  dimanches et fêtes mineures ......................... 1843
--   pp. 267-268  fêtes solennelles ............................... 2998 : NON
--     employé ; la p. 269 ne dit quelles fêtes prennent ce ton plutôt que
--     le leur, et aucune condition de l'office ne l'exprime.
--   p. 268  temps pascal (dimanche et fêtes) .................... 1845
--   p. 326  Avent ............................................... 2498
--   p. 367  Noël ................................................ 3010
--   p. 455  Épiphanie et son octave ............................. 2560
--   p. 269  Sainte Famille (ton de l'Épiphanie) ................. 3009
--   p. 540  Carême .............................................. 2310
--   p. 577  Passion ............................................. 2501
--   p. 844  Ascension à la Pentecôte ............................ 2764
--   p. 862  Pentecôte et son octave ............................. 2710
--   p. 966  Sacré-Cœur .......................................... 2208
--   p. 1704 Christ-Roi .......................................... 2958
--   p. 844  Transfiguration (ton de l'Ascension) ................ 2764
--   p. 577  Sept Douleurs (Passion, 14-15 sept.) ................ 2501
--   p. 327  Immaculée Conception (ton B.M.V. en Avent) .......... 11857
--   p. 268  fêtes de la Vierge : ton romain du Lib. ant. 1960
--           p. 61 = 11857 ; PAS 9762 (Antiphonale Monasticum 1934).
-- Fête-Dieu : ton de Noël des Complies (LU p. 269 « as at Christmas » ;
-- p. 367), décision de l'utilisateur 2026-12-08. Le renvoi de la p. 269 à
-- la p. 284 est faux dans l'édition 1961 (p. 284 = Complies du lundi).
-- Pas d'octave de la Fête-Dieu en 1960. 3274, étiqueté Fête-Dieu, est
-- monastique (Antiphonale Monasticum 1934 p. 549), pas romain.
--
-- In manus tuas, LU p. 270 : variantes de l'Avent et du temps pascal ; le
-- reste de l'année est le ton de la p. 269 (lookup normal, sans id forcé).
-- Avent : 9764 (LU p. 270 ; 12702 est le même ton au Lib. ant. 1960 p. 62).
-- Temps pascal : 12649 (Lib. ant. 1960 p. 63 : le LU n'a pas d'id sourcé
-- pour cette variante).
SEASONAL =
    hymnus: {
        {
            prefix: "Te lucis ante términum"
            cases: {
                -- Immaculée Conception, sauf dimanche dans l'octave (p. 327).
                { "immaculata", 11857 }
                -- Sept Douleurs : ton de la Passion (p. 269).
                { "septem_dolorum", 2501 }
                -- Sacré-Cœur (p. 966).
                { "sacrum_cor", 2208 }
                -- Fête-Dieu : ton de Noël des Complies (LU p. 269 « as at
                -- Christmas » ; p. 367), décision de l'utilisateur 2026-12-08.
                { "corpus_christi", 3010 }
                -- Christ-Roi (p. 1704).
                { "christus_rex", 2958 }
                -- Transfiguration, 5-6 août : ton de l'Ascension (p. 269).
                { "transfiguratio", 2764 }
                -- Sainte Famille : ton de l'Épiphanie (p. 269).
                { "sancta_familia", 3009 }
                -- Épiphanie et son octave (p. 455).
                { "epiphania", 2560 }
                -- Noël, jusqu'à la veille de l'Épiphanie (pp. 367-368).
                { "nativitas", 3010 }
                -- Avent, même les fêtes (p. 327), sauf l'Immaculée.
                { "adventus", 2498 }
                -- Ascension à la Pentecôte exclusive (p. 844).
                { "ascensio", 2764 }
                -- Pentecôte et son octave (p. 862).
                { "pentecoste", 2710 }
                -- Temps pascal avant l'Ascension (p. 268).
                { "tempus_paschale", 1845 }
                -- Fêtes de la Vierge (Lib. ant. p. 61).
                { "bmv", 11857 }
                -- Carême, jusqu'à la Passion (p. 540).
                { "quadragesima", 2310 }
                -- Passion, jusqu'au mercredi saint (p. 577).
                { "passio", 2501 }
            }
            -- Dimanches et fêtes mineures (p. 266).
            default: 1843
        }
    }
    responsorium: {
        {
            prefix: "In manus tuas"
            cases: {
                { "adventus", 9764 }
                { "tempus_paschale", 12649 }
            }
        }
    }

seasonalId = (unit, conditions) ->
    return nil unless unit and conditions
    entries = SEASONAL[unit.genre]
    return nil unless entries
    text = tostring unit.text or ""
    for entry in *entries
        if text\find entry.prefix, 1, true
            if entry.cases
                for case in *entry.cases
                    return case[2] if conditions[case[1]]
            return entry.default if entry.default
    nil

psalmodia.SEASONAL = SEASONAL
psalmodia.seasonalId = seasonalId

psalmodia
