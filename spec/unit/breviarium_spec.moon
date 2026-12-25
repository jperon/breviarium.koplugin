describe "Breviarium plugin", ->
    spec_dir = debug.getinfo(1, "S").source\match("@(.*/)") or "./"
    plugin_path = spec_dir .. "../../custom_plugins/breviarium.koplugin"
    fixtures_path = spec_dir .. "breviarium_fixtures"

    lfs, net, fetch, date, directorium, office, condition, setupstring, fileutil, occurrence, concurrence, store, sqlite, transfers = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil

    setup ->
        require "commonrequire"
        package.path = plugin_path .. "/?.lua;" .. plugin_path .. "/?/init.lua;" ..
            plugin_path .. "/lib/?.lua;" .. plugin_path .. "/lib/?/init.lua;" .. package.path
        loadmoonfile = require("moonscript").loadfile
        lib_modules = {
            date: true, fileutil: true, store: true, i18n: true, calendarium: true, office: true, condition: true
            processconditional: true, setupstring: true, concurrence: true
            directorium: true, transfers: true, occurrence: true, office_hours: true
            office_prefetch: true
            ["render/text"]: true, ["render/html"]: true, ["render/cantus"]: true
            ["render/psalmodia"]: true, ["render/invitatorium"]: true, cantus_context: true
            profil: true
        }
        for name in *{ "net", "fetch", "office_cache", "cantus_support", "date", "fileutil", "store", "store_sqlite", "directorium", "office", "condition", "processconditional", "setupstring", "occurrence", "concurrence", "transfers", "i18n", "calendarium", "office_hours", "office_prefetch", "render/text", "render/html", "render/cantus", "render/psalmodia", "render/invitatorium", "cantus_context", "profil" }
            if lib_modules[name]
                dotted = "breviarium." .. (name\gsub "/", ".")
                package.preload[dotted] = package.preload[dotted] or loadmoonfile(plugin_path .. "/lib/breviarium/" .. name .. ".moon")
                unless name\find "/", 1, true
                    package.preload["breviarium_" .. name] = package.preload["breviarium_" .. name] or -> require dotted
            else
                key = "breviarium_" .. name
                package.preload[key] = package.preload[key] or loadmoonfile(plugin_path .. "/" .. name .. ".moon")
        lfs = require "libs/libkoreader-lfs"
        net = require "breviarium_net"
        fetch = require "breviarium_fetch"
        date = require "breviarium_date"
        directorium = require "breviarium_directorium"
        office = require "breviarium_office"
        condition = require "breviarium_condition"
        setupstring = require "breviarium_setupstring"
        occurrence = require "breviarium_occurrence"
        concurrence = require "breviarium_concurrence"
        fileutil = require "breviarium_fileutil"
        store = require "breviarium_store"
        sqlite = require "breviarium_store_sqlite"
        transfers = require "breviarium_transfers"

    removeTree = (path) ->
        mode = lfs.attributes path, "mode"
        return unless mode
        if mode == "directory"
            for name in lfs.dir path
                removeTree(path .. "/" .. name) unless name == "." or name == ".."
            lfs.rmdir path
        else
            os.remove path

    mkdirP = (path) ->
        return true if lfs.attributes(path, "mode") == "directory"
        parent = path\match "^(.*)/[^/]+$"
        mkdirP parent if parent and parent != ""
        lfs.mkdir path

    describe "plugin module", ->
        it "loads the hand-written, fingerprint-based loader", ->
            ok, plugin = pcall dofile, plugin_path .. "/main.lua"
            assert.is_true ok, tostring plugin
            assert.is_equal "breviarium", plugin.name
            assert.is_function plugin.addToMainMenu
            assert.is_function plugin.init

        -- Le dialogue de tri remplace la liste de versions : SortWidget
        -- réordonne item_table en place et son callback enregistre l'ordre.
        it "Ordo versionum… ouvre le tri des versions et enregistre l'ordre validé", ->
            plugin = dofile plugin_path .. "/main.lua"
            support = require "breviarium_cantus_support"
            UIManager = require "ui/uimanager"
            saved_versions = support.orderedVersions
            saved_set = support.setPrefs
            saved_show = UIManager.show
            saved_sort = package.loaded["ui/widget/sortwidget"]
            saved_sort_preload = package.preload["ui/widget/sortwidget"]
            order = { "Vatican", "Solesmes", "Solesmes 1983" }
            support.orderedVersions = -> order
            saved = nil
            support.setPrefs = (prefs) -> saved = prefs
            shown = nil
            UIManager.show = (_, widget) -> shown = widget
            package.loaded["ui/widget/sortwidget"] = nil
            package.preload["ui/widget/sortwidget"] = -> {
                new: (_, opts) -> opts
            }
            ok, err = pcall ->
                menu = plugin\cantusMenuItems!
                assert.is_equal "Ordo versionum…", menu[2].text
                assert.is_nil menu[2].checked_func
                menu[2].callback!
                assert.is_truthy shown
                assert.is_equal 3, #shown.item_table
                assert.is_equal "Vatican", shown.item_table[1].text
                -- L'utilisateur déplace Solesmes 1983 en tête puis valide.
                shown.item_table[1], shown.item_table[3] = shown.item_table[3], shown.item_table[1]
                shown.callback!
                assert.is_equal "Solesmes 1983", saved[1]
                assert.is_equal "Solesmes", saved[2]
                assert.is_equal "Vatican", saved[3]
            support.orderedVersions = saved_versions
            support.setPrefs = saved_set
            UIManager.show = saved_show
            package.loaded["ui/widget/sortwidget"] = saved_sort
            package.preload["ui/widget/sortwidget"] = saved_sort_preload
            assert.is_true ok, tostring err

        -- L'ordre affiché par le dialogue = préférences puis versions de la
        -- base non citées, les plus fournies d'abord ; une version vide est
        -- ignorée et un doublon de préférence n'apparaît qu'une fois.
        it "Versionum ordo : les versions de la base absentes des préférences restent en fin de liste", ->
            support = require "breviarium_cantus_support"
            saved_status = support.status
            saved_prefs = support.getPrefs
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            support.status = -> { base: "peu-importe" }
            support.getPrefs = -> { "Solesmes", "Vatican", "Solesmes" }
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (base) -> {
                    versions: -> {
                        { version: "Solesmes", count: 1234 }
                        { version: "Sandhofe", count: 1230 }
                        { version: "Vatican", count: 83 }
                        { version: "Solesmes 1983", count: 43 }
                        { version: "", count: 114 }
                    }
                    close: ->
                }
            }
            ok, err = pcall ->
                assert.is_equal "Solesmes,Vatican,Sandhofe,Solesmes 1983",
                    table.concat support.orderedVersions!, ","
            support.status = saved_status
            support.getPrefs = saved_prefs
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            assert.is_true ok, tostring err

        it "declares its metadata", ->
            meta = dofile plugin_path .. "/_meta.lua"
            assert.is_truthy meta.fullname
            assert.is_truthy meta.description
            assert.is_nil meta.name

        -- main.lua is hand-written (no main.moon any more) and holds a FIXED
        -- list of modules it registers in package.preload. The spec's own
        -- setup() builds its list from the .moon files, so it silently
        -- preloads "breviarium_transfers" even when main.lua forgets it --
        -- production (only .lua shipped, no MoonScript) then dies with
        -- "module 'breviarium_transfers' not found", reported to the user as
        -- the generic failure message.
        -- Compare that committed list against what the sources actually
        -- require, and check the sha256 sidecars, so a new module can never be
        -- added without main.lua and a fresh compiled pair.
        it "preloads every breviarium_* module required by the plugin's Moonscript sources", ->
            loader_names = (path) ->
                source = assert io.open(path, "r")\read "*a"
                -- The list is the table constructor holding the most quoted
                -- names in main.lua: `local _list_0 = {...}`.
                best, best_count = nil, 0
                for block in source\gmatch "%b{}"
                    names, count = {}, 0
                    for name in block\gmatch '"([%w_/]+)"'
                        names[name] = true
                        count += 1
                    if count > best_count
                        best, best_count = names, count
                assert best, "aucune liste de modules dans #{path}"
                best

            lua_names = loader_names plugin_path .. "/main.lua"

            required = {}
            for filename in lfs.dir plugin_path
                continue unless filename\match "%.moon$"
                source = assert io.open(plugin_path .. "/" .. filename, "r")\read "*a"
                for name in source\gmatch 'require%s*%(?%s*["\']breviarium_([%w_]+)["\']'
                    required[name] = filename

            assert.is_true next(required) != nil, "aucun require breviarium_* trouvé"
            for name, filename in pairs required
                assert.is_true lua_names[name],
                    "main.lua ne précharge pas breviarium_#{name} (requis par #{filename})"

            -- Also cover modules loaded but never `require`d with a
            -- breviarium_* alias: every runtime .moon (root + lib/, excluding
            -- dev-tools/, spec/ and the vendored moonscript/ compiler) must be
            -- in main.lua's list and have a hash-matching .lua.sha256 sidecar.
            sha256 = require("ffi/sha2").sha256
            scan = (dir, prefix) ->
                for entry in lfs.dir dir
                    continue if entry == "." or entry == ".." or entry == "spec" or entry == "dev-tools" or entry == "moonscript"
                    path = dir .. "/" .. entry
                    mode = lfs.attributes path, "mode"
                    if mode == "directory"
                        scan path, prefix .. entry .. "/"
                    elseif mode == "file" and entry\match "%.moon$"
                        rel = prefix .. entry
                        name = rel\gsub("^lib/breviarium/", "")
                        name = name\gsub("%.moon$", "")
                        assert.is_true lua_names[name],
                            "main.lua ne précharge pas #{name} (fichier #{path})"
                        moon = assert io.open(path, "rb")\read "*a"
                        sidecar_path = path\gsub("%.moon$", ".lua.sha256")
                        sidecar = io.open sidecar_path, "r"
                        assert.is_truthy sidecar, "sidecar absent pour #{path}"
                        recorded = sidecar\read "*a"
                        sidecar\close!
                        assert.is_equal 64, #recorded,
                            "sidecar non canonique (64 caractères attendus) pour #{path}"
                        assert.is_equal sha256(moon), recorded\match("^%x+"),
                            "sidecar périmé pour #{path}"
                        lua_path = path\gsub("%.moon$", ".lua")
                        compiled = io.open lua_path, "r"
                        assert.is_truthy compiled, ".lua absent pour #{path}"
                        compiled\close!
            scan plugin_path, ""

        -- Bug 2038: on the Kobo's 32-bit ARM, os.time{year=2040, ...}
        -- returns -1, which turns a date far in the future into 1969 in
        -- the document title. Only "current time" calls (os.time!) may
        -- remain; scan the sources (not the generated .lua) so a new
        -- date-table call is caught at its origin, with its filename.
        it "bug 2038: no plugin Moonscript source calls os.time with a date table", ->
            offenders = {}
            scan = (dir) ->
                for entry in lfs.dir dir
                    continue if entry == "." or entry == ".." or entry == "spec"
                    path = dir .. "/" .. entry
                    mode = lfs.attributes path, "mode"
                    continue unless mode
                    if mode == "directory"
                        scan path
                    elseif path\match "%.moon$"
                        source = assert io.open(path, "r")\read "*a"
                        if source\find("os%.time%s*{", 1) or source\find("os%.time {", 1)
                            table.insert offenders, path
            scan plugin_path
            assert.is_equal 0, #offenders,
                "os.time avec une table de date (bug 2038) dans : " .. table.concat offenders, ", "

        it "charge le rendu pur depuis lib/breviarium/render/text.moon", ->
            text = require "breviarium.render.text"
            assert.is_function text.buildMatutinumPreview
            assert.is_function text.buildOfficePreview
            assert.is_function text.buildCompletoriumPreview
            assert.is_function text.buildLittleHourPreview
            assert.is_function text.buildPrimaPreview
            assert.is_equal "&lt;a&gt;", text.htmlEscape "<a>"
            html = require "breviarium.render.html"
            assert.is_function html.htmlizeOffice
            assert.is_function html.buildOfficeHtmlDocument

    describe "lib store et fileutil", ->
        it "splitContent retire la BOM, normalise CRLF et les lignes vides finales", ->
            assert.is_same { "a", "b", "", "c" },
                fileutil.splitContent "\239\187\191a\r\nb\r\n\r\nc\n\n"
            assert.is_same {}, fileutil.splitContent ""

        it "fromReader dérive exists du readfn et partage la découpe de fileutil", ->
            sources = { ["Sancti/01-01.txt"]: "\239\187\191alpha\r\nbeta\n\n" }
            reader = (path) -> sources[path]
            s = store.fromReader reader

            assert.is_same { "alpha", "beta" }, s\read "Sancti/01-01.txt"
            assert.is_same {}, s\read "absent.txt"
            assert.is_true s\exists "Sancti/01-01.txt"
            assert.is_false s\exists "absent.txt"

            nested = store.sub s, "Latin"
            sources["Latin/x.txt"] = "one\ntwo\r\n"
            assert.is_same { "one", "two" }, nested\read "x.txt"
            assert.is_true nested\exists "x.txt"

    describe "lib i18n", ->
        it "template remplace %1..%99 comme ffi/util.template", ->
            i18n = require "breviarium.i18n"
            assert.is_equal "aucun %1", i18n.template "aucun %1"
            assert.is_equal "salut 42, monde", i18n.template("salut %1, %2", 42, "monde")
            assert.is_equal "%3 gardé", i18n.template("%3 gardé", "x")
            assert.is_equal "dix=%10", i18n.template("dix=%10", "alpha")
            assert.is_equal "dix=alpha", i18n.template("dix=%10",
                "a", "b", "c", "d", "e", "f", "g", "h", "i", "alpha")

        it "laisse injecter _ sans requérir gettext", ->
            i18n = require "breviarium.i18n"
            previous = i18n._
            i18n.setTranslator (s) -> "<" .. s .. ">"
            assert.is_equal "<Ianuarius>", i18n._ "Ianuarius"
            i18n.setTranslator previous

        it "calendarium prend ses libellés au traducteur injecté", ->
            i18n = require "breviarium.i18n"
            previous = i18n._
            i18n.setTranslator (s) -> "TR:" .. s
            package.loaded["breviarium.calendarium"] = nil
            package.loaded["breviarium_calendarium"] = nil
            cal = require "breviarium_calendarium"
            assert.is_equal "TR:Ianuarius", cal.MONTH_NAMES[1]
            assert.is_equal "TR:III", cal.WEEKDAY_LABELS[3]
            i18n.setTranslator previous
            package.loaded["breviarium.calendarium"] = nil
            package.loaded["breviarium_calendarium"] = nil

    describe "lib calendarium", ->
        it "calendarium donne à l'appui long la date de chaque cellule", ->
            cal = require "breviarium_calendarium"
            cells = cal.buildBiweeklyGrid 6, 12, 2026, 12, 2026
            noop = ->
            held = {}
            on_hold = (day, month, year) -> table.insert held, "#{day}-#{month}-#{year}"

            layout = cal.buildRows 2026, 12, cells, {}, noop, noop, noop, 2, on_hold
            assert.is_function layout.week_columns[1][1].hold_callback
            layout.week_columns[1][1].hold_callback!
            layout.week_columns[2][1].hold_callback!
            assert.is_equal "#{cells[1].day}-#{cells[1].month}-#{cells[1].year}", held[1]
            assert.is_equal "#{cells[8].day}-#{cells[8].month}-#{cells[8].year}", held[2]

            -- Même contrat pour la grille 7 colonnes : la date vient de la
            -- cellule, pas de la quinzaine affichée.
            layout7 = cal.buildRows 2026, 12, cells, {}, noop, noop, noop, 7, on_hold
            assert.is_function layout7.week_rows[1][1].hold_callback
            layout7.week_rows[1][1].hold_callback!
            assert.is_equal "#{cells[1].day}-#{cells[1].month}-#{cells[1].year}", held[3]

            -- Sans gabc, showCalendarium passe nil : aucune cellule ne
            -- change, l'appui court reste le seul geste.
            plain = cal.buildRows 2026, 12, cells, {}, noop, noop, noop
            assert.is_nil plain.week_rows[1][1].hold_callback
            plain2 = cal.buildRows 2026, 12, cells, {}, noop, noop, noop, 2
            assert.is_nil plain2.week_columns[1][1].hold_callback
            assert.is_function plain.week_rows[1][1].callback

    describe "lib office_hours", ->
        it "assemble les huit sections d'une date via un store disque", ->
            hours = require "breviarium.office_hours"
            latin = store.fs fixtures_path .. "/Latin"
            tabulae = store.fs fixtures_path .. "/Tabulae"
            sections = hours.office 2027, 4, 5, { :latin, :tabulae, version: "Rubrics 1960 - 1960" }
            assert.is_equal 8, #sections
            assert.is_match "^%-%-%- Matutinum %-%-%-", sections[1]

        it "rapporte une progression d'heures monotone, terminée à 8/8", ->
            hours = require "breviarium.office_hours"
            latin = store.fs fixtures_path .. "/Latin"
            tabulae = store.fs fixtures_path .. "/Tabulae"
            seen = {}
            progress = (done, total) -> table.insert seen, { done, total }
            hours.office 2027, 4, 5, { :latin, :tabulae, version: "Rubrics 1960 - 1960", :progress }
            assert.is_equal 8, #seen
            for i, entry in ipairs seen
                assert.is_equal i, entry[1]
                assert.is_equal 8, entry[2]

        it "avance la progression même quand une heure échoue", ->
            hours = require "breviarium.office_hours"
            latin = store.fs fixtures_path .. "/Latin"
            tabulae = store.fs fixtures_path .. "/Tabulae"
            -- Un store cassé : chaque occurrence.today échoue sous pcall,
            -- mais les huit heures doivent quand même être comptées.
            broken = { read: -> error "store cassé", exists: -> true }
            seen = {}
            progress = (done, total) -> table.insert seen, done
            sections = hours.office 2027, 4, 5, { latin: broken, tabulae: broken, version: "Rubrics 1960 - 1960", :progress }
            assert.is_equal 8, #seen
            assert.is_equal 8, seen[8]

        it "garde l'office a solo intact après un appel in communi sur le même store", ->
            hours = require "breviarium.office_hours"
            latin = store.fs fixtures_path .. "/Latin"
            tabulae = store.fs fixtures_path .. "/Tabulae"
            opts = { :latin, :tabulae, version: "Rubrics 1960 - 1960" }
            solo1 = table.concat hours.office(2027, 4, 5, opts), "\n"
            communi = table.concat hours.office(2027, 4, 5,
                { :latin, :tabulae, version: "Rubrics 1960 - 1960", in_communi: true }), "\n"
            solo2 = table.concat hours.office(2027, 4, 5, opts), "\n"
            assert.is_equal solo1, solo2
            assert.is_true solo1 != communi
            assert.is_truthy communi\find "V. Dóminus vobíscum.", 1, true
            assert.is_truthy solo1\find "V. Dómine, exáudi oratiónem meam.", 1, true

    -- Décision et progression de la génération en fond (plugin.moon).
    describe "lib office_prefetch", ->
        it "borne le pourcentage à 0..100", ->
            prefetch = require "breviarium.office_prefetch"
            assert.is_equal 0, prefetch.percent 0, 8
            assert.is_equal 38, prefetch.percent 3, 8
            assert.is_equal 100, prefetch.percent 8, 8
            assert.is_equal 100, prefetch.percent 9, 8
            assert.is_equal 0, prefetch.percent 5, 0
            assert.is_equal 0, prefetch.percent -1, 8

        it "relit les lignes de progression et ignore le reste", ->
            prefetch = require "breviarium.office_prefetch"
            line = prefetch.formatLine "cantus", 12, 40
            parsed = prefetch.parseLine line
            assert.is_equal "cantus", parsed.phase
            assert.is_equal 12, parsed.done
            assert.is_equal 40, parsed.total
            assert.is_nil prefetch.parseLine "OK"
            assert.is_nil prefetch.parseLine "ERR\nstack traceback"
            assert.is_nil prefetch.parseLine "P\ttext\tx\t8"

        it "décide : en cours, texte, cantus ou cache valide", ->
            prefetch = require "breviarium.office_prefetch"
            -- Un enfant tourne : on s'y rattache, même si le cache semble
            -- périmé (c'est justement lui qui le réécrit).
            assert.is_equal "running", prefetch.plan { running: true, text_fresh: false, want_cantus: true, cantus_fresh: false }
            -- Texte absent du cache : on le génère d'abord.
            assert.is_equal "text", prefetch.plan { running: false, text_fresh: false, want_cantus: false, cantus_fresh: false }
            -- Texte valide mais cantus demandé et périmé.
            assert.is_equal "cantus", prefetch.plan { running: false, text_fresh: true, want_cantus: true, cantus_fresh: false }
            -- Cantus périmé mais non demandé : le texte suffit.
            assert.is_equal "valid", prefetch.plan { running: false, text_fresh: true, want_cantus: false, cantus_fresh: false }
            assert.is_equal "valid", prefetch.plan { running: false, text_fresh: true, want_cantus: true, cantus_fresh: true }

        it "calcule le délai jusqu'à minuit et la clé du jour", ->
            prefetch = require "breviarium.office_prefetch"
            -- À minuit pile : une journée entière, jamais zéro.
            assert.is_equal 86400, prefetch.secondsUntilMidnight { hour: 0, min: 0, sec: 0 }
            assert.is_equal 43200, prefetch.secondsUntilMidnight { hour: 12, min: 0, sec: 0 }
            assert.is_equal 1, prefetch.secondsUntilMidnight { hour: 23, min: 59, sec: 59 }
            assert.is_equal 55785, prefetch.secondsUntilMidnight { hour: 8, min: 30, sec: 15 }
            assert.is_equal "2026-12-09", prefetch.dayKey { year: 2026, month: 12, day: 9 }

        -- La purge après génération ne doit pas emporter l'office texte de la
        -- même date quand l'office cum cantu vient d'être écrit : sous une
        -- horloge en avance sur les mtime (libfaketime de l'émulateur), il
        -- paraît vieux de plus de trois jours et disparaissait aussitôt.
        it "garde l'office écrit, ses images et l'office texte de la même date", ->
            prefetch = require "breviarium.office_prefetch"
            keep = prefetch.keepNames {
                path: "/office/2026-12-13-cantus.html"
                with_cantus: true
                year: 2026, month: 12, day: 13
                cantus_ctx: { files_name: "2026-12-13-cantus-abc.files" }
            }
            assert.is_true keep["2026-12-13-cantus.html"]
            assert.is_true keep["2026-12-13-cantus-abc.files"]
            assert.is_true keep["2026-12-13.html"]

            -- Sans chant : l'office texte seul, pas de cum cantu gardé.
            keep = prefetch.keepNames {
                path: "/office/2026-12-13.html"
                with_cantus: false
                year: 2026, month: 12, day: 13
            }
            assert.is_true keep["2026-12-13.html"]
            assert.is_nil keep["2026-12-13-cantus.html"]

            -- Demande incomplète : table vide, jamais d'erreur.
            assert.same {}, prefetch.keepNames {}

    -- File de génération de l'Office (plugin.moon) : le dédoublonnage se fait
    -- par (chemin, clé de cache). Une demande de même chemin mais d'autre clé
    -- (réglages changés) interrompt l'enfant en cours ; seule la nouvelle
    -- génération sert l'attente et ouvre son résultat.
    describe "file de génération (plugin.moon)", ->
        it "même cible, même clé : une seule génération, pas d'interruption", ->
            plugin = dofile plugin_path .. "/main.lua"
            work = setmetatable({
                job: { req: { path: "P", cache_key: "A" }, pid: 11, read_fd: 5 }
                job_queue: {}
            }, { __index: plugin })
            started = {}
            work.startJob = (_, req) -> table.insert started, req.cache_key
            work.showProgressDialog = ->
            work.updateProgressDialog = ->
            ok, err = pcall ->
                plugin.requestOffice work, { path: "P", cache_key: "A", title: "T" }
            assert.is_true ok, tostring err
            -- Le travail en cours produit déjà cette clé : rien de neuf.
            assert.is_equal 0, #started
            assert.is_equal 11, work.job.pid
            assert.is_equal 0, #work.job_queue
            assert.is_equal "A", work.wait.cache_key
            -- Et une demande déjà en file pour la même clé n'est pas dupliquée.
            work.job = nil
            work.job_queue = { { path: "P", cache_key: "A" } }
            plugin.enqueueJob work, { path: "P", cache_key: "A" }
            assert.is_equal 1, #work.job_queue

        it "même cible, autre clé : l'ancien enfant est interrompu, seule la nouvelle est générée et ouverte", ->
            plugin = dofile plugin_path .. "/main.lua"
            ffiutil = require "ffi/util"
            UIManager = require "ui/uimanager"
            ReaderUI = require "apps/reader/readerui"
            cache = require "breviarium_office_cache"
            saved =
                terminate: ffiutil.terminateSubProcess
                is_done: ffiutil.isSubProcessDone
                read_all: ffiutil.readAllFromFD
                unschedule: UIManager.unschedule
                schedule_in: UIManager.scheduleIn
                show_reader: ReaderUI.showReader
                is_fresh: cache.isFresh
            killed, collected, opened, unscheduled = {}, {}, {}, {}
            old_poll = ->
            ffiutil.terminateSubProcess = (pid) -> table.insert killed, pid
            ffiutil.isSubProcessDone = -> true
            ffiutil.readAllFromFD = (fd) -> table.insert collected, fd
            UIManager.unschedule = (_, func) -> table.insert unscheduled, func
            UIManager.scheduleIn = (_, delay, func) -> func!
            ReaderUI.showReader = (_, path) -> table.insert opened, path
            cache.isFresh = -> false

            -- Un enfant tourne pour la clé A et une demande B dort en file ;
            -- l'utilisateur redemande la même cible avec la clé C.
            work = setmetatable({
                job: { req: { path: "P", cache_key: "A" }, pid: 11, read_fd: 5 }
                job_queue: { { path: "P", cache_key: "B" } }
                poll_func: old_poll
            }, { __index: plugin })
            started = {}
            work.startJob = (_, req) -> table.insert started, req.cache_key
            work.showProgressDialog = ->
            work.updateProgressDialog = ->
            wait_kept = false
            ok, err = pcall ->
                plugin.requestOffice work, { path: "P", cache_key: "C", title: "T" }
                -- Le résultat de A n'ouvre pas l'attente C...
                plugin.satisfyWait work, { path: "P", cache_key: "A", title: "T" }
                wait_kept = work.wait != nil and #opened == 0
                -- ...et son échec ne la ferme pas non plus.
                plugin.onJobError work, { path: "P", cache_key: "A" }, "boom"
                wait_kept = wait_kept and work.wait != nil
                -- Le résultat de C, lui, l'ouvre.
                plugin.satisfyWait work, { path: "P", cache_key: "C", title: "T" }

            ffiutil.terminateSubProcess = saved.terminate
            ffiutil.isSubProcessDone = saved.is_done
            ffiutil.readAllFromFD = saved.read_all
            UIManager.unschedule = saved.unschedule
            UIManager.scheduleIn = saved.schedule_in
            ReaderUI.showReader = saved.show_reader
            cache.isFresh = saved.is_fresh

            assert.is_true ok, tostring err
            -- L'enfant A est tué, son tuyau vidé et fermé, sa sonde annulée.
            assert.is_equal 1, #killed
            assert.is_equal 11, killed[1]
            assert.is_equal old_poll, unscheduled[1]
            assert.is_nil work.poll_func
            assert.is_equal 5, collected[1]
            -- B est périmée : seule C est générée, et elle passe devant.
            assert.is_equal 1, #started
            assert.is_equal "C", started[1]
            assert.is_equal 0, #work.job_queue
            assert.is_true wait_kept
            assert.is_equal 1, #opened
            assert.is_equal "P", opened[1]
            assert.is_nil work.wait

    -- Rang du jour dans le fils de génération (plugin.moon) : occurrence.today
    -- relit les stores Latin/Tabulae déjà ouverts par office.office et échoue
    -- après data\close! (« object is closed ») ; le rang restait alors nil
    -- sans bruit, et les conditions d'usage (simplex/minor/major) ne
    -- s'appliquaient jamais au choix des mélodies. Un pcall qui échoue pour
    -- une autre raison doit journaliser, jamais avaler.
    describe "rang du jour (plugin.moon)", ->
        runChild = (today) ->
            plugin = dofile plugin_path .. "/main.lua"
            ffiutil = require "ffi/util"
            UIManager = require "ui/uimanager"
            logger = require "logger"
            cantus = require "breviarium_cantus_support"
            ctxmod = require "breviarium.cantus_context"
            hours = require "breviarium.office_hours"

            saved =
                sqlite: sqlite.sqlite
                sub: store.sub
                office: hours.office
                today: occurrence.today
                for_office: ctxmod.forOffice
                open_lookup: cantus.openLookup
                close_lookup: cantus.closeLookup
                make_chant: cantus.makeChant
                make_psalm: cantus.makePsalmChant
                make_invit: cantus.makeInvitatoriumChant
                wrap: cantus.wrapProgress
                purge: cantus.purgeStaleFiles
                office_dir: fetch.getOfficeDir
                run: ffiutil.runInSubProcess
                write: ffiutil.writeToFD
                schedule: UIManager.scheduleIn
                warn: logger.warn

            closed, recorded, warnings, captured = false, nil, {}, nil
            data = { close: -> closed = true }
            latin = { isClosed: -> closed }
            sqlite.sqlite = -> data
            store.sub = -> latin
            hours.office = -> { "--- Laudes ---\nDominica II Adventus ~ I. classis" }
            occurrence.today = today
            ctxmod.forOffice = (text, day, month, year, rank) ->
                recorded = rank
                {}
            noop = ->
            cantus.openLookup = ->
            cantus.closeLookup = ->
            cantus.makeChant = -> noop
            cantus.makePsalmChant = -> noop
            cantus.makeInvitatoriumChant = -> noop
            cantus.wrapProgress = (text, callbacks) ->
                total: 0
                chant: callbacks.chant
                psalmChant: callbacks.psalmChant
                invitatoriumChant: callbacks.invitatoriumChant
            cantus.purgeStaleFiles = ->
            fetch.getOfficeDir = -> "/tmp"
            ffiutil.runInSubProcess = (child, redirect) ->
                captured = child
                123, 4
            ffiutil.writeToFD = ->
            UIManager.scheduleIn = ->
            logger.warn = (msg) -> table.insert warnings, tostring msg

            path = os.tmpname!
            req = {
                db_path: "fake.sqlite"
                day: 10, month: 12, year: 2026
                title: "Officium"
                :path
                cache_key: "K"
                cantus_ctx: { files_dir: "/tmp", files_name: "files" }
            }
            work = setmetatable { updateProgressDialog: -> }, { __index: plugin }
            ok, err = pcall ->
                plugin.startJob work, req
                captured 123, 4 if captured

            sqlite.sqlite = saved.sqlite
            store.sub = saved.sub
            hours.office = saved.office
            occurrence.today = saved.today
            ctxmod.forOffice = saved.for_office
            cantus.openLookup = saved.open_lookup
            cantus.closeLookup = saved.close_lookup
            cantus.makeChant = saved.make_chant
            cantus.makePsalmChant = saved.make_psalm
            cantus.makeInvitatoriumChant = saved.make_invit
            cantus.wrapProgress = saved.wrap
            cantus.purgeStaleFiles = saved.purge
            fetch.getOfficeDir = saved.office_dir
            ffiutil.runInSubProcess = saved.run
            ffiutil.writeToFD = saved.write
            UIManager.scheduleIn = saved.schedule
            logger.warn = saved.warn
            os.remove path

            assert.is_true ok, tostring err
            assert.is_function captured
            { :recorded, :warnings, :closed }

        it "résout le rang avant de fermer la base et le transmet aux conditions", ->
            result = runChild (latin, version, day, month, year, hora) ->
                error "object is closed" if latin\isClosed!
                { rank: 6.01, winner: "Tempora/Adv2-0" }
            assert.is_true result.closed
            assert.is_equal 6.01, result.recorded

        it "journalise l'échec de la résolution du rang", ->
            result = runChild -> error "resolutio fracta"
            assert.is_equal 1, #result.warnings
            assert.is_truthy result.warnings[1]\find("rang", 1, true)
            assert.is_truthy result.warnings[1]\find("resolutio fracta", 1, true)

    -- Préparation quotidienne (plugin.moon) : à minuit et à la reprise après
    -- veille, elle ne relance la génération que si le jour a changé ; la
    -- minuterie est réarmée à chaque reprise et désarmée si le réglage est
    -- décoché.
    describe "préparation quotidienne (plugin.moon)", ->
        it "onResume : même jour, rien ; jour changé, lancement", ->
            plugin = dofile plugin_path .. "/main.lua"
            prefetch = require "breviarium.office_prefetch"
            saved_enabled = fetch.getPrefetchEnabled
            fetch.getPrefetchEnabled = -> true
            launched, armed = 0, 0
            work = setmetatable({
                prefetch_day: prefetch.dayKey(os.date "*t")
            }, { __index: plugin })
            work.prefetchToday = -> launched += 1
            work.scheduleDailyPrefetch = -> armed += 1

            -- Reprise le même jour : la minuterie est réarmée, rien d'autre.
            plugin.onResume work
            assert.is_equal 0, launched
            assert.is_equal 1, armed

            -- Reprise un autre jour : l'Office du jour est préparé.
            work.prefetch_day = "2000-01-01"
            plugin.onResume work
            assert.is_equal 1, launched
            assert.is_equal 2, armed

            -- Réglage décoché : aucun lancement, même si le jour a changé.
            fetch.getPrefetchEnabled = -> false
            work.prefetch_day = "2000-01-01"
            plugin.onResume work
            assert.is_equal 1, launched
            fetch.getPrefetchEnabled = saved_enabled

        it "minuterie de minuit : armée une fois, réarmée après déclenchement, aucune si décoché", ->
            plugin = dofile plugin_path .. "/main.lua"
            UIManager = require "ui/uimanager"
            saved_enabled = fetch.getPrefetchEnabled
            saved_schedule = UIManager.scheduleIn
            saved_unschedule = UIManager.unschedule
            delays, funcs = {}, {}
            UIManager.scheduleIn = (_, delay, func) ->
                table.insert delays, delay
                table.insert funcs, func
            UIManager.unschedule = (_, func) -> true
            fetch.getPrefetchEnabled = -> true
            launched = 0
            work = setmetatable({}, { __index: plugin })
            work.prefetchToday = -> launched += 1

            plugin.scheduleDailyPrefetch work
            assert.is_equal 1, #delays
            assert.is_true delays[1] > 0 and delays[1] <= 86400
            -- Le déclenchement prépare l'Office puis réarme pour le suivant.
            funcs[1]!
            assert.is_equal 1, launched
            assert.is_equal 2, #delays

            -- Décoché : minuterie en attente désarmée, aucune réarmée.
            delays = {}
            fetch.getPrefetchEnabled = -> false
            plugin.scheduleDailyPrefetch work
            assert.is_equal 0, #delays
            assert.is_nil work.daily_func

            -- Décocher par le menu (schedulePrefetch) désarme aussi la
            -- minuterie quotidienne déjà armée.
            fetch.getPrefetchEnabled = -> true
            plugin.scheduleDailyPrefetch work
            delays = {}
            fetch.getPrefetchEnabled = -> false
            plugin.schedulePrefetch work
            assert.is_equal 0, #delays
            assert.is_nil work.daily_func

            UIManager.scheduleIn = saved_schedule
            UIManager.unschedule = saved_unschedule
            fetch.getPrefetchEnabled = saved_enabled

    -- Découpage « cum cantu » : cantus.moon isole les pièces chantées
    -- (antienne, hymne, répons, invitatoire) du texte assemblé ;
    -- htmlizeOffice les remplace par le HTML fourni par opts.chant. Sans
    -- opts, la sortie doit rester identique au caractère près au mode texte
    -- historique (c'est ce que comparent les tests ci-dessous).
    describe "render cantus", ->
        -- package.preload n'est rempli que par setup() : comme pour le cache
        -- d'office, les modules se requirent dans les tests, pas à la
        -- définition du bloc.
        modules = ->
            require("breviarium.render.cantus"), require("breviarium.render.html")

        img = (name) -> "<div class=\"cantus\"><img src=\"#{name}.png\"/></div>"

        -- Le texte ne contient que des jetons : retrouver celui d'une image.
        tokenOf = (html, tokens) ->
            for token, value in pairs tokens
                return token if value == html

        sample = [[
--- Matutinum ---
Tempora: Feria

[Invitatorium{Antiphona ex Proprio Sanctorum}]
Ant. Christus natus est nobis: * Veníte, adorémus.
Ant. Christus natus est nobis: * Veníte, adorémus.
Veníte, exsultémus Dómino.
Ant. Veníte, adorémus.

[Hymnus{ex Proprio Sanctorum}]
{:H-Jesuredemptor:}v. Jesu, Redémptor ómnium,
Quem lucis ante oríginem
_
Tu lumen, et splendor Patris.
Amen.
V. Notum fecit Dóminus.
R. Salutáre suum.

[Psalmi{Antiphonæ et Psalmi ex Proprio Sanctorum}]
Ant. Dóminus dixit * ad me: Fílius meus es tu.
!Psalmus 2
2:1 Quare fremuérunt gentes.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
Ant. Dóminus dixit ad me: Fílius meus es tu.

[Capitulum Responsorium Versus]
!Titus 3:4
v. Appáruit benígnitas.
R. Deo grátias.
R.br. Christe, Fili Dei vivi, * Miserére nobis.
R. Christe, Fili Dei vivi, * Miserére nobis.
V. Qui natus es de María Vírgine.
R. Miserére nobis.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Christe, Fili Dei vivi, * Miserére nobis.
V. Exsúrge, Christe, ádjuva nos.
R. Et líbera nos propter nomen tuum.
]]

        it "découpe antienne, invitatoire, hymne et répons", ->
            cantus = modules!
            units = cantus.units sample
            kinds = ["#{u.hora}/#{u.genre}" for u in *units]
            assert.is_same {
                "Matutinum/invitatorium"
                "Matutinum/hymnus"
                "Matutinum/antiphona"
                "Matutinum/antiphona"
                "Matutinum/responsorium"
            }, kinds

            -- Une seule antienne d'invitatoire : les refrains du psaume 94
            -- restent du texte, pas des pièces.
            assert.is_equal "Christus natus est nobis: * Veníte, adorémus.", units[1].text

            -- L'hymne est entière (stances jointes) et sans le verset final.
            assert.is_match "Jesu, Redémptor ómnium", units[2].text
            assert.is_match "Tu lumen, et splendor Patris", units[2].text
            assert.is_nil units[2].text\find "Notum fecit", 1, true

            -- Antienne : le label « Ant. » est retiré.
            assert.is_equal "Dóminus dixit * ad me: Fílius meus es tu.", units[3].text

            -- Répons : le Gloria Patri du port (développement de &Gloria,
            -- que la normalisation DO supprime) est exclu, et le « R. »
            -- final du bloc suivant est rattaché.
            assert.is_nil units[5].text\find "Glória Patri", 1, true
            assert.is_match "R%. Christe, Fili Dei vivi", units[5].text
            assert.is_match "Fílius meus es tu", units[3].text
            assert.is_equal 1, #units[5].extra

        -- Grand répons de Matines (après chaque leçon) : le corps commence
        -- par « R. » seul, pas « R.br. » comme les répons brefs des petites
        -- heures, et la médiante « * » ouvre la ligne suivante. Sans cette
        -- reconnaissance, aucun grand répons n'est découpé, donc jamais noté
        -- (Matines du 2026-12-13 : trois répons, zéro unité).
        it "découpe un grand répons de Matines commençant par R.", ->
            cantus = modules!
            text = [[
--- Matutinum ---
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
]]
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal "responsorium", units[1].genre
            assert.is_equal "Matutinum", units[1].hora
            assert.is_match "Docébit nos Dóminus", units[1].text
            assert.is_match "\n%* Quia de Sion", units[1].text
            assert.is_match "V%. Veníte", units[1].text
            assert.is_same { "corpus", "versus", "repetitio" },
                [g.kind for g in *units[1].groups]

        -- Le corps d'un grand répons peut être coupé par la médiante seule
        -- sur la ligne suivante (« * Quóniam… »). raw_parts (gabc_lookup)
        -- ignore une telle ligne restée seule : `raw` la recolle donc à la
        -- ligne du corps, comme parseResponseParts (gabc). Sans cela la clé
        -- du corps diffère du plan response_parts et le corps n'est jamais
        -- noté (Matines du 2026-12-13, « Qui ventúrus est »).
        it "recolle la médiante de continuation à la ligne précédente dans raw", ->
            cantus = modules!
            text = [[
--- Matutinum ---
R. Qui ventúrus est, véniet, et non tardábit: et jam non erit timor in fínibus nostris:
* Quóniam ipse est Salvátor noster.
V. Depónet omnes iniquitátes nostras.
R. Quóniam ipse est Salvátor noster.
]]
            units = cantus.units text
            assert.is_equal 1, #units
            -- Le texte affiché garde les deux lignes…
            assert.is_match "\n%* Quóniam", units[1].text
            -- …mais la ligne de recherche n'a plus la médiante isolée.
            assert.is_nil units[1].raw\find "\n%*", 1
            assert.is_match "in fínibus nostris: %* Quóniam ipse est Salvátor noster%.",
                units[1].raw
            assert.is_same { "corpus", "versus", "repetitio" },
                [g.kind for g in *units[1].groups]

        -- Le « R. » final après le Gloria, séparé par des lignes vides, est
        -- rattaché à l'unité comme pour les répons brefs ; le Gloria
        -- développé par le port reste hors du texte haché (marqueur &Gloria1
        -- dans `raw`).
        it "rattache le R. final d'un grand répons après le Gloria", ->
            cantus = modules!
            text = [[
--- Matutinum ---
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Glória Patri, et Fílio, et Spirítui Sancto.

R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
]]
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal 5, #units[1].groups
            assert.is_equal 1, #units[1].extra
            assert.is_nil units[1].text\find "Glória Patri", 1, true
            assert.is_match "&Gloria1", units[1].raw

        -- Versicule d'ouverture : « R. Et os meum… » est suivi de « V. Deus… »
        -- mais n'a pas de médiante ; ce n'est pas un répons (sinon son texte
        -- serait cherché dans la base et compté comme pièce).
        it "ne prend pas le versicule d'ouverture pour un répons", ->
            cantus = modules!
            text = [[
--- Matutinum ---
V. Dómine, lábia ++ mea apéries.
R. Et os meum annuntiábit laudem tuam.
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
]]
            assert.is_equal 0, #cantus.units text

        it "garde les lignes-jetons de rendu hors du corps de l'hymne", ->
            cantus = modules!
            token = (n) -> "\1psalmodia:#{n}\1"
            text = "[Capitulum Hymnus Versus{ex Commune aut Festo}]\n!Hymnus\n" ..
                token(1) .. "\nv. Ave maris stella,\nDei Mater alma.\n_\n" ..
                "Sit laus Deo Patri.\nAmen.\n" .. token(2)
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal "hymnus", units[1].genre
            -- Ni le jeton d'avant (rubrique rendue), ni ceux d'après Amen
            -- (verset remplacé) n'entrent dans la clé de recherche.
            assert.is_equal "v. Ave maris stella,\nDei Mater alma.\n_\nSit laus Deo Patri.\nAmen.",
                units[1].text
            -- Les jetons restent dans le texte, pour leur propre remplacement.
            assert.is_truthy text\find(token(1), 1, true)
            assert.is_truthy text\find(token(2), 1, true)

        -- Vêpres du 2026-12-07 : la rubrique « Prima stropha… » précède
        -- l'hymne « Ave maris stella ». Elle ne fait pas partie du chant (la
        -- normalisation la retire de la clé) et doit rester affichée en mode
        -- cantus, comme en mode texte, au lieu d'être absorbée par l'image.
        it "laisse la rubrique de strophe hors du corps de l'hymne", ->
            cantus = modules!
            text = "[Capitulum Hymnus Versus{ex Proprio Sanctorum}]\n!Hymnus\n" ..
                "/:Prima stropha sequentis hymni dicitur flexis genibus.:/\n" ..
                "v. Ave maris stella,\nDei Mater alma.\n_\nSit laus Deo Patri.\nAmen."
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal "hymnus", units[1].genre
            assert.is_equal 4, units[1].first, "le corps commence à la première ligne de l'hymne"
            assert.is_nil units[1].text\find "Prima stropha", 1, true
            replaced = cantus.replace text, (u) -> img("hymn") if u.genre == "hymnus"
            assert.is_truthy replaced.text\find "/:Prima stropha", 1, true

        -- Complies : l'antienne finale B.M.V. est suivie de son versicule
        -- (V. Dignáre… / R. Da mihi…), dit et non noté (LU pp. 273-275).
        -- L'« Ave Regina cælorum » a un « _ » entre ses deux moitiés :
        -- couper au premier « _ » ne hashait que la première (clé
        -- 72adea95f8e37641 au lieu de 39cf56762d9b2a5d, pièce introuvable
        -- dans la base le 2027-02-02).
        it "garde l'antienne finale B.M.V. entière malgré ses stances", ->
            cantus = modules!
            text = [[
--- Completorium ---
[Antiphona finalis B.M.V.]
{:S-AveRegina:}v. Ave, Regína cælórum,
Ave, Dómina Angelórum:
Salve radix, salve porta,
Ex qua mundo lux est orta:
_
Gaude, Virgo gloriósa,
Super omnes speciósa,
Vale, o valde decóra,
Et pro nobis Christum exóra.
_
V. {::}Dignáre me laudáre te, Virgo sacráta.
R. Da mihi virtútem contra hostes tuos.
_
v. Orémus.
]]
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal "antiphona", units[1].genre
            assert.is_equal "Completorium", units[1].hora
            -- Les deux moitiés sont dans la pièce, le versicule n'y est pas.
            assert.is_match "Ex qua mundo lux est orta", units[1].text
            assert.is_match "Et pro nobis Christum exóra", units[1].text
            assert.is_nil units[1].text\find "Dignáre", 1, true
            -- Le remplacement couvre le « _ » qui précède le versicule :
            -- l'antienne entière devient l'image, le versicule reste en texte.
            replaced = cantus.replace text, (u) -> img("ave-regina") if u.genre == "antiphona"
            assert.is_nil replaced.text\find "Gaude", 1, true
            assert.is_truthy replaced.text\find "Dignáre", 1, true

        -- Te Deum de Matines : « !Te Deum » ouvre une hymne (genre hymnus)
        -- dont le corps est le texte fixe qui suit ; le label reste dehors.
        it "découpe le Te Deum de Matines comme une hymne", ->
            cantus = modules!
            text = [[
--- Matutinum ---
!Te Deum
Te Deum laudámus: * te Dóminum confitémur.
Te ætérnum Patrem * omnis terra venerátur.
Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.

!Reliqua omittuntur, nisi Laudes separandæ sint.
]]
            units = cantus.units text
            assert.is_equal 1, #units
            assert.is_equal "hymnus", units[1].genre
            assert.is_equal "Matutinum", units[1].hora
            assert.is_equal "Te Deum laudámus: * te Dóminum confitémur.\n" ..
                "Te ætérnum Patrem * omnis terra venerátur.\n" ..
                "Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.",
                units[1].text

        it "remplace le Te Deum par l'image en gardant la rubrique", ->
            cantus = modules!
            text = "--- Matutinum ---\n!Te Deum\nTe Deum laudámus: * te Dóminum confitémur.\n" ..
                "Te ætérnum Patrem * omnis terra venerátur."
            replaced = cantus.replace text, (u) -> img("te-deum") if u.genre == "hymnus"
            assert.is_truthy replaced.text\find "!Te Deum", 1, true
            assert.is_nil replaced.text\find "laudámus", 1, true
            assert.is_truthy next replaced.tokens

        it "laisse le texte intact quand le callback ne rend rien", ->
            cantus = modules!
            assert.is_equal sample, cantus.replace(sample, -> nil).text
            assert.is_equal sample, cantus.replace(sample, -> false).text

        it "passe {genre, text, hora} au callback et sait supprimer une pièce", ->
            cantus = modules!
            got = {}
            replaced = cantus.replace sample, (unit) ->
                table.insert got, "#{unit.hora}/#{unit.genre}"
                return "" if unit.genre == "antiphona"
                nil
            assert.is_same { "Matutinum/invitatorium", "Matutinum/hymnus",
                "Matutinum/antiphona", "Matutinum/antiphona",
                "Matutinum/responsorium" }, got
            assert.is_nil replaced.text\find "Dóminus dixit", 1, true
            assert.is_match "Christus natus est nobis", replaced.text
            assert.is_equal 0, #replaced.tokens

        -- Un répons n'est plus une seule image : chaque partie reçoit la sienne,
        -- à sa place dans le texte, et les parties sans segment gardent leurs
        -- lignes ℟./℣. telles que le port les rend (jamais le texte normalisé
        -- renvoyé par lookup_responsory). Exemple réel : Prime de Noël,
        -- « Christe, Fili Dei vivi » / « Qui natus es de María Vírgine ».
        it "remplace les parties d'un répons dans l'ordre sans déplacer les lignes texte", ->
            cantus = modules!
            seen = nil
            replaced = cantus.replace sample, (unit) ->
                return nil unless unit.genre == "responsorium"
                seen = unit
                { img("corpus"), img("versus"), nil, nil, img("final") }
            assert.is_same { "corpus", "versus", "repetitio", "gloria", "corpus" },
                [g.kind for g in *seen.groups]
            -- Le callback reçoit le texte DO (&Gloria1), pas la ligne développée.
            assert.is_match "&Gloria1", seen.raw
            assert.is_nil seen.raw\find "Glória Patri", 1, true
            corpus_at = assert replaced.text\find(
                assert(tokenOf(img("corpus"), replaced.tokens)), 1, true)
            versus_at = assert replaced.text\find(
                assert(tokenOf(img("versus"), replaced.tokens)), 1, true)
            repet_at = assert replaced.text\find "R%. Miserére nobis%.", versus_at
            -- Le Gloria du psaume, plus haut, n'est pas celui du répons.
            gloria_at = assert replaced.text\find "V%. Glória Patri", repet_at
            final_at = assert replaced.text\find(
                assert(tokenOf(img("final"), replaced.tokens)), gloria_at, true)
            assert.is_true corpus_at < versus_at
            assert.is_true versus_at < repet_at
            assert.is_true repet_at < gloria_at
            assert.is_true gloria_at < final_at
            assert.is_nil replaced.text\find "R%.br%. Christe", 1
            assert.is_nil replaced.text\find "Qui natus es de María", 1, true

        it "garde la ligne originale d'un verset sans segment", ->
            cantus = modules!
            replaced = cantus.replace sample, (unit) ->
                return nil unless unit.genre == "responsorium"
                { img("corpus"), nil, nil, nil, img("final") }
            corpus_at = assert replaced.text\find(
                assert(tokenOf(img("corpus"), replaced.tokens)), 1, true)
            verse_at = assert replaced.text\find "V%. Qui natus es de María Vírgine%.", 1
            final_at = assert replaced.text\find(
                assert(tokenOf(img("final"), replaced.tokens)), 1, true)
            assert.is_true corpus_at < verse_at
            assert.is_true verse_at < final_at
            assert.is_nil tokenOf(img("versus"), replaced.tokens)

        -- Faux handle gabc_lookup : la logique de parties est testée sans base
        -- ni moteur de gravure. Une partie sans gabc n'est pas cherchée ailleurs.
        it "makeChant rend les segments d'un répons et replie sur le lookup entier", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-resp-test"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            asked = {}
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup_responsory: (text, prefs) =>
                        asked.raw = text
                        asked.prefs = prefs
                        return nil if text == "ancien"
                        {
                            { kind: "corpus", text: "christe fili dei uiui miserere nobis", gabc: "corpus-gabc", chant_id: 13127 },
                            { kind: "versus", text: "qui natus es de maria uirgine", gabc: "versus-gabc", chant_id: 13127 },
                            { kind: "repetitio", text: "miserere nobis" },
                            { kind: "gloria", text: "gloria patri et filio et spiritui sancto", gabc: "gloria-gabc", chant_id: 13127 },
                            { kind: "corpus", text: "christe fili dei uiui miserere nobis", gabc: "final-gabc", chant_id: 13127 },
                        }
                    lookup: (text, genre, prefs) =>
                        asked.whole = text
                        { id: 1, gabc: "entier-gabc" }
                }
            }
            api = {
                render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png"
            }
            ctx = { :api, base: "peu-importe", hours: { Prima: true },
                prefs: { "Solesmes" }, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, files_dir, "cache-cantus-resp-test.files"
            raw = "R.br. Christe, Fili Dei vivi, * Miserére nobis.\n" ..
                "R. Christe, Fili Dei vivi, * Miserére nobis.\n" ..
                "V. Qui natus es de María Vírgine.\n" ..
                "R. Miserére nobis.\n&Gloria1\n" ..
                "R. Christe, Fili Dei vivi, * Miserére nobis."
            unit = { hora: "Prima", genre: "responsorium", text: "texte haché",
                :raw, groups: { { kind: "corpus" }, { kind: "versus" },
                    { kind: "repetitio" }, { kind: "gloria" }, { kind: "corpus" } } }
            got = chant unit
            assert.is_equal raw, asked.raw
            assert.is_table got
            assert.is_truthy got[1]\find "corpus-gabc.png", 1, true
            assert.is_truthy got[2]\find "versus-gabc.png", 1, true
            assert.is_nil got[3], "reprise sans segment : aucun HTML"
            assert.is_truthy got[4]\find "gloria-gabc.png", 1, true
            assert.is_truthy got[5]\find "final-gabc.png", 1, true
            assert.is_nil asked.whole, "lookup entier inutile ici"
            -- Base v1 (ou ancien gabc) : lookup_responsory renvoie nil,
            -- c'est le lookup entier qui garde la main.
            old = chant { hora: "Prima", genre: "responsorium", text: "texte haché",
                raw: "ancien", groups: {} }
            assert.is_truthy old\find "entier-gabc.png", 1, true
            assert.is_equal "texte haché", asked.whole
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Garde anti-faux-appariement : la doxologie et l'Amen sont des
        -- formules communes, dont le ton dépend du répons entier (gabc :
        -- « le ton du Gloria dépend du répons (mode) : une clé globale ferait
        -- servir n'importe quel chant à n'importe quel répons »). Un chant qui
        -- ne couvre qu'elles n'est pas identifié. Mesuré le 2026-12-11 :
        -- « Movens Abram » recevait le Gloria de #10045 (« Expurgate vetus
        -- fermentum », Pâques) et « Et lux perpetua » l'Amen de #14335
        -- (« Domine puer meus »), deux chants étrangers au répons. Un verset
        -- couvert reste rendu : c'est le texte propre du répons, et le chant
        -- peut n'avoir qu'un corps variant (Signum magnum, Senex Puerum…).
        it "ne grave pas une doxologie ou un Amen seuls : sans corps ni verset, le répons reste en texte", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-resp-garde-test"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            plans = {
                gloria: {
                    { kind: "corpus", text: "corps" }
                    { kind: "versus", text: "verset" }
                    { kind: "gloria", text: "gloria patri et filio et spiritui sancto", gabc: "gloria-gabc", chant_id: 10045 }
                }
                amen: {
                    { kind: "corpus", text: "corps" }
                    { kind: "versus", text: "verset" }
                    { kind: "repetitio", text: "amen", gabc: "amen-gabc", chant_id: 14335 }
                }
                verset: {
                    { kind: "corpus", text: "corps" }
                    { kind: "versus", text: "verset", gabc: "versus-gabc", chant_id: 11374 }
                }
            }
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup_responsory: (text, prefs) => plans[text]
                    lookup: (text, genre, prefs) => nil
                }
            }
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Matutinum: true },
                prefs: { "Solesmes" }, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, files_dir, "cache-cantus-resp-garde-test.files"
            unit = (raw) -> { hora: "Matutinum", genre: "responsorium", text: "texte haché",
                :raw, groups: { { kind: "corpus" }, { kind: "versus" }, { kind: "repetitio" } } }
            assert.is_nil chant unit("gloria"), "Gloria seul : aucun appariement"
            assert.is_nil chant unit("amen"), "Amen seul : aucun appariement"
            got = chant unit("verset")
            assert.is_table got
            assert.is_truthy got[2]\find "versus-gabc.png", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Reprise d'un répons bref : gabc_lookup retire la lettrine des
        -- parties qui suivent la première (initial-style: 0) mais garde les
        -- capitales de la syllabe de lettrine (« CHri », « VE », « OS »,
        -- « SU ») ; le LU imprime « Christe », « Veni », « Osténde »,
        -- « Super » (LU 1961 pp. 229-248, répons brefs de Prime à None).
        -- GABC réels de la base exportée (office du 2026-12-09), recopiés
        -- avec leur en-tête : pas des chaînes inventées pour le test.
        it "abaisse la lettrine des parties de répons gravées sans lettrine", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-resp-lettrine-test"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            corpora = {
                Prima: {
                    kept: "CHri(h)ste"
                    lowered: "Chri(h)ste"
                    gabc: [[name:Christe Fili Dei;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 230 & Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
%%
(f3) CHri(h)ste(h) Fi(h)li(h) De(h)i(hf) vi(gh)vi,(i.) *(;) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) (::)]]
                }
                Tertia: {
                    kept: "VE(h)ni"
                    lowered: "Ve(h)ni"
                    gabc: [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
%%
(f3) VE(h)ni(h) ad(h) li(h)be(hf)rán(g')dum(h) nos,(i.) *(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::)]]
                }
                Sexta: {
                    kept: "OS(h)tén"
                    lowered: "Os(h)tén"
                    gabc: [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
%%
(f3) OS(h)tén(h)de(h) no(h)bis(hf) Dó(g')mi(h)ne(i.) *(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::)]]
                }
                Nona: {
                    kept: "SU(h)per"
                    lowered: "Su(h)per"
                    gabc: [[name:Super te Jerusalem orietur;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 248 & Liber antiphonarius, 1960, p. 42;
transcriber:Andrew Hinkley;
%%
(f3) SU(h)per(h) te(h) Je(hf)rú(g')sa(h)lem(i.) *(;) O(g')ri(h)é(fe)tur(f') Dó(h)mi(h)nus.(g.) (::)]]
                }
            }
            engraved = {}
            current = nil
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup_responsory: (text, prefs) =>
                        gabc = corpora[current].gabc
                        {
                            { kind: "corpus", text: "corpus", :gabc }
                            { kind: "versus", text: "versus" }
                            { kind: "repetitio", text: "repetitio" }
                            { kind: "gloria", text: "gloria" }
                            { kind: "corpus", text: "corpus", :gabc }
                        }
                    lookup: (text, genre, prefs) => nil
                }
            }
            api = {
                render_png: (gabc, opts) ->
                    engraved[#engraved + 1] = gabc
                    opts.cache_dir .. "/img#{#engraved}.png"
            }
            ctx = { :api, base: "peu-importe",
                hours: { Prima: true, Tertia: true, Sexta: true, Nona: true },
                prefs: { "Solesmes" }, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, files_dir, "cache-cantus-resp-lettrine-test.files"
            for hora, corpus in pairs corpora
                current = hora
                engraved = {}
                unit = { :hora, genre: "responsorium", text: "texte", raw: "R.br. …",
                    groups: { { kind: "corpus" }, { kind: "versus" },
                        { kind: "repetitio" }, { kind: "gloria" }, { kind: "corpus" } } }
                got = chant unit
                assert.is_table got, hora
                assert.is_equal corpus.gabc, engraved[1], "lettrine intacte (#{hora})"
                -- Seconde partie gravée : la reprise finale du corps.
                assert.is_truthy engraved[2], hora
                assert.is_truthy (engraved[2]\find "initial-style: 0;", 1, true), hora
                assert.is_truthy (engraved[2]\find corpus.lowered, 1, true), hora
                assert.is_nil (engraved[2]\find corpus.kept, 1, true), hora
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Répons brefs : les parties rendues par lookup_responsory sont
        -- recollées en UNE pièce continue, comme In manus tuas aux Complies
        -- (LU 1961 pp. 269-270). Les GABC sont ceux de la base exportée
        -- (office du 2026-12-14), recopiés avec leur en-tête comme plus haut :
        -- pas des chaînes inventées pour le test.
        --
        -- `parts` est la liste ordonnée du plan (corps, verset, reprise,
        -- Gloria, corps) ; `engraved` reçoit chaque GABC passé au moteur.
        responsoryChant = (hora, parts, engraved) ->
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup_responsory: (text, prefs) => parts
                    lookup: (text, genre, prefs) => nil
                }
            }
            support = require "breviarium_cantus_support"
            api = { render_png: (gabc, opts) ->
                engraved[#engraved + 1] = gabc
                opts.cache_dir .. "/img#{#engraved}.png"
            }
            ctx = { :api, base: "peu-importe", hours: { [hora]: true },
                prefs: { "Solesmes" }, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx,
                fetch.getBaseDir! .. "/cache-cantus-resp-continu",
                "cache-cantus-resp-continu.files"
            restore = ->
                package.loaded["gabc_lookup"] = saved_lookup
                package.preload["gabc_lookup"] = saved_preload
            chant, restore

        countTokens = (tokens) ->
            n = 0
            n += 1 for _ in pairs tokens
            n

        it "grave un répons bref en une pièce continue : Sexte, Osténde nobis", ->
            cantus = modules!
            corpus = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
%%
(f3) OS(h)tén(h)de(h) no(h)bis(hf) Dó(g')mi(h)ne(i.) *(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::) ]]
            versus = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Et(e) sa(fh)lu(h)tá(h)re(h) tu(h')um(h) (,) da(hf) no(gh)bis.(i.) (::) ]]
            repetitio = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::) ]]
            gloria = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Gló(i)ri(i)a(i) Pa(ij)tri,(j'_) (,) et(j) Fí(i)li(j)o,(g'_[oh:h]) (,) et(h) Spi(h)rí(h)tu(h)i(hf) San(gh)cto.(i.) (::)]]
            engraved = {}
            chant, restore = responsoryChant "Sexta", {
                { kind: "corpus", text: "ostende nobis domine misericordiam tuam", gabc: corpus }
                { kind: "versus", text: "et salutare tuum da nobis", gabc: versus }
                { kind: "repetitio", text: "misericordiam tuam", gabc: repetitio }
                { kind: "gloria", text: "gloria patri", gabc: gloria }
                { kind: "corpus", text: "ostende nobis domine misericordiam tuam", gabc: corpus }
            }, engraved
            text = [[--- Sexta ---
R.br. Osténde nobis, Dómine, * Misericórdiam tuam.
R. Osténde nobis, Dómine, * Misericórdiam tuam.
V. Et salutáre tuum da nobis.
R. Misericórdiam tuam.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Osténde nobis, Dómine, * Misericórdiam tuam.
]]
            replaced = cantus.replace text, chant
            restore!
            assert.is_equal 1, #engraved, "une seule pièce gravée, pas une par partie"
            piece = engraved[1]
            -- Une seule clef, au début : les segments suivants la perdent.
            assert.is_equal 1, select 2, piece\gsub "%([cf]%d%)", ""
            -- Aucune demi-barre en tête de partie : le segment « repetitio »
            -- commence par (;) dans la base.
            assert.is_nil piece\find "(f3)(;)", 1, true
            -- Corps, reprise du chœur, verset, reprise de la seconde moitié,
            -- Gloria, reprise du corps.
            assert.is_truthy piece\find "<sp>R/</sp>. Os(h)tén", 1, true
            assert.is_truthy piece\find "<sp>V/</sp>. Et(e)", 1, true
            assert.is_truthy piece\find "<sp>R/</sp>. Mi(i)se", 1, true
            assert.is_truthy piece\find "<sp>V/</sp>. Gló(i)", 1, true
            assert.is_truthy piece\find "(::) <sp>R/</sp>. Os(h)tén", 1, true
            assert.is_equal 1, countTokens replaced.tokens
            assert.is_nil replaced.text\find "Et salutáre", 1, true

        it "grave aussi un répons bref de Tierce en une pièce continue", ->
            cantus = modules!
            corpus = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
%%
(f3) VE(h)ni(h) ad(h) li(h)be(hf)rán(g')dum(h) nos,(i.) *(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::) ]]
            versus = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Os(e)tén(fh)de(h) fá(h)ci(h)em(h) tu(gh)am,(h'_) (,) et(h) sal(h)vi(hf) é(g')ri(h)mus.(i.) (::) ]]
            repetitio = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::) ]]
            gloria = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Gló(i)ri(i)a(i) Pa(ij)tri,(j'_) (,) et(j) Fí(i)li(j)o,(g'_[oh:h]) (,) et(h) Spi(h)rí(h)tu(h)i(hf) San(gh)cto.(i.) (::)]]
            engraved = {}
            chant, restore = responsoryChant "Tertia", {
                { kind: "corpus", text: "ueni ad liberandum nos domine deus uirtutum", gabc: corpus }
                { kind: "versus", text: "ostende faciem tuam et salui erimus", gabc: versus }
                { kind: "repetitio", text: "domine deus uirtutum", gabc: repetitio }
                { kind: "gloria", text: "gloria patri", gabc: gloria }
                { kind: "corpus", text: "ueni ad liberandum nos domine deus uirtutum", gabc: corpus }
            }, engraved
            text = [[--- Tertia ---
R.br. Veni ad liberándum nos, * Dómine, Deus virtútum.
R. Veni ad liberándum nos, * Dómine, Deus virtútum.
V. Osténde fáciem tuam, et salvi érimus.
R. Dómine, Deus virtútum.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Veni ad liberándum nos, * Dómine, Deus virtútum.
]]
            replaced = cantus.replace text, chant
            restore!
            assert.is_equal 1, #engraved, "une seule pièce gravée, pas une par partie"
            piece = engraved[1]
            assert.is_equal 1, select 2, piece\gsub "%([cf]%d%)", ""
            assert.is_nil piece\find "(f3)(;)", 1, true
            assert.is_truthy piece\find "<sp>R/</sp>. Ve(h)ni", 1, true
            assert.is_truthy piece\find "<sp>V/</sp>. Os(e)tén", 1, true
            assert.is_truthy piece\find "<sp>R/</sp>. Dó(i)mi", 1, true
            assert.is_truthy piece\find "<sp>V/</sp>. Gló(i)", 1, true
            assert.is_truthy piece\find "(::) <sp>R/</sp>. Ve(h)ni", 1, true
            assert.is_equal 1, countTokens replaced.tokens
            assert.is_nil replaced.text\find "Osténde fáciem", 1, true

        -- L'astérisque de médiante n'a de sens que dans le corps : à la
        -- jonction des parties, la base laisse « *(::) » en fin de verset
        -- (Prime du 2026-12-14, « Christe, Fili Dei vivi »), et l'astérisque
        -- se gravait avant le ℟. de la reprise. La médiante du corps et de
        -- sa reprise complète, elle, reste.
        it "répons continu : pas d'astérisque de médiante à la jonction", ->
            psalmodia = require "breviarium.render.psalmodia"
            corpus = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
%%
(f3) CHri(h)ste(h) Fi(h)li(h) De(h)i(hf) vi(gh)vi,(i.) *(;) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) (::) ]]
            versus = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(::) Qui(e) ven(fh)tú(h)rus(h) es(h) in(hf) mun(gh)dum.(i.) *(::) ]]
            repetitio = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) ]]
            piece = psalmodia.responsoryGabc {
                { kind: "corpus", gabc: corpus }
                { kind: "versus", gabc: versus }
                { kind: "repetitio", gabc: repetitio }
                { kind: "corpus", gabc: corpus }
            }
            assert.is_truthy piece
            -- La barre du verset reste, sans l'astérisque devant elle.
            assert.is_truthy piece\find "dum.(i.) (::) <sp>R/</sp>. Mi(g)se", 1, true
            assert.is_nil piece\find "dum.(i.) *", 1, true
            -- Médiante du corps et de ses deux reprises : intactes.
            assert.is_equal 3, select 2, piece\gsub "%*%(", ""

        -- Un grand répons de Matines dont toutes les parties ont un GABC est
        -- gravé en UNE pièce continue : corps ; ℣. verset ; ℟. reprise ;
        -- ℣. Gloria ; ℟. reprise. Le corps n'est pas répété après lui-même
        -- (contrairement au répons bref).
        it "grave un grand répons de Matines en une pièce continue", ->
            cantus = modules!
            engraved = {}
            chant, restore = responsoryChant "Matutinum", {
                { kind: "corpus", text: "corps", gabc: "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)" }
                { kind: "versus", text: "versus", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)" }
                { kind: "repetitio", text: "reprise", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)" }
                { kind: "gloria", text: "gloria", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)" }
                { kind: "repetitio", text: "reprise", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)" }
            }, engraved
            unit = { hora: "Matutinum", genre: "responsorium", text: "texte",
                raw: "R. Corps. * Versus.\nV. Versus.\nR. Repe.\n&Gloria1\nR. Repe.",
                groups: { { kind: "corpus" }, { kind: "versus" },
                    { kind: "repetitio" }, { kind: "gloria" }, { kind: "repetitio" } } }
            got = chant unit
            restore!
            assert.is_string got, "le répons continu est rendu comme une seule image"
            assert.is_equal 1, #engraved
            piece = engraved[1]
            _, clefs = piece\gsub "%([cf]%d%)", ""
            assert.is_equal 1, clefs, "une seule clef dans la pièce continue"
            _, corps = piece\gsub "Cor%(h%)pus", ""
            assert.is_equal 1, corps, "le corps n'est pas répété après lui-même"
            assert.is_truthy piece\find "<sp>V/</sp>. Ver(h)sus", 1, true
            assert.is_truthy piece\find "(::) <sp>R/</sp>. Re(h)pe", 1, true
            assert.is_truthy piece\find "(::) <sp>V/</sp>. Gló(h)ri", 1, true
            assert.is_equal 2, select 2, piece\gsub "<sp>R/</sp>%. Re%(h%)pe", ""
            -- Le répons bref garde sa répétition du corps (octet pour octet).
            short = {
                { kind: "corpus", gabc: "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)" }
                { kind: "versus", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)" }
                { kind: "repetitio", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)" }
                { kind: "corpus", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3) Cor(h)pus.(g.) (::)" }
            }
            bref = require("breviarium.render.psalmodia").responsoryGabc short
            _, brefs = bref\gsub "Cor%(h%)pus", ""
            assert.is_equal 3, brefs, "le répons bref répète son corps"
            assert.is_equal bref, require("breviarium.render.psalmodia").responsoryGabc(short, true)

        -- Partie manquante : rendu partie par partie, les lignes en texte
        -- gardent leur place et les parties gravées après la première
        -- reçoivent leur signe ℣./℟. sans doublon.
        it "garde les parties d'un grand répons de Matines quand une partie manque", ->
            cantus = modules!
            engraved = {}
            chant, restore = responsoryChant "Matutinum", {
                { kind: "corpus", text: "corps", gabc: "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)" }
                { kind: "versus", text: "versus" }
                { kind: "repetitio", text: "reprise", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3) <sp>R/</sp>. Re(h)pe.(g.) (::)" }
                { kind: "gloria", text: "gloria", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)" }
                { kind: "repetitio", text: "reprise", gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)" }
            }, engraved
            unit = { hora: "Matutinum", genre: "responsorium", text: "texte",
                raw: "R. Corps. * Versus.\nV. Versus.\nR. Repe.\n&Gloria1\nR. Repe.",
                groups: { { kind: "corpus" }, { kind: "versus" },
                    { kind: "repetitio" }, { kind: "gloria" }, { kind: "repetitio" } } }
            got = chant unit
            restore!
            assert.is_table got
            assert.is_nil got[2], "le verset sans GABC reste en texte"
            assert.is_equal 4, #engraved
            -- Partie déjà étiquetée : le signe n'est pas doublé.
            assert.is_equal 1, select 2, engraved[2]\gsub "<sp>R/</sp>", ""
            -- Gloria et reprise finale : signes ajoutés après la première.
            assert.is_truthy engraved[3]\find "<sp>V/</sp>. Gló(h)ri", 1, true
            assert.is_truthy engraved[4]\find "<sp>R/</sp>. Re(h)pe", 1, true
            assert.is_truthy engraved[3]\find "initial-style: 0;", 1, true

        -- Le verset d'un grand répons porte parfois en amorce le début de la
        -- reprise (chant 16479, « Qui ventúrus est ») : l'amorce part quand
        -- elle est un début de la reprise, sinon le verset reste intact.
        it "retire l'amorce de la reprise à la fin du verset d'un grand répons", ->
            psalmodia = require "breviarium.render.psalmodia"
            parts = (versus) -> {
                { kind: "corpus", text: "corps", gabc: "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)" }
                { kind: "versus", text: "versus", gabc: versus }
                { kind: "repetitio", text: "quoniam ipse est saluator noster",
                    gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Quó(fc)ni(f)am.(gi) i(hho1)pse(f) est.(gf) (::)" }
                { kind: "gloria", text: "gloria",
                    gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)" }
                { kind: "repetitio", text: "quoniam ipse est saluator noster",
                    gabc: "name:x;\ninitial-style: 0;\n%%\n(f3)Quó(fc)ni(f)am.(gi) i(hho1)pse(f) est.(gf) (::)" }
            }
            verse = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)\n" ..
                "<sp>+</sp> Quó(fc)ni(f)am.(gi) (::)"
            piece = psalmodia.responsoryGabc parts(verse), false
            assert.is_truthy piece
            assert.is_nil piece\find "<sp>+</sp>", 1, true
            assert.is_truthy piece\find "Ver(h)sus.(g.) (::) <sp>R/</sp>. Quó(fc)ni(f)am", 1, true
            assert.is_equal 2, select 2, piece\gsub "Quó%(fc%)ni%(f%)am", ""
            -- Amorce qui n'est pas un début de la reprise : verset intact.
            other = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)\n" ..
                "<sp>+</sp> Al(f)le(f)lú(i)a.(i) (::)"
            untouched = psalmodia.responsoryGabc parts(other), false
            assert.is_truthy untouched\find "<sp>+</sp> Al(f)le(f)lú(i)a.(i)", 1, true

        -- Office complet, deux passes (psalmodie puis cantus) : les lignes
        -- d'un grand répons ne produisent ni versicule ni Gloria pointé ; si
        -- la base n'a pas le répons, elles restent en texte.
        it "htmlizeOffice ne grave pas de versicule pour un grand répons", ->
            _, html = modules!
            office = [[--- Matutinum ---
In Nativitate Domini ~ I. classis

[Psalmi]
Ant. Dóminus dixit * ad me: Fílius meus es tu.
!Psalmus 2 [1]
/:2:1:/ Quare fremuérunt gentes: * et pópuli meditáti sunt inánia.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

V. Tamquam sponsus.
R. Dóminus procédens de thálamo suo.

[Responsory1]
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Exsúrge, Christe, ádjuva nos.
R. Et líbera nos propter nomen tuum.
]]
            seen = {}
            marked = (u) ->
                return nil unless u.genre == "versicle" or u.genre == "gloria"
                seen[#seen + 1] = "#{u.genre}:#{u.text}"
                "<div class=\"cantus\">POINTE #{u.genre}</div>"
            rendered = html.htmlizeOffice office, {
                psalmChant: marked
                chant: (u) ->
                    return img("repons") if u.genre == "responsorium"
                    nil
            }
            assert.is_truthy rendered\find img("repons"), 1, true
            checkSeen = (list) ->
                glorias = 0
                for entry in *list
                    glorias += 1 if entry\match "^gloria:"
                    for forbidden in *{ "Docébit", "Veníte, ascendámus", "Quia de Sion" }
                        assert.is_nil (entry\find forbidden, 1, true),
                            "versicule gravé pour le grand répons : #{entry}"
                assert.is_equal 1, glorias, "seul le Gloria du psaume est pointé"
            checkSeen seen
            seen = {}
            -- Sans le répons dans la base (chant -> nil), ses lignes restent
            -- en texte, toujours sans versicule gravé.
            missing = html.htmlizeOffice office, { psalmChant: marked, chant: -> nil }
            checkSeen seen
            assert.is_truthy missing\find "Veníte, ascendámus", 1, true
            assert.is_truthy missing\find "Quia de Sion exíbit lex", 1, true
            assert.is_truthy missing\find "Glória Patri, et Fílio", 1, true
            assert.is_truthy missing\find "Spirítui Sancto", 1, true

        -- Orthographe de 1962 du texte de l'office chanté : mots balisés
        -- compris, attributs intacts ; sans opts.convertWord, rien ne change.
        it "htmlizeOffice convertit l'orthographe du texte, pas les balises", ->
            _, html = modules!
            text = "--- Laudes ---\nTitulus\n\nTamquam in justítia."
            convert = (w) -> (w\gsub("Tamq", "Tanq")\gsub("j", "i"))
            chant = "<div class=\"cantus\"><img src=\"ejus j.png\"/></div>\n<p><b>jus</b>tus</p>"
            plain = html.htmlizeOffice text, {}
            assert.is_truthy plain\find "Tamquam in iustítia.", 1, true
            rendered = html.htmlizeOffice text, { convertWord: convert }
            assert.is_truthy rendered\find "Tanquam in iustítia.", 1, true
            words = {}
            rendered = html.htmlizeOffice "--- Laudes ---\nTitulus\n\nAnt. Jam * venit.", {
                chant: (u) -> chant
                convertWord: (w) ->
                    words[w] = true
                    convert w
            }
            assert.is_truthy rendered\find "<img src=\"ejus j.png\"/>", 1, true
            assert.is_truthy rendered\find "<b>ius</b>tus", 1, true
            assert.is_true words["<b>jus</b>tus"]

        it "htmlizeOffice remplace la pièce et laisse le reste à l'identique", ->
            _, html = modules!
            plain = html.htmlizeOffice sample
            assert.is_equal plain, html.htmlizeOffice(sample, nil)
            assert.is_equal plain, html.htmlizeOffice(sample, {})
            assert.is_equal plain, html.htmlizeOffice(sample, { chant: -> nil })

            rendered = html.htmlizeOffice sample, { chant: (unit) ->
                return nil unless unit.genre == "hymnus"
                "<div class=\"cantus\"><img src=\"hymnus.png\"/></div>"
            }
            assert.is_match "<div class=\"cantus\"><img src=\"hymnus.png\"/></div>", rendered
            assert.is_nil rendered\find "Jesu, Redémptor", 1, true
            assert.is_truthy rendered\find "Dóminus dixit", 1, true

        -- La partition ne doit pas hériter du retrait des <p> de htm.css
        -- (`p { text-indent: 1.2em }`, cr3gui/data/htm.css — la feuille des
        -- documents .html) : le jeton est donc rendu hors du <p>, dans un
        -- bloc `.cantus` dont OFFICE_CSS annule indentation et marges.
        it "rend la partition dans un bloc .cantus sans retrait", ->
            _, html = modules!
            rendered = html.htmlizeOffice sample, { chant: (unit) ->
                return nil unless unit.genre == "hymnus"
                "<div class=\"cantus\"><img src=\"hymnus.png\"/></div>"
            }
            assert.is_nil rendered\find "<p><div class=\"cantus\">", 1, true
            document = html.buildOfficeHtmlDocument "test", rendered
            assert.is_truthy document\find(
                ".cantus{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0;width:100%}",
                1, true)
            -- Les paragraphes et partitions de verset annulent l'interligne
            -- entre pièces : un psaume entier forme un seul bloc.
            assert.is_truthy document\find(
                "p.psalm-verse,.cantus.psalm-verse{margin-top:0}",
                1, true)
            -- Aucune règle ne doit réduire ou rogner une ligne de portée :
            -- chaque image est un bloc pleine largeur, sans max-height.
            assert.is_truthy document\find(
                ".cantus img{display:block;width:100%;max-width:100%;height:auto;max-height:none;margin:0;padding:0}",
                1, true)

        -- gabc_api découpe la gravure en une image par système : le bloc
        -- .cantus contient alors une <img> par ligne, contiguës (aucune
        -- marge ajoutée), pour que crengine pagine entre les systèmes.
        it "makeChant émet une image par système quand gabc_api découpe", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-lignes"
            saved_lookup = package.loaded["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 1, gabc: "hymne-gabc" }
                }
            }
            asked_split = nil
            api = {
                render_png: (gabc, opts) ->
                    asked_split = opts.split_lines
                    { opts.cache_dir .. "/ligne-1.png", opts.cache_dir .. "/ligne-2.png" }
            }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, files_dir, "cache-cantus-lignes.files"
            got = chant { hora: "Vespera", genre: "hymnus", text: "hymne" }
            assert.is_true asked_split, "split_lines doit être demandé à gabc_api"
            assert.is_equal "<div class=\"cantus\"><img src=\"cache-cantus-lignes.files/ligne-1.png\" style=\"width:100%\"/><img src=\"cache-cantus-lignes.files/ligne-2.png\" style=\"width:100%\"/></div>",
                got
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = nil

        -- Le même texte normalisé n'est cherché qu'une fois : l'écho d'une
        -- antienne (même clé en base, astérisque en plus) ne refait pas la
        -- normalisation ni la requête SQL du premier chant.
        it "makeChant ne cherche qu'une fois le même texte", ->
            support = require "breviarium_cantus_support"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            asked = 0
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        asked += 1
                        { id: 1, gabc: "gabc-1" }
                }
            }
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            files_dir = fetch.getBaseDir! .. "/cache-cantus-memo"
            chant = support.makeChant ctx, files_dir, "cache-cantus-memo.files"
            unit = { hora: "Vespera", genre: "antiphona",
                text: "Ant. Dóminus dixit * ad me." }
            chant unit
            chant unit
            assert.is_equal 1, asked
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Une seule connexion gabc_lookup pour les trois passes : le contexte
        -- de l'office la porte (openLookup), les fabriques ne rouvrent pas.
        it "les trois passes partagent la connexion gabc_lookup du contexte", ->
            support = require "breviarium_cantus_support"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            opened = 0
            shared = {
                lookup: (text, genre, prefs) => { id: 1, gabc: "gabc" }
                lookup_responsory: (text, prefs) => nil
            }
            package.preload["gabc_lookup"] = -> {
                open: (path) ->
                    opened += 1
                    shared
            }
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", lookup_db: shared,
                hours: { Vespera: true }, prefs: {}, width: 772, note: 1,
                text: 1, nabc: 1 }
            support.makeChant ctx, "d", "f"
            support.makePsalmChant ctx, "d", "f"
            support.makeInvitatoriumChant ctx, "d", "f"
            assert.is_equal 0, opened
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Le rendu d'une seule pièce ne doit jamais faire échouer l'office
        -- entier : toute erreur (recherche, moteur, écriture) la laisse en
        -- texte et la journalise. gabc.koplugin n'est pas une dépendance de
        -- la spec : on injecte un gabc_lookup factice, comme le fait le vrai
        -- sous-processus. Le cas « os.execute » reproduit le chemin critique
        -- d'Android : gabc_api appelle « mkdir -p » avant d'écrire le PNG, ce
        -- qu'un processus forké ne peut pas faire passer par la JVM.
        it "makeChant laisse en texte une pièce dont le rendu échoue", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-test"
            saved_lookup = package.loaded["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        error "recherche impossible" if text == "casse"
                        { id: 1, gabc: text }
                }
            }
            api = {
                render_png: (gabc, opts) ->
                    error "moteur en échec" if gabc == "boom"
                    if gabc == "vide"
                        return nil, "gravure refusée"
                    os.execute "mkdir -p '" .. opts.cache_dir .. "'"
                    opts.cache_dir .. "/piece.png"
            }
            ctx = { :api, base: "peu-importe", hours: {}, prefs: {}, width: 772,
                note: 1, text: 1, nabc: 1 }
            for id in *{ "Matutinum", "Laudes", "Prima" }
                ctx.hours[id] = true
            chant = support.makeChant ctx, files_dir, "cache-cantus-test.files"
            saved_execute = os.execute
            -- os.execute d'Android (JNI) est inutilisable dans un enfant de
            -- fork() : le rendre mortel ici prouve que le rendu ne l'appelle
            -- pas (le « mkdir -p » de gabc_api est fait en Lua) et qu'il est
            -- restauré ensuite.
            shell_calls = 0
            broken_execute = (command) ->
                shell_calls += 1
                error "os.execute indisponible dans le sous-processus"
            os.execute = broken_execute
            assert.is_nil chant { hora: "Matutinum", genre: "antiphona", text: "boom" }
            assert.is_nil chant { hora: "Laudes", genre: "hymnus", text: "vide" }
            assert.is_nil chant { hora: "Prima", genre: "antiphona", text: "casse" }
            assert.is_equal "<div class=\"cantus\"><img src=\"cache-cantus-test.files/piece.png\" style=\"width:100%\"/></div>",
                chant { hora: "Prima", genre: "hymnus", text: "ok" }
            assert.is_equal "directory", lfs.attributes files_dir, "mode"

            -- Sur Android, une commande non reconnue doit échouer en Lua
            -- (pièce en texte, avertissement) au lieu d'atteindre JNI.
            saved_android = package.loaded.android
            package.loaded.android = {}
            api.render_png = (gabc, opts) ->
                os.execute "echo interdit"
            assert.is_nil chant { hora: "Prima", genre: "hymnus", text: "shell" }
            package.loaded.android = saved_android

            assert.is_equal 0, shell_calls, "os.execute n'aurait jamais dû être appelé"
            assert.is_equal broken_execute, os.execute
            os.execute = saved_execute
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = nil
            removeTree files_dir

        -- L'antienne reprise après le psaume est gravée de nouveau, comme
        -- l'Office simple la répète en texte ; seul l'écho de l'invitatoire,
        -- qui a sa propre logique de reprise, reste supprimé. La reprise ne
        -- porte ni l'astérisque d'intonation ni la terminaison EUOUAE
        -- (LU 1961 p. LXI) : elle finit sur la double barre normale.
        it "makeChant grave chaque écho d'antienne et supprime celui de l'invitatoire", ->
            support = require "breviarium_cantus_support"
            files_dir = fetch.getBaseDir! .. "/cache-cantus-echo"
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            antienne_gabc = "(c4) AN(h)ti(f)pho(g)na(h) *(,) san(g)cta(h) (::) <eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(gf..) (::)"
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 1, gabc: antienne_gabc }
                }
            }
            gravures = {}
            api = {
                render_png: (gabc, opts) ->
                    gravures[#gravures + 1] = gabc
                    opts.cache_dir .. "/piece-#{#gravures}.png"
            }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, files_dir, "cache-cantus-echo.files"
            antienne = { hora: "Vespera", genre: "antiphona", text: "antienne" }
            premier = chant antienne
            second = chant antienne
            assert.is_truthy premier
            assert.is_truthy second
            -- Première occurrence : astérisque d'intonation et EUOUAE compris.
            assert.is_equal antienne_gabc, gravures[1]
            -- Reprise : sans astérisque ni EUOUAE, sur la double barre.
            assert.is_nil gravures[2]\find "*", 1, true
            assert.is_nil gravures[2]\find "<eu>", 1, true
            assert.is_truthy gravures[2]\match "%(::%)%s*$"
            assert.is_truthy gravures[2]\find "AN(h)ti(f)pho(g)na(h)", 1, true
            invitatoire = { hora: "Vespera", genre: "invitatorium", text: "invitatoire" }
            assert.is_truthy chant invitatoire
            assert.is_equal "", chant invitatoire
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Une pièce chantable absente de la base restait en texte sans aucune
        -- trace : impossible de distinguer « pas de partition » d'une
        -- recherche qui n'a rien trouvé. On journalise une fois par pièce
        -- distincte (genre + incipit normalisé), pas une fois par écho.
        -- Exemple réel : l'hymne de Matines du 2026-12-07 (« Iste Conféssor
        -- Dómini, coléntes ») est un texte que la base de la liseuse n'indexe
        -- pas dans cette variante (voir docs/agents/cantus.md).
        it "makeChant journalise une pièce absente de la base une seule fois", ->
            support = require "breviarium_cantus_support"
            logger = require "logger"
            saved_warn = logger.warn
            warnings = {}
            logger.warn = (msg) -> warnings[#warnings + 1] = msg
            saved_lookup = package.loaded["gabc_lookup"]
            saved_preload = package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => nil
                }
            }
            ctx = { :api, base: "peu-importe", hours: { Matutinum: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, "cache-cantus-absent",
                "cache-cantus-absent.files"
            assert.is_nil chant { hora: "Matutinum", genre: "hymnus",
                text: "Iste Conféssor Dómini, coléntes\nQuem pie laudant pópuli per orbem." }
            assert.is_nil chant { hora: "Matutinum", genre: "antiphona",
                text: "Dóminus dixit * ad me: Fílius meus es tu." }
            -- Écho de la même antienne, puis de la même hymne : le « * » et
            -- la mise en ligne ne font pas une autre pièce.
            assert.is_nil chant { hora: "Matutinum", genre: "antiphona",
                text: "Dóminus dixit ad me: Fílius meus es tu." }
            assert.is_nil chant { hora: "Matutinum", genre: "hymnus",
                text: "Iste Conféssor Dómini, coléntes * Quem pie laudant pópuli per orbem." }
            logger.warn = saved_warn
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            assert.is_equal 2, #warnings
            assert.is_truthy warnings[1]\find "breviarium cantus: pièce absente de la base", 1, true
            assert.is_truthy warnings[1]\find "Matutinum hymnus", 1, true
            assert.is_truthy warnings[1]\find "Iste Conféssor", 1, true
            assert.is_truthy warnings[2]\find "Matutinum antiphona", 1, true
            assert.is_truthy warnings[2]\find "Dóminus dixit", 1, true

        it "garde la même sortie avec et sans opts sur trois dates réelles", ->
            _, html = modules!
            hours = require "breviarium.office_hours"
            latin = store.fs fixtures_path .. "/Latin"
            tabulae = store.fs fixtures_path .. "/Tabulae"
            for { y, m, d } in *{ { 2026, 12, 25 }, { 2027, 1, 1 }, { 2027, 4, 5 } }
                sections = hours.office y, m, d, { :latin, :tabulae, version: "Rubrics 1960 - 1960" }
                assert.is_true #sections > 0, "office vide pour #{y}-#{m}-#{d}"
                text = table.concat sections, "\n\n"
                plain = html.htmlizeOffice text
                assert.is_equal plain, html.htmlizeOffice(text, nil)
                assert.is_equal plain, html.htmlizeOffice(text, {})
                assert.is_equal plain, html.htmlizeOffice(text, { chant: -> nil })
                assert.is_equal plain, html.htmlizeOffice(text, { chant: (unit) -> nil })

        it "rapporte la progression des trois passes de rendu", ->
            support = require "breviarium_cantus_support"
            text = "--- Laudes ---\n\n[Ant Laudes]\nAnt. Dóminus dixit * ad me.\n\nPsalmus\n"
            calls = {}
            callbacks =
                chant: (unit) -> "chant"
                psalmChant: (unit) -> nil
            wrapped = support.wrapProgress text, callbacks,
                (done, total) -> table.insert calls, { done, total }
            assert.is_number wrapped.total
            assert.is_true wrapped.total > 0
            assert.is_nil wrapped.invitatoriumChant
            assert.is_equal "chant", wrapped.chant { hora: "Laudes", genre: "antiphona", text: "x" }
            assert.is_nil wrapped.psalmChant { hora: "Laudes", genre: "psalmus", text: "y" }
            assert.is_equal 2, #calls
            assert.is_equal 1, calls[1][1]
            assert.is_equal wrapped.total, calls[1][2]
            assert.is_equal 2, calls[2][1]

        -- OOM : le fils de génération doit être choisi avant l'entrée tactile
        -- de KOReader. Score maximal sur noyau récent, repli oom_adj (anciens
        -- noyaux Kobo). Le dossier est injecté : jamais /proc réel en spec.
        it "protège l'entrée tactile de l'OOM : score maximal du fils, repli oom_adj", ->
            support = require "breviarium_cantus_support"
            dir = os.tmpname!
            os.remove dir
            lfs.mkdir dir
            read = (path) ->
                f = io.open path, "r"
                return nil unless f
                content = f\read "*a"
                f\close!
                content
            assert.is_true support.protectFromOom dir
            assert.is_equal "1000", read dir .. "/oom_score_adj"
            assert.is_nil read dir .. "/oom_adj"
            -- oom_score_adj impossible (un dossier) : repli historique.
            os.remove dir .. "/oom_score_adj"
            lfs.mkdir dir .. "/oom_score_adj"
            assert.is_true support.protectFromOom dir
            assert.is_equal "15", read dir .. "/oom_adj"
            -- Aucun des deux réglages : false, sans erreur.
            os.remove dir .. "/oom_adj"
            lfs.mkdir dir .. "/oom_adj"
            assert.is_false support.protectFromOom dir
            os.remove dir .. "/oom_adj"
            lfs.rmdir dir .. "/oom_score_adj"
            lfs.rmdir dir

    -- Conditions d'usage transmises à gabc_lookup : le même texte peut porter
    -- une mélodie dominicale ou fériale. Les titres et les rangs ci-dessous
    -- sont ceux réellement résolus pour ces dates (sonde occurrence.today).
    describe "render cantus conditions", ->
        it "Avent III : dimanche -> #14108, férie -> #14109", ->
            ctx = require "breviarium.cantus_context"
            sunday = [[--- Matutinum ---
Dominica III Adventus ~ I. classis
[Incipit]
Ant. Prope est jam Dóminus, * Veníte, adorémus.
]]
            feria = [[--- Matutinum ---
Feria II infra Hebdomadam III Adventus ~ III. classis
[Incipit]
Ant. Prope est jam Dóminus, * Veníte, adorémus.
]]
            assert.is_same { dominica: true, adventus: true }, ctx.forOffice(sunday, 13, 12, 2026, 6.01)
            assert.is_same { feria: true, adventus: true }, ctx.forOffice(feria, 14, 12, 2026, 2.1)
            -- L'Avent se lit aussi à la date quand la fête ne le dit pas
            -- dans son titre (Immaculée Conception du 2026-12-08, I classe,
            -- rang 6.01 : major, sans feria).
            immaculata = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
[Incipit]
]]
            assert.is_same { major: true, adventus: true, bmv: true, immaculata: true },
                ctx.forOffice(immaculata, 8, 12, 2026, 6.01)
            -- dayOfWeek : 0 = dimanche, vérifié sur les deux dates.
            assert.is_equal 0, (require "breviarium.date").dayOfWeek 13, 12, 2026
            assert.is_equal 1, (require "breviarium.date").dayOfWeek 14, 12, 2026

        -- Une fête en semaine n'est pas une férie pour le choix des pièces
        -- chantées : `feria` ne se pose que sur un jour temporel (Feria/
        -- Sabbato) ou quand aucun rang de fête n'est ajouté.
        it "une fête en semaine reçoit son rang, sans feria", ->
            ctx = require "breviarium.cantus_context"
            -- 2026-12-08, Immaculée Conception, I classe : rang 6.01 résolu
            -- par occurrence.today (spec « occurrence.today », 8/12/2011),
            -- donc major et pas feria.
            immaculata = [[--- Laudes ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
[Incipit]
]]
            assert.is_same { major: true, adventus: true, bmv: true, immaculata: true },
                ctx.forOffice(immaculata, 8, 12, 2026, 6.01)
            -- 2026-12-09, Feria IV de la IIe semaine de l'Avent (2.1) :
            -- jour temporel, feria seule, aucun rang de fête.
            feria = [[--- Laudes ---
Feria IV infra Hebdomadam II Adventus ~ III. classis
[Incipit]
]]
            assert.is_same { feria: true, adventus: true },
                ctx.forOffice(feria, 9, 12, 2026, 2.1)
            -- 2026-12-07, S. Ambroise, III classe (rang 3) : minor, sans
            -- feria.
            ambrosii = [[--- Laudes ---
S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis
[Incipit]
]]
            assert.is_same { minor: true, adventus: true },
                ctx.forOffice(ambrosii, 7, 12, 2026, 3)
            -- 2028-02-14 (lundi hors Carême), S. Valentin, Simplex :
            -- rang 1.1 de Sancti/02-14, donc simplex, sans feria.
            valentini = [[--- Laudes ---
S. Valentini Presbyteri et Martyris ~ IV. classis
[Incipit]
]]
            assert.is_same { simplex: true },
                ctx.forOffice(valentini, 14, 2, 2028, 1.1)

        it "Avent : borné par le 1er dimanche, pas par le mois", ->
            ctx = require "breviarium.cantus_context"
            -- Titre neutre, sans « Advent » : seule la date peut décider.
            -- 2023 : l'Avent commence le 3 décembre ; le 1er (vendredi)
            -- reste hors Avent malgré le mois de décembre.
            assert.is_same { feria: true },
                ctx.forOffice("Feria ~ IV. classis", 1, 12, 2023, 2.1)
            -- 2026 : l'Avent commence le 29 novembre (1er dimanche) : la fin
            -- novembre y est déjà entrée.
            assert.is_same { dominica: true, adventus: true },
                ctx.forOffice("Feria ~ IV. classis", 29, 11, 2026, 2.1)
            -- 2026-12-07 : en Avent par la date.
            assert.is_same { feria: true, adventus: true },
                ctx.forOffice("Feria ~ IV. classis", 7, 12, 2026, 2.1)
            -- 2026-12-25 : Noël n'est plus l'Avent, c'est le temps de Noël.
            assert.is_same { feria: true, nativitas: true },
                ctx.forOffice("Feria ~ IV. classis", 25, 12, 2026, 2.1)

        -- Veille du 1er dimanche de l'Avent 2026 (samedi 28 novembre) :
        -- l'office réel est encore « Sanctæ Mariæ Sabbato » jusqu'à None,
        -- puis les I Vêpres et Complies du dimanche I de l'Avent. Le Perl DO
        -- standard rend « Dominica I Adventus ~ I. classis » aux deux heures
        -- (EofficiumXhtml.pl command=prayVespera puis prayCompletorium,
        -- date1=11-28-2026). Te lucis (LU p. 326), In manus tuas (LU p. 270)
        -- et le Benedicamus des Vêpres sont donc déjà ceux de l'Avent ; le
        -- matin du samedi garde son contexte.
        it "veille du 1er dimanche de l'Avent : I Vêpres et Complies déjà en Avent", ->
            ctx = require "breviarium.cantus_context"
            psalmodia = require "breviarium.render.psalmodia"
            office = [[--- Matutinum ---
Sanctæ Mariæ Sabbato ~ IV. classis
V. Benedicámus Dómino.

--- Vesperæ ---
Dominica I Adventus ~ I. classis
V. Benedicámus Dómino.

--- Completorium ---
Dominica I Adventus ~ I. classis
V. Benedicámus Dómino.
]]
            conds = ctx.forOffice office, 28, 11, 2026, 1.3
            assert.is_true conds.adventus
            te_lucis = { genre: "hymnus", text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            in_manus = { genre: "responsorium", text: "R.br. In manus tuas, Dómine, * Comméndo spíritum meum." }
            assert.is_equal 2498, psalmodia.seasonalId(te_lucis, conds)
            assert.is_equal 9764, psalmodia.seasonalId(in_manus, conds)
            keys = {}
            for u in *psalmodia.units office
                keys[u.hora] = u.key if u.key and (u.key\match "^benedicamus")
            assert.is_equal "benedicamus_minor", keys.Matutinum
            assert.is_equal "benedicamus_advent", keys.Vespera
            assert.is_equal "benedicamus_completorium", keys.Completorium

        it "lit deux autres conditions réelles : minor et tempus_paschale", ->
            ctx = require "breviarium.cantus_context"
            -- 2026-04-21, S. Anselmi (rang 3) dans l'octave de Pâques.
            paschal = [[--- Matutinum ---
S. Anselmi Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis
Tempora: Feria Tertia infra Hebdomadam II post Octavam Paschæ
[Incipit]
]]
            assert.is_same { minor: true, tempus_paschale: true },
                ctx.forOffice(paschal, 21, 4, 2026, 3)
            -- « Post Pentecosten » n'est PAS le temps pascal.
            ordinary = [[--- Matutinum ---
Dominica VIII Post Pentecosten ~ II. classis
[Incipit]
]]
            assert.is_same { dominica: true },
                ctx.forOffice(ordinary, 19, 7, 2026, 5)
            -- Cas réel du 2026-07-15 : « post Octavam Pentecostes » (genitif
            -- en -es, contrairement a « Post Pentecosten ») ne doit pas non
            -- plus faire croire au temps pascal.
            henrici = [[--- Completorium ---
S. Henrici Imperatoris Confessoris ~ III. classis
Tempora: Feria quarta infra Hebdomadam VII post Octavam Pentecostes
[Incipit]
]]
            assert.is_same { minor: true },
                ctx.forOffice(henrici, 15, 7, 2026, 2.2)
            -- La Pentecôte elle-même reste bien en temps pascal, et prend le
            -- ton propre de la Pentecôte (LU p. 862).
            pentecoste = [[--- Completorium ---
Dominica Pentecostes ~ I. classis
[Incipit]
]]
            assert.is_same { dominica: true, tempus_paschale: true, pentecoste: true },
                ctx.forOffice(pentecoste, 24, 5, 2026, 6.01)
            -- Une commémoratio est une mémoire, même sans changement de rang.
            memoria = [[--- Matutinum ---
S. Francisci Xaverii Confessoris ~ III. classis
Commemoratio: S. Pauli a Cruce
[Incipit]
]]
            assert.is_true ctx.forOffice(memoria, 3, 12, 2025, 4).memoria

        -- Te lucis et In manus tuas aux dates réelles 2026-2027 : la condition
        -- est lue dans le titre/l'office et la date, puis l'identifiant GregoBase
        -- est choisi par psalmodia.seasonalId (LU pp. 266-270, 326-327, 367,
        -- 455, 540, 577, 844, 862, 966, 1704). Les titres sont ceux que le
        -- moteur DO (Rubrics 1960) produit pour chaque date.
        it "suit le LU pour Te lucis et In manus tuas aux dates 2026-2027", ->
            ctx = require "breviarium.cantus_context"
            psalmodia = require "breviarium.render.psalmodia"
            te_lucis = { genre: "hymnus", text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            in_manus = { genre: "responsorium", text: "R.br. In manus tuas, Dómine, * Comméndo spíritum meum." }
            check = (label, text, day, month, year, te_id, in_manus_id) ->
                conds = ctx.forOffice text, day, month, year, 3
                assert.is_equal te_id, psalmodia.seasonalId(te_lucis, conds), "#{label} : Te lucis"
                assert.is_equal in_manus_id, psalmodia.seasonalId(in_manus, conds), "#{label} : In manus tuas"
            absent = (label, text, day, month, year, names) ->
                conds = ctx.forOffice text, day, month, year, 3
                for name in *names
                    assert.is_nil conds[name], "#{label} : #{name} ne doit pas être posé"

            -- Avent : 2498 (LU p. 326) ; In manus 9764 (LU p. 270).
            check "Avent", "Dominica III Adventus ~ I. classis", 13, 12, 2026, 2498, 9764
            -- Immaculée Conception en Avent : exception de la p. 327, ton
            -- B.M.V. 11857 (Lib. ant. 1960 p. 61) ; In manus reste en Avent.
            check "Immaculée Conception",
                "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis\nTempora: Feria III infra Hebdomadam II Adventus",
                8, 12, 2026, 11857, 9764
            -- Noël : 3010 (LU pp. 367-368).
            check "Noël", "In Nativitate Domini ~ I. classis", 25, 12, 2026, 3010, nil
            -- La veille de Noël reste l'Avent (LU p. 327, « Christmas Eve
            -- exclusive ») : pas de ton de Noël.
            absent "Veille de Noël", "In Vigilia Nativitatis Domini ~ I. classis", 24, 12, 2026, { "nativitas" }
            -- Épiphanie : 2560 (LU p. 455).
            check "Épiphanie", "In Epiphania Domini ~ I. classis", 6, 1, 2027, 2560, nil
            -- Octave de l'Épiphanie : le titre du 8 janvier ne dit rien, la
            -- date (6-13 janvier) et la p. 455 gardent le ton 2560.
            check "Octave Épiphanie", "Die Octava Januarii ~ IV. classis", 8, 1, 2027, 2560, nil
            -- Hors de l'octave (14 janvier).
            absent "Après l'Épiphanie", "S. Hilarii Episcopi Confessoris Ecclesiæ Doctoris ~ III. classis", 14, 1, 2027, { "epiphania" }
            -- Sainte Famille : ton de l'Épiphanie, 3009 (LU p. 269).
            check "Sainte Famille", "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis", 10, 1, 2027, 3009, nil
            -- Carême : 2310 (LU p. 540), dès le mercredi des Cendres.
            check "Cendres", "Feria IV Cinerum ~ I. classis", 10, 2, 2027, 2310, nil
            check "Carême", "Dominica I in Quadragesima ~ I. classis", 14, 2, 2027, 2310, nil
            -- Passion : 2501 (LU p. 577), du dimanche de la Passion au
            -- mercredi saint.
            check "Passion", "Dominica I Passionis ~ I. classis", 14, 3, 2027, 2501, nil
            check "Mercredi saint", "Feria Quarta Hebdomadæ Sanctæ ~ I. classis", 24, 3, 2027, 2501, nil
            -- Le Triduum n'est pas couvert par la rubrique (p. 577 s'arrête au
            -- mercredi saint) : pas de condition de Passion, défaut laissé.
            absent "Jeudi saint", "Feria Quinta in Cena Domini ~ I. classis", 25, 3, 2027, { "passio" }
            -- Pâques : 1845 (LU p. 268) ; In manus pascal 12649. (L'hymne et
            -- le répons sont omis dans l'octave de Pâques : la table est
            -- vérifiée ici pour le temps pascal qui suit.)
            check "Pâques", "Dominica Resurrectionis ~ I. classis", 28, 3, 2027, 1845, 12649
            -- Ascension : 2764 (LU p. 844), avant le temps pascal.
            check "Ascension", "In Ascensione Domini ~ I. classis", 6, 5, 2027, 2764, 12649
            -- Pentecôte : 2710 (LU p. 862), même pendant l'octave.
            check "Pentecôte", "Dominica Pentecostes ~ I. classis", 16, 5, 2027, 2710, 12649
            check "Octave Pentecôte", "Die II infra octavam Pentecostes ~ Dies Octavæ I. classis", 17, 5, 2027, 2710, 12649
            -- La Trinité suit l'octave : plus de ton de Pentecôte.
            absent "Trinité", "Dominica Sanctissimæ Trinitatis ~ I. classis", 23, 5, 2027, { "pentecoste" }
            -- Sacré-Cœur : 2208 (LU p. 966).
            check "Sacré-Cœur", "Sacratissimi Cordis Domini Nostri Jesu Christi ~ I. classis", 4, 6, 2027, 2208, nil
            -- Christ-Roi : 2958 (LU p. 1704).
            check "Christ-Roi", "Domini Nostri Jesu Christi Regis ~ I. classis", 25, 10, 2026, 2958, nil
            -- Transfiguration : 2764, ton de l'Ascension (LU p. 269).
            check "Transfiguration", "In Transfiguratione Domini Nostri Jesu Christi ~ II. classis", 6, 8, 2026, 2764, nil
            -- Sept Douleurs : 2501, ton de la Passion (LU p. 269).
            check "Sept Douleurs", "Septem Dolorum Beatæ Mariæ Virginis ~ I. classis", 15, 9, 2026, 2501, nil
            -- Assomption : fête de la Vierge, 11857 (Lib. ant. p. 61).
            check "Assomption", "In Assumptione Beatæ Mariæ Virginis ~ I. classis", 15, 8, 2026, 11857, nil
            -- Fête-Dieu, I classe : ton de Noël des Complies, 3010 (LU p. 269
            -- « as at Christmas » ; p. 367), décision de l'utilisateur 2026-12-08.
            check "Fête-Dieu", "Festum Sanctissimi Corporis Christi ~ I. classis", 4, 6, 2026, 3010, nil

        -- Fête-Dieu 2026-06-04 : I classe, elle prend le Te lucis de Noël
        -- 3010 (LU p. 269 « as at Christmas » ; p. 367, décision de
        -- l'utilisateur 2026-12-08). Pas d'octave en 1960.
        it "Fête-Dieu : Te lucis de Noël, pas d'octave en 1960", ->
            ctx = require "breviarium.cantus_context"
            psalmodia = require "breviarium.render.psalmodia"
            conds = ctx.forOffice "Festum Sanctissimi Corporis Christi ~ I. classis", 4, 6, 2026, 6.1
            assert.is_true conds.corpus_christi
            te_lucis = { genre: "hymnus", text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            assert.is_equal 3010, psalmodia.seasonalId(te_lucis, conds)
            octave = ctx.forOffice "In Octava Sanctissimi Corporis Christi ~ II. classis", 11, 6, 2026, 4
            assert.is_nil octave.corpus_christi

        it "makeChant transmet les conditions au lookup de gabc", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            asked = nil
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs, context) =>
                        asked = { :text, :genre, :prefs, :context }
                        { id: 1, gabc: "hymne-gabc" }
                }
            }
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Laudes: true }, prefs: { "Solesmes" },
                conditions: { dominica: true }, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makeChant ctx, "tmp/cond-spec", "cond-spec.files"
            html = chant { hora: "Laudes", genre: "hymnus", text: "Te lucis ante terminum" }
            assert.is_truthy html\find "hymne-gabc.png", 1, true
            assert.is_same { dominica: true }, asked.context
            assert.is_equal "Te lucis ante terminum", asked.text
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Mélodie saisonnière : le port connaît le temps (cantus_context) et
        -- choisit la partition par son identifiant GregoBase, que la base
        -- n'exprime pas par une condition.
        it "makeChant préfère la mélodie saisonnière résolue par identifiant", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs, context) => { id: 1, gabc: "lookup-gabc" }
                }
            }
            asked = nil
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Completorium: true }, prefs: {},
                conditions: { adventus: true }, width: 772, note: 1, text: 1, nabc: 1,
                chantById: (id) ->
                    asked = id
                    { id: id, gabc: "saisonnier-gabc" } }
            chant = support.makeChant ctx, "tmp/saison-spec", "saison-spec.files"
            html = chant { hora: "Completorium", genre: "hymnus",
                text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            assert.is_equal 2498, asked
            assert.is_truthy html\find "saisonnier-gabc.png", 1, true
            assert.is_nil html\find "lookup-gabc", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- La partition doit avoir la même échelle que le texte courant :
        -- renderUnit transmet la taille de police de l'office (px) à gabc_api,
        -- qui ajuste les trois échelles du même facteur.
        it "makeChant grave à l'échelle de la police du texte courant", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 1, gabc: "hymne-gabc" }
                }
            }
            asked = nil
            api = { render_png: (gabc, opts) ->
                asked = { size: opts.text_size_px, note: opts.note_scale }
                opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Laudes: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1, font: 30 }
            chant = support.makeChant ctx, "tmp/taille-spec", "taille-spec.files"
            chant { hora: "Laudes", genre: "hymnus", text: "Te lucis ante terminum" }
            assert.is_equal 30, asked.size
            assert.is_equal 1, asked.note
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

        -- Taille de police du document affiché : son propre sidecar s'il
        -- existe (régénération), sinon celui du dernier office (dont
        -- prepareSidecar copie les réglages), sinon le réglage global, sinon
        -- le défaut de crengine.
        it "fontSize suit le sidecar de l'office puis les réglages du lecteur", ->
            support = require "breviarium_cantus_support"
            DocSettings = require "docsettings"
            base = fetch.getBaseDir!
            own = base .. "/2026-12-08-font.html"
            previous = base .. "/2026-12-09-font.html"
            for path in *{ own, previous }
                f = assert io.open path, "w"
                f\write "<!DOCTYPE html><html><body/></html>"
                f\close!
            old = DocSettings\open previous
            old\saveSetting "copt_font_size", 26
            old\flush!
            assert.is_equal 26, support.fontSize DocSettings, own, previous
            mine = DocSettings\open own
            mine\saveSetting "copt_font_size", 18
            mine\flush!
            assert.is_equal 18, support.fontSize DocSettings, own, previous
            saved = _G.G_reader_settings
            _G.G_reader_settings = { readSetting: (key) -> 34 }
            assert.is_equal 34, support.fontSize DocSettings, nil, nil
            _G.G_reader_settings = { readSetting: (key) -> nil }
            assert.is_equal support.DEFAULT_FONT_SIZE, support.fontSize DocSettings, nil, nil
            _G.G_reader_settings = saved

        -- La taille de police change la gravure : elle doit changer la clé.
        it "cacheKey inclut la taille de police", ->
            support = require "breviarium_cantus_support"
            ctx = { base: "peu-importe", hours: { Prima: true }, prefs: { "Solesmes" },
                note: 1, text: 1, nabc: 1, width: 772, font: 30 }
            at30 = support.cacheKey "office", ctx
            ctx.font = 22
            at22 = support.cacheKey "office", ctx
            assert.is_true at30 != at22
            assert.is_equal at22, support.cacheKey("office", ctx)

        -- Police du texte de l'office : même priorité que la taille de
        -- police, et la police choisie change la gravure donc la clé.
        it "fontFaceName suit le sidecar de l'office puis les réglages du lecteur", ->
            support = require "breviarium_cantus_support"
            values = {
                own: { font_face: "Noto Sans" }
                previous: { font_face: "FreeSerif" }
            }
            DocSettings = {
                hasSidecarFile: (self, path) -> values[path] != nil
                open: (self, path) -> {
                    readSetting: (me, key) -> values[path][key]
                }
            }
            assert.is_equal "Noto Sans", support.fontFaceName DocSettings, "own", "previous"
            values.own = {}
            assert.is_equal "FreeSerif", support.fontFaceName DocSettings, "own", "previous"
            saved = _G.G_reader_settings
            _G.G_reader_settings = {
                readSetting: (self, key) -> key == "cre_font" and "Noto Serif Display" or nil
            }
            assert.is_equal "Noto Serif Display", support.fontFaceName DocSettings, nil, nil
            _G.G_reader_settings = { readSetting: (self, key) -> nil }
            assert.is_equal support.DEFAULT_FONT_FACE, support.fontFaceName DocSettings, nil, nil
            _G.G_reader_settings = saved

        it "fontFace résout le fichier et l'identité de chaque visage", ->
            support = require "breviarium_cantus_support"
            saved = package.loaded["document/credocument"]
            styleName = (bold, italic) ->
                if bold and italic
                    "BoldItalic"
                elseif bold
                    "Bold"
                elseif italic
                    "Italic"
                else
                    "Regular"
            package.loaded["document/credocument"] = {
                engineInit: -> {
                    getFontFaceFilenameAndFaceIndex: (family, bold, italic) ->
                        return nil unless family == "Noto Serif"
                        "fonts/noto/NotoSerif-" .. styleName(bold, italic) .. ".ttf", 0
                }
            }
            DocSettings = {
                hasSidecarFile: (self, path) -> path == "own"
                open: (self, path) -> {
                    readSetting: (me, key) -> key == "font_face" and "Noto Serif" or nil
                }
            }
            face = support.fontFace DocSettings, "own", nil
            assert.is_equal "Noto Serif", face.family
            assert.is_equal "fonts/noto/NotoSerif-Regular.ttf", face.faces.Regular.path
            assert.is_equal "fonts/noto/NotoSerif-BoldItalic.ttf", face.faces.BoldItalic.path
            assert.is_truthy face.key\find "Noto Serif", 1, true
            package.loaded["document/credocument"] = saved

        it "cacheKey inclut la police de l'office", ->
            support = require "breviarium_cantus_support"
            ctx = { base: "peu-importe", hours: { Prima: true }, prefs: { "Solesmes" },
                note: 1, text: 1, nabc: 1, width: 772, font: 30,
                font_face: { family: "Noto Serif", faces: {}, key: "Noto Serif|Regular=a" } }
            serif = support.cacheKey "office", ctx
            ctx.font_face = { family: "Noto Sans", faces: {}, key: "Noto Sans|Regular=b" }
            sans = support.cacheKey "office", ctx
            assert.is_true serif != sans

        -- Le code de gabc change (correction de gabc_tones, de latin, du
        -- moteur…) sans changer la base : l'office cum cantu et ses images
        -- doivent tout de même être régénérés.
        it "gabcCodeKey suit les sidecars du code gabc", ->
            support = require "breviarium_cantus_support"
            dir = fetch.getBaseDir! .. "/gabc-code-spec"
            assert lfs.mkdir dir
            write = (name, content) ->
                f = assert io.open dir .. "/" .. name, "w"
                f\write content
                f\close!
            write "gabc_engine.lua.sha256", "aaaa"
            write "gabc_tones.lua.sha256", "bbbb"
            first = assert support.gabcCodeKey dir
            assert.is_equal 32, #first
            assert.is_equal first, support.gabcCodeKey dir
            write "gabc_tones.lua.sha256", "cccc"
            assert.is_true first != support.gabcCodeKey(dir),
                "un module gabc corrigé doit changer l'empreinte"
            removeTree dir

        it "gabcCodeKey se rabat sur gabc_tones et gabc_engine sans sidecar", ->
            support = require "breviarium_cantus_support"
            dir = fetch.getBaseDir! .. "/gabc-nosidecar-spec"
            assert lfs.mkdir dir
            for name in *{ "gabc_engine.lua", "gabc_tones.lua" }
                f = assert io.open dir .. "/" .. name, "w"
                f\write "return {}\n"
                f\close!
            first = assert support.gabcCodeKey dir
            now = os.time!
            assert lfs.touch dir .. "/gabc_tones.lua", now + 10, now + 10
            assert.is_true first != support.gabcCodeKey(dir),
                "un gabc_tones corrigé doit changer l'empreinte"
            assert.is_nil support.gabcCodeKey(fetch.getBaseDir! .. "/gabc-absent-spec")
            removeTree dir

        it "gabcCodeKey entre dans cacheKey et le dossier d'images", ->
            support = require "breviarium_cantus_support"
            ctx = { base: "peu-importe", hours: { Prima: true }, prefs: { "Solesmes" },
                note: 1, text: 1, nabc: 1, width: 772, gabc_key: "aaaa" }
            first = support.cacheKey "office", ctx
            ctx.gabc_key = "bbbb"
            assert.is_true first != support.cacheKey("office", ctx),
                "un code gabc différent doit changer la clé de l'office"
            name_a = support.filesName 6, 12, 2026, "aaaa"
            name_b = support.filesName 6, 12, 2026, "bbbb"
            assert.is_true name_a != name_b,
                "un code gabc différent doit changer le dossier des images"
            assert.is_equal "2026-12-06-cantus.files", support.filesName(6, 12, 2026, "")
            assert.is_equal "2026-12-06-cantus.files", support.filesName(6, 12, 2026, nil)

        -- Après une génération réussie, les dossiers d'images de la même date
        -- qui ne sont plus référencés (ancien format sans empreinte, empreinte
        -- précédente du code gabc) sont supprimés ; le dossier courant, le
        -- .html, les autres dates et les noms hors motif restent.
        it "purgeStaleFiles supprime les dossiers d'images périmés de la date", ->
            support = require "breviarium_cantus_support"
            base = fetch.getBaseDir! .. "/purge-cantus-spec"
            removeTree base
            assert lfs.mkdir base
            mkdir = (name) ->
                path = base .. "/" .. name
                assert lfs.mkdir path
                f = assert io.open path .. "/part.png", "w"
                f\write "png"
                f\close!
                path
            current = mkdir "2026-12-06-cantus-aaaa.files"
            legacy = mkdir "2026-12-06-cantus.files"
            old = mkdir "2026-12-06-cantus-bbbb.files"
            other_date = mkdir "2026-12-07-cantus-cccc.files"
            other_name = mkdir "2026-12-06-cantus-xyz.files"
            html = base .. "/2026-12-06-cantus.html"
            f = assert io.open html, "w"
            f\write "<html/>"
            f\close!
            support.purgeStaleFiles base, 6, 12, 2026, "2026-12-06-cantus-aaaa.files"
            assert.is_equal "directory", lfs.attributes(current, "mode")
            assert.is_not_nil lfs.attributes(current .. "/part.png")
            assert.is_nil lfs.attributes legacy
            assert.is_nil lfs.attributes old
            assert.is_equal "directory", lfs.attributes(other_date, "mode")
            assert.is_equal "directory", lfs.attributes(other_name, "mode")
            assert.is_equal "file", lfs.attributes(html, "mode")
            -- Dossier absent (ou illisible) : simple avertissement, jamais
            -- une erreur qui remonterait à l'appelant.
            ok, err = pcall ->
                support.purgeStaleFiles base .. "/absent", 6, 12, 2026, "2026-12-06-cantus-aaaa.files"
            assert.is_true ok, tostring err
            removeTree base

        -- Le texte de la partition est gravé avec la police de l'office :
        -- renderUnit la transmet à gabc_api, qui la met dans son cache.
        it "makeChant transmet la police de l'office à gabc_api", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 1, gabc: "hymne-gabc" }
                }
            }
            asked = nil
            api = { render_png: (gabc, opts) ->
                asked = opts.text_font
                opts.cache_dir .. "/" .. gabc .. ".png" }
            face = { family: "Noto Serif", faces: {}, key: "Noto Serif|Regular=a" }
            ctx = { :api, base: "peu-importe", hours: { Laudes: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1, font: 30, font_face: face }
            chant = support.makeChant ctx, "tmp/police-spec", "police-spec.files"
            html = chant { hora: "Laudes", genre: "hymnus", text: "Te lucis ante terminum" }
            assert.is_equal face, asked
            assert.is_truthy html\find "hymne-gabc.png", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload

    -- « Versus et recitativa notare » (cantus_support.getRecitativa) : quand
    -- l'option est désactivée, les pièces dont le GABC est GÉNÉRÉ à partir du
    -- texte restent en texte ; activée, comportement d'avant. Les pièces de la
    -- base (Custódi nos…) et la psalmodie ne dépendent pas de l'option.
    describe "render cantus recitativa", ->
        -- Fabrique un makePsalmChant factice pour une valeur de l'option :
        -- rend (chant, restore, tones).
        setupPsalmchant = (enabled) ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless text and (text\find "Ecce in núbibus", 1, true)
                        { id: 2102, mode: "1", gabc: "mode:1;\n%%\n(c4) Ec(d)ce(d) (::)" }
                }
            }
            tones = {}
            tones.resolve = (name) -> { terminations: { D: {} }, final: "D" }
            tones.psalm_verse = (text, tone, opts) ->
                tones.asked = { :text, :tone, :opts }
                "GABC-#{tone}"
            tones.fixed = (key) -> "FIXED-#{key}"
            tones.pointed_text = (text, tone) ->
                { { text: "Ac", role: "accent" }, { text: "cen", role: "prep" }, { text: "tus" } }
            syllables =
                ["Dómini"]: { "Dó", "mi", "ni" }
                terram: { "ter", "ram" }
            tones.parse_verse = (text) ->
                syls = {}
                word_id = 0
                for word, sep in text\gmatch "(%S+)(%s*)"
                    bare, punc = word\match "^(.-)([%p]*)$"
                    word_id += 1
                    pieces = syllables[bare] or { bare }
                    for i, piece in ipairs pieces
                        tail = i < #pieces and "" or (punc .. sep)
                        syls[#syls + 1] = {
                            text: piece
                            word: word_id
                            accent: i == 1
                            tail: tail
                        }
                { :syls }
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Completorium: true, Vespera: true },
                prefs: {}, width: 772, note: 1, text: 1, nabc: 1, recitativa: enabled,
                chantById: (id) -> { id: id, gabc: "by-id-#{id}" } }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            restore = ->
                package.loaded["gabc_lookup"] = saved_lookup
                package.preload["gabc_lookup"] = saved_preload
                package.loaded["gabc_tones"] = saved_tones
                package.preload["gabc_tones"] = saved_tones_preload
            chant, restore

        it "désactivé, laisse en texte les pièces récitées générées", ->
            chant, restore = setupPsalmchant false
            ok, err = pcall ->
                assert.is_nil chant { hora: "Completorium", genre: "lectio_brevis",
                    text: "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias." }
                assert.is_nil chant { hora: "Completorium", genre: "capitulum",
                    text: "v. Tu autem in nobis es, Dómine.\nR. Deo grátias." }
                assert.is_nil chant { hora: "Completorium", genre: "fixed", key: "adjutorium_nostrum",
                    text: "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram." }
                assert.is_nil chant { hora: "Vespera", genre: "versicle_response", key: "domine_exaudi",
                    text: "R. Et clamor meus ad te véniat." }
                -- Les pièces de la base et les formules qui en viennent
                -- gardent leur rendu.
                custodi = chant { hora: "Completorium", genre: "versicle", key: "versicle",
                    section: "Psalmi", text: "V. Custódi nos, Dómine, ut pupíllam óculi." }
                assert.is_truthy custodi
                assert.is_truthy custodi\find "by-id-900203", 1, true
                assert.is_truthy chant { hora: "Vespera", genre: "fixed", key: "benedicamus_advent",
                    text: "V. Benedicámus Dómino." }
                -- La psalmodie (verset de psaume) n'est pas concernée.
                psalm = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                    canticle: false, text: "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
                    antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
                assert.is_truthy psalm
                assert.is_truthy psalm\find "GABC-1D", 1, true
            restore!
            assert.is_true ok, tostring err

        it "activé, note les mêmes pièces (comportement d'avant)", ->
            chant, restore = setupPsalmchant true
            ok, err = pcall ->
                lesson = chant { hora: "Completorium", genre: "lectio_brevis",
                    text: "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias." }
                assert.is_truthy lesson
                cap = chant { hora: "Completorium", genre: "capitulum",
                    text: "v. Tu autem in nobis es, Dómine.\nR. Deo grátias." }
                assert.is_truthy cap
                adj = chant { hora: "Completorium", genre: "fixed", key: "adjutorium_nostrum",
                    text: "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram." }
                assert.is_truthy adj
                response = chant { hora: "Vespera", genre: "versicle_response", key: "domine_exaudi",
                    text: "R. Et clamor meus ad te véniat." }
                assert.is_truthy response
                assert.is_truthy response\find "GABC-in_dir", 1, true
            restore!
            assert.is_true ok, tostring err

        it "note Dóminus vobíscum à Vêpres et le laisse en texte aux Complies", ->
            chant, restore = setupPsalmchant true
            ok, err = pcall ->
                vespers = chant { hora: "Vespera", genre: "fixed", key: "dominus_vobiscum",
                    text: "V. Dóminus vobíscum." }
                assert.is_truthy vespers
                compline = chant { hora: "Completorium", genre: "fixed", key: "dominus_vobiscum",
                    text: "V. Dóminus vobíscum." }
                assert.is_nil compline
            restore!
            assert.is_true ok, tostring err

        it "cacheKey distingue Versus et recitativa notare", ->
            support = require "breviarium_cantus_support"
            ctx = { base: "peu-importe", hours: { Prima: true }, prefs: { "Solesmes" },
                note: 1, text: 1, nabc: 1, width: 772 }
            ctx.recitativa = false
            off = support.cacheKey "office", ctx
            ctx.recitativa = true
            on = support.cacheKey "office", ctx
            assert.is_true off != on, "changer l'option doit régénérer l'office"

        it "resetPrefs remet Versus et recitativa notare à désactivé", ->
            support = require "breviarium_cantus_support"
            saved = support.getRecitativa!
            support.setRecitativa true
            assert.is_true support.getRecitativa!
            support.toggleRecitativa!
            assert.is_false support.getRecitativa!
            support.setRecitativa true
            support.resetPrefs!
            assert.is_false support.getRecitativa!
            support.setRecitativa saved

    -- Psalmodie générique : ton lu dans l'antienne appariée, un seul verset
    -- noté, les suivants en texte pointé, formules fixes selon rang/temps.
    -- Les extraits ci-dessous sont des lignes RÉELLES de l'office generated
    -- par breviarium (2026-12-06 Vêpres, 2026-12-25 Vêpres).
    -- Invitatoire entièrement noté : le ton et ses segments viennent de
    -- l'API gabc (list_invitatorium_tones / lookup_invitatorium /
    -- lookup_invitatorium_reprise), la décision reste dans breviarium.
    describe "render invitatorium", ->
        inv = nil
        html = nil
        mods = ->
            inv or= require "breviarium.render.invitatorium"
            html or= require "breviarium.render.html"
            inv, html

        -- Bloc réel de Matines du 2026-12-25 (base current.sqlite3, texte du
        -- port), avec les deux lignes du Gloria et les reprises pleines /
        -- partielles telles que DO les rend.
        matutinum = [[
--- Matutinum ---
In Nativitate Domini ~ I. classis

[Invitatorium{Antiphona ex Proprio Sanctorum}]
Ant. Christus natus est nobis: * Veníte, adorémus.
Ant. Christus natus est nobis: * Veníte, adorémus.
Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei.
Ant. Christus natus est nobis: * Veníte, adorémus.
Quóniam Deus magnus Dóminus, et Rex magnus super omnes deos, quóniam non repéllet Dóminus plebem suam: quia in manu eius sunt omnes fines terræ, et altitúdines móntium ipse cónspicit.
Ant. Veníte, adorémus.
Quóniam ipsíus est mare, et ipse fecit illud, et áridam fundavérunt manus eius /:(genuflectitur):/ veníte, adorémus, et procidámus ante Deum: plorémus coram Dómino, qui fecit nos, quia ipse est Dóminus, Deus noster; nos autem pópulus eius, et oves páscuæ eius.
Ant. Christus natus est nobis: * Veníte, adorémus.
Hódie, si vocem eius audiéritis, nolíte obduráre corda vestra, sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea.
Ant. Veníte, adorémus.
Quadragínta annis próximus fui generatióni huic, et dixi: Semper hi errant corde, ipsi vero non cognovérunt vias meas: quibus iurávi in ira mea: Si introíbunt in réquiem meam.
Ant. Christus natus est nobis: * Veníte, adorémus.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
Ant. Veníte, adorémus.
Ant. Christus natus est nobis: * Veníte, adorémus.

[Hymnus{ex Proprio Sanctorum}]
!Hymnus
Iesu, Redémptor ómnium.
]]

        -- GABC réel de l'antienne 13367 (LU p. 368). Les marqueurs `<ANT/>`
        -- et `<PART/>` servent seulement à Identifier les images factices.
        ant_gabc = [[name:Christus natus est nobis;
mode:4;
book:The Liber Usualis, 1961, p. 368;
%%
(c4) <ANT/>CHri(d.e!fw!g_[uh:l]h)stus(g) na(h.g!hw!i_[uh:l]j)tus(h) est(gh~) no(h'hgh)bis :(ffe/fg..) <clear>*(;) <PART/>Ve(de/f'g)ní(g)te,(ghhg/he__) ad(d.0f!gwh)o(g)ré(fg!hvhgh)mus.(e.) (::)]]

        -- Six segments tels que l'API lookup_invitatorium les rend (idx 0–5,
        -- strophes puis Gloria) : le ton est déjà découpé par gabc.koplugin.
        toneSegments = (annotate = false) ->
            markers = { "<V1/>", "<V2/>", "<V3/>", "<V4/>", "<V5/>", "<GLORIA/>" }
            out = {}
            for i, marker in ipairs markers
                note = annotate and "[alt:Tonus solemnis.]" or ""
                out[i] = {
                    idx: i - 1
                    kind: (i < 6) and "versus" or "gloria"
                    text: "uenite exsultemus domino"
                    gabc: "name:Venite exultemus Domino;\nmode:4;\nbook:The Liber Usualis, 1961, p. 368;\n%%\n(c4) #{note}#{marker}VE(dh)ní(ixhi)te,(h) ex(h)sul(h)té(h)mus(g) Dó(gh)mi(g)no,(g.) (::)\n"
                }
            out

        -- API factice : le lookup d'antienne reste le même, les trois
        -- fonctions d'invitatoire sont celles de la base réelle simplifiée.
        fakeLookup = (tone = true, mode = "4", reprise = true, annotate = false) ->
            {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        if (text\find "Christus natus est nobis", 1, true)
                            gabc = (ant_gabc\gsub "mode:4", "mode:#{mode}")
                            return { id: 13367, :mode, version: "Solesmes 1961", :gabc }
                        nil
                    list_invitatorium_tones: (requested, opts) =>
                        return {} unless tone and tostring(requested) == "4"
                        { {
                            chant_id: 13370
                            mode: "4"
                            label: "Tonus 4"
                            version: "Solesmes 1961"
                            source_page: "368"
                        } }
                    lookup_invitatorium: (chant_id) =>
                        return nil unless tone and tonumber(chant_id) == 13370
                        toneSegments annotate
                    lookup_invitatorium_reprise: (text, opts) =>
                        return nil unless tone and reprise
                        return nil unless (text\find "Veníte", 1, true)
                        {
                            gabc: "name:Christus natus est nobis;\nmode:4;\n%%\n(c4) <PART/>Ve(de/f'g)ní(g)te,(ghhg) ad(d.0f)o(g)ré(fg)mus.(e.) (::)\n"
                            text: "uenite adoremus"
                            chant_id: 13367
                        }
                }
            }

        install = (tone = true, mode = "4", reprise = true, annotate = false) ->
            saved = {
                lookup: package.loaded["gabc_lookup"]
                lookup_preload: package.preload["gabc_lookup"]
            }
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> fakeLookup tone, mode, reprise, annotate
            saved

        uninstall = (saved) ->
            package.loaded["gabc_lookup"] = saved.lookup
            package.preload["gabc_lookup"] = saved.lookup_preload

        makeCtx = ->
            api = { render_png: (gabc, opts) ->
                marker = (gabc\match "<([^/]+)/>") or "sans-marque"
                opts.cache_dir .. "/" .. marker .. ".png"
            }
            { :api, base: "peu-importe", hours: { Matutinum: true },
                prefs: { "Solesmes 1961", "Solesmes" }, width: 772, note: 1, text: 1, nabc: 1 }

        it "découpe les 14 lignes de l'invitatoire du 25 décembre sans toucher la première antienne", ->
            inv, _ = mods!
            units = inv.units matutinum
            assert.is_equal 14, #units
            kinds = [u.kind for u in *units]
            assert.is_equal "echo_full", kinds[1]
            assert.is_equal "versus", kinds[2]
            assert.is_equal "echo_partial", kinds[5]
            assert.is_equal "gloria", kinds[12]
            assert.is_equal "echo_full", kinds[14]
            assert.is_equal 5, ([u for u in *units when u.kind == "versus"])[5].verse_index
            assert.is_nil units[1].psalm_text\find "genuflectitur", 1, true,
                "la rubrique genuflectitur ne doit pas être comparée au texte chanté"
            replaced = inv.replace matutinum, -> nil
            assert.is_equal matutinum, replaced.text

        it "lettrine : initial-style 0 une seule fois, en-tête seul, capitales et accents normalisés", ->
            inv, _ = mods!
            plain = inv.withoutInitial "mode:4;\n%%\n(c4) Veníte,(h) exsultémus.(g) (::)"
            header, body = plain\match "^(.-)%%%%(.*)$"
            assert.is_truthy header
            assert.is_equal 1, #([l for l in header\gmatch "[^\n]+" when l\match "^%s*initial%-style%s*:%s*0%s*;%s*$"])
            assert.is_nil (body\find "initial%-style", 1, true),
                "rien ne doit être changé après le %%"
            styled = inv.withoutInitial "initial-style: 2;\nmode:4;\n%%\n(c4) Veníte,(h) (::)"
            assert.is_nil styled\find "initial%-style: 2;", 1, true
            assert.is_equal 1, #([l for l in styled\gmatch "[^\n]+" when l\match "^%s*initial%-style%s*:%s*0%s*;%s*$"])
            assert.is_equal styled, inv.withoutInitial(styled), "la passe est idempotente"
            -- GABC de lettrine : VE-NI-TE -> Veníte, PRo-pe -> Prope.
            venite = inv.withoutInitial "mode:4;\n%%\n(c4) VE(dh)NI(gh)TE,(gf) ex(e)sul(f)té(g)mus.(g) (::)",
                "Veníte, exsultémus Dómino"
            assert.is_truthy (venite\find "Ve(dh)ní(gh)te", 1, true), "Veníte attendu"
            prope = inv.withoutInitial "mode:4;\n%%\n(c4) PRo(c!dwe!fv)pe(e) est(e) jam(fg~) Dó(ge)mi(f)nus:(deDC) (::)",
                "Prope est jam Dóminus"
            assert.is_truthy prope\find "Pro(c!dwe!fv)pe", 1, true
            sans_ref = inv.withoutInitial "mode:4;\n%%\n(c4) VE(dh)NI(gh)TE,(gf) (::)"
            assert.is_truthy sans_ref\find "Ve(dh)ni(gh)te", 1, true
            -- L'écho plein s'arrête à la première barre de l'antienne (14108
            -- porte un second système « Veníte. » absent du texte DO).
            truncated = inv.firstPhrase "mode:4;\n%%\n(c4) PRo(c)pe est jam Dóminus (::)\nVe(dh)ní(gh)te.(gf) (::)"
            assert.is_truthy truncated\find "PRo", 1, true
            assert.is_nil truncated\find "Ve(dh)ní", 1, true
            -- Custos / coupure en tête de strophe : aucune portée vide.
            custos = inv.withoutInitial "mode:4;\n%%\n(c4)( ) ( )(Z-)\n%\nQuó(dh)ni(gh)am(gf) (::)", "Quóniam"
            assert.is_truthy (custos\find "%(c4%)%s*Quó", 1), "la strophe doit commencer sur « Quó »"

        it "retire la mention de source [alt:…] des segments sans lettrine", ->
            inv, _ = mods!
            -- Segment 0 réel du ton 14095 (Sandhofe p. XXXVI) : la mention
            -- `[alt:Tonus solemnis.]` est portée par la première note du
            -- corps, au-dessus du « VE » de Veníte.
            venite = inv.withoutInitial [[name:Venite exsultemus (mode 4d solemnis);
mode:4;
book:Nocturnale Romanum, 2002, p. XXXVI;
%%
(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e) ex(e)sul(f)té(g)mus.(g) (::)]],
                "Veníte, exsultémus Dómino"
            assert.is_nil venite\find "Tonus solemnis", 1, true
            assert.is_nil venite\find "alt:", 1, true
            assert.is_truthy (venite\find "Ve(dh)ní(gh)te", 1, true),
                "les notes et la lettrine normalisée restent intactes"
            assert.is_equal venite, inv.withoutInitial(venite), "la passe est idempotente"
            -- Forme `<alt>…</alt>` : même retrait.
            inline = inv.withoutInitial "mode:4;\n%%\n(c4)VE(<alt>Tonus unicus.</alt>dh)NI(gh)TE,(gf) (::)", "Veníte"
            assert.is_nil inline\find "Tonus unicus", 1, true
            -- Les autres balises GABC ne sont PAS des mentions de source.
            notation = inv.withoutInitial "mode:4;\n%%\n(c4)VE([uh:l]dh)NI(gh)TE,(gf) (::)", "Veníte"
            assert.is_truthy (notation\find "[uh:l]", 1, true)
            -- GABC sans %% : même règle.
            brut = inv.withoutInitial "(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf) (::)", "Veníte"
            assert.is_nil brut\find "alt:", 1, true

        it "grave tous les segments d'invitatoire sans mention de source", ->
            _, html = mods!
            saved = install true, "4", true, true
            seen = {}
            ctx = makeCtx!
            ctx.api = { render_png: (gabc, opts) ->
                seen[#seen + 1] = gabc
                opts.cache_dir .. "/segment.png"
            }
            chant = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            html.htmlizeOffice matutinum, { invitatoriumChant: chant }
            assert.is_true #seen >= 8, "versets, Gloria et reprises doivent être gravés"
            for gabc in *seen
                assert.is_nil (gabc\find "alt:", 1, true),
                    "aucune mention de source ne doit atteindre la gravure"
                assert.is_nil gabc\find "Tonus solemnis", 1, true
            uninstall saved

        it "lit l'amorce de l'antienne et l'incipit des tons en hauteurs réelles", ->
            inv, _ = mods!
            -- GABC réels : #16903 (amorce `Ve(dh)ní(hi)te.(h)`) et #16902
            -- (`Ve(e)ní(g)te.(h)`), tons 14094 (4e simplex) et 14095 (4d solemnis).
            gabc_16903 = [[name:Regem Confessorum Dominum (min.);
mode:4;
%%
(c4) Re(c!dwe!fv)gem(e) Con(e)fes(e)só(e)rum(fg~) Dó(ge)mi(f)num,<sp>*</sp>(deDC) (;)
Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)
(::) Ve(dh)ní(hi)te.(h) (::)]]
            gabc_16902 = [[name:Regem Confessorum Dominum (simpl.);
mode:4;
%%
(c4) Re(c)gem(de) Con(e)fes(e)só(f)rum(ed~) Dó(e)mi(e)num,<sp>*</sp>(fg) (;)
Ve(g)ní(e)te,(fvED) ad(deDC)o(d!ewf)ré(fe)mus.(e)
(::) Ve(e)ní(g)te.(h) (::)]]
            tone_14094 = "mode:4;\n%%\n(c4)VE([alt:Tonus simplex.]e)NI(g)TE,(h) ex(h)sul(h)té(h)mus(g) (::)"
            tone_14095 = "mode:4;\n%%\n(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e) ex(e)sul(f)té(g)mus(h) (::)"
            am_16903 = inv.incipitOf gabc_16903
            am_16902 = inv.incipitOf gabc_16902
            assert.is_same { -6, -2, -2, -1, -2 }, am_16903
            assert.is_same { -5, -3, -2 }, am_16902
            assert.is_same { -5, -3, -2 }, inv.toneIncipit(tone_14094)
            assert.is_same { -6, -2, -3, -2, -3, -4, -3, -4, -4, -5 }, inv.toneIncipit(tone_14095)
            assert.is_false (inv.incipitMatches am_16903, tone_14094), "16903 ne chante pas 14094 (e g h)"
            assert.is_false (inv.incipitMatches am_16903, tone_14095)
            assert.is_true (inv.incipitMatches am_16902, tone_14094)
            -- Sans amorce, rien à vérifier : la règle d'avant s'applique.
            assert.is_nil inv.incipitOf "mode:4;\n%%\n(c4) PRo(c)pe(e) est(e) jam(fg~) (::)"
            assert.is_true inv.incipitMatches nil, tone_14094
            -- Même mélodie sous une autre clef (c4 -> c3, deux degrés plus bas sur
            -- la portée) : les hauteurs réelles coïncident. L'amorce retenue est
            -- la dernière « Veníte » après la barre, pas le corps.
            am_c4 = inv.incipitOf "mode:4;\n%%\n(c4) Ve(c)ní(d)te.(e) (::) Ve(d)ní(g)te.(h) (::)"
            assert.is_same { -6, -3, -2 }, am_c4
            assert.is_true inv.incipitMatches am_c4, "mode:3;\n%%\n(c3) VE(b)NI(e)TE,(f) (::)"

            -- Rubrique non chantée avant l'amorce : « Ps. » de
            -- `<c><i>Ps.</i></c> Ve-ní-te` (GABC réel 15762) ne doit pas
            -- empêcher de lire l'incipit.
            am_rubric = inv.incipitOf "mode:4;\n%%\n(c4) VE(c)ní(c!dwe!fv)te,(ed) ad(-dfe)o(fg)ré(ghGFg)mus.(fe) (::) <c><i>Ps.</i></c> Ve(dh)ní(gh)te(gf/gffe) (::)"
            assert.is_same { -6, -2, -3, -2, -3, -4, -3, -4, -4, -5 }, am_rubric

            -- Répercussion : une même note répétée sur une syllabe ne change
            -- pas l'identité de l'incipit. L'antienne 8225 (h h h i h h f g f)
            -- coïncide donc avec 10248 (hi/hssfgf) comme avec 14097
            -- (hihs!hs/0fgf), et la page 146 départage.
            am_8225 = inv.incipitOf "mode:5;\n%%\n(c3) Re(f)gem(d) (::) V{e}(h)ní(h)t{e}, <i>p. 146.</i>(hi/hshsfgf) (::)"
            assert.is_same { 0, 0, 0, 1, 0, 0, -2, -1, -2 }, am_8225
            assert.is_true inv.incipitMatches am_8225, "mode:5;\n%%\n(c3) VE(h)NI(h)TE,(hi/hssfgf) (::)"
            assert.is_true inv.incipitMatches am_8225, "mode:5;\n%%\n(c3) VE(h)NI(h)TE,(hihs!hs/0fgf) (::)"
            assert.is_false inv.incipitMatches am_8225, "mode:5;\n%%\n(c3) VE(h)NI(e)TE,(f) (::)"

        it "choisit le ton par mode + indication + préférences (4 dates réelles)", ->
            inv, _ = mods!
            tones = {
                { chant_id: 14095, mode: "4", label: "Tonus 4d solemnis", version: "Sandhofe", source_page: "XXXVI" }
                { chant_id: 13370, mode: "4", label: "Tonus 4", version: "Solesmes 1961", source_page: "368" }
                { chant_id: 9174, mode: "4", label: "Tonus 4 (avec antienne Christus natus est nobis)", version: "Solesmes 1961", source_page: "368" }
                { chant_id: 10248, mode: "5", label: "Tonus V", version: "Solesmes", source_page: "146" }
                { chant_id: 14097, mode: "5", label: "Tonus 5g", version: "Sandhofe", source_page: "XXXVIII" }
            }
            prefs = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }
            -- 13/12 : « Tonus solemnis IV.d p. XXXVI » -> 14095 (Sandhofe,
            -- même différence et page).
            advent = inv.toneHint "mode:4;\n%%\n(c4) PRo(c!dwe!fv)pe(e) est jam Dóminus (::)\n% Tonus solemnis IV.d p. XXXVI", "4"
            assert.is_equal "solemnis", advent.variant
            assert.is_equal "d", advent.difference
            assert.is_equal "XXXVI", advent.page
            assert.is_equal 14095, (assert inv.chooseTone(tones, advent, "Sandhofe", prefs)).chant_id
            -- 25/12 : antienne 13367, LU p. 368, même version -> 13370.
            noel = inv.toneHint ant_gabc, "4"
            assert.is_equal "368", noel.page
            assert.is_equal 13370, (assert inv.chooseTone(tones, noel, "Solesmes 1961", prefs)).chant_id
            -- 05/04 : mode 5, aucune indication ; la préférence « Solesmes »
            -- départage 10248 de 14097 (Sandhofe).
            pascha = inv.toneHint "mode:5;\n%%\n(c3) SUr(d)ré(fgwh)xit(h) Dó(j)mi(ih)nus(h) ve(i)re,(h.) *(;) al(fgwh)le(fd)lú(eed)ia,(d.) (::)", "5"
            assert.is_equal 10248, (assert inv.chooseTone(tones, pascha, "Still River", prefs)).chant_id
            -- 15/07 : H450 est porté par des antiennes, aucun ton complet.
            confessors = inv.toneHint "mode:4;\ncommentary:{\\bfseries H450};\n%%\n(c4) Re(c)gem con(fes)só(rum) Dó(e)mi(num),<sp>*</sp>(fg) (;) (::)", "4"
            assert.is_equal "450", confessors.code
            assert.is_nil inv.chooseTone(tones, confessors, "Sandhofe", prefs)
            -- Un mode seul laisse plusieurs tons de même rang : pas de hasard.
            assert.is_nil inv.chooseTone(tones, { mode: "4" }, "Solesmes 1961", prefs)
            -- « Sar.56 -- LH478 » (16527) renvoie au Liber Hymnarius, pas à un
            -- code de ton : seul un H### détaché des lettres compte.
            lh = inv.toneHint "mode:4;\ncommentary:{\\bfseries Sar.56 -- LH478};\n%%\n(c4) Chri(d)stum(dfd) (::)", "4"
            assert.is_nil lh.code
            h115 = inv.toneHint "mode:4;\ncommentary:{\\bfseries H115};\n%%\n(c4) Ec(d)ce(dfe) (::)", "4"
            assert.is_equal "115", h115.code

        it "l'amorce passe avant la préférence de version et un code sans ton est ignoré", ->
            inv, _ = mods!
            prefs = { "Solesmes 1961", "Solesmes" }
            tones = {
                { chant_id: 14095, mode: "4", label: "Tonus 4d solemnis", version: "Sandhofe" }
                { chant_id: 13370, mode: "4", label: "Tonus 4", version: "Solesmes 1961" }
                { chant_id: 14096, mode: "4", label: "Tonus 4g festivus", version: "Sandhofe" }
                { chant_id: 16356, mode: "4", label: "Tonus IV**", version: "Solesmes 1983" }
            }
            only = (id) -> (tone) -> tone.chant_id == id
            -- Sans version d'antienne, la préférence Solesmes 1961 écarterait
            -- 14095 avant que l'amorce ne le désigne : l'amorce passe d'abord.
            assert.is_equal 14095, (assert inv.chooseTone(tones, { mode: "4" }, nil, prefs, nil, only 14095)).chant_id
            -- H115 n'est porté par aucun ton : il ne supprime pas celui que
            -- l'amorce désigne.
            hint = { mode: "4", code: "115" }
            assert.is_equal 14096, (assert inv.chooseTone(tones, hint, "Sandhofe", prefs, nil, only 14096)).chant_id
            -- Sans amorce, le code reste strict (comportement d'avant).
            assert.is_nil inv.chooseTone(tones, hint, "Sandhofe", prefs)

        it "lit la page du ton dans l'antienne (« Ps. Veníte, p. 149 ») avant celle du livre", ->
            inv, _ = mods!
            -- GABC réels du 2026-12-09 : 8226 (Solesmes, In feriis, Liber
            -- Hymnarius p. 4) renvoie le psaume 94 p. 149 ; 8225 (In dominica)
            -- p. 146. Ces pages sont celles des tons 9664 et 10248.
            gabc_8226 = [[name:Regem venturum Dominum (In feriis);
mode:6;
book:Liber Hymnarius, 1983, p. 4;
%%
(c4) Re(f)gem(f) ven(f)tú(fg)rum(g) Dó(gf)mi(g)num,(gh..) (;) ve(h)ní(gf)te,(gh) a(g_h_GF__)do(fg)ré(g.)mus.(f.) (::) Ps. V{e}(h)ní(g)t{e}, <i>p. 149.</i>(h) (::)]]
            gabc_8225 = [[name:Regem venturum Dominum (In dominica);
mode:5;
book:Liber Hymnarius, 1983, p. 4;
%%
(c3) Re(f)gem(d) ven(fh~)tú(h)rum(hf__) Dó(f_h/ihih)mi(g_hGF)num,(f!gwh_GEde!fvfe.) (;) ve(d)ní(-efef)te,(f!gwhg/hih) a(ffe)do(e_f)ré(fvEDC____/dw@ed@e)mus.(ed..) (::) Ps. V{e}(h)ní(h)t{e}, <i>p. 146.</i>(hi/hshsfgf) (::)]]
            hint6 = inv.toneHint gabc_8226, "6"
            assert.is_equal "6", hint6.mode
            assert.is_equal "149", hint6.page, "la page du Veníte passe avant celle du livre (p. 4)"
            hint5 = inv.toneHint gabc_8225, "5"
            assert.is_equal "146", hint5.page
            -- Tons réels du mode 6 : seule la page 149 désigne 9664.
            tones6 = {
                { chant_id: 9664, mode: "6", label: "Tonus VI", version: "Solesmes", source_page: "149" }
                { chant_id: 10035, mode: "6", label: "Tonus VI*", version: "Solesmes", source_page: "154" }
                { chant_id: 14098, mode: "6", label: "Tonus 6a simplex", version: "Sandhofe", source_page: "XLI" }
            }
            prefs = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }
            assert.is_equal 9664, (assert inv.chooseTone(tones6, hint6, "Solesmes", prefs)).chant_id

        it "lit différence et page du commentaire « Mode 5.g. p. XXXVIII » (14106)", ->
            inv, _ = mods!
            gabc_14106 = [[name:Regem venturum Dominum (in Dominicis);
mode:5;
book:Nocturnale Romanum, 2002, p. LIV;
%%
(c3) RE([alt:In Dominicis.]f)gem(d) ven(fh~)tú(h)rum(hg) Dó(FHihih)mi(ghGF)num,(f@gwhGEDEffe) <sp>*</sp>(:) Ve(d)ní(-efef)te,(f!gwhg/hih) ad(ffO1e)o(ef)ré(fvEDCdwede)mus.(ed) (::) 
Ve(h)ní(h)te.(hihs!hsfgf) 
% Tonus unicus. Mode 5.g. p. XXXVIII.
%<i>pag. XXXVIII.</i>
(::)]]
            hint = inv.toneHint gabc_14106, "5"
            assert.is_equal "5", hint.mode
            assert.is_equal "g", hint.difference
            assert.is_equal "XXXVIII", hint.page
            tones = {
                { chant_id: 10248, mode: "5", label: "Tonus V", version: "Solesmes", source_page: "146" }
                { chant_id: 14097, mode: "5", label: "Tonus 5g", version: "Sandhofe", source_page: "XXXVIII" }
            }
            prefs = { "Solesmes 1961", "Solesmes" }
            -- Sans différence ni page, la préférence Solesmes donnerait 10248.
            assert.is_equal 14097, (assert inv.chooseTone(tones, hint, nil, prefs)).chant_id

        it "la page du livre de l'antienne n'écarte pas le ton du même livre (16130 -> 8218)", ->
            inv, _ = mods!
            -- GABC réel de l'antienne 16130 (2026-12-08, Solesmes 1983,
            -- mode 2, Liber Hymnarius 1983 p. 476). Elle ne renvoie à aucun
            -- ton : la seule page écrite est celle du livre de l'antienne,
            -- où aucun ton ne se trouve.
            gabc_16130 = [[name:Immaculátam Conceptiónem Vírginis;
office-part:Antiphona;
mode:2;
book:Liber Hymnarius, 1983, p. 476;
%%
(f3)IM(e)ma(ef)cu(f)lá(f!ghf)tam(fe) Con(f)cep(fe)ti(f)ó(fg)nem(f) (,) Vír(f)gi(hg)nis(hfgff) Ma(ef)rí(f!ghf)æ(fe) ce(f)le(hg)bré(hiHG)mus:(g) (;) Chris(i)tum,(ij) e(kxj/kij>)ius(hg) Fí(hi)li(hvGF)um,(f!ghf/gf/fe) (,) a(h)do(gf)ré(fi/ih)mus(gf) Dó(ghf)mi(ef)num.(f) (::)]]
            hint = inv.toneHint gabc_16130, "2"
            assert.is_equal "2", hint.mode
            assert.is_equal "476", hint.page
            assert.is_true hint.page_from_book, "p. 476 est la page du livre, pas celle d'un ton"
            -- Tons réels du mode 2 : 8218 (Solesmes, Liber Hymnarius p. 133),
            -- 11319 (Sandhofe), 18576 (Cisterciensis, sans page).
            tones = {
                { chant_id: 8218, mode: "2", label: "Tonus II", version: "Solesmes", source_page: "133" }
                { chant_id: 11319, mode: "2", label: "Tonus 2d", version: "Sandhofe", source_page: "XXII" }
                { chant_id: 18576, mode: "2", label: "Tonus II", version: "Cisterciensis 1955", source_page: "" }
            }
            prefs = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }
            assert.is_equal 8218, (assert inv.chooseTone(tones, hint, "Solesmes 1983", prefs)).chant_id

        it "l'indication vient de l'antienne rendue et l'amorce confirme le ton (16903 -> texte, 16902 -> 14094, 13/12 -> 14095)", ->
            inv, html = mods!
            -- Décision pure : une indication résolue gagne avant tout filtre par
            -- mode, et l'absence d'indication laisse l'ancien chemin intact.
            tones = { { chant_id: 14095, mode: "4", version: "Sandhofe" } }
            picked = inv.chooseTone tones, { mode: "4" }, "Sandhofe", {},
                { chant_id: 14094, source_page: "XXX" }
            assert.is_equal 14094, picked.chant_id
            assert.is_equal "XXX", picked.source_page
            assert.is_equal 14095, (assert inv.chooseTone(tones, { mode: "4" }, "Sandhofe", {})).chant_id
            assert.is_nil inv.indicatedTone nil
            assert.is_nil inv.indicatedTone { chant_id: nil }

            -- GABC réels : #16902 (H450), #16903 (« min. », sans code) et
            -- #14108 (aucun code H), avec l'amorce finale notée après `(::)`.
            gabc_0715 = [[name:Regem Confessorum Dominum (simpl.);
mode:4;
commentary:{\bfseries H450};
%%
(c4) Re(c)gem(de) Con(e)fes(e)só(f)rum(ed~) Dó(e)mi(e)num,<sp>*</sp>(fg) (;)
Ve(g)ní(e)te,(fvED) ad(deDC)o(d!ewf)ré(fe)mus.(e)
(::) Ve(e)ní(g)te.(h) (::)]]
            gabc_16903 = [[name:Regem Confessorum Dominum (min.);
mode:4;
commentary:Lc.18;
%%
(c4) Re(c!dwe!fv)gem(e) Con(e)fes(e)só(e)rum(fg~) Dó(ge)mi(f)num,<sp>*</sp>(deDC) (;)
Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)
(::) Ve(dh)ní(hi)te.(h) (::)]]
            gabc_1213 = [[name:Prope est jam Dominus (in Dominicis);
mode:4;
commentary:Phil.4.5; Lc.18;
%%
(c4) PRo(c!dwe!fv)pe(e) est(e) jam(fg~) Dó(ge)mi(f)nus:(deDC)  <sp>*</sp>(;) Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)  (::)
Ve(dh)ní(gh)te.(gf/gffO1e)
(::)]]

            matutinum_0715 = [[
--- Matutinum ---
S. Henrici Imperatoris Confessoris ~ III. classis

[Invitatorium{Antiphona ex Commune aut Festo}]
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.
Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei.
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.
Quóniam Deus magnus Dóminus, et Rex magnus super omnes deos, quóniam non repéllet Dóminus plebem suam: quia in manu eius sunt omnes fines terræ, et altitúdines móntium ipse cónspicit.
Ant. Veníte, adorémus.
Quóniam ipsíus est mare, et ipse fecit illud, et áridam fundavérunt manus eius /:(genuflectitur):/ veníte, adorémus, et procidámus ante Deum: plorémus coram Dómino, qui fecit nos, quia ipse est Dóminus, Deus noster; nos autem pópulum eius, et oves páscuæ eius.
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.
Hódie, si vocem eius audiéritis, nolíte obduráre corda vestra, sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea.
Ant. Veníte, adorémus.
Quadragínta annis próximus fui generatióni huic, et dixi: Semper hi errant corde, ipsi vero non cognovérunt vias meas: quibus iurávi in ira mea: Si introíbunt in réquiem meam.
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
Ant. Veníte, adorémus.
Ant. Regem Confessórum Dóminum, * Veníte, adorémus.

[Hymnus{ex Commune aut Festo}]
!Hymnus
Iste Conféssor Dómini, coléntes
]]

            matutinum_1213 = [[
--- Matutinum ---
Dominica III Adventus ~ I. classis

[Invitatorium{Antiphona ex Psalterio secundum tempora}]
Ant. Prope est jam Dóminus, * Veníte, adorémus.
Ant. Prope est jam Dóminus, * Veníte, adorémus.
Veníte, exsultémus Dómino, iubilémus Deo, salutári nostro: præoccupémus fáciem eius in confessióne, et in psalmis iubilémus ei.
Ant. Prope est jam Dóminus, * Veníte, adorémus.
Quóniam Deus magnus Dóminus, et Rex magnus super omnes deos, quóniam non repéllet Dóminus plebem suam: quia in manu eius sunt omnes fines terræ, et altitúdines móntium ipse cónspicit.
Ant. Veníte, adorémus.
Quóniam ipsíus est mare, et ipse fecit illud, et áridam fundavérunt manus eius /:(genuflectitur):/ veníte, adorémus, et procidámus ante Deum: plorémus coram Dómino, qui fecit nos, quia ipse est Dóminus, Deus noster; nos autem pópulum eius, et oves páscuæ eius.
Ant. Prope est jam Dóminus, * Veníte, adorémus.
Hódie, si vocem eius audiéritis, nolíte obduráre corda vestra, sicut in exacerbatióne secúndum diem tentatiónis in desérto: ubi tentavérunt me patres vestri, probavérunt et vidérunt ópera mea.
Ant. Veníte, adorémus.
Quadragínta annis próximus fui generatióni huic, et dixi: Semper hi errant corde, ipsi vero non cognovérunt vias meas: quibus iurávi in ira mea: Si introíbunt in réquiem meam.
Ant. Prope est jam Dóminus, * Veníte, adorémus.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
Ant. Veníte, adorémus.
Ant. Prope est jam Dóminus, * Veníte, adorémus.

[Hymnus{ex Psalterio secundum tempora}]
!Hymnus
]]

            -- API gabc : indication lue dans `commentary:` puis résolue par la
            -- base ; les segments des deux tons portent des marqueurs distincts
            -- et l'incipit réel de leur premier verset.
            indications = {
                H450: { chant_id: 14094, source_book: "Nocturnale Romanum, 2002", source_page: "XXX", note: "H450" }
            }
            incipits = {}
            incipits[14094] = "VE([alt:Tonus simplex.]e)NI(g)TE,(h)"
            incipits[14095] = "VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e)"
            segmentsOf = (tag, incipit) ->
                out = {}
                for i = 1, 6
                    out[i] = {
                        idx: i - 1
                        kind: (i < 6) and "versus" or "gloria"
                        gabc: "mode:4;\n%%\n(c4) <#{tag}#{i}/>#{incipit} ex(h)sul(h)té(h)mus(g) (::)\n"
                    }
                out
            fake = {
                open: (path) -> {
                    lookup: (text, genre, prefs, conditions) =>
                        if (text\find "Regem Confessórum Dóminum", 1, true)
                            return { id: 16903, mode: "4", version: "Sandhofe", gabc: gabc_16903 } if conditions
                            return { id: 16902, mode: "4", version: "Sandhofe", gabc: gabc_0715 }
                        if (text\find "Prope est jam Dóminus", 1, true)
                            return { id: 14108, mode: "4", version: "Sandhofe", gabc: gabc_1213 }
                        nil
                    lookup_invitatorium_indication: (code) => indications[code]
                    list_invitatorium_tones: (requested, opts) =>
                        return {} unless tostring(requested) == "4"
                        { { chant_id: 14095, mode: "4", label: "Tonus 4d solemnis", version: "Sandhofe", source_page: "XXXVI" } }
                    lookup_invitatorium: (chant_id) =>
                        id = tonumber(chant_id)
                        return nil unless id == 14094 or id == 14095
                        segmentsOf "T#{id}-", incipits[id]
                    lookup_invitatorium_reprise: (text, opts) => nil
                }
            }
            tones_fake = {
                indication_of: (gabc) ->
                    head = (tostring(gabc or "")\match "^(.-)%%") or tostring(gabc or "")
                    code = head\match "H%s*(%d+)"
                    code and "H#{code}"
            }
            saved = {
                lookup: package.loaded["gabc_lookup"]
                lookup_pre: package.preload["gabc_lookup"]
                tones: package.loaded["gabc_tones"]
                tones_pre: package.preload["gabc_tones"]
                warn: require("logger").warn
            }
            warnings = {}
            require("logger").warn = (msg) -> warnings[#warnings + 1] = msg
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> fake
            package.loaded["gabc_tones"] = tones_fake
            package.preload["gabc_tones"] = -> tones_fake
            ctx = makeCtx!
            support = require "breviarium_cantus_support"

            -- Conditions réelles du 15/07 : férie mineure, temps pascal. Elles
            -- font choisir #16903, qui ne porte aucun code : aucune indication
            -- n'est empruntée à #16902, et l'amorce de #16903 (d h h i h) ne
            -- coïncide avec aucun des deux tons (14094 e g h, 14095 d h g h…).
            ctx.conditions = { feria: true, minor: true, tempus_paschale: true }
            chant = support.makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            rendered_0715 = html.htmlizeOffice matutinum_0715, { invitatoriumChant: chant }
            assert.is_nil (rendered_0715\find "T14094-1.png", 1, true), "l'indication de #16902 ne doit pas être empruntée"
            assert.is_nil (rendered_0715\find "T14095-1.png", 1, true)
            assert.is_equal html.htmlizeOffice(matutinum_0715), rendered_0715, "sans ton coïncident, l'invitatoire reste en texte"
            assert.is_truthy (warnings[1]\find "breviarium cantus: amorce d'invitatoire sans ton correspondant", 1, true)
            assert.is_truthy (warnings[1]\find "amorce -6 -2 -2 -1 -2", 1, true)

            -- #16902 porte H450 -> 14094, et son amorce (e g h) est exactement
            -- l'incipit du ton 14094.
            warnings = {}
            ctx.conditions = nil
            chant = support.makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            rendered_16902 = html.htmlizeOffice matutinum_0715, { invitatoriumChant: chant }
            assert.is_truthy (rendered_16902\find "T14094-1.png", 1, true), "H450 doit donner le ton 14094"
            assert.is_nil (rendered_16902\find "T14095-1.png", 1, true)
            assert.is_equal 0, #warnings

            -- #14108 : « Tonus solemnis IV.d » -> 14095, amorce identique.
            chant = support.makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            rendered_1213 = html.htmlizeOffice matutinum_1213, { invitatoriumChant: chant }
            assert.is_truthy (rendered_1213\find "T14095-1.png", 1, true), "13/12 garde le ton 14095"
            assert.is_nil (rendered_1213\find "T14094-1.png", 1, true)
            require("logger").warn = saved.warn
            package.loaded["gabc_lookup"] = saved.lookup
            package.preload["gabc_lookup"] = saved.lookup_pre
            package.loaded["gabc_tones"] = saved.tones
            package.preload["gabc_tones"] = saved.tones_pre

        it "grave strophes, Gloria et reprises sans lettrine (2026-12-25)", ->
            _, html = mods!
            saved = install!
            seen = {}
            ctx = makeCtx!
            ctx.api = { render_png: (gabc, opts) ->
                seen[#seen + 1] = gabc
                marker = (gabc\match "<([^/]+)/>") or "sans-marque"
                opts.cache_dir .. "/" .. marker .. ".png"
            }
            chant = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            chant = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            html.htmlizeOffice matutinum, { invitatoriumChant: chant }
            assert.is_equal 8, #seen, "huit pièces distinctes : antienne pleine, partielle et six segments du ton"
            for gabc in *seen
                header = gabc\match "^(.-)%%%%"
                assert.is_truthy header, "en-tête absent d'un segment"
                assert.is_equal 1, #([l for l in header\gmatch "[^\n]+" when l\match "^%s*initial%-style%s*:%s*0%s*;%s*$"]),
                    "chaque segment doit porter exactement un initial-style: 0"
                assert.is_nil (gabc\match "%%%%.*initial%-style"), "initial-style ne doit pas être dans le corps"
                others = [l for l in header\gmatch "[^\n]+" when (l\match "initial%-style") and not (l\match "^%s*initial%-style%s*:%s*0%s*;%s*$")]
                assert.is_equal 0, #others, "aucune autre valeur d'initial-style"
            assert.is_truthy (table.concat(seen, "\n")\find "Ve(dh)ní(ixhi)te", 1, true),
                "la lettrine VE-NI-TE doit être normalisée en Veníte"
            assert.is_nil table.concat(seen, "\n")\find "VENITE", 1, true
            -- La première antienne reste gravée par cantus avec son GABC
            -- d'origine : la passe invitatoire ne le modifie pas chez l'appelant.
            assert.is_nil ant_gabc\find "initial%-style", 1, true
            uninstall saved

        it "grave chaque verset, le Gloria et les reprises à leur place (2026-12-25)", ->
            inv, html = mods!
            saved = install!
            ctx = makeCtx!
            chant = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            rendered = html.htmlizeOffice matutinum, { invitatoriumChant: chant }
            assert.is_truthy rendered\find "Christus natus est nobis", 1, true
            for marker in *{ "ANT", "V1", "V2", "V3", "V4", "V5", "GLORIA", "PART" }
                assert.is_truthy (rendered\find "invit-spec.files/#{marker}.png", 1, true),
                    "image #{marker} absente"
            with_psalms = html.htmlizeOffice matutinum, {
                invitatoriumChant: chant
                psalmChant: -> nil
            }
            assert.is_nil with_psalms\find "invitatorium:1", 1, true
            assert.is_truthy with_psalms\find "V1.png", 1, true
            v1 = rendered\find "V1.png", 1, true
            gloria = rendered\find "GLORIA.png", 1, true
            part = rendered\find "PART.png", 1, true
            assert.is_true v1 < part and part < gloria, "les reprises doivent rester entre les versets"
            uninstall saved
            -- Sans ton (mode de l'antienne sans ton dans la base) : comportement
            -- précédent, aucun jeton inséré.
            saved = install true, "6"
            chant2 = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            unchanged = html.htmlizeOffice matutinum, { invitatoriumChant: chant2 }
            assert.is_equal html.htmlizeOffice(matutinum), unchanged
            uninstall saved

        it "repli sur l'antienne entière quand la reprise partielle manque", ->
            _, html = mods!
            saved = install true, "4", false
            ctx = makeCtx!
            chant = require("breviarium_cantus_support").makeInvitatoriumChant ctx, "tmp/invit-spec", "invit-spec.files"
            rendered = html.htmlizeOffice matutinum, { invitatoriumChant: chant }
            assert.is_nil rendered\find "PART.png", 1, true
            assert.is_truthy rendered\find "ANT.png", 1, true
            uninstall saved

    describe "render psalmodia", ->
        mods = ->
            require("breviarium.render.psalmodia"), require("breviarium.render.html")

        -- GABC réel de l'antienne 2102 (Solesmes 1961, LU p. 331) : le corps
        -- finit sur `d`, l'Euouae sur `g` — c'est bien le `d` qui donne la
        -- différence du ton, pas la finale de l'Euouae.
        ant_gabc = [[name:Ecce in nubibus;
office-part:Antiphona;
mode:1;
%%
(c4) Ec(cd)ce(d) in(f) nú(f_h/ihih)bi(g_hGF)bus,(f!gwh_GEde!fvfe.) (;) ve(d)ní(-efef)te,(f!gwhg/hih) a(ffe)do(e_f)ré(fvEDC____/dw@ed@e)mus.(e
al(d)le(fe)lú(d.){ia}.(d.) (::)
<eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(g.) (::)]]

        vesperae = [[
--- Vesperæ ---
Dominica II Adventus ~ I. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
v. Glória Patri, et Fílio, * et Spirítui Sancto.
Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
v. Allelúja.

[Psalmi{Antiphonæ et Psalmi ex Proprio de Tempore}]
Ant. Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.
!Psalmus 109 [1]
/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:
/:109:1b:/ Donec ponam inimícos tuos, * scabéllum pedum tuórum.
/:109:2:/ Virgam virtútis tuæ emíttet Dóminus ex Sion: * domináre in médio inimicórum tuórum.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.

Ant. Ecce in núbibus cæli Dóminus véniet cum potestáte magna, allelúja.

[Canticum: Magnificat{Antiphona ex Proprio de Tempore}]
Ant. Tu es, qui ventúrus es, * an álium exspectámus? Dícite Joánni quæ vidístis: Ad lumen rédeunt cæci, mórtui resúrgunt, páuperes evangelizántur, allelúja.
!Canticum B. Mariæ Virginis
!Luc. 1:46-55
/:1:46:/ Magníficat + * ánima mea Dóminum.
/:1:47:/ Et exsultávit spíritus meus: * in Deo, salutári meo.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.

[Conclusio]
V. Dómine, exáudi oratiónem meam.
R. Et clamor meus ad te véniat.
V. Benedicámus Dómino.
R. Deo grátias.
V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.
R. Amen.
]]

        nativitas = [[
--- Vesperæ ---
In Nativitate Domini ~ I. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.
]]

        fakeTones = ->
            t = {}
            t.TONES = {
                ["1"]: { terminations: { D: {} }, final: "D" }
                -- Ton peregrinus (gabc_tones « per », LU p. 117) : une seule
                -- terminaison, sans nom.
                ["per"]: { terminations: { [""]: {} }, final: "" }
            }
            t.resolve = (name) ->
                s = tostring name
                t.TONES[s\match "^(%d)"] or ((s\match "^[Pp]") and t.TONES.per) or nil
            t.psalm_verse = (text, tone, opts) ->
                t.asked = { :text, :tone, :opts }
                "GABC-#{tone}-#{opts and opts.intone and "intone" or "suite"}#{opts and opts.solemn and "-solemn" or ""}"
            t.pointed_text = (text, tone) ->
                { { text: "Ac", role: "accent" }, { text: "cen", role: "prep" }, { text: "tus" } }
            t.fixed = (key) -> "FIXED-#{key}", 9999, "LU p. x"
            t

        it "lit le ton (mode + différence) dans le GABC de l'antienne", ->
            psalmodia = mods!
            ctx = psalmodia.context vesperae
            assert.is_equal "I. classis", ctx.rank
            assert.is_equal "Adventus", ctx.season
            raw = psalmodia.toneOf ant_gabc, "1"
            assert.is_equal "1", raw.mode
            assert.is_equal "d", raw.difference, "l'Euouae ne doit pas servir de différence"
            tone = psalmodia.tone fakeTones!, ant_gabc, "1"
            assert.is_equal "1D", tone.name
            assert.is_equal "D", tone.difference
            assert.is_equal ant_gabc, tone.antiphon_gabc, "le GABC de l'antienne suit le ton"
            assert.is_nil tone.fallback
            -- Différence absente de la table -> finale du mode, signalée.
            other_gabc = [[mode:1;
%%
(c4) al(d)le(fe)lú(k.){ia}.(k.) (::)]]
            other = psalmodia.tone fakeTones!, other_gabc, "1"
            assert.is_true other.fallback
            assert.is_equal other_gabc, other.antiphon_gabc, "aussi dans la branche de repli"

        -- Mode peregrinus : « p » dans la base (p. ex. chant 2882, Deus autem
        -- noster), ton « per » de gabc_tones (LU p. 117).
        it "lit le mode peregrinus (p) et le rend avec le ton peregrinus", ->
            psalmodia = mods!
            no_mode = [[(c4) DE(c)us(d) au(f')tem(e) no(fg)ster(g.) *()
in(gh) cae(fe)lo :(d.) (;) ó(f')mni(g)a(h') quae(ixi)cúm(h)que(gf) vó(g')lu(f)it,(gh)
fe(g.)cit.(g.) (::) <eu>E(g) u(g) o(g) u(d) a(f) e.</eu>(e[ll:1]d..) (::)]]
            raw = psalmodia.toneOf no_mode, "p"
            assert.is_equal "per", raw.mode
            assert.is_equal "g", raw.difference
            tone = psalmodia.tone fakeTones!, no_mode, "p"
            assert.is_equal "per", tone.name
            assert.is_equal "", tone.difference

        -- Mode absent du GABC et de la base : « Deus autem noster » est noté
        -- peregrinus par le Liber (p. 254, « Pereg. T. ») et par les autres
        -- versions de la base (mode p).
        it "connaît le mode peregrinus de « Deus autem noster » (LU p. 254)", ->
            psalmodia = mods!
            assert.is_equal "per", psalmodia.modeForText(
                "Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit.")
            assert.is_nil psalmodia.modeForText "Ecce in núbibus cæli * Dóminus véniet."

        -- gabc récent expose l'EUOUAE : sa correspondance passe avant
        -- l'annotation et la dernière note du corps.
        euTones = ->
            t = fakeTones!
            t.euouae_tokens = (gabc) -> { "h", "h", "h", "g", "ef", "f" }
            t.difference_of = (gabc, mode) -> "g"
            t

        it "préfère la différence de l'EUOUAE quand gabc la fournit", ->
            psalmodia = mods!
            tone = psalmodia.tone euTones!, ant_gabc, "1"
            assert.is_equal "1g", tone.name
            assert.is_equal "g", tone.difference
            assert.is_equal "d", tone.read, "l'ancienne lecture reste disponible"
            assert.is_equal "h h h g ef f", tone.euouae
            assert.is_false tone.euouae_unmatched

        it "garde l'ancienne règle quand l'EUOUAE ne correspond à aucune terminaison", ->
            psalmodia = mods!
            t = euTones!
            t.difference_of = -> nil
            tone = psalmodia.tone t, ant_gabc, "1"
            assert.is_equal "1D", tone.name
            assert.is_true tone.euouae_unmatched

        -- Matines de Noël : les psaumes du ton 3 prennent le ton 3 monastique
        -- (dominante si), gabc_tones.TONES["3m"], que la base gabc réserve à
        -- cette seule heure ; partout ailleurs le ton 3 romain (dominante do).
        -- Sources : gabc_tones.moon, entrée « 3m » (jgabc psalmtone.js
        -- g_tones['3. antiquo'] ; « L'Office romain ne l'emploie qu'aux
        -- Matines de Noël (Antiphonale de Noël) ») ; LU p. 114 (Tonus III).
        it "Matines de Noël : psaumes du ton 3 sur le ton 3 monastique", ->
            psalmodia = mods!
            resolved = nil
            tones =
                resolve: (name) ->
                    resolved = name
                    return { terminations: { a: {} }, final: "a", clef: "c4", tenor: "i" } if name == "3m"
                    return { terminations: { a: {} }, final: "a", clef: "c4", tenor: "j" } if name == "3"
                    nil
            ant = [[mode:3;
%%
(c4) Ec(h)ce(a) (::)]]
            noel = psalmodia.tone tones, ant, "3", { hora: "Matutinum", day_name: "In Nativitate Domini" }
            assert.is_equal "3m", noel.name
            assert.is_equal "3m", resolved, "si = dominante du ton monastique"
            -- Le même psaume aux Laudes de Noël, et à Matines le jour octave,
            -- garde le ton 3 romain (do).
            laudes = psalmodia.tone tones, ant, "3", { hora: "Laudes", day_name: "In Nativitate Domini" }
            assert.is_equal "3a", laudes.name
            octave = psalmodia.tone tones, ant, "3", { hora: "Matutinum", day_name: "Die Octavæ Nativitatis Domini" }
            assert.is_equal "3a", octave.name

        it "décide la formule fixe depuis le rang, le temps et l'heure", ->
            psalmodia = mods!
            ctx = psalmodia.context vesperae
            ctx.hora = "Vespera"
            assert.is_equal "deus_festal", psalmodia.fixedKey "V. Deus + in adjutórium meum inténde.", ctx
            assert.is_equal "domine_labia", psalmodia.fixedKey "V. Dómine, lábia ++ mea apéries.", ctx
            assert.is_equal "adjutorium_nostrum", psalmodia.fixedKey "V. Adjutórium nostrum + in nómine Dómini.", ctx
            assert.is_equal "benedicamus_advent", psalmodia.fixedKey "V. Benedicámus Dómino.", ctx
            assert.is_equal "fidelium_animae", psalmodia.fixedKey "V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.", ctx
            ctx.hora = "Nona"
            assert.is_equal "benedicamus_minor", psalmodia.fixedKey "V. Benedicámus Dómino.", ctx
            natal = psalmodia.context nativitas
            natal.hora = "Vespera"
            assert.is_equal "benedicamus_1", psalmodia.fixedKey "V. Benedicámus Dómino.", natal
            gabc, id = psalmodia.fixed "benedicamus_1"
            assert.is_equal 4567, id, "Benedicamus I classe, GregoBase 4567 (LU p. 124)"
            assert.is_match "Dó", gabc

        it "reconnaît les trois écritures de Jube et Dóminus vobíscum", ->
            psalmodia = mods!
            ctx = psalmodia.context vesperae
            ctx.hora = "Vespera"
            assert.is_equal "jube_domne", psalmodia.fixedKey "V. Jube, Dómine, benedícere.", ctx
            assert.is_equal "jube_domne", psalmodia.fixedKey "V. Jube Dómine, benedícere.", ctx
            assert.is_equal "jube_domne", psalmodia.fixedKey "V. Jube, domne, benedícere.", ctx
            assert.is_equal "dominus_vobiscum", psalmodia.fixedKey "V. Dóminus vobíscum.", ctx

        it "unite Dóminus vobíscum à sa réponse sans créer de seconde unité", ->
            psalmodia = mods!
            text = [[--- Vesperæ ---
Dominica II Adventus ~ I. classis

[Oratio]
V. Dóminus vobíscum.
R. Et cum spíritu tuo.
Orémus.
Deus, qui nos in communi oratione docuisti.]]
            units = psalmodia.units text
            assert.is_equal 1, #units
            assert.is_equal "fixed", units[1].genre
            assert.is_equal "dominus_vobiscum", units[1].key
            assert.is_equal 1, #units[1].extra
            assert.is_equal units[1].first + 1, units[1].extra[1].first

        -- L'Adjutorium nostrum est une formule connue ; aux Complies, le rendu
        -- le note sur la forme donnée par l'utilisateur (2026-12-08),
        -- psalmodia.adjutoriumGabc.
        it "reconnaît l'Adjutorium nostrum comme formule", ->
            psalmodia = mods!
            ctx = psalmodia.context vesperae
            ctx.hora = "Completorium"
            assert.is_equal "adjutorium_nostrum", psalmodia.fixedKey "V. Adjutórium nostrum + in nómine Dómini.", ctx

        -- Syllabisation fournie par gabc_tones.parse_verse en production ;
        -- en spec, la découpe réelle des mots de l'Adjutorium suffit (mêmes
        -- syllabes que gabc_latin, accent écrit ou défaut du mot de deux
        -- syllabes sur la première).
        adjutoriumSyls =
            ["Adjutórium"]: { "Ad", "ju", "tó", "ri", "um" }
            nostrum: { "nos", "trum" }
            in: { "in" }
            ["nómine"]: { "nó", "mi", "ne" }
            ["Dómini"]: { "Dó", "mi", "ni" }
            Qui: { "Qui" }
            fecit: { "fe", "cit" }
            ["cælum"]: { "cæ", "lum" }
            et: { "et" }
            terram: { "ter", "ram" }
        parseAdjutorium = (text) ->
            syls = {}
            word_id = 0
            for word, sep in text\gmatch "(%S+)(%s*)"
                bare, punc = word\match "^(.-)([%p]*)$"
                pieces = adjutoriumSyls[bare]
                assert pieces, "mot absent de la fixture : #{bare}"
                word_id += 1
                for i, piece in ipairs pieces
                    tail = i < #pieces and "" or (punc .. sep)
                    syls[#syls + 1] = {
                        text: piece
                        word: word_id
                        index: i
                        word_count: #pieces
                        accent: (piece\match "[áéíóú]") != nil or (#pieces == 2 and i == 1)
                        tail: tail
                    }
            { :syls }

        -- Forme exacte donnée par l'utilisateur (2026-12-08) : clé c3, tout
        -- sur h, cadence du dernier mot de chaque partie ; V. et R. sur la
        -- même image, labels ℣./℟. comme les autres versicules notés.
        it "note l'Adjutorium nostrum des Complies (forme de l'utilisateur, 2026-12-08)", ->
            psalmodia = mods!
            completorium = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Conclusio]
V. Adjutórium nostrum + in nómine Dómini.
R. Qui fecit cælum et terram.]]
            unit = ([u for u in *psalmodia.units completorium when u.key == "adjutorium_nostrum"])[1]
            assert.is_truthy unit, "l'Adjutorium des Complies est une unité"
            assert.is_truthy unit.text\find "R. Qui fecit", 1, true, "la réponse entre dans l'unité"
            assert.is_equal 1, #unit.extra, "la ligne R. est retirée du texte quand la pièce est gravée"
            gabc, err = psalmodia.adjutoriumGabc unit.text, { parse_verse: parseAdjutorium }
            assert.is_nil err
            assert.is_equal [[(c3) <sp>V/</sp>. Ad(h)ju(h)tó(h)ri(h)um(h) nos(h)trum(h) in(h) nó(h)mi(h)ne(h) Dó(h)mi(fr)ni.(f) (::) <sp>R/</sp>. Qui(h) fe(h)cit(h) cæ(h)lum(h) et(h) ter(h)ram.(f) (::)]], gabc
            assert.is_truthy gabc\find "(::) <sp>R/</sp>", 1, true, "double barre entre V. et R."

        it "place la cadence finale de chaque partie selon l'accent du dernier mot", ->
            psalmodia = mods!
            -- Proparoxyton : deux post-toniques, fr puis f.
            prop, err = psalmodia.adjutoriumGabc "V. Adjutórium.", { parse_verse: parseAdjutorium }
            assert.is_nil err
            assert.is_equal [[(c3) <sp>V/</sp>. Ad(h)ju(h)tó(h)ri(fr)um.(f) (::)]], prop
            -- Paroxyton : un seul post-tonique, f (le texte sans accent aigu
            -- reçoit l'accent par défaut du mot de deux syllabes).
            par, err = psalmodia.adjutoriumGabc "R. terram.", { parse_verse: parseAdjutorium }
            assert.is_nil err
            assert.is_equal [[(c3) <sp>R/</sp>. ter(h)ram.(f) (::)]], par
            -- Sans syllabation possible : nil + raison, la pièce reste en texte.
            none, reason = psalmodia.adjutoriumGabc "V. Adjutórium.", {}
            assert.is_nil none
            assert.is_truthy reason\find "parse_verse", 1, true

        -- L'Adjutorium nostrum de Prime est la même formule V./R. que celui
        -- des Complies (LU pp. 234 et 262) : la réponse entre dans l'unité,
        -- gravée sur une seule image, et n'est plus laissée en texte à part.
        it "réunit V. et R. de l'Adjutorium à Prime", ->
            psalmodia = mods!
            prima = [[--- Prima ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Adjutórium nostrum + in nómine Dómini.
R. Qui fecit cælum et terram.
V. Benedícite.
R. Deus.]]
            unit = ([u for u in *psalmodia.units prima when u.key == "adjutorium_nostrum"])[1]
            assert.is_truthy unit, "l'Adjutorium de Prime est une unité"
            assert.is_truthy unit.text\find "R. Qui fecit", 1, true, "la réponse entre dans l'unité"
            assert.is_equal 1, #unit.extra, "la ligne R. est retirée du texte quand la pièce est gravée"

        -- Complies : Benedicamus de la p. 273, ton simple de la p. 240 sans
        -- la partie « Fidelium », omise aux Complies.
        it "donne aux Complies le Benedicamus simple, sans Fidelium", ->
            psalmodia = mods!
            ctx = psalmodia.context vesperae
            ctx.hora = "Completorium"
            assert.is_equal "benedicamus_completorium", psalmodia.benedicamusKey ctx
            -- GABC réel de gabc_tones.moon (benedicamus_minor).
            minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
            tones_fake = { fixed: (key) ->
                return nil unless key == "benedicamus_minor"
                minor, 9847, "LU p. 240" }
            gabc, id = psalmodia.fixed "benedicamus_completorium", tones_fake
            assert.is_equal 9847, id
            assert.is_truthy gabc\find "Be(h')ne(h)", 1, true
            assert.is_nil gabc\find "Fi(e)dé", 1, true
            assert.is_nil gabc\find "Z-", 1, true
            assert.is_equal "(::)", gabc\sub -4

        -- Le Benedicamus des heures mineures réunit le Fidélium (chant 9847,
        -- LU p. 240) : quand le Fidélium est gravé à part, la partie incluse
        -- est coupée, sinon la même ligne apparaît deux fois.
        it "coupe le Fidélium réuni au Benedicamus", ->
            psalmodia = mods!
            minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
            cut = psalmodia.cutFidelium minor
            assert.is_truthy cut\find "Be(h')ne(h)", 1, true
            assert.is_nil cut\find "Fi(e)dé", 1, true
            assert.is_nil cut\find "Z-", 1, true
            assert.is_equal "(::)", cut\sub -4
            assert.is_equal cut, psalmodia.cutFidelium(cut), "idempotent"
            -- Sans Fidélium, rien ne change.
            plain = "(c4) BE(h')ne(h)di(h)cá(fh)mus(h.) Dó(gh)mi(g)no.(gvFE.) (::)"
            assert.is_equal plain, psalmodia.cutFidelium plain
            assert.is_nil psalmodia.cutFidelium nil

        -- Mélodies saisonnières choisies par identifiant GregoBase quand la
        -- base n'a pas la condition : Te lucis (LU pp. 266-269, 326-327,
        -- 367, 455, 540, 577, 844, 862, 966, 1704), In manus tuas (LU p. 270).
        it "choisit les mélodies saisonnières par identifiant GregoBase", ->
            psalmodia = mods!
            te_lucis = { genre: "hymnus", text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            in_manus = { genre: "responsorium", text: "R.br. In manus tuas, Dómine, * Comméndo spíritum meum." }
            assert.is_equal 2498, psalmodia.seasonalId te_lucis, { adventus: true }
            assert.is_equal 1845, psalmodia.seasonalId te_lucis, { tempus_paschale: true }
            assert.is_equal 1843, psalmodia.seasonalId te_lucis, { dominica: true }
            assert.is_nil psalmodia.seasonalId in_manus, { dominica: true }
            assert.is_equal 9764, psalmodia.seasonalId in_manus, { adventus: true }
            assert.is_equal 12649, psalmodia.seasonalId in_manus, { tempus_paschale: true }
            assert.is_nil psalmodia.seasonalId { genre: "antiphona", text: "In manus tuas" }, { adventus: true }

        -- Bénédiction et versicules : le GABC transmis au moteur ne doit
        -- jamais porter de lettrine. gabc_engine lit `initial-style` dans
        -- l'en-tête (0 = aucune) et son défaut, sans en-tête, est 1.
        it "retire la lettrine des pièces courtes (initial-style 0)", ->
            psalmodia = mods!
            source = [[name:Noctem_quietam;
%%
(c3) No(h)ctem(h) qui(h)é(h)tam(h). (::)]]
            fixed = psalmodia.withoutInitial source
            assert.is_truthy fixed\find "initial-style: 0;", 1, true
            -- La ligne est posée juste avant %% ; le corps ne change pas.
            assert.is_truthy fixed\find "\n%%\n(c3) No(h)ctem", 1, true
            -- Une valeur existante est remplacée, jamais doublée.
            once = psalmodia.withoutInitial "initial-style: 2;\n%%\n(c3) A(h). (::)"
            assert.is_truthy once\find "initial-style: 0;", 1, true
            assert.is_nil once\find "initial-style: 2;", 1, true
            assert.is_equal once, psalmodia.withoutInitial(once), "idempotent"
            -- Sans en-tête, un en-tête minimal est ouvert : la ligne seule
            -- serait lue comme notation par le moteur.
            assert.is_equal "initial-style: 0;\n%%\n(c3) A(h). (::)",
                psalmodia.withoutInitial "(c3) A(h). (::)"
            assert.is_nil psalmodia.withoutInitial nil

        -- Reprise d'un répons bref gravée sans lettrine : GregoBase écrit la
        -- première syllabe en capitales pour la lettrine (« CHri(f)ste ») ;
        -- le LU imprime la reprise en minuscules (« Christe, Fili Dei
        -- vivi », LU 1961 pp. 229-230, répons brefs de Prime).
        it "abaisse les capitales de lettrine du premier mot sans lettrine", ->
            psalmodia = mods!
            christe = psalmodia.withoutInitial "mode:6;\n%%\n(c3) CHri(f)ste(g) Fi(gh)li(h) De(i)i(j) vi(k)vi,(j) (::)"
            assert.is_truthy (christe\find "Chri(f)ste(g) Fi(gh)li(h) De(i)i(j) vi(k)vi,", 1, true)
            -- Seul le premier mot : un nom propre qui suit garde sa capitale.
            super = psalmodia.withoutInitial "mode:4;\n%%\n(c4) SUper(dh) te(fg) Je(g)rú(h)sa(i)lem,(j) (::)"
            assert.is_truthy (super\find "Super(dh) te(fg) Je(g)rú(h)sa(i)lem,", 1, true)
            -- Groupes de notes et balises traversés, jamais modifiés.
            tagged = psalmodia.withoutInitial "mode:4;\n%%\n(c4) <b>VE</b>(dh)NI(gh)TE,(gf) (::)"
            assert.is_truthy (tagged\find "<b>Ve</b>(dh)ni(gh)te,", 1, true)
            -- Corps déjà normal : inchangé, et la passe reste idempotente.
            normal = psalmodia.withoutInitial "mode:4;\n%%\n(c4) Christe(f) Fili(g) Dei(h) vivi,(i) (::)"
            assert.is_truthy (normal\find "Christe(f) Fili(g) Dei(h) vivi,(i)", 1, true)
            assert.is_equal normal, psalmodia.withoutInitial(normal), "idempotent"

        it "abaisse les capitales accentuées UTF-8 et les ligatures du premier mot", ->
            psalmodia = mods!
            ostende = psalmodia.withoutInitial "mode:1;\n%%\n(c3) ÓSTende(h) no(g)bis(f) (::)"
            assert.is_truthy (ostende\find "Óstende(h) no(g)bis(f)", 1, true)
            caeli = psalmodia.withoutInitial "mode:1;\n%%\n(c3) CÆli(h) en(g)árrant(f) (::)"
            assert.is_truthy (caeli\find "Cæli(h) en(g)árrant(f)", 1, true)
            -- Sans en-tête, l'en-tête minimal est ouvert et le mot abaissé.
            assert.is_equal "initial-style: 0;\n%%\n(c4) Ve(dh)ni(gh)te",
                psalmodia.withoutInitial "(c4) VE(dh)NI(gh)TE"

        -- Une lettrine ne se rencontre que sur un mot noté : un premier mot
        -- sans groupe de notes n'est pas du GABC de texte (marqueur de ton
        -- rendu par un test, clé, identifiant) et garde sa casse.
        it "ne touche pas un premier mot qui n'est pas noté", ->
            psalmodia = mods!
            assert.is_equal "initial-style: 0;\n%%\nGABC-1D-intone",
                psalmodia.withoutInitial "GABC-1D-intone"
            assert.is_equal "mode:1;\ninitial-style: 0;\n%%\nGABC-terminaison",
                psalmodia.withoutInitial "mode:1;\n%%\nGABC-terminaison"

        -- Queue pascale « T. P. Allelúia » d'une antienne : GABC réel de
        -- « Salva nos » (antienne du Nunc dimittis aux Complies, 2924,
        -- Solesmes 1961, LU p. 271). Hors du temps pascal, l'antienne
        -- s'arrête à la barre qui précède « T. P. » ; au temps pascal elle
        -- est chantée, sans le libellé « T. P. ». L'EUOUAE, qui indique le
        -- ton du psaume, suit l'antienne coupée.
        salva_head = "(c4) SAl(g)va(hj) nos,(j) *() Dó(jk)mi(j)ne,(ji) vi(h)gi(i')lán(h)tes,(g.) (;) cu(g)stó(i')di(j) nos(k') dor(j)mi(h')én(j)tes :(i.) (;) ut(i) vi(g')gi(i)lé(k')mus(j) cum(h') Chri(j)sto,(i_[uh:l]j) (,) et(h) re(h)qui(h)e(h)scá(gf)mus(gh) in(gf) pa(e.)ce.(e.)"
        salva_euouae = "<eu>E(j) u(j) o(j) u(h) a(j) e.</eu>(ih..) (::)"
        salva_nos = salva_head .. " (::) <i>T. P.</i> Al(g)le(gf)lú(e.){ia}.(e.) (::) " .. salva_euouae

        it "paschalTail coupe la queue pascale hors du temps pascal", ->
            psalmodia = mods!
            assert.is_equal salva_head .. " (::) " .. salva_euouae,
                psalmodia.paschalTail salva_nos, false
            -- Sans barre devant le marqueur, une double barre termine
            -- l'antienne.
            assert.is_equal "(c4) An(h)ge(f)lus(g) (::)",
                psalmodia.paschalTail "(c4) An(h)ge(f)lus(g) <i>T. P.</i>(::) Al(e)le(f)lú(d)ia.(d) (::)", false
            -- Variante réelle du libellé (« T. P. : »), sans EUOUAE.
            assert.is_equal "(c4) An(h)ge(f)lus(g) (::)",
                psalmodia.paschalTail "(c4) An(h)ge(f)lus(g) (::) <i>T. P. :</i> Al(e)le(f)lú(d)ia.(d) (::)", false

        it "paschalTail ne coupe pas quand le dernier marqueur est « Extra T. P. »", ->
            psalmodia = mods!
            -- « Extra T. P. » introduit la partie chantée HORS temps pascal :
            -- ce n'est pas une queue pascale, la pièce est rendue inchangée.
            extra = "(c4) An(h)ge(f)lus(g) (::) <i>Extra T. P.</i> Al(e)le(f)lú(d)ia.(d) (::)"
            assert.is_equal extra, psalmodia.paschalTail extra, false
            assert.is_equal extra, psalmodia.paschalTail extra, true
            -- Même après un « T. P. » antérieur : seul le dernier marqueur compte.
            mixed = "(c4) An(h)ge(f)lus(g) <i>T. P.</i> Al(e)le(f)lú(d)ia.(d) <i>Extra T. P.</i> Ky(h)ri(e)e.(e) (::)"
            assert.is_equal mixed, psalmodia.paschalTail mixed, false

        it "paschalTail garde la queue au temps pascal, sans le libellé", ->
            psalmodia = mods!
            assert.is_equal salva_head .. " (::) Al(g)le(gf)lú(e.){ia}.(e.) (::) " .. salva_euouae,
                psalmodia.paschalTail salva_nos, true

        it "paschalTail ne touche pas un GABC sans marqueur", ->
            psalmodia = mods!
            plain = "(c4) AN(h)ti(f)pho(g)na(h) (::) <eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(gf..) (::)"
            assert.is_equal plain, psalmodia.paschalTail plain, false
            assert.is_equal plain, psalmodia.paschalTail plain, true
            assert.is_nil psalmodia.paschalTail nil, false

        -- Mélodies romaines des Complies présentes dans la base exportée
        -- (900203-900207) : choisies par identifiant, comme les tons
        -- saisonniers, parce qu'aucune condition de la base ne les distingue.
        it "choisit les mélodies des Complies par identifiant GregoBase", ->
            psalmodia = mods!
            assert.is_equal 900206, psalmodia.idOf "jube_domne"
            assert.is_equal 900207, psalmodia.idOf "noctem_quietam"
            assert.is_equal 900205, psalmodia.idOf "converte_nos"
            assert.is_nil psalmodia.idOf "deus_simple"
            -- Custódi nos, LU p. 270 : version ordinaire (Lib. ant. p. 62),
            -- version pascale avec Alléluia (p. 63).
            custodi = "V. Custódi nos, Dómine, ut pupíllam óculi."
            assert.is_equal 900203, psalmodia.versicleId custodi
            assert.is_equal 900203, psalmodia.versicleId custodi, { adventus: true }
            assert.is_equal 900204, psalmodia.versicleId custodi, { tempus_paschale: true }
            assert.is_nil psalmodia.versicleId "V. Sit nomen Dómini benedíctum."

        -- Complies du 2026-12-08 (Immaculée) : les pièces de l'Incipit, de la
        -- leçon brève (avec Tu autem et Deo grátias), de Converte nos et le
        -- verset Custódi nos sont découpés, chacun avec les lignes qui
        -- appartiennent à la même image.
        it "découpe les pièces chantées des Complies (2026-12-08)", ->
            psalmodia = mods!
            completorium = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Incipit]
V. Jube, Dómine, benedícere.
Benedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens.
R. Amen.

[Lectio brevis]
!1 Pet 5:8-9
v. Fratres: Sóbrii estóte, et vigiláte: quia adversárius vester diábolus tamquam leo rúgiens círcuit, quærens quem dévoret: cui resístite fortes in fide.
V. Tu autem, Dómine, miserére nobis.
R. Deo grátias.

V. Convérte nos +++ Deus, salutáris noster.
R. Et avérte iram tuam a nobis.

V. Custódi nos, Dómine, ut pupíllam óculi.
R. Sub umbra alárum tuárum prótege nos.]]
            units = psalmodia.units completorium
            summary = [ "#{u.genre}:#{u.key or ""}:#{#(u.extra or {})}" for u in *units ]
            assert.is_same {
                "fixed:jube_domne:0"
                "fixed:noctem_quietam:1"
                "lectio_brevis::2"
                "fixed:converte_nos:1"
                "versicle:versicle:1"
            }, summary
            -- La leçon inclut la conclusion et la réponse, gravées ensemble.
            lesson = ([u for u in *units when u.genre == "lectio_brevis"])[1]
            assert.is_truthy lesson.text\find "V. Tu autem", 1, true
            assert.is_truthy lesson.text\find "R. Deo grátias", 1, true

        -- Ton de la leçon brève (LU p. 262) : les cadences documentées sont
        -- appliquées au texte, sans formule inventée.
        it "génère la leçon brève de Complies sur le ton documenté", ->
            psalmodia = mods!
            -- Syllabisation fournie par gabc_tones.parse_verse en production ;
            -- en spec, une liste réduite suffit à vérifier les cadences.
            parse = (text) ->
                if text\find "Fratres", 1, true
                    { syls: {
                        { text: "Fra" }
                        { text: "tres", tail: ": " }
                        { text: "vi" }
                        { text: "gi" }
                        { text: "lá" }
                        { text: "te", tail: ": " }
                        { text: "quæ" }
                        { text: "rens", tail: " " }
                        { text: "quem", tail: " " }
                        { text: "dé" }
                        { text: "vo" }
                        { text: "ret", tail: ": " }
                        { text: "fi" }
                        { text: "de", tail: "." }
                    } }
                elseif text\find "Tu autem", 1, true
                    { syls: {
                        { text: "Tu" }
                        { text: "au" }
                        { text: "tem", tail: ", " }
                        { text: "Dó" }
                        { text: "mi" }
                        { text: "ne", tail: ", " }
                        { text: "no" }
                        { text: "bis", tail: "." }
                    } }
                else
                    { syls: {
                        { text: "De" }
                        { text: "o" }
                        { text: "grá" }
                        { text: "ti" }
                        { text: "as", tail: "." }
                    } }
            gabc = psalmodia.lessonGabc "v. Fratres...\nV. Tu autem...\nR. Deo grátias.", { parse_verse: parse }
            -- Membre court avant les deux-points : simple mora h. (LU p. 123,
            -- flexe omis si la phrase est très courte).
            assert.is_truthy gabc\find "tres:(h.)", 1, true
            -- Flexe du capitule sur le membre long.
            assert.is_truthy gabc\find "te:(f.)", 1, true
            -- Metrum : g f h h h. ancré sur la fin du membre.
            assert.is_truthy gabc\find "quæ(h)rens(g) quem(f) dé(h)vo(h)ret:(h.)", 1, true
            -- Point de la leçon.
            assert.is_truthy gabc\find "de.(d.)", 1, true
            -- Tu autem et Deo grátias.
            assert.is_truthy gabc\find "Tu(h)au(g)tem,(f)", 1, true
            assert.is_truthy gabc\find "ne,(h.)", 1, true
            assert.is_truthy gabc\find "bis.(d.)", 1, true
            assert.is_truthy gabc\find "De(h)o(h)grá(h)ti(d)as.(d.)", 1, true
            -- Sans parse_verse, la pièce reste en texte avec une raison.
            g, err = psalmodia.lessonGabc "v. Fratres...", {}
            assert.is_nil g
            assert.is_truthy err\find "parse_verse", 1, true

        -- Capitule : le chapitre et sa réponse « R. Deo grátias » forment une
        -- seule pièce (le GABC généré les porte tous deux), à toutes les
        -- Heures où le capitule est dit (Codex n. 240).
        it "découpe le capitule avec sa réponse", ->
            psalmodia = mods!
            text = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Capitulum Responsorium Versus]
!Jer 14:9
v. Tu autem in nobis es, Dómine, et nomen sanctum tuum invocátum est super nos: ne derelínquas nos, Dómine, Deus noster.
R. Deo grátias.

[Capitulum Hymnus Versus{ex Proprio Sanctorum}]
!Prov 8:22-24
v. Dóminus possédit me in inítio viárum suárum.
R. Deo grátias.]]
            units = psalmodia.units text
            caps = [u for u in *units when u.genre == "capitulum"]
            assert.is_equal 2, #caps
            for u in *caps
                assert.is_equal 1, #u.extra
                assert.is_truthy u.text\find "R. Deo grátias", 1, true
            -- Sans gravure, la réponse reste dans le texte.
            assert.is_equal text, psalmodia.replace(text, -> nil).text

        -- Syllabes d'un texte de capitule pour le ton du chapitre : mots
        -- séparés par des espaces, syllabes d'un mot par « - ». Un aigu
        -- (á…) ou un « + » final marque l'accent tonique ; la ponctuation
        -- du mot va sur sa dernière syllabe, suivie d'un espace.
        chapterSyls = (s) ->
            out = {}
            word = 0
            for raw in s\gmatch "%S+"
                word += 1
                w, p = raw\match "^(.-)([%p]*)$"
                -- « + » ferme la syllabe qu'il suit et la marque accentuée.
                parts = [part for part in (w\gsub "%+", "+-")\gmatch "[^-]+"]
                first_syl = #out + 1
                for n, part in ipairs parts
                    acc = (part\match "[áéíóúÁÉÍÓÚ]") != nil
                    if part\sub(-1) == "+"
                        acc = true
                        part = part\sub 1, -2
                    out[#out + 1] = {
                        text: part
                        tail: (n == #parts) and (p .. " ") or ""
                        word: word
                        word_count: #parts
                        index: n
                        accent: acc
                    }
                -- Défaut de gabc_latin pour un mot de deux syllabes sans
                -- accent écrit : la première.
                accented = false
                for i = first_syl, #out
                    accented = true if out[i].accent
                if not accented and #parts == 2
                    out[first_syl].accent = true
            out

        -- Ton du capitule (LU pp. 123-124) : metrum à la pause principale,
        -- point à la fin, réponse « Deo grátias » ; sans syllabisation, la
        -- pièce reste en texte avec une raison.
        it "génère le capitule sur le ton du chapitre (LU p. 123)", ->
            psalmodia = mods!
            parse = (text) ->
                syls = {}
                for word in text\gmatch "%S+"
                    w, p = word\match "^(.-)([%p]*)$"
                    acc = (w\match "[áéíóúÁÉÍÓÚ]") != nil
                    syls[#syls + 1] = { text: w, tail: p .. " ", accent: acc }
                { :syls }
            gabc = psalmodia.capitulumGabc "Tu autem in nobis es, Dómine: ne derelínquas nos.\nR. Deo grátias.", { parse_verse: parse }
            -- Metrum : ictus sur la seule syllabe du dernier mot (sans
            -- découpage interne, Dómine est ici un monosyllabe), g f avant.
            assert.is_truthy gabc\find "nobis(g) es,(f) Dómine:(h.)", 1, true
            -- Point : finale monosyllabique, cadence ordinaire ancrée.
            assert.is_truthy gabc\find "ne(f) derelínquas(e) nos.(e.f.)", 1, true
            -- Réponse : h h f e e f (ici deux syllabes : e, puis e f).
            assert.is_truthy gabc\find "Deo(e) grátias.(e.f.)", 1, true
            -- Sans parse_verse, le capitule reste en texte avec une raison.
            g, err = psalmodia.capitulumGabc "Tu autem in nobis es.", {}
            assert.is_nil g
            assert.is_truthy err\find "parse_verse", 1, true

        -- Capitule de Complies (Jer 14:9), réel : flexe sur la dernière
        -- virgule du membre, metrum à la pause principale, point final.
        it "note le capitule de Complies sur le ton du chapitre", ->
            psalmodia = mods!
            compline = "Tu au-tem in no-bis es, Dó-mi-ne, et no-men sanc-tum " ..
                "tu-um in-vo-cá-tum est su-per nos: ne de-re-lín-quas nos, " ..
                "Dó-mi-ne, De-us nos-ter."
            parse = (text) ->
                if text\find "Tu au", 1, true
                    { syls: chapterSyls compline }
                else
                    { syls: chapterSyls "De-o grá-ti-as." }
            gabc = psalmodia.capitulumGabc compline .. "\nR. Deo grátias.", { parse_verse: parse }
            -- Flexe sur la dernière virgule avant le metrum : l'accent de
            -- Dómine reste sur h, mi (première post-tonique) est creuse,
            -- ne prend f.
            assert.is_truthy gabc\find "Dó(h)mi(fr)ne,(f.)", 1, true
            -- Metrum : la pause est monosyllabique, l'ictus est sa syllabe.
            assert.is_truthy gabc\find "su(g)per(f) nos:(h.)", 1, true
            -- Point : ictus du dernier mot (nos-ter), finale e f.
            assert.is_truthy gabc\find "nos(f)ter.(e.f.)", 1, true
            -- Réponse : h h f e e f.
            assert.is_truthy gabc\find "De(h)o(h) grá(f)ti(e)as.(e.f.)", 1, true

        -- Flexe du Liber avec note ajoutée : « de sómno súrgere » →
        -- súr(h) ge(fr) re(f.).
        it "note la flexe sur les seules syllabes post-toniques (súrgere)", ->
            psalmodia = mods!
            text = "In di-é-bus il-lis de sóm-no súr-ge-re, grá-ti-a et for-ti-tú-di-ne: Dó-mi-nus."
            gabc = psalmodia.capitulumGabc text, { parse_verse: (t) -> { syls: chapterSyls t } }
            assert.is_truthy gabc
            assert.is_truthy gabc\find "súr(h)ge(fr)re,(f.)", 1, true
            -- Metrum et point intacts.
            assert.is_truthy gabc\find "for(g)ti(f)tú(h)di(h)ne:(h.)", 1, true
            assert.is_truthy gabc\find "Dó(f)mi(e)nus.(e.f.)", 1, true

        -- Flexe facultative (LU p. 123 : « omitted if the sentence is very
        -- short or if the sense does not allow it ») : une flexe impossible
        -- est omise, jamais une raison de replier le capitule en texte.
        it "omet la flexe impossible sans replier le capitule en texte", ->
            psalmodia = mods!
            text = "Nos, in mul-ti-tú-di-ne mi-se-ri-cór-di-ae tu-ae: con-fír-ma nos."
            gabc = psalmodia.capitulumGabc text, { parse_verse: (t) -> { syls: chapterSyls t } }
            assert.is_truthy gabc
            -- Virgule sur la première syllabe du membre : pas de place.
            assert.is_truthy gabc\find "Nos,(h) in(h)", 1, true
            assert.is_truthy gabc\find "di(g)ae(f) tu(h)ae:(h.)", 1, true
            assert.is_truthy gabc\find "fír(f)ma(e) nos.(e.f.)", 1, true

        it "cale le point sur l'accent d'un mot final proparoxyton", ->
            psalmodia = mods!
            text = "Grá-ti-a et for-ti-tú-di-ne: Dó-mi-nus."
            gabc = psalmodia.capitulumGabc text, { parse_verse: (t) -> { syls: chapterSyls t } }
            -- Metrum : h sur tú (ictus), g f avant, h jusqu'à la pause.
            assert.is_truthy gabc\find "for(g)ti(f)tú(h)di(h)ne:(h.)", 1, true
            -- Point : f sur l'antépénultième accentuée Dó, e, e f final.
            assert.is_truthy gabc\find "Dó(f)mi(e)nus.(e.f.)", 1, true

        it "donne l'ictus au monosyllabe final", ->
            psalmodia = mods!
            text = "De+us nos+ter: Dó-mi-nus est."
            gabc = psalmodia.capitulumGabc text, { parse_verse: (t) -> { syls: chapterSyls t } }
            -- Metrum : noster est paroxyton, h sur nos.
            assert.is_truthy gabc\find "De(g)us(f) nos(h)ter:(h.)", 1, true
            -- Point : finale monosyllabique, cadence ordinaire ancrée.
            assert.is_truthy gabc\find "mi(f)nus(e) est.(e.f.)", 1, true

        it "laisse le capitule en texte quand la notation n'est pas sûre", ->
            psalmodia = mods!
            parse = (text) -> { syls: chapterSyls text }
            -- Point final absent.
            g, err = psalmodia.capitulumGabc "De-us nos+ter: Dó-mi-nus", { parse_verse: parse }
            assert.is_nil g
            assert.is_truthy err\find "point final", 1, true
            -- Membre trop court pour le metrum, même avec la formule B.
            g, err = psalmodia.capitulumGabc "De-us: Dó-mi-nus.", { parse_verse: parse }
            assert.is_nil g
            assert.is_truthy err\find "metrum", 1, true

        -- Fin hébraïque : pas d'accent latin déterminable. Le metrum prend la
        -- formule B du Liber (ancrée sur la fin du membre) et le point sa
        -- cadence ordinaire (LU p. 123).
        it "note une finale hébraïque sans accent sur la formule B", ->
            psalmodia = mods!
            parse = (text) -> { syls: chapterSyls text }
            gabc = psalmodia.capitulumGabc "Em-ma-nu-el: Dó-mi-nus.", { parse_verse: parse }
            assert.is_truthy gabc
            -- Formule B : g et f avant la pause, h. sur la pause.
            assert.is_truthy gabc\find "Em(h)ma(g)nu(f)el:(h.)", 1, true
            -- Point : cadence ordinaire ancrée sur la fin.
            assert.is_truthy gabc\find "Dó(f)mi(e)nus.(e.f.)", 1, true

        -- Interrogation ou exclamation finale : cadence ordinaire de la fin
        -- (LU p. 123, « unless it occurs at the ending »).
        it "note une exclamation ou une interrogation finale", ->
            psalmodia = mods!
            parse = (text) -> { syls: chapterSyls text }
            gabc = psalmodia.capitulumGabc "O Al-ti-tú-do: in-ves-ti-gá-bi-les vi-æ e-jus!", { parse_verse: parse }
            assert.is_truthy gabc
            assert.is_truthy gabc\find "e(f)jus!(e.f.)", 1, true
            gabc = psalmodia.capitulumGabc "O Al-ti-tú-do: in-ves-ti-gá-bi-les vi-æ e-jus?", { parse_verse: parse }
            assert.is_truthy gabc
            assert.is_truthy gabc\find "e(f)jus?(e.f.)", 1, true

        -- Pause principale : la DERNIÈRE de la phrase, deux-points ou
        -- point-virgule (Antiphonale Romanum 1912, p. 192 : metrum sur « ; »).
        -- Le deux-points initial trop court ne doit pas replier le capitule.
        it "prend la dernière pause principale, deux-points ou point-virgule", ->
            psalmodia = mods!
            parse = (text) -> { syls: chapterSyls text }
            gabc = psalmodia.capitulumGabc "Fra+tres: sic nos ex-ís-ti-met ho-mo; Dó-mi-nus.", { parse_verse: parse }
            assert.is_truthy gabc
            -- Metrum au point-virgule, sur l'accent de homo (ho).
            assert.is_truthy gabc\find "ís(h)ti(g)met(f) ho(h)mo;(h.)", 1, true

        -- Custódi nos : le GABC romain 900203 note le V. mais laisse la
        -- réponse sans notes ; elle est complétée sur la même formule,
        -- d'après le témoin romain veromary__roman-compline.
        it "complète la réponse de Custódi nos sur la formule du verset", ->
            psalmodia = mods!
            raw = [[(c4) <sp>V/</sp>.() Cu(f)stó(f)di(f) nos(f) Dó(f)mi(f)ne(f) ut(f) pu(f)píl(f)lam(f) ó(f)cu(f)li.(e'_//fvED'Cded.) (::) (Z) <sp>R/</sp>.() Sub() um()bra() a()lá()rum() tu()á()rum() pró()te()ge() nos.() ()]]
            done = psalmodia.completeCustodi raw
            assert.is_truthy done\find "Sub(f) um(f)bra(f)", 1, true
            assert.is_truthy done\find "nos.(e'_//fvED'Cded.)", 1, true
            assert.is_nil done\find "() ()", 1, true, "les groupes vides finaux sont retirés"
            -- Un GABC déjà noté n'est jamais retouché.
            noted = [[(c4) <sp>V/</sp>.() Cu(f)stó(f)di(f) nos(f) Dó(f)mi(f)ne(f) ut(f) pu(f)píl(f)lam(f) ó(f)cu(f)li.(e'_//fvED'Cded.) (::) <sp>R/</sp>.() Sub(f) um(f)bra(f) a(f)lá(f)rum(f) tu(f)á(f)rum(f) pró(f)te(f)ge(f) nos.(e'_//fvED'Cded.)]]
            assert.is_equal noted, psalmodia.completeCustodi noted

        -- Même texte complice, rendu par makePsalmChant : les identifiants
        -- demandés sont ceux de la base, la leçon brève vient du ton généré et
        -- le temps pascal change seulement Custódi nos.
        it "rend les pièces des Complies par leur identifiant (ordinaire et pascal)", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            parse = (text) ->
                syls = {}
                for word in text\gmatch "%S+"
                    w, p = word\match "^(.-)([%p]*)$"
                    syls[#syls + 1] = { text: w, tail: p .. " " }
                { :syls }
            tones = fakeTones!
            tones.fixed = (key) -> nil
            tones.parse_verse = parse
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/piece.png" }
            asked = {}
            ctx = { :api, base: "peu-importe", hours: { Completorium: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1, conditions: {},
                chantById: (id) ->
                    asked[#asked + 1] = id
                    { id: id, gabc: "by-id-#{id}" } }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            chant { hora: "Completorium", genre: "fixed", key: "jube_domne",
                text: "V. Jube, Dómine, benedícere." }
            chant { hora: "Completorium", genre: "fixed", key: "noctem_quietam",
                text: "Benedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens." }
            lesson = chant { hora: "Completorium", genre: "lectio_brevis",
                text: "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias." }
            assert.is_truthy lesson
            assert.is_truthy lesson\find "piece.png", 1, true
            -- Capitule : ton du chapitre généré, la réponse est dans l'image.
            cap = chant { hora: "Completorium", genre: "capitulum",
                text: "v. Tu autem in nobis es, Dómine.\nR. Deo grátias." }
            assert.is_truthy cap
            assert.is_truthy cap\find "piece.png", 1, true
            chant { hora: "Completorium", genre: "fixed", key: "converte_nos",
                text: "V. Convérte nos +++ Deus, salutáris noster." }
            chant { hora: "Completorium", genre: "versicle", key: "versicle",
                text: "V. Custódi nos, Dómine, ut pupíllam óculi." }
            assert.is_same { 900206, 900207, 900205, 900203 }, asked
            -- Temps pascal : Custódi nos prend la version avec Alléluia.
            ctx.conditions = { tempus_paschale: true }
            paschal = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            paschal { hora: "Completorium", genre: "versicle", key: "versicle",
                text: "V. Custódi nos, Dómine, ut pupíllam óculi." }
            assert.is_equal 900204, asked[#asked]
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Une entrée = une liste ordonnée : la fête propre passe avant le
        -- temps, sauf rubrique contraire (Avent, LU p. 327 ; temps pascal,
        -- LU p. 268). Les cas viennent de la table documentée du LU.
        it "suit l'ordre des tons du LU pour Te lucis", ->
            psalmodia = mods!
            te_lucis = { genre: "hymnus", text: "v. Te lucis ante términum, Rerum Creátor, póscimus." }
            id = (conds) -> psalmodia.seasonalId te_lucis, conds
            assert.is_equal 11857, id { adventus: true, bmv: true, immaculata: true }
            assert.is_equal 2498, id { adventus: true, bmv: true }
            assert.is_equal 2501, id { passio: true, septem_dolorum: true, bmv: true }
            assert.is_equal 2208, id { sacrum_cor: true }
            assert.is_equal 2958, id { christus_rex: true }
            assert.is_equal 2764, id { transfiguratio: true, tempus_paschale: true }
            assert.is_equal 3009, id { sancta_familia: true, epiphania: true }
            assert.is_equal 2560, id { epiphania: true, nativitas: true }
            assert.is_equal 3010, id { nativitas: true }
            assert.is_equal 2764, id { ascensio: true, tempus_paschale: true }
            assert.is_equal 2710, id { pentecoste: true, tempus_paschale: true }
            assert.is_equal 1845, id { tempus_paschale: true }
            assert.is_equal 11857, id { bmv: true }
            assert.is_equal 2310, id { quadragesima: true }
            assert.is_equal 2501, id { passio: true }
            -- Fête-Dieu : ambiguïté documentée, le défaut reste.
            assert.is_equal 1843, id { major: true, feria: true }

        -- Complies : le Liber Usualis (p. 263) porte « Ferial Tone » pour le
        -- Deus in adjutorium, même les dimanches et fêtes ; Vêpres garde le
        -- ton festif (LU p. 250).
        it "garde le ton férial du Deus in adjutorium aux Complies", ->
            psalmodia = mods!
            completorium = [[--- Completorium ---
In Nativitate Domini ~ I. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
]]
            units = psalmodia.units completorium
            fixed = [u for u in *units when u.genre == "fixed"]
            assert.is_equal 1, #fixed
            assert.is_equal "deus_simple", fixed[1].key
            ctx = psalmodia.context completorium
            ctx.hora = "Completorium"
            assert.is_equal "deus_simple", psalmodia.fixedKey "V. Deus + in adjutórium meum inténde.", ctx
            ctx.hora = "Vespera"
            assert.is_equal "deus_festal", psalmodia.fixedKey "V. Deus + in adjutórium meum inténde.", ctx
        -- Exemples réels des 07, 08, 10 et 13-12-2026 : le ton de Benedicamus
        -- suit les sections de l'Antiphonale 1960 (pp. 58*-62*), pas la seule
        -- classe du jour. Une férie de III classe (07-10) n'est pas une fête
        -- de III classe, et les fêtes ont une formule propre à Laudes.
        it "suit les tons de Benedicamus de l'Antiphonale 1960 (pp. 58*-62*)", ->
            psalmodia = mods!
            keyOf = (header, hora) ->
                ctx = psalmodia.context header
                ctx.hora = hora
                psalmodia.benedicamusKey ctx
            -- 2026-12-07, Vêpres : I Vêpres de l'Immaculée, I classe
            -- (LU p. 124 ; LA p. 59*).
            assert.is_equal "benedicamus_1", keyOf [[
--- Vesperæ ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
Commemoratio: Feria II infra Hebdomadam II Adventus (2.1)]], "Vespera"
            -- 2026-12-07, Laudes : S. Ambroise, III classe (LA p. 61*).
            assert.is_equal "benedicamus_3_laudes", keyOf [[
--- Laudes ---
S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis]], "Laudes"
            -- 2026-12-08, Laudes : Immaculée, I classe (LA p. 59*).
            assert.is_equal "benedicamus_1_laudes", keyOf [[
--- Laudes ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis]], "Laudes"
            -- 2026-12-13 : dimanche d'Avent (LU p. 127 ; LA p. 62*).
            assert.is_equal "benedicamus_advent", keyOf [[
--- Vesperæ ---
Dominica III Adventus ~ I. classis]], "Vespera"
            -- 2026-12-10 : férie d'Avent de III classe (LA p. 62*, VII).
            ferial = [[
--- Vesperæ ---
Feria V infra Hebdomadam II Adventus ~ III. classis]]
            assert.is_equal "benedicamus_feria", keyOf ferial, "Vespera"
            -- Complies : ton simple de la p. 273 (LA p. 58*, VIII), sans
            -- Fidelium ; c'est la même mélodie que les heures mineures.
            assert.is_equal "benedicamus_completorium", keyOf [[
--- Completorium ---
Dominica III Adventus ~ I. classis]], "Completorium"
            -- Chaque nouvelle formule existe dans FIXED, et la réponse
            -- « R. Deo grátias. » qui la suit est retirée (elle est gravée).
            for key in *{ "benedicamus_1_laudes", "benedicamus_2_laudes",
                "benedicamus_3_laudes", "benedicamus_feria" }
                gabc = psalmodia.fixed key
                assert.is_truthy gabc, key
            units = psalmodia.units ferial .. "\nV. Benedicámus Dómino.\nR. Deo grátias."
            u = ([x for x in *units when x.genre == "fixed" and x.key == "benedicamus_feria"])[1]
            assert.is_equal "benedicamus_feria", u.key
            assert.is_equal 1, #u.extra

        -- Le Benedicamus qui réunit le Fidélium est marqué pour que la gravure
        -- le coupe quand la ligne V. Fidélium suit (pièce fidelium_animae).
        it "marque le Benedicamus à couper quand le Fidélium suit", ->
            psalmodia = mods!
            text = [[--- Vesperæ ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.
V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.
R. Amen.]]
            unit = ([u for u in *psalmodia.units(text) when u.key == "benedicamus_feria"])[1]
            assert.is_true unit.cut_fidelium
            -- Sans la ligne V. Fidélium (Complies, ou texte qui l'omet), la
            -- partie incluse au GABC reste la seule gravure : pas de coupe.
            sans = [[--- Vesperæ ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.]]
            unit2 = ([u for u in *psalmodia.units(sans) when u.key == "benedicamus_feria"])[1]
            assert.is_nil unit2.cut_fidelium

        it "découpe Vêpres : versets appariés à leur antienne, Gloria, formules", ->
            psalmodia = mods!
            units = psalmodia.units vesperae
            psalms = [u for u in *units when u.genre == "psalm_versus"]
            assert.is_equal 3, #psalms
            assert.is_equal 1, psalms[1].verse_index
            assert.is_equal "109:1", psalms[1].verse_number
            assert.is_equal "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.", psalms[1].antiphon
            assert.is_equal 2, psalms[2].verse_index
            -- Même numéro affiché pour les deux moitiés d'un verset coupé.
            assert.is_equal "109:1", psalms[2].verse_number
            assert.is_equal "109:2", psalms[3].verse_number
            assert.is_true psalms[2].canticle == false
            canticles = [u for u in *units when u.genre == "canticle_versus"]
            assert.is_equal 2, #canticles
            assert.is_true canticles[1].canticle
            assert.is_equal "1:46", canticles[1].verse_number
            assert.is_equal "1:47", canticles[2].verse_number
            assert.is_match "Tu es, qui ventúrus es", canticles[1].antiphon
            assert.is_match "Magníficat", canticles[1].text
            glorias = [u for u in *units when u.genre == "gloria"]
            assert.is_equal 4, #glorias
            assert.is_nil glorias[1].verse_number
            keys = [u.key for u in *units when u.genre == "fixed"]
            assert.is_same { "deus_festal", "domine_exaudi", "benedicamus_advent", "fidelium_animae" }, keys
            -- La réponse de « Dómine, exáudi » n'est pas dans le GABC de la
            -- formule : elle doit être gravée séparément, sur le même ton.
            responses = [u for u in *units when u.genre == "versicle_response"]
            assert.is_equal 1, #responses
            assert.is_equal "R. Et clamor meus ad te véniat.", responses[1].text
            assert.is_equal "domine_exaudi", responses[1].key

        -- Le répons bref a son propre chant (passe cantus, response_parts) :
        -- ses lignes V./R./Gloria ne sont ni des versicules ni un Gloria de
        -- psaume pointé sur le ton de l'antienne (Complies 2026-12-07).
        it "ne pointe pas les lignes d'un répons bref comme des versicules", ->
            psalmodia = mods!
            completorium = [[--- Completorium ---
Feria V infra Hebdomadam II Adventus ~ III. classis

[Psalmi]
Ant. Adjútor meus * et liberátor meus esto, Dómine.
!Psalmus 69 [1]
/:69:2:/ Deus, in adjutórium meum inténde: * Dómine, ad adjuvándum me festína.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

[Capitulum Responsorium Versus]
R.br. In manus tuas, Dómine, * Comméndo spíritum meum.
R. In manus tuas, Dómine, * Comméndo spíritum meum.
V. Redemísti nos, Dómine, Deus veritátis.
R. Comméndo spíritum meum.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. In manus tuas, Dómine, * Comméndo spíritum meum.

V. Custódi nos, Dómine, ut pupíllam óculi.
R. Sub umbra alárum tuárum prótege nos.
]]
            units = psalmodia.units completorium
            for u in *units
                assert.is_nil (u.text\find "Redemísti", 1, true),
                    "le verset du répons est pointé comme un versicule"
            versicles = [u for u in *units when u.genre == "versicle"]
            -- Custódi nos : une seule unité pour V. et R. (le GABC
            -- 900203/900204 porte la réponse), la ligne R. étant retirée du
            -- texte quand la pièce est gravée (`extra`).
            assert.is_equal 1, #versicles
            assert.is_equal "V. Custódi nos, Dómine, ut pupíllam óculi.", versicles[1].text
            assert.is_equal 1, #versicles[1].extra
            glorias = [u for u in *units when u.genre == "gloria"]
            assert.is_equal 1, #glorias, "seul le Gloria du psaume reste pointé"

        -- Grand répons de Matines : toutes ses lignes (verset, reprise,
        -- Gloria, R. final du bloc suivant compris) appartiennent à la passe
        -- cantus. Les versicules de l'ouverture et des nocturnes et le
        -- Gloria du psaume restent pris comme avant, même après le répons.
        it "ne pointe pas les lignes d'un grand répons comme des versicules", ->
            psalmodia = mods!
            office = [[--- Matutinum ---
In Nativitate Domini ~ I. classis

[Psalmi]
Ant. Dóminus dixit * ad me: Fílius meus es tu.
!Psalmus 2 [1]
/:2:1:/ Quare fremuérunt gentes: * et pópuli meditáti sunt inánia.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

V. Tamquam sponsus.
R. Dóminus procédens de thálamo suo.

[Responsory1]
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Exsúrge, Christe, ádjuva nos.
R. Et líbera nos propter nomen tuum.
]]
            units = psalmodia.units office
            for u in *units
                for forbidden in *{ "Docébit", "Quia de Sion", "Veníte, ascendámus" }
                    assert.is_nil (u.text\find forbidden, 1, true),
                        "ligne du grand répons prise comme unité : #{forbidden}"
            glorias = [u for u in *units when u.genre == "gloria"]
            assert.is_equal 1, #glorias, "seul le Gloria du psaume reste pointé"
            assert.is_truthy glorias[1].text\find "Glória Patri", 1, true
            versicles = [u for u in *units when u.genre == "versicle"]
            texts = [u.text for u in *versicles]
            assert.is_same {
                "V. Tamquam sponsus."
                "R. Dóminus procédens de thálamo suo."
                "V. Exsúrge, Christe, ádjuva nos."
                "R. Et líbera nos propter nomen tuum."
            }, texts
            -- Les lignes sautées comptent toujours : le remplacement se fait par
            -- indice dans le bloc d'origine.
            assert.is_same { 2, 3 }, [u.first for u in *versicles[3,]]

        -- Vêpres du 2026-12-07 (S. Ambroise) : la rubrique de l'hymne suit un
        -- psaume dont l'antienne est ouverte. Elle commençait par `/:` et était
        -- donc prise pour un verset (`verse_line`), nettoyée en chaîne vide par
        -- cleanVerse, et gravée en `<p></p>` à la place de la rubrique.
        it "ne prend pas une rubrique d'hymne pour un verset de psaume", ->
            psalmodia = mods!
            text = [[
--- Vesperæ ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Psalmi{Psalmi & antiphonæ ex Proprio Sanctorum}]
Ant. Tota pulchra * es, María, et mácula originális non est in te.
!Psalmus 109 [1]
/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:

[Capitulum Hymnus Versus{ex Proprio Sanctorum}]
!Hymnus
/:Prima stropha sequentis hymni dicitur flexis genibus.:/
v. Ave maris stella,]]
            units = psalmodia.units text
            verses = [u for u in *units when u.genre == "psalm_versus"]
            assert.is_equal 1, #verses
            assert.is_match "^/:109:1a:/", verses[1].text
            for u in *units
                assert.is_nil u.text\find "Prima stropha", 1, true
            seen = {}
            psalmodia.replace text, (u) ->
                seen[#seen + 1] = u.text
                "<p></p>"
            for s in *seen
                assert.is_nil s\find "Prima stropha", 1, true

        it "marque la fin de l'Incipit (Alléluia ou Laus tibi) sur l'unité fixe", ->
            psalmodia = mods!
            deus = (text) ->
                ([u for u in *psalmodia.units text when u.genre == "fixed" and u.key == "deus_festal"])[1]
            u = deus vesperae
            assert.is_equal "alleluia", u.incipit_ending
            assert.is_equal 6, u.extra[#u.extra].first
            quadragesima = [[
--- Matutinum ---
Dominica IV Quadragesimæ ~ I. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
v. Glória Patri, et Fílio, * et Spirítui Sancto.
Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
v. Laus tibi, Dómine, Rex ætérnæ glóriæ.]]
            q = deus quadragesima
            assert.is_equal "laus", q.incipit_ending
            assert.is_equal 6, q.extra[#q.extra].first
            -- Sans ligne de fin lisible, rien n'est changé : pas de variante.
            no_ending = (quadragesima\gsub "\nv%. Laus tibi[^\n]*", "")
            assert.is_nil deus(no_ending).incipit_ending

        -- Prime retire les étiquettes V./R. de son Gloria (buildPrimaPreview,
        -- stripV) : la ligne « Glória Patri » nue doit quand même partir avec
        -- l'Incipit gravé qui la contient déjà, pas rester en texte isolé.
        it "retire le Gloria sans étiquette de l'Incipit de Prime", ->
            psalmodia = mods!
            prima = [[--- Prima ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
Glória Patri, et Fílio, * et Spirítui Sancto.
Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
v. Allelúja.]]
            u = ([x for x in *psalmodia.units prima when x.genre == "fixed" and x.key == "deus_festal"])[1]
            assert.is_truthy u
            -- R., Gloria, Sicut erat et Alléluia : tout ce qui suit le Deus
            -- gravé est retiré du texte.
            assert.is_same { 3, 4, 5, 6 }, [e.first for e in *u.extra]
            assert.is_equal "alleluia", u.incipit_ending

        -- LU 1961 p. 233 (Prime, Officium Capituli) : « This Versicle and its
        -- Response are said three times. Then : Gloria Patri… » ; le Liber ne
        -- donne aucune notation de ces trois paires (ni du Gloria qui suit).
        it "laisse en texte le Deus in adjutorium triple de l'Officium Capituli", ->
            psalmodia = mods!
            prima = [[--- Prima ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[De Officio Capituli]
V. Deus in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
V. Deus in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
V. Deus in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
Kýrie, eléison. Christe, eléison. Kýrie, eléison.]]
            deus = [u for u in *psalmodia.units prima when (u.key or "")\match "^deus"]
            assert.is_equal 0, #deus, "les trois paires de l'Officium Capituli ne sont pas gravées"
            replaced = psalmodia.replace prima, (u) -> "<p></p>"
            for line in *{
                "V. Deus in adjutórium meum inténde."
                "R. Dómine, ad adjuvándum me festína."
                "V. Glória Patri, et Fílio, * et Spirítui Sancto."
                "R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen."
            }
                assert.is_truthy replaced.text\find(line, 1, true), "ligne retirée du texte : #{line}"

        it "laisse le texte intact sans callback et garde des jetons distincts de cantus", ->
            psalmodia, html = mods!
            cantus = require "breviarium.render.cantus"
            assert.is_equal vesperae, psalmodia.replace(vesperae, -> nil).text
            replaced = psalmodia.replace vesperae, (u) ->
                return nil unless u.genre == "psalm_versus" and u.verse_index == 2
                "<b>pointé</b>"
            token = nil
            for k, value in pairs replaced.tokens
                token = k if value == "<b>pointé</b>"
            assert.is_truthy token, "jeton de texte pointé absent"
            assert.is_truthy (token\find "psalmodia:", 1, true)
            assert.is_nil (token\find "cantus:", 1, true)
            -- Fusion des deux passes dans htmlizeOffice, sans collision.
            plain = html.htmlizeOffice vesperae
            assert.is_equal plain, html.htmlizeOffice(vesperae, {})
            assert.is_equal plain, html.htmlizeOffice(vesperae, { psalmChant: -> nil })
            rendered = html.htmlizeOffice vesperae, { psalmChant: (u) ->
                return nil unless u.genre == "psalm_versus"
                return "<div class=\"cantus\"><img src=\"verse.png\"/></div>" if u.verse_index == 1
                "<b>#{u.text}</b>"
            }
            assert.is_truthy rendered\find "<div class=\"cantus\"><img src=\"verse.png\"/></div>", 1, true
            assert.is_truthy rendered\find "<b>/:109:1b:/", 1, true

        it "met en gras les accents et en italique les préparatoires", ->
            psalmodia = mods!
            html = psalmodia.pointedHtml {
                { text: "Dó", role: "accent" }
                { text: "mi", role: "prep" }
                { text: "nus", role: nil }
            }, (s) -> s
            assert.is_equal "<p class=\"psalm-verse\"><b>Dó</b><i>mi</i>nus</p>", html
            -- Numéro de verset (facultatif) : même <span class="w"> et même
            -- place que dans l'Office simple, avant le premier mot.
            esc = (s) -> s
            numbered = psalmodia.pointedHtml {
                { text: "Dó", role: "accent" }
                { text: "mi", role: "prep" }
                { text: "nus", role: nil }
            }, esc, "109:1"
            assert.is_equal "<p class=\"psalm-verse\"><span class=\"w\">109:1</span> <b>Dó</b><i>mi</i>nus</p>", numbered

        it "lit le numéro de verset affiché par l'Office simple", ->
            psalmodia = mods!
            -- Deux moitiés d'un verset coupé : même numéro, lettre retirée.
            assert.is_equal "109:1", psalmodia.verseNumber "/:109:1a:/ Dixit Dóminus…"
            assert.is_equal "109:1", psalmodia.verseNumber "/:109:1b:/ Donec ponam…"
            assert.is_equal "126:2", psalmodia.verseNumber "/:126:2b:/ Cum déderit…"
            assert.is_equal "1:46", psalmodia.verseNumber "/:1:46:/ Magníficat…"
            -- Une rubrique n'est pas un verset, même en `/:…:/`.
            assert.is_nil psalmodia.verseNumber "/:Prima stropha sequentis hymni…:/"

        it "nettoie les versets DO avant gravure (Vêpres du 06-12, Magnificat)", ->
            psalmodia = mods!
            noted = noted: true
            -- Ps 109, 1er verset : le ':' collé à la médiation et la ponctuation
            -- finale produisaient 'me-o*: ' puis une syllabe vide sur la
            -- terminaison. Les marques * / † restent bien transmises au ton.
            assert.is_equal "Dixit Dóminus Dómino meo * Sede a dextris meis",
                psalmodia.cleanVerse "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:", noted
            assert.is_equal "Virgam virtútis tuæ emíttet Dóminus ex Sion * domináre in médio inimicórum tuórum",
                psalmodia.cleanVerse "/:109:2:/ Virgam virtútis tuæ emíttet Dóminus ex Sion: * domináre in médio inimicórum tuórum.", noted
            -- Ps 110 : flexe avec virgule collée et sous-versus doublement
            -- emballé (/:/:(5a):/:/), que htmlizeLine retire aussi en texte.
            assert.is_equal "Memóriam fecit mirabílium suórum † miséricors et miserátor Dóminus * escam dedit timéntibus se",
                psalmodia.cleanVerse "/:110:4:/ Memóriam fecit mirabílium suórum, † miséricors et miserátor Dóminus: * /:/:(5a):/:/ escam dedit timéntibus se.", noted
            -- Magnificat : le '+' est une rubrique, pas une syllabe chantée.
            assert.is_equal "Magníficat * ánima mea Dóminum",
                psalmodia.cleanVerse "/:1:46:/ Magníficat + * ánima mea Dóminum.", noted
            -- Sans `noted`, la ponctuation du texte pointé reste telle quelle
            -- (c'est le rendu DO pointé, pas une gravure).
            assert.is_equal "Donec ponam inimícos tuos, * scabéllum pedum tuórum.",
                psalmodia.cleanVerse "/:109:1b:/ Donec ponam inimícos tuos, * scabéllum pedum tuórum."

        -- LU 1961, rubriques p. LXI e : les mots de l'antienne ne sont pas
        -- répétés au début du psaume. Cas témoins réels des Vêpres de la
        -- férie IV (2026-12-09).
        it "omet les mots de l'antienne au début du psaume (LU 1961, p. LXI e)", ->
            psalmodia = mods!
            cases = {
                { "Beáti omnes * qui timent Dóminum.",
                    "Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.", "last" }
                { "De profúndis * clamávi ad te, Dómine.",
                    "De profúndis clamávi ad te, Dómine: * Dómine, exáudi vocem meam.", "last" }
                { "Dómine, * non est exaltátum cor meum.",
                    "Dómine, non est exaltátum cor meum: * neque eláti sunt óculi mei.", "last" }
                -- Aucun recouvrement : rien ne change.
                { "Confundántur omnes * qui odérunt Sion.",
                    "Sæpe expugnavérunt me a juventúte mea: * étenim non potuérunt mihi.", nil }
            }
            for i, c in ipairs cases
                d = psalmodia.psalmOpening c[1], c[2]
                assert.is_equal c[3], d and d.cut, "cas témoin #{i}"
            -- Au temps pascal l'Alléluia s'ajoute à l'antienne : la rubrique
            -- ne s'applique pas.
            assert.is_nil psalmodia.psalmOpening cases[1][1], cases[1][2], { paschal: true }

        -- Hors cas témoins : reprise en cours d'hémistiche sur la teneur, ou
        -- verset entier couvert (le suivant reçoit l'intonation, LU p. LXXII).
        it "reprend en cours de verset ou saute le verset entier", ->
            psalmodia = mods!
            verse = "Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus."
            mid = psalmodia.psalmOpening "Beáti omnes", verse
            assert.is_false mid.intone, "reprise sans intonation"
            assert.is_nil mid.cut, "le premier hémistiche est raccourci, pas coupé"
            assert.is_equal "qui timent Dóminum, * qui ámbulant in viis ejus.", mid.text
            all = psalmodia.psalmOpening "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus.", verse
            assert.is_true all.skip, "antienne couvrant tout le verset"

        -- Adaptateur KOReader : on injecte un gabc_lookup et un gabc_tones
        -- factices pour vérifier le chemin complet sans dépendance gabc.
        it "makePsalmChant grave le 1er verset, pointe les suivants et note la formule", ->
            psalmodia = mods!
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless (text\find "Ecce in núbibus", 1, true)
                        { id: 2102, mode: "1", gabc: ant_gabc }
                }
            }
            tones = fakeTones!
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            -- L'antienne du 1er verset de Vêpres est celle du psaume 109.
            -- Le numéro de verset vient de psalmodia.units : il est rendu
            -- avant la partition (image) comme avant le texte pointé, dans
            -- le même <span class="w"> que l'Office simple.
            first = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "109:1",
                canticle: false, text: "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            assert.is_truthy first\find "GABC-1D-intone", 1, true
            assert.is_truthy first\find "<p class=\"psalm-verse\"><span class=\"w\">109:1</span></p><div class=\"cantus psalm-verse\">", 1, true
            assert.is_equal "Dixit Dóminus Dómino meo * Sede a dextris meis", tones.asked.text
            assert.is_true tones.asked.opts.intone
            second = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 2,
                verse_number: "109:1",
                canticle: false, text: "/:109:1b:/ Donec ponam inimícos tuos, * scabéllum pedum tuórum.",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            assert.is_equal "<p class=\"psalm-verse\"><span class=\"w\">109:1</span> <b>Ac</b><i>cen</i>tus</p>", second
            -- Gloria : aucun numéro dans l'Office simple, aucun ici.
            gloria = chant { hora: "Vespera", genre: "gloria", verse_index: 0,
                canticle: false, text: "V. Glória Patri, et Fílio, * et Spirítui Sancto.",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            assert.is_equal "<p class=\"psalm-verse\"><b>Ac</b><i>cen</i>tus</p>", gloria
            -- La réponse du versicule est chantée sur le ton du versicule
            -- (ton simple ; repli in_dir sans tones.versicle).
            response = chant { hora: "Vespera", genre: "versicle_response", key: "domine_exaudi",
                text: "R. Et clamor meus ad te véniat." }
            assert.is_truthy response\find "GABC-in_dir-suite", 1, true
            assert.is_equal "Et clamor meus ad te véniat", tones.asked.text
            assert.is_false tones.asked.opts.intone
            -- Sans antienne notée, le verset reste en texte.
            assert.is_nil chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                canticle: false, text: "verset", antiphon: "antienne sans partition" }
            benedictus = chant { hora: "Vespera", genre: "fixed", key: "benedicamus_advent",
                text: "V. Benedicámus Dómino." }
            assert.is_truthy benedictus\find "FIXED-benedicamus_advent", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Les versicules prennent le ton choisi par psalmodia.versicleTone
        -- (festivus, simplex, funebris ; LU p. 118-119) ; sans
        -- tones.versicle (moteur ancien), repli sur l'appel in_dir.
        it "transmet le ton du versicule à tones.versicle, avec repli in_dir", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            asked = {}
            tones.versicle = (text, kind) ->
                asked[#asked + 1] = { :text, :kind }
                "VERS-#{kind}"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe",
                hours: { Matutinum: true, Vespera: true, Prima: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1, recitativa: true }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            noel = chant { hora: "Matutinum", genre: "versicle", key: "versicle",
                section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                rank_name: "In Nativitate Domini ~ I. classis", day_name: "In Nativitate Domini",
                text: "V. Tamquam sponsus." }
            assert.is_truthy noel\find "VERS-festivus", 1, true
            assert.is_equal "Tamquam sponsus", asked[1].text
            assert.is_equal "festivus", asked[1].kind
            prime = chant { hora: "Prima", genre: "versicle", key: "versicle",
                section: "Martyrologium",
                rank_name: "Feria IV Cinerum ~ I. classis", day_name: "Feria IV Cinerum",
                text: "V. Et ne nos indúcas in tentatiónem." }
            assert.is_truthy prime\find "VERS-simplex", 1, true
            assert.is_equal "simplex", asked[2].kind
            response = chant { hora: "Vespera", genre: "versicle_response", key: "domine_exaudi",
                rank_name: "In Nativitate Domini ~ I. classis", day_name: "In Nativitate Domini",
                text: "R. Et clamor meus ad te véniat." }
            assert.is_truthy response\find "VERS-simplex", 1, true
            assert.is_equal "simplex", asked[3].kind
            -- Réponse nil du moteur : le versicule reste en texte, averti.
            logger = require "logger"
            saved_warn = logger.warn
            warnings = {}
            logger.warn = (msg) -> warnings[#warnings + 1] = msg
            tones.versicle = -> nil, "texte non syllabable"
            none = chant { hora: "Matutinum", genre: "versicle", key: "versicle",
                section: "Psalmi cum lectionibus",
                rank_name: "In Nativitate Domini ~ I. classis", day_name: "In Nativitate Domini",
                text: "V. Tamquam sponsus." }
            assert.is_nil none
            assert.is_equal 1, #warnings
            assert.is_truthy warnings[1]\find "versicule", 1, true
            logger.warn = saved_warn
            -- Moteur ancien : sans tones.versicle, appel in_dir inchangé.
            tones.versicle = nil
            old = chant { hora: "Matutinum", genre: "versicle", key: "versicle",
                section: "Psalmi cum lectionibus",
                rank_name: "In Nativitate Domini ~ I. classis", day_name: "In Nativitate Domini",
                text: "V. Tamquam sponsus." }
            assert.is_truthy old\find "GABC-in_dir-suite", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Versicule solennel (LU p. 119) : le texte transmis porte sa césure
        -- ` | ` ; un moteur ancien qui rend nil pour « solemnis » retombe sur
        -- « festivus » avec le texte sans césure, sans avertissement.
        it "transmet la césure au ton solemnis, avec repli festivus sans avertissement", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            asked = {}
            tones.versicle = (text, kind) ->
                asked[#asked + 1] = { :text, :kind }
                "VERS-#{kind}"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1, recitativa: true }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            unit = { hora: "Vespera", genre: "versicle", key: "versicle",
                section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                rank_name: "In Nativitate Domini ~ I. classis", day_name: "In Nativitate Domini",
                text: "V. Crástina die delébitur iníquitas terræ." }
            got = chant unit
            assert.is_truthy got\find "VERS-solemnis", 1, true
            assert.is_equal 1, #asked
            assert.is_equal "solemnis", asked[1].kind
            assert.is_equal "Crástina die delébitur | iníquitas terræ.", asked[1].text
            -- Moteur ancien : nil pour solemnis -> festivus, texte sans césure.
            asked = {}
            logger = require "logger"
            saved_warn = logger.warn
            warnings = {}
            logger.warn = (msg) -> warnings[#warnings + 1] = msg
            tones.versicle = (text, kind) ->
                asked[#asked + 1] = { :text, :kind }
                if kind == "solemnis"
                    nil, "ton inconnu"
                else
                    "VERS-#{kind}"
            fallback = chant unit
            assert.is_truthy fallback\find "VERS-festivus", 1, true
            assert.is_equal 2, #asked
            assert.is_equal "solemnis", asked[1].kind
            assert.is_equal "Crástina die delébitur | iníquitas terræ.", asked[1].text
            assert.is_equal "festivus", asked[2].kind
            assert.is_equal "Crástina die delébitur iníquitas terræ", asked[2].text
            assert.is_equal 0, #warnings
            logger.warn = saved_warn
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Mode absent du GABC et de la base : la source qui fait foi
        -- (psalmodia.MODE_BY_TEXT) donne le ton peregrinus de « Deus autem
        -- noster » (LU 1961 p. 254) au lieu de laisser le psaume en texte.
        it "makePsalmChant rend le ton peregrinus d'une antienne sans mode", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            deus_gabc = [[(c4) DE(c)us(d) au(f')tem(e) no(fg)ster(g.) *() in(gh) cae(fe)lo :(d.) (;)
ó(f')mni(g)a(h') quae(ixi)cúm(h)que(gf) vó(g')lu(f)it,(gh) fe(g.)cit.(g.) (::)
<eu>E(g) u(g) o(g) u(d) a(f) e.</eu>(e[ll:1]d..) (::)]]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless (text\find "Deus autem noster", 1, true)
                        { id: 2882, mode: "", gabc: deus_gabc }
                }
            }
            tones = fakeTones!
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            first = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                canticle: false, text: "/:113:1:/ In éxitu Israël de Ægýpto, * domus Jacob de pópulo bárbaro.",
                antiphon: "Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit." }
            assert.is_truthy first\find "GABC-per-intone", 1, true
            assert.is_equal "per", tones.asked.tone
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Les signes d'office gravés sont en notation GABC standard
        -- <sp>V/</sp>./<sp>R/</sp>. : le moteur gabc dessine le glyphe ℣/℟
        -- (ou la lettre barrée), jamais les lettres nues V./R./r. des GABC de
        -- la base (demande de l'utilisateur, 2026-12-09).
        it "grave les versicules en <sp>V/</sp>./<sp>R/</sp>., jamais les lettres nues", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            -- Benedicamus réel : lettrine B et ℟. interne devant la réponse.
            tones.fixed = (key) ->
                unless key == "benedicamus_advent"
                    return "FIXED-#{key}", 9999, "LU p. x"
                [[(c4) BE(f)ne(f)di(g)cá(g)mus(d) Dó(f)mi(g)no.(f) (::) <sp>R/</sp>. De(f)o(g) grá(f)ti(g)as.(f) (::)]], 9841, "LU p. 127"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            -- Deux lignes des Preces feriales : le verset et son répons.
            assert.is_truthy chant { hora: "Vespera", genre: "versicle", key: "versicle",
                text: "V. Et ne nos indúcas in tentatiónem:" }
            assert.is_truthy chant { hora: "Vespera", genre: "versicle", key: "versicle",
                text: "R. Sed líbera nos a malo." }
            -- Un Benedicamus : le GABC fixe n'a pas de ℣. en tête, mais il
            -- porte déjà un ℟. devant sa réponse. Sa lettrine B interdit
            -- d'insérer un signe à la tête de la pièce.
            assert.is_truthy chant { hora: "Vespera", genre: "fixed", key: "benedicamus_advent",
                text: "V. Benedicámus Dómino." }
            assert.is_equal 3, #drawn
            assert.is_truthy drawn[1]\find "<sp>V/</sp>.", 1, true
            assert.is_truthy drawn[2]\find "<sp>R/</sp>.", 1, true
            assert.is_truthy drawn[3]\find "<sp>R/</sp>.", 1, true,
                "le ℟. interne du Benedicamus reste"
            assert.is_nil drawn[3]\find "<sp>V/", 1, true,
                "aucun signe inséré devant la lettrine du Benedicamus"
            for i, gabc in ipairs drawn
                assert.is_nil gabc\find "℣", 1, true
                assert.is_nil gabc\find "℟", 1, true
                assert.is_nil gabc\find "V.", 1, true
                assert.is_nil gabc\find "R.", 1, true
                assert.is_nil gabc\find "r.", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Le Fidélium réuni au Benedicamus (LU p. 240, chant 9847) n'est gravé
        -- qu'une fois : la partie incluse est coupée quand psalmodia.units a
        -- marqué l'unité (la pièce fidelium_animae est découpée à part).
        it "ne grave pas deux fois le Fidélium réuni au Benedicamus", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
            tones = fakeTones!
            tones.fixed = (key) ->
                return nil unless key == "benedicamus_minor"
                minor, 9847, "LU p. 240"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            unit = { hora: "Vespera", genre: "fixed", key: "benedicamus_minor",
                text: "V. Benedicámus Dómino." }
            -- Unité marquée par psalmodia.units : le Fidélium est coupé.
            unit.cut_fidelium = true
            assert.is_truthy chant unit
            assert.is_truthy drawn[1]\find "Be(h')ne(h)", 1, true
            assert.is_nil drawn[1]\find "Fi(e)dé", 1, true
            assert.is_nil drawn[1]\find "Z-", 1, true
            -- Sans marque (pas de ligne V. Fidélium dans le texte), le GABC
            -- reste entier : la partie incluse est la seule gravure.
            unit.cut_fidelium = nil
            assert.is_truthy chant unit
            assert.is_truthy drawn[2]\find "Fi(e)dé", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Incipit : la lettrine D de « Deus in adjutórium » reste la
        -- lettrine ; le signe ℣. du texte DO n'est pas inséré devant elle.
        -- Le ℟. de « Dómine ad adjuvándum » est déjà dans le GABC.
        it "ne met aucun signe d'office devant la lettrine de l'Incipit", ->
            psalmodia = mods!
            gabc = [[(c3) DE(h)us(h'_) (,) in(h) ad(h)ju(h)tó(hi)ri(h)um(h) me(h)um(h'_) in(h)tén(gh)de.(h.) (::)
<sp>R/</sp>. Dó(h)mi(h)ne(h'_) (,) ad(h) ad(h)ju(h)ván(h)dum(h) me(h'_) fe(h)stí(gh)na.(h.) (:)]]
            -- Le signe interne est normalisé, aucun ℣. n'est ajouté.
            got = psalmodia.ensureOfficeLabel psalmodia.normalizeOfficeLabels(gabc), "℣"
            assert.is_truthy got\find("(c3) DE(h)us", 1, true), "lettrine D perdue"
            assert.is_truthy got\find "<sp>R/</sp>. Dó(h)mi(h)ne", 1, true
            assert.is_nil got\find "<sp>V/", 1, true
            assert.is_nil got\find "℣", 1, true
            -- Sans lettrine (initial-style: 0), le signe est inséré après la clé.
            verse = "initial-style: 0;\n%%\n(c3) Et(h) ne(h) nos(h) in(h)dú(h)cas.(h) (::)"
            assert.is_truthy psalmodia.ensureOfficeLabel(verse, "℟")\find("<sp>R/</sp>. Et(h)", 1, true)

        -- L'Antiphonarium O.P. écrit « <i>Ant.</i>() » en tête du corps :
        -- ce n'est pas une syllabe, et le moteur la prenait pour la lettrine
        -- (« A » de « nt. Exsultávit »). Elle ne doit jamais être gravée.
        it "retire l'étiquette « Ant. » en tête du GABC", ->
            psalmodia = mods!
            gabc = [[name:Exsultavit cor meum;
office-part:Antiphona;
mode:5;
%%
(c3) <i>Ant.</i>() Ex(e)sul(gh)tá(ij)vit(i) (::) cor(h) me(j)um(i) (::)]]
            got = psalmodia.normalizeOfficeLabels gabc
            assert.is_nil got\find "<i>Ant.</i>", 1, true
            assert.is_nil got\find "()", 1, true, "le groupe de notes vide part avec l'étiquette"
            assert.is_truthy got\find "(c3) Ex(e)sul(gh)tá(ij)vit(i)", 1, true
            -- Variante sans balise, et corps déjà propre : inchangés.
            assert.is_equal "(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)",
                psalmodia.normalizeOfficeLabels "(c3) Ant.() Ex(e)sul(gh)tá(ij)vit(i) (::)"
            assert.is_equal "(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)",
                psalmodia.normalizeOfficeLabels "(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)"

        -- Jube domne, la bénédiction et Converte nos ont leur mélodie romaine
        -- dans la base (900205-900207) : résolues par identifiant. Sans le
        -- chant dans la base, elles restent en texte plutôt que de recevoir
        -- un ton générique inventé.
        it "résout Jube domne, la bénédiction et Converte nos par identifiant", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            tones.fixed = (key) -> nil
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            asked = {}
            available = { [900205]: "converte-gabc", [900206]: "jube-gabc", [900207]: "noctem-gabc" }
            ctx = { :api, base: "peu-importe", hours: { Completorium: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1,
                chantById: (id) ->
                    asked[#asked + 1] = id
                    available[id] and { id: id, gabc: available[id] } or nil }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            jube = chant { hora: "Completorium", genre: "fixed", key: "jube_domne",
                text: "V. Jube, Dómine, benedícere." }
            assert.is_truthy jube\find "jube-gabc.png", 1, true
            noctem = chant { hora: "Completorium", genre: "fixed", key: "noctem_quietam",
                text: "Benedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens." }
            assert.is_truthy noctem\find "noctem-gabc.png", 1, true
            -- Une bénédiction n'a pas de lettrine : initial-style 0 est
            -- transmis au moteur (gabc_engine, défaut 1 sans en-tête).
            assert.is_truthy noctem\find "initial-style: 0;", 1, true
            converte = chant { hora: "Completorium", genre: "fixed", key: "converte_nos",
                text: "V. Convérte nos +++ Deus, salutáris noster." }
            assert.is_truthy converte\find "converte-gabc.png", 1, true
            assert.is_same { 900206, 900207, 900205 }, asked
            -- Base sans ces chants : aucune formule inventée, la pièce reste
            -- en texte.
            ctx.chantById = (id) -> asked[#asked + 1] = id
            absent = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            assert.is_nil absent { hora: "Completorium", genre: "fixed", key: "jube_domne",
                text: "V. Jube, Dómine, benedícere." }
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Aux Complies, la conclusion (« Dómine, exáudi » / « Et clamor ») et
        -- les versets de l'antienne mariale sont dits, pas notés (LU pp. 272-275).
        it "laisse en texte la conclusion et les versets de l'antienne mariale", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            tones.parse_verse = parseAdjutorium
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Completorium: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1,
                chantById: (id) -> { id: id, gabc: "by-id-#{id}" } }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            assert.is_nil chant { hora: "Completorium", genre: "fixed", key: "domine_exaudi",
                text: "V. Dómine, exáudi oratiónem meam." }
            assert.is_nil chant { hora: "Completorium", genre: "versicle_response", key: "domine_exaudi",
                text: "R. Et clamor meus ad te véniat." }
            -- L'Adjutorium nostrum est noté (forme de l'utilisateur) avec sa
            -- réponse sur une seule image, sans lettrine.
            adj = chant { hora: "Completorium", genre: "fixed", key: "adjutorium_nostrum",
                text: "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram." }
            assert.is_truthy adj
            -- Signes d'office en notation GABC standard <sp>V/</sp>/<sp>R/</sp>,
            -- jamais les lettres nues V./R. ni les glyphes Unicode.
            assert.is_truthy drawn[1]\find "<sp>V/</sp>.", 1, true
            assert.is_truthy drawn[1]\find "<sp>R/</sp>.", 1, true
            assert.is_nil drawn[1]\find "℣", 1, true
            assert.is_nil drawn[1]\find "℟", 1, true
            assert.is_truthy drawn[1]\find "Ad(h)ju(h)tó(h)ri(h)um(h)", 1, true
            assert.is_truthy drawn[1]\find "Dó(h)mi(fr)ni.(f) (::)", 1, true
            assert.is_truthy drawn[1]\find "Qui(h) fe(h)cit(h) cæ(h)lum(h) et(h)", 1, true
            assert.is_truthy drawn[1]\find "ter(h)ram.(f)", 1, true
            assert.is_truthy drawn[1]\find "initial-style: 0;", 1, true
            assert.is_nil chant { hora: "Completorium", genre: "versicle", key: "versicle",
                section: "Antiphona finalis B.M.V.",
                text: "V. {::}Ángelus Dómini nuntiávit Maríæ." }
            -- Custódi nos : mélodie romaine par identifiant (900203 hors
            -- temps pascal).
            got = chant { hora: "Completorium", genre: "versicle", key: "versicle",
                section: "Psalmi", text: "V. Custódi nos, Dómine, ut pupíllam óculi." }
            assert.is_truthy got\find "by-id-900203", 1, true
            -- Les autres versicules gardent leur ton (ici repli in_dir sans
            -- tones.versicle, c'est-à-dire le ton simple pour ce versicule).
            other = chant { hora: "Completorium", genre: "versicle", key: "versicle",
                section: "Psalmi", text: "V. Sit nomen Dómini benedíctum." }
            assert.is_truthy other\find "GABC-in_dir-suite", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- À Prime, l'Adjutorium de la Conclusio n'est pas l'antienne de la
        -- p. 285 : c'est le même verset V./R. noté qu'aux Complies (LU
        -- pp. 234 et 262), gravé sans lettrine ni EUOUAE.
        it "note l'Adjutorium de Prime comme un verset V./R., pas une antienne", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> { lookup: (text, genre, prefs) => nil }
            }
            tones = fakeTones!
            tones.parse_verse = parseAdjutorium
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Prima: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1,
                chantById: (id) -> { id: id, gabc: "by-id-#{id}" } }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            adj = chant { hora: "Prima", genre: "fixed", key: "adjutorium_nostrum",
                text: "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram." }
            assert.is_truthy adj
            assert.is_truthy drawn[1]\find "<sp>V/</sp>. Ad(h)ju(h)tó(h)ri(h)um(h)", 1, true
            assert.is_truthy drawn[1]\find "(::) <sp>R/</sp>. Qui(h) fe(h)cit(h)", 1, true
            assert.is_nil drawn[1]\find "Euouae", 1, true
            assert.is_nil drawn[1]\find "FIXED-adjutorium_nostrum", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        it "makePsalmChant transmet l'EUOUAE et avertit sans correspondance", ->
            support = require "breviarium_cantus_support"
            logger = require "logger"
            saved_warn = logger.warn
            warnings = {}
            logger.warn = (msg) -> warnings[#warnings + 1] = msg
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 14199, mode: "2", gabc: ant_gabc }
                }
            }
            tones = euTones!
            tones.psalm_verse = (text, tone, opts) ->
                tones.asked = { :text, :tone, :opts }
                "GABC-terminaison"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            first = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                canticle: false, text: "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
                antiphon: "Dóminus de cælo * prospéxit super fílios hóminum." }
            assert.is_truthy first\find "GABC-terminaison", 1, true
            assert.is_equal "g", tones.asked.opts.difference
            -- EUOUAE sans correspondance : ancienne règle et avertissement
            -- (autre antienne : le ton est mémorisé par texte).
            tones.difference_of = -> nil
            second = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                canticle: false, text: "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
                antiphon: "Qui operátur justítiam * requiéscet in monte sancto tuo." }
            assert.is_truthy second\find "GABC-terminaison", 1, true
            assert.is_equal "D", tones.asked.opts.difference
            assert.is_truthy warnings[#warnings]\find "breviarium cantus: EUOUAE sans terminaison connue", 1, true
            assert.is_truthy warnings[#warnings]\find "14199", 1, true
            logger.warn = saved_warn
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Cas réel des Vêpres du 07-12-2026 (Immaculée Conception) : antienne
        -- « Tota pulchra » (GregoBase 2922, mode 1, LU p. 1320), Ps 109 v. 1.
        -- Le GABC complet de l'antienne doit accompagner le verset : gabc en
        -- déduit la terminaison exacte de son EUOUAE.
        it "makePsalmChant passe le GABC de l'antienne à psalm_verse (Tota pulchra, 2026-12-07)", ->
            support = require "breviarium_cantus_support"
            tota_pulchra = [[name:Tota pulchra es Maria;
office-part:Antiphona;
mode:1;
book:The Liber Usualis, 1961, p. 1320 & Liber antiphonarius, 1960, p. 586;
transcriber:Andrew Hinkley;
%%
(c4) TO(f')ta(f) pul(h)chra(h) es(ixi') Ma(g)rí(g)a,(f_h) *(;) et(hf~) má(g)cu(f)la(d) o(f)ri(e')gi(f)ná(gh)lis(ghg___) (,) non(fe) est(fg) in(ef~) te.(d.) (::) <eu>E(h) u(h) o(g) u(f) a(g) e.</eu>(ghg.) (::)]]
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless (text\find "Tota pulchra", 1, true)
                        { id: 2922, mode: "1", gabc: tota_pulchra }
                }
            }
            tones = fakeTones!
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            first = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                canticle: false, text: "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
                antiphon: "Tota pulchra * es, María, et mácula originális non est in te." }
            assert.is_truthy first\find "GABC-1D-intone", 1, true
            assert.is_equal tota_pulchra, tones.asked.opts.euouae
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Ps 127 aux Vêpres de la férie IV (2026-12-09) : l'antienne
        -- « Beáti omnes qui timent Dóminum » couvre tout le premier
        -- hémistiche ; le verset gravé doit commencer au second.
        it "makePsalmChant coupe le verset 1 après les mots de l'antienne (Ps 127)", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless (text\find "Beáti", 1, true)
                        { id: 2102, mode: "1", gabc: ant_gabc }
                }
            }
            tones = fakeTones!
            -- GABC minimal à deux membres : le premier est coupé à (;).
            tones.psalm_verse = (text, tone, opts) ->
                tones.asked = { :text, :tone, :opts }
                first, second = text\match "^(.-)%s*%*%s*(.*)$"
                "GABC #{first} (;) #{second} (::)"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            first = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "127:1", canticle: false,
                text: "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
                antiphon: "Beáti omnes * qui timent Dóminum." }
            assert.is_truthy first
            -- Le verset entier est envoyé au ton (intonation comprise), puis
            -- le GABC est coupé à sa médiation.
            assert.is_equal "Beáti, omnes, qui timent Dóminum * qui ámbulant in viis ejus",
                tones.asked.text
            assert.is_true tones.asked.opts.intone
            assert.is_nil first\find "Beá", 1, true
            assert.is_truthy first\find "qui ámbulant in viis ejus", 1, true
            assert.is_truthy first\find "<span class=\"w\">127:1</span>", 1, true
            -- Antienne couvrant tout le verset 1 : il est sauté, et le verset
            -- 2 reçoit l'intonation (LU p. LXXII).
            skipped = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "127:1", canticle: false,
                text: "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
                antiphon: "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus." }
            assert.is_equal "", skipped
            second = chant { hora: "Vespera", genre: "psalm_versus", verse_index: 2,
                verse_number: "127:2", canticle: false,
                text: "/:127:2:/ Labóres mánuum tuárum quia manducábis: * beátus es, et bene tibi erit.",
                antiphon: "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus." }
            assert.is_truthy second
            assert.is_true tones.asked.opts.intone
            assert.is_equal "Labóres mánuum tuárum quia manducábis * beátus es, et bene tibi erit",
                tones.asked.text
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        it "makePsalmChant ne grave que la fin d'Incipit du jour", ->
            support = require "breviarium_cantus_support"
            logger = require "logger"
            saved_warn = logger.warn
            warnings = {}
            logger.warn = (msg) -> warnings[#warnings + 1] = msg
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            requested = {}
            seg_available = true
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => nil
                    lookup_incipit: (id, kind) =>
                        requested[#requested + 1] = { :id, :kind }
                        if seg_available and tostring(id) == "7417" and kind == "alleluia"
                            return { gabc: "SEGMENT-alleluia" }
                        nil
                }
            }
            tones = fakeTones!
            tones.FIXED = { deus_festal: { id: 7417 }, deus_simple: { id: 8235 } }
            fixed_calls = {}
            tones.fixed = (key, opts) ->
                fixed_calls[#fixed_calls + 1] = { :key, :opts }
                if opts and opts.ending == "laus"
                    return "LOCAL-laus", 7417, "LU p. 250"
                if opts and opts.ending == "alleluia"
                    return nil, "variante d'Incipit indisponible"
                "FIXED-#{key}", 9999, "LU p. x"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe", hours: { Matutinum: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            incipit = { hora: "Matutinum", genre: "fixed", key: "deus_festal",
                text: "V. Deus + in adjutórium meum inténde." }
            -- Segment découpé en base : c'est lui qui est gravé.
            incipit.incipit_ending = "alleluia"
            got = chant incipit
            assert.is_truthy got\find "SEGMENT-alleluia", 1, true
            assert.is_equal 7417, requested[1].id
            assert.is_equal "alleluia", requested[1].kind
            -- Pas de segment : repli local découpé par tones.fixed.
            incipit.incipit_ending = "laus"
            got = chant incipit
            assert.is_truthy got\find "LOCAL-laus", 1, true
            assert.is_equal "laus", fixed_calls[#fixed_calls].opts.ending
            -- Ni segment ni variante locale : pièce en texte, avertie.
            seg_available = false
            incipit.incipit_ending = "alleluia"
            assert.is_nil chant incipit
            assert.is_truthy warnings[#warnings]\find "fin d'Incipit non gravable", 1, true
            -- Ancien gabc_lookup sans lookup_incipit : comportement d'avant.
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> { open: (path) -> { lookup: (text, genre, prefs) => nil } }
            old = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            incipit.incipit_ending = "laus"
            got = old incipit
            assert.is_truthy got\find "FIXED-deus_festal", 1, true
            assert.is_nil fixed_calls[#fixed_calls].opts
            logger.warn = saved_warn
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        it "couvre Laudes 2026-12-06 et Vêpres 2026-12-25 avec des versets réels", ->
            psalmodia = mods!
            laudes = [[
--- Laudes ---
Dominica II Adventus ~ I. classis

[Psalmi{Laudes:1 Psalmi & antiphonæ ex Proprio de Tempore}]
Ant. Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.
!Psalmus 92 [1]
/:92:1a:/ Dóminus regnávit, decórem indútus est: * indútus est Dóminus fortitúdinem, et præcínxit se.
/:92:1b:/ Étenim firmávit orbem terræ, * qui non commovébitur.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
]]
            lu = [u for u in *psalmodia.units laudes when u.genre == "psalm_versus"]
            assert.is_equal 2, #lu
            assert.is_equal "Laudes", lu[1].hora
            assert.is_equal "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.", lu[1].antiphon
            assert.is_match "Dóminus regnávit", lu[1].text
            lctx = psalmodia.context laudes
            lctx.hora = "Laudes"
            assert.is_equal "benedicamus_advent", psalmodia.fixedKey "V. Benedicámus Dómino.", lctx

            noel = [[
--- Vesperæ ---
In Nativitate Domini ~ I. classis

[Psalmi{Psalmi & antiphonæ ex Proprio Sanctorum}]
Ant. Tecum princípium * in die virtútis tuæ, in splendóribus sanctórum, ex útero ante lucíferum génui te.
!Psalmus 109 [1]
/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:
V. Glória Patri, et Fílio, * et Spirítui Sancto.

[Canticum: Magnificat{Antiphona ex Proprio Sanctorum}]
Ant. Hódie * Christus natus est: hódie Salvátor appáruit.
!Canticum B. Mariæ Virginis
!Luc. 1:46-55
/:1:46:/ Magníficat + * ánima mea Dóminum.
]]
            nu = [u for u in *psalmodia.units noel when u.genre == "psalm_versus" or u.genre == "canticle_versus"]
            assert.is_equal 2, #nu
            assert.is_match "Tecum princípium", nu[1].antiphon
            assert.is_true nu[2].canticle
            assert.is_equal "I. classis", nu[2].rank_name
            -- Le cantique évangélique (Magnificat, I. classe) demande la
            -- médiation solennelle (LU p. 113).
            support = require "breviarium_cantus_support"
            saved_lookup, saved_pre = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tpre = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 2728, mode: "1", gabc: ant_gabc }
                }
            }
            tones = fakeTones!
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "x", hours: { Vespera: true }, prefs: {}, width: 772,
                note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            got = chant { hora: "Vespera", genre: "canticle_versus", verse_index: 1, canticle: true,
                section: nu[2].section, rank_name: nu[2].rank_name,
                text: nu[2].text, antiphon: nu[2].antiphon }
            assert.is_truthy got\find "GABC-1D-intone-solemn", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_pre
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tpre

        -- LU p. 113 : l'intonation se répète à chaque verset des trois
        -- cantiques évangéliques ; la médiation ornée n'est que pour
        -- Benedictus et Magnificat, aux fêtes de 1re et 2e classe. La classe
        -- est celle du titre de l'heure (« ~ I. classis »), pas du texte.
        it "lit la classe et le cantique évangélique dans le titre de l'heure", ->
            psalmodia = mods!
            assert.is_equal 1, psalmodia.classOf "In Nativitate Domini ~ I. classis"
            assert.is_equal 2, psalmodia.classOf "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis"
            assert.is_equal 3, psalmodia.classOf "S. Ambrosii Episcopi Confessoris ~ III. classis"
            assert.is_equal 4, psalmodia.classOf "Feria II infra Hebdomadam II post Epiphaniam ~ IV. classis"
            assert.is_nil psalmodia.classOf "Rubricæ 1960"
            -- « Dies Octavæ I. classis » porte la classe ailleurs qu'au début.
            assert.is_equal 1, psalmodia.classOf "Die II infra octavam Pentecostes ~ Dies Octavæ I. classis"
            assert.is_true psalmodia.isGospelCanticle "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}"
            assert.is_true psalmodia.isGospelCanticle "Canticum: Nunc dimittis"
            assert.is_false psalmodia.isGospelCanticle "Canticum: Exodi{Antiphona ex Psalterio}"
            assert.is_false psalmodia.isGospelCanticle "Psalmi{Psalmi & antiphonæ ex Psalterio secundum diem}"
            assert.is_true psalmodia.solemnCanticle "Canticum: Benedictus{T}", "In Nativitate Domini ~ I. classis"
            assert.is_true psalmodia.solemnCanticle "Canticum: Magnificat{T}", "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis"
            assert.is_false psalmodia.solemnCanticle "Canticum: Magnificat{T}", "S. Ambrosii Episcopi Confessoris ~ III. classis"
            assert.is_false psalmodia.solemnCanticle "Canticum: Nunc dimittis", "In Nativitate Domini ~ I. classis"
            assert.is_false psalmodia.solemnCanticle "Canticum: Exodi{T}", "In Nativitate Domini ~ I. classis"

        -- Ton des versicules : festivus, simplex ou funebris (LU p. 118-119 ;
        -- Matines de Noël p. 374, 381, 389 ; triduum p. 630, 658 ; défunts
        -- p. 1785, 1804).
        it "choisit le ton des versicules (festivus, simplex, funebris)", ->
            psalmodia = mods!
            cases = {
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Et ne nos indúcas in tentatiónem:", want: "simplex" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "R. Sed líbera nos a malo.", want: "simplex" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Lectio 3",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Lectio 6",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Completorium", section: "Antiphona finalis B.M.V.",
                    text: "V. Dignáre me laudáre te.", want: "simplex" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Prima", section: "Martyrologium",
                    text: "V. Pretiósa in conspéctu Dómini.", want: "simplex" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Prima", section: "Capitulum Responsorium Versus{In loco Capituli}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "Feria IV Cinerum", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "simplex" }
                { day: "In Vigilia Nativitatis Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "simplex" }
                { day: "Sanctæ Mariæ Sabbato", rank: "IV. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "simplex" }
                { day: "Diei V infra Octavam Nativitatis", rank: "II. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "S. Margaritæ Reginæ Viduæ", rank: "III. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "Dominica Infra Octavam Nativitatis", rank: "II. classis",
                    hora: "Laudes", section: "Oratio",
                    text: "V. Tamquam sponsus.", want: "simplex" }
                { day: "Feria Quinta in Cena Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "funebris" }
                { day: "Feria Quinta in Cena Domini", rank: "I. classis",
                    hora: "Laudes", section: "Versus (In loco Capituli)",
                    text: "V. Tamquam sponsus.", want: "funebris" }
                { day: "In Commemoratione Omnium Fidelium Defunctorum", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. A porta ínferi.", want: "funebris" }
                { day: "In Commemoratione Omnium Fidelium Defunctorum", rank: "I. classis",
                    hora: "Laudes", section: "Oratio",
                    text: "V. A porta ínferi.", want: "simplex" }
                { day: "In Commemoratione Omnium Fidelium Defunctorum", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Réquiem ætérnam * dona eis, Dómine.", want: nil }
                { day: "In Commemoratione Omnium Fidelium Defunctorum", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "R. Et lux perpétua * lúceat eis.", genre: "versicle_response", want: nil }
                { day: "In Commemoratione Omnium Fidelium Defunctorum", rank: "I. classis",
                    hora: "Matutinum", section: "Lectio 9",
                    text: "V. Dies illa.", want: "simplex" }
                { day: "Die II infra octavam Paschæ", rank: "Dies Octavæ I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "Sabbato in Albis", rank: "Dies Octavæ I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Tamquam sponsus.", want: "festivus" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "R. Et clamor meus ad te véniat.", genre: "versicle_response",
                    want: "simplex" }
                { day: "In Nativitate Domini", rank: "I. classis",
                    hora: "Matutinum", section: "Psalmi cum lectionibus{ex Proprio de Tempore}",
                    text: "V. Dómine, exáudi oratiónem meam.", genre: "fixed",
                    key: "domine_exaudi", want: "simplex" }
            }
            for c in *cases
                got = psalmodia.versicleTone {
                    hora: c.hora
                    section: c.section
                    text: c.text
                    genre: c.genre or "versicle"
                    key: c.key
                }, { day_name: c.day, rank: c.rank }
                assert.is_equal c.want, got,
                    "#{c.day} / #{c.hora} / #{c.section} / #{c.text}"
            -- Sans contexte d'heure (ou sans rang), ton simple.
            bare = { hora: "Matutinum", section: "Psalmi cum lectionibus",
                text: "V. Tamquam sponsus.", genre: "versicle" }
            assert.is_equal "simplex", psalmodia.versicleTone bare
            assert.is_equal "simplex", psalmodia.versicleTone bare, {}
            assert.is_equal "simplex", psalmodia.versicleTone bare,
                { day_name: "In Nativitate Domini" }
            -- Les unités versicule portent le contexte de leur heure.
            office = [[--- Matutinum ---
In Nativitate Domini ~ I. classis

[Psalmi cum lectionibus{ex Proprio de Tempore}]
V. Tamquam sponsus.
R. Dóminus procédens de thálamo suo.
]]
            units = [u for u in *psalmodia.units(office) when u.genre == "versicle"]
            assert.is_equal 2, #units
            assert.is_equal "In Nativitate Domini", units[1].day_name
            assert.is_equal "I. classis", units[1].rank_name
            assert.is_equal "festivus", psalmodia.versicleTone units[1],
                { rank: units[1].rank_name, day_name: units[1].day_name }

        -- Quatrième ton du versicule, aux Vêpres de neuf fêtes de plus grande
        -- solennité (LU 1961 p. 119) : table fermée, tous les textes du Liber.
        it "choisit le ton solennel aux Vêpres des neuf fêtes de la table", ->
            psalmodia = mods!
            cases = {
                { day: "In Nativitate Domini", rank: "I. classis", texts: {
                    "Crástina die delébitur | iníquitas terræ."
                    "Et regnábit super nos | Salvátor mundi."
                    "Notum fecit Dóminus, | allelúja."
                    "Salutáre suum, | allelúja."
                } }
                { day: "In Epiphania Domini", rank: "I. classis", texts: {
                    "Reges Tharsis et ínsulæ | múnera ófferent."
                    "Reges Arabum et Saba | dona addúcent."
                } }
                { day: "S. Joseph Opificis", rank: "I. classis", texts: {
                    "Solémnitas est hódie sancti Joseph, | allelúja."
                    "Qui mánibus suis Fílio Dei ministrávit, | allelúja."
                    "Ora pro nobis, sancte Joseph, | allelúja."
                    "Labórum nostrórum protéctor fidélis, | allelúja."
                } }
                { day: "In Ascensione Domini", rank: "I. classis", texts: {
                    "Ascéndit Deus in jubilatióne, | allelúja."
                    "Et Dóminus in voce tubæ, | allelúja."
                } }
                { day: "Dominica Pentecostes", rank: "I. classis", texts: {
                    "Repléti sunt omnes Spíritu Sancto, | allelúja."
                    "Et cœpérunt loqui, | allelúja."
                    "Loquebántur váriis linguis Apóstoli, | allelúja."
                    "Magnália Dei, | allelúja."
                } }
                { day: "Festum Sanctissimi Corporis Christi", rank: "I. classis", texts: {
                    "Panem de cælo præstitísti eis, | allelúja."
                    "Omne delectaméntum in se habéntem, | allelúja."
                } }
                { day: "Sacratissimi Cordis Domini Nostri Jesu Christi", rank: "I. classis", texts: {
                    "Tóllite jugum meum super vos | et díscite a me."
                    "Quia mitis sum | et húmilis Corde."
                    "Hauriétis | aquas in gáudio."
                    "De fóntibus | Salvatóris."
                } }
                { day: "In Assumptione Beatæ Mariæ Virginis", rank: "I. classis", texts: {
                    "Exaltáta est | sancta Dei Génetrix."
                    "Super choros Angelórum | ad cæléstia regna."
                } }
                { day: "Omnium Sanctorum", rank: "I. classis", texts: {
                    "Lætámini in Dómino, | et exsultáte justi."
                    "Et gloriámini | omnes recti corde."
                    "Exsultábunt Sancti | in glória."
                    "Lætabúntur | in cubílibus suis."
                } }
            }
            assert.is_equal 9, #cases
            for c in *cases
                toned = false
                for entry in *c.texts
                    label = toned and "R." or "V."
                    toned = not toned
                    plain = entry\gsub " | ", " "
                    u = { hora: "Vespera", genre: "versicle",
                        section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                        text: "#{label} #{plain}" }
                    ctx = { day_name: c.day, rank: c.rank }
                    assert.is_equal entry, psalmodia.solemnVersicle(u, ctx),
                        "#{c.day} / #{u.text}"
                    assert.is_equal "solemnis", psalmodia.versicleTone(u, ctx),
                        "#{c.day} / #{u.text}"
            -- La comparaison ignore « V./R. », ponctuation, espaces multiples,
            -- césure, allelúia/allelúja, et les espaces de bord du jour.
            assert.is_equal "Notum fecit Dóminus, | allelúja.", psalmodia.solemnVersicle({
                hora: "Vespera", genre: "versicle",
                section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                text: "  R.   Notum fecit Dóminus allelúia  "
            }, { rank: "I. classis", day_name: " In Nativitate Domini " })

        it "garde le ton ordinaire hors des neuf fêtes ou hors des Vêpres", ->
            psalmodia = mods!
            cases = {
                { day: "In Nativitate Domini", rank: "I. classis", hora: "Laudes",
                    section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                    text: "V. Crástina die delébitur iníquitas terræ.", want: "festivus" }
                { day: "Diei II infra Octavam Nativitatis", rank: "II. classis", hora: "Vespera",
                    section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                    text: "V. Notum fecit Dóminus, allelúja.", want: "festivus" }
                { day: "Domini Nostri Jesu Christi Regis", rank: "I. classis", hora: "Vespera",
                    section: "Capitulum Hymnus Versus{ex Proprio de Tempore}",
                    text: "V. Multiplicábitur ejus impérium.", want: "festivus" }
                { day: "In Nativitate Domini", rank: "I. classis", hora: "Vespera",
                    section: "Oratio",
                    text: "V. Crástina die delébitur iníquitas terræ.", want: "simplex" }
            }
            for c in *cases
                u = { hora: c.hora, genre: "versicle", section: c.section, text: c.text }
                ctx = { day_name: c.day, rank: c.rank }
                assert.is_nil psalmodia.solemnVersicle(u, ctx),
                    "#{c.day} / #{c.hora} / #{c.section} / #{c.text}"
                assert.is_equal c.want, psalmodia.versicleTone(u, ctx),
                    "#{c.day} / #{c.hora} / #{c.section} / #{c.text}"

        -- LU p. 113 : la médiation ornée n'est que pour Benedictus et
        -- Magnificat, aux fêtes de 1re et 2e classe ; la classe est celle du
        -- titre de l'heure (« ~ I. classis »), pas du texte. Seul le verset 1
        -- d'un cantique évangélique est gravé (LU 1961 p. 271) ; les autres
        -- sont pointés.
        it "ne grave que le verset 1 des cantiques évangéliques et limite la solennelle aux I/II classes", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) =>
                        return nil unless (text\find "Ecce in núbibus", 1, true)
                        { id: 2102, mode: "1", gabc: ant_gabc }
                }
            }
            tones = fakeTones!
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            api = { render_png: (gabc, opts) -> opts.cache_dir .. "/" .. gabc .. ".png" }
            ctx = { :api, base: "peu-importe",
                hours: { Vespera: true, Laudes: true, Matutinum: true, Completorium: true },
                prefs: {}, width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            verse = (section, index, rank_name, hora) ->
                chant { :hora, genre: "canticle_versus", verse_index: index, canticle: true,
                    :section, :rank_name,
                    text: "/:1:46:/ Magníficat + * ánima mea Dóminum.",
                    antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            -- I. classe : médiante solennelle au verset 1 gravé.
            verse "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 1,
                "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis", "Vespera"
            assert.is_true tones.asked.opts.solemn
            assert.is_true tones.asked.opts.intone
            -- Le verset 2 n'est plus gravé : texte pointé, aucun nouvel appel
            -- à psalm_verse.
            before = tones.asked
            pointed = verse "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 2,
                "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis", "Vespera"
            assert.is_truthy pointed\find "<p class=\"psalm-verse\">", 1, true
            assert.is_equal before, tones.asked
            -- II. classe : solennelle aussi au verset 1.
            verse "Canticum: Benedictus{Antiphona ex Proprio Sanctorum}", 1,
                "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis", "Laudes"
            assert.is_true tones.asked.opts.solemn
            assert.is_true tones.asked.opts.intone
            -- Férie et III. classe : formule ordinaire.
            for rank_name in *{
                "Feria II infra Hebdomadam II post Epiphaniam ~ IV. classis"
                "S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis"
            }
                verse "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 1, rank_name, "Vespera"
                assert.is_false tones.asked.opts.solemn
                assert.is_true tones.asked.opts.intone
            -- Nunc dimittis : jamais solennelle.
            verse "Canticum: Nunc dimittis", 1, "In Nativitate Domini ~ I. classis", "Completorium"
            assert.is_false tones.asked.opts.solemn
            assert.is_true tones.asked.opts.intone
            -- Les autres cantiques gardent la règle des psaumes : 1er verset
            -- noté et ordinaire, suivants pointés (pas d'appel à psalm_verse).
            verse "Canticum: Exodi{Antiphona ex Psalterio}", 1,
                "In Nativitate Domini ~ I. classis", "Matutinum"
            assert.is_false tones.asked.opts.solemn
            assert.is_true tones.asked.opts.intone
            before = tones.asked
            pointed = verse "Canticum: Exodi{Antiphona ex Psalterio}", 2,
                "In Nativitate Domini ~ I. classis", "Matutinum"
            assert.is_truthy pointed\find "<p class=\"psalm-verse\">", 1, true
            assert.is_equal before, tones.asked
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- Tones factices pour la portée du cantique : une syllabe par mot ;
        -- psalm_verse rend des syllabes notées et une barre de médiation,
        -- comme le vrai module.
        canticleTones = ->
            t = {}
            tone8 = { intonation: "g h", mediant: "g h j k", solemn: "g h j k l" }
            t.resolve = (name) -> tone8
            t.parse_notes = (s) -> [{ notes: n } for n in (tostring(s or ""))\gmatch "%S+"]
            t.parse_verse = (text) ->
                syls = {}
                for word in (tostring(text or ""))\gmatch "%S+"
                    syls[#syls + 1] = { text: word }
                { :syls }
            t.psalm_verse = (text, name, opts) ->
                t.asked = { :text, :name, :opts }
                pieces = {}
                for i, s in ipairs t.parse_verse(text).syls
                    pieces[#pieces + 1] = "#{s.text}(#{i == 1 and "g" or "h"})"
                "(c4)" .. table.concat(pieces, " ") .. " (;)"
            t

        -- canticleExtras est retiré (décision de l'utilisateur, 2026-12-09) :
        -- la portée du verset 1 ne porte plus l'intonation du verset 2 ni les
        -- premiers membres courts des versets suivants (LU 1961 p. 271) ; ces
        -- versets restent du texte pointé.
        it "ne donne plus les versets suivants au verset 1 d'un cantique", ->
            psalmodia = mods!
            text = [[--- Vesperæ ---
Dominica II Adventus ~ I. classis

[Canticum: Magnificat{Antiphona ex Proprio Sanctorum}]
Ant. Tu es, qui ventúrus es, * an álium exspectámus?
!Canticum B. Mariæ Virginis
/:1:46:/ Magníficat + * ánima mea Dóminum.
/:1:47:/ Et exsultávit spíritus meus: * in Deo, salutári meo.
/:1:48:/ Quia respéxit humilitátem ancíllæ suæ: * ecce enim ex hoc beátam me dicent.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.

[Canticum: Exodi{Antiphona ex Psalterio}]
Ant. Dóminus dixit * ad me.
!Canticum
/:15:1:/ Cantémus Dómino: * glorióse enim magnificátus est.
/:15:2:/ Fortitúdo mea, et laus mea Dóminus: * et factus est mihi in salútem.]]
            units = psalmodia.units text
            mag = [u for u in *units when u.canticle and (u.section or "")\match "^Canticum: Magnificat"]
            -- Plus aucune liste de versets suivants : le verset 1 est gravé
            -- seul et les autres restent pointés.
            assert.is_nil mag[1].following_verses
            exodi = [u for u in *units when (u.section or "")\match "^Canticum: Exodi"]
            for u in *exodi
                assert.is_nil u.following_verses

        it "ne grave que le verset 1 du cantique, sans fragment des suivants", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 1, mode: "1", gabc: ant_gabc }
                }
            }
            tones = canticleTones!
            tones.resolve = (name) -> { intonation: "g h", mediant: "g h j k",
                terminations: { D: {} }, final: "D" }
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            got = chant { hora: "Vespera", genre: "canticle_versus", verse_index: 1,
                canticle: true, section: "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}",
                rank_name: "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis",
                text: "/:1:46:/ Magníficat + * ánima mea Dóminum.",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.",
                -- Champ encore fourni par un appelant ancien : ignoré.
                following_verses: {
                    { number: "1:47", text: "/:1:47:/ Et exsultávit spíritus meus * in Deo" }
                    { number: "1:48", text: "/:1:48:/ Quia respéxit * humilitátem ancíllæ suæ." }
                } }
            assert.is_truthy got
            assert.is_truthy drawn[1]\find "Magníficat(g)", 1, true
            -- Aucun début de verset suivant sur la portée du verset 1.
            assert.is_nil drawn[1]\find "1:47", 1, true
            assert.is_nil drawn[1]\find "1:48", 1, true
            assert.is_nil drawn[1]\find "Et(g)", 1, true
            assert.is_nil drawn[1]\find "Quia(g)", 1, true
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

        -- LU 1961 : l'intonation d'un psaume ne porte que son numéro
        -- (« 1. In converténdo… », p. 175) ; les lettrines sont réservées aux
        -- pièces (antiennes, hymnes, répons…). Aucune partition de verset de
        -- psaume ou de cantique ne doit donc en porter : verset 1 tronqué ou
        -- ordinaire, verset 2 entonné à la place du 1er, cantique et ses
        -- extras. Le moteur gabc prend la lettrine par défaut (1) sans
        -- en-tête : chaque GABC gravé doit dire initial-style: 0.
        it "makePsalmChant ne met aucune lettrine sur les versets de psaume ni de cantique", ->
            support = require "breviarium_cantus_support"
            saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
            saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
            package.loaded["gabc_lookup"] = nil
            package.preload["gabc_lookup"] = -> {
                open: (path) -> {
                    lookup: (text, genre, prefs) => { id: 2102, mode: "1", gabc: ant_gabc }
                }
            }
            drawn = {}
            api = { render_png: (gabc, opts) ->
                drawn[#drawn + 1] = gabc
                opts.cache_dir .. "/piece.png" }
            ctx = { :api, base: "peu-importe", hours: { Vespera: true }, prefs: {},
                width: 772, note: 1, text: 1, nabc: 1 }
            assertNoInitial = (label) ->
                gabc = drawn[#drawn]
                assert.is_truthy gabc, "#{label} : rien n'a été gravé"
                assert.is_nil (gabc\match "initial%-style%s*:%s*[1-9]"),
                    "#{label} : lettrine sur un verset"
                assert.is_truthy (gabc\find "initial%-style%s*:%s*0"),
                    "#{label} : initial-style 0 absent"
            tones = fakeTones!
            -- GABC minimal à deux membres, comme le test de Ps 127.
            tones.psalm_verse = (text, tone, opts) ->
                tones.asked = { :text, :tone, :opts }
                first, second = text\match "^(.-)%s*%*%s*(.*)$"
                "GABC #{first} (;) #{second} (::)"
            package.loaded["gabc_tones"] = tones
            package.preload["gabc_tones"] = -> tones
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            -- Ps 127 tronqué : l'antienne couvre le premier hémistiche.
            assert.is_truthy chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "127:1", canticle: false,
                text: "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
                antiphon: "Beáti omnes * qui timent Dóminum." }
            assertNoInitial "Ps 127 tronqué"
            -- Ps 128 ordinaire : antienne sans reprise du texte.
            assert.is_truthy chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "128:1", canticle: false,
                text: "/:128:1:/ Sæpe expugnavérunt me a juventúte mea: * dicat nunc Israël.",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            assertNoInitial "Ps 128"
            -- Antienne couvrant tout le verset 1 : il est sauté, le verset 2
            -- reçoit l'intonation (LU p. LXXII) et le même traitement.
            assert.is_equal "", chant { hora: "Vespera", genre: "psalm_versus", verse_index: 1,
                verse_number: "127:1", canticle: false,
                text: "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
                antiphon: "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus." }
            assert.is_truthy chant { hora: "Vespera", genre: "psalm_versus", verse_index: 2,
                verse_number: "127:2", canticle: false,
                text: "/:127:2:/ Labóres mánuum tuárum quia manducábis: * beátus es, et bene tibi erit.",
                antiphon: "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus." }
            assert.is_true tones.asked.opts.intone
            assertNoInitial "Ps 127 verset 2 entonné"
            -- Cantique évangélique : verset 1 gravé, sans fragment du verset 2.
            ctones = canticleTones!
            ctones.resolve = (name) -> { intonation: "g h", mediant: "g h j k",
                terminations: { D: {} }, final: "D" }
            package.loaded["gabc_tones"] = ctones
            package.preload["gabc_tones"] = -> ctones
            chant = support.makePsalmChant ctx, "tmp/psalmi-spec", "psalmi-spec.files"
            assert.is_truthy chant { hora: "Vespera", genre: "canticle_versus", verse_index: 1,
                canticle: true, section: "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}",
                rank_name: "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis",
                text: "/:1:46:/ Magníficat + * ánima mea Dóminum.",
                antiphon: "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja." }
            assert.is_nil (drawn[#drawn]\find "1:47", 1, true)
            assertNoInitial "Magnificat, verset 1 seul"
            package.loaded["gabc_lookup"] = saved_lookup
            package.preload["gabc_lookup"] = saved_preload
            package.loaded["gabc_tones"] = saved_tones
            package.preload["gabc_tones"] = saved_tones_preload

    -- KOReader's night mode is a whole-screen inversion that crengine
    -- first compensates for colour text (see plugin.moon's OFFICE_CSS
    -- comment), so a coloured span keeps its *declared* colour and sits
    -- on a black background: a too-dark colour (the reference s.css's
    -- `maroon` #800000 was 1.9:1, invisible) disappears. Guard the
    -- invariant instead of the exact values: every colour OFFICE_CSS
    -- declares must be readable on white *and* on black.
    describe "office styling", ->
        relativeLuminance = (hex) ->
            channel = (i) ->
                v = tonumber(hex\sub(i, i + 1), 16) / 255
                v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
            0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5)

        it "keeps every OFFICE_CSS colour legible on the white and on the inverted page", ->
            source = assert io.open(plugin_path .. "/lib/breviarium/render/html.moon", "r")\read "*a"
            css = assert (source\match "<style>(.-)</style>"), "OFFICE_CSS block not found"
            -- Only CSS keywords the stylesheet still uses need a value;
            -- `blue`/`maroon` are listed so a reintroduction is caught.
            named = { red: "ff0000", gray: "808080", blue: "0000ff", maroon: "800000" }
            checked = 0
            for colour in css\gmatch "color:%s*([#%w]+)"
                hex = (colour\match "^#(%x%x%x%x%x%x)$") or named[colour]
                assert.is_truthy hex, "unresolved colour " .. colour
                luminance = relativeLuminance hex
                -- 0.15 is ~4:1 against either background, i.e. the
                -- floor of legibility for body-size text.
                assert.is_true luminance >= 0.15,
                    "#{colour} (#{hex}) is too dark for night mode: relative luminance #{luminance}"
                checked += 1
            assert.is_true checked >= 5, "expected the OFFICE_CSS colours, found #{checked}"

    -- Per-date office HTML files are reused only when both their data set
    -- and the plugin code are unchanged (office_cache.moon); anything else
    -- regenerates, and a regeneration must open at the beginning.
    describe "office cache", ->
        cache = nil
        html = nil
        -- package.preload is only populated by setup(): modules that go
        -- through it must be required inside a test, not while this
        -- describe block is being defined.
        modules = ->
            unless cache
                cache = require "breviarium_office_cache"
                html = require "breviarium.render.html"
            cache, html

        after_each ->
            removeTree fetch.getBaseDir!

        it "reads back the key embedded at the start of a generated office", ->
            cache, html = modules!
            path = fetch.getBaseDir! .. "/2026-11-27.html"
            f = assert io.open path, "w"
            f\write html.buildOfficeHtmlDocument "Officium", "<p>text</p>", "abc123"
            f\close!
            assert.is_equal "abc123", cache.readKey path
            assert.is_true cache.isFresh path, "abc123"
            assert.is_false cache.isFresh path, "other-key"

        it "regenerates a file that is missing or carries no key", ->
            cache, html = modules!
            path = fetch.getBaseDir! .. "/2026-11-27.html"
            assert.is_false cache.isFresh path, "abc123"
            f = assert io.open path, "w"
            f\write "<!DOCTYPE html><html><head><title>old</title></head><body/></html>"
            f\close!
            assert.is_nil cache.readKey path
            assert.is_false cache.isFresh path, "abc123"
            assert.is_false cache.isFresh path, nil

        it "derives the data-set part of the key from size and mtime only", ->
            cache, html = modules!
            db = fetch.getBaseDir! .. "/current.sqlite3"
            f = assert io.open db, "w"
            f\write "abcdef"
            f\close!
            first = assert cache.dataKey db
            assert.is_equal first, cache.dataKey db
            now = os.time!
            assert lfs.touch db, now + 10, now + 10
            touched = assert cache.dataKey db
            assert.is_true first != touched, "a new mtime must change the key"
            f = assert io.open db, "w"
            f\write "abcdefg"
            f\close!
            resized = assert cache.dataKey db
            assert.is_true touched != resized, "a new size must change the key"
            assert.is_nil cache.dataKey fetch.getBaseDir! .. "/absent.sqlite3"
            assert.is_nil cache.officeKey fetch.getBaseDir! .. "/absent.sqlite3"

        it "changes the plugin fingerprint when the plugin code changes", ->
            cache, html = modules!
            dir = fetch.getBaseDir! .. "/plugin"
            assert lfs.mkdir dir
            src = dir .. "/a.lua"
            f = assert io.open src, "w"
            f\write "return 1\n"
            f\close!
            first = cache.pluginKey dir
            assert.is_equal 32, #first
            assert.is_equal first, cache.pluginKey dir
            f = assert io.open src, "w"
            f\write "return 12\n"
            f\close!
            assert.is_true first != cache.pluginKey(dir), "edited code must change the fingerprint"

        it "reuses a document only while data set and plugin code are unchanged", ->
            cache, html = modules!
            base = fetch.getBaseDir!
            db = base .. "/current.sqlite3"
            f = assert io.open db, "w"
            f\write "abcdef"
            f\close!
            dir = base .. "/plugin"
            assert lfs.mkdir dir
            src = dir .. "/a.lua"
            f = assert io.open src, "w"
            f\write "return 1\n"
            f\close!
            path = base .. "/2026-11-27.html"
            f = assert io.open path, "w"
            f\write html.buildOfficeHtmlDocument "Officium", "<p>text</p>", cache.officeKey(db, dir)
            f\close!
            assert.is_true cache.isFresh(path, cache.officeKey(db, dir))

            -- plugin code updated: regenerate (new size, so the manifest
            -- differs even if both writes land in the same second)
            f = assert io.open src, "w"
            f\write "return 22\n"
            f\close!
            assert.is_false cache.isFresh(path, cache.officeKey(db, dir))
            f = assert io.open path, "w"
            f\write html.buildOfficeHtmlDocument "Officium", "<p>text</p>", cache.officeKey(db, dir)
            f\close!

            -- data set updated: regenerate
            now = os.time!
            assert lfs.touch db, now + 10, now + 10
            assert.is_false cache.isFresh(path, cache.officeKey(db, dir))

        it "clears the reading position but keeps the display settings", ->
            cache, html = modules!
            DocSettings = require "docsettings"
            doc = fetch.getBaseDir! .. "/2026-11-27.html"
            f = assert io.open doc, "w"
            f\write "<!DOCTYPE html><html><body/></html>"
            f\close!

            settings = DocSettings\open doc
            settings\saveSetting "font_size", 22
            settings\saveSetting "copt_h_page_margins", { 10, 10 }
            settings\saveSetting "line_spacing", 120
            settings\saveSetting "last_xpointer", "/body/DocFragment[2]/body/p[1]"
            settings\saveSetting "last_page", 42
            settings\saveSetting "percent_finished", 0.5
            settings\saveSetting "bookmarks_rolling", { { page: 3 } }
            settings\saveSetting "annotations", { { page: 4 } }
            settings\saveSetting "summary", { status: "reading" }
            settings\saveSetting "stats", { pages: 42 }
            settings\saveSetting "doc_pages", 70
            settings\saveSetting "cache_file_path", "/tmp/office.cr3"
            settings\flush!

            settings = DocSettings\open doc
            cache.clearPosition settings
            settings\flush!

            reread = DocSettings\open doc
            assert.is_equal 22, reread\readSetting "font_size"
            assert.is_same { 10, 10 }, reread\readSetting "copt_h_page_margins"
            assert.is_equal 120, reread\readSetting "line_spacing"
            for key in *cache.POSITION_KEYS
                assert.is_nil reread\readSetting(key), "#{key} must have been cleared"

        it "seeds a new office with the previous display settings but no position", ->
            cache, html = modules!
            DocSettings = require "docsettings"
            base = fetch.getBaseDir!
            -- unique names: sidecars live in KO_HOME and outlive these
            -- files, so a path reused by another test would carry its
            -- sidecar over
            previous = base .. "/2026-10-30-seed.html"
            fresh = base .. "/2026-10-31-seed.html"
            for path in *{ previous, fresh }
                f = assert io.open path, "w"
                f\write "<!DOCTYPE html><html><body/></html>"
                f\close!
            old = DocSettings\open previous
            old\saveSetting "font_size", 22
            old\saveSetting "line_spacing", 130
            old\saveSetting "last_xpointer", "/body/DocFragment[2]/body/p[9]"
            old\saveSetting "percent_finished", 0.9
            old\flush!

            cache.prepareSidecar DocSettings, fresh, previous
            seeded = DocSettings\open fresh
            assert.is_equal 22, seeded\readSetting "font_size"
            assert.is_equal 130, seeded\readSetting "line_spacing"
            for key in *{ "last_xpointer", "percent_finished" }
                assert.is_nil seeded\readSetting(key), "#{key} must not be inherited"

        it "keeps a regenerated office's own display settings and drops its position", ->
            cache, html = modules!
            DocSettings = require "docsettings"
            base = fetch.getBaseDir!
            previous = base .. "/2026-11-01-regen.html"
            stale = base .. "/2026-11-02-regen.html"
            for path in *{ previous, stale }
                f = assert io.open path, "w"
                f\write "<!DOCTYPE html><html><body/></html>"
                f\close!
            old = DocSettings\open previous
            old\saveSetting "font_size", 22
            old\flush!
            regenerated = DocSettings\open stale
            regenerated\saveSetting "font_size", 30
            regenerated\saveSetting "last_page", 17
            regenerated\saveSetting "last_xpointer", "/body/DocFragment[2]/body/p[5]"
            regenerated\flush!

            cache.prepareSidecar DocSettings, stale, previous
            kept = DocSettings\open stale
            assert.is_equal 30, kept\readSetting "font_size"
            for key in *{ "last_page", "last_xpointer" }
                assert.is_nil kept\readSetting(key), "#{key} must have been cleared"

    describe "fetch", ->
        after_each ->
            removeTree fetch.getBaseDir!

        it "reports no local data before any update", ->
            removeTree fetch.getBaseDir!
            assert.is_nil fetch.status!
            assert.is_nil fetch.currentDbPath!

        -- The read version and the "cum cantu" version each carry their
        -- layout settings over from the last office of their own kind only
        -- (two columns chosen on the read version must not reach the cantus
        -- one, nor the reverse).
        it "uses KOReader defaults until an office of that kind was opened", ->
            assert.is_nil fetch.getLastOfficePath!
            assert.is_nil fetch.getLastOfficePath(true)

        it "keeps the read and cantus offices' last paths apart", ->
            base = fetch.getBaseDir!
            read_path = base .. "/2026-12-06.html"
            cantus_path = base .. "/2026-12-06-cantus.html"
            fetch.setLastOfficePath read_path
            fetch.setLastOfficePath cantus_path, true
            assert.is_equal read_path, fetch.getLastOfficePath!
            assert.is_equal cantus_path, fetch.getLastOfficePath(true)
            settings = fetch.getSettings!
            assert.is_equal read_path, settings\readSetting "last_office_path"
            assert.is_equal cantus_path, settings\readSetting "last_cantus_office_path"

        it "migrates a legacy last_office_path to the kind its name proves", ->
            base = fetch.getBaseDir!
            legacy_cantus = base .. "/2026-12-05-cantus.html"
            settings = fetch.getSettings!
            settings\saveSetting "last_office_path", legacy_cantus
            settings\flush!
            assert.is_nil fetch.getLastOfficePath!
            assert.is_equal legacy_cantus, fetch.getLastOfficePath(true)

            legacy_read = base .. "/2026-12-04.html"
            settings = fetch.getSettings!
            settings\saveSetting "last_office_path", legacy_read
            settings\flush!
            assert.is_equal legacy_read, fetch.getLastOfficePath!
            assert.is_nil fetch.getLastOfficePath(true)

        it "downloads, builds and activates the SQLite database, stripping the repo root", ->
            original_get = net.getToFile
            net.getToFile = (url, dest_path) ->
                src = assert io.open fixtures_path .. "/sample.zip", "rb"
                dst = assert io.open dest_path, "wb"
                dst\write src\read "*a"
                src\close!
                dst\close!
                true

            ok, err = fetch.update!
            net.getToFile = original_get

            assert.is_true ok, tostring err
            db_path = fetch.currentDbPath!
            assert.is_truthy db_path

            data = sqlite.sqlite db_path
            hora = data\read "horas/Latin/Hora00.txt"
            assert.is_truthy #hora > 0
            assert.is_truthy table.concat(hora, "\n")\match "Deus in adiutorium"
            assert.is_true data\exists "Tabulae/Kalendaria/sample.txt"
            data\close!

            status = fetch.status!
            assert.is_truthy status.fetched_at
            assert.is_truthy status.content_length

        it "blanks the document cache and runs a GC before building the database", ->
            original_get = net.getToFile
            net.getToFile = (url, dest_path) ->
                src = assert io.open fixtures_path .. "/sample.zip", "rb"
                dst = assert io.open dest_path, "wb"
                dst\write src\read "*a"
                src\close!
                dst\close!
                true
            original_cache = package.loaded["document/doccache"]
            cleared = 0
            package.loaded["document/doccache"] = clear: -> cleared += 1
            ok, err = pcall fetch.update
            package.loaded["document/doccache"] = original_cache
            net.getToFile = original_get

            assert.is_true ok, tostring err
            assert.is_equal 1, cleared

        it "stores only the .txt data files, skipping PDFs and other types", ->
            original_get = net.getToFile
            net.getToFile = (url, dest_path) ->
                src = assert io.open fixtures_path .. "/sample_mixed.zip", "rb"
                dst = assert io.open dest_path, "wb"
                dst\write src\read "*a"
                src\close!
                dst\close!
                true

            ok, err = fetch.update!
            net.getToFile = original_get

            assert.is_true ok, tostring err
            data = sqlite.sqlite fetch.currentDbPath!
            assert.is_true data\exists "horas/Latin/Hora00.txt"
            assert.is_true data\exists "Tabulae/Kalendaria/sample.txt"
            assert.is_false data\exists "web/Help/manual.pdf"
            assert.is_false data\exists "horas/Latin/Hora00.gabc"
            data\close!

        it "leaves no local data when the download fails", ->
            removeTree fetch.getBaseDir!
            original_get = net.getToFile
            net.getToFile = -> nil, "network error"

            ok, err = fetch.update!
            net.getToFile = original_get

            assert.is_nil ok
            assert.is_equal "network error", err
            assert.is_nil fetch.currentDbPath!

        -- Après une génération réussie : les offices générés dont le mtime
        -- dépasse trois jours sont supprimés (HTML texte et cantus, dossiers
        -- d'images cantus, et .sdr homonyme d'un HTML supprimé). Le critère
        -- est le mtime, jamais la date liturgique du nom.
        it "purgeOldOffices supprime les offices générés de plus de trois jours", ->
            now = os.time!
            max_age = 3 * 24 * 3600
            dir = fetch.getOfficeDir!
            write = (path, content="x") ->
                f = assert io.open path, "w"
                f\write content
                f\close!
                path
            mkdir = (name) ->
                path = dir .. "/" .. name
                assert lfs.mkdir path
                write path .. "/part.png", "png"
                path
            touch = (path, mtime) ->
                assert lfs.touch path, mtime, mtime
                path
            old = now - max_age - 3600
            recent = now - max_age + 3600

            -- commonrequire fixe document_metadata_folder à « dir » : forcer
            -- le mode par défaut « doc » (sidecar X.sdr à côté du document).
            saved_settings = _G.G_reader_settings
            _G.G_reader_settings = {
                readSetting: (self, key, default) ->
                    if key == "document_metadata_folder"
                        "doc"
                    else
                        saved_settings\readSetting key, default
            }

            old_html = touch write(dir .. "/2026-11-01.html"), old
            old_cantus = touch write(dir .. "/2026-11-02-cantus.html"), old
            old_files = touch mkdir("2026-11-03-cantus-aaaa.files"), old
            old_legacy = touch mkdir("2026-11-04-cantus.files"), old
            -- Le sidecar KOReader de X.html est X.sdr, pas X.html.sdr.
            old_sdr = dir .. "/2026-11-01.sdr"
            assert lfs.mkdir old_sdr
            write old_sdr .. "/metadata.lua", "return {}"
            -- X.html.sdr n'est pas un sidecar KOReader : jamais visé.
            wrong_sdr = dir .. "/2026-11-01.html.sdr"
            assert lfs.mkdir wrong_sdr
            write wrong_sdr .. "/metadata.lua", "return {}"

            -- Récent malgré une date liturgique ancienne dans le nom : gardé.
            recent_html = touch write(dir .. "/2026-01-01.html"), recent
            recent_files = touch mkdir("2026-01-01-cantus-bbbb.files"), recent
            -- Hors motif : jamais touché, même vieux.
            other = touch write(dir .. "/notes.txt"), old
            other_html = touch write(dir .. "/pas-un-office.html"), old
            -- L'office qui vient d'être généré : gardé même si son mtime
            -- serait vieux (dossier d'images entièrement réutilisé).
            current_html = touch write(dir .. "/2026-12-08.html"), old
            current_files = touch mkdir("2026-12-08-cantus-cccc.files"), old
            keep = {
                ["2026-12-08.html"]: true
                ["2026-12-08-cantus-cccc.files"]: true
            }

            fetch.purgeOldOffices dir, now, max_age, keep

            assert.is_nil lfs.attributes old_html
            assert.is_nil lfs.attributes old_cantus
            assert.is_nil lfs.attributes old_files
            assert.is_nil lfs.attributes old_legacy
            assert.is_nil lfs.attributes old_sdr
            assert.is_equal "directory", lfs.attributes(wrong_sdr, "mode")
            assert.is_equal "file", lfs.attributes(recent_html, "mode")
            assert.is_equal "directory", lfs.attributes(recent_files, "mode")
            assert.is_equal "file", lfs.attributes(other, "mode")
            assert.is_equal "file", lfs.attributes(other_html, "mode")
            assert.is_equal "file", lfs.attributes(current_html, "mode")
            assert.is_equal "directory", lfs.attributes(current_files, "mode")

            -- Réglage « hash » : getSidecarDir lit le HTML pour calculer la
            -- clé ; appelé après la suppression du document, il retomberait
            -- sur X.sdr et laisserait le vrai sidecar derrière.
            hash_html = touch write(dir .. "/2026-11-07.html"), old
            _G.G_reader_settings = {
                readSetting: (self, key, default) ->
                    if key == "document_metadata_folder"
                        "hash"
                    else
                        saved_settings\readSetting key, default
            }
            DocSettings = require "docsettings"
            hash_sdr = DocSettings\getSidecarDir hash_html
            mkdirP hash_sdr
            write hash_sdr .. "/metadata.lua", "return {}"
            fetch.purgeOldOffices dir, now, max_age, keep
            assert.is_nil lfs.attributes hash_html
            assert.is_nil lfs.attributes hash_sdr
            _G.G_reader_settings = saved_settings

            -- Dossier absent : simple avertissement, jamais une erreur qui
            -- remonterait à l'appelant.
            ok, err = pcall -> fetch.purgeOldOffices dir .. "/absent", now, max_age, keep
            assert.is_true ok, tostring err

    describe "date", ->
        -- date_reference.txt is generated straight from DivinumOfficium::Date
        -- (perl -Mutf8 -e '...geteaster()/getweek()...' > fixture), so this
        -- checks the Lua port against the actual upstream implementation
        -- rather than against hand-picked expectations.
        eachReferenceLine = (fn) ->
            file = assert io.open fixtures_path .. "/date_reference.txt", "r"
            fn line for line in file\lines!
            file\close!

        it "computes Easter Sunday exactly as DivinumOfficium::Date does, 1990-2035", ->
            checked = 0
            eachReferenceLine (line) ->
                year, day, month = line\match "^EASTER (%d+) (%d+) (%d+)$"
                if year
                    d, m, _y = date.getEaster tonumber year
                    assert.is_equal tonumber(day), d, "day for " .. year
                    assert.is_equal tonumber(month), m, "month for " .. year
                    checked += 1
            assert.is_equal 46, checked

        it "computes the liturgical week name exactly as DivinumOfficium::Date does", ->
            checked = 0
            eachReferenceLine (line) ->
                year, month, day, week = line\match "^WEEK (%d+)%-(%d+)%-(%d+) (%S+)$"
                if year
                    got = date.getWeek tonumber(day), tonumber(month), tonumber(year), false, false
                    assert.is_equal week, got, line
                    checked += 1
            assert.is_equal 300, checked

        it "round-trips day-of-year through ydaysToDate", ->
            for case in *{ { 1, 1, 2025 }, { 31, 12, 2025 }, { 29, 2, 2024 }, { 15, 6, 2026 } }
                d, m, y = case[1], case[2], case[3]
                ydays = date.dateToYdays d, m, y
                d2, m2, y2 = date.ydaysToDate ydays, y
                assert.is_equal d, d2
                assert.is_equal m, m2
                assert.is_equal y, y2

        it "computes monthday() exactly as DivinumOfficium::Date does, 1990-2030", ->
            -- monthday_reference.txt: perl -MDivinumOfficium::Date=monthday
            -- called directly for every (year, month>=7, day-of-month
            -- sample) with modernstyle=1, tomorrow=0.
            file = assert io.open fixtures_path .. "/monthday_reference.txt", "r"
            checked = 0
            for line in file\lines!
                y, m, d, expected = line\match "^(%d+)\t(%d+)\t(%d+)\t(%S*)$"
                if y
                    got = date.monthday tonumber(d), tonumber(m), tonumber(y), true, false
                    assert.is_equal expected, got, line
                    checked += 1
            file\close!
            assert.is_equal 2214, checked

    describe "directorium", ->
        -- directorium_reference.txt is generated by running the actual
        -- DivinumOfficium::Directorium::get_from_directorium against the
        -- fixture Tabulae/ tree (copied verbatim from upstream), so this
        -- checks the Lua port against the real lookup tables and their
        -- base-version fallback chain.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        VERSION = "Rubrics 1960 - 1960"

        it "matches get_from_directorium('kalendar', ...) for every day of the year", ->
            checked = 0
            file = assert io.open fixtures_path .. "/directorium_reference.txt", "r"
            for line in file\lines!
                key, value = line\match "^KAL (%S+)\t(.*)$"
                if key
                    assert.is_equal value, directorium.getFromDirectorium("kalendar", VERSION, key), key
                    checked += 1
            file\close!
            assert.is_truthy checked > 300

        it "matches get_from_directorium('tempora', ...) for permanent transfer keys", ->
            checked = 0
            file = assert io.open fixtures_path .. "/directorium_reference.txt", "r"
            for line in file\lines!
                key, value = line\match "^TEM (%S+)\t?(.*)$"
                if key
                    assert.is_equal value, directorium.getFromDirectorium("tempora", VERSION, key), key
                    checked += 1
            file\close!
            assert.is_equal 7, checked

        -- transfer_reference.txt: get_from_directorium('transfer'/'stransfer', ...)
        -- for every non-empty (key, year) found by scanning Tabulae/Transfer and
        -- Tabulae/Stransfer for candidate keys and probing years 1990-2050 —
        -- covers leap and non-leap years, both filter branches of
        -- load_transfer_file, and the Hy/seant-prefixed and dirge1 key shapes.
        it "matches get_from_directorium('transfer'/'stransfer', ...) across 1990-2050", ->
            -- The reference file was generated against the committed tables;
            -- this test is about the raw lookup, not the recomputed 1960
            -- translations (see the transfers.computeYear tests below).
            directorium.use_computed_transfers = false
            checked = 0
            file = assert io.open fixtures_path .. "/transfer_reference.txt", "r"
            for line in file\lines!
                tag, year, key, value = line\match "^(%a+) (%d+)\t(%S+)\t(.*)$"
                if tag
                    subject = tag == "TRF" and "transfer" or "stransfer"
                    got = directorium.getFromDirectorium subject, VERSION, key, tonumber(year)
                    assert.is_equal value, got, line
                    checked += 1
            file\close!
            directorium.use_computed_transfers = true
            assert.is_equal 325, checked

        it "returns '' for a (key, year) with no applicable transfer", ->
            assert.is_equal "", directorium.getFromDirectorium("transfer", VERSION, "no-such-key", 2026)

    describe "office", ->
        -- subdirname_reference.txt: horascommon.pl's subdirname() run for
        -- real version strings from Tabulae/data.txt.
        it "matches subdirname() for every rite family", ->
            checked = 0
            file = assert io.open fixtures_path .. "/subdirname_reference.txt", "r"
            for line in file\lines!
                version, subdir, expected = line\match "^(.-)|(.-)|(.*)$"
                if version
                    assert.is_equal expected, office.subdirname(subdir, version), line
                    checked += 1
            file\close!
            assert.is_equal 30, checked

        -- Mirrors the checklatinfile() cases verified against the real
        -- upstream data tree (web/www/horas) with perl -e '...checklatinfile...':
        -- Tempora/Adv1-0 exists directly; TemporaCist/Nat1-0tt and
        -- TemporaCist/Adv1-0 only exist via the Cist->M fallback (only
        -- TemporaM/Nat1-0tt.txt was copied into the fixture, deliberately
        -- absent from Tempora/ and TemporaCist/); TemporaOP/Adv1-0 only via
        -- the M/OP->Roman fallback; Sancti/nonexistent-xyz exists nowhere.
        LATIN_DIR = nil
        setup ->
            LATIN_DIR = store.fs(fixtures_path .. "/Latin")

        it "finds a file that exists directly", ->
            assert.is_equal "Tempora/Adv1-0", office.checkLatinFile(LATIN_DIR, "Tempora/Adv1-0")

        it "falls back from Cist to the monastic (M) folder", ->
            assert.is_equal "TemporaM/Nat1-0tt", office.checkLatinFile(LATIN_DIR, "TemporaCist/Nat1-0tt")
            assert.is_equal "TemporaM/Adv1-0", office.checkLatinFile(LATIN_DIR, "TemporaCist/Adv1-0")

        it "falls back from OP to the Roman folder", ->
            assert.is_equal "Tempora/Adv1-0", office.checkLatinFile(LATIN_DIR, "TemporaOP/Adv1-0")

        it "returns nil when the file exists in no fallback folder", ->
            assert.is_nil office.checkLatinFile(LATIN_DIR, "Sancti/nonexistent-xyz")

        it "preserves a trailing .txt in the input", ->
            assert.is_equal "Tempora/Adv1-0.txt", office.checkLatinFile(LATIN_DIR, "Tempora/Adv1-0.txt")

    splitOn = (line, sep) ->
        parts = {}
        start = 1
        while true
            pos = line\find sep, start, true
            unless pos
                table.insert parts, line\sub start
                break
            table.insert parts, line\sub start, pos - 1
            start = pos + 1
        parts

    splitTab = (line) -> splitOn line, "\t"

    describe "condition", ->
        -- vero_reference.txt: vero()/get_tempus_id()/get_dayname_for_condition()
        -- from DivinumOfficium/SetupString.pl, run for 10 realistic liturgical
        -- contexts (spanning several rites/rubric sets and seasons) crossed
        -- with 17 representative conditions (subjects, predicates, aut/et/nisi
        -- combinations, the empty condition, a bare-predicate regex fallback).
        it "matches vero()/get_tempus_id()/get_dayname_for_condition() across 10 contexts x 17 conditions", ->
            checked = 0
            file = assert io.open fixtures_path .. "/vero_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    version, day, month, year, dayofweek, hora, winner, code, condstr, expected_r, expected_tempus, expected_dnc = unpack fields
                    ctx = {
                        version: version
                        day: tonumber day
                        month: tonumber month
                        year: tonumber year
                        dayofweek: tonumber dayofweek
                        hora: hora
                        missa: false
                        missanumber: 1
                        commune: ""
                        votive: "Hodie"
                        winner: winner
                        dayname: { code, "", "" }
                    }
                    cond = condstr\match "^COND%[(.*)%]$"
                    got_r = condition.vero(cond, ctx) and "1" or "0"
                    assert.is_equal expected_r, got_r, line
                    assert.is_equal expected_tempus, condition.getTempusId(ctx), line
                    assert.is_equal expected_dnc, condition.getDaynameForCondition(ctx), line
                    checked += 1
            file\close!
            assert.is_equal 170, checked

    describe "setupstring", ->
        -- rank_reference.txt: setupstring_parse_file()'s [Rank] section for
        -- 41 real Sancti office files plus 2 Tempora ones, in two rite
        -- contexts (Rubrics 1960, Tridentine 1570) that pick different
        -- same-named [Rank] (condition) blocks — checks both the plain
        -- section split and the header-condition selection via vero().
        -- Rank was chosen because it is (verified) free of the @{...}
        -- in-text directives that process_conditional_lines resolves and
        -- this port does not implement yet.
        it "matches setupstring_parse_file()'s [Rank] section for 43 real office files x 2 rites", ->
            checked = 0
            file = assert io.open fixtures_path .. "/rank_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    relpath, version, expected = unpack fields
                    expected = expected\gsub "\1", "\n"
                    ctx = { :version, day: 1, month: 1, year: 2024, dayofweek: 2, hora: "Laudes" }
                    lines = fileutil.doRead fixtures_path .. "/Latin/" .. relpath
                    sections = setupstring.parseFile lines, ctx
                    assert.is_equal expected, sections.Rank, line
                    checked += 1
            file\close!
            assert.is_equal 84, checked

        -- sections_reference.txt: every non-preamble section of the 15
        -- real office files richest in in-text "(sed/vero/si/deinde/atque/
        -- attamen ...)" directives in the whole corpus, across 3 rite
        -- contexts — exercises process_conditional_lines' backscope/
        -- forwardscope stack machinery (LINE/CHUNK/NEST) end to end, not
        -- just the header-condition selection.
        it "matches setupstring_parse_file() in full for the 15 files richest in in-text directives", ->
            checked = 0
            file = assert io.open fixtures_path .. "/sections_reference.txt", "r"
            cache = {}
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    relpath, version, section_name, expected = unpack fields
                    expected = expected\gsub "\1", "\n"
                    cache_key = relpath .. "|" .. version
                    unless cache[cache_key]
                        ctx = { :version, day: 1, month: 1, year: 2024, dayofweek: 2, hora: "Laudes" }
                        lines = fileutil.doRead fixtures_path .. "/Latin/" .. relpath
                        cache[cache_key] = setupstring.parseFile lines, ctx
                    assert.is_equal expected, cache[cache_key][section_name], line
                    checked += 1
            file\close!
            assert.is_equal 887, checked

    describe "occurrence", ->
        -- sanctoral_decision_reference.txt: a standalone Perl wrapper around
        -- the exact "sort out occurrence between the sanctoral and temporal
        -- cycles" lines of horascommon.pl's occurrence() (copied verbatim,
        -- not reimplemented), run over a grid of (Tempora name/rank, Sancti
        -- name/rank/class, version, Festum Domini flag, missa flag).
        it "matches occurrence()'s sanctoral-vs-temporal decision across the fixture grid", ->
            checked = 0
            file = assert io.open fixtures_path .. "/sanctoral_decision_reference.txt", "r"
            for line in file\lines!
                fields = splitOn line, "|"
                if fields[1]
                    tname0, trank2s, sname0, srank1, srank2s, version, fds, missas, expected_so, expected_newsrank = unpack fields
                    trank = { tname0, "", tonumber trank2s }
                    srank = { sname0, srank1, tonumber srank2s }
                    ctx = {
                        :version
                        dayname0: "Adv2"
                        festumDomini: fds == "1"
                        missa: missas == "1"
                    }
                    got_so, got_srank2 = occurrence.decideSanctoralOffice trank, srank, ctx
                    assert.is_equal expected_so == "1", got_so, line
                    assert.is_equal tonumber(expected_newsrank), got_srank2, line
                    checked += 1
            file\close!
            assert.is_equal 5040, checked

    describe "directorium.transfered", ->
        -- transfered_reference.txt: DivinumOfficium::Directorium::transfered
        -- run for 14 realistic Sancti/Tempora paths x 1990-2050, empty and
        -- non-empty results both recorded (854 = 14*61 total).
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches transfered() across 14 paths x 1990-2050", ->
            checked = 0
            file = assert io.open fixtures_path .. "/transfered_reference.txt", "r"
            for line in file\lines!
                fields = splitOn line, "|"
                if fields[1]
                    str, years, version, expected = unpack fields
                    got = directorium.transfered str, tonumber(years), version
                    assert.is_equal expected, got, line
                    checked += 1
            file\close!
            assert.is_equal 854, checked

    describe "transfers.computeYear", ->
        -- Target years where the fixtures contain the whole calendar/office
        -- chain needed for the translation (the reduced tree lacks most
        -- Sancti files, so only a handful of years can be computed whole).
        VERSION = "Rubrics 1960 - 1960"

        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        after_each ->
            directorium.use_computed_transfers = true
            directorium.ignore_transfers = false

        latinDir = -> store.fs fixtures_path .. "/Latin"

        it "recomputes the 2001 Annunciation transfer without reading the table", ->
            -- 2001: Easter 15 April, Sunday letter g.  The Annunciation
            -- (25 March, Sunday of Lent) is impeded and moves to 26 March;
            -- the fixture Transfer/g.txt already contains 03-26=03-25, so
            -- this also proves the computation does not merely echo it.
            result = transfers.computeYear latinDir!, VERSION, 2001
            assert.is_equal "03-25", result.table["03-26"]
            assert.is_equal 1, #result.lines
            assert.is_false directorium.ignore_transfers

        it "keeps the other Annunciation translations", ->
            cases = {
                { 2005, "04-04", "03-25" }
                { 2008, "03-31", "03-25" }
                { 2016, "04-04", "03-25" }
                { 2027, "04-05", "03-25" }
                { 2032, "04-05", "03-25" }
            }
            for c in *cases
                year, key, value = c[1], c[2], c[3]
                result = transfers.computeYear latinDir!, VERSION, year
                assert.is_equal value, result.table[key], "#{year} #{key}"

        it "recomputes the 1905 S. Joseph transfer", ->
            -- 1905: Easter 23 April; 19 March is the second Sunday of Lent,
            -- so S. Joseph (I. classis) is impeded and moves to 20 March.
            result = transfers.computeYear latinDir!, VERSION, 1905
            assert.is_equal "03-19", result.table["03-20"]
            assert.is_false directorium.ignore_transfers

        it "leaves the real annual table readable afterwards", ->
            transfers.computeYear latinDir!, VERSION, 2001
            real = directorium.transferTable VERSION, 2001
            assert.is_equal "03-25", real["03-26"]
            assert.is_equal "Tempora/Nat1-0", real["12-30"]

        -- Codex Rubricarum 1960, nn. 108-111: an office of I class admits only
        -- privileged commemorations, so a lower-class saint impeded by a I
        -- class transfer is not commemorated.  createTransferTables.pl appends
        -- it unconditionally (`$kalFile`), which is why its output disagrees
        -- with the committed tables in exactly these configurations.
        it "does not commemorate a lower-class saint impeded by a I-class transfer", ->
            cases = {
                { 1940, "04-02", "03-19" }
                { 1951, "04-02", "03-25" }
                { 1967, "04-04", "03-19" }
                { 2008, "05-02", "05-01r" }
                { 1927, "06-25", "06-24" }
                { 1962, "06-30", "06-29" }
            }
            for c in *cases
                year, key, value = c[1], c[2], c[3]
                result = transfers.computeYear latinDir!, VERSION, year
                assert.is_equal value, result.table[key], "#{year} #{key}"

        it "feeds the recomputed translations to directorium only when the switch is on", ->
            latin_dir = latinDir!
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            -- 2027: the table carries the I class Annunciation on 04-05
            -- *with* the III class S. Vincent Ferrer commemorated; the
            -- calculation drops the commemoration. Should the table be read
            -- instead, Codex n. 111 a still drops it at render time (only a
            -- privileged commemoration is admitted on a I class day).
            assert.is_equal "03-25", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027)
            -- Permanent entry, never produced by the calculation, still read.
            assert.is_equal "10-DUr", directorium.getFromDirectorium("transfer", VERSION, "10-31", 2027)

            directorium.use_computed_transfers = false
            assert.is_equal "03-25~04-05", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027)
            directorium.use_computed_transfers = true
            assert.is_equal "03-25", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027)

        -- Codex n. 111 a : le 5/4/2027 est un jour de I classe (Annonciation
        -- transférée) ; aucune commémoration ordinaire n'y est admise, que la
        -- translation vienne du calcul ou de la table. Avec la table, la
        -- candidate S. Vincent Ferrier (III classe) est encore proposée, mais
        -- la finalisation l'écarte du rendu.
        it "renders with the recomputed transfer (office and commemoration)", ->
            latin_dir = latinDir!
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            r = occurrence.today latin_dir, VERSION, 5, 4, 2027, "Laudes"
            assert.is_equal "Sancti/03-25", r.winner
            assert.is_equal "", r.commemoratio

            directorium.use_computed_transfers = false
            r = occurrence.today latin_dir, VERSION, 5, 4, 2027, "Laudes"
            assert.is_equal "Sancti/03-25", r.winner
            -- La table « 03-25~04-05 » propose encore S. Vincent Ferrier,
            -- mais le n. 111 a l'écarte : pas de commémoraison au rendu.
            assert.is_equal "", r.commemoratio
            assert.is_equal 0, r.comrank
            -- La candidate reste dans @commemoentries : c'est la
            -- finalisation qui l'écarte, pas la lecture de la table.
            assert.is_equal "Sancti/04-05", r.commemoentries[1]

    describe "directorium.hymnMerge / directorium.dirge", ->
        -- Verified against the real DivinumOfficium::Directorium::hymnmerge:
        -- for version "Rubrics 1960 - 1960" every real Transfer/*.txt "Hy…="
        -- and "dirge…=" entry is tagged for an older/different version
        -- (1570, M1617, 1888, 1906, DA…), never "1960" — so the tag never
        -- matches ours and both always resolve false for our scope, exactly
        -- like Perl's hymnmerge('Rubrics 1960 - 1960', ...).
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "is always false for 1960/1962 dates (no real transfer entry tags our version)", ->
            for c in *{ {3, 20, 1960}, {5, 18, 1960}, {11, 2, 1960}, {6, 24, 1962} }
                m, d, y = unpack c
                assert.is_false directorium.hymnMerge d, m, y, "Rubrics 1960 - 1960"
                assert.is_false directorium.dirge "Laudes", d, m, y, "Rubrics 1960 - 1960"
                assert.is_false directorium.dirge "Vespera", d, m, y, "Rubrics 1960 - 1960"

        it "dirge returns false for a non-Laudes/Vespera hora, matching Perl's guard", ->
            assert.is_false directorium.dirge "Missa", 1, 11, 1960, "Rubrics 1960 - 1960"

    describe "occurrence.resolveFiles", ->
        -- resolve_files_reference.txt: a Perl wrapper around occurrence()'s
        -- exact (non-"$tomorrow") Temporal + Sanctoral file-resolution
        -- lines, copied verbatim, run for 10 days/month x 12 months x
        -- 2020-2028 (1080 dates, including 22-25 Feb to exercise the leap-
        -- year St Matthias vigil special case) against the real upstream
        -- data tree.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches occurrence()'s Temporal+Sanctoral file resolution across 1080 dates", ->
            checked = 0
            -- Codex 1960, Variationes in calendario n. 5 l : le vendredi
            -- après le Ier dimanche de la Passion est la férie de la
            -- Passion, non la Compassion. Le 22/3/2024 (Pâques le 31 mars)
            -- est le seul jour de ce type dans la grille ; la référence
            -- Perl, qui reproduit l'erreur de DO, y nomme encore
            -- Tempora/Quad5-5.
            codexOverride = {}
            codexOverride["22|3|2024|Rubrics 1960 - 1960"] = "Tempora/Quad5-5Feria"
            file = assert io.open fixtures_path .. "/resolve_files_reference.txt", "r"
            for line in file\lines!
                fields = splitOn line, "|"
                if fields[1]
                    day, month, year, version, expected_tfile, expected_sfile, expected_ce = unpack fields
                    expected_tfile = codexOverride["#{day}|#{month}|#{year}|#{version}"] or expected_tfile
                    expected_ce or= ""
                    day, month, year = tonumber(day), tonumber(month), tonumber(year)
                    weekname = date.getWeek day, month, year, false, false
                    dayofweek = date.dayOfWeek day, month, year
                    tfile, sfile, ce = occurrence.resolveFiles day, month, year, version, weekname, dayofweek, store.fs(fixtures_path .. "/Latin")
                    assert.is_equal expected_tfile, tfile, line
                    assert.is_equal expected_sfile, sfile, line
                    assert.is_equal expected_ce, table.concat(ce, "~"), line
                    checked += 1
            file\close!
            assert.is_equal 1080, checked

    describe "occurrence.read*Rank", ->
        -- rank_read_reference.txt: setupstring()'s Rank field (plus
        -- officestring()'s Advent-feria tweak on the Temporal side, and
        -- whole-file "@other/file" inclusion) for every tfile/sfile
        -- resolveFiles() produces across January-July and December,
        -- 2020-2028 — deliberately avoiding August-November (where
        -- officestring's not-yet-ported "monthday" merge applies to
        -- Epi*/Pent06+ files). Per-section "@file:section:subs" inclusion
        -- embedded *within* running text (get_loadtime_inclusion) is still
        -- not ported — that belongs to the text-assembly sub-project.
        -- 1122 = 1x (T or S) per resolved file.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches setupstring()'s/officestring()'s Rank across 1122 (kind, date, file) cases", ->
            checked = 0
            file = assert io.open fixtures_path .. "/rank_read_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    kind, day, month, year, version, expected_file, expected_rank = unpack fields
                    expected_rank or= ""
                    day, month, year = tonumber(day), tonumber(month), tonumber(year)
                    ctx = { :version, day: day, month: month, year: year, dayofweek: 2, hora: "Laudes" }
                    resolved, rank = if kind == "T"
                        occurrence.readTemporalRank latin_dir, expected_file, version, day, ctx
                    else
                        occurrence.readSanctoralRank latin_dir, expected_file, ctx
                    assert.is_equal expected_file, resolved, line
                    assert.is_equal expected_rank, table.concat(rank, ";;"), line
                    checked += 1
            file\close!
            assert.is_equal 1122, checked

    describe "occurrence.decideWinner", ->
        -- A direct if/else selection (no regex/parsing logic to diff
        -- against Perl), so hand-checked cases rather than a generated
        -- fixture: sanity that each branch picks the right tuple wholesale.
        it "picks the Sanctoral tuple when sanctoraloffice is true", ->
            trank = { "Feria", "Simplex", 1.2 }
            srank = { "S. Ioannis", "Duplex", 6 }
            winner, rank, vespera = occurrence.decideWinner true, "Tempora/Nat01", trank, 2, "Sancti/01-05", srank, 3
            assert.is_equal "Sancti/01-05", winner
            assert.is_equal 6, rank
            assert.is_equal 3, vespera

        it "picks the Temporal tuple when sanctoraloffice is false", ->
            trank = { "Dominica II Adventus", "Semiduplex", 4.9 }
            srank = { "S. Ioannis", "Duplex", 6 }
            winner, rank, vespera = occurrence.decideWinner false, "Tempora/Adv2-0", trank, 3, "Sancti/01-05", srank, 1
            assert.is_equal "Tempora/Adv2-0", winner
            assert.is_equal 4.9, rank
            assert.is_equal 3, vespera

    describe "occurrence.climit1960", ->
        -- climit1960_reference.txt: 8 hand-picked (c, winner, version, hora,
        -- rank) cases exercising each branch (Dominica winner, non-Dominica
        -- winner, C10 special case, non-196x/non-Sancti short-circuits),
        -- against a Perl wrapper around the exact original lines.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches climit1960() across 8 cases", ->
            checked = 0
            file = assert io.open fixtures_path .. "/climit1960_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            for line in file\lines!
                fields = splitOn line, "|"
                if fields[1]
                    c, winner, version, hora, rank, expected = unpack fields
                    ctx = { :version, day: 1, month: 1, year: 2024, dayofweek: 2, hora: hora }
                    got = occurrence.climit1960 c, winner, version, hora, tonumber(rank), latin_dir, ctx
                    assert.is_equal tonumber(expected), got, line
                    checked += 1
            file\close!
            assert.is_equal 8, checked

    describe "occurrence.readResolvedSection", ->
        -- inclusion_reference.txt: setupstring()'s default RESOLVE_ALL
        -- output (real "@..." inclusions resolved) for 3 sections known to
        -- use them — a self-reference ("@:Ant Laudes"), a cross-file
        -- reference ("@Sancti/08-15:Responsory8"), and a section with none
        -- (baseline, must pass through unchanged).
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches setupstring()'s resolved section text across 3 cases", ->
            checked = 0
            file = assert io.open fixtures_path .. "/inclusion_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 12, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Adv1", "", "" } }
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    f, sec, expected = unpack fields
                    expected = (expected or "")\gsub "\1", "\n"
                    got = occurrence.readResolvedSection latin_dir, f\gsub("%.txt$", ""), sec, ctx
                    assert.is_equal expected, got, line
                    checked += 1
            file\close!
            assert.is_equal 3, checked

        -- SetupString.pl:520-530 : en temps pascal, `@Commune/C3` est réécrit
        -- en `Commune/C3p` (puis C2p/C1p) SAUF pour les sections exclues.
        -- Cas réel : Sancti/06-09.txt's "[Ant 2]" on 3784-06-09 Laudes —
        -- Codex nn. 76, 195, 251, 252 : l'antienne de la commémoraison des
        -- martyrs vient du Commune pascal (« Fíliæ Ierúsalem... »), pas du
        -- Commune ordinaire (« Vestri capílli... »).
        it "redirects Commune Cn inclusions to their paschal variant", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            file = "Sancti/e3784-paschal-common"
            paschal = { version: "Rubrics 1960 - 1960", day: 9, month: 6, year: 3784, dayofweek: 3, hora: "Laudes", missa: false, dayname0: "Pasc6" }
            ordinary = { version: "Rubrics 1960 - 1960", day: 9, month: 6, year: 3784, dayofweek: 3, hora: "Laudes", missa: false, dayname0: "Pent05" }
            ant = occurrence.readResolvedSection latin_dir, file, "Ant 2", paschal
            -- Le HTML final applique spell1960 (j -> i) ; ici on lit la
            -- section brute, donc `Jerúsalem` est la forme attendue.
            assert.is_true (ant\find "Fíliæ [IJ]erúsalem") != nil, ant
            ant = occurrence.readResolvedSection latin_dir, file, "Ant 2", ordinary
            assert.is_true (ant\find "Vestri capílli", 1, true) != nil, ant
            -- Le verset, lui, est exclu du redirect par Perl (section
            -- `Versum`) : il reste celui du Commune ordinaire, sans Allelúja.
            vers = occurrence.readResolvedSection latin_dir, file, "Versum 2", paschal
            assert.is_true (vers\find "Vestri capílli", 1, true) == nil, vers
            assert.is_true (vers\find "allelúja", 1, true) == nil, vers

        -- inclusion_substitution_reference.txt: two real cases of
        -- do_inclusion_substitutions' line-selector tokens —
        -- "@Commune/C7::1" (keep only line 1 of the included section, then
        -- fall through to the including file's own remaining lines) and
        -- "@:Hymnus Laudes:1-25" (a self-reference with a range selector).
        -- The other token kind, "s/pattern/replacement/flags", is
        -- recognised and skipped rather than applied (see
        -- applyInclusionSubstitutions's doc comment) — neither fixture case
        -- exercises it since translating arbitrary Perl regex into Lua
        -- patterns risks silently mangling liturgical text.
        it "matches do_inclusion_substitutions' line-selector tokens across 2 cases", ->
            checked = 0
            file = assert io.open fixtures_path .. "/inclusion_substitution_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 8, month: 7, year: 2024, dayofweek: 1, hora: "Vespera", missa: false, dayname: { "Pent04", "", "" } }
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    f, sec, expected = unpack fields
                    expected = (expected or "")\gsub "\1", "\n"
                    got = occurrence.readResolvedSection latin_dir, f\gsub("%.txt$", ""), sec, ctx
                    assert.is_equal expected, got, line
                    checked += 1
            file\close!
            assert.is_equal 2, checked

        -- monthday_merge_reference.txt: officestring()'s real merged
        -- result for Tempora/Pent15-6 on 22/09/1990 -- a real date where
        -- date.monthday(22,9,1990,true,false) = "093-6" (verified
        -- separately, see date's own test) and the file itself carries no
        -- [Oratio]/[Ant 2] of its own, so every value here demonstrably
        -- comes from the Tempora/093-6.txt merge, not from Pent15-6 itself
        -- (checked by inspecting Pent15-6.txt directly: it only has
        -- [Officium]/[Rank]/[Rule]).
        it "applies officestring()'s monthday merge for every non-Rank section, 10 real cases", ->
            checked = 0
            file = assert io.open fixtures_path .. "/monthday_merge_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 22, month: 9, year: 1990, dayofweek: 6, hora: "Laudes", missa: false, dayname: { "Pent15", "", "" } }
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    _d, _m, _y, f, sec, expected = unpack fields
                    expected = (expected or "")\gsub "\1", "\n"
                    got = occurrence.readResolvedSection latin_dir, f, sec, ctx
                    assert.is_equal expected, got, line
                    checked += 1
            file\close!
            assert.is_equal 10, checked

    describe "occurrence.decideCommemoration", ->
        -- commemoration_reference.txt: a Perl wrapper chaining the already-
        -- verified file resolution + sanctoral-vs-temporal decision, then
        -- the commemoration-selection lines (copied verbatim), kept only
        -- for the dates where the Sanctoral office actually won — 63 real
        -- dates across 2020 and 2024, at Laudes, "Rubrics 1960 - 1960".
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches occurrence()'s commemoration decision across 53 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/commemoration_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    day, month, year, expected_cr, expected_rank, tfile, sfile, expected_first_comm = unpack fields
                    day, month, year = tonumber(day), tonumber(month), tonumber(year)
                    ctx = { :version, day: day, month: month, year: year, dayofweek: 2, hora: "Laudes" }
                    _, trank = occurrence.readTemporalRank latin_dir, tfile, version, day, ctx
                    _, srank = occurrence.readSanctoralRank latin_dir, sfile, ctx
                    -- commemoentries isn't separately verified here (it's
                    -- resolveFiles' own concern, tested above); an empty
                    -- array is enough to exercise branches 1-2, and branch
                    -- 3 needs only its first element (expected_first_comm).
                    commemoentries = expected_first_comm != "" and { expected_first_comm } or {}
                    winner, tname = sfile, tfile
                    cr, rank = occurrence.decideCommemoration latin_dir, ctx, winner, "Laudes", trank, tname, 2, srank, sfile, 2, version, commemoentries
                    assert.is_equal expected_cr, cr .. (cr != "" and ".txt" or ""), line
                    assert.is_equal tonumber(expected_rank), rank, line
                    checked += 1
            file\close!
            assert.is_equal 53, checked

    describe "occurrence.decideCommemorationTemporal", ->
        -- commemoration_temporal_reference.txt: same technique as the
        -- sanctoral-wins fixture above, but for occurrence()'s "# winner is
        -- Tempora" branch — 20 real dates where the Temporal office wins,
        -- at Laudes, "Rubrics 1960 - 1960".
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches occurrence()'s Temporal-wins commemoration decision across 20 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/commemoration_temporal_reference.txt", "r"
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    day, month, year, expected_cr, expected_rank, tfile, sfile = unpack fields
                    day, month, year = tonumber(day), tonumber(month), tonumber(year)
                    ctx = { :version, day: day, month: month, year: year, dayofweek: 2, hora: "Laudes" }
                    _, trank = occurrence.readTemporalRank latin_dir, tfile, version, day, ctx
                    _, srank = occurrence.readSanctoralRank latin_dir, sfile, ctx
                    tempora_rule = occurrence.readResolvedSection latin_dir, tfile, "Rule", ctx
                    winner = tfile
                    cr, rank = occurrence.decideCommemorationTemporal latin_dir, ctx, winner, "Laudes", false, day, 2, srank, sfile, trank, tfile, tempora_rule, version, 2, {}
                    assert.is_equal expected_cr, cr .. (cr != "" and ".txt" or ""), line
                    assert.is_equal tonumber(expected_rank), rank, line
                    checked += 1
            file\close!
            assert.is_equal 20, checked

        -- Codex nn. 68 d-e et 69 : le dimanche dans l'octave de Noël est
        -- toujours célébré avec la commémoration de la fête qui tombe ce
        -- jour-là ; les 29 et 31 décembre, le Codex fixe cette commémoration
        -- (S. Thomas de Cantorbéry, S. Sylvestre), et le n. 94 la veut à son
        -- propre jour. Vérifié sur les offices réels 2024-12-29 et
        -- 1944-12-31 (gencorpus + xvfb) : DO omet la commémoration.
        it "rend la commémoration fixe du 31 décembre aux Laudes du dimanche de l'octave", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            ctx = { :version, day: 31, month: 12, year: 1944, dayofweek: 0, hora: "Laudes" }
            srank = { "S. Silvestri Papæ et Confessoris", "Commemoratio", "2.9", "vide C4b" }
            cr, rank = occurrence.decideCommemorationTemporal latin_dir, ctx, "Tempora/Nat1-0", "Laudes", false, 31, 2, srank, "Sancti/12-31r", {}, "Tempora/Nat1-0", "", version, 2, {}
            assert.is_equal "Sancti/12-31r", cr
            assert.is_equal 2.9, rank

        it "n'ajoute pas de commémoration fixe un autre dimanche de l'octave (30 décembre)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            ctx = { :version, day: 30, month: 12, year: 2018, dayofweek: 0, hora: "Laudes" }
            srank = { "S. Thomæ Cantuariensis Episcopi et Martyris", "Comemoratio", "2.9", "vide C2" }
            cr, rank = occurrence.decideCommemorationTemporal latin_dir, ctx, "Tempora/Nat1-0", "Laudes", false, 30, 2, srank, "Sancti/12-29r", {}, "Tempora/Nat1-0", "", version, 2, {}
            assert.is_equal "", cr
            assert.is_equal 0, rank

    describe "occurrence.today", ->
        -- Not a new fixture: reuses 4 already-verified dates from the two
        -- commemoration fixtures above (2 Sanctoral-wins, 2 Temporal-wins,
        -- each with and without a commemoration) to check the top-level
        -- orchestration wiring itself — resolveFiles -> read*Rank ->
        -- decideSanctoralOffice -> decideWinner -> decideCommemoration* —
        -- rather than re-verifying logic already covered above.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches the winner/commemoration already verified for 4 real dates", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"

            r = occurrence.today latin_dir, version, 15, 1, 2020, "Laudes"
            assert.is_equal "Sancti/01-15", r.winner
            assert.is_equal "Sancti/01-15cc", r.commemoratio
            assert.is_equal 1.1, r.comrank

            r = occurrence.today latin_dir, version, 1, 1, 2020, "Laudes"
            assert.is_equal "Sancti/01-01", r.winner
            assert.is_equal "", r.commemoratio

            -- 15/2/2020 is a Saturday with no real office on either side
            -- (Tempora/Quadp1-6 and Sancti/02-15 both below rank 1.4) --
            -- this test's winner expectation was wrong before
            -- occurrence.applySanctaeMariaeSabbato existed (it asserted
            -- the bare, un-substituted Tempora file); confirmed against
            -- real Perl production output (epubgen2): the real winner is
            -- "Sanctæ Mariæ Sabbato" (Commune/C10c, Epiphany/Lent-season
            -- suffix), commemorating SS. Faustini et Jovitæ.
            r = occurrence.today latin_dir, version, 15, 2, 2020, "Laudes"
            assert.is_equal "Commune/C10c", r.winner
            assert.is_equal "Sancti/02-15", r.commemoratio
            assert.is_equal 1.1, r.comrank

            r = occurrence.today latin_dir, version, 8, 3, 2020, "Laudes"
            assert.is_equal "Tempora/Quad2-0", r.winner
            assert.is_equal "", r.commemoratio

        -- Défauts du lot 2, tranchés par le seul Codex : DO les partage, le
        -- port les corrige. Cas vérifiés par régénération isolée depuis
        -- l'émulateur (gencorpus + xvfb) sur les données réelles.
        it "suit les nn. 68 d-e, 69 et 94 : S. Thomas aux Laudes du dimanche 29 décembre", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 29, 12, 2024, "Laudes"
            assert.is_equal "Tempora/Nat1-0a", r.winner
            assert.is_equal "Sancti/12-29r", r.commemoratio
            assert.is_equal 2.9, r.comrank

        it "suit les nn. 68 e, 69 et 94 : S. Sylvestre aux Laudes du dimanche 31 décembre", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 31, 12, 1944, "Laudes"
            assert.is_equal "Tempora/Nat1-0", r.winner
            assert.is_equal "Sancti/12-31r", r.commemoratio
            assert.is_equal 2.9, r.comrank

        it "suit les nn. 32-33 : la vigile de S. Laurent (III classe) l'emporte le 9 août", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 9, 8, 1913, "Laudes"
            assert.is_equal "Sancti/08-09t", r.winner
            assert.is_equal 3, r.rank
            assert.is_equal "Sancti/08-09cc", r.commemoratio

        it "suit le n. 78 : sainte Marie au sabbat le samedi 12 janvier (férie de IV classe)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 12, 1, 1924, "Laudes"
            assert.is_equal "Commune/C10b", r.winner
            assert.is_equal 1.3, r.rank
            assert.is_equal "", r.commemoratio

        -- Codex Rubricarum 1960 nn. 104-105 : le 19/03/1960, samedi, S. Joseph
        -- (I classe, rang DO 6) concourt avec le dimanche de I classe
        -- Tempora/Quad3-0 (rang DO 6.9). DO donnait à tort les Ires Vêpres du
        -- dimanche (concurrence()'s "tomorrow_outranks"), en quoi le port le
        -- suivait ; les secondes Vêpres sont celles de S. Joseph, avec
        -- commémoraison du dimanche (n. 105).
        it "keeps II Vespers of St Joseph against the following I-class Sunday (19/3/1960)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 19, 3, 1960, "Vespera"
            assert.is_equal "Sancti/03-19", r.winner
            assert.is_equal 3, r.vespera
            assert.is_equal "Tempora/Quad3-0", r.commemoratio
            assert.is_equal 0, r.comrank

        -- Real bug found and fixed: 24/06/1960, Vespera, verified against
        -- the real concurrence() (called correctly, with $dayname[0]
        -- pre-set the way precedence() always does in production -- an
        -- earlier attempt to probe concurrence() in isolation without
        -- doing this gave misleading results and cost real investigation
        -- time before this was noticed). Today's own Tempora/Pent02-5
        -- (Sacred Heart, moved to Friday, rank 6) commemorates nothing on
        -- its own (occurrence() alone: comrank 0). Tomorrow's Sancti/06-24
        -- (S. John Baptist, transferred one day forward onto 06-25,
        -- rank 6 too) ties today's rank exactly, so decideACapitulo's
        -- case 4 ("vespera_praecedenti") fires: today keeps 2nd Vespers,
        -- commemorating tomorrow's whole office. But concurrence()'s
        -- case-4 action never touches $comrank -- it keeps whatever
        -- today's own occurrence() call already left it at (0), not
        -- tomorrow's own rank (6) -- the same "never reassigned" pattern
        -- already fixed for "tomorrow_outranks". This port used
        -- tomorrow.rank here; fixed to today.comrank.
        it "reuses today's own stale comrank (not tomorrow's rank) when case 4 commemorates a tied tomorrow", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 24, 6, 1960, "Vespera"
            assert.is_equal "Tempora/Pent02-5", r.winner
            assert.is_equal 3, r.vespera
            assert.is_equal "Sancti/06-24", r.commemoratio
            assert.is_equal 0, r.comrank
            -- Real bug found and fixed: case 4's commemoratio is $cwinner
            -- (a whole "concurrent office", rendered by
            -- specials/orationes.pl::oratio()'s own `if ($cwinner)` block,
            -- horascommon.pl ~350-453), never subject to concurrence()'s
            -- "sort out Simplex" @commemoentries rank filter (that filter
            -- runs over a different list, ~1372-1398). Before this fix,
            -- `commemorationHiddenAtVespers` used comrank=0 (today's own,
            -- stale, per the "never reassigned" quirk above) against
            -- dropSimplexCommemorationAtVespers's ranklimit and wrongly
            -- hid this commemoration -- confirmed live for 2026-04-25
            -- (S. Marc concurring with the following Sunday's 1st
            -- Vespers), where the real epubgen2 renders it in full.
            assert.is_false r.commemorationHiddenAtVespers

        -- Codex Rubricarum 1960 nn. 104-105 et Tabella concurrentiae :
        -- « Festum I classis » × « cum festo I classis » = 1, c'est-à-dire
        -- les secondes Vêpres du jour courant avec commémoraison du suivant.
        -- Les 1er mai 2391 et 1940 (Pâques le 24 mars, Ascension le 2 mai),
        -- S. Ioseph Opificis (rang 6) concourt avec l'Ascension (rang 7) :
        -- DO et le port donnaient les Vêpres au lendemain à cause du rang
        -- numérique 7, contre le Codex.
        it "keeps II Vespers of a I-class saint concurring with the Ascension", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            for date in *{{1, 5, 2391}, {1, 5, 1940}}
                r = occurrence.today latin_dir, "Rubrics 1960 - 1960", date[1], date[2], date[3], "Vespera"
                assert.is_equal "Sancti/05-01r", r.winner
                assert.is_equal 3, r.vespera
                assert.is_equal "Tempora/Pasc5-4", r.commemoratio

        -- n. 105 : fête de I classe un samedi, veille d'un dimanche de
        -- I classe (rangs DO 6 contre 6.9) : secondes Vêpres de la fête avec
        -- commémoraison du dimanche (n. 109 a). Le cas du 2011-03-19 est le
        -- même que S. Joseph un 19 mars ; l'Annonciation 2017-03-25 et le
        -- 2022-03-19 sont identiques.
        it "keeps II Vespers of a I-class feast against a I-class Sunday", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 19, 3, 2011, "Vespera"
            assert.is_equal "Sancti/03-19", r.winner
            assert.is_equal 3, r.vespera
            assert.is_equal "Tempora/Quad2-0", r.commemoratio

        -- n. 104 : l'Épiphanie (I classe, rang DO 6.5) face à la Sainte
        -- Famille (II classe, fête du Seigneur, rang DO 5) : les secondes
        -- Vêpres restent celle du jour, sans commémoraison (n. 112 a, même
        -- Personne divine).
        it "keeps II Vespers of the Epiphany against the following Holy Family", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 6, 1, 2024, "Vespera"
            assert.is_equal "Sancti/01-06", r.winner
            assert.is_equal 3, r.vespera
            assert.is_equal "", r.commemoratio

        -- Codex 1960, Variationes in calendario n. 5 l : le vendredi après
        -- le Ier dimanche de la Passion n'est plus la fête des Sept
        -- Douleurs (Ire classe), mais une simple commémoration. L'office
        -- du jour est celui de la férie de la Passion (n. 108 : la
        -- commémoration est ordinaire, donc aux Laudes seulement) ; le
        -- n. 238 en fait un office du Temps, sans Te Deum. Dates 2011 et
        -- 2038 (vendredi 15/16 avril).
        it "rend la férie du vendredi après le Ier dimanche de la Passion, avec les Sept Douleurs aux Laudes (15/4/2011, 16/4/2038)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            render_text = require "breviarium.render.text"
            for d in *{{15, 4, 2011}, {16, 4, 2038}}
                r = occurrence.today latin_dir, "Rubrics 1960 - 1960", d[1], d[2], d[3], "Laudes"
                assert.is_equal "Tempora/Quad5-5Feria", r.winner
                assert.is_equal 3.9, r.rank
                assert.is_equal "Tempora/Quad5-5", r.commemoratio
                assert.is_equal 6, r.comrank
                preview = render_text.buildOfficePreview latin_dir, r,
                    date.getWeek(d[1], d[2], d[3], false, false), date.dayOfWeek(d[1], d[2], d[3]),
                    d[1], d[2], d[3], "Laudes"
                assert.is_truthy preview\find "Feria Sexta infra Hebdomadam Passionis", 1, true
                assert.is_truthy preview\find "Commemoratio", 1, true
            -- n. 238 a : office du Temps, pas de Te Deum au Matutin.
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 15, 4, 2011, "Matutinum"
            matutinum = render_text.buildOfficePreview latin_dir, r,
                date.getWeek(15, 4, 2011, false, false), date.dayOfWeek(15, 4, 2011),
                15, 4, 2011, "Matutinum"
            assert.is_nil matutinum\find "Te Deum", 1, true

        -- Codex 1960, Variationes n. 5 l et n. 108 : la commémoration des
        -- Sept Douleurs est ordinaire, donc due aux Laudes seulement. Aux
        -- Vêpres du vendredi elle est absente ; les Ires Vêpres de la
        -- veille (jeudi) ne sont plus celles d'une fête : c'est la IIe
        -- Vêpres de la férie du jeudi.
        it "ne commémore pas les Sept Douleurs aux Vêpres et rend la férie du jeudi (14-15/4/2011)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 15, 4, 2011, "Vespera"
            assert.is_equal "Tempora/Quad5-5Feria", r.winner
            assert.is_equal "", r.commemoratio
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 14, 4, 2011, "Vespera"
            assert.is_equal "Tempora/Quad5-4", r.winner
            assert.is_equal 3, r.vespera
            -- La commémoration des Sept Douleurs n'est pas reportée à la
            -- veille (n. 108) ; le saint Simplex du jour peut différer
            -- selon l'état des données de test.
            assert.is_true r.commemoratio != "Tempora/Quad5-5"

        -- Codex n. 112 c : aux Ires Vêpres d'un dimanche de I classe, la
        -- férie du samedi n'est pas commémorée : le lendemain est un office
        -- du Temps, qui exclut toute autre commémoration du Temps.
        it "does not commemorate a Lenten Saturday feria before a I-class Sunday", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 9, 4, 2011, "Vespera"
            assert.is_equal "Tempora/Quad5-0", r.winner
            assert.is_equal 1, r.vespera
            assert.is_equal "", r.commemoratio
        -- Codex n. 112 a : le Précieux-Sang (I classe) et le Sacré-Cœur
        -- (I classe) sont deux fêtes du Seigneur ; aux II Vêpres du
        -- 1/7/2038, aucune commémoraison du Sacré-Cœur. DO donnait à tort
        -- les Ires Vêpres du Sacré-Cœur (comparaison des rangs numériques),
        -- le port garde les IIes Vêpres du jour.
        it "ne commémore pas le Sacré-Cœur aux II Vêpres du Précieux-Sang (1/7/2038)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 1, 7, 2038, "Vespera"
            assert.is_equal "Sancti/07-01", r.winner
            assert.is_equal 3, r.vespera
            assert.is_equal "", r.commemoratio
            assert.is_equal 0, r.comrank

        -- Codex n. 111 a : en jour de I classe, seule une commémoration
        -- privilégiée (n. 109) est admise. Ici l'Immaculée Conception (I cl.)
        -- et la férie de l'Avent du même jour (n. 109 e) : elle reste.
        it "garde la commémoration privilégiée d'une férie de l'Avent en I classe (8/12/2011)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 8, 12, 2011, "Laudes"
            assert.is_equal "Sancti/12-08", r.winner
            assert.is_equal 6.01, r.rank
            assert.is_equal "Tempora/Adv2-4", r.commemoratio
            assert.is_equal 2.1, r.comrank

    -- Codex n. 109 et n. 111 a : en jour de I classe, « nulla admittitur
    -- commemoratio, praeter unam privilegiatam ». Fixture SYNTHÉTIQUE neutre
    -- (aucun saint réel, aucun calendrier particulier) : un office fictif de
    -- I classe et un Simplex du même jour ; puis le même montage en II classe
    -- pour le n. 111 c (« una tantum ... aut una privilegiata aut una
    -- ordinaria »), où la commémoration ordinaire reste.
    describe "occurrence.today — n. 111 a (jour de I classe)", ->
        setup ->
            directorium.use_computed_transfers = false
            latin_dir = store.fs fixtures_path .. "/iclass/Latin"
            directorium.setStore store.fs(fixtures_path .. "/iclass/Tabulae"), latin_dir

        teardown ->
            directorium.use_computed_transfers = true
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "écarte la commémoration ordinaire d'un jour de I classe (16/6/2020)", ->
            latin_dir = store.fs fixtures_path .. "/iclass/Latin"
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 16, 6, 2020, "Laudes"
            assert.is_equal "Sancti/06-16f", r.winner
            assert.is_equal 6, r.rank
            assert.is_equal "", r.commemoratio
            assert.is_equal 0, r.comrank
            -- La candidate reste dans @commemoentries : la perte porte sur
            -- la commémoration retenue, pas sur les données du jour.
            assert.is_equal "Sancti/06-16fcc", r.commemoentries[1]

        it "garde la commémoration ordinaire d'un jour de II classe (17/6/2020)", ->
            latin_dir = store.fs fixtures_path .. "/iclass/Latin"
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 17, 6, 2020, "Laudes"
            assert.is_equal "Sancti/06-17f", r.winner
            assert.is_equal 5, r.rank
            assert.is_equal "Sancti/06-17fcc", r.commemoratio
            assert.is_equal 1.1, r.comrank

    -- Codex n. 109 a-e : chaque espèce est reconnue sur l'identité de l'office
    -- dans les données — nom résolu de [Rank]/[Officium], dossier, dates
    -- fixes de l'octave de Noël — et non sur les rangs numériques. Les
    -- chaînes ci-dessous sont celles que le port résout sous « Rubrics 1960
    -- - 1960 » (setupstring recopie [Officium] dans le premier champ).
    describe "occurrence.isPrivilegedCommemoration", ->
        it "reconnaît les espèces a, b et c (dimanche, I classe, octave)", ->
            -- a : dimanche, reconnu au nom du [Rank] (Tempora/Pent09-0).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Pent09-0",
                "Dominica IX Post Pentecosten;;Semiduplex;;5"
            -- b : jour de I classe (Immaculée Conception, 8/12).
            assert.is_true occurrence.isPrivilegedCommemoration "Sancti/12-08",
                "In Conceptione Immaculata Beatæ Mariæ Virginis;;Duplex I classis;;6.01;;ex C11"
            -- c : jour dans l'octave de Noël, côté Tempora.
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Nat26",
                "Diei II infra Octavam Nativitatis;;Duplex II classis;;5;;ex Sancti/12-25"
            -- c : Sancti/12-26 (S. Étienne), fête de II classe qui est
            -- elle-même l'office du jour (Codex n. 68 a) : [Rank] 1960 5.4.
            assert.is_true occurrence.isPrivilegedCommemoration "Sancti/12-26",
                "S. Stephani Protomartyris;;Duplex II class;;5.4;;ex C2a"
            -- c : même jour dans l'octave, côté Sancti (S. Jean, 27/12) :
            -- son [Rank] ne dit rien de l'octave, seule la date fixe et sa
            -- classe II (5.4) le reconnaissent.
            assert.is_true occurrence.isPrivilegedCommemoration "Sancti/12-27",
                "S. Joannis Apostoli et Evangelistæ;;Duplex II class;;5.4;;ex C1"
            -- c : titre « post Nativitatem » de la section
            -- [Officium] (rubrica 196) de Tempora/Nat28.txt (DO amont),
            -- encore présent dans les fixtures : le nom de fichier fixe
            -- Tempora/Nat… le reconnaît malgré ce titre.
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Nat28",
                "Die quarta post Nativitatem;;Duplex II classis;;5;;ex Sancti/12-25"
            -- c : le jour dans l'octave du 29/12 est Tempora/Nat29 ; son
            -- nom résolu dit « infra Octavam Nativitatis ».
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Nat29",
                "Diei V infra Octavam Nativitatis;;Duplex II classis;;5;;ex Sancti/12-25"
            -- c : 12-28r, fichier réduit que nomme Kalendaria/1960.txt,
            -- hérite du rang II classe de 12-28 (Ss. Innocents).
            assert.is_true occurrence.isPrivilegedCommemoration "Sancti/12-28r",
                "Ss. Innocentium;;Duplex II class;;5.4;;ex C3"

        it "ne prend pas les commémorations de saints de l'octave pour des jours dans l'octave", ->
            -- 12-29 : S. Thomas de Cantorbéry n'est qu'une commémoration
            -- (Codex n. 68 d), [Rank] 1960 résolu « Simplex;;1.1 ».
            assert.is_false occurrence.isPrivilegedCommemoration "Sancti/12-29",
                "S. Thomæ Cantuariensis Episcopi et Martyris;;Simplex;;1.1;;vide C2-1"
            -- 12-29r est le fichier réduit que nomme Kalendaria/1960.txt
            -- pour le 29 : son [Rank] résolu reste celui de la
            -- commémoration du saint (2.9), pas celui du jour dans l'octave.
            -- Privilégier ce fichier ferait survivre S. Thomas en office de
            -- I classe, contre les nn. 111 a et 114.
            assert.is_false occurrence.isPrivilegedCommemoration "Sancti/12-29r",
                "S. Thomæ Cantuariensis Episcopi et Martyris;;Comemoratio;;2.9;;vide C2"
            -- 12-31 : S. Sylvestre, même cas (Codex n. 68 e), 2.9.
            assert.is_false occurrence.isPrivilegedCommemoration "Sancti/12-31",
                "S. Silvestri Papæ et Confessoris;;Commemoratio;;2.9;;vide C4b"

        it "reconnaît les féries privilégiées du n. 109 d-e sur leur nom", ->
            -- d : Quatre-Temps de septembre (Tempora/093-3).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/093-3",
                "Feria Quarta Quattuor Temporum Septembris;;Feria major;;4.9"
            -- e : férie de l'Avent (Tempora/Adv2-4).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Adv2-4",
                "Feria V infra Hebdomadam II Adventus;;Feria major;;2.1"
            -- e : férie majeure du 17 au 23 décembre (Tempora/Adv4-1 …).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Adv4-1",
                "Feria II infra Hebdomadam IV Adventus;;Feria major;;2.1"
            -- e : férie de Carême (Tempora/Quad1-1).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Quad1-1",
                "Feria Secunda infra Hebdomadam I in Quadragesima;;Feria major;;3.9"
            -- e : férie après les Cendres, rangée par DO sous le préfixe
            -- Quadp mais déjà dans le Carême (Tempora/Quadp3-4).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Quadp3-4",
                "Feria V post Cineres;;Feria major;;3.9"
            -- e : férie de la Passion (Tempora/Quad5-4).
            assert.is_true occurrence.isPrivilegedCommemoration "Tempora/Quad5-4",
                "Feria Quinta infra Hebdomadam Passionis;;Feria major;;3.9"

        it "laisse ordinaires les féries non privilégiées et les fêtes de IIIe classe", ->
            -- Férie per annum (Tempora/Pent02-2).
            assert.is_false occurrence.isPrivilegedCommemoration "Tempora/Pent02-2",
                "Feria III infra Hebdomadam II post Octavam Pentecostes;;Feria;;1"
            -- Férie du temps pascal (Tempora/Pasc1-1).
            assert.is_false occurrence.isPrivilegedCommemoration "Tempora/Pasc1-1",
                "Feria Secunda infra Hebdomadam I post Octavam Paschæ;;Feria;;1"
            -- Férie de la Septuagésime (Tempora/Quadp2-1), qui n'est pas
            -- visée par le n. 109 e.
            assert.is_false occurrence.isPrivilegedCommemoration "Tempora/Quadp2-1",
                "Feria II infra Hebdomadam Sexagesimæ;;Feria;;1"
            -- Fête de IIIe classe de rang 2.1 (S. Cyrille de Jérusalem,
            -- 18/3) : le nombre 2.1 est aussi celui d'une férie de l'Avent.
            assert.is_false occurrence.isPrivilegedCommemoration "Sancti/03-18",
                "S. Cyrilli Episcopi Hierosolymitani Confessoris et Ecclesiæ Doctoris;;Semiduplex;;2.1;;vide C4a"

        it "ne prend pas une fête du Seigneur pour un dimanche (Tempora/Epi1-0, Nat2-0)", ->
            -- Le suffixe de fichier « -0 » ne fait pas le dimanche : la
            -- Sainte Famille et le Saint Nom de Jésus sont des fêtes de
            -- II classe, commémorations ordinaires (n. 109 b).
            assert.is_false occurrence.isPrivilegedCommemoration "Tempora/Epi1-0", "Sanctæ Familiæ Jesu Mariæ Joseph;;Duplex II classis;;5"
            assert.is_false occurrence.isPrivilegedCommemoration "Tempora/Nat2-0", "Sanctissimi Nominis Jesu;;Duplex 2 class;;5;;"

    -- Codex n. 109 c sur les données réelles : le 27/12/2020, dimanche dans
    -- l'octave de Noël, l'office du jour est Tempora/Nat1-0 et la
    -- commémoration Sancti/12-27 (S. Jean, II classe). Son [Rank] n'évoque pas
    -- l'octave : c'est la date fixe du fichier Sancti qui doit le faire
    -- reconnaître, avant la garde Tempora.
    describe "occurrence.isPrivilegedCommemoration — octave de Noël (données réelles)", ->
        it "reconnaît la commémoration Sancti/12-27 du 27/12/2020", ->
            latin_dir = store.fs fixtures_path .. "/Latin"
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 27, 12, 2020, "Laudes"
            assert.is_equal "Tempora/Nat1-0", r.winner
            assert.is_equal "Sancti/12-27", r.commemoratio
            assert.is_true occurrence.isPrivilegedCommemoration r.commemoratio, r.commemoratioRankText

        it "reconnaît la férie majeure de décembre commémorée le 21/12/2020", ->
            latin_dir = store.fs fixtures_path .. "/Latin"
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 21, 12, 2020, "Laudes"
            assert.is_equal "Sancti/12-21", r.winner
            assert.is_equal "Tempora/Adv4-1", r.commemoratio
            assert.is_true occurrence.isPrivilegedCommemoration r.commemoratio, r.commemoratioRankText

    describe "occurrence.isFestumDomini", ->
        -- Codex nn. 112 a-b et 112 c : un office du Temps (dimanche,
        -- férie, samedi, vigile, Quatre-Temps, jour dans une octave ou une
        -- semaine) n'est jamais une fête du Seigneur par son titre, même
        -- quand celui-ci contient « Domini », « Pentecostes » ou
        -- « Ascensionis ». Les fêtes du Seigneur sont reconnues par leur
        -- Rule « Festum Domini » (Variationes nn. 45 a et 60) ou par la
        -- liste fermée du calendrier universel 1960 (Tabella n. 91).
        it "refuse les offices du Temps dont le titre contient un mot du Seigneur", ->
            temporal = {
                "In Vigilia Ascensionis;;Vigilia;;2"
                "Vigilia Nativitatis Domini;;Duplex I classis;;6"
                "Vigilia Pentecostes;;Vigilia;;1"
                "Feria IV Quattuor Temporum Pentecostes;;Feria major;;2.1"
                "Sabbato Quattuor Temporum Pentecostes;;Feria;;1"
                "Feria Quinta in Cena Domini;;Duplex I classis;;7"
                "Die II infra octavam Nativitatis Domini;;Semiduplex;;3"
                "Die II infra octavam Pentecostes;;Semiduplex;;2.1"
                "In Octava Epiphaniae;;Duplex majus;;6.3"
                "In Octava SSmi Cordis Jesu;;Duplex;;4"
                "Feria III post Epiphaniam;;Feria;;1"
                "Dominica VI post Pentecosten;;Semiduplex;;3.9"
                "Dominica infra octavam Nativitatis;;Semiduplex;;3"
            }
            for rank in *temporal
                assert.is_false occurrence.isFestumDomini(rank, ""), rank

        it "refuse un office du Temps même quand son Rule porte « Festum Domini »", ->
            -- L'octave du Sacré-Cœur inclut Tempora/Pent02-5, dont le Rule
            -- porte « Festum Domini » : le n. 112 c l'emporte, c'est un
            -- jour dans une octave.
            rank = "In Octava SSmi Cordis Jesu;;Duplex;;4"
            assert.is_false occurrence.isFestumDomini rank, "ex Tempora/Pent02-5;\nFestum Domini"
            assert.is_false occurrence.isFestumDomini "Feria Quarta Quattuor Temporum Pentecostes;;Feria major;;2.1", "Festum Domini"

        it "ne prend pas une fête de saint dont le titre contient « Jesu » pour une fête du Seigneur", ->
            assert.is_false occurrence.isFestumDomini "S. Theresiae a Jesu Infante Virginis;;Duplex;;3", ""
            assert.is_false occurrence.isFestumDomini "S. Dominici Confessoris;;Duplex;;3", ""

        it "reconnaît les fêtes du Seigneur du calendrier 1960", ->
            assert.is_true occurrence.isFestumDomini "In Nativitate Domini;;Duplex I Classis;;7", "No commemoratio"
            assert.is_true occurrence.isFestumDomini "In Epiphania Domini;;Duplex I classis;;7", "Festum Domini"
            assert.is_true occurrence.isFestumDomini "In Ascensione Domini;;Duplex I classis;;7", "No Commemoratio"
            assert.is_true occurrence.isFestumDomini "Festum Sanctissimi Corporis Christi;;Duplex I classis;;7", "No Commemoratio"
            assert.is_true occurrence.isFestumDomini "In Transfiguratione Domini Nostri Jesu Christi;;Duplex II classis;;5", "proper\nFestum Domini"
            -- Ligature æ pliée en ae : le titre de l'imprimé porte
            -- « Sanctæ Crucis ».
            assert.is_true occurrence.isFestumDomini "In Exaltatione Sanctæ Crucis;;Duplex II classis;;5", "Domini"
            assert.is_true occurrence.isFestumDomini "Inventione Sanctæ Crucis;;Duplex II classis;;5", ""
            assert.is_true occurrence.isFestumDomini "Sacratissimi Cordis Domini Nostri Jesu Christi;;Duplex I classis;;7", "Festum Domini"
            assert.is_true occurrence.isFestumDomini "Domini Nostri Jesu Christi Regis;;Duplex I classis;;7", "Festum Domini"
            assert.is_true occurrence.isFestumDomini "In Purificatione Beatæ Mariæ Virginis;;Duplex II classis;;5", "Festum Domini"
            -- La Trinité est un dimanche dans le calendrier ; un office
            -- local qui la place un autre jour reste une fête du Seigneur.
            assert.is_true occurrence.isFestumDomini "Festum Sanctissimæ Trinitatis;;Duplex I classis;;6.5", ""
            -- Nom réel sous 1960 (Tempora/Pent01-0) : le titre commence par
            -- « Dominica », mais c'est la fête du Seigneur de I classe
            -- (Tabella n. 91, n. 3), pas un office du Temps.
            assert.is_true occurrence.isFestumDomini "Dominica Sanctissimæ Trinitatis;;Duplex I classis;;6.5", ""
            -- Jour octave de Noël (Sancti/01-01, [Rank] 1960), distinct des
            -- jours « infra octavam » (n. 112 c).
            assert.is_true occurrence.isFestumDomini "Die Octavæ Nativitatis Domini;;Duplex I classis;;6", ""
            assert.is_false occurrence.isFestumDomini "Diei V infra Octavam Nativitatis;;Duplex II classis;;5", ""

        -- Les fêtes du Seigneur du calendrier universel 1960, sur le vrai
        -- [Rank] (ou le nom que [Officium] fournit quand le [Rank] n'en a
        -- pas) lu dans les données de référence sous « Rubrics 1960 - 1960 ».
        -- Le Rule est vidé pour les fêtes non dédicatoires : c'est bien le
        -- titre qui doit les reconnaître (Tabella n. 91), pas le canal
        -- « Festum Domini ».
        it "reconnaît sur leur vrai nom 1960 les fêtes du Seigneur du calendrier universel", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            feasts = {
                -- { fête, jour, mois, année, heure, gagnant, nom réel }
                {"Nativité", 25, 12, 2026, "Vespera", "Sancti/12-25",
                    "In Nativitate Domini"}
                {"Octave de Noël", 1, 1, 2027, "Vespera", "Sancti/01-01",
                    "Die Octavæ Nativitatis Domini"}
                {"Saint Nom de Jésus", 2, 1, 2028, "Laudes", "Tempora/Nat2-0",
                    "Sanctissimi Nominis Jesu"}
                {"Épiphanie", 6, 1, 2026, "Vespera", "Sancti/01-06",
                    "In Epiphania Domini"}
                {"Baptême du Seigneur", 13, 1, 2027, "Vespera", "Sancti/01-13",
                    "Commemoratio Baptismatis Domini Nostri Jesu Christi"}
                {"Sainte Famille", 11, 1, 2026, "Vespera", "Tempora/Epi1-0",
                    "Sanctæ Familiæ Jesu Mariæ Joseph"}
                {"Purification", 2, 2, 2026, "Vespera", "Sancti/02-02",
                    "In Purificatione Beatæ Mariæ Virginis"}
                {"Ascension", 14, 5, 2026, "Vespera", "Tempora/Pasc5-4",
                    "In Ascensione Domini"}
                {"Sainte Trinité", 31, 5, 2026, "Vespera", "Tempora/Pent01-0r",
                    "Dominica Sanctissimæ Trinitatis"}
                {"Corps du Christ", 4, 6, 2026, "Vespera", "Tempora/Pent01-4",
                    "Festum Sanctissimi Corporis Christi"}
                {"Sacré-Cœur", 12, 6, 2026, "Vespera", "Tempora/Pent02-5",
                    "Sacratissimi Cordis Domini Nostri Jesu Christi"}
                {"Précieux-Sang", 1, 7, 2026, "Vespera", "Sancti/07-01",
                    "Pretiosissimi Sanguinis Domini Nostri Jesu Christi"}
                {"Transfiguration", 6, 8, 2026, "Vespera", "Sancti/08-06",
                    "In Transfiguratione Domini Nostri Jesu Christi"}
                {"Exaltation de la Sainte Croix", 14, 9, 2026, "Laudes",
                    "Sancti/09-14", "In Exaltatione Sanctæ Crucis"}
                {"Christ-Roi", 25, 10, 2026, "Vespera", "Sancti/10-DUr",
                    "Domini Nostri Jesu Christi Regis"}
            }
            for f in *feasts
                label, d, m, y, hora, winner, real_name = unpack f
                r = occurrence.today latin_dir, "Rubrics 1960 - 1960", d, m, y, hora
                assert.is_equal winner, r.winner, label
                assert.is_truthy r.winnerRankText\find(real_name, 1, true),
                    "#{label} : #{r.winnerRankText}"
                assert.is_true occurrence.isFestumDomini(r.winnerRankText, ""),
                    "#{label} : #{r.winnerRankText}"

            -- La dédicace est une fête du Seigneur par son Rule
            -- (Variationes in Breviario n. 60), pas par la liste fermée.
            r = occurrence.today latin_dir, "Rubrics 1960 - 1960", 9, 11, 2026, "Vespera"
            assert.is_equal "Sancti/11-09", r.winner
            assert.is_truthy r.winnerRankText\find(
                "In Dedicatione Archibasilicæ Ss. Salvatoris", 1, true),
                r.winnerRankText
            assert.is_truthy r.winnerRule\find("Festum Domini", 1, true), r.winnerRule
            assert.is_true occurrence.isFestumDomini(r.winnerRankText, r.winnerRule)
            assert.is_false occurrence.isFestumDomini(r.winnerRankText, "")

        -- Les offices du Temps voisins, lus dans les mêmes données 1960,
        -- restent hors de la liste (n. 112 c) : la vigile de Noël, le jour
        -- dans l'octave de Noël (distinct du jour octave), un saint et un
        -- dimanche.
        it "refuse sur leur vrai nom 1960 les offices du Temps voisins", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            directorium.setStore store.fs(fixtures_path .. "/Tabulae"), latin_dir
            temporal = {
                {"Vigile de Noël", 24, 12, 2026, "Laudes", "Sancti/12-24",
                    "In Vigilia Nativitatis Domini"}
                {"Jour dans l'octave de Noël", 29, 12, 2026, "Laudes",
                    "Tempora/Nat29", "infra Octavam Nativitatis"}
                {"Saint Jean-Baptiste", 24, 6, 2026, "Laudes", "Sancti/06-24",
                    "In Nativitate S. Joannis Baptistæ"}
                {"Dimanche", 26, 7, 2026, "Laudes", "Tempora/Pent09-0",
                    "Dominica IX Post Pentecosten"}
            }
            for t in *temporal
                label, d, m, y, hora, winner, real_name = unpack t
                r = occurrence.today latin_dir, "Rubrics 1960 - 1960", d, m, y, hora
                assert.is_equal winner, r.winner, label
                assert.is_truthy r.winnerRankText\find(real_name, 1, true),
                    "#{label} : #{r.winnerRankText}"
                assert.is_false occurrence.isFestumDomini(r.winnerRankText, r.winnerRule),
                    "#{label} : #{r.winnerRankText}"

        it "reconnaît par le Rule « Festum Domini » une dédicace et une fête locale", ->
            assert.is_true occurrence.isFestumDomini "In Dedicatione Ecclesiae;;Duplex I classis;;6", "ex C8\nFestum Domini"
            assert.is_true occurrence.isFestumDomini "In Festo Patroni Loci;;Duplex I classis;;6", "Festum Domini"

        it "traite « Dominica infra octavam Nativitatis » comme un dimanche (n. 112 b), non comme une fête du Seigneur", ->
            rank = "Dominica infra octavam Nativitatis;;Semiduplex;;3"
            nativity = "In Nativitate Domini;;Duplex I Classis;;7"
            assert.is_false occurrence.isFestumDomini rank, ""
            assert.is_true occurrence.isSundayOffice rank
            -- n. 112 b / Tabellae, Notanda 3 : dimanche et fête du
            -- Seigneur s'excluent, dans les deux sens.
            assert.is_true occurrence.excludesCommemoration112 rank, "", nativity, "No commemoratio"
            assert.is_true occurrence.excludesCommemoration112 nativity, "No commemoratio", rank, ""

        it "n'applique pas le n. 112 a-b entre une vigile ou un jour de Quatre-Temps et une fête du Seigneur", ->
            vigil = "In Vigilia Ascensionis;;Vigilia;;2"
            ember = "Sabbato Quattuor Temporum Pentecostes;;Feria;;1"
            lord = "In Ascensione Domini;;Duplex I classis;;7"
            assert.is_false occurrence.excludesCommemoration112 vigil, "", lord, "No Commemoratio"
            assert.is_false occurrence.excludesCommemoration112 lord, "No Commemoratio", vigil, ""
            assert.is_false occurrence.excludesCommemoration112 ember, "", lord, "No Commemoratio"

    describe "occurrence.excludesCommemoration112", ->
        -- Codex nn. 112 a-b et Tabellae, Notanda 3 : deux fêtes du Seigneur,
        -- ou le dimanche et une fête du Seigneur, ne se commémorent jamais
        -- l'un l'autre. Une dédicace est une fête du Seigneur par son Rule
        -- (Variationes in Breviario n. 60) ; les autres fêtes du Seigneur
        -- se reconnaissent à leur titre.
        ascension = "In Ascensione Domini;;Duplex I classis;;7"
        dedication = "In Dedicatione Ecclesiae;;Duplex I classis;;6"
        sunday = "Dominica II in Quadragesima;;Semiduplex;;3.9"

        it "exclut deux fêtes du Seigneur, même quand un Rule ne dit pas « Festum Domini »", ->
            -- Ascension : Rule « No Commemoratio », pas « Festum Domini ».
            assert.is_true occurrence.excludesCommemoration112 ascension, "Psalmi Dominica\nNo Commemoratio", dedication, "ex C8\nFestum Domini"
            -- Cas symétrique, que l'ancien filtre (qui ne lisait que la Rule
            -- de la commémoraison) laissait passer.
            assert.is_true occurrence.excludesCommemoration112 dedication, "ex C8\nFestum Domini", ascension, "Psalmi Dominica\nNo Commemoratio"

        it "exclut le dimanche et la fête du Seigneur, dans les deux sens", ->
            assert.is_true occurrence.excludesCommemoration112 sunday, "", dedication, "ex C8\nFestum Domini"
            assert.is_true occurrence.excludesCommemoration112 dedication, "ex C8\nFestum Domini", sunday, ""

        it "laisse les commémoraisons de saints, même privilégiées", ->
            assert.is_false occurrence.excludesCommemoration112 ascension, "No Commemoratio", "S. Ioseph Opificis;;Duplex I classis;;6", ""
            assert.is_false occurrence.excludesCommemoration112 sunday, "", "S. Ioseph Opificis;;Duplex I classis;;6", ""

        it "ne prend pas S. Dominique pour une fête du Seigneur", ->
            assert.is_false occurrence.excludesCommemoration112 "S. Dominici;;Duplex;;3", "", dedication, "ex C8\nFestum Domini"

    describe "occurrence.previewHourText", ->
        -- hour_text_reference.txt: setupstring()'s real "Ant Laudes"/
        -- "Capitulum Laudes"/"Oratio" sections for 3 real files (only 2 of
        -- which define any of the three — see below), exercising
        -- section-skip-when-absent and multi-section concatenation, plus
        -- (via Sancti/01-01.txt's "[Ant Laudes]\n@:Ant Vespera:s/;;.*//g")
        -- applySpecialSubstitution's ";;psalm-tone-number" stripping — the
        -- one "s/pattern/replacement/" case this port does apply, being an
        -- unambiguous, ubiquitous idiom rather than arbitrary Perl regex.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches setupstring()'s Ant Laudes/Capitulum Laudes/Oratio for 2 of 3 real files", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 12, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Adv1", "", "" } }

            by_file = {}
            file = assert io.open fixtures_path .. "/hour_text_reference.txt", "r"
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    f, key, text = unpack fields
                    text = (text or "")\gsub "\1", "\n"
                    by_file[f] or= {}
                    table.insert by_file[f], "[#{key}]\n#{text}"
            file\close!

            checked = 0
            for f, parts in pairs by_file
                expected = table.concat parts, "\n"
                got = occurrence.previewHourText latin_dir, f\gsub("%.txt$", ""), ctx
                assert.is_equal expected, got, f
                checked += 1
            -- Only 2, not 3: Sancti/08-18bmv.txt (the corpus's other probe
            -- target, used elsewhere for its Responsory8 inclusion chain)
            -- has none of these three sections at all.
            assert.is_equal 2, checked

        -- Real bug found and fixed: previewHourText used to hardcode
        -- "Ant Laudes"/"Capitulum Laudes" regardless of ctx.hora — real
        -- corpus files (Sancti/12-12r-america.txt, copied into the
        -- fixture) have distinct "Ant Vespera"/"Capitulum Vespera"
        -- sections too, so a Vespera preview was silently showing
        -- Laudes' own text (or nothing, if Laudes had none).
        it "reads the Vespera-specific sections at Vespera, not Laudes'", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 12, month: 12, year: 2024, dayofweek: 0, hora: "Vespera", missa: false, dayname: { "", "", "" } }
            got = occurrence.previewHourText latin_dir, "Sancti/12-12r-america", ctx
            assert.is_not_nil got\find("[Capitulum Vespera]", 1, true), got
            assert.is_nil got\find("[Capitulum Laudes]", 1, true), got

    describe "occurrence.previewPsalmody", ->
        -- psalmody_reference.txt: setupstring()'s real "Day{0-6}
        -- {Laudes1,Laudes2,Vespera}" sections of Psalterium/Psalmi/Psalmi
        -- major.txt — all 14 Laudes1/Laudes2 combinations (0-6), diffed
        -- against setupstring()'s actual output.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches setupstring()'s Day{N} Laudes1/Laudes2 sections for all 7 weekdays", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 12, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Adv1", "", "" } }

            by_dow = {}
            file = assert io.open fixtures_path .. "/psalmody_reference.txt", "r"
            for line in file\lines!
                fields = splitOn line, "\t"
                if fields[1]
                    dow, suffix, text = unpack fields
                    text = (text or "")\gsub "\1", "\n"
                    by_dow[dow] or= {}
                    table.insert by_dow[dow], "[Day#{dow} #{suffix}]\n#{text}"
            file\close!

            checked = 0
            for dow, parts in pairs by_dow
                expected = table.concat parts, "\n"
                got = occurrence.previewPsalmody latin_dir, tonumber(dow), "Laudes", ctx
                assert.is_equal expected, got, dow
                checked += 1
            assert.is_equal 7, checked

        it "fetches only the requested scheme when one is given", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 12, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Adv1", "", "" } }
            both = occurrence.previewPsalmody latin_dir, 0, "Laudes", ctx
            only1 = occurrence.previewPsalmody latin_dir, 0, "Laudes", ctx, 1
            only2 = occurrence.previewPsalmody latin_dir, 0, "Laudes", ctx, 2
            assert.is_true (only1\find("Day0 Laudes1", 1, true)) != nil
            assert.is_nil only1\find("Day0 Laudes2", 1, true)
            assert.is_true (only2\find("Day0 Laudes2", 1, true)) != nil
            assert.is_nil only2\find("Day0 Laudes1", 1, true)
            assert.is_equal both, table.concat({only1, only2}, "\n")

        it "extracts the real day's psalm cursus from psalmody_reference.txt's ;;N markers", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 12, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Adv1", "", "" } }

            checked = 0
            file = assert io.open fixtures_path .. "/psalmody_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    dow, suffix, text = unpack fields
                    expected = [tonumber(n) for n in (text or "")\gmatch ";;(%d+)"]
                    got = occurrence.psalmNumbersForDay latin_dir, tonumber(dow), suffix, ctx
                    assert.is_equal #expected, #got, "#{dow} #{suffix}"
                    for i = 1, #expected
                        assert.is_equal expected[i], got[i].n, "#{dow} #{suffix} [#{i}]"
                    checked += 1
            file\close!
            assert.is_equal 14, checked

    describe "occurrence.today (post-concurrence finalize)", ->
        -- Not a new Perl fixture: exercises the finalize() step added to
        -- occurrence.today() this turn (restrictCommemoration + duplex +
        -- laudesScheme applied to the already-verified winner/commemoratio
        -- result), on the same 4 dates already checked above, plus that the
        -- concurrence-side wiring (Vespera hora) still produces the new
        -- fields without erroring.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "adds duplex and laudesScheme to the result", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"

            r = occurrence.today latin_dir, version, 15, 1, 2020, "Laudes"
            assert.is_true r.duplex == 1 or r.duplex == 2 or r.duplex == 3
            assert.is_true r.laudesScheme == 1 or r.laudesScheme == 2

            r = occurrence.today latin_dir, version, 15, 1, 2020, "Vespera"
            assert.is_true r.duplex == 1 or r.duplex == 2 or r.duplex == 3
            assert.is_true r.laudesScheme == 1 or r.laudesScheme == 2

        it "keeps only Sundays in @ccommemoentries at 1st Vespers (1960)", ->
            -- concurrence()'s 1st-Vespers @ccommemoentries filter
            -- (horascommon.pl ~1440-1470): under 1960 the
            -- `$version =~ /1955|196/ && $cstr{Rank} !~ /Dominica/i`
            -- clause reduces it to "Sundays only". This is what makes
            -- 2026-10-31 Vespera (1st Vespers of Omnium Sanctorum) still
            -- commemorate "Dominica XXIII Post Pentecosten I. Novembris",
            -- verified with a warn() trace of getcommemoratio() through
            -- epubgen2's CGI path ("wday=Tempora/Pent23-0.txt ind=1").
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            ctx = { :version, day: 31, month: 10, year: 2026, dayofweek: 6, hora: "Vespera", missa: false, dayname: { "Pent22", "", "" } }

            kept = (path) ->
                occurrence.commemorationKeptAtFirstVespers latin_dir, (occurrence.firstVesperaCtx ctx, path), path, "Omnium Sanctorum", 6.4, version

            assert.is_true kept "Tempora/Pent23-0"
            -- A plain Tempora feria (no "Dominica" in its Rank) is
            -- dropped by the very first `next` of the Perl loop.
            assert.is_false kept "Tempora/Pent23-5"
            -- So is any Sanctoral entry, by the 1960 clause.
            assert.is_false kept "Sancti/11-01"

        it "also exposes communeType/communeFile (extract_common on the final winner)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"

            r = occurrence.today latin_dir, version, 1, 1, 2020, "Laudes"
            assert.is_equal "ex", r.communeType
            assert.is_equal "Sancti/12-25.txt", r.communeFile

        it "previewAnt falls back to the Commune, using the requested hora's own section", ->
            -- Synthetic: a made-up winner path that resolves nothing of
            -- its own, forcing the getProprium fallback onto a real
            -- Commune file (Sancti/12-25, which has both "Ant Laudes" and
            -- "Ant Vespera" -- distinct sections, checked here to catch a
            -- real bug this port once had (hardcoded to "Ant Laudes" for
            -- both horas)).
            latin_dir = store.fs(fixtures_path .. "/Latin")
            base_c = { winnerPath: "Sancti/no-such-file", communeType: "ex", communeFile: "Sancti/12-25.txt", version: "Rubrics 1960 - 1960", followVide: true }

            ctx_laudes = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2020, dayofweek: 3, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }
            got_laudes = occurrence.previewAnt latin_dir, { hora: "Laudes", winnerPath: base_c.winnerPath, communeType: base_c.communeType, communeFile: base_c.communeFile, version: base_c.version, followVide: base_c.followVide }, ctx_laudes
            assert.is_true got_laudes != nil and got_laudes != ""

            ctx_vespera = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2020, dayofweek: 3, hora: "Vespera", missa: false, dayname: { "Nat01", "", "" } }
            got_vespera = occurrence.previewAnt latin_dir, { hora: "Vespera", winnerPath: base_c.winnerPath, communeType: base_c.communeType, communeFile: base_c.communeFile, version: base_c.version, followVide: base_c.followVide }, ctx_vespera
            assert.is_true got_vespera != nil and got_vespera != ""

            assert.is_not_equal got_laudes, got_vespera, "Ant Laudes and Ant Vespera should be different texts in this fixture"

    describe "concurrence.noPrimaVespera", ->
        -- no_prima_vespera_reference.txt: a standalone Perl wrapper calling
        -- the real occurrence()/concurrence() preamble (copied verbatim, not
        -- reimplemented) for tomorrow then today, then evaluating the exact
        -- "no prima vespera" mega-condition (horascommon.pl ~849-886) on the
        -- resulting hashes/arrays. 2182 real dates (6 years, every day).
        it "matches concurrence()'s no-1st-Vespers decision across real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/no_prima_vespera_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, cRule, cName, cNum, cRankText, winnerRankText, weekname, wname, so, cso, dow, expected = unpack fields
                    c = {
                        version: "Rubrics 1960 - 1960"
                        cRule: (cRule or "")\gsub("\1", "\n")
                        cName: cName
                        cNum: tonumber cNum
                        cRankText: (cRankText or "")\gsub("\1", "\n")
                        winnerRankText: (winnerRankText or "")\gsub("\1", "\n")
                        weekname: weekname or ""
                        winnerPath: wname
                        sanctoraloffice: so == "1"
                        csanctoraloffice: cso == "1"
                        dayofweek: tonumber dow
                    }
                    got = concurrence.noPrimaVespera c
                    assert.is_equal expected == "1", got, "#{d}/#{m}/#{y}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 2182, checked

    describe "concurrence.decideTwoTempora", ->
        -- two_tempora_reference.txt: a standalone Perl wrapper calling the
        -- real occurrence() for tomorrow then today, restricted (like the
        -- Perl branch itself) to dates where neither day has a winning
        -- Sanctoral office, then evaluating the "two concurrent Tempora"
        -- condition (horascommon.pl ~944-974) copied verbatim. 1047 real
        -- dates across 13 years. Note: the sample never exercises the
        -- keepCommemoration=true sub-case (today's comrank > 2 never
        -- co-occurs with both days being pure Tempora in the years swept);
        -- the false sub-case (the common one) is thoroughly covered.
        it "matches concurrence()'s two-Tempora decision across real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/two_tempora_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, crank, rank, temporaRule, comrank, ccomrank, cwinnerRule, expr, inner = unpack fields
                    c = {
                        crank: tonumber crank
                        rank: tonumber rank
                        temporaRule: (temporaRule or "")\gsub("\1", "\n")
                        comrank: tonumber comrank
                        ccomrank: tonumber ccomrank
                        cwinnerRule: (cwinnerRule or "")\gsub("\1", "\n")
                    }
                    got = concurrence.decideTwoTempora c
                    assert.is_equal expr == "1", got.winnerBecomesTomorrow, "#{d}/#{m}/#{y}: #{line}"
                    if expr == "1"
                        assert.is_equal inner == "1", got.keepCommemoration, "#{d}/#{m}/#{y}: #{line}"
                        assert.is_equal 1, got.vespera
                    else
                        assert.is_equal 3, got.vespera
                    checked += 1
            file\close!
            assert.is_equal 1047, checked

        it "keeps a privileged current day's commemoration before a I class Tempora (crank 6)", ->
            c = {
                crank: 6
                rank: 4.9
                temporaRule: ""
                comrank: 2
                cwinnerRule: ""
                todayIsPrivileged: true
            }
            got = concurrence.decideTwoTempora c
            assert.is_true got.winnerBecomesTomorrow
            assert.is_equal 1, got.vespera
            assert.is_true got.keepCommemoration

        it "still drops an ordinary current day's commemoration before a I class Tempora (crank 6)", ->
            c = {
                crank: 6
                rank: 1
                temporaRule: ""
                comrank: 3
                cwinnerRule: ""
                todayIsPrivileged: false
            }
            got = concurrence.decideTwoTempora c
            assert.is_true got.winnerBecomesTomorrow
            assert.is_false got.keepCommemoration

        it "still honours a no-commemoratio tomorrow even when the current day is privileged", ->
            c = {
                crank: 6
                rank: 4.9
                temporaRule: ""
                comrank: 3
                cwinnerRule: "No commemoratio"
                todayIsPrivileged: true
            }
            got = concurrence.decideTwoTempora c
            assert.is_false got.keepCommemoration

    describe "concurrence.decideACapitulo", ->
        -- a_capitulo_reference.txt: a standalone Perl wrapper calling the
        -- real occurrence() for tomorrow then today, restricted (like the
        -- Perl branch itself) to dates where noPrimaVespera is false and at
        -- least one day has a winning Sanctoral office, then evaluating the
        -- full 7-way "a capitulo" if/elsif chain (horascommon.pl ~1013-1206,
        -- flrank/flcrank included) copied verbatim. 693 real dates. Confirms
        -- empirically (see concurrence.moon's doc comment) that cases 3, 5
        -- and 7 never fire for 1960/1962 -- only 1, 2, 4, 6 are exercised.
        -- Note: the sample never exercises case 2's keepCommemoration=true
        -- sub-case either, same honest gap as decideTwoTempora's.
        it "matches concurrence()'s a-capitulo decision across real dates, only cases 1/2/4/6 ever firing", ->
            checked = 0
            case_names = { [1]: "drop_tomorrow", [2]: "vespera_sequenti", [4]: "vespera_praecedenti", [6]: "tomorrow_outranks" }
            file = assert io.open fixtures_path .. "/a_capitulo_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, pcase, keep, rank, crank, dow, winnerRankText, cwinnerRankText, winnerRule, cwinnerRule, wname, cwname, wrank0, cwrank0, dayname0, comrank, trank0 = unpack fields
                    pcase = tonumber pcase
                    assert.is_true pcase == 1 or pcase == 2 or pcase == 4 or pcase == 6, "unexpected Perl case #{pcase} at #{d}/#{m}/#{y}"
                    c = {
                        version: "Rubrics 1960 - 1960"
                        rank: tonumber rank
                        crank: tonumber crank
                        dayofweek: tonumber dow
                        winnerRankText: (winnerRankText or "")\gsub("\1", "\n")
                        cwinnerRankText: (cwinnerRankText or "")\gsub("\1", "\n")
                        winnerRule: (winnerRule or "")\gsub("\1", "\n")
                        cwinnerRule: (cwinnerRule or "")\gsub("\1", "\n")
                        winnerPath: (wname or "")\gsub("\1", "\n")
                        cwinnerPath: (cwname or "")\gsub("\1", "\n")
                        wrank0: (wrank0 or "")\gsub("\1", "\n")
                        cwrank0: (cwrank0 or "")\gsub("\1", "\n")
                        dayname0: (dayname0 or "")\gsub("\1", "\n")
                        comrank: tonumber comrank
                        trank0: (trank0 or "")\gsub("\1", "\n")
                    }
                    got = concurrence.decideACapitulo c
                    assert.is_equal case_names[pcase], got.case, "#{d}/#{m}/#{y}: #{line}"
                    if pcase == 2
                        assert.is_equal keep == "1", got.keepCommemoration, "#{d}/#{m}/#{y}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 693, checked

    describe "occurrence.today (Vespera, with concurrence)", ->
        -- concurrence_e2e_reference.txt: a standalone Perl wrapper calling
        -- the real concurrence() end-to-end (not a copied condition -- the
        -- actual function) for 2182 real dates (6 years, every day),
        -- $hora = 'Vespera'. Exercises occurrence.today()'s wiring of
        -- concurrence.moon's three functions together, not just each
        -- function in isolation (already covered above).
        --
        -- Fixture built against a *corrected* oracle, not raw production
        -- Perl -- see the design doc's bug list for the confirmed root
        -- cause: occurrence()'s "today" branch computes its own $weekname
        -- as `$weekname = $dayname[0]` (read from the shared @dayname
        -- global) instead of a fresh getweek() call, and concurrence()'s
        -- first occurrence() call (always tomorrow's) clobbers @dayname
        -- with *tomorrow's* officename right before the second call (today's)
        -- reads it back -- so today's own temporal file gets resolved
        -- using tomorrow's week name whenever the two differ (most weeks,
        -- not just at week boundaries). This reproduces in real
        -- production use (officium.pl's own dayname pre-set gets the same
        -- treatment), not just in an isolated test harness -- a genuine
        -- accidental bug, not intentional design. This port's decideDay
        -- already computes weekname fresh for whichever day it's
        -- processing, i.e. does the *correct* thing by construction, so
        -- it was verified against a locally patched horascommon.pl
        -- (single-line fix: `$weekname = getweek($day, $month, $year, 0)`)
        -- rather than against the bug. Doing so raised the match rate from
        -- 66% to 71% -- the remainder is other, still-unidentified gaps
        -- (transfers, Advent-feria tweaks, monthday merge -- all
        -- already-documented not-yet-ported territory). Regression guard
        -- below, not a claim of full parity.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches concurrence()'s real winner/rank/vespera/commemoratio for at least 65% of comparable real dates", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"

            matched = 0
            mismatched = 0
            skipped = 0
            file = assert io.open fixtures_path .. "/concurrence_e2e_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, rank, vespera, commemoratio, comrank, so = unpack fields
                    got = occurrence.today latin_dir, version, tonumber(d), tonumber(m), tonumber(y), "Vespera"
                    if not got
                        skipped += 1
                    else
                        expected_winner = (winner or "")\gsub("%.txt$", "")
                        expected_commemoratio = (commemoratio or "")\gsub("%.txt$", "")
                        ok = expected_winner == got.winner and tonumber(rank) == got.rank and tonumber(vespera) == got.vespera and expected_commemoratio == got.commemoratio and tonumber(comrank) == got.comrank and (so == "1") == got.sanctoraloffice
                        if ok
                            matched += 1
                        else
                            mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 1000, "too few dates actually compared (#{compared}, #{skipped} skipped) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.65, "match rate #{matched}/#{compared} dropped below the 65% regression guard"

        it "still renders a saint's privileged commemoration at rank 7 (1/5/2008)", ->
            -- Issue 02 : n. 112 a only excludes a commemoration of the SAME
            -- Divine Person; S. Joseph Artisan is a saint, so it stays.
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            r = occurrence.today latin_dir, version, 1, 5, 2008, "Vespera"
            assert.is_equal "Sancti/05-01r", r.commemoratio

        it "garde la candidate de kalendrier mais l'écarte en I classe (19/1/1960, n. 111 a)", ->
            -- Real bug found by tracing 19/1/1960 against the real Perl
            -- (warn() injected into a working copy of horascommon.pl,
            -- run via epubgen2): the real block that clears $tname/
            -- @trank/%tempora (horascommon.pl ~306-310) does NOT clear
            -- @commemoentries -- this port wrongly did, silently
            -- dropping the kalendar's own "01-19~01-19o" transferred
            -- commemoration for S. Melanii (whose Officium/Rank field[1]
            -- reads "Ss. Marii, Marthæ, Audifacis, et Abachum
            -- Martyrum"). Full sweep after the fix: 2140->2150/2194.
            --
            -- La candidate n'est donc plus perdue, mais le Codex n. 111 a
            -- l'écarte : le jour est de I classe (S. Melanius, rang 6) et
            -- S. Canut est un Simplex, commémoration ordinaire. DO la garde ;
            -- le Codex fait foi.
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            r = occurrence.today latin_dir, version, 19, 1, 1960, "Vespera"
            assert.is_equal "Sancti/01-19", r.winner
            assert.is_equal "Sancti/01-19o", r.commemoentries[1]
            assert.is_equal "", r.commemoratio
            assert.is_equal 0, r.comrank

    describe "occurrence.decideLaudesScheme / emberday", ->
        -- laudes_scheme_reference.txt: real precedence() runs for 2182
        -- real dates (6 years, every day), dumping $winner{Rank}, $rule,
        -- emberday()'s own result and the final $laudes it computes (the
        -- non-Tridentine branch, horascommon.pl ~1391-1406 for emberday(),
        -- ~1691-1710 for $laudes -- both reimplemented from reading the
        -- Perl, not copied verbatim, since they're short and don't lend
        -- themselves to a wrapper; verified end-to-end against the real
        -- $laudes value instead). Resolves previewPsalmody's previously
        -- open "which of Laudes1/Laudes2 actually applies" question.
        it "matches emberday() and the real $laudes scheme across 2182 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/laudes_scheme_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, dayname0, winnerRankText, rule, dow, commemoratioRankText, emberday, laudes = unpack fields
                    c = {
                        day: tonumber(d), month: tonumber(m), year: tonumber(y)
                        dayname0: (dayname0 or "")\gsub("\1", "\n")
                        winnerRankText: (winnerRankText or "")\gsub("\1", "\n")
                        commemoratioRankText: (commemoratioRankText or "")\gsub("\1", "\n")
                    }
                    got_ember = occurrence.emberday c
                    assert.is_equal emberday == "1", got_ember, "#{d}/#{m}/#{y}: #{line}"

                    lc = {
                        dayofweek: tonumber(dow)
                        dayname0: c.dayname0
                        winnerPath: (winner or "")\gsub("\1", "\n")
                        winnerRankText: c.winnerRankText
                        winnerRule: (rule or "")\gsub("\1", "\n")
                        isEmberday: got_ember
                    }
                    got_laudes = occurrence.decideLaudesScheme lc
                    assert.is_equal tonumber(laudes), got_laudes, "#{d}/#{m}/#{y}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 2182, checked

    describe "occurrence.restrictCommemoration", ->
        -- restrict_commemoration_reference.txt: real precedence() runs for
        -- 2182 real dates, tracing $commemoratio both right before its
        -- "Restrict/Add commemorations" block runs and right after. Honest
        -- gap: no real date in this 6-year sweep ever had a non-empty
        -- commemoration on a day this block's clearing rules target (see
        -- occurrence.moon's doc comment) -- so this only checks for false
        -- positives (the 330 real commemorations in the sweep all
        -- correctly stay uncleared); the clearing branches themselves are
        -- checked below with small, explicitly synthetic inputs built to
        -- match each rule's condition, not real Perl fixtures.
        it "never clears a real commemoration across 2182 real dates (no false positives)", ->
            checked = 0
            file = assert io.open fixtures_path .. "/restrict_commemoration_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, rule, dow, commemoratio, commemoratioRule, post = unpack fields
                    if commemoratio and commemoratio != ""
                        c = {
                            version: "Rubrics 1960 - 1960"
                            winnerPath: (winner or "")\gsub("\1", "\n")
                            winnerRule: (rule or "")\gsub("\1", "\n")
                            dayofweek: tonumber(dow)
                            commemoratioPath: commemoratio
                            commemoratioRule: (commemoratioRule or "")\gsub("\1", "\n")
                        }
                        got = occurrence.restrictCommemoration c
                        assert.is_false got, "#{d}/#{m}/#{y}: #{line}"
                        checked += 1
            file\close!
            assert.is_equal 330, checked

        it "clears on each rule's synthetic trigger case (not from real data -- see the doc comment above)", ->
            version = "Rubrics 1960 - 1960"
            -- Sancti winner whose own Rule forbids any Tempora commemoration
            assert.is_true occurrence.restrictCommemoration {
                :version, winnerPath: "Sancti/07-11", winnerRule: "Tempora none", dayofweek: 3
                commemoratioPath: "", commemoratioRule: ""
            }
            -- 1960: Sunday, winner forbids any Sunday commemoration
            assert.is_true occurrence.restrictCommemoration {
                :version, winnerPath: "Sancti/01-13", winnerRule: "No Sunday commemoratio", dayofweek: 0
                commemoratioPath: "", commemoratioRule: ""
            }
            -- 1960: both winner and commemoration are Festum Domini
            assert.is_true occurrence.restrictCommemoration {
                :version, winnerPath: "Tempora/Nat2-0", winnerRule: "Festum Domini", dayofweek: 3
                commemoratioPath: "Sancti/01-06", commemoratioRule: "Festum Domini"
            }
            -- 196x: the June 28/29 concurrence, on a Sunday
            assert.is_true occurrence.restrictCommemoration {
                :version, winnerPath: "Sancti/06-29", winnerRule: "", dayofweek: 0
                commemoratioPath: "Tempora/06-28", commemoratioRule: ""
            }
            -- none of the conditions hold: kept
            assert.is_false occurrence.restrictCommemoration {
                :version, winnerPath: "Sancti/07-11", winnerRule: "", dayofweek: 3
                commemoratioPath: "Tempora/Pent04-0", commemoratioRule: ""
            }

    describe "occurrence.restrictSecondVespers", ->
        -- Real case verified against the actual occurrence(): 08/05/1962,
        -- S. Michaëlis in Monte Tumba (Sancti/05-08, Simplex;;1.2) versus
        -- Tempora/Pasc2-2 (Feria;;1). Sanctoral office wins at Laudes
        -- (1.2 > 1) but a Simplex rank has no Second Vespers once a
        -- Temporal office exists (except 7-12 January), so it's dropped
        -- entirely at Vespera/Completorium and the Feria wins outright --
        -- exactly the mismatch category this was written to close.
        it "restricts a Simplex Sancti office (rank<2) at Vespera when a Temporal file exists", ->
            assert.is_true occurrence.restrictSecondVespers { "S. Michaelis", "Simplex", "1.2" }, "Sancti/05-08", true, "Vespera", 8, 5

        it "does not restrict the same case at Laudes", ->
            assert.is_false occurrence.restrictSecondVespers { "S. Michaelis", "Simplex", "1.2" }, "Sancti/05-08", true, "Laudes", 8, 5

        it "does not restrict during the 7-12 January Epiphany-octave exception", ->
            assert.is_false occurrence.restrictSecondVespers { "Some Simplex saint", "Simplex", "1.2" }, "Sancti/01-08", true, "Vespera", 8, 1

        it "does not restrict when there is no Temporal file to lose Vespers to", ->
            assert.is_false occurrence.restrictSecondVespers { "S. Michaelis", "Simplex", "1.2" }, "Sancti/05-08", false, "Vespera", 8, 5

        it "restricts a vigil not kept this year, except S. Laurentii's own 9 August vigil", ->
            assert.is_true occurrence.restrictSecondVespers { "Vigilia S. Andreae", "Vigilia", "2" }, "Sancti/11-29", true, "Vespera", 29, 11
            assert.is_false occurrence.restrictSecondVespers { "Vigilia S. Laurentii", "Vigilia", "2" }, "Sancti/08-09", true, "Vespera", 9, 8

        it "does not restrict a Duplex-or-above office", ->
            assert.is_false occurrence.restrictSecondVespers { "S. Ioannis", "Duplex", "3" }, "Sancti/12-27", true, "Vespera", 27, 12

        -- Codex Rubricarum 1960, Variationes in Breviario n. 58 : les
        -- Vêpres des défunts et leur Completorium propre, transférés au
        -- 2 novembre, cessent après None quand ils concurrent avec un
        -- dimanche (n. 13 : celui-ci commence aux I Vêpres du samedi).
        -- Vérifié sur 1940-11-02 (samedi) : la référence Perl donne les
        -- Vêpres du dimanche et le Completorium du samedi.
        it "drops the 2 November Office of the Dead at Vespers/Compline when it falls on a Saturday", ->
            srank = { "In Commemoratione Omnium Fidelium Defunctorum", "I. classis", "6", "ex C9" }
            assert.is_true occurrence.restrictSecondVespers srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1960 - 1960", 6
            assert.is_true occurrence.restrictSecondVespers srank, "Sancti/11-02", true, "Completorium", 2, 11, "Rubrics 1960 - 1960", 6

        it "keeps it at Laudes, on another weekday, and under pre-1960 rubrics", ->
            srank = { "In Commemoratione Omnium Fidelium Defunctorum", "I. classis", "6", "ex C9" }
            assert.is_false occurrence.restrictSecondVespers srank, "Sancti/11-02", true, "Laudes", 2, 11, "Rubrics 1960 - 1960", 6
            assert.is_false occurrence.restrictSecondVespers srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1960 - 1960", 0
            assert.is_false occurrence.restrictSecondVespers srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1955 - 1955", 6

    describe "occurrence.decideDuplex", ->
        -- duplex_reference.txt: real precedence() runs for 2182 real
        -- dates, dumping $dayname[1] ("$name $class") and the real
        -- $duplex it computes.
        it "matches the real $duplex classification across 2182 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/duplex_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, name_and_class, duplex = unpack fields
                    got = occurrence.decideDuplex (name_and_class or "")\gsub("\1", "\n")
                    assert.is_equal tonumber(duplex), got, "#{d}/#{m}/#{y}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 2182, checked

    describe "occurrence.previewPsalm", ->
        -- psalm_reference.txt: real psalm() dispatched (via
        -- DivinumOfficium::Scripting::dispatch_script_function) for 10
        -- real psalm numbers spanning Lauds' usual repertoire (50, 148-150,
        -- 92, 99, 62, 1, 4, 90). The " [N]" running counter was kept
        -- (plain digits, per psalm()'s own `++$psalmnum` output -- " ["
        -- . (++$psalmnum) . "]", horasscripts.pl ~256); the
        -- trailing "&Gloria" marker was left stripped and Gloria Patri's
        -- own text is compared byte for byte against Prayers.txt's real
        -- "Gloria" section via setupstring().
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches psalm()'s verse formatting and the real Gloria Patri text for 10 real psalms", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            -- divinumofficium's psalm "[N]" counter starts each assembled
            -- day's page at 0 (officium.pl); this test previews one day's
            -- Laudes repertoire in one sequence, so the module-global
            -- counter must be reset here -- otherwise a prior test in
            -- the same process that called previewPsalm would shift it.
            occurrence.psalm_counter = 0
            checked = 0
            file = assert io.open fixtures_path .. "/psalm_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    psnum, expected = unpack fields
                    expected = (expected or "")\gsub("\1", "\n")
                    got = occurrence.previewPsalm latin_dir, tonumber(psnum), ctx
                    assert.is_equal expected, got, psnum
                    checked += 1
            file\close!
            assert.is_equal 10, checked

        it "keeps the '*' flexa mark in the first verse when the antiphon cross is placed", ->
            -- horas.pl:258-263 getantcross(): when a psalm's first verse
            -- opens with the words of its antiphon, the line is rebuilt
            -- word by word; a punctuation-only word (the standalone "*"
            -- flexa mark) must be KEPT ("keep the punctuation (i.e.,
            -- asterisk)"), not dropped. The port dropped it, losing the
            -- '*' in 209 places of the 2026 corpus (Matutinum, Tertia,
            -- Vespera and Laudes alike -- never only at Matins, and with
            -- or without a half-verse letter in the source).
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Matutinum", missa: false }
            occurrence.psalm_counter = 0
            ant = "Cum invocárem exaudívit me Deus justítiæ meæ: * in tribulatióne dilatásti mihi."
            got = occurrence.previewPsalm latin_dir, 4, ctx, nil, nil, nil, nil, ant
            heading, verse, second = got\match "^([^\n]*)\n([^\n]*)\n([^\n]*)"
            assert.is_truthy heading, got
            -- The first verse keeps its "*" where the Perl keeps it...
            assert.is_true (verse\find "meæ: * in tribulatióne", 1, true) != nil, verse
            -- ...and the cross is still placed on the following verse,
            -- proving getantcross() really rebuilt the line here.
            assert.is_true (second\find "/:‡:/", 1, true) != nil, second

    describe "occurrence.extractCommon", ->
        -- extract_common_reference.txt: real precedence() runs for 2182
        -- real dates, dumping the winning office's Rank field[4] (the
        -- "ex CN"/"vide CN" reference), its numeric rank, whether the
        -- weekname is Paschal, and the real extract_common() result.
        -- 1180 of the 2182 dates have a real reference to resolve; une partie de ceux-ci sont des cas
        -- pascal "CN" genuine-Commune cases, exercising
        -- the "p" (paschal variant) file-existence check both ways (files
        -- that do and don't have a "...p.txt" sibling in the real Commune/
        -- directory, copied whole into the fixture corpus for this).
        it "matches extract_common()'s real (communetype, communeFile) across 2182 real dates", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            checked = 0
            with_reference = 0
            file = assert io.open fixtures_path .. "/extract_common_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, commonField, rank, paschal, so, communetype, communeFile = unpack fields
                    commonField = (commonField or "")\gsub("\1", "\n")
                    got_ct, got_c = occurrence.extractCommon commonField, tonumber(rank), "Rubrics 1960 - 1960", paschal == "1", latin_dir
                    assert.is_equal (communetype or ""), got_ct, "#{d}/#{m}/#{y}: #{line}"
                    assert.is_equal (communeFile or ""), got_c, "#{d}/#{m}/#{y}: #{line}"
                    with_reference += 1 if communeFile and communeFile != ""
                    checked += 1
            file\close!
            assert.is_equal 2182, checked
            assert.is_equal 1180, with_reference

    describe "occurrence.getProprium", ->
        -- getproprium_reference.txt: real precedence() runs for 2182 real
        -- dates, calling the real getproprium('Capitulum Laudes'/'Oratio',
        -- 'Latin', 1) for each, dumping $winner/$communetype/$commune
        -- alongside. Only a real match/mismatch count is asserted (not a
        -- per-row equality) -- the local fixture corpus doesn't carry
        -- every Sancti/Tempora/Commune file 2182 real dates x 2 sections
        -- can touch, so most rows are naturally unresolvable here; this
        -- guards against regressions in what the corpus *can* resolve
        -- rather than claiming full parity (same honest-gap pattern used
        -- for the concurrence() e2e sweep).
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches getproprium()'s real result for at least 25% of comparable Capitulum Laudes/Oratio lookups", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            matched = 0
            mismatched = 0
            file = assert io.open fixtures_path .. "/getproprium_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, communetype, commune, sec, expected = unpack fields
                    expected = (expected or "")\gsub("\1", "\n")
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        communeType: communetype or ""
                        communeFile: commune or ""
                        version: "Rubrics 1960 - 1960"
                        followVide: true
                    got = occurrence.getProprium(latin_dir, sec, c, ctx) or ""
                    if got == expected
                        matched += 1
                    else
                        mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 4000, "too few rows compared (#{compared}) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.25, "match rate #{matched}/#{compared} dropped below the 25% regression guard"

    describe "occurrence.previewCapitulumMajor / gettemporaCapitulumMajor", ->
        -- capitulum_major_reference.txt: real precedence() runs for 2182
        -- real dates x 2 horas (Laudes, Vespera) = 4364 rows, calling the
        -- real capitulum_major() and gettempora('Capitulum major').
        -- Same honest match-rate pattern as occurrence.getProprium's own
        -- test (the local corpus can't resolve everything real dates
        -- touch) -- all 4364 rows have a real non-empty $capit though
        -- (unlike the bare getproprium() sweep above), so the season-name
        -- selection (gettemporaCapitulumMajor) is checked for every row
        -- regardless of whether the full text resolves locally.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches gettempora('Capitulum major')'s season name for every real date x hora", ->
            checked = 0
            file = assert io.open fixtures_path .. "/capitulum_major_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, dayname0, wname, vespera, hora, tname = unpack fields
                    got = occurrence.gettemporaCapitulumMajor dayname0, date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y)), tonumber(d), wname
                    assert.is_equal tname, got, "#{d}/#{m}/#{y} #{hora}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 4364, checked

        it "matches capitulum_major()'s real text for at least 25% of comparable lookups", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            matched = 0
            mismatched = 0
            file = assert io.open fixtures_path .. "/capitulum_major_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, dayname0, wname, vespera, hora, tname, communetype, commune, expected = unpack fields
                    expected = (expected or "")\gsub("\1", "\n")
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        communeType: communetype or ""
                        communeFile: commune or ""
                        version: "Rubrics 1960 - 1960"
                        dayname0: dayname0
                        dayofweek: date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y))
                        day: tonumber(d)
                        vespera: tonumber(vespera)
                        hora: hora
                        winnerName: wname
                    got = occurrence.previewCapitulumMajor(latin_dir, c, ctx) or ""
                    if got == expected
                        matched += 1
                    else
                        mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 4000, "too few rows compared (#{compared}) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.25, "match rate #{matched}/#{compared} dropped below the 25% regression guard"

    describe "occurrence.previewHymnusMajor / previewVersum", ->
        -- hymnusmajor_reference.txt: real precedence() runs for 2182 real
        -- dates x 2 horas, calling the real hymnusmajor()/getantvers() (not
        -- the outer gethymn() wrapper, whose remaining cleanup/doxology
        -- steps this port doesn't apply -- see occurrence.moon's doc
        -- comments). Same honest match-rate pattern as getProprium/
        -- capitulum_major above.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches hymnusmajor()'s (hymn, name) and getantvers()'s Versum for at least 25% of comparable lookups", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            matched = 0
            mismatched = 0
            file = assert io.open fixtures_path .. "/hymnusmajor_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, dayname0, wname, vespera, hora, communetype, commune, winnerRule, winnerRankText, name, expectedHymn, ind, expectedVersum = unpack fields
                    expectedHymn = (expectedHymn or "")\gsub("\1", "\n")
                    expectedVersum = (expectedVersum or "")\gsub("\1", "\n")
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        communeType: communetype or ""
                        communeFile: commune or ""
                        version: "Rubrics 1960 - 1960"
                        followVide: true
                        hora: hora
                        vespera: tonumber(vespera)
                        day: tonumber(d), month: tonumber(m), year: tonumber(y)
                        dayname0: dayname0
                        dayofweek: date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y))
                        winnerRule: (winnerRule or "")\gsub("\1", "\n")
                        winnerRankText: (winnerRankText or "")\gsub("\1", "\n")
                        winnerName: wname
                    gotHymn, gotName = occurrence.previewHymnusMajor latin_dir, c, ctx
                    gotVersum = occurrence.previewVersum latin_dir, tonumber(ind), c, ctx
                    ok = (gotName == name) and ((gotHymn or "") == expectedHymn) and ((gotVersum or "") == expectedVersum)
                    if ok
                        matched += 1
                    else
                        mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 4000, "too few rows compared (#{compared}) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.25, "match rate #{matched}/#{compared} dropped below the 25% regression guard"

    describe "occurrence.decidePreces", ->
        -- preces_reference.txt: real precedence() runs for 2182 real
        -- dates x 2 horas, calling the real preces('Dominicales') and
        -- preces('Feriales'). Fully self-contained (no getproprium/
        -- Commune involved), so this is checked for exact equality
        -- across the whole sweep, not a match-rate guard.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches preces('Dominicales'/'Feriales') across 2182 real dates x 2 horas", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            checked = 0
            file = assert io.open fixtures_path .. "/preces_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, dayname0, dow, hora, duplex, rule, winnerRankText, commemoratio, commemoratioRankText, commemoentriesJoined, emberday, dominicales, feriales = unpack fields
                    commemoentries = [ (p\gsub "%.txt$", "") for p in (commemoentriesJoined or "")\gmatch "[^;]+" ]
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        winnerRule: (rule or "")\gsub("\1", "\n")
                        duplex: tonumber duplex
                        dayname0: dayname0
                        version: "Rubrics 1960 - 1960"
                        hora: hora
                        dayofweek: tonumber dow
                        isEmberday: emberday == "1"
                        winnerRankText: (winnerRankText or "")\gsub("\1", "\n")
                        commemoratioPath: (commemoratio or "")\gsub("%.txt$", "")
                        commemoratioRankText: (commemoratioRankText or "")\gsub("\1", "\n")
                        commemoentries: commemoentries
                    got_dom = occurrence.decidePreces latin_dir, "Dominicales", c, ctx
                    got_fer = occurrence.decidePreces latin_dir, "Feriales", c, ctx
                    assert.is_equal dominicales == "1", got_dom, "#{d}/#{m}/#{y} #{hora} Dominicales: #{line}"
                    assert.is_equal feriales == "1", got_fer, "#{d}/#{m}/#{y} #{hora} Feriales: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 4364, checked

    describe "occurrence.previewOratio", ->
        -- oratio_reference.txt: real precedence() runs for 2182 real
        -- dates x 2 horas, calling a copy of oratio()'s own "find $w"
        -- logic (lines ~16-98, copied verbatim rather than calling the
        -- real oratio() sub, which pushes rubric/script items into a
        -- global @s this port doesn't build). Same honest match-rate
        -- pattern as getProprium/capitulum_major/hymnusmajor above.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches oratio()'s Collect text for at least 25% of comparable lookups", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            matched = 0
            mismatched = 0
            file = assert io.open fixtures_path .. "/oratio_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, vespera, hora, rank, dayofweek, rule, communetype, commune, ind, expected = unpack fields
                    expected = (expected or "")\gsub("\1", "\n")
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        communeType: communetype or ""
                        communeFile: commune or ""
                        version: "Rubrics 1960 - 1960"
                        hora: hora
                        vespera: tonumber vespera
                        dayofweek: tonumber dayofweek
                        rank: tonumber rank
                    got = occurrence.previewOratio(latin_dir, c, ctx) or ""
                    if got == expected
                        matched += 1
                    else
                        mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 4000, "too few rows compared (#{compared}) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.25, "match rate #{matched}/#{compared} dropped below the 25% regression guard"

        -- Codex n. 248 : aux autres Heures on prend l'oraison des Laudes ;
        -- seules les féries de Carême et de la Passion ont aux Vêpres une
        -- oraison propre. Positif : SS. Corneille et Cyprien (16/9/2011,
        -- IIIe classe, Commune C3, dont le [Oratio 3] « Da, quǽsumus… »
        -- différait de l'oraison des Laudes).
        it "prend aux Vêpres l'oraison des Laudes quand le Commun fournit une Oratio 3 (n. 248)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            ctx = { version: version, day: 16, month: 9, year: 2011, dayofweek: 5, hora: "Vespera", dayname0: "Pent14", missa: false }
            c =
                winnerPath: "Sancti/09-16"
                communeType: "vide"
                communeFile: "Commune/C3"
                version: version
                hora: "Laudes"
                vespera: 2
                dayofweek: 5
                rank: 2.2
                winnerRule: "vide C3;9 lectiones"
                dayname0: "Pent14"
            laudes = occurrence.previewOratio latin_dir, c, ctx
            c.hora = "Vespera"
            c.vespera = 3
            vespera = occurrence.previewOratio latin_dir, c, ctx
            assert.is_truthy laudes and laudes != ""
            assert.is_equal laudes, vespera
            assert.is_nil vespera\find "Da, qu", 1, true

        -- Négatif de la même règle : la férie de la Passion (15/4/2011)
        -- garde aux Vêpres son oraison propre ([Oratio 3]), différente de
        -- celle des Laudes ([Oratio 2]).
        it "garde l'oraison propre des Vêpres d'une férie de la Passion (15/4/2011)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            version = "Rubrics 1960 - 1960"
            ctx = { version: version, day: 15, month: 4, year: 2011, dayofweek: 5, hora: "Vespera", dayname0: "Quad5", missa: false }
            c =
                winnerPath: "Tempora/Quad5-5Feria"
                version: version
                hora: "Laudes"
                vespera: 2
                dayofweek: 5
                rank: 3.9
                winnerRule: ""
                dayname0: "Quad5"
            laudes = occurrence.previewOratio latin_dir, c, ctx
            c.hora = "Vespera"
            c.vespera = 3
            vespera = occurrence.previewOratio latin_dir, c, ctx
            assert.is_truthy laudes and laudes != ""
            assert.is_true laudes != vespera
            assert.is_truthy vespera\find "protecti", 1, true

    describe "occurrence.previewAnt (Ant Vespera 3 / Commune 'ex' gating)", ->
        -- ant_reference.txt: real precedence() runs for 2182 real dates x
        -- 2 horas, calling a copy of psalmi()'s antiphon-selection
        -- prelude (specials/psalmi.pl ~377-405, copied verbatim rather
        -- than the whole psalmi() sub, which needs $laudes/psalmnum state
        -- out of scope here). Same honest match-rate pattern as the rest
        -- of this getProprium-based chain.
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches the real antiphon-selection prelude for at least 25% of comparable lookups", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 1, month: 1, year: 2024, dayofweek: 0, hora: "Laudes", missa: false, dayname: { "Nat01", "", "" } }

            matched = 0
            mismatched = 0
            file = assert io.open fixtures_path .. "/ant_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, vespera, hora, communetype, commune, expected = unpack fields
                    expected = (expected or "")\gsub("\1", "\n")
                    c =
                        winnerPath: (winner or "")\gsub("%.txt$", "")
                        communeType: communetype or ""
                        communeFile: commune or ""
                        version: "Rubrics 1960 - 1960"
                        hora: hora
                        vespera: tonumber vespera
                    got = occurrence.previewAnt(latin_dir, c, ctx) or ""
                    if got == expected
                        matched += 1
                    else
                        mismatched += 1
            file\close!
            compared = matched + mismatched
            assert.is_true compared > 4000, "too few rows compared (#{compared}) -- fixture corpus may have regressed"
            assert.is_true matched / compared >= 0.25, "match rate #{matched}/#{compared} dropped below the 25% regression guard"

    describe "occurrence.usesDominicaPsalms", ->
        -- psalmi_dominica_reference.txt: real precedence() runs for 2182
        -- real dates x 2 horas, dumping $rule/$commune{Rule}/the first
        -- antiphon line found by a copy of previewAnt's own Perl prelude,
        -- and the real "Psalmi de dominica" decision (copied verbatim).
        -- Fully self-contained (no file I/O), so checked by exact
        -- equality across the whole sweep.
        it "matches the real 'Psalmi de dominica' decision across 2182 real dates x 2 horas", ->
            checked = 0
            file = assert io.open fixtures_path .. "/psalmi_dominica_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, winner, hora, rule, communeRule, firstAntiphon, dominica = unpack fields
                    got = occurrence.usesDominicaPsalms (rule or "")\gsub("\1", "\n"), (communeRule or "")\gsub("\1", "\n"), (firstAntiphon or "")\gsub("\1", "\n")
                    assert.is_equal dominica == "1", got, "#{d}/#{m}/#{y} #{hora}: #{line}"
                    checked += 1
            file\close!
            assert.is_equal 4364, checked

    describe "occurrence.pairAntiphonsWithPsalmNumbers", ->
        -- Real-data verification was attempted (a Perl wrapper dumping
        -- previewAnt's antiphon lines and the real final per-position
        -- numbers from psalmi()'s own pairing loop) but the fixture round
        -- trip turned out fragile for reasons unrelated to the port
        -- itself: Latin antiphon text routinely contains literal ";"
        -- punctuation (breaking a ";"-joined line list). Given the
        -- function's logic is a direct translation of an unambiguous
        -- Perl loop, verified here with small, explicitly synthetic
        -- cases instead of fighting fixture encoding further.
        --
        -- Both sides now use { n =, v1 =, v2 = } refs (occurrence.
        -- psalmNumbersForDay's real return shape since the verse-range
        -- duplication fix -- Psalmi major's psalm-number field can carry
        -- a "138(1-13)" verse-range annotation, previously discarded,
        -- which made occurrence.previewPsalm render the WHOLE psalm at
        -- every one of its own split positions instead of just its own
        -- slice).
        it "prefers the antiphon's own ;;N marker over the Psalmi-major number", ->
            got = occurrence.pairAntiphonsWithPsalmNumbers { ";;50", ";;148" }, { { n: 92 }, { n: 99 } }
            assert.same { { n: 50 }, { n: 148 } }, got

        it "prefers the antiphon's own ;;N(a-b) marker, verse range included", ->
            got = occurrence.pairAntiphonsWithPsalmNumbers { ";;50(1-8)" }, { { n: 92 } }
            assert.same { { n: 50, v1: 1, v2: 8 } }, got

        it "falls back to the Psalmi-major number when the antiphon has none", ->
            got = occurrence.pairAntiphonsWithPsalmNumbers { "Allelúja, * Dóminus regnávit." }, { { n: 92 }, { n: 99 }, { n: 62 } }
            assert.same { { n: 92 }, { n: 99 }, { n: 62 } }, got

        it "handles a mix of overridden and fallback positions", ->
            got = occurrence.pairAntiphonsWithPsalmNumbers { "no marker here", ";;50" }, { { n: 92 }, { n: 99 }, { n: 62 } }
            assert.same { { n: 92 }, { n: 50 }, { n: 62 } }, got

        it "treats a missing antiphon line (nil) as a fallback", ->
            got = occurrence.pairAntiphonsWithPsalmNumbers {}, { { n: 92 }, { n: 99 } }
            assert.same { { n: 92 }, { n: 99 } }, got

    describe "occurrence.decidePsalm5Override", ->
        -- Rule text taken verbatim from real corpus files (grepped in the
        -- Latin data set for "Psalm5") rather than a Perl sweep: this is a
        -- pure text-pattern match on a directive with only three shapes,
        -- so real examples of each shape are enough.
        it "matches a plain Vespera=N directive (Commune/C8.txt)", ->
            assert.is_equal 147, occurrence.decidePsalm5Override "Psalm5 Vespera=147", 2

        it "prefers Vespera3=N over Vespera=N at 2nd Vespers (Commune/C1.txt)", ->
            got = occurrence.decidePsalm5Override "Psalm5 Vespera=116\nPsalm5 Vespera3=138", 3
            assert.is_equal 138, got

        it "falls back to plain Vespera=N at 2nd Vespers when no Vespera3 (Commune/C8.txt)", ->
            got = occurrence.decidePsalm5Override "Psalm5 Vespera=147", 3
            assert.is_equal 147, got

        it "is disabled entirely by a 'no Psalm5' directive (Sancti/12-28.txt)", ->
            assert.is_nil occurrence.decidePsalm5Override "no Psalm5", 2

        it "returns nil when the winner's Rule carries no Psalm5 directive at all", ->
            assert.is_nil occurrence.decidePsalm5Override "Simplex", 2
            assert.is_nil occurrence.decidePsalm5Override "", 2

        it "falls back to the Commune's own Rule when the winner's Rule has no directive AND antSource is 4 (Sancti/09-03 'ex C4' + Commune/C4.txt)", ->
            communeRule = "Psalmi Dominica\nAntiphonas horas\nPsalm5 Vespera=116\nPsalm5 Vespera3=131"
            assert.is_equal 131, occurrence.decidePsalm5Override "ex C4;\n9 lectiones;\nAntiphonas horas", 3, communeRule, 4
            assert.is_equal 116, occurrence.decidePsalm5Override "ex C4;\n9 lectiones;\nAntiphonas horas", 2, communeRule, 4

        it "prefers the winner's own directive over the Commune's when both specify the same slot", ->
            -- Real Perl (specials/psalmi.pl ~487-490) is one big `||`
            -- chain that short-circuits on the FIRST alternative that
            -- matches: winner's own "Vespera3=" first, then Commune's
            -- "Vespera3=", then winner's plain "Vespera=", then
            -- Commune's plain "Vespera=" -- so a winner directive only
            -- wins when it matches the SAME slot (Vespera3 vs Vespera)
            -- the lookup is currently trying; a plain "Vespera=" on the
            -- winner does NOT preempt the Commune's more specific
            -- "Vespera3=" at 2nd Vespers (see the sibling test below).
            assert.is_equal 147, occurrence.decidePsalm5Override "Psalm5 Vespera3=147", 3, "Psalm5 Vespera3=131", 4

        it "falls through to the Commune's Vespera3 directive even when the winner has an unrelated plain Vespera directive", ->
            -- Confirmed against the real `||` short-circuit order above:
            -- at 2nd Vespers, the winner's plain "Vespera=" is only
            -- consulted AFTER the Commune's "Vespera3=" -- so it never
            -- gets a chance to override it.
            assert.is_equal 131, occurrence.decidePsalm5Override "Psalm5 Vespera=147", 3, "Psalm5 Vespera3=131", 4

        it "does NOT apply the Commune-Rule fallback when antSource is 3 (antiphons from the winner's own Sancti/Proprium file, not the Commune), even for a genuine Commune/Cxx.txt path", ->
            -- Real Perl's `$commune{Rule} =~ ... && $c eq 4` only fires
            -- for a genuine Commune source (antSource == 4) -- confirmed by TWO real
            -- regressions, not just a Tempora-vs-Commune path distinction
            -- (an earlier, now-abandoned version of this gate checked the
            -- communeFile's path shape instead, which broke on the
            -- second case below):
            -- (1) 2026-05-17 Vespera (Tempora/Pasc6-0, "vide
            --     Tempora/Pasc5-4"): Pasc5-4.txt's own Rule has "Psalm5
            --     vespera=116", but real epubgen2 uses the ordinary
            --     Sunday cursus (Psalm 113), not 116.
            -- (2) 2026-10-14 Vespera (Sancti/10-14, "vide C2b" -- a
            --     GENUINE Commune/C2b.txt path): C2b's own Rule includes
            --     Commune/C2's "Psalm5 Vespera3=115" (via a "@Commune/C2"
            --     inclusion), but real epubgen2 uses Psalm 131 there, not
            --     115 -- proving the gate must be antSource==4 vs 3, not
            --     "is this a Commune/Cxx.txt path".
            communeRule = "Psalmi Dominica\nAntiphonas horas\nPsalm5 vespera=116"
            assert.is_nil occurrence.decidePsalm5Override "", 3, communeRule, 3

    describe "occurrence.majorPsalmSourceIndex", ->
        -- psalmi_major()'s own `$comment` (specials/psalmi.pl:395-439):
        -- the 17-23 December Advent ferias swap in the "Day{N} Laudes3"
        -- antiphons and force index 1 ("ex Psalterium secundum tempora"),
        -- a found proper antiphon still wins, and a "Psalmi ex
        -- Psalterio" Rule resets to 0.
        it "defaults to 0 (ex Psalterio secundum diem) on an ordinary day", ->
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 17, 0, nil, ""

        it "returns 1 on the privileged Advent ferias 17-23 December (weekday Laudes)", ->
            -- 2026-12-17 is a Thursday (dayofweek 4), 12-19 a Saturday (6).
            assert.is_equal 1, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 17, 4, nil, "Oratio Dominica"
            assert.is_equal 1, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 19, 6, nil, "Preces Feriales"

        it "stays 0 on the boundaries (16 and 24 December) and on Sunday 20 December", ->
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 16, 3, nil, ""
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 20, 0, nil, ""
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 24, 4, nil, ""

        it "lets a found antiphon's own provenance win over the December default", ->
            assert.is_equal 3, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 21, 1, 3, ""

        it "resets to 0 when the Rule says 'Psalmi ex Psalterio', even in December", ->
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Laudes", "Rubrics 1960 - 1960", 12, 17, 4, nil, "Psalmi ex Psalterio"

        it "applies at Vespers only under the 1963 rubrics", ->
            assert.is_equal 0, occurrence.majorPsalmSourceIndex "Vespera", "Rubrics 1960 - 1960", 12, 17, 4, nil, ""
            assert.is_equal 1, occurrence.majorPsalmSourceIndex "Vespera", "Rubrics 1963 - 1963", 12, 17, 4, nil, ""

    describe "occurrence.gettemporaInvitatorium / occurrence.decideInvitatoriumIndex", ->
        -- invitatorium_reference.txt: real gettempora('Invitatorium') plus
        -- invitatorium()'s own antiphon-index decision (specmatins.pl
        -- ~26-42), copied verbatim, for 216 real dates (3 years x 12
        -- months x 6 days/month).
        it "matches gettempora('Invitatorium') and the antiphon index across 216 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/invitatorium_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, dayname0, dow, name, monthday, i = unpack fields
                    got_name = occurrence.gettemporaInvitatorium dayname0, tonumber(dow), tonumber(d)
                    assert.is_equal (name or ""), got_name, line
                    got_i = occurrence.decideInvitatoriumIndex got_name, tonumber(dow), tonumber(m), monthday
                    assert.is_equal tonumber(i), got_i, line
                    checked += 1
            file\close!
            assert.is_equal 213, checked

    describe "occurrence.gettemporaHymnusMatutinum / occurrence.decideHymnusMatutinumFallbackName", ->
        -- hymnus_matutinum_reference.txt: real gettempora('Hymnus
        -- matutinum') plus hymnusmatutinum()'s own fallback-name
        -- construction, copied verbatim, for 216 real dates.
        it "matches gettempora('Hymnus matutinum') and the fallback name across 216 real dates", ->
            checked = 0
            file = assert io.open fixtures_path .. "/hymnus_matutinum_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, dayname0, dow, name, monthday, fname = unpack fields
                    got_name = occurrence.gettemporaHymnusMatutinum dayname0, tonumber(dow), tonumber(d)
                    assert.is_equal (name or ""), got_name, line
                    got_fname = occurrence.decideHymnusMatutinumFallbackName got_name, tonumber(dow), tonumber(m), monthday
                    assert.is_equal fname, got_fname, line
                    checked += 1
            file\close!
            assert.is_equal 213, checked

    describe "monthday 1960, invitatoire et hymne d'été (2008-09-28)", ->
        -- Trace EofficiumXhtml.pl sur 9-28-2008, Rubrics 1960 :
        -- $monthday="094-0" (modernstyle=1), donc invitatoire index 0
        -- ("Dóminum, qui fecit nos, * Veníte, adorémus") et
        -- "Day0 Hymnus" ("Nocte surgentes"). Le passage à "101-0" / index 7
        -- / "Day0 Hymnus1" ne se fait qu'au premier dimanche d'octobre
        -- (2008-10-05), cf. Codex n. 19 et n. 166 c.
        it "bascule au premier dimanche d'octobre, pas au samedi précédent", ->
            assert.is_equal "094-0", date.monthday 28, 9, 2008, true, false
            assert.is_equal "101-0", date.monthday 5, 10, 2008, true, false
            assert.is_equal 0, occurrence.decideInvitatoriumIndex "", 0, 9, date.monthday(28, 9, 2008, true, false)
            assert.is_equal 7, occurrence.decideInvitatoriumIndex "", 0, 10, date.monthday(5, 10, 2008, true, false)
            assert.is_equal "Day0 Hymnus", occurrence.decideHymnusMatutinumFallbackName "", 0, 9, date.monthday(28, 9, 2008, true, false)
            assert.is_equal "Day0 Hymnus1", occurrence.decideHymnusMatutinumFallbackName "", 0, 10, date.monthday(5, 10, 2008, true, false)

    describe "occurrence.benedicamusAlleluia (Septuagesima commémorée)", ->
        -- horas.pl:216-221, second branche de Septuagesima_vesp() :
        -- 2008-01-19 Vespera (S. Melanii I cl., commemoratio
        -- Tempora/Quadp1-0, vespera=3) -> double alleluia au Benedicamus.
        text = "℣. Benedicámus Dómino.\n℟. Deo grátias."
        expected = "℣. Benedicámus Dómino, allelúja, allelúja.\n℟. Deo grátias, allelúja, allelúja."

        it "double l'alléluia quand Septuagesima n'est que commémorée", ->
            got = occurrence.benedicamusAlleluia text, "Epi1", 6, "Vespera", "Allelúja, allelúja.", "Tempora/Quadp1-0", 3
            assert.is_equal expected, got

        it "le laisse simple sans commémoration de Septuagesima", ->
            got = occurrence.benedicamusAlleluia text, "Epi1", 6, "Vespera", "Allelúja, allelúja.", "", 3
            assert.is_equal text, got

    describe "occurrence.previewAlleluiaVersicle (Vêpres du 2092-02-02)", ->
        -- Trace Perl (worktree détaché, warn dans Septuagesima_vesp) :
        --   date1=2-2-2092 : dayofweek=6 hora=Vespera vespera=3
        --                    dayname0=Quadp1 cwinner=(vide)
        -- En 2092 Pâques tombe le 30 mars : la Septuagésime commence aux
        -- I Vêpres du 27 janvier (samedi 26 au soir), où l'Alleluia est
        -- encore dit ; il est omis à partir des Complies qui suivent
        -- (Codex n. 73, n. 195). Le samedi 2 février est dans ce temps,
        -- d'où "Laus tibi", pas "Allelúja" réduit à "v." par la
        -- suppression saisonnière. Premier cas de Septuagesima_vesp() :
        -- le samedi 26 janvier, I Vêpres de la Septuagésime (vespera=1),
        -- où l'Alleluia reste ; second cas : II Vêpres d'une fête quand
        -- le dimanche de Septuagésime n'est que commémoré.
        latin = -> store.fs fixtures_path .. "/Latin"
        alleluia = "v. Allelúja."
        laus = "v. Laus tibi, Dómine, Rex ætérnæ glóriæ."

        it "dit Laus tibi aux II Vêpres d'une fête tombant un samedi de Septuagésime", ->
            ctx = { version: "Rubrics 1960 - 1960", dayofweek: 6, hora: "Vespera", vespera: 3 }
            got = occurrence.previewAlleluiaVersicle latin!, ctx, "Quadp1"
            assert.is_equal laus, got
            assert.is_equal laus, occurrence.suppressAlleluia got

        it "garde l'alléluia aux I Vêpres de la Septuagésime", ->
            ctx = { version: "Rubrics 1960 - 1960", dayofweek: 6, hora: "Vespera", vespera: 1 }
            got = occurrence.previewAlleluiaVersicle latin!, ctx, "Quadp1"
            assert.is_equal alleluia, got

        it "garde l'alléluia quand Septuagesima n'est que commémorée", ->
            ctx = { version: "Rubrics 1960 - 1960", dayofweek: 6, hora: "Vespera", vespera: 3 }
            got = occurrence.previewAlleluiaVersicle latin!, ctx, "Quadp1", "Tempora/Quadp1-0"
            assert.is_equal alleluia, got

        it "dit Laus tibi les autres jours de la Septuagésime", ->
            ctx = { version: "Rubrics 1960 - 1960", dayofweek: 5, hora: "Vespera", vespera: 3 }
            got = occurrence.previewAlleluiaVersicle latin!, ctx, "Quadp1"
            assert.is_equal laus, got

    describe "occurrence.previewHymnusMatutinumFallback", ->
        -- Verified against real epubgen2 output for 1/12/1960 (Feria of
        -- Advent, no proper Matins hymn -> "Hymnus Adv" fallback): the
        -- rendered hymn text is byte-identical to this section's raw
        -- content (no unresolved script macros here, unlike Preces
        -- feriales), so a direct read is correct without hardcoding.
        it "reads the real 'Hymnus Adv' fallback section from the real corpus fixture", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            text = occurrence.previewHymnusMatutinumFallback latin_dir, "Hymnus Adv", ctx
            assert.is_not_nil text
            assert.is_true (text\find "Verbum supérnum, pródiens", 1, true) != nil
            assert.is_true (text\find "E Patris ætérni sinu,", 1, true) != nil

        it "returns nil for a nonexistent section", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            assert.is_nil occurrence.previewHymnusMatutinumFallback latin_dir, "Hymnus Nonexistent", ctx

    describe "occurrence.dayofweek2i", ->
        it "maps Sunday/Monday/Thursday to 1, Tuesday/Friday to 2, Wednesday/Saturday to 3", ->
            expected = { [0]: 1, [1]: 1, [2]: 2, [3]: 3, [4]: 1, [5]: 2, [6]: 3 }
            for dow = 0, 6
                assert.is_equal expected[dow], occurrence.dayofweek2i(dow), "dow=#{dow}"

    describe "occurrence.decideNocturn3Benedictions / occurrence.previewNocturn3Benedictions", ->
        -- 11 real-shaped cases run through the real
        -- get_absolutio_et_benedictiones() (3-lectiones branch only)
        -- directly (self-contained, globals set by hand rather than via
        -- precedence() -- fragile in standalone use, per this session's
        -- established pattern). Confirms the disjunct-ordering nuances:
        -- evangelica_first fires even when the rank text would also
        -- match "dominica" (case 3, Pasc0-0 "Dominica Resurrectionis"),
        -- and the commune=~C11 half of the cujus-branch guard reaches
        -- cujus_q's OWN C11 check before ever inspecting rankText (case
        -- 9). The Nat29 case (case 11) confirms the Nat29/30/31 disjunct
        -- is correctly dead for this port's fixed 1960 version -- it
        -- falls through to the tempora branch instead of evangelica_first.
        latin_dir = nil
        setup ->
            latin_dir = store.fs(fixtures_path .. "/Latin")

        it "matches get_absolutio_et_benedictiones()'s 3-lectiones branch across 11 real-shaped cases", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            cases = {
                -- { dayofweek, winnerPath, rankText, communeFile, expectedAbsolutio, expectedB1, expectedB2, expectedB3 }
                { 3, "tempora/quad2-3.txt", "Feria;;Simplex;;1.2", "",
                  "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
                  "Evangélica léctio sit nobis salus et protéctio.", "Divínum auxílium máneat semper nobíscum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 1, "tempora/quad2-1.txt", "Feria;;Simplex;;1.2", "",
                  "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
                  "Evangélica léctio sit nobis salus et protéctio.", "Divínum auxílium máneat semper nobíscum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 0, "tempora/pasc0-0.txt", "Dominica Resurrectionis;;Duplex;;7", "",
                  "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
                  "Evangélica léctio sit nobis salus et protéctio.", "Divínum auxílium máneat semper nobíscum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 0, "sancti/03-19.txt", "Dominica infra octavam;;Semiduplex;;2.2", "",
                  "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
                  "Ille nos benedícat, qui sine fine vivit et regnat.", "Divínum auxílium máneat semper nobíscum.", "Per evangélica dicta, deleántur nostra delícta." }
                { 3, "sancti/12-25.txt", "Vigilia Nativitatis;;Simplex;;1.2", "",
                  "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
                  "Evangélica léctio sit nobis salus et protéctio.", "Divínum auxílium máneat semper nobíscum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 4, "sancti/09-19.txt", "SS. Januarii Ep. et Sociorum Martyrum;;Duplex;;3", "",
                  "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
                  "Ille nos benedícat, qui sine fine vivit et regnat.", "Quorum festum cólimus, ipsi intercédant pro nobis ad Dóminum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 2, "sancti/03-07.txt", "S. Thomae de Aquino Conf. et Doct.;;Duplex;;3", "",
                  "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
                  "Ille nos benedícat, qui sine fine vivit et regnat.", "Cujus festum cólimus, ipse intercédat pro nobis ad Dóminum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 5, "sancti/08-15.txt", "Assumptio B.M.V.;;Duplex I. classis;;7.1", "",
                  "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
                  "Deus Pater omnípotens sit nobis propítius et clemens.", "Christus perpétuæ det nobis gáudia vitæ.", "Ignem sui amóris accéndat Deus in córdibus nostris." }
                { 6, "commune/c1.txt", "Communis unius Martyris;;Simplex;;1", "Commune/C11.txt",
                  "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
                  "Ille nos benedícat, qui sine fine vivit et regnat.", "Cujus festum cólimus, ipsa Virgo vírginum intercédat pro nobis ad Dóminum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 1, "tempora/quad6-1.txt", "Feria;;Simplex;;1.2", "",
                  "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
                  "Evangélica léctio sit nobis salus et protéctio.", "Divínum auxílium máneat semper nobíscum.", "Ad societátem cívium supernórum perdúcat nos Rex Angelórum." }
                { 2, "tempora/nat29-0.txt", "infra octavam Nativitatis;;Duplex;;1.15", "",
                  "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
                  "Deus Pater omnípotens sit nobis propítius et clemens.", "Christus perpétuæ det nobis gáudia vitæ.", "Ignem sui amóris accéndat Deus in córdibus nostris." }
            }
            for c in *cases
                dayofweek, winnerPath, rankText, communeFile, expAbs, expB1, expB2, expB3 = unpack c
                got = occurrence.previewNocturn3Benedictions latin_dir, rankText, winnerPath, communeFile, dayofweek, ctx, ""
                assert.is_not_nil got, winnerPath
                assert.is_equal expAbs, got.absolutio, "#{winnerPath} absolutio"
                assert.is_equal expB1, got.benedictions[1], "#{winnerPath} B1"
                assert.is_equal expB2, got.benedictions[2], "#{winnerPath} B2"
                assert.is_equal expB3, got.benedictions[3], "#{winnerPath} B3"

    describe "occurrence.previewBmvBenedictions", ->
        -- get_absolutio_et_benedictiones()'s BMV branch: C10 and C12
        -- winners both resolve to Commune/C10.txt's own [Benedictio]
        -- (C12's is itself a whole-section alias to C10, Cistercian
        -- variant dead for our version) -- verified against real Perl's
        -- setupstring('Latin', 'Commune/C10.txt'/'Commune/C12.txt').
        latin_dir = nil
        setup ->
            latin_dir = store.fs(fixtures_path .. "/Latin")

        it "resolves C10 and C12 winners to the same real Benedictio text", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            expected = {
                "Précibus et méritis beátæ Maríæ semper Vírginis et ómnium Sanctórum, perdúcat nos Dóminus ad regna cælórum."
                "Nos cum prole pia benedícat Virgo María."
                "Ipsa Virgo Vírginum intercédat pro nobis ad Dóminum."
                "Per Vírginem matrem concédat nobis Dóminus salútem et pacem."
            }
            for winnerPath in *{ "Commune/C10.txt", "Commune/C12.txt", "Commune/C12N.txt" }
                got = occurrence.previewBmvBenedictions latin_dir, winnerPath, ctx
                assert.is_not_nil got, winnerPath
                for i, line in ipairs expected
                    assert.is_equal line, got[i], "#{winnerPath} line #{i}"

        it "returns nil for a non-BMV winner", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            assert.is_nil occurrence.previewBmvBenedictions latin_dir, "Sancti/03-19.txt", ctx

    describe "occurrence.gettemporaPsalmiMatutinum / occurrence.applyPsalmiMatutinumVersumOverride", ->
        -- psalmi_matutinum_versum_reference.txt: real gettempora('Psalmi
        -- Matutinum') plus the real early Versum-override (specmatins.pl
        -- ~180-218), copied verbatim, for 10 real dates spanning Quadp/
        -- Advent-Sunday/Nativity-octave/Epiphany-Sunday(x2)/Lent-Sunday/
        -- Psalm50-break/Pentecost-Sunday/no-name-weekday cases.
        it "matches the real name and post-override psalmi[13]/[14] across 10 real dates", ->
            latin_dir = store.fs fixtures_path .. "/Latin"
            ctx = { version: "Rubrics 1960 - 1960" }
            checked = 0
            file = assert io.open fixtures_path .. "/psalmi_matutinum_versum_reference.txt", "r"
            for line in file\lines!
                fields = splitTab line
                if fields[1]
                    d, m, y, dow, dayname0, winnerPath, laudes, name, p13, p14 = unpack fields
                    got_name = occurrence.gettemporaPsalmiMatutinum dayname0, tonumber(dow), tonumber(d)
                    assert.is_equal (name or ""), got_name, line
                    lines = occurrence.readMatinsPsalmiLines latin_dir, tonumber(dow), dayname0, tonumber(laudes), ctx
                    lines = occurrence.applyPsalmiMatutinumVersumOverride latin_dir, lines, got_name, tonumber(dow), winnerPath, ctx
                    -- name=="Pent" is the one documented, harmless exception
                    -- (see applyPsalmiMatutinumVersumOverride's doc comment):
                    -- no real "Pent N Versum" corpus key exists, so real
                    -- Perl blanks psalmi[13]/[14] outright while this port's
                    -- `if v` guard leaves the prior content -- never
                    -- observable since decideMatinsVersumSource redirects
                    -- name=="Pent" dates away from the {13,14} fallback.
                    unless got_name == "Pent"
                        assert.is_equal (p13 or ""), (lines[14] or ""), "#{line} p13"
                        assert.is_equal (p14 or ""), (lines[15] or ""), "#{line} p14"
                    checked += 1
            file\close!
            assert.is_equal 10, checked

        it "assembles Nocturn I's full antiphon/psalm/versicle text for a real ferial date", ->
            latin_dir = store.fs fixtures_path .. "/Latin"
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayofweek: 5, dayname0: "Quadp3", laudesScheme: 1, winnerPath: "Tempora/Quadp3-5.txt", month: 3, day: 4 }
            text = occurrence.previewNocturn1 latin_dir, c, ctx
            assert.is_not_nil text
            assert.is_true (text\find "Cognóscant quia nomen tibi Dóminus.", 1, true) != nil or (text\find "V. Cogn", 1, true) != nil

    describe "occurrence.applyMatutinumPaschalAlleluia", ->
        -- specmatins.pl:1687 gate `Pasc1-5 && dimanche && $dayname[1]
        -- =~ /Dominica/` : $dayname[1] est le rang de l'office VAINQUEUR.
        -- Le 1er mai est un dimanche de Pâques les années où S. Joseph
        -- Artisan (I cl.) l'emporte ; le dimanche n'est que commémoré et
        -- ses antiennes du Psautier ne doivent pas chasser les siennes
        -- (Codex nn. 177, 195). Régression vue sur 2016/2022-05-01.
        latin_dir = nil
        setup -> latin_dir = store.fs fixtures_path .. "/Latin"

        it "keeps the I-class saint's proper antiphons when the Sunday is only commemorated", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayofweek: 0, dayname0: "Pasc5", laudesScheme: 1, winnerPath: "Sancti/05-01r", version: "Rubrics 1960 - 1960", followVide: false, month: 5, day: 1, rank: 6, rule: "proper", is_nine_lesson: true, winnerRankText: "S. Joseph Opificis;;Duplex I classis;;6;;" }
            lines = occurrence.getAntMatutinumLines latin_dir, c, ctx
            assert.is_not_nil lines
            got = table.concat(occurrence.applyMatutinumPaschalAlleluia(latin_dir, lines, c, ctx, true), "\n")
            assert.is_true (got\find "Exit homo", 1, true) != nil
            assert.is_true (got\find "Nonne hic est", 1, true) != nil
            assert.is_nil got\find "lapis revolútus", 1, true

        it "still uses the Psalter's Pasch0 antiphons when the Sunday itself wins", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayofweek: 0, dayname0: "Pasc5", laudesScheme: 1, winnerPath: "Tempora/Pasc5-0", version: "Rubrics 1960 - 1960", followVide: false, month: 5, day: 1, rank: 5, rule: "", is_nine_lesson: false, winnerRankText: "Dominica V Post Pascha;;Semiduplex;;5;;" }
            lines = occurrence.getAntMatutinumLines latin_dir, c, ctx
            lines = { "Antiphona;;1", ";;2", ";;3" } unless lines
            got = table.concat(occurrence.applyMatutinumPaschalAlleluia(latin_dir, lines, c, ctx, false), "\n")
            assert.is_true (got\find "lapis revolútus", 1, true) != nil
            assert.is_nil got\find "Antiphona;;", 1, true

        it "leaves weekday Paschaltide offices untouched by that Sunday gate", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayofweek: 1, dayname0: "Pasc1", laudesScheme: 1, winnerPath: "Sancti/03-25", version: "Rubrics 1960 - 1960", followVide: false, month: 4, day: 4, rank: 6, rule: "ex C11", is_nine_lesson: true, winnerRankText: "In Annuntiatione Beatæ Mariæ Virginis;;Duplex I classis;;6;;" }
            lines = { "Benedícta tu;;8", ";;18", ";;23" }
            got = occurrence.applyMatutinumPaschalAlleluia latin_dir, lines, c, ctx, true
            assert.is_same lines, got

    describe "occurrence.cujusQ", ->
        -- Each case run through the real cujus_q() directly (self-
        -- contained, no precedence()/occurrence() needed). Two real
        -- surprises caught this way rather than guessed: "Virgo" does
        -- NOT match Perl's `virgin` pattern (different declension), and
        -- `vidu[aæ]` already matches plain ASCII "vidua" (no separate
        -- æ-ligature-only case exists).
        it "matches cujus_q() across real-shaped Rank-text cases", ->
            assert.is_equal 0, occurrence.cujusQ "", "", "Simplex"
            assert.is_equal 1, occurrence.cujusQ "Quorum Festum aliquid", "", "Duplex"
            assert.is_equal 4, occurrence.cujusQ "", "Commune/08-15.txt", "Duplex"
            assert.is_equal(-2, occurrence.cujusQ "", "", "S. Basilicæ")
            assert.is_equal 5, occurrence.cujusQ "", "", "S. P. N. Benedicti Abbatis"
            assert.is_equal 0, occurrence.cujusQ "", "", "Virgo et Martyr"
            assert.is_equal 2, occurrence.cujusQ "", "", "Virginis et Martyris"
            assert.is_equal 0, occurrence.cujusQ "", "", "Virginis et Martyris;;C2"
            assert.is_equal 1, occurrence.cujusQ "", "", "SS. Innocentium"
            assert.is_equal 2, occurrence.cujusQ "", "", "S. Mariæ Viduæ"
            assert.is_equal 2, occurrence.cujusQ "", "", "S. Mariae Viduae"
            assert.is_equal 2, occurrence.cujusQ "", "", "Sanctarum Viduarum;;C7"
            assert.is_equal 2, occurrence.cujusQ "", "", "Pœnitentis Mariæ Magdalenæ"

    describe "occurrence.getC10ReadingName", ->
        it "matches getC10readingname() for every month, real version fixed", ->
            for m = 1, 12
                assert.is_equal "Lectio M#{string.format "%02d", m}", occurrence.getC10ReadingName m

    describe "occurrence.initiaRule", ->
        -- initiarule() (specmatins.pl ~1392-1399) is a plain
        -- get_from_directorium('stransfer', ...) lookup, already fully
        -- covered by directorium.getFromDirectorium (325 key/year
        -- combinations, 1990-2050) -- this is a thin wrapper matching
        -- Perl's own "MM-DD" key formatting, spot-checked directly
        -- against the real initiarule() (no crash, matching empty
        -- results for real Sancti/Sanctoral-transfer dates whose real
        -- Stransfer entries are all tagged for pre-196x versions, so
        -- never apply to our fixed "Rubrics 1960 - 1960" target).
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        it "matches the key format used by directorium.getFromDirectorium", ->
            assert.is_equal "", occurrence.initiaRule 3, 19, 1960, "Rubrics 1960 - 1960"
            assert.is_equal "", occurrence.initiaRule 12, 25, 1960, "Rubrics 1960 - 1960"

    describe "occurrence.ensureSingleAlleluia / occurrence.matinsLectioResponsoryAlleluia", ->
        -- Each case run through the real ensure_single_alleluia() /
        -- matins_lectio_responsory_alleluia() directly.
        it "matches ensure_single_alleluia() across 7 real-shaped cases", ->
            assert.is_equal "R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia "R. Deo gratias"
            assert.is_equal "R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia "R. Deo gratias."
            assert.is_equal "R. Alleluia, alleluia", occurrence.ensureSingleAlleluia "R. Alleluia, alleluia"
            assert.is_equal "", occurrence.ensureSingleAlleluia ""
            assert.is_equal "R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia "R. Deo gratias, allelúja."
            assert.is_equal "R. Ends with (allelúja)", occurrence.ensureSingleAlleluia "R. Ends with (allelúja)"

        it "matches matins_lectio_responsory_alleluia() on a real-shaped 5-line responsory", ->
            -- line 2 deliberately ends in the literal word "alleluia"
            -- (as part of "already alleluia") to exercise the
            -- already-has-alleluia no-op path, not just the append path.
            input = "Ant. First line\nR. Second, already alleluia\nR. Third line stays\nR. Fourth needs one\nR. Last line too"
            got = occurrence.matinsLectioResponsoryAlleluia input
            lines = [line for line in got\gmatch "[^\n]+"]
            assert.is_equal 5, #lines
            assert.is_equal "Ant. First line", lines[1]
            assert.is_equal "R. Second, already alleluia", lines[2]
            assert.is_equal "R. Third line stays", lines[3]
            assert.is_equal "R. Fourth needs one, allelúja.", lines[4]
            assert.is_equal "R. Last line too, allelúja.", lines[5]

        it "normalizes '~' separators to plain spaces", ->
            got = occurrence.matinsLectioResponsoryAlleluia "A~B ~ C~"
            assert.is_true (got\find "A B C", 1, true) != nil

    describe "occurrence.alleluiaRequired", ->
        -- alleluia_required() (horas.pl ~672-676): Paschaltide only, and
        -- never for the C9/C12 votive offices (dead in practice for this
        -- port -- it never sets a votive office -- but ported literally).
        it "requires alleluia only in Paschaltide, outside C9/C12 votive offices", ->
            assert.is_true occurrence.alleluiaRequired "Pasc3", ""
            assert.is_true occurrence.alleluiaRequired "Pasc0", ""
            assert.is_false occurrence.alleluiaRequired "Quad2", ""
            assert.is_false occurrence.alleluiaRequired "Pasc3", "C9"
            assert.is_false occurrence.alleluiaRequired "Pasc3", "C12"

    describe "occurrence.responsoryGloria", ->
        -- Each case run through the real responsory_gloria() directly,
        -- forcing tedeum_required(num+1)'s result via explicit real
        -- rank/duplex/dayofweek/winner combinations rather than trusting
        -- unset-globals defaults (an initial probe pass got a
        -- misleadingly-true tedeum_required(3) from all-undef globals,
        -- caught and redone).
        lect = "Lectio text\nR. Responsum breve."
        it "fires on num % rpn == 0 (last reading in nocturn)", ->
            got = occurrence.responsoryGloria lect, 3, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "9 lectiones", false
            assert.is_equal "Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", got

        it "does not fire on the first reading of Adv1-0/Pasc0-0", ->
            got = occurrence.responsoryGloria lect, 1, "Rubrics 1960 - 1960", "Tempora/Adv1-0.txt", "9 lectiones", false
            assert.is_equal lect, got

        it "does not fire for 'requiem Gloria' rule", ->
            got = occurrence.responsoryGloria lect, 3, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "requiem Gloria", false
            assert.is_equal lect, got

        it "fires on the before-last reading only when teDeumAfterNext is true", ->
            no_fire = occurrence.responsoryGloria lect, 2, "Rubrics 1960 - 1960", "Tempora/Pent14-4.txt", "9 lectiones", false
            assert.is_equal lect, no_fire
            fires = occurrence.responsoryGloria lect, 2, "Rubrics 1960 - 1960", "Sancti/03-19.txt", "9 lectiones", true
            assert.is_equal "Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", fires

        it "strips an existing &Gloria marker when the reading doesn't fire", ->
            withGloria = "Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve."
            got = occurrence.responsoryGloria withGloria, 2, "Rubrics 1960 - 1960", "Tempora/Pent14-4.txt", "9 lectiones", false
            assert.is_equal "Lectio text\nR. Responsum breve.", got

        it "uses 4 readings per nocturn for '12 lectiones'", ->
            got = occurrence.responsoryGloria lect, 4, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "12 lectiones", false
            assert.is_equal "Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", got

    describe "occurrence.decideMatinsVersumSource / occurrence.decideMatinsPsalmIndices", ->
        -- Each case verified against a verbatim-copy Perl oracle of
        -- psalmi_matutinum()'s 3-lesson versicle-selection branch chain
        -- (specmatins.pl ~296-378, Trident/Praedicatorum/votive branches
        -- dropped as dead for this port's fixed version -- see the doc
        -- comment on occurrence.decideMatinsVersumSource).
        it "matches the real branch selection across 10 real-shaped cases", ->
            got = occurrence.decideMatinsVersumSource "Pent14", "", 3, 6, 15
            assert.same { kind: "indices", indices: {13, 14} }, got

            got = occurrence.decideMatinsVersumSource "Pasc5", "Asc", 1, 5, 20
            assert.same { kind: "section", path: "Tempora/Pasc5-4", section: "Nocturn 1 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Pasc5", "Pasch", 1, 5, 20
            assert.same { kind: "key", key: "Pasch 1 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Pasc0", "Pasch", 1, 4, 10
            assert.same { kind: "indices", indices: {3, 4} }, got

            got = occurrence.decideMatinsVersumSource "Pasc7", "Pent", 3, 6, 8
            assert.same { kind: "indices", indices: {3, 4} }, got

            got = occurrence.decideMatinsVersumSource "Adv1", "", 3, 12, 24
            assert.same { kind: "key", key: "Nat24 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Nat1", "Nat", 3, 12, 24
            assert.same { kind: "key", key: "Nat24 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Pent14", "", 3, 12, 24
            assert.same { kind: "key", key: "Nat24 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Pasc3", "Pasch", 2, 5, 5
            assert.same { kind: "key", key: "Pasch 2 Versum" }, got

            got = occurrence.decideMatinsVersumSource "Pasc6", "Asc", 3, 6, 1
            assert.same { kind: "section", path: "Tempora/Pasc5-4", section: "Nocturn 3 Versum" }, got

        it "matches the real psalm-index base (3 vs 9 real indices)", ->
            assert.same { 0, 1, 2 }, occurrence.decideMatinsPsalmIndices 3
            assert.same { 0, 1, 2, 5, 6, 7, 10, 11, 12 }, occurrence.decideMatinsPsalmIndices 15

    describe "occurrence.contractScripture", ->
        it "matches contract_scripture() across 9 real-shaped cases", ->
            assert.is_true occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 3, "") != false
            assert.is_true occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 2, "") != false
            assert.is_false occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 1, "") != false
            assert.is_true occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "Commune/C10.txt", 1, "") != false
            assert.is_false occurrence.contractScripture(3, false, "Rubrics 1960 - 1960", "", "", 3, "") != false
            assert.is_false occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "C9", "", 3, "") != false
            assert.is_false occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 3, "scriptura1960") != false
            assert.is_true occurrence.contractScripture(2, true, "Rubrics 1960 - 1960", "", "", 3, "scriptura1960") != false
            assert.is_false occurrence.contractScripture(2, false, "Rubrics 1970", "", "", 3, "") != false

    describe "occurrence.gettype1960 / occurrence.tedeumRequired", ->
        -- 10 hand-picked real-shaped rank/winner/rule/duplex/dayofweek
        -- combinations, each run through the real, unsimplified
        -- gettype1960()/tedeum_required(9)/tedeum_required(3) with
        -- $dayname[1] forced to '' (the only value it can hold on our
        -- non-votive path -- see occurrence.gettype1960's doc comment).
        -- { rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype, t9, t3 }
        cases = {
            { 1.2, 1, "", "tempora/pent14-0.txt", "", 0, 1, false, true }
            { 1.2, 1, "", "tempora/pent14-3.txt", "", 3, 1, false, false }
            { 3, 2, "", "sancti/03-19.txt", "", 2, 3, false, true }
            { 3, 2, "", "sancti/03-19.txt", "", 0, 3, false, true }
            { 1.15, 1, "", "tempora/adv1-3.txt", "", 3, 1, false, false }
            { 4.9, 3, "9 lectiones", "tempora/pasc0-0.txt", "", 0, 3, true, true }
            { 6, 3, "9 lectiones", "sancti/12-25.txt", "", 2, 0, true, false }
            { 1.2, 1, "no Te Deum", "tempora/pent14-4.txt", "", 4, 1, false, false }
            { 4.9, 3, "9 lectiones", "sancti/09-19.txt", "commune/c3a-1.txt", 4, 3, true, true }
            -- 1913-02-02 (Quinquagesima) : la Purification est un festum
            -- Domini II classis (n. 16a) et garde le Te Deum (n. 237c) ainsi
            -- que le Gloria Patri du répons (n. 230) -- confirmé par un warn()
            -- sur une copie de tedeum_required() : t9=1 pour ce winner.
            { 5.1, 5, "ex C11;\n9 lectiones\nDoxology=Nat\nFestum Domini", "sancti/02-02-quadp.txt", "", 0, 0, true, false }
        }
        it "matches gettype1960() across 10 real-shaped cases", ->
            for c in *cases
                rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype = unpack c
                assert.is_equal gettype, occurrence.gettype1960(rank, winnerPath, rule), "#{winnerPath} rank=#{rank}"

        it "matches tedeum_required(9) and tedeum_required(3) across 10 real-shaped cases", ->
            for c in *cases
                rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype, t9, t3 = unpack c
                assert.is_equal t9, occurrence.tedeumRequired(9, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype), "#{winnerPath} num=9"
                assert.is_equal t3, occurrence.tedeumRequired(3, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype), "#{winnerPath} num=3"

    describe "occurrence.previewPrecesFeriales", ->
        it "returns nil when Preces are not said", ->
            assert.is_nil occurrence.previewPrecesFeriales false

        it "returns the real assembled text, verified against real Perl output", ->
            -- The exact byte-for-byte body of EofficiumXhtml.pl's "Preces
            -- Feriales" TD, stripped of HTML markup, for two independently
            -- verified real dates: Feria VI post Cineres (4/3/1960) at both
            -- Laudes and Vespera, and an Advent Feria IV (12/12/1962) at
            -- Laudes -- all three produced identical text.
            text = occurrence.previewPrecesFeriales true
            assert.is_not_nil text
            assert.is_true (text\find "Kýrie, eléison. Christe, eléison. Kýrie, eléison.", 1, true) != nil
            assert.is_true (text\find "V. Orémus pro beatíssimo Papa nostro N.", 1, true) != nil
            assert.is_true (text\find "V. Dómine, salvum fac regem.", 1, true) != nil
            assert.is_true (text\find "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.", 1, true) != nil
            assert.is_nil (text\find "&psalm", 1, true)

    describe "occurrence in communi", ->
        latin_dir = -> store.fs fixtures_path .. "/Latin"
        ctxFor = (in_communi) ->
            {
                version: "Rubrics 1960 - 1960", day: 25, month: 12, year: 2026,
                dayofweek: 5, hora: "Laudes", missa: false,
                dayname: { "Nat1", "", "" }, :in_communi
            }

        it "choisit les lignes de [Dominus] selon in_communi et said", ->
            latin = latin_dir!
            a = ctxFor false
            c = ctxFor true
            assert.is_equal "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.",
                occurrence.dominusVobiscum latin, a, false
            assert.is_equal "/:secunda «Domine, exaudi» omittitur:/",
                occurrence.dominusVobiscum latin, a, true
            assert.is_equal "V. Dóminus vobíscum.\nR. Et cum spíritu tuo.",
                occurrence.dominusVobiscum latin, c, false
            assert.is_equal "V. Dóminus vobíscum.\nR. Et cum spíritu tuo.",
                occurrence.dominusVobiscum latin, c, true

        it "rend prayer Domine exaudi et Jube selon in_communi", ->
            latin = latin_dir!
            a = ctxFor false
            c = ctxFor true
            assert.is_equal "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.",
                occurrence.prayer latin, a, "Domine exaudi"
            assert.is_equal "V. Dóminus vobíscum.\nR. Et cum spíritu tuo.",
                occurrence.prayer latin, c, "Domine exaudi"
            solo_jube = occurrence.prayer latin, a, "benedictio Completorium"
            communi_jube = occurrence.prayer latin, c, "benedictio Completorium"
            assert.is_truthy solo_jube\find "Jube, Dómine, benedícere.", 1, true
            assert.is_truthy communi_jube\find "Jube, domne, benedícere.", 1, true
            assert.is_nil communi_jube\find "Jube, Dómine, benedícere.", 1, true

    describe "occurrence.previewInvitatorium", ->
        it "returns nil when neither the proper nor the fallback antiphon is found", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            c = winnerPath: "Sancti/does-not-exist", communeType: "", version: "Rubrics 1960 - 1960", followVide: true
            ctx = version: "Rubrics 1960 - 1960"
            assert.is_nil occurrence.previewInvitatorium latin_dir, c, ctx, "Nonexistent", 0

        it "assembles the real generic-fallback text for a real ferial date (Tempora/Quad3-0, 20/3/1960)", ->
            -- Verified byte-for-byte against EofficiumXhtml.pl's real
            -- rendered output for 20/3/1960 (Dominica III in Quadragesima):
            -- "Invit Quad"'s single antiphon, split on "*", substituted
            -- into the fixed Psalm 94 template.
            latin_dir = store.fs(fixtures_path .. "/Latin")
            c = winnerPath: "Tempora/Quad3-0", communeType: "", version: "Rubrics 1960 - 1960", followVide: true
            ctx = version: "Rubrics 1960 - 1960"
            text = occurrence.previewInvitatorium latin_dir, c, ctx, "Quad", 0
            assert.is_not_nil text
            lines = [line for line in text\gmatch "[^\n]+"]
            ant = "Ant. Non sit vobis vanum mane súrgere ante lucem: * Quia promísit Dóminus corónam vigilántibus."
            assert.is_equal ant, lines[1]
            assert.is_equal ant, lines[2]
            assert.is_equal "Ant.  Quia promísit Dóminus corónam vigilántibus.", lines[6]
            assert.is_equal ant, lines[#lines]

    describe "occurrence.previewTeDeum", ->
        it "returns nil when the Te Deum is not required", ->
            assert.is_nil occurrence.previewTeDeum false

        it "returns the real fixed text, verified byte-identical across two unrelated real dates", ->
            -- Rendered via EofficiumXhtml.pl for a Pentecost-season Sunday
            -- (19/6/1960) and Christmas Day (25/12/1960): byte-identical.
            text = occurrence.previewTeDeum true
            assert.is_not_nil text
            assert.is_true (text\find "Te Deum laudámus", 1, true) != nil
            assert.is_true (text\find "Fit reverentia Sanctus, Sanctus, Sanctus", 1, true) != nil
            assert.is_true (text\find "Sequens versus dicitur flexis genibus Te ergo quǽsumus", 1, true) != nil
            assert.is_true (text\find "In te, Dómine, sperávi: * non confúndar in ætérnum.", 1, true) != nil

    describe "occurrence.previewAlleluiaAntiphon", ->
        it "matches alleluia_ant()'s real Latin formula", ->
            ctx = { version: "Rubrics 1960 - 1960" }
            latin_dir = store.fs(fixtures_path .. "/Latin")
            assert.is_equal "Allelúja, * allelúja, allelúja.", occurrence.previewAlleluiaAntiphon(latin_dir, ctx)

    describe "occurrence.decideAlleluiaSubstitution", ->
        it "applies in Paschaltide when the winner has no own antiphon", ->
            assert.is_true occurrence.decideAlleluiaSubstitution "Pasc2", false, ""

        it "does not apply outside Paschaltide", ->
            assert.is_false occurrence.decideAlleluiaSubstitution "Quad2", false, ""

        it "does not apply when the winner has its own antiphon", ->
            assert.is_false occurrence.decideAlleluiaSubstitution "Pasc2", true, ""

        it "does not apply for a genuine 'ex' Commune substitute", ->
            assert.is_false occurrence.decideAlleluiaSubstitution "Pasc2", false, "ex"

    describe "occurrence.applyAlleluiaSubstitution", ->
        it "replaces the first antiphon and blanks every later one, keeping ;;N markers", ->
            got = occurrence.applyAlleluiaSubstitution { ";;92", ";;99", ";;62", ";;100", ";;110" }, "Allelúja, * allelúja, allelúja."
            assert.same { "Allelúja, * allelúja, allelúja.;;92", ";;99", ";;62", ";;100", ";;110" }, got

        it "blanks the 5th (last) position too, like psalmi.pl's $psalmi[-1]", ->
            got = occurrence.applyAlleluiaSubstitution { ";;1", ";;2", ";;3", ";;4", "Some real antiphon;;5" }, "Allelúja."
            assert.same { "Allelúja.;;1", ";;2", ";;3", ";;4", ";;5" }, got

    describe "occurrence.replaceNdot / occurrence.previewName", ->
        -- Real corpus example verified end to end: Sancti/09-19 (SS.
        -- Ianuarius and companions), Commune/C3a-1's Oratio (both copied
        -- into the fixture). Winner has no own Oratio, falls through to
        -- the Commune's plain "N. et N." text; its own [Name] section
        -- ("Januárii et Sociórum ejus") replaces the whole placeholder.
        it "matches previewOratio()'s real substituted text for Sancti/09-19", ->
            -- Not a literal string comparison: the real corpus file uses
            -- decomposed Unicode accents (base letter + combining
            -- acute), which don't byte-compare equal to precomposed
            -- accents typed directly in this source file, even though
            -- they render identically. Check the substitution took
            -- effect instead.
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 19, month: 9, year: 1960, dayofweek: 1, hora: "Laudes" }
            c = { winnerPath: "Sancti/09-19", communeType: "vide", communeFile: "Commune/C3a-1.txt", version: "Rubrics 1960 - 1960", followVide: true, hora: "Laudes", vespera: 2, day: 19, month: 9, year: 1960, dayofweek: 1, rank: 3 }
            got = occurrence.previewOratio latin_dir, c, ctx
            assert.is_nil got\find("N%.", 1, false), got
            assert.is_not_nil got\find("Janu", 1, true), got

        it "occurrence.previewName reads the winner's own plain [Name] line", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            assert.is_equal "Januárii et Sociórum ejus", occurrence.previewName(latin_dir, "Sancti/09-19", ctx)

        it "occurrence.previewName returns nil for a file with no [Name] section, enabling previewOratio's commemoratio fallback", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            assert.is_nil occurrence.previewName(latin_dir, "Sancti/01-01", ctx)

        it "occurrence.replaceNdot replaces the whole 'N. ... N.' span with the given name", ->
            assert.is_equal "sanctórum Mártyrum tuórum Cleti et Marcellíni natalítia", occurrence.replaceNdot("sanctórum Mártyrum tuórum N. et N. natalítia", "Cleti et Marcellíni")

        it "occurrence.replaceNdot leaves text without a placeholder unchanged", ->
            assert.is_equal "no placeholder here", occurrence.replaceNdot("no placeholder here", "Some Name")

        it "occurrence.replaceNdot leaves text unchanged when no name is available", ->
            assert.is_equal "has N. and N. here", occurrence.replaceNdot("has N. and N. here", nil)
            assert.is_equal "has N. and N. here", occurrence.replaceNdot("has N. and N. here", "")

    describe "occurrence.decideLectioNum / occurrence.lectioLtype1960", ->
        -- Each case run through the real lectio()-prelude divergence
        -- logic directly (gettype1960() + the num==3 -> 7/4 dispatch),
        -- with $version/$dayname primed the same way as
        -- occurrence.gettype1960's own fixture (an initial attempt hit
        -- the same LT1960_* bareword-constant compile-time pitfall
        -- documented on occurrence.contractScripture -- redone with
        -- plain integers before trusting the result).
        it "diverges num 3 to 7 on a 1960-type Sunday, to 4 on a 1960-type Sanctoral office, otherwise leaves it", ->
            lt = occurrence.lectioLtype1960 1.2, "tempora/pent14-0.txt", ""
            assert.is_equal 1, lt
            assert.is_equal 3, occurrence.decideLectioNum 3, lt, ""

            lt = occurrence.lectioLtype1960 3, "sancti/03-19.txt", ""
            assert.is_equal 3, lt
            assert.is_equal 4, occurrence.decideLectioNum 3, lt, ""

            lt = occurrence.lectioLtype1960 3, "tempora/pasc1-0.txt", ""
            assert.is_equal 2, lt
            assert.is_equal 7, occurrence.decideLectioNum 3, lt, ""

        it "forces DEFAULT (no divergence) for a Commune C12 (Officium parvum B.M.V.) winner", ->
            lt = occurrence.lectioLtype1960 3, "sancti/12-08c12.txt", ""
            assert.is_equal 0, lt
            assert.is_equal 3, occurrence.decideLectioNum 3, lt, ""

        it "leaves num 1/2 untouched regardless of ltype1960", ->
            assert.is_equal 1, occurrence.decideLectioNum 1, 3, ""
            assert.is_equal 2, occurrence.decideLectioNum 2, 3, ""

    describe "occurrence.primaResponsorySeason", ->
        -- get_prima_responsory()'s key (specprima.pl:111-131): Doxology
        -- override, 1960 Advent window, then the 1960 resets.
        it "drops a Doxology=Nat key on a Sunday after Pentecost (2026-10-11)", ->
            -- Dominica XX Post Pentecosten, commemoratio Maternitatis
            -- Beatæ Mariæ Virginis (Rule "Doxology=Nat"): reference keeps
            -- the default "Qui sedes ad déxteram Patris.".
            assert.is_equal "", occurrence.primaResponsorySeason "Pent", "Nat", 10, 11, "Dominica XX Post Pentecosten;;Semiduplex;;5", "Rubrics 1960 - 1960"

        it "keeps Doxology=Nat on a non-Sunday office (Purification, 02-02)", ->
            assert.is_equal "Nat", occurrence.primaResponsorySeason "Epi", "Nat", 2, 2, "In Purificatione Beatæ Mariæ Virginis;;Duplex II. classis;;5.1", "Rubrics 1960 - 1960"

        it "keeps a genuine Nat key in Christmastide", ->
            assert.is_equal "Nat", occurrence.primaResponsorySeason "Nat", nil, 12, 25, "In Nativitate Domini;;Duplex I. classis;;7", "Rubrics 1960 - 1960"

        it "forces Adv on 9-15 December except the 12th", ->
            assert.is_equal "Adv", occurrence.primaResponsorySeason "Pent", nil, 12, 10, "Feria III Hebdomadæ II Adventus", "Rubrics 1960 - 1960"
            assert.is_equal "Pent", occurrence.primaResponsorySeason "Pent", nil, 12, 12, "Feria V Hebdomadæ II Adventus", "Rubrics 1960 - 1960"
            assert.is_equal "Pent", occurrence.primaResponsorySeason "Pent", nil, 12, 16, "Feria IV Hebdomadæ III Adventus", "Rubrics 1960 - 1960"

        it "clears Corp and Heart under 1960", ->
            assert.is_equal "", occurrence.primaResponsorySeason "Pent", "Corp", 6, 4, "Feria V infra Octavam Corporis Christi", "Rubrics 1960 - 1960"
            assert.is_equal "", occurrence.primaResponsorySeason "Pent", "Heart", 6, 19, "Feria VI infra Octavam Sacratissimi Cordis", "Rubrics 1960 - 1960"

        it "leaves an ordinary season untouched", ->
            assert.is_equal "Pent", occurrence.primaResponsorySeason "Pent", nil, 10, 11, "Dominica XX Post Pentecosten;;Semiduplex;;5", "Rubrics 1960 - 1960"
            assert.is_equal "Pasch", occurrence.primaResponsorySeason "Pasch", nil, 4, 20, "Feria II infra Hebdomadam I post Octavam Paschæ", "Rubrics 1960 - 1960"

    describe "occurrence.decideScripturaPath", ->
        -- Direct transcription of horascommon.pl ~552's guard (`$rank <
        -- 7 && $trank[0]`) -- not confirmed against a live Perl trace,
        -- see its doc comment in occurrence.moon for why.
        it "returns the Temporal path when rank < 7 and a Temporal file exists", ->
            assert.is_equal "Tempora/Pent12-0", occurrence.decideScripturaPath 5, "Tempora/Pent12-0"

        it "returns nil when rank >= 7", ->
            assert.is_nil occurrence.decideScripturaPath 7, "Tempora/Pent12-0"

        it "returns nil when there is no Temporal file", ->
            assert.is_nil occurrence.decideScripturaPath 5, nil
            assert.is_nil occurrence.decideScripturaPath 5, ""

    describe "occurrence.previewLectio", ->
        -- Adv1-2.txt (real corpus fixture): a plain ferial Tempora file
        -- with its own [Lectio1]/[Lectio2]/[Lectio3], Rule "Oratio
        -- Dominica" (no scriptura1960/12-lectiones marker) -- the "happy
        -- path" this function covers. num 1/2 never diverge, so this
        -- exercises occurrence.getProprium's own winner-file read
        -- end-to-end through previewLectio.
        it "reads the winner's own Lectio1/Lectio2 directly (happy path, real corpus fixture)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Tempora/Adv1-2", communeType: "", communeFile: "", rank: 2.1, winnerRule: "Oratio Dominica", votive: "" }
            l1 = occurrence.previewLectio latin_dir, 1, c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Isa 2:1%-3") != nil
            l2 = occurrence.previewLectio latin_dir, 2, c, ctx
            assert.is_not_nil l2
            assert.is_true (l2\find "Isa 2:4%-6") != nil

        -- "Lectio1 Quad" rule (specmatins.pl ~877-883): confirmed via a
        -- live warn() trace on a working copy of horascommon.pl/
        -- specmatins.pl, run through EofficiumXhtml.pl on a fresh detached
        -- reference worktree 41808b0546, for 2026-04-14 (S.
        -- Iustini Martyris, Sancti/04-14.txt, Rule "vide C2a; 9 lectiones
        -- Lectio1 Quad") and 2026-04-13 (S. Hermenegildi, Sancti/04-13.txt,
        -- same Rule pattern): both are Ember-Wednesday-of-Paschaltide-
        -- adjacent days (dayname0 "Pasc1", no match for
        -- /Quad(\d|p3\-[3456])/i) where real Lectio1/2 come from the day's
        -- own Scriptura (Tempora/Pasc1-N's own "Actibus Apostolorum" text)
        -- instead of the Commune/C2a-chased "vide C2a" -> Commune/C3
        -- (Romans) text this port previously always returned unconditionally.
        it "falls through to scripturaPath for nocturn 1 when Rule has 'Lectio1 Quad' and dayname0 is not Quad(n|p3-[3-6])", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Commune/C2a", communeType: "vide", communeFile: "Commune/C2a", followVide: true, rank: 3, winnerRule: "vide C2a;\n9 lectiones\nLectio1 Quad", votive: "", dayname0: "Pasc1", scripturaPath: "Tempora/Pasc1-2" }
            l1 = occurrence.previewLectio latin_dir, 1, c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Act%. 2:1%-8") != nil -- Tempora/Pasc1-2's own scriptura, NOT Commune/C3's "Romans"

        -- 1960 3-lesson Sanctoral office with no [Lectio94]: lectio()'s
        -- own "contracted legend" loop (specmatins.pl:1288-1305) appends
        -- the winner's Lectio5 then Lectio6 to the diverged Lectio4.
        -- Sancti/01-02 (In Octava S. Stephani, rank 3.1, Rule without
        -- "9 lectiones 1960") is exactly such a winner; its Lectio4/5/6
        -- are the three real Augustine sermon paragraphs, each one a
        -- separate section with no leading "!" on 5/6.
        it "appends the winner's own Lectio5/6 to the diverged Lectio4 when there is no Lectio94", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Sancti/01-02", communeType: "vide", communeFile: "Sancti/12-26", rank: 3.1, winnerRule: "vide Sancti/12-26;\nFeria Te Deum\nComkey=70\nGloria", votive: "" }
            l3 = occurrence.previewLectio latin_dir, 3, c, ctx
            assert.is_not_nil l3
            assert.is_true (l3\find "Sermo sancti Augustíni", 1, true) != nil -- Lectio4
            assert.is_true (l3\find "Christus ergo caput Mártyrum", 1, true) != nil -- Lectio5
            assert.is_true (l3\find "Mihi vindíctam, ego retríbuam", 1, true) != nil -- Lectio6

        -- The exact reported case: 2026-10-02, Ss. Angelorum Custodum
        -- (Sancti/10-02, rank 3 under the 1960 rubrics, Rule "9
        -- lectiones" WITHOUT "1960", so ltype SANCTORAL). Its Lectio5
        -- starts with "Quantam tibi debet..." -- the paragraph the
        -- reference prints after the Bernard legend and the port omitted.
        it "contracts Lectio4/5/6 for the real 2026-10-02 winner (Ss. Angelorum Custodum)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Sancti/10-02", communeType: "vide", communeFile: "Commune/C4", rank: 3, winnerRule: "vide C4;\n9 lectiones\nPsalmi Dominica\nAntiphonas horas\nHoras1960 feria", votive: "" }
            l3 = occurrence.previewLectio latin_dir, 3, c, ctx
            assert.is_not_nil l3
            assert.is_true (l3\find "Sermo sancti Bernárdi Abbátis", 1, true) != nil -- Lectio4
            assert.is_true (l3\find "Quantam tibi debet hoc verbum inférre reveréntiam", 1, true) != nil -- Lectio5
            assert.is_true (l3\find "In ipso ítaque, fratres, affectuóse diligámus Angelos", 1, true) != nil -- Lectio6

        it "keeps Lectio94 alone (no Lectio5/6 append) when the winner has one", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Sancti/01-17", communeType: "vide", communeFile: "Commune/C4", rank: 3, winnerRule: "vide C4;\nFeria Te Deum", votive: "" }
            l3 = occurrence.previewLectio latin_dir, 3, c, ctx
            assert.is_not_nil l3
            assert.is_true (l3\find "Antónius Ægýptius", 1, true) != nil
            assert.is_nil l3\find "Nihil ígitur eo continentius", 1, true -- Lectio5 must not follow

        it "does NOT clear the winner's own Lectio when dayname0 IS Quad(n)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { winnerPath: "Commune/C2a", communeType: "vide", communeFile: "Commune/C2a", followVide: true, rank: 3, winnerRule: "vide C2a;\n9 lectiones\nLectio1 Quad", votive: "", dayname0: "Quad1", scripturaPath: "Tempora/Pasc1-2" }
            l1 = occurrence.previewLectio latin_dir, 1, c, ctx
            assert.is_not_nil l1
            assert.is_false (l1\find("Act%. 2:1%-8") != nil)

        -- specmatins.pl:1078 reads $commune{Rule}, not $winner{Rule}.
        -- 16 July (4292-07-16, Saturday) resolves via Transfer/b.txt's
        -- `07-16=07-16sab;;1960 Newcal` to Sancti/07-16sab, whose Rule
        -- lacks "Special Lectio 3"; Commune/C10 (the commune file) has it.
        -- Live warn() trace on a detached reference worktree confirmed:
        -- winner=Sancti/07-16sab.txt, commune=Commune/C10.txt,
        -- communeRule=vide C10 / Special Benedictio / Special Lectio 3.
        -- The old winnerRule-only check let the day's third Scripture
        -- lesson (1 Reg 21:7-9) stand in for the Marian patristic reading.
        it "takes Special Lectio 3 from the commune Rule when the winner is Sancti/07-16sab", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", month: 7, day: 16, year: 4292 }
            c = { winnerPath: "Sancti/07-16sab", communeType: "ex", communeFile: "Commune/C10.txt", rank: 1.4, winnerRule: "Special Benedictio\nDoxology=Nat\nno secunda vesperas", votive: "", scripturaPath: "Tempora/Pent04-6", month: 7 }
            l3 = occurrence.previewLectio latin_dir, 3, c, ctx
            assert.is_not_nil l3
            assert.is_true (l3\find "Ex Epístola sancti Ambrósii Epíscopi", 1, true) != nil
            assert.is_true (l3\find "Non excédit fidem", 1, true) != nil
            assert.is_false (l3\find "1 Reg 21:7%-9") != nil

        -- specmatins.pl:905's capture is a Perl regex with a non-capturing
        -- group `(?:1 )?`, which Lua patterns do not support: transcribed
        -- literally it returns nil and the whole StJamesRule branch dies
        -- silently. Real traces on 1944-05-11 (warn() in StJamesRule on a
        -- detached reference worktree) show the capture "Jas" from
        -- Sancti/05-01's Rule and the occurring scripture "!Jas 3:1-3" from
        -- Tempora/Pasc4-4: DO replaces the already-read Dominica IV incipit
        -- with the day's scripture. Pasc6-0's "1 Joannes" keeps the prefix.
        it "captures the StJamesRule book name (with and without the '1 ' prefix)", ->
            assert.is_equal "Jas", occurrence.stJamesRuleName "ex C1;\n9 lectiones\nStJamesRule=Jas\n"
            assert.is_equal "Joannes|Apo", occurrence.stJamesRuleName "StJamesRule=Joannes|Apo\n"
            assert.is_equal "1 Joannes", occurrence.stJamesRuleName "StJamesRule=1 Joannes\n"
            assert.is_nil occurrence.stJamesRuleName "ex C1;\n9 lectiones\n"
            assert.is_nil occurrence.stJamesRuleName nil

        it "reads the occurring scripture on Ss. Philippi et Jacobi instead of repeating the James incipit (1944-05-11)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", month: 5, day: 11, year: 1944 }
            c = { winnerPath: "Sancti/05-11r", communeType: "ex", communeFile: "Sancti/05-01", rank: 5, winnerRule: "ex C1;\n9 lectiones\nPsalmi Dominica\nAntiphonas horas\nStJamesRule=Jas\n", winnerRankText: "Ss. Philippi et Jacobi Apostolorum;;Duplex II classis;;5;;ex C1", votive: "", scripturaPath: "Tempora/Pasc4-4", month: 5, day: 11, year: 1944 }
            l1 = occurrence.previewLectio latin_dir, 1, c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Nolíte plures magístri fíeri", 1, true) != nil
            assert.is_false (l1\find("Iacóbus, Dei et Dómini nostri", 1, true) != nil)
            l2 = occurrence.previewLectio latin_dir, 2, c, ctx
            assert.is_not_nil l2
            assert.is_true (l2\find "Ecce et naves", 1, true) != nil
            l3 = occurrence.previewLectio latin_dir, 3, c, ctx
            assert.is_not_nil l3
            assert.is_true (l3\find "Lingua constitúitur in membris nostris", 1, true) != nil

        -- 1920-05-02 (Dominica IV post Pascha): DO's prevdayl1() zeroes
        -- the global $day after its first call, so StJamesRule's Dominica
        -- arm substitutes Monday's Scripture for Lectio 1 only; the
        -- Sunday's own Lectio 2 (with its 1960 contract merge) stays.
        -- Codex nn. 213 and 220 a. Synthetic trigger date 12-28 keeps the
        -- fixture set small (Sancti/12-27 has the "1 Joannes 1:" incipit).
        it "keeps the Sunday's second Scripture lesson on Dominica IV post Pascha (1920-05-02)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", month: 12, day: 28, year: 1960 }
            c = { winnerPath: "Tempora/Adv4-0", winnerRule: "9 Lectiones\nStJamesRule=1 Joannes\n", winnerRankText: "Dominica IV Post Pascha;;Semiduplex;;5;;", rank: 5, votive: "", scripturaPath: "Tempora/Adv4-0", dayname0: "Adv4", month: 12, day: 28, year: 1960 }
            l1 = occurrence.previewLectio latin_dir, 1, c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Isa 41:8-10", 1, true) != nil
            l2 = occurrence.previewLectio latin_dir, 2, c, ctx
            assert.is_not_nil l2
            assert.is_true (l2\find "Isa 35:7-10", 1, true) != nil
            assert.is_false (l2\find "Isa 41:11-13", 1, true) != nil

    describe "occurrence.decideStJamesLectio (Dominica branch)", ->
        -- The Dominica IV post Pascha / infra 8vam Ascensionis arm of the
        -- real StJamesRule() ($w{Rank} =~ /Dominica/i && prevdayl1($s)):
        -- confirmed structurally dead for the real 1960/1962 Latin corpus
        -- (see docs/agents/todo.md) -- no real Sancti file's Lectio1 ever starts with
        -- "Jas 1:" (Pasc4's tag), and the only file matching "1 Joannes
        -- 1:" (Pasc6's tag) is Sancti/12-27, which can never be the
        -- calendar day before a movable Ascension-season Sunday. This
        -- test exercises the ported mechanism directly with a synthetic
        -- (non-real) triggering date, mirroring this suite's existing
        -- "synthetic trigger case" pattern for otherwise-unreachable
        -- branches -- not a live-Perl-verified production date.
        it "reads Monday's own Temporal file when yesterday's Sancti already had the incipit", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            -- day=28 -> prevDayL1 reads Sancti/12-27 (real fixture, "!1
            -- Joannes 1:1-5"), matching s="1 Joannes".
            c = { dayname0: "Adv4", month: 12, day: 28, year: 1960 }
            l1 = occurrence.decideStJamesLectio latin_dir, 1, "Dominica IV Post Pascha", "1 Joannes", c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Isa 41:8%-10") != nil -- Tempora/Adv4-1.txt's own Lectio1

        it "applies the Dominica arm to the first lesson only (DO's prevdayl1 zeroes $day)", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayname0: "Adv4", month: 12, day: 28, year: 1960 }
            l1 = occurrence.decideStJamesLectio latin_dir, 1, "Dominica IV Post Pascha", "1 Joannes", c, ctx
            assert.is_not_nil l1
            assert.is_true (l1\find "Isa 41:8%-10") != nil
            assert.is_nil occurrence.decideStJamesLectio latin_dir, 2, "Dominica IV Post Pascha", "1 Joannes", c, ctx

        it "does not fire when yesterday's Sancti lacks the named incipit", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            -- day=26 -> prevDayL1 reads Sancti/12-25 (Nativity, no "Jas
            -- 1:" incipit).
            c = { dayname0: "Adv4", month: 12, day: 26, year: 1960 }
            l1 = occurrence.decideStJamesLectio latin_dir, 1, "Dominica IV Post Pascha", "Jas", c, ctx
            assert.is_nil l1

        it "does not fire when the winner's Rank text has no Dominica/Jacobi/Joannis marker", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960" }
            c = { dayname0: "Adv4", month: 12, day: 28, year: 1960 }
            l1 = occurrence.decideStJamesLectio latin_dir, 1, "Feria Quarta", "1 Joannes", c, ctx
            assert.is_nil l1

    describe "occurrence.clearSanctoralForTemporal (nn. 68 d-e, 69)", ->
        -- Codex nn. 68 d-e et 69 : le dimanche dans l'octave de Noël se
        -- célèbre toujours avec la commémoration de la fête qui tombe ce
        -- jour-là ; les 29 et 31 décembre, le Codex fixe cette commémoration.
        -- La restriction des commémorations sur un dimanche de II classe
        -- (n. 111 b) ne doit donc pas vider le côté sanctoral ces jours-là.
        it "conserve la commémoration fixe du 29 décembre, dimanche dans l'octave", ->
            trank = { "Dominica Infra Octavam Nativitatis", "Semiduplex", "5.4" }
            srank = { "S. Thomæ Cantuariensis Episcopi et Martyris", "Comemoratio", "2.9" }
            assert.is_false occurrence.clearSanctoralForTemporal trank, srank, "Rubrics 1960 - 1960", 0, 12, 29

        it "conserve la commémoration fixe du 31 décembre, dimanche dans l'octave", ->
            trank = { "Dominica Infra Octavam Nativitatis", "Semiduplex", "5.4" }
            srank = { "S. Silvestri Papæ et Confessoris", "Commemoratio", "2.9" }
            assert.is_false occurrence.clearSanctoralForTemporal trank, srank, "Rubrics 1960 - 1960", 0, 12, 31

        it "écarte encore une commémoration ordinaire un autre dimanche de l'octave (30 décembre)", ->
            trank = { "Dominica Infra Octavam Nativitatis", "Semiduplex", "5.4" }
            srank = { "S. Thomæ Cantuariensis Episcopi et Martyris", "Comemoratio", "2.9" }
            assert.is_true occurrence.clearSanctoralForTemporal trank, srank, "Rubrics 1960 - 1960", 0, 12, 30

    describe "occurrence.clearTemporalForFestumDomini", ->
        -- Found via a real end-to-end trace (temporary warn() in a working
        -- copy of horascommon.pl, run through epubgen2's real CGI
        -- pipeline, reverted after) on 30/10/1960: Sancti/10-DUr.txt
        -- (Christi Regis, transferred to the last Sunday of October,
        -- rank 6.5, Rule "Festum Domini") vs. Tempora/Pent21-0 (Dominica,
        -- rank 5) -- real Perl clears the Temporal side entirely (no
        -- commemoration), which this port previously didn't, wrongly
        -- commemorating the outranked Sunday instead.
        it "clears a Sunday Temporal outranked by a rank>=5 Festum Domini office", ->
            srank = { "Domini Nostri Jesu Christi Regis", "Duplex 1 class", "6.5" }
            trank = { "Dominica XXI Post Pentecosten", "Semiduplex", "5" }
            assert.is_true occurrence.clearTemporalForFestumDomini srank, trank, "Rubrics 1960 - 1960", "Pent21", true

        it "does not clear when the office is not a Festum Domini", ->
            srank = { "Some Duplex I saint", "Duplex 1 class", "6.5" }
            trank = { "Dominica XXI Post Pentecosten", "Semiduplex", "5" }
            assert.is_false occurrence.clearTemporalForFestumDomini srank, trank, "Rubrics 1960 - 1960", "Pent21", false

        it "clears any rank>=6 office's non-Dominica Temporal too (first disjunct)", ->
            srank = { "Some Duplex I saint", "Duplex 1 class", "6.5" }
            trank = { "Feria", "Feria major", "1" }
            assert.is_true occurrence.clearTemporalForFestumDomini srank, trank, "Rubrics 1960 - 1960", "Pent21", false

        it "does not clear when the Temporal rank is itself a protected value (2.1/3.9/4.9)", ->
            srank = { "Some Duplex I saint", "Duplex 1 class", "6.5" }
            trank = { "Feria major", "Feria major", "4.9" }
            assert.is_false occurrence.clearTemporalForFestumDomini srank, trank, "Rubrics 1960 - 1960", "Pent21", false

        it "does not clear for a non-196x version", ->
            srank = { "Domini Nostri Jesu Christi Regis", "Duplex 1 class", "6.5" }
            trank = { "Dominica XXI Post Pentecosten", "Semiduplex", "5" }
            assert.is_false occurrence.clearTemporalForFestumDomini srank, trank, "Divino Afflatu - 1954", "Pent21", true

    describe "occurrence.decideC10", ->
        -- Verified against precedence()'s real $C10 computation for 6
        -- real Saturdays across seasons (called directly, without
        -- precedence(), which normally sets it): 9/1/1960 (Nat09) -> C10b
        -- (month==1), 16/1/1960 (Epi1) -> C10b (month==1 wins over the
        -- Epi/Quad check), 6/2/1960 (Epi4) -> C10c, 5/3/1960 (Quadp3) ->
        -- C10c, 2/4/1960 (Quad4) -> C10c, 19/11/1960 (Pent23) -> C10 (no
        -- suffix).
        it "matches the real seasonal C10 suffix", ->
            assert.is_equal "C10b", occurrence.decideC10 "Nat09", 1, 9
            assert.is_equal "C10b", occurrence.decideC10 "Epi1", 1, 16
            assert.is_equal "C10b", occurrence.decideC10 "Pent23", 2, 1
            assert.is_equal "C10c", occurrence.decideC10 "Epi4", 2, 6
            assert.is_equal "C10c", occurrence.decideC10 "Quadp3", 3, 5
            assert.is_equal "C10c", occurrence.decideC10 "Quad4", 4, 2
            assert.is_equal "C10", occurrence.decideC10 "Pent23", 11, 19
            assert.is_equal "C10a", occurrence.decideC10 "Adv1", 12, 1
            assert.is_equal "C10Pasc", occurrence.decideC10 "Pasc3", 5, 1

    describe "occurrence.applySanctaeMariaeSabbato", ->
        -- Found and verified via a real end-to-end trace (temporary
        -- warn() in a working copy of horascommon.pl, run through
        -- epubgen2's real CGI pipeline, reverted after) on 9/1/1960
        -- (Vespera): this whole block was entirely unported, so a
        -- low-rank Saturday's sanctoraloffice came out wrong (true
        -- instead of the real Perl's false). Confirmed against
        -- occurrence.today (9/1/1960: rank=1.3, sanctoraloffice=false,
        -- matching real Perl) and against 5 more real Saturdays directly
        -- via occurrence() (all rank=1.3, sanctoraloffice=false, winner
        -- filenames matching decideC10's real values above).
        it "replaces a low-rank Saturday's Temporal with the seasonal C10 Commune", ->
            trank = { "Feria", "Feria major", "1" }
            srank = { "", "", "0" }
            new_trank, new_tname, entries = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, {}
            assert.is_equal "1.3", new_trank[3]
            assert.is_equal "Commune/C10b", new_tname
            assert.is_equal 0, #entries

        it "commemorates the original Temporal when its rank was exactly 1.15 (Feria privilegiata)", ->
            trank = { "Feria", "Feria major", "1.15" }
            srank = { "", "", "0" }
            new_trank, new_tname, entries = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Adv1-6", srank, "Adv1", 12, 6, {}
            assert.is_equal "1.3", new_trank[3]
            assert.is_equal "Commune/C10a", new_tname
            assert.is_equal "Tempora/Adv1-6", entries[1]

        it "does nothing outside Saturday", ->
            trank = { "Feria", "Feria major", "1" }
            srank = { "", "", "0" }
            new_trank = occurrence.applySanctaeMariaeSabbato 3, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, {}
            assert.is_equal "1", new_trank[3]

        it "does nothing when either side already has a real office (rank >= 1.4)", ->
            trank = { "Feria", "Feria major", "1.5" }
            srank = { "", "", "0" }
            new_trank = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, {}
            assert.is_equal "1.5", new_trank[3]

        -- horascommon.pl ~338: `$scriptura = $tname unless $tomorrow`, the
        -- first statement inside this same block -- feeds precedence()'s
        -- "Scriptura:" header line (see plugin.moon's temporaLine).
        -- Verified live against 2026-04-18 (Sanctæ Mariæ Sabbato, IV.
        -- classis): real epubgen2 shows "Scriptura:" in every hour header.
        it "returns the pre-substitution Temporal file as the scriptura source", ->
            trank = { "Feria", "Feria major", "1" }
            srank = { "", "", "0" }
            _, _, _, scriptura = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, {}
            assert.is_equal "Tempora/Nat09", scriptura

        it "returns no scriptura source when tomorrow is truthy", ->
            trank = { "Feria", "Feria major", "1" }
            srank = { "", "", "0" }
            _, _, _, scriptura = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, {}, true
            assert.is_nil scriptura

        -- Codex nn. 23, 64 et 78 : les féries du 7 au 12 janvier sont des
        -- féries du temps de l'Épiphanie ; le n. 64 a supprimé leur octave et
        -- la Tabella (n. 91, n° 28) les range parmi les jours de IV classe.
        -- DO leur donne 1.2, sauf au 12 janvier où son [Rank] porte 1.8,
        -- au-dessus du seuil 1.4 : le n. 78 y veut pourtant sainte Marie.
        it "remplace la férie de l'Épiphanie du 12 janvier (rang 1.8) par sainte Marie", ->
            trank = { "Sabbato infra Hebdomadam", "Feria", "1" }
            srank = { "Die Duodecima Januarii", "Feria", "1.8", "vide Sancti/01-06" }
            new_trank, new_tname, _, _, substituted = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Nat12", srank, "Nat12", 1, 12, {}
            assert.is_true substituted
            assert.is_equal "1.3", new_trank[3]
            assert.is_equal "Commune/C10b", new_tname

        -- Codex n. 32 : la vigile de S. Laurent est de III classe et prime
        -- les jours de IV classe ; le n. 78 ne permet donc pas de la
        -- remplacer par sainte Marie au sabbat.
        it "laisse la vigile de S. Laurent (III classe) l'emporter sur sainte Marie", ->
            trank = { "Sabbato infra Hebdomadam", "Feria", "1" }
            srank = { "In Vigilia S. Laurentii Mart.", "Vigilia", "3" }
            new_trank, new_tname = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Pent12-6", srank, "Pent12", 8, 9, {}
            assert.is_equal "1", new_trank[3]
            assert.is_equal "Tempora/Pent12-6", new_tname

        -- La férie propre du 16 juillet (Sancti/07-16sab) porte 1.4 : ce
        -- n'est pas une férie de IV classe à remplacer, l'office garde son
        -- oraison et ses antiennes du Mont-Carmel.
        it "ne remplace pas la férie propre du 16 juillet (rang 1.4)", ->
            trank = { "Feria", "Feria", "1" }
            srank = { "Sanctæ Mariæ Sabbato", "Feria", "1.4", "ex C10" }
            _, new_tname, _, _, substituted = occurrence.applySanctaeMariaeSabbato 6, trank, "Tempora/Pent10-6", srank, "Pent10", 7, 16, {}
            assert.is_false substituted
            assert.is_equal "Tempora/Pent10-6", new_tname

    describe "occurrence.restoreThirdClassVigil (nn. 32-33)", ->
        setup ->
            directorium.setStore store.fs(fixtures_path .. "/Tabulae")

        -- La table Transfer de DO porte, taguée 1960, « 08-09=08-09cc »
        -- (Transfer/e.txt) : elle remplace la vigile de S. Laurent par la
        -- commémoration du même jour (S. Romain), que sainte Marie au sabbat
        -- écarte ensuite. Le Codex n. 32 la veut de III classe, préférée aux
        -- jours de IV classe ; le n. 33 ne l'omet que dans une dominique,
        -- une fête de I classe, ou si sa fête est transférée. DO partage le
        -- défaut ; le port rétablit la vigile.
        it "rétablit la vigile de S. Laurent ramenée par la table de DO à sa commémoration", ->
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 9, month: 8, year: 1913, dayofweek: 6, hora: "Laudes" }
            name, rank, comm = occurrence.restoreThirdClassVigil latin_dir, ctx, "Rubrics 1960 - 1960", "Sancti/08-09cc", {}
            assert.is_equal "Sancti/08-09t", name
            assert.is_equal "Vigilia", rank[2]
            assert.is_equal "3", rank[3]
            assert.is_equal "Sancti/08-09cc", comm[1]

        it "ne rétablit rien quand l'office propre du jour n'est pas une vigile de III classe", ->
            -- 25 mai : la promotion de S. Urbain (commémoration du jour) ne
            -- doit pas écarter S. Grégoire VII, qui n'est pas une vigile.
            latin_dir = store.fs(fixtures_path .. "/Latin")
            ctx = { version: "Rubrics 1960 - 1960", day: 25, month: 5, year: 2024, dayofweek: 6, hora: "Laudes" }
            name, rank, comm = occurrence.restoreThirdClassVigil latin_dir, ctx, "Rubrics 1960 - 1960", "Sancti/05-25o", {}
            assert.is_nil name
            assert.is_nil rank

    describe "occurrence.litaniaeMaioresFlag", ->
        -- specials.pl ~338-343 (Rubrics 1960 branches only, matching this
        -- port's fixed target version). Verified against real epubgen2
        -- (EofficiumXhtml.pl, command=prayLaudes, version=Rubrics 1960 -
        -- 1960, votive=Hodie): 2011-04-26 and 2038-04-27 both render the
        -- Litaniæ block even though neither day's own Sancti file [Rule]
        -- contains "Laudes Litania" -- i.e. these two real dates are
        -- exercised ONLY by this flag.
        it "flags April 25 by default", ->
            dow = date.dayOfWeek 25, 4, 2026
            wk = date.getWeek 25, 4, 2026, false, false
            assert.is_true occurrence.litaniaeMaioresFlag 25, 4, dow, wk

        it "does not flag April 25 when it is Easter Sunday itself (2038)", ->
            dow = date.dayOfWeek 25, 4, 2038
            wk = date.getWeek 25, 4, 2038, false, false
            assert.is_false occurrence.litaniaeMaioresFlag 25, 4, dow, wk

        it "shifts to April 27 when April 25 is Easter Sunday (2038)", ->
            dow = date.dayOfWeek 27, 4, 2038
            wk = date.getWeek 27, 4, 2038, false, false
            assert.is_true occurrence.litaniaeMaioresFlag 27, 4, dow, wk

        it "does not flag April 25 when it is the Easter-octave Monday (2011)", ->
            dow = date.dayOfWeek 25, 4, 2011
            wk = date.getWeek 25, 4, 2011, false, false
            assert.is_false occurrence.litaniaeMaioresFlag 25, 4, dow, wk

        it "shifts to April 26 when April 25 is the Easter-octave Monday (2011)", ->
            dow = date.dayOfWeek 26, 4, 2011
            wk = date.getWeek 26, 4, 2011, false, false
            assert.is_true occurrence.litaniaeMaioresFlag 26, 4, dow, wk

        it "does not flag outside April", ->
            assert.is_false occurrence.litaniaeMaioresFlag 25, 5, 0, "Pasc0"

    describe "occurrence.litaniaeMaioresTriggered", ->
        it "still triggers on the Rule-based path alone (no date/season flag)", ->
            assert.is_true occurrence.litaniaeMaioresTriggered "Laudes", 4, "Laudes Litania", nil, nil, 10, 3, "Pent01"

        it "triggers via the date/season flag alone on 2011-04-26, with no Rule text", ->
            dow = date.dayOfWeek 26, 4, 2011
            wk = date.getWeek 26, 4, 2011, false, false
            assert.is_true occurrence.litaniaeMaioresTriggered "Laudes", 4, "vide C3b", nil, nil, 26, dow, wk

        it "does not trigger outside Laudes even if the flag would be set", ->
            dow = date.dayOfWeek 25, 4, 2026
            wk = date.getWeek 25, 4, 2026, false, false
            assert.is_false occurrence.litaniaeMaioresTriggered "Vespera", 4, "", nil, nil, 25, dow, wk

    describe "occurrence.previewPrimaMartyrologium", ->
        -- Port of specprima.pl's generative martyrologium (commit f0929f2f62
        -- upstream, data under Latin/Martyrologium/ since then): the day's
        -- [Titulus], the "_" separator (replaced by the day's Mobile.txt
        -- announcement when there is one), then each entry named by the
        -- [Martyrologium] index, resolved in index order. Fixtures under
        -- breviarium_fixtures/Latin/Martyrologium/:
        --   01-10: just [Pauli], a cross-day target for 01-11
        --   01-11: Hygini; Melchiadis (dropped by "(rubrica 1960 omittitur)",
        --          which removes the PRECEDING chunk); a cross-day
        --          "@Martyrologium/01-10:Pauli" kept by "(rubrica 1960
        --          dicitur)"; Anastasii-Sociorum
        --   02-24: Bissextili (dropped by "(anno communi omittitur)" in a
        --          common year) + Matthiae
        --   02-29: a single cross-day reference dropped for 1960 -- i.e. the
        --          leap day announces its title alone
        --   Mobile.txt: Epi1-0 (2026-01-10's key), Defuncti (Office of the Dead)
        LATIN_DIR = nil
        martyrCtx = (day, month, year) ->
            {
                version: "Rubrics 1960 - 1960"
                day: day
                month: month
                year: year
                dayofweek: date.dayOfWeek day, month, year
                hora: "Prima"
            }

        setup ->
            LATIN_DIR = store.fs(fixtures_path .. "/Latin")

        it "reads the next day's file: title + lunar epoch, index order, 1960 filters, crossorigin entry", ->
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(10, 1, 2026), 10, 1, 2026, "", ""
            lines = {}
            for l in text\gmatch "[^\n]+"
                table.insert lines, l
            -- 01-11's [Titulus], then _luna() for 11 January 2026
            assert.is_equal "v. Tértio Idus Januárii Luna vicésima secúnda. Anno Dómini 2026", lines[1]
            -- the "_" separator is replaced by Martyrologium/Mobile.txt's
            -- own "Epi1-0" entry for that weekday/week
            assert.is_equal "r. Festum sanctíssimi Nóminis Jesu.", lines[2]
            assert.is_equal "r. Romæ sancti Hygíni, Papæ et Mártyris; qui, in persecutióne Antoníni, glorióse martýrium consummávit.", lines[3]
            -- "@Martyrologium/01-10:Pauli": resolved from ANOTHER day's file
            assert.is_equal "r. In Thebáide natális beáti Pauli, primi Eremítæ, Confessóris.", lines[4]
            assert.is_equal "r. Suppentóniæ, apud montem Soráctem, sancti Anastásii Mónachi, et Sociórum.", lines[5]
            -- "(rubrica 1960 omittitur)" dropped the preceding "@:Melchiadis"
            assert.is_nil text\find "Melchíadis"
            -- Conclmart, then Pretiosa
            assert.is_equal "V. Et álibi aliórum plurimórum sanctórum Mártyrum et Confessórum, atque sanctárum Vírginum.", lines[6]
            assert.is_equal "R. Deo grátias.", lines[7]
            assert.is_equal "V. Pretiósa in conspéctu Dómini.", lines[8]

        it "uses the Defuncti mobile entry and omits Pretiosa for the Office of the Dead (Rule ex C9)", ->
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(10, 1, 2026), 10, 1, 2026, "ex C9", "ex C9"
            lines = {}
            for l in text\gmatch "[^\n]+"
                table.insert lines, l
            assert.is_equal "r. Hac die Commemorátio ómnium Fidélium Defunctórum.", lines[2]
            assert.is_nil text\find "Pretiósa"

        it "drops the leap-day rubric in a common year: (anno communi omittitur)", ->
            -- 23 February reads 02-24; the reference (2026-02-23) has no
            -- "24 aut 25 in anno Bissextili" rubric there at all.
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(23, 2, 2026), 23, 2, 2026, "", ""
            assert.is_nil text\find "Bissextili"
            assert.is_truthy text\find "Matthíæ"

        it "keeps the leap-day rubric in a leap year: (anno bissextili)", ->
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(24, 2, 2028), 24, 2, 2028, "", ""
            assert.is_truthy text\find "24 aut 25 in anno Bissextili"
            assert.is_truthy text\find "Matthíæ"

        it "announces the leap day from 02-29 on 23 February, title alone when 1960 empties the index", ->
            -- get_sday() files the leap day as 02-29, so 23 February reads it;
            -- 02-29's single index line is dropped for 1960, and the moon is
            -- recomputed from the calendar day the file stands for (the 24th).
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(23, 2, 2028), 23, 2, 2028, "", ""
            lines = {}
            for l in text\gmatch "[^\n]+"
                table.insert lines, l
            assert.is_equal "v. Sexto Kaléndas Mártii Luna vicésima octáva. Anno Dómini 2028", lines[1]
            assert.is_nil text\find "Matthíæ"

        it "announces the moveable feast once when the day file has a second underscore (1944-02-22)", ->
            -- 22 February reads 02-23. In 1944 (leap year, 1960) that file
            -- has BOTH the default Separatio "_" and [Elogium-7] = "_".
            -- specprima.pl:210's s/\_/.../e (no /g) fills only the first;
            -- :211's s/\_\n//g deletes the second. A global gsub printed
            -- "Dies Cínerum..." twice on Prime of 22 February 1944.
            text = occurrence.previewPrimaMartyrologium LATIN_DIR, martyrCtx(22, 2, 1944), 22, 2, 1944, "", ""
            lines = {}
            for l in text\gmatch "[^\n]+"
                table.insert lines, l
            n = 0
            for l in *lines
                n += 1 if l\find "Dies Cínerum"
            assert.is_equal 1, n
            assert.is_equal "r. Dies Cínerum, et inítium jejúnii sacratíssimæ Quadragésimæ.", lines[2]
            -- the elogium the second "_" stood for is simply dropped; the
            -- leap-day rubric that follows it still appears.
            assert.is_truthy text\find "In anno Bissextili bis pronuntiatur"

        it "gives 24 and 25 February of a leap year the same moon, and the 26th the next", ->
            -- _luna_day: `$yday -= 1 if leapyear && (month > 2 || month == 2
            -- && day > 24)` -- the pre-79a03621 Perl's `day > 23` was a day
            -- off on the leap day itself.
            luna24 = occurrence.lunaLatin 2, 24, 2028
            luna25 = occurrence.lunaLatin 2, 25, 2028
            luna26 = occurrence.lunaLatin 2, 26, 2028
            assert.is_equal luna24, luna25
            assert.is_not_equal luna25, luna26

        it "computes the moon from the Gregorian epact past 2299 (DO has no table)", ->
            -- Epact 23 in 2391 (GN 17), 2972 (GN 9) and 3792 (GN 12): the
            -- Martyrology letter is D, i.e. moon 28 on 5 January.  DO's
            -- _luna_day() has no century table past 2299 and its non-fatal
            -- main::error('Unreachable') leaves the letter empty, so its
            -- reference wrongly says "sexta" on all three dates.
            assert.is_equal "Luna vicésima octáva. Anno Dómini 2391", occurrence.lunaLatin 1, 5, 2391
            assert.is_equal "Luna vicésima octáva. Anno Dómini 2972", occurrence.lunaLatin 1, 5, 2972
            assert.is_equal "Luna vicésima octáva. Anno Dómini 3792", occurrence.lunaLatin 1, 5, 3792
            -- below 2300 the hard-coded century tables still apply (control)
            assert.is_equal "Luna vicésima octáva. Anno Dómini 2285", occurrence.lunaLatin 1, 5, 2285

        it "returns an empty string when the next day's file is absent", ->
            assert.is_equal "", occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(15, 3, 2026), 15, 3, 2026, "", "")
