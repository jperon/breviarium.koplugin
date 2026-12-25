-- breviarium.koplugin — offline daily breviary (Roman rite, 1960/1962
-- rubrics, Latin), generated from the divinum-officium data set with no
-- Perl dependency.

DocSettings = require "docsettings"
Dispatcher = require "dispatcher"
InfoMessage = require "ui/widget/infomessage"
ReaderUI = require "apps/reader/readerui"
NetworkMgr = require "ui/network/manager"
Trapper = require "ui/trapper"
UIManager = require "ui/uimanager"
WidgetContainer = require "ui/widget/container/widgetcontainer"
ffiutil = require "ffi/util"
logger = require "logger"
_ = require "gettext"
-- lib/ must not require gettext itself: inject the host's translator before
-- calendarium builds its month/weekday labels at load time.
i18n = require "breviarium.i18n"
i18n.setTranslator _

T = ffiutil.template

-- Détail technique court pour l'InfoMessage : première ligne du message
-- d'erreur (le traceback complet, lui, va au journal), tronquée pour rester
-- lisible sur une page de liseuse.
shortError = (detail) ->
    first = (tostring(detail or "")\match "([^\n]*)") or ""
    first = first\gsub "^%s+", ""
    first = (first\sub 1, 157) .. "…" if #first > 160
    first

fetch = require "breviarium_fetch"
store = require "breviarium_store"
sqlite = require "breviarium_store_sqlite"
directorium = require "breviarium_directorium"
occurrence = require "breviarium_occurrence"
date = require "breviarium_date"
calendarium = require "breviarium_calendarium"
cantus_support = require "breviarium_cantus_support"
cantus_context = require "breviarium.cantus_context"
office_prefetch = require "breviarium.office_prefetch"
profil = require "breviarium.profil"
import splitAll, rtrim from require "breviarium_fileutil"

-- Rite/rubrics this plugin targets — see the design doc: 1960/1962 only,
-- no other version/language is supported.
VERSION = "Rubrics 1960 - 1960"

Breviarium = WidgetContainer\extend{
    name: "breviarium"
    is_doc_only: false
}

Breviarium.init = =>
    -- État de la génération (un seul enfant, file de demandes, attente
    -- affichée) : voir la section « Génération de l'Office » plus bas.
    @job = nil
    @job_queue = {}
    @wait = nil
    @progress_dialog = nil
    @ready_box = nil
    @poll_func = nil
    @prefetch_func = nil
    @daily_func = nil
    -- Jour du dernier lancement de la préparation en fond : onResume ne
    -- relance que si la date a changé depuis.
    @prefetch_day = office_prefetch.dayKey os.date "*t"
    @ui.menu\registerToMainMenu @ if @ui.menu
    @onDispatcherRegisterActions!
    @schedulePrefetch!

Breviarium.onDispatcherRegisterActions = =>
    Dispatcher\registerAction "breviarium_show_today", {
        category: "none"
        event: "ShowToday"
        title: _("Officium")
        general: true
    }
    Dispatcher\registerAction "breviarium_show_calendarium", {
        category: "none"
        event: "ShowCalendarium"
        title: _("Calendarium")
        general: true
    }

Breviarium.addToMainMenu = (menu_items) =>
    self = @
    items = {
        {
            text: _("Officium…")
            keep_menu_open: false
            callback: -> self\onShowToday!
        }
    }
    -- « Officium cum cantu » n'est offert que si gabc.koplugin est installé,
    -- que sa base est présente et que son moteur démarre (voir
    -- cantus_support.status, mémorisé une fois par processus).
    if cantus_support.available!
        table.insert items, {
            text: _("Officium cum cantu…")
            keep_menu_open: false
            callback: -> self\onShowTodayCantus!
        }
    table.insert items, {
        text: _("Officium crastinum…")
        keep_menu_open: false
        callback: -> self\onShowTomorrow!
    }
    -- Préparation silencieuse de l'Office du jour au démarrage (20 s après
    -- le chargement), activée par défaut : évite d'attendre la génération
    -- quand on ouvre l'Office. La basculer annule ou réarme le minuteur.
    table.insert items, {
        text: _("Officium abscondite parare")
        keep_menu_open: true
        checked_func: -> fetch.getPrefetchEnabled!
        callback: ->
            fetch.setPrefetchEnabled not fetch.getPrefetchEnabled!
            self\schedulePrefetch!
    }
    table.insert items, {
        text: _("Calendarium…")
        keep_menu_open: false
        callback: -> self\onShowCalendarium!
    }
    if cantus_support.available!
        table.insert items, {
            text: _("Cantus")
            sub_item_table_func: -> self\cantusMenuItems!
        }
    table.insert items, {
        text_func: -> self\updateMenuText!
        keep_menu_open: true
        callback: (touchmenu_instance) -> self\onUpdateData touchmenu_instance
    }
    table.insert items, {
        text: _("Fons datorum (repositorium/ramus)…")
        keep_menu_open: false
        callback: -> self\onEditRepoUrl!
    }
    menu_items.breviarium = {
        text: _("Breviarium")
        sorting_hint: "more_tools"
        sub_item_table: items
    }

-- Dialogue d'ordre des versions : SortWidget réordonne item_table en place ;
-- à la validation (bouton ✓), l'ordre affiché devient l'ordre des préférences
-- enregistré, versions de la base comprises. « Ordinem restituere » efface
-- cet ordre.
Breviarium.openVersionOrderDialog = =>
    items = [ { text: version } for version in *cantus_support.orderedVersions! ]
    SortWidget = require "ui/widget/sortwidget"
    dialog = SortWidget\new {
        title: _("Ordo versionum")
        item_table: items
        callback: ->
            cantus_support.setPrefs [item.text for item in *items]
    }
    UIManager\show dialog

-- Sous-menu « Cantus » : heures à illustrer (toutes par défaut), ordre des
-- versions préférées de la base et pièces récitées à noter. Reconstruit à
-- chaque ouverture pour suivre les réglages.
Breviarium.cantusMenuItems = =>
    {
        {
            text: _("Horæ cum cantu")
            sub_item_table_func: ->
                hour_items = {}
                for entry in *cantus_support.HOURS
                    id, label = entry[1], entry[2]
                    table.insert hour_items, {
                        text: _(label)
                        keep_menu_open: true
                        checked_func: -> cantus_support.getHours![id]
                        callback: -> cantus_support.toggleHour id
                    }
                hour_items
        }
        {
            text: _("Ordo versionum…")
            keep_menu_open: false
            callback: -> self\openVersionOrderDialog!
        }
        {
            text: _("Ordinem restituere")
            keep_menu_open: true
            callback: -> cantus_support.resetPrefs!
        }
        {
            text: _("Versus et recitativa notare")
            keep_menu_open: true
            checked_func: -> cantus_support.getRecitativa!
            callback: -> cantus_support.toggleRecitativa!
        }
    }

-- Helpers and Matutinum preview now live in lib/breviarium/render/text.moon;
-- keep the historical names as aliases for the remaining builders and callers.
import winnerSourceIndex, htmlEscape, normalizeStanzaBreaks, spell1960, utf8UpperFirst, htmlizeLine, officeName, ruleLimitsOratio, temporaLine, hourTitle, expandGloria1, expandDominusVobiscum, specialConclusio, appendPrelude, buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview from require "breviarium.render.text"
import htmlizeOffice, buildOfficeHtmlDocument from require "breviarium.render.html"
office = require "breviarium.office_hours"
office_cache = require "breviarium_office_cache"







-- day/month/year: any explicit Gregorian date — not part of the ported
-- Perl engine's own arithmetic (occurrence.today already only ever
-- takes an explicit day/month/year); the caller (showOfficeForDay/
-- showCalendarium's on_pick below) is responsible for turning "today ±
-- N" or a user-picked date into these three numbers first.
Breviarium.showOfficeForDate = (day, month, year, with_cantus) =>
    -- Ouvrir l'Office annule la préparation différée du démarrage :
    -- l'utilisateur a demandé quelque chose, le lancement silencieux n'a
    -- plus lieu d'être.
    @cancelPrefetch!
    @closeReadyBox!
    db_path = fetch.currentDbPath!
    unless db_path
        UIManager\show InfoMessage\new text: _("Nondum ulla data breviarii — primum deprome.")
        return
    if with_cantus and not cantus_support.available!
        UIManager\show InfoMessage\new text: _("Officium cum cantu praestari non potest: gabc deest.")
        return
    req = @officeRequest day, month, year, with_cantus
    unless req
        UIManager\show InfoMessage\new text: _("Officium huius diei definiri non potuit.")
        return

    -- Already generated from this exact data set and plugin version:
    -- reopen it untouched -- ReaderUI then restores this file's own last
    -- reading position from its .sdr, like any other book, instead of
    -- regenerating the office and jumping to the previous office's
    -- position.
    if office_cache.isFresh req.path, req.cache_key
        fetch.setLastOfficePath req.path, with_cantus
        ReaderUI\showReader req.path
        return

    @requestOffice req

-- Décrit une génération d'office : chemin, clé de cache et contexte cantus
-- figé (heures, versions, largeur, échelles, police). nil seulement quand les
-- données manquent -- les appelants qui parlent à l'utilisateur vérifient
-- déjà la base et gabc avant, et la préparation en fond se tait.
Breviarium.officeRequest = (day, month, year, with_cantus) =>
    db_path = fetch.currentDbPath!
    return nil unless db_path
    cantus_ctx = nil
    suffix = ""
    title = _("Officium")
    if with_cantus
        cantus_ctx = cantus_support.context!
        return nil unless cantus_ctx
        suffix = "-cantus"
        -- Le dossier des images porte l'empreinte du code gabc : elles sont
        -- réutilisées par nom, donc une correction de gabc sans changement du
        -- GABC ni des options doit écrire ailleurs (cantus_support.filesName).
        cantus_ctx.files_name = cantus_support.filesName day, month, year, cantus_ctx.gabc_key
        cantus_ctx.files_dir = fetch.getOfficeDir! .. "/" .. cantus_ctx.files_name
        title = _("Officium cum cantu")

    -- One file per date (overwritten on regeneration, e.g. once the
    -- underlying divinum-officium data is refreshed) rather than a
    -- single reused name, so ReaderUI's own reading-position/history
    -- entries stay meaningfully distinct per day like any other book.
    path = string.format "%s/%04d-%02d-%02d%s.html", fetch.getOfficeDir!, year, month, day, suffix

    -- Cheap identity of the inputs of this date's file (data set + plugin
    -- code, see office_cache.moon): both parts come from lfs.attributes()
    -- metadata, never from hashing the database or the sources, so this
    -- stays in the millisecond range on the UI thread. L'office cum cantu
    -- ajoute l'identité de la base gabc (méta, heures, versions, échelles,
    -- largeur) : tout changement régénère le fichier.
    cache_key = office_cache.officeKey db_path
    return nil unless cache_key
    if cantus_ctx
        -- Taille de police effective du document qui va afficher cet office :
        -- la partition est gravée à cette échelle (texte lyrique = texte
        -- courant). Elle entre dans la clé de cache : changer la police
        -- régénère l'office au prochain affichage.
        cantus_ctx.font = cantus_support.fontPx DocSettings, path,
            fetch.getLastOfficePath(with_cantus)
        -- Police effective du même document (même priorité) : le texte de la
        -- partition est gravé avec elle. Elle entre dans la clé de cache :
        -- changer de police régénère l'office au prochain affichage.
        cantus_ctx.font_face = cantus_support.fontFace DocSettings, path,
            fetch.getLastOfficePath(with_cantus)
        cache_key = cantus_support.cacheKey cache_key, cantus_ctx

    { :day, :month, :year, :with_cantus, :db_path, :path, :cache_key, :cantus_ctx, :title }

-- ---------------------------------------------------------------------------
-- Génération de l'Office : un seul enfant, une file, un dialogue non bloquant
-- ---------------------------------------------------------------------------
--
-- La génération coûte cher (occurrence.today sept fois, gravure des
-- partitions) et peut durer bien au-delà du watchdog ANR d'Android : elle
-- tourne dans un enfant de fork() (ffiutil.runInSubProcess, le même mécanisme
-- que Trapper) et le parent ne fait que lire son tuyau de progression via
-- UIManager:scheduleIn -- jamais d'attente active, jamais de blocage.
--
-- Un seul enfant à la fois. Une demande qui tombe pendant un travail
-- existant est mise en file, dédoublonnée par (fichier cible, clé de cache) :
-- le dialogue de progression se rattache au travail en cours quand c'est la
-- même cible et la même clé, et une demande de même cible mais d'autre clé
-- (réglages changés) interrompt le travail devenu obsolète.
PREFETCH_DELAY = 20
POLL_INTERVAL = 1

ffi = require "ffi"
-- read(2) pour vider le tuyau sans bloquer ; la déclaration existe déjà via
-- ffi/posix_h (ffiutil), la redéclarer lèverait une erreur, ignorée ici.
pcall ffi.cdef, "long read(int fd, void *buf, unsigned long count);"

-- Lit ce qui est disponible sur le tuyau, sans jamais bloquer.
readAvailable = (fd) ->
    chunks = {}
    while true
        avail = ffiutil.getNonBlockingReadSize fd
        break unless avail and avail > 0
        buf = ffi.new "char[?]", avail
        ok, n = pcall -> tonumber ffi.C.read fd, buf, avail
        break unless ok and n and n > 0
        table.insert chunks, ffi.string buf, n
        break if n < avail
    table.concat chunks

-- Interrompt le travail en cours parce qu'une demande de même cible mais
-- d'autre clé de cache le rend obsolète : SIGKILL du groupe de processus
-- (ffiutil.terminateSubProcess, le mécanisme de Trapper), tuyau fermé et
-- enfant collecté en arrière-plan -- son fichier temporaire n'est jamais
-- promu et son résultat jamais ouvert. La collecte est différée comme dans
-- Trapper : l'interface ne bloque pas sur un enfant qui met un instant à
-- mourir.
Breviarium.cancelRunningJob = =>
    job = @job
    return unless job
    @job = nil
    if @poll_func
        UIManager\unschedule @poll_func
        @poll_func = nil
    ffiutil.terminateSubProcess job.pid
    collect = ->
        if ffiutil.isSubProcessDone job.pid
            ffiutil.readAllFromFD job.read_fd if job.read_fd
            job.read_fd = nil
        else
            UIManager\scheduleIn POLL_INTERVAL, collect
    UIManager\scheduleIn POLL_INTERVAL, collect

-- Enfile une génération, sans doublon : une demande de même cible et de même
-- clé de cache n'est jamais produite deux fois, ni en file ni déjà en cours.
-- Une demande de même cible mais d'autre clé remplace le travail en cours
-- (interrompu) et les demandes en file devenues périmées : seule la plus
-- récente est produite.
Breviarium.enqueueJob = (req) =>
    interrupted = false
    if @job and @job.req.path == req.path
        return if @job.req.cache_key == req.cache_key
        @cancelRunningJob!
        interrupted = true
    for i = #@job_queue, 1, -1
        queued = @job_queue[i]
        if queued.path == req.path
            return if queued.cache_key == req.cache_key
            table.remove @job_queue, i
    -- Travail interrompu : la nouvelle demande passe devant le reste de la
    -- file (la préparation en fond n'a aucune priorité sur une demande
    -- explicite, dont le dialogue de progression attend cette clé).
    if interrupted
        table.insert @job_queue, 1, req
    else
        table.insert @job_queue, req

-- Lance la prochaine génération en file si aucune ne tourne. Une cible
-- devenue valide entre-temps (autre génération, ou simple ouverture) est
-- servie sans relancer d'enfant.
Breviarium.pumpJobs = =>
    while not @job and #@job_queue > 0
        req = table.remove @job_queue, 1
        if office_cache.isFresh req.path, req.cache_key
            @onJobSuccess req
        else
            @startJob req
            return

Breviarium.startJob = (req) =>
    -- Un enfant tué (arrêt de KOReader, OOM) laisse parfois son fichier
    -- temporaire : il ne doit jamais être pris pour l'office fini.
    os.remove req.path .. ".tmp"

    -- Tout le travail lourd est dans l'enfant : le parent ne reçoit que des
    -- lignes de progression minuscules et le statut final (OK/ERR). L'office
    -- lui-même est écrit par l'enfant dans un fichier temporaire renommé
    -- atomiquement -- jamais transmis par le tuyau, qu'un gros document
    -- remplirait au-delà de sa capacité.
    child = (pid, child_write_fd) ->
        -- Profilage optionnel (BREVIARIUM_PROFIL=fichier) : sans la variable,
        -- chaque relevé est un simple test de booléen.
        profil.event "worker", "fork", "pid=#{pid}"
        -- OOM : ce fils doit être tué avant l'entrée tactile de KOReader. Le
        -- garde-fou est posé dès le fork, avant tout travail lourd ; une
        -- erreur (noyau sans ce réglage) est ignorée.
        pcall cantus_support.protectFromOom
        -- Priorité basse : ffiutil le fait déjà sur les KOReader récents
        -- (SCHED_BATCH + nice 5) ; on l'abaisse encore si le symbole existe,
        -- sinon rien. Toujours sous pcall : une absence de setpriority ne
        -- doit pas tuer l'enfant.
        pcall ->
            pcall ffi.cdef, "int setpriority(int which, int who, int prio);"
            ffi.C.setpriority 0, 0, 10
        write = (line) -> ffiutil.writeToFD child_write_fd, line, false
        report = (phase, done, total) ->
            write office_prefetch.formatLine(phase, done, total) .. "\n"
        ok, value = xpcall (->
            handle = profil.start "worker", "sqlite-open"
            data = sqlite.sqlite req.db_path
            profil.stop handle, req.db_path if handle
            latin = store.sub data, "web/www/horas/Latin"
            tabulae = store.sub data, "web/www/Tabulae"
            progress = (done, total) -> report "text", done, total
            handle = profil.start "worker", "office-text"
            sections = office.office req.year, req.month, req.day, { :latin, :tabulae, version: VERSION, in_communi: req.with_cantus and true or false, :progress }
            profil.stop handle, "#{#sections} sections" if handle

            -- Rang du jour résolu TANT QUE la base est ouverte :
            -- occurrence.today relit les stores Latin/Tabulae, et après
            -- data\close! il échoue (« object is closed »). Le pcall n'est
            -- là que pour un office qui ne se résout pas : l'échec est
            -- journalisé, jamais avalé en silence.
            rank = nil
            if req.cantus_ctx
                day_ok, day_info = pcall occurrence.today, latin, VERSION,
                    req.day, req.month, req.year, "Laudes"
                if day_ok
                    rank = day_info and day_info.rank or nil
                else
                    logger.warn "breviarium: rang du jour non résolu : #{tostring day_info}"
            data\close!
            error "nulla sectio officii" unless #sections > 0

            -- 2038 bug: on the Kobo's 32-bit ARM the date-table form of
            -- os.time returns -1 for 2040, back-dating the title to 1969.
            -- The date components are already known: format them directly.
            doc_title = T(_("%1 — %2"), req.title, string.format("%04d-%02d-%02d", req.year, req.month, req.day))
            office_text = table.concat sections, "\n\n"
            opts = nil
            if req.cantus_ctx
                -- Conditions d'usage du jour : calculées dans le module pur
                -- à partir du texte de l'office et du rang résolu ci-dessus
                -- par le moteur (une résolution supplémentaire du même
                -- jour, déjà faite sept fois pour le texte ; le titre
                -- « III. classis » seul ne distingue pas un semiduplex
                -- d'un duplex).
                handle = profil.start "worker", "conditions"
                req.cantus_ctx.conditions = cantus_context.forOffice office_text,
                    req.day, req.month, req.year, rank
                profil.stop handle, "rang=#{tostring rank}" if handle
                handle = profil.start "worker", "cantus-setup"
                cantus_support.openLookup req.cantus_ctx
                callbacks = {
                    chant: cantus_support.makeChant req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name
                    psalmChant: cantus_support.makePsalmChant req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name
                    invitatoriumChant: cantus_support.makeInvitatoriumChant req.cantus_ctx, req.cantus_ctx.files_dir, req.cantus_ctx.files_name
                }
                counted = cantus_support.wrapProgress office_text, callbacks,
                    (done, total) -> report "cantus", done, total
                opts = {
                    chant: counted.chant
                    psalmChant: counted.psalmChant
                    invitatoriumChant: counted.invitatoriumChant
                    convertWord: cantus_support.orthography!
                }
                profil.stop handle, "#{counted.total} unités" if handle
            handle = profil.start "worker", "htmlize"
            html = buildOfficeHtmlDocument doc_title, htmlizeOffice(office_text, opts), req.cache_key
            profil.stop handle, "#{#html} octets" if handle
            cantus_support.closeLookup req.cantus_ctx if req.cantus_ctx

            -- Écriture atomique : le parent ne lit le fichier qu'après la
            -- mort de l'enfant, mais une coupure laisserait sinon un office
            -- tronqué que la clé de cache ferait passer pour valide.
            handle = profil.start "worker", "write"
            tmp = req.path .. ".tmp"
            f, ferr = io.open tmp, "w"
            error "Nequit scribi #{tmp}: #{tostring ferr}" unless f
            f\write html
            f\close!
            unless os.rename tmp, req.path
                os.remove tmp
                error "Nequit renominari #{tmp}"
            profil.stop handle if handle

            -- Génération réussie : les dossiers d'images de la même date qui
            -- ne correspondent plus à l'empreinte courante (ancienne
            -- empreinte du code gabc, ancien format sans empreinte) sont
            -- périmés. Une erreur de suppression y est seulement
            -- journalisée (cantus_support.purgeStaleFiles), jamais fatale.
            if req.cantus_ctx
                cantus_support.purgeStaleFiles fetch.getOfficeDir!, req.day, req.month, req.year,
                    req.cantus_ctx.files_name
            profil.event "worker", "done", "pic RSS #{profil.peakRssKb!} Ko"
            profil.finish!
            true
        ), (err) -> debug.traceback tostring(err), 2
        if ok
            write "OK\n"
        else
            profil.event "worker", "error", value
            profil.finish!
            write "ERR\n#{value}\n"

    pid, read_fd = ffiutil.runInSubProcess child, true
    unless pid
        logger.warn "breviarium: sous-processus non lancé : #{tostring read_fd}"
        @onJobError req, tostring read_fd
        return
    @job = { :pid, :read_fd, :req, buffer: "", phase: "text", done: 0, total: 0 }
    @poll_func = -> @pollJob!
    UIManager\scheduleIn 0.2, @poll_func
    @updateProgressDialog!

-- Sonde du tuyau, toutes les POLL_INTERVAL secondes : lit ce qui est arrivé,
-- met à jour le pourcentage, collecte l'enfant mort. Aucune boucle
-- d'attente : tout est rendu à UIManager entre deux passages.
Breviarium.pollJob = =>
    job = @job
    return unless job
    @poll_func = nil
    job.buffer ..= readAvailable job.read_fd
    @consumeProgress job
    if ffiutil.isSubProcessDone job.pid
        -- L'enfant est mort : plus personne n'écrit, readAllFromFD peut
        -- vider le reste du tuyau sans jamais bloquer (EOF garanti).
        job.buffer ..= ffiutil.readAllFromFD job.read_fd
        job.read_fd = nil
        @finishJob job
        return
    @poll_func = -> @pollJob!
    UIManager\scheduleIn POLL_INTERVAL, @poll_func

-- Consomme les lignes de progression complètes ; la ligne finale (OK/ERR)
-- reste dans le tampon pour finishJob.
Breviarium.consumeProgress = (job) =>
    while true
        nl = job.buffer\find "\n", 1, true
        break unless nl
        line = job.buffer\sub 1, nl - 1
        parsed = office_prefetch.parseLine line
        break unless parsed
        job.phase = parsed.phase
        job.done = parsed.done
        job.total = parsed.total
        job.buffer = job.buffer\sub nl + 1
    @updateProgressDialog!

