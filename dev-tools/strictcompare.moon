-- -*- moonscript -*-
-- Outil de vérification jetable (non embarqué) : le pendant STRICT de
-- flatcompare.
--
-- flatcompare normalise volontairement casse, accents, ponctuation, æ/œ,
-- j/i, v/u et les glyphes ℣/℟, si bien qu'une vraie divergence sur l'un de
-- ces points lui échappe. Cet outil aplatit le même texte latin, mais ne
-- normalise QUE ce qui est une vraie différence de forme HTML entre les deux
-- rendus (glyphe ℣/℟ contre « V. »/« R. », entités, suites d'espaces), puis
-- rapporte chaque différence au niveau du mot, groupée par couple
-- (mot de référence, mot du port).
--
--     dev-tools/strictcompare --port <dir> --reference <dir> [--top N]
--                              [--dates dates.txt] [--examples K] [--erreurs-do]
--
-- Avec --erreurs-do, chaque série est confrontée aux erreurs documentées de
-- divinum-officium (dev-tools/erreurs_do.moon). Les changements d'Office
-- entier sont d'abord reconnus au niveau du jour (erreurs_do.classify_day),
-- puis les règles par série s'appliquent. L'en-tête rapporte combien de
-- séries sont expliquées et combien restent inexpliquées ; seules les
-- inexpliquées sont détaillées. Code de retour 0 s'il n'y en a aucune.
--
-- Port MoonScript de dev-tools/strictcompare.py ; mêmes options, même sortie.

import insert, concat, sort, remove from table
import floor from math

DIR = os.getenv "MOONRUN_DIR"
load_moon = (name) -> assert(require("moonscript").loadfile("#{DIR}/#{name}.moon"))(true)
sd = load_moon "structdiff"
ed = load_moon "erreurs_do"

VERSICLE = "\226\132\163"
RESPONSE = "\226\132\159"

decode_utf8 = (s, i) ->
    b = s\byte i
    if b < 128
        return b, i + 1
    if b < 224
        return (b - 192) * 64 + s\byte(i + 1) - 128, i + 2
    if b < 240
        return (b - 224) * 4096 + (s\byte(i + 1) - 128) * 64 + s\byte(i + 2) - 128, i + 3
    (b - 240) * 262144 + (s\byte(i + 1) - 128) * 4096 +
        (s\byte(i + 2) - 128) * 64 + s\byte(i + 3) - 128, i + 4

-- Premiers n caractères (pas octets).
utf8_prefix = (s, n) ->
    i, c = 1, 0
    while i <= #s and c < n
        b = s\byte i
        i += if b < 128 then 1 elseif b < 224 then 2 elseif b < 240 then 3 else 4
        c += 1
    s\sub 1, i - 1

-- Normalise uniquement les différences de forme du rendu. Le glyphe ℣/℟ de
-- la référence est déjà suivi de son point : il se réduit à la LETTRE nue,
-- jamais à « V. »/« R. », sinon « ℟.br. » devient « R..br. ».
norm_shape = (s) ->
    s = s\gsub VERSICLE, "V"
    s = s\gsub RESPONSE, "R"
    sd.py_collapse s

-- Aplatit une liste de sections en mots. skip_intro retire les sections
-- « (header) » (ligne de rang et « Commemoratio: … » du port), qui n'ont pas
-- d'équivalent dans l'en-tête HTML de la référence.
tokens = (sections, skip_intro=false) ->
    out = {}
    return out unless sections
    for sec in *sections
        name, text = sec[1], sec[2]
        continue if skip_intro and name == "(header)"
        for tok in norm_shape(text)\gmatch "%S+"
            insert out, tok
    out

-- Équivalent de repr(str) de Python pour les chaînes rencontrées.
py_repr = (s) ->
    quote = "'"
    if s\find("'", 1, true) and not s\find('"', 1, true)
        quote = '"'
    out = {}
    i = 1
    while i <= #s
        cp, nxt = decode_utf8 s, i
        ch = s\sub i, nxt - 1
        i = nxt
        if ch == quote or ch == "\\"
            insert out, "\\" .. ch
        elseif cp == 9
            insert out, "\\t"
        elseif cp == 10
            insert out, "\\n"
        elseif cp == 13
            insert out, "\\r"
        elseif cp < 32 or cp == 127 or (cp >= 128 and cp < 160)
            insert out, string.format "\\x%02x", cp
        else
            insert out, ch
    quote .. concat(out) .. quote

slice0 = (t, lo, hi) -> [t[i + 1] for i = lo, hi - 1]

-- ---------------------------------------------------------------------------
-- SequenceMatcher (difflib, isjunk=None) — identique à flatcompare
-- ---------------------------------------------------------------------------

matcher = (a, b, autojunk=true) ->
    la, lb = #a, #b
    b2j = {}
    for i = 0, lb - 1
        elt = b[i + 1]
        b2j[elt] or= {}
        b2j[elt][#b2j[elt] + 1] = i
    if autojunk and lb >= 200
        ntest = floor(lb / 100) + 1
        for elt, idxs in pairs b2j
            b2j[elt] = nil if #idxs > ntest

    find_longest_match = (alo, ahi, blo, bhi) ->
        besti, bestj, bestsize = alo, blo, 0
        j2len = {}
        for i = alo, ahi - 1
            newj2len = {}
            js = b2j[a[i + 1]] or {}
            for j in *js
                continue if j < blo
                break if j >= bhi
                k = (j2len[j - 1] or 0) + 1
                newj2len[j] = k
                if k > bestsize
                    besti, bestj, bestsize = i - k + 1, j - k + 1, k
            j2len = newj2len
        while besti > alo and bestj > blo and a[besti] == b[bestj]
            besti -= 1
            bestj -= 1
            bestsize += 1
        while besti + bestsize < ahi and bestj + bestsize < bhi and
              a[besti + bestsize + 1] == b[bestj + bestsize + 1]
            bestsize += 1
        besti, bestj, bestsize

    blocks_cache = nil
    matching_blocks = ->
        if blocks_cache == nil
            queue = {{0, la, 0, lb}}
            blocs = {}
            while #queue > 0
                cur = remove queue
                i, j, k = find_longest_match cur[1], cur[2], cur[3], cur[4]
                if k > 0
                    blocs[#blocs + 1] = {i, j, k}
                    if cur[1] < i and cur[3] < j
                        queue[#queue + 1] = {cur[1], i, cur[3], j}
                    if i + k < cur[2] and j + k < cur[4]
                        queue[#queue + 1] = {i + k, cur[2], j + k, cur[4]}
            sort blocs, (x, y) ->
                return x[1] < y[1] if x[1] ~= y[1]
                return x[2] < y[2] if x[2] ~= y[2]
                x[3] < y[3]
            i1, j1, k1 = 0, 0, 0
            nonadj = {}
            for blk in *blocs
                i2, j2, k2 = unpack blk
                if i1 + k1 == i2 and j1 + k1 == j2
                    k1 += k2
                else
                    if k1 > 0
                        nonadj[#nonadj + 1] = {i1, j1, k1}
                    i1, j1, k1 = i2, j2, k2
            if k1 > 0
                nonadj[#nonadj + 1] = {i1, j1, k1}
            nonadj[#nonadj + 1] = {la, lb, 0}
            blocks_cache = nonadj
        blocks_cache

    opcodes = ->
        answer = {}
        i, j = 0, 0
        for blk in *matching_blocks!
            ai, bj, size = unpack blk
            tag = nil
            if i < ai and j < bj
                tag = "replace"
            elseif i < ai
                tag = "delete"
            elseif j < bj
                tag = "insert"
            if tag
                answer[#answer + 1] = {tag, i, ai, j, bj}
            i, j = ai + size, bj + size
            if size > 0
                answer[#answer + 1] = {"equal", ai, i, bj, j}
        answer

    {matching_blocks: matching_blocks, opcodes: opcodes}

-- ---------------------------------------------------------------------------
-- Système de fichiers
-- ---------------------------------------------------------------------------

shell_quote = (s) -> "'" .. (s\gsub("'", "'\\''")) .. "'"

is_dir = (path) -> os.execute("test -d " .. shell_quote path) == 0

list_dir = (path) ->
    p = io.popen "ls -1 -- " .. shell_quote path
    return {} unless p
    out = {}
    for line in p\lines!
        insert out, line
    p\close!
    out

die = (msg) ->
    io.stderr\write "strictcompare: #{msg}\n"
    os.exit 2

USAGE = [[Usage : dev-tools/strictcompare --port DIR --reference DIR [options]

  --port DIR          corpus du port
  --reference DIR     corpus de référence
  --dates FILE        liste de dates (défaut : sous-dossiers de --reference)
  --top N             nombre de classes d'écarts à afficher (défaut : 40)
  --examples K        exemples par classe (défaut : 2)
  --erreurs-do        classer selon les erreurs DO documentées]]

parse_args = ->
    args = {port: nil, reference: nil, dates: nil, top: 40, examples: 2,
            erreurs_do: false}
    i = 1
    while i <= #arg
        opt = arg[i]
        name, inline = opt\match "^%-%-([%a%-]+)=(.*)$"
        name or= opt\match "^%-%-([%a%-]+)$"
        if opt == "-h"
            name = "help"
        unless name
            die "option inconnue : #{opt}"
        value = nil
        if inline ~= nil
            value = inline
        elseif name ~= "help" and name ~= "erreurs-do"
            i += 1
            value = arg[i]
            die "valeur attendue après --#{name}" if value == nil
        switch name
            when "port"
                args.port = value
            when "reference"
                args.reference = value
            when "dates"
                args.dates = value
            when "top"
                args.top = tonumber(value) or die "valeur entière attendue après --top"
            when "examples"
                args.examples = tonumber(value) or die "valeur entière attendue après --examples"
            when "erreurs-do"
                args.erreurs_do = true
            when "help"
                print USAGE
                os.exit 0
            else
                die "option inconnue : #{opt}"
        i += 1
    die "--port et --reference sont obligatoires" unless args.port and args.reference
    args

-- ---------------------------------------------------------------------------
-- Comparaison
-- ---------------------------------------------------------------------------

table_size = (t) ->
    n = 0
    for _ in pairs t
        n += 1
    n

main = ->
    args = parse_args!

    dates = {}
    if args.dates
        for line in io.lines args.dates
            t = sd.py_trim line
            insert dates, t if t ~= ""
    else
        for d in *list_dir args.reference
            insert dates, d if is_dir "#{args.reference}/#{d}"
        sort dates

    class_list, class_map = {}, {}
    where = {}
    identified = {}
    unexplained_where = {}
    pair_count = 0

    for d in *dates
        rd = "#{args.reference}/#{d}"
        continue unless is_dir rd
        port_dir = "#{args.port}/#{d}"
        port_set = {}
        if is_dir port_dir
            for fn in *list_dir port_dir
                port_set[fn] = true
        ref_files = list_dir rd
        sort ref_files
        day_pages = {}
        for fn in *ref_files
            continue unless port_set[fn]
            hora = (fn\match "%.html$") and fn\sub(1, #fn - 5) or fn
            a = tokens sd.extract_epubgen2_latin_sections "#{rd}/#{fn}"
            b = tokens sd.extract_port_sections("#{port_dir}/#{fn}"), true
            continue if #a == 0 or #b == 0
            pair_count += 1
            page_runs = {}
            sm = matcher a, b, false
            for op in *sm\opcodes!
                tag, i1, i2, j1, j2 = unpack op
                continue if tag == "equal"
                ref = concat slice0(a, i1, i2), " "
                port = concat slice0(b, j1, j2), " "
                key = utf8_prefix(ref, 60) .. "\0" .. utf8_prefix(port, 60)
                insert page_runs, {key, ref, port}
            insert day_pages, {hora, page_runs}

        day_ids = {}
        if args.erreurs_do
            hnr = {}
            for page in *day_pages
                run_pairs = {}
                for run in *page[2]
                    insert run_pairs, {run[2], run[3]}
                insert hnr, {page[1], run_pairs}
            day_ids = ed.classify_day d, hnr
            day_ids = {} unless type(day_ids) == "table"

        for page in *day_pages
            hora = page[1]
            for run in *page[2]
                key, ref, port = run[1], run[2], run[3]
                entry = class_map[key]
                unless entry
                    entry = {ref: ref, port: port, key: key,
                        kref: utf8_prefix(ref, 60), kport: utf8_prefix(port, 60),
                        n: 0, seq: #class_list + 1}
                    class_map[key] = entry
                    insert class_list, entry
                entry.n += 1
                where[key] or= {}
                if #where[key] < args.examples
                    insert where[key], "#{d} #{hora}"
                if args.erreurs_do
                    h = ((hora or "")\match "^%s*(.-)%s*$")\lower!
                    eid = day_ids[h]
                    eid = ed.classify(d, hora, ref, port) if eid == nil
                    idt = identified[key]
                    unless idt
                        idt = {none: 0, ids: {}}
                        identified[key] = idt
                    if eid == nil
                        idt.none += 1
                        unexplained_where[key] or= {}
                        if #unexplained_where[key] < args.examples
                            insert unexplained_where[key], "#{d} #{hora}"
                    else
                        idt.ids[eid] = (idt.ids[eid] or 0) + 1

    total_runs = 0
    for entry in *class_list
        total_runs += entry.n

    known, unexplained = {}, {}
    if args.erreurs_do
        for entry in *class_list
            idt = identified[entry.key]
            continue unless idt
            continue unless idt.none == 0
            names = {}
            for name in pairs idt.ids
                insert names, name
            sort names
            known[entry.key] = concat names, "+"

        for entry in *class_list
            unless known[entry.key]
                idt = identified[entry.key]
                unexplained[#unexplained + 1] = {entry: entry,
                    none: idt and idt.none or 0, seq: entry.seq}
        sort unexplained, (x, y) ->
            return x.none > y.none if x.none ~= y.none
            x.seq < y.seq

        by_id = {}
        for _, name in pairs known
            by_id[name] = (by_id[name] or 0) + 1
        detail_names = {}
        for name in pairs by_id
            insert detail_names, name
        sort detail_names
        parts = {}
        for name in *detail_names
            insert parts, "#{name}: #{by_id[name]}"
        detail = #parts > 0 and concat(parts, ", ") or "aucune"

        print "#{#class_list} séries, dont #{table_size(known)} erreurs DO documentées (#{detail}), #{#unexplained} inexpliquées"

    print "#{pair_count} (date, hour) pairs compared; #{total_runs} difference runs, #{#class_list} distinct classes\n"

    if args.erreurs_do
        for i = 1, math.min(args.top, #unexplained)
            item = unexplained[i]
            entry = item.entry
            print string.format "x%-5d REF=%s\n       PORT=%s\n       ex: %s",
                item.none, py_repr(entry.kref), py_repr(entry.kport),
                concat(unexplained_where[entry.key] or {}, ", ")
        return #unexplained == 0 and 0 or 1

    ranked = {}
    for entry in *class_list
        insert ranked, entry
    sort ranked, (x, y) ->
        return x.n > y.n if x.n ~= y.n
        x.seq < y.seq
    for i = 1, math.min(args.top, #ranked)
        entry = ranked[i]
        print string.format "x%-5d REF=%s\n       PORT=%s\n       ex: %s",
            entry.n, py_repr(entry.kref), py_repr(entry.kport),
            concat(where[entry.key] or {}, ", ")
    0

os.exit main!

-- Local variables:
-- indent-tabs-mode: nil
-- End:
