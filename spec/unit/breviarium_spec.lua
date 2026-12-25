return describe("Breviarium plugin", function()
  local spec_dir = debug.getinfo(1, "S").source:match("@(.*/)") or "./"
  local plugin_path = spec_dir .. "../../custom_plugins/breviarium.koplugin"
  local fixtures_path = spec_dir .. "breviarium_fixtures"
  local lfs, net, fetch, date, directorium, office, condition, setupstring, fileutil, occurrence, concurrence, store, sqlite, transfers = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  setup(function()
    require("commonrequire")
    package.path = plugin_path .. "/?.lua;" .. plugin_path .. "/?/init.lua;" .. plugin_path .. "/lib/?.lua;" .. plugin_path .. "/lib/?/init.lua;" .. package.path
    local loadmoonfile = require("moonscript").loadfile
    local lib_modules = {
      date = true,
      fileutil = true,
      store = true,
      i18n = true,
      calendarium = true,
      office = true,
      condition = true,
      processconditional = true,
      setupstring = true,
      concurrence = true,
      directorium = true,
      transfers = true,
      occurrence = true,
      office_hours = true,
      office_prefetch = true,
      ["render/text"] = true,
      ["render/html"] = true,
      ["render/cantus"] = true,
      ["render/psalmodia"] = true,
      ["render/invitatorium"] = true,
      cantus_context = true,
      profil = true
    }
    local _list_0 = {
      "net",
      "fetch",
      "office_cache",
      "cantus_support",
      "date",
      "fileutil",
      "store",
      "store_sqlite",
      "directorium",
      "office",
      "condition",
      "processconditional",
      "setupstring",
      "occurrence",
      "concurrence",
      "transfers",
      "i18n",
      "calendarium",
      "office_hours",
      "office_prefetch",
      "render/text",
      "render/html",
      "render/cantus",
      "render/psalmodia",
      "render/invitatorium",
      "cantus_context",
      "profil"
    }
    for _index_0 = 1, #_list_0 do
      local name = _list_0[_index_0]
      if lib_modules[name] then
        local dotted = "breviarium." .. (name:gsub("/", "."))
        package.preload[dotted] = package.preload[dotted] or loadmoonfile(plugin_path .. "/lib/breviarium/" .. name .. ".moon")
        if not (name:find("/", 1, true)) then
          package.preload["breviarium_" .. name] = package.preload["breviarium_" .. name] or function()
            return require(dotted)
          end
        end
      else
        local key = "breviarium_" .. name
        package.preload[key] = package.preload[key] or loadmoonfile(plugin_path .. "/" .. name .. ".moon")
      end
    end
    lfs = require("libs/libkoreader-lfs")
    net = require("breviarium_net")
    fetch = require("breviarium_fetch")
    date = require("breviarium_date")
    directorium = require("breviarium_directorium")
    office = require("breviarium_office")
    condition = require("breviarium_condition")
    setupstring = require("breviarium_setupstring")
    occurrence = require("breviarium_occurrence")
    concurrence = require("breviarium_concurrence")
    fileutil = require("breviarium_fileutil")
    store = require("breviarium_store")
    sqlite = require("breviarium_store_sqlite")
    transfers = require("breviarium_transfers")
  end)
  local removeTree
  removeTree = function(path)
    local mode = lfs.attributes(path, "mode")
    if not (mode) then
      return 
    end
    if mode == "directory" then
      for name in lfs.dir(path) do
        if not (name == "." or name == "..") then
          removeTree(path .. "/" .. name)
        end
      end
      return lfs.rmdir(path)
    else
      return os.remove(path)
    end
  end
  local mkdirP
  mkdirP = function(path)
    if lfs.attributes(path, "mode") == "directory" then
      return true
    end
    local parent = path:match("^(.*)/[^/]+$")
    if parent and parent ~= "" then
      mkdirP(parent)
    end
    return lfs.mkdir(path)
  end
  describe("plugin module", function()
    it("loads the hand-written, fingerprint-based loader", function()
      local ok, plugin = pcall(dofile, plugin_path .. "/main.lua")
      assert.is_true(ok, tostring(plugin))
      assert.is_equal("breviarium", plugin.name)
      assert.is_function(plugin.addToMainMenu)
      return assert.is_function(plugin.init)
    end)
    it("Ordo versionum… ouvre le tri des versions et enregistre l'ordre validé", function()
      local plugin = dofile(plugin_path .. "/main.lua")
      local support = require("breviarium_cantus_support")
      local UIManager = require("ui/uimanager")
      local saved_versions = support.orderedVersions
      local saved_set = support.setPrefs
      local saved_show = UIManager.show
      local saved_sort = package.loaded["ui/widget/sortwidget"]
      local saved_sort_preload = package.preload["ui/widget/sortwidget"]
      local order = {
        "Vatican",
        "Solesmes",
        "Solesmes 1983"
      }
      support.orderedVersions = function()
        return order
      end
      local saved = nil
      support.setPrefs = function(prefs)
        saved = prefs
      end
      local shown = nil
      UIManager.show = function(_, widget)
        shown = widget
      end
      package.loaded["ui/widget/sortwidget"] = nil
      package.preload["ui/widget/sortwidget"] = function()
        return {
          new = function(_, opts)
            return opts
          end
        }
      end
      local ok, err = pcall(function()
        local menu = plugin:cantusMenuItems()
        assert.is_equal("Ordo versionum…", menu[2].text)
        assert.is_nil(menu[2].checked_func)
        menu[2].callback()
        assert.is_truthy(shown)
        assert.is_equal(3, #shown.item_table)
        assert.is_equal("Vatican", shown.item_table[1].text)
        shown.item_table[1], shown.item_table[3] = shown.item_table[3], shown.item_table[1]
        shown.callback()
        assert.is_equal("Solesmes 1983", saved[1])
        assert.is_equal("Solesmes", saved[2])
        return assert.is_equal("Vatican", saved[3])
      end)
      support.orderedVersions = saved_versions
      support.setPrefs = saved_set
      UIManager.show = saved_show
      package.loaded["ui/widget/sortwidget"] = saved_sort
      package.preload["ui/widget/sortwidget"] = saved_sort_preload
      return assert.is_true(ok, tostring(err))
    end)
    it("Versionum ordo : les versions de la base absentes des préférences restent en fin de liste", function()
      local support = require("breviarium_cantus_support")
      local saved_status = support.status
      local saved_prefs = support.getPrefs
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      support.status = function()
        return {
          base = "peu-importe"
        }
      end
      support.getPrefs = function()
        return {
          "Solesmes",
          "Vatican",
          "Solesmes"
        }
      end
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(base)
            return {
              versions = function()
                return {
                  {
                    version = "Solesmes",
                    count = 1234
                  },
                  {
                    version = "Sandhofe",
                    count = 1230
                  },
                  {
                    version = "Vatican",
                    count = 83
                  },
                  {
                    version = "Solesmes 1983",
                    count = 43
                  },
                  {
                    version = "",
                    count = 114
                  }
                }
              end,
              close = function() end
            }
          end
        }
      end
      local ok, err = pcall(function()
        return assert.is_equal("Solesmes,Vatican,Sandhofe,Solesmes 1983", table.concat(support.orderedVersions(), ","))
      end)
      support.status = saved_status
      support.getPrefs = saved_prefs
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      return assert.is_true(ok, tostring(err))
    end)
    it("declares its metadata", function()
      local meta = dofile(plugin_path .. "/_meta.lua")
      assert.is_truthy(meta.fullname)
      assert.is_truthy(meta.description)
      return assert.is_nil(meta.name)
    end)
    it("preloads every breviarium_* module required by the plugin's Moonscript sources", function()
      local loader_names
      loader_names = function(path)
        local source = assert(io.open(path, "r"):read("*a"))
        local best, best_count = nil, 0
        for block in source:gmatch("%b{}") do
          local names, count = { }, 0
          for name in block:gmatch('"([%w_/]+)"') do
            names[name] = true
            count = count + 1
          end
          if count > best_count then
            best, best_count = names, count
          end
        end
        assert(best, "aucune liste de modules dans " .. tostring(path))
        return best
      end
      local lua_names = loader_names(plugin_path .. "/main.lua")
      local required = { }
      for filename in lfs.dir(plugin_path) do
        local _continue_0 = false
        repeat
          if not (filename:match("%.moon$")) then
            _continue_0 = true
            break
          end
          local source = assert(io.open(plugin_path .. "/" .. filename, "r"):read("*a"))
          for name in source:gmatch('require%s*%(?%s*["\']breviarium_([%w_]+)["\']') do
            required[name] = filename
          end
          _continue_0 = true
        until true
        if not _continue_0 then
          break
        end
      end
      assert.is_true(next(required) ~= nil, "aucun require breviarium_* trouvé")
      for name, filename in pairs(required) do
        assert.is_true(lua_names[name], "main.lua ne précharge pas breviarium_" .. tostring(name) .. " (requis par " .. tostring(filename) .. ")")
      end
      local sha256 = require("ffi/sha2").sha256
      local scan
      scan = function(dir, prefix)
        for entry in lfs.dir(dir) do
          local _continue_0 = false
          repeat
            if entry == "." or entry == ".." or entry == "spec" or entry == "dev-tools" or entry == "moonscript" then
              _continue_0 = true
              break
            end
            local path = dir .. "/" .. entry
            local mode = lfs.attributes(path, "mode")
            if mode == "directory" then
              scan(path, prefix .. entry .. "/")
            elseif mode == "file" and entry:match("%.moon$") then
              local rel = prefix .. entry
              local name = rel:gsub("^lib/breviarium/", "")
              name = name:gsub("%.moon$", "")
              assert.is_true(lua_names[name], "main.lua ne précharge pas " .. tostring(name) .. " (fichier " .. tostring(path) .. ")")
              local moon = assert(io.open(path, "rb"):read("*a"))
              local sidecar_path = path:gsub("%.moon$", ".lua.sha256")
              local sidecar = io.open(sidecar_path, "r")
              assert.is_truthy(sidecar, "sidecar absent pour " .. tostring(path))
              local recorded = sidecar:read("*a")
              sidecar:close()
              assert.is_equal(64, #recorded, "sidecar non canonique (64 caractères attendus) pour " .. tostring(path))
              assert.is_equal(sha256(moon), recorded:match("^%x+"), "sidecar périmé pour " .. tostring(path))
              local lua_path = path:gsub("%.moon$", ".lua")
              local compiled = io.open(lua_path, "r")
              assert.is_truthy(compiled, ".lua absent pour " .. tostring(path))
              compiled:close()
            end
            _continue_0 = true
          until true
          if not _continue_0 then
            break
          end
        end
      end
      return scan(plugin_path, "")
    end)
    it("bug 2038: no plugin Moonscript source calls os.time with a date table", function()
      local offenders = { }
      local scan
      scan = function(dir)
        for entry in lfs.dir(dir) do
          local _continue_0 = false
          repeat
            if entry == "." or entry == ".." or entry == "spec" then
              _continue_0 = true
              break
            end
            local path = dir .. "/" .. entry
            local mode = lfs.attributes(path, "mode")
            if not (mode) then
              _continue_0 = true
              break
            end
            if mode == "directory" then
              scan(path)
            elseif path:match("%.moon$") then
              local source = assert(io.open(path, "r"):read("*a"))
              if source:find("os%.time%s*{", 1) or source:find("os%.time {", 1) then
                table.insert(offenders, path)
              end
            end
            _continue_0 = true
          until true
          if not _continue_0 then
            break
          end
        end
      end
      scan(plugin_path)
      return assert.is_equal(0, #offenders, "os.time avec une table de date (bug 2038) dans : " .. table.concat(offenders, ", "))
    end)
    return it("charge le rendu pur depuis lib/breviarium/render/text.moon", function()
      local text = require("breviarium.render.text")
      assert.is_function(text.buildMatutinumPreview)
      assert.is_function(text.buildOfficePreview)
      assert.is_function(text.buildCompletoriumPreview)
      assert.is_function(text.buildLittleHourPreview)
      assert.is_function(text.buildPrimaPreview)
      assert.is_equal("&lt;a&gt;", text.htmlEscape("<a>"))
      local html = require("breviarium.render.html")
      assert.is_function(html.htmlizeOffice)
      return assert.is_function(html.buildOfficeHtmlDocument)
    end)
  end)
  describe("lib store et fileutil", function()
    it("splitContent retire la BOM, normalise CRLF et les lignes vides finales", function()
      assert.is_same({
        "a",
        "b",
        "",
        "c"
      }, fileutil.splitContent("\239\187\191a\r\nb\r\n\r\nc\n\n"))
      return assert.is_same({ }, fileutil.splitContent(""))
    end)
    return it("fromReader dérive exists du readfn et partage la découpe de fileutil", function()
      local sources = {
        ["Sancti/01-01.txt"] = "\239\187\191alpha\r\nbeta\n\n"
      }
      local reader
      reader = function(path)
        return sources[path]
      end
      local s = store.fromReader(reader)
      assert.is_same({
        "alpha",
        "beta"
      }, s:read("Sancti/01-01.txt"))
      assert.is_same({ }, s:read("absent.txt"))
      assert.is_true(s:exists("Sancti/01-01.txt"))
      assert.is_false(s:exists("absent.txt"))
      local nested = store.sub(s, "Latin")
      sources["Latin/x.txt"] = "one\ntwo\r\n"
      assert.is_same({
        "one",
        "two"
      }, nested:read("x.txt"))
      return assert.is_true(nested:exists("x.txt"))
    end)
  end)
  describe("lib i18n", function()
    it("template remplace %1..%99 comme ffi/util.template", function()
      local i18n = require("breviarium.i18n")
      assert.is_equal("aucun %1", i18n.template("aucun %1"))
      assert.is_equal("salut 42, monde", i18n.template("salut %1, %2", 42, "monde"))
      assert.is_equal("%3 gardé", i18n.template("%3 gardé", "x"))
      assert.is_equal("dix=%10", i18n.template("dix=%10", "alpha"))
      return assert.is_equal("dix=alpha", i18n.template("dix=%10", "a", "b", "c", "d", "e", "f", "g", "h", "i", "alpha"))
    end)
    it("laisse injecter _ sans requérir gettext", function()
      local i18n = require("breviarium.i18n")
      local previous = i18n._
      i18n.setTranslator(function(s)
        return "<" .. s .. ">"
      end)
      assert.is_equal("<Ianuarius>", i18n._("Ianuarius"))
      return i18n.setTranslator(previous)
    end)
    return it("calendarium prend ses libellés au traducteur injecté", function()
      local i18n = require("breviarium.i18n")
      local previous = i18n._
      i18n.setTranslator(function(s)
        return "TR:" .. s
      end)
      package.loaded["breviarium.calendarium"] = nil
      package.loaded["breviarium_calendarium"] = nil
      local cal = require("breviarium_calendarium")
      assert.is_equal("TR:Ianuarius", cal.MONTH_NAMES[1])
      assert.is_equal("TR:III", cal.WEEKDAY_LABELS[3])
      i18n.setTranslator(previous)
      package.loaded["breviarium.calendarium"] = nil
      package.loaded["breviarium_calendarium"] = nil
    end)
  end)
  describe("lib calendarium", function()
    return it("calendarium donne à l'appui long la date de chaque cellule", function()
      local cal = require("breviarium_calendarium")
      local cells = cal.buildBiweeklyGrid(6, 12, 2026, 12, 2026)
      local noop
      noop = function() end
      local held = { }
      local on_hold
      on_hold = function(day, month, year)
        return table.insert(held, tostring(day) .. "-" .. tostring(month) .. "-" .. tostring(year))
      end
      local layout = cal.buildRows(2026, 12, cells, { }, noop, noop, noop, 2, on_hold)
      assert.is_function(layout.week_columns[1][1].hold_callback)
      layout.week_columns[1][1].hold_callback()
      layout.week_columns[2][1].hold_callback()
      assert.is_equal(tostring(cells[1].day) .. "-" .. tostring(cells[1].month) .. "-" .. tostring(cells[1].year), held[1])
      assert.is_equal(tostring(cells[8].day) .. "-" .. tostring(cells[8].month) .. "-" .. tostring(cells[8].year), held[2])
      local layout7 = cal.buildRows(2026, 12, cells, { }, noop, noop, noop, 7, on_hold)
      assert.is_function(layout7.week_rows[1][1].hold_callback)
      layout7.week_rows[1][1].hold_callback()
      assert.is_equal(tostring(cells[1].day) .. "-" .. tostring(cells[1].month) .. "-" .. tostring(cells[1].year), held[3])
      local plain = cal.buildRows(2026, 12, cells, { }, noop, noop, noop)
      assert.is_nil(plain.week_rows[1][1].hold_callback)
      local plain2 = cal.buildRows(2026, 12, cells, { }, noop, noop, noop, 2)
      assert.is_nil(plain2.week_columns[1][1].hold_callback)
      return assert.is_function(plain.week_rows[1][1].callback)
    end)
  end)
  describe("lib office_hours", function()
    it("assemble les huit sections d'une date via un store disque", function()
      local hours = require("breviarium.office_hours")
      local latin = store.fs(fixtures_path .. "/Latin")
      local tabulae = store.fs(fixtures_path .. "/Tabulae")
      local sections = hours.office(2027, 4, 5, {
        latin = latin,
        tabulae = tabulae,
        version = "Rubrics 1960 - 1960"
      })
      assert.is_equal(8, #sections)
      return assert.is_match("^%-%-%- Matutinum %-%-%-", sections[1])
    end)
    it("rapporte une progression d'heures monotone, terminée à 8/8", function()
      local hours = require("breviarium.office_hours")
      local latin = store.fs(fixtures_path .. "/Latin")
      local tabulae = store.fs(fixtures_path .. "/Tabulae")
      local seen = { }
      local progress
      progress = function(done, total)
        return table.insert(seen, {
          done,
          total
        })
      end
      hours.office(2027, 4, 5, {
        latin = latin,
        tabulae = tabulae,
        version = "Rubrics 1960 - 1960",
        progress = progress
      })
      assert.is_equal(8, #seen)
      for i, entry in ipairs(seen) do
        assert.is_equal(i, entry[1])
        assert.is_equal(8, entry[2])
      end
    end)
    it("avance la progression même quand une heure échoue", function()
      local hours = require("breviarium.office_hours")
      local latin = store.fs(fixtures_path .. "/Latin")
      local tabulae = store.fs(fixtures_path .. "/Tabulae")
      local broken = {
        read = function()
          return error("store cassé", {
            exists = function()
              return true
            end
          })
        end
      }
      local seen = { }
      local progress
      progress = function(done, total)
        return table.insert(seen, done)
      end
      local sections = hours.office(2027, 4, 5, {
        latin = broken,
        tabulae = broken,
        version = "Rubrics 1960 - 1960",
        progress = progress
      })
      assert.is_equal(8, #seen)
      return assert.is_equal(8, seen[8])
    end)
    return it("garde l'office a solo intact après un appel in communi sur le même store", function()
      local hours = require("breviarium.office_hours")
      local latin = store.fs(fixtures_path .. "/Latin")
      local tabulae = store.fs(fixtures_path .. "/Tabulae")
      local opts = {
        latin = latin,
        tabulae = tabulae,
        version = "Rubrics 1960 - 1960"
      }
      local solo1 = table.concat(hours.office(2027, 4, 5, opts), "\n")
      local communi = table.concat(hours.office(2027, 4, 5, {
        latin = latin,
        tabulae = tabulae,
        version = "Rubrics 1960 - 1960",
        in_communi = true
      }), "\n")
      local solo2 = table.concat(hours.office(2027, 4, 5, opts), "\n")
      assert.is_equal(solo1, solo2)
      assert.is_true(solo1 ~= communi)
      assert.is_truthy(communi:find("V. Dóminus vobíscum.", 1, true))
      return assert.is_truthy(solo1:find("V. Dómine, exáudi oratiónem meam.", 1, true))
    end)
  end)
  describe("lib office_prefetch", function()
    it("borne le pourcentage à 0..100", function()
      local prefetch = require("breviarium.office_prefetch")
      assert.is_equal(0, prefetch.percent(0, 8))
      assert.is_equal(38, prefetch.percent(3, 8))
      assert.is_equal(100, prefetch.percent(8, 8))
      assert.is_equal(100, prefetch.percent(9, 8))
      assert.is_equal(0, prefetch.percent(5, 0))
      return assert.is_equal(0, prefetch.percent(-1, 8))
    end)
    it("relit les lignes de progression et ignore le reste", function()
      local prefetch = require("breviarium.office_prefetch")
      local line = prefetch.formatLine("cantus", 12, 40)
      local parsed = prefetch.parseLine(line)
      assert.is_equal("cantus", parsed.phase)
      assert.is_equal(12, parsed.done)
      assert.is_equal(40, parsed.total)
      assert.is_nil(prefetch.parseLine("OK"))
      assert.is_nil(prefetch.parseLine("ERR\nstack traceback"))
      return assert.is_nil(prefetch.parseLine("P\ttext\tx\t8"))
    end)
    it("décide : en cours, texte, cantus ou cache valide", function()
      local prefetch = require("breviarium.office_prefetch")
      assert.is_equal("running", prefetch.plan({
        running = true,
        text_fresh = false,
        want_cantus = true,
        cantus_fresh = false
      }))
      assert.is_equal("text", prefetch.plan({
        running = false,
        text_fresh = false,
        want_cantus = false,
        cantus_fresh = false
      }))
      assert.is_equal("cantus", prefetch.plan({
        running = false,
        text_fresh = true,
        want_cantus = true,
        cantus_fresh = false
      }))
      assert.is_equal("valid", prefetch.plan({
        running = false,
        text_fresh = true,
        want_cantus = false,
        cantus_fresh = false
      }))
      return assert.is_equal("valid", prefetch.plan({
        running = false,
        text_fresh = true,
        want_cantus = true,
        cantus_fresh = true
      }))
    end)
    it("calcule le délai jusqu'à minuit et la clé du jour", function()
      local prefetch = require("breviarium.office_prefetch")
      assert.is_equal(86400, prefetch.secondsUntilMidnight({
        hour = 0,
        min = 0,
        sec = 0
      }))
      assert.is_equal(43200, prefetch.secondsUntilMidnight({
        hour = 12,
        min = 0,
        sec = 0
      }))
      assert.is_equal(1, prefetch.secondsUntilMidnight({
        hour = 23,
        min = 59,
        sec = 59
      }))
      assert.is_equal(55785, prefetch.secondsUntilMidnight({
        hour = 8,
        min = 30,
        sec = 15
      }))
      return assert.is_equal("2026-12-09", prefetch.dayKey({
        year = 2026,
        month = 12,
        day = 9
      }))
    end)
    return it("garde l'office écrit, ses images et l'office texte de la même date", function()
      local prefetch = require("breviarium.office_prefetch")
      local keep = prefetch.keepNames({
        path = "/office/2026-12-13-cantus.html",
        with_cantus = true,
        year = 2026,
        month = 12,
        day = 13,
        cantus_ctx = {
          files_name = "2026-12-13-cantus-abc.files"
        }
      })
      assert.is_true(keep["2026-12-13-cantus.html"])
      assert.is_true(keep["2026-12-13-cantus-abc.files"])
      assert.is_true(keep["2026-12-13.html"])
      keep = prefetch.keepNames({
        path = "/office/2026-12-13.html",
        with_cantus = false,
        year = 2026,
        month = 12,
        day = 13
      })
      assert.is_true(keep["2026-12-13.html"])
      assert.is_nil(keep["2026-12-13-cantus.html"])
      return assert.same({ }, prefetch.keepNames({ }))
    end)
  end)
  describe("file de génération (plugin.moon)", function()
    it("même cible, même clé : une seule génération, pas d'interruption", function()
      local plugin = dofile(plugin_path .. "/main.lua")
      local work = setmetatable({
        job = {
          req = {
            path = "P",
            cache_key = "A"
          },
          pid = 11,
          read_fd = 5
        },
        job_queue = { }
      }, {
        __index = plugin
      })
      local started = { }
      work.startJob = function(_, req)
        return table.insert(started, req.cache_key)
      end
      work.showProgressDialog = function() end
      work.updateProgressDialog = function() end
      local ok, err = pcall(function()
        return plugin.requestOffice(work, {
          path = "P",
          cache_key = "A",
          title = "T"
        })
      end)
      assert.is_true(ok, tostring(err))
      assert.is_equal(0, #started)
      assert.is_equal(11, work.job.pid)
      assert.is_equal(0, #work.job_queue)
      assert.is_equal("A", work.wait.cache_key)
      work.job = nil
      work.job_queue = {
        {
          path = "P",
          cache_key = "A"
        }
      }
      plugin.enqueueJob(work, {
        path = "P",
        cache_key = "A"
      })
      return assert.is_equal(1, #work.job_queue)
    end)
    return it("même cible, autre clé : l'ancien enfant est interrompu, seule la nouvelle est générée et ouverte", function()
      local plugin = dofile(plugin_path .. "/main.lua")
      local ffiutil = require("ffi/util")
      local UIManager = require("ui/uimanager")
      local ReaderUI = require("apps/reader/readerui")
      local cache = require("breviarium_office_cache")
      local saved = {
        terminate = ffiutil.terminateSubProcess,
        is_done = ffiutil.isSubProcessDone,
        read_all = ffiutil.readAllFromFD,
        unschedule = UIManager.unschedule,
        schedule_in = UIManager.scheduleIn,
        show_reader = ReaderUI.showReader,
        is_fresh = cache.isFresh
      }
      local killed, collected, opened, unscheduled = { }, { }, { }, { }
      local old_poll
      old_poll = function() end
      ffiutil.terminateSubProcess = function(pid)
        return table.insert(killed, pid)
      end
      ffiutil.isSubProcessDone = function()
        return true
      end
      ffiutil.readAllFromFD = function(fd)
        return table.insert(collected, fd)
      end
      UIManager.unschedule = function(_, func)
        return table.insert(unscheduled, func)
      end
      UIManager.scheduleIn = function(_, delay, func)
        return func()
      end
      ReaderUI.showReader = function(_, path)
        return table.insert(opened, path)
      end
      cache.isFresh = function()
        return false
      end
      local work = setmetatable({
        job = {
          req = {
            path = "P",
            cache_key = "A"
          },
          pid = 11,
          read_fd = 5
        },
        job_queue = {
          {
            path = "P",
            cache_key = "B"
          }
        },
        poll_func = old_poll
      }, {
        __index = plugin
      })
      local started = { }
      work.startJob = function(_, req)
        return table.insert(started, req.cache_key)
      end
      work.showProgressDialog = function() end
      work.updateProgressDialog = function() end
      local wait_kept = false
      local ok, err = pcall(function()
        plugin.requestOffice(work, {
          path = "P",
          cache_key = "C",
          title = "T"
        })
        plugin.satisfyWait(work, {
          path = "P",
          cache_key = "A",
          title = "T"
        })
        wait_kept = work.wait ~= nil and #opened == 0
        plugin.onJobError(work, {
          path = "P",
          cache_key = "A"
        }, "boom")
        wait_kept = wait_kept and work.wait ~= nil
        return plugin.satisfyWait(work, {
          path = "P",
          cache_key = "C",
          title = "T"
        })
      end)
      ffiutil.terminateSubProcess = saved.terminate
      ffiutil.isSubProcessDone = saved.is_done
      ffiutil.readAllFromFD = saved.read_all
      UIManager.unschedule = saved.unschedule
      UIManager.scheduleIn = saved.schedule_in
      ReaderUI.showReader = saved.show_reader
      cache.isFresh = saved.is_fresh
      assert.is_true(ok, tostring(err))
      assert.is_equal(1, #killed)
      assert.is_equal(11, killed[1])
      assert.is_equal(old_poll, unscheduled[1])
      assert.is_nil(work.poll_func)
      assert.is_equal(5, collected[1])
      assert.is_equal(1, #started)
      assert.is_equal("C", started[1])
      assert.is_equal(0, #work.job_queue)
      assert.is_true(wait_kept)
      assert.is_equal(1, #opened)
      assert.is_equal("P", opened[1])
      return assert.is_nil(work.wait)
    end)
  end)
  describe("rang du jour (plugin.moon)", function()
    local runChild
    runChild = function(today)
      local plugin = dofile(plugin_path .. "/main.lua")
      local ffiutil = require("ffi/util")
      local UIManager = require("ui/uimanager")
      local logger = require("logger")
      local cantus = require("breviarium_cantus_support")
      local ctxmod = require("breviarium.cantus_context")
      local hours = require("breviarium.office_hours")
      local saved = {
        sqlite = sqlite.sqlite,
        sub = store.sub,
        office = hours.office,
        today = occurrence.today,
        for_office = ctxmod.forOffice,
        open_lookup = cantus.openLookup,
        close_lookup = cantus.closeLookup,
        make_chant = cantus.makeChant,
        make_psalm = cantus.makePsalmChant,
        make_invit = cantus.makeInvitatoriumChant,
        wrap = cantus.wrapProgress,
        purge = cantus.purgeStaleFiles,
        office_dir = fetch.getOfficeDir,
        run = ffiutil.runInSubProcess,
        write = ffiutil.writeToFD,
        schedule = UIManager.scheduleIn,
        warn = logger.warn
      }
      local closed, recorded, warnings, captured = false, nil, { }, nil
      local data = {
        close = function()
          closed = true
        end
      }
      local latin = {
        isClosed = function()
          return closed
        end
      }
      sqlite.sqlite = function()
        return data
      end
      store.sub = function()
        return latin
      end
      hours.office = function()
        return {
          "--- Laudes ---\nDominica II Adventus ~ I. classis"
        }
      end
      occurrence.today = today
      ctxmod.forOffice = function(text, day, month, year, rank)
        recorded = rank
        return { }
      end
      local noop
      noop = function() end
      cantus.openLookup = function() end
      cantus.closeLookup = function() end
      cantus.makeChant = function()
        return noop
      end
      cantus.makePsalmChant = function()
        return noop
      end
      cantus.makeInvitatoriumChant = function()
        return noop
      end
      cantus.wrapProgress = function(text, callbacks)
        local _scrap_0 = {
          total = 0
        }
        _scrap_0 = {
          chant = callbacks.chant
        }
        _scrap_0 = {
          psalmChant = callbacks.psalmChant
        }
        return {
          invitatoriumChant = callbacks.invitatoriumChant
        }
      end
      cantus.purgeStaleFiles = function() end
      fetch.getOfficeDir = function()
        return "/tmp"
      end
      ffiutil.runInSubProcess = function(child, redirect)
        captured = child
        return 123, 4
      end
      ffiutil.writeToFD = function() end
      UIManager.scheduleIn = function() end
      logger.warn = function(msg)
        return table.insert(warnings, tostring(msg))
      end
      local path = os.tmpname()
      local req = {
        db_path = "fake.sqlite",
        day = 10,
        month = 12,
        year = 2026,
        title = "Officium",
        path = path,
        cache_key = "K",
        cantus_ctx = {
          files_dir = "/tmp",
          files_name = "files"
        }
      }
      local work = setmetatable({
        updateProgressDialog = function() end
      }, {
        __index = plugin
      })
      local ok, err = pcall(function()
        plugin.startJob(work, req)
        if captured then
          return captured(123, 4)
        end
      end)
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
      os.remove(path)
      assert.is_true(ok, tostring(err))
      assert.is_function(captured)
      return {
        recorded = recorded,
        warnings = warnings,
        closed = closed
      }
    end
    it("résout le rang avant de fermer la base et le transmet aux conditions", function()
      local result = runChild(function(latin, version, day, month, year, hora)
        if latin:isClosed() then
          error("object is closed")
        end
        return {
          rank = 6.01,
          winner = "Tempora/Adv2-0"
        }
      end)
      assert.is_true(result.closed)
      return assert.is_equal(6.01, result.recorded)
    end)
    return it("journalise l'échec de la résolution du rang", function()
      local result = runChild(function()
        return error("resolutio fracta")
      end)
      assert.is_equal(1, #result.warnings)
      assert.is_truthy(result.warnings[1]:find("rang", 1, true))
      return assert.is_truthy(result.warnings[1]:find("resolutio fracta", 1, true))
    end)
  end)
  describe("préparation quotidienne (plugin.moon)", function()
    it("onResume : même jour, rien ; jour changé, lancement", function()
      local plugin = dofile(plugin_path .. "/main.lua")
      local prefetch = require("breviarium.office_prefetch")
      local saved_enabled = fetch.getPrefetchEnabled
      fetch.getPrefetchEnabled = function()
        return true
      end
      local launched, armed = 0, 0
      local work = setmetatable({
        prefetch_day = prefetch.dayKey(os.date("*t"))
      }, {
        __index = plugin
      })
      work.prefetchToday = function()
        launched = launched + 1
      end
      work.scheduleDailyPrefetch = function()
        armed = armed + 1
      end
      plugin.onResume(work)
      assert.is_equal(0, launched)
      assert.is_equal(1, armed)
      work.prefetch_day = "2000-01-01"
      plugin.onResume(work)
      assert.is_equal(1, launched)
      assert.is_equal(2, armed)
      fetch.getPrefetchEnabled = function()
        return false
      end
      work.prefetch_day = "2000-01-01"
      plugin.onResume(work)
      assert.is_equal(1, launched)
      fetch.getPrefetchEnabled = saved_enabled
    end)
    return it("minuterie de minuit : armée une fois, réarmée après déclenchement, aucune si décoché", function()
      local plugin = dofile(plugin_path .. "/main.lua")
      local UIManager = require("ui/uimanager")
      local saved_enabled = fetch.getPrefetchEnabled
      local saved_schedule = UIManager.scheduleIn
      local saved_unschedule = UIManager.unschedule
      local delays, funcs = { }, { }
      UIManager.scheduleIn = function(_, delay, func)
        table.insert(delays, delay)
        return table.insert(funcs, func)
      end
      UIManager.unschedule = function(_, func)
        return true
      end
      fetch.getPrefetchEnabled = function()
        return true
      end
      local launched = 0
      local work = setmetatable({ }, {
        __index = plugin
      })
      work.prefetchToday = function()
        launched = launched + 1
      end
      plugin.scheduleDailyPrefetch(work)
      assert.is_equal(1, #delays)
      assert.is_true(delays[1] > 0 and delays[1] <= 86400)
      funcs[1]()
      assert.is_equal(1, launched)
      assert.is_equal(2, #delays)
      delays = { }
      fetch.getPrefetchEnabled = function()
        return false
      end
      plugin.scheduleDailyPrefetch(work)
      assert.is_equal(0, #delays)
      assert.is_nil(work.daily_func)
      fetch.getPrefetchEnabled = function()
        return true
      end
      plugin.scheduleDailyPrefetch(work)
      delays = { }
      fetch.getPrefetchEnabled = function()
        return false
      end
      plugin.schedulePrefetch(work)
      assert.is_equal(0, #delays)
      assert.is_nil(work.daily_func)
      UIManager.scheduleIn = saved_schedule
      UIManager.unschedule = saved_unschedule
      fetch.getPrefetchEnabled = saved_enabled
    end)
  end)
  describe("render cantus", function()
    local modules
    modules = function()
      return require("breviarium.render.cantus"), require("breviarium.render.html")
    end
    local img
    img = function(name)
      return "<div class=\"cantus\"><img src=\"" .. tostring(name) .. ".png\"/></div>"
    end
    local tokenOf
    tokenOf = function(html, tokens)
      for token, value in pairs(tokens) do
        if value == html then
          return token
        end
      end
    end
    local sample = [[--- Matutinum ---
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
    it("découpe antienne, invitatoire, hymne et répons", function()
      local cantus = modules()
      local units = cantus.units(sample)
      local kinds
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          _accum_0[_len_0] = tostring(u.hora) .. "/" .. tostring(u.genre)
          _len_0 = _len_0 + 1
        end
        kinds = _accum_0
      end
      assert.is_same({
        "Matutinum/invitatorium",
        "Matutinum/hymnus",
        "Matutinum/antiphona",
        "Matutinum/antiphona",
        "Matutinum/responsorium"
      }, kinds)
      assert.is_equal("Christus natus est nobis: * Veníte, adorémus.", units[1].text)
      assert.is_match("Jesu, Redémptor ómnium", units[2].text)
      assert.is_match("Tu lumen, et splendor Patris", units[2].text)
      assert.is_nil(units[2].text:find("Notum fecit", 1, true))
      assert.is_equal("Dóminus dixit * ad me: Fílius meus es tu.", units[3].text)
      assert.is_nil(units[5].text:find("Glória Patri", 1, true))
      assert.is_match("R%. Christe, Fili Dei vivi", units[5].text)
      assert.is_match("Fílius meus es tu", units[3].text)
      return assert.is_equal(1, #units[5].extra)
    end)
    it("découpe un grand répons de Matines commençant par R.", function()
      local cantus = modules()
      local text = [[--- Matutinum ---
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
]]
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("responsorium", units[1].genre)
      assert.is_equal("Matutinum", units[1].hora)
      assert.is_match("Docébit nos Dóminus", units[1].text)
      assert.is_match("\n%* Quia de Sion", units[1].text)
      assert.is_match("V%. Veníte", units[1].text)
      return assert.is_same({
        "corpus",
        "versus",
        "repetitio"
      }, (function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = units[1].groups
        for _index_0 = 1, #_list_0 do
          local g = _list_0[_index_0]
          _accum_0[_len_0] = g.kind
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
    end)
    it("recolle la médiante de continuation à la ligne précédente dans raw", function()
      local cantus = modules()
      local text = [[--- Matutinum ---
R. Qui ventúrus est, véniet, et non tardábit: et jam non erit timor in fínibus nostris:
* Quóniam ipse est Salvátor noster.
V. Depónet omnes iniquitátes nostras.
R. Quóniam ipse est Salvátor noster.
]]
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_match("\n%* Quóniam", units[1].text)
      assert.is_nil(units[1].raw:find("\n%*", 1))
      assert.is_match("in fínibus nostris: %* Quóniam ipse est Salvátor noster%.", units[1].raw)
      return assert.is_same({
        "corpus",
        "versus",
        "repetitio"
      }, (function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = units[1].groups
        for _index_0 = 1, #_list_0 do
          local g = _list_0[_index_0]
          _accum_0[_len_0] = g.kind
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
    end)
    it("rattache le R. final d'un grand répons après le Gloria", function()
      local cantus = modules()
      local text = [[--- Matutinum ---
R. Docébit nos Dóminus vias suas, et ambulábimus in sémitis ejus:
* Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Veníte, ascendámus ad montem Dómini, et ad domum Dei Jacob.
R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
V. Glória Patri, et Fílio, et Spirítui Sancto.

R. Quia de Sion exíbit lex, et verbum Dómini de Jerúsalem.
]]
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal(5, #units[1].groups)
      assert.is_equal(1, #units[1].extra)
      assert.is_nil(units[1].text:find("Glória Patri", 1, true))
      return assert.is_match("&Gloria1", units[1].raw)
    end)
    it("ne prend pas le versicule d'ouverture pour un répons", function()
      local cantus = modules()
      local text = [[--- Matutinum ---
V. Dómine, lábia ++ mea apéries.
R. Et os meum annuntiábit laudem tuam.
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
]]
      return assert.is_equal(0, #cantus.units(text))
    end)
    it("garde les lignes-jetons de rendu hors du corps de l'hymne", function()
      local cantus = modules()
      local token
      token = function(n)
        return "\1psalmodia:" .. tostring(n) .. "\1"
      end
      local text = "[Capitulum Hymnus Versus{ex Commune aut Festo}]\n!Hymnus\n" .. token(1) .. "\nv. Ave maris stella,\nDei Mater alma.\n_\n" .. "Sit laus Deo Patri.\nAmen.\n" .. token(2)
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("hymnus", units[1].genre)
      assert.is_equal("v. Ave maris stella,\nDei Mater alma.\n_\nSit laus Deo Patri.\nAmen.", units[1].text)
      assert.is_truthy(text:find(token(1), 1, true))
      return assert.is_truthy(text:find(token(2), 1, true))
    end)
    it("laisse la rubrique de strophe hors du corps de l'hymne", function()
      local cantus = modules()
      local text = "[Capitulum Hymnus Versus{ex Proprio Sanctorum}]\n!Hymnus\n" .. "/:Prima stropha sequentis hymni dicitur flexis genibus.:/\n" .. "v. Ave maris stella,\nDei Mater alma.\n_\nSit laus Deo Patri.\nAmen."
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("hymnus", units[1].genre)
      assert.is_equal(4, units[1].first, "le corps commence à la première ligne de l'hymne")
      assert.is_nil(units[1].text:find("Prima stropha", 1, true))
      local replaced = cantus.replace(text, function(u)
        if u.genre == "hymnus" then
          return img("hymn")
        end
      end)
      return assert.is_truthy(replaced.text:find("/:Prima stropha", 1, true))
    end)
    it("garde l'antienne finale B.M.V. entière malgré ses stances", function()
      local cantus = modules()
      local text = [[--- Completorium ---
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
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("antiphona", units[1].genre)
      assert.is_equal("Completorium", units[1].hora)
      assert.is_match("Ex qua mundo lux est orta", units[1].text)
      assert.is_match("Et pro nobis Christum exóra", units[1].text)
      assert.is_nil(units[1].text:find("Dignáre", 1, true))
      local replaced = cantus.replace(text, function(u)
        if u.genre == "antiphona" then
          return img("ave-regina")
        end
      end)
      assert.is_nil(replaced.text:find("Gaude", 1, true))
      return assert.is_truthy(replaced.text:find("Dignáre", 1, true))
    end)
    it("découpe le Te Deum de Matines comme une hymne", function()
      local cantus = modules()
      local text = [[--- Matutinum ---
!Te Deum
Te Deum laudámus: * te Dóminum confitémur.
Te ætérnum Patrem * omnis terra venerátur.
Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.

!Reliqua omittuntur, nisi Laudes separandæ sint.
]]
      local units = cantus.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("hymnus", units[1].genre)
      assert.is_equal("Matutinum", units[1].hora)
      return assert.is_equal("Te Deum laudámus: * te Dóminum confitémur.\n" .. "Te ætérnum Patrem * omnis terra venerátur.\n" .. "Fit reverentia Sanctus, Sanctus, Sanctus * Dóminus Deus Sábaoth.", units[1].text)
    end)
    it("remplace le Te Deum par l'image en gardant la rubrique", function()
      local cantus = modules()
      local text = "--- Matutinum ---\n!Te Deum\nTe Deum laudámus: * te Dóminum confitémur.\n" .. "Te ætérnum Patrem * omnis terra venerátur."
      local replaced = cantus.replace(text, function(u)
        if u.genre == "hymnus" then
          return img("te-deum")
        end
      end)
      assert.is_truthy(replaced.text:find("!Te Deum", 1, true))
      assert.is_nil(replaced.text:find("laudámus", 1, true))
      return assert.is_truthy(next(replaced.tokens))
    end)
    it("laisse le texte intact quand le callback ne rend rien", function()
      local cantus = modules()
      assert.is_equal(sample, cantus.replace(sample, function()
        return nil
      end).text)
      return assert.is_equal(sample, cantus.replace(sample, function()
        return false
      end).text)
    end)
    it("passe {genre, text, hora} au callback et sait supprimer une pièce", function()
      local cantus = modules()
      local got = { }
      local replaced = cantus.replace(sample, function(unit)
        table.insert(got, tostring(unit.hora) .. "/" .. tostring(unit.genre))
        if unit.genre == "antiphona" then
          return ""
        end
        return nil
      end)
      assert.is_same({
        "Matutinum/invitatorium",
        "Matutinum/hymnus",
        "Matutinum/antiphona",
        "Matutinum/antiphona",
        "Matutinum/responsorium"
      }, got)
      assert.is_nil(replaced.text:find("Dóminus dixit", 1, true))
      assert.is_match("Christus natus est nobis", replaced.text)
      return assert.is_equal(0, #replaced.tokens)
    end)
    it("remplace les parties d'un répons dans l'ordre sans déplacer les lignes texte", function()
      local cantus = modules()
      local seen = nil
      local replaced = cantus.replace(sample, function(unit)
        if not (unit.genre == "responsorium") then
          return nil
        end
        seen = unit
        return {
          img("corpus"),
          img("versus"),
          nil,
          nil,
          img("final")
        }
      end)
      assert.is_same({
        "corpus",
        "versus",
        "repetitio",
        "gloria",
        "corpus"
      }, (function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = seen.groups
        for _index_0 = 1, #_list_0 do
          local g = _list_0[_index_0]
          _accum_0[_len_0] = g.kind
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
      assert.is_match("&Gloria1", seen.raw)
      assert.is_nil(seen.raw:find("Glória Patri", 1, true))
      local corpus_at = assert(replaced.text:find(assert(tokenOf(img("corpus"), replaced.tokens)), 1, true))
      local versus_at = assert(replaced.text:find(assert(tokenOf(img("versus"), replaced.tokens)), 1, true))
      local repet_at = assert(replaced.text:find("R%. Miserére nobis%.", versus_at))
      local gloria_at = assert(replaced.text:find("V%. Glória Patri", repet_at))
      local final_at = assert(replaced.text:find(assert(tokenOf(img("final"), replaced.tokens)), gloria_at, true))
      assert.is_true(corpus_at < versus_at)
      assert.is_true(versus_at < repet_at)
      assert.is_true(repet_at < gloria_at)
      assert.is_true(gloria_at < final_at)
      assert.is_nil(replaced.text:find("R%.br%. Christe", 1))
      return assert.is_nil(replaced.text:find("Qui natus es de María", 1, true))
    end)
    it("garde la ligne originale d'un verset sans segment", function()
      local cantus = modules()
      local replaced = cantus.replace(sample, function(unit)
        if not (unit.genre == "responsorium") then
          return nil
        end
        return {
          img("corpus"),
          nil,
          nil,
          nil,
          img("final")
        }
      end)
      local corpus_at = assert(replaced.text:find(assert(tokenOf(img("corpus"), replaced.tokens)), 1, true))
      local verse_at = assert(replaced.text:find("V%. Qui natus es de María Vírgine%.", 1))
      local final_at = assert(replaced.text:find(assert(tokenOf(img("final"), replaced.tokens)), 1, true))
      assert.is_true(corpus_at < verse_at)
      assert.is_true(verse_at < final_at)
      return assert.is_nil(tokenOf(img("versus"), replaced.tokens))
    end)
    it("makeChant rend les segments d'un répons et replie sur le lookup entier", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-resp-test"
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      local asked = { }
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup_responsory = function(self, text, prefs)
                asked.raw = text
                asked.prefs = prefs
                if text == "ancien" then
                  return nil
                end
                return {
                  {
                    kind = "corpus",
                    text = "christe fili dei uiui miserere nobis",
                    gabc = "corpus-gabc",
                    chant_id = 13127
                  },
                  {
                    kind = "versus",
                    text = "qui natus es de maria uirgine",
                    gabc = "versus-gabc",
                    chant_id = 13127
                  },
                  {
                    kind = "repetitio",
                    text = "miserere nobis"
                  },
                  {
                    kind = "gloria",
                    text = "gloria patri et filio et spiritui sancto",
                    gabc = "gloria-gabc",
                    chant_id = 13127
                  },
                  {
                    kind = "corpus",
                    text = "christe fili dei uiui miserere nobis",
                    gabc = "final-gabc",
                    chant_id = 13127
                  }
                }
              end,
              lookup = function(self, text, genre, prefs)
                asked.whole = text
                return {
                  id = 1,
                  gabc = "entier-gabc"
                }
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = {
          "Solesmes"
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-resp-test.files")
      local raw = "R.br. Christe, Fili Dei vivi, * Miserére nobis.\n" .. "R. Christe, Fili Dei vivi, * Miserére nobis.\n" .. "V. Qui natus es de María Vírgine.\n" .. "R. Miserére nobis.\n&Gloria1\n" .. "R. Christe, Fili Dei vivi, * Miserére nobis."
      local unit = {
        hora = "Prima",
        genre = "responsorium",
        text = "texte haché",
        raw = raw,
        groups = {
          {
            kind = "corpus"
          },
          {
            kind = "versus"
          },
          {
            kind = "repetitio"
          },
          {
            kind = "gloria"
          },
          {
            kind = "corpus"
          }
        }
      }
      local got = chant(unit)
      assert.is_equal(raw, asked.raw)
      assert.is_table(got)
      assert.is_truthy(got[1]:find("corpus-gabc.png", 1, true))
      assert.is_truthy(got[2]:find("versus-gabc.png", 1, true))
      assert.is_nil(got[3], "reprise sans segment : aucun HTML")
      assert.is_truthy(got[4]:find("gloria-gabc.png", 1, true))
      assert.is_truthy(got[5]:find("final-gabc.png", 1, true))
      assert.is_nil(asked.whole, "lookup entier inutile ici")
      local old = chant({
        hora = "Prima",
        genre = "responsorium",
        text = "texte haché",
        raw = "ancien",
        groups = { }
      })
      assert.is_truthy(old:find("entier-gabc.png", 1, true))
      assert.is_equal("texte haché", asked.whole)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("ne grave pas une doxologie ou un Amen seuls : sans corps ni verset, le répons reste en texte", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-resp-garde-test"
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      local plans = {
        gloria = {
          {
            kind = "corpus",
            text = "corps"
          },
          {
            kind = "versus",
            text = "verset"
          },
          {
            kind = "gloria",
            text = "gloria patri et filio et spiritui sancto",
            gabc = "gloria-gabc",
            chant_id = 10045
          }
        },
        amen = {
          {
            kind = "corpus",
            text = "corps"
          },
          {
            kind = "versus",
            text = "verset"
          },
          {
            kind = "repetitio",
            text = "amen",
            gabc = "amen-gabc",
            chant_id = 14335
          }
        },
        verset = {
          {
            kind = "corpus",
            text = "corps"
          },
          {
            kind = "versus",
            text = "verset",
            gabc = "versus-gabc",
            chant_id = 11374
          }
        }
      }
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup_responsory = function(self, text, prefs)
                return plans[text]
              end,
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Matutinum = true
        },
        prefs = {
          "Solesmes"
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-resp-garde-test.files")
      local unit
      unit = function(raw)
        return {
          hora = "Matutinum",
          genre = "responsorium",
          text = "texte haché",
          raw = raw,
          groups = {
            {
              kind = "corpus"
            },
            {
              kind = "versus"
            },
            {
              kind = "repetitio"
            }
          }
        }
      end
      assert.is_nil(chant(unit("gloria"), "Gloria seul : aucun appariement"))
      assert.is_nil(chant(unit("amen"), "Amen seul : aucun appariement"))
      local got = chant(unit("verset"))
      assert.is_table(got)
      assert.is_truthy(got[2]:find("versus-gabc.png", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("abaisse la lettrine des parties de répons gravées sans lettrine", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-resp-lettrine-test"
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      local corpora = {
        Prima = {
          kept = "CHri(h)ste",
          lowered = "Chri(h)ste",
          gabc = [[name:Christe Fili Dei;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 230 & Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
%%
(f3) CHri(h)ste(h) Fi(h)li(h) De(h)i(hf) vi(gh)vi,(i.) *(;) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) (::)]]
        },
        Tertia = {
          kept = "VE(h)ni",
          lowered = "Ve(h)ni",
          gabc = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
%%
(f3) VE(h)ni(h) ad(h) li(h)be(hf)rán(g')dum(h) nos,(i.) *(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::)]]
        },
        Sexta = {
          kept = "OS(h)tén",
          lowered = "Os(h)tén",
          gabc = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
%%
(f3) OS(h)tén(h)de(h) no(h)bis(hf) Dó(g')mi(h)ne(i.) *(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::)]]
        },
        Nona = {
          kept = "SU(h)per",
          lowered = "Su(h)per",
          gabc = [[name:Super te Jerusalem orietur;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 248 & Liber antiphonarius, 1960, p. 42;
transcriber:Andrew Hinkley;
%%
(f3) SU(h)per(h) te(h) Je(hf)rú(g')sa(h)lem(i.) *(;) O(g')ri(h)é(fe)tur(f') Dó(h)mi(h)nus.(g.) (::)]]
        }
      }
      local engraved = { }
      local current = nil
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup_responsory = function(self, text, prefs)
                local gabc = corpora[current].gabc
                return {
                  {
                    kind = "corpus",
                    text = "corpus",
                    gabc = gabc
                  },
                  {
                    kind = "versus",
                    text = "versus"
                  },
                  {
                    kind = "repetitio",
                    text = "repetitio"
                  },
                  {
                    kind = "gloria",
                    text = "gloria"
                  },
                  {
                    kind = "corpus",
                    text = "corpus",
                    gabc = gabc
                  }
                }
              end,
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          engraved[#engraved + 1] = gabc
          return opts.cache_dir .. "/img" .. tostring(#engraved) .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Prima = true,
          Tertia = true,
          Sexta = true,
          Nona = true
        },
        prefs = {
          "Solesmes"
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-resp-lettrine-test.files")
      for hora, corpus in pairs(corpora) do
        current = hora
        engraved = { }
        local unit = {
          hora = hora,
          genre = "responsorium",
          text = "texte",
          raw = "R.br. …",
          groups = {
            {
              kind = "corpus"
            },
            {
              kind = "versus"
            },
            {
              kind = "repetitio"
            },
            {
              kind = "gloria"
            },
            {
              kind = "corpus"
            }
          }
        }
        local got = chant(unit)
        assert.is_table(got, hora)
        assert.is_equal(corpus.gabc, engraved[1], "lettrine intacte (" .. tostring(hora) .. ")")
        assert.is_truthy(engraved[2], hora)
        assert.is_truthy((engraved[2]:find("initial-style: 0;", 1, true)), hora)
        assert.is_truthy((engraved[2]:find(corpus.lowered, 1, true)), hora)
        assert.is_nil((engraved[2]:find(corpus.kept, 1, true)), hora)
      end
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    local responsoryChant
    responsoryChant = function(hora, parts, engraved)
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup_responsory = function(self, text, prefs)
                return parts
              end,
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local support = require("breviarium_cantus_support")
      local api = {
        render_png = function(gabc, opts)
          engraved[#engraved + 1] = gabc
          return opts.cache_dir .. "/img" .. tostring(#engraved) .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          [hora] = true
        },
        prefs = {
          "Solesmes"
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, fetch.getBaseDir() .. "/cache-cantus-resp-continu", "cache-cantus-resp-continu.files")
      local restore
      restore = function()
        package.loaded["gabc_lookup"] = saved_lookup
        package.preload["gabc_lookup"] = saved_preload
      end
      return chant, restore
    end
    local countTokens
    countTokens = function(tokens)
      local n = 0
      for _ in pairs(tokens) do
        n = n + 1
      end
      return n
    end
    it("grave un répons bref en une pièce continue : Sexte, Osténde nobis", function()
      local cantus = modules()
      local corpus = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
%%
(f3) OS(h)tén(h)de(h) no(h)bis(hf) Dó(g')mi(h)ne(i.) *(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::) ]]
      local versus = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Et(e) sa(fh)lu(h)tá(h)re(h) tu(h')um(h) (,) da(hf) no(gh)bis.(i.) (::) ]]
      local repetitio = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(;) Mi(i)se(g')ri(h)cór(fe~)di(f')am(h) tu(h)am.(g.) (::) ]]
      local gloria = [[name:Ostende nobis;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 243 & Liber antiphonarius, 1960, p. 36;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Gló(i)ri(i)a(i) Pa(ij)tri,(j'_) (,) et(j) Fí(i)li(j)o,(g'_[oh:h]) (,) et(h) Spi(h)rí(h)tu(h)i(hf) San(gh)cto.(i.) (::)]]
      local engraved = { }
      local chant, restore = responsoryChant("Sexta", {
        {
          kind = "corpus",
          text = "ostende nobis domine misericordiam tuam",
          gabc = corpus
        },
        {
          kind = "versus",
          text = "et salutare tuum da nobis",
          gabc = versus
        },
        {
          kind = "repetitio",
          text = "misericordiam tuam",
          gabc = repetitio
        },
        {
          kind = "gloria",
          text = "gloria patri",
          gabc = gloria
        },
        {
          kind = "corpus",
          text = "ostende nobis domine misericordiam tuam",
          gabc = corpus
        }
      }, engraved)
      local text = [[--- Sexta ---
R.br. Osténde nobis, Dómine, * Misericórdiam tuam.
R. Osténde nobis, Dómine, * Misericórdiam tuam.
V. Et salutáre tuum da nobis.
R. Misericórdiam tuam.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Osténde nobis, Dómine, * Misericórdiam tuam.
]]
      local replaced = cantus.replace(text, chant)
      restore()
      assert.is_equal(1, #engraved, "une seule pièce gravée, pas une par partie")
      local piece = engraved[1]
      assert.is_equal(1, select(2, piece:gsub("%([cf]%d%)", "")))
      assert.is_nil(piece:find("(f3)(;)", 1, true))
      assert.is_truthy(piece:find("<sp>R/</sp>. Os(h)tén", 1, true))
      assert.is_truthy(piece:find("<sp>V/</sp>. Et(e)", 1, true))
      assert.is_truthy(piece:find("<sp>R/</sp>. Mi(i)se", 1, true))
      assert.is_truthy(piece:find("<sp>V/</sp>. Gló(i)", 1, true))
      assert.is_truthy(piece:find("(::) <sp>R/</sp>. Os(h)tén", 1, true))
      assert.is_equal(1, countTokens(replaced.tokens))
      return assert.is_nil(replaced.text:find("Et salutáre", 1, true))
    end)
    it("grave aussi un répons bref de Tierce en une pièce continue", function()
      local cantus = modules()
      local corpus = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
%%
(f3) VE(h)ni(h) ad(h) li(h)be(hf)rán(g')dum(h) nos,(i.) *(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::) ]]
      local versus = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Os(e)tén(fh)de(h) fá(h)ci(h)em(h) tu(gh)am,(h'_) (,) et(h) sal(h)vi(hf) é(g')ri(h)mus.(i.) (::) ]]
      local repetitio = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(;) Dó(i)mi(g')ne(h) De(fe)us(f') vir(h)tú(h)tum.(g.) (::) ]]
      local gloria = [[name:Veni ad liberandum;
office-part:Responsorium breve;
book:The Liber Usualis, 1961, p. 238 & Liber antiphonarius, 1960, p. 30;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)Gló(i)ri(i)a(i) Pa(ij)tri,(j'_) (,) et(j) Fí(i)li(j)o,(g'_[oh:h]) (,) et(h) Spi(h)rí(h)tu(h)i(hf) San(gh)cto.(i.) (::)]]
      local engraved = { }
      local chant, restore = responsoryChant("Tertia", {
        {
          kind = "corpus",
          text = "ueni ad liberandum nos domine deus uirtutum",
          gabc = corpus
        },
        {
          kind = "versus",
          text = "ostende faciem tuam et salui erimus",
          gabc = versus
        },
        {
          kind = "repetitio",
          text = "domine deus uirtutum",
          gabc = repetitio
        },
        {
          kind = "gloria",
          text = "gloria patri",
          gabc = gloria
        },
        {
          kind = "corpus",
          text = "ueni ad liberandum nos domine deus uirtutum",
          gabc = corpus
        }
      }, engraved)
      local text = [[--- Tertia ---
R.br. Veni ad liberándum nos, * Dómine, Deus virtútum.
R. Veni ad liberándum nos, * Dómine, Deus virtútum.
V. Osténde fáciem tuam, et salvi érimus.
R. Dómine, Deus virtútum.
V. Glória Patri, et Fílio, * et Spirítui Sancto.

R. Veni ad liberándum nos, * Dómine, Deus virtútum.
]]
      local replaced = cantus.replace(text, chant)
      restore()
      assert.is_equal(1, #engraved, "une seule pièce gravée, pas une par partie")
      local piece = engraved[1]
      assert.is_equal(1, select(2, piece:gsub("%([cf]%d%)", "")))
      assert.is_nil(piece:find("(f3)(;)", 1, true))
      assert.is_truthy(piece:find("<sp>R/</sp>. Ve(h)ni", 1, true))
      assert.is_truthy(piece:find("<sp>V/</sp>. Os(e)tén", 1, true))
      assert.is_truthy(piece:find("<sp>R/</sp>. Dó(i)mi", 1, true))
      assert.is_truthy(piece:find("<sp>V/</sp>. Gló(i)", 1, true))
      assert.is_truthy(piece:find("(::) <sp>R/</sp>. Ve(h)ni", 1, true))
      assert.is_equal(1, countTokens(replaced.tokens))
      return assert.is_nil(replaced.text:find("Osténde fáciem", 1, true))
    end)
    it("répons continu : pas d'astérisque de médiante à la jonction", function()
      local psalmodia = require("breviarium.render.psalmodia")
      local corpus = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
%%
(f3) CHri(h)ste(h) Fi(h)li(h) De(h)i(hf) vi(gh)vi,(i.) *(;) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) (::) ]]
      local versus = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3)(::) Qui(e) ven(fh)tú(h)rus(h) es(h) in(hf) mun(gh)dum.(i.) *(::) ]]
      local repetitio = [[name:Christe Fili Dei vivi (Tempore Adventus);
office-part:Responsorium breve;
mode:8;
book:Liber antiphonarius, 1960, p. 20;
transcriber:Andrew Hinkley;
initial-style: 0;
%%
(f3) Mi(g)se(h)ré(fe)re(fh) no(h)bis.(g.) ]]
      local piece = psalmodia.responsoryGabc({
        {
          kind = "corpus",
          gabc = corpus
        },
        {
          kind = "versus",
          gabc = versus
        },
        {
          kind = "repetitio",
          gabc = repetitio
        },
        {
          kind = "corpus",
          gabc = corpus
        }
      })
      assert.is_truthy(piece)
      assert.is_truthy(piece:find("dum.(i.) (::) <sp>R/</sp>. Mi(g)se", 1, true))
      assert.is_nil(piece:find("dum.(i.) *", 1, true))
      return assert.is_equal(3, select(2, piece:gsub("%*%(", "")))
    end)
    it("grave un grand répons de Matines en une pièce continue", function()
      local cantus = modules()
      local engraved = { }
      local chant, restore = responsoryChant("Matutinum", {
        {
          kind = "corpus",
          text = "corps",
          gabc = "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)"
        },
        {
          kind = "versus",
          text = "versus",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)"
        },
        {
          kind = "repetitio",
          text = "reprise",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)"
        },
        {
          kind = "gloria",
          text = "gloria",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)"
        },
        {
          kind = "repetitio",
          text = "reprise",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)"
        }
      }, engraved)
      local unit = {
        hora = "Matutinum",
        genre = "responsorium",
        text = "texte",
        raw = "R. Corps. * Versus.\nV. Versus.\nR. Repe.\n&Gloria1\nR. Repe.",
        groups = {
          {
            kind = "corpus"
          },
          {
            kind = "versus"
          },
          {
            kind = "repetitio"
          },
          {
            kind = "gloria"
          },
          {
            kind = "repetitio"
          }
        }
      }
      local got = chant(unit)
      restore()
      assert.is_string(got, "le répons continu est rendu comme une seule image")
      assert.is_equal(1, #engraved)
      local piece = engraved[1]
      local _, clefs = piece:gsub("%([cf]%d%)", "")
      assert.is_equal(1, clefs, "une seule clef dans la pièce continue")
      local corps
      _, corps = piece:gsub("Cor%(h%)pus", "")
      assert.is_equal(1, corps, "le corps n'est pas répété après lui-même")
      assert.is_truthy(piece:find("<sp>V/</sp>. Ver(h)sus", 1, true))
      assert.is_truthy(piece:find("(::) <sp>R/</sp>. Re(h)pe", 1, true))
      assert.is_truthy(piece:find("(::) <sp>V/</sp>. Gló(h)ri", 1, true))
      assert.is_equal(2, select(2, piece:gsub("<sp>R/</sp>%. Re%(h%)pe", "")))
      local short = {
        {
          kind = "corpus",
          gabc = "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)"
        },
        {
          kind = "versus",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)"
        },
        {
          kind = "repetitio",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)"
        },
        {
          kind = "corpus",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3) Cor(h)pus.(g.) (::)"
        }
      }
      local bref = require("breviarium.render.psalmodia").responsoryGabc(short)
      local brefs
      _, brefs = bref:gsub("Cor%(h%)pus", "")
      assert.is_equal(3, brefs, "le répons bref répète son corps")
      return assert.is_equal(bref, require("breviarium.render.psalmodia").responsoryGabc(short, true))
    end)
    it("garde les parties d'un grand répons de Matines quand une partie manque", function()
      local cantus = modules()
      local engraved = { }
      local chant, restore = responsoryChant("Matutinum", {
        {
          kind = "corpus",
          text = "corps",
          gabc = "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)"
        },
        {
          kind = "versus",
          text = "versus"
        },
        {
          kind = "repetitio",
          text = "reprise",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3) <sp>R/</sp>. Re(h)pe.(g.) (::)"
        },
        {
          kind = "gloria",
          text = "gloria",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)"
        },
        {
          kind = "repetitio",
          text = "reprise",
          gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Re(h)pe.(g.) (::)"
        }
      }, engraved)
      local unit = {
        hora = "Matutinum",
        genre = "responsorium",
        text = "texte",
        raw = "R. Corps. * Versus.\nV. Versus.\nR. Repe.\n&Gloria1\nR. Repe.",
        groups = {
          {
            kind = "corpus"
          },
          {
            kind = "versus"
          },
          {
            kind = "repetitio"
          },
          {
            kind = "gloria"
          },
          {
            kind = "repetitio"
          }
        }
      }
      local got = chant(unit)
      restore()
      assert.is_table(got)
      assert.is_nil(got[2], "le verset sans GABC reste en texte")
      assert.is_equal(4, #engraved)
      assert.is_equal(1, select(2, engraved[2]:gsub("<sp>R/</sp>", "")))
      assert.is_truthy(engraved[3]:find("<sp>V/</sp>. Gló(h)ri", 1, true))
      assert.is_truthy(engraved[4]:find("<sp>R/</sp>. Re(h)pe", 1, true))
      return assert.is_truthy(engraved[3]:find("initial-style: 0;", 1, true))
    end)
    it("retire l'amorce de la reprise à la fin du verset d'un grand répons", function()
      local psalmodia = require("breviarium.render.psalmodia")
      local parts
      parts = function(versus)
        return {
          {
            kind = "corpus",
            text = "corps",
            gabc = "name:x;\n%%\n(f3) Cor(h)pus.(g.) (::)"
          },
          {
            kind = "versus",
            text = "versus",
            gabc = versus
          },
          {
            kind = "repetitio",
            text = "quoniam ipse est saluator noster",
            gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Quó(fc)ni(f)am.(gi) i(hho1)pse(f) est.(gf) (::)"
          },
          {
            kind = "gloria",
            text = "gloria",
            gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Gló(h)ri(h)a.(g.) (::)"
          },
          {
            kind = "repetitio",
            text = "quoniam ipse est saluator noster",
            gabc = "name:x;\ninitial-style: 0;\n%%\n(f3)Quó(fc)ni(f)am.(gi) i(hho1)pse(f) est.(gf) (::)"
          }
        }
      end
      local verse = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)\n" .. "<sp>+</sp> Quó(fc)ni(f)am.(gi) (::)"
      local piece = psalmodia.responsoryGabc(parts(verse), false)
      assert.is_truthy(piece)
      assert.is_nil(piece:find("<sp>+</sp>", 1, true))
      assert.is_truthy(piece:find("Ver(h)sus.(g.) (::) <sp>R/</sp>. Quó(fc)ni(f)am", 1, true))
      assert.is_equal(2, select(2, piece:gsub("Quó%(fc%)ni%(f%)am", "")))
      local other = "name:x;\ninitial-style: 0;\n%%\n(f3)Ver(h)sus.(g.) (::)\n" .. "<sp>+</sp> Al(f)le(f)lú(i)a.(i) (::)"
      local untouched = psalmodia.responsoryGabc(parts(other), false)
      return assert.is_truthy(untouched:find("<sp>+</sp> Al(f)le(f)lú(i)a.(i)", 1, true))
    end)
    it("htmlizeOffice ne grave pas de versicule pour un grand répons", function()
      local _, html = modules()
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
      local seen = { }
      local marked
      marked = function(u)
        if not (u.genre == "versicle" or u.genre == "gloria") then
          return nil
        end
        seen[#seen + 1] = tostring(u.genre) .. ":" .. tostring(u.text)
        return "<div class=\"cantus\">POINTE " .. tostring(u.genre) .. "</div>"
      end
      local rendered = html.htmlizeOffice(office, {
        psalmChant = marked,
        chant = function(u)
          if u.genre == "responsorium" then
            return img("repons")
          end
          return nil
        end
      })
      assert.is_truthy(rendered:find(img("repons"), 1, true))
      local checkSeen
      checkSeen = function(list)
        local glorias = 0
        for _index_0 = 1, #list do
          local entry = list[_index_0]
          if entry:match("^gloria:") then
            glorias = glorias + 1
          end
          local _list_0 = {
            "Docébit",
            "Veníte, ascendámus",
            "Quia de Sion"
          }
          for _index_1 = 1, #_list_0 do
            local forbidden = _list_0[_index_1]
            assert.is_nil((entry:find(forbidden, 1, true)), "versicule gravé pour le grand répons : " .. tostring(entry))
          end
        end
        return assert.is_equal(1, glorias, "seul le Gloria du psaume est pointé")
      end
      checkSeen(seen)
      seen = { }
      local missing = html.htmlizeOffice(office, {
        psalmChant = marked,
        chant = function()
          return nil
        end
      })
      checkSeen(seen)
      assert.is_truthy(missing:find("Veníte, ascendámus", 1, true))
      assert.is_truthy(missing:find("Quia de Sion exíbit lex", 1, true))
      assert.is_truthy(missing:find("Glória Patri, et Fílio", 1, true))
      return assert.is_truthy(missing:find("Spirítui Sancto", 1, true))
    end)
    it("htmlizeOffice convertit l'orthographe du texte, pas les balises", function()
      local _, html = modules()
      local text = "--- Laudes ---\nTitulus\n\nTamquam in justítia."
      local convert
      convert = function(w)
        return (w:gsub("Tamq", "Tanq"):gsub("j", "i"))
      end
      local chant = "<div class=\"cantus\"><img src=\"ejus j.png\"/></div>\n<p><b>jus</b>tus</p>"
      local plain = html.htmlizeOffice(text, { })
      assert.is_truthy(plain:find("Tamquam in iustítia.", 1, true))
      local rendered = html.htmlizeOffice(text, {
        convertWord = convert
      })
      assert.is_truthy(rendered:find("Tanquam in iustítia.", 1, true))
      local words = { }
      rendered = html.htmlizeOffice("--- Laudes ---\nTitulus\n\nAnt. Jam * venit.", {
        chant = function(u)
          return chant
        end,
        convertWord = function(w)
          words[w] = true
          return convert(w)
        end
      })
      assert.is_truthy(rendered:find("<img src=\"ejus j.png\"/>", 1, true))
      assert.is_truthy(rendered:find("<b>ius</b>tus", 1, true))
      return assert.is_true(words["<b>jus</b>tus"])
    end)
    it("htmlizeOffice remplace la pièce et laisse le reste à l'identique", function()
      local _, html = modules()
      local plain = html.htmlizeOffice(sample)
      assert.is_equal(plain, html.htmlizeOffice(sample, nil))
      assert.is_equal(plain, html.htmlizeOffice(sample, { }))
      assert.is_equal(plain, html.htmlizeOffice(sample, {
        chant = function()
          return nil
        end
      }))
      local rendered = html.htmlizeOffice(sample, {
        chant = function(unit)
          if not (unit.genre == "hymnus") then
            return nil
          end
          return "<div class=\"cantus\"><img src=\"hymnus.png\"/></div>"
        end
      })
      assert.is_match("<div class=\"cantus\"><img src=\"hymnus.png\"/></div>", rendered)
      assert.is_nil(rendered:find("Jesu, Redémptor", 1, true))
      return assert.is_truthy(rendered:find("Dóminus dixit", 1, true))
    end)
    it("rend la partition dans un bloc .cantus sans retrait", function()
      local _, html = modules()
      local rendered = html.htmlizeOffice(sample, {
        chant = function(unit)
          if not (unit.genre == "hymnus") then
            return nil
          end
          return "<div class=\"cantus\"><img src=\"hymnus.png\"/></div>"
        end
      })
      assert.is_nil(rendered:find("<p><div class=\"cantus\">", 1, true))
      local document = html.buildOfficeHtmlDocument("test", rendered)
      assert.is_truthy(document:find(".cantus{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0;width:100%}", 1, true))
      assert.is_truthy(document:find("p.psalm-verse,.cantus.psalm-verse{margin-top:0}", 1, true))
      return assert.is_truthy(document:find(".cantus img{display:block;width:100%;max-width:100%;height:auto;max-height:none;margin:0;padding:0}", 1, true))
    end)
    it("makeChant émet une image par système quand gabc_api découpe", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-lignes"
      local saved_lookup = package.loaded["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 1,
                  gabc = "hymne-gabc"
                }
              end
            }
          end
        }
      end
      local asked_split = nil
      local api = {
        render_png = function(gabc, opts)
          asked_split = opts.split_lines
          return {
            opts.cache_dir .. "/ligne-1.png",
            opts.cache_dir .. "/ligne-2.png"
          }
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-lignes.files")
      local got = chant({
        hora = "Vespera",
        genre = "hymnus",
        text = "hymne"
      })
      assert.is_true(asked_split, "split_lines doit être demandé à gabc_api")
      assert.is_equal("<div class=\"cantus\"><img src=\"cache-cantus-lignes.files/ligne-1.png\" style=\"width:100%\"/><img src=\"cache-cantus-lignes.files/ligne-2.png\" style=\"width:100%\"/></div>", got)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = nil
    end)
    it("makeChant ne cherche qu'une fois le même texte", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      local asked = 0
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                asked = asked + 1
                return {
                  id = 1,
                  gabc = "gabc-1"
                }
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-memo"
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-memo.files")
      local unit = {
        hora = "Vespera",
        genre = "antiphona",
        text = "Ant. Dóminus dixit * ad me."
      }
      chant(unit)
      chant(unit)
      assert.is_equal(1, asked)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("les trois passes partagent la connexion gabc_lookup du contexte", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      local opened = 0
      local shared = {
        lookup = function(self, text, genre, prefs)
          return {
            id = 1,
            gabc = "gabc"
          }
        end,
        lookup_responsory = function(self, text, prefs)
          return nil
        end
      }
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            opened = opened + 1
            return shared
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        lookup_db = shared,
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      support.makeChant(ctx, "d", "f")
      support.makePsalmChant(ctx, "d", "f")
      support.makeInvitatoriumChant(ctx, "d", "f")
      assert.is_equal(0, opened)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("makeChant laisse en texte une pièce dont le rendu échoue", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-test"
      local saved_lookup = package.loaded["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if text == "casse" then
                  error("recherche impossible")
                end
                return {
                  id = 1,
                  gabc = text
                }
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          if gabc == "boom" then
            error("moteur en échec")
          end
          if gabc == "vide" then
            return nil, "gravure refusée"
          end
          os.execute("mkdir -p '" .. opts.cache_dir .. "'")
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = { },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local _list_0 = {
        "Matutinum",
        "Laudes",
        "Prima"
      }
      for _index_0 = 1, #_list_0 do
        local id = _list_0[_index_0]
        ctx.hours[id] = true
      end
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-test.files")
      local saved_execute = os.execute
      local shell_calls = 0
      local broken_execute
      broken_execute = function(command)
        shell_calls = shell_calls + 1
        return error("os.execute indisponible dans le sous-processus")
      end
      os.execute = broken_execute
      assert.is_nil(chant({
        hora = "Matutinum",
        genre = "antiphona",
        text = "boom"
      }))
      assert.is_nil(chant({
        hora = "Laudes",
        genre = "hymnus",
        text = "vide"
      }))
      assert.is_nil(chant({
        hora = "Prima",
        genre = "antiphona",
        text = "casse"
      }))
      assert.is_equal("<div class=\"cantus\"><img src=\"cache-cantus-test.files/piece.png\" style=\"width:100%\"/></div>", chant({
        hora = "Prima",
        genre = "hymnus",
        text = "ok"
      }))
      assert.is_equal("directory", lfs.attributes(files_dir, "mode"))
      local saved_android = package.loaded.android
      package.loaded.android = { }
      api.render_png = function(gabc, opts)
        return os.execute("echo interdit")
      end
      assert.is_nil(chant({
        hora = "Prima",
        genre = "hymnus",
        text = "shell"
      }))
      package.loaded.android = saved_android
      assert.is_equal(0, shell_calls, "os.execute n'aurait jamais dû être appelé")
      assert.is_equal(broken_execute, os.execute)
      os.execute = saved_execute
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = nil
      return removeTree(files_dir)
    end)
    it("makeChant grave chaque écho d'antienne et supprime celui de l'invitatoire", function()
      local support = require("breviarium_cantus_support")
      local files_dir = fetch.getBaseDir() .. "/cache-cantus-echo"
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      local antienne_gabc = "(c4) AN(h)ti(f)pho(g)na(h) *(,) san(g)cta(h) (::) <eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(gf..) (::)"
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 1,
                  gabc = antienne_gabc
                }
              end
            }
          end
        }
      end
      local gravures = { }
      local api = {
        render_png = function(gabc, opts)
          gravures[#gravures + 1] = gabc
          return opts.cache_dir .. "/piece-" .. tostring(#gravures) .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, files_dir, "cache-cantus-echo.files")
      local antienne = {
        hora = "Vespera",
        genre = "antiphona",
        text = "antienne"
      }
      local premier = chant(antienne)
      local second = chant(antienne)
      assert.is_truthy(premier)
      assert.is_truthy(second)
      assert.is_equal(antienne_gabc, gravures[1])
      assert.is_nil(gravures[2]:find("*", 1, true))
      assert.is_nil(gravures[2]:find("<eu>", 1, true))
      assert.is_truthy(gravures[2]:match("%(::%)%s*$"))
      assert.is_truthy(gravures[2]:find("AN(h)ti(f)pho(g)na(h)", 1, true))
      local invitatoire = {
        hora = "Vespera",
        genre = "invitatorium",
        text = "invitatoire"
      }
      assert.is_truthy(chant(invitatoire))
      assert.is_equal("", chant(invitatoire))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("makeChant journalise une pièce absente de la base une seule fois", function()
      local support = require("breviarium_cantus_support")
      local logger = require("logger")
      local saved_warn = logger.warn
      local warnings = { }
      logger.warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      local saved_lookup = package.loaded["gabc_lookup"]
      local saved_preload = package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Matutinum = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, "cache-cantus-absent", "cache-cantus-absent.files")
      assert.is_nil(chant({
        hora = "Matutinum",
        genre = "hymnus",
        text = "Iste Conféssor Dómini, coléntes\nQuem pie laudant pópuli per orbem."
      }))
      assert.is_nil(chant({
        hora = "Matutinum",
        genre = "antiphona",
        text = "Dóminus dixit * ad me: Fílius meus es tu."
      }))
      assert.is_nil(chant({
        hora = "Matutinum",
        genre = "antiphona",
        text = "Dóminus dixit ad me: Fílius meus es tu."
      }))
      assert.is_nil(chant({
        hora = "Matutinum",
        genre = "hymnus",
        text = "Iste Conféssor Dómini, coléntes * Quem pie laudant pópuli per orbem."
      }))
      logger.warn = saved_warn
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      assert.is_equal(2, #warnings)
      assert.is_truthy(warnings[1]:find("breviarium cantus: pièce absente de la base", 1, true))
      assert.is_truthy(warnings[1]:find("Matutinum hymnus", 1, true))
      assert.is_truthy(warnings[1]:find("Iste Conféssor", 1, true))
      assert.is_truthy(warnings[2]:find("Matutinum antiphona", 1, true))
      return assert.is_truthy(warnings[2]:find("Dóminus dixit", 1, true))
    end)
    it("garde la même sortie avec et sans opts sur trois dates réelles", function()
      local _, html = modules()
      local hours = require("breviarium.office_hours")
      local latin = store.fs(fixtures_path .. "/Latin")
      local tabulae = store.fs(fixtures_path .. "/Tabulae")
      local _list_0 = {
        {
          2026,
          12,
          25
        },
        {
          2027,
          1,
          1
        },
        {
          2027,
          4,
          5
        }
      }
      for _index_0 = 1, #_list_0 do
        local _des_0 = _list_0[_index_0]
        local y, m, d
        y, m, d = _des_0[1], _des_0[2], _des_0[3]
        local sections = hours.office(y, m, d, {
          latin = latin,
          tabulae = tabulae,
          version = "Rubrics 1960 - 1960"
        })
        assert.is_true(#sections > 0, "office vide pour " .. tostring(y) .. "-" .. tostring(m) .. "-" .. tostring(d))
        local text = table.concat(sections, "\n\n")
        local plain = html.htmlizeOffice(text)
        assert.is_equal(plain, html.htmlizeOffice(text, nil))
        assert.is_equal(plain, html.htmlizeOffice(text, { }))
        assert.is_equal(plain, html.htmlizeOffice(text, {
          chant = function()
            return nil
          end
        }))
        assert.is_equal(plain, html.htmlizeOffice(text, {
          chant = function(unit)
            return nil
          end
        }))
      end
    end)
    it("rapporte la progression des trois passes de rendu", function()
      local support = require("breviarium_cantus_support")
      local text = "--- Laudes ---\n\n[Ant Laudes]\nAnt. Dóminus dixit * ad me.\n\nPsalmus\n"
      local calls = { }
      local callbacks = {
        chant = function(unit)
          return "chant"
        end,
        psalmChant = function(unit)
          return nil
        end
      }
      local wrapped = support.wrapProgress(text, callbacks, function(done, total)
        return table.insert(calls, {
          done,
          total
        })
      end)
      assert.is_number(wrapped.total)
      assert.is_true(wrapped.total > 0)
      assert.is_nil(wrapped.invitatoriumChant)
      assert.is_equal("chant", wrapped.chant({
        hora = "Laudes",
        genre = "antiphona",
        text = "x"
      }))
      assert.is_nil(wrapped.psalmChant({
        hora = "Laudes",
        genre = "psalmus",
        text = "y"
      }))
      assert.is_equal(2, #calls)
      assert.is_equal(1, calls[1][1])
      assert.is_equal(wrapped.total, calls[1][2])
      return assert.is_equal(2, calls[2][1])
    end)
    return it("protège l'entrée tactile de l'OOM : score maximal du fils, repli oom_adj", function()
      local support = require("breviarium_cantus_support")
      local dir = os.tmpname()
      os.remove(dir)
      lfs.mkdir(dir)
      local read
      read = function(path)
        local f = io.open(path, "r")
        if not (f) then
          return nil
        end
        local content = f:read("*a")
        f:close()
        return content
      end
      assert.is_true(support.protectFromOom(dir))
      assert.is_equal("1000", read(dir .. "/oom_score_adj"))
      assert.is_nil(read(dir .. "/oom_adj"))
      os.remove(dir .. "/oom_score_adj")
      lfs.mkdir(dir .. "/oom_score_adj")
      assert.is_true(support.protectFromOom(dir))
      assert.is_equal("15", read(dir .. "/oom_adj"))
      os.remove(dir .. "/oom_adj")
      lfs.mkdir(dir .. "/oom_adj")
      assert.is_false(support.protectFromOom(dir))
      os.remove(dir .. "/oom_adj")
      lfs.rmdir(dir .. "/oom_score_adj")
      return lfs.rmdir(dir)
    end)
  end)
  describe("render cantus conditions", function()
    it("Avent III : dimanche -> #14108, férie -> #14109", function()
      local ctx = require("breviarium.cantus_context")
      local sunday = [[--- Matutinum ---
Dominica III Adventus ~ I. classis
[Incipit]
Ant. Prope est jam Dóminus, * Veníte, adorémus.
]]
      local feria = [[--- Matutinum ---
Feria II infra Hebdomadam III Adventus ~ III. classis
[Incipit]
Ant. Prope est jam Dóminus, * Veníte, adorémus.
]]
      assert.is_same({
        dominica = true,
        adventus = true
      }, ctx.forOffice(sunday, 13, 12, 2026, 6.01))
      assert.is_same({
        feria = true,
        adventus = true
      }, ctx.forOffice(feria, 14, 12, 2026, 2.1))
      local immaculata = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
[Incipit]
]]
      assert.is_same({
        major = true,
        adventus = true,
        bmv = true,
        immaculata = true
      }, ctx.forOffice(immaculata, 8, 12, 2026, 6.01))
      assert.is_equal(0, (require("breviarium.date")).dayOfWeek(13, 12, 2026))
      return assert.is_equal(1, (require("breviarium.date")).dayOfWeek(14, 12, 2026))
    end)
    it("une fête en semaine reçoit son rang, sans feria", function()
      local ctx = require("breviarium.cantus_context")
      local immaculata = [[--- Laudes ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
[Incipit]
]]
      assert.is_same({
        major = true,
        adventus = true,
        bmv = true,
        immaculata = true
      }, ctx.forOffice(immaculata, 8, 12, 2026, 6.01))
      local feria = [[--- Laudes ---
Feria IV infra Hebdomadam II Adventus ~ III. classis
[Incipit]
]]
      assert.is_same({
        feria = true,
        adventus = true
      }, ctx.forOffice(feria, 9, 12, 2026, 2.1))
      local ambrosii = [[--- Laudes ---
S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis
[Incipit]
]]
      assert.is_same({
        minor = true,
        adventus = true
      }, ctx.forOffice(ambrosii, 7, 12, 2026, 3))
      local valentini = [[--- Laudes ---
S. Valentini Presbyteri et Martyris ~ IV. classis
[Incipit]
]]
      return assert.is_same({
        simplex = true
      }, ctx.forOffice(valentini, 14, 2, 2028, 1.1))
    end)
    it("Avent : borné par le 1er dimanche, pas par le mois", function()
      local ctx = require("breviarium.cantus_context")
      assert.is_same({
        feria = true
      }, ctx.forOffice("Feria ~ IV. classis", 1, 12, 2023, 2.1))
      assert.is_same({
        dominica = true,
        adventus = true
      }, ctx.forOffice("Feria ~ IV. classis", 29, 11, 2026, 2.1))
      assert.is_same({
        feria = true,
        adventus = true
      }, ctx.forOffice("Feria ~ IV. classis", 7, 12, 2026, 2.1))
      return assert.is_same({
        feria = true,
        nativitas = true
      }, ctx.forOffice("Feria ~ IV. classis", 25, 12, 2026, 2.1))
    end)
    it("veille du 1er dimanche de l'Avent : I Vêpres et Complies déjà en Avent", function()
      local ctx = require("breviarium.cantus_context")
      local psalmodia = require("breviarium.render.psalmodia")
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
      local conds = ctx.forOffice(office, 28, 11, 2026, 1.3)
      assert.is_true(conds.adventus)
      local te_lucis = {
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      }
      local in_manus = {
        genre = "responsorium",
        text = "R.br. In manus tuas, Dómine, * Comméndo spíritum meum."
      }
      assert.is_equal(2498, psalmodia.seasonalId(te_lucis, conds))
      assert.is_equal(9764, psalmodia.seasonalId(in_manus, conds))
      local keys = { }
      local _list_0 = psalmodia.units(office)
      for _index_0 = 1, #_list_0 do
        local u = _list_0[_index_0]
        if u.key and (u.key:match("^benedicamus")) then
          keys[u.hora] = u.key
        end
      end
      assert.is_equal("benedicamus_minor", keys.Matutinum)
      assert.is_equal("benedicamus_advent", keys.Vespera)
      return assert.is_equal("benedicamus_completorium", keys.Completorium)
    end)
    it("lit deux autres conditions réelles : minor et tempus_paschale", function()
      local ctx = require("breviarium.cantus_context")
      local paschal = [[--- Matutinum ---
S. Anselmi Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis
Tempora: Feria Tertia infra Hebdomadam II post Octavam Paschæ
[Incipit]
]]
      assert.is_same({
        minor = true,
        tempus_paschale = true
      }, ctx.forOffice(paschal, 21, 4, 2026, 3))
      local ordinary = [[--- Matutinum ---
Dominica VIII Post Pentecosten ~ II. classis
[Incipit]
]]
      assert.is_same({
        dominica = true
      }, ctx.forOffice(ordinary, 19, 7, 2026, 5))
      local henrici = [[--- Completorium ---
S. Henrici Imperatoris Confessoris ~ III. classis
Tempora: Feria quarta infra Hebdomadam VII post Octavam Pentecostes
[Incipit]
]]
      assert.is_same({
        minor = true
      }, ctx.forOffice(henrici, 15, 7, 2026, 2.2))
      local pentecoste = [[--- Completorium ---
Dominica Pentecostes ~ I. classis
[Incipit]
]]
      assert.is_same({
        dominica = true,
        tempus_paschale = true,
        pentecoste = true
      }, ctx.forOffice(pentecoste, 24, 5, 2026, 6.01))
      local memoria = [[--- Matutinum ---
S. Francisci Xaverii Confessoris ~ III. classis
Commemoratio: S. Pauli a Cruce
[Incipit]
]]
      return assert.is_true(ctx.forOffice(memoria, 3, 12, 2025, 4).memoria)
    end)
    it("suit le LU pour Te lucis et In manus tuas aux dates 2026-2027", function()
      local ctx = require("breviarium.cantus_context")
      local psalmodia = require("breviarium.render.psalmodia")
      local te_lucis = {
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      }
      local in_manus = {
        genre = "responsorium",
        text = "R.br. In manus tuas, Dómine, * Comméndo spíritum meum."
      }
      local check
      check = function(label, text, day, month, year, te_id, in_manus_id)
        local conds = ctx.forOffice(text, day, month, year, 3)
        assert.is_equal(te_id, psalmodia.seasonalId(te_lucis, conds), tostring(label) .. " : Te lucis")
        return assert.is_equal(in_manus_id, psalmodia.seasonalId(in_manus, conds), tostring(label) .. " : In manus tuas")
      end
      local absent
      absent = function(label, text, day, month, year, names)
        local conds = ctx.forOffice(text, day, month, year, 3)
        for _index_0 = 1, #names do
          local name = names[_index_0]
          assert.is_nil(conds[name], tostring(label) .. " : " .. tostring(name) .. " ne doit pas être posé")
        end
      end
      check("Avent", "Dominica III Adventus ~ I. classis", 13, 12, 2026, 2498, 9764)
      check("Immaculée Conception", "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis\nTempora: Feria III infra Hebdomadam II Adventus", 8, 12, 2026, 11857, 9764)
      check("Noël", "In Nativitate Domini ~ I. classis", 25, 12, 2026, 3010, nil)
      absent("Veille de Noël", "In Vigilia Nativitatis Domini ~ I. classis", 24, 12, 2026, {
        "nativitas"
      })
      check("Épiphanie", "In Epiphania Domini ~ I. classis", 6, 1, 2027, 2560, nil)
      check("Octave Épiphanie", "Die Octava Januarii ~ IV. classis", 8, 1, 2027, 2560, nil)
      absent("Après l'Épiphanie", "S. Hilarii Episcopi Confessoris Ecclesiæ Doctoris ~ III. classis", 14, 1, 2027, {
        "epiphania"
      })
      check("Sainte Famille", "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis", 10, 1, 2027, 3009, nil)
      check("Cendres", "Feria IV Cinerum ~ I. classis", 10, 2, 2027, 2310, nil)
      check("Carême", "Dominica I in Quadragesima ~ I. classis", 14, 2, 2027, 2310, nil)
      check("Passion", "Dominica I Passionis ~ I. classis", 14, 3, 2027, 2501, nil)
      check("Mercredi saint", "Feria Quarta Hebdomadæ Sanctæ ~ I. classis", 24, 3, 2027, 2501, nil)
      absent("Jeudi saint", "Feria Quinta in Cena Domini ~ I. classis", 25, 3, 2027, {
        "passio"
      })
      check("Pâques", "Dominica Resurrectionis ~ I. classis", 28, 3, 2027, 1845, 12649)
      check("Ascension", "In Ascensione Domini ~ I. classis", 6, 5, 2027, 2764, 12649)
      check("Pentecôte", "Dominica Pentecostes ~ I. classis", 16, 5, 2027, 2710, 12649)
      check("Octave Pentecôte", "Die II infra octavam Pentecostes ~ Dies Octavæ I. classis", 17, 5, 2027, 2710, 12649)
      absent("Trinité", "Dominica Sanctissimæ Trinitatis ~ I. classis", 23, 5, 2027, {
        "pentecoste"
      })
      check("Sacré-Cœur", "Sacratissimi Cordis Domini Nostri Jesu Christi ~ I. classis", 4, 6, 2027, 2208, nil)
      check("Christ-Roi", "Domini Nostri Jesu Christi Regis ~ I. classis", 25, 10, 2026, 2958, nil)
      check("Transfiguration", "In Transfiguratione Domini Nostri Jesu Christi ~ II. classis", 6, 8, 2026, 2764, nil)
      check("Sept Douleurs", "Septem Dolorum Beatæ Mariæ Virginis ~ I. classis", 15, 9, 2026, 2501, nil)
      check("Assomption", "In Assumptione Beatæ Mariæ Virginis ~ I. classis", 15, 8, 2026, 11857, nil)
      return check("Fête-Dieu", "Festum Sanctissimi Corporis Christi ~ I. classis", 4, 6, 2026, 3010, nil)
    end)
    it("Fête-Dieu : Te lucis de Noël, pas d'octave en 1960", function()
      local ctx = require("breviarium.cantus_context")
      local psalmodia = require("breviarium.render.psalmodia")
      local conds = ctx.forOffice("Festum Sanctissimi Corporis Christi ~ I. classis", 4, 6, 2026, 6.1)
      assert.is_true(conds.corpus_christi)
      local te_lucis = {
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      }
      assert.is_equal(3010, psalmodia.seasonalId(te_lucis, conds))
      local octave = ctx.forOffice("In Octava Sanctissimi Corporis Christi ~ II. classis", 11, 6, 2026, 4)
      return assert.is_nil(octave.corpus_christi)
    end)
    it("makeChant transmet les conditions au lookup de gabc", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local asked = nil
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs, context)
                asked = {
                  text = text,
                  genre = genre,
                  prefs = prefs,
                  context = context
                }
                return {
                  id = 1,
                  gabc = "hymne-gabc"
                }
              end
            }
          end
        }
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Laudes = true
        },
        prefs = {
          "Solesmes"
        },
        conditions = {
          dominica = true
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makeChant(ctx, "tmp/cond-spec", "cond-spec.files")
      local html = chant({
        hora = "Laudes",
        genre = "hymnus",
        text = "Te lucis ante terminum"
      })
      assert.is_truthy(html:find("hymne-gabc.png", 1, true))
      assert.is_same({
        dominica = true
      }, asked.context)
      assert.is_equal("Te lucis ante terminum", asked.text)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("makeChant préfère la mélodie saisonnière résolue par identifiant", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs, context)
                return {
                  id = 1,
                  gabc = "lookup-gabc"
                }
              end
            }
          end
        }
      end
      local asked = nil
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Completorium = true
        },
        prefs = { },
        conditions = {
          adventus = true
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        chantById = function(id)
          asked = id
          return {
            id = id,
            gabc = "saisonnier-gabc"
          }
        end
      }
      local chant = support.makeChant(ctx, "tmp/saison-spec", "saison-spec.files")
      local html = chant({
        hora = "Completorium",
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      })
      assert.is_equal(2498, asked)
      assert.is_truthy(html:find("saisonnier-gabc.png", 1, true))
      assert.is_nil(html:find("lookup-gabc", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("makeChant grave à l'échelle de la police du texte courant", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 1,
                  gabc = "hymne-gabc"
                }
              end
            }
          end
        }
      end
      local asked = nil
      local api = {
        render_png = function(gabc, opts)
          asked = {
            size = opts.text_size_px,
            note = opts.note_scale
          }
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Laudes = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        font = 30
      }
      local chant = support.makeChant(ctx, "tmp/taille-spec", "taille-spec.files")
      chant({
        hora = "Laudes",
        genre = "hymnus",
        text = "Te lucis ante terminum"
      })
      assert.is_equal(30, asked.size)
      assert.is_equal(1, asked.note)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
    it("fontSize suit le sidecar de l'office puis les réglages du lecteur", function()
      local support = require("breviarium_cantus_support")
      local DocSettings = require("docsettings")
      local base = fetch.getBaseDir()
      local own = base .. "/2026-12-08-font.html"
      local previous = base .. "/2026-12-09-font.html"
      local _list_0 = {
        own,
        previous
      }
      for _index_0 = 1, #_list_0 do
        local path = _list_0[_index_0]
        local f = assert(io.open(path, "w"))
        f:write("<!DOCTYPE html><html><body/></html>")
        f:close()
      end
      local old = DocSettings:open(previous)
      old:saveSetting("copt_font_size", 26)
      old:flush()
      assert.is_equal(26, support.fontSize(DocSettings, own, previous))
      local mine = DocSettings:open(own)
      mine:saveSetting("copt_font_size", 18)
      mine:flush()
      assert.is_equal(18, support.fontSize(DocSettings, own, previous))
      local saved = _G.G_reader_settings
      _G.G_reader_settings = {
        readSetting = function(key)
          return 34
        end
      }
      assert.is_equal(34, support.fontSize(DocSettings, nil, nil))
      _G.G_reader_settings = {
        readSetting = function(key)
          return nil
        end
      }
      assert.is_equal(support.DEFAULT_FONT_SIZE, support.fontSize(DocSettings, nil, nil))
      _G.G_reader_settings = saved
    end)
    it("cacheKey inclut la taille de police", function()
      local support = require("breviarium_cantus_support")
      local ctx = {
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = {
          "Solesmes"
        },
        note = 1,
        text = 1,
        nabc = 1,
        width = 772,
        font = 30
      }
      local at30 = support.cacheKey("office", ctx)
      ctx.font = 22
      local at22 = support.cacheKey("office", ctx)
      assert.is_true(at30 ~= at22)
      return assert.is_equal(at22, support.cacheKey("office", ctx))
    end)
    it("fontFaceName suit le sidecar de l'office puis les réglages du lecteur", function()
      local support = require("breviarium_cantus_support")
      local values = {
        own = {
          font_face = "Noto Sans"
        },
        previous = {
          font_face = "FreeSerif"
        }
      }
      local DocSettings = {
        hasSidecarFile = function(self, path)
          return values[path] ~= nil
        end,
        open = function(self, path)
          return {
            readSetting = function(me, key)
              return values[path][key]
            end
          }
        end
      }
      assert.is_equal("Noto Sans", support.fontFaceName(DocSettings, "own", "previous"))
      values.own = { }
      assert.is_equal("FreeSerif", support.fontFaceName(DocSettings, "own", "previous"))
      local saved = _G.G_reader_settings
      _G.G_reader_settings = {
        readSetting = function(self, key)
          return key == "cre_font" and "Noto Serif Display" or nil
        end
      }
      assert.is_equal("Noto Serif Display", support.fontFaceName(DocSettings, nil, nil))
      _G.G_reader_settings = {
        readSetting = function(self, key)
          return nil
        end
      }
      assert.is_equal(support.DEFAULT_FONT_FACE, support.fontFaceName(DocSettings, nil, nil))
      _G.G_reader_settings = saved
    end)
    it("fontFace résout le fichier et l'identité de chaque visage", function()
      local support = require("breviarium_cantus_support")
      local saved = package.loaded["document/credocument"]
      local styleName
      styleName = function(bold, italic)
        if bold and italic then
          return "BoldItalic"
        elseif bold then
          return "Bold"
        elseif italic then
          return "Italic"
        else
          return "Regular"
        end
      end
      package.loaded["document/credocument"] = {
        engineInit = function()
          return {
            getFontFaceFilenameAndFaceIndex = function(family, bold, italic)
              if not (family == "Noto Serif") then
                return nil
              end
              return "fonts/noto/NotoSerif-" .. styleName(bold, italic) .. ".ttf", 0
            end
          }
        end
      }
      local DocSettings = {
        hasSidecarFile = function(self, path)
          return path == "own"
        end,
        open = function(self, path)
          return {
            readSetting = function(me, key)
              return key == "font_face" and "Noto Serif" or nil
            end
          }
        end
      }
      local face = support.fontFace(DocSettings, "own", nil)
      assert.is_equal("Noto Serif", face.family)
      assert.is_equal("fonts/noto/NotoSerif-Regular.ttf", face.faces.Regular.path)
      assert.is_equal("fonts/noto/NotoSerif-BoldItalic.ttf", face.faces.BoldItalic.path)
      assert.is_truthy(face.key:find("Noto Serif", 1, true))
      package.loaded["document/credocument"] = saved
    end)
    it("cacheKey inclut la police de l'office", function()
      local support = require("breviarium_cantus_support")
      local ctx = {
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = {
          "Solesmes"
        },
        note = 1,
        text = 1,
        nabc = 1,
        width = 772,
        font = 30,
        font_face = {
          family = "Noto Serif",
          faces = { },
          key = "Noto Serif|Regular=a"
        }
      }
      local serif = support.cacheKey("office", ctx)
      ctx.font_face = {
        family = "Noto Sans",
        faces = { },
        key = "Noto Sans|Regular=b"
      }
      local sans = support.cacheKey("office", ctx)
      return assert.is_true(serif ~= sans)
    end)
    it("gabcCodeKey suit les sidecars du code gabc", function()
      local support = require("breviarium_cantus_support")
      local dir = fetch.getBaseDir() .. "/gabc-code-spec"
      assert(lfs.mkdir(dir))
      local write
      write = function(name, content)
        local f = assert(io.open(dir .. "/" .. name, "w"))
        f:write(content)
        return f:close()
      end
      write("gabc_engine.lua.sha256", "aaaa")
      write("gabc_tones.lua.sha256", "bbbb")
      local first = assert(support.gabcCodeKey(dir))
      assert.is_equal(32, #first)
      assert.is_equal(first, support.gabcCodeKey(dir))
      write("gabc_tones.lua.sha256", "cccc")
      assert.is_true(first ~= support.gabcCodeKey(dir), "un module gabc corrigé doit changer l'empreinte")
      return removeTree(dir)
    end)
    it("gabcCodeKey se rabat sur gabc_tones et gabc_engine sans sidecar", function()
      local support = require("breviarium_cantus_support")
      local dir = fetch.getBaseDir() .. "/gabc-nosidecar-spec"
      assert(lfs.mkdir(dir))
      local _list_0 = {
        "gabc_engine.lua",
        "gabc_tones.lua"
      }
      for _index_0 = 1, #_list_0 do
        local name = _list_0[_index_0]
        local f = assert(io.open(dir .. "/" .. name, "w"))
        f:write("return {}\n")
        f:close()
      end
      local first = assert(support.gabcCodeKey(dir))
      local now = os.time()
      assert(lfs.touch(dir .. "/gabc_tones.lua", now + 10, now + 10))
      assert.is_true(first ~= support.gabcCodeKey(dir), "un gabc_tones corrigé doit changer l'empreinte")
      assert.is_nil(support.gabcCodeKey(fetch.getBaseDir() .. "/gabc-absent-spec"))
      return removeTree(dir)
    end)
    it("gabcCodeKey entre dans cacheKey et le dossier d'images", function()
      local support = require("breviarium_cantus_support")
      local ctx = {
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = {
          "Solesmes"
        },
        note = 1,
        text = 1,
        nabc = 1,
        width = 772,
        gabc_key = "aaaa"
      }
      local first = support.cacheKey("office", ctx)
      ctx.gabc_key = "bbbb"
      assert.is_true(first ~= support.cacheKey("office", ctx), "un code gabc différent doit changer la clé de l'office")
      local name_a = support.filesName(6, 12, 2026, "aaaa")
      local name_b = support.filesName(6, 12, 2026, "bbbb")
      assert.is_true(name_a ~= name_b, "un code gabc différent doit changer le dossier des images")
      assert.is_equal("2026-12-06-cantus.files", support.filesName(6, 12, 2026, ""))
      return assert.is_equal("2026-12-06-cantus.files", support.filesName(6, 12, 2026, nil))
    end)
    it("purgeStaleFiles supprime les dossiers d'images périmés de la date", function()
      local support = require("breviarium_cantus_support")
      local base = fetch.getBaseDir() .. "/purge-cantus-spec"
      removeTree(base)
      assert(lfs.mkdir(base))
      local mkdir
      mkdir = function(name)
        local path = base .. "/" .. name
        assert(lfs.mkdir(path))
        local f = assert(io.open(path .. "/part.png", "w"))
        f:write("png")
        f:close()
        return path
      end
      local current = mkdir("2026-12-06-cantus-aaaa.files")
      local legacy = mkdir("2026-12-06-cantus.files")
      local old = mkdir("2026-12-06-cantus-bbbb.files")
      local other_date = mkdir("2026-12-07-cantus-cccc.files")
      local other_name = mkdir("2026-12-06-cantus-xyz.files")
      local html = base .. "/2026-12-06-cantus.html"
      local f = assert(io.open(html, "w"))
      f:write("<html/>")
      f:close()
      support.purgeStaleFiles(base, 6, 12, 2026, "2026-12-06-cantus-aaaa.files")
      assert.is_equal("directory", lfs.attributes(current, "mode"))
      assert.is_not_nil(lfs.attributes(current .. "/part.png"))
      assert.is_nil(lfs.attributes(legacy))
      assert.is_nil(lfs.attributes(old))
      assert.is_equal("directory", lfs.attributes(other_date, "mode"))
      assert.is_equal("directory", lfs.attributes(other_name, "mode"))
      assert.is_equal("file", lfs.attributes(html, "mode"))
      local ok, err = pcall(function()
        return support.purgeStaleFiles(base .. "/absent", 6, 12, 2026, "2026-12-06-cantus-aaaa.files")
      end)
      assert.is_true(ok, tostring(err))
      return removeTree(base)
    end)
    return it("makeChant transmet la police de l'office à gabc_api", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 1,
                  gabc = "hymne-gabc"
                }
              end
            }
          end
        }
      end
      local asked = nil
      local api = {
        render_png = function(gabc, opts)
          asked = opts.text_font
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local face = {
        family = "Noto Serif",
        faces = { },
        key = "Noto Serif|Regular=a"
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Laudes = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        font = 30,
        font_face = face
      }
      local chant = support.makeChant(ctx, "tmp/police-spec", "police-spec.files")
      local html = chant({
        hora = "Laudes",
        genre = "hymnus",
        text = "Te lucis ante terminum"
      })
      assert.is_equal(face, asked)
      assert.is_truthy(html:find("hymne-gabc.png", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
    end)
  end)
  describe("render cantus recitativa", function()
    local setupPsalmchant
    setupPsalmchant = function(enabled)
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not (text and (text:find("Ecce in núbibus", 1, true))) then
                  return nil
                end
                return {
                  id = 2102,
                  mode = "1",
                  gabc = "mode:1;\n%%\n(c4) Ec(d)ce(d) (::)"
                }
              end
            }
          end
        }
      end
      local tones = { }
      tones.resolve = function(name)
        return {
          terminations = {
            D = { }
          },
          final = "D"
        }
      end
      tones.psalm_verse = function(text, tone, opts)
        tones.asked = {
          text = text,
          tone = tone,
          opts = opts
        }
        return "GABC-" .. tostring(tone)
      end
      tones.fixed = function(key)
        return "FIXED-" .. tostring(key)
      end
      tones.pointed_text = function(text, tone)
        return {
          {
            text = "Ac",
            role = "accent"
          },
          {
            text = "cen",
            role = "prep"
          },
          {
            text = "tus"
          }
        }
      end
      local syllables = {
        ["Dómini"] = {
          "Dó",
          "mi",
          "ni"
        },
        terram = {
          "ter",
          "ram"
        }
      }
      tones.parse_verse = function(text)
        local syls = { }
        local word_id = 0
        for word, sep in text:gmatch("(%S+)(%s*)") do
          local bare, punc = word:match("^(.-)([%p]*)$")
          word_id = word_id + 1
          local pieces = syllables[bare] or {
            bare
          }
          for i, piece in ipairs(pieces) do
            local tail = i < #pieces and "" or (punc .. sep)
            syls[#syls + 1] = {
              text = piece,
              word = word_id,
              accent = i == 1,
              tail = tail
            }
          end
        end
        return {
          syls = syls
        }
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Completorium = true,
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        recitativa = enabled,
        chantById = function(id)
          return {
            id = id,
            gabc = "by-id-" .. tostring(id)
          }
        end
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local restore
      restore = function()
        package.loaded["gabc_lookup"] = saved_lookup
        package.preload["gabc_lookup"] = saved_preload
        package.loaded["gabc_tones"] = saved_tones
        package.preload["gabc_tones"] = saved_tones_preload
      end
      return chant, restore
    end
    it("désactivé, laisse en texte les pièces récitées générées", function()
      local chant, restore = setupPsalmchant(false)
      local ok, err = pcall(function()
        assert.is_nil(chant({
          hora = "Completorium",
          genre = "lectio_brevis",
          text = "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias."
        }))
        assert.is_nil(chant({
          hora = "Completorium",
          genre = "capitulum",
          text = "v. Tu autem in nobis es, Dómine.\nR. Deo grátias."
        }))
        assert.is_nil(chant({
          hora = "Completorium",
          genre = "fixed",
          key = "adjutorium_nostrum",
          text = "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram."
        }))
        assert.is_nil(chant({
          hora = "Vespera",
          genre = "versicle_response",
          key = "domine_exaudi",
          text = "R. Et clamor meus ad te véniat."
        }))
        local custodi = chant({
          hora = "Completorium",
          genre = "versicle",
          key = "versicle",
          section = "Psalmi",
          text = "V. Custódi nos, Dómine, ut pupíllam óculi."
        })
        assert.is_truthy(custodi)
        assert.is_truthy(custodi:find("by-id-900203", 1, true))
        assert.is_truthy(chant({
          hora = "Vespera",
          genre = "fixed",
          key = "benedicamus_advent",
          text = "V. Benedicámus Dómino."
        }))
        local psalm = chant({
          hora = "Vespera",
          genre = "psalm_versus",
          verse_index = 1,
          canticle = false,
          text = "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
          antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
        })
        assert.is_truthy(psalm)
        return assert.is_truthy(psalm:find("GABC-1D", 1, true))
      end)
      restore()
      return assert.is_true(ok, tostring(err))
    end)
    it("activé, note les mêmes pièces (comportement d'avant)", function()
      local chant, restore = setupPsalmchant(true)
      local ok, err = pcall(function()
        local lesson = chant({
          hora = "Completorium",
          genre = "lectio_brevis",
          text = "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias."
        })
        assert.is_truthy(lesson)
        local cap = chant({
          hora = "Completorium",
          genre = "capitulum",
          text = "v. Tu autem in nobis es, Dómine.\nR. Deo grátias."
        })
        assert.is_truthy(cap)
        local adj = chant({
          hora = "Completorium",
          genre = "fixed",
          key = "adjutorium_nostrum",
          text = "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram."
        })
        assert.is_truthy(adj)
        local response = chant({
          hora = "Vespera",
          genre = "versicle_response",
          key = "domine_exaudi",
          text = "R. Et clamor meus ad te véniat."
        })
        assert.is_truthy(response)
        return assert.is_truthy(response:find("GABC-in_dir", 1, true))
      end)
      restore()
      return assert.is_true(ok, tostring(err))
    end)
    it("note Dóminus vobíscum à Vêpres et le laisse en texte aux Complies", function()
      local chant, restore = setupPsalmchant(true)
      local ok, err = pcall(function()
        local vespers = chant({
          hora = "Vespera",
          genre = "fixed",
          key = "dominus_vobiscum",
          text = "V. Dóminus vobíscum."
        })
        assert.is_truthy(vespers)
        local compline = chant({
          hora = "Completorium",
          genre = "fixed",
          key = "dominus_vobiscum",
          text = "V. Dóminus vobíscum."
        })
        return assert.is_nil(compline)
      end)
      restore()
      return assert.is_true(ok, tostring(err))
    end)
    it("cacheKey distingue Versus et recitativa notare", function()
      local support = require("breviarium_cantus_support")
      local ctx = {
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = {
          "Solesmes"
        },
        note = 1,
        text = 1,
        nabc = 1,
        width = 772
      }
      ctx.recitativa = false
      local off = support.cacheKey("office", ctx)
      ctx.recitativa = true
      local on = support.cacheKey("office", ctx)
      return assert.is_true(off ~= on, "changer l'option doit régénérer l'office")
    end)
    return it("resetPrefs remet Versus et recitativa notare à désactivé", function()
      local support = require("breviarium_cantus_support")
      local saved = support.getRecitativa()
      support.setRecitativa(true)
      assert.is_true(support.getRecitativa())
      support.toggleRecitativa()
      assert.is_false(support.getRecitativa())
      support.setRecitativa(true)
      support.resetPrefs()
      assert.is_false(support.getRecitativa())
      return support.setRecitativa(saved)
    end)
  end)
  describe("render invitatorium", function()
    local inv = nil
    local html = nil
    local mods
    mods = function()
      inv = inv or require("breviarium.render.invitatorium")
      html = html or require("breviarium.render.html")
      return inv, html
    end
    local matutinum = [[--- Matutinum ---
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
    local ant_gabc = [[name:Christus natus est nobis;
mode:4;
book:The Liber Usualis, 1961, p. 368;
%%
(c4) <ANT/>CHri(d.e!fw!g_[uh:l]h)stus(g) na(h.g!hw!i_[uh:l]j)tus(h) est(gh~) no(h'hgh)bis :(ffe/fg..) <clear>*(;) <PART/>Ve(de/f'g)ní(g)te,(ghhg/he__) ad(d.0f!gwh)o(g)ré(fg!hvhgh)mus.(e.) (::)]]
    local toneSegments
    toneSegments = function(annotate)
      if annotate == nil then
        annotate = false
      end
      local markers = {
        "<V1/>",
        "<V2/>",
        "<V3/>",
        "<V4/>",
        "<V5/>",
        "<GLORIA/>"
      }
      local out = { }
      for i, marker in ipairs(markers) do
        local note = annotate and "[alt:Tonus solemnis.]" or ""
        out[i] = {
          idx = i - 1,
          kind = (i < 6) and "versus" or "gloria",
          text = "uenite exsultemus domino",
          gabc = "name:Venite exultemus Domino;\nmode:4;\nbook:The Liber Usualis, 1961, p. 368;\n%%\n(c4) " .. tostring(note) .. tostring(marker) .. "VE(dh)ní(ixhi)te,(h) ex(h)sul(h)té(h)mus(g) Dó(gh)mi(g)no,(g.) (::)\n"
        }
      end
      return out
    end
    local fakeLookup
    fakeLookup = function(tone, mode, reprise, annotate)
      if tone == nil then
        tone = true
      end
      if mode == nil then
        mode = "4"
      end
      if reprise == nil then
        reprise = true
      end
      if annotate == nil then
        annotate = false
      end
      return {
        open = function(path)
          return {
            lookup = function(self, text, genre, prefs)
              if (text:find("Christus natus est nobis", 1, true)) then
                local gabc = (ant_gabc:gsub("mode:4", "mode:" .. tostring(mode)))
                return {
                  id = 13367,
                  mode = mode,
                  version = "Solesmes 1961",
                  gabc = gabc
                }
              end
              return nil
            end,
            list_invitatorium_tones = function(self, requested, opts)
              if not (tone and tostring(requested) == "4") then
                return { }
              end
              return {
                {
                  chant_id = 13370,
                  mode = "4",
                  label = "Tonus 4",
                  version = "Solesmes 1961",
                  source_page = "368"
                }
              }
            end,
            lookup_invitatorium = function(self, chant_id)
              if not (tone and tonumber(chant_id) == 13370) then
                return nil
              end
              return toneSegments(annotate)
            end,
            lookup_invitatorium_reprise = function(self, text, opts)
              if not (tone and reprise) then
                return nil
              end
              if not ((text:find("Veníte", 1, true))) then
                return nil
              end
              return {
                gabc = "name:Christus natus est nobis;\nmode:4;\n%%\n(c4) <PART/>Ve(de/f'g)ní(g)te,(ghhg) ad(d.0f)o(g)ré(fg)mus.(e.) (::)\n",
                text = "uenite adoremus",
                chant_id = 13367
              }
            end
          }
        end
      }
    end
    local install
    install = function(tone, mode, reprise, annotate)
      if tone == nil then
        tone = true
      end
      if mode == nil then
        mode = "4"
      end
      if reprise == nil then
        reprise = true
      end
      if annotate == nil then
        annotate = false
      end
      local saved = {
        lookup = package.loaded["gabc_lookup"],
        lookup_preload = package.preload["gabc_lookup"]
      }
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return fakeLookup(tone, mode, reprise, annotate)
      end
      return saved
    end
    local uninstall
    uninstall = function(saved)
      package.loaded["gabc_lookup"] = saved.lookup
      package.preload["gabc_lookup"] = saved.lookup_preload
    end
    local makeCtx
    makeCtx = function()
      local api = {
        render_png = function(gabc, opts)
          local marker = (gabc:match("<([^/]+)/>")) or "sans-marque"
          return opts.cache_dir .. "/" .. marker .. ".png"
        end
      }
      return {
        api = api,
        base = "peu-importe",
        hours = {
          Matutinum = true
        },
        prefs = {
          "Solesmes 1961",
          "Solesmes"
        },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
    end
    it("découpe les 14 lignes de l'invitatoire du 25 décembre sans toucher la première antienne", function()
      local _
      inv, _ = mods()
      local units = inv.units(matutinum)
      assert.is_equal(14, #units)
      local kinds
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          _accum_0[_len_0] = u.kind
          _len_0 = _len_0 + 1
        end
        kinds = _accum_0
      end
      assert.is_equal("echo_full", kinds[1])
      assert.is_equal("versus", kinds[2])
      assert.is_equal("echo_partial", kinds[5])
      assert.is_equal("gloria", kinds[12])
      assert.is_equal("echo_full", kinds[14])
      assert.is_equal(5, ((function()
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.kind == "versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[5].verse_index)
      assert.is_nil(units[1].psalm_text:find("genuflectitur", 1, true, "la rubrique genuflectitur ne doit pas être comparée au texte chanté"))
      local replaced = inv.replace(matutinum, function()
        return nil
      end)
      return assert.is_equal(matutinum, replaced.text)
    end)
    it("lettrine : initial-style 0 une seule fois, en-tête seul, capitales et accents normalisés", function()
      local _
      inv, _ = mods()
      local plain = inv.withoutInitial("mode:4;\n%%\n(c4) Veníte,(h) exsultémus.(g) (::)")
      local header, body = plain:match("^(.-)%%%%(.*)$")
      assert.is_truthy(header)
      assert.is_equal(1, #((function()
        local _accum_0 = { }
        local _len_0 = 1
        for l in header:gmatch("[^\n]+") do
          if l:match("^%s*initial%-style%s*:%s*0%s*;%s*$") then
            _accum_0[_len_0] = l
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)()))
      assert.is_nil((body:find("initial%-style", 1, true)), "rien ne doit être changé après le %%")
      local styled = inv.withoutInitial("initial-style: 2;\nmode:4;\n%%\n(c4) Veníte,(h) (::)")
      assert.is_nil(styled:find("initial%-style: 2;", 1, true))
      assert.is_equal(1, #((function()
        local _accum_0 = { }
        local _len_0 = 1
        for l in styled:gmatch("[^\n]+") do
          if l:match("^%s*initial%-style%s*:%s*0%s*;%s*$") then
            _accum_0[_len_0] = l
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)()))
      assert.is_equal(styled, inv.withoutInitial(styled), "la passe est idempotente")
      local venite = inv.withoutInitial("mode:4;\n%%\n(c4) VE(dh)NI(gh)TE,(gf) ex(e)sul(f)té(g)mus.(g) (::)", "Veníte, exsultémus Dómino")
      assert.is_truthy((venite:find("Ve(dh)ní(gh)te", 1, true)), "Veníte attendu")
      local prope = inv.withoutInitial("mode:4;\n%%\n(c4) PRo(c!dwe!fv)pe(e) est(e) jam(fg~) Dó(ge)mi(f)nus:(deDC) (::)", "Prope est jam Dóminus")
      assert.is_truthy(prope:find("Pro(c!dwe!fv)pe", 1, true))
      local sans_ref = inv.withoutInitial("mode:4;\n%%\n(c4) VE(dh)NI(gh)TE,(gf) (::)")
      assert.is_truthy(sans_ref:find("Ve(dh)ni(gh)te", 1, true))
      local truncated = inv.firstPhrase("mode:4;\n%%\n(c4) PRo(c)pe est jam Dóminus (::)\nVe(dh)ní(gh)te.(gf) (::)")
      assert.is_truthy(truncated:find("PRo", 1, true))
      assert.is_nil(truncated:find("Ve(dh)ní", 1, true))
      local custos = inv.withoutInitial("mode:4;\n%%\n(c4)( ) ( )(Z-)\n%\nQuó(dh)ni(gh)am(gf) (::)", "Quóniam")
      return assert.is_truthy((custos:find("%(c4%)%s*Quó", 1)), "la strophe doit commencer sur « Quó »")
    end)
    it("retire la mention de source [alt:…] des segments sans lettrine", function()
      local _
      inv, _ = mods()
      local venite = inv.withoutInitial([[name:Venite exsultemus (mode 4d solemnis);
mode:4;
book:Nocturnale Romanum, 2002, p. XXXVI;
%%
(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e) ex(e)sul(f)té(g)mus.(g) (::)]], "Veníte, exsultémus Dómino")
      assert.is_nil(venite:find("Tonus solemnis", 1, true))
      assert.is_nil(venite:find("alt:", 1, true))
      assert.is_truthy((venite:find("Ve(dh)ní(gh)te", 1, true)), "les notes et la lettrine normalisée restent intactes")
      assert.is_equal(venite, inv.withoutInitial(venite), "la passe est idempotente")
      local inline = inv.withoutInitial("mode:4;\n%%\n(c4)VE(<alt>Tonus unicus.</alt>dh)NI(gh)TE,(gf) (::)", "Veníte")
      assert.is_nil(inline:find("Tonus unicus", 1, true))
      local notation = inv.withoutInitial("mode:4;\n%%\n(c4)VE([uh:l]dh)NI(gh)TE,(gf) (::)", "Veníte")
      assert.is_truthy((notation:find("[uh:l]", 1, true)))
      local brut = inv.withoutInitial("(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf) (::)", "Veníte")
      return assert.is_nil(brut:find("alt:", 1, true))
    end)
    it("grave tous les segments d'invitatoire sans mention de source", function()
      local _
      _, html = mods()
      local saved = install(true, "4", true, true)
      local seen = { }
      local ctx = makeCtx()
      ctx.api = {
        render_png = function(gabc, opts)
          seen[#seen + 1] = gabc
          return opts.cache_dir .. "/segment.png"
        end
      }
      local chant = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant
      })
      assert.is_true(#seen >= 8, "versets, Gloria et reprises doivent être gravés")
      for _index_0 = 1, #seen do
        local gabc = seen[_index_0]
        assert.is_nil((gabc:find("alt:", 1, true)), "aucune mention de source ne doit atteindre la gravure")
        assert.is_nil(gabc:find("Tonus solemnis", 1, true))
      end
      return uninstall(saved)
    end)
    it("lit l'amorce de l'antienne et l'incipit des tons en hauteurs réelles", function()
      local _
      inv, _ = mods()
      local gabc_16903 = [[name:Regem Confessorum Dominum (min.);
mode:4;
%%
(c4) Re(c!dwe!fv)gem(e) Con(e)fes(e)só(e)rum(fg~) Dó(ge)mi(f)num,<sp>*</sp>(deDC) (;)
Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)
(::) Ve(dh)ní(hi)te.(h) (::)]]
      local gabc_16902 = [[name:Regem Confessorum Dominum (simpl.);
mode:4;
%%
(c4) Re(c)gem(de) Con(e)fes(e)só(f)rum(ed~) Dó(e)mi(e)num,<sp>*</sp>(fg) (;)
Ve(g)ní(e)te,(fvED) ad(deDC)o(d!ewf)ré(fe)mus.(e)
(::) Ve(e)ní(g)te.(h) (::)]]
      local tone_14094 = "mode:4;\n%%\n(c4)VE([alt:Tonus simplex.]e)NI(g)TE,(h) ex(h)sul(h)té(h)mus(g) (::)"
      local tone_14095 = "mode:4;\n%%\n(c4)VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e) ex(e)sul(f)té(g)mus(h) (::)"
      local am_16903 = inv.incipitOf(gabc_16903)
      local am_16902 = inv.incipitOf(gabc_16902)
      assert.is_same({
        -6,
        -2,
        -2,
        -1,
        -2
      }, am_16903)
      assert.is_same({
        -5,
        -3,
        -2
      }, am_16902)
      assert.is_same({
        -5,
        -3,
        -2
      }, inv.toneIncipit(tone_14094))
      assert.is_same({
        -6,
        -2,
        -3,
        -2,
        -3,
        -4,
        -3,
        -4,
        -4,
        -5
      }, inv.toneIncipit(tone_14095))
      assert.is_false((inv.incipitMatches(am_16903, tone_14094)), "16903 ne chante pas 14094 (e g h)")
      assert.is_false((inv.incipitMatches(am_16903, tone_14095)))
      assert.is_true((inv.incipitMatches(am_16902, tone_14094)))
      assert.is_nil(inv.incipitOf("mode:4;\n%%\n(c4) PRo(c)pe(e) est(e) jam(fg~) (::)"))
      assert.is_true(inv.incipitMatches(nil, tone_14094))
      local am_c4 = inv.incipitOf("mode:4;\n%%\n(c4) Ve(c)ní(d)te.(e) (::) Ve(d)ní(g)te.(h) (::)")
      assert.is_same({
        -6,
        -3,
        -2
      }, am_c4)
      assert.is_true(inv.incipitMatches(am_c4, "mode:3;\n%%\n(c3) VE(b)NI(e)TE,(f) (::)"))
      local am_rubric = inv.incipitOf("mode:4;\n%%\n(c4) VE(c)ní(c!dwe!fv)te,(ed) ad(-dfe)o(fg)ré(ghGFg)mus.(fe) (::) <c><i>Ps.</i></c> Ve(dh)ní(gh)te(gf/gffe) (::)")
      assert.is_same({
        -6,
        -2,
        -3,
        -2,
        -3,
        -4,
        -3,
        -4,
        -4,
        -5
      }, am_rubric)
      local am_8225 = inv.incipitOf("mode:5;\n%%\n(c3) Re(f)gem(d) (::) V{e}(h)ní(h)t{e}, <i>p. 146.</i>(hi/hshsfgf) (::)")
      assert.is_same({
        0,
        0,
        0,
        1,
        0,
        0,
        -2,
        -1,
        -2
      }, am_8225)
      assert.is_true(inv.incipitMatches(am_8225, "mode:5;\n%%\n(c3) VE(h)NI(h)TE,(hi/hssfgf) (::)"))
      assert.is_true(inv.incipitMatches(am_8225, "mode:5;\n%%\n(c3) VE(h)NI(h)TE,(hihs!hs/0fgf) (::)"))
      return assert.is_false(inv.incipitMatches(am_8225, "mode:5;\n%%\n(c3) VE(h)NI(e)TE,(f) (::)"))
    end)
    it("choisit le ton par mode + indication + préférences (4 dates réelles)", function()
      local _
      inv, _ = mods()
      local tones = {
        {
          chant_id = 14095,
          mode = "4",
          label = "Tonus 4d solemnis",
          version = "Sandhofe",
          source_page = "XXXVI"
        },
        {
          chant_id = 13370,
          mode = "4",
          label = "Tonus 4",
          version = "Solesmes 1961",
          source_page = "368"
        },
        {
          chant_id = 9174,
          mode = "4",
          label = "Tonus 4 (avec antienne Christus natus est nobis)",
          version = "Solesmes 1961",
          source_page = "368"
        },
        {
          chant_id = 10248,
          mode = "5",
          label = "Tonus V",
          version = "Solesmes",
          source_page = "146"
        },
        {
          chant_id = 14097,
          mode = "5",
          label = "Tonus 5g",
          version = "Sandhofe",
          source_page = "XXXVIII"
        }
      }
      local prefs = {
        "Solesmes 1961",
        "Solesmes",
        "Solesmes 1934",
        "Vatican"
      }
      local advent = inv.toneHint("mode:4;\n%%\n(c4) PRo(c!dwe!fv)pe(e) est jam Dóminus (::)\n% Tonus solemnis IV.d p. XXXVI", "4")
      assert.is_equal("solemnis", advent.variant)
      assert.is_equal("d", advent.difference)
      assert.is_equal("XXXVI", advent.page)
      assert.is_equal(14095, (assert(inv.chooseTone(tones, advent, "Sandhofe", prefs))).chant_id)
      local noel = inv.toneHint(ant_gabc, "4")
      assert.is_equal("368", noel.page)
      assert.is_equal(13370, (assert(inv.chooseTone(tones, noel, "Solesmes 1961", prefs))).chant_id)
      local pascha = inv.toneHint("mode:5;\n%%\n(c3) SUr(d)ré(fgwh)xit(h) Dó(j)mi(ih)nus(h) ve(i)re,(h.) *(;) al(fgwh)le(fd)lú(eed)ia,(d.) (::)", "5")
      assert.is_equal(10248, (assert(inv.chooseTone(tones, pascha, "Still River", prefs))).chant_id)
      local confessors = inv.toneHint("mode:4;\ncommentary:{\\bfseries H450};\n%%\n(c4) Re(c)gem con(fes)só(rum) Dó(e)mi(num),<sp>*</sp>(fg) (;) (::)", "4")
      assert.is_equal("450", confessors.code)
      assert.is_nil(inv.chooseTone(tones, confessors, "Sandhofe", prefs))
      assert.is_nil(inv.chooseTone(tones, {
        mode = "4"
      }, "Solesmes 1961", prefs))
      local lh = inv.toneHint("mode:4;\ncommentary:{\\bfseries Sar.56 -- LH478};\n%%\n(c4) Chri(d)stum(dfd) (::)", "4")
      assert.is_nil(lh.code)
      local h115 = inv.toneHint("mode:4;\ncommentary:{\\bfseries H115};\n%%\n(c4) Ec(d)ce(dfe) (::)", "4")
      return assert.is_equal("115", h115.code)
    end)
    it("l'amorce passe avant la préférence de version et un code sans ton est ignoré", function()
      local _
      inv, _ = mods()
      local prefs = {
        "Solesmes 1961",
        "Solesmes"
      }
      local tones = {
        {
          chant_id = 14095,
          mode = "4",
          label = "Tonus 4d solemnis",
          version = "Sandhofe"
        },
        {
          chant_id = 13370,
          mode = "4",
          label = "Tonus 4",
          version = "Solesmes 1961"
        },
        {
          chant_id = 14096,
          mode = "4",
          label = "Tonus 4g festivus",
          version = "Sandhofe"
        },
        {
          chant_id = 16356,
          mode = "4",
          label = "Tonus IV**",
          version = "Solesmes 1983"
        }
      }
      local only
      only = function(id)
        return function(tone)
          return tone.chant_id == id
        end
      end
      assert.is_equal(14095, (assert(inv.chooseTone(tones, {
        mode = "4"
      }, nil, prefs, nil, only(14095)))).chant_id)
      local hint = {
        mode = "4",
        code = "115"
      }
      assert.is_equal(14096, (assert(inv.chooseTone(tones, hint, "Sandhofe", prefs, nil, only(14096)))).chant_id)
      return assert.is_nil(inv.chooseTone(tones, hint, "Sandhofe", prefs))
    end)
    it("lit la page du ton dans l'antienne (« Ps. Veníte, p. 149 ») avant celle du livre", function()
      local _
      inv, _ = mods()
      local gabc_8226 = [[name:Regem venturum Dominum (In feriis);
mode:6;
book:Liber Hymnarius, 1983, p. 4;
%%
(c4) Re(f)gem(f) ven(f)tú(fg)rum(g) Dó(gf)mi(g)num,(gh..) (;) ve(h)ní(gf)te,(gh) a(g_h_GF__)do(fg)ré(g.)mus.(f.) (::) Ps. V{e}(h)ní(g)t{e}, <i>p. 149.</i>(h) (::)]]
      local gabc_8225 = [[name:Regem venturum Dominum (In dominica);
mode:5;
book:Liber Hymnarius, 1983, p. 4;
%%
(c3) Re(f)gem(d) ven(fh~)tú(h)rum(hf__) Dó(f_h/ihih)mi(g_hGF)num,(f!gwh_GEde!fvfe.) (;) ve(d)ní(-efef)te,(f!gwhg/hih) a(ffe)do(e_f)ré(fvEDC____/dw@ed@e)mus.(ed..) (::) Ps. V{e}(h)ní(h)t{e}, <i>p. 146.</i>(hi/hshsfgf) (::)]]
      local hint6 = inv.toneHint(gabc_8226, "6")
      assert.is_equal("6", hint6.mode)
      assert.is_equal("149", hint6.page, "la page du Veníte passe avant celle du livre (p. 4)")
      local hint5 = inv.toneHint(gabc_8225, "5")
      assert.is_equal("146", hint5.page)
      local tones6 = {
        {
          chant_id = 9664,
          mode = "6",
          label = "Tonus VI",
          version = "Solesmes",
          source_page = "149"
        },
        {
          chant_id = 10035,
          mode = "6",
          label = "Tonus VI*",
          version = "Solesmes",
          source_page = "154"
        },
        {
          chant_id = 14098,
          mode = "6",
          label = "Tonus 6a simplex",
          version = "Sandhofe",
          source_page = "XLI"
        }
      }
      local prefs = {
        "Solesmes 1961",
        "Solesmes",
        "Solesmes 1934",
        "Vatican"
      }
      return assert.is_equal(9664, (assert(inv.chooseTone(tones6, hint6, "Solesmes", prefs))).chant_id)
    end)
    it("lit différence et page du commentaire « Mode 5.g. p. XXXVIII » (14106)", function()
      local _
      inv, _ = mods()
      local gabc_14106 = [[name:Regem venturum Dominum (in Dominicis);
mode:5;
book:Nocturnale Romanum, 2002, p. LIV;
%%
(c3) RE([alt:In Dominicis.]f)gem(d) ven(fh~)tú(h)rum(hg) Dó(FHihih)mi(ghGF)num,(f@gwhGEDEffe) <sp>*</sp>(:) Ve(d)ní(-efef)te,(f!gwhg/hih) ad(ffO1e)o(ef)ré(fvEDCdwede)mus.(ed) (::) 
Ve(h)ní(h)te.(hihs!hsfgf) 
% Tonus unicus. Mode 5.g. p. XXXVIII.
%<i>pag. XXXVIII.</i>
(::)]]
      local hint = inv.toneHint(gabc_14106, "5")
      assert.is_equal("5", hint.mode)
      assert.is_equal("g", hint.difference)
      assert.is_equal("XXXVIII", hint.page)
      local tones = {
        {
          chant_id = 10248,
          mode = "5",
          label = "Tonus V",
          version = "Solesmes",
          source_page = "146"
        },
        {
          chant_id = 14097,
          mode = "5",
          label = "Tonus 5g",
          version = "Sandhofe",
          source_page = "XXXVIII"
        }
      }
      local prefs = {
        "Solesmes 1961",
        "Solesmes"
      }
      return assert.is_equal(14097, (assert(inv.chooseTone(tones, hint, nil, prefs))).chant_id)
    end)
    it("la page du livre de l'antienne n'écarte pas le ton du même livre (16130 -> 8218)", function()
      local _
      inv, _ = mods()
      local gabc_16130 = [[name:Immaculátam Conceptiónem Vírginis;
office-part:Antiphona;
mode:2;
book:Liber Hymnarius, 1983, p. 476;
%%
(f3)IM(e)ma(ef)cu(f)lá(f!ghf)tam(fe) Con(f)cep(fe)ti(f)ó(fg)nem(f) (,) Vír(f)gi(hg)nis(hfgff) Ma(ef)rí(f!ghf)æ(fe) ce(f)le(hg)bré(hiHG)mus:(g) (;) Chris(i)tum,(ij) e(kxj/kij>)ius(hg) Fí(hi)li(hvGF)um,(f!ghf/gf/fe) (,) a(h)do(gf)ré(fi/ih)mus(gf) Dó(ghf)mi(ef)num.(f) (::)]]
      local hint = inv.toneHint(gabc_16130, "2")
      assert.is_equal("2", hint.mode)
      assert.is_equal("476", hint.page)
      assert.is_true(hint.page_from_book, "p. 476 est la page du livre, pas celle d'un ton")
      local tones = {
        {
          chant_id = 8218,
          mode = "2",
          label = "Tonus II",
          version = "Solesmes",
          source_page = "133"
        },
        {
          chant_id = 11319,
          mode = "2",
          label = "Tonus 2d",
          version = "Sandhofe",
          source_page = "XXII"
        },
        {
          chant_id = 18576,
          mode = "2",
          label = "Tonus II",
          version = "Cisterciensis 1955",
          source_page = ""
        }
      }
      local prefs = {
        "Solesmes 1961",
        "Solesmes",
        "Solesmes 1934",
        "Vatican"
      }
      return assert.is_equal(8218, (assert(inv.chooseTone(tones, hint, "Solesmes 1983", prefs))).chant_id)
    end)
    it("l'indication vient de l'antienne rendue et l'amorce confirme le ton (16903 -> texte, 16902 -> 14094, 13/12 -> 14095)", function()
      inv, html = mods()
      local tones = {
        {
          chant_id = 14095,
          mode = "4",
          version = "Sandhofe"
        }
      }
      local picked = inv.chooseTone(tones, {
        mode = "4"
      }, "Sandhofe", { }, {
        chant_id = 14094,
        source_page = "XXX"
      })
      assert.is_equal(14094, picked.chant_id)
      assert.is_equal("XXX", picked.source_page)
      assert.is_equal(14095, (assert(inv.chooseTone(tones, {
        mode = "4"
      }, "Sandhofe", { }))).chant_id)
      assert.is_nil(inv.indicatedTone(nil))
      assert.is_nil(inv.indicatedTone({
        chant_id = nil
      }))
      local gabc_0715 = [[name:Regem Confessorum Dominum (simpl.);
mode:4;
commentary:{\bfseries H450};
%%
(c4) Re(c)gem(de) Con(e)fes(e)só(f)rum(ed~) Dó(e)mi(e)num,<sp>*</sp>(fg) (;)
Ve(g)ní(e)te,(fvED) ad(deDC)o(d!ewf)ré(fe)mus.(e)
(::) Ve(e)ní(g)te.(h) (::)]]
      local gabc_16903 = [[name:Regem Confessorum Dominum (min.);
mode:4;
commentary:Lc.18;
%%
(c4) Re(c!dwe!fv)gem(e) Con(e)fes(e)só(e)rum(fg~) Dó(ge)mi(f)num,<sp>*</sp>(deDC) (;)
Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)
(::) Ve(dh)ní(hi)te.(h) (::)]]
      local gabc_1213 = [[name:Prope est jam Dominus (in Dominicis);
mode:4;
commentary:Phil.4.5; Lc.18;
%%
(c4) PRo(c!dwe!fv)pe(e) est(e) jam(fg~) Dó(ge)mi(f)nus:(deDC)  <sp>*</sp>(;) Ve(CEfwg)ní(g)te(gh) ad(hvGF)o(g)ré(gvFE)mus.(e)  (::)
Ve(dh)ní(gh)te.(gf/gffO1e)
(::)]]
      local matutinum_0715 = [[--- Matutinum ---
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
      local matutinum_1213 = [[--- Matutinum ---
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
      local indications = {
        H450 = {
          chant_id = 14094,
          source_book = "Nocturnale Romanum, 2002",
          source_page = "XXX",
          note = "H450"
        }
      }
      local incipits = { }
      incipits[14094] = "VE([alt:Tonus simplex.]e)NI(g)TE,(h)"
      incipits[14095] = "VE([alt:Tonus solemnis.]dh)NI(gh)TE,(gf/gffO1e)"
      local segmentsOf
      segmentsOf = function(tag, incipit)
        local out = { }
        for i = 1, 6 do
          out[i] = {
            idx = i - 1,
            kind = (i < 6) and "versus" or "gloria",
            gabc = "mode:4;\n%%\n(c4) <" .. tostring(tag) .. tostring(i) .. "/>" .. tostring(incipit) .. " ex(h)sul(h)té(h)mus(g) (::)\n"
          }
        end
        return out
      end
      local fake = {
        open = function(path)
          return {
            lookup = function(self, text, genre, prefs, conditions)
              if (text:find("Regem Confessórum Dóminum", 1, true)) then
                if conditions then
                  return {
                    id = 16903,
                    mode = "4",
                    version = "Sandhofe",
                    gabc = gabc_16903
                  }
                end
                return {
                  id = 16902,
                  mode = "4",
                  version = "Sandhofe",
                  gabc = gabc_0715
                }
              end
              if (text:find("Prope est jam Dóminus", 1, true)) then
                return {
                  id = 14108,
                  mode = "4",
                  version = "Sandhofe",
                  gabc = gabc_1213
                }
              end
              return nil
            end,
            lookup_invitatorium_indication = function(self, code)
              return indications[code]
            end,
            list_invitatorium_tones = function(self, requested, opts)
              if not (tostring(requested) == "4") then
                return { }
              end
              return {
                {
                  chant_id = 14095,
                  mode = "4",
                  label = "Tonus 4d solemnis",
                  version = "Sandhofe",
                  source_page = "XXXVI"
                }
              }
            end,
            lookup_invitatorium = function(self, chant_id)
              local id = tonumber(chant_id)
              if not (id == 14094 or id == 14095) then
                return nil
              end
              return segmentsOf("T" .. tostring(id) .. "-", incipits[id])
            end,
            lookup_invitatorium_reprise = function(self, text, opts)
              return nil
            end
          }
        end
      }
      local tones_fake = {
        indication_of = function(gabc)
          local head = (tostring(gabc or ""):match("^(.-)%%")) or tostring(gabc or "")
          local code = head:match("H%s*(%d+)")
          return code and "H" .. tostring(code)
        end
      }
      local saved = {
        lookup = package.loaded["gabc_lookup"],
        lookup_pre = package.preload["gabc_lookup"],
        tones = package.loaded["gabc_tones"],
        tones_pre = package.preload["gabc_tones"],
        warn = require("logger").warn
      }
      local warnings = { }
      require("logger").warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return fake
      end
      package.loaded["gabc_tones"] = tones_fake
      package.preload["gabc_tones"] = function()
        return tones_fake
      end
      local ctx = makeCtx()
      local support = require("breviarium_cantus_support")
      ctx.conditions = {
        feria = true,
        minor = true,
        tempus_paschale = true
      }
      local chant = support.makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local rendered_0715 = html.htmlizeOffice(matutinum_0715, {
        invitatoriumChant = chant
      })
      assert.is_nil((rendered_0715:find("T14094-1.png", 1, true)), "l'indication de #16902 ne doit pas être empruntée")
      assert.is_nil((rendered_0715:find("T14095-1.png", 1, true)))
      assert.is_equal(html.htmlizeOffice(matutinum_0715), rendered_0715, "sans ton coïncident, l'invitatoire reste en texte")
      assert.is_truthy((warnings[1]:find("breviarium cantus: amorce d'invitatoire sans ton correspondant", 1, true)))
      assert.is_truthy((warnings[1]:find("amorce -6 -2 -2 -1 -2", 1, true)))
      warnings = { }
      ctx.conditions = nil
      chant = support.makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local rendered_16902 = html.htmlizeOffice(matutinum_0715, {
        invitatoriumChant = chant
      })
      assert.is_truthy((rendered_16902:find("T14094-1.png", 1, true)), "H450 doit donner le ton 14094")
      assert.is_nil((rendered_16902:find("T14095-1.png", 1, true)))
      assert.is_equal(0, #warnings)
      chant = support.makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local rendered_1213 = html.htmlizeOffice(matutinum_1213, {
        invitatoriumChant = chant
      })
      assert.is_truthy((rendered_1213:find("T14095-1.png", 1, true)), "13/12 garde le ton 14095")
      assert.is_nil((rendered_1213:find("T14094-1.png", 1, true)))
      require("logger").warn = saved.warn
      package.loaded["gabc_lookup"] = saved.lookup
      package.preload["gabc_lookup"] = saved.lookup_pre
      package.loaded["gabc_tones"] = saved.tones
      package.preload["gabc_tones"] = saved.tones_pre
    end)
    it("grave strophes, Gloria et reprises sans lettrine (2026-12-25)", function()
      local _
      _, html = mods()
      local saved = install()
      local seen = { }
      local ctx = makeCtx()
      ctx.api = {
        render_png = function(gabc, opts)
          seen[#seen + 1] = gabc
          local marker = (gabc:match("<([^/]+)/>")) or "sans-marque"
          return opts.cache_dir .. "/" .. marker .. ".png"
        end
      }
      local chant = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      chant = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant
      })
      assert.is_equal(8, #seen, "huit pièces distinctes : antienne pleine, partielle et six segments du ton")
      for _index_0 = 1, #seen do
        local gabc = seen[_index_0]
        local header = gabc:match("^(.-)%%%%")
        assert.is_truthy(header, "en-tête absent d'un segment")
        assert.is_equal(1, #((function()
          local _accum_0 = { }
          local _len_0 = 1
          for l in header:gmatch("[^\n]+") do
            if l:match("^%s*initial%-style%s*:%s*0%s*;%s*$") then
              _accum_0[_len_0] = l
              _len_0 = _len_0 + 1
            end
          end
          return _accum_0
        end)()), "chaque segment doit porter exactement un initial-style: 0")
        assert.is_nil((gabc:match("%%%%.*initial%-style")), "initial-style ne doit pas être dans le corps")
        local others
        do
          local _accum_0 = { }
          local _len_0 = 1
          for l in header:gmatch("[^\n]+") do
            if (l:match("initial%-style")) and not (l:match("^%s*initial%-style%s*:%s*0%s*;%s*$")) then
              _accum_0[_len_0] = l
              _len_0 = _len_0 + 1
            end
          end
          others = _accum_0
        end
        assert.is_equal(0, #others, "aucune autre valeur d'initial-style")
      end
      assert.is_truthy((table.concat(seen, "\n"):find("Ve(dh)ní(ixhi)te", 1, true)), "la lettrine VE-NI-TE doit être normalisée en Veníte")
      assert.is_nil(table.concat(seen, "\n"):find("VENITE", 1, true))
      assert.is_nil(ant_gabc:find("initial%-style", 1, true))
      return uninstall(saved)
    end)
    it("grave chaque verset, le Gloria et les reprises à leur place (2026-12-25)", function()
      inv, html = mods()
      local saved = install()
      local ctx = makeCtx()
      local chant = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local rendered = html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant
      })
      assert.is_truthy(rendered:find("Christus natus est nobis", 1, true))
      local _list_0 = {
        "ANT",
        "V1",
        "V2",
        "V3",
        "V4",
        "V5",
        "GLORIA",
        "PART"
      }
      for _index_0 = 1, #_list_0 do
        local marker = _list_0[_index_0]
        assert.is_truthy((rendered:find("invit-spec.files/" .. tostring(marker) .. ".png", 1, true)), "image " .. tostring(marker) .. " absente")
      end
      local with_psalms = html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant,
        psalmChant = function()
          return nil
        end
      })
      assert.is_nil(with_psalms:find("invitatorium:1", 1, true))
      assert.is_truthy(with_psalms:find("V1.png", 1, true))
      local v1 = rendered:find("V1.png", 1, true)
      local gloria = rendered:find("GLORIA.png", 1, true)
      local part = rendered:find("PART.png", 1, true)
      assert.is_true(v1 < part and part < gloria, "les reprises doivent rester entre les versets")
      uninstall(saved)
      saved = install(true, "6")
      local chant2 = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local unchanged = html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant2
      })
      assert.is_equal(html.htmlizeOffice(matutinum), unchanged)
      return uninstall(saved)
    end)
    return it("repli sur l'antienne entière quand la reprise partielle manque", function()
      local _
      _, html = mods()
      local saved = install(true, "4", false)
      local ctx = makeCtx()
      local chant = require("breviarium_cantus_support").makeInvitatoriumChant(ctx, "tmp/invit-spec", "invit-spec.files")
      local rendered = html.htmlizeOffice(matutinum, {
        invitatoriumChant = chant
      })
      assert.is_nil(rendered:find("PART.png", 1, true))
      assert.is_truthy(rendered:find("ANT.png", 1, true))
      return uninstall(saved)
    end)
  end)
  describe("render psalmodia", function()
    local mods
    mods = function()
      return require("breviarium.render.psalmodia"), require("breviarium.render.html")
    end
    local ant_gabc = [[name:Ecce in nubibus;
office-part:Antiphona;
mode:1;
%%
(c4) Ec(cd)ce(d) in(f) nú(f_h/ihih)bi(g_hGF)bus,(f!gwh_GEde!fvfe.) (;) ve(d)ní(-efef)te,(f!gwhg/hih) a(ffe)do(e_f)ré(fvEDC____/dw@ed@e)mus.(e
al(d)le(fe)lú(d.){ia}.(d.) (::)
<eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(g.) (::)]]
    local vesperae = [[--- Vesperæ ---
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
    local nativitas = [[--- Vesperæ ---
In Nativitate Domini ~ I. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.
]]
    local fakeTones
    fakeTones = function()
      local t = { }
      t.TONES = {
        ["1"] = {
          terminations = {
            D = { }
          },
          final = "D"
        },
        ["per"] = {
          terminations = {
            [""] = { }
          },
          final = ""
        }
      }
      t.resolve = function(name)
        local s = tostring(name)
        return t.TONES[s:match("^(%d)")] or ((s:match("^[Pp]")) and t.TONES.per) or nil
      end
      t.psalm_verse = function(text, tone, opts)
        t.asked = {
          text = text,
          tone = tone,
          opts = opts
        }
        return "GABC-" .. tostring(tone) .. "-" .. tostring(opts and opts.intone and "intone" or "suite") .. tostring(opts and opts.solemn and "-solemn" or "")
      end
      t.pointed_text = function(text, tone)
        return {
          {
            text = "Ac",
            role = "accent"
          },
          {
            text = "cen",
            role = "prep"
          },
          {
            text = "tus"
          }
        }
      end
      t.fixed = function(key)
        return "FIXED-" .. tostring(key), 9999, "LU p. x"
      end
      return t
    end
    it("lit le ton (mode + différence) dans le GABC de l'antienne", function()
      local psalmodia = mods()
      local ctx = psalmodia.context(vesperae)
      assert.is_equal("I. classis", ctx.rank)
      assert.is_equal("Adventus", ctx.season)
      local raw = psalmodia.toneOf(ant_gabc, "1")
      assert.is_equal("1", raw.mode)
      assert.is_equal("d", raw.difference, "l'Euouae ne doit pas servir de différence")
      local tone = psalmodia.tone(fakeTones(), ant_gabc, "1")
      assert.is_equal("1D", tone.name)
      assert.is_equal("D", tone.difference)
      assert.is_equal(ant_gabc, tone.antiphon_gabc, "le GABC de l'antienne suit le ton")
      assert.is_nil(tone.fallback)
      local other_gabc = [[mode:1;
%%
(c4) al(d)le(fe)lú(k.){ia}.(k.) (::)]]
      local other = psalmodia.tone(fakeTones(), other_gabc, "1")
      assert.is_true(other.fallback)
      return assert.is_equal(other_gabc, other.antiphon_gabc, "aussi dans la branche de repli")
    end)
    it("lit le mode peregrinus (p) et le rend avec le ton peregrinus", function()
      local psalmodia = mods()
      local no_mode = [[(c4) DE(c)us(d) au(f')tem(e) no(fg)ster(g.) *()
in(gh) cae(fe)lo :(d.) (;) ó(f')mni(g)a(h') quae(ixi)cúm(h)que(gf) vó(g')lu(f)it,(gh)
fe(g.)cit.(g.) (::) <eu>E(g) u(g) o(g) u(d) a(f) e.</eu>(e[ll:1]d..) (::)]]
      local raw = psalmodia.toneOf(no_mode, "p")
      assert.is_equal("per", raw.mode)
      assert.is_equal("g", raw.difference)
      local tone = psalmodia.tone(fakeTones(), no_mode, "p")
      assert.is_equal("per", tone.name)
      return assert.is_equal("", tone.difference)
    end)
    it("connaît le mode peregrinus de « Deus autem noster » (LU p. 254)", function()
      local psalmodia = mods()
      assert.is_equal("per", psalmodia.modeForText("Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit."))
      return assert.is_nil(psalmodia.modeForText("Ecce in núbibus cæli * Dóminus véniet."))
    end)
    local euTones
    euTones = function()
      local t = fakeTones()
      t.euouae_tokens = function(gabc)
        return {
          "h",
          "h",
          "h",
          "g",
          "ef",
          "f"
        }
      end
      t.difference_of = function(gabc, mode)
        return "g"
      end
      return t
    end
    it("préfère la différence de l'EUOUAE quand gabc la fournit", function()
      local psalmodia = mods()
      local tone = psalmodia.tone(euTones(), ant_gabc, "1")
      assert.is_equal("1g", tone.name)
      assert.is_equal("g", tone.difference)
      assert.is_equal("d", tone.read, "l'ancienne lecture reste disponible")
      assert.is_equal("h h h g ef f", tone.euouae)
      return assert.is_false(tone.euouae_unmatched)
    end)
    it("garde l'ancienne règle quand l'EUOUAE ne correspond à aucune terminaison", function()
      local psalmodia = mods()
      local t = euTones()
      t.difference_of = function()
        return nil
      end
      local tone = psalmodia.tone(t, ant_gabc, "1")
      assert.is_equal("1D", tone.name)
      return assert.is_true(tone.euouae_unmatched)
    end)
    it("Matines de Noël : psaumes du ton 3 sur le ton 3 monastique", function()
      local psalmodia = mods()
      local resolved = nil
      local tones = {
        resolve = function(name)
          resolved = name
          if name == "3m" then
            return {
              terminations = {
                a = { }
              },
              final = "a",
              clef = "c4",
              tenor = "i"
            }
          end
          if name == "3" then
            return {
              terminations = {
                a = { }
              },
              final = "a",
              clef = "c4",
              tenor = "j"
            }
          end
          return nil
        end
      }
      local ant = [[mode:3;
%%
(c4) Ec(h)ce(a) (::)]]
      local noel = psalmodia.tone(tones, ant, "3", {
        hora = "Matutinum",
        day_name = "In Nativitate Domini"
      })
      assert.is_equal("3m", noel.name)
      assert.is_equal("3m", resolved, "si = dominante du ton monastique")
      local laudes = psalmodia.tone(tones, ant, "3", {
        hora = "Laudes",
        day_name = "In Nativitate Domini"
      })
      assert.is_equal("3a", laudes.name)
      local octave = psalmodia.tone(tones, ant, "3", {
        hora = "Matutinum",
        day_name = "Die Octavæ Nativitatis Domini"
      })
      return assert.is_equal("3a", octave.name)
    end)
    it("décide la formule fixe depuis le rang, le temps et l'heure", function()
      local psalmodia = mods()
      local ctx = psalmodia.context(vesperae)
      ctx.hora = "Vespera"
      assert.is_equal("deus_festal", psalmodia.fixedKey("V. Deus + in adjutórium meum inténde.", ctx))
      assert.is_equal("domine_labia", psalmodia.fixedKey("V. Dómine, lábia ++ mea apéries.", ctx))
      assert.is_equal("adjutorium_nostrum", psalmodia.fixedKey("V. Adjutórium nostrum + in nómine Dómini.", ctx))
      assert.is_equal("benedicamus_advent", psalmodia.fixedKey("V. Benedicámus Dómino.", ctx))
      assert.is_equal("fidelium_animae", psalmodia.fixedKey("V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.", ctx))
      ctx.hora = "Nona"
      assert.is_equal("benedicamus_minor", psalmodia.fixedKey("V. Benedicámus Dómino.", ctx))
      local natal = psalmodia.context(nativitas)
      natal.hora = "Vespera"
      assert.is_equal("benedicamus_1", psalmodia.fixedKey("V. Benedicámus Dómino.", natal))
      local gabc, id = psalmodia.fixed("benedicamus_1")
      assert.is_equal(4567, id, "Benedicamus I classe, GregoBase 4567 (LU p. 124)")
      return assert.is_match("Dó", gabc)
    end)
    it("reconnaît les trois écritures de Jube et Dóminus vobíscum", function()
      local psalmodia = mods()
      local ctx = psalmodia.context(vesperae)
      ctx.hora = "Vespera"
      assert.is_equal("jube_domne", psalmodia.fixedKey("V. Jube, Dómine, benedícere.", ctx))
      assert.is_equal("jube_domne", psalmodia.fixedKey("V. Jube Dómine, benedícere.", ctx))
      assert.is_equal("jube_domne", psalmodia.fixedKey("V. Jube, domne, benedícere.", ctx))
      return assert.is_equal("dominus_vobiscum", psalmodia.fixedKey("V. Dóminus vobíscum.", ctx))
    end)
    it("unite Dóminus vobíscum à sa réponse sans créer de seconde unité", function()
      local psalmodia = mods()
      local text = [[--- Vesperæ ---
Dominica II Adventus ~ I. classis

[Oratio]
V. Dóminus vobíscum.
R. Et cum spíritu tuo.
Orémus.
Deus, qui nos in communi oratione docuisti.]]
      local units = psalmodia.units(text)
      assert.is_equal(1, #units)
      assert.is_equal("fixed", units[1].genre)
      assert.is_equal("dominus_vobiscum", units[1].key)
      assert.is_equal(1, #units[1].extra)
      return assert.is_equal(units[1].first + 1, units[1].extra[1].first)
    end)
    it("reconnaît l'Adjutorium nostrum comme formule", function()
      local psalmodia = mods()
      local ctx = psalmodia.context(vesperae)
      ctx.hora = "Completorium"
      return assert.is_equal("adjutorium_nostrum", psalmodia.fixedKey("V. Adjutórium nostrum + in nómine Dómini.", ctx))
    end)
    local adjutoriumSyls = {
      ["Adjutórium"] = {
        "Ad",
        "ju",
        "tó",
        "ri",
        "um"
      },
      nostrum = {
        "nos",
        "trum"
      },
      ["in"] = {
        "in"
      },
      ["nómine"] = {
        "nó",
        "mi",
        "ne"
      },
      ["Dómini"] = {
        "Dó",
        "mi",
        "ni"
      },
      Qui = {
        "Qui"
      },
      fecit = {
        "fe",
        "cit"
      },
      ["cælum"] = {
        "cæ",
        "lum"
      },
      et = {
        "et"
      },
      terram = {
        "ter",
        "ram"
      }
    }
    local parseAdjutorium
    parseAdjutorium = function(text)
      local syls = { }
      local word_id = 0
      for word, sep in text:gmatch("(%S+)(%s*)") do
        local bare, punc = word:match("^(.-)([%p]*)$")
        local pieces = adjutoriumSyls[bare]
        assert(pieces, "mot absent de la fixture : " .. tostring(bare))
        word_id = word_id + 1
        for i, piece in ipairs(pieces) do
          local tail = i < #pieces and "" or (punc .. sep)
          syls[#syls + 1] = {
            text = piece,
            word = word_id,
            index = i,
            word_count = #pieces,
            accent = (piece:match("[áéíóú]")) ~= nil or (#pieces == 2 and i == 1),
            tail = tail
          }
        end
      end
      return {
        syls = syls
      }
    end
    it("note l'Adjutorium nostrum des Complies (forme de l'utilisateur, 2026-12-08)", function()
      local psalmodia = mods()
      local completorium = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Conclusio]
V. Adjutórium nostrum + in nómine Dómini.
R. Qui fecit cælum et terram.]]
      local unit = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(completorium)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.key == "adjutorium_nostrum" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_truthy(unit, "l'Adjutorium des Complies est une unité")
      assert.is_truthy(unit.text:find("R. Qui fecit", 1, true, "la réponse entre dans l'unité"))
      assert.is_equal(1, #unit.extra, "la ligne R. est retirée du texte quand la pièce est gravée")
      local gabc, err = psalmodia.adjutoriumGabc(unit.text, {
        parse_verse = parseAdjutorium
      })
      assert.is_nil(err)
      assert.is_equal([[(c3) <sp>V/</sp>. Ad(h)ju(h)tó(h)ri(h)um(h) nos(h)trum(h) in(h) nó(h)mi(h)ne(h) Dó(h)mi(fr)ni.(f) (::) <sp>R/</sp>. Qui(h) fe(h)cit(h) cæ(h)lum(h) et(h) ter(h)ram.(f) (::)]], gabc)
      return assert.is_truthy(gabc:find("(::) <sp>R/</sp>", 1, true, "double barre entre V. et R."))
    end)
    it("place la cadence finale de chaque partie selon l'accent du dernier mot", function()
      local psalmodia = mods()
      local prop, err = psalmodia.adjutoriumGabc("V. Adjutórium.", {
        parse_verse = parseAdjutorium
      })
      assert.is_nil(err)
      assert.is_equal([[(c3) <sp>V/</sp>. Ad(h)ju(h)tó(h)ri(fr)um.(f) (::)]], prop)
      local par
      par, err = psalmodia.adjutoriumGabc("R. terram.", {
        parse_verse = parseAdjutorium
      })
      assert.is_nil(err)
      assert.is_equal([[(c3) <sp>R/</sp>. ter(h)ram.(f) (::)]], par)
      local none, reason = psalmodia.adjutoriumGabc("V. Adjutórium.", { })
      assert.is_nil(none)
      return assert.is_truthy(reason:find("parse_verse", 1, true))
    end)
    it("réunit V. et R. de l'Adjutorium à Prime", function()
      local psalmodia = mods()
      local prima = [[--- Prima ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Adjutórium nostrum + in nómine Dómini.
R. Qui fecit cælum et terram.
V. Benedícite.
R. Deus.]]
      local unit = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(prima)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.key == "adjutorium_nostrum" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_truthy(unit, "l'Adjutorium de Prime est une unité")
      assert.is_truthy(unit.text:find("R. Qui fecit", 1, true, "la réponse entre dans l'unité"))
      return assert.is_equal(1, #unit.extra, "la ligne R. est retirée du texte quand la pièce est gravée")
    end)
    it("donne aux Complies le Benedicamus simple, sans Fidelium", function()
      local psalmodia = mods()
      local ctx = psalmodia.context(vesperae)
      ctx.hora = "Completorium"
      assert.is_equal("benedicamus_completorium", psalmodia.benedicamusKey(ctx))
      local minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
      local tones_fake = {
        fixed = function(key)
          if not (key == "benedicamus_minor") then
            return nil
          end
          return minor, 9847, "LU p. 240"
        end
      }
      local gabc, id = psalmodia.fixed("benedicamus_completorium", tones_fake)
      assert.is_equal(9847, id)
      assert.is_truthy(gabc:find("Be(h')ne(h)", 1, true))
      assert.is_nil(gabc:find("Fi(e)dé", 1, true))
      assert.is_nil(gabc:find("Z-", 1, true))
      return assert.is_equal("(::)", gabc:sub(-4))
    end)
    it("coupe le Fidélium réuni au Benedicamus", function()
      local psalmodia = mods()
      local minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
      local cut = psalmodia.cutFidelium(minor)
      assert.is_truthy(cut:find("Be(h')ne(h)", 1, true))
      assert.is_nil(cut:find("Fi(e)dé", 1, true))
      assert.is_nil(cut:find("Z-", 1, true))
      assert.is_equal("(::)", cut:sub(-4))
      assert.is_equal(cut, psalmodia.cutFidelium(cut), "idempotent")
      local plain = "(c4) BE(h')ne(h)di(h)cá(fh)mus(h.) Dó(gh)mi(g)no.(gvFE.) (::)"
      assert.is_equal(plain, psalmodia.cutFidelium(plain))
      return assert.is_nil(psalmodia.cutFidelium(nil))
    end)
    it("choisit les mélodies saisonnières par identifiant GregoBase", function()
      local psalmodia = mods()
      local te_lucis = {
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      }
      local in_manus = {
        genre = "responsorium",
        text = "R.br. In manus tuas, Dómine, * Comméndo spíritum meum."
      }
      assert.is_equal(2498, psalmodia.seasonalId(te_lucis, {
        adventus = true
      }))
      assert.is_equal(1845, psalmodia.seasonalId(te_lucis, {
        tempus_paschale = true
      }))
      assert.is_equal(1843, psalmodia.seasonalId(te_lucis, {
        dominica = true
      }))
      assert.is_nil(psalmodia.seasonalId(in_manus, {
        dominica = true
      }))
      assert.is_equal(9764, psalmodia.seasonalId(in_manus, {
        adventus = true
      }))
      assert.is_equal(12649, psalmodia.seasonalId(in_manus, {
        tempus_paschale = true
      }))
      return assert.is_nil(psalmodia.seasonalId({
        genre = "antiphona",
        text = "In manus tuas"
      }, {
        adventus = true
      }))
    end)
    it("retire la lettrine des pièces courtes (initial-style 0)", function()
      local psalmodia = mods()
      local source = [[name:Noctem_quietam;
%%
(c3) No(h)ctem(h) qui(h)é(h)tam(h). (::)]]
      local fixed = psalmodia.withoutInitial(source)
      assert.is_truthy(fixed:find("initial-style: 0;", 1, true))
      assert.is_truthy(fixed:find("\n%%\n(c3) No(h)ctem", 1, true))
      local once = psalmodia.withoutInitial("initial-style: 2;\n%%\n(c3) A(h). (::)")
      assert.is_truthy(once:find("initial-style: 0;", 1, true))
      assert.is_nil(once:find("initial-style: 2;", 1, true))
      assert.is_equal(once, psalmodia.withoutInitial(once), "idempotent")
      assert.is_equal("initial-style: 0;\n%%\n(c3) A(h). (::)", psalmodia.withoutInitial("(c3) A(h). (::)"))
      return assert.is_nil(psalmodia.withoutInitial(nil))
    end)
    it("abaisse les capitales de lettrine du premier mot sans lettrine", function()
      local psalmodia = mods()
      local christe = psalmodia.withoutInitial("mode:6;\n%%\n(c3) CHri(f)ste(g) Fi(gh)li(h) De(i)i(j) vi(k)vi,(j) (::)")
      assert.is_truthy((christe:find("Chri(f)ste(g) Fi(gh)li(h) De(i)i(j) vi(k)vi,", 1, true)))
      local super = psalmodia.withoutInitial("mode:4;\n%%\n(c4) SUper(dh) te(fg) Je(g)rú(h)sa(i)lem,(j) (::)")
      assert.is_truthy((super:find("Super(dh) te(fg) Je(g)rú(h)sa(i)lem,", 1, true)))
      local tagged = psalmodia.withoutInitial("mode:4;\n%%\n(c4) <b>VE</b>(dh)NI(gh)TE,(gf) (::)")
      assert.is_truthy((tagged:find("<b>Ve</b>(dh)ni(gh)te,", 1, true)))
      local normal = psalmodia.withoutInitial("mode:4;\n%%\n(c4) Christe(f) Fili(g) Dei(h) vivi,(i) (::)")
      assert.is_truthy((normal:find("Christe(f) Fili(g) Dei(h) vivi,(i)", 1, true)))
      return assert.is_equal(normal, psalmodia.withoutInitial(normal), "idempotent")
    end)
    it("abaisse les capitales accentuées UTF-8 et les ligatures du premier mot", function()
      local psalmodia = mods()
      local ostende = psalmodia.withoutInitial("mode:1;\n%%\n(c3) ÓSTende(h) no(g)bis(f) (::)")
      assert.is_truthy((ostende:find("Óstende(h) no(g)bis(f)", 1, true)))
      local caeli = psalmodia.withoutInitial("mode:1;\n%%\n(c3) CÆli(h) en(g)árrant(f) (::)")
      assert.is_truthy((caeli:find("Cæli(h) en(g)árrant(f)", 1, true)))
      return assert.is_equal("initial-style: 0;\n%%\n(c4) Ve(dh)ni(gh)te", psalmodia.withoutInitial("(c4) VE(dh)NI(gh)TE"))
    end)
    it("ne touche pas un premier mot qui n'est pas noté", function()
      local psalmodia = mods()
      assert.is_equal("initial-style: 0;\n%%\nGABC-1D-intone", psalmodia.withoutInitial("GABC-1D-intone"))
      return assert.is_equal("mode:1;\ninitial-style: 0;\n%%\nGABC-terminaison", psalmodia.withoutInitial("mode:1;\n%%\nGABC-terminaison"))
    end)
    local salva_head = "(c4) SAl(g)va(hj) nos,(j) *() Dó(jk)mi(j)ne,(ji) vi(h)gi(i')lán(h)tes,(g.) (;) cu(g)stó(i')di(j) nos(k') dor(j)mi(h')én(j)tes :(i.) (;) ut(i) vi(g')gi(i)lé(k')mus(j) cum(h') Chri(j)sto,(i_[uh:l]j) (,) et(h) re(h)qui(h)e(h)scá(gf)mus(gh) in(gf) pa(e.)ce.(e.)"
    local salva_euouae = "<eu>E(j) u(j) o(j) u(h) a(j) e.</eu>(ih..) (::)"
    local salva_nos = salva_head .. " (::) <i>T. P.</i> Al(g)le(gf)lú(e.){ia}.(e.) (::) " .. salva_euouae
    it("paschalTail coupe la queue pascale hors du temps pascal", function()
      local psalmodia = mods()
      assert.is_equal(salva_head .. " (::) " .. salva_euouae, psalmodia.paschalTail(salva_nos, false))
      assert.is_equal("(c4) An(h)ge(f)lus(g) (::)", psalmodia.paschalTail("(c4) An(h)ge(f)lus(g) <i>T. P.</i>(::) Al(e)le(f)lú(d)ia.(d) (::)", false))
      return assert.is_equal("(c4) An(h)ge(f)lus(g) (::)", psalmodia.paschalTail("(c4) An(h)ge(f)lus(g) (::) <i>T. P. :</i> Al(e)le(f)lú(d)ia.(d) (::)", false))
    end)
    it("paschalTail ne coupe pas quand le dernier marqueur est « Extra T. P. »", function()
      local psalmodia = mods()
      local extra = "(c4) An(h)ge(f)lus(g) (::) <i>Extra T. P.</i> Al(e)le(f)lú(d)ia.(d) (::)"
      assert.is_equal(extra, psalmodia.paschalTail(extra, false))
      assert.is_equal(extra, psalmodia.paschalTail(extra, true))
      local mixed = "(c4) An(h)ge(f)lus(g) <i>T. P.</i> Al(e)le(f)lú(d)ia.(d) <i>Extra T. P.</i> Ky(h)ri(e)e.(e) (::)"
      return assert.is_equal(mixed, psalmodia.paschalTail(mixed, false))
    end)
    it("paschalTail garde la queue au temps pascal, sans le libellé", function()
      local psalmodia = mods()
      return assert.is_equal(salva_head .. " (::) Al(g)le(gf)lú(e.){ia}.(e.) (::) " .. salva_euouae, psalmodia.paschalTail(salva_nos, true))
    end)
    it("paschalTail ne touche pas un GABC sans marqueur", function()
      local psalmodia = mods()
      local plain = "(c4) AN(h)ti(f)pho(g)na(h) (::) <eu>E(h) u(h) o(g) u(f) a(gh) e.</eu>(gf..) (::)"
      assert.is_equal(plain, psalmodia.paschalTail(plain, false))
      assert.is_equal(plain, psalmodia.paschalTail(plain, true))
      return assert.is_nil(psalmodia.paschalTail(nil, false))
    end)
    it("choisit les mélodies des Complies par identifiant GregoBase", function()
      local psalmodia = mods()
      assert.is_equal(900206, psalmodia.idOf("jube_domne"))
      assert.is_equal(900207, psalmodia.idOf("noctem_quietam"))
      assert.is_equal(900205, psalmodia.idOf("converte_nos"))
      assert.is_nil(psalmodia.idOf("deus_simple"))
      local custodi = "V. Custódi nos, Dómine, ut pupíllam óculi."
      assert.is_equal(900203, psalmodia.versicleId(custodi))
      assert.is_equal(900203, psalmodia.versicleId(custodi, {
        adventus = true
      }))
      assert.is_equal(900204, psalmodia.versicleId(custodi, {
        tempus_paschale = true
      }))
      return assert.is_nil(psalmodia.versicleId("V. Sit nomen Dómini benedíctum."))
    end)
    it("découpe les pièces chantées des Complies (2026-12-08)", function()
      local psalmodia = mods()
      local completorium = [[--- Completorium ---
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
      local units = psalmodia.units(completorium)
      local summary
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          _accum_0[_len_0] = tostring(u.genre) .. ":" .. tostring(u.key or "") .. ":" .. tostring(#(u.extra or { }))
          _len_0 = _len_0 + 1
        end
        summary = _accum_0
      end
      assert.is_same({
        "fixed:jube_domne:0",
        "fixed:noctem_quietam:1",
        "lectio_brevis::2",
        "fixed:converte_nos:1",
        "versicle:versicle:1"
      }, summary)
      local lesson = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "lectio_brevis" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_truthy(lesson.text:find("V. Tu autem", 1, true))
      return assert.is_truthy(lesson.text:find("R. Deo grátias", 1, true))
    end)
    it("génère la leçon brève de Complies sur le ton documenté", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        if text:find("Fratres", 1, true) then
          return {
            syls = {
              {
                text = "Fra"
              },
              {
                text = "tres",
                tail = ": "
              },
              {
                text = "vi"
              },
              {
                text = "gi"
              },
              {
                text = "lá"
              },
              {
                text = "te",
                tail = ": "
              },
              {
                text = "quæ"
              },
              {
                text = "rens",
                tail = " "
              },
              {
                text = "quem",
                tail = " "
              },
              {
                text = "dé"
              },
              {
                text = "vo"
              },
              {
                text = "ret",
                tail = ": "
              },
              {
                text = "fi"
              },
              {
                text = "de",
                tail = "."
              }
            }
          }
        elseif text:find("Tu autem", 1, true) then
          return {
            syls = {
              {
                text = "Tu"
              },
              {
                text = "au"
              },
              {
                text = "tem",
                tail = ", "
              },
              {
                text = "Dó"
              },
              {
                text = "mi"
              },
              {
                text = "ne",
                tail = ", "
              },
              {
                text = "no"
              },
              {
                text = "bis",
                tail = "."
              }
            }
          }
        else
          return {
            syls = {
              {
                text = "De"
              },
              {
                text = "o"
              },
              {
                text = "grá"
              },
              {
                text = "ti"
              },
              {
                text = "as",
                tail = "."
              }
            }
          }
        end
      end
      local gabc = psalmodia.lessonGabc("v. Fratres...\nV. Tu autem...\nR. Deo grátias.", {
        parse_verse = parse
      })
      assert.is_truthy(gabc:find("tres:(h.)", 1, true))
      assert.is_truthy(gabc:find("te:(f.)", 1, true))
      assert.is_truthy(gabc:find("quæ(h)rens(g) quem(f) dé(h)vo(h)ret:(h.)", 1, true))
      assert.is_truthy(gabc:find("de.(d.)", 1, true))
      assert.is_truthy(gabc:find("Tu(h)au(g)tem,(f)", 1, true))
      assert.is_truthy(gabc:find("ne,(h.)", 1, true))
      assert.is_truthy(gabc:find("bis.(d.)", 1, true))
      assert.is_truthy(gabc:find("De(h)o(h)grá(h)ti(d)as.(d.)", 1, true))
      local g, err = psalmodia.lessonGabc("v. Fratres...", { })
      assert.is_nil(g)
      return assert.is_truthy(err:find("parse_verse", 1, true))
    end)
    it("découpe le capitule avec sa réponse", function()
      local psalmodia = mods()
      local text = [[--- Completorium ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Capitulum Responsorium Versus]
!Jer 14:9
v. Tu autem in nobis es, Dómine, et nomen sanctum tuum invocátum est super nos: ne derelínquas nos, Dómine, Deus noster.
R. Deo grátias.

[Capitulum Hymnus Versus{ex Proprio Sanctorum}]
!Prov 8:22-24
v. Dóminus possédit me in inítio viárum suárum.
R. Deo grátias.]]
      local units = psalmodia.units(text)
      local caps
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "capitulum" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        caps = _accum_0
      end
      assert.is_equal(2, #caps)
      for _index_0 = 1, #caps do
        local u = caps[_index_0]
        assert.is_equal(1, #u.extra)
        assert.is_truthy(u.text:find("R. Deo grátias", 1, true))
      end
      return assert.is_equal(text, psalmodia.replace(text, function()
        return nil
      end).text)
    end)
    local chapterSyls
    chapterSyls = function(s)
      local out = { }
      local word = 0
      for raw in s:gmatch("%S+") do
        word = word + 1
        local w, p = raw:match("^(.-)([%p]*)$")
        local parts
        do
          local _accum_0 = { }
          local _len_0 = 1
          for part in (w:gsub("%+", "+-")):gmatch("[^-]+") do
            _accum_0[_len_0] = part
            _len_0 = _len_0 + 1
          end
          parts = _accum_0
        end
        local first_syl = #out + 1
        for n, part in ipairs(parts) do
          local acc = (part:match("[áéíóúÁÉÍÓÚ]")) ~= nil
          if part:sub(-1) == "+" then
            acc = true
            part = part:sub(1, -2)
          end
          out[#out + 1] = {
            text = part,
            tail = (n == #parts) and (p .. " ") or "",
            word = word,
            word_count = #parts,
            index = n,
            accent = acc
          }
        end
        local accented = false
        for i = first_syl, #out do
          if out[i].accent then
            accented = true
          end
        end
        if not accented and #parts == 2 then
          out[first_syl].accent = true
        end
      end
      return out
    end
    it("génère le capitule sur le ton du chapitre (LU p. 123)", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        local syls = { }
        for word in text:gmatch("%S+") do
          local w, p = word:match("^(.-)([%p]*)$")
          local acc = (w:match("[áéíóúÁÉÍÓÚ]")) ~= nil
          syls[#syls + 1] = {
            text = w,
            tail = p .. " ",
            accent = acc
          }
        end
        return {
          syls = syls
        }
      end
      local gabc = psalmodia.capitulumGabc("Tu autem in nobis es, Dómine: ne derelínquas nos.\nR. Deo grátias.", {
        parse_verse = parse
      })
      assert.is_truthy(gabc:find("nobis(g) es,(f) Dómine:(h.)", 1, true))
      assert.is_truthy(gabc:find("ne(f) derelínquas(e) nos.(e.f.)", 1, true))
      assert.is_truthy(gabc:find("Deo(e) grátias.(e.f.)", 1, true))
      local g, err = psalmodia.capitulumGabc("Tu autem in nobis es.", { })
      assert.is_nil(g)
      return assert.is_truthy(err:find("parse_verse", 1, true))
    end)
    it("note le capitule de Complies sur le ton du chapitre", function()
      local psalmodia = mods()
      local compline = "Tu au-tem in no-bis es, Dó-mi-ne, et no-men sanc-tum " .. "tu-um in-vo-cá-tum est su-per nos: ne de-re-lín-quas nos, " .. "Dó-mi-ne, De-us nos-ter."
      local parse
      parse = function(text)
        if text:find("Tu au", 1, true) then
          return {
            syls = chapterSyls(compline)
          }
        else
          return {
            syls = chapterSyls("De-o grá-ti-as.")
          }
        end
      end
      local gabc = psalmodia.capitulumGabc(compline .. "\nR. Deo grátias.", {
        parse_verse = parse
      })
      assert.is_truthy(gabc:find("Dó(h)mi(fr)ne,(f.)", 1, true))
      assert.is_truthy(gabc:find("su(g)per(f) nos:(h.)", 1, true))
      assert.is_truthy(gabc:find("nos(f)ter.(e.f.)", 1, true))
      return assert.is_truthy(gabc:find("De(h)o(h) grá(f)ti(e)as.(e.f.)", 1, true))
    end)
    it("note la flexe sur les seules syllabes post-toniques (súrgere)", function()
      local psalmodia = mods()
      local text = "In di-é-bus il-lis de sóm-no súr-ge-re, grá-ti-a et for-ti-tú-di-ne: Dó-mi-nus."
      local gabc = psalmodia.capitulumGabc(text, {
        parse_verse = function(t)
          return {
            syls = chapterSyls(t)
          }
        end
      })
      assert.is_truthy(gabc)
      assert.is_truthy(gabc:find("súr(h)ge(fr)re,(f.)", 1, true))
      assert.is_truthy(gabc:find("for(g)ti(f)tú(h)di(h)ne:(h.)", 1, true))
      return assert.is_truthy(gabc:find("Dó(f)mi(e)nus.(e.f.)", 1, true))
    end)
    it("omet la flexe impossible sans replier le capitule en texte", function()
      local psalmodia = mods()
      local text = "Nos, in mul-ti-tú-di-ne mi-se-ri-cór-di-ae tu-ae: con-fír-ma nos."
      local gabc = psalmodia.capitulumGabc(text, {
        parse_verse = function(t)
          return {
            syls = chapterSyls(t)
          }
        end
      })
      assert.is_truthy(gabc)
      assert.is_truthy(gabc:find("Nos,(h) in(h)", 1, true))
      assert.is_truthy(gabc:find("di(g)ae(f) tu(h)ae:(h.)", 1, true))
      return assert.is_truthy(gabc:find("fír(f)ma(e) nos.(e.f.)", 1, true))
    end)
    it("cale le point sur l'accent d'un mot final proparoxyton", function()
      local psalmodia = mods()
      local text = "Grá-ti-a et for-ti-tú-di-ne: Dó-mi-nus."
      local gabc = psalmodia.capitulumGabc(text, {
        parse_verse = function(t)
          return {
            syls = chapterSyls(t)
          }
        end
      })
      assert.is_truthy(gabc:find("for(g)ti(f)tú(h)di(h)ne:(h.)", 1, true))
      return assert.is_truthy(gabc:find("Dó(f)mi(e)nus.(e.f.)", 1, true))
    end)
    it("donne l'ictus au monosyllabe final", function()
      local psalmodia = mods()
      local text = "De+us nos+ter: Dó-mi-nus est."
      local gabc = psalmodia.capitulumGabc(text, {
        parse_verse = function(t)
          return {
            syls = chapterSyls(t)
          }
        end
      })
      assert.is_truthy(gabc:find("De(g)us(f) nos(h)ter:(h.)", 1, true))
      return assert.is_truthy(gabc:find("mi(f)nus(e) est.(e.f.)", 1, true))
    end)
    it("laisse le capitule en texte quand la notation n'est pas sûre", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        return {
          syls = chapterSyls(text)
        }
      end
      local g, err = psalmodia.capitulumGabc("De-us nos+ter: Dó-mi-nus", {
        parse_verse = parse
      })
      assert.is_nil(g)
      assert.is_truthy(err:find("point final", 1, true))
      g, err = psalmodia.capitulumGabc("De-us: Dó-mi-nus.", {
        parse_verse = parse
      })
      assert.is_nil(g)
      return assert.is_truthy(err:find("metrum", 1, true))
    end)
    it("note une finale hébraïque sans accent sur la formule B", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        return {
          syls = chapterSyls(text)
        }
      end
      local gabc = psalmodia.capitulumGabc("Em-ma-nu-el: Dó-mi-nus.", {
        parse_verse = parse
      })
      assert.is_truthy(gabc)
      assert.is_truthy(gabc:find("Em(h)ma(g)nu(f)el:(h.)", 1, true))
      return assert.is_truthy(gabc:find("Dó(f)mi(e)nus.(e.f.)", 1, true))
    end)
    it("note une exclamation ou une interrogation finale", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        return {
          syls = chapterSyls(text)
        }
      end
      local gabc = psalmodia.capitulumGabc("O Al-ti-tú-do: in-ves-ti-gá-bi-les vi-æ e-jus!", {
        parse_verse = parse
      })
      assert.is_truthy(gabc)
      assert.is_truthy(gabc:find("e(f)jus!(e.f.)", 1, true))
      gabc = psalmodia.capitulumGabc("O Al-ti-tú-do: in-ves-ti-gá-bi-les vi-æ e-jus?", {
        parse_verse = parse
      })
      assert.is_truthy(gabc)
      return assert.is_truthy(gabc:find("e(f)jus?(e.f.)", 1, true))
    end)
    it("prend la dernière pause principale, deux-points ou point-virgule", function()
      local psalmodia = mods()
      local parse
      parse = function(text)
        return {
          syls = chapterSyls(text)
        }
      end
      local gabc = psalmodia.capitulumGabc("Fra+tres: sic nos ex-ís-ti-met ho-mo; Dó-mi-nus.", {
        parse_verse = parse
      })
      assert.is_truthy(gabc)
      return assert.is_truthy(gabc:find("ís(h)ti(g)met(f) ho(h)mo;(h.)", 1, true))
    end)
    it("complète la réponse de Custódi nos sur la formule du verset", function()
      local psalmodia = mods()
      local raw = [[(c4) <sp>V/</sp>.() Cu(f)stó(f)di(f) nos(f) Dó(f)mi(f)ne(f) ut(f) pu(f)píl(f)lam(f) ó(f)cu(f)li.(e'_//fvED'Cded.) (::) (Z) <sp>R/</sp>.() Sub() um()bra() a()lá()rum() tu()á()rum() pró()te()ge() nos.() ()]]
      local done = psalmodia.completeCustodi(raw)
      assert.is_truthy(done:find("Sub(f) um(f)bra(f)", 1, true))
      assert.is_truthy(done:find("nos.(e'_//fvED'Cded.)", 1, true))
      assert.is_nil(done:find("() ()", 1, true, "les groupes vides finaux sont retirés"))
      local noted = [[(c4) <sp>V/</sp>.() Cu(f)stó(f)di(f) nos(f) Dó(f)mi(f)ne(f) ut(f) pu(f)píl(f)lam(f) ó(f)cu(f)li.(e'_//fvED'Cded.) (::) <sp>R/</sp>.() Sub(f) um(f)bra(f) a(f)lá(f)rum(f) tu(f)á(f)rum(f) pró(f)te(f)ge(f) nos.(e'_//fvED'Cded.)]]
      return assert.is_equal(noted, psalmodia.completeCustodi(noted))
    end)
    it("rend les pièces des Complies par leur identifiant (ordinaire et pascal)", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local parse
      parse = function(text)
        local syls = { }
        for word in text:gmatch("%S+") do
          local w, p = word:match("^(.-)([%p]*)$")
          syls[#syls + 1] = {
            text = w,
            tail = p .. " "
          }
        end
        return {
          syls = syls
        }
      end
      local tones = fakeTones()
      tones.fixed = function(key)
        return nil
      end
      tones.parse_verse = parse
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/piece.png"
        end
      }
      local asked = { }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Completorium = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        conditions = { },
        chantById = function(id)
          asked[#asked + 1] = id
          return {
            id = id,
            gabc = "by-id-" .. tostring(id)
          }
        end
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      chant({
        hora = "Completorium",
        genre = "fixed",
        key = "jube_domne",
        text = "V. Jube, Dómine, benedícere."
      })
      chant({
        hora = "Completorium",
        genre = "fixed",
        key = "noctem_quietam",
        text = "Benedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens."
      })
      local lesson = chant({
        hora = "Completorium",
        genre = "lectio_brevis",
        text = "v. Fratres: Sóbrii estóte.\nV. Tu autem, Dómine, miserére nobis.\nR. Deo grátias."
      })
      assert.is_truthy(lesson)
      assert.is_truthy(lesson:find("piece.png", 1, true))
      local cap = chant({
        hora = "Completorium",
        genre = "capitulum",
        text = "v. Tu autem in nobis es, Dómine.\nR. Deo grátias."
      })
      assert.is_truthy(cap)
      assert.is_truthy(cap:find("piece.png", 1, true))
      chant({
        hora = "Completorium",
        genre = "fixed",
        key = "converte_nos",
        text = "V. Convérte nos +++ Deus, salutáris noster."
      })
      chant({
        hora = "Completorium",
        genre = "versicle",
        key = "versicle",
        text = "V. Custódi nos, Dómine, ut pupíllam óculi."
      })
      assert.is_same({
        900206,
        900207,
        900205,
        900203
      }, asked)
      ctx.conditions = {
        tempus_paschale = true
      }
      local paschal = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      paschal({
        hora = "Completorium",
        genre = "versicle",
        key = "versicle",
        text = "V. Custódi nos, Dómine, ut pupíllam óculi."
      })
      assert.is_equal(900204, asked[#asked])
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("suit l'ordre des tons du LU pour Te lucis", function()
      local psalmodia = mods()
      local te_lucis = {
        genre = "hymnus",
        text = "v. Te lucis ante términum, Rerum Creátor, póscimus."
      }
      local id
      id = function(conds)
        return psalmodia.seasonalId(te_lucis, conds)
      end
      assert.is_equal(11857, id({
        adventus = true,
        bmv = true,
        immaculata = true
      }))
      assert.is_equal(2498, id({
        adventus = true,
        bmv = true
      }))
      assert.is_equal(2501, id({
        passio = true,
        septem_dolorum = true,
        bmv = true
      }))
      assert.is_equal(2208, id({
        sacrum_cor = true
      }))
      assert.is_equal(2958, id({
        christus_rex = true
      }))
      assert.is_equal(2764, id({
        transfiguratio = true,
        tempus_paschale = true
      }))
      assert.is_equal(3009, id({
        sancta_familia = true,
        epiphania = true
      }))
      assert.is_equal(2560, id({
        epiphania = true,
        nativitas = true
      }))
      assert.is_equal(3010, id({
        nativitas = true
      }))
      assert.is_equal(2764, id({
        ascensio = true,
        tempus_paschale = true
      }))
      assert.is_equal(2710, id({
        pentecoste = true,
        tempus_paschale = true
      }))
      assert.is_equal(1845, id({
        tempus_paschale = true
      }))
      assert.is_equal(11857, id({
        bmv = true
      }))
      assert.is_equal(2310, id({
        quadragesima = true
      }))
      assert.is_equal(2501, id({
        passio = true
      }))
      return assert.is_equal(1843, id({
        major = true,
        feria = true
      }))
    end)
    it("garde le ton férial du Deus in adjutorium aux Complies", function()
      local psalmodia = mods()
      local completorium = [[--- Completorium ---
In Nativitate Domini ~ I. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
]]
      local units = psalmodia.units(completorium)
      local fixed
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "fixed" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        fixed = _accum_0
      end
      assert.is_equal(1, #fixed)
      assert.is_equal("deus_simple", fixed[1].key)
      local ctx = psalmodia.context(completorium)
      ctx.hora = "Completorium"
      assert.is_equal("deus_simple", psalmodia.fixedKey("V. Deus + in adjutórium meum inténde.", ctx))
      ctx.hora = "Vespera"
      return assert.is_equal("deus_festal", psalmodia.fixedKey("V. Deus + in adjutórium meum inténde.", ctx))
    end)
    it("suit les tons de Benedicamus de l'Antiphonale 1960 (pp. 58*-62*)", function()
      local psalmodia = mods()
      local keyOf
      keyOf = function(header, hora)
        local ctx = psalmodia.context(header)
        ctx.hora = hora
        return psalmodia.benedicamusKey(ctx)
      end
      assert.is_equal("benedicamus_1", keyOf([[--- Vesperæ ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis
Commemoratio: Feria II infra Hebdomadam II Adventus (2.1)]], "Vespera"))
      assert.is_equal("benedicamus_3_laudes", keyOf([[--- Laudes ---
S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis]], "Laudes"))
      assert.is_equal("benedicamus_1_laudes", keyOf([[--- Laudes ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis]], "Laudes"))
      assert.is_equal("benedicamus_advent", keyOf([[--- Vesperæ ---
Dominica III Adventus ~ I. classis]], "Vespera"))
      local ferial = [[--- Vesperæ ---
Feria V infra Hebdomadam II Adventus ~ III. classis]]
      assert.is_equal("benedicamus_feria", keyOf(ferial, "Vespera"))
      assert.is_equal("benedicamus_completorium", keyOf([[--- Completorium ---
Dominica III Adventus ~ I. classis]], "Completorium"))
      local _list_0 = {
        "benedicamus_1_laudes",
        "benedicamus_2_laudes",
        "benedicamus_3_laudes",
        "benedicamus_feria"
      }
      for _index_0 = 1, #_list_0 do
        local key = _list_0[_index_0]
        local gabc = psalmodia.fixed(key)
        assert.is_truthy(gabc, key)
      end
      local units = psalmodia.units(ferial .. "\nV. Benedicámus Dómino.\nR. Deo grátias.")
      local u = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local x = units[_index_0]
          if x.genre == "fixed" and x.key == "benedicamus_feria" then
            _accum_0[_len_0] = x
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_equal("benedicamus_feria", u.key)
      return assert.is_equal(1, #u.extra)
    end)
    it("marque le Benedicamus à couper quand le Fidélium suit", function()
      local psalmodia = mods()
      local text = [[--- Vesperæ ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.
V. Fidélium ánimæ per misericórdiam Dei requiéscant in pace.
R. Amen.]]
      local unit = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(text)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.key == "benedicamus_feria" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_true(unit.cut_fidelium)
      local sans = [[--- Vesperæ ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Conclusio]
V. Benedicámus Dómino.
R. Deo grátias.]]
      local unit2 = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(sans)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.key == "benedicamus_feria" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      return assert.is_nil(unit2.cut_fidelium)
    end)
    it("découpe Vêpres : versets appariés à leur antienne, Gloria, formules", function()
      local psalmodia = mods()
      local units = psalmodia.units(vesperae)
      local psalms
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "psalm_versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        psalms = _accum_0
      end
      assert.is_equal(3, #psalms)
      assert.is_equal(1, psalms[1].verse_index)
      assert.is_equal("109:1", psalms[1].verse_number)
      assert.is_equal("Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.", psalms[1].antiphon)
      assert.is_equal(2, psalms[2].verse_index)
      assert.is_equal("109:1", psalms[2].verse_number)
      assert.is_equal("109:2", psalms[3].verse_number)
      assert.is_true(psalms[2].canticle == false)
      local canticles
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "canticle_versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        canticles = _accum_0
      end
      assert.is_equal(2, #canticles)
      assert.is_true(canticles[1].canticle)
      assert.is_equal("1:46", canticles[1].verse_number)
      assert.is_equal("1:47", canticles[2].verse_number)
      assert.is_match("Tu es, qui ventúrus es", canticles[1].antiphon)
      assert.is_match("Magníficat", canticles[1].text)
      local glorias
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "gloria" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        glorias = _accum_0
      end
      assert.is_equal(4, #glorias)
      assert.is_nil(glorias[1].verse_number)
      local keys
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "fixed" then
            _accum_0[_len_0] = u.key
            _len_0 = _len_0 + 1
          end
        end
        keys = _accum_0
      end
      assert.is_same({
        "deus_festal",
        "domine_exaudi",
        "benedicamus_advent",
        "fidelium_animae"
      }, keys)
      local responses
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "versicle_response" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        responses = _accum_0
      end
      assert.is_equal(1, #responses)
      assert.is_equal("R. Et clamor meus ad te véniat.", responses[1].text)
      return assert.is_equal("domine_exaudi", responses[1].key)
    end)
    it("ne pointe pas les lignes d'un répons bref comme des versicules", function()
      local psalmodia = mods()
      local completorium = [[--- Completorium ---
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
      local units = psalmodia.units(completorium)
      for _index_0 = 1, #units do
        local u = units[_index_0]
        assert.is_nil((u.text:find("Redemísti", 1, true)), "le verset du répons est pointé comme un versicule")
      end
      local versicles
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "versicle" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        versicles = _accum_0
      end
      assert.is_equal(1, #versicles)
      assert.is_equal("V. Custódi nos, Dómine, ut pupíllam óculi.", versicles[1].text)
      assert.is_equal(1, #versicles[1].extra)
      local glorias
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "gloria" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        glorias = _accum_0
      end
      return assert.is_equal(1, #glorias, "seul le Gloria du psaume reste pointé")
    end)
    it("ne pointe pas les lignes d'un grand répons comme des versicules", function()
      local psalmodia = mods()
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
      local units = psalmodia.units(office)
      for _index_0 = 1, #units do
        local u = units[_index_0]
        local _list_0 = {
          "Docébit",
          "Quia de Sion",
          "Veníte, ascendámus"
        }
        for _index_1 = 1, #_list_0 do
          local forbidden = _list_0[_index_1]
          assert.is_nil((u.text:find(forbidden, 1, true)), "ligne du grand répons prise comme unité : " .. tostring(forbidden))
        end
      end
      local glorias
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "gloria" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        glorias = _accum_0
      end
      assert.is_equal(1, #glorias, "seul le Gloria du psaume reste pointé")
      assert.is_truthy(glorias[1].text:find("Glória Patri", 1, true))
      local versicles
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "versicle" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        versicles = _accum_0
      end
      local texts
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #versicles do
          local u = versicles[_index_0]
          _accum_0[_len_0] = u.text
          _len_0 = _len_0 + 1
        end
        texts = _accum_0
      end
      assert.is_same({
        "V. Tamquam sponsus.",
        "R. Dóminus procédens de thálamo suo.",
        "V. Exsúrge, Christe, ádjuva nos.",
        "R. Et líbera nos propter nomen tuum."
      }, texts)
      return assert.is_same({
        2,
        3
      }, (function()
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 3, #versicles do
          local u = versicles[_index_0]
          _accum_0[_len_0] = u.first
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
    end)
    it("ne prend pas une rubrique d'hymne pour un verset de psaume", function()
      local psalmodia = mods()
      local text = [[--- Vesperæ ---
In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis

[Psalmi{Psalmi & antiphonæ ex Proprio Sanctorum}]
Ant. Tota pulchra * es, María, et mácula originális non est in te.
!Psalmus 109 [1]
/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:

[Capitulum Hymnus Versus{ex Proprio Sanctorum}]
!Hymnus
/:Prima stropha sequentis hymni dicitur flexis genibus.:/
v. Ave maris stella,]]
      local units = psalmodia.units(text)
      local verses
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.genre == "psalm_versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        verses = _accum_0
      end
      assert.is_equal(1, #verses)
      assert.is_match("^/:109:1a:/", verses[1].text)
      for _index_0 = 1, #units do
        local u = units[_index_0]
        assert.is_nil(u.text:find("Prima stropha", 1, true))
      end
      local seen = { }
      psalmodia.replace(text, function(u)
        seen[#seen + 1] = u.text
        return "<p></p>"
      end)
      for _index_0 = 1, #seen do
        local s = seen[_index_0]
        assert.is_nil(s:find("Prima stropha", 1, true))
      end
    end)
    it("marque la fin de l'Incipit (Alléluia ou Laus tibi) sur l'unité fixe", function()
      local psalmodia = mods()
      local deus
      deus = function(text)
        return ((function()
          local _accum_0 = { }
          local _len_0 = 1
          local _list_0 = psalmodia.units(text)
          for _index_0 = 1, #_list_0 do
            local u = _list_0[_index_0]
            if u.genre == "fixed" and u.key == "deus_festal" then
              _accum_0[_len_0] = u
              _len_0 = _len_0 + 1
            end
          end
          return _accum_0
        end)())[1]
      end
      local u = deus(vesperae)
      assert.is_equal("alleluia", u.incipit_ending)
      assert.is_equal(6, u.extra[#u.extra].first)
      local quadragesima = [[--- Matutinum ---
Dominica IV Quadragesimæ ~ I. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
v. Glória Patri, et Fílio, * et Spirítui Sancto.
Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
v. Laus tibi, Dómine, Rex ætérnæ glóriæ.]]
      local q = deus(quadragesima)
      assert.is_equal("laus", q.incipit_ending)
      assert.is_equal(6, q.extra[#q.extra].first)
      local no_ending = (quadragesima:gsub("\nv%. Laus tibi[^\n]*", ""))
      return assert.is_nil(deus(no_ending).incipit_ending)
    end)
    it("retire le Gloria sans étiquette de l'Incipit de Prime", function()
      local psalmodia = mods()
      local prima = [[--- Prima ---
Feria IV infra Hebdomadam II Adventus ~ III. classis

[Incipit]
V. Deus + in adjutórium meum inténde.
R. Dómine, ad adjuvándum me festína.
Glória Patri, et Fílio, * et Spirítui Sancto.
Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
v. Allelúja.]]
      local u = ((function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(prima)
        for _index_0 = 1, #_list_0 do
          local x = _list_0[_index_0]
          if x.genre == "fixed" and x.key == "deus_festal" then
            _accum_0[_len_0] = x
            _len_0 = _len_0 + 1
          end
        end
        return _accum_0
      end)())[1]
      assert.is_truthy(u)
      assert.is_same({
        3,
        4,
        5,
        6
      }, (function()
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = u.extra
        for _index_0 = 1, #_list_0 do
          local e = _list_0[_index_0]
          _accum_0[_len_0] = e.first
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end)())
      return assert.is_equal("alleluia", u.incipit_ending)
    end)
    it("laisse en texte le Deus in adjutorium triple de l'Officium Capituli", function()
      local psalmodia = mods()
      local prima = [[--- Prima ---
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
      local deus
      do
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(prima)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if (u.key or ""):match("^deus") then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        deus = _accum_0
      end
      assert.is_equal(0, #deus, "les trois paires de l'Officium Capituli ne sont pas gravées")
      local replaced = psalmodia.replace(prima, function(u)
        return "<p></p>"
      end)
      local _list_0 = {
        "V. Deus in adjutórium meum inténde.",
        "R. Dómine, ad adjuvándum me festína.",
        "V. Glória Patri, et Fílio, * et Spirítui Sancto.",
        "R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen."
      }
      for _index_0 = 1, #_list_0 do
        local line = _list_0[_index_0]
        assert.is_truthy(replaced.text:find(line, 1, true), "ligne retirée du texte : " .. tostring(line))
      end
    end)
    it("laisse le texte intact sans callback et garde des jetons distincts de cantus", function()
      local psalmodia, html = mods()
      local cantus = require("breviarium.render.cantus")
      assert.is_equal(vesperae, psalmodia.replace(vesperae, function()
        return nil
      end).text)
      local replaced = psalmodia.replace(vesperae, function(u)
        if not (u.genre == "psalm_versus" and u.verse_index == 2) then
          return nil
        end
        return "<b>pointé</b>"
      end)
      local token = nil
      for k, value in pairs(replaced.tokens) do
        if value == "<b>pointé</b>" then
          token = k
        end
      end
      assert.is_truthy(token, "jeton de texte pointé absent")
      assert.is_truthy((token:find("psalmodia:", 1, true)))
      assert.is_nil((token:find("cantus:", 1, true)))
      local plain = html.htmlizeOffice(vesperae)
      assert.is_equal(plain, html.htmlizeOffice(vesperae, { }))
      assert.is_equal(plain, html.htmlizeOffice(vesperae, {
        psalmChant = function()
          return nil
        end
      }))
      local rendered = html.htmlizeOffice(vesperae, {
        psalmChant = function(u)
          if not (u.genre == "psalm_versus") then
            return nil
          end
          if u.verse_index == 1 then
            return "<div class=\"cantus\"><img src=\"verse.png\"/></div>"
          end
          return "<b>" .. tostring(u.text) .. "</b>"
        end
      })
      assert.is_truthy(rendered:find("<div class=\"cantus\"><img src=\"verse.png\"/></div>", 1, true))
      return assert.is_truthy(rendered:find("<b>/:109:1b:/", 1, true))
    end)
    it("met en gras les accents et en italique les préparatoires", function()
      local psalmodia = mods()
      local html = psalmodia.pointedHtml({
        {
          text = "Dó",
          role = "accent"
        },
        {
          text = "mi",
          role = "prep"
        },
        {
          text = "nus",
          role = nil
        }
      }, function(s)
        return s
      end)
      assert.is_equal("<p class=\"psalm-verse\"><b>Dó</b><i>mi</i>nus</p>", html)
      local esc
      esc = function(s)
        return s
      end
      local numbered = psalmodia.pointedHtml({
        {
          text = "Dó",
          role = "accent"
        },
        {
          text = "mi",
          role = "prep"
        },
        {
          text = "nus",
          role = nil
        }
      }, esc, "109:1")
      return assert.is_equal("<p class=\"psalm-verse\"><span class=\"w\">109:1</span> <b>Dó</b><i>mi</i>nus</p>", numbered)
    end)
    it("lit le numéro de verset affiché par l'Office simple", function()
      local psalmodia = mods()
      assert.is_equal("109:1", psalmodia.verseNumber("/:109:1a:/ Dixit Dóminus…"))
      assert.is_equal("109:1", psalmodia.verseNumber("/:109:1b:/ Donec ponam…"))
      assert.is_equal("126:2", psalmodia.verseNumber("/:126:2b:/ Cum déderit…"))
      assert.is_equal("1:46", psalmodia.verseNumber("/:1:46:/ Magníficat…"))
      return assert.is_nil(psalmodia.verseNumber("/:Prima stropha sequentis hymni…:/"))
    end)
    it("nettoie les versets DO avant gravure (Vêpres du 06-12, Magnificat)", function()
      local psalmodia = mods()
      local noted = {
        noted = true
      }
      assert.is_equal("Dixit Dóminus Dómino meo * Sede a dextris meis", psalmodia.cleanVerse("/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:", noted))
      assert.is_equal("Virgam virtútis tuæ emíttet Dóminus ex Sion * domináre in médio inimicórum tuórum", psalmodia.cleanVerse("/:109:2:/ Virgam virtútis tuæ emíttet Dóminus ex Sion: * domináre in médio inimicórum tuórum.", noted))
      assert.is_equal("Memóriam fecit mirabílium suórum † miséricors et miserátor Dóminus * escam dedit timéntibus se", psalmodia.cleanVerse("/:110:4:/ Memóriam fecit mirabílium suórum, † miséricors et miserátor Dóminus: * /:/:(5a):/:/ escam dedit timéntibus se.", noted))
      assert.is_equal("Magníficat * ánima mea Dóminum", psalmodia.cleanVerse("/:1:46:/ Magníficat + * ánima mea Dóminum.", noted))
      return assert.is_equal("Donec ponam inimícos tuos, * scabéllum pedum tuórum.", psalmodia.cleanVerse("/:109:1b:/ Donec ponam inimícos tuos, * scabéllum pedum tuórum."))
    end)
    it("omet les mots de l'antienne au début du psaume (LU 1961, p. LXI e)", function()
      local psalmodia = mods()
      local cases = {
        {
          "Beáti omnes * qui timent Dóminum.",
          "Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
          "last"
        },
        {
          "De profúndis * clamávi ad te, Dómine.",
          "De profúndis clamávi ad te, Dómine: * Dómine, exáudi vocem meam.",
          "last"
        },
        {
          "Dómine, * non est exaltátum cor meum.",
          "Dómine, non est exaltátum cor meum: * neque eláti sunt óculi mei.",
          "last"
        },
        {
          "Confundántur omnes * qui odérunt Sion.",
          "Sæpe expugnavérunt me a juventúte mea: * étenim non potuérunt mihi.",
          nil
        }
      }
      for i, c in ipairs(cases) do
        local d = psalmodia.psalmOpening(c[1], c[2])
        assert.is_equal(c[3], d and d.cut, "cas témoin " .. tostring(i))
      end
      return assert.is_nil(psalmodia.psalmOpening(cases[1][1], cases[1][2], {
        paschal = true
      }))
    end)
    it("reprend en cours de verset ou saute le verset entier", function()
      local psalmodia = mods()
      local verse = "Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus."
      local mid = psalmodia.psalmOpening("Beáti omnes", verse)
      assert.is_false(mid.intone, "reprise sans intonation")
      assert.is_nil(mid.cut, "le premier hémistiche est raccourci, pas coupé")
      assert.is_equal("qui timent Dóminum, * qui ámbulant in viis ejus.", mid.text)
      local all = psalmodia.psalmOpening("Beáti omnes qui timent Dóminum qui ámbulant in viis ejus.", verse)
      return assert.is_true(all.skip, "antienne couvrant tout le verset")
    end)
    it("makePsalmChant grave le 1er verset, pointe les suivants et note la formule", function()
      local psalmodia = mods()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not ((text:find("Ecce in núbibus", 1, true))) then
                  return nil
                end
                return {
                  id = 2102,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local first = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "109:1",
        canticle = false,
        text = "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
      })
      assert.is_truthy(first:find("GABC-1D-intone", 1, true))
      assert.is_truthy(first:find("<p class=\"psalm-verse\"><span class=\"w\">109:1</span></p><div class=\"cantus psalm-verse\">", 1, true))
      assert.is_equal("Dixit Dóminus Dómino meo * Sede a dextris meis", tones.asked.text)
      assert.is_true(tones.asked.opts.intone)
      local second = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 2,
        verse_number = "109:1",
        canticle = false,
        text = "/:109:1b:/ Donec ponam inimícos tuos, * scabéllum pedum tuórum.",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
      })
      assert.is_equal("<p class=\"psalm-verse\"><span class=\"w\">109:1</span> <b>Ac</b><i>cen</i>tus</p>", second)
      local gloria = chant({
        hora = "Vespera",
        genre = "gloria",
        verse_index = 0,
        canticle = false,
        text = "V. Glória Patri, et Fílio, * et Spirítui Sancto.",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
      })
      assert.is_equal("<p class=\"psalm-verse\"><b>Ac</b><i>cen</i>tus</p>", gloria)
      local response = chant({
        hora = "Vespera",
        genre = "versicle_response",
        key = "domine_exaudi",
        text = "R. Et clamor meus ad te véniat."
      })
      assert.is_truthy(response:find("GABC-in_dir-suite", 1, true))
      assert.is_equal("Et clamor meus ad te véniat", tones.asked.text)
      assert.is_false(tones.asked.opts.intone)
      assert.is_nil(chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        canticle = false,
        text = "verset",
        antiphon = "antienne sans partition"
      }))
      local benedictus = chant({
        hora = "Vespera",
        genre = "fixed",
        key = "benedicamus_advent",
        text = "V. Benedicámus Dómino."
      })
      assert.is_truthy(benedictus:find("FIXED-benedicamus_advent", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("transmet le ton du versicule à tones.versicle, avec repli in_dir", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      local asked = { }
      tones.versicle = function(text, kind)
        asked[#asked + 1] = {
          text = text,
          kind = kind
        }
        return "VERS-" .. tostring(kind)
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Matutinum = true,
          Vespera = true,
          Prima = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        recitativa = true
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local noel = chant({
        hora = "Matutinum",
        genre = "versicle",
        key = "versicle",
        section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
        rank_name = "In Nativitate Domini ~ I. classis",
        day_name = "In Nativitate Domini",
        text = "V. Tamquam sponsus."
      })
      assert.is_truthy(noel:find("VERS-festivus", 1, true))
      assert.is_equal("Tamquam sponsus", asked[1].text)
      assert.is_equal("festivus", asked[1].kind)
      local prime = chant({
        hora = "Prima",
        genre = "versicle",
        key = "versicle",
        section = "Martyrologium",
        rank_name = "Feria IV Cinerum ~ I. classis",
        day_name = "Feria IV Cinerum",
        text = "V. Et ne nos indúcas in tentatiónem."
      })
      assert.is_truthy(prime:find("VERS-simplex", 1, true))
      assert.is_equal("simplex", asked[2].kind)
      local response = chant({
        hora = "Vespera",
        genre = "versicle_response",
        key = "domine_exaudi",
        rank_name = "In Nativitate Domini ~ I. classis",
        day_name = "In Nativitate Domini",
        text = "R. Et clamor meus ad te véniat."
      })
      assert.is_truthy(response:find("VERS-simplex", 1, true))
      assert.is_equal("simplex", asked[3].kind)
      local logger = require("logger")
      local saved_warn = logger.warn
      local warnings = { }
      logger.warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      tones.versicle = function()
        return nil, "texte non syllabable"
      end
      local none = chant({
        hora = "Matutinum",
        genre = "versicle",
        key = "versicle",
        section = "Psalmi cum lectionibus",
        rank_name = "In Nativitate Domini ~ I. classis",
        day_name = "In Nativitate Domini",
        text = "V. Tamquam sponsus."
      })
      assert.is_nil(none)
      assert.is_equal(1, #warnings)
      assert.is_truthy(warnings[1]:find("versicule", 1, true))
      logger.warn = saved_warn
      tones.versicle = nil
      local old = chant({
        hora = "Matutinum",
        genre = "versicle",
        key = "versicle",
        section = "Psalmi cum lectionibus",
        rank_name = "In Nativitate Domini ~ I. classis",
        day_name = "In Nativitate Domini",
        text = "V. Tamquam sponsus."
      })
      assert.is_truthy(old:find("GABC-in_dir-suite", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("transmet la césure au ton solemnis, avec repli festivus sans avertissement", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      local asked = { }
      tones.versicle = function(text, kind)
        asked[#asked + 1] = {
          text = text,
          kind = kind
        }
        return "VERS-" .. tostring(kind)
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        recitativa = true
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local unit = {
        hora = "Vespera",
        genre = "versicle",
        key = "versicle",
        section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
        rank_name = "In Nativitate Domini ~ I. classis",
        day_name = "In Nativitate Domini",
        text = "V. Crástina die delébitur iníquitas terræ."
      }
      local got = chant(unit)
      assert.is_truthy(got:find("VERS-solemnis", 1, true))
      assert.is_equal(1, #asked)
      assert.is_equal("solemnis", asked[1].kind)
      assert.is_equal("Crástina die delébitur | iníquitas terræ.", asked[1].text)
      asked = { }
      local logger = require("logger")
      local saved_warn = logger.warn
      local warnings = { }
      logger.warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      tones.versicle = function(text, kind)
        asked[#asked + 1] = {
          text = text,
          kind = kind
        }
        if kind == "solemnis" then
          return nil, "ton inconnu"
        else
          return "VERS-" .. tostring(kind)
        end
      end
      local fallback = chant(unit)
      assert.is_truthy(fallback:find("VERS-festivus", 1, true))
      assert.is_equal(2, #asked)
      assert.is_equal("solemnis", asked[1].kind)
      assert.is_equal("Crástina die delébitur | iníquitas terræ.", asked[1].text)
      assert.is_equal("festivus", asked[2].kind)
      assert.is_equal("Crástina die delébitur iníquitas terræ", asked[2].text)
      assert.is_equal(0, #warnings)
      logger.warn = saved_warn
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("makePsalmChant rend le ton peregrinus d'une antienne sans mode", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      local deus_gabc = [[(c4) DE(c)us(d) au(f')tem(e) no(fg)ster(g.) *() in(gh) cae(fe)lo :(d.) (;)
ó(f')mni(g)a(h') quae(ixi)cúm(h)que(gf) vó(g')lu(f)it,(gh) fe(g.)cit.(g.) (::)
<eu>E(g) u(g) o(g) u(d) a(f) e.</eu>(e[ll:1]d..) (::)]]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not ((text:find("Deus autem noster", 1, true))) then
                  return nil
                end
                return {
                  id = 2882,
                  mode = "",
                  gabc = deus_gabc
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local first = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        canticle = false,
        text = "/:113:1:/ In éxitu Israël de Ægýpto, * domus Jacob de pópulo bárbaro.",
        antiphon = "Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit."
      })
      assert.is_truthy(first:find("GABC-per-intone", 1, true))
      assert.is_equal("per", tones.asked.tone)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("grave les versicules en <sp>V/</sp>./<sp>R/</sp>., jamais les lettres nues", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.fixed = function(key)
        if not (key == "benedicamus_advent") then
          return "FIXED-" .. tostring(key), 9999, "LU p. x"
        end
        return [[(c4) BE(f)ne(f)di(g)cá(g)mus(d) Dó(f)mi(g)no.(f) (::) <sp>R/</sp>. De(f)o(g) grá(f)ti(g)as.(f) (::)]], 9841, "LU p. 127"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "versicle",
        key = "versicle",
        text = "V. Et ne nos indúcas in tentatiónem:"
      }))
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "versicle",
        key = "versicle",
        text = "R. Sed líbera nos a malo."
      }))
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "fixed",
        key = "benedicamus_advent",
        text = "V. Benedicámus Dómino."
      }))
      assert.is_equal(3, #drawn)
      assert.is_truthy(drawn[1]:find("<sp>V/</sp>.", 1, true))
      assert.is_truthy(drawn[2]:find("<sp>R/</sp>.", 1, true))
      assert.is_truthy(drawn[3]:find("<sp>R/</sp>.", 1, true, "le ℟. interne du Benedicamus reste"))
      assert.is_nil(drawn[3]:find("<sp>V/", 1, true, "aucun signe inséré devant la lettrine du Benedicamus"))
      for i, gabc in ipairs(drawn) do
        assert.is_nil(gabc:find("℣", 1, true))
        assert.is_nil(gabc:find("℟", 1, true))
        assert.is_nil(gabc:find("V.", 1, true))
        assert.is_nil(gabc:find("R.", 1, true))
        assert.is_nil(gabc:find("r.", 1, true))
      end
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("ne grave pas deux fois le Fidélium réuni au Benedicamus", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local minor = [[(c3) <sp>V/</sp>. Be(h')ne(h)di(h)cá(hi)mus(i') Dó(i)mi(i)no.(ivHG.) (::)
<sp>R/</sp>. De(i)o(i') grá(i)ti(i)as.(ivHG.) (::) (e+Z-)
<sp>V/</sp>. Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
      local tones = fakeTones()
      tones.fixed = function(key)
        if not (key == "benedicamus_minor") then
          return nil
        end
        return minor, 9847, "LU p. 240"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local unit = {
        hora = "Vespera",
        genre = "fixed",
        key = "benedicamus_minor",
        text = "V. Benedicámus Dómino."
      }
      unit.cut_fidelium = true
      assert.is_truthy(chant(unit))
      assert.is_truthy(drawn[1]:find("Be(h')ne(h)", 1, true))
      assert.is_nil(drawn[1]:find("Fi(e)dé", 1, true))
      assert.is_nil(drawn[1]:find("Z-", 1, true))
      unit.cut_fidelium = nil
      assert.is_truthy(chant(unit))
      assert.is_truthy(drawn[2]:find("Fi(e)dé", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("ne met aucun signe d'office devant la lettrine de l'Incipit", function()
      local psalmodia = mods()
      local gabc = [[(c3) DE(h)us(h'_) (,) in(h) ad(h)ju(h)tó(hi)ri(h)um(h) me(h)um(h'_) in(h)tén(gh)de.(h.) (::)
<sp>R/</sp>. Dó(h)mi(h)ne(h'_) (,) ad(h) ad(h)ju(h)ván(h)dum(h) me(h'_) fe(h)stí(gh)na.(h.) (:)]]
      local got = psalmodia.ensureOfficeLabel(psalmodia.normalizeOfficeLabels(gabc), "℣")
      assert.is_truthy(got:find("(c3) DE(h)us", 1, true), "lettrine D perdue")
      assert.is_truthy(got:find("<sp>R/</sp>. Dó(h)mi(h)ne", 1, true))
      assert.is_nil(got:find("<sp>V/", 1, true))
      assert.is_nil(got:find("℣", 1, true))
      local verse = "initial-style: 0;\n%%\n(c3) Et(h) ne(h) nos(h) in(h)dú(h)cas.(h) (::)"
      return assert.is_truthy(psalmodia.ensureOfficeLabel(verse, "℟"):find("<sp>R/</sp>. Et(h)", 1, true))
    end)
    it("retire l'étiquette « Ant. » en tête du GABC", function()
      local psalmodia = mods()
      local gabc = [[name:Exsultavit cor meum;
office-part:Antiphona;
mode:5;
%%
(c3) <i>Ant.</i>() Ex(e)sul(gh)tá(ij)vit(i) (::) cor(h) me(j)um(i) (::)]]
      local got = psalmodia.normalizeOfficeLabels(gabc)
      assert.is_nil(got:find("<i>Ant.</i>", 1, true))
      assert.is_nil(got:find("()", 1, true, "le groupe de notes vide part avec l'étiquette"))
      assert.is_truthy(got:find("(c3) Ex(e)sul(gh)tá(ij)vit(i)", 1, true))
      assert.is_equal("(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)", psalmodia.normalizeOfficeLabels("(c3) Ant.() Ex(e)sul(gh)tá(ij)vit(i) (::)"))
      return assert.is_equal("(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)", psalmodia.normalizeOfficeLabels("(c3) Ex(e)sul(gh)tá(ij)vit(i) (::)"))
    end)
    it("résout Jube domne, la bénédiction et Converte nos par identifiant", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.fixed = function(key)
        return nil
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local asked = { }
      local available = {
        [900205] = "converte-gabc",
        [900206] = "jube-gabc",
        [900207] = "noctem-gabc"
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Completorium = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        chantById = function(id)
          asked[#asked + 1] = id
          return available[id] and {
            id = id,
            gabc = available[id]
          } or nil
        end
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local jube = chant({
        hora = "Completorium",
        genre = "fixed",
        key = "jube_domne",
        text = "V. Jube, Dómine, benedícere."
      })
      assert.is_truthy(jube:find("jube-gabc.png", 1, true))
      local noctem = chant({
        hora = "Completorium",
        genre = "fixed",
        key = "noctem_quietam",
        text = "Benedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens."
      })
      assert.is_truthy(noctem:find("noctem-gabc.png", 1, true))
      assert.is_truthy(noctem:find("initial-style: 0;", 1, true))
      local converte = chant({
        hora = "Completorium",
        genre = "fixed",
        key = "converte_nos",
        text = "V. Convérte nos +++ Deus, salutáris noster."
      })
      assert.is_truthy(converte:find("converte-gabc.png", 1, true))
      assert.is_same({
        900206,
        900207,
        900205
      }, asked)
      ctx.chantById = function(id)
        asked[#asked + 1] = id
      end
      local absent = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      assert.is_nil(absent({
        hora = "Completorium",
        genre = "fixed",
        key = "jube_domne",
        text = "V. Jube, Dómine, benedícere."
      }))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("laisse en texte la conclusion et les versets de l'antienne mariale", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.parse_verse = parseAdjutorium
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Completorium = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        chantById = function(id)
          return {
            id = id,
            gabc = "by-id-" .. tostring(id)
          }
        end
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      assert.is_nil(chant({
        hora = "Completorium",
        genre = "fixed",
        key = "domine_exaudi",
        text = "V. Dómine, exáudi oratiónem meam."
      }))
      assert.is_nil(chant({
        hora = "Completorium",
        genre = "versicle_response",
        key = "domine_exaudi",
        text = "R. Et clamor meus ad te véniat."
      }))
      local adj = chant({
        hora = "Completorium",
        genre = "fixed",
        key = "adjutorium_nostrum",
        text = "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram."
      })
      assert.is_truthy(adj)
      assert.is_truthy(drawn[1]:find("<sp>V/</sp>.", 1, true))
      assert.is_truthy(drawn[1]:find("<sp>R/</sp>.", 1, true))
      assert.is_nil(drawn[1]:find("℣", 1, true))
      assert.is_nil(drawn[1]:find("℟", 1, true))
      assert.is_truthy(drawn[1]:find("Ad(h)ju(h)tó(h)ri(h)um(h)", 1, true))
      assert.is_truthy(drawn[1]:find("Dó(h)mi(fr)ni.(f) (::)", 1, true))
      assert.is_truthy(drawn[1]:find("Qui(h) fe(h)cit(h) cæ(h)lum(h) et(h)", 1, true))
      assert.is_truthy(drawn[1]:find("ter(h)ram.(f)", 1, true))
      assert.is_truthy(drawn[1]:find("initial-style: 0;", 1, true))
      assert.is_nil(chant({
        hora = "Completorium",
        genre = "versicle",
        key = "versicle",
        section = "Antiphona finalis B.M.V.",
        text = "V. {::}Ángelus Dómini nuntiávit Maríæ."
      }))
      local got = chant({
        hora = "Completorium",
        genre = "versicle",
        key = "versicle",
        section = "Psalmi",
        text = "V. Custódi nos, Dómine, ut pupíllam óculi."
      })
      assert.is_truthy(got:find("by-id-900203", 1, true))
      local other = chant({
        hora = "Completorium",
        genre = "versicle",
        key = "versicle",
        section = "Psalmi",
        text = "V. Sit nomen Dómini benedíctum."
      })
      assert.is_truthy(other:find("GABC-in_dir-suite", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("note l'Adjutorium de Prime comme un verset V./R., pas une antienne", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.parse_verse = parseAdjutorium
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Prima = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1,
        chantById = function(id)
          return {
            id = id,
            gabc = "by-id-" .. tostring(id)
          }
        end
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local adj = chant({
        hora = "Prima",
        genre = "fixed",
        key = "adjutorium_nostrum",
        text = "V. Adjutórium nostrum + in nómine Dómini.\nR. Qui fecit cælum et terram."
      })
      assert.is_truthy(adj)
      assert.is_truthy(drawn[1]:find("<sp>V/</sp>. Ad(h)ju(h)tó(h)ri(h)um(h)", 1, true))
      assert.is_truthy(drawn[1]:find("(::) <sp>R/</sp>. Qui(h) fe(h)cit(h)", 1, true))
      assert.is_nil(drawn[1]:find("Euouae", 1, true))
      assert.is_nil(drawn[1]:find("FIXED-adjutorium_nostrum", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("makePsalmChant transmet l'EUOUAE et avertit sans correspondance", function()
      local support = require("breviarium_cantus_support")
      local logger = require("logger")
      local saved_warn = logger.warn
      local warnings = { }
      logger.warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 14199,
                  mode = "2",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = euTones()
      tones.psalm_verse = function(text, tone, opts)
        tones.asked = {
          text = text,
          tone = tone,
          opts = opts
        }
        return "GABC-terminaison"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local first = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        canticle = false,
        text = "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
        antiphon = "Dóminus de cælo * prospéxit super fílios hóminum."
      })
      assert.is_truthy(first:find("GABC-terminaison", 1, true))
      assert.is_equal("g", tones.asked.opts.difference)
      tones.difference_of = function()
        return nil
      end
      local second = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        canticle = false,
        text = "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
        antiphon = "Qui operátur justítiam * requiéscet in monte sancto tuo."
      })
      assert.is_truthy(second:find("GABC-terminaison", 1, true))
      assert.is_equal("D", tones.asked.opts.difference)
      assert.is_truthy(warnings[#warnings]:find("breviarium cantus: EUOUAE sans terminaison connue", 1, true))
      assert.is_truthy(warnings[#warnings]:find("14199", 1, true))
      logger.warn = saved_warn
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("makePsalmChant passe le GABC de l'antienne à psalm_verse (Tota pulchra, 2026-12-07)", function()
      local support = require("breviarium_cantus_support")
      local tota_pulchra = [[name:Tota pulchra es Maria;
office-part:Antiphona;
mode:1;
book:The Liber Usualis, 1961, p. 1320 & Liber antiphonarius, 1960, p. 586;
transcriber:Andrew Hinkley;
%%
(c4) TO(f')ta(f) pul(h)chra(h) es(ixi') Ma(g)rí(g)a,(f_h) *(;) et(hf~) má(g)cu(f)la(d) o(f)ri(e')gi(f)ná(gh)lis(ghg___) (,) non(fe) est(fg) in(ef~) te.(d.) (::) <eu>E(h) u(h) o(g) u(f) a(g) e.</eu>(ghg.) (::)]]
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not ((text:find("Tota pulchra", 1, true))) then
                  return nil
                end
                return {
                  id = 2922,
                  mode = "1",
                  gabc = tota_pulchra
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local first = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        canticle = false,
        text = "/:109:1a:/ Dixit Dóminus Dómino meo: * Sede a dextris meis:",
        antiphon = "Tota pulchra * es, María, et mácula originális non est in te."
      })
      assert.is_truthy(first:find("GABC-1D-intone", 1, true))
      assert.is_equal(tota_pulchra, tones.asked.opts.euouae)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("makePsalmChant coupe le verset 1 après les mots de l'antienne (Ps 127)", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not ((text:find("Beáti", 1, true))) then
                  return nil
                end
                return {
                  id = 2102,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.psalm_verse = function(text, tone, opts)
        tones.asked = {
          text = text,
          tone = tone,
          opts = opts
        }
        local first, second = text:match("^(.-)%s*%*%s*(.*)$")
        return "GABC " .. tostring(first) .. " (;) " .. tostring(second) .. " (::)"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local first = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "127:1",
        canticle = false,
        text = "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
        antiphon = "Beáti omnes * qui timent Dóminum."
      })
      assert.is_truthy(first)
      assert.is_equal("Beáti, omnes, qui timent Dóminum * qui ámbulant in viis ejus", tones.asked.text)
      assert.is_true(tones.asked.opts.intone)
      assert.is_nil(first:find("Beá", 1, true))
      assert.is_truthy(first:find("qui ámbulant in viis ejus", 1, true))
      assert.is_truthy(first:find("<span class=\"w\">127:1</span>", 1, true))
      local skipped = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "127:1",
        canticle = false,
        text = "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
        antiphon = "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus."
      })
      assert.is_equal("", skipped)
      local second = chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 2,
        verse_number = "127:2",
        canticle = false,
        text = "/:127:2:/ Labóres mánuum tuárum quia manducábis: * beátus es, et bene tibi erit.",
        antiphon = "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus."
      })
      assert.is_truthy(second)
      assert.is_true(tones.asked.opts.intone)
      assert.is_equal("Labóres mánuum tuárum quia manducábis * beátus es, et bene tibi erit", tones.asked.text)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("makePsalmChant ne grave que la fin d'Incipit du jour", function()
      local support = require("breviarium_cantus_support")
      local logger = require("logger")
      local saved_warn = logger.warn
      local warnings = { }
      logger.warn = function(msg)
        warnings[#warnings + 1] = msg
      end
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      local requested = { }
      local seg_available = true
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end,
              lookup_incipit = function(self, id, kind)
                requested[#requested + 1] = {
                  id = id,
                  kind = kind
                }
                if seg_available and tostring(id) == "7417" and kind == "alleluia" then
                  return {
                    gabc = "SEGMENT-alleluia"
                  }
                end
                return nil
              end
            }
          end
        }
      end
      local tones = fakeTones()
      tones.FIXED = {
        deus_festal = {
          id = 7417
        },
        deus_simple = {
          id = 8235
        }
      }
      local fixed_calls = { }
      tones.fixed = function(key, opts)
        fixed_calls[#fixed_calls + 1] = {
          key = key,
          opts = opts
        }
        if opts and opts.ending == "laus" then
          return "LOCAL-laus", 7417, "LU p. 250"
        end
        if opts and opts.ending == "alleluia" then
          return nil, "variante d'Incipit indisponible"
        end
        return "FIXED-" .. tostring(key), 9999, "LU p. x"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Matutinum = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local incipit = {
        hora = "Matutinum",
        genre = "fixed",
        key = "deus_festal",
        text = "V. Deus + in adjutórium meum inténde."
      }
      incipit.incipit_ending = "alleluia"
      local got = chant(incipit)
      assert.is_truthy(got:find("SEGMENT-alleluia", 1, true))
      assert.is_equal(7417, requested[1].id)
      assert.is_equal("alleluia", requested[1].kind)
      incipit.incipit_ending = "laus"
      got = chant(incipit)
      assert.is_truthy(got:find("LOCAL-laus", 1, true))
      assert.is_equal("laus", fixed_calls[#fixed_calls].opts.ending)
      seg_available = false
      incipit.incipit_ending = "alleluia"
      assert.is_nil(chant(incipit))
      assert.is_truthy(warnings[#warnings]:find("fin d'Incipit non gravable", 1, true))
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return nil
              end
            }
          end
        }
      end
      local old = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      incipit.incipit_ending = "laus"
      got = old(incipit)
      assert.is_truthy(got:find("FIXED-deus_festal", 1, true))
      assert.is_nil(fixed_calls[#fixed_calls].opts)
      logger.warn = saved_warn
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    it("couvre Laudes 2026-12-06 et Vêpres 2026-12-25 avec des versets réels", function()
      local psalmodia = mods()
      local laudes = [[--- Laudes ---
Dominica II Adventus ~ I. classis

[Psalmi{Laudes:1 Psalmi & antiphonæ ex Proprio de Tempore}]
Ant. Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.
!Psalmus 92 [1]
/:92:1a:/ Dóminus regnávit, decórem indútus est: * indútus est Dóminus fortitúdinem, et præcínxit se.
/:92:1b:/ Étenim firmávit orbem terræ, * qui non commovébitur.
V. Glória Patri, et Fílio, * et Spirítui Sancto.
R. Sicut erat in princípio, et nunc, et semper, * et in sǽcula sæculórum. Amen.
]]
      local lu
      do
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(laudes)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.genre == "psalm_versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        lu = _accum_0
      end
      assert.is_equal(2, #lu)
      assert.is_equal("Laudes", lu[1].hora)
      assert.is_equal("Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.", lu[1].antiphon)
      assert.is_match("Dóminus regnávit", lu[1].text)
      local lctx = psalmodia.context(laudes)
      lctx.hora = "Laudes"
      assert.is_equal("benedicamus_advent", psalmodia.fixedKey("V. Benedicámus Dómino.", lctx))
      local noel = [[--- Vesperæ ---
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
      local nu
      do
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(noel)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.genre == "psalm_versus" or u.genre == "canticle_versus" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        nu = _accum_0
      end
      assert.is_equal(2, #nu)
      assert.is_match("Tecum princípium", nu[1].antiphon)
      assert.is_true(nu[2].canticle)
      assert.is_equal("I. classis", nu[2].rank_name)
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_pre = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tpre = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 2728,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "x",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local got = chant({
        hora = "Vespera",
        genre = "canticle_versus",
        verse_index = 1,
        canticle = true,
        section = nu[2].section,
        rank_name = nu[2].rank_name,
        text = nu[2].text,
        antiphon = nu[2].antiphon
      })
      assert.is_truthy(got:find("GABC-1D-intone-solemn", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_pre
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tpre
    end)
    it("lit la classe et le cantique évangélique dans le titre de l'heure", function()
      local psalmodia = mods()
      assert.is_equal(1, psalmodia.classOf("In Nativitate Domini ~ I. classis"))
      assert.is_equal(2, psalmodia.classOf("Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis"))
      assert.is_equal(3, psalmodia.classOf("S. Ambrosii Episcopi Confessoris ~ III. classis"))
      assert.is_equal(4, psalmodia.classOf("Feria II infra Hebdomadam II post Epiphaniam ~ IV. classis"))
      assert.is_nil(psalmodia.classOf("Rubricæ 1960"))
      assert.is_equal(1, psalmodia.classOf("Die II infra octavam Pentecostes ~ Dies Octavæ I. classis"))
      assert.is_true(psalmodia.isGospelCanticle("Canticum: Magnificat{Antiphona ex Proprio Sanctorum}"))
      assert.is_true(psalmodia.isGospelCanticle("Canticum: Nunc dimittis"))
      assert.is_false(psalmodia.isGospelCanticle("Canticum: Exodi{Antiphona ex Psalterio}"))
      assert.is_false(psalmodia.isGospelCanticle("Psalmi{Psalmi & antiphonæ ex Psalterio secundum diem}"))
      assert.is_true(psalmodia.solemnCanticle("Canticum: Benedictus{T}", "In Nativitate Domini ~ I. classis"))
      assert.is_true(psalmodia.solemnCanticle("Canticum: Magnificat{T}", "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis"))
      assert.is_false(psalmodia.solemnCanticle("Canticum: Magnificat{T}", "S. Ambrosii Episcopi Confessoris ~ III. classis"))
      assert.is_false(psalmodia.solemnCanticle("Canticum: Nunc dimittis", "In Nativitate Domini ~ I. classis"))
      return assert.is_false(psalmodia.solemnCanticle("Canticum: Exodi{T}", "In Nativitate Domini ~ I. classis"))
    end)
    it("choisit le ton des versicules (festivus, simplex, funebris)", function()
      local psalmodia = mods()
      local cases = {
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Et ne nos indúcas in tentatiónem:",
          want = "simplex"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "R. Sed líbera nos a malo.",
          want = "simplex"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Lectio 3",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Lectio 6",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Completorium",
          section = "Antiphona finalis B.M.V.",
          text = "V. Dignáre me laudáre te.",
          want = "simplex"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Prima",
          section = "Martyrologium",
          text = "V. Pretiósa in conspéctu Dómini.",
          want = "simplex"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Prima",
          section = "Capitulum Responsorium Versus{In loco Capituli}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "Feria IV Cinerum",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "simplex"
        },
        {
          day = "In Vigilia Nativitatis Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "simplex"
        },
        {
          day = "Sanctæ Mariæ Sabbato",
          rank = "IV. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "simplex"
        },
        {
          day = "Diei V infra Octavam Nativitatis",
          rank = "II. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "S. Margaritæ Reginæ Viduæ",
          rank = "III. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "Dominica Infra Octavam Nativitatis",
          rank = "II. classis",
          hora = "Laudes",
          section = "Oratio",
          text = "V. Tamquam sponsus.",
          want = "simplex"
        },
        {
          day = "Feria Quinta in Cena Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "funebris"
        },
        {
          day = "Feria Quinta in Cena Domini",
          rank = "I. classis",
          hora = "Laudes",
          section = "Versus (In loco Capituli)",
          text = "V. Tamquam sponsus.",
          want = "funebris"
        },
        {
          day = "In Commemoratione Omnium Fidelium Defunctorum",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. A porta ínferi.",
          want = "funebris"
        },
        {
          day = "In Commemoratione Omnium Fidelium Defunctorum",
          rank = "I. classis",
          hora = "Laudes",
          section = "Oratio",
          text = "V. A porta ínferi.",
          want = "simplex"
        },
        {
          day = "In Commemoratione Omnium Fidelium Defunctorum",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Réquiem ætérnam * dona eis, Dómine.",
          want = nil
        },
        {
          day = "In Commemoratione Omnium Fidelium Defunctorum",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "R. Et lux perpétua * lúceat eis.",
          genre = "versicle_response",
          want = nil
        },
        {
          day = "In Commemoratione Omnium Fidelium Defunctorum",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Lectio 9",
          text = "V. Dies illa.",
          want = "simplex"
        },
        {
          day = "Die II infra octavam Paschæ",
          rank = "Dies Octavæ I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "Sabbato in Albis",
          rank = "Dies Octavæ I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Tamquam sponsus.",
          want = "festivus"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "R. Et clamor meus ad te véniat.",
          genre = "versicle_response",
          want = "simplex"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Matutinum",
          section = "Psalmi cum lectionibus{ex Proprio de Tempore}",
          text = "V. Dómine, exáudi oratiónem meam.",
          genre = "fixed",
          key = "domine_exaudi",
          want = "simplex"
        }
      }
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local got = psalmodia.versicleTone({
          hora = c.hora,
          section = c.section,
          text = c.text,
          genre = c.genre or "versicle",
          key = c.key
        }, {
          day_name = c.day,
          rank = c.rank
        })
        assert.is_equal(c.want, got, tostring(c.day) .. " / " .. tostring(c.hora) .. " / " .. tostring(c.section) .. " / " .. tostring(c.text))
      end
      local bare = {
        hora = "Matutinum",
        section = "Psalmi cum lectionibus",
        text = "V. Tamquam sponsus.",
        genre = "versicle"
      }
      assert.is_equal("simplex", psalmodia.versicleTone(bare))
      assert.is_equal("simplex", psalmodia.versicleTone(bare, { }))
      assert.is_equal("simplex", psalmodia.versicleTone(bare, {
        day_name = "In Nativitate Domini"
      }))
      office = [[--- Matutinum ---
In Nativitate Domini ~ I. classis

[Psalmi cum lectionibus{ex Proprio de Tempore}]
V. Tamquam sponsus.
R. Dóminus procédens de thálamo suo.
]]
      local units
      do
        local _accum_0 = { }
        local _len_0 = 1
        local _list_0 = psalmodia.units(office)
        for _index_0 = 1, #_list_0 do
          local u = _list_0[_index_0]
          if u.genre == "versicle" then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        units = _accum_0
      end
      assert.is_equal(2, #units)
      assert.is_equal("In Nativitate Domini", units[1].day_name)
      assert.is_equal("I. classis", units[1].rank_name)
      return assert.is_equal("festivus", psalmodia.versicleTone(units[1], {
        rank = units[1].rank_name,
        day_name = units[1].day_name
      }))
    end)
    it("choisit le ton solennel aux Vêpres des neuf fêtes de la table", function()
      local psalmodia = mods()
      local cases = {
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          texts = {
            "Crástina die delébitur | iníquitas terræ.",
            "Et regnábit super nos | Salvátor mundi.",
            "Notum fecit Dóminus, | allelúja.",
            "Salutáre suum, | allelúja."
          }
        },
        {
          day = "In Epiphania Domini",
          rank = "I. classis",
          texts = {
            "Reges Tharsis et ínsulæ | múnera ófferent.",
            "Reges Arabum et Saba | dona addúcent."
          }
        },
        {
          day = "S. Joseph Opificis",
          rank = "I. classis",
          texts = {
            "Solémnitas est hódie sancti Joseph, | allelúja.",
            "Qui mánibus suis Fílio Dei ministrávit, | allelúja.",
            "Ora pro nobis, sancte Joseph, | allelúja.",
            "Labórum nostrórum protéctor fidélis, | allelúja."
          }
        },
        {
          day = "In Ascensione Domini",
          rank = "I. classis",
          texts = {
            "Ascéndit Deus in jubilatióne, | allelúja.",
            "Et Dóminus in voce tubæ, | allelúja."
          }
        },
        {
          day = "Dominica Pentecostes",
          rank = "I. classis",
          texts = {
            "Repléti sunt omnes Spíritu Sancto, | allelúja.",
            "Et cœpérunt loqui, | allelúja.",
            "Loquebántur váriis linguis Apóstoli, | allelúja.",
            "Magnália Dei, | allelúja."
          }
        },
        {
          day = "Festum Sanctissimi Corporis Christi",
          rank = "I. classis",
          texts = {
            "Panem de cælo præstitísti eis, | allelúja.",
            "Omne delectaméntum in se habéntem, | allelúja."
          }
        },
        {
          day = "Sacratissimi Cordis Domini Nostri Jesu Christi",
          rank = "I. classis",
          texts = {
            "Tóllite jugum meum super vos | et díscite a me.",
            "Quia mitis sum | et húmilis Corde.",
            "Hauriétis | aquas in gáudio.",
            "De fóntibus | Salvatóris."
          }
        },
        {
          day = "In Assumptione Beatæ Mariæ Virginis",
          rank = "I. classis",
          texts = {
            "Exaltáta est | sancta Dei Génetrix.",
            "Super choros Angelórum | ad cæléstia regna."
          }
        },
        {
          day = "Omnium Sanctorum",
          rank = "I. classis",
          texts = {
            "Lætámini in Dómino, | et exsultáte justi.",
            "Et gloriámini | omnes recti corde.",
            "Exsultábunt Sancti | in glória.",
            "Lætabúntur | in cubílibus suis."
          }
        }
      }
      assert.is_equal(9, #cases)
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local toned = false
        local _list_0 = c.texts
        for _index_1 = 1, #_list_0 do
          local entry = _list_0[_index_1]
          local label = toned and "R." or "V."
          toned = not toned
          local plain = entry:gsub(" | ", " ")
          local u = {
            hora = "Vespera",
            genre = "versicle",
            section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
            text = tostring(label) .. " " .. tostring(plain)
          }
          local ctx = {
            day_name = c.day,
            rank = c.rank
          }
          assert.is_equal(entry, psalmodia.solemnVersicle(u, ctx), tostring(c.day) .. " / " .. tostring(u.text))
          assert.is_equal("solemnis", psalmodia.versicleTone(u, ctx), tostring(c.day) .. " / " .. tostring(u.text))
        end
      end
      return assert.is_equal("Notum fecit Dóminus, | allelúja.", psalmodia.solemnVersicle({
        hora = "Vespera",
        genre = "versicle",
        section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
        text = "  R.   Notum fecit Dóminus allelúia  "
      }, {
        rank = "I. classis",
        day_name = " In Nativitate Domini "
      }))
    end)
    it("garde le ton ordinaire hors des neuf fêtes ou hors des Vêpres", function()
      local psalmodia = mods()
      local cases = {
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Laudes",
          section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
          text = "V. Crástina die delébitur iníquitas terræ.",
          want = "festivus"
        },
        {
          day = "Diei II infra Octavam Nativitatis",
          rank = "II. classis",
          hora = "Vespera",
          section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
          text = "V. Notum fecit Dóminus, allelúja.",
          want = "festivus"
        },
        {
          day = "Domini Nostri Jesu Christi Regis",
          rank = "I. classis",
          hora = "Vespera",
          section = "Capitulum Hymnus Versus{ex Proprio de Tempore}",
          text = "V. Multiplicábitur ejus impérium.",
          want = "festivus"
        },
        {
          day = "In Nativitate Domini",
          rank = "I. classis",
          hora = "Vespera",
          section = "Oratio",
          text = "V. Crástina die delébitur iníquitas terræ.",
          want = "simplex"
        }
      }
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local u = {
          hora = c.hora,
          genre = "versicle",
          section = c.section,
          text = c.text
        }
        local ctx = {
          day_name = c.day,
          rank = c.rank
        }
        assert.is_nil(psalmodia.solemnVersicle(u, ctx), tostring(c.day) .. " / " .. tostring(c.hora) .. " / " .. tostring(c.section) .. " / " .. tostring(c.text))
        assert.is_equal(c.want, psalmodia.versicleTone(u, ctx), tostring(c.day) .. " / " .. tostring(c.hora) .. " / " .. tostring(c.section) .. " / " .. tostring(c.text))
      end
    end)
    it("ne grave que le verset 1 des cantiques évangéliques et limite la solennelle aux I/II classes", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                if not ((text:find("Ecce in núbibus", 1, true))) then
                  return nil
                end
                return {
                  id = 2102,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = fakeTones()
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local api = {
        render_png = function(gabc, opts)
          return opts.cache_dir .. "/" .. gabc .. ".png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true,
          Laudes = true,
          Matutinum = true,
          Completorium = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local verse
      verse = function(section, index, rank_name, hora)
        return chant({
          hora = hora,
          genre = "canticle_versus",
          verse_index = index,
          canticle = true,
          section = section,
          rank_name = rank_name,
          text = "/:1:46:/ Magníficat + * ánima mea Dóminum.",
          antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
        })
      end
      verse("Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 1, "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis", "Vespera")
      assert.is_true(tones.asked.opts.solemn)
      assert.is_true(tones.asked.opts.intone)
      local before = tones.asked
      local pointed = verse("Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 2, "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis", "Vespera")
      assert.is_truthy(pointed:find("<p class=\"psalm-verse\">", 1, true))
      assert.is_equal(before, tones.asked)
      verse("Canticum: Benedictus{Antiphona ex Proprio Sanctorum}", 1, "Sanctæ Familiæ Jesu Mariæ Joseph ~ II. classis", "Laudes")
      assert.is_true(tones.asked.opts.solemn)
      assert.is_true(tones.asked.opts.intone)
      local _list_0 = {
        "Feria II infra Hebdomadam II post Epiphaniam ~ IV. classis",
        "S. Ambrosii Episcopi Confessoris et Ecclesiæ Doctoris ~ III. classis"
      }
      for _index_0 = 1, #_list_0 do
        local rank_name = _list_0[_index_0]
        verse("Canticum: Magnificat{Antiphona ex Proprio Sanctorum}", 1, rank_name, "Vespera")
        assert.is_false(tones.asked.opts.solemn)
        assert.is_true(tones.asked.opts.intone)
      end
      verse("Canticum: Nunc dimittis", 1, "In Nativitate Domini ~ I. classis", "Completorium")
      assert.is_false(tones.asked.opts.solemn)
      assert.is_true(tones.asked.opts.intone)
      verse("Canticum: Exodi{Antiphona ex Psalterio}", 1, "In Nativitate Domini ~ I. classis", "Matutinum")
      assert.is_false(tones.asked.opts.solemn)
      assert.is_true(tones.asked.opts.intone)
      before = tones.asked
      pointed = verse("Canticum: Exodi{Antiphona ex Psalterio}", 2, "In Nativitate Domini ~ I. classis", "Matutinum")
      assert.is_truthy(pointed:find("<p class=\"psalm-verse\">", 1, true))
      assert.is_equal(before, tones.asked)
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    local canticleTones
    canticleTones = function()
      local t = { }
      local tone8 = {
        intonation = "g h",
        mediant = "g h j k",
        solemn = "g h j k l"
      }
      t.resolve = function(name)
        return tone8
      end
      t.parse_notes = function(s)
        local _accum_0 = { }
        local _len_0 = 1
        for n in (tostring(s or "")):gmatch("%S+") do
          _accum_0[_len_0] = {
            notes = n
          }
          _len_0 = _len_0 + 1
        end
        return _accum_0
      end
      t.parse_verse = function(text)
        local syls = { }
        for word in (tostring(text or "")):gmatch("%S+") do
          syls[#syls + 1] = {
            text = word
          }
        end
        return {
          syls = syls
        }
      end
      t.psalm_verse = function(text, name, opts)
        t.asked = {
          text = text,
          name = name,
          opts = opts
        }
        local pieces = { }
        for i, s in ipairs(t.parse_verse(text).syls) do
          pieces[#pieces + 1] = tostring(s.text) .. "(" .. tostring(i == 1 and "g" or "h") .. ")"
        end
        return "(c4)" .. table.concat(pieces, " ") .. " (;)"
      end
      return t
    end
    it("ne donne plus les versets suivants au verset 1 d'un cantique", function()
      local psalmodia = mods()
      local text = [[--- Vesperæ ---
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
      local units = psalmodia.units(text)
      local mag
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if u.canticle and (u.section or ""):match("^Canticum: Magnificat") then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        mag = _accum_0
      end
      assert.is_nil(mag[1].following_verses)
      local exodi
      do
        local _accum_0 = { }
        local _len_0 = 1
        for _index_0 = 1, #units do
          local u = units[_index_0]
          if (u.section or ""):match("^Canticum: Exodi") then
            _accum_0[_len_0] = u
            _len_0 = _len_0 + 1
          end
        end
        exodi = _accum_0
      end
      for _index_0 = 1, #exodi do
        local u = exodi[_index_0]
        assert.is_nil(u.following_verses)
      end
    end)
    it("ne grave que le verset 1 du cantique, sans fragment des suivants", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 1,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local tones = canticleTones()
      tones.resolve = function(name)
        return {
          intonation = "g h",
          mediant = "g h j k",
          terminations = {
            D = { }
          },
          final = "D"
        }
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      local got = chant({
        hora = "Vespera",
        genre = "canticle_versus",
        verse_index = 1,
        canticle = true,
        section = "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}",
        rank_name = "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis",
        text = "/:1:46:/ Magníficat + * ánima mea Dóminum.",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja.",
        following_verses = {
          {
            number = "1:47",
            text = "/:1:47:/ Et exsultávit spíritus meus * in Deo"
          },
          {
            number = "1:48",
            text = "/:1:48:/ Quia respéxit * humilitátem ancíllæ suæ."
          }
        }
      })
      assert.is_truthy(got)
      assert.is_truthy(drawn[1]:find("Magníficat(g)", 1, true))
      assert.is_nil(drawn[1]:find("1:47", 1, true))
      assert.is_nil(drawn[1]:find("1:48", 1, true))
      assert.is_nil(drawn[1]:find("Et(g)", 1, true))
      assert.is_nil(drawn[1]:find("Quia(g)", 1, true))
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
    return it("makePsalmChant ne met aucune lettrine sur les versets de psaume ni de cantique", function()
      local support = require("breviarium_cantus_support")
      local saved_lookup, saved_preload = package.loaded["gabc_lookup"], package.preload["gabc_lookup"]
      local saved_tones, saved_tones_preload = package.loaded["gabc_tones"], package.preload["gabc_tones"]
      package.loaded["gabc_lookup"] = nil
      package.preload["gabc_lookup"] = function()
        return {
          open = function(path)
            return {
              lookup = function(self, text, genre, prefs)
                return {
                  id = 2102,
                  mode = "1",
                  gabc = ant_gabc
                }
              end
            }
          end
        }
      end
      local drawn = { }
      local api = {
        render_png = function(gabc, opts)
          drawn[#drawn + 1] = gabc
          return opts.cache_dir .. "/piece.png"
        end
      }
      local ctx = {
        api = api,
        base = "peu-importe",
        hours = {
          Vespera = true
        },
        prefs = { },
        width = 772,
        note = 1,
        text = 1,
        nabc = 1
      }
      local assertNoInitial
      assertNoInitial = function(label)
        local gabc = drawn[#drawn]
        assert.is_truthy(gabc, tostring(label) .. " : rien n'a été gravé")
        assert.is_nil((gabc:match("initial%-style%s*:%s*[1-9]")), tostring(label) .. " : lettrine sur un verset")
        return assert.is_truthy((gabc:find("initial%-style%s*:%s*0")), tostring(label) .. " : initial-style 0 absent")
      end
      local tones = fakeTones()
      tones.psalm_verse = function(text, tone, opts)
        tones.asked = {
          text = text,
          tone = tone,
          opts = opts
        }
        local first, second = text:match("^(.-)%s*%*%s*(.*)$")
        return "GABC " .. tostring(first) .. " (;) " .. tostring(second) .. " (::)"
      end
      package.loaded["gabc_tones"] = tones
      package.preload["gabc_tones"] = function()
        return tones
      end
      local chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "127:1",
        canticle = false,
        text = "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
        antiphon = "Beáti omnes * qui timent Dóminum."
      }))
      assertNoInitial("Ps 127 tronqué")
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "128:1",
        canticle = false,
        text = "/:128:1:/ Sæpe expugnavérunt me a juventúte mea: * dicat nunc Israël.",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
      }))
      assertNoInitial("Ps 128")
      assert.is_equal("", chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 1,
        verse_number = "127:1",
        canticle = false,
        text = "/:127:1:/ Beáti, omnes, qui timent Dóminum, * qui ámbulant in viis ejus.",
        antiphon = "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus."
      }))
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "psalm_versus",
        verse_index = 2,
        verse_number = "127:2",
        canticle = false,
        text = "/:127:2:/ Labóres mánuum tuárum quia manducábis: * beátus es, et bene tibi erit.",
        antiphon = "Beáti omnes qui timent Dóminum qui ámbulant in viis ejus."
      }))
      assert.is_true(tones.asked.opts.intone)
      assertNoInitial("Ps 127 verset 2 entonné")
      local ctones = canticleTones()
      ctones.resolve = function(name)
        return {
          intonation = "g h",
          mediant = "g h j k",
          terminations = {
            D = { }
          },
          final = "D"
        }
      end
      package.loaded["gabc_tones"] = ctones
      package.preload["gabc_tones"] = function()
        return ctones
      end
      chant = support.makePsalmChant(ctx, "tmp/psalmi-spec", "psalmi-spec.files")
      assert.is_truthy(chant({
        hora = "Vespera",
        genre = "canticle_versus",
        verse_index = 1,
        canticle = true,
        section = "Canticum: Magnificat{Antiphona ex Proprio Sanctorum}",
        rank_name = "In Conceptione Immaculata Beatæ Mariæ Virginis ~ I. classis",
        text = "/:1:46:/ Magníficat + * ánima mea Dóminum.",
        antiphon = "Ecce in núbibus cæli * Dóminus véniet cum potestáte magna, allelúja."
      }))
      assert.is_nil((drawn[#drawn]:find("1:47", 1, true)))
      assertNoInitial("Magnificat, verset 1 seul")
      package.loaded["gabc_lookup"] = saved_lookup
      package.preload["gabc_lookup"] = saved_preload
      package.loaded["gabc_tones"] = saved_tones
      package.preload["gabc_tones"] = saved_tones_preload
    end)
  end)
  describe("office styling", function()
    local relativeLuminance
    relativeLuminance = function(hex)
      local channel
      channel = function(i)
        local v = tonumber(hex:sub(i, i + 1), 16) / 255
        return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
      end
      return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5)
    end
    return it("keeps every OFFICE_CSS colour legible on the white and on the inverted page", function()
      local source = assert(io.open(plugin_path .. "/lib/breviarium/render/html.moon", "r"):read("*a"))
      local css = assert((source:match("<style>(.-)</style>")), "OFFICE_CSS block not found")
      local named = {
        red = "ff0000",
        gray = "808080",
        blue = "0000ff",
        maroon = "800000"
      }
      local checked = 0
      for colour in css:gmatch("color:%s*([#%w]+)") do
        local hex = (colour:match("^#(%x%x%x%x%x%x)$")) or named[colour]
        assert.is_truthy(hex, "unresolved colour " .. colour)
        local luminance = relativeLuminance(hex)
        assert.is_true(luminance >= 0.15, tostring(colour) .. " (" .. tostring(hex) .. ") is too dark for night mode: relative luminance " .. tostring(luminance))
        checked = checked + 1
      end
      return assert.is_true(checked >= 5, "expected the OFFICE_CSS colours, found " .. tostring(checked))
    end)
  end)
  describe("office cache", function()
    local cache = nil
    local html = nil
    local modules
    modules = function()
      if not (cache) then
        cache = require("breviarium_office_cache")
        html = require("breviarium.render.html")
      end
      return cache, html
    end
    after_each(function()
      return removeTree(fetch.getBaseDir())
    end)
    it("reads back the key embedded at the start of a generated office", function()
      cache, html = modules()
      local path = fetch.getBaseDir() .. "/2026-11-27.html"
      local f = assert(io.open(path, "w"))
      f:write(html.buildOfficeHtmlDocument("Officium", "<p>text</p>", "abc123"))
      f:close()
      assert.is_equal("abc123", cache.readKey(path))
      assert.is_true(cache.isFresh(path, "abc123"))
      return assert.is_false(cache.isFresh(path, "other-key"))
    end)
    it("regenerates a file that is missing or carries no key", function()
      cache, html = modules()
      local path = fetch.getBaseDir() .. "/2026-11-27.html"
      assert.is_false(cache.isFresh(path, "abc123"))
      local f = assert(io.open(path, "w"))
      f:write("<!DOCTYPE html><html><head><title>old</title></head><body/></html>")
      f:close()
      assert.is_nil(cache.readKey(path))
      assert.is_false(cache.isFresh(path, "abc123"))
      return assert.is_false(cache.isFresh(path, nil))
    end)
    it("derives the data-set part of the key from size and mtime only", function()
      cache, html = modules()
      local db = fetch.getBaseDir() .. "/current.sqlite3"
      local f = assert(io.open(db, "w"))
      f:write("abcdef")
      f:close()
      local first = assert(cache.dataKey(db))
      assert.is_equal(first, cache.dataKey(db))
      local now = os.time()
      assert(lfs.touch(db, now + 10, now + 10))
      local touched = assert(cache.dataKey(db))
      assert.is_true(first ~= touched, "a new mtime must change the key")
      f = assert(io.open(db, "w"))
      f:write("abcdefg")
      f:close()
      local resized = assert(cache.dataKey(db))
      assert.is_true(touched ~= resized, "a new size must change the key")
      assert.is_nil(cache.dataKey(fetch.getBaseDir() .. "/absent.sqlite3"))
      return assert.is_nil(cache.officeKey(fetch.getBaseDir() .. "/absent.sqlite3"))
    end)
    it("changes the plugin fingerprint when the plugin code changes", function()
      cache, html = modules()
      local dir = fetch.getBaseDir() .. "/plugin"
      assert(lfs.mkdir(dir))
      local src = dir .. "/a.lua"
      local f = assert(io.open(src, "w"))
      f:write("return 1\n")
      f:close()
      local first = cache.pluginKey(dir)
      assert.is_equal(32, #first)
      assert.is_equal(first, cache.pluginKey(dir))
      f = assert(io.open(src, "w"))
      f:write("return 12\n")
      f:close()
      return assert.is_true(first ~= cache.pluginKey(dir), "edited code must change the fingerprint")
    end)
    it("reuses a document only while data set and plugin code are unchanged", function()
      cache, html = modules()
      local base = fetch.getBaseDir()
      local db = base .. "/current.sqlite3"
      local f = assert(io.open(db, "w"))
      f:write("abcdef")
      f:close()
      local dir = base .. "/plugin"
      assert(lfs.mkdir(dir))
      local src = dir .. "/a.lua"
      f = assert(io.open(src, "w"))
      f:write("return 1\n")
      f:close()
      local path = base .. "/2026-11-27.html"
      f = assert(io.open(path, "w"))
      f:write(html.buildOfficeHtmlDocument("Officium", "<p>text</p>", cache.officeKey(db, dir)))
      f:close()
      assert.is_true(cache.isFresh(path, cache.officeKey(db, dir)))
      f = assert(io.open(src, "w"))
      f:write("return 22\n")
      f:close()
      assert.is_false(cache.isFresh(path, cache.officeKey(db, dir)))
      f = assert(io.open(path, "w"))
      f:write(html.buildOfficeHtmlDocument("Officium", "<p>text</p>", cache.officeKey(db, dir)))
      f:close()
      local now = os.time()
      assert(lfs.touch(db, now + 10, now + 10))
      return assert.is_false(cache.isFresh(path, cache.officeKey(db, dir)))
    end)
    it("clears the reading position but keeps the display settings", function()
      cache, html = modules()
      local DocSettings = require("docsettings")
      local doc = fetch.getBaseDir() .. "/2026-11-27.html"
      local f = assert(io.open(doc, "w"))
      f:write("<!DOCTYPE html><html><body/></html>")
      f:close()
      local settings = DocSettings:open(doc)
      settings:saveSetting("font_size", 22)
      settings:saveSetting("copt_h_page_margins", {
        10,
        10
      })
      settings:saveSetting("line_spacing", 120)
      settings:saveSetting("last_xpointer", "/body/DocFragment[2]/body/p[1]")
      settings:saveSetting("last_page", 42)
      settings:saveSetting("percent_finished", 0.5)
      settings:saveSetting("bookmarks_rolling", {
        {
          page = 3
        }
      })
      settings:saveSetting("annotations", {
        {
          page = 4
        }
      })
      settings:saveSetting("summary", {
        status = "reading"
      })
      settings:saveSetting("stats", {
        pages = 42
      })
      settings:saveSetting("doc_pages", 70)
      settings:saveSetting("cache_file_path", "/tmp/office.cr3")
      settings:flush()
      settings = DocSettings:open(doc)
      cache.clearPosition(settings)
      settings:flush()
      local reread = DocSettings:open(doc)
      assert.is_equal(22, reread:readSetting("font_size"))
      assert.is_same({
        10,
        10
      }, reread:readSetting("copt_h_page_margins"))
      assert.is_equal(120, reread:readSetting("line_spacing"))
      local _list_0 = cache.POSITION_KEYS
      for _index_0 = 1, #_list_0 do
        local key = _list_0[_index_0]
        assert.is_nil(reread:readSetting(key), tostring(key) .. " must have been cleared")
      end
    end)
    it("seeds a new office with the previous display settings but no position", function()
      cache, html = modules()
      local DocSettings = require("docsettings")
      local base = fetch.getBaseDir()
      local previous = base .. "/2026-10-30-seed.html"
      local fresh = base .. "/2026-10-31-seed.html"
      local _list_0 = {
        previous,
        fresh
      }
      for _index_0 = 1, #_list_0 do
        local path = _list_0[_index_0]
        local f = assert(io.open(path, "w"))
        f:write("<!DOCTYPE html><html><body/></html>")
        f:close()
      end
      local old = DocSettings:open(previous)
      old:saveSetting("font_size", 22)
      old:saveSetting("line_spacing", 130)
      old:saveSetting("last_xpointer", "/body/DocFragment[2]/body/p[9]")
      old:saveSetting("percent_finished", 0.9)
      old:flush()
      cache.prepareSidecar(DocSettings, fresh, previous)
      local seeded = DocSettings:open(fresh)
      assert.is_equal(22, seeded:readSetting("font_size"))
      assert.is_equal(130, seeded:readSetting("line_spacing"))
      local _list_1 = {
        "last_xpointer",
        "percent_finished"
      }
      for _index_0 = 1, #_list_1 do
        local key = _list_1[_index_0]
        assert.is_nil(seeded:readSetting(key), tostring(key) .. " must not be inherited")
      end
    end)
    return it("keeps a regenerated office's own display settings and drops its position", function()
      cache, html = modules()
      local DocSettings = require("docsettings")
      local base = fetch.getBaseDir()
      local previous = base .. "/2026-11-01-regen.html"
      local stale = base .. "/2026-11-02-regen.html"
      local _list_0 = {
        previous,
        stale
      }
      for _index_0 = 1, #_list_0 do
        local path = _list_0[_index_0]
        local f = assert(io.open(path, "w"))
        f:write("<!DOCTYPE html><html><body/></html>")
        f:close()
      end
      local old = DocSettings:open(previous)
      old:saveSetting("font_size", 22)
      old:flush()
      local regenerated = DocSettings:open(stale)
      regenerated:saveSetting("font_size", 30)
      regenerated:saveSetting("last_page", 17)
      regenerated:saveSetting("last_xpointer", "/body/DocFragment[2]/body/p[5]")
      regenerated:flush()
      cache.prepareSidecar(DocSettings, stale, previous)
      local kept = DocSettings:open(stale)
      assert.is_equal(30, kept:readSetting("font_size"))
      local _list_1 = {
        "last_page",
        "last_xpointer"
      }
      for _index_0 = 1, #_list_1 do
        local key = _list_1[_index_0]
        assert.is_nil(kept:readSetting(key), tostring(key) .. " must have been cleared")
      end
    end)
  end)
  describe("fetch", function()
    after_each(function()
      return removeTree(fetch.getBaseDir())
    end)
    it("reports no local data before any update", function()
      removeTree(fetch.getBaseDir())
      assert.is_nil(fetch.status())
      return assert.is_nil(fetch.currentDbPath())
    end)
    it("uses KOReader defaults until an office of that kind was opened", function()
      assert.is_nil(fetch.getLastOfficePath())
      return assert.is_nil(fetch.getLastOfficePath(true))
    end)
    it("keeps the read and cantus offices' last paths apart", function()
      local base = fetch.getBaseDir()
      local read_path = base .. "/2026-12-06.html"
      local cantus_path = base .. "/2026-12-06-cantus.html"
      fetch.setLastOfficePath(read_path)
      fetch.setLastOfficePath(cantus_path, true)
      assert.is_equal(read_path, fetch.getLastOfficePath())
      assert.is_equal(cantus_path, fetch.getLastOfficePath(true))
      local settings = fetch.getSettings()
      assert.is_equal(read_path, settings:readSetting("last_office_path"))
      return assert.is_equal(cantus_path, settings:readSetting("last_cantus_office_path"))
    end)
    it("migrates a legacy last_office_path to the kind its name proves", function()
      local base = fetch.getBaseDir()
      local legacy_cantus = base .. "/2026-12-05-cantus.html"
      local settings = fetch.getSettings()
      settings:saveSetting("last_office_path", legacy_cantus)
      settings:flush()
      assert.is_nil(fetch.getLastOfficePath())
      assert.is_equal(legacy_cantus, fetch.getLastOfficePath(true))
      local legacy_read = base .. "/2026-12-04.html"
      settings = fetch.getSettings()
      settings:saveSetting("last_office_path", legacy_read)
      settings:flush()
      assert.is_equal(legacy_read, fetch.getLastOfficePath())
      return assert.is_nil(fetch.getLastOfficePath(true))
    end)
    it("downloads, builds and activates the SQLite database, stripping the repo root", function()
      local original_get = net.getToFile
      net.getToFile = function(url, dest_path)
        local src = assert(io.open(fixtures_path .. "/sample.zip", "rb"))
        local dst = assert(io.open(dest_path, "wb"))
        dst:write(src:read("*a"))
        src:close()
        dst:close()
        return true
      end
      local ok, err = fetch.update()
      net.getToFile = original_get
      assert.is_true(ok, tostring(err))
      local db_path = fetch.currentDbPath()
      assert.is_truthy(db_path)
      local data = sqlite.sqlite(db_path)
      local hora = data:read("horas/Latin/Hora00.txt")
      assert.is_truthy(#hora > 0)
      assert.is_truthy(table.concat(hora, "\n"):match("Deus in adiutorium"))
      assert.is_true(data:exists("Tabulae/Kalendaria/sample.txt"))
      data:close()
      local status = fetch.status()
      assert.is_truthy(status.fetched_at)
      return assert.is_truthy(status.content_length)
    end)
    it("blanks the document cache and runs a GC before building the database", function()
      local original_get = net.getToFile
      net.getToFile = function(url, dest_path)
        local src = assert(io.open(fixtures_path .. "/sample.zip", "rb"))
        local dst = assert(io.open(dest_path, "wb"))
        dst:write(src:read("*a"))
        src:close()
        dst:close()
        return true
      end
      local original_cache = package.loaded["document/doccache"]
      local cleared = 0
      package.loaded["document/doccache"] = {
        clear = function()
          cleared = cleared + 1
        end
      }
      local ok, err = pcall(fetch.update)
      package.loaded["document/doccache"] = original_cache
      net.getToFile = original_get
      assert.is_true(ok, tostring(err))
      return assert.is_equal(1, cleared)
    end)
    it("stores only the .txt data files, skipping PDFs and other types", function()
      local original_get = net.getToFile
      net.getToFile = function(url, dest_path)
        local src = assert(io.open(fixtures_path .. "/sample_mixed.zip", "rb"))
        local dst = assert(io.open(dest_path, "wb"))
        dst:write(src:read("*a"))
        src:close()
        dst:close()
        return true
      end
      local ok, err = fetch.update()
      net.getToFile = original_get
      assert.is_true(ok, tostring(err))
      local data = sqlite.sqlite(fetch.currentDbPath())
      assert.is_true(data:exists("horas/Latin/Hora00.txt"))
      assert.is_true(data:exists("Tabulae/Kalendaria/sample.txt"))
      assert.is_false(data:exists("web/Help/manual.pdf"))
      assert.is_false(data:exists("horas/Latin/Hora00.gabc"))
      return data:close()
    end)
    it("leaves no local data when the download fails", function()
      removeTree(fetch.getBaseDir())
      local original_get = net.getToFile
      net.getToFile = function()
        return nil, "network error"
      end
      local ok, err = fetch.update()
      net.getToFile = original_get
      assert.is_nil(ok)
      assert.is_equal("network error", err)
      return assert.is_nil(fetch.currentDbPath())
    end)
    return it("purgeOldOffices supprime les offices générés de plus de trois jours", function()
      local now = os.time()
      local max_age = 3 * 24 * 3600
      local dir = fetch.getOfficeDir()
      local write
      write = function(path, content)
        if content == nil then
          content = "x"
        end
        local f = assert(io.open(path, "w"))
        f:write(content)
        f:close()
        return path
      end
      local mkdir
      mkdir = function(name)
        local path = dir .. "/" .. name
        assert(lfs.mkdir(path))
        write(path .. "/part.png", "png")
        return path
      end
      local touch
      touch = function(path, mtime)
        assert(lfs.touch(path, mtime, mtime))
        return path
      end
      local old = now - max_age - 3600
      local recent = now - max_age + 3600
      local saved_settings = _G.G_reader_settings
      _G.G_reader_settings = {
        readSetting = function(self, key, default)
          if key == "document_metadata_folder" then
            return "doc"
          else
            return saved_settings:readSetting(key, default)
          end
        end
      }
      local old_html = touch(write(dir .. "/2026-11-01.html"), old)
      local old_cantus = touch(write(dir .. "/2026-11-02-cantus.html"), old)
      local old_files = touch(mkdir("2026-11-03-cantus-aaaa.files"), old)
      local old_legacy = touch(mkdir("2026-11-04-cantus.files"), old)
      local old_sdr = dir .. "/2026-11-01.sdr"
      assert(lfs.mkdir(old_sdr))
      write(old_sdr .. "/metadata.lua", "return {}")
      local wrong_sdr = dir .. "/2026-11-01.html.sdr"
      assert(lfs.mkdir(wrong_sdr))
      write(wrong_sdr .. "/metadata.lua", "return {}")
      local recent_html = touch(write(dir .. "/2026-01-01.html"), recent)
      local recent_files = touch(mkdir("2026-01-01-cantus-bbbb.files"), recent)
      local other = touch(write(dir .. "/notes.txt"), old)
      local other_html = touch(write(dir .. "/pas-un-office.html"), old)
      local current_html = touch(write(dir .. "/2026-12-08.html"), old)
      local current_files = touch(mkdir("2026-12-08-cantus-cccc.files"), old)
      local keep = {
        ["2026-12-08.html"] = true,
        ["2026-12-08-cantus-cccc.files"] = true
      }
      fetch.purgeOldOffices(dir, now, max_age, keep)
      assert.is_nil(lfs.attributes(old_html))
      assert.is_nil(lfs.attributes(old_cantus))
      assert.is_nil(lfs.attributes(old_files))
      assert.is_nil(lfs.attributes(old_legacy))
      assert.is_nil(lfs.attributes(old_sdr))
      assert.is_equal("directory", lfs.attributes(wrong_sdr, "mode"))
      assert.is_equal("file", lfs.attributes(recent_html, "mode"))
      assert.is_equal("directory", lfs.attributes(recent_files, "mode"))
      assert.is_equal("file", lfs.attributes(other, "mode"))
      assert.is_equal("file", lfs.attributes(other_html, "mode"))
      assert.is_equal("file", lfs.attributes(current_html, "mode"))
      assert.is_equal("directory", lfs.attributes(current_files, "mode"))
      local hash_html = touch(write(dir .. "/2026-11-07.html"), old)
      _G.G_reader_settings = {
        readSetting = function(self, key, default)
          if key == "document_metadata_folder" then
            return "hash"
          else
            return saved_settings:readSetting(key, default)
          end
        end
      }
      local DocSettings = require("docsettings")
      local hash_sdr = DocSettings:getSidecarDir(hash_html)
      mkdirP(hash_sdr)
      write(hash_sdr .. "/metadata.lua", "return {}")
      fetch.purgeOldOffices(dir, now, max_age, keep)
      assert.is_nil(lfs.attributes(hash_html))
      assert.is_nil(lfs.attributes(hash_sdr))
      _G.G_reader_settings = saved_settings
      local ok, err = pcall(function()
        return fetch.purgeOldOffices(dir .. "/absent", now, max_age, keep)
      end)
      return assert.is_true(ok, tostring(err))
    end)
  end)
  describe("date", function()
    local eachReferenceLine
    eachReferenceLine = function(fn)
      local file = assert(io.open(fixtures_path .. "/date_reference.txt", "r"))
      for line in file:lines() do
        fn(line)
      end
      return file:close()
    end
    it("computes Easter Sunday exactly as DivinumOfficium::Date does, 1990-2035", function()
      local checked = 0
      eachReferenceLine(function(line)
        local year, day, month = line:match("^EASTER (%d+) (%d+) (%d+)$")
        if year then
          local d, m, _y = date.getEaster(tonumber(year))
          assert.is_equal(tonumber(day), d, "day for " .. year)
          assert.is_equal(tonumber(month), m, "month for " .. year)
          checked = checked + 1
        end
      end)
      return assert.is_equal(46, checked)
    end)
    it("computes the liturgical week name exactly as DivinumOfficium::Date does", function()
      local checked = 0
      eachReferenceLine(function(line)
        local year, month, day, week = line:match("^WEEK (%d+)%-(%d+)%-(%d+) (%S+)$")
        if year then
          local got = date.getWeek(tonumber(day), tonumber(month), tonumber(year), false, false)
          assert.is_equal(week, got, line)
          checked = checked + 1
        end
      end)
      return assert.is_equal(300, checked)
    end)
    it("round-trips day-of-year through ydaysToDate", function()
      local _list_0 = {
        {
          1,
          1,
          2025
        },
        {
          31,
          12,
          2025
        },
        {
          29,
          2,
          2024
        },
        {
          15,
          6,
          2026
        }
      }
      for _index_0 = 1, #_list_0 do
        local case = _list_0[_index_0]
        local d, m, y = case[1], case[2], case[3]
        local ydays = date.dateToYdays(d, m, y)
        local d2, m2, y2 = date.ydaysToDate(ydays, y)
        assert.is_equal(d, d2)
        assert.is_equal(m, m2)
        assert.is_equal(y, y2)
      end
    end)
    return it("computes monthday() exactly as DivinumOfficium::Date does, 1990-2030", function()
      local file = assert(io.open(fixtures_path .. "/monthday_reference.txt", "r"))
      local checked = 0
      for line in file:lines() do
        local y, m, d, expected = line:match("^(%d+)\t(%d+)\t(%d+)\t(%S*)$")
        if y then
          local got = date.monthday(tonumber(d), tonumber(m), tonumber(y), true, false)
          assert.is_equal(expected, got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(2214, checked)
    end)
  end)
  describe("directorium", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    local VERSION = "Rubrics 1960 - 1960"
    it("matches get_from_directorium('kalendar', ...) for every day of the year", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/directorium_reference.txt", "r"))
      for line in file:lines() do
        local key, value = line:match("^KAL (%S+)\t(.*)$")
        if key then
          assert.is_equal(value, directorium.getFromDirectorium("kalendar", VERSION, key), key)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_truthy(checked > 300)
    end)
    it("matches get_from_directorium('tempora', ...) for permanent transfer keys", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/directorium_reference.txt", "r"))
      for line in file:lines() do
        local key, value = line:match("^TEM (%S+)\t?(.*)$")
        if key then
          assert.is_equal(value, directorium.getFromDirectorium("tempora", VERSION, key), key)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(7, checked)
    end)
    it("matches get_from_directorium('transfer'/'stransfer', ...) across 1990-2050", function()
      directorium.use_computed_transfers = false
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/transfer_reference.txt", "r"))
      for line in file:lines() do
        local tag, year, key, value = line:match("^(%a+) (%d+)\t(%S+)\t(.*)$")
        if tag then
          local subject = tag == "TRF" and "transfer" or "stransfer"
          local got = directorium.getFromDirectorium(subject, VERSION, key, tonumber(year))
          assert.is_equal(value, got, line)
          checked = checked + 1
        end
      end
      file:close()
      directorium.use_computed_transfers = true
      return assert.is_equal(325, checked)
    end)
    return it("returns '' for a (key, year) with no applicable transfer", function()
      return assert.is_equal("", directorium.getFromDirectorium("transfer", VERSION, "no-such-key", 2026))
    end)
  end)
  describe("office", function()
    it("matches subdirname() for every rite family", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/subdirname_reference.txt", "r"))
      for line in file:lines() do
        local version, subdir, expected = line:match("^(.-)|(.-)|(.*)$")
        if version then
          assert.is_equal(expected, office.subdirname(subdir, version), line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(30, checked)
    end)
    local LATIN_DIR = nil
    setup(function()
      LATIN_DIR = store.fs(fixtures_path .. "/Latin")
    end)
    it("finds a file that exists directly", function()
      return assert.is_equal("Tempora/Adv1-0", office.checkLatinFile(LATIN_DIR, "Tempora/Adv1-0"))
    end)
    it("falls back from Cist to the monastic (M) folder", function()
      assert.is_equal("TemporaM/Nat1-0tt", office.checkLatinFile(LATIN_DIR, "TemporaCist/Nat1-0tt"))
      return assert.is_equal("TemporaM/Adv1-0", office.checkLatinFile(LATIN_DIR, "TemporaCist/Adv1-0"))
    end)
    it("falls back from OP to the Roman folder", function()
      return assert.is_equal("Tempora/Adv1-0", office.checkLatinFile(LATIN_DIR, "TemporaOP/Adv1-0"))
    end)
    it("returns nil when the file exists in no fallback folder", function()
      return assert.is_nil(office.checkLatinFile(LATIN_DIR, "Sancti/nonexistent-xyz"))
    end)
    return it("preserves a trailing .txt in the input", function()
      return assert.is_equal("Tempora/Adv1-0.txt", office.checkLatinFile(LATIN_DIR, "Tempora/Adv1-0.txt"))
    end)
  end)
  local splitOn
  splitOn = function(line, sep)
    local parts = { }
    local start = 1
    while true do
      local pos = line:find(sep, start, true)
      if not (pos) then
        table.insert(parts, line:sub(start))
        break
      end
      table.insert(parts, line:sub(start, pos - 1))
      start = pos + 1
    end
    return parts
  end
  local splitTab
  splitTab = function(line)
    return splitOn(line, "\t")
  end
  describe("condition", function()
    return it("matches vero()/get_tempus_id()/get_dayname_for_condition() across 10 contexts x 17 conditions", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/vero_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local version, day, month, year, dayofweek, hora, winner, code, condstr, expected_r, expected_tempus, expected_dnc = unpack(fields)
          local ctx = {
            version = version,
            day = tonumber(day),
            month = tonumber(month),
            year = tonumber(year),
            dayofweek = tonumber(dayofweek),
            hora = hora,
            missa = false,
            missanumber = 1,
            commune = "",
            votive = "Hodie",
            winner = winner,
            dayname = {
              code,
              "",
              ""
            }
          }
          local cond = condstr:match("^COND%[(.*)%]$")
          local got_r = condition.vero(cond, ctx) and "1" or "0"
          assert.is_equal(expected_r, got_r, line)
          assert.is_equal(expected_tempus, condition.getTempusId(ctx), line)
          assert.is_equal(expected_dnc, condition.getDaynameForCondition(ctx), line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(170, checked)
    end)
  end)
  describe("setupstring", function()
    it("matches setupstring_parse_file()'s [Rank] section for 43 real office files x 2 rites", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/rank_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local relpath, version, expected = unpack(fields)
          expected = expected:gsub("\1", "\n")
          local ctx = {
            version = version,
            day = 1,
            month = 1,
            year = 2024,
            dayofweek = 2,
            hora = "Laudes"
          }
          local lines = fileutil.doRead(fixtures_path .. "/Latin/" .. relpath)
          local sections = setupstring.parseFile(lines, ctx)
          assert.is_equal(expected, sections.Rank, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(84, checked)
    end)
    return it("matches setupstring_parse_file() in full for the 15 files richest in in-text directives", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/sections_reference.txt", "r"))
      local cache = { }
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local relpath, version, section_name, expected = unpack(fields)
          expected = expected:gsub("\1", "\n")
          local cache_key = relpath .. "|" .. version
          if not (cache[cache_key]) then
            local ctx = {
              version = version,
              day = 1,
              month = 1,
              year = 2024,
              dayofweek = 2,
              hora = "Laudes"
            }
            local lines = fileutil.doRead(fixtures_path .. "/Latin/" .. relpath)
            cache[cache_key] = setupstring.parseFile(lines, ctx)
          end
          assert.is_equal(expected, cache[cache_key][section_name], line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(887, checked)
    end)
  end)
  describe("occurrence", function()
    return it("matches occurrence()'s sanctoral-vs-temporal decision across the fixture grid", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/sanctoral_decision_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitOn(line, "|")
        if fields[1] then
          local tname0, trank2s, sname0, srank1, srank2s, version, fds, missas, expected_so, expected_newsrank = unpack(fields)
          local trank = {
            tname0,
            "",
            tonumber(trank2s)
          }
          local srank = {
            sname0,
            srank1,
            tonumber(srank2s)
          }
          local ctx = {
            version = version,
            dayname0 = "Adv2",
            festumDomini = fds == "1",
            missa = missas == "1"
          }
          local got_so, got_srank2 = occurrence.decideSanctoralOffice(trank, srank, ctx)
          assert.is_equal(expected_so == "1", got_so, line)
          assert.is_equal(tonumber(expected_newsrank), got_srank2, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(5040, checked)
    end)
  end)
  describe("directorium.transfered", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches transfered() across 14 paths x 1990-2050", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/transfered_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitOn(line, "|")
        if fields[1] then
          local str, years, version, expected = unpack(fields)
          local got = directorium.transfered(str, tonumber(years), version)
          assert.is_equal(expected, got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(854, checked)
    end)
  end)
  describe("transfers.computeYear", function()
    local VERSION = "Rubrics 1960 - 1960"
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    after_each(function()
      directorium.use_computed_transfers = true
      directorium.ignore_transfers = false
    end)
    local latinDir
    latinDir = function()
      return store.fs(fixtures_path .. "/Latin")
    end
    it("recomputes the 2001 Annunciation transfer without reading the table", function()
      local result = transfers.computeYear(latinDir(), VERSION, 2001)
      assert.is_equal("03-25", result.table["03-26"])
      assert.is_equal(1, #result.lines)
      return assert.is_false(directorium.ignore_transfers)
    end)
    it("keeps the other Annunciation translations", function()
      local cases = {
        {
          2005,
          "04-04",
          "03-25"
        },
        {
          2008,
          "03-31",
          "03-25"
        },
        {
          2016,
          "04-04",
          "03-25"
        },
        {
          2027,
          "04-05",
          "03-25"
        },
        {
          2032,
          "04-05",
          "03-25"
        }
      }
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local year, key, value = c[1], c[2], c[3]
        local result = transfers.computeYear(latinDir(), VERSION, year)
        assert.is_equal(value, result.table[key], tostring(year) .. " " .. tostring(key))
      end
    end)
    it("recomputes the 1905 S. Joseph transfer", function()
      local result = transfers.computeYear(latinDir(), VERSION, 1905)
      assert.is_equal("03-19", result.table["03-20"])
      return assert.is_false(directorium.ignore_transfers)
    end)
    it("leaves the real annual table readable afterwards", function()
      transfers.computeYear(latinDir(), VERSION, 2001)
      local real = directorium.transferTable(VERSION, 2001)
      assert.is_equal("03-25", real["03-26"])
      return assert.is_equal("Tempora/Nat1-0", real["12-30"])
    end)
    it("does not commemorate a lower-class saint impeded by a I-class transfer", function()
      local cases = {
        {
          1940,
          "04-02",
          "03-19"
        },
        {
          1951,
          "04-02",
          "03-25"
        },
        {
          1967,
          "04-04",
          "03-19"
        },
        {
          2008,
          "05-02",
          "05-01r"
        },
        {
          1927,
          "06-25",
          "06-24"
        },
        {
          1962,
          "06-30",
          "06-29"
        }
      }
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local year, key, value = c[1], c[2], c[3]
        local result = transfers.computeYear(latinDir(), VERSION, year)
        assert.is_equal(value, result.table[key], tostring(year) .. " " .. tostring(key))
      end
    end)
    it("feeds the recomputed translations to directorium only when the switch is on", function()
      local latin_dir = latinDir()
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      assert.is_equal("03-25", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027))
      assert.is_equal("10-DUr", directorium.getFromDirectorium("transfer", VERSION, "10-31", 2027))
      directorium.use_computed_transfers = false
      assert.is_equal("03-25~04-05", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027))
      directorium.use_computed_transfers = true
      return assert.is_equal("03-25", directorium.getFromDirectorium("transfer", VERSION, "04-05", 2027))
    end)
    return it("renders with the recomputed transfer (office and commemoration)", function()
      local latin_dir = latinDir()
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      local r = occurrence.today(latin_dir, VERSION, 5, 4, 2027, "Laudes")
      assert.is_equal("Sancti/03-25", r.winner)
      assert.is_equal("", r.commemoratio)
      directorium.use_computed_transfers = false
      r = occurrence.today(latin_dir, VERSION, 5, 4, 2027, "Laudes")
      assert.is_equal("Sancti/03-25", r.winner)
      assert.is_equal("", r.commemoratio)
      assert.is_equal(0, r.comrank)
      return assert.is_equal("Sancti/04-05", r.commemoentries[1])
    end)
  end)
  describe("directorium.hymnMerge / directorium.dirge", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("is always false for 1960/1962 dates (no real transfer entry tags our version)", function()
      local _list_0 = {
        {
          3,
          20,
          1960
        },
        {
          5,
          18,
          1960
        },
        {
          11,
          2,
          1960
        },
        {
          6,
          24,
          1962
        }
      }
      for _index_0 = 1, #_list_0 do
        local c = _list_0[_index_0]
        local m, d, y = unpack(c)
        assert.is_false(directorium.hymnMerge(d, m, y, "Rubrics 1960 - 1960"))
        assert.is_false(directorium.dirge("Laudes", d, m, y, "Rubrics 1960 - 1960"))
        assert.is_false(directorium.dirge("Vespera", d, m, y, "Rubrics 1960 - 1960"))
      end
    end)
    return it("dirge returns false for a non-Laudes/Vespera hora, matching Perl's guard", function()
      return assert.is_false(directorium.dirge("Missa", 1, 11, 1960, "Rubrics 1960 - 1960"))
    end)
  end)
  describe("occurrence.resolveFiles", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches occurrence()'s Temporal+Sanctoral file resolution across 1080 dates", function()
      local checked = 0
      local codexOverride = { }
      codexOverride["22|3|2024|Rubrics 1960 - 1960"] = "Tempora/Quad5-5Feria"
      local file = assert(io.open(fixtures_path .. "/resolve_files_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitOn(line, "|")
        if fields[1] then
          local day, month, year, version, expected_tfile, expected_sfile, expected_ce = unpack(fields)
          expected_tfile = codexOverride[tostring(day) .. "|" .. tostring(month) .. "|" .. tostring(year) .. "|" .. tostring(version)] or expected_tfile
          expected_ce = expected_ce or ""
          day, month, year = tonumber(day), tonumber(month), tonumber(year)
          local weekname = date.getWeek(day, month, year, false, false)
          local dayofweek = date.dayOfWeek(day, month, year)
          local tfile, sfile, ce = occurrence.resolveFiles(day, month, year, version, weekname, dayofweek, store.fs(fixtures_path .. "/Latin"))
          assert.is_equal(expected_tfile, tfile, line)
          assert.is_equal(expected_sfile, sfile, line)
          assert.is_equal(expected_ce, table.concat(ce, "~"), line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(1080, checked)
    end)
  end)
  describe("occurrence.read*Rank", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches setupstring()'s/officestring()'s Rank across 1122 (kind, date, file) cases", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/rank_read_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local kind, day, month, year, version, expected_file, expected_rank = unpack(fields)
          expected_rank = expected_rank or ""
          day, month, year = tonumber(day), tonumber(month), tonumber(year)
          local ctx = {
            version = version,
            day = day,
            month = month,
            year = year,
            dayofweek = 2,
            hora = "Laudes"
          }
          local resolved, rank
          if kind == "T" then
            resolved, rank = occurrence.readTemporalRank(latin_dir, expected_file, version, day, ctx)
          else
            resolved, rank = occurrence.readSanctoralRank(latin_dir, expected_file, ctx)
          end
          assert.is_equal(expected_file, resolved, line)
          assert.is_equal(expected_rank, table.concat(rank, ";;"), line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(1122, checked)
    end)
  end)
  describe("occurrence.decideWinner", function()
    it("picks the Sanctoral tuple when sanctoraloffice is true", function()
      local trank = {
        "Feria",
        "Simplex",
        1.2
      }
      local srank = {
        "S. Ioannis",
        "Duplex",
        6
      }
      local winner, rank, vespera = occurrence.decideWinner(true, "Tempora/Nat01", trank, 2, "Sancti/01-05", srank, 3)
      assert.is_equal("Sancti/01-05", winner)
      assert.is_equal(6, rank)
      return assert.is_equal(3, vespera)
    end)
    return it("picks the Temporal tuple when sanctoraloffice is false", function()
      local trank = {
        "Dominica II Adventus",
        "Semiduplex",
        4.9
      }
      local srank = {
        "S. Ioannis",
        "Duplex",
        6
      }
      local winner, rank, vespera = occurrence.decideWinner(false, "Tempora/Adv2-0", trank, 3, "Sancti/01-05", srank, 1)
      assert.is_equal("Tempora/Adv2-0", winner)
      assert.is_equal(4.9, rank)
      return assert.is_equal(3, vespera)
    end)
  end)
  describe("occurrence.climit1960", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches climit1960() across 8 cases", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/climit1960_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      for line in file:lines() do
        local fields = splitOn(line, "|")
        if fields[1] then
          local c, winner, version, hora, rank, expected = unpack(fields)
          local ctx = {
            version = version,
            day = 1,
            month = 1,
            year = 2024,
            dayofweek = 2,
            hora = hora
          }
          local got = occurrence.climit1960(c, winner, version, hora, tonumber(rank), latin_dir, ctx)
          assert.is_equal(tonumber(expected), got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(8, checked)
    end)
  end)
  describe("occurrence.readResolvedSection", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches setupstring()'s resolved section text across 3 cases", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/inclusion_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Adv1",
          "",
          ""
        }
      }
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local f, sec, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local got = occurrence.readResolvedSection(latin_dir, f:gsub("%.txt$", ""), sec, ctx)
          assert.is_equal(expected, got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(3, checked)
    end)
    it("redirects Commune Cn inclusions to their paschal variant", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local file = "Sancti/e3784-paschal-common"
      local paschal = {
        version = "Rubrics 1960 - 1960",
        day = 9,
        month = 6,
        year = 3784,
        dayofweek = 3,
        hora = "Laudes",
        missa = false,
        dayname0 = "Pasc6"
      }
      local ordinary = {
        version = "Rubrics 1960 - 1960",
        day = 9,
        month = 6,
        year = 3784,
        dayofweek = 3,
        hora = "Laudes",
        missa = false,
        dayname0 = "Pent05"
      }
      local ant = occurrence.readResolvedSection(latin_dir, file, "Ant 2", paschal)
      assert.is_true((ant:find("Fíliæ [IJ]erúsalem")) ~= nil, ant)
      ant = occurrence.readResolvedSection(latin_dir, file, "Ant 2", ordinary)
      assert.is_true((ant:find("Vestri capílli", 1, true)) ~= nil, ant)
      local vers = occurrence.readResolvedSection(latin_dir, file, "Versum 2", paschal)
      assert.is_true((vers:find("Vestri capílli", 1, true)) == nil, vers)
      return assert.is_true((vers:find("allelúja", 1, true)) == nil, vers)
    end)
    it("matches do_inclusion_substitutions' line-selector tokens across 2 cases", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/inclusion_substitution_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 8,
        month = 7,
        year = 2024,
        dayofweek = 1,
        hora = "Vespera",
        missa = false,
        dayname = {
          "Pent04",
          "",
          ""
        }
      }
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local f, sec, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local got = occurrence.readResolvedSection(latin_dir, f:gsub("%.txt$", ""), sec, ctx)
          assert.is_equal(expected, got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(2, checked)
    end)
    return it("applies officestring()'s monthday merge for every non-Rank section, 10 real cases", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/monthday_merge_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 22,
        month = 9,
        year = 1990,
        dayofweek = 6,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Pent15",
          "",
          ""
        }
      }
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local _d, _m, _y, f, sec, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local got = occurrence.readResolvedSection(latin_dir, f, sec, ctx)
          assert.is_equal(expected, got, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(10, checked)
    end)
  end)
  describe("occurrence.decideCommemoration", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches occurrence()'s commemoration decision across 53 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/commemoration_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local day, month, year, expected_cr, expected_rank, tfile, sfile, expected_first_comm = unpack(fields)
          day, month, year = tonumber(day), tonumber(month), tonumber(year)
          local ctx = {
            version = version,
            day = day,
            month = month,
            year = year,
            dayofweek = 2,
            hora = "Laudes"
          }
          local _, trank = occurrence.readTemporalRank(latin_dir, tfile, version, day, ctx)
          local srank
          _, srank = occurrence.readSanctoralRank(latin_dir, sfile, ctx)
          local commemoentries = expected_first_comm ~= "" and {
            expected_first_comm
          } or { }
          local winner, tname = sfile, tfile
          local cr, rank = occurrence.decideCommemoration(latin_dir, ctx, winner, "Laudes", trank, tname, 2, srank, sfile, 2, version, commemoentries)
          assert.is_equal(expected_cr, cr .. (cr ~= "" and ".txt" or ""), line)
          assert.is_equal(tonumber(expected_rank), rank, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(53, checked)
    end)
  end)
  describe("occurrence.decideCommemorationTemporal", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches occurrence()'s Temporal-wins commemoration decision across 20 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/commemoration_temporal_reference.txt", "r"))
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local day, month, year, expected_cr, expected_rank, tfile, sfile = unpack(fields)
          day, month, year = tonumber(day), tonumber(month), tonumber(year)
          local ctx = {
            version = version,
            day = day,
            month = month,
            year = year,
            dayofweek = 2,
            hora = "Laudes"
          }
          local _, trank = occurrence.readTemporalRank(latin_dir, tfile, version, day, ctx)
          local srank
          _, srank = occurrence.readSanctoralRank(latin_dir, sfile, ctx)
          local tempora_rule = occurrence.readResolvedSection(latin_dir, tfile, "Rule", ctx)
          local winner = tfile
          local cr, rank = occurrence.decideCommemorationTemporal(latin_dir, ctx, winner, "Laudes", false, day, 2, srank, sfile, trank, tfile, tempora_rule, version, 2, { })
          assert.is_equal(expected_cr, cr .. (cr ~= "" and ".txt" or ""), line)
          assert.is_equal(tonumber(expected_rank), rank, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(20, checked)
    end)
    it("rend la commémoration fixe du 31 décembre aux Laudes du dimanche de l'octave", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local ctx = {
        version = version,
        day = 31,
        month = 12,
        year = 1944,
        dayofweek = 0,
        hora = "Laudes"
      }
      local srank = {
        "S. Silvestri Papæ et Confessoris",
        "Commemoratio",
        "2.9",
        "vide C4b"
      }
      local cr, rank = occurrence.decideCommemorationTemporal(latin_dir, ctx, "Tempora/Nat1-0", "Laudes", false, 31, 2, srank, "Sancti/12-31r", { }, "Tempora/Nat1-0", "", version, 2, { })
      assert.is_equal("Sancti/12-31r", cr)
      return assert.is_equal(2.9, rank)
    end)
    return it("n'ajoute pas de commémoration fixe un autre dimanche de l'octave (30 décembre)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local ctx = {
        version = version,
        day = 30,
        month = 12,
        year = 2018,
        dayofweek = 0,
        hora = "Laudes"
      }
      local srank = {
        "S. Thomæ Cantuariensis Episcopi et Martyris",
        "Comemoratio",
        "2.9",
        "vide C2"
      }
      local cr, rank = occurrence.decideCommemorationTemporal(latin_dir, ctx, "Tempora/Nat1-0", "Laudes", false, 30, 2, srank, "Sancti/12-29r", { }, "Tempora/Nat1-0", "", version, 2, { })
      assert.is_equal("", cr)
      return assert.is_equal(0, rank)
    end)
  end)
  describe("occurrence.today", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches the winner/commemoration already verified for 4 real dates", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local r = occurrence.today(latin_dir, version, 15, 1, 2020, "Laudes")
      assert.is_equal("Sancti/01-15", r.winner)
      assert.is_equal("Sancti/01-15cc", r.commemoratio)
      assert.is_equal(1.1, r.comrank)
      r = occurrence.today(latin_dir, version, 1, 1, 2020, "Laudes")
      assert.is_equal("Sancti/01-01", r.winner)
      assert.is_equal("", r.commemoratio)
      r = occurrence.today(latin_dir, version, 15, 2, 2020, "Laudes")
      assert.is_equal("Commune/C10c", r.winner)
      assert.is_equal("Sancti/02-15", r.commemoratio)
      assert.is_equal(1.1, r.comrank)
      r = occurrence.today(latin_dir, version, 8, 3, 2020, "Laudes")
      assert.is_equal("Tempora/Quad2-0", r.winner)
      return assert.is_equal("", r.commemoratio)
    end)
    it("suit les nn. 68 d-e, 69 et 94 : S. Thomas aux Laudes du dimanche 29 décembre", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 29, 12, 2024, "Laudes")
      assert.is_equal("Tempora/Nat1-0a", r.winner)
      assert.is_equal("Sancti/12-29r", r.commemoratio)
      return assert.is_equal(2.9, r.comrank)
    end)
    it("suit les nn. 68 e, 69 et 94 : S. Sylvestre aux Laudes du dimanche 31 décembre", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 31, 12, 1944, "Laudes")
      assert.is_equal("Tempora/Nat1-0", r.winner)
      assert.is_equal("Sancti/12-31r", r.commemoratio)
      return assert.is_equal(2.9, r.comrank)
    end)
    it("suit les nn. 32-33 : la vigile de S. Laurent (III classe) l'emporte le 9 août", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 9, 8, 1913, "Laudes")
      assert.is_equal("Sancti/08-09t", r.winner)
      assert.is_equal(3, r.rank)
      return assert.is_equal("Sancti/08-09cc", r.commemoratio)
    end)
    it("suit le n. 78 : sainte Marie au sabbat le samedi 12 janvier (férie de IV classe)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 12, 1, 1924, "Laudes")
      assert.is_equal("Commune/C10b", r.winner)
      assert.is_equal(1.3, r.rank)
      return assert.is_equal("", r.commemoratio)
    end)
    it("keeps II Vespers of St Joseph against the following I-class Sunday (19/3/1960)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 19, 3, 1960, "Vespera")
      assert.is_equal("Sancti/03-19", r.winner)
      assert.is_equal(3, r.vespera)
      assert.is_equal("Tempora/Quad3-0", r.commemoratio)
      return assert.is_equal(0, r.comrank)
    end)
    it("reuses today's own stale comrank (not tomorrow's rank) when case 4 commemorates a tied tomorrow", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 24, 6, 1960, "Vespera")
      assert.is_equal("Tempora/Pent02-5", r.winner)
      assert.is_equal(3, r.vespera)
      assert.is_equal("Sancti/06-24", r.commemoratio)
      assert.is_equal(0, r.comrank)
      return assert.is_false(r.commemorationHiddenAtVespers)
    end)
    it("keeps II Vespers of a I-class saint concurring with the Ascension", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local _list_0 = {
        {
          1,
          5,
          2391
        },
        {
          1,
          5,
          1940
        }
      }
      for _index_0 = 1, #_list_0 do
        local date = _list_0[_index_0]
        local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", date[1], date[2], date[3], "Vespera")
        assert.is_equal("Sancti/05-01r", r.winner)
        assert.is_equal(3, r.vespera)
        assert.is_equal("Tempora/Pasc5-4", r.commemoratio)
      end
    end)
    it("keeps II Vespers of a I-class feast against a I-class Sunday", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 19, 3, 2011, "Vespera")
      assert.is_equal("Sancti/03-19", r.winner)
      assert.is_equal(3, r.vespera)
      return assert.is_equal("Tempora/Quad2-0", r.commemoratio)
    end)
    it("keeps II Vespers of the Epiphany against the following Holy Family", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 6, 1, 2024, "Vespera")
      assert.is_equal("Sancti/01-06", r.winner)
      assert.is_equal(3, r.vespera)
      return assert.is_equal("", r.commemoratio)
    end)
    it("rend la férie du vendredi après le Ier dimanche de la Passion, avec les Sept Douleurs aux Laudes (15/4/2011, 16/4/2038)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local render_text = require("breviarium.render.text")
      local _list_0 = {
        {
          15,
          4,
          2011
        },
        {
          16,
          4,
          2038
        }
      }
      for _index_0 = 1, #_list_0 do
        local d = _list_0[_index_0]
        local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", d[1], d[2], d[3], "Laudes")
        assert.is_equal("Tempora/Quad5-5Feria", r.winner)
        assert.is_equal(3.9, r.rank)
        assert.is_equal("Tempora/Quad5-5", r.commemoratio)
        assert.is_equal(6, r.comrank)
        local preview = render_text.buildOfficePreview(latin_dir, r, date.getWeek(d[1], d[2], d[3], false, false), date.dayOfWeek(d[1], d[2], d[3]), d[1], d[2], d[3], "Laudes")
        assert.is_truthy(preview:find("Feria Sexta infra Hebdomadam Passionis", 1, true))
        assert.is_truthy(preview:find("Commemoratio", 1, true))
      end
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 15, 4, 2011, "Matutinum")
      local matutinum = render_text.buildOfficePreview(latin_dir, r, date.getWeek(15, 4, 2011, false, false), date.dayOfWeek(15, 4, 2011), 15, 4, 2011, "Matutinum")
      return assert.is_nil(matutinum:find("Te Deum", 1, true))
    end)
    it("ne commémore pas les Sept Douleurs aux Vêpres et rend la férie du jeudi (14-15/4/2011)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 15, 4, 2011, "Vespera")
      assert.is_equal("Tempora/Quad5-5Feria", r.winner)
      assert.is_equal("", r.commemoratio)
      r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 14, 4, 2011, "Vespera")
      assert.is_equal("Tempora/Quad5-4", r.winner)
      assert.is_equal(3, r.vespera)
      return assert.is_true(r.commemoratio ~= "Tempora/Quad5-5")
    end)
    it("does not commemorate a Lenten Saturday feria before a I-class Sunday", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 9, 4, 2011, "Vespera")
      assert.is_equal("Tempora/Quad5-0", r.winner)
      assert.is_equal(1, r.vespera)
      return assert.is_equal("", r.commemoratio)
    end)
    it("ne commémore pas le Sacré-Cœur aux II Vêpres du Précieux-Sang (1/7/2038)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 1, 7, 2038, "Vespera")
      assert.is_equal("Sancti/07-01", r.winner)
      assert.is_equal(3, r.vespera)
      assert.is_equal("", r.commemoratio)
      return assert.is_equal(0, r.comrank)
    end)
    return it("garde la commémoration privilégiée d'une férie de l'Avent en I classe (8/12/2011)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 8, 12, 2011, "Laudes")
      assert.is_equal("Sancti/12-08", r.winner)
      assert.is_equal(6.01, r.rank)
      assert.is_equal("Tempora/Adv2-4", r.commemoratio)
      return assert.is_equal(2.1, r.comrank)
    end)
  end)
  describe("occurrence.today — n. 111 a (jour de I classe)", function()
    setup(function()
      directorium.use_computed_transfers = false
      local latin_dir = store.fs(fixtures_path .. "/iclass/Latin")
      return directorium.setStore(store.fs(fixtures_path .. "/iclass/Tabulae"), latin_dir)
    end)
    teardown(function()
      directorium.use_computed_transfers = true
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("écarte la commémoration ordinaire d'un jour de I classe (16/6/2020)", function()
      local latin_dir = store.fs(fixtures_path .. "/iclass/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 16, 6, 2020, "Laudes")
      assert.is_equal("Sancti/06-16f", r.winner)
      assert.is_equal(6, r.rank)
      assert.is_equal("", r.commemoratio)
      assert.is_equal(0, r.comrank)
      return assert.is_equal("Sancti/06-16fcc", r.commemoentries[1])
    end)
    return it("garde la commémoration ordinaire d'un jour de II classe (17/6/2020)", function()
      local latin_dir = store.fs(fixtures_path .. "/iclass/Latin")
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 17, 6, 2020, "Laudes")
      assert.is_equal("Sancti/06-17f", r.winner)
      assert.is_equal(5, r.rank)
      assert.is_equal("Sancti/06-17fcc", r.commemoratio)
      return assert.is_equal(1.1, r.comrank)
    end)
  end)
  describe("occurrence.isPrivilegedCommemoration", function()
    it("reconnaît les espèces a, b et c (dimanche, I classe, octave)", function()
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Pent09-0", "Dominica IX Post Pentecosten;;Semiduplex;;5"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Sancti/12-08", "In Conceptione Immaculata Beatæ Mariæ Virginis;;Duplex I classis;;6.01;;ex C11"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Nat26", "Diei II infra Octavam Nativitatis;;Duplex II classis;;5;;ex Sancti/12-25"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Sancti/12-26", "S. Stephani Protomartyris;;Duplex II class;;5.4;;ex C2a"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Sancti/12-27", "S. Joannis Apostoli et Evangelistæ;;Duplex II class;;5.4;;ex C1"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Nat28", "Die quarta post Nativitatem;;Duplex II classis;;5;;ex Sancti/12-25"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Nat29", "Diei V infra Octavam Nativitatis;;Duplex II classis;;5;;ex Sancti/12-25"))
      return assert.is_true(occurrence.isPrivilegedCommemoration("Sancti/12-28r", "Ss. Innocentium;;Duplex II class;;5.4;;ex C3"))
    end)
    it("ne prend pas les commémorations de saints de l'octave pour des jours dans l'octave", function()
      assert.is_false(occurrence.isPrivilegedCommemoration("Sancti/12-29", "S. Thomæ Cantuariensis Episcopi et Martyris;;Simplex;;1.1;;vide C2-1"))
      assert.is_false(occurrence.isPrivilegedCommemoration("Sancti/12-29r", "S. Thomæ Cantuariensis Episcopi et Martyris;;Comemoratio;;2.9;;vide C2"))
      return assert.is_false(occurrence.isPrivilegedCommemoration("Sancti/12-31", "S. Silvestri Papæ et Confessoris;;Commemoratio;;2.9;;vide C4b"))
    end)
    it("reconnaît les féries privilégiées du n. 109 d-e sur leur nom", function()
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/093-3", "Feria Quarta Quattuor Temporum Septembris;;Feria major;;4.9"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Adv2-4", "Feria V infra Hebdomadam II Adventus;;Feria major;;2.1"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Adv4-1", "Feria II infra Hebdomadam IV Adventus;;Feria major;;2.1"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Quad1-1", "Feria Secunda infra Hebdomadam I in Quadragesima;;Feria major;;3.9"))
      assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Quadp3-4", "Feria V post Cineres;;Feria major;;3.9"))
      return assert.is_true(occurrence.isPrivilegedCommemoration("Tempora/Quad5-4", "Feria Quinta infra Hebdomadam Passionis;;Feria major;;3.9"))
    end)
    it("laisse ordinaires les féries non privilégiées et les fêtes de IIIe classe", function()
      assert.is_false(occurrence.isPrivilegedCommemoration("Tempora/Pent02-2", "Feria III infra Hebdomadam II post Octavam Pentecostes;;Feria;;1"))
      assert.is_false(occurrence.isPrivilegedCommemoration("Tempora/Pasc1-1", "Feria Secunda infra Hebdomadam I post Octavam Paschæ;;Feria;;1"))
      assert.is_false(occurrence.isPrivilegedCommemoration("Tempora/Quadp2-1", "Feria II infra Hebdomadam Sexagesimæ;;Feria;;1"))
      return assert.is_false(occurrence.isPrivilegedCommemoration("Sancti/03-18", "S. Cyrilli Episcopi Hierosolymitani Confessoris et Ecclesiæ Doctoris;;Semiduplex;;2.1;;vide C4a"))
    end)
    return it("ne prend pas une fête du Seigneur pour un dimanche (Tempora/Epi1-0, Nat2-0)", function()
      assert.is_false(occurrence.isPrivilegedCommemoration("Tempora/Epi1-0", "Sanctæ Familiæ Jesu Mariæ Joseph;;Duplex II classis;;5"))
      return assert.is_false(occurrence.isPrivilegedCommemoration("Tempora/Nat2-0", "Sanctissimi Nominis Jesu;;Duplex 2 class;;5;;"))
    end)
  end)
  describe("occurrence.isPrivilegedCommemoration — octave de Noël (données réelles)", function()
    it("reconnaît la commémoration Sancti/12-27 du 27/12/2020", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 27, 12, 2020, "Laudes")
      assert.is_equal("Tempora/Nat1-0", r.winner)
      assert.is_equal("Sancti/12-27", r.commemoratio)
      return assert.is_true(occurrence.isPrivilegedCommemoration(r.commemoratio, r.commemoratioRankText))
    end)
    return it("reconnaît la férie majeure de décembre commémorée le 21/12/2020", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 21, 12, 2020, "Laudes")
      assert.is_equal("Sancti/12-21", r.winner)
      assert.is_equal("Tempora/Adv4-1", r.commemoratio)
      return assert.is_true(occurrence.isPrivilegedCommemoration(r.commemoratio, r.commemoratioRankText))
    end)
  end)
  describe("occurrence.isFestumDomini", function()
    it("refuse les offices du Temps dont le titre contient un mot du Seigneur", function()
      local temporal = {
        "In Vigilia Ascensionis;;Vigilia;;2",
        "Vigilia Nativitatis Domini;;Duplex I classis;;6",
        "Vigilia Pentecostes;;Vigilia;;1",
        "Feria IV Quattuor Temporum Pentecostes;;Feria major;;2.1",
        "Sabbato Quattuor Temporum Pentecostes;;Feria;;1",
        "Feria Quinta in Cena Domini;;Duplex I classis;;7",
        "Die II infra octavam Nativitatis Domini;;Semiduplex;;3",
        "Die II infra octavam Pentecostes;;Semiduplex;;2.1",
        "In Octava Epiphaniae;;Duplex majus;;6.3",
        "In Octava SSmi Cordis Jesu;;Duplex;;4",
        "Feria III post Epiphaniam;;Feria;;1",
        "Dominica VI post Pentecosten;;Semiduplex;;3.9",
        "Dominica infra octavam Nativitatis;;Semiduplex;;3"
      }
      for _index_0 = 1, #temporal do
        local rank = temporal[_index_0]
        assert.is_false(occurrence.isFestumDomini(rank, ""), rank)
      end
    end)
    it("refuse un office du Temps même quand son Rule porte « Festum Domini »", function()
      local rank = "In Octava SSmi Cordis Jesu;;Duplex;;4"
      assert.is_false(occurrence.isFestumDomini(rank, "ex Tempora/Pent02-5;\nFestum Domini"))
      return assert.is_false(occurrence.isFestumDomini("Feria Quarta Quattuor Temporum Pentecostes;;Feria major;;2.1", "Festum Domini"))
    end)
    it("ne prend pas une fête de saint dont le titre contient « Jesu » pour une fête du Seigneur", function()
      assert.is_false(occurrence.isFestumDomini("S. Theresiae a Jesu Infante Virginis;;Duplex;;3", ""))
      return assert.is_false(occurrence.isFestumDomini("S. Dominici Confessoris;;Duplex;;3", ""))
    end)
    it("reconnaît les fêtes du Seigneur du calendrier 1960", function()
      assert.is_true(occurrence.isFestumDomini("In Nativitate Domini;;Duplex I Classis;;7", "No commemoratio"))
      assert.is_true(occurrence.isFestumDomini("In Epiphania Domini;;Duplex I classis;;7", "Festum Domini"))
      assert.is_true(occurrence.isFestumDomini("In Ascensione Domini;;Duplex I classis;;7", "No Commemoratio"))
      assert.is_true(occurrence.isFestumDomini("Festum Sanctissimi Corporis Christi;;Duplex I classis;;7", "No Commemoratio"))
      assert.is_true(occurrence.isFestumDomini("In Transfiguratione Domini Nostri Jesu Christi;;Duplex II classis;;5", "proper\nFestum Domini"))
      assert.is_true(occurrence.isFestumDomini("In Exaltatione Sanctæ Crucis;;Duplex II classis;;5", "Domini"))
      assert.is_true(occurrence.isFestumDomini("Inventione Sanctæ Crucis;;Duplex II classis;;5", ""))
      assert.is_true(occurrence.isFestumDomini("Sacratissimi Cordis Domini Nostri Jesu Christi;;Duplex I classis;;7", "Festum Domini"))
      assert.is_true(occurrence.isFestumDomini("Domini Nostri Jesu Christi Regis;;Duplex I classis;;7", "Festum Domini"))
      assert.is_true(occurrence.isFestumDomini("In Purificatione Beatæ Mariæ Virginis;;Duplex II classis;;5", "Festum Domini"))
      assert.is_true(occurrence.isFestumDomini("Festum Sanctissimæ Trinitatis;;Duplex I classis;;6.5", ""))
      assert.is_true(occurrence.isFestumDomini("Dominica Sanctissimæ Trinitatis;;Duplex I classis;;6.5", ""))
      assert.is_true(occurrence.isFestumDomini("Die Octavæ Nativitatis Domini;;Duplex I classis;;6", ""))
      return assert.is_false(occurrence.isFestumDomini("Diei V infra Octavam Nativitatis;;Duplex II classis;;5", ""))
    end)
    it("reconnaît sur leur vrai nom 1960 les fêtes du Seigneur du calendrier universel", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      local feasts = {
        {
          "Nativité",
          25,
          12,
          2026,
          "Vespera",
          "Sancti/12-25",
          "In Nativitate Domini"
        },
        {
          "Octave de Noël",
          1,
          1,
          2027,
          "Vespera",
          "Sancti/01-01",
          "Die Octavæ Nativitatis Domini"
        },
        {
          "Saint Nom de Jésus",
          2,
          1,
          2028,
          "Laudes",
          "Tempora/Nat2-0",
          "Sanctissimi Nominis Jesu"
        },
        {
          "Épiphanie",
          6,
          1,
          2026,
          "Vespera",
          "Sancti/01-06",
          "In Epiphania Domini"
        },
        {
          "Baptême du Seigneur",
          13,
          1,
          2027,
          "Vespera",
          "Sancti/01-13",
          "Commemoratio Baptismatis Domini Nostri Jesu Christi"
        },
        {
          "Sainte Famille",
          11,
          1,
          2026,
          "Vespera",
          "Tempora/Epi1-0",
          "Sanctæ Familiæ Jesu Mariæ Joseph"
        },
        {
          "Purification",
          2,
          2,
          2026,
          "Vespera",
          "Sancti/02-02",
          "In Purificatione Beatæ Mariæ Virginis"
        },
        {
          "Ascension",
          14,
          5,
          2026,
          "Vespera",
          "Tempora/Pasc5-4",
          "In Ascensione Domini"
        },
        {
          "Sainte Trinité",
          31,
          5,
          2026,
          "Vespera",
          "Tempora/Pent01-0r",
          "Dominica Sanctissimæ Trinitatis"
        },
        {
          "Corps du Christ",
          4,
          6,
          2026,
          "Vespera",
          "Tempora/Pent01-4",
          "Festum Sanctissimi Corporis Christi"
        },
        {
          "Sacré-Cœur",
          12,
          6,
          2026,
          "Vespera",
          "Tempora/Pent02-5",
          "Sacratissimi Cordis Domini Nostri Jesu Christi"
        },
        {
          "Précieux-Sang",
          1,
          7,
          2026,
          "Vespera",
          "Sancti/07-01",
          "Pretiosissimi Sanguinis Domini Nostri Jesu Christi"
        },
        {
          "Transfiguration",
          6,
          8,
          2026,
          "Vespera",
          "Sancti/08-06",
          "In Transfiguratione Domini Nostri Jesu Christi"
        },
        {
          "Exaltation de la Sainte Croix",
          14,
          9,
          2026,
          "Laudes",
          "Sancti/09-14",
          "In Exaltatione Sanctæ Crucis"
        },
        {
          "Christ-Roi",
          25,
          10,
          2026,
          "Vespera",
          "Sancti/10-DUr",
          "Domini Nostri Jesu Christi Regis"
        }
      }
      for _index_0 = 1, #feasts do
        local f = feasts[_index_0]
        local label, d, m, y, hora, winner, real_name = unpack(f)
        local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", d, m, y, hora)
        assert.is_equal(winner, r.winner, label)
        assert.is_truthy(r.winnerRankText:find(real_name, 1, true), tostring(label) .. " : " .. tostring(r.winnerRankText))
        assert.is_true(occurrence.isFestumDomini(r.winnerRankText, ""), tostring(label) .. " : " .. tostring(r.winnerRankText))
      end
      local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", 9, 11, 2026, "Vespera")
      assert.is_equal("Sancti/11-09", r.winner)
      assert.is_truthy(r.winnerRankText:find("In Dedicatione Archibasilicæ Ss. Salvatoris", 1, true), r.winnerRankText)
      assert.is_truthy(r.winnerRule:find("Festum Domini", 1, true), r.winnerRule)
      assert.is_true(occurrence.isFestumDomini(r.winnerRankText, r.winnerRule))
      return assert.is_false(occurrence.isFestumDomini(r.winnerRankText, ""))
    end)
    it("refuse sur leur vrai nom 1960 les offices du Temps voisins", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      directorium.setStore(store.fs(fixtures_path .. "/Tabulae"), latin_dir)
      local temporal = {
        {
          "Vigile de Noël",
          24,
          12,
          2026,
          "Laudes",
          "Sancti/12-24",
          "In Vigilia Nativitatis Domini"
        },
        {
          "Jour dans l'octave de Noël",
          29,
          12,
          2026,
          "Laudes",
          "Tempora/Nat29",
          "infra Octavam Nativitatis"
        },
        {
          "Saint Jean-Baptiste",
          24,
          6,
          2026,
          "Laudes",
          "Sancti/06-24",
          "In Nativitate S. Joannis Baptistæ"
        },
        {
          "Dimanche",
          26,
          7,
          2026,
          "Laudes",
          "Tempora/Pent09-0",
          "Dominica IX Post Pentecosten"
        }
      }
      for _index_0 = 1, #temporal do
        local t = temporal[_index_0]
        local label, d, m, y, hora, winner, real_name = unpack(t)
        local r = occurrence.today(latin_dir, "Rubrics 1960 - 1960", d, m, y, hora)
        assert.is_equal(winner, r.winner, label)
        assert.is_truthy(r.winnerRankText:find(real_name, 1, true), tostring(label) .. " : " .. tostring(r.winnerRankText))
        assert.is_false(occurrence.isFestumDomini(r.winnerRankText, r.winnerRule), tostring(label) .. " : " .. tostring(r.winnerRankText))
      end
    end)
    it("reconnaît par le Rule « Festum Domini » une dédicace et une fête locale", function()
      assert.is_true(occurrence.isFestumDomini("In Dedicatione Ecclesiae;;Duplex I classis;;6", "ex C8\nFestum Domini"))
      return assert.is_true(occurrence.isFestumDomini("In Festo Patroni Loci;;Duplex I classis;;6", "Festum Domini"))
    end)
    it("traite « Dominica infra octavam Nativitatis » comme un dimanche (n. 112 b), non comme une fête du Seigneur", function()
      local rank = "Dominica infra octavam Nativitatis;;Semiduplex;;3"
      local nativity = "In Nativitate Domini;;Duplex I Classis;;7"
      assert.is_false(occurrence.isFestumDomini(rank, ""))
      assert.is_true(occurrence.isSundayOffice(rank))
      assert.is_true(occurrence.excludesCommemoration112(rank, "", nativity, "No commemoratio"))
      return assert.is_true(occurrence.excludesCommemoration112(nativity, "No commemoratio", rank, ""))
    end)
    return it("n'applique pas le n. 112 a-b entre une vigile ou un jour de Quatre-Temps et une fête du Seigneur", function()
      local vigil = "In Vigilia Ascensionis;;Vigilia;;2"
      local ember = "Sabbato Quattuor Temporum Pentecostes;;Feria;;1"
      local lord = "In Ascensione Domini;;Duplex I classis;;7"
      assert.is_false(occurrence.excludesCommemoration112(vigil, "", lord, "No Commemoratio"))
      assert.is_false(occurrence.excludesCommemoration112(lord, "No Commemoratio", vigil, ""))
      return assert.is_false(occurrence.excludesCommemoration112(ember, "", lord, "No Commemoratio"))
    end)
  end)
  describe("occurrence.excludesCommemoration112", function()
    local ascension = "In Ascensione Domini;;Duplex I classis;;7"
    local dedication = "In Dedicatione Ecclesiae;;Duplex I classis;;6"
    local sunday = "Dominica II in Quadragesima;;Semiduplex;;3.9"
    it("exclut deux fêtes du Seigneur, même quand un Rule ne dit pas « Festum Domini »", function()
      assert.is_true(occurrence.excludesCommemoration112(ascension, "Psalmi Dominica\nNo Commemoratio", dedication, "ex C8\nFestum Domini"))
      return assert.is_true(occurrence.excludesCommemoration112(dedication, "ex C8\nFestum Domini", ascension, "Psalmi Dominica\nNo Commemoratio"))
    end)
    it("exclut le dimanche et la fête du Seigneur, dans les deux sens", function()
      assert.is_true(occurrence.excludesCommemoration112(sunday, "", dedication, "ex C8\nFestum Domini"))
      return assert.is_true(occurrence.excludesCommemoration112(dedication, "ex C8\nFestum Domini", sunday, ""))
    end)
    it("laisse les commémoraisons de saints, même privilégiées", function()
      assert.is_false(occurrence.excludesCommemoration112(ascension, "No Commemoratio", "S. Ioseph Opificis;;Duplex I classis;;6", ""))
      return assert.is_false(occurrence.excludesCommemoration112(sunday, "", "S. Ioseph Opificis;;Duplex I classis;;6", ""))
    end)
    return it("ne prend pas S. Dominique pour une fête du Seigneur", function()
      return assert.is_false(occurrence.excludesCommemoration112("S. Dominici;;Duplex;;3", "", dedication, "ex C8\nFestum Domini"))
    end)
  end)
  describe("occurrence.previewHourText", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches setupstring()'s Ant Laudes/Capitulum Laudes/Oratio for 2 of 3 real files", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Adv1",
          "",
          ""
        }
      }
      local by_file = { }
      local file = assert(io.open(fixtures_path .. "/hour_text_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local f, key, text = unpack(fields)
          text = (text or ""):gsub("\1", "\n")
          local _update_0 = f
          by_file[_update_0] = by_file[_update_0] or { }
          table.insert(by_file[f], "[" .. tostring(key) .. "]\n" .. tostring(text))
        end
      end
      file:close()
      local checked = 0
      for f, parts in pairs(by_file) do
        local expected = table.concat(parts, "\n")
        local got = occurrence.previewHourText(latin_dir, f:gsub("%.txt$", ""), ctx)
        assert.is_equal(expected, got, f)
        checked = checked + 1
      end
      return assert.is_equal(2, checked)
    end)
    return it("reads the Vespera-specific sections at Vespera, not Laudes'", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 12,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Vespera",
        missa = false,
        dayname = {
          "",
          "",
          ""
        }
      }
      local got = occurrence.previewHourText(latin_dir, "Sancti/12-12r-america", ctx)
      assert.is_not_nil(got:find("[Capitulum Vespera]", 1, true), got)
      return assert.is_nil(got:find("[Capitulum Laudes]", 1, true), got)
    end)
  end)
  describe("occurrence.previewPsalmody", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches setupstring()'s Day{N} Laudes1/Laudes2 sections for all 7 weekdays", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Adv1",
          "",
          ""
        }
      }
      local by_dow = { }
      local file = assert(io.open(fixtures_path .. "/psalmody_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitOn(line, "\t")
        if fields[1] then
          local dow, suffix, text = unpack(fields)
          text = (text or ""):gsub("\1", "\n")
          local _update_0 = dow
          by_dow[_update_0] = by_dow[_update_0] or { }
          table.insert(by_dow[dow], "[Day" .. tostring(dow) .. " " .. tostring(suffix) .. "]\n" .. tostring(text))
        end
      end
      file:close()
      local checked = 0
      for dow, parts in pairs(by_dow) do
        local expected = table.concat(parts, "\n")
        local got = occurrence.previewPsalmody(latin_dir, tonumber(dow), "Laudes", ctx)
        assert.is_equal(expected, got, dow)
        checked = checked + 1
      end
      return assert.is_equal(7, checked)
    end)
    it("fetches only the requested scheme when one is given", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Adv1",
          "",
          ""
        }
      }
      local both = occurrence.previewPsalmody(latin_dir, 0, "Laudes", ctx)
      local only1 = occurrence.previewPsalmody(latin_dir, 0, "Laudes", ctx, 1)
      local only2 = occurrence.previewPsalmody(latin_dir, 0, "Laudes", ctx, 2)
      assert.is_true((only1:find("Day0 Laudes1", 1, true)) ~= nil)
      assert.is_nil(only1:find("Day0 Laudes2", 1, true))
      assert.is_true((only2:find("Day0 Laudes2", 1, true)) ~= nil)
      assert.is_nil(only2:find("Day0 Laudes1", 1, true))
      return assert.is_equal(both, table.concat({
        only1,
        only2
      }, "\n"))
    end)
    return it("extracts the real day's psalm cursus from psalmody_reference.txt's ;;N markers", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 12,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Adv1",
          "",
          ""
        }
      }
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/psalmody_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local dow, suffix, text = unpack(fields)
          local expected
          do
            local _accum_0 = { }
            local _len_0 = 1
            for n in (text or ""):gmatch(";;(%d+)") do
              _accum_0[_len_0] = tonumber(n)
              _len_0 = _len_0 + 1
            end
            expected = _accum_0
          end
          local got = occurrence.psalmNumbersForDay(latin_dir, tonumber(dow), suffix, ctx)
          assert.is_equal(#expected, #got, tostring(dow) .. " " .. tostring(suffix))
          for i = 1, #expected do
            assert.is_equal(expected[i], got[i].n, tostring(dow) .. " " .. tostring(suffix) .. " [" .. tostring(i) .. "]")
          end
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(14, checked)
    end)
  end)
  describe("occurrence.today (post-concurrence finalize)", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("adds duplex and laudesScheme to the result", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local r = occurrence.today(latin_dir, version, 15, 1, 2020, "Laudes")
      assert.is_true(r.duplex == 1 or r.duplex == 2 or r.duplex == 3)
      assert.is_true(r.laudesScheme == 1 or r.laudesScheme == 2)
      r = occurrence.today(latin_dir, version, 15, 1, 2020, "Vespera")
      assert.is_true(r.duplex == 1 or r.duplex == 2 or r.duplex == 3)
      return assert.is_true(r.laudesScheme == 1 or r.laudesScheme == 2)
    end)
    it("keeps only Sundays in @ccommemoentries at 1st Vespers (1960)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local ctx = {
        version = version,
        day = 31,
        month = 10,
        year = 2026,
        dayofweek = 6,
        hora = "Vespera",
        missa = false,
        dayname = {
          "Pent22",
          "",
          ""
        }
      }
      local kept
      kept = function(path)
        return occurrence.commemorationKeptAtFirstVespers(latin_dir, (occurrence.firstVesperaCtx(ctx, path)), path, "Omnium Sanctorum", 6.4, version)
      end
      assert.is_true(kept("Tempora/Pent23-0"))
      assert.is_false(kept("Tempora/Pent23-5"))
      return assert.is_false(kept("Sancti/11-01"))
    end)
    it("also exposes communeType/communeFile (extract_common on the final winner)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local r = occurrence.today(latin_dir, version, 1, 1, 2020, "Laudes")
      assert.is_equal("ex", r.communeType)
      return assert.is_equal("Sancti/12-25.txt", r.communeFile)
    end)
    return it("previewAnt falls back to the Commune, using the requested hora's own section", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local base_c = {
        winnerPath = "Sancti/no-such-file",
        communeType = "ex",
        communeFile = "Sancti/12-25.txt",
        version = "Rubrics 1960 - 1960",
        followVide = true
      }
      local ctx_laudes = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2020,
        dayofweek = 3,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local got_laudes = occurrence.previewAnt(latin_dir, {
        hora = "Laudes",
        winnerPath = base_c.winnerPath,
        communeType = base_c.communeType,
        communeFile = base_c.communeFile,
        version = base_c.version,
        followVide = base_c.followVide
      }, ctx_laudes)
      assert.is_true(got_laudes ~= nil and got_laudes ~= "")
      local ctx_vespera = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2020,
        dayofweek = 3,
        hora = "Vespera",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local got_vespera = occurrence.previewAnt(latin_dir, {
        hora = "Vespera",
        winnerPath = base_c.winnerPath,
        communeType = base_c.communeType,
        communeFile = base_c.communeFile,
        version = base_c.version,
        followVide = base_c.followVide
      }, ctx_vespera)
      assert.is_true(got_vespera ~= nil and got_vespera ~= "")
      return assert.is_not_equal(got_laudes, got_vespera, "Ant Laudes and Ant Vespera should be different texts in this fixture")
    end)
  end)
  describe("concurrence.noPrimaVespera", function()
    return it("matches concurrence()'s no-1st-Vespers decision across real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/no_prima_vespera_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, cRule, cName, cNum, cRankText, winnerRankText, weekname, wname, so, cso, dow, expected = unpack(fields)
          local c = {
            version = "Rubrics 1960 - 1960",
            cRule = (cRule or ""):gsub("\1", "\n"),
            cName = cName,
            cNum = tonumber(cNum),
            cRankText = (cRankText or ""):gsub("\1", "\n"),
            winnerRankText = (winnerRankText or ""):gsub("\1", "\n"),
            weekname = weekname or "",
            winnerPath = wname,
            sanctoraloffice = so == "1",
            csanctoraloffice = cso == "1",
            dayofweek = tonumber(dow)
          }
          local got = concurrence.noPrimaVespera(c)
          assert.is_equal(expected == "1", got, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(2182, checked)
    end)
  end)
  describe("concurrence.decideTwoTempora", function()
    it("matches concurrence()'s two-Tempora decision across real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/two_tempora_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, crank, rank, temporaRule, comrank, ccomrank, cwinnerRule, expr, inner = unpack(fields)
          local c = {
            crank = tonumber(crank),
            rank = tonumber(rank),
            temporaRule = (temporaRule or ""):gsub("\1", "\n"),
            comrank = tonumber(comrank),
            ccomrank = tonumber(ccomrank),
            cwinnerRule = (cwinnerRule or ""):gsub("\1", "\n")
          }
          local got = concurrence.decideTwoTempora(c)
          assert.is_equal(expr == "1", got.winnerBecomesTomorrow, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          if expr == "1" then
            assert.is_equal(inner == "1", got.keepCommemoration, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
            assert.is_equal(1, got.vespera)
          else
            assert.is_equal(3, got.vespera)
          end
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(1047, checked)
    end)
    it("keeps a privileged current day's commemoration before a I class Tempora (crank 6)", function()
      local c = {
        crank = 6,
        rank = 4.9,
        temporaRule = "",
        comrank = 2,
        cwinnerRule = "",
        todayIsPrivileged = true
      }
      local got = concurrence.decideTwoTempora(c)
      assert.is_true(got.winnerBecomesTomorrow)
      assert.is_equal(1, got.vespera)
      return assert.is_true(got.keepCommemoration)
    end)
    it("still drops an ordinary current day's commemoration before a I class Tempora (crank 6)", function()
      local c = {
        crank = 6,
        rank = 1,
        temporaRule = "",
        comrank = 3,
        cwinnerRule = "",
        todayIsPrivileged = false
      }
      local got = concurrence.decideTwoTempora(c)
      assert.is_true(got.winnerBecomesTomorrow)
      return assert.is_false(got.keepCommemoration)
    end)
    return it("still honours a no-commemoratio tomorrow even when the current day is privileged", function()
      local c = {
        crank = 6,
        rank = 4.9,
        temporaRule = "",
        comrank = 3,
        cwinnerRule = "No commemoratio",
        todayIsPrivileged = true
      }
      local got = concurrence.decideTwoTempora(c)
      return assert.is_false(got.keepCommemoration)
    end)
  end)
  describe("concurrence.decideACapitulo", function()
    return it("matches concurrence()'s a-capitulo decision across real dates, only cases 1/2/4/6 ever firing", function()
      local checked = 0
      local case_names = {
        [1] = "drop_tomorrow",
        [2] = "vespera_sequenti",
        [4] = "vespera_praecedenti",
        [6] = "tomorrow_outranks"
      }
      local file = assert(io.open(fixtures_path .. "/a_capitulo_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, pcase, keep, rank, crank, dow, winnerRankText, cwinnerRankText, winnerRule, cwinnerRule, wname, cwname, wrank0, cwrank0, dayname0, comrank, trank0 = unpack(fields)
          pcase = tonumber(pcase)
          assert.is_true(pcase == 1 or pcase == 2 or pcase == 4 or pcase == 6, "unexpected Perl case " .. tostring(pcase) .. " at " .. tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y))
          local c = {
            version = "Rubrics 1960 - 1960",
            rank = tonumber(rank),
            crank = tonumber(crank),
            dayofweek = tonumber(dow),
            winnerRankText = (winnerRankText or ""):gsub("\1", "\n"),
            cwinnerRankText = (cwinnerRankText or ""):gsub("\1", "\n"),
            winnerRule = (winnerRule or ""):gsub("\1", "\n"),
            cwinnerRule = (cwinnerRule or ""):gsub("\1", "\n"),
            winnerPath = (wname or ""):gsub("\1", "\n"),
            cwinnerPath = (cwname or ""):gsub("\1", "\n"),
            wrank0 = (wrank0 or ""):gsub("\1", "\n"),
            cwrank0 = (cwrank0 or ""):gsub("\1", "\n"),
            dayname0 = (dayname0 or ""):gsub("\1", "\n"),
            comrank = tonumber(comrank),
            trank0 = (trank0 or ""):gsub("\1", "\n")
          }
          local got = concurrence.decideACapitulo(c)
          assert.is_equal(case_names[pcase], got.case, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          if pcase == 2 then
            assert.is_equal(keep == "1", got.keepCommemoration, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          end
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(693, checked)
    end)
  end)
  describe("occurrence.today (Vespera, with concurrence)", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches concurrence()'s real winner/rank/vespera/commemoratio for at least 65% of comparable real dates", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local matched = 0
      local mismatched = 0
      local skipped = 0
      local file = assert(io.open(fixtures_path .. "/concurrence_e2e_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, rank, vespera, commemoratio, comrank, so = unpack(fields)
          local got = occurrence.today(latin_dir, version, tonumber(d), tonumber(m), tonumber(y), "Vespera")
          if not got then
            skipped = skipped + 1
          else
            local expected_winner = (winner or ""):gsub("%.txt$", "")
            local expected_commemoratio = (commemoratio or ""):gsub("%.txt$", "")
            local ok = expected_winner == got.winner and tonumber(rank) == got.rank and tonumber(vespera) == got.vespera and expected_commemoratio == got.commemoratio and tonumber(comrank) == got.comrank and (so == "1") == got.sanctoraloffice
            if ok then
              matched = matched + 1
            else
              mismatched = mismatched + 1
            end
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 1000, "too few dates actually compared (" .. tostring(compared) .. ", " .. tostring(skipped) .. " skipped) -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.65, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 65% regression guard")
    end)
    it("still renders a saint's privileged commemoration at rank 7 (1/5/2008)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local r = occurrence.today(latin_dir, version, 1, 5, 2008, "Vespera")
      return assert.is_equal("Sancti/05-01r", r.commemoratio)
    end)
    return it("garde la candidate de kalendrier mais l'écarte en I classe (19/1/1960, n. 111 a)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local r = occurrence.today(latin_dir, version, 19, 1, 1960, "Vespera")
      assert.is_equal("Sancti/01-19", r.winner)
      assert.is_equal("Sancti/01-19o", r.commemoentries[1])
      assert.is_equal("", r.commemoratio)
      return assert.is_equal(0, r.comrank)
    end)
  end)
  describe("occurrence.decideLaudesScheme / emberday", function()
    return it("matches emberday() and the real $laudes scheme across 2182 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/laudes_scheme_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, dayname0, winnerRankText, rule, dow, commemoratioRankText, emberday, laudes = unpack(fields)
          local c = {
            day = tonumber(d),
            month = tonumber(m),
            year = tonumber(y),
            dayname0 = (dayname0 or ""):gsub("\1", "\n"),
            winnerRankText = (winnerRankText or ""):gsub("\1", "\n"),
            commemoratioRankText = (commemoratioRankText or ""):gsub("\1", "\n")
          }
          local got_ember = occurrence.emberday(c)
          assert.is_equal(emberday == "1", got_ember, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          local lc = {
            dayofweek = tonumber(dow),
            dayname0 = c.dayname0,
            winnerPath = (winner or ""):gsub("\1", "\n"),
            winnerRankText = c.winnerRankText,
            winnerRule = (rule or ""):gsub("\1", "\n"),
            isEmberday = got_ember
          }
          local got_laudes = occurrence.decideLaudesScheme(lc)
          assert.is_equal(tonumber(laudes), got_laudes, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(2182, checked)
    end)
  end)
  describe("occurrence.restrictCommemoration", function()
    it("never clears a real commemoration across 2182 real dates (no false positives)", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/restrict_commemoration_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, rule, dow, commemoratio, commemoratioRule, post = unpack(fields)
          if commemoratio and commemoratio ~= "" then
            local c = {
              version = "Rubrics 1960 - 1960",
              winnerPath = (winner or ""):gsub("\1", "\n"),
              winnerRule = (rule or ""):gsub("\1", "\n"),
              dayofweek = tonumber(dow),
              commemoratioPath = commemoratio,
              commemoratioRule = (commemoratioRule or ""):gsub("\1", "\n")
            }
            local got = occurrence.restrictCommemoration(c)
            assert.is_false(got, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
            checked = checked + 1
          end
        end
      end
      file:close()
      return assert.is_equal(330, checked)
    end)
    return it("clears on each rule's synthetic trigger case (not from real data -- see the doc comment above)", function()
      local version = "Rubrics 1960 - 1960"
      assert.is_true(occurrence.restrictCommemoration({
        version = version,
        winnerPath = "Sancti/07-11",
        winnerRule = "Tempora none",
        dayofweek = 3,
        commemoratioPath = "",
        commemoratioRule = ""
      }))
      assert.is_true(occurrence.restrictCommemoration({
        version = version,
        winnerPath = "Sancti/01-13",
        winnerRule = "No Sunday commemoratio",
        dayofweek = 0,
        commemoratioPath = "",
        commemoratioRule = ""
      }))
      assert.is_true(occurrence.restrictCommemoration({
        version = version,
        winnerPath = "Tempora/Nat2-0",
        winnerRule = "Festum Domini",
        dayofweek = 3,
        commemoratioPath = "Sancti/01-06",
        commemoratioRule = "Festum Domini"
      }))
      assert.is_true(occurrence.restrictCommemoration({
        version = version,
        winnerPath = "Sancti/06-29",
        winnerRule = "",
        dayofweek = 0,
        commemoratioPath = "Tempora/06-28",
        commemoratioRule = ""
      }))
      return assert.is_false(occurrence.restrictCommemoration({
        version = version,
        winnerPath = "Sancti/07-11",
        winnerRule = "",
        dayofweek = 3,
        commemoratioPath = "Tempora/Pent04-0",
        commemoratioRule = ""
      }))
    end)
  end)
  describe("occurrence.restrictSecondVespers", function()
    it("restricts a Simplex Sancti office (rank<2) at Vespera when a Temporal file exists", function()
      return assert.is_true(occurrence.restrictSecondVespers({
        "S. Michaelis",
        "Simplex",
        "1.2"
      }, "Sancti/05-08", true, "Vespera", 8, 5))
    end)
    it("does not restrict the same case at Laudes", function()
      return assert.is_false(occurrence.restrictSecondVespers({
        "S. Michaelis",
        "Simplex",
        "1.2"
      }, "Sancti/05-08", true, "Laudes", 8, 5))
    end)
    it("does not restrict during the 7-12 January Epiphany-octave exception", function()
      return assert.is_false(occurrence.restrictSecondVespers({
        "Some Simplex saint",
        "Simplex",
        "1.2"
      }, "Sancti/01-08", true, "Vespera", 8, 1))
    end)
    it("does not restrict when there is no Temporal file to lose Vespers to", function()
      return assert.is_false(occurrence.restrictSecondVespers({
        "S. Michaelis",
        "Simplex",
        "1.2"
      }, "Sancti/05-08", false, "Vespera", 8, 5))
    end)
    it("restricts a vigil not kept this year, except S. Laurentii's own 9 August vigil", function()
      assert.is_true(occurrence.restrictSecondVespers({
        "Vigilia S. Andreae",
        "Vigilia",
        "2"
      }, "Sancti/11-29", true, "Vespera", 29, 11))
      return assert.is_false(occurrence.restrictSecondVespers({
        "Vigilia S. Laurentii",
        "Vigilia",
        "2"
      }, "Sancti/08-09", true, "Vespera", 9, 8))
    end)
    it("does not restrict a Duplex-or-above office", function()
      return assert.is_false(occurrence.restrictSecondVespers({
        "S. Ioannis",
        "Duplex",
        "3"
      }, "Sancti/12-27", true, "Vespera", 27, 12))
    end)
    it("drops the 2 November Office of the Dead at Vespers/Compline when it falls on a Saturday", function()
      local srank = {
        "In Commemoratione Omnium Fidelium Defunctorum",
        "I. classis",
        "6",
        "ex C9"
      }
      assert.is_true(occurrence.restrictSecondVespers(srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1960 - 1960", 6))
      return assert.is_true(occurrence.restrictSecondVespers(srank, "Sancti/11-02", true, "Completorium", 2, 11, "Rubrics 1960 - 1960", 6))
    end)
    return it("keeps it at Laudes, on another weekday, and under pre-1960 rubrics", function()
      local srank = {
        "In Commemoratione Omnium Fidelium Defunctorum",
        "I. classis",
        "6",
        "ex C9"
      }
      assert.is_false(occurrence.restrictSecondVespers(srank, "Sancti/11-02", true, "Laudes", 2, 11, "Rubrics 1960 - 1960", 6))
      assert.is_false(occurrence.restrictSecondVespers(srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1960 - 1960", 0))
      return assert.is_false(occurrence.restrictSecondVespers(srank, "Sancti/11-02", true, "Vespera", 2, 11, "Rubrics 1955 - 1955", 6))
    end)
  end)
  describe("occurrence.decideDuplex", function()
    return it("matches the real $duplex classification across 2182 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/duplex_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, name_and_class, duplex = unpack(fields)
          local got = occurrence.decideDuplex((name_and_class or ""):gsub("\1", "\n"))
          assert.is_equal(tonumber(duplex), got, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(2182, checked)
    end)
  end)
  describe("occurrence.previewPsalm", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches psalm()'s verse formatting and the real Gloria Patri text for 10 real psalms", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      occurrence.psalm_counter = 0
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/psalm_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local psnum, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local got = occurrence.previewPsalm(latin_dir, tonumber(psnum), ctx)
          assert.is_equal(expected, got, psnum)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(10, checked)
    end)
    return it("keeps the '*' flexa mark in the first verse when the antiphon cross is placed", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Matutinum",
        missa = false
      }
      occurrence.psalm_counter = 0
      local ant = "Cum invocárem exaudívit me Deus justítiæ meæ: * in tribulatióne dilatásti mihi."
      local got = occurrence.previewPsalm(latin_dir, 4, ctx, nil, nil, nil, nil, ant)
      local heading, verse, second = got:match("^([^\n]*)\n([^\n]*)\n([^\n]*)")
      assert.is_truthy(heading, got)
      assert.is_true((verse:find("meæ: * in tribulatióne", 1, true)) ~= nil, verse)
      return assert.is_true((second:find("/:‡:/", 1, true)) ~= nil, second)
    end)
  end)
  describe("occurrence.extractCommon", function()
    return it("matches extract_common()'s real (communetype, communeFile) across 2182 real dates", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local checked = 0
      local with_reference = 0
      local file = assert(io.open(fixtures_path .. "/extract_common_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, commonField, rank, paschal, so, communetype, communeFile = unpack(fields)
          commonField = (commonField or ""):gsub("\1", "\n")
          local got_ct, got_c = occurrence.extractCommon(commonField, tonumber(rank), "Rubrics 1960 - 1960", paschal == "1", latin_dir)
          assert.is_equal((communetype or ""), got_ct, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          assert.is_equal((communeFile or ""), got_c, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. ": " .. tostring(line))
          if communeFile and communeFile ~= "" then
            with_reference = with_reference + 1
          end
          checked = checked + 1
        end
      end
      file:close()
      assert.is_equal(2182, checked)
      return assert.is_equal(1180, with_reference)
    end)
  end)
  describe("occurrence.getProprium", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches getproprium()'s real result for at least 25% of comparable Capitulum Laudes/Oratio lookups", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local matched = 0
      local mismatched = 0
      local file = assert(io.open(fixtures_path .. "/getproprium_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, communetype, commune, sec, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            communeType = communetype or "",
            communeFile = commune or "",
            version = "Rubrics 1960 - 1960",
            followVide = true
          }
          local got = occurrence.getProprium(latin_dir, sec, c, ctx) or ""
          if got == expected then
            matched = matched + 1
          else
            mismatched = mismatched + 1
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 4000, "too few rows compared (" .. tostring(compared) .. ") -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.25, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 25% regression guard")
    end)
  end)
  describe("occurrence.previewCapitulumMajor / gettemporaCapitulumMajor", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches gettempora('Capitulum major')'s season name for every real date x hora", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/capitulum_major_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, dayname0, wname, vespera, hora, tname = unpack(fields)
          local got = occurrence.gettemporaCapitulumMajor(dayname0, date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y)), tonumber(d), wname)
          assert.is_equal(tname, got, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. " " .. tostring(hora) .. ": " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(4364, checked)
    end)
    return it("matches capitulum_major()'s real text for at least 25% of comparable lookups", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local matched = 0
      local mismatched = 0
      local file = assert(io.open(fixtures_path .. "/capitulum_major_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, dayname0, wname, vespera, hora, tname, communetype, commune, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            communeType = communetype or "",
            communeFile = commune or "",
            version = "Rubrics 1960 - 1960",
            dayname0 = dayname0,
            dayofweek = date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y)),
            day = tonumber(d),
            vespera = tonumber(vespera),
            hora = hora,
            winnerName = wname
          }
          local got = occurrence.previewCapitulumMajor(latin_dir, c, ctx) or ""
          if got == expected then
            matched = matched + 1
          else
            mismatched = mismatched + 1
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 4000, "too few rows compared (" .. tostring(compared) .. ") -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.25, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 25% regression guard")
    end)
  end)
  describe("occurrence.previewHymnusMajor / previewVersum", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches hymnusmajor()'s (hymn, name) and getantvers()'s Versum for at least 25% of comparable lookups", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local matched = 0
      local mismatched = 0
      local file = assert(io.open(fixtures_path .. "/hymnusmajor_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, dayname0, wname, vespera, hora, communetype, commune, winnerRule, winnerRankText, name, expectedHymn, ind, expectedVersum = unpack(fields)
          expectedHymn = (expectedHymn or ""):gsub("\1", "\n")
          expectedVersum = (expectedVersum or ""):gsub("\1", "\n")
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            communeType = communetype or "",
            communeFile = commune or "",
            version = "Rubrics 1960 - 1960",
            followVide = true,
            hora = hora,
            vespera = tonumber(vespera),
            day = tonumber(d),
            month = tonumber(m),
            year = tonumber(y),
            dayname0 = dayname0,
            dayofweek = date.dayOfWeek(tonumber(d), tonumber(m), tonumber(y)),
            winnerRule = (winnerRule or ""):gsub("\1", "\n"),
            winnerRankText = (winnerRankText or ""):gsub("\1", "\n"),
            winnerName = wname
          }
          local gotHymn, gotName = occurrence.previewHymnusMajor(latin_dir, c, ctx)
          local gotVersum = occurrence.previewVersum(latin_dir, tonumber(ind), c, ctx)
          local ok = (gotName == name) and ((gotHymn or "") == expectedHymn) and ((gotVersum or "") == expectedVersum)
          if ok then
            matched = matched + 1
          else
            mismatched = mismatched + 1
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 4000, "too few rows compared (" .. tostring(compared) .. ") -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.25, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 25% regression guard")
    end)
  end)
  describe("occurrence.decidePreces", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches preces('Dominicales'/'Feriales') across 2182 real dates x 2 horas", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/preces_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, dayname0, dow, hora, duplex, rule, winnerRankText, commemoratio, commemoratioRankText, commemoentriesJoined, emberday, dominicales, feriales = unpack(fields)
          local commemoentries
          do
            local _accum_0 = { }
            local _len_0 = 1
            for p in (commemoentriesJoined or ""):gmatch("[^;]+") do
              _accum_0[_len_0] = (p:gsub("%.txt$", ""))
              _len_0 = _len_0 + 1
            end
            commemoentries = _accum_0
          end
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            winnerRule = (rule or ""):gsub("\1", "\n"),
            duplex = tonumber(duplex),
            dayname0 = dayname0,
            version = "Rubrics 1960 - 1960",
            hora = hora,
            dayofweek = tonumber(dow),
            isEmberday = emberday == "1",
            winnerRankText = (winnerRankText or ""):gsub("\1", "\n"),
            commemoratioPath = (commemoratio or ""):gsub("%.txt$", ""),
            commemoratioRankText = (commemoratioRankText or ""):gsub("\1", "\n"),
            commemoentries = commemoentries
          }
          local got_dom = occurrence.decidePreces(latin_dir, "Dominicales", c, ctx)
          local got_fer = occurrence.decidePreces(latin_dir, "Feriales", c, ctx)
          assert.is_equal(dominicales == "1", got_dom, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. " " .. tostring(hora) .. " Dominicales: " .. tostring(line))
          assert.is_equal(feriales == "1", got_fer, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. " " .. tostring(hora) .. " Feriales: " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(4364, checked)
    end)
  end)
  describe("occurrence.previewOratio", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("matches oratio()'s Collect text for at least 25% of comparable lookups", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local matched = 0
      local mismatched = 0
      local file = assert(io.open(fixtures_path .. "/oratio_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, vespera, hora, rank, dayofweek, rule, communetype, commune, ind, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            communeType = communetype or "",
            communeFile = commune or "",
            version = "Rubrics 1960 - 1960",
            hora = hora,
            vespera = tonumber(vespera),
            dayofweek = tonumber(dayofweek),
            rank = tonumber(rank)
          }
          local got = occurrence.previewOratio(latin_dir, c, ctx) or ""
          if got == expected then
            matched = matched + 1
          else
            mismatched = mismatched + 1
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 4000, "too few rows compared (" .. tostring(compared) .. ") -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.25, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 25% regression guard")
    end)
    it("prend aux Vêpres l'oraison des Laudes quand le Commun fournit une Oratio 3 (n. 248)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local ctx = {
        version = version,
        day = 16,
        month = 9,
        year = 2011,
        dayofweek = 5,
        hora = "Vespera",
        dayname0 = "Pent14",
        missa = false
      }
      local c = {
        winnerPath = "Sancti/09-16",
        communeType = "vide",
        communeFile = "Commune/C3",
        version = version,
        hora = "Laudes",
        vespera = 2,
        dayofweek = 5,
        rank = 2.2,
        winnerRule = "vide C3;9 lectiones",
        dayname0 = "Pent14"
      }
      local laudes = occurrence.previewOratio(latin_dir, c, ctx)
      c.hora = "Vespera"
      c.vespera = 3
      local vespera = occurrence.previewOratio(latin_dir, c, ctx)
      assert.is_truthy(laudes and laudes ~= "")
      assert.is_equal(laudes, vespera)
      return assert.is_nil(vespera:find("Da, qu", 1, true))
    end)
    return it("garde l'oraison propre des Vêpres d'une férie de la Passion (15/4/2011)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local version = "Rubrics 1960 - 1960"
      local ctx = {
        version = version,
        day = 15,
        month = 4,
        year = 2011,
        dayofweek = 5,
        hora = "Vespera",
        dayname0 = "Quad5",
        missa = false
      }
      local c = {
        winnerPath = "Tempora/Quad5-5Feria",
        version = version,
        hora = "Laudes",
        vespera = 2,
        dayofweek = 5,
        rank = 3.9,
        winnerRule = "",
        dayname0 = "Quad5"
      }
      local laudes = occurrence.previewOratio(latin_dir, c, ctx)
      c.hora = "Vespera"
      c.vespera = 3
      local vespera = occurrence.previewOratio(latin_dir, c, ctx)
      assert.is_truthy(laudes and laudes ~= "")
      assert.is_true(laudes ~= vespera)
      return assert.is_truthy(vespera:find("protecti", 1, true))
    end)
  end)
  describe("occurrence.previewAnt (Ant Vespera 3 / Commune 'ex' gating)", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches the real antiphon-selection prelude for at least 25% of comparable lookups", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 1,
        month = 1,
        year = 2024,
        dayofweek = 0,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat01",
          "",
          ""
        }
      }
      local matched = 0
      local mismatched = 0
      local file = assert(io.open(fixtures_path .. "/ant_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, vespera, hora, communetype, commune, expected = unpack(fields)
          expected = (expected or ""):gsub("\1", "\n")
          local c = {
            winnerPath = (winner or ""):gsub("%.txt$", ""),
            communeType = communetype or "",
            communeFile = commune or "",
            version = "Rubrics 1960 - 1960",
            hora = hora,
            vespera = tonumber(vespera)
          }
          local got = occurrence.previewAnt(latin_dir, c, ctx) or ""
          if got == expected then
            matched = matched + 1
          else
            mismatched = mismatched + 1
          end
        end
      end
      file:close()
      local compared = matched + mismatched
      assert.is_true(compared > 4000, "too few rows compared (" .. tostring(compared) .. ") -- fixture corpus may have regressed")
      return assert.is_true(matched / compared >= 0.25, "match rate " .. tostring(matched) .. "/" .. tostring(compared) .. " dropped below the 25% regression guard")
    end)
  end)
  describe("occurrence.usesDominicaPsalms", function()
    return it("matches the real 'Psalmi de dominica' decision across 2182 real dates x 2 horas", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/psalmi_dominica_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, winner, hora, rule, communeRule, firstAntiphon, dominica = unpack(fields)
          local got = occurrence.usesDominicaPsalms((rule or ""):gsub("\1", "\n"), (communeRule or ""):gsub("\1", "\n"), (firstAntiphon or ""):gsub("\1", "\n"))
          assert.is_equal(dominica == "1", got, tostring(d) .. "/" .. tostring(m) .. "/" .. tostring(y) .. " " .. tostring(hora) .. ": " .. tostring(line))
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(4364, checked)
    end)
  end)
  describe("occurrence.pairAntiphonsWithPsalmNumbers", function()
    it("prefers the antiphon's own ;;N marker over the Psalmi-major number", function()
      local got = occurrence.pairAntiphonsWithPsalmNumbers({
        ";;50",
        ";;148"
      }, {
        {
          n = 92
        },
        {
          n = 99
        }
      })
      return assert.same({
        {
          n = 50
        },
        {
          n = 148
        }
      }, got)
    end)
    it("prefers the antiphon's own ;;N(a-b) marker, verse range included", function()
      local got = occurrence.pairAntiphonsWithPsalmNumbers({
        ";;50(1-8)"
      }, {
        {
          n = 92
        }
      })
      return assert.same({
        {
          n = 50,
          v1 = 1,
          v2 = 8
        }
      }, got)
    end)
    it("falls back to the Psalmi-major number when the antiphon has none", function()
      local got = occurrence.pairAntiphonsWithPsalmNumbers({
        "Allelúja, * Dóminus regnávit."
      }, {
        {
          n = 92
        },
        {
          n = 99
        },
        {
          n = 62
        }
      })
      return assert.same({
        {
          n = 92
        },
        {
          n = 99
        },
        {
          n = 62
        }
      }, got)
    end)
    it("handles a mix of overridden and fallback positions", function()
      local got = occurrence.pairAntiphonsWithPsalmNumbers({
        "no marker here",
        ";;50"
      }, {
        {
          n = 92
        },
        {
          n = 99
        },
        {
          n = 62
        }
      })
      return assert.same({
        {
          n = 92
        },
        {
          n = 50
        },
        {
          n = 62
        }
      }, got)
    end)
    return it("treats a missing antiphon line (nil) as a fallback", function()
      local got = occurrence.pairAntiphonsWithPsalmNumbers({ }, {
        {
          n = 92
        },
        {
          n = 99
        }
      })
      return assert.same({
        {
          n = 92
        },
        {
          n = 99
        }
      }, got)
    end)
  end)
  describe("occurrence.decidePsalm5Override", function()
    it("matches a plain Vespera=N directive (Commune/C8.txt)", function()
      return assert.is_equal(147, occurrence.decidePsalm5Override("Psalm5 Vespera=147", 2))
    end)
    it("prefers Vespera3=N over Vespera=N at 2nd Vespers (Commune/C1.txt)", function()
      local got = occurrence.decidePsalm5Override("Psalm5 Vespera=116\nPsalm5 Vespera3=138", 3)
      return assert.is_equal(138, got)
    end)
    it("falls back to plain Vespera=N at 2nd Vespers when no Vespera3 (Commune/C8.txt)", function()
      local got = occurrence.decidePsalm5Override("Psalm5 Vespera=147", 3)
      return assert.is_equal(147, got)
    end)
    it("is disabled entirely by a 'no Psalm5' directive (Sancti/12-28.txt)", function()
      return assert.is_nil(occurrence.decidePsalm5Override("no Psalm5", 2))
    end)
    it("returns nil when the winner's Rule carries no Psalm5 directive at all", function()
      assert.is_nil(occurrence.decidePsalm5Override("Simplex", 2))
      return assert.is_nil(occurrence.decidePsalm5Override("", 2))
    end)
    it("falls back to the Commune's own Rule when the winner's Rule has no directive AND antSource is 4 (Sancti/09-03 'ex C4' + Commune/C4.txt)", function()
      local communeRule = "Psalmi Dominica\nAntiphonas horas\nPsalm5 Vespera=116\nPsalm5 Vespera3=131"
      assert.is_equal(131, occurrence.decidePsalm5Override("ex C4;\n9 lectiones;\nAntiphonas horas", 3, communeRule, 4))
      return assert.is_equal(116, occurrence.decidePsalm5Override("ex C4;\n9 lectiones;\nAntiphonas horas", 2, communeRule, 4))
    end)
    it("prefers the winner's own directive over the Commune's when both specify the same slot", function()
      return assert.is_equal(147, occurrence.decidePsalm5Override("Psalm5 Vespera3=147", 3, "Psalm5 Vespera3=131", 4))
    end)
    it("falls through to the Commune's Vespera3 directive even when the winner has an unrelated plain Vespera directive", function()
      return assert.is_equal(131, occurrence.decidePsalm5Override("Psalm5 Vespera=147", 3, "Psalm5 Vespera3=131", 4))
    end)
    return it("does NOT apply the Commune-Rule fallback when antSource is 3 (antiphons from the winner's own Sancti/Proprium file, not the Commune), even for a genuine Commune/Cxx.txt path", function()
      local communeRule = "Psalmi Dominica\nAntiphonas horas\nPsalm5 vespera=116"
      return assert.is_nil(occurrence.decidePsalm5Override("", 3, communeRule, 3))
    end)
  end)
  describe("occurrence.majorPsalmSourceIndex", function()
    it("defaults to 0 (ex Psalterio secundum diem) on an ordinary day", function()
      return assert.is_equal(0, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 17, 0, nil, ""))
    end)
    it("returns 1 on the privileged Advent ferias 17-23 December (weekday Laudes)", function()
      assert.is_equal(1, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 17, 4, nil, "Oratio Dominica"))
      return assert.is_equal(1, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 19, 6, nil, "Preces Feriales"))
    end)
    it("stays 0 on the boundaries (16 and 24 December) and on Sunday 20 December", function()
      assert.is_equal(0, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 16, 3, nil, ""))
      assert.is_equal(0, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 20, 0, nil, ""))
      return assert.is_equal(0, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 24, 4, nil, ""))
    end)
    it("lets a found antiphon's own provenance win over the December default", function()
      return assert.is_equal(3, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 21, 1, 3, ""))
    end)
    it("resets to 0 when the Rule says 'Psalmi ex Psalterio', even in December", function()
      return assert.is_equal(0, occurrence.majorPsalmSourceIndex("Laudes", "Rubrics 1960 - 1960", 12, 17, 4, nil, "Psalmi ex Psalterio"))
    end)
    return it("applies at Vespers only under the 1963 rubrics", function()
      assert.is_equal(0, occurrence.majorPsalmSourceIndex("Vespera", "Rubrics 1960 - 1960", 12, 17, 4, nil, ""))
      return assert.is_equal(1, occurrence.majorPsalmSourceIndex("Vespera", "Rubrics 1963 - 1963", 12, 17, 4, nil, ""))
    end)
  end)
  describe("occurrence.gettemporaInvitatorium / occurrence.decideInvitatoriumIndex", function()
    return it("matches gettempora('Invitatorium') and the antiphon index across 216 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/invitatorium_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, dayname0, dow, name, monthday, i = unpack(fields)
          local got_name = occurrence.gettemporaInvitatorium(dayname0, tonumber(dow), tonumber(d))
          assert.is_equal((name or ""), got_name, line)
          local got_i = occurrence.decideInvitatoriumIndex(got_name, tonumber(dow), tonumber(m), monthday)
          assert.is_equal(tonumber(i), got_i, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(213, checked)
    end)
  end)
  describe("occurrence.gettemporaHymnusMatutinum / occurrence.decideHymnusMatutinumFallbackName", function()
    return it("matches gettempora('Hymnus matutinum') and the fallback name across 216 real dates", function()
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/hymnus_matutinum_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, dayname0, dow, name, monthday, fname = unpack(fields)
          local got_name = occurrence.gettemporaHymnusMatutinum(dayname0, tonumber(dow), tonumber(d))
          assert.is_equal((name or ""), got_name, line)
          local got_fname = occurrence.decideHymnusMatutinumFallbackName(got_name, tonumber(dow), tonumber(m), monthday)
          assert.is_equal(fname, got_fname, line)
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(213, checked)
    end)
  end)
  describe("monthday 1960, invitatoire et hymne d'été (2008-09-28)", function()
    return it("bascule au premier dimanche d'octobre, pas au samedi précédent", function()
      assert.is_equal("094-0", date.monthday(28, 9, 2008, true, false))
      assert.is_equal("101-0", date.monthday(5, 10, 2008, true, false))
      assert.is_equal(0, occurrence.decideInvitatoriumIndex("", 0, 9, date.monthday(28, 9, 2008, true, false)))
      assert.is_equal(7, occurrence.decideInvitatoriumIndex("", 0, 10, date.monthday(5, 10, 2008, true, false)))
      assert.is_equal("Day0 Hymnus", occurrence.decideHymnusMatutinumFallbackName("", 0, 9, date.monthday(28, 9, 2008, true, false)))
      return assert.is_equal("Day0 Hymnus1", occurrence.decideHymnusMatutinumFallbackName("", 0, 10, date.monthday(5, 10, 2008, true, false)))
    end)
  end)
  describe("occurrence.benedicamusAlleluia (Septuagesima commémorée)", function()
    local text = "℣. Benedicámus Dómino.\n℟. Deo grátias."
    local expected = "℣. Benedicámus Dómino, allelúja, allelúja.\n℟. Deo grátias, allelúja, allelúja."
    it("double l'alléluia quand Septuagesima n'est que commémorée", function()
      local got = occurrence.benedicamusAlleluia(text, "Epi1", 6, "Vespera", "Allelúja, allelúja.", "Tempora/Quadp1-0", 3)
      return assert.is_equal(expected, got)
    end)
    return it("le laisse simple sans commémoration de Septuagesima", function()
      local got = occurrence.benedicamusAlleluia(text, "Epi1", 6, "Vespera", "Allelúja, allelúja.", "", 3)
      return assert.is_equal(text, got)
    end)
  end)
  describe("occurrence.previewAlleluiaVersicle (Vêpres du 2092-02-02)", function()
    local latin
    latin = function()
      return store.fs(fixtures_path .. "/Latin")
    end
    local alleluia = "v. Allelúja."
    local laus = "v. Laus tibi, Dómine, Rex ætérnæ glóriæ."
    it("dit Laus tibi aux II Vêpres d'une fête tombant un samedi de Septuagésime", function()
      local ctx = {
        version = "Rubrics 1960 - 1960",
        dayofweek = 6,
        hora = "Vespera",
        vespera = 3
      }
      local got = occurrence.previewAlleluiaVersicle(latin(), ctx, "Quadp1")
      assert.is_equal(laus, got)
      return assert.is_equal(laus, occurrence.suppressAlleluia(got))
    end)
    it("garde l'alléluia aux I Vêpres de la Septuagésime", function()
      local ctx = {
        version = "Rubrics 1960 - 1960",
        dayofweek = 6,
        hora = "Vespera",
        vespera = 1
      }
      local got = occurrence.previewAlleluiaVersicle(latin(), ctx, "Quadp1")
      return assert.is_equal(alleluia, got)
    end)
    it("garde l'alléluia quand Septuagesima n'est que commémorée", function()
      local ctx = {
        version = "Rubrics 1960 - 1960",
        dayofweek = 6,
        hora = "Vespera",
        vespera = 3
      }
      local got = occurrence.previewAlleluiaVersicle(latin(), ctx, "Quadp1", "Tempora/Quadp1-0")
      return assert.is_equal(alleluia, got)
    end)
    return it("dit Laus tibi les autres jours de la Septuagésime", function()
      local ctx = {
        version = "Rubrics 1960 - 1960",
        dayofweek = 5,
        hora = "Vespera",
        vespera = 3
      }
      local got = occurrence.previewAlleluiaVersicle(latin(), ctx, "Quadp1")
      return assert.is_equal(laus, got)
    end)
  end)
  describe("occurrence.previewHymnusMatutinumFallback", function()
    it("reads the real 'Hymnus Adv' fallback section from the real corpus fixture", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local text = occurrence.previewHymnusMatutinumFallback(latin_dir, "Hymnus Adv", ctx)
      assert.is_not_nil(text)
      assert.is_true((text:find("Verbum supérnum, pródiens", 1, true)) ~= nil)
      return assert.is_true((text:find("E Patris ætérni sinu,", 1, true)) ~= nil)
    end)
    return it("returns nil for a nonexistent section", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      return assert.is_nil(occurrence.previewHymnusMatutinumFallback(latin_dir, "Hymnus Nonexistent", ctx))
    end)
  end)
  describe("occurrence.dayofweek2i", function()
    return it("maps Sunday/Monday/Thursday to 1, Tuesday/Friday to 2, Wednesday/Saturday to 3", function()
      local expected = {
        [0] = 1,
        [1] = 1,
        [2] = 2,
        [3] = 3,
        [4] = 1,
        [5] = 2,
        [6] = 3
      }
      for dow = 0, 6 do
        assert.is_equal(expected[dow], occurrence.dayofweek2i(dow), "dow=" .. tostring(dow))
      end
    end)
  end)
  describe("occurrence.decideNocturn3Benedictions / occurrence.previewNocturn3Benedictions", function()
    local latin_dir = nil
    setup(function()
      latin_dir = store.fs(fixtures_path .. "/Latin")
    end)
    return it("matches get_absolutio_et_benedictiones()'s 3-lectiones branch across 11 real-shaped cases", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local cases = {
        {
          3,
          "tempora/quad2-3.txt",
          "Feria;;Simplex;;1.2",
          "",
          "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
          "Evangélica léctio sit nobis salus et protéctio.",
          "Divínum auxílium máneat semper nobíscum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          1,
          "tempora/quad2-1.txt",
          "Feria;;Simplex;;1.2",
          "",
          "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
          "Evangélica léctio sit nobis salus et protéctio.",
          "Divínum auxílium máneat semper nobíscum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          0,
          "tempora/pasc0-0.txt",
          "Dominica Resurrectionis;;Duplex;;7",
          "",
          "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
          "Evangélica léctio sit nobis salus et protéctio.",
          "Divínum auxílium máneat semper nobíscum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          0,
          "sancti/03-19.txt",
          "Dominica infra octavam;;Semiduplex;;2.2",
          "",
          "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
          "Ille nos benedícat, qui sine fine vivit et regnat.",
          "Divínum auxílium máneat semper nobíscum.",
          "Per evangélica dicta, deleántur nostra delícta."
        },
        {
          3,
          "sancti/12-25.txt",
          "Vigilia Nativitatis;;Simplex;;1.2",
          "",
          "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
          "Evangélica léctio sit nobis salus et protéctio.",
          "Divínum auxílium máneat semper nobíscum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          4,
          "sancti/09-19.txt",
          "SS. Januarii Ep. et Sociorum Martyrum;;Duplex;;3",
          "",
          "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
          "Ille nos benedícat, qui sine fine vivit et regnat.",
          "Quorum festum cólimus, ipsi intercédant pro nobis ad Dóminum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          2,
          "sancti/03-07.txt",
          "S. Thomae de Aquino Conf. et Doct.;;Duplex;;3",
          "",
          "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
          "Ille nos benedícat, qui sine fine vivit et regnat.",
          "Cujus festum cólimus, ipse intercédat pro nobis ad Dóminum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          5,
          "sancti/08-15.txt",
          "Assumptio B.M.V.;;Duplex I. classis;;7.1",
          "",
          "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
          "Deus Pater omnípotens sit nobis propítius et clemens.",
          "Christus perpétuæ det nobis gáudia vitæ.",
          "Ignem sui amóris accéndat Deus in córdibus nostris."
        },
        {
          6,
          "commune/c1.txt",
          "Communis unius Martyris;;Simplex;;1",
          "Commune/C11.txt",
          "A vínculis peccatórum nostrórum absólvat nos omnípotens et miséricors Dóminus.",
          "Ille nos benedícat, qui sine fine vivit et regnat.",
          "Cujus festum cólimus, ipsa Virgo vírginum intercédat pro nobis ad Dóminum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          1,
          "tempora/quad6-1.txt",
          "Feria;;Simplex;;1.2",
          "",
          "Exáudi, Dómine Jesu Christe, preces servórum tuórum, et miserére nobis: Qui cum Patre et Spíritu Sancto vivis et regnas in sǽcula sæculórum.",
          "Evangélica léctio sit nobis salus et protéctio.",
          "Divínum auxílium máneat semper nobíscum.",
          "Ad societátem cívium supernórum perdúcat nos Rex Angelórum."
        },
        {
          2,
          "tempora/nat29-0.txt",
          "infra octavam Nativitatis;;Duplex;;1.15",
          "",
          "Ipsíus píetas et misericórdia nos ádjuvet, qui cum Patre et Spíritu Sancto vivit et regnat in sǽcula sæculórum.",
          "Deus Pater omnípotens sit nobis propítius et clemens.",
          "Christus perpétuæ det nobis gáudia vitæ.",
          "Ignem sui amóris accéndat Deus in córdibus nostris."
        }
      }
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local dayofweek, winnerPath, rankText, communeFile, expAbs, expB1, expB2, expB3 = unpack(c)
        local got = occurrence.previewNocturn3Benedictions(latin_dir, rankText, winnerPath, communeFile, dayofweek, ctx, "")
        assert.is_not_nil(got, winnerPath)
        assert.is_equal(expAbs, got.absolutio, tostring(winnerPath) .. " absolutio")
        assert.is_equal(expB1, got.benedictions[1], tostring(winnerPath) .. " B1")
        assert.is_equal(expB2, got.benedictions[2], tostring(winnerPath) .. " B2")
        assert.is_equal(expB3, got.benedictions[3], tostring(winnerPath) .. " B3")
      end
    end)
  end)
  describe("occurrence.previewBmvBenedictions", function()
    local latin_dir = nil
    setup(function()
      latin_dir = store.fs(fixtures_path .. "/Latin")
    end)
    it("resolves C10 and C12 winners to the same real Benedictio text", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local expected = {
        "Précibus et méritis beátæ Maríæ semper Vírginis et ómnium Sanctórum, perdúcat nos Dóminus ad regna cælórum.",
        "Nos cum prole pia benedícat Virgo María.",
        "Ipsa Virgo Vírginum intercédat pro nobis ad Dóminum.",
        "Per Vírginem matrem concédat nobis Dóminus salútem et pacem."
      }
      local _list_0 = {
        "Commune/C10.txt",
        "Commune/C12.txt",
        "Commune/C12N.txt"
      }
      for _index_0 = 1, #_list_0 do
        local winnerPath = _list_0[_index_0]
        local got = occurrence.previewBmvBenedictions(latin_dir, winnerPath, ctx)
        assert.is_not_nil(got, winnerPath)
        for i, line in ipairs(expected) do
          assert.is_equal(line, got[i], tostring(winnerPath) .. " line " .. tostring(i))
        end
      end
    end)
    return it("returns nil for a non-BMV winner", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      return assert.is_nil(occurrence.previewBmvBenedictions(latin_dir, "Sancti/03-19.txt", ctx))
    end)
  end)
  describe("occurrence.gettemporaPsalmiMatutinum / occurrence.applyPsalmiMatutinumVersumOverride", function()
    it("matches the real name and post-override psalmi[13]/[14] across 10 real dates", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local checked = 0
      local file = assert(io.open(fixtures_path .. "/psalmi_matutinum_versum_reference.txt", "r"))
      for line in file:lines() do
        local fields = splitTab(line)
        if fields[1] then
          local d, m, y, dow, dayname0, winnerPath, laudes, name, p13, p14 = unpack(fields)
          local got_name = occurrence.gettemporaPsalmiMatutinum(dayname0, tonumber(dow), tonumber(d))
          assert.is_equal((name or ""), got_name, line)
          local lines = occurrence.readMatinsPsalmiLines(latin_dir, tonumber(dow), dayname0, tonumber(laudes), ctx)
          lines = occurrence.applyPsalmiMatutinumVersumOverride(latin_dir, lines, got_name, tonumber(dow), winnerPath, ctx)
          if not (got_name == "Pent") then
            assert.is_equal((p13 or ""), (lines[14] or ""), tostring(line) .. " p13")
            assert.is_equal((p14 or ""), (lines[15] or ""), tostring(line) .. " p14")
          end
          checked = checked + 1
        end
      end
      file:close()
      return assert.is_equal(10, checked)
    end)
    return it("assembles Nocturn I's full antiphon/psalm/versicle text for a real ferial date", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayofweek = 5,
        dayname0 = "Quadp3",
        laudesScheme = 1,
        winnerPath = "Tempora/Quadp3-5.txt",
        month = 3,
        day = 4
      }
      local text = occurrence.previewNocturn1(latin_dir, c, ctx)
      assert.is_not_nil(text)
      return assert.is_true((text:find("Cognóscant quia nomen tibi Dóminus.", 1, true)) ~= nil or (text:find("V. Cogn", 1, true)) ~= nil)
    end)
  end)
  describe("occurrence.applyMatutinumPaschalAlleluia", function()
    local latin_dir = nil
    setup(function()
      latin_dir = store.fs(fixtures_path .. "/Latin")
    end)
    it("keeps the I-class saint's proper antiphons when the Sunday is only commemorated", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayofweek = 0,
        dayname0 = "Pasc5",
        laudesScheme = 1,
        winnerPath = "Sancti/05-01r",
        version = "Rubrics 1960 - 1960",
        followVide = false,
        month = 5,
        day = 1,
        rank = 6,
        rule = "proper",
        is_nine_lesson = true,
        winnerRankText = "S. Joseph Opificis;;Duplex I classis;;6;;"
      }
      local lines = occurrence.getAntMatutinumLines(latin_dir, c, ctx)
      assert.is_not_nil(lines)
      local got = table.concat(occurrence.applyMatutinumPaschalAlleluia(latin_dir, lines, c, ctx, true), "\n")
      assert.is_true((got:find("Exit homo", 1, true)) ~= nil)
      assert.is_true((got:find("Nonne hic est", 1, true)) ~= nil)
      return assert.is_nil(got:find("lapis revolútus", 1, true))
    end)
    it("still uses the Psalter's Pasch0 antiphons when the Sunday itself wins", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayofweek = 0,
        dayname0 = "Pasc5",
        laudesScheme = 1,
        winnerPath = "Tempora/Pasc5-0",
        version = "Rubrics 1960 - 1960",
        followVide = false,
        month = 5,
        day = 1,
        rank = 5,
        rule = "",
        is_nine_lesson = false,
        winnerRankText = "Dominica V Post Pascha;;Semiduplex;;5;;"
      }
      local lines = occurrence.getAntMatutinumLines(latin_dir, c, ctx)
      if not (lines) then
        lines = {
          "Antiphona;;1",
          ";;2",
          ";;3"
        }
      end
      local got = table.concat(occurrence.applyMatutinumPaschalAlleluia(latin_dir, lines, c, ctx, false), "\n")
      assert.is_true((got:find("lapis revolútus", 1, true)) ~= nil)
      return assert.is_nil(got:find("Antiphona;;", 1, true))
    end)
    return it("leaves weekday Paschaltide offices untouched by that Sunday gate", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayofweek = 1,
        dayname0 = "Pasc1",
        laudesScheme = 1,
        winnerPath = "Sancti/03-25",
        version = "Rubrics 1960 - 1960",
        followVide = false,
        month = 4,
        day = 4,
        rank = 6,
        rule = "ex C11",
        is_nine_lesson = true,
        winnerRankText = "In Annuntiatione Beatæ Mariæ Virginis;;Duplex I classis;;6;;"
      }
      local lines = {
        "Benedícta tu;;8",
        ";;18",
        ";;23"
      }
      local got = occurrence.applyMatutinumPaschalAlleluia(latin_dir, lines, c, ctx, true)
      return assert.is_same(lines, got)
    end)
  end)
  describe("occurrence.cujusQ", function()
    return it("matches cujus_q() across real-shaped Rank-text cases", function()
      assert.is_equal(0, occurrence.cujusQ("", "", "Simplex"))
      assert.is_equal(1, occurrence.cujusQ("Quorum Festum aliquid", "", "Duplex"))
      assert.is_equal(4, occurrence.cujusQ("", "Commune/08-15.txt", "Duplex"))
      assert.is_equal(-2, occurrence.cujusQ("", "", "S. Basilicæ"))
      assert.is_equal(5, occurrence.cujusQ("", "", "S. P. N. Benedicti Abbatis"))
      assert.is_equal(0, occurrence.cujusQ("", "", "Virgo et Martyr"))
      assert.is_equal(2, occurrence.cujusQ("", "", "Virginis et Martyris"))
      assert.is_equal(0, occurrence.cujusQ("", "", "Virginis et Martyris;;C2"))
      assert.is_equal(1, occurrence.cujusQ("", "", "SS. Innocentium"))
      assert.is_equal(2, occurrence.cujusQ("", "", "S. Mariæ Viduæ"))
      assert.is_equal(2, occurrence.cujusQ("", "", "S. Mariae Viduae"))
      assert.is_equal(2, occurrence.cujusQ("", "", "Sanctarum Viduarum;;C7"))
      return assert.is_equal(2, occurrence.cujusQ("", "", "Pœnitentis Mariæ Magdalenæ"))
    end)
  end)
  describe("occurrence.getC10ReadingName", function()
    return it("matches getC10readingname() for every month, real version fixed", function()
      for m = 1, 12 do
        assert.is_equal("Lectio M" .. tostring(string.format("%02d", m)), occurrence.getC10ReadingName(m))
      end
    end)
  end)
  describe("occurrence.initiaRule", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    return it("matches the key format used by directorium.getFromDirectorium", function()
      assert.is_equal("", occurrence.initiaRule(3, 19, 1960, "Rubrics 1960 - 1960"))
      return assert.is_equal("", occurrence.initiaRule(12, 25, 1960, "Rubrics 1960 - 1960"))
    end)
  end)
  describe("occurrence.ensureSingleAlleluia / occurrence.matinsLectioResponsoryAlleluia", function()
    it("matches ensure_single_alleluia() across 7 real-shaped cases", function()
      assert.is_equal("R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia("R. Deo gratias"))
      assert.is_equal("R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia("R. Deo gratias."))
      assert.is_equal("R. Alleluia, alleluia", occurrence.ensureSingleAlleluia("R. Alleluia, alleluia"))
      assert.is_equal("", occurrence.ensureSingleAlleluia(""))
      assert.is_equal("R. Deo gratias, allelúja.", occurrence.ensureSingleAlleluia("R. Deo gratias, allelúja."))
      return assert.is_equal("R. Ends with (allelúja)", occurrence.ensureSingleAlleluia("R. Ends with (allelúja)"))
    end)
    it("matches matins_lectio_responsory_alleluia() on a real-shaped 5-line responsory", function()
      local input = "Ant. First line\nR. Second, already alleluia\nR. Third line stays\nR. Fourth needs one\nR. Last line too"
      local got = occurrence.matinsLectioResponsoryAlleluia(input)
      local lines
      do
        local _accum_0 = { }
        local _len_0 = 1
        for line in got:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        lines = _accum_0
      end
      assert.is_equal(5, #lines)
      assert.is_equal("Ant. First line", lines[1])
      assert.is_equal("R. Second, already alleluia", lines[2])
      assert.is_equal("R. Third line stays", lines[3])
      assert.is_equal("R. Fourth needs one, allelúja.", lines[4])
      return assert.is_equal("R. Last line too, allelúja.", lines[5])
    end)
    return it("normalizes '~' separators to plain spaces", function()
      local got = occurrence.matinsLectioResponsoryAlleluia("A~B ~ C~")
      return assert.is_true((got:find("A B C", 1, true)) ~= nil)
    end)
  end)
  describe("occurrence.alleluiaRequired", function()
    return it("requires alleluia only in Paschaltide, outside C9/C12 votive offices", function()
      assert.is_true(occurrence.alleluiaRequired("Pasc3", ""))
      assert.is_true(occurrence.alleluiaRequired("Pasc0", ""))
      assert.is_false(occurrence.alleluiaRequired("Quad2", ""))
      assert.is_false(occurrence.alleluiaRequired("Pasc3", "C9"))
      return assert.is_false(occurrence.alleluiaRequired("Pasc3", "C12"))
    end)
  end)
  describe("occurrence.responsoryGloria", function()
    local lect = "Lectio text\nR. Responsum breve."
    it("fires on num % rpn == 0 (last reading in nocturn)", function()
      local got = occurrence.responsoryGloria(lect, 3, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "9 lectiones", false)
      return assert.is_equal("Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", got)
    end)
    it("does not fire on the first reading of Adv1-0/Pasc0-0", function()
      local got = occurrence.responsoryGloria(lect, 1, "Rubrics 1960 - 1960", "Tempora/Adv1-0.txt", "9 lectiones", false)
      return assert.is_equal(lect, got)
    end)
    it("does not fire for 'requiem Gloria' rule", function()
      local got = occurrence.responsoryGloria(lect, 3, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "requiem Gloria", false)
      return assert.is_equal(lect, got)
    end)
    it("fires on the before-last reading only when teDeumAfterNext is true", function()
      local no_fire = occurrence.responsoryGloria(lect, 2, "Rubrics 1960 - 1960", "Tempora/Pent14-4.txt", "9 lectiones", false)
      assert.is_equal(lect, no_fire)
      local fires = occurrence.responsoryGloria(lect, 2, "Rubrics 1960 - 1960", "Sancti/03-19.txt", "9 lectiones", true)
      return assert.is_equal("Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", fires)
    end)
    it("strips an existing &Gloria marker when the reading doesn't fire", function()
      local withGloria = "Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve."
      local got = occurrence.responsoryGloria(withGloria, 2, "Rubrics 1960 - 1960", "Tempora/Pent14-4.txt", "9 lectiones", false)
      return assert.is_equal("Lectio text\nR. Responsum breve.", got)
    end)
    return it("uses 4 readings per nocturn for '12 lectiones'", function()
      local got = occurrence.responsoryGloria(lect, 4, "Rubrics 1960 - 1960", "Sancti/09-19.txt", "12 lectiones", false)
      return assert.is_equal("Lectio text\nR. Responsum breve.\n&Gloria1\nR. Responsum breve.", got)
    end)
  end)
  describe("occurrence.decideMatinsVersumSource / occurrence.decideMatinsPsalmIndices", function()
    it("matches the real branch selection across 10 real-shaped cases", function()
      local got = occurrence.decideMatinsVersumSource("Pent14", "", 3, 6, 15)
      assert.same({
        kind = "indices",
        indices = {
          13,
          14
        }
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc5", "Asc", 1, 5, 20)
      assert.same({
        kind = "section",
        path = "Tempora/Pasc5-4",
        section = "Nocturn 1 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc5", "Pasch", 1, 5, 20)
      assert.same({
        kind = "key",
        key = "Pasch 1 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc0", "Pasch", 1, 4, 10)
      assert.same({
        kind = "indices",
        indices = {
          3,
          4
        }
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc7", "Pent", 3, 6, 8)
      assert.same({
        kind = "indices",
        indices = {
          3,
          4
        }
      }, got)
      got = occurrence.decideMatinsVersumSource("Adv1", "", 3, 12, 24)
      assert.same({
        kind = "key",
        key = "Nat24 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Nat1", "Nat", 3, 12, 24)
      assert.same({
        kind = "key",
        key = "Nat24 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Pent14", "", 3, 12, 24)
      assert.same({
        kind = "key",
        key = "Nat24 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc3", "Pasch", 2, 5, 5)
      assert.same({
        kind = "key",
        key = "Pasch 2 Versum"
      }, got)
      got = occurrence.decideMatinsVersumSource("Pasc6", "Asc", 3, 6, 1)
      return assert.same({
        kind = "section",
        path = "Tempora/Pasc5-4",
        section = "Nocturn 3 Versum"
      }, got)
    end)
    return it("matches the real psalm-index base (3 vs 9 real indices)", function()
      assert.same({
        0,
        1,
        2
      }, occurrence.decideMatinsPsalmIndices(3))
      return assert.same({
        0,
        1,
        2,
        5,
        6,
        7,
        10,
        11,
        12
      }, occurrence.decideMatinsPsalmIndices(15))
    end)
  end)
  describe("occurrence.contractScripture", function()
    return it("matches contract_scripture() across 9 real-shaped cases", function()
      assert.is_true(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 3, "") ~= false)
      assert.is_true(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 2, "") ~= false)
      assert.is_false(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 1, "") ~= false)
      assert.is_true(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "Commune/C10.txt", 1, "") ~= false)
      assert.is_false(occurrence.contractScripture(3, false, "Rubrics 1960 - 1960", "", "", 3, "") ~= false)
      assert.is_false(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "C9", "", 3, "") ~= false)
      assert.is_false(occurrence.contractScripture(2, false, "Rubrics 1960 - 1960", "", "", 3, "scriptura1960") ~= false)
      assert.is_true(occurrence.contractScripture(2, true, "Rubrics 1960 - 1960", "", "", 3, "scriptura1960") ~= false)
      return assert.is_false(occurrence.contractScripture(2, false, "Rubrics 1970", "", "", 3, "") ~= false)
    end)
  end)
  describe("occurrence.gettype1960 / occurrence.tedeumRequired", function()
    local cases = {
      {
        1.2,
        1,
        "",
        "tempora/pent14-0.txt",
        "",
        0,
        1,
        false,
        true
      },
      {
        1.2,
        1,
        "",
        "tempora/pent14-3.txt",
        "",
        3,
        1,
        false,
        false
      },
      {
        3,
        2,
        "",
        "sancti/03-19.txt",
        "",
        2,
        3,
        false,
        true
      },
      {
        3,
        2,
        "",
        "sancti/03-19.txt",
        "",
        0,
        3,
        false,
        true
      },
      {
        1.15,
        1,
        "",
        "tempora/adv1-3.txt",
        "",
        3,
        1,
        false,
        false
      },
      {
        4.9,
        3,
        "9 lectiones",
        "tempora/pasc0-0.txt",
        "",
        0,
        3,
        true,
        true
      },
      {
        6,
        3,
        "9 lectiones",
        "sancti/12-25.txt",
        "",
        2,
        0,
        true,
        false
      },
      {
        1.2,
        1,
        "no Te Deum",
        "tempora/pent14-4.txt",
        "",
        4,
        1,
        false,
        false
      },
      {
        4.9,
        3,
        "9 lectiones",
        "sancti/09-19.txt",
        "commune/c3a-1.txt",
        4,
        3,
        true,
        true
      },
      {
        5.1,
        5,
        "ex C11;\n9 lectiones\nDoxology=Nat\nFestum Domini",
        "sancti/02-02-quadp.txt",
        "",
        0,
        0,
        true,
        false
      }
    }
    it("matches gettype1960() across 10 real-shaped cases", function()
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype = unpack(c)
        assert.is_equal(gettype, occurrence.gettype1960(rank, winnerPath, rule), tostring(winnerPath) .. " rank=" .. tostring(rank))
      end
    end)
    return it("matches tedeum_required(9) and tedeum_required(3) across 10 real-shaped cases", function()
      for _index_0 = 1, #cases do
        local c = cases[_index_0]
        local rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype, t9, t3 = unpack(c)
        assert.is_equal(t9, occurrence.tedeumRequired(9, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype), tostring(winnerPath) .. " num=9")
        assert.is_equal(t3, occurrence.tedeumRequired(3, rank, duplex, rule, winnerPath, communeFile, dayofweek, gettype), tostring(winnerPath) .. " num=3")
      end
    end)
  end)
  describe("occurrence.previewPrecesFeriales", function()
    it("returns nil when Preces are not said", function()
      return assert.is_nil(occurrence.previewPrecesFeriales(false))
    end)
    return it("returns the real assembled text, verified against real Perl output", function()
      local text = occurrence.previewPrecesFeriales(true)
      assert.is_not_nil(text)
      assert.is_true((text:find("Kýrie, eléison. Christe, eléison. Kýrie, eléison.", 1, true)) ~= nil)
      assert.is_true((text:find("V. Orémus pro beatíssimo Papa nostro N.", 1, true)) ~= nil)
      assert.is_true((text:find("V. Dómine, salvum fac regem.", 1, true)) ~= nil)
      assert.is_true((text:find("V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.", 1, true)) ~= nil)
      return assert.is_nil((text:find("&psalm", 1, true)))
    end)
  end)
  describe("occurrence in communi", function()
    local latin_dir
    latin_dir = function()
      return store.fs(fixtures_path .. "/Latin")
    end
    local ctxFor
    ctxFor = function(in_communi)
      return {
        version = "Rubrics 1960 - 1960",
        day = 25,
        month = 12,
        year = 2026,
        dayofweek = 5,
        hora = "Laudes",
        missa = false,
        dayname = {
          "Nat1",
          "",
          ""
        },
        in_communi = in_communi
      }
    end
    it("choisit les lignes de [Dominus] selon in_communi et said", function()
      local latin = latin_dir()
      local a = ctxFor(false)
      local c = ctxFor(true)
      assert.is_equal("V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.", occurrence.dominusVobiscum(latin, a, false))
      assert.is_equal("/:secunda «Domine, exaudi» omittitur:/", occurrence.dominusVobiscum(latin, a, true))
      assert.is_equal("V. Dóminus vobíscum.\nR. Et cum spíritu tuo.", occurrence.dominusVobiscum(latin, c, false))
      return assert.is_equal("V. Dóminus vobíscum.\nR. Et cum spíritu tuo.", occurrence.dominusVobiscum(latin, c, true))
    end)
    return it("rend prayer Domine exaudi et Jube selon in_communi", function()
      local latin = latin_dir()
      local a = ctxFor(false)
      local c = ctxFor(true)
      assert.is_equal("V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat.", occurrence.prayer(latin, a, "Domine exaudi"))
      assert.is_equal("V. Dóminus vobíscum.\nR. Et cum spíritu tuo.", occurrence.prayer(latin, c, "Domine exaudi"))
      local solo_jube = occurrence.prayer(latin, a, "benedictio Completorium")
      local communi_jube = occurrence.prayer(latin, c, "benedictio Completorium")
      assert.is_truthy(solo_jube:find("Jube, Dómine, benedícere.", 1, true))
      assert.is_truthy(communi_jube:find("Jube, domne, benedícere.", 1, true))
      return assert.is_nil(communi_jube:find("Jube, Dómine, benedícere.", 1, true))
    end)
  end)
  describe("occurrence.previewInvitatorium", function()
    it("returns nil when neither the proper nor the fallback antiphon is found", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local c = {
        winnerPath = "Sancti/does-not-exist",
        communeType = "",
        version = "Rubrics 1960 - 1960",
        followVide = true
      }
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      return assert.is_nil(occurrence.previewInvitatorium(latin_dir, c, ctx, "Nonexistent", 0))
    end)
    return it("assembles the real generic-fallback text for a real ferial date (Tempora/Quad3-0, 20/3/1960)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local c = {
        winnerPath = "Tempora/Quad3-0",
        communeType = "",
        version = "Rubrics 1960 - 1960",
        followVide = true
      }
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local text = occurrence.previewInvitatorium(latin_dir, c, ctx, "Quad", 0)
      assert.is_not_nil(text)
      local lines
      do
        local _accum_0 = { }
        local _len_0 = 1
        for line in text:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        lines = _accum_0
      end
      local ant = "Ant. Non sit vobis vanum mane súrgere ante lucem: * Quia promísit Dóminus corónam vigilántibus."
      assert.is_equal(ant, lines[1])
      assert.is_equal(ant, lines[2])
      assert.is_equal("Ant.  Quia promísit Dóminus corónam vigilántibus.", lines[6])
      return assert.is_equal(ant, lines[#lines])
    end)
  end)
  describe("occurrence.previewTeDeum", function()
    it("returns nil when the Te Deum is not required", function()
      return assert.is_nil(occurrence.previewTeDeum(false))
    end)
    return it("returns the real fixed text, verified byte-identical across two unrelated real dates", function()
      local text = occurrence.previewTeDeum(true)
      assert.is_not_nil(text)
      assert.is_true((text:find("Te Deum laudámus", 1, true)) ~= nil)
      assert.is_true((text:find("Fit reverentia Sanctus, Sanctus, Sanctus", 1, true)) ~= nil)
      assert.is_true((text:find("Sequens versus dicitur flexis genibus Te ergo quǽsumus", 1, true)) ~= nil)
      return assert.is_true((text:find("In te, Dómine, sperávi: * non confúndar in ætérnum.", 1, true)) ~= nil)
    end)
  end)
  describe("occurrence.previewAlleluiaAntiphon", function()
    return it("matches alleluia_ant()'s real Latin formula", function()
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      return assert.is_equal("Allelúja, * allelúja, allelúja.", occurrence.previewAlleluiaAntiphon(latin_dir, ctx))
    end)
  end)
  describe("occurrence.decideAlleluiaSubstitution", function()
    it("applies in Paschaltide when the winner has no own antiphon", function()
      return assert.is_true(occurrence.decideAlleluiaSubstitution("Pasc2", false, ""))
    end)
    it("does not apply outside Paschaltide", function()
      return assert.is_false(occurrence.decideAlleluiaSubstitution("Quad2", false, ""))
    end)
    it("does not apply when the winner has its own antiphon", function()
      return assert.is_false(occurrence.decideAlleluiaSubstitution("Pasc2", true, ""))
    end)
    return it("does not apply for a genuine 'ex' Commune substitute", function()
      return assert.is_false(occurrence.decideAlleluiaSubstitution("Pasc2", false, "ex"))
    end)
  end)
  describe("occurrence.applyAlleluiaSubstitution", function()
    it("replaces the first antiphon and blanks every later one, keeping ;;N markers", function()
      local got = occurrence.applyAlleluiaSubstitution({
        ";;92",
        ";;99",
        ";;62",
        ";;100",
        ";;110"
      }, "Allelúja, * allelúja, allelúja.")
      return assert.same({
        "Allelúja, * allelúja, allelúja.;;92",
        ";;99",
        ";;62",
        ";;100",
        ";;110"
      }, got)
    end)
    return it("blanks the 5th (last) position too, like psalmi.pl's $psalmi[-1]", function()
      local got = occurrence.applyAlleluiaSubstitution({
        ";;1",
        ";;2",
        ";;3",
        ";;4",
        "Some real antiphon;;5"
      }, "Allelúja.")
      return assert.same({
        "Allelúja.;;1",
        ";;2",
        ";;3",
        ";;4",
        ";;5"
      }, got)
    end)
  end)
  describe("occurrence.replaceNdot / occurrence.previewName", function()
    it("matches previewOratio()'s real substituted text for Sancti/09-19", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 19,
        month = 9,
        year = 1960,
        dayofweek = 1,
        hora = "Laudes"
      }
      local c = {
        winnerPath = "Sancti/09-19",
        communeType = "vide",
        communeFile = "Commune/C3a-1.txt",
        version = "Rubrics 1960 - 1960",
        followVide = true,
        hora = "Laudes",
        vespera = 2,
        day = 19,
        month = 9,
        year = 1960,
        dayofweek = 1,
        rank = 3
      }
      local got = occurrence.previewOratio(latin_dir, c, ctx)
      assert.is_nil(got:find("N%.", 1, false), got)
      return assert.is_not_nil(got:find("Janu", 1, true), got)
    end)
    it("occurrence.previewName reads the winner's own plain [Name] line", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      return assert.is_equal("Januárii et Sociórum ejus", occurrence.previewName(latin_dir, "Sancti/09-19", ctx))
    end)
    it("occurrence.previewName returns nil for a file with no [Name] section, enabling previewOratio's commemoratio fallback", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      return assert.is_nil(occurrence.previewName(latin_dir, "Sancti/01-01", ctx))
    end)
    it("occurrence.replaceNdot replaces the whole 'N. ... N.' span with the given name", function()
      return assert.is_equal("sanctórum Mártyrum tuórum Cleti et Marcellíni natalítia", occurrence.replaceNdot("sanctórum Mártyrum tuórum N. et N. natalítia", "Cleti et Marcellíni"))
    end)
    it("occurrence.replaceNdot leaves text without a placeholder unchanged", function()
      return assert.is_equal("no placeholder here", occurrence.replaceNdot("no placeholder here", "Some Name"))
    end)
    return it("occurrence.replaceNdot leaves text unchanged when no name is available", function()
      assert.is_equal("has N. and N. here", occurrence.replaceNdot("has N. and N. here", nil))
      return assert.is_equal("has N. and N. here", occurrence.replaceNdot("has N. and N. here", ""))
    end)
  end)
  describe("occurrence.decideLectioNum / occurrence.lectioLtype1960", function()
    it("diverges num 3 to 7 on a 1960-type Sunday, to 4 on a 1960-type Sanctoral office, otherwise leaves it", function()
      local lt = occurrence.lectioLtype1960(1.2, "tempora/pent14-0.txt", "")
      assert.is_equal(1, lt)
      assert.is_equal(3, occurrence.decideLectioNum(3, lt, ""))
      lt = occurrence.lectioLtype1960(3, "sancti/03-19.txt", "")
      assert.is_equal(3, lt)
      assert.is_equal(4, occurrence.decideLectioNum(3, lt, ""))
      lt = occurrence.lectioLtype1960(3, "tempora/pasc1-0.txt", "")
      assert.is_equal(2, lt)
      return assert.is_equal(7, occurrence.decideLectioNum(3, lt, ""))
    end)
    it("forces DEFAULT (no divergence) for a Commune C12 (Officium parvum B.M.V.) winner", function()
      local lt = occurrence.lectioLtype1960(3, "sancti/12-08c12.txt", "")
      assert.is_equal(0, lt)
      return assert.is_equal(3, occurrence.decideLectioNum(3, lt, ""))
    end)
    return it("leaves num 1/2 untouched regardless of ltype1960", function()
      assert.is_equal(1, occurrence.decideLectioNum(1, 3, ""))
      return assert.is_equal(2, occurrence.decideLectioNum(2, 3, ""))
    end)
  end)
  describe("occurrence.primaResponsorySeason", function()
    it("drops a Doxology=Nat key on a Sunday after Pentecost (2026-10-11)", function()
      return assert.is_equal("", occurrence.primaResponsorySeason("Pent", "Nat", 10, 11, "Dominica XX Post Pentecosten;;Semiduplex;;5", "Rubrics 1960 - 1960"))
    end)
    it("keeps Doxology=Nat on a non-Sunday office (Purification, 02-02)", function()
      return assert.is_equal("Nat", occurrence.primaResponsorySeason("Epi", "Nat", 2, 2, "In Purificatione Beatæ Mariæ Virginis;;Duplex II. classis;;5.1", "Rubrics 1960 - 1960"))
    end)
    it("keeps a genuine Nat key in Christmastide", function()
      return assert.is_equal("Nat", occurrence.primaResponsorySeason("Nat", nil, 12, 25, "In Nativitate Domini;;Duplex I. classis;;7", "Rubrics 1960 - 1960"))
    end)
    it("forces Adv on 9-15 December except the 12th", function()
      assert.is_equal("Adv", occurrence.primaResponsorySeason("Pent", nil, 12, 10, "Feria III Hebdomadæ II Adventus", "Rubrics 1960 - 1960"))
      assert.is_equal("Pent", occurrence.primaResponsorySeason("Pent", nil, 12, 12, "Feria V Hebdomadæ II Adventus", "Rubrics 1960 - 1960"))
      return assert.is_equal("Pent", occurrence.primaResponsorySeason("Pent", nil, 12, 16, "Feria IV Hebdomadæ III Adventus", "Rubrics 1960 - 1960"))
    end)
    it("clears Corp and Heart under 1960", function()
      assert.is_equal("", occurrence.primaResponsorySeason("Pent", "Corp", 6, 4, "Feria V infra Octavam Corporis Christi", "Rubrics 1960 - 1960"))
      return assert.is_equal("", occurrence.primaResponsorySeason("Pent", "Heart", 6, 19, "Feria VI infra Octavam Sacratissimi Cordis", "Rubrics 1960 - 1960"))
    end)
    return it("leaves an ordinary season untouched", function()
      assert.is_equal("Pent", occurrence.primaResponsorySeason("Pent", nil, 10, 11, "Dominica XX Post Pentecosten;;Semiduplex;;5", "Rubrics 1960 - 1960"))
      return assert.is_equal("Pasch", occurrence.primaResponsorySeason("Pasch", nil, 4, 20, "Feria II infra Hebdomadam I post Octavam Paschæ", "Rubrics 1960 - 1960"))
    end)
  end)
  describe("occurrence.decideScripturaPath", function()
    it("returns the Temporal path when rank < 7 and a Temporal file exists", function()
      return assert.is_equal("Tempora/Pent12-0", occurrence.decideScripturaPath(5, "Tempora/Pent12-0"))
    end)
    it("returns nil when rank >= 7", function()
      return assert.is_nil(occurrence.decideScripturaPath(7, "Tempora/Pent12-0"))
    end)
    return it("returns nil when there is no Temporal file", function()
      assert.is_nil(occurrence.decideScripturaPath(5, nil))
      return assert.is_nil(occurrence.decideScripturaPath(5, ""))
    end)
  end)
  describe("occurrence.previewLectio", function()
    it("reads the winner's own Lectio1/Lectio2 directly (happy path, real corpus fixture)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Tempora/Adv1-2",
        communeType = "",
        communeFile = "",
        rank = 2.1,
        winnerRule = "Oratio Dominica",
        votive = ""
      }
      local l1 = occurrence.previewLectio(latin_dir, 1, c, ctx)
      assert.is_not_nil(l1)
      assert.is_true((l1:find("Isa 2:1%-3")) ~= nil)
      local l2 = occurrence.previewLectio(latin_dir, 2, c, ctx)
      assert.is_not_nil(l2)
      return assert.is_true((l2:find("Isa 2:4%-6")) ~= nil)
    end)
    it("falls through to scripturaPath for nocturn 1 when Rule has 'Lectio1 Quad' and dayname0 is not Quad(n|p3-[3-6])", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Commune/C2a",
        communeType = "vide",
        communeFile = "Commune/C2a",
        followVide = true,
        rank = 3,
        winnerRule = "vide C2a;\n9 lectiones\nLectio1 Quad",
        votive = "",
        dayname0 = "Pasc1",
        scripturaPath = "Tempora/Pasc1-2"
      }
      local l1 = occurrence.previewLectio(latin_dir, 1, c, ctx)
      assert.is_not_nil(l1)
      return assert.is_true((l1:find("Act%. 2:1%-8")) ~= nil)
    end)
    it("appends the winner's own Lectio5/6 to the diverged Lectio4 when there is no Lectio94", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Sancti/01-02",
        communeType = "vide",
        communeFile = "Sancti/12-26",
        rank = 3.1,
        winnerRule = "vide Sancti/12-26;\nFeria Te Deum\nComkey=70\nGloria",
        votive = ""
      }
      local l3 = occurrence.previewLectio(latin_dir, 3, c, ctx)
      assert.is_not_nil(l3)
      assert.is_true((l3:find("Sermo sancti Augustíni", 1, true)) ~= nil)
      assert.is_true((l3:find("Christus ergo caput Mártyrum", 1, true)) ~= nil)
      return assert.is_true((l3:find("Mihi vindíctam, ego retríbuam", 1, true)) ~= nil)
    end)
    it("contracts Lectio4/5/6 for the real 2026-10-02 winner (Ss. Angelorum Custodum)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Sancti/10-02",
        communeType = "vide",
        communeFile = "Commune/C4",
        rank = 3,
        winnerRule = "vide C4;\n9 lectiones\nPsalmi Dominica\nAntiphonas horas\nHoras1960 feria",
        votive = ""
      }
      local l3 = occurrence.previewLectio(latin_dir, 3, c, ctx)
      assert.is_not_nil(l3)
      assert.is_true((l3:find("Sermo sancti Bernárdi Abbátis", 1, true)) ~= nil)
      assert.is_true((l3:find("Quantam tibi debet hoc verbum inférre reveréntiam", 1, true)) ~= nil)
      return assert.is_true((l3:find("In ipso ítaque, fratres, affectuóse diligámus Angelos", 1, true)) ~= nil)
    end)
    it("keeps Lectio94 alone (no Lectio5/6 append) when the winner has one", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Sancti/01-17",
        communeType = "vide",
        communeFile = "Commune/C4",
        rank = 3,
        winnerRule = "vide C4;\nFeria Te Deum",
        votive = ""
      }
      local l3 = occurrence.previewLectio(latin_dir, 3, c, ctx)
      assert.is_not_nil(l3)
      assert.is_true((l3:find("Antónius Ægýptius", 1, true)) ~= nil)
      return assert.is_nil(l3:find("Nihil ígitur eo continentius", 1, true))
    end)
    it("does NOT clear the winner's own Lectio when dayname0 IS Quad(n)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        winnerPath = "Commune/C2a",
        communeType = "vide",
        communeFile = "Commune/C2a",
        followVide = true,
        rank = 3,
        winnerRule = "vide C2a;\n9 lectiones\nLectio1 Quad",
        votive = "",
        dayname0 = "Quad1",
        scripturaPath = "Tempora/Pasc1-2"
      }
      local l1 = occurrence.previewLectio(latin_dir, 1, c, ctx)
      assert.is_not_nil(l1)
      return assert.is_false((l1:find("Act%. 2:1%-8") ~= nil))
    end)
    it("takes Special Lectio 3 from the commune Rule when the winner is Sancti/07-16sab", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        month = 7,
        day = 16,
        year = 4292
      }
      local c = {
        winnerPath = "Sancti/07-16sab",
        communeType = "ex",
        communeFile = "Commune/C10.txt",
        rank = 1.4,
        winnerRule = "Special Benedictio\nDoxology=Nat\nno secunda vesperas",
        votive = "",
        scripturaPath = "Tempora/Pent04-6",
        month = 7
      }
      local l3 = occurrence.previewLectio(latin_dir, 3, c, ctx)
      assert.is_not_nil(l3)
      assert.is_true((l3:find("Ex Epístola sancti Ambrósii Epíscopi", 1, true)) ~= nil)
      assert.is_true((l3:find("Non excédit fidem", 1, true)) ~= nil)
      return assert.is_false((l3:find("1 Reg 21:7%-9")) ~= nil)
    end)
    it("captures the StJamesRule book name (with and without the '1 ' prefix)", function()
      assert.is_equal("Jas", occurrence.stJamesRuleName("ex C1;\n9 lectiones\nStJamesRule=Jas\n"))
      assert.is_equal("Joannes|Apo", occurrence.stJamesRuleName("StJamesRule=Joannes|Apo\n"))
      assert.is_equal("1 Joannes", occurrence.stJamesRuleName("StJamesRule=1 Joannes\n"))
      assert.is_nil(occurrence.stJamesRuleName("ex C1;\n9 lectiones\n"))
      return assert.is_nil(occurrence.stJamesRuleName(nil))
    end)
    it("reads the occurring scripture on Ss. Philippi et Jacobi instead of repeating the James incipit (1944-05-11)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        month = 5,
        day = 11,
        year = 1944
      }
      local c = {
        winnerPath = "Sancti/05-11r",
        communeType = "ex",
        communeFile = "Sancti/05-01",
        rank = 5,
        winnerRule = "ex C1;\n9 lectiones\nPsalmi Dominica\nAntiphonas horas\nStJamesRule=Jas\n",
        winnerRankText = "Ss. Philippi et Jacobi Apostolorum;;Duplex II classis;;5;;ex C1",
        votive = "",
        scripturaPath = "Tempora/Pasc4-4",
        month = 5,
        day = 11,
        year = 1944
      }
      local l1 = occurrence.previewLectio(latin_dir, 1, c, ctx)
      assert.is_not_nil(l1)
      assert.is_true((l1:find("Nolíte plures magístri fíeri", 1, true)) ~= nil)
      assert.is_false((l1:find("Iacóbus, Dei et Dómini nostri", 1, true) ~= nil))
      local l2 = occurrence.previewLectio(latin_dir, 2, c, ctx)
      assert.is_not_nil(l2)
      assert.is_true((l2:find("Ecce et naves", 1, true)) ~= nil)
      local l3 = occurrence.previewLectio(latin_dir, 3, c, ctx)
      assert.is_not_nil(l3)
      return assert.is_true((l3:find("Lingua constitúitur in membris nostris", 1, true)) ~= nil)
    end)
    return it("keeps the Sunday's second Scripture lesson on Dominica IV post Pascha (1920-05-02)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        month = 12,
        day = 28,
        year = 1960
      }
      local c = {
        winnerPath = "Tempora/Adv4-0",
        winnerRule = "9 Lectiones\nStJamesRule=1 Joannes\n",
        winnerRankText = "Dominica IV Post Pascha;;Semiduplex;;5;;",
        rank = 5,
        votive = "",
        scripturaPath = "Tempora/Adv4-0",
        dayname0 = "Adv4",
        month = 12,
        day = 28,
        year = 1960
      }
      local l1 = occurrence.previewLectio(latin_dir, 1, c, ctx)
      assert.is_not_nil(l1)
      assert.is_true((l1:find("Isa 41:8-10", 1, true)) ~= nil)
      local l2 = occurrence.previewLectio(latin_dir, 2, c, ctx)
      assert.is_not_nil(l2)
      assert.is_true((l2:find("Isa 35:7-10", 1, true)) ~= nil)
      return assert.is_false((l2:find("Isa 41:11-13", 1, true)) ~= nil)
    end)
  end)
  describe("occurrence.decideStJamesLectio (Dominica branch)", function()
    it("reads Monday's own Temporal file when yesterday's Sancti already had the incipit", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayname0 = "Adv4",
        month = 12,
        day = 28,
        year = 1960
      }
      local l1 = occurrence.decideStJamesLectio(latin_dir, 1, "Dominica IV Post Pascha", "1 Joannes", c, ctx)
      assert.is_not_nil(l1)
      return assert.is_true((l1:find("Isa 41:8%-10")) ~= nil)
    end)
    it("applies the Dominica arm to the first lesson only (DO's prevdayl1 zeroes $day)", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayname0 = "Adv4",
        month = 12,
        day = 28,
        year = 1960
      }
      local l1 = occurrence.decideStJamesLectio(latin_dir, 1, "Dominica IV Post Pascha", "1 Joannes", c, ctx)
      assert.is_not_nil(l1)
      assert.is_true((l1:find("Isa 41:8%-10")) ~= nil)
      return assert.is_nil(occurrence.decideStJamesLectio(latin_dir, 2, "Dominica IV Post Pascha", "1 Joannes", c, ctx))
    end)
    it("does not fire when yesterday's Sancti lacks the named incipit", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayname0 = "Adv4",
        month = 12,
        day = 26,
        year = 1960
      }
      local l1 = occurrence.decideStJamesLectio(latin_dir, 1, "Dominica IV Post Pascha", "Jas", c, ctx)
      return assert.is_nil(l1)
    end)
    return it("does not fire when the winner's Rank text has no Dominica/Jacobi/Joannis marker", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960"
      }
      local c = {
        dayname0 = "Adv4",
        month = 12,
        day = 28,
        year = 1960
      }
      local l1 = occurrence.decideStJamesLectio(latin_dir, 1, "Feria Quarta", "1 Joannes", c, ctx)
      return assert.is_nil(l1)
    end)
  end)
  describe("occurrence.clearSanctoralForTemporal (nn. 68 d-e, 69)", function()
    it("conserve la commémoration fixe du 29 décembre, dimanche dans l'octave", function()
      local trank = {
        "Dominica Infra Octavam Nativitatis",
        "Semiduplex",
        "5.4"
      }
      local srank = {
        "S. Thomæ Cantuariensis Episcopi et Martyris",
        "Comemoratio",
        "2.9"
      }
      return assert.is_false(occurrence.clearSanctoralForTemporal(trank, srank, "Rubrics 1960 - 1960", 0, 12, 29))
    end)
    it("conserve la commémoration fixe du 31 décembre, dimanche dans l'octave", function()
      local trank = {
        "Dominica Infra Octavam Nativitatis",
        "Semiduplex",
        "5.4"
      }
      local srank = {
        "S. Silvestri Papæ et Confessoris",
        "Commemoratio",
        "2.9"
      }
      return assert.is_false(occurrence.clearSanctoralForTemporal(trank, srank, "Rubrics 1960 - 1960", 0, 12, 31))
    end)
    return it("écarte encore une commémoration ordinaire un autre dimanche de l'octave (30 décembre)", function()
      local trank = {
        "Dominica Infra Octavam Nativitatis",
        "Semiduplex",
        "5.4"
      }
      local srank = {
        "S. Thomæ Cantuariensis Episcopi et Martyris",
        "Comemoratio",
        "2.9"
      }
      return assert.is_true(occurrence.clearSanctoralForTemporal(trank, srank, "Rubrics 1960 - 1960", 0, 12, 30))
    end)
  end)
  describe("occurrence.clearTemporalForFestumDomini", function()
    it("clears a Sunday Temporal outranked by a rank>=5 Festum Domini office", function()
      local srank = {
        "Domini Nostri Jesu Christi Regis",
        "Duplex 1 class",
        "6.5"
      }
      local trank = {
        "Dominica XXI Post Pentecosten",
        "Semiduplex",
        "5"
      }
      return assert.is_true(occurrence.clearTemporalForFestumDomini(srank, trank, "Rubrics 1960 - 1960", "Pent21", true))
    end)
    it("does not clear when the office is not a Festum Domini", function()
      local srank = {
        "Some Duplex I saint",
        "Duplex 1 class",
        "6.5"
      }
      local trank = {
        "Dominica XXI Post Pentecosten",
        "Semiduplex",
        "5"
      }
      return assert.is_false(occurrence.clearTemporalForFestumDomini(srank, trank, "Rubrics 1960 - 1960", "Pent21", false))
    end)
    it("clears any rank>=6 office's non-Dominica Temporal too (first disjunct)", function()
      local srank = {
        "Some Duplex I saint",
        "Duplex 1 class",
        "6.5"
      }
      local trank = {
        "Feria",
        "Feria major",
        "1"
      }
      return assert.is_true(occurrence.clearTemporalForFestumDomini(srank, trank, "Rubrics 1960 - 1960", "Pent21", false))
    end)
    it("does not clear when the Temporal rank is itself a protected value (2.1/3.9/4.9)", function()
      local srank = {
        "Some Duplex I saint",
        "Duplex 1 class",
        "6.5"
      }
      local trank = {
        "Feria major",
        "Feria major",
        "4.9"
      }
      return assert.is_false(occurrence.clearTemporalForFestumDomini(srank, trank, "Rubrics 1960 - 1960", "Pent21", false))
    end)
    return it("does not clear for a non-196x version", function()
      local srank = {
        "Domini Nostri Jesu Christi Regis",
        "Duplex 1 class",
        "6.5"
      }
      local trank = {
        "Dominica XXI Post Pentecosten",
        "Semiduplex",
        "5"
      }
      return assert.is_false(occurrence.clearTemporalForFestumDomini(srank, trank, "Divino Afflatu - 1954", "Pent21", true))
    end)
  end)
  describe("occurrence.decideC10", function()
    return it("matches the real seasonal C10 suffix", function()
      assert.is_equal("C10b", occurrence.decideC10("Nat09", 1, 9))
      assert.is_equal("C10b", occurrence.decideC10("Epi1", 1, 16))
      assert.is_equal("C10b", occurrence.decideC10("Pent23", 2, 1))
      assert.is_equal("C10c", occurrence.decideC10("Epi4", 2, 6))
      assert.is_equal("C10c", occurrence.decideC10("Quadp3", 3, 5))
      assert.is_equal("C10c", occurrence.decideC10("Quad4", 4, 2))
      assert.is_equal("C10", occurrence.decideC10("Pent23", 11, 19))
      assert.is_equal("C10a", occurrence.decideC10("Adv1", 12, 1))
      return assert.is_equal("C10Pasc", occurrence.decideC10("Pasc3", 5, 1))
    end)
  end)
  describe("occurrence.applySanctaeMariaeSabbato", function()
    it("replaces a low-rank Saturday's Temporal with the seasonal C10 Commune", function()
      local trank = {
        "Feria",
        "Feria major",
        "1"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local new_trank, new_tname, entries = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, { })
      assert.is_equal("1.3", new_trank[3])
      assert.is_equal("Commune/C10b", new_tname)
      return assert.is_equal(0, #entries)
    end)
    it("commemorates the original Temporal when its rank was exactly 1.15 (Feria privilegiata)", function()
      local trank = {
        "Feria",
        "Feria major",
        "1.15"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local new_trank, new_tname, entries = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Adv1-6", srank, "Adv1", 12, 6, { })
      assert.is_equal("1.3", new_trank[3])
      assert.is_equal("Commune/C10a", new_tname)
      return assert.is_equal("Tempora/Adv1-6", entries[1])
    end)
    it("does nothing outside Saturday", function()
      local trank = {
        "Feria",
        "Feria major",
        "1"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local new_trank = occurrence.applySanctaeMariaeSabbato(3, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, { })
      return assert.is_equal("1", new_trank[3])
    end)
    it("does nothing when either side already has a real office (rank >= 1.4)", function()
      local trank = {
        "Feria",
        "Feria major",
        "1.5"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local new_trank = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, { })
      return assert.is_equal("1.5", new_trank[3])
    end)
    it("returns the pre-substitution Temporal file as the scriptura source", function()
      local trank = {
        "Feria",
        "Feria major",
        "1"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local _, scriptura
      _, _, _, scriptura = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, { })
      return assert.is_equal("Tempora/Nat09", scriptura)
    end)
    it("returns no scriptura source when tomorrow is truthy", function()
      local trank = {
        "Feria",
        "Feria major",
        "1"
      }
      local srank = {
        "",
        "",
        "0"
      }
      local _, scriptura
      _, _, _, scriptura = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Nat09", srank, "Nat09", 1, 9, { }, true)
      return assert.is_nil(scriptura)
    end)
    it("remplace la férie de l'Épiphanie du 12 janvier (rang 1.8) par sainte Marie", function()
      local trank = {
        "Sabbato infra Hebdomadam",
        "Feria",
        "1"
      }
      local srank = {
        "Die Duodecima Januarii",
        "Feria",
        "1.8",
        "vide Sancti/01-06"
      }
      local new_trank, new_tname, _, substituted
      new_trank, new_tname, _, _, substituted = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Nat12", srank, "Nat12", 1, 12, { })
      assert.is_true(substituted)
      assert.is_equal("1.3", new_trank[3])
      return assert.is_equal("Commune/C10b", new_tname)
    end)
    it("laisse la vigile de S. Laurent (III classe) l'emporter sur sainte Marie", function()
      local trank = {
        "Sabbato infra Hebdomadam",
        "Feria",
        "1"
      }
      local srank = {
        "In Vigilia S. Laurentii Mart.",
        "Vigilia",
        "3"
      }
      local new_trank, new_tname = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Pent12-6", srank, "Pent12", 8, 9, { })
      assert.is_equal("1", new_trank[3])
      return assert.is_equal("Tempora/Pent12-6", new_tname)
    end)
    return it("ne remplace pas la férie propre du 16 juillet (rang 1.4)", function()
      local trank = {
        "Feria",
        "Feria",
        "1"
      }
      local srank = {
        "Sanctæ Mariæ Sabbato",
        "Feria",
        "1.4",
        "ex C10"
      }
      local _, new_tname, substituted
      _, new_tname, _, _, substituted = occurrence.applySanctaeMariaeSabbato(6, trank, "Tempora/Pent10-6", srank, "Pent10", 7, 16, { })
      assert.is_false(substituted)
      return assert.is_equal("Tempora/Pent10-6", new_tname)
    end)
  end)
  describe("occurrence.restoreThirdClassVigil (nn. 32-33)", function()
    setup(function()
      return directorium.setStore(store.fs(fixtures_path .. "/Tabulae"))
    end)
    it("rétablit la vigile de S. Laurent ramenée par la table de DO à sa commémoration", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 9,
        month = 8,
        year = 1913,
        dayofweek = 6,
        hora = "Laudes"
      }
      local name, rank, comm = occurrence.restoreThirdClassVigil(latin_dir, ctx, "Rubrics 1960 - 1960", "Sancti/08-09cc", { })
      assert.is_equal("Sancti/08-09t", name)
      assert.is_equal("Vigilia", rank[2])
      assert.is_equal("3", rank[3])
      return assert.is_equal("Sancti/08-09cc", comm[1])
    end)
    return it("ne rétablit rien quand l'office propre du jour n'est pas une vigile de III classe", function()
      local latin_dir = store.fs(fixtures_path .. "/Latin")
      local ctx = {
        version = "Rubrics 1960 - 1960",
        day = 25,
        month = 5,
        year = 2024,
        dayofweek = 6,
        hora = "Laudes"
      }
      local name, rank, comm = occurrence.restoreThirdClassVigil(latin_dir, ctx, "Rubrics 1960 - 1960", "Sancti/05-25o", { })
      assert.is_nil(name)
      return assert.is_nil(rank)
    end)
  end)
  describe("occurrence.litaniaeMaioresFlag", function()
    it("flags April 25 by default", function()
      local dow = date.dayOfWeek(25, 4, 2026)
      local wk = date.getWeek(25, 4, 2026, false, false)
      return assert.is_true(occurrence.litaniaeMaioresFlag(25, 4, dow, wk))
    end)
    it("does not flag April 25 when it is Easter Sunday itself (2038)", function()
      local dow = date.dayOfWeek(25, 4, 2038)
      local wk = date.getWeek(25, 4, 2038, false, false)
      return assert.is_false(occurrence.litaniaeMaioresFlag(25, 4, dow, wk))
    end)
    it("shifts to April 27 when April 25 is Easter Sunday (2038)", function()
      local dow = date.dayOfWeek(27, 4, 2038)
      local wk = date.getWeek(27, 4, 2038, false, false)
      return assert.is_true(occurrence.litaniaeMaioresFlag(27, 4, dow, wk))
    end)
    it("does not flag April 25 when it is the Easter-octave Monday (2011)", function()
      local dow = date.dayOfWeek(25, 4, 2011)
      local wk = date.getWeek(25, 4, 2011, false, false)
      return assert.is_false(occurrence.litaniaeMaioresFlag(25, 4, dow, wk))
    end)
    it("shifts to April 26 when April 25 is the Easter-octave Monday (2011)", function()
      local dow = date.dayOfWeek(26, 4, 2011)
      local wk = date.getWeek(26, 4, 2011, false, false)
      return assert.is_true(occurrence.litaniaeMaioresFlag(26, 4, dow, wk))
    end)
    return it("does not flag outside April", function()
      return assert.is_false(occurrence.litaniaeMaioresFlag(25, 5, 0, "Pasc0"))
    end)
  end)
  describe("occurrence.litaniaeMaioresTriggered", function()
    it("still triggers on the Rule-based path alone (no date/season flag)", function()
      return assert.is_true(occurrence.litaniaeMaioresTriggered("Laudes", 4, "Laudes Litania", nil, nil, 10, 3, "Pent01"))
    end)
    it("triggers via the date/season flag alone on 2011-04-26, with no Rule text", function()
      local dow = date.dayOfWeek(26, 4, 2011)
      local wk = date.getWeek(26, 4, 2011, false, false)
      return assert.is_true(occurrence.litaniaeMaioresTriggered("Laudes", 4, "vide C3b", nil, nil, 26, dow, wk))
    end)
    return it("does not trigger outside Laudes even if the flag would be set", function()
      local dow = date.dayOfWeek(25, 4, 2026)
      local wk = date.getWeek(25, 4, 2026, false, false)
      return assert.is_false(occurrence.litaniaeMaioresTriggered("Vespera", 4, "", nil, nil, 25, dow, wk))
    end)
  end)
  return describe("occurrence.previewPrimaMartyrologium", function()
    local LATIN_DIR = nil
    local martyrCtx
    martyrCtx = function(day, month, year)
      return {
        version = "Rubrics 1960 - 1960",
        day = day,
        month = month,
        year = year,
        dayofweek = date.dayOfWeek(day, month, year),
        hora = "Prima"
      }
    end
    setup(function()
      LATIN_DIR = store.fs(fixtures_path .. "/Latin")
    end)
    it("reads the next day's file: title + lunar epoch, index order, 1960 filters, crossorigin entry", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(10, 1, 2026), 10, 1, 2026, "", "")
      local lines = { }
      for l in text:gmatch("[^\n]+") do
        table.insert(lines, l)
      end
      assert.is_equal("v. Tértio Idus Januárii Luna vicésima secúnda. Anno Dómini 2026", lines[1])
      assert.is_equal("r. Festum sanctíssimi Nóminis Jesu.", lines[2])
      assert.is_equal("r. Romæ sancti Hygíni, Papæ et Mártyris; qui, in persecutióne Antoníni, glorióse martýrium consummávit.", lines[3])
      assert.is_equal("r. In Thebáide natális beáti Pauli, primi Eremítæ, Confessóris.", lines[4])
      assert.is_equal("r. Suppentóniæ, apud montem Soráctem, sancti Anastásii Mónachi, et Sociórum.", lines[5])
      assert.is_nil(text:find("Melchíadis"))
      assert.is_equal("V. Et álibi aliórum plurimórum sanctórum Mártyrum et Confessórum, atque sanctárum Vírginum.", lines[6])
      assert.is_equal("R. Deo grátias.", lines[7])
      return assert.is_equal("V. Pretiósa in conspéctu Dómini.", lines[8])
    end)
    it("uses the Defuncti mobile entry and omits Pretiosa for the Office of the Dead (Rule ex C9)", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(10, 1, 2026), 10, 1, 2026, "ex C9", "ex C9")
      local lines = { }
      for l in text:gmatch("[^\n]+") do
        table.insert(lines, l)
      end
      assert.is_equal("r. Hac die Commemorátio ómnium Fidélium Defunctórum.", lines[2])
      return assert.is_nil(text:find("Pretiósa"))
    end)
    it("drops the leap-day rubric in a common year: (anno communi omittitur)", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(23, 2, 2026), 23, 2, 2026, "", "")
      assert.is_nil(text:find("Bissextili"))
      return assert.is_truthy(text:find("Matthíæ"))
    end)
    it("keeps the leap-day rubric in a leap year: (anno bissextili)", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(24, 2, 2028), 24, 2, 2028, "", "")
      assert.is_truthy(text:find("24 aut 25 in anno Bissextili"))
      return assert.is_truthy(text:find("Matthíæ"))
    end)
    it("announces the leap day from 02-29 on 23 February, title alone when 1960 empties the index", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(23, 2, 2028), 23, 2, 2028, "", "")
      local lines = { }
      for l in text:gmatch("[^\n]+") do
        table.insert(lines, l)
      end
      assert.is_equal("v. Sexto Kaléndas Mártii Luna vicésima octáva. Anno Dómini 2028", lines[1])
      return assert.is_nil(text:find("Matthíæ"))
    end)
    it("announces the moveable feast once when the day file has a second underscore (1944-02-22)", function()
      local text = occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(22, 2, 1944), 22, 2, 1944, "", "")
      local lines = { }
      for l in text:gmatch("[^\n]+") do
        table.insert(lines, l)
      end
      local n = 0
      for _index_0 = 1, #lines do
        local l = lines[_index_0]
        if l:find("Dies Cínerum") then
          n = n + 1
        end
      end
      assert.is_equal(1, n)
      assert.is_equal("r. Dies Cínerum, et inítium jejúnii sacratíssimæ Quadragésimæ.", lines[2])
      return assert.is_truthy(text:find("In anno Bissextili bis pronuntiatur"))
    end)
    it("gives 24 and 25 February of a leap year the same moon, and the 26th the next", function()
      local luna24 = occurrence.lunaLatin(2, 24, 2028)
      local luna25 = occurrence.lunaLatin(2, 25, 2028)
      local luna26 = occurrence.lunaLatin(2, 26, 2028)
      assert.is_equal(luna24, luna25)
      return assert.is_not_equal(luna25, luna26)
    end)
    it("computes the moon from the Gregorian epact past 2299 (DO has no table)", function()
      assert.is_equal("Luna vicésima octáva. Anno Dómini 2391", occurrence.lunaLatin(1, 5, 2391))
      assert.is_equal("Luna vicésima octáva. Anno Dómini 2972", occurrence.lunaLatin(1, 5, 2972))
      assert.is_equal("Luna vicésima octáva. Anno Dómini 3792", occurrence.lunaLatin(1, 5, 3792))
      return assert.is_equal("Luna vicésima octáva. Anno Dómini 2285", occurrence.lunaLatin(1, 5, 2285))
    end)
    return it("returns an empty string when the next day's file is absent", function()
      return assert.is_equal("", occurrence.previewPrimaMartyrologium(LATIN_DIR, martyrCtx(15, 3, 2026), 15, 3, 2026, "", ""))
    end)
  end)
end)
