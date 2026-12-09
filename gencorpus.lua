-- Standalone headless corpus generator (throwaway verification tool, not
-- shipped): loops over every day of a given year and writes the port's
-- assembled HTML for each hora to <outdir>/<date>/<hora>.html, splitting
-- showOfficeForDate's single combined file by its own "--- Hora ---"
-- section markers (see plugin.moon's htmlizeOffice/showOfficeForDate).
--
-- Environment variables:
--   GENCORPUS_YEAR         year to generate (default 2026)
--   GENCORPUS_OUTDIR       output directory (default /tmp/port_corpus)
--   GENCORPUS_ONLY_DATE    generate only this YYYY-MM-DD
--   GENCORPUS_FROM_DATE    skip every date before this YYYY-MM-DD
--   GENCORPUS_DATADIR      fetch.getBaseDir override: use this directory for
--                          fetch's cache/data/settings instead of the
--                          reader's own DataStorage dir (created if missing)
--   GENCORPUS_ZIP_URL      fetch.setZipUrl override (repo/branch zip to fetch)
--   GENCORPUS_REFRESH=1    call fetch.update even if a database already exists
--   GENCORPUS_TRANSFERS    "tables" = committed Transfer tables, "calcul"
--                          (default) = recomputed 1960 translations
--
-- If a hora's section heading is absent from the generated HTML, an
-- ERROR.txt is written in that day's directory instead of an empty
-- <hora>.html (never write an empty file silently).
-- Setup `ffi.load` override and 'loadlib' helper.
require("ffi/loadlib")
require("setupkoenv")

local DataStorage = require("datastorage")
G_reader_settings = require("luasettings"):open(DataStorage:getDataDir() .. "/settings.reader.lua")

local script_dir = debug.getinfo(1, "S").source:match("@(.*/)")
package.path = script_dir .. "?.lua;" .. script_dir .. "?/init.lua;" ..
    script_dir .. "lib/?.lua;" .. script_dir .. "lib/?/init.lua;" .. package.path

package.loaded["ui/uimanager"] = { show = function(_self, w) _G.LAST_SHOWN = w end }
package.loaded["ui/widget/infomessage"] = { new = function(_self, t) return t end }
package.loaded["ui/widget/datetimewidget"] = {}
package.loaded["ui/network/manager"] = { isConnected = function() return true end, isWifiOn = function() return true end }
-- Trapper's real API (frontend/ui/trapper.lua) is always called as a
-- method from plugin.moon (`Trapper\wrap`, `Trapper\info`,
-- `Trapper\clear!`, `Trapper\dismissableRunInSubprocess`), so every mock
-- below takes `self` as its first argument, like the real module.
-- dismissableRunInSubprocess reproduces trapper.lua:500-505's own
-- non-coroutine fallback verbatim (`return true, task()`): task() runs in
-- this very process, no fork, and its return values are passed through
-- after `true` (not dismissed) -- plugin.moon:3155 destructures them as
-- `completed, html`.
package.loaded["ui/trapper"] = {
    current_widget = nil,
    wrap = function(self, f) return f() end,
    info = function(self, text) end,
    clear = function(self) end,
    dismissableRunInSubprocess = function(self, task) return true, task() end,
}
package.loaded["apps/reader/readerui"] = { showReader = function(_self, path) _G.LAST_SHOWREADER_PATH = path end }
package.loaded["dispatcher"] = { registerAction = function(_self, _name, _opts) end }

-- Preload every plugin module from the tree, not from a hand-maintained
-- list that would fall behind the sources (see dev-tools/register_modules.lua).
package.path = script_dir .. "dev-tools/?.lua;" .. package.path
require("register_modules")(script_dir)

-- Translation switch: the renderer uses the recomputed 1960 translations by
-- default (directorium.use_computed_transfers = true). "tables" restores the
-- committed Transfer/Stransfer tables for whole-corpus comparisons against
-- the Perl reference; anything else is a configuration error, not a silent
-- fallback. Decide before any rendering fills the computed-transfer cache.
local directorium = require("breviarium_directorium")
local transfers_mode = os.getenv("GENCORPUS_TRANSFERS") or "calcul"
if transfers_mode ~= "tables" and transfers_mode ~= "calcul" then
    error("GENCORPUS_TRANSFERS: valeur invalide '" .. tostring(transfers_mode) .. "' (attendu 'tables' ou 'calcul')")
end
if transfers_mode == "tables" then
    directorium.use_computed_transfers = false
    if directorium.computed_transfer_cache then
        directorium.computed_transfer_cache = {}
    end
end
io.stderr:write("translations : " .. transfers_mode .. "\n")

local fetch = require("breviarium_fetch")

-- Point fetch at a private data directory, if asked, BEFORE anything calls
-- into it. Every path fetch derives (getCacheDir/getDataParentDir/
-- getOfficeDir/getSettings/currentDbPath/update) goes through
-- fetch.getBaseDir! (fetch.moon:25-49, 89-90, 137-169), so overriding that
-- one function is enough; the subdirectories are lfs.mkdir'd by fetch
-- itself on first use.
local datadir = os.getenv("GENCORPUS_DATADIR")
if datadir and datadir ~= "" then
    datadir = datadir:gsub("/+$", "")
    if datadir == "" then datadir = "/" end
    os.execute("mkdir -p '" .. datadir:gsub("'", "'\\''") .. "'")
    fetch.getBaseDir = function() return datadir end
    print("== gencorpus: data dir override = " .. datadir .. " ==")
end

-- Persist a zip-URL override through fetch's own settings, again before any
-- download happens. fetch.setZipUrl(url) (fetch.moon:61-66) writes
-- "repo_zip_url" into <base dir>/settings.lua, which fetch.getZipUrl reads.
local zip_url = os.getenv("GENCORPUS_ZIP_URL")
if zip_url and zip_url ~= "" then
    fetch.setZipUrl(zip_url)
    print("== gencorpus: zip url = " .. zip_url .. " ==")
end

print("== gencorpus: ensuring local divinum-officium data ==")
local refresh = os.getenv("GENCORPUS_REFRESH") == "1"
local db_path = fetch.currentDbPath()
if refresh or not db_path then
    local ok, err = fetch.update(function(msg) print("  progress: " .. tostring(msg)) end)
    if not ok then
        print("FAIL: fetch.update failed: " .. tostring(err))
        os.exit(1)
    end
    db_path = fetch.currentDbPath()
end
print("db_path = " .. tostring(db_path))
if not db_path then
    print("FAIL: no database available")
    os.exit(1)
end

local plugin = require("breviarium_plugin")

-- Verification-only annotations (never part of the shipped office text):
-- rubricae_check needs each commemoration's class, which the port itself
-- resolves from the source [Rank]. Record the resolved [Rank] reads of the
-- hour currently being rendered and write the numeric class on the
-- commemoration's <span class="ri"> as data-rank; write the resolved
-- [Rule]'s "Festum Domini" marker on the day-title span as
-- data-festum-domini. Both are invisible HTML attributes: the office text
-- is unchanged.
local occurrence = require("breviarium_occurrence")
local fileutil = require("breviarium_fileutil")
local officeName = require("breviarium.render.text").officeName
local sqlite = require("breviarium_store_sqlite")
local store = require("breviarium_store")
local ann_data = sqlite.sqlite(db_path)
local ann_latin = store.sub(ann_data, "web/www/horas/Latin")

local results_by_hora = {}
local rank_reads_by_hora = {}
local current_hora = nil
local original_today = occurrence.today
occurrence.today = function(latin, version, day, month, year, hora)
    current_hora = hora
    rank_reads_by_hora[hora] = {}
    local result = original_today(latin, version, day, month, year, hora)
    results_by_hora[hora] = result
    return result
end
local original_read_resolved_section = occurrence.readResolvedSection
occurrence.readResolvedSection = function(latin, file, key, ctx)
    local text = original_read_resolved_section(latin, file, key, ctx)
    if key == "Rank" and text and current_hora and rank_reads_by_hora[current_hora] then
        table.insert(rank_reads_by_hora[current_hora],
            { file = file, text = text, ctx = ctx })
    end
    return text
end

-- Clé de comparaison libellé rendu / libellé du [Rank] : le rendu applique
-- la graphie 1960 (j -> i, v -> u) sur certains noms, pas le [Rank] brut.
-- La comparaison reste littérale pour le reste (aucune classe devinée).
local function label_key(s)
    return (s:lower():gsub("j", "i"):gsub("v", "u"):gsub("%s+", " "))
end

local function rank_numeric(rank_text)
    local field = fileutil.splitAll(rank_text, ";;")[3]
    return field and field:match("^%s*([%d%.]+)")
end

local function annotate_hour(content, hora)
    local result = results_by_hora[hora]
    if not result then return content end

    -- Day title: data-festum-domini from the resolved Rule (inclusions
    -- included: "ex C8" brings the Commune's own "Festum Domini").
    local rule = (result.winnerRule or ""):lower()
    local flag = rule:find("festum domini", 1, true) and "1" or "0"
    local pos = 1
    while true do
        local p = content:find('<span class="rd"', pos, true)
        if not p then break end
        local gt = content:find(">", p + #'<span class="rd"', true)
        if not gt then break end
        local seg = content:sub(gt + 1)
        local lt = seg:find("<", 1, true)
        if lt then seg = seg:sub(1, lt - 1) end
        if seg:find("~", 1, true) then
            local attrs = content:sub(p + #'<span class="rd"', gt - 1)
            if not attrs:find("data-festum-domini", 1, true) then
                local repl = '<span class="rd" data-festum-domini="' .. flag .. '"' .. attrs .. '>'
                content = content:sub(1, p - 1) .. repl .. content:sub(gt + 1)
            end
            break
        end
        pos = gt + 1
    end

    -- Commemorations: only the files the renderer itself got from this
    -- hour's occurrence result are candidates, so a winner's own Rank can
    -- never be mistaken for a commemoration's.
    local allowed = {}
    if result.commemoratio and result.commemoratio ~= "" then
        allowed[result.commemoratio] = true
    end
    for _, entry in ipairs(result.commemoentries or {}) do allowed[entry] = true end
    for _, entry in ipairs(result.ccommemoentries or {}) do allowed[entry] = true end

    local candidates = {}
    for _, read in ipairs(rank_reads_by_hora[hora] or {}) do
        if allowed[read.file] then
            local numeric = rank_numeric(read.text)
            if numeric then
                local texts = { read.text }
                local ok, suffix = pcall(occurrence.monthdayNameSuffix, ann_latin, read.file, read.ctx)
                if ok and suffix and suffix ~= "" then
                    local fields = fileutil.splitAll(read.text, ";;")
                    fields[1] = (fields[1] or "") .. suffix
                    texts[#texts + 1] = table.concat(fields, ";;")
                end
                for _, text in ipairs(texts) do
                    local name = officeName(text, read.file)
                    if name and name ~= "" then
                        local label = "Commemoratio " .. name
                        local key = label_key(label)
                        candidates[key] = candidates[key] or { ranks = {}, label = label }
                        candidates[key].ranks[numeric] = true
                    end
                end
            end
        end
    end

    local usable = {}
    for key, entry in pairs(candidates) do
        local list = {}
        for rank in pairs(entry.ranks) do list[#list + 1] = rank end
        if #list == 1 then
            usable[key] = list[1]
        else
            io.stderr:write("gencorpus: classe ambiguë pour " .. entry.label ..
                " (" .. table.concat(list, ", ") .. ")\n")
        end
    end

    -- Annoter chaque <span class="ri"> de commémoration dont le libellé
    -- correspond à une classe unique, sans toucher au texte.
    local out = {}
    local pos = 1
    while true do
        local s, e, attrs, label =
            content:find('<span class="ri"([^>]*)>(Commemoratio [^<]*)</span>', pos)
        if not s then
            out[#out + 1] = content:sub(pos)
            break
        end
        out[#out + 1] = content:sub(pos, s - 1)
        local rank = usable[label_key(label)]
        if rank and not attrs:find("data-rank", 1, true) then
            out[#out + 1] = '<span class="ri" data-rank="' .. rank .. '"' .. attrs .. '>' ..
                label .. '</span>'
        else
            out[#out + 1] = content:sub(s, e)
        end
        pos = e + 1
    end
    return table.concat(out)
end

local YEAR = tonumber(os.getenv("GENCORPUS_YEAR") or "2026")
local OUTDIR = os.getenv("GENCORPUS_OUTDIR") or "/tmp/port_corpus"
os.execute("mkdir -p " .. OUTDIR)

local HORAS = { "Matutinum", "Laudes", "Vespera", "Tertia", "Sexta", "Nona", "Prima", "Completorium" }

-- The heading text each hora is actually rendered under in the HTML. That
-- text comes from the "--- <title> ---" markers showOfficeForDate writes
-- (plugin.moon:3168 "--- Matutinum ---", :3173 "--- Laudes ---",
-- :3178 "--- Prima ---", :3184 "--- #{hora} ---" for Tertia/Sexta/Nona,
-- :3192 "--- Vesperæ ---", :3197 "--- Completorium ---"), which
-- htmlizeOffice turns into <h2><span class="c">title</span></h2>
-- (plugin.moon:3059). Vespera is the only one whose display title differs
-- from its internal identifier/filename: :3189-3192 notes the title is
-- plural ("Vesperæ", like "Laudes") while the identifier stays "Vespera".
-- Filenames keep the singular "Vespera" as in the reference epubgen2 corpus.
local HORA_TITLES = {
    Matutinum = "Matutinum",
    Laudes = "Laudes",
    Prima = "Prima",
    Tertia = "Tertia",
    Sexta = "Sexta",
    Nona = "Nona",
    Vespera = "Vesperæ",
    Completorium = "Completorium",
}

local function days_in_month(m, y)
    local d = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    if m == 2 and ((y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0) then return 29 end
    return d[m]
end

local function split_sections(html)
    -- htmlizeOffice turns "--- Hora ---" section markers into
    -- <h2><span class="c">Hora</span></h2> headings (see htmlizeLine); split
    -- on those rendered headings rather than the pre-htmlization text.
    local sections = {}
    local positions = {}
    for _, hora in ipairs(HORAS) do
        local title = HORA_TITLES[hora]
        local pat = '<h2><span class="c">' .. title .. '</span></h2>'
        local s = html:find(pat, 1, true)
        if s then
            -- htmlizeOffice emits each hora's own day-title paragraph
            -- (`<p><span class="rd">...</span></p>`, real epubgen2's own
            -- per-hora day/rank title) immediately BEFORE that hora's own
            -- <h2> -- belongs to THIS hora's slice, not the previous
            -- one's tail, even though it textually precedes the <h2>
            -- pattern searched for above. Walk the split point back over
            -- one such paragraph (and the blank line before it) if
            -- present, so it lands in the right hora's file.
            local title_start, title_end = html:find('<p><span class="rd">.-</span></p>\n?')
            while title_start do
                if title_end + 1 == s or title_end + 2 == s then
                    s = title_start
                    break
                end
                title_start, title_end = html:find('<p><span class="rd">.-</span></p>\n?', title_end + 1)
            end
            table.insert(positions, { pos = s, hora = hora })
        end
    end
    table.sort(positions, function(a, b) return a.pos < b.pos end)
    for i, entry in ipairs(positions) do
        local endpos = (positions[i + 1] and positions[i + 1].pos - 1) or #html
        sections[entry.hora] = html:sub(entry.pos, endpos)
    end
    return sections
end

local ONLY_DATE = os.getenv("GENCORPUS_ONLY_DATE")
local FROM_DATE = os.getenv("GENCORPUS_FROM_DATE")

local total, failed = 0, 0
local start = os.time()
for m = 1, 12 do
    for d = 1, days_in_month(m, YEAR) do
        local dateid = string.format("%04d-%02d-%02d", YEAR, m, d)
        if ONLY_DATE and ONLY_DATE ~= dateid then goto continue end
        if FROM_DATE and dateid < FROM_DATE then goto continue end
        total = total + 1
        local daydir = OUTDIR .. "/" .. dateid
        os.execute("mkdir -p " .. daydir)

        results_by_hora = {}
        rank_reads_by_hora = {}
        current_hora = nil
        -- Le 4e argument de showOfficeForDate est `with_cantus` (plugin.moon:175)
        -- : le passer ici ferait choisir l'office chanté, dont l'adapter
        -- renvoie sans rien écrire quand gabc est absent. Le port doit
        -- toujours être généré en version lue, comme dans smoketest.lua.
        local ok, err = pcall(function() plugin:showOfficeForDate(d, m, YEAR) end)
        if not ok then
            failed = failed + 1
            local f = io.open(daydir .. "/ERROR.txt", "w")
            if f then f:write(tostring(err)); f:close() end
        else
            local path = _G.LAST_SHOWREADER_PATH
            if not path then
                failed = failed + 1
                local f = io.open(daydir .. "/ERROR.txt", "w")
                if f then f:write("no file produced (no sections)"); f:close() end
            else
                local rf = io.open(path, "r")
                local text = rf:read("*a")
                rf:close()
                local sections = split_sections(text)
                local missing = {}
                for _, hora in ipairs(HORAS) do
                    local content = sections[hora]
                    if not content or content == "" then
                        table.insert(missing, hora)
                        -- Never leave a stale file from a previous run in
                        -- place of this hora's absent section.
                        os.remove(daydir .. "/" .. hora .. ".html")
                    else
                        content = annotate_hour(content, hora)
                        local of = io.open(daydir .. "/" .. hora .. ".html", "w")
                        of:write(content)
                        of:close()
                    end
                end
                if #missing > 0 then
                    failed = failed + 1
                    local f = io.open(daydir .. "/ERROR.txt", "w")
                    if f then
                        f:write("sections not found in generated HTML: " .. table.concat(missing, ", "))
                        f:close()
                    end
                end
            end
        end
        _G.LAST_SHOWREADER_PATH = nil

        if total % 20 == 0 then
            print(string.format("  progress: %d/%d days (%d failed) elapsed=%ds", total, days_in_month == nil and 0 or total, failed, os.time() - start))
        end
        ::continue::
    end
end

if ann_data then ann_data:close() end

print(string.format("== gencorpus done: %d days, %d failed, elapsed=%ds ==", total, failed, os.time() - start))
