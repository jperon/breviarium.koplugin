-- -*- moonscript -*-
-- Outil de vérification jetable (non embarqué) : aplatit le texte latin par
-- (date, heure) des deux corpus, normalise l'orthographe et note avec un
-- SequenceMatcher (difflib). Port MoonScript de dev-tools/flatcompare.py ;
-- mêmes options, même sortie. L'extraction HTML, la normalisation et
-- SequenceMatcher sont incorporés ici (structdiff.moon reste pour les autres usages).
--
--     dev-tools/flatcompare --port <corpus-port> --reference <corpus-ref> \
--         [--dates dates.txt] [--out results.json] [--worst N] \
--         [--metric ratio|diverg] [--noise-min N] [--gap N]

import concat, sort, remove from table
import floor, exp, max, min, abs from math

HORAS = {"Matutinum", "Laudes", "Prima", "Tertia", "Sexta", "Nona", "Vespera", "Completorium"}

DIVERG_SCALE = 120.0
DIVERG_POWER = 1.8
DIVERG_MISSING_FACTOR = 4.0
DIVERG_INVERSION_THRESHOLD = 0.9
DIVERG_INVERSION_FACTOR = 3.0

NBSP = "\194\160"
EN_SPACE = "\226\128\130"
EM_SPACE = "\226\128\131"
FIG_SPACE = "\226\128\135"
NARROW_NBSP = "\226\128\175"
THIN_SPACE = "\226\128\137"
VERSICLE = "\226\132\163"
RESPONSE = "\226\132\159"
BR_PAT = "<[Bb][Rr]%s*/?>"

ENTITES = {
    amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'",
    nbsp: NBSP, ensp: EN_SPACE, emsp: EM_SPACE, thinsp: THIN_SPACE,
    uarr: "\226\134\145", darr: "\226\134\147",
    aelig: "æ", AElig: "Æ", oelig: "œ", OElig: "Œ",
    eacute: "é", egrave: "è", ecirc: "ê", euml: "ë",
    aacute: "á", agrave: "à", acirc: "â", auml: "ä", atilde: "ã", aring: "å",
    iacute: "í", igrave: "ì", icirc: "î", iuml: "ï",
    oacute: "ó", ograve: "ò", ocirc: "ô", ouml: "ö", otilde: "õ",
    uacute: "ú", ugrave: "ù", ucirc: "û", uuml: "ü",
    yacute: "ý", yuml: "ÿ", ntilde: "ñ", ccedil: "ç",
    Eacute: "É", Egrave: "È", Ecirc: "Ê", Euml: "Ë",
    Aacute: "Á", Agrave: "À", Acirc: "Â", Auml: "Ä", Atilde: "Ã", Aring: "Å",
    Iacute: "Í", Igrave: "Ì", Icirc: "Î", Iuml: "Ï",
    Oacute: "Ó", Ograve: "Ò", Ocirc: "Ô", Ouml: "Ö", Otilde: "Õ",
    Uacute: "Ú", Ugrave: "Ù", Ucirc: "Û", Uuml: "Ü",
    Yacute: "Ý", Ntilde: "Ñ", Ccedil: "Ç",
}

utf8_char = (cp) ->
    if cp < 128
        return string.char cp
    if cp < 2048
        return string.char 192 + floor(cp / 64), 128 + cp % 64
    if cp < 65536
        return string.char 224 + floor(cp / 4096), 128 + floor(cp / 64) % 64, 128 + cp % 64
    string.char 240 + floor(cp / 262144), 128 + floor(cp / 4096) % 64,
        128 + floor(cp / 64) % 64, 128 + cp % 64

html_unescape = (s) ->
    s = s\gsub "&%#x(%x+);?", (h) -> utf8_char tonumber(h, 16)
    s = s\gsub "&%#(%d+);?", (n) -> utf8_char tonumber(n)
    s\gsub "&([%a]+);?", (name) -> ENTITES[name] or "&#{name}"

trim = (s) -> s\match "^%s*(.-)%s*$" or ""

