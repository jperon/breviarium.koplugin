-- Découpage d'un office en pièces chantées (antienne, hymne, répons,
-- invitatoire) : module pur, sans KOReader ni SQLite, pour être utilisable
-- par le rendu HTML, la sonde dev-tools/cantus_probe.moon et les specs.
--
-- Le texte reçu est celui d'office_hours.office — avant normalizeStanzaBreaks
-- (htmlizeOffice) : les stances d'une hymne y sont séparées par des lignes
-- « _ », donc l'hymne entière tient dans un seul bloc, ce qui est justement
-- l'unité à hacher (clé identique au corpus DO, mesuré en J1).
--
-- Règles, justifiées par des exemples réels (voir docs/agents/cantus.md) :
--   antienne    : ligne « Ant. <texte> » ; le texte haché est <texte> sans le
--                 label. Dans une section Invitatorium, seule la PREMIÈRE
--                 antienne est une pièce : les autres « Ant. … » sont les
--                 refrains du psaume 94.
--   hymne       : corps du bloc après le titre [Hymnus…] ou la ligne
--                 « !Hymnus », moins la paire V./R. de verset finale.
--   répons      : lignes « R.br./R. », « * », « V. », « _ » qui se suivent ;
--                 un « R. » seul (grand répons de Matines) n'ouvre la pièce
--                 que si la médiante « * » suit, sur la même ligne ou la
--                 suivante ; la ligne « V. Glória Patri… » (développement de
--                 &Gloria par le port) est EXCLUE du texte haché, parce que
--                 &Gloria est supprimé par la normalisation DO ; le « R. »
--                 final qui la suit (parfois dans le bloc suivant) est inclus.
--
-- Pour un répons, l'unité porte aussi `groups` (les lignes réelles groupées
-- par partie liturgique : corps, verset, reprise, Gloria, corps final) et
-- `raw` (le texte DO du répons, avec « &Gloria1 » à la place de la ligne
-- développée par le port). C'est ce `raw` que gabc_lookup.lookup_responsory
-- doit recevoir : la clé du plan `response_parts` est calculée sur le texte
-- DO, pas sur celui que breviarium affiche. `groups` permet de remplacer
-- chaque partie séparément ; l'affichage garde les lignes originales (jamais
-- le texte normalisé renvoyé par l'API) là où il n'y a pas de segment.
--   antienne finale B.M.V. : corps de la section [Antiphona finalis B.M.V.]
--                 jusqu'au versicule (V./R./v.) qui la suit ; les « _ »
--                 internes séparent ses stances (le corpus la hache en
--                 entier, target_cle=entier).

cantus = {}

-- Nom d'heure affiché dans le texte -> identifiant interne (celui des
-- réglages et des clés de cache : « Vespera » au singulier, comme partout
-- dans occurrence/concurrence).
HORA_IDS =
    Matutinum: "Matutinum"
    Laudes: "Laudes"
    Prima: "Prima"
    Tertia: "Tertia"
    Sexta: "Sexta"
    Nona: "Nona"
    ["Vesperæ"]: "Vespera"
    Completorium: "Completorium"

cantus.HORA_IDS = HORA_IDS

-- Titre de section sans son commentaire : "[Hymnus{ex …}]" -> "Hymnus".
section_name = (line) ->
    title = line\match "^%[(.+)%]$"
    return nil unless title
    (title\match "^(.-)%s*{") or title

-- Nature d'une ligne à l'intérieur d'un répons, nil si ce n'en est pas une.
resp_part = (line) ->
    return "gloria" if line\match "^V%. Glória Patri"
    return "rbr" if line\match "^R%.br%. "
    return "r" if line\match "^R%. "
    return "star" if line\sub(1, 1) == "*"
    return "v" if line\match "^V%. "
    return "sep" if line == "_"
    nil

-- Un répons commence à « R.br. » ou à « R. » dont le corps porte la
-- médiante « * » (seule sur la ligne suivante, ou sur la même ligne suivie
-- du verset) : « R. Deo grátias. », « R. Amen. », « R. Et cum spíritu tuo. »
-- ne sont pas des pièces, pas plus que le versicule d'ouverture
-- (« R. Et os meum… / V. Deus… ») ou la réponse du Gloria (« R. Sicut erat… »).
is_resp_start = (lines, i) ->
    line = lines[i]
    return false unless line
    return false unless line\match "^R%."
    return true if line\match "^R%.br%."
    nxt = lines[i + 1]
    return false unless nxt
    return true if nxt\sub(1, 1) == "*"
    (line\find "*", 1, true) and ((nxt\match "^V%. ") != nil)

-- Collecte un répons à partir de la ligne i. Renvoie les lignes à hacher
-- (sans le Gloria Patri), l'indice de reprise, les réponses « R. » déjà vues
-- et si le répons attend encore son « R. » final (après Gloria, bloc suivant).
--
-- `raw_lines` est le texte DO (la ligne de Gloria développée par le port est
-- remplacée par son marqueur &Gloria1) ; `groups` découpe les lignes du bloc
-- en parties liturgiques, dans l'ordre du répons. La règle des transitions
-- est celle de raw_parts dans gabc_lookup : les « R. » en double avant le
-- premier verset font partie du corps, et seule la première « R. » après le
-- verset est la reprise.
collect_responsory = (lines, i) ->
    parts = {}
    raw_lines = {}
    groups = {}
    responses = {}
    gloria = false
    state = "corpus"
    group_first = i
    close_group = (kind, last) ->
        return if last < group_first
        slice = [lines[k] for k = group_first, last]
        groups[#groups + 1] = {
            :kind
            first: group_first
            last: last
            text: table.concat slice, "\n"
        }
    j = i
    while j <= #lines
        line = lines[j]
        kind = resp_part line
        break unless kind
        if kind == "gloria"
            close_group state, j - 1
            groups[#groups + 1] = {
                kind: "gloria"
                first: j
                last: j
                text: line
            }
            raw_lines[#raw_lines + 1] = "&Gloria1"
            state = "after_gloria"
            gloria = true
            group_first = j + 1
            j += 1
            continue
        if gloria and kind == "r"
            parts[#parts + 1] = line
            raw_lines[#raw_lines + 1] = line
            close_group "corpus", j
            j += 1
            break
        if state == "corpus" and kind == "v"
            close_group "corpus", j - 1
            state = "versus"
            group_first = j
        elseif state == "versus" and kind == "r"
            close_group "versus", j - 1
            state = "repetitio"
            group_first = j
        elseif state == "repetitio" and kind == "r"
            close_group "repetitio", j - 1
            state = "final"
            group_first = j
        parts[#parts + 1] = line
        -- Ligne de continuation « * … » : parseResponseParts (gabc) l'ajoute
        -- à la partie précédente, alors que raw_parts ignore une ligne « * »
        -- restée seule. On la colle donc à la dernière ligne réelle de
        -- `raw` (jamais au séparateur « _ ») : sans cela la clé du corps
        -- diffère du plan response_parts et le corps n'est jamais noté
        -- (Matines du 2026-12-13, « Qui ventúrus est »).
        if kind == "star" and #raw_lines > 0
            target = #raw_lines
            while target > 0 and raw_lines[target] == "_"
                target -= 1
            if target > 0
                raw_lines[target] = raw_lines[target] .. " " .. line
            else
                raw_lines[#raw_lines + 1] = line
        else
            raw_lines[#raw_lines + 1] = line
        responses[line] = true if kind == "r" or kind == "rbr"
        j += 1
    close_group state, j - 1
    { :parts, :raw_lines, :groups, next: j, :responses, :gloria }

-- Longueur du corps d'hymne : tout le bloc moins une éventuelle paire
-- V./R. de verset à la fin.
trim_versicle = (lines) ->
    n = #lines
    while n >= 2 and (lines[n]\match "^R%. ") and (lines[n - 1]\match "^V%. ")
        n -= 2
    n

-- Ligne-jeton des passes de rendu (psalmodia.replace, cantus.replaceUnits) :
-- un marqueur interne remplacé par son HTML à la fin, jamais du texte d'Office.
-- Le laisser hors d'une pièce, sinon il entre dans sa clé de recherche (une
-- hymne précédée d'un jeton ne correspond plus à aucune partition).
is_token = (line) -> line\sub(1, 1) == "\1"

-- Rubrique pure (`/:…:/`), p. ex. « Prima stropha sequentis hymni dicitur
-- flexis genibus. » avant une hymne : elle n'appartient pas au chant (la
-- normalisation la retire de la clé) et doit rester visible en mode cantus,
-- donc hors du corps remplacé par la partition.
is_rubric = (line) -> line\match("^/:.*:/$") != nil

-- Découpe un texte d'office en unités :
--   { hora, genre, text, block, first, last, extra }
-- `text` est ce qu'il faut hacher ; `block`/`first`/`last` désignent les
-- lignes (1-based, blocs non vides seulement) couvertes par la pièce et
-- `extra` les éventuelles lignes d'un autre bloc (le « R. » final d'un répons
-- séparé par une ligne vide).
cantus.units = (text) ->
    blocks = [b for b in (text .. "\n\n")\gmatch "(.-)\n\n" when b\match "%S"]
    units = {}
    hora = nil
    section = nil
    hymn_armed = false
    invit_done = false
    pending = nil
    bi = 0
    for block in *blocks
        lines = [line for line in block\gmatch "[^\n]+"]
        continue if #lines == 0
        bi += 1

        -- Suite d'un répons dont le « R. » final est dans ce bloc : c'est une
        -- reprise d'une des réponses déjà vues (le corps du R.br. pour les
        -- répons brefs, la réponse après le premier verset pour les répons
        -- longs).
        start = 1
        if pending
            first_line = lines[1]
            if first_line and (first_line\match "^R%. ") and pending.responses[first_line]
                pending.parts[#pending.parts + 1] = first_line
                pending.raw_lines[#pending.raw_lines + 1] = first_line
                pending.groups[#pending.groups + 1] = {
                    kind: "corpus"
                    block: bi
                    first: 1
                    last: 1
                    text: first_line
                }
                units[#units + 1] = {
                    hora: pending.hora
                    genre: "responsorium"
                    text: table.concat pending.parts, "\n"
                    raw: table.concat pending.raw_lines, "\n"
                    groups: pending.groups
                    block: pending.block
                    first: pending.first
                    last: pending.last
                    extra: { { block: bi, first: 1, last: 1 } }
                }
                -- Sauter, sans retirer : les unités suivantes gardent leurs indices.
                start = lines[2] == "_" and 3 or 2
            else
                -- Le port a omis le « R. » final : l'unité reste incomplète et
                -- ne correspondra à aucune clé ; on la rend quand même telle
                -- quelle pour que la sonde la signale.
                units[#units + 1] = {
                    hora: pending.hora
                    genre: "responsorium"
                    text: table.concat pending.parts, "\n"
                    raw: table.concat pending.raw_lines, "\n"
                    groups: pending.groups
                    block: pending.block
                    first: pending.first
                    last: pending.last
                    extra: {}
                }
            pending = nil

        i = start
        while i <= #lines
            line = lines[i]

            hora_name = line\match "^%-%-%- (.+) %-%-%-$"
            if hora_name
                hora = HORA_IDS[hora_name] or hora_name
                i += 1
                continue

            name = section_name line
            if name
                section = name
                hymn_armed = name == "Hymnus"
                invit_done = false
                i += 1
                continue

            -- Hymne : ligne « !Hymnus » (petites heures, Laudes/Vêpres : le
            -- titre de section est dans le bloc Capitulum précédent) ou corps
            -- suivant immédiatement un titre [Hymnus…].
            if line == "!Hymnus" or hymn_armed
                body_start = i + 1
                body_start = i if hymn_armed
                hymn_armed = false
                n = trim_versicle lines
                -- Les jetons de psalmodie voisins (rubrique rendue avant
                -- l'hymne, verset après Amen) et les rubriques restent
                -- dehors : ils sont remplacés plus tard et ne font pas
                -- partie de la pièce.
                while body_start <= n and (is_token(lines[body_start]) or is_rubric(lines[body_start]))
                    body_start += 1
                while n >= body_start and (is_token(lines[n]) or is_rubric(lines[n]))
                    n -= 1
                if n >= body_start
                    body = {}
                    for k = body_start, n
                        continue if is_token lines[k]
                        body[#body + 1] = lines[k]
                    if #body > 0
                        units[#units + 1] = {
                            hora: hora
                            genre: "hymnus"
                            text: table.concat body, "\n"
                            block: bi
                            first: body_start
                            last: n
                        }
                i = #lines + 1
                continue

            -- Te Deum de Matines : le bloc « !Te Deum » suivi du texte fixe
            -- (occurrence.TE_DEUM_TEXT). C'est une hymne comme les autres :
            -- la rubrique « Te Deum » reste affichée, le corps est remplacé
            -- par la partition s'il en a une. Le texte haché est exactement
            -- celui que gabc extrait, sans le label.
            if line == "!Te Deum"
                body = {}
                for k = i + 1, #lines
                    body[#body + 1] = lines[k]
                if #body > 0
                    units[#units + 1] = {
                        hora: hora
                        genre: "hymnus"
                        text: table.concat body, "\n"
                        block: bi
                        first: i + 1
                        last: #lines
                    }
                i = #lines + 1
                continue

            -- Antienne finale B.M.V. : corps de la section jusqu'au versicule
            -- (V./R./v.) qui la suit. Un « _ » n'est pas une fin de pièce : il
            -- sépare les stances de l'antienne (« Ave Regina cælorum » a un
            -- « _ » entre ses deux moitiés, et le couper là ne hashait que la
            -- première : clé 72adea95f8e37641 au lieu de 39cf56762d9b2a5d,
            -- pièce introuvable). Les « _ » sont sautés dans le texte haché,
            -- mais couverts par le remplacement (first..last) ; le versicule
            -- et l'oraison qui suivent restent en texte (LU pp. 273-275).
            if section == "Antiphona finalis B.M.V."
                body = {}
                k = i
                while k <= #lines and not (lines[k]\match "^[VRvr]%. ")
                    body[#body + 1] = lines[k] unless lines[k] == "_"
                    k += 1
                if #body > 0
                    units[#units + 1] = {
                        hora: hora
                        genre: "antiphona"
                        text: table.concat body, "\n"
                        block: bi
                        first: i
                        last: k - 1
                    }
                section = nil
                i = k
                continue

            if is_resp_start lines, i
                got = collect_responsory lines, i
                for group in *got.groups
                    group.block = bi
                if got.gloria and got.next > #lines
                    pending = {
                        :hora
                        parts: got.parts
                        raw_lines: got.raw_lines
                        groups: got.groups
                        block: bi
                        first: i
                        last: #lines
                        responses: got.responses
                    }
                else
                    units[#units + 1] = {
                        hora: hora
                        genre: "responsorium"
                        text: table.concat got.parts, "\n"
                        raw: table.concat got.raw_lines, "\n"
                        groups: got.groups
                        block: bi
                        first: i
                        last: got.next - 1
                    }
                i = got.next
                continue

            ant = line\match "^Ant%. (.+)$"
            if ant
                genre = "antiphona"
                if section == "Invitatorium"
                    genre = "invitatorium"
                    if invit_done
                        i += 1
                        continue
                    invit_done = true
                units[#units + 1] = {
                    :hora
                    :genre
                    text: ant
                    block: bi
                    first: i
                    last: i
                }
            i += 1
    units

-- Remplace dans `text` les lignes de chaque pièce pour laquelle
-- chant(unit) renvoie un HTML. Renvoie { text, tokens } : les lignes
-- remplacées deviennent une ligne-jeton, et tokens[jeton] donne le HTML à
-- rendre. chant(unit) renvoyant nil laisse la pièce intacte ; renvoyant ""
-- la supprime (échos d'une antienne déjà rendue, par exemple).
--
-- Pour un répons, chant peut renvoyer une TABLE indexée comme `unit.groups` :
-- chaque entrée est le HTML de la partie correspondante, une entrée absente
-- laissant les lignes de cette partie en texte (tel que le port les rend).
--
-- unit = { genre, text, hora, raw, groups } : le mínimum dont le rendu a
-- besoin pour chercher la partition ; les positions restent internes au
-- module.
-- Remplacement générique : `units` vient d'ici (cantus.units) ou du module
-- psalmodia (ses propres unités). Le préfixe des jetons permet d'enchaîner
-- deux passes sans collision (html.moon les fusionne dans une seule table).
cantus.replaceUnits = (text, units, chant, prefix) ->
    repls = {}
    tokens = {}
    n = 0
    prefix = prefix or "\1cantus:"
    putRepl = (block, first, last, token) ->
        repls[block] or= {}
        repls[block][first] = { :last, :token }
    for u in *units
        value = chant u
        continue unless value
        if u.groups and type(value) == "table"
            for i, part in ipairs u.groups
                html = value[i]
                continue unless html
                token = nil
                if html != ""
                    n += 1
                    token = "#{prefix}#{n}\1"
                    tokens[token] = html
                putRepl part.block, part.first, part.last, token
            continue
        token = nil
        if value != ""
            n += 1
            token = "#{prefix}#{n}\1"
            tokens[token] = value
        putRepl u.block, u.first, u.last, token
        for e in *(u.extra or {})
            putRepl e.block, e.first, e.last, nil
    out = {}
    bi = 0
    for block in (text .. "\n\n")\gmatch "(.-)\n\n"
        lines = [line for line in block\gmatch "[^\n]+"]
        if #lines == 0
            out[#out + 1] = block
            continue
        bi += 1
        r = repls[bi]
        unless r
            out[#out + 1] = block
            continue
        kept = {}
        i = 1
        while i <= #lines
            rep = r[i]
            if rep
                kept[#kept + 1] = rep.token if rep.token
                i = rep.last + 1
            else
                kept[#kept + 1] = lines[i]
                i += 1
        out[#out + 1] = table.concat kept, "\n"
    result = table.concat out, "\n\n"
    -- La découpe en blocs consomme les « \n\n » ; un nombre IMPAIR de sauts
    -- de ligne finaux en perd un (le mode texte n'en dépend pas, mais
    -- cantus.replace promet un texte identique quand rien n'est remplacé).
    trailing = 0
    while trailing < #text and text\sub(#text - trailing, #text - trailing) == "\n"
        trailing += 1
    result ..= "\n" if trailing % 2 == 1
    { text: result, :tokens }

-- API historique : même comportement, le callback recevant les unités de
-- cantus.units (genre antiphona/hymnus/responsorium/invitatorium).
cantus.replace = (text, chant) ->
    cantus.replaceUnits text, cantus.units(text), chant

-- Découpage d'un répons partagé avec psalmodia : la psalmodie doit exclure
-- exactement les lignes que la passe cantus reconnaît comme répons.
cantus.is_resp_start = is_resp_start
cantus.collect_responsory = collect_responsory

cantus
