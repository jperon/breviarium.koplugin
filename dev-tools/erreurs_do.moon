-- -*- moonscript -*-
-- Classer les écarts stricts qui relèvent d'une erreur de divinum-officium
-- documentée.
--
-- Un identifiant est le nom (sans extension) du projet d'issue dans
-- docs/issues-divinum-officium/. Les règles sont des prédicats sur la DATE
-- CALCULÉE (Pâques, samedi avant la Quinquagésime, Ascension, troisième
-- dimanche de septembre, jour de la semaine), l'heure et le texte des deux
-- côtés d'un écart. Il n'y a aucune liste de dates d'écart en dur (les clés
-- des lignes `seant` sont des données de Stransfer, pas des dates observées),
-- et l'écart lui-même doit porter la signature de l'erreur.
--
-- Port MoonScript de dev-tools/erreurs_do.py ; même API. Des règles locales
-- supplémentaires peuvent être chargées par la variable d'environnement
-- ERREURS_DO_EXTRA : chemin d'un fichier .moon (ou d'un module Lua)
-- retournant une table définissant RULES, liste de couples
-- (identifiant, prédicat), et éventuellement classify_day.
--
-- Chargé comme module (par strictcompare et par les tests), le chunk reçoit
-- `true` et retourne l'API.

import insert, concat from table
import floor from math

-- Noms de fichiers de docs/issues-divinum-officium/ (sans le .md).
LUNA = "luna-years-ge-2300"
ANTIPHON = "final-antiphon-sabbato-ante-quinquagesimam"
INITIA = "01-initia-transferred-to-last-slot-repeats-lectio1"
COMMEMORATIO = "02-privileged-commemoration-suppressed-on-rank7-day"
CONCURRENCE = "03-concurrence-same-class-rank-number"
EMBER = "september-ember-commemoration-vespers"
TRANSFER = "04-transfer-table-ordinary-commemoration-on-i-class-day"
SEANT = "06-seant-transferred-magnificat-antiphon"
SANCTA_MARIA = "07-sancta-maria-sabbato-epiphany-ferias"
VIGIL_LAURENCE = "08-vigil-st-laurence-over-sancta-maria-sabbato"
PASSION_FRIDAY = "09-friday-after-passion-sunday-feria"
VESPERS_ORATION = "10-vespers-oration-from-lauds"

IDS = {LUNA, ANTIPHON, INITIA, COMMEMORATIO, CONCURRENCE, EMBER, TRANSFER,
       SEANT, SANCTA_MARIA, VIGIL_LAURENCE, PASSION_FRIDAY, VESPERS_ORATION}

-- NFKD réduit les lettres latines accentuées à une lettre ASCII + un signe
-- combinant ; æ/œ ne se décomposent PAS et sont donc traduits à part, comme
-- ǽ/Ǽ (Æ + accent aigu). Les signes combinants (U+0300–U+036F) sont ensuite
-- supprimés. Table explicite : aucun unicodedata en Lua.
FOLD_MAP = {[192]: "a", [193]: "a", [194]: "a", [195]: "a", [196]: "a", [197]: "a", [199]: "c", [200]: "e", [201]: "e", [202]: "e", [203]: "e", [204]: "i", [205]: "i", [206]: "i", [207]: "i", [209]: "n", [210]: "o", [211]: "o", [212]: "o", [213]: "o", [214]: "o", [217]: "u", [218]: "u", [219]: "u", [220]: "u", [221]: "y", [224]: "a", [225]: "a", [226]: "a", [227]: "a", [228]: "a", [229]: "a", [231]: "c", [232]: "e", [233]: "e", [234]: "e", [235]: "e", [236]: "i", [237]: "i", [238]: "i", [239]: "i", [241]: "n", [242]: "o", [243]: "o", [244]: "o", [245]: "o", [246]: "o", [249]: "u", [250]: "u", [251]: "u", [252]: "u", [253]: "y", [255]: "y", [256]: "a", [257]: "a", [258]: "a", [259]: "a", [260]: "a", [261]: "a", [262]: "c", [263]: "c", [264]: "c", [265]: "c", [266]: "c", [267]: "c", [268]: "c", [269]: "c", [270]: "d", [271]: "d", [274]: "e", [275]: "e", [276]: "e", [277]: "e", [278]: "e", [279]: "e", [280]: "e", [281]: "e", [282]: "e", [283]: "e", [284]: "g", [285]: "g", [286]: "g", [287]: "g", [288]: "g", [289]: "g", [290]: "g", [291]: "g", [292]: "h", [293]: "h", [296]: "i", [297]: "i", [298]: "i", [299]: "i", [300]: "i", [301]: "i", [302]: "i", [303]: "i", [304]: "i", [306]: "ij", [307]: "ij", [308]: "j", [309]: "j", [310]: "k", [311]: "k", [313]: "l", [314]: "l", [315]: "l", [316]: "l", [317]: "l", [318]: "l", [323]: "n", [324]: "n", [325]: "n", [326]: "n", [327]: "n", [328]: "n", [332]: "o", [333]: "o", [334]: "o", [335]: "o", [336]: "o", [337]: "o", [340]: "r", [341]: "r", [342]: "r", [343]: "r", [344]: "r", [345]: "r", [346]: "s", [347]: "s", [348]: "s", [349]: "s", [350]: "s", [351]: "s", [352]: "s", [353]: "s", [354]: "t", [355]: "t", [356]: "t", [357]: "t", [360]: "u", [361]: "u", [362]: "u", [363]: "u", [364]: "u", [365]: "u", [366]: "u", [367]: "u", [368]: "u", [369]: "u", [370]: "u", [371]: "u", [372]: "w", [373]: "w", [374]: "y", [375]: "y", [376]: "y", [377]: "z", [378]: "z", [379]: "z", [380]: "z", [381]: "z", [382]: "z", [383]: "s", [416]: "o", [417]: "o", [431]: "u", [432]: "u", [452]: "dz", [453]: "dz", [454]: "dz", [455]: "lj", [456]: "lj", [457]: "lj", [458]: "nj", [459]: "nj", [460]: "nj", [461]: "a", [462]: "a", [463]: "i", [464]: "i", [465]: "o", [466]: "o", [467]: "u", [468]: "u", [469]: "u", [470]: "u", [471]: "u", [472]: "u", [473]: "u", [474]: "u", [475]: "u", [476]: "u", [478]: "a", [479]: "a", [480]: "a", [481]: "a", [486]: "g", [487]: "g", [488]: "k", [489]: "k", [490]: "o", [491]: "o", [492]: "o", [493]: "o", [496]: "j", [497]: "dz", [498]: "dz", [499]: "dz", [500]: "g", [501]: "g", [504]: "n", [505]: "n", [506]: "a", [507]: "a", [512]: "a", [513]: "a", [514]: "a", [515]: "a", [516]: "e", [517]: "e", [518]: "e", [519]: "e", [520]: "i", [521]: "i", [522]: "i", [523]: "i", [524]: "o", [525]: "o", [526]: "o", [527]: "o", [528]: "r", [529]: "r", [530]: "r", [531]: "r", [532]: "u", [533]: "u", [534]: "u", [535]: "u", [536]: "s", [537]: "s", [538]: "t", [539]: "t", [542]: "h", [543]: "h", [550]: "a", [551]: "a", [552]: "e", [553]: "e", [554]: "o", [555]: "o", [556]: "o", [557]: "o", [558]: "o", [559]: "o", [560]: "o", [561]: "o", [562]: "y", [563]: "y"}
FOLD_MAP[0xC6] = "ae"   -- Æ : NFKD ne le décompose pas
FOLD_MAP[0xE6] = "ae"   -- æ
FOLD_MAP[0x152] = "oe"  -- Œ
FOLD_MAP[0x153] = "oe"  -- œ
FOLD_MAP[0x1FC] = "ae"  -- Ǽ (Æ + accent aigu)
FOLD_MAP[0x1FD] = "ae"  -- ǽ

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

-- Mots normalisés (minuscules, sans accents) d'un côté d'un écart. On garde
-- les chiffres et les tirets internes pour reconnaître les références
-- bibliques (« 1:1-3 » -> ('1', '1-3')).
words = (text) ->
    s = text or ""
    folded = {}
    i = 1
    while i <= #s
        cp, nxt = decode_utf8 s, i
        i = nxt
        if cp == 0
            break
        elseif cp >= 0x300 and cp <= 0x36F
            continue  -- signe combinant : supprimé
        elseif cp == 0x2123
            insert folded, "v"
        elseif cp == 0x211F
            insert folded, "r"
        elseif FOLD_MAP[cp]
            insert folded, FOLD_MAP[cp]
        elseif cp >= 65 and cp <= 90
            insert folded, string.char(cp + 32)
        elseif (cp >= 97 and cp <= 122) or (cp >= 48 and cp <= 57) or cp == 45
            insert folded, string.char cp
        else
            insert folded, " "
    flat = concat folded
    out = {}
    j = 1
    while j <= #flat
        c = flat\sub j, j
        if c\match "[a-z0-9]"
            k = j + 1
            while k <= #flat and flat\sub(k, k)\match "[a-z0-9]"
                k += 1
            word = flat\sub j, k - 1
            -- Tirets internes : « 1:1-3 » -> « 1-3 », jamais en tête ni en
            -- queue, jamais doublés.
            while flat\sub(k, k) == "-" and flat\sub(k + 1, k + 1)\match "[a-z0-9]"
                m = k + 1
                while m <= #flat and flat\sub(m, m)\match "[a-z0-9]"
                    m += 1
                word = word .. flat\sub k, m - 1
                k = m
            insert out, word
            j = k
        else
            j += 1
    out

-- Vrai si la suite de mots `needle` apparaît en entier dans `haystack`.
contiguous = (haystack, needle) ->
    n = #needle
    return true if n == 0
    for i = 1, #haystack - n + 1
        ok = true
        for k = 1, n
            unless haystack[i + k - 1] == needle[k]
                ok = false
                break
        return true if ok
    false

has_marker = (tokens, markers) ->
    for m in *markers
        return true if contiguous tokens, words(m)
    false

-- ---------------------------------------------------------------------------
-- Dates (équivalent de datetime.date pour les opérations utilisées)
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

-- 0 = lundi … 6 = dimanche (convention de datetime.date.weekday).
weekday = (dt) -> (dt.n + 3) % 7

month_days = (y, m) ->
    return 31 if m == 1 or m == 3 or m == 5 or m == 7 or m == 8 or m == 10 or m == 12
    return 30 if m == 4 or m == 6 or m == 9 or m == 11
    leap = y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
    leap and 29 or 28

parse_iso = (date_iso) ->
    s = tostring date_iso
    y, m, d = s\match "^(%d%d%d%d)%-(%d%d)%-(%d%d)$"
    return nil unless y
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    return nil unless m >= 1 and m <= 12 and d >= 1 and d <= month_days(y, m)
    Date y, m, d

-- Dimanche de Pâques (calendrier grégorien, valable à partir de 1583).
easter = (year) ->
    return nil if year < 1583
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

third_sunday_of_september = (year) ->
    d = Date year, 9, 1
    add_days d, (7 - (d.n + 4) % 7) % 7 + 14

-- ---------------------------------------------------------------------------
-- Textes de référence des règles
-- ---------------------------------------------------------------------------

-- 1. Lune du Martyrologe, années >= 2300, à Prime.
ORDINALS = {"prima", "secunda", "tertia", "quarta", "quinta", "sexta",
            "septima", "octava", "nona", "decima", "undecima", "duodecima",
            "tricesima", "duodevicesima", "undevicesima", "vicesima"}
