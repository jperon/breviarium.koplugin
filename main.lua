-- Fichier écrit à la main, sans main.moon.
-- Ce chargeur à empreintes est la source de vérité : ne jamais le régénérer
-- avec moonc (l'ancien main.moon compilait tout à chaque démarrage).
local script_path = debug.getinfo(1, "S").source:match("@(.*/)")
package.path = script_path .. "?.lua;" .. script_path .. "?/init.lua;" ..
    script_path .. "lib/?.lua;" .. script_path .. "lib/?/init.lua;" .. package.path
local sha256 = require("ffi/sha2").sha256

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

local function writeFile(path, content)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(content)
    f:close()
    return true
end

-- Loads module `name`'s implementation, preferring the committed,
-- precompiled sibling `<name>.lua` when a `<name>.lua.sha256` sidecar
-- confirms it still matches the current `<name>.moon` source. This is
-- what lets `nix run .#run` skip MoonScript's own compiler (parsing and
-- compiling, not just running the result) for this plugin's ~13,000
-- lines of MoonScript at every single startup -- loading plain Lua text
-- is cheap; recompiling from .moon is not, and dominates this plugin's
-- share of KOReader's startup time (see occurrence.moon alone: ~7900
-- lines).
--
-- Deliberately a content hash, not an mtime comparison: git does not
-- preserve mtimes across clones/checkouts, so mtime would be unreliable
-- for a pair of files that both get committed.
--
-- On ANY doubt (sidecar missing, hash mismatch, .lua missing or
-- unreadable) this falls back to compiling straight from the .moon
-- source with MoonScript, exactly as this plugin always did before --
-- it never silently runs code that doesn't match the .moon source. See
-- this repo's own AGENTS.md for the earlier spec_lua incident this is
-- designed not to repeat: a stale committed .lua silently shadowing an
-- edited .moon source is exactly the failure mode this hash check
-- exists to catch.
--
-- The MoonScript library itself is only ever required inside that
-- fallback branch, lazily -- so a deployment that ships only the
-- precompiled .lua files (e.g. a plain end-user install) never needs
-- MoonScript installed at all, as long as every hash still matches.
local function loadModule(name, moon_path, lua_path, hash_path)
    local moon_src = assert(readFile(moon_path), "missing source: " .. moon_path)
    local expected_hash = sha256(moon_src)

    local recorded_hash = readFile(hash_path)
    if recorded_hash and recorded_hash:match("^%x+") == expected_hash then
        local chunk = loadfile(lua_path)
        if chunk then return chunk end
        -- committed .lua exists but failed to load (corrupt?): fall
        -- through and recompile from source below.
    end

    local ok_moonscript, moonscript = pcall(require, "moonscript")
    if not ok_moonscript then
        error(("%s: no valid precompiled %s, and MoonScript is not " ..
            "available to compile %s"):format(name, lua_path, moon_path))
    end
    local chunk = assert(moonscript.loadfile(moon_path))

    -- Best-effort refresh of the committed sibling, so a developer who
    -- just edited the .moon only needs `git status`/`git add` to pick
    -- up the recompiled pair -- never fatal if it can't be written
    -- (e.g. a read-only checkout).
    local ok_lua, lua_src = pcall(moonscript.to_lua, moon_src)
    if ok_lua and lua_src then
        writeFile(lua_path, lua_src)
        writeFile(hash_path, expected_hash)
    end

    return chunk
end

-- Pure modules now live in lib/breviarium/ and are named breviarium.<x>.
-- The breviarium_<x> names stay as aliases so KOReader-side callers (plugin,
-- fetch) and the existing spec keep working during the migration; both names
-- resolve to the SAME module instance.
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

local function paths(name)
    local base = script_path .. (lib_modules[name] and "lib/breviarium/" or "") .. name
    return base .. ".moon", base .. ".lua", base .. ".lua.sha256"
end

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
    "transfers",
    "concurrence",
    "calendarium",
    "i18n",
    "office_hours",
    "office_prefetch",
    "cantus_context",
    "profil",
    "render/text",
    "render/html",
    "render/cantus",
    "render/psalmodia",
    "render/invitatorium",
    "plugin"
}
for _index_0 = 1, #_list_0 do
    local name = _list_0[_index_0]
    local moon_path, lua_path, hash_path = paths(name)
    local canonical = lib_modules[name] and ("breviarium." .. (name:gsub("/", "."))) or ("breviarium_" .. name)
    package.preload[canonical] = package.preload[canonical] or function(...)
        local chunk = loadModule(name, moon_path, lua_path, hash_path)
        return chunk(...)
    end
    if lib_modules[name] and not name:find("/", 1, true) then
        package.preload["breviarium_" .. name] = package.preload["breviarium_" .. name] or function(...)
            return require(canonical)
        end
    end
end
return require("breviarium_plugin")
