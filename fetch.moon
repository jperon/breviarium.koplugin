-- Downloads and caches the divinum-officium data tree (offline afterwards).
--
-- The whole repository archive is fetched as a single zip (no git, no perl):
-- https://github.com/DivinumOfficium/divinum-officium/archive/refs/heads/master.zip
-- and its entries are extracted one at a time to memory (ffi/archiver's
-- Reader:extractToMemory) and inserted at once into a single SQLite database
-- (store.moon) rather than as thousands of loose files on the reader's
-- storage, or all held in memory together (too much for a Kobo) — building
-- data/current.tmp.sqlite3 and only renaming it over data/current.sqlite3
-- once fully successful, so a failed/interrupted update never corrupts a
-- working copy.

DataStorage = require "datastorage"
lfs = require "libs/libkoreader-lfs"
LuaSettings = require "luasettings"
Archiver = require "ffi/archiver"
logger = require "logger"
_ = require "gettext"

net = require "breviarium_net"

fetch = {}

fetch.ZIP_URL = "https://github.com/DivinumOfficium/divinum-officium/archive/refs/heads/master.zip"

fetch.getBaseDir = ->
    dir = DataStorage\getDataDir! .. "/breviarium"
    lfs.mkdir dir unless lfs.attributes dir, "mode"
    dir

fetch.getCacheDir = ->
    dir = fetch.getBaseDir! .. "/cache"
    lfs.mkdir dir unless lfs.attributes dir, "mode"
    dir

fetch.getDataParentDir = ->
    dir = fetch.getBaseDir! .. "/data"
    lfs.mkdir dir unless lfs.attributes dir, "mode"
    dir

-- Generated per-date office HTML files (plugin.moon), opened with the
-- real ReaderUI/crengine rather than shown in a modal viewer -- reuses
-- the same base-dir convention as the sqlite cache/data dirs above.
fetch.getOfficeDir = ->
    dir = fetch.getBaseDir! .. "/office"
    lfs.mkdir dir unless lfs.attributes dir, "mode"
    dir

-- Après une génération RÉUSSIE d'un office : supprime les offices déjà
-- générés dont le fichier (ou le dossier d'images) n'a pas été modifié depuis
-- plus de max_age_s secondes (défaut : trois jours). Le critère est la date de
-- modification des fichiers (lfs.attributes), JAMAIS la date liturgique du
-- nom : un office d'il y a un mois régénéré à l'instant est récent et reste.
-- `keep` est l'ensemble des noms à ne jamais toucher (l'office qui vient
-- d'être écrit et son dossier d'images) ; seuls les noms qui suivent
-- exactement les motifs des offices générés sont candidats, et le sidecar
-- d'un HTML supprimé l'est aussi. Toute erreur (lecture du dossier,
-- suppression) est journalisée et n'est jamais fatale.
fetch.purgeOldOffices = (office_dir, now, max_age_s, keep) ->
    return unless office_dir
    now or= os.time!
    max_age_s or= 3 * 24 * 3600
    keep or= {}
    ok, err = pcall ->
        ffiutil = require "ffi/util"
        remove = (path) ->
            mode = lfs.attributes path, "mode"
            return unless mode
            removed, remove_err = nil, nil
            if mode == "directory"
                removed, remove_err = ffiutil.purgeDir path
            else
                removed, remove_err = os.remove path
            unless removed
                logger.warn "breviarium: office non supprimé (#{path}) : #{tostring remove_err}"
        -- Le sidecar KOReader de X.html n'est pas X.html.sdr mais X.sdr
        -- (docsettings:getSidecarDir), et il vit ailleurs selon
        -- `document_metadata_folder` (« doc », « dir » ou « hash »). Le
        -- module peut manquer hors KOReader : repli sur X.sdr à côté du
        -- document.
        sidecarDir = (path) ->
            loaded, docsettings = pcall require, "docsettings"
            if loaded and docsettings and docsettings.getSidecarDir
                called, dir = pcall -> docsettings\getSidecarDir path
                return dir if called and dir and dir != ""
            ((path\match "(.*)%.") or path) .. ".sdr"
        -- Lister d'abord : supprimer pendant l'itération de lfs.dir peut
        -- faire sauter des entrées selon l'implémentation de readdir.
        stale = {}
        for name in lfs.dir office_dir
            continue if name == "." or name == ".." or keep[name]
            is_html = name\match "^%d%d%d%d%-%d%d%-%d%d.*%.html$"
            is_files = name\match "^%d%d%d%d%-%d%d%-%d%d%-cantus.*%.files$"
            continue unless is_html or is_files
            path = office_dir .. "/" .. name
            attrs = lfs.attributes path
            continue unless attrs and attrs.modification
            continue unless now - attrs.modification > max_age_s
            stale[#stale + 1] = { :name, :path, :is_html }
        for entry in *stale
            -- getSidecarDir lit le HTML pour la clé « hash » : l'appeler
            -- AVANT de supprimer le document. Le sidecar ne part qu'avec le
            -- HTML qu'il accompagne.
            if entry.is_html
                sdr = sidecarDir entry.path
                remove sdr if sdr and sdr != entry.path and lfs.attributes sdr, "mode"
            remove entry.path
    unless ok
        logger.warn "breviarium: purge des offices impossible (#{office_dir}) : #{tostring err}"

fetch.getSettings = ->
    LuaSettings\open fetch.getBaseDir! .. "/settings.lua"

-- The zip URL to download from -- a user-configured override (any
-- repo/branch, e.g. a personal fork) if set via fetch.setZipUrl, else
-- fetch.ZIP_URL (the official repo's master branch).
fetch.getZipUrl = ->
    settings = fetch.getSettings!
    url = settings\readSetting "repo_zip_url"
    (url and url != "") and url or fetch.ZIP_URL

-- Persists a user-chosen zip URL override; pass nil or "" to revert to
-- the default (fetch.ZIP_URL).
fetch.setZipUrl = (url) ->
    settings = fetch.getSettings!
    if url and url\match "%S"
        settings\saveSetting "repo_zip_url", url
    else
        settings\delSetting "repo_zip_url"
    settings\flush!

-- Préparation en fond de l'Office du jour au démarrage (plugin.moon) :
-- activée par défaut, basculée par le menu « Officium abscondite parare ».
fetch.getPrefetchEnabled = ->
    settings = fetch.getSettings!
    settings\readSetting("prefetch_office", true) and true or false

fetch.setPrefetchEnabled = (enabled) ->
    settings = fetch.getSettings!
    settings\saveSetting "prefetch_office", enabled and true or false
    settings\flush!

-- Path of the last-generated office HTML file (plugin.moon), per kind of
-- office: the read version ("AAAA-MM-JJ.html") and the "cum cantu" one
-- ("AAAA-MM-JJ-cantus.html") each remember the last office of their own
-- kind, so a fresh generation can carry the reader's per-document layout
-- settings (font size, columns, margins...) forward from it via
-- DocSettings.updateLocation -- each date still gets its own file/history
-- entry, but reopening one doesn't reset to KOReader's global defaults
-- every day, and a two-column layout chosen for the read version never
-- leaks into the cantus one (or the reverse).
lastOfficeKey = (for_cantus) ->
    for_cantus and "last_cantus_office_path" or "last_office_path"

-- Migration: before the two kinds were told apart, a single
-- last_office_path held whichever office was shown last. Its name is the
-- only proof of its kind: a "-cantus.html" file never seeds the read
-- version (it would hand it the cantus layout), but may seed the cantus
-- version while that key is still empty.
fetch.getLastOfficePath = (for_cantus) ->
    settings = fetch.getSettings!
    path = settings\readSetting lastOfficeKey(for_cantus)
    if for_cantus
        return path if path and path != ""
        legacy = settings\readSetting "last_office_path"
        if legacy and legacy\match "%-cantus%.html$"
            return legacy
        return nil
    return nil unless path and path != ""
    return nil if path\match "%-cantus%.html$"
    path

fetch.setLastOfficePath = (path, for_cantus) ->
    settings = fetch.getSettings!
    settings\saveSetting lastOfficeKey(for_cantus), path
    settings\flush!

fetch.status = ->
    settings = fetch.getSettings!
    fetched_at = settings\readSetting "fetched_at"
    return nil unless fetched_at
    { :fetched_at, content_length: settings\readSetting "content_length" }

-- Path to the active database, or nil if no data has been fetched yet.
fetch.currentDbPath = ->
    path = fetch.getDataParentDir! .. "/current.sqlite3"
    return path if lfs.attributes path, "mode"
    nil

-- Reads every file entry of the archive straight into memory and returns
-- them as a { {path=, content=}, ... } list (paths stripped of their
-- common root directory), ready for store.buildSqlite. Returns nil,
-- message on failure.
--
-- GitHub's "download zip" archives always wrap every entry under a single
-- top-level directory named "<repo>-<branch-or-sha>/" -- fetch.ROOT_PREFIX
-- only ever matched the default "divinum-officium-master/" case. Since the
-- repo/branch is now user-configurable (fetch.getZipUrl), the prefix is
-- detected here from the first entry's own leading path segment instead
-- of assumed, so any repo/branch combination works.
buildFromZip = (zip_path, db_path) ->
    reader = Archiver.Reader\new!
    unless reader\open zip_path
        return nil, reader.err or _("Archivium depromptum aperiri non potuit")

    sqlite = require "breviarium_store_sqlite"
    builder = sqlite.openBuilder db_path
    ok = true
    root_prefix = nil
    for entry in reader\iterate!
        continue unless entry.mode == "file"
        relative = entry.path
        unless root_prefix
            slash = relative\find "/"
            root_prefix = slash and relative\sub(1, slash) or ""
        if root_prefix != "" and relative\sub(1, #root_prefix) == root_prefix
            relative = relative\sub(#root_prefix + 1)
        continue if relative == ""
        -- The plugin only ever reads the .txt data files; the rest of the
        -- repository (PDFs, images, chant scores, scripts...) is skipped
        -- before extraction. A single 44 MB help PDF is enough to exhaust a
        -- Kobo's RAM once copied into SQLite.
        continue unless relative\match "%.txt$"
        content = reader\extractToMemory entry.path
        unless content
            ok = false
            break
        -- Insert each file as soon as it is extracted so that only one file
        -- is ever held in memory (the whole repository does not fit in a
        -- reader's RAM).
        add_ok, add_err = pcall builder.add, builder, relative, content
        unless add_ok
            reader\close!
            builder\abort!
            return nil, tostring add_err
    err = ok and nil or (reader.err or _("Extractio defecit"))
    reader\close!
    unless ok
        builder\abort!
        return nil, err
    builder\finish!
    true

-- Hands back as much memory as we can before the memory-hungry database
-- build: blanks KOReader's document cache (rendered pages -- a pure cache,
-- refilled on demand) and runs the double collectgarbage() KOReader itself
-- uses at such points (cache.lua's memoryPressureCheck, DocumentRegistry:
-- openDocument): the second sweep reclaims what finalizers released during
-- the first. Never raises -- freeing memory is best effort.
freeMemory = ->
    before = collectgarbage "count"
    ok, DocCache = pcall require, "document/doccache"
    if ok and type(DocCache) == "table" and DocCache.clear
        pcall DocCache.clear, DocCache
    collectgarbage!
    collectgarbage!
    logger.info string.format("breviarium: freed memory before build (Lua heap %.1f -> %.1f MiB)", before / 1024, (collectgarbage "count") / 1024)

-- progress_callback, if given, is called with short status strings so the
-- caller can relay them through Trapper.
fetch.update = (progress_callback) ->
    notify = (msg) -> progress_callback and progress_callback msg

    zip_path = fetch.getCacheDir! .. "/download.zip"
    os.remove zip_path

    notify _("Data depromuntur…")
    ok, err = net.getToFile fetch.getZipUrl!, zip_path
    unless ok
        return nil, err

    zip_attrs = lfs.attributes zip_path
    content_length = zip_attrs and zip_attrs.size

    freeMemory!
    notify _("Archivium legitur…")
    tmp_path = fetch.getDataParentDir! .. "/current.tmp.sqlite3"
    os.remove tmp_path
    call_ok, built, build_err = pcall buildFromZip, zip_path, tmp_path
    os.remove zip_path
    unless call_ok and built
        os.remove tmp_path
        return nil, tostring(call_ok and build_err or built)

    current_path = fetch.getDataParentDir! .. "/current.sqlite3"
    os.remove current_path
    unless os.rename tmp_path, current_path
        os.remove tmp_path
        return nil, _("Data deprompta activari non potuerunt")

    settings = fetch.getSettings!
    settings\saveSetting "fetched_at", os.time!
    settings\saveSetting "content_length", content_length
    settings\flush!

    true

fetch