LUNA_NUMBERS = {}
for w in *ORDINALS
    LUNA_NUMBERS[w] = true
for t in *{{"tertia", "decima"}, {"quarta", "decima"}, {"quinta", "decima"},
           {"sexta", "decima"}, {"decima", "septima"}, {"septima", "decima"},
           {"duo", "de", "vicesima"}, {"un", "de", "vicesima"}}
    LUNA_NUMBERS[concat t, " "] = true
for w in *ORDINALS
    LUNA_NUMBERS["vicesima #{w}"] = true

is_lunar_side = (text) ->
    w = words text
    return true if #w == 0
    if w[1] == "luna"
        rest = {}
        for i = 2, #w
            insert rest, w[i]
        w = rest
    LUNA_NUMBERS[concat w, " "] and true or false

luna = (d, hora, ref, port) ->
    d.year >= 2300 and hora == "prima" and
        is_lunar_side(ref) and is_lunar_side(port)

-- 2. Antienne finale du samedi avant la Quinquagésime, Completorium.
ADVENT = [[Alma Redemptoris Mater, quae pervia caeli porta manes, et stella
maris, succurre cadenti, Surgere qui curat, populo: tu quae genuisti, Natura
mirante, tuum sanctum Genitorem, Virgo prius ac posterius, Gabrielis ab ore
Sumens illud Ave, peccatorum miserere. V. Angelus Domini nuntiavit Mariae.
R. Et concepit de Spiritu Sancto. Orémus. Gratiam tuam, quaesumus, Domine,
mentibus nostris infunde: ut, qui, Angelo nuntiante, Christi Filii tui
incarnationem cognovimus; per passionem eius et crucem, ad resurrectionis
gloriam perducamur. Per eundem Christum Dominum nostrum. Amen.]]
NATIVITY = [[Alma Redemptoris Mater, quae pervia caeli Porta manes, et stella
maris, succurre cadenti, Surgere qui curat, populo: tu quae genuisti, Natura
mirante, tuum sanctum Genitorem, Virgo prius ac posterius, Gabrielis ab ore
Sumens illud Ave, peccatorum miserere. V. Post partum, Virgo, inviolata
permansisti. R. Dei Genetrix, intercede pro nobis. Orémus. Deus, qui salutis
aeternae, beatae Mariae virginitate fecunda, humano generi praemia
praestitisti: tribue, quaesumus; ut ipsam pro nobis intercedere sentiamus,
per quam meruimus auctorem vitae suscipere, Dominum nostrum Iesum Christum
Filium tuum. Amen.]]
ANTIPHON_TEXTS = {words(ADVENT), words(NATIVITY)}
ANTIPHON_MARKERS = {"angelus", "nuntiavit", "mariae", "concepit", "gratiam",
                    "infunde", "passionem", "crucem", "resurrectionis",
                    "perducamur", "partum", "inviolata", "genetrix",
                    "salutis", "virginitate", "meruimus", "auctorem",
                    "vitae", "filium", "porta"}

antiphon = (d, hora, ref, port) ->
    e = easter d.year
    return false if hora ~= "completorium" or e == nil
    return false unless d.n == add_days(e, -50).n  -- samedi veille de Quinquagesima
    return false unless weekday(d) == 5
    a, b = words(ref), words(port)
    for side in *{a, b}
        found = false
        for t in *ANTIPHON_TEXTS
            if contiguous t, side
                found = true
                break
        return false unless found
    all = {unpack a}
    for w in *b
        insert all, w
    has_marker all, ANTIPHON_MARKERS

-- 3. Initia transférée au dernier créneau : lectio 1 répétée.
L1 = [[Incipit Epístola prima beáti Pauli Apóstoli ad Corínthios 1 Cor 1:1-3
1 Paulus vocátus Apóstolus Iesu Christi per voluntátem Dei, et Sósthenes
frater, 2 Ecclésiæ Dei, quæ est Corínthi, sanctificátis in Christo Iesu,
vocátis sanctis, cum ómnibus qui ínvocant nomen Dómini nostri Iesu Christi,
in omni loco ipsórum et nostro. 3 Grátia vobis, et pax a Deo Patre nostro,
et Dómino Iesu Christo.]]
L3 = [[1 Cor 1:10-13 10 Obsécro autem vos fratres per nomen Dómini nostri
Iesu Christi: ut idípsum dicátis omnes, et non sint in vobis schísmata:
sitis autem perfécti in eódem sensu, et in eádem senténtia. 11 Significátum
est enim mihi de vobis fratres mei ab iis, qui sunt Chloes, quia
contentiónes sunt inter vos. 12 Hoc autem dico, quod unusquísque vestrum
dicit: Ego quidem sum Pauli: ego autem Apóllo: ego vero Cephæ: ego autem
Christi. 13 Divísus est Christus? numquid Paulus crucifíxus est pro vobis?
aut in nómine Pauli baptizáti estis?]]
INITIA_TEXTS = {words(L1), words(L3)}
INITIA_MARKERS = {"incipit", "1-3", "10-13", "paulus", "obsecro",
                  "sosthenes", "idipsum", "dicatis", "schismata", "perfecti",
                  "gratia", "significatum", "contentiones", "divisus",
                  "baptizati"}

initia = (d, hora, ref, port) ->
    -- 12 janvier, dans l'octave de l'Épiphanie : c'est la date de l'entrée
    -- Stransfer `01-12=Epi1-0a` qui fait répéter la leçon 1 en leçon 3.
    return false if hora ~= "matutinum" or d.month ~= 1 or d.day ~= 12
    a, b = words(ref), words(port)
    for side in *{a, b}
        found = false
        for t in *INITIA_TEXTS
            if contiguous t, side
                found = true
                break
        return false unless found
    all = {unpack a}
    for w in *b
        insert all, w
    has_marker all, INITIA_MARKERS

-- 4. Commémoraison privilégiée supprimée aux vêpres de l'Ascension.
privileged = (d, hora, ref, port) ->
    e = easter d.year
    return false unless hora == "vespera" and e ~= nil
    return false unless d.n == add_days(e, 39).n and weekday(d) == 3
    contiguous words(port), words "Commemoratio S. Ioseph Opificis"

-- Même erreur, seconde manifestation : Corpus Christi (Pâques + 60, rang DO
-- 7) concurrent avec la Nativité de S. Jean-Baptiste (I classe, rang DO 6).
CORPUS_MARKER = words "In Nativitate S. Ioannis Baptistae"

privileged_corpus = (d, hora, ref, port) ->
    e = easter d.year
    return false if hora ~= "vespera" or e == nil
    return false unless d.n == add_days(e, 60).n
    nativity = Date d.year, 6, 24
    next_day = add_days d, 1
    unless next_day.n == nativity.n or
           (d.n == nativity.n and next_day.n == add_days(nativity, 1).n)
        return false
    contiguous(words(port), CORPUS_MARKER) and not contiguous(words(ref), CORPUS_MARKER)

-- 5. Concurrence de deux jours de même classe traitée par rang numérique.
ASCENSION_WORDS = [[
    galilaei aspicitis assumptum intuerentur euntem elevatis ferebatur
    videntibus nubes exaltate hymnum salutis sator iubilatione tubae
    praecipiens perrumpis infernum manifestavi feriales exaudi clamor
]]
ST_JOSEPH_OPIFICIS_WORDS = [[
    opifex hominem operari artem fidelis prudens exercens laboris tuere
    caritatem exsultet grati celebrent tandem liceat gratum promere laborum
    protector iesus ipse pater
]]
ST_JOSEPH_WORDS = [[
    ioseph sponsi genetricis jacob genuit desponsatam mariae angelus gabriel
    somnis fili david noli timere accipere coniugem te celebrent agmina
    caelitum christiadum chori clarus meritis junctus inclitae casto foedere
    virgini
]]
ANNUNCIATION_WORDS = [[
    annuntiatio annunciationis gabriel missus angelus maria desponsatam
    joseph domo david ecce ancilla domini fiat verbum caro factum est
    habitavit in nobis ave gratia plena benedicta tu mulieribus concipies
    paries filium nuntiante uterum carnem suscipere genetricem
]]
LENT_SUNDAY_WORDS = [[
    dominica quadragesima quadragesimae visionem quam vidistis nemini
    dixeritis donec mortuis resurgat filius hominis
]]
EPIPHANY_WORDS = [[
    epiphania epiphaniae magi stella stellam stellae crudelis herodes regem
    venire times ibant sequentes praeviam lumen requirunt lumine deum
    fatentur munere aquas duce revelasti unigenitum
]]
HOLY_FAMILY_WORDS = [[
    familiae iesu christe mariae ioseph subditus erat illis lux beata
    caelitum summa spes mortalium domestica caritas pastores venerunt
    festinantes invenerunt infantem praesepio mirantes
]]
PRECIOUS_BLOOD_WORDS = [[
    pretiosissimi sanguinis sanguis sanguine redemisti calix salutaris edom
    bosra tinctis vestibus formosus stola propugnator salvandum vestitus
    aspersa vocatur verbum dei rubrum indumentum tuum vestimenta calcantium
    torculari torcular calcavi solus gentibus vir mecum unigenitum
    redemptorem placari pretium
]]
SACRED_HEART_WORDS = [[
    sacratissimi cordis corde cor filii suum tradidit voluntati patris suavi
    jugo tuo dominare medio inimicorum misericors miserator escam dedit
    timentibus exortum tenebris lumen rectis retribuam domino omnibus
    retribuit apud propitiatio copiosa redemptio
]]
DEDICATION_WORDS = [[
    domum tuam decet sanctitudo longitudinem dierum domus mea orationis
    vocabitur haec est domini firmiter aedificata bene fundata supra petram
    lapides pretiosi muri turres jerusalem gemmis caelestis urbs anniversario
    dedicationis ecclesiae templi consecrationis reparas sacris mysteriis
]]

words_set = (s) -> [w for w in s\gmatch "%S+"]

union = (...) ->
    out = {}
    for arr in *{...}
        for w in *arr
            insert out, w
    out

SATURDAY_COMPLINE_WORDS = {"intret", "orationem", "meam", "87"}
SUNDAY_COMPLINE_WORDS = {"miserere", "mihi", "domine", "4"}

concurrence = (d, hora, ref, port) ->
    return false if hora ~= "vespera"
    r, p = words(ref), words(port)
    e = easter d.year
    if e ~= nil and d.n == add_days(e, 38).n
        next_side = union words_set(ASCENSION_WORDS), {"tempore"}
        day_side = union words_set(ST_JOSEPH_OPIFICIS_WORDS),
            words_set(DEDICATION_WORDS), {"sanctorum"}
        return has_marker(r, next_side) or has_marker(p, day_side)
    if (d.month == 3 and (d.day == 19 or d.day == 25)) and
       weekday(add_days d, 1) == 6
        day_side = if d.day == 19
            words_set ST_JOSEPH_WORDS
        else
            words_set ANNUNCIATION_WORDS
        return has_marker(r, union words_set(LENT_SUNDAY_WORDS), {"tempore"}) or
            has_marker(p, union day_side, {"sanctorum"})
    if d.month == 1 and d.day == 6 and weekday(add_days d, 1) == 6
        return has_marker(r, union words_set(HOLY_FAMILY_WORDS), {"tempore"}) or
            has_marker(p, union words_set(EPIPHANY_WORDS), {"sanctorum"})
    if e ~= nil and d.month == 7 and d.day == 1 and
       add_days(d, 1).n == add_days(e, 68).n
        return has_marker(r, union words_set(SACRED_HEART_WORDS), {"tempore"}) or
            has_marker(p, union words_set(PRECIOUS_BLOOD_WORDS), {"sanctorum"})
    false

concurrence_day = (date_iso, hours_and_runs) ->
    d = parse_iso date_iso
    return {} unless d
    e = easter d.year
    patterns = {}
    if e ~= nil and d.n == add_days(e, 38).n
        insert patterns, {horas: {"vespera"},
                          ref: words_set(ASCENSION_WORDS),
                          port: union(words_set(ST_JOSEPH_OPIFICIS_WORDS),
                                      words_set(DEDICATION_WORDS))}
    if (d.month == 3 and (d.day == 19 or d.day == 25)) and
       weekday(add_days d, 1) == 6
        day_side = if d.day == 19
            words_set ST_JOSEPH_WORDS
        else
            words_set ANNUNCIATION_WORDS
        insert patterns, {horas: {"vespera"},
                          ref: words_set(LENT_SUNDAY_WORDS), port: day_side}
        insert patterns, {horas: {"completorium"},
                          ref: SATURDAY_COMPLINE_WORDS,
                          port: SUNDAY_COMPLINE_WORDS}
    if d.month == 1 and d.day == 6 and weekday(add_days d, 1) == 6
        insert patterns, {horas: {"vespera"},
                          ref: words_set(HOLY_FAMILY_WORDS),
                          port: words_set(EPIPHANY_WORDS)}
        insert patterns, {horas: {"completorium"},
                          ref: {"ex Psalterio secundum diem"},
                          port: {"Psalmi et Antiphona de Dominica"}}
    if e ~= nil and d.month == 7 and d.day == 1 and
       add_days(d, 1).n == add_days(e, 68).n
        insert patterns, {horas: {"vespera"},
                          ref: words_set(SACRED_HEART_WORDS),
                          port: words_set(PRECIOUS_BLOOD_WORDS)}
    out = {}
    for pat in *patterns
        for hora in *pat.horas
            ref_words, port_words = {}, {}
            for entry in *hours_and_runs
                h, run = entry[1], entry[2]
                continue unless ((h or "")\match "^%s*(.-)%s*$")\lower! == hora
                for pair in *run
                    for w in *words(pair[1])
                        insert ref_words, w
                    for w in *words(pair[2])
                        insert port_words, w
            if has_marker(ref_words, pat.ref) and has_marker(port_words, pat.port)
                out[hora] = CONCURRENCE
    out

-- 6. Commémoraison des Quatre-Temps de septembre aux vêpres.
ember = (d, hora, ref, port) ->
    return false if d.month ~= 9 or hora ~= "vespera"
    sunday = third_sunday_of_september d.year
    return false unless d.n == add_days(sunday, 3).n or
        d.n == add_days(sunday, 5).n or d.n == add_days(sunday, 6).n
    contiguous words(port), words "Quattuor Temporum Septembris"

-- 7. Commémoraison ordinaire conservée par la table de translation.
TRANSFER_COMMEMORATIONS = {
    [503]: {8, "Commemoratio Ss. Alexandri I Papæ Eventii et Theoduli Mm."},
    [625]: {61, "Commemoratio S. Gulielmi Abbatis"},
}

transfer_commemoration = (d, hora, ref, port) ->
    e = easter d.year
    return false if hora ~= "laudes" or e == nil
    return false unless e.month == 4 and e.day == 25
    entry = TRANSFER_COMMEMORATIONS[d.month * 100 + d.day]
    return false if entry == nil or d.n ~= add_days(e, entry[1]).n
    a, b = words(ref), words(port)
    contiguous(a, words(entry[2])) and not contiguous(b, words "commemoratio")

annunciation_commemoration = (d, hora, ref, port) ->
    e = easter d.year
    return false if hora ~= "laudes" or e == nil
    return false unless d.n == add_days(e, 8).n
    annunciation = Date d.year, 3, 25
    return false unless add_days(e, -7).n <= annunciation.n and
        annunciation.n <= add_days(e, 7).n
    a, b = words(ref), words(port)
    contiguous(a, words("commemoratio s")) and
        contiguous(a, words("euge serve bone")) and
        not contiguous(b, words "commemoratio")

-- 9. Antienne propre du temps transférée par une ligne `seant`.
QUADP_VESP = {
    ["Quadp1-0"]: {"dixit paterfamilias operariis suis",
                    "quid hic statis tota die otiosi", "nemo nos conduxit",
                    "ite et vos in vineam meam", "quod iustum fuerit dabo vobis"},
    ["Quadp1-1"]: {"hi novissimi", "una hora fecerunt",
                    "pares illos nobis fecisti", "portavimus pondus diei et aestus"},
    ["Quadp1-2"]: {"dixit autem paterfamilias amice", "non facio tibi iniuriam",
                    "nonne ex denario convenisti mecum",
                    "tolle quod tuum est et vade"},
    ["Quadp1-3"]: {"tolle quod tuum est et vade quia ego bonus sum"},
    ["Quadp1-4"]: {"non licet mihi", "oculus tuus nequam est",
                    "quia ego bonus sum dicit dominus"},
    ["Quadp2-0"]: {"vobis datum est", "nosse mysterium regni dei",
                    "ceteris autem in parabolis",
                    "parabolis dixit iesus discipulis suis"},
    ["Quadp2-1"]: {"si culmen veri honoris quaeritis",
                    "caelestem patriam quantocius properate"},
    ["Quadp2-2"]: {"semen est verbum dei sator autem christus",
                    "qui invenit eum manebit in aeternum"},
    ["Quadp2-3"]: {"quod autem cecidit in terram bonam",
                    "in corde bono et optimo fructum afferunt in patientia"},
    ["Quadp3-0"]: {"stans autem iesus iussit caecum adduci ad se",
                    "quid vis ut faciam tibi domine ut videam",
                    "respice fides tua te salvum fecit"},
    ["Quadp3-1"]: {"increpabant eum ut taceret", "miserere mei fili david"},
    ["Quadp3-2"]: {"miserere mei fili david", "quid vis ut faciam tibi domine"},
    ["Quadp3-3"]: {"thesaurizate vobis thesauros in caelo"},
    ["Quadp3-4"]: {"domine non sum dignus ut intres sub tectum meum"},
}

-- Clés des lignes `seant` taguées 1960 : table (MDD) -> (MMJJ) -> source.
SEANT_1960 = {
    [412]: {[213]: "Quadp1-1", [219]: "Quadp2-0", [220]: "Quadp2-0"},
    [424]: {[225]: "Quadp1-4"},
}

PSALTER_VESP_MARKERS = {
    "magnificat anima mea dominum", "respexit deus humilitatem meam",
    "exsultavit spiritus meus in deo salutari meo",
    "respexisti humilitatem meam domine deus meus",
    "respexit dominus humilitatem meam", "fecit in me magna qui potens est",
    "quia fecit mihi dominus magna", "sanctum nomen eius",
    "fecit deus", "fecit deus potentiam", "potentiam",
    "dispersit superbos mente cordis sui",
    "mente cordis sui", "deposuit dominus", "deposuit dominus potentes",
    "potentes de sede",
    "exaltavit humiles",
    "suscepit deus israel puerum suum", "sicut locutus est ad abraham",
    "et semen eius usque in saeculum",
}

QUADP_LAUDES = {
    ["Quadp1-0"]: {"simile est regnum caelorum homini patrifamilias",
                    "conducere operarios in vineam suam"},
    ["Quadp2-0"]: {"cum turba plurima convenirent ad iesum",
                    "dixit per similitudinem exiit qui seminat"},
    ["Quadp3-0"]: {"ecce ascendimus ierosolymam",
                    "consummabuntur omnia quae scripta sunt"},
    ["Quadp3-3"]: {"cum ieiunatis nolite fieri sicut hypocritae tristes"},
    ["Quadp3-4"]: {"domine puer meus iacet paralyticus in domo"},
    ["Quadp3-5"]: {"cum facis eleemosynam nesciat sinistra tua"},
    ["Quadp3-6"]: {"de die in diem quaerunt et scire vias meas volunt"},
}

QUADP_LAUDES_ALL = {}
for _, ms in pairs QUADP_LAUDES
    for m in *ms
        insert QUADP_LAUDES_ALL, m

PSALTER_LAUDES_MARKERS = {
    "benedictus dominus deus israel quia visitavit et liberavit nos",
    "erexit nobis dominus cornu salutis", "in domo david pueri sui",
    "de manu omnium qui oderunt nos liberavit nos dominus",
    "in sanctitate serviamus domino", "liberabit nos ab inimicis nostris",
    "per viscera misericordiae dei nostri", "visitavit nos oriens ex alto",
    "illumina domine sedentes in tenebris", "dirige pedes nostros in viam pacis",
}

seant = (d, hora, ref, port) ->
    e = easter d.year
    return false if e == nil or (hora ~= "vespera" and hora ~= "laudes")
    -- Codex n. 73 : de I Vêpres de la Septuagésime à la férie III de la
    -- Quinquagésime incluse.
    return false unless add_days(e, -64).n <= d.n and d.n <= add_days(e, -47).n
    table_mdd = e.month * 100 + e.day
    leap = d.year % 4 == 0 and (d.year % 100 ~= 0 or d.year % 400 == 0)
    if d.month <= 2 and leap
        table_mdd += 1
        table_mdd = 401 if table_mdd == 332
    by_mmjj = SEANT_1960[table_mdd]
    source = by_mmjj and by_mmjj[d.month * 100 + d.day]
    return false if source == nil
    proper, ferial = nil, nil
    if hora == "vespera"
        proper = QUADP_VESP[source]
        ferial = PSALTER_VESP_MARKERS
    else
        proper = QUADP_LAUDES_ALL
        ferial = PSALTER_LAUDES_MARKERS
    has_marker(words(ref), proper) and has_marker(words(port), ferial)

-- 7. Sainte Marie au sabbat au lieu de la férie de l'Épiphanie (7-12
-- janvier, Codex n. 23 et n. 78). Le port corrige DO (commit 37621b9) ; le
-- prédicat reconnaît la férie de l'Épiphanie (Tempora/Epi1-0a) d'un côté et
-- l'office de sainte Marie (Commune/C10-C11) de l'autre.
EPIPHANY_FERIA_MARKERS = {
    "remansit puer jesus", "vota quaesumus domine supplicantis populi",
    "surge illuminare jerusalem", "manifeste magnum est pietatis sacramentum",
    "deus qui hodierna die unigenitum tuum gentibus stella duce revelasti",
    "1 cor 1-3", "paulus vocatus apostolus",
}
SANCTA_MARIA_MARKERS = {
    "laeva ejus sub capite meo", "speciosa facta es et suavis",
    "ab initio et ante saecula creata sum", "ave maris stella",
    "beata mater et intacta virgo", "ave maria gratia plena",
    "sancta maria succurre miseris", "concede nos famulos tuos",
    "quem terra pontus sidera", "eligit eam deus",
    "et praeelegit eam", "adiuvabit eam deus vultu suo",
    "et sic in sion firmata sum", "specie tua et pulchritudine tua",
    "deus qui salutis aeternae beatae mariae virginitate fecunda",
}

sancta_maria_epiphany = (d, hora, ref, port) ->
    -- Codex n. 23 : « Dies a 7 ad 12 ianuarii sunt feriae temporis
    -- Epiphaniae Domini » ; ces féries sont de IV classe (n. 64 a, Tabella
    -- n. 91), donc n. 78 y veut sainte Marie au sabbat.
    return false unless d.month == 1 and d.day >= 7 and d.day <= 12 and
        weekday(d) == 5
    r, p = words(ref), words(port)
    has_marker(r, EPIPHANY_FERIA_MARKERS) or
        has_marker(p, SANCTA_MARIA_MARKERS)

