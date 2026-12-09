-- -*- moonscript -*-
-- Contrôle indépendant de conformité aux Rubricae Breviarii Romani (Codex 1960).
--
-- Le juge est le texte du Codex (docs/codex-rubricarum-1960.md), et lui seul :
-- l'outil recalcule le calendrier attendu et le confronte à la sortie HTML du
-- port, sans lire le code du port ni les données de divinum-officium.
--
--     dev-tools/rubricae_check [--fast] [--years 1994,2011] [--base DIR] [--limit N]
--
-- Port MoonScript de dev-tools/rubricae_check.py ; mêmes options, même sortie.
-- Aucune dépendance hors Lua/LuaJIT et du moonscript du plugin.
--
-- Chargé comme module (par dev-tools/test_rubricae_check), le chunk reçoit
-- `true` et retourne ses fonctions au lieu de lancer l'analyse.

import insert, sort from table
import floor from math

BASE_DEFAULT = os.getenv("BREVIARIUM_BASE") or ""
FAST_YEARS = {1994, 2972, 2391, 2032, 2011}

-- NFKD réduit les lettres latines accentuées à une lettre ASCII + un signe
-- combinant ; æ/œ ne se décomposent PAS et deviennent donc des espaces.
FOLD_MAP = {[192]: "a", [193]: "a", [194]: "a", [195]: "a", [196]: "a", [197]: "a", [199]: "c", [200]: "e", [201]: "e", [202]: "e", [203]: "e", [204]: "i", [205]: "i", [206]: "i", [207]: "i", [209]: "n", [210]: "o", [211]: "o", [212]: "o", [213]: "o", [214]: "o", [217]: "u", [218]: "u", [219]: "u", [220]: "u", [221]: "y", [224]: "a", [225]: "a", [226]: "a", [227]: "a", [228]: "a", [229]: "a", [231]: "c", [232]: "e", [233]: "e", [234]: "e", [235]: "e", [236]: "i", [237]: "i", [238]: "i", [239]: "i", [241]: "n", [242]: "o", [243]: "o", [244]: "o", [245]: "o", [246]: "o", [249]: "u", [250]: "u", [251]: "u", [252]: "u", [253]: "y", [255]: "y", [256]: "a", [257]: "a", [258]: "a", [259]: "a", [260]: "a", [261]: "a", [262]: "c", [263]: "c", [264]: "c", [265]: "c", [266]: "c", [267]: "c", [268]: "c", [269]: "c", [270]: "d", [271]: "d", [274]: "e", [275]: "e", [276]: "e", [277]: "e", [278]: "e", [279]: "e", [280]: "e", [281]: "e", [282]: "e", [283]: "e", [284]: "g", [285]: "g", [286]: "g", [287]: "g", [288]: "g", [289]: "g", [290]: "g", [291]: "g", [292]: "h", [293]: "h", [296]: "i", [297]: "i", [298]: "i", [299]: "i", [300]: "i", [301]: "i", [302]: "i", [303]: "i", [304]: "i", [306]: "ij", [307]: "ij", [308]: "j", [309]: "j", [310]: "k", [311]: "k", [313]: "l", [314]: "l", [315]: "l", [316]: "l", [317]: "l", [318]: "l", [323]: "n", [324]: "n", [325]: "n", [326]: "n", [327]: "n", [328]: "n", [332]: "o", [333]: "o", [334]: "o", [335]: "o", [336]: "o", [337]: "o", [340]: "r", [341]: "r", [342]: "r", [343]: "r", [344]: "r", [345]: "r", [346]: "s", [347]: "s", [348]: "s", [349]: "s", [350]: "s", [351]: "s", [352]: "s", [353]: "s", [354]: "t", [355]: "t", [356]: "t", [357]: "t", [360]: "u", [361]: "u", [362]: "u", [363]: "u", [364]: "u", [365]: "u", [366]: "u", [367]: "u", [368]: "u", [369]: "u", [370]: "u", [371]: "u", [372]: "w", [373]: "w", [374]: "y", [375]: "y", [376]: "y", [377]: "z", [378]: "z", [379]: "z", [380]: "z", [381]: "z", [382]: "z", [383]: "s", [416]: "o", [417]: "o", [431]: "u", [432]: "u", [452]: "dz", [453]: "dz", [454]: "dz", [455]: "lj", [456]: "lj", [457]: "lj", [458]: "nj", [459]: "nj", [460]: "nj", [461]: "a", [462]: "a", [463]: "i", [464]: "i", [465]: "o", [466]: "o", [467]: "u", [468]: "u", [469]: "u", [470]: "u", [471]: "u", [472]: "u", [473]: "u", [474]: "u", [475]: "u", [476]: "u", [478]: "a", [479]: "a", [480]: "a", [481]: "a", [486]: "g", [487]: "g", [488]: "k", [489]: "k", [490]: "o", [491]: "o", [492]: "o", [493]: "o", [496]: "j", [497]: "dz", [498]: "dz", [499]: "dz", [500]: "g", [501]: "g", [504]: "n", [505]: "n", [506]: "a", [507]: "a", [512]: "a", [513]: "a", [514]: "a", [515]: "a", [516]: "e", [517]: "e", [518]: "e", [519]: "e", [520]: "i", [521]: "i", [522]: "i", [523]: "i", [524]: "o", [525]: "o", [526]: "o", [527]: "o", [528]: "r", [529]: "r", [530]: "r", [531]: "r", [532]: "u", [533]: "u", [534]: "u", [535]: "u", [536]: "s", [537]: "s", [538]: "t", [539]: "t", [542]: "h", [543]: "h", [550]: "a", [551]: "a", [552]: "e", [553]: "e", [554]: "o", [555]: "o", [556]: "o", [557]: "o", [558]: "o", [559]: "o", [560]: "o", [561]: "o", [562]: "y", [563]: "y"}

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

fold = (s) ->
    return "" unless s
    out = {}
    i = 1
    while i <= #s
        cp, nxt = decode_utf8 s, i
        i = nxt
        if cp == 0
            break
        elseif cp >= 0x300 and cp <= 0x36F
            continue  -- signe combinant : supprimé
        elseif FOLD_MAP[cp]
            out[#out + 1] = FOLD_MAP[cp]
        elseif (cp >= 65 and cp <= 90)
            out[#out + 1] = string.char(cp + 32)
        elseif (cp >= 97 and cp <= 122) or (cp >= 48 and cp <= 57) or cp == 32
            out[#out + 1] = string.char cp
        else
            out[#out + 1] = " "
    table.concat out

html_unescape = (s) ->
    utf8_char = (cp) ->
        if cp < 128
            return string.char cp
        if cp < 2048
            return string.char 192 + floor(cp / 64), 128 + cp % 64
        if cp < 65536
            return string.char 224 + floor(cp / 4096), 128 + floor(cp / 64) % 64, 128 + cp % 64
        string.char 240 + floor(cp / 262144), 128 + floor(cp / 4096) % 64,
            128 + floor(cp / 64) % 64, 128 + cp % 64
    entities = {
        amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " ",
        aelig: "æ", AElig: "Æ", oelig: "œ", OElig: "Œ",
        eacute: "é", egrave: "è", ecirc: "ê", euml: "ë", aacute: "á",
        agrave: "à", acirc: "â", auml: "ä", iacute: "í", igrave: "ì",
        icirc: "î", iuml: "ï", oacute: "ó", ograve: "ò", ocirc: "ô",
        ouml: "ö", uacute: "ú", ugrave: "ù", ucirc: "û", uuml: "ü",
        yacute: "ý", yuml: "ÿ", ntilde: "ñ", ccedil: "ç",
        Eacute: "É", Egrave: "È", Ecirc: "Ê", Euml: "Ë", Aacute: "Á",
        Agrave: "À", Acirc: "Â", Auml: "Ä", Iacute: "Í", Igrave: "Ì",
        Icirc: "Î", Iuml: "Ï", Oacute: "Ó", Ograve: "Ò", Ocirc: "Ô",
        Ouml: "Ö", Uacute: "Ú", Ugrave: "Ù", Ucirc: "Û", Uuml: "Ü",
        Yacute: "Ý", Ntilde: "Ñ", Ccedil: "Ç",
    }
    s = s\gsub "&%#x(%x+);?", (h) -> utf8_char tonumber(h, 16)
    s = s\gsub "&%#(%d+);?", (n) -> utf8_char tonumber(n)
    s\gsub "&([%a]+);?", (name) -> entities[name] or "&#{name}"

strip_chars = (s, chars) ->
    s\gsub("^[#{chars}]+", "")\gsub("[#{chars}]+$", "")

trim = (s) -> s\match "^%s*(.-)%s*$" or ""

has_word = (text, word) ->
    return false unless text and word and word ~= ""
    pos = 1
    while true
        i = text\find(word, pos, true)
        return false unless i
        j = i + #word - 1
        before_ok = i == 1 or not text\sub(i - 1, i - 1)\match "[a-z0-9]"
        after_ok = j == #text or not text\sub(j + 1, j + 1)\match "[a-z0-9]"
        return true if before_ok and after_ok
        pos = i + 1

has_word_i = (text, word) -> has_word fold(text), fold(word)

-- Phrase pliée à espaces normalisés : sert aux reconnaissances par phrase
-- complète et fermée (jamais par un mot isolé).
normalized = (s) -> trim (fold(s)\gsub "%s+", " ")
has_phrase = (text, phrase) -> text\find(phrase, 1, true) != nil
has_folded = (text, phrase) -> has_phrase text, normalized phrase
has_any_phrase = (text, phrases) ->
    for phrase in *phrases
        return true if has_phrase text, phrase
    false

-- Valeur d'un attribut d'une balise ouvrante déjà localisée (par ex.
-- data-rank="1.1").
attribute_of = (attrs, name) ->
    return nil unless attrs
    -- Échappe les caractères magiques du motif : « - » dans data-rank est
    -- sinon lu comme un quantificateur paresseux, jamais comme un tiret.
    escaped = name\gsub "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"
    attrs\match escaped .. '%s*=%s*"([^"]*)"'

starts_word = (text, phrase) ->
    return false unless text\sub(1, #phrase) == phrase
    j = #phrase + 1
    j > #text or not text\sub(j, j)\match "[a-z0-9]"

starts_prefix = (text, phrase) -> text\sub(1, #phrase) == phrase

-- ---------------------------------------------------------------------------
-- Dates ordinales (0 = 1970-01-01) ; dow0 : 0=dimanche … 6=samedi
-- ---------------------------------------------------------------------------

days_from_civil = (y, m, d) ->
    y -= 1 if m <= 2
    era = floor y / 400
    yoe = y - era * 400
    mp = m + (if m > 2 then -3 else 9)
    doy = floor((153 * mp + 2) / 5) + d - 1
    doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    era * 146097 + doe - 719468

civil_from_days = (z) ->
    z += 719468
    era = floor z / 146097
    doe = z - era * 146097
    a1 = floor doe / 1460
    a2 = floor doe / 36524
    a3 = floor doe / 146096
    yoe = floor((doe - a1 + a2 - a3) / 365)
    y = yoe + era * 400
    doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
    mp = floor((5 * doy + 2) / 153)
    d = doy - floor((153 * mp + 2) / 5) + 1
    m = mp + (if mp < 10 then 3 else -9)
    y += 1 if m <= 2
    y, m, d

Date = (y, m, d) -> {year: y, month: m, day: d, n: days_from_civil y, m, d}

add_days = (dt, n) ->
    y, m, d = civil_from_days dt.n + n
    Date y, m, d

iso = (dt) -> string.format "%04d-%02d-%02d", dt.year, dt.month, dt.day

dow0 = (dt) -> (dt.n + 4) % 7

md_of = (day) -> day.month * 100 + day.day

shell_quote = (s) -> "'" .. (s\gsub("'", "'\\''")) .. "'"

is_dir = (path) -> os.execute("test -d #{shell_quote path}") == 0

-- ---------------------------------------------------------------------------
-- Comput et calendrier attendu (nn. 11-12, 18, 20, 22-32, 64-67, 71-77, 91)
-- ---------------------------------------------------------------------------

easter = (year) ->
    a = year % 19
    b = floor year / 100
    c = year % 100
    d = floor b / 4
    e = b % 4
    f = floor((b + 8) / 25)
    g = floor((b - f + 1) / 3)
    h = (19 * a + b - d - g + 15) % 30
    i = floor c / 4
    k = c % 4
    lo = (32 + 2 * e + 2 * i - h - k) % 7
    m = floor((a + 11 * h + 22 * lo) / 451)
    month = floor((h + lo - 7 * m + 114) / 31)
    day = (h + lo - 7 * m + 114) % 31 + 1
    Date year, month, day

sunday_on_or_after = (day) -> add_days day, (7 - dow0(day)) % 7

advent_first_sunday = (year) -> sunday_on_or_after Date(year, 11, 27)

last_sunday_of_october = (year) -> add_days Date(year, 10, 31), -dow0(Date(year, 10, 31))

R_NATIVITAS = 1
R_TRIDUUM = 2
R_FESTUM_DOMINI = 3
R_MARIA_I = 4
R_OCTAVA_NATIVITATIS = 5
R_DOMINICA_I = 6
R_FERIA_I = 7
R_DEFUNCTI = 8
R_VIGILIA_PENTECOSTES = 9
R_OCTAVA_PASCHAE = 10
R_FESTUM_DOMINI_II = 14
R_DOMINICA_II = 15
R_DIES_OCTAVAE = 17
R_FERIA_II = 18
R_VIGILIA_II = 21
R_FERIA_III = 22
R_FERIA_ADVENTUS = 25
R_VIGILIA_III = 26
R_FERIA_IV = 28

Day = (kind, cls, rank, name) -> {kind: kind, cls: cls, rank: rank, name: name}

day_rubric = (day) ->
    year = day.year
    ed = easter year
    advent = advent_first_sunday year
    ash = add_days ed, -46
    pentecost = add_days ed, 49
    lent1 = sunday_on_or_after add_days(ash, 1)
    palm = add_days ed, -7
    md = day.month * 100 + day.day
    dn = day.n

    if md == 1225
        return Day "festum", 1, R_NATIVITAS, "Nativitas Domini"
    if md == 1224
        return Day "vigilia", 1, R_OCTAVA_NATIVITATIS, "Vigilia Nativitatis"
    if day.month == 12 and day.day >= 26
        if dow0(day) == 0
            return Day "dominica", 2, R_DOMINICA_II, "Dominica infra octavam Nativitatis"
        return Day "octava", 2, R_DIES_OCTAVAE, "Dies infra octavam Nativitatis"
    if md == 101
        return Day "octava", 1, R_OCTAVA_NATIVITATIS, "Dies octavus Nativitatis"
    if md == 106
        return Day "festum", 1, R_FESTUM_DOMINI, "Epiphania"
    if md == 113
        return Day "festum", 2, R_FESTUM_DOMINI_II, "Commemoratio Baptismatis"

    if dn == ed.n
        return Day "dominica", 1, R_NATIVITAS, "Dominica Resurrectionis"
    if dn > ed.n and dn <= ed.n + 6
        return Day "octava", 1, R_OCTAVA_PASCHAE, "Dies infra octavam Paschatis"
    if dn == ed.n + 7
        return Day "dominica", 1, R_DOMINICA_I, "Dominica in albis"
    if dn == ed.n + 38
        return Day "vigilia", 2, R_VIGILIA_II, "Vigilia Ascensionis"
    if dn == ed.n + 39
        return Day "festum", 1, R_FESTUM_DOMINI, "Ascensio"
    if dn == pentecost.n - 1
        return Day "vigilia", 1, R_VIGILIA_PENTECOSTES, "Vigilia Pentecostes"
    if dn == pentecost.n
        return Day "dominica", 1, R_NATIVITAS, "Dominica Pentecostes"
    if dn > pentecost.n and dn <= pentecost.n + 6
        return Day "octava", 1, R_OCTAVA_PASCHAE, "Dies infra octavam Pentecostes"
    if dn == ed.n + 56
        return Day "festum", 1, R_FESTUM_DOMINI, "Ssma Trinitas"
    if dn == ed.n + 60
        return Day "festum", 1, R_FESTUM_DOMINI, "Corpus Christi"
    if dn == ed.n + 68
        return Day "festum", 1, R_FESTUM_DOMINI, "Sacratissimum Cor Iesu"

    if dn == palm.n
        return Day "dominica", 1, R_DOMINICA_I, "Dominica II Passionis"
    if dn > palm.n and dn < ed.n - 3
        return Day "feria", 1, R_FERIA_I, "Feria Hebdomadae sanctae"
    if dn >= ed.n - 3 and dn <= ed.n - 1
        return Day "feria", 1, R_TRIDUUM, "Triduum sacrum"

    if md == 1208
        return Day "festum", 1, R_MARIA_I, "Immaculata Conceptio"
    if md == 815
        return Day "festum", 1, R_MARIA_I, "Assumptio"
    if md == 1101
        return Day "festum", 1, 11, "Omnium Sanctorum"

    if dow0(day) == 0
        if advent.n <= dn and dn <= advent.n + 21
            return Day "dominica", 1, R_DOMINICA_I, "Dominica Adventus"
        if ash.n - 3 <= dn and dn <= ash.n - 1
            return Day "dominica", 2, R_DOMINICA_II, "Dominica Septuagesimae"
        if ash.n <= dn and dn <= ed.n
            return Day "dominica", 1, R_DOMINICA_I, "Dominica Quadragesimae/Passionis"
        if dn == last_sunday_of_october(year).n
            return Day "festum", 1, R_FESTUM_DOMINI, "Christus Rex"
        return Day "dominica", 2, R_DOMINICA_II, "Dominica per annum"

    if dn == ash.n
        return Day "feria", 1, R_FERIA_I, "Feria IV Cinerum"
    if dn > ash.n and dn < palm.n
        w = dow0(day)
        if (w == 3 or w == 5 or w == 6) and lent1.n - 1 < dn and dn <= lent1.n + 6
            return Day "feria", 2, R_FERIA_II, "Quatuor Tempora Quadragesimae"
        return Day "feria", 3, R_FERIA_III, "Feria Quadragesimae/Passionis"

    if dn > advent.n and dn < Date(year, 12, 24).n
        w = dow0(day)
        if (w == 3 or w == 5 or w == 6) and advent.n + 14 < dn and dn < advent.n + 21
            return Day "feria", 2, R_FERIA_II, "Quatuor Tempora Adventus"
        if day.month == 12 and day.day >= 17
            return Day "feria", 2, R_FERIA_II, "Feria Adventus 17-23"
        return Day "feria", 3, R_FERIA_ADVENTUS, "Feria Adventus"

    if day.month == 9 and (dow0(day) == 3 or dow0(day) == 5 or dow0(day) == 6)
        third = sunday_on_or_after Date(year, 9, 15)
        if third.n < dn and dn <= third.n + 7
            return Day "feria", 2, R_FERIA_II, "Quatuor Tempora Septembris"

    if md == 1102
        return Day "defunctorum", 1, R_DEFUNCTI, "Omnium Fidelium defunctorum"

    if md == 814
        return Day "vigilia", 2, R_VIGILIA_II, "Vigilia Assumptionis"
    if md == 623
        return Day "vigilia", 2, R_VIGILIA_II, "Vigilia Nativitatis S. Ioannis"
    if md == 628
        return Day "vigilia", 2, R_VIGILIA_II, "Vigilia Ss. Petri et Pauli"
    if md == 809
        return Day "vigilia", 3, R_VIGILIA_III, "Vigilia S. Laurentii"

    Day "feria", 4, R_FERIA_IV, "Feria IV classis"

-- ---------------------------------------------------------------------------
-- Lecture de la sortie du port
-- ---------------------------------------------------------------------------

TEMPORAL = {dominica: true, feria: true, vigilia: true, octava: true, defunctorum: true}
ROMAN = {I: 1, II: 2, III: 3, IV: 4}

title_of = (text) ->
    marker = 'class="rd"'
    pos = 1
    while true
        p = text\find marker, pos, true
        return nil, nil, nil unless p
        gt = text\find ">", p + #marker, true
        return nil, nil, nil unless gt
        attrs = text\sub p + #marker, gt - 1
        seg = text\sub gt + 1
        lt = seg\find "<", 1, true
        seg = seg\sub 1, lt - 1 if lt
        tilde = seg\find "~", 1, true
        if tilde
            name = strip_chars html_unescape(seg\sub(1, tilde - 1)), " .;"
            rest = seg\sub tilde + 1
            rest = rest\gsub "^%s+", ""
            rest = rest\gsub "^Dies Octavae%s*", ""
            rest = rest\gsub "^Dies Octavæ%s*", ""
            cls = nil
            if rest\match "^IV%. classis" then cls = 4
            elseif rest\match "^III%. classis" then cls = 3
            elseif rest\match "^II%. classis" then cls = 2
            elseif rest\match "^I%. classis" then cls = 1
            if cls
                -- Variationes n. 60 : le Rule résolu porte « Festum
                -- Domini » pour une dédicace d'église. gencorpus l'émet
                -- dans data-festum-domini ; absent des anciens corpus.
                flag = attribute_of attrs, "data-festum-domini"
                festum_domini = nil
                if flag == "1" then festum_domini = true
                elseif flag == "0" then festum_domini = false
                return name, cls, festum_domini
        pos = gt + 1

OCTAVA_PATTERNS = {"infra Octavam", "infra octavam", "Octavae", "Octavæ", "octavae", "octavæ"}

octava_re = (s) ->
    for pat in *OCTAVA_PATTERNS
        return true if s\find(pat, 1, true)
    false

-- n. 78 : l'office de sainte Marie au sabbat est un office férial de
-- IV classe. fold réduit æ à une espace et normalized ramène les espaces à
-- un seul ; les phrases ci-dessous sont donc complètes et fermées (elles ne
-- se réduisent pas au mot « Maria », qui attraperait toute fête mariale).
ST_MARY_SATURDAY_PHRASES = {
    "sanct mari sabbato", "sanct mari in sabbato",
    "sanctae mariae sabbato", "sanctae mariae in sabbato",
}

is_st_mary_saturday_title = (low) ->
    for phrase in *ST_MARY_SATURDAY_PHRASES
        return true if has_phrase low, phrase
    false

-- n. 6 : chaque jour est de dominica, feria, vigilia, festo ou octava ;
-- n. 112 c : reconnaître un office du Temps à son titre.
kind_of_title = (name) ->
    low = normalized name
    -- Phrase complète et fermée : le titre de l'office des défunts est
    -- « In Commemoratione Omnium Fidelium Defunctorum » ; « defunctorum »
    -- seul ne suffit pas (autre office possible).
    return "defunctorum" if has_phrase low, "omnium fidelium defunctorum"
    -- « Vigilia » est le mot par lequel le data-set nomme l'office de
    -- vigile (n. 28) ; ce n'est pas un radical approximatif.
    return "vigilia" if has_word low, "vigilia"
    return "dominica" if starts_word(low, "in dominica") or starts_word(low, "dominica")
    -- n. 78 : « Sanctæ Mariæ Sabbato » est l'office de sainte Marie au
    -- sabbat, de IV classe ; il se lit par sa phrase complète, pas par un
    -- radical « mari ».
    return "feria" if is_st_mary_saturday_title low
    octave = octava_re name
    if starts_word(low, "feria") or starts_word(low, "sabbato") or
       starts_prefix(low, "diei ") or starts_prefix(low, "die ")
        return octave and "octava" or "feria"
    return "octava" if octave
    "festum"

kind_of_comm = (label) ->
    rest = trim label\sub 13
    prefixes = {"Dominica", "de Dominica", "Die Dominica", "de Die Dominica",
                "Diei Dominica", "de Diei Dominica"}
    for p in *prefixes
        return "dominica" if rest\sub(1, #p) == p
    return "vigilia" if rest\sub(1, 7) == "Vigilia"
    return "feria" if rest\sub(1, 5) == "Feria" or rest\sub(1, 7) == "Sabbato"
    return "octava" if octava_re rest
    return "defunctorum" if has_phrase normalized(rest), "omnium fidelium defunctorum"
    "sanctus"

first_oration = (text) ->
    marker = '<h3><span class="ri">Oratio</span>'
    p = text\find marker, 1, true
    return "" unless p
    s = text\find "<p>", p + #marker, true
    return "" unless s
    e = text\find "</p>", s, true
    return "" unless e
    body = text\sub s + 3, e - 1
    body = html_unescape body\gsub("<[^>]*>", "")
    body = body\gsub("%s+", " ")
    sep = body\find "Orémus.", 1, true
    body = body\sub sep + 8 if sep
    out = {}
    for i = 1, #body
        b = body\byte i
        if b >= 65 and b <= 90
            out[#out + 1] = string.char b + 32
        elseif b >= 97 and b <= 122
            out[#out + 1] = string.char b
    table.concat out

-- ---------------------------------------------------------------------------
-- Structure des Heures (nn. 138, 158-260)
--
-- Les contrôles structurels ne s'appliquent qu'aux heures effectivement
-- rendues : une heure sans aucun titre <h3> (miniature de test, ou office
-- spécial dont le Codex renvoie les rubriques au Bréviaire, n. 173/180)
-- n'est pas jugée.
-- ---------------------------------------------------------------------------

HOURS = {"Matutinum", "Laudes", "Prima", "Tertia", "Sexta", "Nona",
         "Vespera", "Completorium"}

count_plain = (text, needle) ->
    n, pos = 0, 1
    while true
        i = text\find needle, pos, true
        break unless i
        n += 1
        pos = i + #needle
    n

heading_present = (text, label) ->
    text\find('<h3><span class="ri">' .. label, 1, true) != nil

plain_text = (text) ->
    normalized html_unescape(text\gsub("<[^>]*>", " "))

-- Paragraphe de la première Oratio d'une heure, texte plié.
oration_paragraph = (text) ->
    marker = '<h3><span class="ri">Oratio</span>'
    p = text\find marker, 1, true
    return nil unless p
    s = text\find "<p>", p + #marker, true
    return nil unless s
    e = text\find "</p>", s, true
    return nil unless e
    plain_text text\sub s + 3, e - 1

-- n. 115 : les formules de conclusion de l'oraison du jour se terminent par
-- « per ómnia sǽcula sæculórum » et portent l'unité du Saint-Esprit. On ne
-- coupe que le corps de l'oraison, avant la formule, pour comparer les
-- heures entre elles (n. 248).
CONCLUSION_STARTS = {
    "per dominum nostrum", "per eundem", "qui tecum vivit",
    "qui vivis et regnas", "per christum dominum",
}

oration_body = (text) ->
    par = oration_paragraph text
    return nil unless par
    sep = par\find "oremus", 1, true
    rest = sep and par\sub(sep + 6) or par
    cut = #rest + 1
    for phrase in *CONCLUSION_STARTS
        i = rest\find phrase, 1, true
        cut = i if i and i < cut
    trim rest\sub 1, cut - 1

incipit_text = (text) ->
    marker = '<h3><span class="ri">Incipit</span></h3>'
    p = text\find marker, 1, true
    return nil unless p
    s = text\find "<p>", p + #marker, true
    return nil unless s
    e = text\find "</p>", s, true
    return nil unless e
    plain_text text\sub s + 3, e - 1

hour_info = (text, hora) ->
    return nil unless text
    plain = plain_text text
    comm_pos = text\find('<span class="ri">Commemoratio ', 1, true)
    or_pos = text\find('<h3><span class="ri">Oratio</span>', 1, true)
    {
        hora: hora
        rendered: text\find('<h3><span class="ri">', 1, true) != nil
        hymn: heading_present(text, "Hymnus") or
            heading_present(text, "Capitulum Hymnus Versus")
        capitulum: heading_present(text, "Capitulum")
        brief_responsory: count_plain(text, '<span class="ri">℟.br.</span>') > 0
        antiphons: count_plain text, '<span class="ri">Ant.</span>'
        oration: heading_present text, "Oratio"
        oration_paragraph: oration_paragraph text
        oration_body: oration_body text
        incipit: incipit_text text
        preces: heading_present text, "Preces Feriales"
        final_antiphon: heading_present text, "Antiphona finalis B.M.V."
        divine_auxilium: has_phrase plain, "divinum auxilium"
        symbol: has_phrase(plain, "quicumque vult salvus esse") or
            has_phrase(plain, "symbolum athanasium")
        benedictus: heading_present text, "Canticum: Benedictus"
        magnificat: heading_present text, "Canticum: Magnificat"
        nunc_dimittis: heading_present text, "Canticum: Nunc dimittis"
        ending_fidelium: has_folded plain,
            "Fidélium ánimæ per misericórdiam Dei requiéscant in pace"
        ending_prima: has_phrase plain, "dominus nos benedicat"
        ending_compline: has_phrase plain, "benedicat et custodiat"
        commemorations: count_plain text, '<span class="ri">Commemoratio '
        commemoration_after_oration: not comm_pos or
            (or_pos != nil and comm_pos > or_pos)
    }

matins_info = (text) ->
    return nil unless text
    positions = {}
    pos = 1
    while true
        i = text\find '<h3><span class="ri">Lectio ', pos, true
        break unless i
        positions[#positions + 1] = i
        pos = i + 1
    responsories = {}
    for i, startpos in ipairs positions
        endpos = positions[i + 1] and positions[i + 1] - 1 or #text
        block = text\sub startpos, endpos
        responsories[i] = block\find('<p><span class="ri">℟.</span>', 1, true) != nil
    noct = count_plain text, '<span class="ri">Nocturnus '
    {
        rendered: text\find('<h3><span class="ri">', 1, true) != nil
        nocturnes: noct > 0 and noct or 1
        psalms: count_plain text, '<span class="ri">Psalmus '
        lessons: #positions
        te_deum: count_plain(text, '<span class="ri">Te Deum</span>') > 0
        invitatory: heading_present text, "Invitatorium"
        absolutions: count_plain text, '<span class="ri">Absolutio.</span>'
        tu_autem: count_plain text, "Tu autem, Dómine, miserére nobis"
        responsories: responsories
    }

read_file_optional = (path) ->
    f = io.open path, "r"
    return nil unless f
    s = f\read "*a"
    f\close!
    s

PortDay = (date, name, cls, kind, laudes, vesperae, vespers_name, vespers_cls,
           oratio_laudes, oratio_vesperae, laudes_metas, vesperae_metas,
           festum_domini, hours, matins, compline_name) ->
    {date: date, name: name, cls: cls, kind: kind, laudes: laudes,
     vesperae: vesperae, vespers_name: vespers_name, vespers_cls: vespers_cls,
     oratio_laudes: oratio_laudes or "", oratio_vesperae: oratio_vesperae or "",
     laudes_metas: laudes_metas or {}, vesperae_metas: vesperae_metas or {},
     festum_domini: festum_domini, hours: hours or {}, matins: matins,
     compline_name: compline_name}

read_file = (path) ->
    f = assert io.open(path, "r")
    s = f\read "*a"
    f\close!
    s

-- Lit les commémoraisons d'une heure. gencorpus émet, sur chaque
-- <span class="ri"> de commémoraison, data-rank (champ numérique du [Rank]
-- résolu : >= 6 = I classe) ; les anciens corpus n'ont pas l'attribut et
-- la classe reste alors inconnue (jamais devinée).
read_commemorations = (text) ->
    labels, metas = {}, {}
    for attrs, label in text\gmatch '<span class="ri"([^>]*)>(Commemoratio [^<]*)</span>'
        labels[#labels + 1] = label
        metas[#metas + 1] = {
            rank: attribute_of attrs, "data-rank"
            office: attribute_of attrs, "data-office"
        }
    labels, metas

load_port_day = (path) ->
    matutinum = read_file "#{path}/Matutinum.html"
    name, cls, festum_domini = title_of matutinum
    laudes_text = read_file "#{path}/Laudes.html"
    if name == nil
        name, cls, festum_domini = title_of laudes_text
    vesperae_text = read_file "#{path}/Vespera.html"
    vname, vcls = title_of vesperae_text
    texts = {Matutinum: matutinum, Laudes: laudes_text, Vespera: vesperae_text}
    for hora in *HOURS
        texts[hora] = read_file_optional "#{path}/#{hora}.html" unless texts[hora]
    infos = {}
    for hora in *HOURS
        infos[hora] = hour_info texts[hora], hora
    ld, lm = read_commemorations laudes_text
    vd, vm = read_commemorations vesperae_text
    -- Repli pour les corpus antérieurs à data-rank : le port imprime déjà
    -- la classe de la commémoration principale dans l'en-tête de Matutinum
    -- (« Commemoratio: NOM (1.1) »). On ne l'utilise que si le libellé est
    -- identique, jamais pour deviner une autre commémoration.
    known = {}
    for cname, crank in matutinum\gmatch 'Commemoratio: ([^<%(]+)%s*%(([%d%.]+)%)'
        known[fold "Commemoratio " .. trim(html_unescape cname)] = crank
    for i = 1, #ld
        lm[i].rank = known[fold ld[i]] unless lm[i].rank
    for i = 1, #vd
        vm[i].rank = known[fold vd[i]] unless vm[i].rank
    y, m, d = path\match "(%d+)%-(%d+)%-(%d+)$"
    date = Date tonumber(y), tonumber(m), tonumber(d)
    PortDay date, name, cls, (name and kind_of_title(name) or "?"), ld, vd,
        vname, vcls, first_oration(laudes_text), first_oration(vesperae_text),
        lm, vm, festum_domini, infos, matins_info(matutinum),
        (texts.Completorium and title_of(texts.Completorium) or nil)

list_dir = (path) ->
    p = assert io.popen("ls -1 -- '" .. (path\gsub("'", "'\\''")) .. "'")
    out = {}
    for line in p\lines!
        out[#out + 1] = line
    p\close!
    out

YearRun = (base, year) ->
    run = {base: base, year: year, root: "#{base}/#{year}/port-calcul", cache: {}}
    run.dates = ->
        out = {}
        for name in *list_dir(run.root)
            m = name\match "^(%d%d%d%d%-%d%d%-%d%d)$"
            continue unless m
            y, mo, d = name\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
            candidate = Date tonumber(y), tonumber(mo), tonumber(d)
            continue unless iso(candidate) == name
            out[#out + 1] = candidate
        sort out, (a, b) -> a.n < b.n
        out
    run.port = (day) ->
        key = day.n
        return run.cache[key] if run.cache[key] ~= nil
        path = "#{base}/#{day.year}/port-calcul/#{iso day}"
        result = nil
        f = io.open "#{path}/Matutinum.html", "r"
        if f
            f\close!
            result = load_port_day path
        run.cache[key] = result
        result
    run

-- ---------------------------------------------------------------------------
-- Violations
-- ---------------------------------------------------------------------------

Violation = (date, prop, article, expected, found) ->
    v = {date: date, prop: prop, article: article, expected: expected, found: found}
    v.line = -> "#{iso v.date}  #{v.prop}  #{v.article}  attendu : #{v.expected} / trouvé : #{v.found}"
    v

-- n. 110 : l'office de S. Pierre ou de S. Paul APÔTRE se reconnaît par des
-- phrases complètes et fermées du titre, jamais par les mots isolés
-- « Petri », « Pauli » ou « Apostoli » (qui attraperaient S. Pierre
-- Nolasco, S. Pierre Canisius, S. Paul de la Croix, S. Paul l'Ermite...).
-- « Petri apostoli » couvre la Chaire de S. Pierre et les titres locaux
-- « S. Petri Apostoli » ; « Petri ad vincula » couvre les Liens de S.
-- Pierre ; « Pauli apostoli » couvre la Conversion et la Commémoration de
-- S. Paul ; « Petri et Pauli » est l'office joint, où n. 110 ne s'applique
-- pas (le port ne doit pas ajouter l'autre Apôtre à la fête des deux).
APOSTLE_TITLES = {
    Both: {"petri et pauli", "pauli et petri"}
    Petri: {"petri apostoli", "petri ad vincula"}
    Pauli: {"pauli apostoli"}
}

-- Renvoie "Petri", "Pauli" ou nil (aucun Apôtre, ou les deux ensemble).
apostle_of = (name) ->
    return nil unless name
    low = normalized name
    for phrase in *APOSTLE_TITLES.Both
        return nil if has_phrase low, phrase
    peter = false
    for phrase in *APOSTLE_TITLES.Petri
        peter = true if has_phrase low, phrase
    paul = false
    for phrase in *APOSTLE_TITLES.Pauli
        paul = true if has_phrase low, phrase
    return nil if peter == paul
    peter and "Petri" or "Pauli"

-- n. 110 : renvoie l'Apôtre à ajouter ("Pauli" pour un office de S. Pierre,
-- "Petri" pour un office de S. Paul), nil s'il n'y a rien à ajouter.
apostle_office = (name) ->
    which = apostle_of name
    return nil unless which
    which == "Petri" and "Pauli" or "Petri"

-- n. 110 : S. Pierre et S. Paul sont inséparables ; cette commémoration
-- compte pour une seule oraison (n. 110).
is_inseparable = (office, label) ->
    return false unless office
    a = apostle_of office
    b = apostle_of label\sub 13
    a ~= nil and b ~= nil and a ~= b

inseparable_pair = (first, second) ->
    a = apostle_of first\sub 13
    b = apostle_of second\sub 13
    a ~= nil and b ~= nil and a ~= b

-- n. 110 : la commémoration inséparable ne compte pas dans le nombre des
-- commémorations (elle est unie à l'oraison du jour).
commemorations = (office, labels) ->
    kept = {}
    for label in *labels
        continue if is_inseparable office.name, label
        continue if #kept > 0 and inseparable_pair kept[#kept], label
        kept[#kept + 1] = label
    kept

-- Même filtrage, en conservant la métadonnée (classe lue) alignée sur
-- chaque libellé : indispensable pour appliquer les nn. 108-109 sans
-- deviner la classe d'après le titre.
commemoration_entries = (office, labels, metas) ->
    kept = {}
    for i, label in ipairs labels
        continue if is_inseparable office.name, label
        continue if #kept > 0 and inseparable_pair kept[#kept].label, label
        kept[#kept + 1] = {label: label, meta: metas and metas[i]}
    kept

-- n. 111 a-d : une commémoration en I et II classe, deux en III et IV.
max_commemorations = (cls) -> cls >= 3 and 2 or 1

-- n. 66 : les jours infra octavam Paschatis/Pentecostes sont des féries de
-- I classe, mais le titre peut encore porter « octava ».
compatible_kinds = (pk, rk) -> pk == rk or (rk == "octava" and pk == "feria")

-- n. 13 et n. 37 : seuls le dimanche, les fêtes de I classe et le jour
-- octave de Noël ont des Ires Vêpres ; n. 37 c : une fête du Seigneur de
-- II classe les acquiert quand elle tient la place d'un dimanche II classe.
has_first_vespers = (rub, port) ->
    if rub.kind == "dominica"
        return true
    if rub.kind == "octava"
        return rub.name == "Dies octavus Nativitatis"
    if rub.kind == "festum"
        return rub.cls == 1
    if rub.kind == "feria" and rub.cls == 1
        return false
    if rub.kind == "vigilia" or rub.kind == "defunctorum"
        return false
    if port ~= nil and port.kind == "defunctorum"
        return false
    if port ~= nil and port.kind == "festum" and port.cls
        return port.cls == 1
    false

effective_class = (rub, port) ->
    if port ~= nil and port.cls ~= nil and not TEMPORAL[port.kind]
        return port.cls
    rub.cls

DOMINICAL_WORDS = {
    "domini", "iesu", "christi", "christus", "trinitatis", "corporis christi",
    "sacratissimi cordis", "nominis iesu", "familiae iesu", "familie iesu",
    "epiphaniae", "ascensionis", "resurrectionis", "pentecostes",
    "transfiguratione", "sanctae crucis", "sanct  crucis", "salvatoris",
    "purificationis", "purificatione",
}

-- Noms des offices du Temps (n. 112 c) : un dimanche, une férie, un
-- samedi, une vigile, un jour de Quatre-Temps, un jour dans une octave ou
-- dans une semaine. Un tel office n'est jamais une fête du Seigneur
-- reconnue par son titre (nn. 112 a-b) : ses commémoraisons relèvent du
-- n. 112 c. Les radicaux sont cherchés dans le nom plié, comme le fait
-- occurrence.isFestumDomini.
TEMPORAL_NAME_STEMS = {
    "dominica", "feria", "vigil", "sabbato", "octav", "hebdomad",
    "quatuor temporum", "quattuor temporum",
}

-- Fêtes du Seigneur dont le titre ressemble à un office du Temps
-- (Tabella n. 91) :
--   * la Trinité, « Dominica Sanctissimæ Trinitatis » (n. 3, I classe) ;
--   * le JOUR octave de Noël, « Die Octavæ Nativitatis Domini » (n. 5,
--     I classe), qui n'est pas un jour « infra octavam » (n. 17, n. 112 c).
is_lord_title_exception = (name) ->
    return false unless name
    low = fold name
    return true if has_word low, "trinitatis"
    low\find("octav", 1, true) and low\find("nativitatis domini", 1, true) and
        not low\find("infra", 1, true)

is_temporal_name = (name) ->
    return false unless name
    return false if is_lord_title_exception name
    low = fold name
    for stem in *TEMPORAL_NAME_STEMS
        return true if low\find stem, 1, true
    false

-- n. 16 a et n. 112 a-b : reconnaître une fête du Seigneur par son titre
-- (mystères du Seigneur), sans confondre avec un office du Temps.
is_dominical = (name) ->
    return false unless name
    return false if is_temporal_name name
    low = fold name
    for w in *DOMINICAL_WORDS
        return true if has_word low, w
    raw = name\lower!
    return true if raw\find "d%.%s*n%.%s*i%.%s*c%.", 1
    false

-- Variationes in Breviario n. 60 : le « Festum Dedicationis ecclesiae » est
-- une fête du Seigneur (son [Rule] porte « Festum Domini », proprement ou
-- par le commun C8). En revanche « In Dedicatione S. Michaëlis » est la
-- fête du saint, non une dédicace d'église.
--
-- Repli pour les corpus qui ne portent pas data-festum-domini : phrases
-- complètes et fermées, jamais le seul mot « dedicatio » (qui attraperait
-- aussi « In Dedicatione S. Michaëlis »). Une dédicace de basilique
-- (« In Dedicatione Basilicarum Ss. Apostolorum Petri et Pauli ») est bien
-- une dédicace d'église : elle figure dans la liste positive, sans
-- exclusion par « basilicarum ».
CHURCH_DEDICATION_PHRASES = {
    "dedicatione ecclesiae", "dedicationis ecclesiae", "dedicatio ecclesiae",
    "dedicatione cathedralis", "dedicationis cathedralis", "dedicatio cathedralis",
    "dedicatione archibasilic", "dedicationis archibasilic", "dedicatio archibasilic",
    "dedicatione basilic", "dedicationis basilic", "dedicatio basilic",
}

is_church_dedication = (name) ->
    return false unless name
    low = normalized name
    for phrase in *CHURCH_DEDICATION_PHRASES
        return true if has_phrase low, phrase
    false

-- n. 16 a et n. 112 a-b : office d'une fête du Seigneur. La Trinité et le
-- jour octave de Noël sont des fêtes du Seigneur de I classe (Tabella
-- n. 91, nn. 3 et 5) malgré un titre de dimanche ou d'octave ; n. 112 c :
-- un office du Temps n'est jamais une fête du Seigneur des nn. 112 a-b.
-- data-festum-domini (Rule résolu : « Festum Domini », inclusions
-- comprises) tranche la dédicace d'église ; à défaut, phrases fermées.
is_lord_office_112 = (office) ->
    return false unless office ~= nil
    return true if is_lord_title_exception office.name
    return false unless office.kind == "festum"
    return false if is_temporal_name office.name
    if office.festum_domini ~= nil
        return office.festum_domini or is_dominical office.name
    return true if is_church_dedication office.name
    is_dominical office.name

-- Même règle pour la concurrence des Vêpres (nn. 112 a-b, Notanda 3).
is_lord_office = is_lord_office_112

-- n. 112 a-b et Tabellae, Notanda 3 : entre deux fêtes du Seigneur, ou
-- entre le dimanche et une fête du Seigneur, jamais de commémoraison en
-- concurrence. first/second sont les deux offices qui se rencontrent aux
-- Vêpres (PortDay).
no_commemoration_112 = (first, second) ->
    return false unless first and second
    first_lord = is_lord_office_112 first
    second_lord = is_lord_office_112 second
    return true if first_lord and second_lord
    (first.kind == "dominica" and second_lord) or
        (first_lord and second.kind == "dominica")

-- n. 103 : la concurrence oppose les Vêpres du jour courant aux Ires Vêpres
-- du jour suivant ; n. 104 : la classe supérieure l'emporte ; n. 105 : à
-- classe égale, secondes Vêpres du jour courant et commémoration du suivant.
expected_vespers_owner = (day, rub, rub_next, port_next, port=nil) ->
    return "day" unless has_first_vespers rub_next, port_next
    day_cls = effective_class rub, port
    next_cls = effective_class rub_next, port_next
    if rub.kind == "vigilia" and port ~= nil and port.kind == "vigilia"
        return "next"
    if dow0(day) == 6 and rub.rank ~= R_TRIDUUM and port ~= nil
        if port.kind == "feria" or (port.kind == "octava" and day.month == 12 and rub_next.kind == "dominica")
            return "next"
    return "next" if next_cls < day_cls
    "day"

-- n. 103-105 : déterminer, d'après la sortie du port (titres et oraisons),
-- si les Vêpres sont celles du jour ou les Ires Vêpres du suivant.
vespers_owner = (port, rub_next, port_next) ->
    return "day" unless has_first_vespers rub_next, port_next
    if port.vespers_name
        if port_next and port_next.name and fold(port.vespers_name) == fold(port_next.name)
            unless port.name and fold(port.vespers_name) == fold(port.name)
                return "next"
            return "day"
        if port.name and fold(port.vespers_name) == fold(port.name)
            return "day"
    ora = port.oratio_vesperae
    if ora ~= ""
        same_day = port.oratio_laudes ~= "" and ora == port.oratio_laudes
        same_next = port_next and port_next.oratio_laudes ~= "" and ora == port_next.oratio_laudes
        if same_next and not same_day
            return "next"
        if same_day and not same_next
            return "day"
    "?"

-- n. 108-109 : une commémoration privilégiée est due aux Laudes et aux
-- Vêpres ; une commémoration ordinaire n'est due qu'aux Laudes.
commemoration_due_at_first_vespers = (rub, port) ->
    return true if port.kind == "dominica"
    port.kind == "feria" and rub.kind == "feria" and
        (rub.rank == R_FERIA_II or rub.rank == R_FERIA_III or rub.rank == R_FERIA_ADVENTUS)

-- n. 33 : la vigile de II ou III classe est omise si elle tombe un dimanche,
-- une fête de I classe, ou si la fête qu'elle précède est transférée.
vigil_omitted = (day, rub) ->
    nxt = day_rubric add_days(day, 1)
    if rub.cls == 3
        return nxt.kind == "dominica" or nxt.cls == 1
    (nxt.kind == "festum" or nxt.kind == "dominica") and nxt.rank < R_MARIA_I

-- n. 105 et n. 109 : la commémoration du suivant est-elle présente aux
-- Vêpres du jour ?
commemorates = (labels, office_next, office) ->
    unless office_next and office_next.name
        for label in *labels
            return true unless is_inseparable office.name, label
        return false
    target = fold office_next.name
    for label in *commemorations office, labels
        text = fold label
        return true if target ~= "" and text\find(target, 1, true)
        ws = {}
        for w in target\gmatch "%S+"
            ws[#ws + 1] = w if #w > 3
        if #ws > 0
            n = 0
            for w in *ws
                n += 1 if text\find(w, 1, true)
            return true if n >= math.max 2, #ws - 1
    false

-- ---------------------------------------------------------------------------
-- Occurrence et commémoraisons (nn. 91-114, Tabellae et Notanda)
-- ---------------------------------------------------------------------------

-- n. 15, exception de l'Immaculée Conception : phrases complètes et
-- fermées du titre de l'office, jamais les radicaux isolés « immaculat »
-- ou « conception » (fold réduit æ à une espace : « Immaculatæ » devient
-- « immaculat »).
is_immaculate_conception = (office) ->
    return false unless office and office.name
    low = normalized office.name
    has_phrase(low, "conceptione immaculata") or
        has_phrase(low, "conceptione immaculat") or
        has_phrase(low, "immaculata conceptione") or
        has_phrase(low, "immaculata conceptio")

-- n. 96 a : l'Annonciation, par son titre complet (« In Annuntiatione
-- Beatæ Mariæ Virginis »), et non par le seul radical « annuntiatio ».
is_annunciation = (office) ->
    return false unless office and office.name
    low = normalized office.name
    has_phrase(low, "in annuntiatione") or
        has_phrase(low, "in annunciatione") or
        has_phrase(low, "annuntiatione beat")

-- n. 96 b : phrase complète et fermée du titre de l'office des défunts.
is_all_souls_office = (office) ->
    return false unless office and office.name
    has_phrase normalized(office.name), "omnium fidelium defunctorum"

-- Classe numérique lue dans le champ [Rank] résolu (3e champ, émis par
-- gencorpus dans data-rank). Échelle du data-set : >= 6 = I classe,
-- >= 5 = II classe ; c'est le seuil qu'emploie le port (occurrence.moon :
-- rank >= 6 pour la I classe, cf. Tabella n. 91).
rank_of = (meta) ->
    return nil unless meta and meta.rank
    tonumber meta.rank

-- n. 107-109 : une commémoration est privilégiée si elle est de dimanche
-- (n. 109 a), d'un jour de I classe (n. 109 b), d'un jour dans l'octave de
-- Noël (n. 109 c), d'une férie de Quatre-Temps de septembre (n. 109 d) ou
-- d'une férie d'Avent, de Carême ou de Passion (n. 109 e), ou de S. Paul
-- avec S. Pierre (n. 110, inseparabilis). La classe est LUE (data-rank),
-- jamais devinée d'après le libellé ; sans classe connue, la fonction
-- renvoie nil et le contrôle s'abstient en signalant un diagnostic.
is_privileged_commemoration = (label, office, meta) ->
    return nil unless label
    kind = kind_of_comm label
    -- n. 109 a : le dimanche est privilégié par nature, sans classe.
    return true if kind == "dominica"
    return true if is_inseparable office and office.name, label
    rank = rank_of meta
    return nil unless rank
    if kind == "octava"
        -- n. 63-67 : seules existent les octaves de Noël, de Pâques et de
        -- Pentecôte. Pâques/Pentecôte sont de I classe (n. 109 b) ; les
        -- jours dans l'octave de Noël sont de II classe et privilégiés par
        -- le n. 109 c. Une autre « octave » serait un défaut du port, pas
        -- une commémoration privilégiée : elle n'est admise que si elle
        -- porte la mention fermée de l'octave de Noël.
        return true if rank >= 6
        return rank >= 5 and has_phrase((normalized label), "nativitatis")
    if kind == "feria"
        -- n. 24-26 : les féries de II et III classe sont celles de
        -- l'Avent, du Carême, de la Passion et des Quatre-Temps (toutes
        -- privilégiées, n. 109 d-e) ; la férie de IV classe (rang 1)
        -- n'est jamais commémorée (n. 26). Aucune férie d'un autre type
        -- n'existe dans le calendrier de 1960.
        return rank > 1
    -- n. 109 b : jour liturgique de I classe (fête, vigile, office des
    -- défunts). Les fêtes de II/III classe sont ordinaires, y compris
    -- celles de la Sainte Vierge : il n'existe pas de privilège marial
    -- distinct du n. 109.
    rank >= 6

-- n. 15-16 et n. 91 (Tabella occurrentiae) : classe du dimanche sous-jacent
-- quand une fête de I classe tombe un dimanche. L'Avent, le Carême, la
-- Passion, l'octave de Pâques et la Pentecôte ont des dimanches de
-- I classe ; tous les autres sont de II classe.
occurring_sunday_class = (day) ->
    ed = easter day.year
    advent = advent_first_sunday day.year
    ash = add_days ed, -46
    if day.n >= advent.n and day.n <= advent.n + 21
        return 1
    if day.n >= ash.n and day.n <= ed.n + 7
        return 1
    if day.n == ed.n + 49
        return 1
    2

has_commemoration_kind = (labels, kind) ->
    for label in *labels
        return true if kind_of_comm(label) == kind
    false

commemoration_label_of_kind = (labels, kind) ->
    for label in *labels
        return label if kind_of_comm(label) == kind
    nil

-- n. 14 : « Dominica celebratur suo die, iuxta rubricas. Officium et Missa
-- dominicae impeditae nec anticipantur nec resumuntur. » Un office dominical
-- (ou une commémoration du dimanche) hors du dimanche est donc une
-- anticipation ou une reprise. Aux Vêpres de la veille d'un dimanche, la
-- commémoration du dimanche suivant est légitime (nn. 104-105) : elle n'est
-- pas visée.
dimanche_jour_propre_violations = (day, port) ->
    out = {}
    return out unless port ~= nil
    return out if dow0(day) == 0
    if port.kind == "dominica"
        out[#out + 1] = {"dimanche-jour-propre", "n. 14",
            "aucun office du dimanche hors du dimanche", port.name}
    sunday = commemoration_label_of_kind port.laudes, "dominica"
    if sunday
        out[#out + 1] = {"dimanche-jour-propre", "n. 14",
            "aucune commémoraison du dimanche aux Laudes", "Laudes : #{sunday}"}
    unless dow0(add_days(day, 1)) == 0
        sunday = commemoration_label_of_kind port.vesperae, "dominica"
        if sunday
            out[#out + 1] = {"dimanche-jour-propre", "n. 14",
                "aucune commémoraison du dimanche aux Vêpres", "Vêpres : #{sunday}"}
    out

-- n. 18 : « Dominicae post Epiphaniam quae, superveniente Septuagesima,
-- impediuntur, transferuntur post dominicam XXIII post Pentecosten, hoc
-- ordine ». Le nombre de dimanches après la Pentecôte se calcule entre la
-- Pentecôte et le premier dimanche de l'Avent ; les dimanches après
-- l'Épiphanie qui n'ont pas trouvé place avant la Septuagésime occupent les
-- dernières places, dans l'ordre croissant, et le dernier est toujours celui
-- qui porte le numéro XXIV (n. 18, dernier alinéa).
ROMAN_VALUES = {I: 1, V: 5, X: 10, L: 50, C: 100, D: 500, M: 1000}
ROMAN_UNITS = {
    {1000, "M"}, {900, "CM"}, {500, "D"}, {400, "CD"}, {100, "C"},
    {90, "XC"}, {50, "L"}, {40, "XL"}, {10, "X"}, {9, "IX"}, {5, "V"},
    {4, "IV"}, {1, "I"},
}

roman_to_number = (text) ->
    total, previous = 0, 0
    for i = #text, 1, -1
        value = ROMAN_VALUES[(text\sub i, i)\upper!]
        return nil unless value
        if value < previous
            total -= value
        else
            total += value
            previous = value
    total

number_to_roman = (number) ->
    out = {}
    for pair in *ROMAN_UNITS
        while number >= pair[1]
            out[#out + 1] = pair[2]
            number -= pair[1]
    table.concat out

-- Titre d'un dimanche après la Pentecôte : « Dominica N post Pentecosten »,
-- « Dominica N post Epiphaniam » ou, à la dernière place,
-- « Dominica XXIV et Ultima post Pentecosten ». Renvoie le numéro et le
-- Temps nommé, ou nil pour tout autre titre (Trinité, par exemple).
parse_pentecost_sunday_title = (name) ->
    low = normalized name
    numeral, rest = low\match "^dominica%s+([ivxlcdm]+)%s+(.*)$"
    return nil unless numeral
    number = roman_to_number numeral
    return nil unless number
    if rest\match("^et%s+ultima%s+post%s+pentecosten") or
            rest\match "^post%s+pentecosten"
        return number, "post pentecosten"
    if rest\match "^post%s+epiphaniam"
        return number, "post epiphaniam"
    nil

-- n. 18 : le numéro attendu d'un dimanche après la Pentecôte, d'après sa
-- position (1 = premier dimanche après la Pentecôte) et le nombre total de
-- ces dimanches.
expected_pentecost_sunday = (position, count) ->
    if position == count
        return 24, "post pentecosten"
    if position >= 24
        return position - count + 7, "post epiphaniam"
    position, "post pentecosten"

pentecost_sunday_violations = (day, port) ->
    out = {}
    return out unless port ~= nil and dow0(day) == 0 and port.kind == "dominica"
    -- La Trinité (n. 77 : « dominica I post Pentecosten ») et les autres
    -- fêtes du Seigneur gardent leur titre propre : elles ne portent pas de
    -- numéro de dimanche après la Pentecôte.
    return out if is_lord_title_exception port.name
    ed = easter day.year
    pentecost = add_days ed, 49
    advent = advent_first_sunday day.year
    return out unless day.n > pentecost.n and day.n < advent.n
    count = floor((advent.n - pentecost.n) / 7) - 1
    position = floor((day.n - pentecost.n) / 7)
    return out unless position >= 1 and position <= count
    number, season = expected_pentecost_sunday position, count
    found_number, found_season = parse_pentecost_sunday_title port.name
    if found_number ~= number or found_season ~= season
        season_name = season == "post epiphaniam" and "post Epiphaniam" or "post Pentecosten"
        expected = "Dominica #{number_to_roman number} #{season_name}"
        out[#out + 1] = {"dimanche-epiphanie", "n. 18", expected, port.name}
    out

is_st_mary_saturday = (office) ->
    return false unless office ~= nil and office.name ~= nil
    is_st_mary_saturday_title normalized office.name

-- n. 78 : « In sabbatis, in quibus occurrit Officium de feria IV classis, fit
-- de sancta Maria in sabbato. » Un office de férie de IV classe ne se dit
-- jamais le samedi : c'est celui de sainte Marie, sauf si une fête, une
-- vigile ou une octave de classe supérieure l'emporte (n. 91). Réciproquement,
-- l'office de sainte Marie au sabbat ne se dit que le samedi.
--
-- n. 33 : une vigile de II ou III classe est omise si la fête qu'elle précède
-- est transférée. Pour les deux vigiles dont la fête peut l'être (S. Jean-
-- Baptiste, Ss. Pierre et Paul), sainte Marie est donc légitime quand le
-- lendemain n'est pas la fête attendue ; le titre du lendemain est lu, jamais
-- une date. Les autres vigiles (Noël, Pentecôte, Assomption, S. Laurent) ne
-- sont jamais omises : sainte Marie y est fautive.
VIGIL_FEAST_PHRASES = {}
VIGIL_FEAST_PHRASES["Vigilia Nativitatis S. Ioannis"] = "ioannis baptist"
VIGIL_FEAST_PHRASES["Vigilia Ss. Petri et Pauli"] = "petri et pauli"

sainte_marie_sabbat_violations = (day, port, port_next) ->
    out = {}
    return out unless port ~= nil
    rub = day_rubric day
    if dow0(day) == 6 and rub.kind == "feria" and rub.cls == 4
        if port.kind == "feria" and port.cls == 4 and not is_st_mary_saturday(port)
            out[#out + 1] = {"sainte-marie-sabbat", "n. 78",
                "office de sainte Marie au sabbat", port.name}
    elseif is_st_mary_saturday port
        allowed = false
        if rub.kind == "vigilia" and rub.cls ~= 1
            phrase = VIGIL_FEAST_PHRASES[rub.name]
            if phrase
                allowed = not (port_next ~= nil and port_next.name ~= nil and
                    has_phrase(normalized(port_next.name), phrase))
        unless allowed
            out[#out + 1] = {"sainte-marie-sabbat", "n. 78, 33",
                "samedi de férie de IV classe seulement",
                "#{iso day} : #{port.name}"}
    out

-- n. 68 d-e : noms des deux commémorations fixes de l'octave de Noël. fold
-- réduit « æ » à une espace : « Thomæ » devient « thom », d'où les graphies
-- fermées ; « Cantuariensis » distingue S. Thomas de Cantorbéry de S. Thomas
-- de Villanova ou de l'Apôtre. « pap » distingue S. Sylvestre Pape de
-- S. Sylvestre Abbé.
THOMAS_BECKET_PHRASES = {
    "thom cantuariensis", "thomae cantuariensis", "thomas cantuariensis",
    "thom de cantuariensis", "thomae de cantuariensis", "thomas de cantuariensis",
}
SYLVESTER_POPE_PHRASES = {
    "silvestri pap", "silvestri i pap", "silvestris pap", "silvestris i pap",
}

is_thomas_becket_commemoration = (label) ->
    has_any_phrase (normalized label), THOMAS_BECKET_PHRASES

is_sylvester_commemoration = (label) ->
    has_any_phrase (normalized label), SYLVESTER_POPE_PHRASES

-- n. 68 a-e : commémorations fixes de l'octave de Noël. Les phrases sont
-- complètes et fermées ; le n. 68 nomme les saints.
christmas_octave_commemoration = (monthday, label) ->
    low = normalized label
    if monthday == 1226
        return has_phrase low, "stephani protomartyris"
    if monthday == 1227
        return has_phrase low, "ioannis apostoli et evangelist"
    if monthday == 1228
        return has_phrase low, "ss innocentium"
    if monthday == 1229
        return is_thomas_becket_commemoration label
    if monthday == 1231
        return is_sylvester_commemoration label
    false

-- n. 69 : « De dominica infra octavam Nativitatis Domini, quae scilicet a
-- die 26 ad 31 decembris occurrit, semper fit Officium cum commemoratione
-- festi forte occurrentis, iuxta rubricas, nisi dominica incidat in festum
-- I classis : quo in casu, fit de festo cum commemoratione dominicae. »
christmas_octave_sunday_violations = (day, port) ->
    out = {}
    return out unless port ~= nil and dow0(day) == 0 and day.month == 12 and
        day.day >= 26 and day.day <= 31
    monthday = md_of day
    if port.cls == 1 and port.kind == "festum"
        -- n. 16 a et n. 112 b : une fête du Seigneur tient la place du
        -- dimanche avec tous ses droits, sans commémoration du dimanche.
        -- Le n. 69 vise la fête de I classe d'un saint ; pour une fête du
        -- Seigneur, la règle générale du n. 112 b l'emporte.
        unless is_lord_office_112 port
            unless has_commemoration_kind port.laudes, "dominica"
                out[#out + 1] = {"dimanche-octave-noel", "n. 69",
                    "commémoraison du dimanche (Laudes)", "aucune commémoration"}
            unless has_commemoration_kind port.vesperae, "dominica"
                out[#out + 1] = {"dimanche-octave-noel", "n. 69",
                    "commémoraison du dimanche (Vêpres)", "aucune commémoration"}
        return out
    -- n. 16 a : une fête du Seigneur de I ou II classe tient la place du
    -- dimanche II classe avec tous ses droits ; le dimanche n'est pas
    -- commémoré (n. 112 b, Notanda 1).
    return out if is_lord_office_112 port
    unless port.kind == "dominica"
        out[#out + 1] = {"dimanche-octave-noel", "n. 69",
            "office du dimanche dans l'octave", "#{port.name} (#{port.cls}. cl.)"}
        return out
    if port.cls ~= 2
        out[#out + 1] = {"dimanche-octave-noel", "n. 67, 69",
            "II. classis", "#{port.cls}. classis"}
    unless monthday == 1230
        found = false
        for label in *port.laudes
            if christmas_octave_commemoration monthday, label
                found = true
                break
        unless found
            out[#out + 1] = {"dimanche-octave-noel", "n. 68-69",
                "commémoraison du saint du jour (Laudes)", "aucune commémoration"}
    out

-- n. 94 : « Commemoratio die fixo statuta non transfertur vel reponitur cum
-- festo transferendo vel reponendo, sed fit suo die vel omittitur, iuxta
-- rubricas. » Le Codex ne nomme explicitement que les deux commémorations
-- fixes de l'octave de Noël (n. 68 d-e) : S. Thomas de Cantorbéry (29
-- décembre) et S. Sylvestre (31 décembre). Une telle commémoration ne peut
-- apparaître qu'à sa date ; elle n'est pas transportée avec une fête.
commemoration_fixe_violations = (day, port) ->
    out = {}
    return out unless port ~= nil
    monthday = md_of day
    if monthday == 1229 or monthday == 1231
        -- Le dimanche dans l'octave est déjà jugé par le n. 69 pour la
        -- commémoration du saint du jour : ne pas doubler la violation.
        if dow0(day) ~= 0 and port.cls ~= 1
            found = false
            for label in *port.laudes
                if monthday == 1229 and is_thomas_becket_commemoration label
                    found = true
                elseif monthday == 1231 and is_sylvester_commemoration label
                    found = true
            unless found
                saint = monthday == 1229 and "S. Thomas de Cantorbéry" or "S. Sylvestre"
                out[#out + 1] = {"commemoration-fixe", "n. 68 d-e, 94",
                    "commémoraison de #{saint} (Laudes)", "aucune commémoration"}
    else
        for hour_name, labels in pairs {Laudes: port.laudes, "Vêpres": port.vesperae}
            for label in *labels
                if is_thomas_becket_commemoration(label) or is_sylvester_commemoration(label)
                    out[#out + 1] = {"commemoration-fixe", "n. 94",
                        "la commémoration fixe reste à son jour",
                        "#{hour_name} : #{label}"}
    out

-- Tabella occurrentiae, effet 2 : « Officium de 2°, nihil de 1° ». Une fête
-- de III classe qui rencontre un dimanche de II classe est omise, et non
-- commémorée (n. 16 ; n. 111 b n'admet, en dimanche II classe, que la
-- commémoration d'une fête de II classe). Les autres cellules 2 sont déjà
-- couvertes par les nn. 111 a et 33.
occurrentia_2_violations = (port) ->
    out = {}
    return out unless port ~= nil and port.kind == "dominica" and port.cls == 2
    for entry in *commemoration_entries port, port.laudes, port.laudes_metas
        rank = rank_of entry.meta
        continue unless rank and rank >= 3 and rank < 5
        continue unless kind_of_comm(entry.label) == "sanctus"
        out[#out + 1] = {"occurrentia-2", "n. 91 Tabella 2, 111 b",
            "aucune commémoration d'une fête de III classe",
            "Laudes : #{entry.label}"}
    out

-- Tabella occurrentiae, effets 6 à 8 (et nn. 95-97) : une fête de I classe
-- impedée est transférée, jamais commémorée. Les effets 6, 7 et 8 ne
-- diffèrent que par la qualité (universelle/particulière) des deux fêtes,
-- que le HTML ne porte pas ; tous imposent la translation de la seconde. Le
-- contrôle porte sur les Laudes, où une commémoration ne peut être que
-- l'effet d'une occurrence (aux Vêpres, la commémoration du lendemain relève
-- de la concurrence, nn. 104-105).
occurrentia_8_violations = (port) ->
    out = {}
    return out unless port ~= nil and port.cls == 1
    for entry in *commemoration_entries port, port.laudes, port.laudes_metas
        rank = rank_of entry.meta
        continue unless rank and rank >= 6
        continue unless kind_of_comm(entry.label) == "sanctus"
        out[#out + 1] = {"occurrentia-8", "n. 91 Tabella 6-8, 95-97",
            "fête de I classe transférée, non commémorée",
            "Laudes : #{entry.label}"}
    out

-- n. 95 (2e alinéa) et Notanda 2 : « Si duo festa eiusdem divinae Personae aut
-- duo festa eiusdem Sancti vel Beati simul occurrunt, fit de festo quod in
-- tabella praecedentiae superiorem obtinet locum, et aliud omittitur. » Une
-- commémoration du même saint que l'office du jour est donc fautive ; le
-- même sujet se reconnaît comme au n. 112 d.


-- n. 15 (exception de l'Immaculée Conception), n. 16 a et n. 91 (Tabella
-- occurrentiae) : quand une fête de I classe, ou une fête du Seigneur de
-- II classe, tient la place d'un dimanche II classe, le dimanche est
-- commémoré aux Laudes et aux Vêpres (effet 3), sauf si la fête est du
-- Seigneur (Notanda 1 et 3 : aucune commémoration du dimanche). En dimanche
-- I classe, seule l'Immaculée Conception peut l'emporter (n. 15).
occurrence_sunday_violations = (day, port) ->
    out = {}
    return out unless port ~= nil and port.cls ~= nil and dow0(day) == 0
    lord = is_lord_office_112 port
    temporal = is_temporal_name port.name
    return out if temporal and not lord
    relevant = port.cls == 1 or (port.cls == 2 and lord)
    return out unless relevant
    scls = occurring_sunday_class day
    if md_of(day) == 1208 and not is_immaculate_conception(port)
        out[#out + 1] = {"occurrence-dimanche", "n. 15, 91",
            "In Conceptione Immaculata (I. classis)", "#{port.name} (#{port.cls}. cl.)"}
        return out
    if scls == 2
        has_laudes = has_commemoration_kind port.laudes, "dominica"
        has_vesperes = has_commemoration_kind port.vesperae, "dominica"
        if lord
            if has_laudes
                out[#out + 1] = {"occurrence-dimanche", "n. 91 Notanda 1, 112 b",
                    "aucune commémoration du dimanche (Laudes)", "Laudes : dimanche commémoré"}
            if has_vesperes
                out[#out + 1] = {"occurrence-dimanche", "n. 91 Notanda 1, 112 b",
                    "aucune commémoration du dimanche (Vêpres)", "Vêpres : dimanche commémoré"}
        else
            unless has_laudes
                out[#out + 1] = {"occurrence-dimanche", "n. 91 (effet 3), 109 a",
                    "commémoration du dimanche (Laudes)", "aucune commémoration"}
            unless has_vesperes
                out[#out + 1] = {"occurrence-dimanche", "n. 91 (effet 3), 109 a",
                    "commémoration du dimanche (Vêpres)", "aucune commémoration"}
    elseif scls == 1 and is_immaculate_conception(port)
        unless has_commemoration_kind port.laudes, "dominica"
            out[#out + 1] = {"occurrence-dimanche", "n. 15, 109 a",
                "commémoration du dimanche (Laudes)", "aucune commémoration"}
        unless has_commemoration_kind port.vesperae, "dominica"
            out[#out + 1] = {"occurrence-dimanche", "n. 15, 109 a",
                "commémoration du dimanche (Vêpres)", "aucune commémoration"}
    out

-- n. 96 a : l'Annonciation transférée après Pâques est fixée au lundi après
-- le dimanche in albis, comme dans sa propre sedes.
expected_annunciation_day = (year) ->
    ann = Date year, 3, 25
    ed = easter year
    palm = add_days ed, -7
    if ann.n >= palm.n and ann.n <= ed.n + 6
        return add_days ed, 8
    nil

-- n. 96 a-b et n. 99 : effets de la translation sur le jour d'arrivée.
translation_violations = (day, port) ->
    out = {}
    exp = expected_annunciation_day day.year
    ann = Date day.year, 3, 25
    if exp ~= nil
        if day.n == exp.n
            unless port ~= nil and is_annunciation(port) and port.cls == 1
                found = port and "#{port.name} (#{port.cls}. cl.)" or "journée absente"
                out[#out + 1] = {"translation", "n. 96 a, 99",
                    "In Annuntiatione B.M.V. (I. classis)", found}
        elseif day.n == ann.n
            if port ~= nil and is_annunciation(port)
                out[#out + 1] = {"translation", "n. 96 a",
                    "office du jour (Annonciation transférée)", port.name}
    -- n. 96 b : la Commémoration de tous les fidèles défunts qui tombe un
    -- dimanche est transférée au lundi suivant.
    if day.month == 11 and day.day == 3
        prev = add_days day, -1
        if md_of(prev) == 1102 and dow0(prev) == 0
            unless port ~= nil and is_all_souls_office(port) and port.cls == 1
                found = port and "#{port.name} (#{port.cls}. cl.)" or "journée absente"
                out[#out + 1] = {"translation", "n. 96 b, 99",
                    "Commemoratio omnium Fidelium defunctorum (I. classis)", found}
    out

-- n. 108 : aux Vêpres, seules les commémorations privilégiées sont admises ;
-- les commémorations ordinaires ne sont dues qu'aux Laudes. La classe est
-- lue (meta) ; sans classe connue, on signale un diagnostic et on ne
-- tranche pas.
commemoration_vespers_violations = (office, labels, metas) ->
    out, diags = {}, {}
    return out, diags unless office ~= nil and office.cls ~= nil
    for entry in *commemoration_entries office, labels, metas
        status = is_privileged_commemoration entry.label, office, entry.meta
        if status == false
            out[#out + 1] = {"commemoration-vespres", "n. 108",
                "aucune commémoration ordinaire aux Vêpres", "Vêpres : #{entry.label}"}
        elseif status == nil
            diags[#diags + 1] = "classe de commémoration inconnue (n. 108) : #{entry.label}"
    out, diags

-- nn. 110 a et 110 c : dans l'office de S. Pierre ou de S. Paul Apôtre,
-- l'autre Apôtre est commémoré aux Laudes et aux Vêpres ; quand la
-- commémoration d'un Apôtre est ajoutée à un autre office, l'autre suit
-- immédiatement.
inseparable_violations = (port, owner) ->
    out = {}
    other = apostle_office port.name
    return out unless other ~= nil
    found = false
    for label in *port.laudes
        found = true if apostle_of(label\sub 13) == other
    unless found
        out[#out + 1] = {"commemoration-inseparable", "n. 110 a",
            "commémoraison de S. #{other}", "Laudes : aucune commémoration"}
    vespers_apply = owner == "day"
    if owner ~= "day"
        mine = other == "Pauli" and "Petri" or "Pauli"
        for label in *port.vesperae
            vespers_apply = true if apostle_of(label\sub 13) == mine
    if vespers_apply
        found = false
        for label in *port.vesperae
            found = true if apostle_of(label\sub 13) == other
        unless found
            out[#out + 1] = {"commemoration-inseparable", "n. 110 a",
                "commémoraison de S. #{other}", "Vêpres : aucune commémoration"}
    out

-- n. 111 a : en TOUT jour liturgique de I classe, aucune commémoration
-- ordinaire ; seule une commémoration privilégiée est admise. Le Codex ne
-- distingue pas les fêtes locales : une férie de I classe, une fête
-- universelle ou une fête locale de I classe sont jugées pareillement. La
-- classe de la commémoration est lue (meta), jamais devinée.
ordinary_i_class_violations = (hours) ->
    out, diags = {}, {}
    for hour in *hours
        hname, labels, office, metas = unpack hour
        continue unless office.cls == 1
        for entry in *commemoration_entries office, labels, metas
            status = is_privileged_commemoration entry.label, office, entry.meta
            if status == false
                out[#out + 1] = {"commemoration-ordinaire-ier", "n. 111 a",
                    "aucune commémoration ordinaire", "#{hname} : #{entry.label}"}
            elseif status == nil
                diags[#diags + 1] = "classe de commémoration inconnue (n. 111 a) : #{entry.label}"
    out, diags

-- n. 112 d : un office ou une commémoration de la Sainte Vierge, d'un saint
-- ou d'un bienheureux exclut une autre commémoration invoquant la même
-- intercession. On reconnaît le même sujet par le libellé entier (à la
-- casse près) ou par un ensemble de noms propres significatifs contenu dans
-- l'autre libellé ; les mots génériques (Sancti, Martyris, Confessoris...)
-- sont ignorés.
SUBJECT_STOPWORDS = {
    "sancti", "sanctae", "sanctus", "sancta", "sancto", "beati", "beatae",
    "beatus", "beata", "martyris", "martyrum", "confessoris", "confessorum",
    "episcopi", "episcoporum", "papae", "virginis", "virginum", "abbatis",
    "abbatissae", "doctoris", "ecclesiae", "apostoli", "apostolorum",
    "evangelistae", "regis", "reginae", "matris", "sponsi", "domini",
    "nostri", "iesu", "christi", "mariae", "dei", "gloriosae",
    "immaculatae", "immaculati", "sacratissimi", "sanctissimi",
    "commemoratio", "in", "de", "et", "ac", "ex", "a", "ab", "s", "ss",
    "nativitate", "conceptione", "assumptione", "dedicatione", "festo",
    "die", "infra", "octavam", "octavae", "dominica", "feria", "sabbato",
    "vigilia", "translatione", "sanctorum", "omnium", "fidelium",
    "defunctorum", "martyris", "confessoris", "pontificis", "levitae",
}

subject_tokens = (name) ->
    set = {}
    return set unless name
    for w in fold(name)\gmatch "%a+"
        continue if #w < 2
        continue if SUBJECT_STOPWORDS[w]
        set[w] = true
    set

same_subject = (first, second) ->
    return false unless first and second
    a, b = fold(first), fold(second)
    return true if a ~= "" and a == b
    ta, tb = subject_tokens(first), subject_tokens(second)
    na, nb = 0, 0
    for _ in pairs ta
        na += 1
    for _ in pairs tb
        nb += 1
    return false if na < 2 or nb < 2
    subset = (x, y) ->
        for k in pairs x
            return false unless y[k]
        true
    subset(ta, tb) or subset(tb, ta)

-- n. 95 (2e alinéa) et Notanda 2 : « Si duo festa eiusdem divinae Personae aut
-- duo festa eiusdem Sancti vel Beati simul occurrunt, fit de festo quod in
-- tabella praecedentiae superiorem obtinet locum, et aliud omittitur. » Une
-- commémoration du même saint que l'office du jour est donc fautive ; le
-- même sujet se reconnaît comme au n. 112 d.
same_subject_feast_violations = (office, labels) ->
    out = {}
    return out unless office ~= nil
    for label in *commemorations office, labels
        if office.name and same_subject office.name, label
            out[#out + 1] = {"fete-meme-sujet", "n. 95, Notanda 2",
                "l'autre fête du même saint est omise", label}
    out

check_112d = (office, labels) ->
    out = {}
    real = commemorations office, labels
    for i = 1, #real
        for j = i + 1, #real
            if same_subject(real[i], real[j])
                out[#out + 1] = {"commemoration-doublon", "n. 112 d",
                    "commémorations de sujets distincts", "#{real[i]} = #{real[j]}"}
    out


-- ---------------------------------------------------------------------------
-- Contrôles de structure des Heures (nn. 27, 34, 79, 115, 138, 158-260)
-- ---------------------------------------------------------------------------

time_flags = (day) ->
    year = day.year
    ed = easter year
    advent = advent_first_sunday year
    ash = add_days ed, -46
    pentecost = add_days ed, 49
    n = day.n
    {
        advent: n >= advent.n and n <= Date(year, 12, 24).n
        christmas: (day.month == 12 and day.day >= 25) or
            (day.month == 1 and day.day <= 13)
        septuagesima: n >= ed.n - 63 and n < ash.n
        lent: n >= ash.n and n <= ed.n - 1
        passion: n >= ed.n - 14 and n <= ed.n - 1
        paschal: n >= ed.n and n <= pentecost.n + 6
        per_annum: (n >= Date(year, 1, 14).n and n < ed.n - 63) or
            (n >= add_days(ed, 56).n and n < advent.n)
    }

-- n. 185, 190, 240, 243 : du Matin de la férie V in Cena Domini à None du
-- samedi in albis inclus (Triduum et octave de Pâques).
easter_omission = (day) ->
    ed = easter day.year
    day.n >= ed.n - 3 and day.n <= ed.n + 6

-- n. 161 b et 173 : les trois jours du Triduum.
is_triduum = (day, rub) ->
    rub.rank == R_TRIDUUM

is_defunctorum = (port, rub) ->
    port.kind == "defunctorum" or rub.kind == "defunctorum"

-- Heure à laquelle appartient un office : le samedi, Vêpres et Complies sont
-- déjà au dimanche (n. 27) ; une fête de I classe ouvre son office aux Ires
-- Vêpres (nn. 13, 37) ; le Triduum garde ses heures propres (n. 173).
-- Le lendemain a des Ires Vêpres si c'est un dimanche (n. 13), une fête de
-- I classe (n. 37 a) ou le jour octave de Noël (n. 67). On lit l'office
-- rendu, pour ne pas dépendre d'un calendrier calculé qui ignore une fête
-- fixe (par ex. S. Joseph un 1er mai, vigilie d'Ascension dans le comput).
next_has_first_vespers = (day, rub, port) ->
    return true if dow0(day) == 0
    return false unless port
    return true if port.kind == "festum" and port.cls == 1
    return true if port.kind == "octava" and rub.name == "Dies octavus Nativitatis"
    false

hour_owner = (hora, day, rub, owner, rub_next, port_next) ->
    return day if rub.rank == R_TRIDUUM
    if hora == "Vespera"
        return owner == "next" and add_days(day, 1) or day
    if hora == "Completorium"
        return add_days(day, 1) if rub_next and
            next_has_first_vespers(add_days(day, 1), rub_next, port_next)
        return day
    day

-- Le titre des Vêpres tranche l'office célébré quand les Ires Vêpres du
-- lendemain sont certaines (par ex. S. Joseph le 30 avril).
effective_vespers_owner = (port, port_next, owner) ->
    return owner unless port_next
    if port.vespers_name
        v = fold port.vespers_name
        if port_next.name and v == fold(port_next.name) and
                not (port.name and v == fold(port.name))
            return "next"
        if port.name and v == fold(port.name)
            return "day"
    owner

owner_kind = (owner_day, day, port, port_next) ->
    return port.kind if owner_day.n == day.n
    port_next and port_next.kind or nil

-- n. 27 : l'office d'une férie va du Matin à après Complies ; le samedi,
-- sauf le samedi saint, il s'arrête après None (Complies du dimanche).
-- n. 79 : même extension pour l'office de sainte Marie au sabbat.
-- n. 34 : l'office d'une vigile s'arrête quand commence celui de la fête
-- suivante (Ires Vêpres si elle en a, sinon Matines du lendemain).
extension_violations = (prop, article, day, rub, port, rub_next, port_next) ->
    return {} unless port_next
    info = port.hours and port.hours.Completorium
    return {} unless info and info.rendered
    expected_next = next_has_first_vespers add_days(day, 1), rub_next, port_next
    got = port.compline_name
    if expected_next
        want = port_next.name
        if want and got ~= want
            return {{prop, article, "Complies du jour suivant (#{want})",
                got or "aucun titre"}}
    elseif got and got ~= port.name
        return {{prop, article, "Complies du jour (#{port.name})", got}}
    {}

-- nn. 237-239, avec les applications des nn. 166 c, 167 c, 169 a et 171 a.
te_deum_expected = (day, rub, port) ->
    return false if is_defunctorum port, rub
    return true if port.kind == "festum"
    if port.kind == "vigilia"
        n = normalized port.name
        return true if has_phrase n, "vigilia ascensionis"
        return true if has_phrase n, "vigilia pentecostes"
        return false
    t = time_flags day
    return true if port.kind == "octava"
    if port.kind == "dominica"
        return true if t.christmas
        return false if t.advent or t.septuagesima or t.lent or t.passion
        return true
    if port.kind == "feria"
        return true if is_st_mary_saturday_title normalized port.name
        return false if t.advent or t.septuagesima or t.lent or t.passion
        return false if t.per_annum
        return true if t.christmas or t.paschal
        return false
    true

te_deum_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    want = te_deum_expected day, rub, port
    return {} if m.te_deum == want
    {{"te-deum", "n. 237-239",
      want and "Te Deum" or "Te Deum omis",
      want and "omis" or "présent"}}

-- nn. 161-163, 175, 211 : nombre de nocturnes, de psaumes et de leçons.
matins_expected = (day, rub, port) ->
    ed = easter day.year
    pentecost = add_days ed, 49
    n = day.n
    return {3, 9, 9} if is_defunctorum port, rub
    return {3, 9, 9} if rub.rank == R_TRIDUUM
    return {3, 9, 9} if rub.name == "Dies octavus Nativitatis"
    cls = effective_class rub, port
    if (port.kind == "festum" or rub.kind == "festum") and cls and cls <= 2
        return {3, 9, 9}
    if (n >= ed.n and n <= ed.n + 6) or
            (n >= pentecost.n and n <= pentecost.n + 6)
        return {1, 3, 3}
    {1, 9, 3}

matins_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    want = matins_expected day, rub, port
    if m.nocturnes == want[1] and m.psalms == want[2] and m.lessons == want[3]
        return {}
    expected = "#{want[1]} nocturne(s), #{want[2]} psaume(s), #{want[3]} leçon(s)"
    found = "#{m.nocturnes} nocturne(s), #{m.psalms} psaume(s), #{m.lessons} leçon(s)"
    {{"nocturnes-et-lecons", "n. 161-163, 175, 211", expected, found}}

-- n. 182 : invitatoire au début du Matin de chaque office, sauf Triduum et
-- Épiphanie.
invitatory_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    want = rub.rank ~= R_TRIDUUM and rub.name ~= "Epiphania"
    return {} if m.invitatory == want
    {{"invitatoire", "n. 182-184",
      want and "invitatoire" or "invitatoire omis",
      want and "omis" or "présent"}}

-- n. 185 : hymne à chaque Heure, sauf au Matin de l'Épiphanie, du Matin de
-- la férie V in Cena Domini à None du samedi in albis, et dans l'office des
-- défunts.
hymn_violations = (day, rub, port, rub_next, port_next, owner) ->
    out = {}
    for hora in *HOURS
        info = port.hours[hora]
        continue unless info and info.rendered
        owner_day = hour_owner hora, day, rub, owner, rub_next, port_next
        kind = owner_kind owner_day, day, port, port_next
        continue if kind == nil
        omit = kind == "defunctorum" or easter_omission(owner_day)
        if hora == "Matutinum" and owner_day.n == day.n and
                rub.name == "Epiphania"
            omit = true
        if info.hymn == omit
            out[#out + 1] = {"hymnes", "n. 185-186",
                omit and "aucun hymne" or "hymne", "#{hora} : " ..
                (info.hymn and "hymne présent" or "aucun hymne")}
    out

-- n. 240 : capitule à toutes les Heures sauf Matines ; omis du Laudes de la
-- férie V in Cena Domini à None du samedi in albis, et dans l'office des
-- défunts.
capitulum_violations = (day, rub, port, rub_next, port_next, owner) ->
    out = {}
    for hora in *HOURS
        continue if hora == "Matutinum"
        info = port.hours[hora]
        continue unless info and info.rendered
        owner_day = hour_owner hora, day, rub, owner, rub_next, port_next
        kind = owner_kind owner_day, day, port, port_next
        continue if kind == nil
        omit = kind == "defunctorum" or easter_omission(owner_day)
        if info.capitulum == omit
            out[#out + 1] = {"capitules", "n. 240-241",
                omit and "aucun capitule" or "capitule", "#{hora} : " ..
                (info.capitulum and "capitule présent" or "aucun capitule")}
    out

-- n. 243 : répons bref aux Heures mineures et à Complies, omis dans les
-- mêmes cas que le capitule.
brief_responsory_violations = (day, rub, port, rub_next, port_next, owner) ->
    out = {}
    for hora in *{"Prima", "Tertia", "Sexta", "Nona", "Completorium"}
        info = port.hours[hora]
        continue unless info and info.rendered
        owner_day = hour_owner hora, day, rub, owner, rub_next, port_next
        kind = owner_kind owner_day, day, port, port_next
        continue if kind == nil
        omit = kind == "defunctorum" or easter_omission(owner_day)
        if info.brief_responsory == omit
            out[#out + 1] = {"capitules", "n. 243",
                omit and "aucun répons bref" or "répons bref", "#{hora} : " ..
                (info.brief_responsory and "répons présent" or "aucun répons")}
    out

-- n. 190 : antiennes aux Heures mineures et à Complies ; omises au Triduum
-- et dans l'office des défunts (dans l'octave de Pâques, le port et DO n'en
-- laissent qu'une, sans répétition : ce détail n'est pas jugé).
antiphon_violations = (day, rub, port, rub_next, port_next, owner) ->
    out = {}
    for hora in *{"Prima", "Tertia", "Sexta", "Nona", "Completorium"}
        info = port.hours[hora]
        continue unless info and info.rendered
        owner_day = hour_owner hora, day, rub, owner, rub_next, port_next
        kind = owner_kind owner_day, day, port, port_next
        continue if kind == nil
        omit = kind == "defunctorum" or is_triduum(owner_day, rub)
        present = info.antiphons > 0
        if present == omit
            out[#out + 1] = {"antiennes-heures", "n. 190-191",
                omit and "aucune antienne" or "antienne", "#{hora} : " ..
                (present and "antienne présente" or "aucune antienne")}
    out

-- n. 200 : Benedictus aux Laudes, Magnificat aux Vêpres, Nunc dimittis à
-- Complies, à leur place. L'office des défunts et le Triduum suivent leurs
-- rubriques propres (n. 173).
canticle_violations = (day, rub, port) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    checks = {
        {"Laudes", "benedictus", "Canticum: Benedictus"},
        {"Vespera", "magnificat", "Canticum: Magnificat"},
        {"Completorium", "nunc_dimittis", "Canticum: Nunc dimittis"},
    }
    for entry in *checks
        hora, field, label = entry[1], entry[2], entry[3]
        info = port.hours[hora]
        continue unless info and info.rendered
        unless info[field]
            out[#out + 1] = {"cantiques", "n. 200", label,
                "#{hora} : absent"}
    out

-- n. 203 : le Symbole athanasien se dit seulement à Prime, le jour de la
-- Trinité.
symbol_violations = (day, port) ->
    ed = easter day.year
    trinity = day.n == ed.n + 56
    out = {}
    for hora in *HOURS
        info = port.hours[hora]
        continue unless info and info.rendered
        want = trinity and hora == "Prima"
        if info.symbol ~= want
            out[#out + 1] = {"symbole-athanase", "n. 203",
                want and "Symbole athanasien" or "aucun Symbole",
                "#{hora} : " .. (info.symbol and "Symbole présent" or "absent")}
    out

-- n. 208 : absolution et bénédictions avant les leçons de chaque nocturne ;
-- omises au Triduum et dans l'office des défunts.
absolution_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    want = 0
    if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
        want = 0
    else
        want = matins_expected(day, rub, port)[1]
    return {} if m.absolutions == want
    {{"absolutions", "n. 208-210", "#{want} absolution(s)",
      "#{m.absolutions} absolution(s)"}}

-- n. 216 : « Tu autem » à la fin de chaque leçon ; omis au Triduum et dans
-- l'office des défunts.
tu_autem_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    want = 0
    if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
        want = 0
    else
        want = matins_expected(day, rub, port)[3]
    return {} if m.tu_autem == want
    {{"tu-autem", "n. 216", "#{want} conclusion(s) de leçon",
      "#{m.tu_autem} conclusion(s) de leçon"}}

-- n. 226 : un répons après chaque leçon, sauf après la dernière quand le
-- Te Deum est chanté.
responsory_violations = (day, rub, port) ->
    m = port.matins
    return {} unless m and m.rendered
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    return {} if m.lessons == 0
    out = {}
    for i = 1, m.lessons
        want = i < m.lessons or not m.te_deum
        got = m.responsories[i] or false
        if got ~= want
            out[#out + 1] = {"repons-lecons", "n. 226",
                want and "répons après la leçon #{i}" or "aucun répons après la leçon #{i}",
                got and "répons présent" or "aucun répons"}
    out

-- nn. 246 et 248 : oraison à la fin de chaque Heure (sauf Matines joint aux
-- Laudes), et oraison des Laudes pour les Heures mineures et les Vêpres ;
-- les féries de Carême et de la Passion ont aux Vêpres une oraison propre.
ORATION_HOURS = {"Laudes", "Prima", "Tertia", "Sexta", "Nona", "Vespera",
                 "Completorium"}

oration_violations = (day, rub, port, rub_next, port_next, owner) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    for hora in *ORATION_HOURS
        info = port.hours[hora]
        continue unless info and info.rendered
        unless info.oration
            out[#out + 1] = {"oraisons-heures", "n. 246",
                "oraison à la fin de l'heure", "#{hora} : aucune oraison"}
    lbody = port.hours.Laudes and port.hours.Laudes.oration_body
    if lbody and lbody ~= ""
        for hora in *{"Tertia", "Sexta", "Nona"}
            info = port.hours[hora]
            continue unless info and info.rendered
            continue unless info.oration_body and info.oration_body ~= ""
            if info.oration_body ~= lbody
                out[#out + 1] = {"oraisons-heures", "n. 248",
                    "oraison des Laudes", "#{hora} : oraison différente"}
        vinfo = port.hours.Vespera
        if vinfo and vinfo.rendered and vinfo.oration_body and
                vinfo.oration_body ~= "" and owner ~= "?"
            want = nil
            if owner == "next" and port_next
                want = port_next.hours and port_next.hours.Laudes and
                    port_next.hours.Laudes.oration_body
            else
                t = time_flags day
                if not (port.kind == "feria" and (t.lent or t.passion))
                    want = lbody
            if want and want ~= "" and vinfo.oration_body ~= want
                out[#out + 1] = {"oraisons-heures", "n. 248",
                    "oraison des Laudes", "Vêpres : oraison différente"}
    out

-- n. 251 : les commémorations se placent après l'oraison de l'office du jour.
commemoration_placement_violations = (port) ->
    out = {}
    for hora in *{"Laudes", "Vespera"}
        info = port.hours[hora]
        continue unless info and info.rendered
        if info.commemorations > 0 and not info.commemoration_after_oration
            out[#out + 1] = {"commemorations-placement", "n. 251-252",
                "commémoraisons après l'oraison du jour",
                "#{hora} : commémoraison avant l'oraison"}
    out

-- n. 260 : préces seulement dans les offices du Temps, aux Laudes et Vêpres
-- des mercredis et vendredis de l'Avent, du Carême et de la Passion, aux
-- mercredis et vendredis des Quatre-Temps de septembre, et aux Laudes des
-- samedis des Quatre-Temps (sauf samedi dans l'octave de la Pentecôte).
preces_expected = (date, rub, office_kind, hora) ->
    return false unless office_kind == "feria" and rub.kind == "feria"
    w = dow0 date
    t = time_flags date
    name = normalized rub.name
    if w == 6
        return hora == "Laudes" and has_phrase name, "quatuor tempora"
    unless w == 3 or w == 5
        return false
    return true if t.advent or t.lent or t.passion
    has_phrase name, "quatuor tempora septembris"

preces_violations = (day, rub, port, owner) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    l = port.hours.Laudes
    if l and l.rendered
        want = preces_expected day, rub, port.kind, "Laudes"
        if l.preces ~= want
            out[#out + 1] = {"preces", "n. 260",
                want and "préces" or "aucune préce",
                "Laudes : " .. (l.preces and "préces" or "aucune préce")}
    return out if owner == "?"
    v = port.hours.Vespera
    if v and v.rendered
        want = false
        if owner == "day"
            want = preces_expected day, rub, port.kind, "Vespera"
        if v.preces ~= want
            out[#out + 1] = {"preces", "n. 260",
                want and "préces" or "aucune préce",
                "Vêpres : " .. (v.preces and "préces" or "aucune préce")}
    out

-- n. 178 : chaque Heure commence par le verset prescrit ; le Triduum,
-- l'office des défunts et le Matin de l'Épiphanie suivent leur propre
-- ordonnance (n. 180).
incipit_violations = (day, rub, port) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    for hora in *HOURS
        info = port.hours[hora]
        continue unless info and info.rendered
        continue if hora == "Matutinum" and rub.name == "Epiphania"
        want = if hora == "Matutinum"
            "domine labia mea aperies"
        elseif hora == "Completorium"
            "iube domine benedicere"
        else
            "deus in adiutorium meum intende"
        unless info.incipit and has_phrase info.incipit, want
            out[#out + 1] = {"initium-horarum", "n. 178",
                "« #{want} »", "#{hora} : " ..
                (info.incipit or "aucun incipit")}
    out

-- n. 179 : chaque Heure s'achève par la formule prescrite.
ending_violations = (day, rub, port) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    for hora in *HOURS
        info = port.hours[hora]
        continue unless info and info.rendered
        ok = nil
        want = nil
        if hora == "Prima"
            ok = info.ending_prima
            want = "Dóminus nos benedícat"
        elseif hora == "Completorium"
            ok = info.ending_compline
            want = "Benedícat et custódiat"
        else
            ok = info.ending_fidelium
            want = "Fidélium ánimæ"
        unless ok
            out[#out + 1] = {"finis-horarum", "n. 179", want,
                "#{hora} : formule absente"}
    out

-- n. 181 : le cours quotidien se conclut, après Complies, par l'antienne de
-- la Bienheureuse Vierge avec son verset et son oraison, puis Divinum
-- auxilium ; hors Triduum et office des défunts.
final_antiphon_violations = (day, rub, port) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    info = port.hours.Completorium
    return {} unless info and info.rendered
    out = {}
    unless info.final_antiphon
        out[#out + 1] = {"antienne-finale", "n. 181",
            "antienne finale B.M.V.", "absente"}
    unless info.divine_auxilium
        out[#out + 1] = {"antienne-finale", "n. 181",
            "Divínum auxílium", "absent"}
    out

-- n. 138 : les huit Heures canoniques sont présentes.
heures_present_violations = (root) ->
    out = {}
    present = 0
    files = {}
    for hora in *HOURS
        f = io.open "#{root}/#{hora}.html", "r"
        if f
            s = f\read "*a"
            f\close!
            present += 1
            files[hora] = s
        else
            files[hora] = false
    -- Journée entièrement absente : le diagnostic « journée absente » suffit.
    return out if present == 0
    for hora in *HOURS
        s = files[hora]
        if s == false
            out[#out + 1] = {"heures-canoniques", "n. 138",
                "les huit Heures canoniques", "#{hora} absente"}
        elseif s == nil or s == ""
            out[#out + 1] = {"heures-canoniques", "n. 138",
                "les huit Heures canoniques", "#{hora} vide"}
    out

-- n. 115 : l'oraison du jour se conclut par la formule du Codex. Sont
-- exceptées l'oraison d'un Apôtre unie à celle de l'autre Apôtre sous une
-- seule conclusion (n. 110 c), et les offices à rubriques propres (n. 173).
conclusion_violations = (day, rub, port) ->
    return {} if is_defunctorum(port, rub) or rub.rank == R_TRIDUUM
    out = {}
    for hora in *{"Laudes", "Vespera"}
        info = port.hours[hora]
        continue unless info and info.rendered
        par = info.oration_paragraph
        continue unless par
        ok = has_phrase(par, "in unitate") and
            has_phrase(par, "spiritus sancti") and
            has_folded(par, "per ómnia sǽcula sæculórum")
        continue if ok
        continue if apostle_office port.name
        out[#out + 1] = {"conclusion-oraisons", "n. 115",
            "conclusion de l'oraison du jour", "#{hora} : conclusion absente ou inhabituelle"}
    out

-- Regroupe tous les contrôles structurels (nn. 27, 34, 79, 115, 158-260)
-- pour que check_day ne référence qu'une seule fonction : le chunk principal
-- dépasse sinon la limite de 60 upvalues de LuaJIT.
structure_violations = (day, rub, port, rub_next, port_next, owner) ->
    out = {}
    add = (list) ->
        for v in *list
            out[#out + 1] = v
    if rub.kind == "feria" and port.kind == "feria" and
            not is_st_mary_saturday_title normalized port.name
        add extension_violations "extension-ferie", "n. 27",
            day, rub, port, rub_next, port_next
    if rub.kind == "vigilia" and port.kind == "vigilia"
        add extension_violations "extension-vigile", "n. 34",
            day, rub, port, rub_next, port_next
    if is_st_mary_saturday_title normalized port.name
        add extension_violations "extension-sainte-marie", "n. 79",
            day, rub, port, rub_next, port_next
    add matins_violations day, rub, port
    add te_deum_violations day, rub, port
    add invitatory_violations day, rub, port
    add hymn_violations day, rub, port, rub_next, port_next, owner
    add capitulum_violations day, rub, port, rub_next, port_next, owner
    add brief_responsory_violations day, rub, port, rub_next, port_next, owner
    add antiphon_violations day, rub, port, rub_next, port_next, owner
    add canticle_violations day, rub, port
    add symbol_violations day, port
    add absolution_violations day, rub, port
    add tu_autem_violations day, rub, port
    add responsory_violations day, rub, port
    add oration_violations day, rub, port, rub_next, port_next, owner
    add commemoration_placement_violations port
    add preces_violations day, rub, port, owner
    add incipit_violations day, rub, port
    add ending_violations day, rub, port
    add final_antiphon_violations day, rub, port
    add conclusion_violations day, rub, port
    out


check_day = (run, day) ->
    out, diag = {}, {}
    rub = day_rubric day
    port = run.port day
    next_day = add_days day, 1
    rub_next = day_rubric next_day
    port_next = run.port next_day

    -- n. 138 : présence des huit Heures canoniques (indépendante du titre).
    for v in *heures_present_violations "#{run.root}/#{iso day}"
        out[#out + 1] = Violation day, v[1], v[2], v[3], v[4]

    if port == nil
        diag[#diag + 1] = "#{iso day}  journée absente de la sortie"
        return out, diag
    if port.cls == nil or not port.name
        diag[#diag + 1] = "#{iso day}  titre d'office introuvable"
        return out, diag

    add = (prop, article, expected, found) ->
        out[#out + 1] = Violation day, prop, article, expected, found

    owner = vespers_owner port, rub_next, port_next
    sowner = effective_vespers_owner port, port_next, owner
    voffice = port
    if owner == "next"
        voffice = port_next
    elseif owner == "?"
        voffice = nil
        diag[#diag + 1] = "#{iso day}  office des Vêpres indéterminé"

    hours = {{"Laudes", port.laudes, port, port.laudes_metas}}
    if voffice ~= nil
        hours[#hours + 1] = {"Vêpres", port.vesperae, voffice, port.vesperae_metas}

    -- 1. Classe du jour temporel — nn. 11-12 (dimanches), 22-26 (féries),
    -- 30-32 (vigiles), 66-67 (octaves).
    unless port.kind == "defunctorum" or rub.kind == "defunctorum" or
            (rub.kind == "vigilia" and port.kind ~= "vigilia")
        if TEMPORAL[port.kind] and TEMPORAL[rub.kind]
            if not compatible_kinds port.kind, rub.kind
                add "classe-temporelle", "n. 11-12, 22-26, 30-32, 66-67",
                    "#{rub.name} (#{rub.cls}. cl.)", "#{port.name} (#{port.cls}. cl., #{port.kind})"
            elseif port.cls ~= rub.cls
                add "classe-temporelle", "n. 11-12, 22-26, 30-32, 66-67",
                    "#{rub.cls}. classis", "#{port.cls}. classis"

    -- 2. Dimanche de I classe — n. 15 (seule exception en occurrence :
    -- l'Immaculée Conception, contrôlée avec l'occurrence dominicale).
    if rub.kind == "dominica" and rub.cls == 1 and port.kind ~= "dominica"
        add "dimanche-ier", "n. 15", "office du dimanche", port.name

    -- 3. Dimanche de II classe — n. 16 (une fête du Seigneur de I ou II
    -- classe tient la place du dimanche, n. 16 a et Notanda 1).
    if rub.kind == "dominica" and rub.cls == 2 and port.kind ~= "dominica"
        if port.cls ~= 1 and not (port.cls == 2 and is_dominical port.name)
            add "dimanche-iie", "n. 16-17", "office du dimanche (ou fête du Seigneur)",
                "#{port.name} (#{port.cls}. cl.)"

    -- 4. Nombre de commémoraisons — nn. 111, 114.
    for hour in *hours
        hname, labels, office = unpack hour
        continue if office.cls == nil
        real = commemorations office, labels
        limit = max_commemorations office.cls
        if #real > limit
            add "nb-commemorations", "n. 111, 114", "au plus #{limit} (#{office.cls}. cl.)",
                "#{hname} : #{#real} (#{table.concat real, ' ; '})"

    -- 5. Férie de IV classe jamais commémorée — n. 26.
    if rub.kind == "feria" and rub.cls == 4
        for t in *{{"Laudes", port.laudes}, {"Vêpres", port.vesperae}}
            for label in *t[2]
                if kind_of_comm(label) == "feria"
                    add "commemoration-iv", "n. 26", "aucune commémoraison", "#{t[1]} : #{label}"

    -- 6. Commémoraisons de vigiles — nn. 30 (vigile de I classe), 33
    -- (vigile II/III omise le dimanche ou en fête de I classe).
    for hour in *hours
        hname, labels, office = unpack hour
        for label in *labels
            continue unless kind_of_comm(label) == "vigilia"
            if office.kind == "vigilia" and office.cls == 1
                add "commemoration-vigile", "n. 30", "aucune commémoraison", "#{hname} : #{label}"
            elseif rub.kind == "dominica" or rub.cls == 1 or port.cls == 1
                add "commemoration-vigile", "n. 33",
                    "vigile omise (dimanche ou fête de I classe)", "#{hname} : #{label}"

    -- 7. Un office de Temporel exclut une commémoraison de Temporel — n. 112 c.
    for hour in *hours
        hname, labels, office = unpack hour
        continue unless TEMPORAL[office.kind]
        for label in *labels
            if TEMPORAL[kind_of_comm(label)]
                add "commemoration-tempore", "n. 112 c",
                    "aucune commémoraison de Temporel", "#{hname} : #{label}"

    -- 8. Commémoraison de Temporel en premier — n. 113.
    for hour in *hours
        hname, labels, office = unpack hour
        real = commemorations office, labels
        kinds = {}
        for label in *real
            kinds[#kinds + 1] = kind_of_comm label
        first_saint = nil
        for i, k in ipairs kinds
            if k == "sanctus"
                first_saint = i
                break
        if first_saint
            for i, k in ipairs kinds
                if TEMPORAL[k] and i > first_saint
                    add "ordre-commemorations", "n. 113", "commémoraison de Temporel en premier",
                        "#{hname} : #{real[i]} après #{real[first_saint]}"

    -- 9. Fériés de I classe — n. 23.
    if rub.kind == "feria" and rub.cls == 1
        if port.kind ~= "feria"
            add "feries-ier", "n. 23", "férie de I classe (#{rub.name})", port.name
        elseif port.cls ~= 1
            add "feries-ier", "n. 23", "I. classis", "#{port.cls}. classis"

    -- 10. Octaves — nn. 66-69.
    if md_of(day) == 1225 or md_of(day) == 1224
        if port.cls ~= 1
            add "octaves", "n. 66-67", "I. classis", "#{port.cls}. classis"
    if day.month == 12 and day.day >= 26 and day.day <= 31 and dow0(day) ~= 0
        allowed = day.day <= 28 and {[1]: true, [2]: true} or {[2]: true}
        if not allowed[port.cls]
            add "octaves", "n. 67-68", "II. classis", "#{port.cls}. classis"
        elseif port.kind ~= "octava" and port.kind ~= "festum"
            add "octaves", "n. 67", "jour dans l'octave", port.name
    if md_of(day) == 101 and port.cls ~= 1
        add "octaves", "n. 67", "I. classis", "#{port.cls}. classis"
    if rub.kind == "octava" and day.month ~= 12
        if port.cls ~= 1
            add "octaves", "n. 66", "I. classis", "#{port.cls}. classis"
        elseif port.kind ~= "feria" and port.kind ~= "octava"
            add "octaves", "n. 66", "jour dans l'octave", port.name

    -- 11. Concurrence des Vêpres — nn. 103-105.
    expected = expected_vespers_owner day, rub, rub_next, port_next, port
    if rub.kind == "defunctorum" or port.kind == "defunctorum"
        if has_first_vespers(rub_next, port_next) or owner == "next"
            diag[#diag + 1] = "#{iso day}  concurrence de l'office des défunts indécise (n. 173)"
    elseif owner ~= "?" and owner ~= expected
        wanted = expected == "next" and "Ires Vêpres du jour suivant" or "secondes Vêpres du jour"
        found = owner == "next" and "Ires Vêpres du jour suivant" or "secondes Vêpres du jour"
        add "concurrence", "n. 104-105", wanted, found
    elseif owner == expected and owner == "day" and voffice ~= nil
        ok = has_first_vespers rub_next, port_next
        -- n. 105 : à classe égale, commémoration du suivant. n. 104 et 109 a :
        -- quand le jour courant de I classe l'emporte sur un dimanche II
        -- classe, la commémoration privilégiée du dimanche est également due.
        ok = ok and (
            effective_class(rub, port) == effective_class(rub_next, port_next) or
            (effective_class(rub, port) == 1 and rub_next.kind == "dominica"))
        ok = ok and not (TEMPORAL[rub.kind] and TEMPORAL[rub_next.kind])
        ok = ok and not (rub.kind == "dominica" and is_lord_office port_next)
        ok = ok and not (rub_next.kind == "dominica" and is_lord_office port)
        -- n. 112 a-b / Notanda 3 : pas de commémoraison entre deux fêtes du
        -- Seigneur, ni entre le dimanche et une fête du Seigneur.
        ok = ok and not no_commemoration_112(port, port_next)
        ok = ok and not commemorates port.vesperae, port_next, voffice
        if ok
            add "concurrence", "n. 104-105, 109 a", "commémoraison du jour suivant", "aucune commémoraison"
    elseif owner == expected and owner == "next" and voffice ~= nil
        ok = commemoration_due_at_first_vespers(rub, port) and dow0(day) ~= 6
        ok = ok and not (TEMPORAL[rub.kind] and TEMPORAL[voffice.kind])
        -- n. 112 a-b / Notanda 3, dans le sens « Ires Vêpres du suivant » :
        -- une fête du Seigneur n'est jamais commémorée aux Vêpres d'une
        -- autre fête du Seigneur, ni le dimanche à celles d'une fête du
        -- Seigneur, ni l'inverse.
        ok = ok and not no_commemoration_112(port, port_next)
        ok = ok and #commemorations(voffice, port.vesperae) == 0
        if ok
            add "concurrence", "n. 104, 108-109", "commémoraison du jour", "aucune commémoraison"

    -- 12. Préséance due aux fériés et aux vigiles — nn. 24-25, 30-33, 91.
    if port.kind == "festum"
        if rub.kind == "feria" and rub.rank == R_FERIA_III and port.cls >= 3
            add "precedence-feria", "n. 25 a", "férie de Carême (III. cl.)",
                "#{port.name} (#{port.cls}. cl.)"
        elseif rub.kind == "feria" and rub.cls == 2 and port.cls >= 3
            add "precedence-feria", "n. 24 a, 91", "férie de II. cl.",
                "#{port.name} (#{port.cls}. cl.)"
    if rub.kind == "vigilia" and port.kind ~= "vigilia" and not vigil_omitted(day, rub)
        if rub.cls == 1
            add "precedence-feria", "n. 30", "vigile de I classe", port.name
        elseif rub.cls == 2 and port.cls >= 3
            add "precedence-feria", "n. 31", "vigile de II classe",
                "#{port.name} (#{port.cls}. cl.)"
        elseif rub.cls == 3 and port.cls >= 4
            add "precedence-feria", "n. 32", "vigile de III classe",
                "#{port.name} (#{port.cls}. cl.)"

    -- 13. Fêtes de I classe fixées par la table — n. 91.
    table_feasts = {[1225]: true, [106]: true, [1208]: true, [815]: true, [1101]: true}
    ed = easter run.year
    movable = {}
    for off in *{0, 39, 49, 56, 60, 68}
        movable[add_days(ed, off).n] = true
    movable[last_sunday_of_october(run.year).n] = true
    is_table_feast = table_feasts[md_of(day)] or movable[day.n]
    is_all_souls = md_of(day) == 1102 and rub.kind == "defunctorum"
    if (is_table_feast or is_all_souls) and port.cls ~= 1
        add "fetes-table", "n. 91", "I. classis", "#{port.name} (#{port.cls}. cl.)"
    if md_of(day) == 1102 and rub.kind == "dominica" and port.kind ~= "dominica"
        add "fetes-table", "n. 91, 8", "office du dimanche", port.name

    -- 14. Exclusions dimanche / fêtes du Seigneur — n. 112 a-b.
    for hour in *hours
        hname, labels, office = unpack hour
        for label in *commemorations office, labels
            kind = kind_of_comm label
            if office.kind == "dominica" and kind == "sanctus" and is_dominical label
                add "commemoration-personne", "n. 112 b",
                    "aucune commémoraison d'une fête du Seigneur", "#{hname} : #{label}"
            elseif is_lord_office(office) and kind == "dominica"
                add "commemoration-personne", "n. 112 b",
                    "aucune commémoraison du dimanche", "#{hname} : #{label}"
            elseif is_lord_office(office) and kind == "sanctus" and is_dominical label
                add "commemoration-personne", "n. 112 a",
                    "aucune commémoraison d'un autre mystère du Seigneur", "#{hname} : #{label}"

    -- 15. Occurrence d'une fête de I classe (ou d'une fête du Seigneur de
    -- II classe) un dimanche — nn. 15-16, n. 91 Tabella occurrentiae et
    -- Notanda 1.
    for v in *occurrence_sunday_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 16. Translation de l'Annonciation après Pâques et de la Commémoration
    -- des fidèles défunts depuis un dimanche — nn. 96 a-b, 99.
    for v in *translation_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 17. Aux Vêpres, aucune commémoration ordinaire — n. 108 (les
    -- commémorations ordinaires ne sont dues qu'aux Laudes).
    vs, vd = commemoration_vespers_violations voffice, port.vesperae, port.vesperae_metas
    for v in *vs
        add v[1], v[2], v[3], v[4]
    for line in *vd
        diag[#diag + 1] = "#{iso day}  #{line}"

    -- 18. Commémoration inséparable de S. Pierre et de S. Paul — nn. 110 a
    -- et 110 c.
    for v in *inseparable_violations port, owner
        add v[1], v[2], v[3], v[4]

    -- 19. En jour de I classe, une seule commémoration, et privilégiée —
    -- n. 111 a (le nombre est déjà contrôlé par la propriété 4).
    oi, od = ordinary_i_class_violations hours
    for v in *oi
        add v[1], v[2], v[3], v[4]
    for line in *od
        diag[#diag + 1] = "#{iso day}  #{line}"

    -- 20. Une même Sainte Vierge, un même saint ou bienheureux n'est
    -- commémoré qu'une fois — n. 112 d.
    for hour in *hours
        hname, labels, office = unpack hour
        continue if office.cls == nil
        for v in *check_112d office, labels
            add v[1], v[2], v[3], "#{hname} : #{v[4]}"

    -- 21. Le dimanche est célébré son propre jour ; un office dominical
    -- impédé n'est ni anticipé ni repris — n. 14.
    for v in *dimanche_jour_propre_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 22. Numérotation des dimanches après la Pentecôte et translation des
    -- dimanches après l'Épiphanie — n. 18.
    for v in *pentecost_sunday_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 23. Dimanche dans l'octave de Noël — nn. 68-69.
    for v in *christmas_octave_sunday_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 24. Sainte Marie au sabbat — n. 78.
    for v in *sainte_marie_sabbat_violations day, port, port_next
        add v[1], v[2], v[3], v[4]

    -- 25. Une commémoration fixée à un jour ne se transfère pas — n. 94.
    for v in *commemoration_fixe_violations day, port
        add v[1], v[2], v[3], v[4]

    -- 26. Tabella occurrentiae, effet 2 : une fête de III classe qui
    -- rencontre un dimanche de II classe est omise — n. 91, n. 111 b.
    for v in *occurrentia_2_violations port
        add v[1], v[2], v[3], v[4]

    -- 27. Tabella occurrentiae, effets 6-8 : une fête de I classe impedée
    -- est transférée, jamais commémorée — nn. 95-97.
    for v in *occurrentia_8_violations port
        add v[1], v[2], v[3], v[4]

    -- 28. Deux fêtes du même saint ou de la même Personne divine ne se
    -- cumulent pas : l'autre est omise — n. 95 (2e alinéa), Notanda 2.
    for hour in *hours
        hname, labels, office = unpack hour
        continue if office.cls == nil
        for v in *same_subject_feast_violations office, labels
            add v[1], v[2], v[3], "#{hname} : #{v[4]}"

    -- 29-44. Structure des Heures — nn. 27, 34, 79, 115, 158-260.
    for v in *structure_violations day, rub, port, rub_next, port_next, sowner
        add v[1], v[2], v[3], v[4]

    out, diag

-- ---------------------------------------------------------------------------
-- Rapport
-- ---------------------------------------------------------------------------

PROPERTIES = {
    {"classe-temporelle", "n. 11-12, 22-26, 30-32, 66-67"},
    {"dimanche-ier", "n. 15"},
    {"dimanche-iie", "n. 16-17"},
    {"nb-commemorations", "n. 111, 114"},
    {"commemoration-iv", "n. 26"},
    {"commemoration-vigile", "n. 30, 33"},
    {"commemoration-tempore", "n. 112 c"},
    {"ordre-commemorations", "n. 113"},
    {"feries-ier", "n. 23"},
    {"octaves", "n. 66-69"},
    {"concurrence", "n. 104-105"},
    {"precedence-feria", "n. 24-25, 30-33, 91"},
    {"fetes-table", "n. 91"},
    {"commemoration-personne", "n. 112 a-b"},
    {"occurrence-dimanche", "n. 15-16, 91"},
    {"translation", "n. 96, 99"},
    {"commemoration-vespres", "n. 108"},
    {"commemoration-inseparable", "n. 110"},
    {"commemoration-ordinaire-ier", "n. 111 a"},
    {"commemoration-doublon", "n. 112 d"},
    {"dimanche-jour-propre", "n. 14"},
    {"dimanche-epiphanie", "n. 18"},
    {"dimanche-octave-noel", "n. 68-69"},
    {"sainte-marie-sabbat", "n. 78, 33"},
    {"commemoration-fixe", "n. 68 d-e, 94"},
    {"occurrentia-2", "n. 91 Tabella 2, 111 b"},
    {"occurrentia-8", "n. 91 Tabella 6-8, 95-97"},
    {"fete-meme-sujet", "n. 95, Notanda 2"},
    {"heures-canoniques", "n. 138"},
    {"extension-ferie", "n. 27"},
    {"extension-vigile", "n. 34"},
    {"extension-sainte-marie", "n. 79"},
    {"nocturnes-et-lecons", "n. 161-163, 175, 211"},
    {"te-deum", "n. 237-239"},
    {"invitatoire", "n. 182-184"},
    {"hymnes", "n. 185-189"},
    {"capitules", "n. 240-245"},
    {"antiennes-heures", "n. 190-195"},
    {"cantiques", "n. 200"},
    {"symbole-athanase", "n. 203"},
    {"absolutions", "n. 208-210"},
    {"tu-autem", "n. 216"},
    {"repons-lecons", "n. 226"},
    {"oraisons-heures", "n. 246-249"},
    {"commemorations-placement", "n. 251-252"},
    {"preces", "n. 260"},
    {"initium-horarum", "n. 178"},
    {"finis-horarum", "n. 179"},
    {"antienne-finale", "n. 181"},
    {"conclusion-oraisons", "n. 115"},
}

run_years = (base, years) ->
    violations, diagnostics, total_days = {}, {}, 0
    for year in *years
        root = "#{base}/#{year}/port-calcul"
        unless is_dir root
            diagnostics[#diagnostics + 1] = "#{year}  pas de répertoire port-calcul"
            continue
        run = YearRun base, year
        dates = run.dates!
        total_days += #dates
        for day in *dates
            found, diag = check_day run, day
            for v in *found
                violations[#violations + 1] = v
            for line in *diag
                diagnostics[#diagnostics + 1] = line
    violations, diagnostics, total_days

die = (msg) ->
    io.stderr\write "rubricae_check: #{msg}\n"
    os.exit 2

parse_args = ->
    args = {years: nil, fast: false, base: BASE_DEFAULT, limit: 0}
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
        elseif name ~= "fast"
            i += 1
            value = arg[i]
        switch name
            when "years"
                args.years = value or die "valeur attendue après --years"
            when "fast"
                args.fast = true
            when "base"
                args.base = value or die "valeur attendue après --base"
            when "limit"
                args.limit = tonumber(value) or die "valeur entière attendue après --limit"
            when "help"
                io.write "Usage : dev-tools/rubricae_check [--fast] [--years A,B] [--base DIR] [--limit N]\n"
                os.exit 0
            else
                die "option inconnue : #{opt}"
        i += 1
    args

main = ->
    args = parse_args!
    unless args.base and args.base != ""
        die "répertoire de travail manquant : passer --base ou BREVIARIUM_BASE"
    years = {}
    if args.years
        for part in args.years\gmatch "[^,]+"
            y = tonumber part
            years[#years + 1] = y if y
    elseif args.fast
        years = FAST_YEARS
    else
        for name in *list_dir(args.base)
            if name\match "^%d+$"
                if is_dir "#{args.base}/#{name}"
                    years[#years + 1] = tonumber name
        sort years, (a, b) -> a < b

    print "# rubriques 1960 — #{args.base}"
    print "# années : #{table.concat [tostring y for y in *years], ' '}"

    violations, diagnostics, days = run_years args.base, years

    per_prop = {}
    for t in *PROPERTIES
        per_prop[t[1]] = 0
    for v in *violations
        per_prop[v.prop] = (per_prop[v.prop] or 0) + 1

    shown = {}
    for v in *violations
        n = shown[v.prop] or 0
        if args.limit > 0 and n >= args.limit
            continue
        shown[v.prop] = n + 1
        print v.line!

    print "\n# #{days} journées contrôlées, #{#violations} violation(s)"
    print "# total par propriété :"
    for t in *PROPERTIES
        print string.format "  %-22s %-32s %d", t[1], t[2], per_prop[t[1]] or 0
    others = {}
    known = {}
    for t in *PROPERTIES
        known[t[1]] = true
    for prop in pairs per_prop
        others[#others + 1] = prop unless known[prop]
    sort others
    for prop in *others
        print string.format "  %-22s %-32s %d", prop, "", per_prop[prop]
    if args.limit > 0
        print "# (affichage limité à #{args.limit} ligne(s) par propriété)"
    if #diagnostics > 0
        print "# diagnostics (hors violation) :"
        for i = 1, math.min(50, #diagnostics)
            print "  #{diagnostics[i]}"
        if #diagnostics > 50
            print "  … #{#diagnostics - 50} autre(s)"
    return #violations > 0 and 1 or 0

library = ...
if library
    return {
        easter: easter, day_rubric: day_rubric, YearRun: YearRun,
        check_day: check_day, kind_of_comm: kind_of_comm,
        kind_of_title: kind_of_title,
        title_of: title_of, Date: Date, iso: iso,
        is_temporal_name: is_temporal_name, is_dominical: is_dominical,
        is_lord_office_112: is_lord_office_112,
        occurrence_sunday_violations: occurrence_sunday_violations,
        translation_violations: translation_violations,
        commemoration_vespers_violations: commemoration_vespers_violations,
        inseparable_violations: inseparable_violations,
        ordinary_i_class_violations: ordinary_i_class_violations,
        expected_annunciation_day: expected_annunciation_day,
        is_privileged_commemoration: is_privileged_commemoration,
        is_immaculate_conception: is_immaculate_conception,
        is_church_dedication: is_church_dedication,
        apostle_of: apostle_of, apostle_office: apostle_office,
        is_all_souls_office: is_all_souls_office,
        commemoration_entries: commemoration_entries,
        check_112d: check_112d, same_subject: same_subject,
        fold: fold,
        is_st_mary_saturday: is_st_mary_saturday,
        dimanche_jour_propre_violations: dimanche_jour_propre_violations,
        pentecost_sunday_violations: pentecost_sunday_violations,
        parse_pentecost_sunday_title: parse_pentecost_sunday_title,
        expected_pentecost_sunday: expected_pentecost_sunday,
        christmas_octave_sunday_violations: christmas_octave_sunday_violations,
        sainte_marie_sabbat_violations: sainte_marie_sabbat_violations,
        commemoration_fixe_violations: commemoration_fixe_violations,
        occurentia_2_violations: occurentia_2_violations,
        occurentia_8_violations: occurentia_8_violations,
        same_subject_feast_violations: same_subject_feast_violations,
        hours: HOURS, hour_info: hour_info, matins_info: matins_info,
        heures_present_violations: heures_present_violations,
        extension_violations: extension_violations,
        matins_violations: matins_violations, matins_expected: matins_expected,
        te_deum_violations: te_deum_violations, te_deum_expected: te_deum_expected,
        invitatory_violations: invitatory_violations,
        hymn_violations: hymn_violations,
        capitulum_violations: capitulum_violations,
        brief_responsory_violations: brief_responsory_violations,
        antiphon_violations: antiphon_violations,
        canticle_violations: canticle_violations,
        symbol_violations: symbol_violations,
        absolution_violations: absolution_violations,
        tu_autem_violations: tu_autem_violations,
        responsory_violations: responsory_violations,
        oration_violations: oration_violations,
        commemoration_placement_violations: commemoration_placement_violations,
        preces_violations: preces_violations,
        incipit_violations: incipit_violations,
        ending_violations: ending_violations,
        final_antiphon_violations: final_antiphon_violations,
        conclusion_violations: conclusion_violations,
        time_flags: time_flags, easter_omission: easter_omission,
        dow_of: dow0, add_days: add_days,
        normalized: normalized, has_phrase: has_phrase, has_folded: has_folded,
        plain_text: plain_text, vespers_owner: vespers_owner,
        has_first_vespers: has_first_vespers,
        next_has_first_vespers: next_has_first_vespers,
        effective_vespers_owner: effective_vespers_owner,
    }

os.exit main!

-- Local variables:
-- indent-tabs-mode: nil
-- End:
