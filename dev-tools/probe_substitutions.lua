-- Fidelity probe for occurrence.moon's inclusion-substitution replay:
-- prints "<token>\t<result>" for every "s/.../.../" token given, applied to
-- one subject text. Diff its output against dev-tools/probe_substitutions.pl
-- (the same tokens run through REAL Perl s///) to prove the port's
-- recognised substitution shapes behave exactly like Perl's.
--
-- Collect the corpus's own tokens with:
--   grep -rhoP '^@[^\n]*' <horas>/Latin/ | grep -oP 's/[^/]*/[^/]*/[gism]*' | sort -u > toks.txt
-- Then:
--   luajit dev-tools/probe_substitutions.lua toks.txt subject.txt > lua.tsv
--   perl   dev-tools/probe_substitutions.pl  toks.txt subject.txt > perl.tsv
-- Tokens the port deliberately declines come out unchanged (a safe no-op);
-- every token it DOES apply must match Perl's line, up to the port's own
-- always-"\n"-terminated text convention.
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
        package.preload[dotted] = loadmoonfile("./lib/breviarium/" .. name .. ".moon")
        package.preload["breviarium_" .. name] = function(...) return require(dotted) end
    else
        package.preload["breviarium_" .. name] = loadmoonfile("./" .. name .. ".moon")
    end
end
local occurrence = require("breviarium_occurrence")
local apply = occurrence.__applyInclusionSubstitutions
local f = io.open(arg[2]); local subject = f:read("*a"); f:close()
for line in io.lines(arg[1]) do
  local out = apply(subject, line)
  io.write(line, "\t", (out:gsub("\n", "\\n")), "\n")
end
