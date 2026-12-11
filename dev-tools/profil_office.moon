-- Profilage hors KOReader de la préparation de l'Office chanté.
--
-- Exécute la même chaîne que le fils de génération de plugin.moon : office
-- texte depuis la base du plugin (breviarium.office_hours), contexte cantus
-- (largeur, police, taille de police, conditions d'usage), puis les trois
-- passes d'htmlizeOffice (invitatoire, psalmodie, cantus) avec gravure réelle
-- des partitions. Aucune interface : l'écran, les réglages et FontList sont
-- des bouchons, gabc utilise son adaptateur KOReader (MuPDF/BlitBuffer de
-- l'émulateur) pour écrire de vrais PNG.
--
--   BREVIARIUM_DB=<current.sqlite3> GABC_SRC=<gabc.koplugin> \
--   GABC_DB=<gregobase-office.sqlite> dev-tools/moonrun \
--     dev-tools/profil_office.moon [AAAA-MM-JJ] [options]
--
-- Options :
--   --db CHEMIN        base liturgique du plugin (défaut BREVIARIUM_DB)
--   --gabc DOSSIER     gabc.koplugin (défaut GABC_SRC)
--   --gregobase BASE   base GregoBase exportée (défaut GABC_DB)
--   --out DOSSIER      sorties HTML/PNG/TSV (défaut tmp/profil-office/<date>)
--   --profil FICHIER   TSV (défaut BREVIARIUM_PROFIL ou <out>/profil.tsv)
--   --rows N           lignes du classement final (défaut 15)
--   --limit N          ne grave que les N premières pièces (jalon court)
--   --warm             garde les PNG déjà gravés de <out>/files
--
-- Rien n'est écrit hors du dossier de sortie ; la base GregoBase est ouverte
-- en lecture seule par gabc_lookup.

saved_print = _G.print
_G.print = ->
require "ffi/loadlib"
_G.print = saved_print

-- Les modules du plugin ont un .lua précompilé (celui que KOReader charge via
-- main.lua) : le chargeur MoonScript de moonrun, inséré avant le chargeur Lua,
-- recompilerait sinon chaque .moon à l'exécution (~25 s pour l'office). On le
-- déplace en fin de liste : ce profilage mesure la préparation de production.
moon = require "moonscript.base"
for index, loader in ipairs package.loaders
    if loader == moon.moon_loader
        table.remove package.loaders, index
        table.insert package.loaders, loader
        break

-- ---------------------------------------------------------------------------
-- Arguments.

VERSION = "Rubrics 1960 - 1960"
PREFS = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }

opts = {
    date: "2026-12-10"
    db: os.getenv "BREVIARIUM_DB"
    gabc: os.getenv "GABC_SRC"
    gregobase: os.getenv "GABC_DB"
    out: nil
    profil: os.getenv "BREVIARIUM_PROFIL"
    rows: 15
    limit: nil
    warm: false
}

i = 1
while arg and arg[i]
    a = arg[i]
    if a == "--db"
        i += 1
        opts.db = arg[i]
    elseif a == "--gabc"
        i += 1
        opts.gabc = arg[i]
    elseif a == "--gregobase"
        i += 1
        opts.gregobase = arg[i]
    elseif a == "--out"
        i += 1
        opts.out = arg[i]
    elseif a == "--profil"
        i += 1
        opts.profil = arg[i]
    elseif a == "--rows"
        i += 1
        opts.rows = tonumber(arg[i]) or opts.rows
    elseif a == "--limit"
        i += 1
        opts.limit = tonumber arg[i]
    elseif a == "--warm"
        opts.warm = true
    elseif a\match "^%-%-"
        io.stderr\write "profil_office: option inconnue : #{a}\n"
        os.exit 2
    else
        opts.date = a
    i += 1

need = (value, what) ->
    unless value and value != ""
        io.stderr\write "profil_office: #{what} manquant (option ou variable d'environnement)\n"
        os.exit 2
    value

opts.db = need opts.db, "base liturgique (--db / BREVIARIUM_DB)"
opts.gabc = need opts.gabc, "dossier gabc (--gabc / GABC_SRC)"
opts.gregobase = need opts.gregobase, "base GregoBase (--gregobase / GABC_DB)"
opts.out or= "tmp/profil-office/#{opts.date}"
opts.profil or= opts.out .. "/profil.tsv"

year, month, day = opts.date\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
unless year
    io.stderr\write "profil_office: date invalide : #{opts.date} (attendu AAAA-MM-JJ)\n"
    os.exit 2
year, month, day = tonumber(year), tonumber(month), tonumber(day)

lfs = require "libs/libkoreader-lfs"
mkdirP = (dir) ->
    dir = (dir or "")\gsub "/+$", ""
    return true if dir == ""
    return true if lfs.attributes(dir, "mode") == "directory"
    parent = dir\match "^(.*)/[^/]+$"
    mkdirP parent if parent and parent != "" and parent != dir
    lfs.mkdir dir unless lfs.attributes(dir, "mode") == "directory"
    lfs.attributes(dir, "mode") == "directory"
rmTree = (dir) ->
    mode = lfs.attributes dir, "mode"
    return unless mode
    if mode == "directory"
        for name in lfs.dir dir
            continue if name == "." or name == ".."
            rmTree dir .. "/" .. name
        lfs.rmdir dir
    else
        os.remove dir
mkdirP opts.out
rmTree opts.out .. "/files" unless opts.warm
mkdirP opts.out .. "/files"

-- ---------------------------------------------------------------------------
-- Bouchons KOReader : écran, réglages, journaux, polices.
--
-- L'émulateur mesure 1072x1448 à 160 dpi par défaut (EMU_W/EMU_H/EMU_DPI de
-- dev-tools/emulateur_office.sh) : scaleBySize vaut alors 1.3933, comme dans
-- l'émulateur. Le rendu est donc à la largeur et à la taille de texte réelles.

W = tonumber(os.getenv("EMU_W") or "") or 1072
H = tonumber(os.getenv("EMU_H") or "") or 1448
DPI = tonumber(os.getenv("EMU_DPI") or "") or 160
SCALE = (math.min(W, H) / 600 + DPI / 160) / 2
scaleBySize = (_, value) ->
    return math.floor(value * SCALE + 0.5) if type(value) == "number"
    value
screen = {
    getWidth: -> W
    getHeight: -> H
    :scaleBySize
}
package.loaded["device"] = { :screen }
package.loaded["datastorage"] = { getDataDir: -> opts.out }
package.loaded["logger"] = {
    warn: (msg) -> io.stderr\write "breviarium cantus: ", tostring(msg), "\n"
    info: (msg) -> io.stderr\write tostring(msg), "\n"
    err: (msg) -> io.stderr\write tostring(msg), "\n"
}
package.loaded["gettext"] = (s) -> s

-- Famille de police de l'office : celle du système quand fontconfig en a une
-- (FreeSerif par défaut), sinon aucune (gabc garde sa police par défaut).
FONT_FAMILY = os.getenv("BREVIARIUM_PROFIL_FONT") or "FreeSerif"
fontFaces = ->
    faces = {}
    styles = {
        { "Regular", "" }
        { "Italic", ":style=Italic" }
        { "Bold", ":style=Bold" }
        { "BoldItalic", ":style=Bold Italic" }
    }
    for entry in *styles
        style, query = entry[1], entry[2]
        pipe = io.popen "fc-match -f '%{file}' '#{FONT_FAMILY}#{query}' 2>/dev/null"
        path = pipe and pipe\read "*a"
        pipe\close! if pipe
        faces[style] = { :path, index: 0 } if path and path != ""
    faces
faces = fontFaces!
fontinfo = {}
for style, face in pairs faces
    bold = style == "Bold" or style == "BoldItalic"
    italic = style == "Italic" or style == "BoldItalic"
    list = fontinfo[face.path] or {}
    fontinfo[face.path] = list
    list[#list + 1] = { name: FONT_FAMILY, :bold, :italic, index: face.index }
package.loaded["fontlist"] = { fontinfo: fontinfo, getFontList: -> }

settings_values = { copt_font_size: 22, cre_font: FONT_FAMILY }
_G.G_reader_settings = {
    readSetting: (...) ->
        args = { ... }
        settings_values[args[#args]]
}
-- Réglages persistés du plugin (fetch) : ceux par défaut, sans ouvrir
-- settings.lua.
package.loaded["breviarium_fetch"] = {
    getSettings: ->
        readSetting: (...) ->
            args = { ... }
            settings_values[args[#args]]
}

-- ---------------------------------------------------------------------------
-- Mesure.

package.path = opts.gabc .. "/?.lua;" .. opts.gabc .. "/?/init.lua;" ..
    opts.gabc .. "/engine/?.lua;" .. opts.gabc .. "/engine/?/init.lua;" .. package.path
profil = require "breviarium.profil"
profil.setPath opts.profil
i18n = require "breviarium.i18n"
i18n.setTranslator (s) -> s
profil.event "driver", "start", opts.date

store_sqlite = require "store_sqlite"
office_hours = require "breviarium.office_hours"
store = require "breviarium.store"
occurrence = require "breviarium.occurrence"
cantus_context = require "breviarium.cantus_context"
import htmlizeOffice, buildOfficeHtmlDocument from require "breviarium.render.html"
support = require "cantus_support"

-- ---------------------------------------------------------------------------
-- Office texte, comme le fils de plugin.moon.

handle = profil.start "worker", "sqlite-open"
data = store_sqlite.sqlite opts.db
profil.stop handle, opts.db if handle
latin = store.sub data, "web/www/horas/Latin"
tabulae = store.sub data, "web/www/Tabulae"
handle = profil.start "worker", "office-text"
sections = office_hours.office year, month, day,
    { :latin, :tabulae, version: VERSION }
profil.stop handle, "#{#sections} sections" if handle
data\close!
error "nulla sectio officii" unless #sections > 0
office_text = table.concat sections, "\n\n"

-- ---------------------------------------------------------------------------
-- Contexte cantus, comme cantus_support.context dans le fils (l'écran et les
-- réglages sont les bouchons ci-dessus).

handle = profil.start "worker", "cantus-context"
ctx = {
    hours: support.getHours!
    prefs: PREFS
    recitativa: false
    width: support.widthPx!
    :day
    :month
    :year
}
ctx.base = opts.gregobase
ctx.dir = opts.gabc
ctx.note, ctx.text, ctx.nabc = 1, 1, 1
ctx.font = support.fontPx nil, nil, nil
ctx.font_face = support.fontFace nil, nil, nil
profil.stop handle, "largeur=#{ctx.width} police=#{ctx.font}px #{ctx.font_face.family}" if handle

handle = profil.start "worker", "conditions"
day_ok, day_info = pcall occurrence.today, latin, VERSION, day, month, year, "Laudes"
-- Même échec silencieux qu'en production (la base de l'office est déjà
-- fermée à cet endroit de plugin.moon) : le rang reste nil. On le garde tel
-- quel pour mesurer exactement le worker, et on le note dans le TSV.
profil.event "conditions", "occurrence.today en échec", day_info unless day_ok
rank = day_ok and day_info and day_info.rank or nil
ctx.conditions = cantus_context.forOffice office_text, day, month, year, rank
profil.stop handle, "rang=#{tostring rank}" if handle

handle = profil.start "modules", "gabc_api"
api = require "gabc_api"
profil.stop handle, "ok" if handle
ctx.api = api
handle = profil.start "modules", "gabc_engine"
ok, available = pcall api.available
profil.stop handle, tostring available if handle

handle = profil.start "worker", "cantus-setup"
support.openLookup ctx
callbacks = {
    chant: support.makeChant ctx, opts.out .. "/files", "files"
    psalmChant: support.makePsalmChant ctx, opts.out .. "/files", "files"
    invitatoriumChant: support.makeInvitatoriumChant ctx, opts.out .. "/files", "files"
}
counted = support.wrapProgress office_text, callbacks,
    (done, total) -> profil.event "progress", "cantus", "#{done}/#{total}" if done % 25 == 0
profil.stop handle, "#{counted.total} unités" if handle

-- Limite courte (jalon) : après N pièces, les callbacks laissent le texte
-- intact, sans arrêter les passes.
limit = opts.limit
rendered = 0
limited = (fn) ->
    return fn unless limit
    (unit) ->
        if rendered >= limit
            return nil
        rendered += 1
        fn unit
passes = {
    invitatoriumChant: limited counted.invitatoriumChant
    psalmChant: limited counted.psalmChant
    chant: limited counted.chant
}

handle = profil.start "worker", "htmlize"
body = htmlizeOffice office_text, passes
profil.stop handle, "#{#body} octets" if handle
support.closeLookup ctx

doc_title = "Officium — #{opts.date}"
html = buildOfficeHtmlDocument doc_title, body, "profil"
handle = profil.start "worker", "write"
f = assert io.open opts.out .. "/office.html", "w"
f\write html
f\close!
profil.stop handle if handle
profil.event "driver", "done", "pic RSS #{profil.peakRssKb!} Ko"

peak = profil.peakRssKb!
profil.finish!

-- ---------------------------------------------------------------------------
-- Rapport : agrégats du TSV.

readRows = (path) ->
    rows = {}
    f = io.open path, "r"
    return rows unless f
    for line in f\lines!
        continue if line == "" or line\match "^#"
        fields = {}
        for field in (line .. "\t")\gmatch "([^\t]*)\t"
            fields[#fields + 1] = field
        rows[#rows + 1] = {
            t: tonumber(fields[1]) or 0
            stage: fields[2] or ""
            name: fields[3] or ""
            dur: tonumber(fields[4]) or 0
            lua_kb: tonumber(fields[5]) or 0
            rss_kb: tonumber(fields[6]) or 0
            detail: fields[7] or ""
        }
    f\close!
    rows

rows = readRows opts.profil
by_stage = {}
max_row = nil
for row in *rows
    s = by_stage[row.stage] or { n: 0, dur: 0 }
    by_stage[row.stage] = s
    s.n += 1
    s.dur += row.dur
    max_row = row if not max_row or row.rss_kb > max_row.rss_kb
last = rows[#rows]

print "== Profil #{opts.date} (#{#rows} lignes, TSV #{opts.profil})"
if last
    print string.format "durée mesurée : %.1f s ; pic RSS : %.1f Mo ; tas Lua final : %.1f Mo",
        last.t, peak / 1024, last.lua_kb / 1024
if max_row
    print string.format "RSS max : %.1f Mo à %.1f s (%s %s %s)",
        max_row.rss_kb / 1024, max_row.t, max_row.stage, max_row.name, max_row.detail

print "\n== Par étape"
print string.format "%-14s %5s %10s", "étape", "n", "total_s"
order = [name for name in pairs by_stage]
table.sort order, (a, b) -> by_stage[a].dur > by_stage[b].dur
for name in *order
    s = by_stage[name]
    print string.format "%-14s %5d %10.2f", name, s.n, s.dur / 1000

pieces = [row for row in *rows when row.stage == "piece"]
table.sort pieces, (a, b) -> a.dur > b.dur
print "\n== Top #{math.min opts.rows, #pieces} des pièces (ms)"
for i = 1, math.min opts.rows, #pieces
    row = pieces[i]
    print string.format "%2d %8.1f %-40s %s", i, row.dur, row.name, row.detail

accepted = [row for row in *pieces when row.detail == "image"]
total_pieces = #pieces
print string.format "\npièces : %d mesurées, %d gravées", total_pieces, #accepted
