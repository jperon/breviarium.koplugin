-- Socle commun des sondes de chant hors KOReader : cantus_probe (mesure du
-- découpage, audit annuel) et campagne_cantus (campagne contre les sources
-- d'autorité). Aucune règle liturgique propre ici : uniquement la génération de
-- l'office comme plugin.moon, l'ouverture des bases en lecture seule et les
-- étiquettes de genre partagées.
--
-- Les outils sont lancés par dev-tools/moonrun, qui pose MOONRUN_DIR : le
-- chargeur MoonScript doit le connaître pour require "cantus_common" depuis
-- dev-tools/ (package.moonpath est figé au chargement de moonscript).

need = (value, what) ->
    unless value and value != ""
        error "#{what} manquant : le passer en option ou par variable d'environnement"
    value

trim = (s) -> (s\gsub "^%s+", "")\gsub "%s+$", ""

VERSION = "Rubrics 1960 - 1960"

-- Versions préférées par défaut (ordre demandé pour l'interface J3).
PREFS = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }

-- Charge l'office du jour comme plugin.moon, à partir de la base du plugin.
office_text = (db_path, year, month, day) ->
    store_sqlite = require "store_sqlite"
    office_hours = require "breviarium.office_hours"
    store = require "breviarium.store"
    data = store_sqlite.sqlite db_path
    latin = store.sub data, "web/www/horas/Latin"
    tabulae = store.sub data, "web/www/Tabulae"
    sections = office_hours.office year, month, day, { :latin, :tabulae, version: VERSION }
    data\close!
    table.concat sections, "\n\n"

-- Étiquette du mode --audit : le genre liturgique de l'unité, tel que
-- l'utilisateur le voit dans l'office.
labelOf = (u, pass) ->
    return "invitatoire" if pass == "invit"
    if pass == "psalm"
        g = u.genre
        return "psaume/cantique" if g == "psalm_versus" or g == "canticle_versus" or g == "gloria"
        return "versicule" if g == "versicle" or g == "versicle_response"
        if g == "fixed"
            return "versicule" if u.key == "jube_domne" or u.key == "converte_nos" or u.key == "domine_exaudi"
            return "formules"
        return "versicule"
    g = u.genre
    return "antienne" if g == "antiphona"
    return "invitatoire" if g == "invitatorium"
    return "hymne" if g == "hymnus"
    if g == "responsorium"
        return "répons bref" if (((u.raw or u.text or "")\find "R.br.", 1, true) != nil)
        return "répons long"
    "formules"

incipitOf = (norm, text) ->
    s = norm.normalize_text tostring(text or "")
    s = (s\gsub "%s+", " ")\gsub "^%s+", ""
    (s\sub 1, 90)

-- Ouvre tout ce que les passes de rendu de l'audit demandent : chemins de
-- gabc, modules du cœur, base GregoBase exportée (lecture seule) et adaptateur
-- KOReader réduit à ses trois callbacks (le reste est bouchonné).
openAuditDeps = (opts) ->
    gabc_dir = need opts.gabc, "--gabc / GABC_SRC"
    package.path = gabc_dir .. "/?.lua;" .. gabc_dir .. "/?/init.lua;" ..
        gabc_dir .. "/engine/?.lua;" .. gabc_dir .. "/engine/?/init.lua;" .. package.path
    norm = require "gabc_norm"
    lookup = require "gabc_lookup"
    psalmodia = require "breviarium.render.psalmodia"
    invit = require "breviarium.render.invitatorium"

    db, err = lookup.open need(opts.gregobase, "--gregobase / GABC_DB")
    unless db
        io.stderr\write "base GregoBase illisible : #{tostring err}\n"
        os.exit 2

    -- L'adaptateur KOReader n'est utilisé que pour ses trois callbacks : on
    -- remplace ses dépendances d'interface par des bouchons, sans toucher à
    -- sa logique de décision ni aux modules purs de rendu.
    stubs = {
        ["libs/libkoreader-lfs"]: -> { attributes: -> nil, mkdir: -> true }
        logger: -> { warn: -> }
        gettext: -> (s) -> s
    }
    for name, make in pairs stubs
        package.loaded[name] = make!
    support = require "cantus_support"

    { :norm, :lookup, :psalmodia, :invit, :db, :support }

M = {
    :need
    :trim
    :VERSION
    :PREFS
    :office_text
    :labelOf
    :incipitOf
    :openAuditDeps
}

return M
