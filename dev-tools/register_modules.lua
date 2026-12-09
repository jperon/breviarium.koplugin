-- Module registration shared by the headless drivers (smoketest.lua,
-- gencorpus.lua). main.lua, the real KOReader loader, has its own
-- fingerprint-based preload list; these throwaway tools compile straight
-- from the .moon sources instead.
--
-- Both drivers used to carry a hand-written list of module names, which
-- silently fell behind the sources (cantus_support, office_cache,
-- cantus_context, transfers, render/cantus, ...). Scan the plugin tree
-- instead: every root-level *.moon becomes breviarium_<name>, every
-- lib/breviarium/**/*.moon becomes breviarium.<dotted.name>, with a
-- breviarium_<name> alias for the first-level lib modules resolving to
-- the very same instance -- exactly what the old lists registered.
--
-- Usage: require("register_modules")(<plugin root>)

local lfs = require("libs/libkoreader-lfs")
local loadmoonfile = require("moonscript").loadfile

local function preload(name, moon_path)
    if not package.preload[name] then
        package.preload[name] = loadmoonfile(moon_path)
    end
end

local function registerLib(dir, prefix)
    for entry in lfs.dir(dir) do
        if entry ~= "." and entry ~= ".." then
            local path = dir .. "/" .. entry
            local mode = lfs.attributes(path, "mode")
            if mode == "directory" then
                registerLib(path, prefix .. entry .. "/")
            elseif mode == "file" and entry:match("%.moon$") then
                local rel = prefix .. entry:gsub("%.moon$", "")
                local dotted = "breviarium." .. rel:gsub("/", ".")
                preload(dotted, path)
                if not rel:find("/", 1, true) then
                    local alias = "breviarium_" .. rel
                    if not package.preload[alias] then
                        package.preload[alias] = function(...)
                            return require(dotted)
                        end
                    end
                end
            end
        end
    end
end

return function(plugin_path)
    local root = plugin_path:gsub("/+$", "")
    for entry in lfs.dir(root) do
        if entry:match("%.moon$") then
            preload("breviarium_" .. entry:gsub("%.moon$", ""), root .. "/" .. entry)
        end
    end
    registerLib(root .. "/lib/breviarium", "")
end