split_lines = (s) ->
    out = {}
    i = 1
    while true
        j = s\find("\n", i, true)
        if j
            out[#out + 1] = s\sub i, j - 1
            i = j + 1
        else
            out[#out + 1] = s\sub i
            break
    out

clean_lines = (s) ->
    lines = {}
    for line in *split_lines s
        t = trim line
        lines[#lines + 1] = t if t ~= ""
    trim concat lines, " "

strip_tags = (s) -> s\gsub "<[^>]+>", ""

-- ---------------------------------------------------------------------------
-- Normalisation orthographique (équivalent de normalize() en Python)
-- ---------------------------------------------------------------------------

-- La table Python ne contient QUE ces lettres : ǽ/Ǽ, par exemple, reste
-- non-ASCII et est supprimé par la regex [^a-z0-9\s], pas retranscrit "ae".
ACCENTS = {}
for t in *{{0xE1, "a"}, {0xE9, "e"}, {0xED, "i"}, {0xF3, "o"}, {0xFA, "u"},
           {0xFD, "y"}, {0xE0, "a"}, {0xE8, "e"}, {0xEC, "i"}, {0xF2, "o"},
           {0xF9, "u"}, {0xE2, "a"}, {0xEA, "e"}, {0xEE, "i"}, {0xF4, "o"},
           {0xFB, "u"}, {0xE4, "a"}, {0xEB, "e"}, {0xEF, "i"}, {0xF6, "o"},
           {0xFC, "u"}, {0xF1, "n"}, {0xE7, "c"}}
    ACCENTS[t[1]] = t[2]
for t in *{{0xC1, "a"}, {0xC9, "e"}, {0xCD, "i"}, {0xD3, "o"}, {0xDA, "u"},
           {0xDD, "y"}, {0xC0, "a"}, {0xC8, "e"}, {0xCC, "i"}, {0xD2, "o"},
           {0xD9, "u"}, {0xC2, "a"}, {0xCA, "e"}, {0xCE, "i"}, {0xD4, "o"},
           {0xDB, "u"}, {0xC4, "a"}, {0xCB, "e"}, {0xCF, "i"}, {0xD6, "o"},
           {0xDC, "u"}, {0xD1, "n"}, {0xC7, "c"}}
    ACCENTS[t[1]] = t[2]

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

normalize = (s) ->
    out = {}
    i = 1
    while i <= #s
        cp, next_i = decode_utf8 s, i
        i = next_i
        if cp == 0xE6 or cp == 0xC6
            out[#out + 1] = "ae"
        elseif cp == 0x153 or cp == 0x152
            out[#out + 1] = "oe"
        elseif cp == 0x2123  -- ℣ -> v -> u
            out[#out + 1] = "u"
        elseif cp == 0x211F  -- ℟ -> r
            out[#out + 1] = "r"
        elseif ACCENTS[cp]
            out[#out + 1] = ACCENTS[cp]
        elseif cp >= 65 and cp <= 90
            if cp == 0x4A  -- J -> j -> i
                out[#out + 1] = "i"
            elseif cp == 0x56  -- V -> v -> u
                out[#out + 1] = "u"
            else
                out[#out + 1] = string.char cp + 32
        elseif cp == 0x6A
            out[#out + 1] = "i"  -- j -> i
        elseif cp == 0x76
            out[#out + 1] = "u"  -- v -> u
        elseif (cp >= 97 and cp <= 122) or (cp >= 48 and cp <= 57)
            out[#out + 1] = string.char cp
        elseif cp == 32 or cp == 9 or cp == 10 or cp == 13 or cp == 12 or cp == 11
            out[#out + 1] = " "
        else
            out[#out + 1] = " "  -- [^a-z0-9\s]
    trim (concat out)\gsub("%s+", " ")

words = (s) -> [t for t in s\gmatch "%S+"]

-- ---------------------------------------------------------------------------
-- SequenceMatcher (difflib, isjunk=None)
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

    ratio = ->
        total = 0
        for blk in *matching_blocks!
            total += blk[3]
        if la + lb > 0 then 2.0 * total / (la + lb) else 1.0

    {matching_blocks: matching_blocks, opcodes: opcodes, ratio: ratio}

slice0 = (t, lo, hi) -> [t[i + 1] for i = lo, hi - 1]

merge_div_runs = (ops, eg, port, gap) ->
    runs = {}
    cur = nil
    last_i2 = nil
    for op in *ops
        tag, i1, i2, j1, j2 = unpack op
        continue if tag == "equal"
        if cur ~= nil and last_i2 ~= nil and i1 - last_i2 > gap
            runs[#runs + 1] = cur
            cur = nil
        if cur == nil
            cur = {miss: 0, add: 0, repeg: 0, report: 0, miss_tok: {}, add_tok: {}}
        switch tag
            when "delete"
                cur.miss += i2 - i1
                for tok in *slice0(eg, i1, i2)
                    cur.miss_tok[#cur.miss_tok + 1] = tok
            when "insert"
                cur.add += j2 - j1
                for tok in *slice0(port, j1, j2)
                    cur.add_tok[#cur.add_tok + 1] = tok
            else
                cur.repeg += i2 - i1
                cur.report += j2 - j1
        last_i2 = i2
    if cur ~= nil
        runs[#runs + 1] = cur
    runs

is_inversion = (a_tok, b_tok) ->
    return false if #a_tok == 0 or #b_tok == 0
    matcher(a_tok, b_tok, false)\ratio! >= DIVERG_INVERSION_THRESHOLD

global_inversion = (eg, port, noise_min) ->
    deleted, inserted = {}, {}
    for op in *matcher(eg, port, false)\opcodes!
        tag, i1, i2, j1, j2 = unpack op
        switch tag
            when "delete"
                for tok in *slice0(eg, i1, i2)
                    deleted[#deleted + 1] = tok
            when "insert"
                for tok in *slice0(port, j1, j2)
                    inserted[#inserted + 1] = tok
            when "replace"
                for tok in *slice0(eg, i1, i2)
                    deleted[#deleted + 1] = tok
                for tok in *slice0(port, j1, j2)
                    inserted[#inserted + 1] = tok
    return false if #deleted < noise_min or #inserted < noise_min
    is_inversion deleted, inserted

divergence_score = (eg, port, noise_min=8, gap=8) ->
    runs = merge_div_runs matcher(eg, port, false)\opcodes!, eg, port, gap
    total = 0.0
    max_run = 0
    missing_total = 0
    sig = 0
    for r in *runs
        size = max r.miss + r.repeg, r.add + r.report
        continue if size < noise_min
        sig += 1
        max_run = max max_run, size
        missing_total += r.miss
        weight = (size / DIVERG_SCALE) ^ DIVERG_POWER
        weight *= DIVERG_MISSING_FACTOR if r.miss > 0
        weight *= DIVERG_INVERSION_FACTOR if is_inversion r.miss_tok, r.add_tok
        total += weight
    global_inv = global_inversion eg, port, noise_min
    total += DIVERG_INVERSION_FACTOR if global_inv
    exp(-total), {
        divergence_runs: sig,
        max_run_tokens: max_run,
        missing_tokens: missing_total,
        inversion_runs: global_inv and 1 or 0,
    }

-- ---------------------------------------------------------------------------
-- Extraction HTML (structdiff.moon, incorporé ici)
-- ---------------------------------------------------------------------------

BLOCK_TAGS = {p: true, div: true, tr: true, td: true, table: true}

inline_safe_text = (h) ->
    h = h\gsub BR_PAT, "\n"
    h = h\gsub "<[^>]+>", (tag) ->
        inner = tag\match "^</?([^%s/>]+)"
        return "" unless inner
        name = inner\lower!
        if BLOCK_TAGS[name] or name\match "^h[1-6]$"
            return "\n"
        ""
    html_unescape h

extract_epubgen2_latin_sections = (path) ->
    f = io.open path, "r"
    return nil unless f
    text = f\read "*a"
    f\close!
    sections = {}
    for row in text\gmatch "<TR>(.-)</TR>"
        tds = {}
        for td in row\gmatch "<TD[^>]*>(.-)</TD>"
            tds[#tds + 1] = td
        continue if #tds == 0
        latin_td = tds[1]
        heading = latin_td\match "^%s*<b>(.-)</b>"
        heading or= latin_td\match "<br%s*/?>%s*<b>(.-)</b>"
        name = heading and trim(strip_tags heading) or "?"
        body = latin_td
        if #name <= 1
            name = "?"
        else
            body = latin_td\gsub("<b>.-</b>", "", 1)
        body = body\gsub(BR_PAT, "\n")
        body = html_unescape strip_tags body
        body = body\gsub("[ \t]+", " ")
        clean = clean_lines body
        if clean ~= ""
            clean = name .. " " .. clean if name ~= "?"
            sections[#sections + 1] = {name, clean}
        elseif name ~= "?"
            sections[#sections + 1] = {name, name}
    sections

extract_port_sections = (path) ->
    f = io.open path, "r"
    return nil unless f
    text = f\read "*a"
    f\close!

    blocks = {}
    pos = 1
    while true
        s, e = text\find "<h3>.-</h3>", pos
        unless s
            blocks[#blocks + 1] = text\sub pos
            break
        blocks[#blocks + 1] = text\sub pos, s - 1
        blocks[#blocks + 1] = text\sub s, e
        pos = e + 1

    sections = {}
    cur_name = "(intro)"
    seen_h3 = false
    for b in *blocks
        name_html, annot_html = b\match "^<h3><span[^>]*>(.-)</span>(.-)</h3>"
        if name_html
            seen_h3 = true
            cur_name = trim strip_tags name_html
            annotation = annot_html and trim(strip_tags annot_html) or ""
            head = cur_name
            head = head .. " " .. html_unescape(annotation) if annotation ~= ""
            sections[#sections + 1] = {cur_name, head}
            continue
        unless seen_h3
            for p in b\gmatch "<p>(.-)</p>"
                if p\match '^%s*<span class="rd">' or p\match '^%s*<span class="s m">'
                    sections[#sections + 1] = {"(header)", ""}
                    continue
                clean = clean_lines inline_safe_text p
                sections[#sections + 1] = {cur_name, clean} if clean ~= ""
            continue
        b = b\gsub('<p><span class="rd">.-</p>', "")
        b = b\gsub('<p><span class="s m">.-</p>', "")
        clean = clean_lines inline_safe_text b
        sections[#sections + 1] = {cur_name, clean} if clean ~= ""
    sections

flat_text = (path, extractor) ->
    secs = extractor path
    return nil unless secs
    words normalize concat [sec[2] for sec in *secs], " "

-- ---------------------------------------------------------------------------
-- Sortie (texte et JSON)
-- ---------------------------------------------------------------------------

py_float = (x) ->
    if x == floor(x) and abs(x) < 1e16
        return string.format "%.1f", x
    for p = 1, 17
        s = string.format "%." .. p .. "g", x
        return s if tonumber(s) == x
    string.format "%.17g", x

py_json = (results) ->
    lines = {"["}
    fields = {
      "date", "hora", "ratio", "diverg", "eg_len", "port_len",
      "max_run_tokens", "missing_tokens", "inversion_runs",
    }
    for i, r in ipairs results
        lines[#lines + 1] = " {"
        for k, field in ipairs fields
            v = r[field]
            val = if field == "ratio" or field == "diverg"
                py_float v
            elseif type(v) == "number"
                string.format "%d", v
            else
                "\"" .. v .. "\""
            comma = k < #fields and "," or ""
            lines[#lines + 1] = "  \"#{field}\": #{val}#{comma}"
        lines[#lines + 1] = if i < #results then " }," else " }"
    lines[#lines + 1] = "]"
    concat lines, "\n"

sort_by = (list, key) ->
    for i, r in ipairs list
        r.idx = i
    sort list, (a, b) ->
        va, vb = a[key], b[key]
        return true if va < vb
        return false if va > vb
        a.idx < b.idx

die = (msg) ->
    io.stderr\write "flatcompare: #{msg}\n"
    os.exit 2

parse_args = ->
    args = {port: nil, reference: nil, dates: nil, out: "/tmp/flatcompare_results.json",
            worst: 25, metric: "diverg", noise_min: 8, gap: 8}
    i = 1
    while i <= #arg
        opt = arg[i]
        name, inline = opt\match "^%-%-([%a%-]+)=(.*)$"
        name or= opt\match "^%-%-([%a%-]+)$"
        unless name
            die "option inconnue : #{opt}"
        value = nil
        if inline ~= nil
            value = inline
        elseif name ~= "help"
            i += 1
            value = arg[i]
        switch name
            when "port"
                args.port = value or die "valeur attendue après --port"
            when "reference"
                args.reference = value or die "valeur attendue après --reference"
            when "dates"
                args.dates = value
            when "out"
                args.out = value or die "valeur attendue après --out"
            when "worst"
                args.worst = tonumber(value) or die "valeur entière attendue après --worst"
            when "metric"
                args.metric = value or die "valeur attendue après --metric"
                unless args.metric == "ratio" or args.metric == "diverg"
                    die "metric inconnu : #{args.metric} (ratio ou diverg)"
            when "noise-min"
                args.noise_min = tonumber(value) or die "valeur entière attendue après --noise-min"
            when "gap"
                args.gap = tonumber(value) or die "valeur entière attendue après --gap"
            when "help"
                io.write "Usage : dev-tools/flatcompare --port DIR --reference DIR [options]\n"
                os.exit 0
            else
                die "option inconnue : #{opt}"
        i += 1
    args

main = ->
    args = parse_args!
    die "--port et --reference sont obligatoires" unless args.port and args.reference

    dates = {}
    if args.dates
        for line in io.lines args.dates
            d = trim line
            dates[#dates + 1] = d if d ~= ""
    else
        pipe = assert io.popen("ls -1 -- '" .. (args.reference\gsub("'", "'\\''")) .. "'")
        for line in pipe\lines!
            d = trim line
            dates[#dates + 1] = d
        pipe\close!
        sort dates

    results = {}
    for d in *dates
        for h in *HORAS
            eg_path = "#{args.reference}/#{d}/#{h}.html"
            port_path = "#{args.port}/#{d}/#{h}.html"
            eg_flat = flat_text eg_path, extract_epubgen2_latin_sections
            port_flat = flat_text port_path, extract_port_sections
            continue if eg_flat == nil or port_flat == nil
            continue if #eg_flat == 0 and #port_flat == 0
            ratio = matcher(eg_flat, port_flat, true)\ratio!
            diverg, ddet = divergence_score eg_flat, port_flat, args.noise_min, args.gap
            results[#results + 1] = {
                date: d,
                hora: h,
                ratio: ratio,
                diverg: diverg,
                eg_len: #eg_flat,
                port_len: #port_flat,
                max_run_tokens: ddet.max_run_tokens,
                missing_tokens: ddet.missing_tokens,
                inversion_runs: ddet.inversion_runs,
            }

    if #results == 0
        print "No comparable (date, hour) pairs found -- check --port/--reference paths."
        return

    sort_by results, args.metric
    vals = [r[args.metric] for r in *results]
    total = 0
    for v in *vals
        total += v
    sorted_vals = {}
    for i, v in ipairs vals
        sorted_vals[i] = v
    sort sorted_vals
    median = sorted_vals[floor(#sorted_vals / 2) + 1]

    print "N=#{#vals}  metric='#{args.metric}'  noise_min=#{args.noise_min} gap=#{args.gap}"
    print "mean=#{string.format '%.3f', total / #vals}"
    print "median=#{string.format '%.3f', median}"
    print "min=#{string.format '%.3f', sorted_vals[1]} max=#{string.format '%.3f', sorted_vals[#sorted_vals]}"
    print ""
    print "Worst #{args.worst} by #{args.metric}:"
    for i = 1, min(args.worst, #results)
        r = results[i]
        extra = ""
        if args.metric == "diverg"
            extra = "  max_run=#{r.max_run_tokens} missing=#{r.missing_tokens} inv=#{r.inversion_runs}"
        print "#{string.format '%.3f', r.diverg}  #{string.format '%.3f', r.ratio}  #{r.date} #{r.hora}  eg_len=#{r.eg_len} port_len=#{r.port_len}#{extra}"
    if args.metric == "diverg"
        by_ratio = {}
        for i, r in ipairs results
            by_ratio[i] = r
        sort_by by_ratio, "ratio"
        worst_ratio = by_ratio[1]
        print "\n(ratio worst: #{string.format '%.3f', worst_ratio.ratio} #{worst_ratio.date} #{worst_ratio.hora})"

    f = assert io.open(args.out, "w")
    f\write py_json results
    f\close!
    print "\nFull results written to #{args.out}"

main!
