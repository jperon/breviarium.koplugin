-- -*- moonscript -*-
-- Outil de vérification jetable (non embarqué) : extrait des couples
-- (nom de section, texte aplati) d'une page HTML d'epubgen2 ou d'une page
-- produite par le port, pour comparaison. Port MoonScript de
-- dev-tools/structdiff.py ; mêmes arguments, même sortie.
--
--     dev-tools/structdiff <page.html> eg|port
--
-- Chargé comme module (par strictcompare), le chunk reçoit `true` et retourne
-- les deux extracteurs au lieu d'imprimer.

import insert, concat from table
import floor from math

BR_PAT = "<[Bb][Rr]%s*/?>"

-- Espaces Unicode que Python reconnaît dans \s (hors ASCII, traité par %s).
-- Seuls U+00A0 et U+2002 apparaissent réellement dans les corpus, mais la
-- table reste explicite pour tout l'intervalle.
WS_SEQS = {
    "\194\133",                    -- U+0085
    "\194\160",                    -- U+00A0 (nbsp)
    "\225\154\128",                -- U+1680
    "\226\128\128", "\226\128\129", "\226\128\130", "\226\128\131",
    "\226\128\132", "\226\128\133", "\226\128\134", "\226\128\135",
    "\226\128\136", "\226\128\137", "\226\128\138",  -- U+2000..U+200A
    "\226\128\168", "\226\128\169", -- U+2028, U+2029
    "\226\128\175",                -- U+202F
    "\226\129\159",                -- U+205F
    "\227\128\128",                -- U+3000
}

