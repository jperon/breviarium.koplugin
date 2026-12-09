-- Sonde J1 du chant : mesure du découpage « Officium cum cantu ».
--
-- Pour une liste de dates, génère le texte de l'office EXACTEMENT comme
-- plugin.moon:showOfficeForDate (mêmes fonctions : breviarium.office_hours,
-- store SQLite de données), découpe ce texte en unités chantables
-- (antienne, hymne, répons, invitatoire), calcule la clé de chaque unité par
-- gabc_norm.key_for et la cherche dans la base exportée par gabc_lookup.
--
-- Vérité terrain : les unités chantables du corpus DO standard que
-- `make office-day DATE=…` du dépôt gabc dérive des
-- mêmes fichiers data/derived/do_office_*.jsonl.gz et do_refs_*.jsonl.gz
-- (lecture seule). Le probe refait ici la même dérivation (chantableTexts de
-- src/lyrics.coffee) pour disposer du texte ENTIER de chaque pièce, que le
-- diagnostic coffee tronque à 90 caractères.
--
-- Aucune écriture : lecture seule sur la base liturgique du plugin, la base
-- GregoBase et les JSONL dérivés.
--
-- L'émulateur KOReader fournit luajit et lua-ljsqlite3 ; libsqlite3, lui,
-- n'est pas dans son dossier (lien vers un magasin Nix ramassé). Il faut donc
-- le LD_LIBRARY_PATH d'un sqlite nix, et un luajit qui démarre (voir le
-- rapport J1 : interpréteur ELF absent du magasin, KOREADER_DIR de shim avec
-- un luajit copié puis patchelf --set-interpreter) :
--
--   SQ=$(ls -d /nix/store/*-sqlite-3.45.3/lib | head -1)
--   LD_LIBRARY_PATH=$SQ KOREADER_DIR=…/tmp/cantus-emu \
--     dev-tools/moonrun dev-tools/cantus_probe.moon
--
-- Options :
--   --dates A,B,…     dates AAAA-MM-JJ (défaut : les cinq du jalon J1)
--   --db CHEMIN       base de données du plugin (files(path, content))
--   --gabc DOSSIER    dossier de gabc.koplugin (API lecture seule)
--   --gregobase BASE  base exportée gregobase-office.sqlite
--   --office JSONL    do_office_*.jsonl.gz (défaut : le plus récent du dépôt)
--   --refs JSONL      do_refs_*.jsonl.gz (défaut : le voisin du précédent)
--   --verbose         une ligne par unité découpée
--   --modes           une ligne par antienne appariée dont le mode est
--                     indécidable ou contradictoire (en-tête gabc, colonne
--                     mode de la base, annotation, EUOUAE), avec le ton
--                     effectivement rendu (ou « texte »)
--
--   --audit           mode annual : parcourt TOUS les jours de l'année, à
--                     toutes les heures, et compte par genre les pièces
--                     notées (jeton HTML avec une partition) et en texte.
--                     Aucun PNG n'est écrit : l'API gabc est remplacée par
--                     un bouchon qui ne fait que renvoyer un chemin factice.
--                     Les trois passes d'affichage sont les vraies passes
--                     de html.moon (invitatoire, psalmodie, cantus), donc le
--                     compte reflète ce que l'utilisateur voit, pas seulement
--                     ce que la base contient.
--   --year AAAA       année parcourue en mode --audit (défaut 2026)
--   --audit-dates A,B restriction du mode --audit à ces dates (mesure courte)
--   --top N           nombre de textes en texte les plus fréquents (défaut 30)
--
-- Sortie : par date, par heure et par genre, pièces attendues (présentes en
-- base ET effectivement rendues par le port), clés retrouvées par le
-- découpage, clés retrouvées ET appariées par gabc_lookup ; puis le total, le
-- taux de rappel, la liste des manques (avec le texte DO attendu) et des
-- pièces trouvées hors attendus.

-- ffi/loadlib journalise sur `print` (monolibtic, chemins de recherche) :
-- le taire le temps du require, sinon le rapport est pollué.
saved_print = _G.print
_G.print = ->
require "ffi/loadlib"
_G.print = saved_print

json = require "json"

DEFAULT_DATES = "2026-12-25,2026-04-05,2026-02-18,2026-07-15,2026-07-19"
-- Aucun chemin par défaut : BREVIARIUM_DB (base liturgique du plugin),
-- GABC_SRC (dossier de gabc.koplugin), GABC_DB (base GregoBase exportée),
-- GABC_DERIVED (dossier data/derived du dépôt gabc).
DEFAULT_DB = os.getenv("BREVIARIUM_DB") or ""
DEFAULT_GABC = os.getenv("GABC_SRC") or ""
DEFAULT_GREGOBASE = os.getenv("GABC_DB") or ""
DEFAULT_DERIVED = os.getenv("GABC_DERIVED") or ""
DEFAULT_OFFICE = DEFAULT_DERIVED ~= "" and DEFAULT_DERIVED .. "/do_office_bc75a8e76032.jsonl.gz" or ""
DEFAULT_REFS = DEFAULT_DERIVED ~= "" and DEFAULT_DERIVED .. "/do_refs_bc75a8e76032.jsonl.gz" or ""

need = (value, what) ->
    unless value and value != ""
        error "#{what} manquant : le passer en option ou par variable d'environnement"
    value

VERSION = "Rubrics 1960 - 1960"

-- Versions préférées par défaut (ordre demandé pour l'interface J3).
PREFS = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }

GENRES = { antiphona: true, hymnus: true, responsorium: true, invitatorium: true }
GENRE_ORDER = { "antiphona", "hymnus", "responsorium", "invitatorium" }

HORA_IDS =
    Matutinum: "Matutinum"
    Laudes: "Laudes"
    Prima: "Prima"
    Tertia: "Tertia"
    Sexta: "Sexta"
    Nona: "Nona"
    ["Vesperæ"]: "Vespera"
    Completorium: "Completorium"

-- Noms d'heure du corpus DO (minuscules) vers les identifiants ci-dessus.
EXPECTED_HORA =
    matutinum: "Matutinum"
    laudes: "Laudes"
    prima: "Prima"
    tertia: "Tertia"
    sexta: "Sexta"
    nona: "Nona"
    vespera: "Vespera"
    completorium: "Completorium"

-- ---------------------------------------------------------------------------
-- Découpage en unités chantables : les règles et leur justification vivent
-- dans lib/breviarium/render/cantus.moon (module pur, testé par la spec) ;
-- cette sonde ne fait que mesurer ce qu'elles retrouvent dans la base.

cantus = require "breviarium.render.cantus"

-- ---------------------------------------------------------------------------
-- Entrées/sorties et rapport.

trim = (s) -> (s\gsub "^%s+", "")\gsub "%s+$", ""

-- Lit un JSONL éventuellement gzippé, ligne par ligne.
each_jsonl = (path, fn) ->
    cmd = (path\match "%.gz$") and "zcat '#{path}' 2>/dev/null" or "cat '#{path}'"
    p = io.popen cmd, "r"
    return unless p
    for line in p\lines!
        continue if line == "" or line\match "^%s*$"
        ok, rec = pcall json.decode.decode, line
        if ok and rec
            fn rec
    p\close!

ref_key = (fichier, section, cle) -> "#{fichier}\0#{section}\0#{cle or ''}"

-- Port de chantableTexts de src/lyrics.coffee : une antienne sans clé
-- explicite se découpe en lignes, et seules les lignes portant « * » (le
-- texte propre de l'antienne) sont retenues ; tout le reste est une pièce
-- entière.
chantable_texts = (genre, text, cle) ->
    t = tostring text or ""
    return {} if trim(t) == ""
    if genre == "antiphona" and (cle or "") == ""
        lines = [trim l for l in t\gmatch "[^\n]+" when trim(l) != ""]
        starred = [l for l in *lines when l\find "*", 1, true]
        return starred if #starred > 0
        return lines
    { t }

-- Unités chantables attendues, telles que office_day.coffee les dérive.
-- Renvoie {hora -> {genre, text}[]}.
build_expected = (opts, dates) ->
    refs = {}
    each_jsonl need(opts.refs, "--refs / GABC_DERIVED"), (rec) ->
        units = {}
        for piece in *chantable_texts rec.genre or "autre", rec.text, rec.target_cle
            units[#units + 1] = { genre: rec.genre or "autre", text: piece }
        refs[ref_key rec.target_fichier, rec.target_section, rec.target_cle] = units

    out = {}
    each_jsonl need(opts.office, "--office / GABC_DERIVED"), (rec) ->
        return unless dates[rec.date]
        hora = EXPECTED_HORA[rec.hora]
        return unless hora
        bucket = out[rec.date]
        unless bucket
            bucket = {}
            out[rec.date] = bucket
        list = bucket[hora]
        unless list
            list = {}
            bucket[hora] = list
        raw = tostring rec.text or ""
        if trim(raw) != ""
            for piece in *chantable_texts rec.genre or "autre", raw, ""
                list[#list + 1] = { genre: rec.genre or "autre", text: piece }
        else
            for ref in *(rec.refs or {})
                body = refs[ref_key ref.target_fichier, ref.target_section, ref.target_cle]
                continue unless body
                for u in *body
                    list[#list + 1] = { genre: u.genre, text: u.text }
    out

parse_args = ->
    opts = {
        dates: DEFAULT_DATES
        db: DEFAULT_DB
        gabc: DEFAULT_GABC
        gregobase: DEFAULT_GREGOBASE
        office: DEFAULT_OFFICE
        refs: DEFAULT_REFS
        verbose: false
        modes: false
        audit: false
        year: "2026"
        audit_dates: nil
        top: 30
    }
    i = 1
    while arg and arg[i]
        a = arg[i]
        if a == "--dates"
            i += 1
            opts.dates = arg[i]
        elseif a == "--db"
            i += 1
            opts.db = arg[i]
        elseif a == "--gabc"
            i += 1
            opts.gabc = arg[i]
        elseif a == "--gregobase"
            i += 1
            opts.gregobase = arg[i]
        elseif a == "--office"
            i += 1
            opts.office = arg[i]
        elseif a == "--refs"
            i += 1
            opts.refs = arg[i]
        elseif a == "--verbose"
            opts.verbose = true
        elseif a == "--modes"
            opts.modes = true
        elseif a == "--audit"
            opts.audit = true
        elseif a == "--year"
            i += 1
            opts.year = arg[i]
        elseif a == "--audit-dates"
            i += 1
            opts.audit_dates = arg[i]
        elseif a == "--top"
            i += 1
            opts.top = tonumber(arg[i]) or 30
        else
            io.stderr\write "option inconnue : #{a}\n"
            os.exit 2
        i += 1
    opts

-- Charge l'office du jour comme plugin.moon, à partir de la base du plugin.
office_text = (db_path, year, month, day) ->
    store_sqlite = require "store_sqlite"
    office_hours = require "breviarium.office_hours"
    store = require "breviarium.store"
    data = store_sqlite.sqlite db_path
    latin = store.sub data, "web/www/horas/Latin"
    tabulae = store.sub data, "web/www/Tabulae"
    sections = office_hours.office year, month, day, { :latin, :tabulae, version: VERSION }
    data\close!
    table.concat sections, "\n\n"

-- ---------------------------------------------------------------------------
-- Audit annuel : compte, pour chaque heure de chaque jour, les pièces
-- effectivement gravées et celles laissées en texte par les TROIS passes de
-- html.moon. Le rendu réel est remplacé par un bouchon (aucun PNG écrit) ;
-- tout le reste (choix des chants, tons, conditions, lettrines) est le code
-- de production. Les causes sont des pistes, à vérifier par date isolée.
-- ---------------------------------------------------------------------------

AUDIT_GENRES = {
    "antienne"
    "hymne"
    "invitatoire"
    "répons bref"
    "répons long"
    "versicule"
    "psaume/cantique"
    "formules"
}

AUDIT_HOURS = { "Matutinum", "Laudes", "Prima", "Tertia", "Sexta", "Nona", "Vespera", "Completorium" }

yearDates = (year) ->
    leap = (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
    lengths = { 31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    out = {}
    for m = 1, 12
        for d = 1, lengths[m]
            out[#out + 1] = string.format "%04d-%02d-%02d", year, m, d
    out

labelOf = (u, pass) ->
    return "invitatoire" if pass == "invit"
    if pass == "psalm"
        g = u.genre
        return "psaume/cantique" if g == "psalm_versus" or g == "canticle_versus" or g == "gloria"
        return "versicule" if g == "versicle" or g == "versicle_response"
        if g == "fixed"
            return "versicule" if u.key == "jube_domne" or u.key == "converte_nos" or u.key == "domine_exaudi"
            return "formules"
        return "versicule"
    g = u.genre
    return "antienne" if g == "antiphona"
    return "invitatoire" if g == "invitatorium"
    return "hymne" if g == "hymnus"
    if g == "responsorium"
        return "répons bref" if (((u.raw or u.text or "")\find "R.br.", 1, true) != nil)
        return "répons long"
    "formules"

incipitOf = (norm, text) ->
    s = norm.normalize_text tostring(text or "")
    s = (s\gsub "%s+", " ")\gsub "^%s+", ""
    (s\sub 1, 90)

causeOf = (norm, db, prefs, u, pass, cache) ->
    inBase = (text) ->
        k = norm.text_key norm.normalize_text tostring(text or "")
        return cache[k] if cache[k] != nil
        hit = db\lookup text, nil, prefs
        cache[k] = hit != nil
        cache[k]
    if pass == "invit"
        return "absent de la base (antienne)" unless inBase u.antiphon
        return "ton d'invitatoire indéterminé"
    if pass == "psalm"
        return "absent de la base (antienne : pas de ton)" unless inBase u.antiphon
        g = u.genre
        if g == "psalm_versus" or g == "canticle_versus" or g == "gloria"
            return "texte pointé (choix d'Office)"
        if g == "fixed"
            return "absent de la base (formule)" unless inBase u.text
            return "formule sans GABC"
        return "versicule sans GABC"
    return "absent de la base" unless inBase u.text
    if u.genre == "responsorium"
        return "découpage (répons en parties / corps générique)"
    "variante (texte rendu différent de l'attendu)"

dominant = (causes) ->
    best, label = -1, "—"
    for cause, n in pairs causes
        if n > best
            best = n
            label = cause
    label

sortRows = (list) ->
    table.sort list, (a, b) ->
        return a.count > b.count if a.count != b.count
        a.text < b.text
    list

printTop = (title, rows, limit) ->
    print "\n== #{title}"
    print "rang\ttexte\tgenre\theure\tdate\toccurrence\tcause"
    for i = 1, math.min(limit, #rows)
        r = rows[i]
        print string.format "%d\t%s\t%s\t%s\t%s\t%d\t%s",
            i, r.text, dominant(r.genres), dominant(r.horas), dominant(r.dates),
            r.count, dominant(r.causes)

audit = (opts) ->
    package.path = need(opts.gabc, "--gabc / GABC_SRC") .. "/?.lua;" .. opts.gabc .. "/?/init.lua;" .. package.path
    norm = require "gabc_norm"
    lookup = require "gabc_lookup"
    psalmodia = require "breviarium.render.psalmodia"
    invit = require "breviarium.render.invitatorium"

    db, err = lookup.open need(opts.gregobase, "--gregobase / GABC_DB")
    unless db
        io.stderr\write "base GregoBase illisible : #{tostring err}\n"
        os.exit 2

    -- L'adaptateur KOReader n'est utilisé que pour ses trois callbacks : on
    -- remplace ses dépendances d'interface par des bouchons, sans toucher à
    -- sa logique de décision ni aux modules purs de rendu.
    stubs = {
        ["libs/libkoreader-lfs"]: -> { attributes: -> nil, mkdir: -> true }
        logger: -> { warn: -> }
        gettext: -> (s) -> s
    }
    for name, make in pairs stubs
        package.loaded[name] = make!
    support = require "cantus_support"

    hours = {}
    for entry in *support.HOURS
        hours[entry[1]] = true
    n_render = 0
    ctx = {
        api: { render_png: (gabc, o) ->
            n_render += 1
            "audit/segment-#{n_render}.png"
        }
        base: need(opts.gregobase, "--gregobase / GABC_DB")
        :hours
        prefs: PREFS
        width: 772
        note: 1
        text: 1
        nabc: 1
    }
    makeC = support.makeChant ctx, "audit.files", "audit.files"
    makeP = support.makePsalmChant ctx, "audit.files", "audit.files"
    makeI = support.makeInvitatoriumChant ctx, "audit.files", "audit.files"

    stats = {}
    for label in *AUDIT_GENRES
        stats[label] = { noted: 0, text: 0 }
    by_hour = {}
    texts = {}
    cache = {}
    current_date = nil

    record = (u, value, pass) ->
        return unless u and u.hora
        return if value == ""
        label = labelOf u, pass
        noted = false
        if type(value) == "table"
            for part in *value
                if type(part) == "string" and (part\find "<div class=\"cantus\">", 1, true) != nil
                    noted = true
        elseif type(value) == "string"
            noted = (value\find "<div class=\"cantus\">", 1, true) != nil
        key = noted and "noted" or "text"
        stats[label][key] += 1
        h = by_hour[u.hora]
        unless h
            h = { noted: 0, text: 0 }
            by_hour[u.hora] = h
        h[key] += 1
        return if noted
        tk = norm.text_key norm.normalize_text tostring(u.text or "")
        return if tk == ""
        row = texts[tk]
        unless row
            incipit = incipitOf norm, u.text
            return if incipit == ""
            row = {
                text: incipit
                genres: {}
                horas: {}
                dates: {}
                count: 0
                causes: {}
                pointed: 0
            }
            texts[tk] = row
        row.count += 1
        row.genres[label] = (row.genres[label] or 0) + 1
        row.horas[u.hora] = (row.horas[u.hora] or 0) + 1
        row.dates[current_date] = (row.dates[current_date] or 0) + 1
        cause = causeOf norm, db, PREFS, u, pass, cache
        row.causes[cause] = (row.causes[cause] or 0) + 1
        row.pointed += 1 if cause\match "^texte pointé"

    wrap = (fn, pass) -> (u) ->
        value = fn u
        record u, value, pass
        value

    chantC = wrap makeC, "cantus"
    chantP = wrap makeP, "psalm"
    chantI = wrap makeI, "invit"

    dates = {}
    if opts.audit_dates
        for d in opts.audit_dates\gmatch "[^,]+"
            d = trim d
            dates[#dates + 1] = d if d != ""
    else
        dates = yearDates tonumber(opts.year)
    t0 = os.time!
    for date in *dates
        current_date = date
        y, m, d = date\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
        unless y
            io.stderr\write "date invalide : #{date}\n"
            os.exit 2
        text = office_text need(opts.db, "--db / BREVIARIUM_DB"), tonumber(y), tonumber(m), tonumber(d)
        invit.replace text, chantI
        psalmodia.replace text, chantP
        cantus.replace text, chantC
    elapsed = os.time! - t0

    print "\n== AUDIT genre"
    print string.format "%-16s %9s %9s %9s %9s", "genre", "notée", "texte", "total", "%notée"
    tot_n, tot_t = 0, 0
    for label in *AUDIT_GENRES
        s = stats[label]
        tot = s.noted + s.text
        tot_n += s.noted
        tot_t += s.text
        pct = tot > 0 and 100 * s.noted / tot or 0
        print string.format "%-16s %9d %9d %9d %9.1f", label, s.noted, s.text, tot, pct
    tot = tot_n + tot_t
    pct = tot > 0 and 100 * tot_n / tot or 0
    print string.format "%-16s %9d %9d %9d %9.1f", "TOTAL", tot_n, tot_t, tot, pct

    print "\n== AUDIT heures"
    print string.format "%-16s %9s %9s %9s %9s", "heure", "notée", "texte", "total", "%notée"
    for hora in *AUDIT_HOURS
        h = by_hour[hora]
        continue unless h
        n = h.noted + h.text
        pct = n > 0 and 100 * h.noted / n or 0
        print string.format "%-16s %9d %9d %9d %9.1f", hora, h.noted, h.text, n, pct

    rows = sortRows [r for _, r in pairs texts]
    printTop "AUDIT top textes en texte (#{opts.top})", rows, opts.top
    manquants = [r for r in *rows when r.pointed * 2 < r.count]
    printTop "AUDIT top textes manquants (hors versets pointés, #{opts.top})", manquants, opts.top
    print "\n== AUDIT fin"
    print string.format "%d dates, %d pièces, %d gravures factices, %d s", #dates, tot, n_render, elapsed

    db\close!

report = (opts) ->
    package.path = need(opts.gabc, "--gabc / GABC_SRC") .. "/?.lua;" .. opts.gabc .. "/?/init.lua;" .. package.path
    norm = require "gabc_norm"
    lookup = require "gabc_lookup"

    db, err = lookup.open need(opts.gregobase, "--gregobase / GABC_DB")
    unless db
        io.stderr\write "base GregoBase illisible : #{tostring err}\n"
        os.exit 2

    dates = {}
    date_list = {}
    for d in opts.dates\gmatch "[^,]+"
        d = trim d
        dates[d] = true
        date_list[#date_list + 1] = d

    expected_all = build_expected opts, dates

    totals = { expected: 0, keys: 0, looked: 0, absent: 0, notrendered: 0, fallback: 0 }
    by_genre = {}
    misses = {}
    extras = {}
    unrendered = {}

    for date in *date_list
        y, m, d = date\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
        unless y
            io.stderr\write "date invalide : #{date}\n"
            os.exit 2
        text = office_text need(opts.db, "--db / BREVIARIUM_DB"), tonumber(y), tonumber(m), tonumber(d)
        units = cantus.units text

        -- Contrôle de couverture : toute ligne « Ant. » et tout marqueur
        -- d'hymne doit avoir produit une unité (sous-découpage = pièce
        -- chantée laissée en texte sans le dire).
        n_ant_lines = 0
        n_ant_units = 0
        for line in text\gmatch "[^\n]+"
            n_ant_lines += 1 if line\match "^Ant%. "
        n_hymn_marks = 0
        for line in text\gmatch "[^\n]+"
            n_hymn_marks += 1 if line == "!Hymnus" or (line\match "^%[Hymnus") != nil
        n_hymn_units = 0
        n_seg_with_score = 0
        for u in *units
            n_ant_units += 1 if u.genre == "antiphona" or u.genre == "invitatorium"
            n_hymn_units += 1 if u.genre == "hymnus"

        -- Texte de l'office normalisé, pour savoir si une pièce attendue est
        -- réellement rendue par le port (variantes, substitutions saisonnières
        -- et règles d'antiennes ne coïncident pas toujours avec le dump du
        -- corpus standard).
        office_norm = " " .. norm.normalize_text(text) .. " "

        -- Par heure + genre : clés découpées et résultat de la recherche.
        found = {}
        tones, psalmodia = nil, nil
        if opts.modes
            tones = require "gabc_tones"
            psalmodia = require "breviarium.render.psalmodia"
        for u in *units
            key = norm.key_for u.text
            hit = db\lookup u.text, u.genre, PREFS
            fallback = false
            unless hit
                hit = db\lookup u.text, nil, PREFS
                fallback = hit != nil
            id = "#{u.hora}\t#{u.genre}"
            bucket = found[id]
            unless bucket
                bucket = { keys: {}, hits: {}, texts: {}, fallbacks: 0 }
                found[id] = bucket
            bucket.keys[key] = true
            bucket.hits[key] = hit
            bucket.texts[key] = u.text
            bucket.fallbacks += 1 if fallback
            totals.fallback += 1 if fallback
            n_seg_with_score += 1 if hit
            if opts.modes and hit and u.genre == "antiphona"
                gabc = hit.gabc or ""
                h_mode = gabc\match "mode:%s*(%d+)"
                db_mode = hit.mode and tostring(hit.mode) or nil
                base_mode = h_mode or (db_mode and db_mode\match "^(%d)")
                ann_mode, ann_diff = gabc\match "annotation:%s*(%d?)([a-mA-M][a-zA-Z%*]*)"
                ann_mode = (ann_mode != "") and ann_mode or nil
                eu_diff = nil
                eu_toks = nil
                if tones.difference_of and base_mode
                    eu_diff = tones.difference_of gabc, base_mode
                if tones.euouae_tokens
                    eu_toks = tones.euouae_tokens gabc
                tone = psalmodia.tone tones, gabc, hit.mode
                reasons = {}
                unless base_mode
                    reasons[#reasons + 1] = "mode absent"
                if h_mode and db_mode and h_mode != db_mode\match "^(%d)"
                    reasons[#reasons + 1] = "en-tête #{h_mode} ≠ base #{db_mode}"
                if ann_mode and base_mode and ann_mode != base_mode
                    reasons[#reasons + 1] = "annotation #{ann_mode} ≠ mode #{base_mode}"
                if eu_toks and #eu_toks > 0 and not eu_diff
                    reasons[#reasons + 1] = "EUOUAE sans terminaison"
                if eu_diff and ann_diff and eu_diff\lower! != ann_diff\lower!
                    reasons[#reasons + 1] = "EUOUAE #{eu_diff} ≠ annotation #{ann_diff}"
                if tone and tone.fallback
                    reasons[#reasons + 1] = "différence hors table (finale du mode)"
                if #reasons > 0
                    rendered = tone and "ton #{tone.name}" or "texte (pas de ton)"
                    print "  MODE\t#{date}\t#{u.hora}\t#{hit.id}:#{hit.version}\t#{table.concat reasons, '; '}\t#{rendered}\t#{(u.text\gsub '%s+', ' ')\sub 1, 60}"
            if opts.verbose
                state = hit and "#{hit.id}:#{hit.version}" or "—"
                print "  UNITE\t#{date}\t#{u.hora}\t#{u.genre}\t#{key}\t#{state}\t#{(u.text\gsub '%s+', ' ')\sub 1, 70}"

        -- Attendus dédoublonnés par clé, avec présence dans l'office rendu.
        rows = {}
        order = {}
        expected = expected_all[date] or {}
        seen = {}
        for hora, list in pairs expected
            for u in *list
                continue unless GENRES[u.genre]
                norm_text = norm.normalize_text u.text
                continue if norm_text == ""
                key = norm.text_key norm_text
                id = "#{hora}\t#{u.genre}\t#{key}"
                continue if seen[id]
                seen[id] = true
                row_id = "#{hora}\t#{u.genre}"
                unless rows[row_id]
                    rows[row_id] = { hora: hora, genre: u.genre, expected: 0, keys: 0, looked: 0, absent: 0, notrendered: 0 }
                    order[#order + 1] = row_id
                row = rows[row_id]
                in_base = db\lookup(u.text, nil, PREFS) != nil
                unless in_base
                    row.absent += 1
                    totals.absent += 1
                    continue
                present = office_norm\find " #{norm_text} ", 1, true
                unless present
                    row.notrendered += 1
                    totals.notrendered += 1
                    unrendered[#unrendered + 1] = { :date, :hora, genre: u.genre, :key, text: u.text }
                    continue
                row.expected += 1
                totals.expected += 1
                g = by_genre[u.genre]
                unless g
                    g = { expected: 0, keys: 0, looked: 0 }
                    by_genre[u.genre] = g
                g.expected += 1
                bucket = found[row_id]
                has_key = bucket and bucket.keys[key]
                hit = has_key and bucket.hits[key]
                row.keys += 1 if has_key
                row.looked += 1 if hit
                totals.keys += 1 if has_key
                totals.looked += 1 if hit
                g.keys += 1 if has_key
                g.looked += 1 if hit
                unless has_key
                    other = db\lookup u.text, nil, PREFS
                    misses[#misses + 1] = {
                        :date
                        :hora
                        :genre
                        text: u.text
                        key: key
                        other: other
                    }

        table.sort order
        print "\n== #{date}"
        print string.format "couverture : %d lignes Ant. -> %d unités antienne/invitatoire ; %d marqueurs d'hymne -> %d unités ; %d/%d unités avec partition",
            n_ant_lines, n_ant_units, n_hymn_marks, n_hymn_units, n_seg_with_score, #units
        print string.format "%-12s %-14s %8s %8s %8s %8s %8s", "hora", "genre", "attendu", "cle", "lookup", "hors base", "non rendu"
        for id in *order
            row = rows[id]
            print string.format "%-12s %-14s %8d %8d %8d %8d %8d", row.hora, row.genre, row.expected, row.keys, row.looked, row.absent, row.notrendered

        -- Pièces segmentées absentes des attendus (sur-découpage).
        for u in *units
            key = norm.key_for u.text
            bucket = found["#{u.hora}\t#{u.genre}"]
            continue unless bucket and bucket.keys[key] and bucket.hits[key]
            known = false
            for hora, list in pairs expected
                continue unless hora == u.hora
                for e in *list
                    nt = norm.normalize_text e.text
                    if nt != "" and norm.text_key(nt) == key
                        known = true
                        break
                break if known
            unless known
                extras[#extras + 1] = { :date, hora: u.hora, genre: u.genre, :key, text: u.text }

    print "\n== Total"
    print string.format "%-14s %8s %8s %8s %8s %8s", "genre", "attendu", "cle", "lookup", "rappel", "manque"
    for genre in *GENRE_ORDER
        g = by_genre[genre]
        continue unless g
        pct = g.expected > 0 and (100 * g.looked / g.expected) or 0
        print string.format "%-14s %8d %8d %8d %7.1f%% %8d", genre, g.expected, g.keys, g.looked, pct, g.expected - g.looked
    pct = totals.expected > 0 and (100 * totals.looked / totals.expected) or 0
    print string.format "%-14s %8d %8d %8d %7.1f%% %8d", "TOTAL", totals.expected, totals.keys, totals.looked, pct, totals.expected - totals.looked
    print string.format "hors base : %d ; attendues non rendues : %d ; lookups par repli de genre : %d", totals.absent, totals.notrendered, totals.fallback

    if #unrendered > 0
        print "\n== Attendues en base mais non rendues par le port (variante, substitution ou règle)"
        for u in *unrendered
            print "#{u.date}\t#{u.hora}\t#{u.genre}\t#{u.key}\t#{(u.text\gsub '%s+', ' ')\sub 1, 120}"

    if #misses > 0
        print "\n== Manques (pièce attendue en base ET rendue, clé non retrouvée)"
        for m in *misses
            other = m.other and "#{m.other.id}:#{m.other.version}" or "—"
            print "#{m.date}\t#{m.hora}\t#{m.genre}\t#{m.key}\t#{other}\t#{(m.text\gsub '%s+', ' ')\sub 1, 120}"

    if #extras > 0
        print "\n== Trouvées hors attendus (pièces découpées que le corpus ne liste pas)"
        seen = {}
        for x in *extras
            id = "#{x.date}\t#{x.hora}\t#{x.genre}\t#{x.key}"
            continue if seen[id]
            seen[id] = true
            print "#{id}\t#{(x.text\gsub '%s+', ' ')\sub 1, 100}"

    db\close!

opts = parse_args!
if opts.audit
    audit opts
else
    report opts
