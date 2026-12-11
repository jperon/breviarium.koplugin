-- Profilage optionnel de la préparation de l'Office.
--
-- Activé UNIQUEMENT par BREVIARIUM_PROFIL=fichier : sans cette variable,
-- chaque fonction exportée se contente de tester un booléen et ne fait rien
-- (aucune allocation, aucun appel système). Avec elle, chaque ligne écrite
-- dans le fichier est un enregistrement TSV :
--
--   t  stage  name  dur_ms  lua_kb  rss_kb  detail
--
-- t : secondes depuis la première ligne ; lua_kb : collectgarbage "count"
-- (mémoire du tas Lua en Ko) ; rss_kb : VmRSS de /proc/self/status (0 hors
-- Linux ou si illisible) ; detail : texte libre, tabulations remplacées.
--
-- Chaque ligne est vidée tout de suite (flush) : un fils tué par l'OOM
-- laisse quand même ses mesures. Les modules chargés depuis le dernier
-- relevé sont attribués à l'étape suivante par newModules().

path = os.getenv "BREVIARIUM_PROFIL"
enabled = path != nil and path != ""

file = nil
t0 = nil
clock = nil
module_seen = nil
max_rss = 0
rows = 0
-- Table publique, déclarée tôt : les fonctions ci-dessous la mettent à jour
-- (enabled) et le bas du fichier y expose l'API.
profil = {}

-- Horloge : murale monotone quand ffi est là (KOReader, luajit), sinon le
-- temps CPU d'os.clock (Lua nu). Le cdef est privé : un échec (symbole ou
-- déclaration déjà présente sous une autre forme) garde os.clock.
clockNow = ->
    unless clock
        clock = os.clock
        ok, ffi = pcall require, "ffi"
        if ok and ffi
            declared = pcall ffi.cdef, [[
typedef struct { long tv_sec; long tv_nsec; } breviarium_timespec;
int clock_gettime(int clockid, breviarium_timespec *tp);
]]
            if declared
                ts = ffi.new "breviarium_timespec"
                usable = pcall -> ffi.C.clock_gettime 1, ts
                if usable
                    clock = ->
                        ffi.C.clock_gettime 1, ts
                        tonumber(ts.tv_sec) + tonumber(ts.tv_nsec) / 1e9
    clock!

-- Mémoire résidente du processus en Ko, lue dans /proc/self/status.
rssKb = ->
    f = io.open "/proc/self/status", "r"
    return 0 unless f
    rss = 0
    for line in f\lines!
        n = line\match "^VmRSS:%s+(%d+) kB"
        if n
            rss = tonumber n
            break
    f\close!
    rss

sanitize = (value) ->
    s = value == nil and "" or tostring(value)
    s = s\gsub "[\t\r\n]+", " "
    s\sub 1, 4000

ensure = ->
    return file if file
    file = io.open path, "w"
    unless file
        enabled = false
        profil.enabled = false
        return nil
    t0 = clockNow!
    file\write "# t\tstage\tname\tdur_ms\tlua_kb\trss_kb\tdetail\n"
    file

writeRow = (stage, name, duration, detail) ->
    return unless enabled
    f = ensure!
    return unless f
    t = clockNow! - t0
    lua_kb = collectgarbage "count"
    rss = rssKb!
    max_rss = rss if rss > max_rss
    rows += 1
    f\write string.format "%.3f\t%s\t%s\t%.1f\t%d\t%d\t%s\n",
        t, stage, name, duration * 1000, lua_kb, rss, sanitize detail
    f\flush!

snapshot = ->
    set = {}
    set[name] = true for name in pairs package.loaded
    set

start = (stage, name) ->
    return nil unless enabled
    module_seen or= snapshot!
    clockNow!
    { :stage, :name, t: clockNow! }

stop = (handle, detail) ->
    return unless handle and enabled
    writeRow handle.stage, handle.name, clockNow! - handle.t, detail

event = (stage, name, detail) ->
    return unless enabled
    module_seen or= snapshot!
    writeRow stage, name, 0, detail

-- Noms des modules chargés depuis le dernier appel (chaîne triée séparée par
-- des virgules), et nouveau relevé. Sert à attribuer les require lourds
-- (exsurge, polices, moteur) à la pièce ou à l'étape qui les a déclenchés.
newModules = ->
    return "" unless enabled
    return "" unless module_seen
    names = {}
    for name in pairs package.loaded
        names[#names + 1] = name unless module_seen[name]
    module_seen = snapshot!
    table.sort names
    table.concat names, ","

finish = ->
    return unless file
    file\flush!
    file\close!
    file = nil

-- Change la destination avant la première ligne (outil de dev-tools) ; la
-- variable d'environnement reste le mécanisme de production.
setPath = (value) ->
    return false if rows > 0
    path = value
    enabled = value != nil and value != ""
    profil.enabled = enabled
    file = nil
    true

profil.enabled = enabled
profil.start = start
profil.stop = stop
profil.event = event
profil.newModules = newModules
profil.finish = finish
profil.setPath = setPath
profil.isEnabled = -> enabled
profil.peakRssKb = -> max_rss
profil.rowCount = -> rows

profil