Breviarium.finishJob = (job) =>
    @job = nil
    @poll_func = nil
    state = job.buffer\match "^([A-Z]+)\n"
    detail = state and job.buffer\sub(#state + 2) or job.buffer
    req = job.req
    if state == "OK"
        -- Même préparation du sidecar qu'à l'ouverture directe : réglages
        -- d'affichage repris du dernier office du même genre, position
        -- effacée (le document doit s'ouvrir au début).
        office_cache.prepareSidecar DocSettings, req.path, fetch.getLastOfficePath(req.with_cantus)
        fetch.setLastOfficePath req.path, req.with_cantus
        -- Génération réussie : les offices générés depuis plus de trois jours
        -- (mtime des fichiers, jamais la date liturgique du nom) sont
        -- supprimés. L'office qui vient d'être écrit, son dossier d'images et
        -- l'office texte de la même date en sont exclus
        -- (office_prefetch.keepNames) ; une erreur de suppression est
        -- seulement journalisée (fetch.purgeOldOffices), jamais fatale.
        keep = office_prefetch.keepNames req
        fetch.purgeOldOffices fetch.getOfficeDir!, os.time!, 3 * 24 * 3600, keep
        @onJobSuccess req
    else
        message = state == "ERR" and detail or _("Subprocessus sine exitu.")
        -- Journal toujours (préfixe breviarium:, donc visible dans logcat) ;
        -- l'écran ne l'affiche que si l'utilisateur attend cet office.
        logger.warn "breviarium: generatio officii defecit (#{req.path}) : #{tostring message}"
        @onJobError req, message
    @pumpJobs!

-- Après une génération réussie : enchaîne la préparation en fond (texte puis
-- cum cantu), puis sert l'utilisateur s'il attend ce fichier.
Breviarium.onJobSuccess = (req) =>
    if req.background and req.then_cantus
        cantus_req = @officeRequest req.day, req.month, req.year, true
        if cantus_req and not office_cache.isFresh cantus_req.path, cantus_req.cache_key
            cantus_req.background = true
            @enqueueJob cantus_req
    @satisfyWait req

-- Seule une génération de la même cible ET de la même clé de cache que
-- l'attente la sert : un travail d'une autre clé (réglages périmés) ne doit
-- jamais ouvrir son résultat à la place.
Breviarium.satisfyWait = (req) =>
    wait = @wait
    return unless wait and wait.path == req.path and wait.cache_key == req.cache_key
    @wait = nil
    @closeProgressDialog!
    if wait.dismissed
        @proposeOpenOffice wait
    else
        @closeReadyBox!
        ReaderUI\showReader req.path

-- Boîte « office prêt » encore affichée (voir proposeOpenOffice) : la fermer
-- avant d'en afficher une autre ou d'ouvrir un document.
Breviarium.closeReadyBox = =>
    box = @ready_box
    return unless box
    @ready_box = nil
    UIManager\close box

-- Dialogue fermé par l'utilisateur : ne pas ouvrir d'office par surprise,
-- proposer. Un ConfirmBox se ferme d'un toucher hors cadre (Postea).
Breviarium.proposeOpenOffice = (wait) =>
    ConfirmBox = require "ui/widget/confirmbox"
    box = nil
    box = ConfirmBox\new {
        text: T(_("%1 paratum est."), wait.title)
        ok_text: _("Aperi")
        cancel_text: _("Postea")
        ok_callback: ->
            @ready_box = nil if @ready_box == box
            ReaderUI\showReader wait.path
        cancel_callback: ->
            @ready_box = nil if @ready_box == box
    }
    @ready_box = box
    UIManager\show box

Breviarium.onJobError = (req, message) =>
    wait = @wait
    return unless wait and wait.path == req.path and wait.cache_key == req.cache_key
    @wait = nil
    @closeProgressDialog!
    unless wait.dismissed
        UIManager\show InfoMessage\new text: _("Officium huius diei definiri non potuit.") ..
            "\n" .. shortError message

-- L'utilisateur demande l'office : l'attente porte la clé de cache visée
-- (seule une génération de cette clé la servira), et enqueueJob rattache la
-- demande au travail en cours, l'interrompt s'il est périmé, ou la met en
-- file.
Breviarium.requestOffice = (req) =>
    @wait = { path: req.path, cache_key: req.cache_key, title: req.title, dismissed: false }
    @enqueueJob req
    @showProgressDialog!
    @pumpJobs!
    @updateProgressDialog!

Breviarium.progressText = =>
    job = @job
    return _("Officium conficitur…") unless job
    pct = office_prefetch.percent job.done, job.total
    label = _(office_prefetch.phaseLabel job.phase)
    text = T("#{label} %1 %", pct)
    text = "#{text} (#{job.done}/#{job.total})" if job.total > 0
    text

Breviarium.showProgressDialog = =>
    return if @progress_dialog
    dialog = nil
    dialog = InfoMessage\new {
        text: @progressText!
        -- Fermer le dialogue n'arrête PAS la génération : on continue à
        -- lire, l'enfant travaille, l'office sera proposé à la fin.
        dismiss_callback: ->
            @wait.dismissed = true if @wait
            @progress_dialog = nil if @progress_dialog == dialog
    }
    @progress_dialog = dialog
    UIManager\show dialog

Breviarium.updateProgressDialog = =>
    dialog = @progress_dialog
    return unless dialog
    text = @progressText!
    return if dialog.text == text
    -- Même remplacement en place que Trapper:info(fast_refresh) : ré-init du
    -- widget plutôt qu'ouverture/fermeture (pas de clignotement, position
    -- conservée).
    dialog\free!
    dialog.text = text
    dialog\init!
    UIManager\setDirty dialog, "ui"

Breviarium.closeProgressDialog = =>
    dialog = @progress_dialog
    return unless dialog
    @progress_dialog = nil
    -- Fermeture voulue par nous : le dismiss_callback de InfoMessage ne doit
    -- pas marquer l'attente comme abandonnée.
    dialog.dismiss_callback = nil
    UIManager\close dialog

-- Préparation silencieuse au démarrage : 20 s après le chargement du plugin,
-- une fois l'interface installée, si l'utilisateur n'a rien demandé et si la
-- préparation est activée. Le minuteur est annulé dès qu'un office est
-- ouvert à la main.
Breviarium.cancelPrefetch = =>
    if @prefetch_func
        UIManager\unschedule @prefetch_func
        @prefetch_func = nil

-- Minuterie quotidienne : au changement de date (minuit local) pendant que
-- KOReader tourne. UIManager:scheduleIn repose sur l'horloge monotone, qui ne
-- compte pas le temps de veille : onResume la réarme sur la date réelle après
-- chaque reprise.
Breviarium.cancelDailyPrefetch = =>
    if @daily_func
        UIManager\unschedule @daily_func
        @daily_func = nil

Breviarium.scheduleDailyPrefetch = =>
    @cancelDailyPrefetch!
    return unless fetch.getPrefetchEnabled!
    @daily_func = ->
        @daily_func = nil
        @prefetchToday!
        @scheduleDailyPrefetch!
    UIManager\scheduleIn office_prefetch.secondsUntilMidnight(os.date "*t"), @daily_func

Breviarium.schedulePrefetch = =>
    @cancelPrefetch!
    if fetch.getPrefetchEnabled!
        @prefetch_func = -> @prefetchToday!
        UIManager\scheduleIn PREFETCH_DELAY, @prefetch_func
    -- Toujours : décoche le réglage désarme aussi la minuterie quotidienne.
    @scheduleDailyPrefetch!

-- Reprise après veille : la minuterie de minuit a pu manquer le changement de
-- date (l'horloge monotone s'arrête pendant la veille) ; on la réarme sur la
-- date réelle et, si le jour a changé depuis le dernier lancement, on prépare
-- l'Office du jour. Même jour : rien, le lancement du démarrage a déjà eu lieu.
Breviarium.onResume = =>
    @scheduleDailyPrefetch!
    return unless fetch.getPrefetchEnabled!
    today = office_prefetch.dayKey os.date "*t"
    return if @prefetch_day == today
    @cancelPrefetch!
    @prefetchToday!

Breviarium.prefetchToday = =>
    @prefetch_func = nil
    @prefetch_day = office_prefetch.dayKey os.date "*t"
    return if @job or #@job_queue > 0
    return unless fetch.currentDbPath!
    today = os.date "*t"
    text_req = @officeRequest today.day, today.month, today.year, false
    return unless text_req
    if not office_cache.isFresh text_req.path, text_req.cache_key
        text_req.background = true
        text_req.then_cantus = true
        @enqueueJob text_req
        @pumpJobs!
        return
    cantus_req = @officeRequest today.day, today.month, today.year, true
    return unless cantus_req
    return if office_cache.isFresh cantus_req.path, cantus_req.cache_key
    cantus_req.background = true
    @enqueueJob cantus_req
    @pumpJobs!

-- dayOffset: 0 for today, -1/+1 for yesterday/tomorrow — plain calendar
-- arithmetic via os.time/os.date, presentation-only.
Breviarium.showOfficeForDay = (dayOffset, with_cantus) =>
    target = os.date "*t", os.time! + dayOffset * 86400
    @showOfficeForDate target.day, target.month, target.year, with_cantus

Breviarium.onShowToday = => @showOfficeForDay 0
Breviarium.onShowTodayCantus = => @showOfficeForDay 0, true
Breviarium.onShowTomorrow = => @showOfficeForDay 1

-- One day's grid-cell summary for showCalendarium: the winning office's
-- own name (officeName, same helper the header-line builders above use)
-- and liturgical degree (occurrence.decideRankName, same call
-- hourTitle makes for the real office header), plus any commemoration's
-- name -- mirrors what a rendered office's own header/commemoratio line
-- would show, just without building the actual office text. Returns nil
-- (never raises) when occurrence.today itself finds nothing for that
-- date, e.g. malformed/missing source data -- callers show a bare day
-- number in that case rather than failing the whole grid.
Breviarium.dayInfo = (latin, day, month, year) =>
    ok, result = pcall occurrence.today, latin, VERSION, day, month, year, "Laudes"
    return nil unless ok and result

    winner_name = officeName result.winnerRankText, result.winner

    dayofweek = date.dayOfWeek day, month, year
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, hora: "Laudes" }
    degree_ok, degree = pcall occurrence.decideRankName, latin, ctx, result.winner, result.rank, dayofweek, "Laudes"
    degree = (degree_ok and degree and degree != "" and degree) or nil

    commem = nil
    if result.commemoratio and result.commemoratio != "" and not result.commemorationHiddenAtVespers
        commem = officeName result.commemoratioRankText, result.commemoratio

    name: winner_name, :degree, :commem

-- Builds the actual full-screen widget from calendarium.buildRows'
-- plain-data layout: a nav bar (prev/title/next/close), a weekday
-- header, and one Button per grid cell sized to fill the rest of the
-- screen exactly (7 columns x #week_rows rows) -- no ButtonDialog/
-- ButtonTable involved, since those are sized/centered for popups, not
-- for occupying the whole screen. Cells outside the month being shown
-- are dimmed (dark-gray text) but keep their real callback, same as
-- any other day.
-- Deliberately avoids `ui/widget/button` -- kochess.koplugin's own
-- button.lua (installed if that plugin is enabled) does
-- `require("ui/widget/button")` and then monkey-patches `Button:init`
-- on that SAME shared class table (package.loaded caches modules by
-- name, so every plugin's `require "ui/widget/button"` returns the
-- identical table). That patched `init` assumes kochess-only fields
-- and breaks generic Button instances built elsewhere (confirmed live:
-- "width must be strictly positive" crash from textwidget.lua, coming
-- through kochess.koplugin/button.lua's own `init`, when this
-- calendarium built plain Button\new cells). Building tappable cells
-- from InputContainer/FrameContainer/TextWidget directly sidesteps the
-- shared, plugin-polluted Button class entirely.
buildCalendariumWidget = (layout, on_close) ->
    InputContainer = require "ui/widget/container/inputcontainer"
    FrameContainer = require "ui/widget/container/framecontainer"
    CenterContainer = require "ui/widget/container/centercontainer"
    VerticalGroup = require "ui/widget/verticalgroup"
    HorizontalGroup = require "ui/widget/horizontalgroup"
    TextBoxWidget = require "ui/widget/textboxwidget"
    Font = require "ui/font"
    Geom = require "ui/geometry"
    GestureRange = require "ui/gesturerange"
    Blitbuffer = require "ffi/blitbuffer"
    Size = require "ui/size"
    Device = require "device"
    Screen = Device.screen

    screen_w = Screen\getWidth!
    screen_h = Screen\getHeight!
    n_cols = layout.n_cols or 7
    n_rows = layout.week_columns and 7 or #layout.week_rows

    nav_h = math.floor screen_h * 0.08
    grid_h = nil
    header_h = nil
    if layout.week_columns
        grid_h = screen_h - nav_h
        header_h = 0
    else
        header_h = math.floor screen_h * 0.05
        grid_h = screen_h - nav_h - header_h
    cell_w = math.floor screen_w / n_cols
    cell_h = math.floor grid_h / n_rows

    -- w/h must stay strictly positive (TextWidget/FrameContainer sizing
    -- asserts on this) -- guards against a pathological screen/grid size.
    makeCell = (text, w, h, callback, opts) ->
        opts = opts or {}
        w = math.max w, 1
        h = math.max h, 1
        label = TextBoxWidget\new {
            text: text or ""
            face: Font\getFace "cfont", opts.font_size or 16
            bold: opts.bold
            fgcolor: opts.fgcolor or Blitbuffer.COLOR_BLACK
            width: math.max w - 2 * Size.padding.small, 1
            alignment: "center"
        }
        inner = CenterContainer\new { dimen: Geom\new(w: w, h: h), label }
        framed = FrameContainer\new {
            width: w, height: h
            background: Blitbuffer.COLOR_WHITE
            bordersize: opts.bordersize or 0
            padding: Size.padding.small
            margin: 0
            inner
        }
        cell = InputContainer\new { dimen: Geom\new(w: w, h: h), framed }
        if callback
            cell.ges_events = { Tap: { GestureRange\new ges: "tap", range: cell.dimen } }
            cell.onTap = -> callback!; true
        cell

    navButton = (spec, width, font_size) -> makeCell spec.text, width, nav_h, spec.callback, font_size: font_size

    close_w = math.floor screen_w * 0.12
    arrow_w = math.floor screen_w * 0.10
    title_w = screen_w - 2 * arrow_w - close_w
    nav_row = HorizontalGroup\new {
        navButton layout.nav.prev, arrow_w, 20
        navButton layout.nav.title, title_w, 20
        navButton layout.nav.next, arrow_w, 20
        makeCell "✕", close_w, nav_h, on_close, font_size: 20
    }

    weekday_group = nil
    unless layout.week_columns
        weekday_group = HorizontalGroup\new {}
        for wd in *layout.weekday_row
            table.insert weekday_group, makeCell wd.text, cell_w, header_h, nil, font_size: 10

    -- Day cells get their own three-zone layout instead of makeCell's
    -- single centered line: a `top` line (day + name), a line RESERVED
    -- for the degree/class (always present, even blank, so every
    -- cell's zones stay vertically aligned across the whole grid), and
    -- the remaining space for `commem` -- each zone is a fixed-height
    -- TextBoxWidget with `height_overflow_show_ellipsis` so any text
    -- too long for its zone is truncated with "…" rather than
    -- overflowing into a neighbouring cell.
    -- In-month vs filler-day distinction is by color (black vs
    -- dark-gray) only. Past days (up to yesterday) are dimmed; today
    -- and future days stay black.
    day_font = 12
    today = os.date "*t"
    today_ydays = date.dateToYdays today.day, today.month, today.year
    day_fgcolor = (cell) ->
        cell_ydays = date.dateToYdays cell.day, cell.month, cell.year
        (cell_ydays < today_ydays and Blitbuffer.COLOR_DARK_GRAY) or Blitbuffer.COLOR_BLACK
    zone_h = math.max (math.floor cell_h * 0.3), 1
    commem_h = math.max (cell_h - 2 * zone_h), 1
    zone_w = math.max (cell_w - 2 * Size.padding.small), 1

    dayButton = (cell) ->
        fg = day_fgcolor cell
        top = TextBoxWidget\new {
            text: cell.top or ""
            face: Font\getFace "cfont", 14
            bold: true
            fgcolor: fg
            width: zone_w, height: zone_h * 1.5
            alignment: "center"
        }
        degree = TextBoxWidget\new {
            text: cell.degree or ""
            face: Font\getFace "cfont", day_font
            fgcolor: fg
            width: zone_w, height: zone_h * .5
            height_overflow_show_ellipsis: true
            alignment: "center"
        }
        commem = TextBoxWidget\new {
            text: cell.commem or ""
            face: Font\getFace "cfont", day_font
            fgcolor: Blitbuffer.COLOR_GRAY_6
            width: zone_w, height: commem_h
            height_overflow_show_ellipsis: true
            alignment: "center"
        }
        inner = VerticalGroup\new { top, degree, commem }
        framed = FrameContainer\new {
            width: cell_w, height: cell_h
            background: Blitbuffer.COLOR_WHITE
            bordersize: Size.border.thin
            padding: Size.padding.small
            margin: 0
            inner
        }
        widget = InputContainer\new { dimen: Geom\new(w: cell_w, h: cell_h), framed }
        if cell.callback
            widget.ges_events = { Tap: { GestureRange\new ges: "tap", range: widget.dimen } }
            widget.onTap = -> cell.callback!; true
        -- Appui long : même geste que KOReader utilise pour les listes
        -- (ges_events.Hold -> onHold). Seules les cellules pour lesquelles
        -- showCalendarium a fourni une hold_callback (gabc disponible)
        -- obtiennent ce geste : sans gabc, l'appui long ne fait rien,
        -- exactement comme avant, et l'appui court reste inchangé.
        if cell.hold_callback
            widget.ges_events or= {}
            widget.ges_events.Hold = { GestureRange\new ges: "hold", range: widget.dimen }
            widget.onHold = -> cell.hold_callback!; true
        widget

    week_groups = {}
    if layout.week_columns
        col1_cells = {}
        for cell in *layout.week_columns[1]
            table.insert col1_cells, dayButton(cell)
        col1 = VerticalGroup\new col1_cells

        col2_cells = {}
        for cell in *layout.week_columns[2]
            table.insert col2_cells, dayButton(cell)
        col2 = VerticalGroup\new col2_cells

        table.insert week_groups, HorizontalGroup\new {col1, col2}
    else
        for week in *layout.week_rows
            week_cells = {}
            for cell in *week
                table.insert week_cells, dayButton(cell)
            table.insert week_groups, HorizontalGroup\new week_cells

    grid = VerticalGroup\new {}
    for wg in *week_groups
        table.insert grid, wg

    content_items = {nav_row}
    table.insert content_items, weekday_group if weekday_group
    table.insert content_items, grid
    content = VerticalGroup\new content_items

    frame = FrameContainer\new {
        width: screen_w, height: screen_h
        background: Blitbuffer.COLOR_WHITE
        bordersize: 0, padding: 0, margin: 0
        content
    }

    widget = InputContainer\new {
        covers_fullscreen: true
        dimen: Geom\new x: 0, y: 0, w: screen_w, h: screen_h
        frame
    }
    widget.onClose = -> on_close!
    if Device\hasKeys!
        widget.key_events or= {}
        widget.key_events.Close = { { Device.input.group.Back } }
    if Device\isTouchDevice!
        widget.ges_events or= {}
    widget

-- Replaces the old "Elige diem" DateTimeWidget picker: a full-screen
-- bi-weekly grid (two columns, each a vertical week starting Sunday;
-- calendarium.moon builds the plain-data layout for a 14-day window,
-- this function owns the SQLite/occurrence lookups and the actual
-- widget lifecycle). Measured cost (scratchpad probe, real cached
-- SQLite, 30 real days): ~2ms/day for one hora's occurrence.today call,
-- i.e. ~28ms for a full 14-day window -- fast enough to recompute
-- synchronously on open and on every prev/next navigation, no caching
-- needed.
--
-- Navigation re-opens a fresh widget per 2-week window rather than
-- mutating the existing one in place -- closes the current one first
-- so stale ones don't pile up.
Breviarium.showCalendarium = (start_year, start_month, start_day) =>
    db_path = fetch.currentDbPath!
    unless db_path
        UIManager\show InfoMessage\new text: _("Nondum ulla data breviarii — primum deprome.")
        return

    data = sqlite.sqlite db_path
    latin = store.sub data, "web/www/horas/Latin"
    tabulae = store.sub data, "web/www/Tabulae"
    directorium.setStore tabulae, latin

    cells = calendarium.buildBiweeklyGrid start_day, start_month, start_year, start_month, start_year
    day_infos = {}
    for i, cell in ipairs cells
        ok, info = pcall @\dayInfo, latin, cell.day, cell.month, cell.year
        day_infos[i] = ok and info or nil

    data\close!

    local widget
    on_pick = (day, pmonth, pyear) ->
        UIManager\close widget
        @showOfficeForDate day, pmonth, pyear
    -- Appui long sur un jour : l'Office cum cantu de CE jour, par le même
    -- chemin que le menu « Officium cum cantu… » (showOfficeForDate avec
    -- with_cantus=true). La détection est la même que celle du menu :
    -- sans gabc, on_hold reste nil, donc aucune cellule n'a de geste Hold
    -- et l'appui long garde son comportement actuel (rien).
    on_hold = nil
    if cantus_support.available!
        on_hold = (day, pmonth, pyear) ->
            UIManager\close widget
            @showOfficeForDate day, pmonth, pyear, true
    on_prev = ->
        UIManager\close widget
        prev = calendarium.prevBiweekly start_day, start_month, start_year
        @showCalendarium prev.year, prev.month, prev.day
    on_next = ->
        UIManager\close widget
        nxt = calendarium.nextBiweekly start_day, start_month, start_year
        @showCalendarium nxt.year, nxt.month, nxt.day
    on_close = ->
        UIManager\close widget

    layout = calendarium.buildRows start_year, start_month, cells, day_infos, on_pick, on_prev, on_next, 2, on_hold
    widget = buildCalendariumWidget layout, on_close
    UIManager\show widget

Breviarium.onShowCalendarium = =>
    today = os.date "*t"
    dow = date.dayOfWeek today.day, today.month, today.year
    start_day = today.day - dow
    start_month = today.month
    start_year = today.year
    if start_day <= 0
        start_month = today.month - 1
        if start_month < 1
            start_month = 12
            start_year = today.year - 1
        start_day = calendarium.daysInMonth(start_month, start_year) + start_day
    @showCalendarium start_year, start_month, start_day

Breviarium.updateMenuText = =>
    status = fetch.status!
    return _("Depromere data…") unless status
    days = math.floor (os.time! - status.fetched_at) / (24 * 60 * 60)
    if days < 1
        _("Renovare data (hodie parata)")
    elseif days == 1
        _("Renovare data (heri parata)")
    else
        T _("Renovare data (parata ante %1 dies)"), days

Breviarium.onUpdateData = (touchmenu_instance) =>
    NetworkMgr\runWhenOnline -> Trapper\wrap ->
        ok, err = fetch.update (msg) -> Trapper\info msg
        Trapper\clear!
        touchmenu_instance\updateItems! if touchmenu_instance
        if ok
            UIManager\show InfoMessage\new text: _("Data breviarii renovata sunt.")
        else
            UIManager\show InfoMessage\new text: err or _("Renovatio defecit.")

-- Lets the user override which divinum-officium repo/branch zip
-- fetch.update downloads from (e.g. a personal fork) -- persisted via
-- fetch.setZipUrl, read back by fetch.getZipUrl. An empty input reverts
-- to the official repo's master branch (fetch.ZIP_URL).
Breviarium.onEditRepoUrl = =>
    -- Required lazily, not at module top-level: InputDialog's own
    -- require chain (ButtonTable -> Button -> Font -> FontList ->
    -- Device:isKindle()) needs a fully-initialized Device, which
    -- standalone harnesses like gencorpus.lua's don't set up -- breaking
    -- them at module load time even though they never touch this menu
    -- entry. InfoMessage above doesn't hit that chain, so it's safe to
    -- keep at top-level -- ui/widget/button (showCalendarium's own
    -- widget pulls it in via buildCalendariumWidget) has the exact same
    -- chain and is required lazily there for the same reason.
    InputDialog = require "ui/widget/inputdialog"
    -- Forward-declared: the buttons table below builds closures that
    -- reference `dialog` before this assignment statement completes --
    -- without `local` here first, MoonScript wouldn't yet have a local
    -- `dialog` in scope for those closures to capture, and they'd
    -- silently resolve to the (nil) global instead (confirmed live:
    -- "attempt to index global 'dialog' (a nil value)" on Save/Cancel).
    local dialog
    dialog = InputDialog\new
        title: _("Fons datorum divinum-officium")
        description: _("URL .zip repositorii/rami — vacuum ut ad principale (master) fontis officialis redeas.")
        input: fetch.getZipUrl!
        buttons: { {
            {
                text: _("Omitte")
                id: "close"
                callback: -> UIManager\close dialog
            }
            {
                text: _("Serva")
                is_enter_default: true
                callback: ->
                    url = dialog\getInputText!
                    UIManager\close dialog
                    fetch.setZipUrl url
                    UIManager\show InfoMessage\new text: _("Fons mutatus est. Data novo fonte renovanda sunt.")
            }
        } }
    UIManager\show dialog
    dialog\onShowKeyboard!

Breviarium
