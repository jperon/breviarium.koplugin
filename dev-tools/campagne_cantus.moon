-- Campagne « office chanté contre les sources d'autorité ».
--
-- Pour chaque date demandée, et pour toutes les heures, génère l'office comme
-- le plugin (breviarium.office_hours + store SQLite, mêmes passes de rendu que
-- cantus_probe --audit : invitatoire, psalmodie, cantus), puis écrit une ligne
-- TSV par pièce chantable réellement rendue, avec le chant GregoBase retenu,
-- sa version, son mode, le ton psalmodique rendu, la similarité texte DO /
-- paroles GABC et la page du Liber Usualis 1961 quand elle est connue.
--
-- Les versets d'un psaume ou d'un cantique ne sont pas des pièces : ils sont
-- psalmodiés sur le ton de l'antienne, pas notés un à un. Un psaume ou
-- cantique donne donc UNE ligne (premier verset en incipit, statut
-- « psalmodié » si un ton est rendu, « texte seul » sinon), comptée à part
-- dans le résumé.
--
-- Sources (toutes en lecture seule) :
--   BREVIARIUM_DB / --db          base liturgique du plugin
--   GABC_SRC / --gabc             dossier de gabc.koplugin
--   GABC_DB / --gregobase         base GregoBase exportée (celle du lookup)
--   GABC_WORK / --work            base de travail GregoBase, pour les sources
--                                 et les paroles (obligatoire)
--
-- Usage :
--   LD_LIBRARY_PATH=<sqlite nix>/lib KOREADER_DIR=<koreader> \
--     BREVIARIUM_DB=… GABC_SRC=… GABC_DB=… \
--     dev-tools/moonrun dev-tools/campagne_cantus.moon \
--       [--dates A,B,…] [--dates-file F] [--out TSV]
--
--   --dates A,B,…     dates AAAA-MM-JJ séparées par des virgules
--   --dates-file F    une date par ligne, # = commentaire (défaut :
--                     dev-tools/campagne_cantus_dates.txt)
--   --out F           TSV dans F (défaut : stdout)
--   --db, --gabc, --gregobase, --work   voir ci-dessus
--
-- Le TSV va sur stdout (ou --out) ; le résumé par date et global va sur
-- stderr : nombre de pièces par statut (psaumes/cantiques comptés à part) et
-- liste des drapeaux, un par ligne.
--
-- Drapeaux (un motif chacun) :
--   - statut « texte seul » ou « absente de la base » ;
--   - version retenue autre que Solesmes 1961/Solesmes alors qu'une autre
--     version du même texte, avec page LU 1961, existe dans la base de
--     travail ;
--   - similarité texte DO / paroles GABC < 0,9 : Dice sur les ENSEMBLES de
--     mots normalisés par gabc_norm (sans doublons), ou, pour les répons,
--     couverture des paroles GABC par le texte DO, la meilleure des deux.
--     Les mots absents de part et d'autre (10 au plus de chaque côté) sont
--     imprimés avec le drapeau ;
--   - pas de page LU 1961 pour la pièce retenue (information, pas erreur) ;
--   - mode de l'antienne incompatible avec le ton psalmodique rendu (ou
--     antienne utilisée aux psaumes sans ton résolu) ;
--   - psaume/cantique sans ton psalmodique rendu (un seul drapeau par
--     psaume, jamais un par verset).

saved_print = _G.print
_G.print = ->
require "ffi/loadlib"
_G.print = saved_print

SCRIPT_DIR = os.getenv "MOONRUN_DIR" or "."
do
    package.moonpath = "#{SCRIPT_DIR}/?.moon;" .. (package.moonpath or "")
common = require "cantus_common"

VERSION = common.VERSION
PREFS = common.PREFS
need = common.need
trim = common.trim

DEFAULT_WORK = os.getenv("GABC_WORK") or ""
DEFAULT_DATES_FILE = SCRIPT_DIR .. "/campagne_cantus_dates.txt"

HOURS_ORDER = { "Matutinum", "Laudes", "Prima", "Tertia", "Sexta", "Nona", "Vespera", "Completorium" }
HOUR_RANK = {}
for i, hora in ipairs HOURS_ORDER
    HOUR_RANK[hora] = i

STATUSES = { "notée", "texte seul", "absente de la base" }
PSALM_STATUSES = { "psalmodié", "texte seul" }
PSALM_GENRE = "psaume/cantique"

-- ---------------------------------------------------------------------------
-- Arguments.

parse_args = ->
    opts = {
        dates: nil
        dates_file: nil
        db: os.getenv("BREVIARIUM_DB") or ""
        gabc: os.getenv("GABC_SRC") or ""
        gregobase: os.getenv("GABC_DB") or ""
        work: DEFAULT_WORK
        out: nil
    }
    i = 1
    while arg and arg[i]
        a = arg[i]
        if a == "--dates"
            i += 1
            opts.dates = arg[i]
        elseif a == "--dates-file"
            i += 1
            opts.dates_file = arg[i]
        elseif a == "--db"
            i += 1
            opts.db = arg[i]
        elseif a == "--gabc"
            i += 1
            opts.gabc = arg[i]
        elseif a == "--gregobase"
            i += 1
            opts.gregobase = arg[i]
        elseif a == "--work"
            i += 1
            opts.work = arg[i]
        elseif a == "--out"
            i += 1
            opts.out = arg[i]
        else
            io.stderr\write "option inconnue : #{a}\n"
            os.exit 2
        i += 1
    opts

valid_date = (date) ->
    (date\match "^%d%d%d%d%-%d%d%-%d%d$") != nil

read_dates = (opts) ->
    list = {}
    if opts.dates
        for d in opts.dates\gmatch "[^,]+"
            d = trim d
            list[#list + 1] = d if d != ""
    else
        path = opts.dates_file or DEFAULT_DATES_FILE
        ok, err = pcall ->
            for line in io.lines path
                line = trim (line\gsub "#.*$", "")
                continue if line == ""
                for d in line\gmatch "%S+"
                    list[#list + 1] = d
        unless ok
            io.stderr\write "liste de dates illisible (#{path}) : #{tostring err}\n"
            os.exit 2
    seen = {}
    unique = {}
    for d in *list
        unless valid_date d
            io.stderr\write "date invalide : #{d}\n"
            os.exit 2
        unless seen[d]
            seen[d] = true
            unique[#unique + 1] = d
    unique

-- ---------------------------------------------------------------------------
-- Base de travail GregoBase (lecture seule) : sources, page LU, paroles.

LU_PATTERN = "Liber Usualis, Solesmes, 1961, p%.%s*%[?(%d+)"

lu_page = (sources) ->
    return "" unless sources
    (tostring(sources)\match LU_PATTERN) or ""

open_work = (path) ->
    deps = require("gabc_env").get!
    ok, db = pcall deps.open_db, path
    unless ok and db
        io.stderr\write "base de travail GregoBase illisible (#{path}) : #{tostring db}\n"
        os.exit 2
    db

prepare_work = (db) ->
    {
        info: db\prepare [[
            SELECT c.version, c.mode, c.sources, l.lyrics
            FROM chants c LEFT JOIN chant_lyrics l ON l.chant_id = c.id
            WHERE c.id = ?]]
        lu: db\prepare [[
            SELECT c.version, c.sources
            FROM do_matches m JOIN chants c ON c.id = m.gregobase_id
            WHERE m.key = ?]]
    }

-- ---------------------------------------------------------------------------
-- Similarité texte DO / paroles GABC : sur les ENSEMBLES de mots normalisés
-- (accents, æ/œ, j/i, v/u, ponctuation : gabc_norm), sans doublons. Un texte DO
-- qui répète une réponse (« R. … R. … ») ne doit pas être pénalisé quand les
-- paroles GABC ne la répètent pas ; pour les répons, la couverture (part des
-- mots distincts des paroles GABC présents dans le texte DO) est aussi
-- calculée, et la meilleure des deux mesures est retenue.

-- Mots distincts d'un texte normalisé, dans l'ordre de première apparition.
word_set = (s) ->
    seen = {}
    order = {}
    for word in s\gmatch "%S+"
        unless seen[word]
            seen[word] = true
            order[#order + 1] = word
    { :seen, :order, n: #order }

-- L'EUOUAE (terminaison du psaume) est chantée dans l'antienne mais n'est pas
-- du texte : « e u o u a e » en fin de paroles GABC est retiré avant comparaison.
strip_euouae = (s) ->
    s = tostring(s or "")
    while true
        stripped = s\gsub "%s*e%s+u%s+o%s+u%s+a%s+e%s*$", " "
        break if stripped == s
        s = stripped
    s

-- Comparaison des ensembles : Dice, couverture des paroles GABC par le texte
-- DO, et mots absents de chaque côté (pour rendre un drapeau lisible).
compare_text = (norm, a, b) ->
    A = word_set norm.normalize_text tostring(a or "")
    B = word_set strip_euouae norm.normalize_text tostring(b or "")
    return nil if A.n == 0 or B.n == 0
    shared = 0
    for word in *A.order
        shared += 1 if B.seen[word]
    {
        dice: 2 * shared / (A.n + B.n)
        coverage: shared / B.n
        missing_in_do: [word for word in *B.order when not A.seen[word]]
        missing_in_gabc: [word for word in *A.order when not B.seen[word]]
    }

-- Paroles d'un GABC : texte hors en-tête, hors groupes de notes (…) et de
-- NABC {…}, hors balises (<b>, <sp>…</sp>) et hors rubriques.
gabc_lyrics = (gabc) ->
    body = tostring(gabc or "")
    body = (body\match "^.-%%%%\n(.*)$") or body
    body = body\gsub "<sp>.-</sp>", " "
    body = body\gsub "%b()", " "
    body = body\gsub "%b{}", " "
    body = body\gsub "<[^>]*>", " "
    body

-- ---------------------------------------------------------------------------
-- Étiquettes de la campagne : le genre de l'audit, avec les pièces propres de
-- la psalmodie nommées explicitement.

campaign_genre = (u, pass) ->
    if pass == "psalm"
        return "capitule" if u.genre == "capitulum"
        return "leçon brève" if u.genre == "lectio_brevis"
    label = common.labelOf u, pass
    if label == "répons long"
        return "grand répons"
    label

is_noted = (value) ->
    if type(value) == "table"
        for part in *value
            if type(part) == "string" and (part\find "<div class=\"cantus\">", 1, true)
                return true
        return false
    type(value) == "string" and (value\find "<div class=\"cantus\">", 1, true) != nil

-- ---------------------------------------------------------------------------
-- Campagne.

campaign = (opts) ->
    dates = read_dates opts
    { :norm, :psalmodia, :invit, :db, :support } = common.openAuditDeps opts
    cantus = require "breviarium.render.cantus"
    tones = require "gabc_tones"

    work_db = open_work opts.work
    stmts = prepare_work work_db

    -- Cache par identifiant de chant et par clé de texte DO.
    info_cache = {}
    lu_cache = {}

    chant_info = (id) ->
        id = tonumber id
        return nil unless id
        cached = info_cache[id]
        return cached or nil unless cached == nil
        row = stmts.info\reset!\bind(id)\step!
        if row
            info_cache[id] = {
                version: row[1] or ""
                mode: row[2] and tostring(row[2]) or ""
                sources: row[3] or ""
                lyrics: row[4]
            }
        else
            info_cache[id] = false
        info_cache[id] or nil

    lu_versions = (key) ->
        return {} if not key or key == ""
        cached = lu_cache[key]
        return cached if cached
        out = {}
        seen = {}
        row = stmts.lu\reset!\bind(key)\step!
        while row
            page = lu_page row[2]
            if page != ""
                label = "#{row[1] or '?'} (p. #{page})"
                unless seen[label]
                    seen[label] = true
                    out[#out + 1] = label
            row = stmts.lu\step!
        lu_cache[key] = out
        out

    -- Toutes les recherches SQLite des passes passent par ce mandataire :
    -- on enregistre le résultat exact du lookup (genre, repli, parties de
    -- répons) pour chaque unité, sans toucher au code de rendu.
    events = {}
    proxy = setmetatable {}, __index: (self, key) ->
        value = db[key]
        if type(value) == "function"
            (...) ->
                args = { ... }
                -- Appel par `: ` : self est le mandataire, la vraie base
                -- attend le sien.
                args[1] = db if args[1] == self
                result = value unpack args
                if key == "lookup" or key == "lookup_responsory"
                    events[#events + 1] = { :key, :args, :result }
                result
        else
            value

    hours = {}
    for entry in *support.HOURS
        hours[entry[1]] = true
    n_render = 0
    ctx = {
        api: { render_png: (gabc, o) ->
            n_render += 1
            "campagne/segment-#{n_render}.png"
        }
        base: need(opts.gregobase, "--gregobase / GABC_DB")
        lookup_db: proxy
        :hours
        prefs: PREFS
        width: 772
        note: 1
        text: 1
        nabc: 1
    }
    makeC = support.makeChant ctx, "campagne.files", "campagne.files"
    makeP = support.makePsalmChant ctx, "campagne.files", "campagne.files"
    makeI = support.makeInvitatoriumChant ctx, "campagne.files", "campagne.files"

    meta_cache = {}
    tone_cache = {}
    all_rows = {}
    flags_by_date = {}
    current_date = nil
    -- Compteur d'unités dans l'ordre du texte : sert de `seq` aux lignes et aux
    -- groupes de psaumes, qui ne sont écrits qu'après la passe.
    n_units = 0
    -- Un psaume ou cantique = un groupe de versets consécutifs ; il devient une
    -- seule ligne après la passe de psalmodie (flush_psalms).
    psalm_groups = {}
    current_psalm = nil
    last_psalm_hora = nil

    select_meta = (captured) ->
        hit = nil
        parts = nil
        absent = false
        for event in *captured
            if event.key == "lookup_responsory"
                if event.result
                    for part in *event.result
                        if part.chant_id
                            parts = event.result
                            break
            elseif event.key == "lookup"
                absent = true unless event.result
                hit = event.result if not hit and event.result
        { :hit, :parts, :absent }

    make_meta = (sel) ->
        meta = { absent: sel.absent }
        if sel.parts
            for part in *sel.parts
                if part.chant_id
                    meta.id = tonumber part.chant_id
                    meta.gabc = meta.gabc or part.gabc
                    break
        elseif sel.hit
            meta.id = tonumber sel.hit.id
            meta.version = sel.hit.version and tostring(sel.hit.version) or ""
            meta.mode = sel.hit.mode and tostring(sel.hit.mode) or ""
            meta.gabc = sel.hit.gabc
        info = meta.id and chant_info meta.id
        if info
            meta.version = info.version if (meta.version or "") == "" and info.version != ""
            meta.mode = info.mode if (meta.mode or "") == "" and info.mode != ""
            meta.sources = info.sources
            meta.lyrics = info.lyrics
        meta

    declared_mode = (gabc, db_mode) ->
        annotation = gabc and (gabc\match "annotation:%s*(%d)")
        return annotation if annotation
        header = gabc and (gabc\match "mode:%s*(%d+)")
        return header if header
        tostring(db_mode or "")\match "^(%d+)"

    piece_mode = (gabc, db_mode) ->
        header = gabc and (gabc\match "mode:%s*(%d+)")
        return header if header
        tostring(db_mode or "")\match "^(%d+)"

    incipit = (text) ->
        s = norm.normalize_text tostring(text or "")
        s = (s\gsub "%s+", " ")\gsub "^%s+", ""
        s\sub 1, 60

    -- Les drapeaux de statut restent un par ligne rendue ; les autres
    -- (version, similarité, page LU, mode) concernent la pièce : le même
    -- chant répété (antienne de chaque psaume, versets d'un psaume) ne les
    -- répète pas.
    flag_seen = {}
    add_flag = (row, kind, motif) ->
        if kind != "texte seul" and kind != "absente de la base"
            signature = "#{row.date}\0#{row.hora}\0#{kind}\0#{row.chant_id}\0#{row.text_key}"
            return if flag_seen[signature]
            flag_seen[signature] = true
        row.flags[#row.flags + 1] = { :kind, :motif }

    -- Liste lisible des mots manquants : 10 au plus, le reste compté.
    missing_words = (words) ->
        words or= {}
        return "aucun" if #words == 0
        shown = [w for i, w in ipairs(words) when i <= 10]
        text = table.concat shown, " "
        text ..= " … (#{#words - 10} de plus)" if #words > 10
        text

    flag_row = (row) ->
        if row.statut != "notée"
            add_flag row, row.statut,
                row.statut == "texte seul" and "texte seul" or "absente de la base"
        if row.chant_id != ""
            version = row.version
            if version != "" and version != "Solesmes" and version != "Solesmes 1961"
                lus = lu_versions row.text_key
                if #lus > 0
                    add_flag row, "version",
                        "version #{version} alors que #{table.concat lus, ', '} avec LU 1961 existe"
            if row.similarite and row.similarite < 0.9
                motif = string.format "similarité %.2f < 0.9", row.similarite
                if row.sim_detail
                    motif ..= " ; absents du DO : " .. missing_words row.sim_detail.missing_in_do
                    motif ..= " ; absents du GABC : " .. missing_words row.sim_detail.missing_in_gabc
                add_flag row, "similarité", motif
            if row.lu == ""
                add_flag row, "page LU", "pas de page LU 1961"
        if row.mode_flag
            add_flag row, "mode", row.mode_flag

    -- Texte du verset sans son marqueur DO (« /:109:1a:/ »).
    verse_content = (text) ->
        (tostring(text or "")\match "^/:%d+:%d+[a-z]?:/%s+(.+)$") or tostring(text or "")

    record = (u, value, pass, captured) ->
        return unless u and u.hora
        sel = select_meta captured
        -- Le ton de l'antienne est mémorisé AVANT le retour des versets non
        -- émis : quand le verset 1 est entièrement couvert par l'antienne,
        -- makeP fait le lookup puis renvoie "" ; les versets suivants n'ont
        -- plus de lookup (cache du plugin) et la campagne les croirait sans
        -- ton alors que le psaume est bien psalmodié.
        tone = nil
        if pass == "psalm" and u.antiphon
            antiphon_key = "#{u.hora}\0#{norm.text_key norm.normalize_text u.antiphon}"
            if tone_cache[antiphon_key] == nil
                if sel.hit
                    t = psalmodia.tone tones, sel.hit.gabc,
                        psalmodia.modeFor(sel.hit.mode, u.antiphon),
                        { hora: u.hora, day_name: u.day_name }
                    tone_cache[antiphon_key] = t and
                        { name: t.name, mode: t.mode, fallback: t.fallback } or false
                else
                    tone_cache[antiphon_key] = false
            tone = tone_cache[antiphon_key] or nil
        return if value == ""
        n_units += 1
        noted = is_noted value
        genre = campaign_genre u, pass
        raw_text = tostring(u.text or "")
        cmp_text = raw_text
        cmp_text = tostring(u.raw or "") if u.genre == "responsorium" and u.raw
        cmp_text = tostring u.antiphon if (pass == "psalm" or pass == "invit") and u.antiphon
        key_genre = u.genre or "autre"
        key_genre = "antiphona" if (pass == "psalm" and u.antiphon) or u.genre == "invitatorium"
        meta_key = "#{u.hora}\0#{key_genre}\0#{norm.text_key norm.normalize_text cmp_text}"
        -- Les versets du psaume 94 de l'invitatoire se chantent sur le ton
        -- d'invitatoire, pas sur le chant de l'antienne : ne pas leur prêter
        -- l'identifiant de celle-ci.
        invit_verse = pass == "invit" and u.antiphon and
            not (norm.normalize_text(u.text or "")\find(norm.normalize_text(u.antiphon), 1, true))
        meta = nil
        if invit_verse
            meta = { absent: false }
        else
            meta = meta_cache[meta_key]
            unless meta
                meta = make_meta sel
                meta_cache[meta_key] = meta

        -- Versets de psaume/cantique : psalmodiés sur le ton de l'antienne, pas
        -- notés un à un. Un groupe par psaume (le Gloria le clôt), une seule
        -- ligne émise au flush, après la passe.
        if genre == PSALM_GENRE
            -- Nouveau psaume : changement d'heure, verset 1, ou suite qui ne
            -- continue pas le groupe (verset 1 sauté parce que l'antienne le
            -- couvre entièrement, ou Gloria déjà passé).
            new_group = u.hora != last_psalm_hora or not current_psalm or
                u.verse_index == 1 or
                (u.verse_index != 0 and u.verse_index != (current_psalm.last_index or 0) + 1)
            if new_group
                current_psalm = {
                    date: current_date
                    hora: u.hora
                    genre: genre
                    incipit: incipit verse_content(raw_text)
                    statut: tone and "psalmodié" or "texte seul"
                    chant_id: meta.id and tostring(meta.id) or ""
                    version: meta.version or ""
                    mode: piece_mode(meta.gabc, meta.mode) or ""
                    ton: tone and tone.name or ""
                    similarite: nil
                    lu: meta.sources and lu_page(meta.sources) or ""
                    text_key: norm.text_key norm.normalize_text cmp_text
                    last_index: u.verse_index
                    flags: {}
                    seq: n_units
                }
                psalm_groups[#psalm_groups + 1] = current_psalm
                last_psalm_hora = u.hora
            else
                current_psalm.last_index = u.verse_index
                if tone and current_psalm.ton == ""
                    current_psalm.ton = tone.name
                    current_psalm.statut = "psalmodié"
            return

        row = {
            date: current_date
            hora: u.hora
            genre: genre
            incipit: incipit raw_text
            statut: noted and "notée" or
                (meta.id and "texte seul") or
                (meta.absent and "absente de la base") or "texte seul"
            chant_id: meta.id and tostring(meta.id) or ""
            version: meta.version or ""
            mode: piece_mode(meta.gabc, meta.mode) or ""
            ton: ""
            similarite: nil
            sim_detail: nil
            lu: meta.sources and lu_page(meta.sources) or ""
            text_key: norm.text_key norm.normalize_text cmp_text
            flags: {}
            seq: n_units
        }

        -- Sans gabc propre à la pièce (versets pointés de la psalmodie), la
        -- similarité n'a pas de sens : les paroles comparées seraient celles
        -- de l'antienne, pas celles du verset.
        if pass != "psalm" and not invit_verse and meta.id
            sim = compare_text norm, cmp_text, meta.lyrics or gabc_lyrics meta.gabc
            if sim
                -- Les répons répètent le texte DO (R. … R. …) que les paroles
                -- GABC ne répètent pas : la couverture des paroles par le DO
                -- complète la mesure d'ensemble.
                row.similarite = if u.genre == "responsorium"
                    math.max sim.dice, sim.coverage
                else
                    sim.dice
                row.sim_detail = sim

        if pass == "cantus" and u.genre == "antiphona"
            antiphon_key = "#{u.hora}\0#{norm.text_key norm.normalize_text u.text}"
            tone = tone_cache[antiphon_key]
            if tone
                row.ton = tone.name
                declared = declared_mode meta.gabc, meta.mode
                if declared and tone.mode and tonumber(declared) != tonumber(tone.mode)
                    row.mode_flag = "mode #{declared} ≠ ton rendu #{tone.name}"
            elseif tone == false
                declared = declared_mode meta.gabc, meta.mode
                if declared
                    row.mode_flag = "mode #{declared} sans ton psalmodique rendu"

        flag_row row
        all_rows[#all_rows + 1] = row
        bucket = flags_by_date[current_date]
        unless bucket
            bucket = {}
            flags_by_date[current_date] = bucket
        bucket[#bucket + 1] = row

    -- Fin de la passe de psalmodie : chaque psaume/cantique accumulé devient
    -- une ligne (statut « psalmodié » quand le ton de l'antienne est rendu).
    flush_psalms = ->
        for group in *psalm_groups
            if group.ton == ""
                group.flags[#group.flags + 1] = {
                    kind: "psaume sans ton"
                    motif: "psaume/cantique sans ton psalmodique rendu"
                }
            all_rows[#all_rows + 1] = group
            bucket = flags_by_date[group.date]
            unless bucket
                bucket = {}
                flags_by_date[group.date] = bucket
            bucket[#bucket + 1] = group
        psalm_groups = {}
        current_psalm = nil
        last_psalm_hora = nil

    wrap = (fn, pass) -> (u) ->
        before = #events
        value = fn u
        captured = {}
        for i = before + 1, #events
            captured[#captured + 1] = events[i]
        record u, value, pass, captured
        value

    chantC = wrap makeC, "cantus"
    chantP = wrap makeP, "psalm"
    chantI = wrap makeI, "invit"

    out = if opts.out then io.open(opts.out, "w") else io.stdout
    unless out
        io.stderr\write "sortie impossible : #{opts.out}\n"
        os.exit 2
    out\write "date\thora\tgenre\tincipit\tstatut\tchant_id\tversion\tmode\tton_psalmique\tsimilarite\tlu_1961\n"

    cell = (value) -> (tostring(value or "")\gsub "[\t\r\n]+", " ")

    t0 = os.time!
    for date in *dates
        current_date = date
        y, m, d = date\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
        text = common.office_text need(opts.db, "--db / BREVIARIUM_DB"), tonumber(y), tonumber(m), tonumber(d)
        invit.replace text, chantI
        psalmodia.replace text, chantP
        flush_psalms!
        cantus.replace text, chantC

        rows = flags_by_date[date] or {}
        table.sort rows, (a, b) ->
            ra = HOUR_RANK[a.hora] or 99
            rb = HOUR_RANK[b.hora] or 99
            return ra < rb if ra != rb
            a.seq < b.seq
        for row in *rows
            out\write table.concat {
                cell(row.date)
                cell(row.hora)
                cell(row.genre)
                cell(row.incipit)
                cell(row.statut)
                cell(row.chant_id)
                cell(row.version)
                cell(row.mode)
                cell(row.ton)
                row.similarite and string.format("%.2f", row.similarite) or ""
                cell(row.lu)
            }, "\t"
            out\write "\n"
    elapsed = os.time! - t0

    if out != io.stdout
        out\close!

    -- -----------------------------------------------------------------------
    -- Résumé : statuts par date et global, puis les drapeaux.

    flag_counts = (rows) ->
        counts = {}
        for row in *rows
            for flag in *row.flags
                counts[flag.kind] = (counts[flag.kind] or 0) + 1
        counts

    is_psalm = (row) -> row.genre == PSALM_GENRE

    status_counts = (rows) ->
        counts = {}
        for status in *STATUSES
            counts[status] = 0
        for row in *rows
            continue if is_psalm row
            counts[row.statut] = (counts[row.statut] or 0) + 1
        counts

    -- Les psaumes/cantiques sont comptés à part : une ligne par psaume, pas
    -- une par verset, et leur statut est « psalmodié » ou « texte seul ».
    psalm_status_line = (rows) ->
        psalms = [row for row in *rows when is_psalm row]
        return nil if #psalms == 0
        counts = {}
        for status in *PSALM_STATUSES
            counts[status] = 0
        for row in *psalms
            counts[row.statut] = (counts[row.statut] or 0) + 1
        parts = {}
        for status in *PSALM_STATUSES
            parts[#parts + 1] = "#{status} #{counts[status] or 0}"
        "psaumes/cantiques : #{table.concat parts, ' ; '} ; total #{#psalms}"

    status_line = (rows) ->
        counts = status_counts rows
        parts = {}
        for status in *STATUSES
            parts[#parts + 1] = "#{status} #{counts[status] or 0}"
        n_pieces = 0
        n_pieces += 1 for row in *rows when not is_psalm row
        line = "#{table.concat parts, ' ; '} ; total #{n_pieces}"
        psalm_line = psalm_status_line rows
        line ..= " || " .. psalm_line if psalm_line
        line

    flag_line = (rows) ->
        counts = flag_counts rows
        kinds = [kind for kind in pairs counts]
        table.sort kinds
        parts = {}
        for kind in *kinds
            parts[#parts + 1] = "#{kind} #{counts[kind]}"
        table.concat parts, " ; "

    err = io.stderr
    for date in *dates
        rows = flags_by_date[date] or {}
        err\write "\n== #{date}\n"
        err\write "   statut : #{status_line rows}\n"
        err\write "   drapeaux : #{flag_line rows}\n"
        for row in *rows
            for flag in *row.flags
                err\write "   #{row.hora}\t#{row.genre}\t#{row.incipit}\t#{flag.motif}\n"

    err\write "\n== Global\n"
    err\write "   statut : #{status_line all_rows}\n"
    err\write "   drapeaux : #{flag_line all_rows}\n"
    err\write "   #{#dates} dates, #{#all_rows} lignes, #{n_render} gravures factices, #{elapsed} s\n"

    work_db\close!
    db\close!

opts = parse_args!
unless opts.work != ""
    io.stderr\write "--work / GABC_WORK manquant : le passer en option ou par variable d'environnement\n"
    os.exit 2
campaign opts