-- 8. Vigile de S. Laurent (III classe) au lieu de sainte Marie au sabbat, le
-- 9 août samedi (Codex nn. 32-33). Le port corrige DO (commit 3a4c5e0) ; la
-- table Transfer de DO remplace la vigile par la commémoration de S. Romain,
-- que sainte Marie écarte ensuite.
LAURENCE_VIGIL_MARKERS = {
    "in vigilia s laurentii", "adesto domine supplicationibus nostris",
    "beati laurentii martyris tui cuius praevenimus festivitatem",
    "abneget semetipsum", "qui vult post me venire",
}

vigil_laurence = (d, hora, ref, port) ->
    return false unless d.month == 8 and d.day == 9 and weekday(d) == 5
    r, p = words(ref), words(port)
    has_marker(r, SANCTA_MARIA_MARKERS) or
        has_marker(p, LAURENCE_VIGIL_MARKERS)

-- 9. Férie de la Passion au lieu de l'office de la Compassion, le vendredi
-- après le Ier dimanche de la Passion (Codex, calendrier : « Feria VI post
-- Dominicam I Passionis : Commemoratio Septem Dolorum B. Mariae Virg. —
-- Comm. » ; Variationes in calendario n. 5 l). Le port corrige DO (commit
-- 0376a6d), y compris les Vêpres et Complies de la veille, qui sont les
-- secondes Vêpres de la férie et non les premières de la fête.
COMPASSION_MARKERS = {
    "beatae mariae virginis de compassione", "stabat mater dolorosa",
    "vadam ad montem myrrhae", "dilectus meus candidus et rubicundus",
    "quo abiit dilectus tuus", "fasciculus myrrhae", "fulcite me floribus",
    "astiterunt reges terrae", "factum est cor meum tamquam cera liquescens",
    "quis credidit auditui nostro",
    "cum vidisset jesus matrem stantem juxta crucem",
}
PASSION_FERIA_MARKERS = {
    "feria sexta infra hebdomadam passionis", "commemoratio septem dolorum",
    "appropinquabat autem dies festus judaeorum",
    "nunc autem quaeritis me interficere",
}

passion_friday = (d, hora, ref, port) ->
    e = easter d.year
    return false if e == nil
    if d.n == add_days(e, -10).n
        return false unless hora == "vespera" or hora == "completorium"
    elseif d.n ~= add_days(e, -9).n
        return false
    r, p = words(ref), words(port)
    has_marker(r, COMPASSION_MARKERS) or has_marker(p, PASSION_FERIA_MARKERS)

-- 10. Aux Vêpres, oraison des Laudes au lieu de l'[Oratio 3] du Commun
-- (Codex n. 248 : « Ad alias Horas, sumitur oratio quae ponitur ad Laudes;
-- in feriis Quadragesimae et Passionis tamen, ad Vesperas, exstat oratio
-- propria »). DO prend l'oraison numérotée de l'Heure dans le Commun ; le
-- port corrige (commit 0376a6d). La signature est la fin de l'[Oratio 3] des
-- Communs de martyrs (C2a, C3) : « … solémnia cólimus, eórum apud te
-- intercessiónibus adiuvémur ». Les mots communs aux deux côtés (« qui »,
-- « Mártyrum tuórum ») sortent du diff, d'où cette signature, propre à
-- l'oraison numérotée et absente de l'oraison des Lauds.
VESPERS_ORATION_MARKER = [[
    solemnia colimus
]]

is_lent_or_passion_feria = (d) ->
    e = easter d.year
    return false if e == nil
    ash_wednesday = add_days e, -46
    return false if d.n < ash_wednesday.n or d.n > add_days(e, -1).n
    weekday(d) ~= 6

vespers_oration = (d, hora, ref, port) ->
    return false if hora ~= "vespera" or is_lent_or_passion_feria d
    r, p = words(ref), words(port)
    contiguous(r, words(VESPERS_ORATION_MARKER)) and
        not contiguous(p, words(VESPERS_ORATION_MARKER))

-- ---------------------------------------------------------------------------
-- Changements d'Office entier (07, 08, 09) : quand la substitution est celle
-- de tout le jour, une signature présente dans une Heure qualifie le jour :
-- les jeux de psaumes, capitules et répons qui ne portent aucun marqueur
-- propre relèvent de la même substitution. Les Heures rendues par le jour
-- (toutes, sauf les Vêpres et Complies de la veille du 09) reçoivent
-- l'identifiant.
-- ---------------------------------------------------------------------------

day_has_marker = (hours_and_runs, ref_markers, port_markers) ->
    for entry in *hours_and_runs
        for pair in *entry[2]
            return true if has_marker(words(pair[1]), ref_markers) or
                has_marker(words(pair[2]), port_markers)
    false

hour_tokens = (hours_and_runs, hora) ->
    ref_out, port_out = {}, {}
    for entry in *hours_and_runs
        h = ((entry[1] or "")\match "^%s*(.-)%s*$")\lower!
        continue unless h == hora
        for pair in *entry[2]
            for w in *words(pair[1])
                insert ref_out, w
            for w in *words(pair[2])
                insert port_out, w
    ref_out, port_out

day_hours = (hours_and_runs, id, only) ->
    out = {}
    for entry in *hours_and_runs
        h = ((entry[1] or "")\match "^%s*(.-)%s*$")\lower!
        continue if only and h ~= only[1] and h ~= only[2]
        out[h] = id
    out

