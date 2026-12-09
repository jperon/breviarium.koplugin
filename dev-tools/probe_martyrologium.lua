-- Direct luajit probe (no KOReader, no emulator): prints the port's own
-- martyrologium text for each YYYY-MM-DD of a list file, so it can be diffed
-- against the real epubgen2 reference with dev-tools/martyrologium_compare.
--
--   luajit dev-tools/probe_martyrologium.lua <latin-dir> <dates.txt>
--
-- <latin-dir> is a plain directory tree of the Latin column
-- (web/www/horas/Latin from the port's zip / current.sqlite3), e.g. a
-- detached worktree of the reference branch:
--
--   git -C "$DO_DIR" worktree add --detach \
--       /tmp/do_ref origin/<reference-branch>
--   luajit dev-tools/probe_martyrologium.lua \
--       /tmp/do_ref/web/www/horas/Latin dates.txt > port.txt
--
-- or a tree dumped out of the port's own database, which is what the port
-- actually reads (read-only):
--
--   sqlite3 -readonly brevdata/data/current.sqlite3 \
--     "SELECT path, content FROM files WHERE path LIKE 'web/www/horas/Latin/%'" \
--     | ... (or the equivalent script, see martyrologium_compare.moon's doc)
--
-- Output: "###<date>\n<text with newlines as \\n>\n###END\n" per date; an
-- empty text means the function returned "" (no file for the next day).
package.path = "./?.lua;./?/init.lua;./lib/?.lua;./lib/?/init.lua;" .. package.path
package.preload["libs/libkoreader-lfs"] = function() return require("lfs") end
local loadmoonfile = require("moonscript").loadfile
local lib_modules = {
    date = true, fileutil = true, store = true, i18n = true, calendarium = true, office = true, condition = true,
    processconditional = true, setupstring = true, concurrence = true,
    directorium = true, transfers = true, occurrence = true,
}
for _, name in ipairs({ "net", "fetch", "date", "fileutil", "store", "directorium",
                        "office", "condition", "processconditional", "setupstring",
                        "occurrence", "concurrence", "calendarium", "i18n" }) do
    if lib_modules[name] then
        local dotted = "breviarium." .. name
        package.preload[dotted] = loadmoonfile("./lib/breviarium/" .. name .. ".moon")
        package.preload["breviarium_" .. name] = function(...) return require(dotted) end
    else
        package.preload["breviarium_" .. name] = loadmoonfile("./" .. name .. ".moon")
    end
end
local store = require("breviarium_store")
local date = require("breviarium_date")
local occurrence = require("breviarium_occurrence")

local latindir, datesfile = arg[1], arg[2]
assert(latindir and datesfile, "usage: probe_martyrologium.lua <latin-dir> <dates.txt>")
local latin = store.fs(latindir)

-- martyrologium() reads the winner's Rank and Rule; plugin.moon passes
-- result.winnerRankText/winnerRule. Only the Office of the Dead (Rank and
-- Rule "ex C9": the "Defuncti" Mobile entry, no Pretiosa) matters to the
-- martyrologium, so it is the one case stood in for here.
local function officeOfTheDead(month, day)
    return month == 11 and day == 2
end

for iso in io.lines(datesfile) do
    local y, m, d = iso:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if y then
        y, m, d = tonumber(y), tonumber(m), tonumber(d)
        local ctx = {
            version = "Rubrics 1960 - 1960",
            day = d, month = m, year = y,
            dayofweek = date.dayOfWeek(d, m, y),
            hora = "Prima",
        }
        local dead = officeOfTheDead(m, d)
        local rankText = dead and "ex C9" or ""
        local rule = dead and "ex C9" or ""
        local ok, res = pcall(occurrence.previewPrimaMartyrologium, latin, ctx, d, m, y, rule, rankText)
        io.write("###", iso, "\n")
        if ok then
            io.write((tostring(res):gsub("\n", "\\n")), "\n")
        else
            io.write("ERROR: ", tostring(res), "\n")
        end
        io.write("###END\n")
    end
end