ENTITES = {
    amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'",
    nbsp: "\194\160", ensp: "\226\128\130", emsp: "\226\128\131",
    thinsp: "\226\128\137",
    darr: "\226\134\147", uarr: "\226\134\145",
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
    s = s\gsub "&%#x(%x+);?", (h) -> utf8_char tonumber h, 16
    s = s\gsub "&%#(%d+);?", (n) -> utf8_char tonumber n
    s = s\gsub "&([%a][%a0-9]*);", (name) -> ENTITES[name] or "&#{name};"
    s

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

utf8_len = (s) ->
    n, i = 0, 1
    while i <= #s
        b = s\byte i
        i += if b < 128 then 1 elseif b < 224 then 2 elseif b < 240 then 3 else 4
        n += 1
    n

-- Premiers n caractères (pas octets) d'une chaîne.
utf8_prefix = (s, n) ->
    i, c = 1, 0
    while i <= #s and c < n
        b = s\byte i
        i += if b < 128 then 1 elseif b < 224 then 2 elseif b < 240 then 3 else 4
        c += 1
    s\sub 1, i - 1

ws_seq_at = (s, i) ->
    for seq in *WS_SEQS
        if s\sub(i, i + #seq - 1) == seq
            return #seq
    0

-- Équivalent de str.strip() de Python pour les caractères rencontrés. Chemin
-- rapide ASCII (le cas courant), repli octet par octet seulement si un espace
-- Unicode borde réellement la chaîne.
py_trim_unicode = (s) ->
    i = 1
    while i <= #s
        b = s\byte i
        if b < 128
            break unless string.char(b)\match "%s"
            i += 1
        else
            n = ws_seq_at s, i
            break if n == 0
            i += n
    j, k = i, i
    while k <= #s
        b = s\byte k
        if b < 128
            k += 1
            j = k unless string.char(b)\match "%s"
        else
            n = ws_seq_at s, k
            if n > 0
                k += n
            else
                k += if b < 224 then 2 elseif b < 240 then 3 else 4
                j = k
    s\sub i, j - 1

py_trim = (s) ->
    s = s\match "^%s*(.-)%s*$"
    return py_trim_unicode s if #s == 0
    for seq in *WS_SEQS
        if s\sub(1, #seq) == seq or s\sub(-#seq) == seq
            return py_trim_unicode s
    s

-- Équivalent de re.sub(r'\s+', ' ', s).strip() : les espaces Unicode
-- deviennent des espaces ASCII avant le repli des blancs. Chemin rapide
-- quand aucun espace Unicode n'est présent (cas courant).
py_collapse = (s) ->
    s = s\gsub "%s+", " "
    present = false
    for seq in *WS_SEQS
        if s\find seq, 1, true
            present = true
            break
    unless present
        return s\match "^%s*(.-)%s*$"
    for seq in *WS_SEQS
        s = s\gsub seq, " "
    py_trim (s\gsub "%s+", " ")

split_lines = (s) ->
    out, i = {}, 1
    while true
        j = s\find "\n", i, true
        if j
            insert out, s\sub i, j - 1
            i = j + 1
        else
            insert out, s\sub i
            break
    out

clean_lines = (s) ->
    lines = {}
    for line in *split_lines s
        t = py_trim line
        insert lines, t if t ~= ""
    py_collapse concat lines, " "

strip_tags = (s) -> s\gsub "<[^>]+>", ""

-- ---------------------------------------------------------------------------
-- Extraction (mêmes règles que structdiff.py)
-- ---------------------------------------------------------------------------

BLOCK_TAGS = {p: true, div: true, tr: true, td: true, table: true}

-- Un seul type de balise est un vrai saut de ligne : <br> et les frontières
-- de bloc (<p>, <hN>, <div>, <tr>, <td>, <table>). Toute autre balise est un
-- balisage en ligne et disparaît SANS séparateur, sinon « Ill<em>e</em> »
-- devient deux mots.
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
    return nil unless text
    sections = {}
    for row in text\gmatch "<TR>(.-)</TR>"
        tds = {}
        for td in row\gmatch "<TD[^>]*>(.-)</TD>"
            insert tds, td
        continue if #tds == 0
        latin_td = tds[1]
        heading = latin_td\match "^%s*<b>(.-)</b>"
        heading or= latin_td\match "<br%s*/?>%s*<b>(.-)</b>"
        name = heading and py_trim(strip_tags heading) or "?"
        body = latin_td
        if utf8_len(name) <= 1
            name = "?"  -- lettrine, pas un titre
        else
            body = latin_td\gsub "<b>.-</b>", "", 1
        body = body\gsub BR_PAT, "\n"
        body = html_unescape strip_tags body
        body = body\gsub "[ \t]+", " "
        clean = clean_lines body
        if clean ~= ""
            clean = name .. " " .. clean if name ~= "?"
            insert sections, {name, clean}
        elseif name ~= "?"
            insert sections, {name, name}
    sections

-- `<span ...>` en tête de paragraphe : en-tête de page du port, sans
-- équivalent dans la référence.
starts_page_header = (p) ->
    i = 1
    while i <= #p
        b = p\byte i
        if b < 128
            break unless string.char(b)\match "%s"
            i += 1
        else
            n = ws_seq_at p, i
            break if n == 0
            i += n
    rest = p\sub i
    -- Le titre du jour porte parfois des attributs de vérification
    -- (data-festum-domini, ajouté par gencorpus.lua) : ne pas exiger que la
    -- balise se termine juste après class="rd".
    return true if rest\match '^<span class="rd"[%s>]'
    return true if rest\match '^<span class="s m">'
    false

extract_port_sections = (path) ->
    f = io.open path, "r"
    return nil unless f
    text = f\read "*a"
    f\close!
    return nil unless text

    blocks, pos = {}, 1
    while true
        s, e = text\find "<h3>.-</h3>", pos
        unless s
            insert blocks, text\sub pos
            break
        insert blocks, text\sub pos, s - 1
        insert blocks, text\sub s, e
        pos = e + 1

    sections = {}
    cur_name = "(intro)"
    seen_h3 = false
    for b in *blocks
        name_html, annot_html = b\match "^<h3><span[^>]*>(.-)</span>(.-)</h3>"
        if name_html
            seen_h3 = true
            cur_name = py_trim strip_tags name_html
            annotation = annot_html and py_trim(strip_tags annot_html) or ""
            head = cur_name
            head = head .. " " .. html_unescape(annotation) if annotation ~= ""
            insert sections, {cur_name, head}
            continue
        unless seen_h3
            for p in b\gmatch "<p>(.-)</p>"
                if starts_page_header p
                    insert sections, {"(header)", ""}
                    continue
                clean = clean_lines inline_safe_text p
                insert sections, {cur_name, clean} if clean ~= ""
            continue
        -- Même en-tête de page après une coupure de page. Le titre peut
        -- porter des attributs de vérification (data-festum-domini) : la
        -- balise ouvrante n'est donc pas forcément `<span class="rd">`.
        b = b\gsub('<p><span class="rd"[^>]*>.-</p>', "")
        b = b\gsub('<p><span class="s m">.-</p>', "")
        clean = clean_lines inline_safe_text b
        insert sections, {cur_name, clean} if clean ~= ""
    sections

-- ---------------------------------------------------------------------------
-- Sortie
-- ---------------------------------------------------------------------------

main = ->
    path, kind = arg[1], arg[2]
    unless path and kind
        io.stderr\write "structdiff: usage : structdiff <page.html> eg|port\n"
        os.exit 2
    secs = if kind == "eg"
        extract_epubgen2_latin_sections path
    else
        extract_port_sections path
    if secs == nil
        print "MISSING FILE"
    else
        for {name, body} in *secs
            print "=== #{name} ==="
            print utf8_prefix body, 300
    0

library = ...
if library
    return {
        extract_epubgen2_latin_sections: extract_epubgen2_latin_sections,
        extract_port_sections: extract_port_sections,
        html_unescape: html_unescape,
        py_trim: py_trim,
        py_collapse: py_collapse,
    }

os.exit main!

-- Local variables:
-- indent-tabs-mode: nil
-- End:
