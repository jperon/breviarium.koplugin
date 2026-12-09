-- Headless functional smoke test: downloads the real divinum-officium
-- data (network), builds the local SQLite cache, then generates a real
-- 1962 office end-to-end through the actual plugin code (not the busted
-- test harness). Run via: dev-tools/emu-luajit.sh smoketest.lua

-- Setup `ffi.load` override and 'loadlib' helper.
require("ffi/loadlib")
-- Real KOReader search-path setup (common/frontend/ffi + lpeg.so etc.) --
-- must run before anything else, exactly as reader.lua itself does.
require("setupkoenv")

-- reader.lua's own bootstrap: Device probing (SDL backend) reads
-- G_reader_settings, so this has to exist before anything requires it.
local DataStorage = require("datastorage")
G_reader_settings = require("luasettings"):open(DataStorage:getDataDir() .. "/settings.reader.lua")

local script_dir = debug.getinfo(1, "S").source:match("@(.*/)")
package.path = script_dir .. "?.lua;" .. script_dir .. "?/init.lua;" ..
    script_dir .. "lib/?.lua;" .. script_dir .. "lib/?/init.lua;" .. package.path

-- Stub the UI pieces the plugin touches so this can run without a real
-- event loop / display -- captures what would have been shown instead.
-- MoonScript's `\` method-call syntax always passes self as the first
-- argument (e.g. `UIManager\show w` compiles to `UIManager.show(UIManager,
-- w)`) -- these stubs must accept (self, ...) accordingly.
package.loaded["ui/uimanager"] = { show = function(_self, w) _G.LAST_SHOWN = w end }
package.loaded["ui/widget/infomessage"] = { new = function(_self, t) return t end }
package.loaded["ui/widget/datetimewidget"] = {}
package.loaded["ui/network/manager"] = { isConnected = function() return true end, isWifiOn = function() return true end }
package.loaded["ui/trapper"] = {
    wrap = function(_self, f) return f() end,
    info = function() end,
    clear = function() end,
    -- runs the function inline (no subprocess) and returns (completed, result)
    dismissableRunInSubprocess = function(_self, f) return true, f() end,
}
-- The real ReaderUI/crengine pulls in the whole app framework (plugin
-- loader, menu system, etc.) -- not needed to prove the plugin writes a
-- real, valid HTML document and hands it the right path; that HTML
-- document itself is what actually gets checked below, on disk.
package.loaded["apps/reader/readerui"] = { showReader = function(_self, path) _G.LAST_SHOWREADER_PATH = path end }
package.loaded["dispatcher"] = { registerAction = function(_self, _name, _opts) end }

-- Preload every plugin module from the tree, not from a hand-maintained
-- list that would fall behind the sources (see dev-tools/register_modules.lua).
package.path = script_dir .. "dev-tools/?.lua;" .. package.path
require("register_modules")(script_dir)

local fetch = require("breviarium_fetch")
local store = require("breviarium_store")
local sqlite = require("breviarium_store_sqlite")
local directorium = require("breviarium_directorium")
local occurrence = require("breviarium_occurrence")

print("== breviarium smoketest: fetching real divinum-officium data (network) ==")
local ok, err = fetch.update(function(msg) print("  progress: " .. tostring(msg)) end)
if not ok then
    print("FAIL: fetch.update failed: " .. tostring(err))
    os.exit(1)
end
print("fetch.update OK")

local db_path = fetch.currentDbPath()
if not db_path then
    print("FAIL: no current db path after fetch.update")
    os.exit(1)
end
print("db_path = " .. db_path)

local data = sqlite.sqlite(db_path)
local latin = store.sub(data, "web/www/horas/Latin")
local tabulae = store.sub(data, "web/www/Tabulae")
directorium.setStore(tabulae)

local VERSION = "Rubrics 1960 - 1960"

-- A real 1962 date, ordinary ferial (Friday after Ash Wednesday 1962: 9
-- March 1962) -- exercises the full occurrence()/concurrence() pipeline
-- against the freshly downloaded real corpus, not fixtures.
local day, month, year = 9, 3, 1962

local ok2, result = pcall(occurrence.today, latin, VERSION, day, month, year, "Vespera")
if not ok2 or not result then
    print("FAIL: occurrence.today errored: " .. tostring(result))
    os.exit(1)
end

print(string.format("== 9/3/1962 Vespera: winner=%s rank=%s vespera=%s commemoratio=%s ==",
    tostring(result.winner), tostring(result.rank), tostring(result.vespera), tostring(result.commemoratio)))

if not result.winner or result.winner == "" then
    print("FAIL: empty winner for a real 1962 date")
    os.exit(1)
end

local matutinum_ok, matutinum_result = pcall(occurrence.today, latin, VERSION, day, month, year, "Matutinum")
if not matutinum_ok or not matutinum_result then
    print("FAIL: occurrence.today (Matutinum) errored: " .. tostring(matutinum_result))
    os.exit(1)
end
print(string.format("== 9/3/1962 Matutinum: winner=%s rank=%s ==", tostring(matutinum_result.winner), tostring(matutinum_result.rank)))

-- Now exercise the real user-facing entry point: the plugin's own
-- Breviarium:showOfficeForDate, which now writes a real standalone
-- .html file to disk and hands it to ReaderUI:showReader (stubbed above
-- just to capture the path -- the real crengine app framework isn't
-- needed to prove the file itself is right; that's checked on disk).
local plugin = require("breviarium_plugin")
local show_ok, show_err = pcall(function() plugin:showOfficeForDate(day, month, year) end)
if not show_ok then
    print("FAIL: showOfficeForDate errored: " .. tostring(show_err))
    os.exit(1)
end

if not _G.LAST_SHOWREADER_PATH then
    print("FAIL: showOfficeForDate never called ReaderUI:showReader")
    os.exit(1)
end
print("== ReaderUI:showReader path: " .. _G.LAST_SHOWREADER_PATH .. " ==")

local f = io.open(_G.LAST_SHOWREADER_PATH, "r")
if not f then
    print("FAIL: the .html file handed to ReaderUI:showReader doesn't exist on disk")
    os.exit(1)
end
local text = f:read("*a")
f:close()

print("== Rendered office HTML length: " .. #text .. " chars ==")
print("== First 800 chars: ==")
print(text:sub(1, 800))

if not text:find("<style>", 1, true) then
    print("FAIL: rendered HTML has no embedded <style> (rubric CSS)")
    os.exit(1)
end
if not text:find('class="ri"', 1, true) then
    print("FAIL: rendered HTML has no rubric-styled (class=\"ri\") span")
    os.exit(1)
end
if not text:find("Matutinum", 1, true) then
    print("FAIL: rendered HTML has no Matutinum section")
    os.exit(1)
end
if not text:find("Vesperæ", 1, true) then
    print("FAIL: rendered HTML has no Vesperæ section")
    os.exit(1)
end

print("== ALL CHECKS PASSED ==")
os.exit(0)
