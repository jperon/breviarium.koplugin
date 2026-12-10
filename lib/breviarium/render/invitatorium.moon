-- Invitatoire entièrement noté à Matines : module PUR, sans KOReader, sans
-- SQLite, sans gabc.koplugin.
--
-- Le découpage du ton (cinq strophes + Gloria) et la reprise partielle
-- viennent de l'API de gabc.koplugin (list_invitatorium_tones,
-- lookup_invitatorium, lookup_invitatorium_reprise). Ce module garde les
-- décisions d'Office : lecture de l'indication de l'antienne, indication
-- résolue par la base (prioritaire) puis choix du ton d'après
-- mode/préférences de version, place des reprises et normalisation de la
-- lettrine des segments rendus sans lettrine.
--
-- L'antienne reste la pièce de cantus.moon (première occurrence gravée, échos
-- gérés ici). Le psaume 94 n'est PAS traité par psalmodia.moon : ses versets
-- n'ont pas de marqueur `/:...:/`, et un ton d'invitatoire est une mélodie
-- propre par mode, pas une formule psalmodique ordinaire.
--
-- Sans ton apparié, `makeInvitatoriumChant` ne rend aucune unité : toutes les
-- lignes restent exactement telles que le port les rend.

cantus = require "breviarium.render.cantus"

invitatorium = {}

-- ---------------------------------------------------------------------------
-- Découpage du texte DO de l'invitatoire.
-- ---------------------------------------------------------------------------

-- Retire les marques rubricales DO (/:(genuflectitur):/) et les préfixes
-- ℣./℟. pour obtenir le texte chanté d'une ligne.
stripMarks = (line) ->
    s = tostring line or ""
    s = s\gsub "/:%s*[^:]-%s*:%/", ""
    s = s\gsub "^[VvRr]%.%s*", ""
    (s\gsub "%s+", " ")

invitatorium.stripMarks = stripMarks