rubricae_day = (date_iso, hours_and_runs) ->
    d = parse_iso date_iso
    return {} unless d
    -- 7-12 janvier, samedi : sainte Marie au sabbat contre la férie.
    if d.month == 1 and d.day >= 7 and d.day <= 12 and weekday(d) == 5 and
       day_has_marker(hours_and_runs, EPIPHANY_FERIA_MARKERS,
                      SANCTA_MARIA_MARKERS)
        return day_hours hours_and_runs, SANCTA_MARIA
    -- 9 août, samedi : vigile de S. Laurent contre sainte Marie au sabbat.
    if d.month == 8 and d.day == 9 and weekday(d) == 5 and
       day_has_marker(hours_and_runs, SANCTA_MARIA_MARKERS,
                      LAURENCE_VIGIL_MARKERS)
        return day_hours hours_and_runs, VIGIL_LAURENCE
    e = easter d.year
    if e ~= nil and (d.n == add_days(e, -9).n or d.n == add_days(e, -10).n) and
       day_has_marker(hours_and_runs, COMPASSION_MARKERS,
                      PASSION_FERIA_MARKERS)
        -- Vendredi : tout l'office. Veille : seulement Vêpres et Complies,
        -- qui sont les secondes Vêpres de la férie.
        only = if d.n == add_days(e, -10).n
            {"vespera", "completorium"}
        return day_hours hours_and_runs, PASSION_FRIDAY, only
    -- 10 : l'oraison des Vêpres (souvent coupée en plusieurs séries par le
    -- diff) est l'[Oratio 3] du Commun, que le port remplace par celle des
    -- Laudes ; la signature se lit sur l'ensemble des séries de l'Heure.
    unless is_lent_or_passion_feria d
        r, p = hour_tokens(hours_and_runs, "vespera")
        if contiguous(r, words(VESPERS_ORATION_MARKER)) and
           not contiguous(p, words(VESPERS_ORATION_MARKER))
            return {vespera: VESPERS_ORATION}
    {}

-- Règles du dépôt, dans l'ordre (la première qui reconnaît l'écart gagne).
RULES = {
    {LUNA, luna}, {ANTIPHON, antiphon}, {INITIA, initia},
    {COMMEMORATIO, privileged}, {COMMEMORATIO, privileged_corpus},
    {CONCURRENCE, concurrence}, {EMBER, ember},
    {TRANSFER, transfer_commemoration},
    {TRANSFER, annunciation_commemoration},
    {SEANT, seant},
    {SANCTA_MARIA, sancta_maria_epiphany},
    {VIGIL_LAURENCE, vigil_laurence},
    {PASSION_FRIDAY, passion_friday},
    {VESPERS_ORATION, vespers_oration},
}

-- Règles locales optionnelles (ERREURS_DO_EXTRA).
EXTRA_RULES = {}
EXTRA_CLASSIFY_DAY = nil

-- API partagée avec un module de règles locales (deuxième argument du chunk).
API = nil

-- Charge (ou recharge) le module de règles locales supplémentaires. `path`
-- vaut par défaut $ERREURS_DO_EXTRA ; sans chemin, aucune règle locale. Le
-- chunk reçoit `true` et l'API, pour que regles.moon réutilise exactement les
-- mêmes words/easter sans les dupliquer.
load_extra = (path) ->
    if path == nil
        path = os.getenv "ERREURS_DO_EXTRA"
    if path == nil or path == ""
        EXTRA_RULES = {}
        EXTRA_CLASSIFY_DAY = nil
        return
    loader = if path\match "%.moon$"
        require("moonscript").loadfile path
    else
        loadfile path
    chunk = assert loader, "module de règles locales introuvable : #{path}"
    module = chunk true, API
    unless type(module) == "table"
        error "#{path} ne retourne pas une table"
    rules = module.RULES
    unless type(rules) == "table"
        error "#{path} ne définit pas de liste RULES"
    for rule in *rules
        unless type(rule) == "table" and #rule == 2 and
               type(rule[1]) == "string" and type(rule[2]) == "function"
            error "règle locale mal formée dans #{path}"
    EXTRA_RULES = rules
    day = module.classify_day
    EXTRA_CLASSIFY_DAY = day if type(day) == "function"

classify_day = (date_iso, hours_and_runs) ->
    ids = concurrence_day date_iso, hours_and_runs
    for k, v in pairs (rubricae_day date_iso, hours_and_runs)
        ids[k] = v
    if EXTRA_CLASSIFY_DAY
        extra = EXTRA_CLASSIFY_DAY date_iso, hours_and_runs
        if type(extra) == "table"
            for k, v in pairs extra
                ids[k] = v
    ids

-- Identifiant de l'erreur DO documentée, ou nil si l'écart est inexpliqué.
classify = (date_iso, hora, ref, port) ->
    d = parse_iso date_iso
    return nil unless d
    h = ((hora or "")\match "^%s*(.-)%s*$")\lower!
    for rule in *RULES
        return rule[1] if rule[2] d, h, ref, port
    for rule in *EXTRA_RULES
        return rule[1] if rule[2] d, h, ref, port
    nil

API = {
    LUNA: LUNA, ANTIPHON: ANTIPHON, INITIA: INITIA,
    COMMEMORATIO: COMMEMORATIO, CONCURRENCE: CONCURRENCE,
    EMBER: EMBER, TRANSFER: TRANSFER, SEANT: SEANT,
    SANCTA_MARIA: SANCTA_MARIA, VIGIL_LAURENCE: VIGIL_LAURENCE,
    PASSION_FRIDAY: PASSION_FRIDAY, VESPERS_ORATION: VESPERS_ORATION,
    IDS: IDS,
    RULES: RULES,
    words: words, contiguous: contiguous, has_marker: has_marker,
    easter: easter, Date: Date, add_days: add_days, weekday: weekday,
    parse_iso: parse_iso,
    is_lent_or_passion_feria: is_lent_or_passion_feria,
    classify: classify, classify_day: classify_day, rubricae_day: rubricae_day,
    _load_extra: load_extra,
    extra_rules: -> EXTRA_RULES,
}

load_extra!

library = ...
if library
    return API

-- Local variables:
-- indent-tabs-mode: nil
-- End:
