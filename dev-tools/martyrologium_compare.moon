-- -*- moonscript -*-
-- Outil de vérification jetable (non embarqué) : compare le texte du
-- Martyrologe produit par le port (dev-tools/probe_martyrologium.lua) aux pages
-- Prima réelles d'un corpus epubgen2, date par date.
--
--     dev-tools/probe_martyrologium.lua <latin-dir> <dates.txt> > port.txt
--     dev-tools/martyrologium_compare port.txt <refdir> <dates.txt>
--
-- Port MoonScript de dev-tools/martyrologium_compare.py ; mêmes arguments,
-- même sortie. Aucune dépendance hors Lua/LuaJIT et du moonscript du plugin.
--
-- Pour dumper les données lues par le port depuis son SQLite au lieu d'un
-- checkout git (lecture seule) :
--
--     sqlite3 -readonly brevdata/data/current.sqlite3 \
--       "SELECT path, content FROM files WHERE path LIKE 'web/www/horas/Latin/%'" \
--       | ... (écrire chaque contenu dans <latin-dir>/<chemin relatif>)

import concat, sort from table

NBSP = "\194\160"
EN_SPACE = "\226\128\130"
EM_SPACE = "\226\128\131"
FIG_SPACE = "\226\128\135"
NARROW_NBSP = "\226\128\175"
THIN_SPACE = "\226\128\137"
VERSICLE = "\226\132\163"  -- ℣
RESPONSE = "\226\132\159"  -- ℟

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
        return string.char 192 + math.floor(cp / 64), 128 + cp % 64
    if cp < 65536
        return string.char 224 + math.floor(cp / 4096),
            128 + math.floor(cp / 64) % 64, 128 + cp % 64
    string.char 240 + math.floor(cp / 262144),
        128 + math.floor(cp / 4096) % 64,
        128 + math.floor(cp / 64) % 64, 128 + cp % 64

html_unescape = (s) ->
    s = s\gsub "&%#x(%x+);?", (h) -> utf8_char tonumber(h, 16)
    s = s\gsub "&%#(%d+);?", (n) -> utf8_char tonumber(n)
    s\gsub "&([%a]+);?", (name) -> ENTITES[name] or "&#{name}"

-- Remplace les espaces Unicode (ceux que rencontre html.entities) par ' ',
-- puis réduit toute suite d'espaces à un seul. Python re.sub(r'\s+', ' ', …).
normalize_spaces = (s) ->
    for sp in *{NBSP, EN_SPACE, EM_SPACE, FIG_SPACE, NARROW_NBSP, THIN_SPACE}
        s = s\gsub(sp, " ")
    s\gsub("[%s]+", " ")

trim = (s) -> s\match "^%s*(.-)%s*$" or ""

strip_html = (h) ->
    h = h\gsub "<br%s*/?>", "\n"
    h = h\gsub "<[^>]+>", ""
    html_unescape h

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

-- Dernier saut de ligne strictement avant pos (1-indexé), ou 0.
last_newline_before = (s, pos) ->
    last = 0
    for k = 1, pos - 1
        last = k if s\sub(k, k) == "\n"
    last

ref_martyrologium = (path) ->
    f = assert io.open(path, "r")
    s = f\read "*a"
    f\close!
    return nil if s\find "Martyrologium{omittitur}", 1, true

    cells = {}
    for num, body in s\gmatch "<TD[^>]-ID='Prima(%d+)'[^>]*>(.-)</TD>"
        cells[#cells + 1] = {tonumber(num), strip_html(body)}
    sort cells, (a, b) -> a[1] < b[1]

    text = concat [trim(c[2]) for c in *cells], "\n"
    start = text\find("Martyrologium", 1, true)
    return nil unless start

    final = #text + 1  -- fin exclusive, 1-indexée
    for marker in *{"De Officio Capituli", "Conclusio specialis", "In memória ætérna erunt"}
        i = text\find(marker, start + 1, true)
        if i
            cut = last_newline_before(text, i) + 1
            final = math.min final, cut

    block = text\sub start, final - 1
    nl = block\find "\n", 1, true
    return "" unless nl
    block\sub nl + 1

port_normalize = (t) ->
    t = t\gsub("\\n", "\n")
    out = {}
    for line in *split_lines t
        line = line\gsub("J", "I")\gsub("j", "i")
        line = line\gsub("^[vr]%. ", "", 1)
        line = line\gsub("/:(.-):/", "%1")
        out[#out + 1] = line
    concat out, "\n"

tokens = (t) ->
    t = t\gsub(VERSICLE, "V")\gsub(RESPONSE, "R")
    t = normalize_spaces t
    out = {}
    for tok in t\gmatch "%S+"
        out[#out + 1] = tok
    out

read_probe = (path) ->
    res, cur, buf = {}, nil, {}
    for line in io.lines path
        if line\sub(1, 3) == "###" and line ~= "###END"
            cur = line\sub 4
            buf = {}
        elseif line == "###END"
            res[cur] = concat buf, "\n"
        elseif cur ~= nil
            buf[#buf + 1] = line
    res

array_equal = (a, b) ->
    return false if #a ~= #b
    for i = 1, #a
        return false if a[i] ~= b[i]
    true

main = ->
    probe_path, refdir, datesfile = arg[1], arg[2], arg[3]
    unless probe_path and refdir and datesfile
        io.stderr\write "usage: martyrologium_compare port.txt <refdir> <dates.txt>\n"
        os.exit 2

    dates = {}
    for line in io.lines datesfile
        d = trim line
        dates[#dates + 1] = d if d ~= ""
    port = read_probe probe_path

    same, bad, omitted = 0, 0, 0
    for d in *dates
        refpath = "#{refdir}/#{d}/Prima.html"
        f = io.open refpath, "r"
        unless f
            print "#{d}: NO REFERENCE"
            bad += 1
            continue
        f\close!
        r = ref_martyrologium refpath
        if r == nil
            omitted += 1
            continue
        p = port[d] or ""
        if p\find "ERROR", 1, true
            print "#{d}: PROBE #{p\sub 1, 160}"
            bad += 1
            continue
        rt, pt = tokens(r), tokens(port_normalize p)
        if array_equal rt, pt
            same += 1
            continue
        bad += 1
        n = math.min #rt, #pt
        i = 0
        while i < n and rt[i + 1] == pt[i + 1]
            i += 1
        lo = math.max 0, i - 8
        rpart, ppart = {}, {}
        for k = lo + 1, math.min(i + 12, #rt)
            rpart[#rpart + 1] = rt[k]
        for k = lo + 1, math.min(i + 12, #pt)
            ppart[#ppart + 1] = pt[k]
        print "--- #{d}: #{#rt} ref tokens / #{#pt} port tokens"
        print "  REF : #{concat rpart, ' '}"
        print "  PORT: #{concat ppart, ' '}"
    print "\n#{same} identical, #{bad} different, #{omitted} rule-omitted, of #{#dates}"

main!