-- Vraie comparaison d'un écho avec l'antienne : le port remet parfois l'antienne
-- sans son `*` (`normalize_text` de gabc l'ignore), on compare donc après
-- retrait de ce signe et des espaces multiples.
sameAntiphon = (a, b) ->
    clean = (s) -> ((tostring(s or "")\gsub "%*", "")\gsub "%s+", " ")
    clean(a) == clean(b)

-- Unités : une ligne DO = une unité, sauf le Gloria qui couvre ℣. + ℟.
invitatorium.units = (text) ->
    blocks = [b for b in (text .. "\n\n")\gmatch "(.-)\n\n"]
    out = {}
    hora = nil
    antiphon = nil
    in_inv = false
    verse_lines = {}
    verse_index = 0
    bi = 0
    for block in *blocks
        lines = [line for line in block\gmatch "[^\n]+"]
        bi += 1
        i = 1
        while i <= #lines
            line = lines[i]
            hname = line\match "^%-%-%- (.+) %-%-%-$"
            if hname
                if in_inv
                    in_inv = false
                    break
                hora = hname
                i += 1
                continue
            sname = line\match "^%[(.+)%]$"
            if sname
                if in_inv
                    in_inv = false
                    break
                in_inv = (sname\match "^Invitatorium") != nil
                i += 1
                continue
            if not in_inv
                i += 1
                continue
            if line == "!Hymnus"
                in_inv = false
                break

            ant = line\match "^Ant%. (.+)$"
            if ant
                if not antiphon
                    antiphon = ant
                else
                    kind = sameAntiphon(ant, antiphon) and "echo_full" or "echo_partial"
                    out[#out + 1] = {
                        :hora
                        genre: "invitatorium"
                        :kind
                        text: line
                        :antiphon
                        :section
                        block: bi
                        first: i
                        last: i
                    }
                i += 1
                continue

            if (line\match "^V%. Glória Patri") or (line\match "^Glória Patri")
                last = i
                if lines[i + 1] and ((lines[i + 1]\match "^R%. Sicut erat") or (lines[i + 1]\match "^Sicut erat"))
                    last = i + 1
                verse_lines[#verse_lines + 1] = stripMarks line
                verse_lines[#verse_lines + 1] = stripMarks lines[i + 1] if last > i
                out[#out + 1] = {
                    :hora
                    genre: "invitatorium"
                    kind: "gloria"
                    text: line
                    :antiphon
                    block: bi
                    first: i
                    last: last
                    verse_index: 0
                }
                i = last + 1
                continue

            if line\match "%S"
                verse_index += 1
                verse_lines[#verse_lines + 1] = stripMarks line
                out[#out + 1] = {
                    :hora
                    genre: "invitatorium"
                    kind: "versus"
                    text: line
                    :antiphon
                    block: bi
                    first: i
                    last: i
                    :verse_index
                }
            i += 1
    psalm_text = table.concat verse_lines, " "
    for u in *out
        u.psalm_text = psalm_text
    out

-- Remplacement générique (préfixe de jeton distinct de cantus/psalmodia).
invitatorium.replace = (text, chant) ->
    cantus.replaceUnits text, invitatorium.units(text), chant, "\1invitatorium:"

-- ---------------------------------------------------------------------------
-- Indication de l'antienne -> ton (la décision reste ici, pas dans gabc).
-- ---------------------------------------------------------------------------

ROMAN = { I: 1, II: 2, III: 3, IV: 4, V: 5, VI: 6, VII: 7, VIII: 8 }

-- En-tête + corps d'un GABC (le `%%` sépare les deux).
splitHeader = (gabc) ->
    source = tostring gabc or ""
    head, body = source\match "^(.-)%%%%(.*)$"
    unless body
        return "", source
    head, body

-- Texte d'un GABC sans les groupes de notes `(…)`, les balises `<…>` ni les
-- annotations `[…]` : les renvois de page s'y lisent en clair, car les notes
-- les coupent dans le GABC (« Ps. V{e}(h)ní(g)t{e}, <i>p. 149.</i>(h) »).
plainText = (source) ->
    s = (tostring(source or "")\gsub "%([^%)]*%)", " ")
    s = (s\gsub "%<[^%>]*%>", " ")
    (s\gsub "%[[^%]]*%]", " ")

-- Renvoi au TON écrit dans l'antienne elle-même :
--   « Ps. Veníte, p. 149 » (8226, Liber Hymnarius 1983 p. 4 : le psaume 94 se
--   psalmodie p. 149, page du Tonus VI 9664) ;
--   « Mode 5.g. p. XXXVIII » (14106 : ton 5g, page XXXVIII du Nocturnale).
-- Ces renvois désignent le ton, pas l'antienne : ils passent avant la page
-- du livre de l'antienne.
toneReference = (source) ->
    text = plainText source
    difference, page = text\match "[Mm]ode%s+%d+%.([a-z])%.?%s*p%.%s*([%dIVXLCDM]+)"
    unless page
        page = text\match "[Pp][Ss]%.%s*V.-p%.%s*([%dIVXLCDM]+)"
    { :difference, :page }

-- Indications lisibles dans le GABC de l'antienne :
--   `commentary:Tonus solemnis IV.d p. XXXVI` (14108),
--   `commentary:... H450 ...` (16902),
--   `book:... p. 368` (13367),
--   `Ps. Veníte, p. 149` (8226) ou `Mode 5.g. p. XXXVIII` (14106),
--   `annotation:4e`, ou la dernière note du corps (psalmodia.lastNote).
toneHint = (gabc, hit_mode) ->
    return nil unless gabc
    head, body = splitHeader gabc
    mode = (head\match "mode:%s*(%d)") or (tostring(hit_mode or "")\match "^(%d)")
    code = (head\match "H%s*(%d+)") or (body\match "H%s*(%d+)")
    pattern = "Tonus%s+([%a]+)%s*([IVX]+)%.?([a-z]?)%s+p%.%s*([%dXVI]+)"
    variant, roman, difference, page = head\match pattern
    unless variant
        variant, roman, difference, page = body\match pattern
    if variant
        mode = tostring ROMAN[roman] or mode
    reference = toneReference gabc
    difference or= reference.difference
    page = page or reference.page
    -- Sans renvoi au ton, le livre de l'antienne donne encore sa page :
    -- 13367 (LU p. 368) appelle le ton 13370 de la même page.
    page_from_book = false
    unless page
        page = head\match "book:[^\n]-p%.%s*([%dIVX]+)"
        page_from_book = page != nil
    unless mode
        return nil
    { :mode, :code, :variant, :difference, :page, :page_from_book }

invitatorium.toneHint = toneHint

-- Partie de l'antienne après le premier `*`, telle que lookup_invitatorium_reprise
-- la cherche dans la base gabc.
partialText = (text) ->
    s = tostring(text or "")
    s = (s\gsub "^%s*[Aa]nt%.%s*", "")
    rest = s\match "^.-%*%s*(.*)$"
    return "" unless rest
    rest = (rest\gsub "^[%s%p]+", "")
    (rest\gsub "[%s%p]+$", "")

invitatorium.partialText = partialText

-- L'antienne d'invitatoire peut porter, après sa première barre double, un
-- second système (« Veníte. » de 14108) qui n'est pas le texte DO : l'écho
-- plein s'arrête à cette barre. Le ton, lui, vient déjà découpé de l'API.
firstPhrase = (gabc) ->
    source = tostring gabc or ""
    head, body = splitHeader source
    return source unless body
    start = body\find "(::", 1, true
    return source unless start
    stop = body\find ")", start, true
    body = body\sub 1, stop or start
    head .. "\n%%\n" .. body

invitatorium.firstPhrase = firstPhrase

-- Premier mot chanté d'une ligne DO : sert à reporter sur le GABC l'accent
-- du texte (VENITE -> Veníte, PRo-pe -> Prope).
firstWord = (text) ->
    s = tostring(text or "")
    s = (s\gsub "^%s*[Aa]nt%.%s*", "")
    s = (s\gsub "^%s*[VvRr]%.%s*", "")
    word = s\match "^%s*([^%s%*]+)"
    return "" unless word
    word = (word\gsub "^[%s%p]+", "")
    (word\gsub "[%s%p]+$", "")

invitatorium.firstWord = firstWord

prefRank = (version, prefs) ->
    return math.huge unless prefs
    for i, pref in ipairs prefs
        return i if version == pref
    math.huge

-- Filtre ordonné : le mode est imposé par l'antienne ; le code H4xx, la
-- différence (`4d`), la variante (`solemnis`) et la page affinent ; à défaut
-- d'indication plus précise, la version de l'antienne puis les préférences
-- de l'utilisateur départagent. Aucun hasard : plusieurs tons de rang égal
-- sans indication décisive restent ambigus (chooseTone renvoie nil).
--
-- La page n'écarte un ton que si elle désigne réellement un ton du mode :
-- « Ps. Veníte, p. 149 » ou « Tonus … p. XXXVI » sont des renvois au ton et
-- restent impératifs ; la page du livre de l'antienne (16130, Liber Hymnarius
-- p. 476, aucun ton à cette page) n'est qu'un indice faible et ne doit pas
-- supprimer tous les candidats. Le second retour dit si la page a servi.
toneCandidates = (tones, hint, ant_version, prefs) ->
    return {}, false unless tones and hint and hint.mode
    mode = tostring hint.mode
    out = {}
    for tone in *tones
        continue unless tostring(tone.mode) == mode
        label = (tostring(tone.label or ""))\lower!
        note = (tostring(tone.note or ""))\lower!
        if hint.code
            needle = (tostring hint.code)\lower!
            continue unless label\find(needle, 1, true) or note\find(needle, 1, true)
        if hint.difference
            continue unless label\find "#{mode}#{tostring hint.difference}", 1, true
        if hint.variant
            needle = (tostring hint.variant)\lower!
            continue unless label\find(needle, 1, true)
        out[#out + 1] = tone
    page_applied = false
    if hint.page
        wanted = tostring hint.page
        paged = [tone for tone in *out when tostring(tone.source_page or "") == wanted]
        if #paged > 0
            out = paged
            page_applied = true
        elseif not hint.page_from_book
            -- Renvoi au ton écrit dans l'antienne mais absent de la base :
            -- ne rien forcer, l'absence de ton laisse le texte intact.
            out = {}
            page_applied = true
    if #out > 1 and ant_version
        same = [t for t in *out when t.version == ant_version]
        out = same if #same > 0
    if #out > 1 and prefs and #prefs > 0
        best = math.huge
        for tone in *out
            best = math.min best, prefRank(tone.version, prefs)
        ranked = [t for t in *out when prefRank(t.version, prefs) == best]
        out = ranked if #ranked > 0
    out, page_applied

invitatorium.toneCandidates = toneCandidates

-- Indication H###/W### résolue par la base : elle désigne un ton précis, et
-- s'applique AVANT tout choix par mode. Ce module pur ne connaît ni le champ
-- `commentary:` de gabc_tones ni la table des indications : il reçoit le
-- résultat de la résolution ({ :chant_id, :source_book, :source_page, :note })
-- et n'en tire que la décision. Le chant_id suffit à `lookup_invitatorium`.
-- Sans indication résolue, la règle par mode reste inchangée.
invitatorium.indicatedTone = (indication) ->
    return nil unless indication
    id = tonumber indication.chant_id
    return nil unless id
    {
        chant_id: id
        source_book: indication.source_book
        source_page: indication.source_page
        note: indication.note
    }

-- `matches` (facultatif) écarte un ton dont l'incipit ne reprend pas l'amorce
-- notée de l'antienne : il s'applique aussi bien au ton désigné par
-- l'indication qu'aux tons filtrés par mode. Sans amorce, `matches` est nil et
-- la règle est exactement celle d'avant.
chooseTone = (tones, hint, ant_version, prefs, indication, matches) ->
    indicated = invitatorium.indicatedTone indication
    if indicated
        return indicated unless matches
        return indicated if matches indicated
        return nil
    candidates, page_applied = toneCandidates tones, hint, ant_version, prefs
    if matches
        candidates = [tone for tone in *candidates when matches tone]
    return nil if #candidates == 0
    if #candidates > 1
        decisive = hint.variant or hint.difference or hint.code or (hint.page and page_applied)
        unless decisive
            return nil if prefRank(candidates[1].version, prefs) == prefRank(candidates[2].version, prefs)
    candidates[1]

invitatorium.chooseTone = chooseTone


-- ---------------------------------------------------------------------------
-- Une seule lettrine par invitatoire. Les segments sans lettrine prennent
-- `initial-style: 0;` dans leur en-tête, jamais dans le corps. La convention
-- GABC met en capitale la première syllabe (VE-NI-TE, PRo-pe) pour la
-- lettrine : sans lettrine, on normalise ces capitales et on reporte les
-- accents du texte DO quand le premier mot est le même une fois replié.
-- ---------------------------------------------------------------------------

ACCENTS = {
    "á": "a", "à": "a", "ä": "a", "â": "a", "ã": "a", "å": "a",
    "é": "e", "è": "e", "ë": "e", "ê": "e",
    "í": "i", "ì": "i", "ï": "i", "î": "i",
    "ó": "o", "ò": "o", "ö": "o", "ô": "o",
    "ú": "u", "ù": "u", "ü": "u", "û": "u",
    "ý": "y", "ÿ": "y", "æ": "ae", "œ": "oe"
}

utf8Chars = (s) ->
    src = tostring s or ""
    out = {}
    i = 1
    while i <= #src
        b = src\byte i
        n = 1
        n = 2 if b >= 0xc0 and b < 0xe0
        n = 3 if b >= 0xe0 and b < 0xf0
        n = 4 if b >= 0xf0
        out[#out + 1] = src\sub i, i + n - 1
        i += n
    out

fold = (s) ->
    out = {}
    for ch in *utf8Chars (tostring s or "")\lower!
        out[#out + 1] = ACCENTS[ch] or ch
    text = table.concat out
    text = (text\gsub "v", "u")
    (text\gsub "j", "i")

-- Lettres du premier mot du corps, avec leur position octet. Les groupes de
-- notes `(…)`, les balises `<…>` et les annotations `[…]` ne sont pas des
-- paroles : on les saute ; une espace termine le mot.
initialLetters = (body) ->
    out = {}
    i = 1
    while i <= #body
        c = body\sub i, i
        if c == "<"
            j = body\find ">", i, true
            i = (j or i) + 1
            continue
        if c == "("
            j = body\find ")", i, true
            i = (j or i) + 1
            continue
        if c == "["
            j = body\find "]", i, true
            i = (j or i) + 1
            continue
        b = c\byte 1
        if b < 0x80 and c\match "^%a$"
            out[#out + 1] = { pos: i, text: c }
            i += 1
            continue
        if b >= 0xc0
            n = 2
            n = 3 if b >= 0xe0
            n = 4 if b >= 0xf0
            out[#out + 1] = { pos: i, text: (body\sub i, i + n - 1) }
            i += n
            continue
        break if #out > 0 and c\match "%s"
        i += 1
    out

-- Après une barre double, le GABC porte souvent un custos `( )` et une
-- directive de coupure `(Z-)` : rendus en tête d'un segment, ils gravent une
-- portée vide avant la strophe. On ne retire que ces groupes vides / de
-- coupure, jamais une clef ni une note.
stripLeadingCustos = (body) ->
    clef, rest = body\match "^%s*(%(%a+%d[^%)]*%))(.*)$"
    return body unless clef
    stripped = false
    while true
        group = rest\match "^%s*%(([^%)]*)%)"
        break unless group
        content = group\gsub "%s", ""
        break unless content == "" or content\match "^[zZ][%+%-0]?$"
        rest = (rest\gsub("^%s*%([^%)]*%)%s*", "", 1))
        stripped = true
    return body unless stripped
    rest = (rest\gsub "^%s*%%[^\n]*", "")
    rest = (rest\gsub "^%s+", "")
    clef .. "\n" .. rest

normalizeInitial = (body, reference) ->
    body = stripLeadingCustos body
    letters = initialLetters body
    return body if #letters == 0
    ref = firstWord reference
    refchars = utf8Chars ref
    plain = table.concat [letter.text for letter in *letters]
    if #refchars == #letters and fold(plain) == fold(ref)
        -- Mêmes lettres : on emprunte la ponctuation diacritique du texte DO.
        for i = #letters, 1, -1
            letter = letters[i]
            body = body\sub(1, letter.pos - 1) .. refchars[i] .. body\sub(letter.pos + #letter.text)
    else
        -- Repli : simple minuscule des capitales de lettrine, la première
        -- reste majuscule.
        for i = #letters, 2, -1
            letter = letters[i]
            if letter.text\match "^%u$"
                body = body\sub(1, letter.pos - 1) .. letter.text\lower! .. body\sub(letter.pos + 1)
    body

invitatorium.normalizeInitial = normalizeInitial

-- Mention de source au-dessus du Venite : le ton 14095 (Sandhofe,
-- Nocturnale Romanum p. XXXVI) porte `[alt:Tonus solemnis.]` sur la
-- première note du corps. En mode Office, cette annotation ne doit pas
-- paraître au-dessus des segments d'invitatoire, tous rendus sans lettrine
-- (l'unique lettrine de la pièce est celle de l'antienne, gravée par
-- cantus.moon). Seules les annotations `alt:` sont retirées : les autres
-- balises entre crochets (`[uh:l]`, `[ll:1]`…) sont des notations GABC et
-- doivent rester intactes.
stripSourceMentions = (body) ->
    s = tostring body or ""
    s = s\gsub "%[%s*[Aa][Ll][Tt]%s*:.-%]", ""
    (s\gsub "%<[Aa][Ll][Tt]%>.-</[Aa][Ll][Tt]%>", "")

invitatorium.stripSourceMentions = stripSourceMentions

-- La passe sans lettrine retire aussi la mention de source : c'est le seul
-- chemin par lequel les segments d'invitatoire (versets, Gloria, reprises)
-- sont gravés, y compris le premier verset du ton.
withoutInitial = (gabc, reference) ->
    source = tostring gabc or ""
    unless source\match "%%%%"
        return "initial-style: 0;\n" .. normalizeInitial(stripSourceMentions(source), reference)
    head, body = splitHeader source
    body = stripSourceMentions body
    body = (body\gsub "^[\r\n]+", "")
    head_lines = [line for line in head\gmatch "[^\n]+"]
    kept = {}
    replaced = false
    for line in *head_lines
        if line\match "^%s*initial%-style%s*:"
            unless replaced
                kept[#kept + 1] = "initial-style: 0;"
                replaced = true
            continue
        kept[#kept + 1] = line
    table.insert kept, "initial-style: 0;" unless replaced
    new_head = table.concat kept, "\n"
    new_head .. "\n%%\n" .. normalizeInitial body, reference

invitatorium.withoutInitial = withoutInitial

-- ---------------------------------------------------------------------------
-- Amorce « Veníte » de l'antienne et incipit des tons : hauteurs réelles.
--
-- Dans les sources, l'antienne d'invitatoire se termine par l'amorce
-- « Veníte » notée du ton à chanter, après `(::)`. Chaque GABC a sa propre
-- clef : on compare donc les hauteurs réelles (position sur la portée ramenée
-- au do de la clef), jamais les lettres brutes.
-- ---------------------------------------------------------------------------

-- Hauteur diatonique d'une lettre de note GABC : position sur la portée
-- (c = 0, h = 5…) moins celle du do de la clef (do en 2N-1 pour cN ; pour fN,
-- fa est en 2N-1, donc do trois degrés plus bas).
noteHeight = (letter, clef) ->
    position = letter\byte! - string.byte "c"
    do_position = 2 * clef.line - 1
    do_position -= 3 if clef.type == "f"
    position - do_position

-- Notes d'un groupe GABC `(…)` : annotations `[…]` et balises `<…>` retirées,
-- puis lettres a–m (ou A–M) dans l'ordre. Les autres caractères sont des
-- modifications de forme (épisème, ictus, mora…), sans hauteur propre.
groupNotes = (content, clef) ->
    source = (tostring content or "")\gsub "%[[^%]]*%]", ""
    source = (source\gsub "%<[^>]*%>", "")
    return {} unless clef
    out = {}
    for i = 1, #source
        letter = (source\sub i, i)\lower!
        if letter >= "a" and letter <= "m"
            out[#out + 1] = noteHeight letter, clef
    out

-- Lettres latines repliées d'un texte de syllabe : balises `<…>`, annotations
-- `[…]`, commandes `\…`, espaces, chiffres et ponctuation retirés ; chaque
-- accent rejoint sa lettre de base (í -> i, æ -> ae). Les capitales accentuées
-- de la lettrine GABC (NÍ, VÉ) sont repliées comme les minuscules.
ACCENTS_MAJ = {
    "Á": "a", "À": "a", "Ä": "a", "Â": "a", "Ã": "a", "Å": "a",
    "É": "e", "È": "e", "Ë": "e", "Ê": "e",
    "Í": "i", "Ì": "i", "Ï": "i", "Î": "i",
    "Ó": "o", "Ò": "o", "Ö": "o", "Ô": "o",
    "Ú": "u", "Ù": "u", "Ü": "u", "Û": "u",
    "Ý": "y", "Ÿ": "y", "Æ": "ae", "Œ": "oe"
}

lyricLetters = (s) ->
    source = (tostring s or "")\gsub "%<[^>]*%>", ""
    source = (source\gsub "%[[^%]]*%]", "")
    source = (source\gsub "\\%a+", "")
    out = {}
    for ch in *utf8Chars source
        folded = ACCENTS[ch] or ACCENTS_MAJ[ch] or ch
        for letter in folded\gmatch "%a"
            out[#out + 1] = letter\lower!
    table.concat out

-- Syllabes d'un GABC dans l'ordre : { text, notes, after_bar }. `after_bar`
-- est vrai dès qu'une barre double `(::)` a été rencontrée. Les groupes de
-- clef mettent à jour la clef courante ; les commentaires `%…` sont ignorés.
gabcSyllables = (gabc) ->
    _, body = splitHeader gabc
    out = {}
    clef = nil
    lyric = {}
    after_bar = false
    i = 1
    while i <= #body
        ch = body\sub i, i
        if ch == "("
            stop = body\find ")", i, true
            break unless stop
            content = body\sub i + 1, stop - 1
            i = stop + 1
            after_bar = true if content\find "::", 1, true
            bare = (content\gsub "[%s:;,%|]", "")
            clef_type, clef_line = bare\match "^([cCfF])[bB]?([1-4])$"
            if clef_type
                clef = { type: clef_type\lower!, line: tonumber clef_line }
                continue
            notes = groupNotes content, clef
            text = lyricLetters table.concat lyric
            lyric = {}
            continue unless text != "" and #notes > 0
            out[#out + 1] = { :text, :notes, :after_bar }
        elseif ch == "%"
            stop = body\find "\n", i, true
            i = (stop or #body) + 1
        else
            lyric[#lyric + 1] = ch
            i += 1
    out

-- Suite de syllabes qui épelle « venite » et les hauteurs de ses notes.
-- Avec `after_bar`, seules les syllabes suivant la première barre double sont
-- examinées ; avec `last`, la dernière suite trouvée l'emporte (l'amorce est en
-- fin d'antienne), sinon la première (le ton commence par Veníte).
incipitRun = (gabc, after_bar, last) ->
    syllables = gabcSyllables gabc
    expected = "venite"
    found = nil
    i = 1
    while i <= #syllables
        inspect = (not after_bar) or syllables[i].after_bar
        if inspect
            letters = ""
            notes = {}
            j = i
            while j <= #syllables
                letters ..= syllables[j].text
                for note in *syllables[j].notes
                    notes[#notes + 1] = note
                break if #letters >= #expected
                j += 1
            if letters == expected
                found = notes
                break unless last
        i += 1
    found

-- Amorce « Veníte » notée en fin d'antienne, après `(::)` : liste de hauteurs
-- réelles, ou nil si l'antienne n'en porte pas.
invitatorium.incipitOf = (gabc) -> incipitRun gabc, true, true

-- Notes initiales des syllabes « Ve-ní-te » d'un ton : liste de hauteurs
-- réelles, ou nil si le ton ne les chante pas en tête.
invitatorium.toneIncipit = (gabc) -> incipitRun gabc, false, false

-- Un ton ne coïncide avec l'amorce que si les hauteurs de l'amorce sont, dans
-- le même ordre, les notes initiales de ses syllabes Ve-ní-te (chaque GABC
-- étant lu avec sa propre clef). Sans amorce, il n'y a rien à vérifier.
invitatorium.incipitMatches = (incipit, tone_gabc) ->
    return true unless incipit
    notes = invitatorium.toneIncipit tone_gabc
    return false unless notes
    return false unless #notes >= #incipit
    for i = 1, #incipit
        return false unless notes[i] == incipit[i]
    true

-- Amorce lisible pour le journal : hauteurs séparées par des espaces.
invitatorium.incipitText = (incipit) ->
    return "—" unless incipit
    table.concat [tostring note for note in *incipit], " "

invitatorium
