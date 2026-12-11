-- Audit de la psalmodie notée : contrôle la distribution des notes des
-- cadences (médiante, terminaison) sur les syllabes du premier verset de
-- chaque psaume/cantique, contre les formules du ton et l'EUOUAE de
-- l'antienne.
--
-- Aucune règle musicale n'est inventée ici : le GABC produit est celui de
-- gabc_tones.psalm_verse, appelé par le vrai makePsalmChant de
-- cantus_support (seul render_png est remplacé par un bouchon qui enregistre
-- le GABC au lieu de graver un PNG). Les attendus sont :
--   * terminaison : les notes que gabc_tones.euouae_termination attribue aux
--     jetons de la formule imprimée, à partir de l'EUOUAE de l'antienne
--     réellement appariée (même appel que psalm_verse) ;
--   * dernier neume : les groupes de notes de la dernière occurrence complète
--     E-u-o-u-a-e de l'EUOUAE, comparés en nombre de notes à la dernière
--     syllabe du verset ;
--   * médiante : la formule du ton (med_cad = médiante moins l'intonation),
--     même choix de médiante que psalm_verse (solennelle de Benedictus ou
--     Magnificat aux 1re/2e classes, LU p. 113).
-- Les comparaisons de suites se font en suffixe et répétitions immédiates
-- réduites : la récitation qui précède la cadence répète le ténor, et un
-- jeton ouvert se répète sur les syllabes surnuméraires (même réduction que
-- gabc_tones.difference_of).
--
-- Lancer avec l'émulateur (moonrun assigne package.path/cpath) :
--   LD_LIBRARY_PATH=<sqlite nix>/lib KOREADER_DIR=<émulateur> \
--     dev-tools/moonrun dev-tools/psalm_audit.moon --dates 2026-12-08
--
-- Options :
--   --dates A,B,…    dates AAAA-MM-JJ (défaut : 2026-12-08)
--   --db CHEMIN      base liturgique du plugin
--   --gabc DOSSIER   dossier de gabc.koplugin
--   --gregobase BASE base exportée gregobase-office.sqlite
--   --verbose        une ligne détaillée par verset contrôlé, pas seulement
--                    les écarts

-- ffi/loadlib journalise sur `print` : le taire le temps du require.
saved_print = _G.print
_G.print = ->
require "ffi/loadlib"
_G.print = saved_print

DEFAULT_DATES = "2026-12-08"
-- Aucun chemin par défaut : BREVIARIUM_DB (base liturgique du plugin),
-- GABC_SRC (dossier de gabc.koplugin), GABC_DB (base GregoBase exportée).
DEFAULT_DB = os.getenv("BREVIARIUM_DB") or ""
DEFAULT_GABC = os.getenv("GABC_SRC") or ""
DEFAULT_GREGOBASE = os.getenv("GABC_DB") or ""

need = (value, what) ->
    unless value and value != ""
        error "#{what} manquant : le passer en option ou par variable d'environnement"
    value

VERSION = "Rubrics 1960 - 1960"
PREFS = { "Solesmes 1961", "Solesmes", "Solesmes 1934", "Vatican" }

trim = (s) -> (tostring(s or "")\gsub "^%s+", "")\gsub "%s+$", ""

parse_args = ->
    opts = {
        dates: DEFAULT_DATES
        db: DEFAULT_DB
        gabc: DEFAULT_GABC
        gregobase: DEFAULT_GREGOBASE
        verbose: false
    }
    i = 1
    while arg and arg[i]
        a = arg[i]
        if a == "--dates"
            i += 1
            opts.dates = arg[i]
        elseif a == "--db"
            i += 1
            opts.db = arg[i]
        elseif a == "--gabc"
            i += 1
            opts.gabc = arg[i]
        elseif a == "--gregobase"
            i += 1
            opts.gregobase = arg[i]
        elseif a == "--verbose"
            opts.verbose = true
        else
            io.stderr\write "option inconnue : #{a}\n"
            os.exit 2
        i += 1
    opts

-- ---------------------------------------------------------------------------
-- Lecture de l'office et du rang, comme plugin.moon (base du plugin).
-- ---------------------------------------------------------------------------

office_text = (db_path, year, month, day) ->
    store_sqlite = require "store_sqlite"
    office_hours = require "breviarium.office_hours"
    store = require "breviarium.store"
    data = store_sqlite.sqlite db_path
    latin = store.sub data, "web/www/horas/Latin"
    tabulae = store.sub data, "web/www/Tabulae"
    sections = office_hours.office year, month, day, { :latin, :tabulae, version: VERSION }
    -- Rang numérique du jour : même résolution que le sous-processus de
    -- plugin.moon (occurrence.today à Laudes). Sans lui, cantus_context se
    -- rabat sur le titre (« I. classis » -> major), ce qui suffit déjà aux
    -- trois conditions de rang, mais l'audit suit la production.
    rank = nil
    ok, info = pcall require("breviarium.occurrence").today, latin, VERSION, day, month, year, "Laudes"
    rank = info.rank if ok and info
    data\close!
    table.concat(sections, "\n\n"), rank

-- ---------------------------------------------------------------------------
-- Lecture du GABC produit : syllabes et membres (médiante / terminaison).
-- ---------------------------------------------------------------------------

-- Hauteurs d'un groupe de notes : seules les lettres a-m comptent (une
-- majuscule est la même hauteur, cf. gabc_tones.euouae_group), ornements et
-- annotations écartés.
letters_of = (notes) ->
    out = {}
    for c in tostring(notes or "")\gmatch "[a-mA-M]"
        out[#out + 1] = c\lower!
    table.concat out

-- Répétitions immédiates réduites (même normalisation que gabc_tones).
squeeze = (s) ->
    out = {}
    for c in tostring(s or "")\gmatch "."
        out[#out + 1] = c if #out == 0 or out[#out] != c
    table.concat out

is_suffix = (whole, tail) ->
    return true if #tail == 0
    return false if #tail > #whole
    whole\sub(#whole - #tail + 1) == tail

-- Éléments `texte(notes)` d'un GABC, dans l'ordre (les barres et la clef ont
-- un texte vide).
parse_elements = (gabc) ->
    els = {}
    src = tostring gabc or ""
    pos = 1
    while true
        open = src\find "(", pos, true
        break unless open
        close = src\find ")", open + 1, true
        break unless close
        els[#els + 1] = {
            text: src\sub pos, open - 1
            notes: src\sub open + 1, close - 1
        }
        pos = close + 1
    els

-- Syllabes réelles d'un membre : texte non vide et notes non vides.
member_syllables = (elements) ->
    out = {}
    for el in *elements
        continue unless el.text\match "%S"
        continue unless el.notes\match "[a-mA-M]"
        out[#out + 1] = { text: trim(el.text), notes: el.notes }
    out

-- Sépare le GABC d'un verset : psalm_verse ferme la médiante par `(;)` (la
-- barre du `*`) et le verset entier par `(::)` ; sans astérisque, une seule
-- barre finale `(;)`. La terminaison est donc ce qui suit la première `(;)`
-- quand une `(::)` finale existe.
split_members = (gabc) ->
    els = parse_elements gabc
    has_final = false
    for el in *els
        has_final = true if el.notes == "::"
    med, term = {}, nil
    for el in *els
        if el.notes == ";" and has_final and not term
            term = {}
            continue
        if term
            term[#term + 1] = el
        else
            med[#med + 1] = el
    {
        mediant: member_syllables med
        termination: term and member_syllables(term) or nil
    }

syllables_gabc = (syls) ->
    parts = {}
    for s in *syls
        parts[#parts + 1] = "#{s.text}(#{s.notes})"
    table.concat parts, " "

-- ---------------------------------------------------------------------------
-- Attendus des formules.
-- ---------------------------------------------------------------------------

flat_tokens = (tokens) ->
    parts = {}
    for tok in *tokens
        parts[#parts + 1] = letters_of tok.notes
    table.concat parts

-- Médiante chantée : mêmes choix que psalm_verse (position alt du ton si la
-- différence n'y existe pas, médiante solennelle des cantiques), moins les
-- jetons de l'intonation (le premier verset d'un psaume les chante seul).
-- Renvoie aussi le nombre total de jetons de la formule source, pour
-- reconnaître un membre plus court que la formule.
mediant_cadence = (tones, tone, solemn) ->
    tt = tones.resolve tone.name
    return nil unless tt
    requested = tostring(tone.name)\match "^%d+([A-Za-z0-9%*%-]+)$"
    diff = tone.difference or (requested and tt.terminations[requested] and requested) or tt.final
    if tt.alt and not tt.terminations[diff] and tones.TONES[tt.alt].terminations[diff]
        tt = tones.TONES[tt.alt]
    source = (solemn and tt.solemn) or tt.mediant
    notes = tones.parse_notes source
    intro = #(tones.parse_notes tt.intonation)
    cad = {}
    for i = intro + 1, #notes
        cad[#cad + 1] = notes[i]
    cad, #notes

-- Terminaison exacte dérivée de l'EUOUAE (l'appel même de psalm_verse).
termination_notes = (tones, tone) ->
    exact = tones.euouae_termination tone.antiphon_gabc, tone.name
    return nil unless exact
    tones.parse_notes exact

-- Dernier neume de l'EUOUAE : groupes de notes de la DERNIÈRE occurrence
-- complète E-u-o-u-a-e (même lecture que gabc_tones.euouae_tokens), y compris
-- les groupes sans texte qui prolongent sa dernière syllabe, jusqu'à la barre
-- suivante. Un `(::)` du corps de l'antienne (avant l'EUOUAE) ne doit pas
-- être pris pour la fin de l'EUOUAE.
euouae_lyric_letters = (s) ->
    s = (tostring(s or "")\gsub "<[^>]->", "")
    (s\gsub "[^%a]", "")\lower!

last_euouae_neume = (gabc) ->
    src = tostring gabc or ""
    entries = {}
    pos = 1
    while true
        open = src\find "(", pos, true
        break unless open
        close = src\find ")", open + 1, true
        break unless close
        entries[#entries + 1] = {
            lyric: euouae_lyric_letters src\sub(pos, open - 1)
            notes: letters_of src\sub(open + 1, close - 1)
        }
        pos = close + 1
    expected = { "e", "u", "o", "u", "a", "e" }
    seq, final_e = {}, nil
    for idx, e in ipairs entries
        continue if e.lyric == ""
        seq[#seq + 1] = idx
        table.remove seq, 1 if #seq > 6
        if #seq == 6
            complete = true
            for k = 1, 6
                if entries[seq[k]].lyric != expected[k]
                    complete = false
                    break
            final_e = seq[6] if complete
    return nil unless final_e
    out = {}
    for idx = final_e, #entries
        e = entries[idx]
        break if idx > final_e and e.lyric != ""
        break if e.notes == ""
        out[#out + 1] = e.notes
    table.concat out

-- ---------------------------------------------------------------------------
-- Audit d'une date.
-- ---------------------------------------------------------------------------

-- Libellé du psaume/cantique : numéro du psaume lu dans la référence de
-- verset (/:109:1a:/), ou section pour un cantique (/:1:46:/ a un numéro de
-- chapitre, pas de psaume).
unit_label = (u) ->
    if u.canticle
        section = (u.section or "")\gsub "{.*}", ""
        section = trim section
        return section != "" and section or "Cantique"
    n = tostring(u.text or "")\match "^/:(%d+):%d+[a-z]?:/"
    if n
        return "Ps. #{n}"
    section = trim((u.section or "")\gsub "{.*}", "")
    section != "" and section or trim(u.text or "")\sub(1, 40)

audit_date = (opts, modules, date, stats) ->
    y, m, d = date\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
    unless y
        io.stderr\write "date invalide : #{date}\n"
        os.exit 2
    text, rank = office_text need(opts.db, "--db / BREVIARIUM_DB"), tonumber(y), tonumber(m), tonumber(d)
    conditions = modules.context.forOffice text, tonumber(d), tonumber(m), tonumber(y), rank
    cond_list = [k for k, _ in pairs conditions]
    table.sort cond_list

    current = nil
    produced = {}
    -- Bouchon de gravure : enregistre le GABC rendu pour l'unité courante.
    api = {
        render_png: (gabc, render_opts) ->
            if current
                produced[#produced + 1] = { unit: current, gabc: gabc }
            "audit/segment-#{#produced}.png"
    }
    hours = {}
    for entry in *modules.support.HOURS
        hours[entry[1]] = true
    ctx = {
        :api
        base: need(opts.gregobase, "--gregobase / GABC_DB")
        :hours
        prefs: PREFS
        :conditions
        width: 772
        note: 1
        text: 1
        nabc: 1
        recitativa: true
    }
    makeP = modules.support.makePsalmChant ctx, "audit.files", "audit.files"
    chant = (u) ->
        current = u
        value = makeP u
        current = nil
        value

    modules.psalmodia.replace text, chant

    print "\n== #{date}  rang=#{tostring rank or "?"}  conditions=#{table.concat cond_list, " "}"

    for rec in *produced
        u = rec.unit
        continue unless u.genre == "psalm_versus" or u.genre == "canticle_versus"
        continue unless u.verse_index == 1
        stats.verses += 1

        -- Ton de l'antienne : même recherche et même appel que getTone de
        -- makePsalmChant (le cache de production ne change pas le résultat).
        hit = modules.db\lookup u.antiphon, "antiphona", PREFS, conditions
        hit = modules.db\lookup u.antiphon, nil, PREFS, conditions unless hit
        tone = hit and modules.psalmodia.tone(modules.tones, hit.gabc, hit.mode,
            { hora: u.hora, day_name: u.day_name })
        label = unit_label u
        unless tone
            stats.no_tone += 1
            print "V\t#{date}\t#{u.hora}\t#{label}\tsans ton d'antienne"
            continue

        members = split_members rec.gabc
        med_syls = members.mediant
        term_syls = members.termination
        med_prod = table.concat([letters_of(s.notes) for s in *med_syls])
        term_prod = term_syls and table.concat([letters_of(s.notes) for s in *term_syls]) or nil

        -- (c) médiante : la formule du ton est le suffixe de ce qui est chanté.
        med_cad, med_tokens = mediant_cadence modules.tones, tone,
            modules.psalmodia.solemnCanticle(u.section, u.rank_name)
        med_ok = med_cad and is_suffix(squeeze(med_prod), squeeze(flat_tokens med_cad)) or false
        -- (a) terminaison : suite de notes de l'EUOUAE (suffixe, récitation
        -- et répétitions d'un jeton ouvert réduites).
        term_cad = termination_notes modules.tones, tone
        term_ok = nil
        if term_syls and term_cad
            term_ok = is_suffix squeeze(term_prod), squeeze(flat_tokens term_cad)
        -- (b) dernier neume de l'EUOUAE = notes de la dernière syllabe.
        neume = last_euouae_neume tone.antiphon_gabc
        last_syl = term_syls and term_syls[#term_syls]
        last_count = last_syl and #letters_of(last_syl.notes) or 0
        neume_ok = nil
        if neume and last_syl
            neume_ok = #neume == last_count

        if term_syls
            stats.terminations += 1
            if term_cad
                stats.a_total += 1
                stats.a_ok += 1 if term_ok
                stats.a_fail += 1 if term_ok == false
            stats.b_total += 1
            stats.b_ok += 1 if neume_ok
            stats.b_fail += 1 if neume_ok == false
        if med_cad
            stats.c_total += 1
            stats.c_ok += 1 if med_ok
            stats.c_fail += 1 unless med_ok
        stats.euouae_unmatched += 1 if not term_cad
        stats.fallback += 1 if tone.fallback

        -- Classement des écarts par cause apparente, sans règle musicale :
        -- seul l'état mesuré (notes en moins à gauche/droite, membre plus
        -- court que la formule, séquence différente ailleurs) est nommé.
        if neume_ok == false
            if last_count < #neume
                stats.b_left += 1
            elseif last_count > #neume
                stats.b_right += 1
            else
                stats.b_same_len += 1
        if term_ok == false
            expected = squeeze flat_tokens term_cad
            if is_suffix(expected, squeeze term_prod)
                stats.a_prefix += 1
            else
                stats.a_other += 1
        unless med_ok
            if med_syls and #med_syls < med_tokens
                stats.c_short_member += 1
            elseif is_suffix(squeeze(flat_tokens(med_cad)), squeeze(med_prod))
                stats.c_prefix += 1
            else
                stats.c_other += 1

        causes = {}
        causes[#causes + 1] = "b" if neume_ok == false
        causes[#causes + 1] = "a" if term_ok == false
        causes[#causes + 1] = "c" unless med_ok
        causes[#causes + 1] = "euouae" if not term_cad
        state = #causes == 0 and "ok" or table.concat(causes, ",")

        ton = tone.name
        if tone.read and tone.read != tone.difference
            ton ..= " (lue #{tone.read})"
        ton ..= " (repli)" if tone.fallback
        euouae = tone.euouae or ""

        if opts.verbose or #causes > 0
            print "V\t#{date}\t#{u.hora}\t#{label}\t#{ton}\t#{state}\t#{hit.id}:#{hit.version}"
            print "   EUOUAE     : #{euouae}  (dernier neume #{tostring neume or "?"})"
            print "   médiante   : #{syllables_gabc med_syls}"
            print "   terminaison: #{term_syls and syllables_gabc(term_syls) or "—"}"
        if neume_ok == false
            penult = #term_syls >= 2 and term_syls[#term_syls - 1] or nil
            print "   ÉCART b    : dernier neume EUOUAE #{neume} (#{#neume} notes) ; dernière syllabe « #{last_syl.text} » #{letters_of last_syl.notes} (#{last_count})" ..
                (penult and " ; pénultième « #{penult.text} » #{letters_of penult.notes}" or "")
        if term_ok == false
            print "   ÉCART a    : attendu (EUOUAE) #{squeeze flat_tokens term_cad} ; produit #{squeeze term_prod}"
        unless med_ok
            print "   ÉCART c    : médiante attendue #{squeeze flat_tokens(med_cad)} ; produit #{squeeze med_prod} (#{#med_syls} syllabes, #{med_tokens} jetons de formule)"
        if not term_cad and term_syls
            print "   EUOUAE non appariée : aucun contrôle a/b possible (ton #{tone.name})"

opts = parse_args!

gabc_dir = need opts.gabc, "--gabc / GABC_SRC"
package.path = gabc_dir .. "/?.lua;" .. gabc_dir .. "/?/init.lua;" ..
    gabc_dir .. "/engine/?.lua;" .. gabc_dir .. "/engine/?/init.lua;" .. package.path

modules = {}
modules.tones = require "gabc_tones"
modules.lookup = require "gabc_lookup"
modules.psalmodia = require "breviarium.render.psalmodia"
modules.context = require "breviarium.cantus_context"

-- L'adaptateur KOReader n'est utilisé que pour ses callbacks : ses
-- dépendances d'interface sont bouchonnées, sa logique reste celle de
-- production (comme cantus_probe.moon en mode --audit).
stubs = {
    ["libs/libkoreader-lfs"]: -> { attributes: -> nil, mkdir: -> true }
    logger: -> { warn: -> }
    gettext: -> (s) -> s
}
for name, make in pairs stubs
    package.loaded[name] = make!
modules.support = require "cantus_support"

db, err = modules.lookup.open need(opts.gregobase, "--gregobase / GABC_DB")
unless db
    io.stderr\write "base GregoBase illisible : #{tostring err}\n"
    os.exit 2
modules.db = db

stats = {
    verses: 0
    no_tone: 0
    terminations: 0
    a_total: 0
    a_ok: 0
    a_fail: 0
    a_prefix: 0
    a_other: 0
    b_total: 0
    b_ok: 0
    b_fail: 0
    b_left: 0
    b_right: 0
    b_same_len: 0
    c_total: 0
    c_ok: 0
    c_fail: 0
    c_short_member: 0
    c_prefix: 0
    c_other: 0
    euouae_unmatched: 0
    fallback: 0
}

for date in opts.dates\gmatch "[^,]+"
    date = trim date
    continue if date == ""
    audit_date opts, modules, date, stats

db\close!

print "\n== RÉSUMÉ"
print "versets notés contrôlés        : #{stats.verses}"
print "sans ton d'antienne           : #{stats.no_tone}"
print "terminaisons contrôlées       : #{stats.terminations}"
print "  (a) suite = EUOUAE          : #{stats.a_ok} ok, #{stats.a_fail} écarts (sur #{stats.a_total})"
print "      dont préfixe non chanté : #{stats.a_prefix} ; note manquante/différente : #{stats.a_other}"
print "  (b) dernier neume          : #{stats.b_ok} ok, #{stats.b_fail} écarts (sur #{stats.b_total})"
print "      dont dernière syllabe plus courte : #{stats.b_left} ; plus longue : #{stats.b_right} ; même longueur : #{stats.b_same_len}"
print "médiantes contrôlées          : #{stats.c_ok} ok, #{stats.c_fail} écarts (sur #{stats.c_total})"
print "  dont membre plus court que la formule : #{stats.c_short_member} ; préfixe non chanté : #{stats.c_prefix} ; autre : #{stats.c_other}"
print "EUOUAE sans terminaison       : #{stats.euouae_unmatched}"
print "tons en repli (finale du mode): #{stats.fallback}"
