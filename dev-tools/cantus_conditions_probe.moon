-- Vérification de bout en bout (lecture seule) : office du jour -> conditions
-- -> gabc_lookup -> identifiant. Complète les specs, qui injectent un lookup
-- factice : ici les deux modules et la base exportée sont les vrais.
--
--   BREVIARIUM_DB=<current.sqlite3> GABC_SRC=<dossier gabc.koplugin> \
--   GABC_DB=<gregobase-office.sqlite> KOREADER_DIR=<checkout koreader> \
--     dev-tools/moonrun dev-tools/cantus_conditions_probe.moon
--
-- Les trois chemins de données sont requis (variables ci-dessus ; aucune
-- valeur par défaut) : BREVIARIUM_DB pointe la base liturgique du plugin,
-- GABC_SRC le dossier de gabc.koplugin, GABC_DB la base GregoBase exportée.
-- Aucune écriture dans ces dépôts.

saved_print = _G.print
_G.print = ->
require "ffi/loadlib"
_G.print = saved_print
VERSION = "Rubrics 1960 - 1960"
DB = os.getenv("BREVIARIUM_DB") or
    error("BREVIARIUM_DB manquant : chemin de current.sqlite3")
GABC_SRC = os.getenv("GABC_SRC") or
    error("GABC_SRC manquant : dossier de gabc.koplugin")
GABC_DB = os.getenv("GABC_DB") or
    error("GABC_DB manquant : base gregobase-office.sqlite")
package.path = "#{GABC_SRC}/?.lua;#{GABC_SRC}/?/init.lua;" ..
    "#{GABC_SRC}/engine/?.lua;#{GABC_SRC}/engine/?/init.lua;" .. package.path

office_hours = require "breviarium.office_hours"
occurrence = require "breviarium.occurrence"
store_sqlite = require "store_sqlite"
store = require "breviarium.store"
cantus = require "breviarium.render.cantus"
cantus_context = require "breviarium.cantus_context"
lookup = require "gabc_lookup"
norm = require "gabc_norm"

data = store_sqlite.sqlite DB
latin = store.sub data, "web/www/horas/Latin"
tabulae = store.sub data, "web/www/Tabulae"
db = assert lookup.open(GABC_DB)

-- `prefs` met une version NON conditionnelle en tête : sans contexte elle
-- gagnerait. Le rang d'usage doit passer devant.
PREFS = { "Solesmes 2000s" }

check = (date, day, month, year, expected) ->
    sections = office_hours.office year, month, day, { :latin, :tabulae, version: VERSION }
    text = table.concat sections, "\n\n"
    ok, day_info = pcall occurrence.today, latin, VERSION, day, month, year, "Laudes"
    rank = ok and day_info and day_info.rank or nil
    conditions = cantus_context.forOffice text, day, month, year, rank
    hits = {}
    for unit in *cantus.units text
        continue unless unit.genre == "invitatorium" or unit.genre == "antiphona"
        continue unless norm.key_for(unit.text) == expected.key
        found = db\lookup unit.text, unit.genre, PREFS, conditions
        hits[#hits + 1] = found and tonumber(found.id)
    assert #hits > 0, "#{date} : invitatoire attendu absent de l'office"
    for id in *hits
        assert id == expected.id,
            "#{date} : chant #{id} au lieu de #{expected.id} (#{expected.key})"
    conds = [k for k in pairs conditions]
    table.sort conds
    saved_print "#{date}\t#{expected.id}\t#{table.concat conds, ","}"

-- Avent III : dimanche #14108, férie #14109, malgré Solesmes 2000s en tête.
check "2026-12-13", 13, 12, 2026, { key: "0f36c50f051391a0", id: 14108 }
check "2026-12-14", 14, 12, 2026, { key: "0f36c50f051391a0", id: 14109 }
check "2026-12-06", 6, 12, 2026, { key: "8bd29715330227c2", id: 14106 }

-- Deux autres conditions réelles : minor et tempus_paschale (2026-04-21).
check "2026-04-21", 21, 4, 2026, { key: "1d044fd08db03be4", id: 16903 }
text = "Regem Confessórum Dóminum, * Veníte, adorémus, allelúja."
paschal = db\lookup text, "invitatorium", {}, { tempus_paschale: true }
assert paschal and tonumber(paschal.id) == 16905, "tempus_paschale : #16905 attendu"
minor = db\lookup text, "invitatorium", {}, { minor: true }
assert minor and tonumber(minor.id) == 16903, "minor : #16903 attendu"
saved_print "2026-04-21\t16905\t(tempus_paschale seul)"

db\close!
data\close!
