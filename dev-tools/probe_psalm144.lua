-- One-off probe: verify Psalm 144's 8-13a/13b-21 split renders each
-- half-verse exactly once (occurrence.previewPsalm / previewMinorHourPsalmN).
-- Run: luajit dev-tools/probe_psalm144.lua
package.path = "./?.lua;./?/init.lua;./lib/?.lua;./lib/?/init.lua;" .. package.path
package.preload["libs/libkoreader-lfs"] = function() return require("lfs") end
local loadmoonfile = require("moonscript").loadfile

local lib_modules = {
    date = true, fileutil = true, store = true, i18n = true, calendarium = true, office = true, condition = true,
    processconditional = true, setupstring = true, concurrence = true,
    directorium = true, transfers = true, occurrence = true,
}
for _, name in ipairs({ "net", "fetch", "date", "fileutil", "store", "directorium", "office", "condition", "processconditional", "setupstring", "occurrence", "concurrence", "calendarium", "i18n" }) do
    if lib_modules[name] then
        local dotted = "breviarium." .. name
        package.preload[dotted] = package.preload[dotted] or loadmoonfile("./lib/breviarium/" .. name .. ".moon")
        package.preload["breviarium_" .. name] = package.preload["breviarium_" .. name] or function(...)
            return require(dotted)
        end
    else
        local module_name = "breviarium_" .. name
        package.preload[module_name] = package.preload[module_name] or loadmoonfile("./" .. name .. ".moon")
    end
end

local store = require("breviarium_store")
local occurrence = require("breviarium_occurrence")

local DO_DIR = assert(os.getenv("DO_DIR"), "DO_DIR manquant : checkout de divinum-officium")
local ROOT = DO_DIR .. "/web/www/horas"
local latin = store.sub(store.fs(ROOT), "Latin")

local function mkctx()
    return {
        version = "Rubrics 1960 - 1960",
        day = 16, month = 5, year = 2026,
        dayofweek = 6, hora = "Vespera", missa = false,
        dayname = { "Pasch5-6", "", "" },
        dayname0 = "Pasch5-6",
    }
end

local function countOccurrences(text, pat)
    local n = 0
    for _ in text:gmatch(pat) do n = n + 1 end
    return n
end

-- Day6 Vespera row's own psalm markers (144(1-7), 144(8-13a), 144(13b-21))
local numbers = occurrence.psalmNumbersForDay(latin, 6, "Vespera", mkctx())
print("Day6 Vespera psalm refs:")
for i, ref in ipairs(numbers) do
    print(string.format("  [%d] n=%s v1=%s v1suf=%s v2=%s v2suf=%s",
        i, tostring(ref.n), tostring(ref.v1), tostring(ref.v1suf), tostring(ref.v2), tostring(ref.v2suf)))
end

local ok = true
for i, ref in ipairs(numbers) do
    if ref.n == 144 then
        local text = occurrence.previewPsalm(latin, ref.n, mkctx(), ref.v1, ref.v2, ref.v1suf, ref.v2suf)
        print(string.format("\n--- Psalm144 ref[%d] v1=%s%s v2=%s%s ---",
            i, tostring(ref.v1), ref.v1suf or "", tostring(ref.v2), ref.v2suf or ""))
        print(text)
        local c13a = countOccurrences(text, "144:13a")
        local c13b = countOccurrences(text, "144:13b")
        print(string.format("count 13a=%d 13b=%d", c13a, c13b))
    end
end

-- Aggregate: across ALL Psalm144 refs in the row, each half-verse must
-- appear exactly once total.
local total13a, total13b = 0, 0
for _, ref in ipairs(numbers) do
    if ref.n == 144 then
        local text = occurrence.previewPsalm(latin, ref.n, mkctx(), ref.v1, ref.v2, ref.v1suf, ref.v2suf)
        total13a = total13a + countOccurrences(text, "144:13a")
        total13b = total13b + countOccurrences(text, "144:13b")
    end
end
print(string.format("\nTOTAL across all Psalm144 refs: 13a=%d 13b=%d (expect 1/1)", total13a, total13b))
if total13a ~= 1 or total13b ~= 1 then
    print("FAIL")
    os.exit(1)
else
    print("PASS")
end

-- Non-regression: Psalm 143 split (143(1-8)/143(9-15), no letter suffix)
-- must not lose/duplicate verse 8 or 9.
local p143a = occurrence.previewPsalm(latin, 143, mkctx(), 1, 8)
local p143b = occurrence.previewPsalm(latin, 143, mkctx(), 9, 15)
local c8a = countOccurrences(p143a, "143:8")
local c8b = countOccurrences(p143b, "143:8")
local c9a = countOccurrences(p143a, "143:9")
local c9b = countOccurrences(p143b, "143:9")
print(string.format("\nPsalm143 split: 8 in first=%d/second=%d, 9 in first=%d/second=%d (expect 1/0, 0/1)",
    c8a, c8b, c9a, c9b))
if c8a ~= 1 or c8b ~= 0 or c9a ~= 0 or c9b ~= 1 then
    print("FAIL 143")
    os.exit(1)
end

-- Non-regression: whole (unsplit) psalm, e.g. Psalm 116 (short) rendered
-- with no v1/v2 at all -- must render normally.
local p116 = occurrence.previewPsalm(latin, 116, mkctx())
print("\nPsalm116 (whole, no split):")
print(p116)
if not p116:find("116:1") or not p116:find("116:2") then
    print("FAIL 116")
    os.exit(1)
end

print("\nALL PROBES PASS")
