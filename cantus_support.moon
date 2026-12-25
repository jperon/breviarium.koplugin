-- Support de l'« Officium cum cantu » : détection de gabc.koplugin, réglages
-- persistés (heures, ordre des versions), identité de cache et fabrication du
-- callback de rendu utilisé par plugin.moon.
--
-- Adaptateur KOReader (lfs, Screen, LuaSettings, gabc) : hors de lib/, comme
-- store_sqlite.moon. Aucune erreur si gabc.koplugin est absent : toutes les
-- fonctions de statut renvoient nil et l'entrée de menu n'est pas offerte.
--
-- API gabc utilisée (voir le README de gabc.koplugin, « API pour autres
-- plugins ») : gabc_api.available()/render_png(), gabc_lookup.open()/
-- handle\lookup()/handle\lookup_responsory()/versions!/meta!. Le dossier du
-- plugin est ajouté explicitement à package.path, comme le recommande ce
-- README : on ne dépend ni de l'ordre de chargement des plugins ni d'une
-- instance ui.gabc.

lfs = require "libs/libkoreader-lfs"
logger = require "logger"
_ = require "gettext"
md5 = require("ffi/sha2").md5
import htmlEscape from require "breviarium.render.text"
cantus = require "breviarium.render.cantus"
psalmodia = require "breviarium.render.psalmodia"
invitatorium = require "breviarium.render.invitatorium"
profil = require "breviarium.profil"

PLUGIN_DIR = (debug.getinfo(1, "S").source\match "@(.*/)") or "./"

BASE_RELATIVE = "data/gregobase-office.sqlite"

-- Heures canoniques, dans l'ordre de l'office : { identifiant interne,
-- libellé latin affiché par le menu }.
HOURS = {
    { "Matutinum", "Matutinum" }
    { "Laudes", "Laudes" }
    { "Prima", "Prima" }
    { "Tertia", "Tertia" }
    { "Sexta", "Sexta" }
    { "Nona", "Nona" }
    { "Vespera", "Vesperæ" }
    { "Completorium", "Completorium" }
}

HOUR_IDS = {}
for entry in *HOURS
    HOUR_IDS[entry[1]] = true

-- Ordre demandé par défaut : les quatre versions les plus courantes, les
-- autres venant ensuite (voir orderedVersions).
DEFAULT_PREFS = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }

cantus_support = {}

cantus_support.HOURS = HOURS

dirOf = (path) ->
    ((path\gsub "/+$", "")\match "^(.*)/[^/]+$") or "."

isDir = (path) -> lfs.attributes(path, "mode") == "directory"
isFile = (path) -> lfs.attributes(path, "mode") == "file"

-- Dossiers où chercher gabc.koplugin : à côté de ce plugin (custom_plugins/
-- ou plugins/), puis les deux dossiers de plugins de KOReader, puis le
-- dossier de plugins de l'utilisateur.
candidateDirs = ->
    root = dirOf PLUGIN_DIR
    plugins_dir = dirOf root
    koreader = dirOf plugins_dir
    dirs = {
        root .. "/gabc.koplugin"
        plugins_dir .. "/gabc.koplugin"
        koreader .. "/plugins/gabc.koplugin"
        koreader .. "/custom_plugins/gabc.koplugin"
    }
    ok, DataStorage = pcall require, "datastorage"
    if ok and DataStorage and DataStorage.getDataDir
        data_dir = DataStorage\getDataDir!
        dirs[#dirs + 1] = data_dir .. "/plugins/gabc.koplugin" if data_dir and data_dir != "."
    dirs

findGabc = ->
    for dir in *candidateDirs!
        return dir if isDir(dir) and isFile(dir .. "/gabc_api.lua")
    nil

-- Empreinte du code de gabc.koplugin : l'office cum cantu et ses images ne
-- doivent pas survivre à une correction déployée de gabc (tons de psalmodie,
-- latin, police, moteur de gravure…). gabc livre un sidecar
-- <module>.lua.sha256 (sha256 du .moon) avec chaque module d'exécution : les
-- concaténer donne cette identité sans lire les sources. Repli pour les deux
-- modules dont une correction change à coup sûr la psalmodie ou la gravure
-- (gabc_tones.lua, gabc_engine.lua) quand leur sidecar manque : taille et mtime.
readFile = (path) ->
    f = io.open path, "rb"
    return nil unless f
    content = f\read "*a"
    f\close!
    content

-- Dossiers de gabc qui ne sont pas du code d'exécution : leurs sidecars ne
-- doivent pas invalider l'office. Seuls ceux-là sont écartés, donc un nouveau
-- dossier d'exécution (exsurge/) est suivi sans rien changer ici.
GABC_NON_RUNTIME = {}
for name in *{ "dev-tools", "docs", "spec", "test" }
    GABC_NON_RUNTIME[name] = true

collectGabcHashes = (dir, prefix, entries) ->
    for name in lfs.dir dir
        continue if name == "." or name == ".." or name\match "^%."
        path = dir .. "/" .. name
        mode = lfs.attributes path, "mode"
        if mode == "directory"
            continue if GABC_NON_RUNTIME[name]
            collectGabcHashes path, prefix .. name .. "/", entries
        elseif mode == "file" and name\match "%.lua%.sha256$"
            hash = (readFile(path) or "")\match "^%x+"
            entries[prefix .. name] = hash if hash

gabcCodeFingerprint = (dir) ->
    return nil unless isDir dir
    entries = {}
    -- Une lecture qui échoue (droits) ne doit pas empêcher l'office : les
    -- sidecars déjà lus et le repli ci-dessous restent utilisables.
    pcall collectGabcHashes, dir, "", entries
    for name in *{ "gabc_engine.lua", "gabc_tones.lua" }
        continue if entries[name .. ".sha256"]
        attrs = lfs.attributes dir .. "/" .. name
        if attrs and attrs.mode == "file"
            entries[name] = "#{attrs.size}:#{attrs.modification}"
    lines = ["#{name}:#{value}" for name, value in pairs entries]
    return nil if #lines == 0
    table.sort lines
    md5 table.concat lines, "\n"

cached_gabc_code_key = nil

-- Empreinte du code gabc, calculée une fois par processus (comme son statut :
-- installer ou mettre à jour gabc demande une relance de KOReader). Un `dir`
-- explicite force un calcul immédiat (spec).
cantus_support.gabcCodeKey = (dir) ->
    if dir
        return gabcCodeFingerprint dir
    unless cached_gabc_code_key
        found = findGabc!
        cached_gabc_code_key = (found and gabcCodeFingerprint(found)) or ""
    cached_gabc_code_key

loaded_api = nil

-- Ajoute le dossier de gabc à package.path puis charge son API. Le calcul
-- n'est fait qu'une fois : `available()` charge le moteur de gravure.
loadApi = (dir) ->
    return loaded_api if loaded_api
    handle = profil.start "modules", "gabc_api"
    package.path = dir .. "/?.lua;" .. dir .. "/?/init.lua;" ..
        dir .. "/engine/?.lua;" .. dir .. "/engine/?/init.lua;" .. package.path
    ok, api = pcall require, "gabc_api"
    profil.stop handle, ok and "ok" or tostring(api) if handle
    return nil unless ok and api
    handle = profil.start "modules", "gabc_engine"
    ok, available = pcall api.available
    profil.stop handle, (ok and available) and "ok" or tostring(available) if handle
    return nil unless ok and available
    loaded_api = api
    api

checked_status = false
cached_status = nil

-- Statut complet, mémorisé : { dir, base, api }. nil quand gabc.koplugin est
-- absent, quand sa base n'est pas installée ou quand son moteur ne démarre
-- pas. Vérifié une fois par processus (menu et offices cum cantu).
cantus_support.status = ->
    return cached_status if checked_status
    checked_status = true
    dir = findGabc!
    return nil unless dir
    base = dir .. "/" .. BASE_RELATIVE
    return nil unless isFile base
    api = loadApi dir
    return nil unless api
    cached_status = { :dir, :base, :api }
    cached_status

cantus_support.available = -> cantus_support.status! != nil

fetch = nil
settings = ->
    fetch or= require "breviarium_fetch"
    fetch.getSettings!

-- Heures cochées : toutes par défaut ; une heure explicitement décochée est
-- stockée à false, les autres restent vraies (un ajout d'heure future serait
-- donc cochée par défaut).
cantus_support.getHours = ->
    saved = settings!\readSetting "cantus_hours"
    hours = {}
    for entry in *HOURS
        id = entry[1]
        hours[id] = (saved == nil) or (saved[id] != false)
    hours

cantus_support.setHours = (hours) ->
    s = settings!
    s\saveSetting "cantus_hours", hours
    s\flush!

cantus_support.toggleHour = (id) ->
    hours = cantus_support.getHours!
    hours[id] = not hours[id]
    cantus_support.setHours hours
    hours

cantus_support.hoursKey = (hours) ->
    ids = [entry[1] for entry in *HOURS when hours[entry[1]]]
    table.concat ids, ","

-- « Versus et recitativa notare » : noter les pièces récitées dont le GABC est
-- généré à partir du texte (leçon brève, capitule, Adjutorium nostrum,
-- versicules sur les trois tons de versicule, LU p. 118-119). Désactivé par
-- défaut : ces pièces restent en texte.
-- Les pièces venues de la base (Custódi nos, bénédiction, Jube domne,
-- Converte nos, Incipit…) et la psalmodie ne dépendent pas de ce réglage.
cantus_support.getRecitativa = ->
    settings!\readSetting("cantus_recitativa", false) and true or false

cantus_support.setRecitativa = (enabled) ->
    s = settings!
    s\saveSetting "cantus_recitativa", enabled and true or false
    s\flush!

cantus_support.toggleRecitativa = ->
    value = not cantus_support.getRecitativa!
    cantus_support.setRecitativa value
    value

cantus_support.getPrefs = ->
    saved = settings!\readSetting "cantus_prefs"
    if type(saved) == "table" and #saved > 0
        return saved
    { unpack DEFAULT_PREFS }

cantus_support.setPrefs = (prefs) ->
    s = settings!
    if prefs and #prefs > 0
        s\saveSetting "cantus_prefs", prefs
    else
        s\delSetting "cantus_prefs"
    s\flush!

-- Versions disponibles dans la base, les plus fournies d'abord (compteur
-- décroissant, puis nom) : sert à compléter l'ordre des préférences.
availableVersions = (base) ->
    ok, lookup = pcall require, "gabc_lookup"
    return {} unless ok and lookup
    db = lookup.open base
    return {} unless db
    versions = db\versions!
    db\close!
    table.sort versions, (a, b) ->
        if a.count != b.count
            return a.count > b.count
        a.version < b.version
    [v.version for v in *versions when v.version != ""]

-- Ordre complet affiché et utilisé : les préférences enregistrées, puis les
-- versions de la base qui n'y figurent pas encore.
cantus_support.orderedVersions = ->
    status = cantus_support.status!
    return cantus_support.getPrefs! unless status
    prefs = cantus_support.getPrefs!
    seen = {}
    ordered = {}
    for version in *prefs
        continue if seen[version]
        seen[version] = true
        ordered[#ordered + 1] = version
    for version in *availableVersions status.base
        continue if seen[version]
        seen[version] = true
        ordered[#ordered + 1] = version
    ordered

-- Remonte `version` d'un rang dans l'ordre ; enregistre l'ordre complet, pour
-- que « le reste » garde aussi l'ordre choisi.
cantus_support.moveVersionUp = (version) ->
    list = cantus_support.orderedVersions!
    for i = 2, #list
        if list[i] == version
            list[i], list[i - 1] = list[i - 1], list[i]
            break
    cantus_support.setPrefs list
    list

cantus_support.resetPrefs = ->
    cantus_support.setPrefs nil
    -- « Ordinem restituere » remet aussi les pièces récitées en texte.
    cantus_support.setRecitativa false
    cantus_support.getPrefs!

-- Largeur utile du document, en pixels : largeur de l'écran moins les marges
-- horizontales de crengine. `copt_h_page_margins` est en « dp » (unités de
-- Screen:scaleBySize, 160 dpi), pas en pourcentage : c'est ainsi que
-- readertypeset.onSetPageMargins les convertit (Screen:scaleBySize(10) = 10 px
-- à 160 dpi, ~19 px sur une Kobo à 300 dpi). Les images sont gravées à cette
-- largeur puis affichées à width:100% : à marges par défaut l'échelle est
-- 1:1, donc pas d'agrandissement flou. Une image plus haute que la page (hymne
-- entier) est réduite par crengine pour tenir sur une page, jamais débordée.
cantus_support.widthPx = ->
    Screen = require("device").screen
    width = Screen\getWidth!
    left, right = 10, 10
    settings_obj = _G.G_reader_settings
    if settings_obj and settings_obj.readSetting
        margins = settings_obj\readSetting "copt_h_page_margins"
        if type(margins) == "table"
            left = tonumber(margins[1]) or left
            right = tonumber(margins[2]) or right
    usable = width - Screen\scaleBySize(left) - Screen\scaleBySize(right)
    math.max 120, math.min width, usable

-- Taille de police (en dp, unité des réglages d'affichage de KOReader) du
-- document qui affichera l'office : celle de son propre sidecar quand il
-- existe déjà, sinon celle du dernier office du même genre (prepareSidecar y
-- copie les réglages d'affichage), sinon le réglage global du lecteur, sinon
-- la taille par défaut de crengine. C'est la taille du texte courant, à
-- laquelle la partition doit s'aligner.
cantus_support.DEFAULT_FONT_SIZE = 22

cantus_support.fontSize = (DocSettings, path, last_path) ->
    for candidate in *{ path, last_path }
        continue unless candidate and DocSettings\hasSidecarFile candidate
        doc_settings = DocSettings\open candidate
        if doc_settings
            size = tonumber doc_settings\readSetting "copt_font_size"
            return size if size
    settings_obj = _G.G_reader_settings
    if settings_obj and settings_obj.readSetting
        size = tonumber settings_obj\readSetting "copt_font_size"
        return size if size
    cantus_support.DEFAULT_FONT_SIZE

-- La même taille en pixels écran (le rendu gabc est en px) : la police du
-- lecteur est en dp, convertie par Screen:scaleBySize comme partout.
cantus_support.fontPx = (DocSettings, path, last_path) ->
    Screen = require("device").screen
    Screen\scaleBySize cantus_support.fontSize DocSettings, path, last_path

-- Police de texte du document qui affichera l'office, avec la même priorité
-- que fontSize : son propre sidecar s'il existe déjà (régénération), sinon
-- celui du dernier office du même genre (prepareSidecar y copie les réglages
-- d'affichage), sinon le réglage global du lecteur, sinon la police par défaut
-- de crengine. Le texte de la partition est gravé avec cette police pour que
-- son œil (hauteur de minuscule) coïncide avec celui de l'office.
cantus_support.DEFAULT_FONT_FACE = "Noto Serif"

-- Styles demandés à crengine : nom du visage et drapeaux (gras, italique).
FONT_STYLES = {
    { "Regular", false, false }
    { "Italic", false, true }
    { "Bold", true, false }
    { "BoldItalic", true, true }
}

fontFaceName = (DocSettings, path, last_path) ->
    for candidate in *{ path, last_path }
        continue unless candidate and DocSettings\hasSidecarFile candidate
        doc_settings = DocSettings\open candidate
        if doc_settings
            -- `font_face` est la clé du reader actuel ; `copt_font_face`
            -- était celle des versions antérieures.
            value = doc_settings\readSetting "font_face"
            value or= doc_settings\readSetting "copt_font_face"
            return value if type(value) == "string" and value != ""
    settings_obj = _G.G_reader_settings
    if settings_obj and settings_obj.readSetting
        value = settings_obj\readSetting "cre_font"
        value or= settings_obj\readSetting "copt_font_face"
        return value if type(value) == "string" and value != ""
    cantus_support.DEFAULT_FONT_FACE

cantus_support.fontFaceName = fontFaceName

styleOfFace = (face) ->
    if face.bold and face.italic
        "BoldItalic"
    elseif face.bold
        "Bold"
    elseif face.italic
        "Italic"
    else
        "Regular"

-- Fichier et index de chaque visage d'une famille : crengine d'abord (il
-- connaît toutes les polices enregistrées : resources/fonts, polices de
-- l'utilisateur, polices système d'Android), FontList ensuite (mêmes
-- dossiers, sans moteur de rendu).
resolveFontFaces = (family) ->
    faces = {}
    ok, CreDocument = pcall require, "document/credocument"
    if ok and CreDocument
        ok2, cre = pcall CreDocument.engineInit, CreDocument
        if ok2 and cre and cre.getFontFaceFilenameAndFaceIndex
            for entry in *FONT_STYLES
                style, bold, italic = entry[1], entry[2], entry[3]
                ok3, filename, index = pcall cre.getFontFaceFilenameAndFaceIndex,
                    family, bold, italic
                if ok3 and filename
                    faces[style] = { path: filename, index: tonumber(index) or 0 }
    unless faces.Regular
        ok, FontList = pcall require, "fontlist"
        if ok and FontList
            pcall -> FontList\getFontList!
            for path, list in pairs(FontList.fontinfo or {})
                for face in *list
                    continue unless face.name == family
                    style = styleOfFace face
                    unless faces[style]
                        faces[style] = { path: path, index: face.index or 0 }
    faces

-- Identité stable de la police (famille et fichier de chaque visage) : elle
-- entre dans la clé de cache de l'office et dans celle des PNG gabc.
faceKey = (family, faces) ->
    parts = { tostring family }
    for entry in *FONT_STYLES
        style = entry[1]
        face = faces[style]
        if face
            parts[#parts + 1] = "#{style}=#{face.path}##{face.index or 0}"
        else
            parts[#parts + 1] = "#{style}=-"
    table.concat parts, "|"

-- Police de l'office sous la forme attendue par gabc_api : { family, faces,
-- key }. Une famille introuvable garde son nom et une clé stable : gabc se
-- rabat alors sur sa police actuelle en le journalisant, sans faire échouer
-- le rendu.
cantus_support.fontFace = (DocSettings, path, last_path) ->
    family = fontFaceName DocSettings, path, last_path
    handle = profil.start "fonts", "resolve"
    faces = resolveFontFaces family
    if handle
        count = 0
        count += 1 for _ in pairs faces
        profil.stop handle, "#{family} : #{count} visages"
    { :family, :faces, key: faceKey family, faces }

scaleOf = (key, default) ->
    settings_obj = _G.G_reader_settings
    value = nil
    if settings_obj and settings_obj.readSetting
        ok, read = pcall settings_obj.readSetting, settings_obj, key
        value = read if ok
    number = tonumber value
    (number or default) / 100

-- Contexte d'un office cum cantu : tout ce dont le sous-processus a besoin,
-- plus l'identité des réglages pour la clé de cache. Renvoie nil si gabc ou
-- sa base est absent.
cantus_support.context = ->
    status = cantus_support.status!
    return nil unless status
    hours = cantus_support.getHours!
    prefs = cantus_support.orderedVersions!
    api = status.api
    {
        :api
        dir: status.dir
        base: status.base
        -- Empreinte du code gabc : entre dans la clé de l'office et dans le
        -- nom du dossier des images (filesName).
        gabc_key: cantus_support.gabcCodeKey!
        hours: hours
        :prefs
        recitativa: cantus_support.getRecitativa!
        width: cantus_support.widthPx!
        note: scaleOf api.NOTE_KEY, 100
        text: scaleOf api.TEXT_KEY, 100
        nabc: scaleOf api.NABC_KEY, 100
    }

-- Nom du dossier des images d'un office cum cantu. L'empreinte du code gabc en
-- fait partie : gabc réutilise un PNG par son nom (sha1 du GABC, des options et
-- du moteur), donc une correction de gabc qui ne change ni le GABC ni les
-- options laisserait sinon l'ancienne image en place. Une nouvelle empreinte
-- écrit dans un nouveau dossier, que le nouvel office (régénéré par la même
-- clé) référence.
cantus_support.filesName = (day, month, year, gabc_key) ->
    tag = (gabc_key and gabc_key != "") and "-" .. gabc_key or ""
    string.format "%04d-%02d-%02d-cantus%s.files", year, month, day, tag

-- Supprime, après une génération RÉUSSIE d'un office cum cantu, les autres
-- dossiers d'images de la MÊME date : l'ancien format sans empreinte
-- (YYYY-MM-DD-cantus.files) et les empreintes précédentes du code gabc
-- (YYYY-MM-DD-cantus-<hex>.files). `keep_name` est le dossier que l'office
-- qui vient d'être écrit référence : il n'est jamais touché, pas plus que le
-- .html, une autre date ou un dossier qui ne suit pas exactement ces motifs.
-- Toute erreur (lecture du dossier, suppression) est journalisée et n'est
-- jamais fatale : l'office est déjà écrit et reste valide.
cantus_support.purgeStaleFiles = (office_dir, day, month, year, keep_name) ->
    return unless office_dir and keep_name
    prefix = (string.format "%04d-%02d-%02d-cantus", year, month, day)\gsub "%-", "%%-"
    -- Deux motifs exacts plutôt qu'un groupe optionnel : Lua ne quantifie
    -- pas une capture (`(...)?` ne matche rien).
    legacy = "^" .. prefix .. "%.files$"
    tagged = "^" .. prefix .. "%-%x+%.files$"
    ok, err = pcall ->
        ffiutil = require "ffi/util"
        -- Lister d'abord : supprimer pendant l'itération de lfs.dir peut
        -- faire sauter des entrées selon l'implémentation de readdir.
        stale = {}
        for name in lfs.dir office_dir
            continue if name == "." or name == ".." or name == keep_name
            continue unless (name\match legacy) or (name\match tagged)
            path = office_dir .. "/" .. name
            stale[#stale + 1] = path if isDir path
        for path in *stale
            removed, remove_err = ffiutil.purgeDir path
            unless removed
                logger.warn "breviarium cantus: dossier d'images non supprimé (#{path}) : #{tostring remove_err}"
    unless ok
        logger.warn "breviarium cantus: purge des images impossible (#{office_dir}) : #{tostring err}"

-- Orthographe de 1962 : le réglage de gabc vaut aussi pour le texte de
-- l'office chanté, sans quoi un psaume commence par « eius » sous les notes et
-- continue par « ejus ». Rend la fonction de conversion d'un mot, ou nil
-- (réglage décoché, ou gabc sans ce module).
ORTHO_KEY = "gabc_orthography_1962"
cantus_support.orthography = ->
    settings_obj = _G.G_reader_settings
    return nil if settings_obj and settings_obj\readSetting(ORTHO_KEY) == false
    ok, ortho = pcall require, "gabc_ortho"
    ok and type(ortho) == "table" and ortho.convert_word or nil

-- Suffixe d'identité ajouté à la clé de cache de l'office : code de gabc,
-- méta de sa base (build_date, do_label), heures demandées, ordre des
-- versions, pièces récitées notées ou non, échelles de gravure, largeur et
-- taille de police de l'office. Un changement de n'importe lequel régénère le
-- fichier.
cantus_support.cacheKey = (office_key, ctx) ->
    meta = {}
    ok, lookup = pcall require, "gabc_lookup"
    if ok and lookup
        db = lookup.open ctx.base
        if db
            meta = db\meta!
            db\close!
    parts = {
        tostring office_key
        "cantus"
        tostring(ctx.gabc_key or cantus_support.gabcCodeKey!)
        tostring meta.build_date or ""
        tostring meta.do_label or ""
        cantus_support.hoursKey ctx.hours
        table.concat ctx.prefs, "|"
        tostring ctx.recitativa
        "#{ctx.note}:#{ctx.text}:#{ctx.nabc}"
        tostring ctx.width
        tostring ctx.font or ""
        tostring(ctx.font_face and ctx.font_face.key or "")
        cantus_support.orthography! and "ortho1962" or "source"
    }
    "#{office_key}:#{md5 table.concat(parts, "\0")}"

-- « mkdir -p » en Lua pur (lfs), sans shell : voir renderPng ci-dessous.
mkdirP = (path) ->
    path = (path or "")\gsub "/+$", ""
    return true if path == ""
    return true if isDir path
    parent = path\match "^(.*)/[^/]+$"
    mkdirP parent if parent and parent != "" and parent != path
    lfs.mkdir path unless isDir path
    isDir path

-- Rendu d'une pièce par gabc_api, en neutralisant son unique appel à
-- os.execute (`ensure_dir` fait « mkdir -p ») :
--
--   * sur Android, os.execute est réimplémenté par le lanceur KOReader
--     (platform/android/luajit-launcher/assets/android.lua) et passe par la
--     JVM (JNI) ; or le rendu tourne dans un processus forké par
--     Trapper\dismissableRunInSubprocess, et un enfant de fork() ne peut pas
--     appeler JNI (l'ART du parent n'y est pas cohérent) : l'enfant mourait
--     sans écrire de résultat, d'où « Officium huius diei definiri non
--     potuit » sans aucune erreur dans logcat ;
--   * ailleurs, cela évite un shell inutile.
--
-- Seule la forme exacte « mkdir -p '<dir>' » est interceptée. Ailleurs (hors
-- Android) tout autre appel est transmis tel quel ; sur Android il échoue en
-- Lua — donc une pièce en texte et un avertissement — plutôt que d'atteindre
-- JNI et de tuer l'enfant. os.execute est restauré dans tous les cas.
renderPng = (api, gabc, opts) ->
    saved = os.execute
    is_android = package.loaded.android != nil
    os.execute = (command) ->
        dir = type(command) == "string" and command\match "^mkdir %-p '(.*)'$"
        if dir
            mkdirP dir
            return 0
        error "os.execute interdit dans le sous-processus : #{tostring command}" if is_android
        saved command
    ok, res, render_err = pcall api.render_png, gabc, opts
    os.execute = saved
    return nil, res unless ok
    res, render_err

-- Une pièce qui ne peut pas être rendue (donnée inattendue, moteur en
-- échec, image non écrite) reste en TEXTE : elle ne doit jamais faire
-- échouer tout l'office. Toute erreur est journalisée, jamais avalée.
renderUnit = (log, ctx, files_dir, files_name, hit, unit, extra_class) ->
    handle = nil
    handle = profil.start("render", "#{unit.hora or '?'} #{unit.genre or '?'}") if profil.enabled
    -- Queue pascale « T. P. Allelúia » : hors du temps pascal elle est omise
    -- (l'antienne s'arrête à la barre qui précède), au temps pascal elle est
    -- chantée sans le libellé (psalmodia.paschalTail). Appliqué ici, toutes
    -- les pièces gravées en profitent ; un GABC sans marqueur est inchangé.
    gabc = psalmodia.paschalTail hit.gabc,
        ctx.conditions and ctx.conditions.tempus_paschale
    -- Signes d'office : toutes les écritures des GABC (V./R./r., ℣./℟.) sont
    -- ramenées à la notation standard <sp>V/</sp>./<sp>R/</sp>. ; le moteur
    -- gabc dessine le glyphe ℣/℟ (ou la lettre barrée si la police ne l'a
    -- pas). Point unique : toute pièce gravée passe par ici.
    gabc = psalmodia.normalizeOfficeLabels gabc
    -- split_lines : gabc_api renvoie une image par système (ligne de portée),
    -- toutes à la même échelle. crengine pagine alors entre les systèmes au
    -- lieu de réduire une partition entière pour la faire tenir sur une page.
    result, render_err = renderPng ctx.api, gabc, {
        width_px: ctx.width
        note_scale: ctx.note
        text_scale: ctx.text
        nabc_scale: ctx.nabc
        -- Taille du texte lyrique (px) : celle du texte courant de l'office,
        -- pour que la partition ait la même échelle que lui. gabc ajuste les
        -- trois échelles du même facteur (rapport notes/texte inchangé).
        text_size_px: ctx.font
        -- Police du texte lyrique : celle de l'office, pour que la hauteur
        -- d'œil des minuscules coïncide (Times a un œil plus petit à em égal).
        text_font: ctx.font_face
        cache_dir: files_dir
        split_lines: true
    }
    unless result
        log.warn "breviarium cantus: pièce laissée en texte (#{unit.hora} #{unit.genre}) : #{render_err}"
        profil.stop handle, "échec : #{tostring render_err}" if handle
        return nil
    -- Ancien gabc_api (ou autre implémentation) : un seul chemin, pas une
    -- liste. Le rendu reste correct, simplement non découpé.
    images = if type(result) == "table" then result else { result }
    blocks = {}
    for file in *images
        name = file\match "([^/]+)$"
        continue unless name
        blocks[#blocks + 1] = "<img src=\"#{files_name}/#{name}\" style=\"width:100%\"/>"
    if #blocks == 0
        profil.stop handle, "aucune image" if handle
        return nil
    -- Bloc `.cantus` : la partition ne doit subir aucun retrait. Rendue
    -- seule dans un <div> de la largeur de la colonne (OFFICE_CSS neutralise
    -- text-indent et marges ; htm.css indente les <p> de 1.2em et l'image,
    -- inline, héritait de ce décalage). Les <img> sont des blocs contigus :
    -- aucune marge entre deux systèmes, hors interligne naturel de la ligne.
    -- `extra_class` marque les versets de psaume/cantique : leur bloc ne
    -- prend pas l'interligne qui sépare les pièces (OFFICE_CSS).
    cls = "cantus"
    cls ..= " #{extra_class}" if extra_class
    if handle
        detail = "#{#blocks} image(s)"
        detail ..= " id=#{hit.id}" if hit.id
        detail ..= " #{hit.kind}" if hit.kind
        profil.stop handle, detail
    "<div class=\"#{cls}\">" .. table.concat(blocks) .. "</div>"

-- Connexions gabc_lookup partagées par les trois passes d'un office : chacune
-- en ouvrait une (plus une par chant résolu par identifiant), avec leurs
-- requêtes préparées et leur cache de pages SQLite. Le contexte de l'office les
-- porte ; plugin.moon les ferme après le rendu (closeLookup), et le processus
-- fils les libère de toute façon en sortant.
cantus_support.openLookup = (ctx) ->
    return ctx.lookup_db if ctx.lookup_db
    ok, lookup = pcall require, "gabc_lookup"
    return nil unless ok and lookup
    ctx.lookup_db = lookup.open ctx.base
    ctx.lookup_db

cantus_support.closeLookup = (ctx) ->
    if ctx.lookup_db
        ctx.lookup_db\close!
        ctx.lookup_db = nil
    if ctx.by_id_db
        ctx.by_id_db\close!
        ctx.by_id_db = nil
    ctx.by_id_stmt = nil

-- Résolution d'un chant par identifiant GregoBase dans la base ouverte par
-- gabc_lookup : certaines pièces n'ont pas de condition d'usage qui les
-- distingue (mélodies saisonnières des hymnes, pièces de Complies), le port
-- les choisit donc lui-même par identifiant. `ctx.chantById` permet aux specs
-- d'injecter la résolution sans SQLite ; sinon lecture seule de la base, avec
-- une seule connexion et une seule requête préparée pour tout l'office
-- (fermées par closeLookup), au lieu d'un open/prepare par identifiant.
chantByIdResolver = (ctx) ->
    by_id_cache = {}
    chantById = ctx.chantById
    (id) ->
        id = tonumber id
        return nil unless id
        return by_id_cache[id] if by_id_cache[id] != nil
        hit = nil
        if chantById
            hit = chantById id
        else
            handle = profil.start "sqlite", "chant_by_id"
            unless ctx.by_id_db
                SQ3 = require "lua-ljsqlite3/init"
                ctx.by_id_db = SQ3.open ctx.base
                ctx.by_id_stmt = ctx.by_id_db\prepare "SELECT gabc, version, mode FROM chants WHERE id = ?"
            row = ctx.by_id_stmt\reset!\bind(id)\step!
            hit = { id: id, gabc: row[1], version: row[2], mode: row[3] } if row
            profil.stop handle, "id=#{id} #{row and 'trouvé' or 'absent'}" if handle
        by_id_cache[id] = hit or false
        hit or nil

-- Écrit `value` dans un pseudo-fichier (ou fichier) ; true si l'écriture a
-- réussi, false sinon (fichier absent, droits, noyau sans ce réglage).
writeProcFile = (path, value) ->
    f = io.open path, "w"
    return false unless f
    ok = f\write value
    f\close!
    ok and true or false

-- Le fils de génération de l'office cum cantu doit être la PREMIÈRE victime de
-- l'OOM killer : sinon le noyau tue aussi le processus d'entrée tactile de
-- KOReader et l'écran ne répond plus (constaté sur Kobo 255 Mo). Score OOM
-- maximal (1000) ; les noyaux Kobo anciens n'ont pas oom_score_adj, d'où le
-- repli historique oom_adj = 15 (même maximum). Toute erreur est ignorée :
-- un noyau qui refuse le réglage ne doit jamais empêcher la génération.
-- `dir` n'existe que pour la spec (dossier temporaire à la place de /proc/self).
cantus_support.protectFromOom = (dir) ->
    dir or= "/proc/self"
    return true if writeProcFile dir .. "/oom_score_adj", "1000"
    writeProcFile dir .. "/oom_adj", "15"

-- État d'une pièce rendue, pour le profil : image gravée, texte laissé,
-- pièce retirée, ou nombre de parties d'un répons. Appelé seulement quand le
-- profilage est actif.
pieceDetail = (value) ->
    return "nil" if value == nil
    if type(value) == "table"
        return "#{#value} parties"
    s = tostring value
    return "retirée" if s == ""
    return "image" if s\find "<div class=\"cantus\"", 1, true
    "texte"

-- Fréquence d'une collecte complète dans le fils de génération : le rendu
-- alloue beaucoup d'objets éphémères (SVG, tracés, tables d'exsurge) que le GC
-- incrémental de LuaJIT laisse sinon s'accumuler. Sur ~12 Mo de vivant une
-- collecte coûte quelques millisecondes ; toutes les 50 pièces elle borne le
-- pic sans peser sur la durée.
MEMORY_GC_INTERVAL = 50

-- Enveloppe les trois callbacks de rendu d'un office cum cantu pour rapporter
-- l'avancement : « fait / total » d'unités découpables, écrit par l'enfant sur
-- le tuyau de progression (plugin.moon). Le total est calculé une fois sur le
-- texte d'origine, en additionnant les unités des trois passes (invitatoire,
-- psalmodie, cantus) : les passes suivantes peuvent retirer des unités, donc
-- le dernier « fait » peut rester sous le total -- le pourcentage est borné.
--
-- Une collecte complète a lieu toutes les MEMORY_GC_INTERVAL pièces : c'est le
-- seul endroit qui voit passer toutes les pièces des trois passes.
cantus_support.wrapProgress = (text, callbacks, report) ->
    total = #invitatorium.units(text) + #psalmodia.units(text) + #cantus.units(text)
    done = 0
    wrap = (fn, pass) ->
        return fn unless fn
        (unit) ->
            done += 1
            report done, total if report
            handle = nil
            if profil.enabled
                handle = profil.start "piece", "#{pass} #{unit.hora or '?'} #{unit.genre or unit.kind or '?'}"
            value = fn unit
            if handle
                profil.stop handle, pieceDetail value
                loaded = profil.newModules!
                profil.event "modules", "loaded", loaded if loaded != ""
            collectgarbage "collect" if done % MEMORY_GC_INTERVAL == 0
            value
    {
        :total
        invitatoriumChant: wrap callbacks.invitatoriumChant, "invit"
        psalmChant: wrap callbacks.psalmChant, "psalm"
        chant: wrap callbacks.chant, "cantus"
    }

-- Callback de rendu, exécuté DANS le sous-processus (la base gabc y est
-- ouverte, les PNG y sont gravés). `files_name` est le nom du dossier
-- d'images, relatif au fichier HTML ; `files_dir` son chemin absolu.
--
-- Le texte de chaque pièce est haché par gabc_norm (via gabc_lookup), qui
-- gère accents, astérisques, « ;;N », « {:…:} », « V./R. » : on lui donne le
-- texte brut DO tel que le port le rend. `ctx.conditions` (ensemble de
-- conditions vraies calculé par breviarium.cantus_context) est transmis comme
-- quatrième argument : un vieux gabc_lookup l'ignore, la base v1 aussi.
--
-- Un répons est traité à part : `lookup_responsory` rend la liste ordonnée
-- de ses parties (corps, verset, reprise, Gloria, corps) et un même chant
-- fournit les segments disponibles. On ne revient jamais en arrière chercher
-- un autre chant pour une partie manquante : cette partie reste en TEXTE,
-- avec sa ligne ℟./℣. originale (jamais le texte normalisé de l'API). Le
-- tableau renvoyé est indexé comme `unit.groups`, donc chaque partition
-- remplace sa ligne sans déplacer les autres. Sur une base v1 sans tables de
-- répons, `lookup_responsory` renvoie nil (ou est absent) : on retombe sur le
-- lookup entier et le comportement d'avant.
--
-- L'antienne reprise après le psaume est gravée de nouveau, comme l'Office
-- simple la répète en texte, mais sans l'astérisque d'intonation ni l'EUOUAE
-- (psalmodia.antiphonRepeat, LU 1961 p. LXI). Seul l'écho de l'invitatoire
-- dans la même heure est supprimé : sa reprise a sa propre logique
-- (makeInvitatoriumChant).
cantus_support.makeChant = (ctx, files_dir, files_name) ->
    log = logger
    ok, lookup = pcall require, "gabc_lookup"
    unless ok and lookup
        log.warn "breviarium cantus: recherche gabc absente : #{tostring lookup}"
        return -> nil
    handle = profil.start "sqlite", "open cantus"
    db = ctx.lookup_db
    unless db
        db, err = lookup.open ctx.base
        profil.stop handle, db and "ok" or tostring(err) if handle
    unless db
        log.warn "breviarium cantus: base cantus illisible : #{tostring err}"
        return -> nil
    lookup_parts = type(db.lookup_responsory) == "function"
    seen = {}
    seen_hora = nil

    -- Mélodie saisonnière choisie par identifiant GregoBase : la base n'a pas
    -- la condition de temps (Avent, par ex.), le port la connaît déjà
    -- (psalmodia.seasonalId). La résolution se fait dans la même base que
    -- gabc_lookup, en lecture seule ; `ctx.chantById` permet aux specs de
    -- l'injecter sans SQLite.
    getById = chantByIdResolver ctx

    -- Mémo des lookups : l'écho d'une antienne (même texte normalisé, avec
    -- l'astérisque ou l'EUOUAE en plus) et les pièces répétées d'un office
    -- refont sinon la même normalisation et la même requête SQL. gabc_norm
    -- donne la clé exacte de la base quand il est chargé (c'est le cas via
    -- gabc_lookup) ; sinon le texte brut sert de clé, ce qui reste correct et
    -- regroupe seulement moins de pièces.
    ok_norm, norm = pcall require, "gabc_norm"
    norm = nil unless ok_norm and norm
    lookup_cache = {}
    cachedLookup = (text, genre) ->
        key = if norm
            "#{genre or ''}\0#{norm.text_key norm.normalize_text text}"
        else
            "#{genre or ''}\0#{tostring text}"
        cached = lookup_cache[key]
        return cached.value if cached
        hit = db\lookup text, genre, ctx.prefs, ctx.conditions
        lookup_cache[key] = { value: hit or false }
        hit or nil

    -- Une pièce chantable absente de la base restait en texte sans aucune
    -- trace : impossible de distinguer « pas de partition dans GregoBase »
    -- d'une recherche qui n'a rien trouvé (bug de découpage, variante de
    -- texte, appariement manquant). On journalise donc chaque pièce
    -- distincte une seule fois par office. La clé de déduplication enlève
    -- l'astérisque, les marqueurs {@...@} et V./R. : l'écho d'une antienne
    -- après le psaume, qui ne diffère que par le « * », ne produit pas une
    -- seconde ligne. Elle n'a pas besoin d'être identique à celle de
    -- gabc_norm : elle sert seulement à reconnaître la même pièce.
    missing_key = (text) ->
        s = tostring(text or "")\lower!
        s = s\gsub "{:[^}]*}", " "
        s = s\gsub "%*", " "
        s = s\gsub "^%s*[vr]%.%s+", ""
        s = s\gsub "[^%w]+", " "
        s = s\gsub "^%s+", ""
        (s\gsub "%s+$", "")\gsub "%s+", " "
    missing = {}
    logMissing = (unit) ->
        text = tostring unit.text or ""
        id = "#{unit.hora}\0#{unit.genre}\0#{missing_key text}"
        return if missing[id]
        missing[id] = true
        incipit = (text\gsub "%s+", " ")\sub 1, 80
        log.warn "breviarium cantus: pièce absente de la base (#{unit.hora} #{unit.genre}) : #{incipit}"

    chantResponsory = (unit) ->
        return nil unless lookup_parts and unit.groups
        -- `unit.raw` est le texte DO : le port développait &Gloria en une
        -- ligne « V. Glória Patri… », alors que la clé du plan est calculée
        -- sur le texte DO avec son marqueur &Gloria1 (cantus.moon le garde).
        parts = db\lookup_responsory unit.raw, ctx.prefs, ctx.conditions
        return nil unless parts and #parts > 0
        -- Garde anti-faux-appariement : la doxologie et l'Amen sont des
        -- formules communes, dont le ton dépend du répons entier (gabc :
        -- « le ton du Gloria dépend du répons (mode) : une clé globale ferait
        -- servir n'importe quel chant à n'importe quel répons »). Un chant
        -- qui ne couvre qu'elles (aucun corps ni verset) n'est donc pas
        -- identifié : le répons entier reste en texte, comme si rien n'avait
        -- été trouvé, au lieu de graver une formule empruntée à un autre chant.
        proper = false
        for part in *parts
            if part.gabc and (part.kind == "corpus" or part.kind == "versus")
                proper = true
                break
        return nil unless proper
        -- Répons bref ou grand répons de Matines : une seule pièce continue,
        -- comme In manus tuas aux Complies (LU 1961 pp. 269-270). Le répons
        -- bref répète le corps par le chœur ; le grand répons ne le répète
        -- pas (sa reprise est une partie distincte du plan). Les Complies
        -- gardent leur rendu (le chant entier y est déjà résolu par
        -- identifiant ou par lookup).
        raw = unit.raw or ""
        short = (unit.hora != "Completorium") and ((raw\match "^R%.br%.") != nil)
        great = (raw\match "^R%. ") != nil
        if short or great
            whole = if short
                psalmodia.responsoryGabc parts
            else
                psalmodia.responsoryGabc parts, false
            if whole
                html = renderUnit log, ctx, files_dir, files_name,
                    { kind: "responsorium", text: unit.text, gabc: whole }, unit
                return html if html
        out = {}
        for i, part in ipairs parts
            continue unless part.gabc
            -- gabc_lookup retire la lettrine des parties qui suivent la
            -- première (initial-style: 0) mais laisse les capitales de la
            -- syllabe de lettrine (« CHri », « VE », « OS », « SU ») :
            -- sans lettrine, le LU imprime le mot en minuscules (« Christe,
            -- Fili Dei vivi », LU 1961 pp. 229-230, répons brefs de Prime).
            -- psalmodia.withoutInitial pose le même en-tête et abaisse le
            -- premier mot ; la première partie garde sa lettrine. Les parties
            -- gravées après la première reçoivent leur signe ℣./℟. sans
            -- doublon.
            gabc = part.gabc
            if i > 1
                gabc = psalmodia.withoutInitial gabc
                label = psalmodia.RESPONSORY_LABELS[part.kind]
                gabc = psalmodia.ensureOfficeLabel gabc, label if label
            out[i] = renderUnit log, ctx, files_dir, files_name, { kind: part.kind, text: part.text, :gabc }, unit
        out
    -- Reprises dans une même heure : l'invitatoire n'est gravé qu'une fois
    -- (sa reprise est traitée par makeInvitatoriumChant), et la seconde
    -- gravure d'une antienne perd son astérisque d'intonation et sa
    -- terminaison EUOUAE (LU 1961 p. LXI). L'identifiant rendu par ljsqlite3
    -- est un cdata<int64> : le convertir en chaîne, sinon deux occurrences du
    -- même chant comptent comme deux clés de table distinctes.
    isRepeat = (unit, hit) ->
        return false unless hit and hit.id
        key = "#{unit.genre}\0#{tostring hit.id}"
        return true if seen[key]
        seen[key] = true
        false
    -- Queue pascale coupée AVANT antiphonRepeat : la reprise se calcule sur
    -- l'antienne déjà réduite, puis perd son EUOUAE (LU 1961 p. LXI).
    paschal = ctx.conditions and ctx.conditions.tempus_paschale
    renderChant = (unit, hit) ->
        -- Copie : la table rendue par la base ne doit pas être modifiée.
        piece = {}
        piece[k] = v for k, v in pairs hit
        piece.gabc = psalmodia.paschalTail hit.gabc, paschal
        if unit.genre == "antiphona" and isRepeat unit, hit
            piece.gabc = psalmodia.antiphonRepeat piece.gabc
        renderUnit log, ctx, files_dir, files_name, piece, unit
    chantUnit = (unit) ->
        return nil unless ctx.hours[unit.hora]
        if unit.hora != seen_hora
            seen = {}
            seen_hora = unit.hora
        seasonal = psalmodia.seasonalId unit, ctx.conditions
        if seasonal
            hit = getById seasonal
            if hit
                return renderChant unit, hit
        if unit.genre == "responsorium"
            parts_html = chantResponsory unit
            return parts_html if parts_html
        hit = cachedLookup unit.text, unit.genre
        hit = cachedLookup unit.text, nil unless hit
        unless hit
            logMissing unit
            return nil
        return "" if unit.genre == "invitatorium" and isRepeat unit, hit
        renderChant unit, hit
    (unit) ->
        ok, value = xpcall (-> chantUnit unit), (e) -> debug.traceback tostring(e), 2
        unless ok
            log.warn "breviarium cantus: pièce laissée en texte (#{unit.hora} #{unit.genre}) : #{value}"
            return nil
        value

-- gabc_tones.moon est le module de psalmodie de gabc.koplugin : il ne connaît
-- aucune règle d'Office. Il est chargé après que loadApi a ajouté le dossier
-- de gabc à package.path.
-- `require` met déjà le module en cache : ne pas en garder une copie locale,
-- sinon un module injecté plus tard (specs, autre adaptateur) serait ignoré.
loadTones = ->
    handle = profil.start "modules", "gabc_tones"
    ok, tones = pcall require, "gabc_tones"
    profil.stop handle, ok and "ok" or tostring(tones) if handle
    return nil unless ok and tones
    tones

-- Callback de psalmodie, exécuté dans le sous-processus. Le ton est lu dans
-- le GABC de l'antienne appariée par gabc_lookup (jamais deviné) ; sans
-- antienne notée, le verset reste en texte. Le premier verset porte seul
-- l'intonation d'un psaume (LU p. 112). Pour les trois cantiques évangéliques,
-- seul le verset 1 est gravé ; le reste du cantique est du texte pointé.
-- Benedictus et Magnificat prennent la médiation solennelle aux fêtes de 1re
-- et 2e classe seulement (LU p. 113, 213–218), Nunc dimittis jamais. Les
-- autres versets et le Gloria sont du texte pointé (<b> accent, <i>
-- préparation). Les formules fixes sont gravées
-- entières ; les versicules du jour prennent festivus, simplex ou funebris
-- selon psalmodia.versicleTone (LU p. 118-119) ; « Dómine, exáudi » et
-- « Et ne nos indúcas in tentatiónem » sont toujours sur le ton simple
-- (LU p. 119, 374). Aux Complies, Jube domne, la
-- bénédiction, Converte nos et Custodi nos prennent leur mélodie romaine par
-- identifiant GregoBase (900203-900207, résolue dans la base) ; la leçon
-- brève est générée par psalmodia.lessonGabc (LU p. 262).
cantus_support.makePsalmChant = (ctx, files_dir, files_name) ->
    log = logger
    tones = loadTones!
    unless tones
        log.warn "breviarium cantus: gabc_tones absent : psalmodie laissée en texte"
        return -> nil
    ok, lookup = pcall require, "gabc_lookup"
    unless ok and lookup
        log.warn "breviarium cantus: recherche gabc absente : #{tostring lookup}"
        return -> nil
    handle = profil.start "sqlite", "open psalm"
    db = ctx.lookup_db
    unless db
        db, err = lookup.open ctx.base
        profil.stop handle, db and "ok" or tostring(err) if handle
    unless db
        log.warn "breviarium cantus: base cantus illisible : #{tostring err}"
        return -> nil
    getById = chantByIdResolver ctx
    tones_cache = {}
    getTone = (u) ->
        -- L'heure entre dans la clé : le même texte d'antienne peut changer de
        -- ton selon l'heure (ton 3 monastique aux Matines de Noël seulement).
        key = "#{u.hora}\0#{tostring u.antiphon or ''}"
        return tones_cache[key] if tones_cache[key] != nil
        hit = db\lookup u.antiphon, "antiphona", ctx.prefs, ctx.conditions
        hit = db\lookup u.antiphon, nil, ctx.prefs, ctx.conditions unless hit
        -- Mode absent du GABC et de la colonne mode de la base : mode lu dans
        -- une source qui fait foi (psalmodia.MODE_BY_TEXT, p. ex. le ton
        -- peregrinus de « Deus autem noster », LU 1961 p. 254).
        mode = psalmodia.modeFor((hit and hit.mode), u.antiphon)
        tone = hit and psalmodia.tone(tones, hit.gabc, mode,
            { hora: u.hora, day_name: u.day_name })
        if tone and tone.euouae_unmatched
            -- EUOUAE présente mais aucune terminaison imprimée ne coïncide :
            -- on garde l'ancienne règle et on dit lesquelles des notes lues.
            log.warn "breviarium cantus: EUOUAE sans terminaison connue (chant #{tostring hit.id}, mode #{tone.mode}) : #{tone.euouae} ; règle actuelle #{tone.name}"
        tones_cache[key] = tone or false
        tone or false

    -- Le label ℣./℟. est une marque d'office, pas une syllabe latine : on le
    -- retire avant d'envoyer le texte au module de psalmodie.
    stripLabel = (text) -> (tostring(text or "")\gsub "^[VRvr]%.%s*", "")
    -- Le texte DO arrive avec ses marqueurs de sous-versus, ses signes
    -- rubricaux et sa ponctuation de fin collée aux notes : psalmodia les
    -- nettoie avant tout appel à gabc_tones (les marques * / † restent).
    songText = (text, noted) -> psalmodia.cleanVerse stripLabel(text), noted and { :noted } or nil

    -- Numéro de verset de l'Office simple (psalmodia.units), rendu avant la
    -- pièce quand toute la ligne est remplacée par une partition : même
    -- <span class="w"> que le mode texte, dans un paragraphe sans retrait
    -- (OFFICE_CSS annule text-indent de htm.css), comme la ligne numérotée
    -- d'origine. Le texte pointé le reçoit dans son propre paragraphe.
    -- Les paragraphes de verset (numéro, texte pointé) et les partitions de
    -- verset portent `psalm-verse` : OFFICE_CSS leur donne margin-top:0, pour
    -- qu'un psaume entier (versets notés et pointés) forme un bloc sans
    -- interligne, l'interligne restant entre pièces (antienne, psaume suivant).
    verseClass = (u) ->
        if u.genre == "psalm_versus" or u.genre == "canticle_versus"
            "psalm-verse"
        else
            nil
    verseNumberHtml = (u) ->
        return "" unless u.verse_number
        cls = verseClass u
        attr = cls and " class=\"#{cls}\"" or ""
        "<p#{attr}><span class=\"w\">#{htmlEscape u.verse_number}</span></p>"

    -- Les versets de psaume et de cantique n'ont jamais de lettrine : dans le
    -- LU, l'intonation d'un psaume ne porte que son numéro (« 1. In
    -- converténdo… », p. 175) ; les lettrines sont réservées aux pièces
    -- (antiennes, hymnes, répons…). Le moteur gabc en met une par défaut
    -- (initial-style 1) : l'en-tête dit donc explicitement 0. Le Gloria gravé
    -- (quand il l'est) suit la même règle.
    isVerse = (u) ->
        u.genre == "psalm_versus" or u.genre == "canticle_versus" or u.genre == "gloria"
    noted = (u, gabc) ->
        return nil unless gabc
        gabc = psalmodia.withoutInitial gabc if isVerse u
        html = renderUnit log, ctx, files_dir, files_name, { :gabc }, u, verseClass u
        return nil unless html
        verseNumberHtml(u) .. html

    -- Comme `noted`, mais garantit d'abord que la pièce porte le signe d'office
    -- de son texte DO (℣. pour une ligne V., ℟. pour R.) : les GABC de la base
    -- ne l'ont pas toujours en tête (Jube domne, Benedicamus, Dóminus
    -- vobíscum, versicules des Preces sur le ton simple). Un GABC qui en porte déjà
    -- un n'est pas retouché (Adjutorium, Custódi nos, Converte nos).
    labeled = (u, gabc) ->
        return nil unless gabc
        label = psalmodia.officeLabel u.text
        gabc = psalmodia.ensureOfficeLabel gabc, label if label
        noted u, gabc

    pointed = (u, tone) ->
        segments = tones.pointed_text songText(u.text), tone.name
        return nil unless segments
        psalmodia.pointedHtml segments, htmlEscape, u.verse_number

    -- Pièces récitées dont le GABC est GÉNÉRÉ à partir du texte (leçon brève,
    -- capitule, Adjutorium nostrum, versicules sur les tons de versicule :
    -- festivus, simplex, funebris) : notées seulement
    -- si « Versus et recitativa notare » est actif. Les pièces venues de la
    -- base (Custódi nos, bénédiction, Jube domne, Converte nos, Incipit…) et
    -- la psalmodie gardent leur rendu. nil (contexte sans le réglage) =
    -- actif, comportement d'avant.
    recitativa = ctx.recitativa != false

    -- Le verset qui suit un verset 1 entièrement couvert par l'antienne reçoit
    -- l'intonation à sa place (LU p. LXXII, « After the antiphon Dixit
    -- Dominus the cantor intones the verse Donec ponam to the intonation
    -- assigned to verse 1 »).
    intone_next = false

    chantUnit = (u) ->
        return nil unless ctx.hours[u.hora]
        -- Aux Complies, les « Dómine, exáudi » et « Dóminus vobíscum » de
        -- l'oraison et de la conclusion sont dits, pas notés (LU pp. 272-273),
        -- et les versets de l'antienne mariale sont dits sans note
        -- (LU pp. 273-275).
        if u.hora == "Completorium" and (u.key == "domine_exaudi" or u.key == "dominus_vobiscum")
            return nil
        -- Adjutorium nostrum : forme donnée par l'utilisateur (2026-12-08),
        -- clé c3, récitation h, cadence du dernier mot de chaque partie ;
        -- V. et R. sont gravés sur une même image, sans lettrine. Le GABC de
        -- l'Office est le même à toutes les heures ([Adjutorium nostrum],
        -- Psalterium/Common/Prayers.txt) ; le LU le note à Prime (p. 234)
        -- comme aux Complies (p. 262). Jamais l'antienne de la p. 285.
        if u.key == "adjutorium_nostrum"
            return nil unless recitativa
            adj_gabc, adj_err = psalmodia.adjutoriumGabc u.text, tones
            unless adj_gabc
                log.warn "breviarium cantus: Adjutorium nostrum laissé en texte : #{tostring adj_err}"
                return nil
            return labeled u, psalmodia.withoutInitial adj_gabc
        if u.section == "Antiphona finalis B.M.V." and
            (u.genre == "versicle" or u.genre == "versicle_response")
            return nil
        if u.genre == "psalm_versus" or u.genre == "canticle_versus" or u.genre == "gloria"
            tone = getTone u
            return nil unless tone
            -- Verset suivant un verset 1 couvert par l'antienne : il reçoit
            -- l'intonation et devient le verset gravé.
            if u.genre == "psalm_versus" and u.verse_index == 2 and intone_next
                intone_next = false
                opts = {
                    intone: true
                    difference: tone.difference
                    euouae: tone.antiphon_gabc
                }
                return noted u, tones.psalm_verse(songText(u.text, true), tone.name, opts)
            -- Cantiques évangéliques (LU p. 113) : dans le LU, seul le verset 1
            -- est gravé en entier ; les autres sont du texte pointé.
            if u.genre == "gloria" or u.verse_index != 1
                return pointed u, tone
            -- LU 1961, rubriques p. LXI e : quand l'antienne commence le
            -- psaume par les mêmes mots, ceux-ci ne sont pas répétés. Seul le
            -- psaume est traité : le cantique garde sa règle propre (verset 1
            -- entier).
            opening = nil
            if u.genre == "psalm_versus"
                opening = psalmodia.psalmOpening u.antiphon, songText(u.text, true),
                    paschal: ctx.conditions and ctx.conditions.tempus_paschale
                if opening and opening.skip
                    intone_next = true
                    return ""
                intone_next = false
            opts = {
                intone: not (opening and opening.intone == false)
                difference: tone.difference
                euouae: tone.antiphon_gabc
                solemn: psalmodia.solemnCanticle u.section, u.rank_name
            }
            text = opening and opening.text or songText(u.text, true)
            gabc = tones.psalm_verse text, tone.name, opts
            if gabc and opening and opening.cut
                gabc = psalmodia.cutFirstMember gabc, opening.cut
            return noted u, gabc
        -- Leçon brève de Complies (LU p. 262) : ton du capitule pour le
        -- flexe et le metrum, point de la leçon, généré à partir du texte
        -- (psalmodia.lessonGabc) ; sans syllabisation possible, texte.
        if u.genre == "lectio_brevis"
            return nil unless recitativa
            gabc, lesson_err = psalmodia.lessonGabc u.text, tones
            unless gabc
                log.warn "breviarium cantus: leçon brève laissée en texte : #{tostring lesson_err}"
                return nil
            return noted u, gabc
        -- Capitule (LU p. 123) : ton du chapitre généré à partir du texte
        -- (chapitre + R. Deo grátias, psalmodia.capitulumGabc) ; sans
        -- syllabisation possible, texte.
        if u.genre == "capitulum"
            return nil unless recitativa
            gabc, cap_err = psalmodia.capitulumGabc u.text, tones
            unless gabc
                log.warn "breviarium cantus: capitule laissé en texte : #{tostring cap_err}"
                return nil
            return noted u, gabc
        -- Custódi nos : mélodie romaine choisie par identifiant (900203, ou
        -- 900204 au temps pascal) ; le GABC porte aussi la réponse, que
        -- completeCustodi note quand le GABC romain la laisse sans notes.
        if u.genre == "versicle"
            id = psalmodia.versicleId u.text, ctx.conditions
            if id
                hit = getById id
                return nil unless hit
                -- Versicule : pas de lettrine (initial-style 0).
                return labeled u, psalmodia.withoutInitial psalmodia.completeCustodi hit.gabc
        if u.genre == "versicle" or u.genre == "versicle_response" or u.key == "domine_exaudi"
            return nil unless recitativa
            versicle_ctx = { rank: u.rank_name, day_name: u.day_name }
            kind = psalmodia.versicleTone u, versicle_ctx
            if kind and tones.versicle
                gabc, err = nil, nil
                if kind == "solemnis"
                    gabc, err = tones.versicle psalmodia.solemnVersicle(u, versicle_ctx), "solemnis"
                    -- Moteur ancien : « solemnis » inconnu (nil) -> festivus,
                    -- sur le texte sans césure, sans avertissement.
                    unless gabc
                        gabc, err = tones.versicle songText(u.text, true), "festivus"
                else
                    gabc, err = tones.versicle songText(u.text, true), kind
                unless gabc
                    log.warn "breviarium cantus: versicule laissé en texte (#{u.hora} #{u.genre}) : #{tostring err}"
                    return nil
                -- Versicule : pas de lettrine (initial-style 0).
                return labeled u, psalmodia.withoutInitial gabc
            gabc = tones.psalm_verse songText(u.text, true), "in_dir", { intone: false }
            -- Versicule : pas de lettrine (initial-style 0).
            return labeled u, psalmodia.withoutInitial gabc
        gabc = psalmodia.fixed u.key, tones
        -- Le Benedicamus des heures mineures réunit dans la base le Fidélium
        -- qui suit (chant 9847, LU p. 240) : la ligne V. Fidélium étant gravée
        -- à part avec sa lettrine, la partie incluse est coupée (sinon elle
        -- apparaît deux fois).
        if gabc and u.cut_fidelium
            gabc = psalmodia.cutFidelium gabc
        if gabc and u.incipit_ending and type(db.lookup_incipit) == "function"
            -- L'Incipit du jour n'a qu'une fin : segment découpé en base s'il
            -- existe (Alléluia en Avent et temps ordinaire, « Laus tibi » en
            -- Septuagésime–Carême), sinon découpe locale du GABC fixe. La
            -- rubrique de temps disparaît dans les deux cas ; si aucune
            -- variante n'est découpable, la pièce reste en texte.
            entry = tones.FIXED and tones.FIXED[u.key]
            seg = entry and db\lookup_incipit entry.id, u.incipit_ending
            gabc = seg and seg.gabc
            unless gabc
                gabc, variant_err = tones.fixed u.key, { ending: u.incipit_ending }
                unless gabc
                    log.warn "breviarium cantus: fin d'Incipit non gravable (#{u.hora} #{u.key} #{u.incipit_ending}) : #{tostring variant_err}"
        unless gabc
            -- Mélodie romaine par identifiant GregoBase (Complies : Jube
            -- domne, bénédiction, Converte nos).
            id = psalmodia.idOf u.key
            hit = id and getById id
            return nil unless hit
            -- Bénédiction et versicules : pas de lettrine (initial-style 0).
            return labeled u, psalmodia.withoutInitial hit.gabc
        labeled u, gabc

    (u) ->
        ok, value = xpcall (-> chantUnit u), (e) -> debug.traceback tostring(e), 2
        unless ok
            log.warn "breviarium cantus: verset laissé en texte (#{u.hora} #{u.genre}) : #{value}"
            return nil
        value

-- Invitatoire entièrement noté. Le ton est une mélodie propre par mode, pas
-- une formule de psalmodie : la décision (indication résolue par la base,
-- puis mode et préférences de version) est dans breviarium.render.invitatorium,
-- le décodage de l'indication (gabc_tones.indication_of) et son appariement
-- (lookup_invitatorium_indication), le découpage et la reprise partielle
-- viennent de l'API de gabc.koplugin (list_invitatorium_tones,
-- lookup_invitatorium, lookup_invitatorium_reprise). Sans ton apparié, toutes
-- les lignes restent en texte (comportement d'avant).
--
-- L'antienne initiale reste la pièce de cantus.moon ; ici on ne rend que ses
-- échos (plein = même GABC, partiel = segment de l'API, repli = antienne
-- entière) et les versets/Gloria du ton. Chaque segment rendu ici est une
-- pièce suivante et prend `initial-style: 0;` dans son en-tête, avec les
-- capitales de lettrine normalisées au texte DO.
cantus_support.makeInvitatoriumChant = (ctx, files_dir, files_name) ->
    log = logger
    ok, lookup = pcall require, "gabc_lookup"
    unless ok and lookup
        log.warn "breviarium cantus: recherche gabc absente : #{tostring lookup}"
        return -> nil
    handle = profil.start "sqlite", "open invitatorium"
    db = ctx.lookup_db
    unless db
        db, err = lookup.open ctx.base
        profil.stop handle, db and "ok" or tostring(err) if handle
    unless db
        log.warn "breviarium cantus: base cantus illisible : #{tostring err}"
        return -> nil
    -- Une gabc.koplugin antérieure à l'API d'invitatoire laisse tout en texte.
    unless type(db.list_invitatorium_tones) == "function" and
        type(db.lookup_invitatorium) == "function" and
        type(db.lookup_invitatorium_reprise) == "function"
        return -> nil

    ant_cache = {}
    tone_cache = {}
    reprise_cache = {}
    render_cache = {}
    segments_cache = {}

    -- Segments d'un ton, mémorisés : le contrôle de l'amorce et la gravure
    -- demandent le même chant.
    segmentsOf = (chant_id) ->
        id = tonumber chant_id
        return nil unless id
        return segments_cache[id] if segments_cache[id] != nil
        segs = db\lookup_invitatorium id
        segments_cache[id] = segs or false
        segs or false

    getAntiphon = (text) ->
        key = tostring text or ""
        return ant_cache[key] if ant_cache[key] != nil
        hit = db\lookup key, "invitatorium", ctx.prefs, ctx.conditions
        hit = db\lookup key, "antiphona", ctx.prefs, ctx.conditions unless hit
        hit = db\lookup key, nil, ctx.prefs, ctx.conditions unless hit
        ant_cache[key] = hit or false
        hit or false

    -- Un ton complet est six segments : cinq strophes (idx 0–4) puis le
    -- Gloria (idx 5). Toute autre forme est écartée, sans repli muet.
    validTone = (segs) ->
        return false unless segs and #segs == 6
        for i, seg in ipairs segs
            return false unless seg.idx == i - 1 and seg.gabc
            return false unless seg.kind == (i < 6 and "versus" or "gloria")
        true

    getTone = (u) ->
        key = tostring(u.antiphon or "") .. "\0" .. tostring(u.psalm_text or "")
        return tone_cache[key] if tone_cache[key] != nil
        ant = getAntiphon u.antiphon
        unless ant
            tone_cache[key] = false
            return false
        -- Une indication H###/W### portée par l'antienne RÉELLEMENT rendue et
        -- résolue par la base désigne un ton précis : elle est appliquée AVANT
        -- le choix par mode. Aucune autre variante de l'antienne n'est
        -- interrogée : le ton doit venir du GABC rendu, et son amorce le
        -- confirme plus bas.
        tones_api = loadTones!
        resolveIndication = (gabc) ->
            return nil unless tones_api and type(tones_api.indication_of) == "function"
            return nil unless type(db.lookup_invitatorium_indication) == "function"
            code = tones_api.indication_of gabc
            code and db\lookup_invitatorium_indication code
        indication = resolveIndication ant.gabc
        hint = invitatorium.toneHint ant.gabc, ant.mode
        tones = nil
        unless indication or not (hint and hint.mode)
            tones = db\list_invitatorium_tones hint.mode, { prefs: ctx.prefs }
        -- L'amorce « Veníte » notée en fin d'antienne est le ton à chanter :
        -- un ton dont les premières syllabes Ve-ní-te ne la reprennent pas est
        -- écarté, qu'il vienne de l'indication ou du mode. Sans amorce dans
        -- l'antienne, la règle d'avant reste exactement la même.
        amorce = invitatorium.incipitOf ant.gabc
        matches = nil
        if amorce
            matches = (candidate) ->
                segs = segmentsOf candidate.chant_id
                return false unless segs and segs[1] and segs[1].gabc
                invitatorium.incipitMatches amorce, segs[1].gabc
        tone = invitatorium.chooseTone tones, hint, ant.version, ctx.prefs, indication, matches
        unless tone
            if amorce
                candidates = [tostring t.chant_id for t in *(tones or {})]
                table.insert candidates, 1, tostring indication.chant_id if indication
                log.warn "breviarium cantus: amorce d'invitatoire sans ton correspondant pour « #{u.antiphon} » (amorce #{invitatorium.incipitText amorce} ; candidats #{table.concat candidates, ", "}) : texte laissé"
            else
                log.warn "breviarium cantus: ton d'invitatoire indéterminé pour « #{u.antiphon} » (#{tostring(hint and hint.mode or "—")}) : texte laissé"
            tone_cache[key] = false
            return false
        segs = segmentsOf tone.chant_id
        unless validTone segs
            log.warn "breviarium cantus: ton d'invitatoire #{tone.chant_id} sans segments complets : texte laissé"
            tone_cache[key] = false
            return false
        tone_cache[key] = { :tone, :segs }
        tone_cache[key]

    getReprise = (u, ant) ->
        key = "rep:" .. tostring ant.id
        return reprise_cache[key] if reprise_cache[key] != nil
        text = invitatorium.partialText u.antiphon
        rep = text != "" and db\lookup_invitatorium_reprise(text, { chant_id: tonumber ant.id })
        -- Sans reprise indexée pour cette antienne, on chante l'antienne
        -- entière (jamais une reprise d'une autre antienne).
        reprise_cache[key] = rep or { gabc: invitatorium.firstPhrase(ant.gabc), fallback: true }
        reprise_cache[key]

    -- Le premier mot du texte DO donne à la GABC ses accents (VENITE ->
    -- Veníte) ; sans texte de référence, on se contente d'abaisser les
    -- capitales de lettrine.
    referenceOf = (u, kind) ->
        if kind == "echo_full"
            invitatorium.firstWord u.antiphon
        elseif kind == "echo_partial"
            invitatorium.firstWord invitatorium.partialText u.antiphon
        else
            invitatorium.firstWord invitatorium.stripMarks u.text

    renderSegment = (u, source_id, gabc, idx, reference) ->
        return nil unless gabc
        key = "#{source_id}:#{idx}:#{reference or ""}"
        return render_cache[key] if render_cache[key] != nil
        value = renderUnit log, ctx, files_dir, files_name,
            { gabc: invitatorium.withoutInitial(gabc, reference) }, u
        render_cache[key] = value or false
        value or nil

    chantUnit = (u) ->
        return nil unless ctx.hours[u.hora]
        ant = getAntiphon u.antiphon
        return nil unless ant
        picked = getTone u
        return nil unless picked
        if u.kind == "echo_full"
            return renderSegment u, "ant:#{tostring ant.id}", invitatorium.firstPhrase(ant.gabc),
                "ant-pleine", referenceOf u, u.kind
        if u.kind == "echo_partial"
            rep = getReprise u, ant
            return renderSegment u, "rep:#{tostring ant.id}", rep.gabc,
                "ant-partielle", referenceOf u, u.kind
        idx = (u.kind == "gloria") and 6 or (u.verse_index or 0)
        seg = picked.segs[idx]
        return nil unless seg
        renderSegment u, "ton:#{tostring picked.tone.chant_id}", seg.gabc,
            "ton-#{idx}", referenceOf u, u.kind

    (u) ->
        ok, value = xpcall (-> chantUnit u), (e) -> debug.traceback tostring(e), 2
        unless ok
            log.warn "breviarium cantus: invitatoire laissé en texte (#{u.hora} #{u.kind}) : #{value}"
            return nil
        value
cantus_support
