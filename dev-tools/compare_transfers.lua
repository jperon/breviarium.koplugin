#!/usr/bin/env luajit
-- Compares transfers.moon's recomputed annual translation lines with the
-- 1960-tagged lines of the real Transfer/<letter>.txt + <Easter MDD>.txt
-- tables.
--
-- Usage:
--   luajit dev-tools/compare_transfers.lua --data /path/to/do/web/www \
--       [--from 1900] [--to 2100] [--version "Rubrics 1960 - 1960"] [-v]
--
-- --data must point at a web/www tree from a FRESH worktree of the reference branch
-- (never the user's own checkout after a mere fetch; see
-- docs/agents/verification.md).  Exit status: 0 when every difference is a
-- documented, explained one; 1 when an unexplained difference remains.
--
-- Loads the committed .lua siblings of the .moon modules for speed (the
-- Moonscript compiler takes ~20 s to load the whole dependency set).  After
-- editing a .moon file, regenerate its .lua first (see AGENTS.md).

local script = arg[0] or "dev-tools/compare_transfers.lua"
local repo = script:match "^(.*)/dev%-tools/" or "."
package.path = repo .. "/?.lua;" .. repo .. "/?/init.lua;" ..
    repo .. "/lib/?.lua;" .. repo .. "/lib/?/init.lua;" .. package.path

for _, name in ipairs {
    "date", "fileutil", "directorium", "office", "condition",
    "processconditional", "setupstring", "occurrence", "concurrence",
    "transfers",
} do
    local chunk, err = loadfile(repo .. "/lib/breviarium/" .. name .. ".lua")
    if not chunk then
        io.stderr:write("cannot load " .. name .. ".lua: " .. tostring(err) ..
            "\nrun `moonc -p lib/breviarium/" .. name .. ".moon > lib/breviarium/" .. name .. ".lua` first\n")
        os.exit(2)
    end
    local dotted = "breviarium." .. name
    package.preload[dotted] = chunk
    package.preload["breviarium_" .. name] = function(...)
        return require(dotted)
    end
end

local date = require "breviarium_date"
local directorium = require "breviarium_directorium"
local transfers = require "breviarium_transfers"

local opts = {
    data = os.getenv "BREVIARIUM_DO_WWW",
    from = 1900,
    to = 2100,
    version = "Rubrics 1960 - 1960",
    verbose = false,
}

local i = 1
while i <= #arg do
    local a = arg[i]
    if a == "--data" then
        opts.data = arg[i + 1]
        i = i + 2
    elseif a == "--from" then
        opts.from = tonumber(arg[i + 1])
        i = i + 2
    elseif a == "--to" then
        opts.to = tonumber(arg[i + 1])
        i = i + 2
    elseif a == "--version" then
        opts.version = arg[i + 1]
        i = i + 2
    elseif a == "-v" or a == "--verbose" then
        opts.verbose = true
        i = i + 1
    elseif a == "-h" or a == "--help" then
        print([=[Usage: luajit dev-tools/compare_transfers.lua --data <web/www> [--from 1900] [--to 2100] [--version <v>] [-v]]=])
        os.exit(0)
    else
        io.stderr:write("unknown argument: " .. a .. "\n")
        os.exit(2)
    end
end

if not opts.data then
    io.stderr:write("missing --data <path to web/www>\n")
    os.exit(2)
end

-- Filesystem store with positive and negative caching; enough for one run.
local function fs(root)
    local reads, exists = {}, {}
    return {
        read = function(_, path)
            if reads[path] then return reads[path] end
            local f = io.open(root .. "/" .. path, "r")
            if not f then
                reads[path] = {}
                return reads[path]
            end
            local lines = {}
            for line in f:lines() do lines[#lines + 1] = line end
            f:close()
            while #lines > 0 and lines[#lines] == "" do
                table.remove(lines)
            end
            reads[path] = lines
            return lines
        end,
        exists = function(_, path)
            if exists[path] ~= nil then return exists[path] end
            local f = io.open(root .. "/" .. path, "r")
            exists[path] = f ~= nil
            if f then f:close() end
            return exists[path]
        end,
    }
end

local latin = fs(opts.data .. "/horas/Latin")
directorium.setStore(fs(opts.data .. "/Tabulae"))
-- Compare the calculation with the committed tables themselves.  directorium
-- now merges the recomputed annual translations into its transfer maps by
-- default; turn that off so transferTable() returns the raw table.
directorium.use_computed_transfers = false

-- The Perl script's Sunday letter / Easter key, kept in step with
-- directorium.loadTransfer and transfers.yearKey.
local function yearKey(year)
    local easter_day, easter_month = date.getEaster(year)
    local easter_num = easter_month * 100 + easter_day
    local letter = (easter_num - 319 + (easter_month == 4 and 1 or 0)) % 7
    return letter, easter_num
end

-- Permanent (non-translation) table entries.  Every 1960 line the algorithm
-- does not produce must fall in one of these documented categories; anything
-- else is reported as unexplained.
local function classifyPermanent(key, value)
    if value:match "^Tempora/Nat" then
        return "Christmas-octave Sunday/feria (permanent calendar rule)"
    end
    if value == "10-DUr" then
        return "Christ the King on the last Sunday of October (permanent)"
    end
    if value == "X-X" or value == "X/X" then
        return "suppressed day (permanent table marker)"
    end
    if key == "02-02" and value == "02-02-quadp" then
        return "Candlemas on a Septuagesima Sunday (1960 variant)"
    end
    if key == "07-16" and value == "07-16sab" then
        return "BVM Saturday on 16 July (1960 rule)"
    end
    if key == "08-06" and value == "08-06" then
        return "Transfiguration overriding a Sunday (permanent)"
    end
    if key == "08-09" and value == "08-09cc" then
        return "vigil/commemoration marker (permanent)"
    end
    if key == "08-14" and value == "X-X" then
        return "suppressed vigil (permanent marker)"
    end
    if key == "10-20" and value == "../Commune/Propaganda" then
        return "Propagation of the Faith (permanent proper)"
    end
    if key == "11-02" and value == "11-02oct" then
        return "All Souls within the octave (permanent)"
    end
    if key == "11-03" and value == "11-03sec" then
        return "commemoration variant marker (permanent)"
    end
    if key == "11-09" and value == "11-09" then
        return "Dedication of the Lateran overriding a Sunday (permanent)"
    end
    if key == "12-24" and value == "12-24s" then
        return "Christmas vigil, Saturday variant (permanent)"
    end
    if key:sub(1, 1) == "C" then
        return "coronation/special entry (permanent)"
    end
    return nil
end

local exact = 0
local permanent = {}       -- key .. "=" .. value -> {count, years, reason}
local commem = {}          -- key .. "|" .. table_val .. "|" .. computed_val
local computed_only = {}
local unexpected = {}
local years = 0
local configs = {}
local table_lines = 0

local function bump(tbl, id, year, init)
    local e = tbl[id]
    if not e then
        e = init
        e.count = 0
        e.years = {}
        tbl[id] = e
    end
    e.count = e.count + 1
    if #e.years < 3 then e.years[#e.years + 1] = year end
    return e
end

for year = opts.from, opts.to do
    years = years + 1
    local letter, easter = yearKey(year)
    local leap = date.leapyear(year) and "leap" or "common"
    configs[letter .. ":" .. easter .. ":" .. leap] = true

    local computed = transfers.computeYear(latin, opts.version, year).table
    local table_ = directorium.transferTable(opts.version, year, "Transfer")

    local seen_table = {}
    for key, value in pairs(table_) do
        local skip = key:sub(1, 1) == "#" or key:lower():find("dirge", 1, true) or
            key:lower():find("hy", 1, true)
        if not skip then
            seen_table[key] = true
            table_lines = table_lines + 1
            local cval = computed[key]
            if cval == value then
                exact = exact + 1
            elseif cval then
                -- Same key but different value.  The usual case is a
                -- trailing commemoration list the table omits or carries
                -- differently; anything else is a real discrepancy.
                if cval:sub(1, #value + 1) == value .. "~" then
                    local id = key .. "|" .. value .. "|" .. cval
                    local e = bump(commem, id, year, {
                        key = key, table_val = value, computed_val = cval,
                        reason = "table omits the impeded day's own commemoration (computed adds it)",
                    })
                elseif value:sub(1, #cval + 1) == cval .. "~" then
                    local id = key .. "|" .. value .. "|" .. cval
                    bump(commem, id, year, {
                        key = key, table_val = value, computed_val = cval,
                        reason = "table carries a commemoration the 1960 rubrics exclude (I class office)",
                    })
                else
                    unexpected[#unexpected + 1] = {
                        year = year, key = key, table_val = value,
                        computed_val = cval,
                        reason = "same key, different transfer target",
                    }
                end
            else
                local reason = classifyPermanent(key, value)
                if reason then
                    local id = key .. "=" .. value
                    bump(permanent, id, year, {
                        key = key, value = value, reason = reason,
                    })
                else
                    unexpected[#unexpected + 1] = {
                        year = year, key = key, table_val = value,
                        computed_val = nil,
                        reason = "table-only line not in any documented permanent category",
                    }
                end
            end
        end
    end

    for key, value in pairs(computed) do
        if not seen_table[key] then
            unexpected[#unexpected + 1] = {
                year = year, key = key, table_val = nil,
                computed_val = value,
                reason = "computed line absent from the table",
            }
        end
    end
end

local function count(tbl)
    local n = 0
    for _ in pairs(tbl) do n = n + 1 end
    return n
end

print(string.format("Version: %s", opts.version))
print(string.format("Years: %d-%d (%d years, %d distinct letter/Easter/leap configurations)",
    opts.from, opts.to, years, count(configs)))
print(string.format("Table lines compared: %d; exact matches: %d", table_lines, exact))
print("")

print(string.format("Explained table-only entries (permanent calendar rules): %d distinct",
    count(permanent)))
for _, e in pairs(permanent) do
    print(string.format("  %-28s %4d year(s)  %s", e.key .. "=" .. e.value, e.count, e.reason))
end
print("")

print(string.format("Explained commemoration differences: %d distinct", count(commem)))
for _, e in pairs(commem) do
    print(string.format("  %s: table=%q computed=%q (%d year(s): %s)",
        e.key, e.table_val, e.computed_val, e.count, table.concat(e.years, ", ")))
    print("      " .. e.reason)
end
print("")

print(string.format("Explained computed-only lines (known table gaps): %d distinct",
    count(computed_only)))
for _, e in pairs(computed_only) do
    print(string.format("  %-24s %4d year(s): %s",
        e.key .. "=" .. e.value, e.count, table.concat(e.years, ", ")))
    print("      " .. e.reason)
end
print("")

if #unexpected == 0 then
    print("Unexpected differences: none")
    os.exit(0)
end

print(string.format("UNEXPLAINED differences: %d", #unexpected))
for _, e in ipairs(unexpected) do
    print(string.format("  %d %s: table=%s computed=%s — %s", e.year, e.key,
        tostring(e.table_val), tostring(e.computed_val), e.reason))
end
os.exit(1)
