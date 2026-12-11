local need
need = function(value, what)
  if not (value and value ~= "") then
    error(tostring(what) .. " manquant : le passer en option ou par variable d'environnement")
  end
  return value
end
local trim
trim = function(s)
  return (s:gsub("^%s+", "")):gsub("%s+$", "")
end
local VERSION = "Rubrics 1960 - 1960"
local PREFS = {
  "Solesmes 1961",
  "Solesmes",
  "Solesmes 1934",
  "Vatican"
}
local office_text
office_text = function(db_path, year, month, day)
  local store_sqlite = require("store_sqlite")
  local office_hours = require("breviarium.office_hours")
  local store = require("breviarium.store")
  local data = store_sqlite.sqlite(db_path)
  local latin = store.sub(data, "web/www/horas/Latin")
  local tabulae = store.sub(data, "web/www/Tabulae")
  local sections = office_hours.office(year, month, day, {
    latin = latin,
    tabulae = tabulae,
    version = VERSION
  })
  data:close()
  return table.concat(sections, "\n\n")
end
local labelOf
labelOf = function(u, pass)
  if pass == "invit" then
    return "invitatoire"
  end
  if pass == "psalm" then
    local g = u.genre
    if g == "psalm_versus" or g == "canticle_versus" or g == "gloria" then
      return "psaume/cantique"
    end
    if g == "versicle" or g == "versicle_response" then
      return "versicule"
    end
    if g == "fixed" then
      if u.key == "jube_domne" or u.key == "converte_nos" or u.key == "domine_exaudi" then
        return "versicule"
      end
      return "formules"
    end
    return "versicule"
  end
  local g = u.genre
  if g == "antiphona" then
    return "antienne"
  end
  if g == "invitatorium" then
    return "invitatoire"
  end
  if g == "hymnus" then
    return "hymne"
  end
  if g == "responsorium" then
    if (((u.raw or u.text or ""):find("R.br.", 1, true)) ~= nil) then
      return "répons bref"
    end
    return "répons long"
  end
  return "formules"
end
local incipitOf
incipitOf = function(norm, text)
  local s = norm.normalize_text(tostring(text or ""))
  s = (s:gsub("%s+", " ")):gsub("^%s+", "")
  return (s:sub(1, 90))
end
local openAuditDeps
openAuditDeps = function(opts)
  local gabc_dir = need(opts.gabc, "--gabc / GABC_SRC")
  package.path = gabc_dir .. "/?.lua;" .. gabc_dir .. "/?/init.lua;" .. gabc_dir .. "/engine/?.lua;" .. gabc_dir .. "/engine/?/init.lua;" .. package.path
  local norm = require("gabc_norm")
  local lookup = require("gabc_lookup")
  local psalmodia = require("breviarium.render.psalmodia")
  local invit = require("breviarium.render.invitatorium")
  local db, err = lookup.open(need(opts.gregobase, "--gregobase / GABC_DB"))
  if not (db) then
    io.stderr:write("base GregoBase illisible : " .. tostring(tostring(err)) .. "\n")
    os.exit(2)
  end
  local stubs = {
    ["libs/libkoreader-lfs"] = function()
      return {
        attributes = function()
          return nil, {
            mkdir = function()
              return true
            end
          }
        end
      }
    end,
    logger = function()
      return {
        warn = function() end
      }
    end,
    gettext = function()
      return function(s)
        return s
      end
    end
  }
  for name, make in pairs(stubs) do
    package.loaded[name] = make()
  end
  local support = require("cantus_support")
  return {
    norm = norm,
    lookup = lookup,
    psalmodia = psalmodia,
    invit = invit,
    db = db,
    support = support
  }
end
local M = {
  need = need,
  trim = trim,
  VERSION = VERSION,
  PREFS = PREFS,
  office_text = office_text,
  labelOf = labelOf,
  incipitOf = incipitOf,
  openAuditDeps = openAuditDeps
}
return M
