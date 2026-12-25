local cantus = require("breviarium.render.cantus")
local psalmodia = { }
local lastNote
lastNote = function(gabc)
  local body = (gabc:match("^(.-)%(::%)")) or gabc
  local last = nil
  for grp in body:gmatch("%(([^%)]*)%)") do
    local clean = (grp:gsub("%b[]", ""))
    for c in clean:gmatch("[a-m]") do
      last = c
    end
  end
  return last
end
local modeKey
modeKey = function(value)
  local s = tostring(value or "")
  return (s:match("^(%d)")) or ((s:match("^[Pp]")) and "per") or nil
end
local toneOf
toneOf = function(gabc, hit_mode)
  if not (gabc) then
    return nil
  end
  local header = gabc:match("mode:%s*([%w%.%-]+)")
  local mode = (modeKey(header)) or (modeKey(hit_mode))
  if not (mode) then
    return nil
  end
  local _, ann = gabc:match("annotation:%s*(%d)([a-zA-Z%*]+)")
  local diff = ann or lastNote(gabc)
  if not (diff) then
    return nil
  end
  return {
    mode = mode,
    difference = diff,
    tone = tostring(mode) .. tostring(diff)
  }
end
psalmodia.modeKey = modeKey
local tone
tone = function(tones, gabc, hit_mode, opts)
  local raw = toneOf(gabc, hit_mode)
  if not (raw) then
    return nil
  end
  local mode_key = raw.mode
  if opts and opts.hora == "Matutinum" and mode_key == "3" and opts.day_name and (opts.day_name:match("^In Nativitate Domini")) then
    mode_key = "3m"
  end
  local base = tones.resolve(mode_key)
  if not (base) then
    return nil
  end
  local euouae = nil
  if tones.euouae_tokens then
    local toks = tones.euouae_tokens(gabc)
    if toks and #toks > 0 then
      euouae = table.concat(toks, " ")
    end
  end
  local euouae_diff = nil
  if tones.difference_of then
    euouae_diff = tones.difference_of(gabc, mode_key)
  end
  local key = euouae_diff
  if not (key) then
    for k in pairs(base.terminations) do
      if (k:lower()) == (raw.difference:lower()) then
        key = k
      end
    end
  end
  local euouae_unmatched = false
  if euouae and tones.difference_of and not euouae_diff then
    euouae_unmatched = true
  end
  if key then
    return {
      name = mode_key == raw.mode and tostring(raw.mode) .. tostring(key) or mode_key,
      mode = raw.mode,
      difference = key,
      read = raw.difference,
      antiphon_gabc = gabc,
      euouae = euouae,
      euouae_diff = euouae_diff,
      euouae_unmatched = euouae_unmatched
    }
  end
  return {
    name = mode_key,
    mode = raw.mode,
    difference = base.final,
    read = raw.difference,
    fallback = true,
    antiphon_gabc = gabc,
    euouae = euouae,
    euouae_diff = euouae_diff,
    euouae_unmatched = euouae_unmatched
  }
end
psalmodia.lastNote = lastNote
psalmodia.toneOf = toneOf
psalmodia.tone = tone
local seasonOf
seasonOf = function(name)
  if (name:match("Advent")) then
    return "Adventus"
  end
  if (name:match("Quadragesim")) or (name:match("Passion")) then
    return "Quadragesima"
  end
  if (name:match("Pasch")) or (name:match("Resurrection")) or (name:match("Ascension")) or (name:match("Pentecost")) then
    return "Pascha"
  end
  if name:match("Nativitate") then
    return "Nativitas"
  end
  return nil
end
local context
context = function(text)
  for line in (text or ""):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      if line:match("^%-%-%- .+ %-%-%-$") then
        _continue_0 = true
        break
      end
      local name, r = line:match("^(.+) ~ (.+)$")
      if name and r then
        return {
          rank = r,
          season = seasonOf(name),
          day_name = name
        }
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return { }
end
local hourContexts
hourContexts = function(text)
  local out = { }
  local hora = nil
  for line in (text or ""):gmatch("[^\n]+") do
    local header = line:match("^%-%-%- (.+) %-%-%-$")
    if header then
      hora = header == "Vesperæ" and "Vespera" or header
    else
      local name, r = line:match("^(.+) ~ (.+)$")
      if hora and name and r and not out[hora] then
        out[hora] = {
          day_name = name,
          rank = r,
          season = seasonOf(name)
        }
      end
    end
  end
  return out
end
local GOSPEL_CANTICLES = {
  Benedictus = true,
  Magnificat = true,
  ["Nunc dimittis"] = true
}
local canticleName
canticleName = function(section)
  local name = tostring(section or ""):match("^Canticum:%s*([^{]+)")
  if not (name) then
    return nil
  end
  return (name:gsub("%s+$", ""))
end
local isGospelCanticle
isGospelCanticle = function(section)
  return GOSPEL_CANTICLES[canticleName(section)] or false
end
local CLASS_RANK = {
  I = 1,
  II = 2,
  III = 3,
  IV = 4
}
local classOf
classOf = function(rank_name)
  local roman = tostring(rank_name or ""):match("([IVX]+)%.%s*classis")
  return roman and CLASS_RANK[roman] or nil
end
local SOLEMN_VERSICLES = {
  ["In Nativitate Domini"] = {
    "Crástina die delébitur | iníquitas terræ.",
    "Et regnábit super nos | Salvátor mundi.",
    "Notum fecit Dóminus, | allelúja.",
    "Salutáre suum, | allelúja."
  },
  ["In Epiphania Domini"] = {
    "Reges Tharsis et ínsulæ | múnera ófferent.",
    "Reges Arabum et Saba | dona addúcent."
  },
  ["S. Joseph Opificis"] = {
    "Solémnitas est hódie sancti Joseph, | allelúja.",
    "Qui mánibus suis Fílio Dei ministrávit, | allelúja.",
    "Ora pro nobis, sancte Joseph, | allelúja.",
    "Labórum nostrórum protéctor fidélis, | allelúja."
  },
  ["In Ascensione Domini"] = {
    "Ascéndit Deus in jubilatióne, | allelúja.",
    "Et Dóminus in voce tubæ, | allelúja."
  },
  ["Dominica Pentecostes"] = {
    "Repléti sunt omnes Spíritu Sancto, | allelúja.",
    "Et cœpérunt loqui, | allelúja.",
    "Loquebántur váriis linguis Apóstoli, | allelúja.",
    "Magnália Dei, | allelúja."
  },
  ["Festum Sanctissimi Corporis Christi"] = {
    "Panem de cælo præstitísti eis, | allelúja.",
    "Omne delectaméntum in se habéntem, | allelúja."
  },
  ["Sacratissimi Cordis Domini Nostri Jesu Christi"] = {
    "Tóllite jugum meum super vos | et díscite a me.",
    "Quia mitis sum | et húmilis Corde.",
    "Hauriétis | aquas in gáudio.",
    "De fóntibus | Salvatóris."
  },
  ["In Assumptione Beatæ Mariæ Virginis"] = {
    "Exaltáta est | sancta Dei Génetrix.",
    "Super choros Angelórum | ad cæléstia regna."
  },
  ["Omnium Sanctorum"] = {
    "Lætámini in Dómino, | et exsultáte justi.",
    "Et gloriámini | omnes recti corde.",
    "Exsultábunt Sancti | in glória.",
    "Lætabúntur | in cubílibus suis."
  }
}
local normalizeVersicle
normalizeVersicle = function(text)
  local s = tostring(text or "")
  s = (s:gsub("^%s+", ""))
  s = (s:gsub("%s+$", ""))
  s = (s:gsub("^[VvRr]%.%s*", ""))
  s = (s:gsub("allelúja", "allelúia"))
  s = (s:gsub("[,.;:]", ""))
  s = (s:gsub("|", " "))
  s = (s:gsub("%s+", " "))
  s = (s:gsub("^%s+", "")):gsub("%s+$", "")
  return s
end
local solemnVersicle
solemnVersicle = function(u, ctx)
  if not (u) then
    return nil
  end
  if not (u.hora == "Vespera") then
    return nil
  end
  local section = tostring(u.section or "")
  if not ((section:find("Capitulum Hymnus Versus", 1, true)) == 1) then
    return nil
  end
  if not (u.genre == "versicle") then
    return nil
  end
  local raw_day = ctx and ctx.day_name or ""
  local day = (tostring(raw_day)):match("^%s*(.-)%s*$")
  local list = SOLEMN_VERSICLES[day]
  if not (list) then
    return nil
  end
  local want = normalizeVersicle(u.text)
  for _index_0 = 1, #list do
    local entry = list[_index_0]
    if normalizeVersicle(entry) == want then
      return entry
    end
  end
  return nil
end
local versicleTone
versicleTone = function(u, ctx)
  if not (u) then
    return nil
  end
  local text = tostring(u.text or "")
  if (text:find(" * ", 1, true)) then
    return nil
  end
  if (text:find("R. Et lux perpétua * lúceat eis.", 1, true)) then
    return nil
  end
  if u.genre == "versicle_response" or u.key == "domine_exaudi" then
    return "simplex"
  end
  if (text:find("Et ne nos indúcas in tentatiónem", 1, true)) or (text:find("Sed líbera nos a malo", 1, true)) then
    return "simplex"
  end
  local hora = u.hora or ""
  local section = tostring(u.section or "")
  local place = false
  if hora == "Matutinum" then
    place = ((section:find("Psalmi cum lectionibus", 1, true)) == 1) or section == "Lectio 3" or section == "Lectio 6"
  elseif hora == "Laudes" or hora == "Vespera" then
    place = ((section:find("Capitulum Hymnus Versus", 1, true)) == 1) or ((section:find("Versus (In loco Capituli)", 1, true)) == 1)
  elseif hora == "Prima" or hora == "Tertia" or hora == "Sexta" or hora == "Nona" then
    place = ((section:find("Capitulum Responsorium Versus", 1, true)) == 1)
  end
  if not (place) then
    return "simplex"
  end
  ctx = ctx or { }
  local day = tostring(ctx.day_name or "")
  local rank = tostring(ctx.rank or "")
  if solemnVersicle(u, ctx) then
    return "solemnis"
  end
  if (day:find("Defunctorum", 1, true)) or (day:find("in Cena Domini", 1, true)) or (day:find("in Parasceve", 1, true)) or (day:find("Sabbato Sancto", 1, true)) then
    return "funebris"
  end
  if (rank:find("Dies Octavæ", 1, true)) then
    return "festivus"
  end
  if (day:find("Feria", 1, true)) or (day:find("Vigilia", 1, true)) or ((day:find("Sabbato", 1, true)) == 1) or (day:sub(-7) == "Sabbato") then
    return "simplex"
  end
  if not (rank ~= "") then
    return "simplex"
  end
  local n = classOf(rank)
  if n and n <= 3 then
    return "festivus"
  end
  return "simplex"
end
local solemnCanticle
solemnCanticle = function(section, rank_name)
  local name = canticleName(section)
  if not (name == "Benedictus" or name == "Magnificat") then
    return false
  end
  local n = classOf(rank_name)
  return n ~= nil and n <= 2
end
psalmodia.GOSPEL_CANTICLES = GOSPEL_CANTICLES
psalmodia.SOLEMN_VERSICLES = SOLEMN_VERSICLES
psalmodia.canticleName = canticleName
psalmodia.isGospelCanticle = isGospelCanticle
psalmodia.classOf = classOf
psalmodia.solemnVersicle = solemnVersicle
psalmodia.versicleTone = versicleTone
psalmodia.solemnCanticle = solemnCanticle
local benedicamusKey
benedicamusKey = function(ctx)
  local rank, season, hora = ctx.rank or "", ctx.season or "", ctx.hora or ""
  local day = ctx.day_name or ""
  if hora == "Completorium" then
    return "benedicamus_completorium"
  end
  if (hora:match("^Prima$")) or (hora:match("^Tertia$")) or (hora:match("^Sexta$")) or (hora:match("^Nona$")) then
    return "benedicamus_minor"
  end
  local laudes = (hora == "Laudes")
  if (day:match("Feria")) and season ~= "Pascha" then
    return "benedicamus_feria"
  end
  if (season == "Adventus" or season == "Quadragesima") and (day:match("Dominica")) then
    return "benedicamus_advent"
  end
  if season == "Pascha" then
    return "benedicamus_pascha"
  end
  if (rank:match("^I%.")) then
    return laudes and "benedicamus_1_laudes" or "benedicamus_1"
  end
  if (rank:match("^II%.")) then
    return laudes and "benedicamus_2_laudes" or "benedicamus_2"
  end
  if (rank:match("^III%.")) then
    return laudes and "benedicamus_3_laudes" or "benedicamus_3"
  end
  return "benedicamus_minor"
end
local fixedKey
fixedKey = function(line, ctx)
  local plain = (((tostring(line or ""):gsub("%+", "")):gsub("%s+", " ")))
  ctx = ctx or { }
  if (plain:match("^V%.? Deus in adjutórium")) or (plain:match("^V%.? Deus, in adjutórium")) then
    if ctx.hora == "Completorium" then
      return "deus_simple"
    end
    local rank, season = ctx.rank or "", ctx.season or ""
    local festal = (rank:match("Dominica")) or (rank:match("^I%.")) or (rank:match("^II%.")) or (rank:match("^III%.")) or season ~= ""
    return festal and "deus_festal" or "deus_simple"
  end
  if (plain:match("^V%.? Dómine, lábia")) or (plain:match("^V%.? Dómine lábia")) then
    return "domine_labia"
  end
  if (plain:match("^V%.? Convérte nos")) then
    return "converte_nos"
  end
  if (plain:match("^V%.? Jube, Dómine, benedícere")) or (plain:match("^V%.? Jube Dómine, benedícere")) then
    return "jube_domne"
  end
  if (plain:match("^V%.? [JI]ube,? domne, benedícere")) or (plain:match("^V%.? [JI]ube, Dómine, benedícere")) then
    return "jube_domne"
  end
  if (plain:match("^Benedictio%.%s*Noctem")) then
    return "noctem_quietam"
  end
  if (plain:match("^V%.? Adjutórium nostrum")) then
    return "adjutorium_nostrum"
  end
  if (plain:match("^V%.? Benedicámus Dómino")) then
    return benedicamusKey(ctx)
  end
  if (plain:match("^V%.? Fidélium ánim")) then
    return "fidelium_animae"
  end
  if (plain:match("^V%.? Dómine, exáudi oratiónem meam")) then
    return "domine_exaudi"
  end
  if (plain:match("^V%.? Dóminus vobíscum")) then
    return "dominus_vobiscum"
  end
  return nil
end
psalmodia.context = context
psalmodia.hourContexts = hourContexts
psalmodia.fixedKey = fixedKey
psalmodia.benedicamusKey = benedicamusKey
local ID_BY_KEY = {
  jube_domne = 900206,
  noctem_quietam = 900207,
  converte_nos = 900205
}
local idOf
idOf = function(key)
  return ID_BY_KEY[key]
end
psalmodia.idOf = idOf
local versicleId
versicleId = function(text, conditions)
  if not (text) then
    return nil
  end
  local s = tostring(text)
  if not ((s:find("Custódi nos", 1, true)) or (s:find("Custodi nos", 1, true))) then
    return nil
  end
  if conditions and conditions.tempus_paschale then
    return 900204
  end
  return 900203
end
psalmodia.versicleId = versicleId
local completeCustodi
completeCustodi = function(gabc)
  if not (gabc) then
    return gabc
  end
  local v_part, r_part = gabc:match("^(.-<sp>R/</sp>%.?)(.*)$")
  if not (v_part and r_part) then
    return gabc
  end
  local cadence = nil
  for grp in v_part:gmatch("%(([^%)]*)%)") do
    if (grp:match("[a-mA-M]")) then
      cadence = grp
    end
  end
  if not (cadence) then
    return gabc
  end
  local label, rest = r_part:match("^(%s*%(%s*%))(%s*.-)$")
  if not (label) then
    label, rest = "", r_part
  end
  for grp in rest:gmatch("%(([^%)]*)%)") do
    if (grp:match("[a-mA-M]")) then
      return gabc
    end
  end
  local trimmed = rest
  while true do
    local t = trimmed:gsub("%s+%(%s*%)%s*$", "")
    if t == trimmed then
      break
    end
    trimmed = t
  end
  local groups = 0
  for _ in trimmed:gmatch("%(%s*%)") do
    groups = groups + 1
  end
  if groups == 0 then
    return gabc
  end
  local i = 0
  local filled = trimmed:gsub("%(%s*%)", function()
    i = i + 1
    return (i == groups) and "(" .. tostring(cadence) .. ")" or "(f)"
  end)
  return v_part .. label .. filled
end
psalmodia.completeCustodi = completeCustodi
local verse_line
verse_line = function(line)
  return line:match("^/:%d+:%d+[a-z]?:/%s+(.+)$")
end
local verse_number
verse_number = function(line)
  return tostring(line or ""):match("^/:(%d+:%d+)[a-z]?:/")
end
psalmodia.verseNumber = verse_number
local cleanVerse
cleanVerse = function(text, opts)
  local s = tostring(text or "")
  s = s:gsub("/:/%:?(%(%d+[a-z]?%)):?:?/:/", "")
  s = s:gsub("/:(.-):/", "")
  s = s:gsub("/:(.-):/", "")
  s = s:gsub("%+", "")
  if opts and opts.noted then
    local _list_0 = {
      "%.",
      ",",
      ";",
      ":",
      "!",
      "%?"
    }
    for _index_0 = 1, #_list_0 do
      local p = _list_0[_index_0]
      s = s:gsub(tostring(p) .. "%s*%*", " *")
      s = s:gsub(tostring(p) .. "%s*†", " †")
    end
    s = s:gsub("[%p]+%s*$", "")
  end
  s = s:gsub("%s*%*%s*", " * ")
  s = s:gsub("%s*†%s*", " † ")
  s = s:gsub("%s%s+", " ")
  s = s:gsub("^%s+", "")
  return (s:gsub("%s+$", ""))
end
psalmodia.cleanVerse = cleanVerse
local FOLD_ACCENTS = {
  ["á"] = "a",
  ["à"] = "a",
  ["â"] = "a",
  ["ä"] = "a",
  ["ã"] = "a",
  ["å"] = "a",
  ["ā"] = "a",
  ["ă"] = "a",
  ["ą"] = "a",
  ["Á"] = "a",
  ["À"] = "a",
  ["Â"] = "a",
  ["Ä"] = "a",
  ["Ã"] = "a",
  ["Å"] = "a",
  ["Ā"] = "a",
  ["Ă"] = "a",
  ["Ą"] = "a",
  ["é"] = "e",
  ["è"] = "e",
  ["ê"] = "e",
  ["ë"] = "e",
  ["ē"] = "e",
  ["ĕ"] = "e",
  ["ę"] = "e",
  ["ě"] = "e",
  ["É"] = "e",
  ["È"] = "e",
  ["Ê"] = "e",
  ["Ë"] = "e",
  ["Ē"] = "e",
  ["Ĕ"] = "e",
  ["Ę"] = "e",
  ["Ě"] = "e",
  ["í"] = "i",
  ["ì"] = "i",
  ["î"] = "i",
  ["ï"] = "i",
  ["ī"] = "i",
  ["ĭ"] = "i",
  ["į"] = "i",
  ["Í"] = "i",
  ["Ì"] = "i",
  ["Î"] = "i",
  ["Ï"] = "i",
  ["Ī"] = "i",
  ["Ĭ"] = "i",
  ["Į"] = "i",
  ["ó"] = "o",
  ["ò"] = "o",
  ["ô"] = "o",
  ["ö"] = "o",
  ["õ"] = "o",
  ["ō"] = "o",
  ["ŏ"] = "o",
  ["ǫ"] = "o",
  ["Ó"] = "o",
  ["Ò"] = "o",
  ["Ô"] = "o",
  ["Ö"] = "o",
  ["Õ"] = "o",
  ["Ō"] = "o",
  ["Ŏ"] = "o",
  ["Ǫ"] = "o",
  ["ú"] = "u",
  ["ù"] = "u",
  ["û"] = "u",
  ["ü"] = "u",
  ["ū"] = "u",
  ["ŭ"] = "u",
  ["ů"] = "u",
  ["Ú"] = "u",
  ["Ù"] = "u",
  ["Û"] = "u",
  ["Ü"] = "u",
  ["Ū"] = "u",
  ["Ŭ"] = "u",
  ["Ů"] = "u",
  ["ý"] = "y",
  ["ÿ"] = "y",
  ["Ý"] = "y",
  ["Ÿ"] = "y",
  ["ñ"] = "n",
  ["Ñ"] = "n",
  ["ç"] = "c",
  ["Ç"] = "c",
  ["ś"] = "s",
  ["š"] = "s",
  ["Ś"] = "s",
  ["Š"] = "s",
  ["ź"] = "z",
  ["ż"] = "z",
  ["Ź"] = "z",
  ["Ż"] = "z",
  ["ł"] = "l",
  ["Ł"] = "l",
  ["ř"] = "r",
  ["Ř"] = "r"
}
local foldLatin
foldLatin = function(text)
  local s = tostring(text or "")
  s = s:gsub("Æ", "AE")
  s = s:gsub("æ", "ae")
  s = s:gsub("Œ", "OE")
  s = s:gsub("œ", "oe")
  for src, dst in pairs(FOLD_ACCENTS) do
    s = s:gsub(src, dst)
  end
  return s:lower()
end
local comparisonTokens
comparisonTokens = function(text)
  local s = tostring(text or "")
  s = s:gsub("{:[^}]*:}", "")
  s = s:gsub("/:(.-):/", "")
  s = s:gsub("/:(.-):/", "")
  local toks = { }
  for raw in s:gmatch("%S+") do
    local word = (foldLatin(raw)):gsub("[^a-z]", "")
    toks[#toks + 1] = {
      raw = raw,
      word = word ~= "" and word or nil
    }
  end
  return toks
end
local comparisonWords
comparisonWords = function(text)
  local tokens = comparisonTokens(text)
  local words = { }
  local star = nil
  for i, t in ipairs(tokens) do
    if t.word then
      words[#words + 1] = {
        word = t.word,
        token = i
      }
    end
    if t.raw:find("*", 1, true) then
      star = i
    end
  end
  return {
    words = words,
    tokens = tokens,
    star = star
  }
end
local joinFrom
joinFrom = function(tokens, first)
  local out = { }
  for i = first, #tokens do
    out[#out + 1] = tokens[i].raw
  end
  return table.concat(out, " ")
end
local textWords
textWords = function(text)
  local out = { }
  local _list_0 = comparisonTokens(text)
  for _index_0 = 1, #_list_0 do
    local t = _list_0[_index_0]
    if t.word then
      out[#out + 1] = t.word
    end
  end
  return table.concat(out, " ")
end
local MODE_BY_TEXT = { }
MODE_BY_TEXT[textWords("Deus autem noster * in cælo: ómnia quæcúmque vóluit, fecit.")] = "per"
local modeForText
modeForText = function(text)
  return MODE_BY_TEXT[textWords(text)]
end
local modeFor
modeFor = function(hit_mode, antiphon)
  if modeKey(hit_mode) then
    return hit_mode
  end
  return modeForText(antiphon) or hit_mode
end
psalmodia.textWords = textWords
psalmodia.MODE_BY_TEXT = MODE_BY_TEXT
psalmodia.modeForText = modeForText
psalmodia.modeFor = modeFor
local psalmOpening
psalmOpening = function(antiphon, verse, opts)
  if opts and opts.paschal then
    return nil
  end
  local ant
  do
    local _accum_0 = { }
    local _len_0 = 1
    local _list_0 = comparisonWords(antiphon).words
    for _index_0 = 1, #_list_0 do
      local w = _list_0[_index_0]
      _accum_0[_len_0] = w.word
      _len_0 = _len_0 + 1
    end
    ant = _accum_0
  end
  if #ant == 0 then
    return nil
  end
  local v = comparisonWords(verse)
  if #v.words == 0 then
    return nil
  end
  for i, w in ipairs(ant) do
    if not (v.words[i] and v.words[i].word == w) then
      return nil
    end
  end
  local n = #ant
  local first_half = #v.words
  if v.star then
    first_half = 0
    local _list_0 = v.words
    for _index_0 = 1, #_list_0 do
      local w = _list_0[_index_0]
      if w.token <= v.star then
        first_half = first_half + 1
      end
    end
  end
  if n >= #v.words then
    return {
      skip = true
    }
  end
  if n < first_half then
    return {
      text = joinFrom(v.tokens, v.words[n + 1].token),
      intone = false
    }
  end
  if n == first_half then
    return {
      text = verse,
      cut = "last"
    }
  end
  local rest = joinFrom(v.tokens, v.words[n + 1].token)
  return {
    text = "a * " .. rest,
    intone = false,
    cut = "first"
  }
end
psalmodia.foldLatin = foldLatin
psalmodia.comparisonWords = comparisonWords
psalmodia.psalmOpening = psalmOpening
local cutFirstMember
cutFirstMember = function(gabc, which)
  if not (gabc) then
    return gabc
  end
  local first, last = nil, nil
  local pos = 1
  while true do
    local s, e = gabc:find("%(;%)", pos)
    if not (s) then
      break
    end
    first = first or {
      s,
      e
    }
    last = {
      s,
      e
    }
    pos = e + 1
  end
  local chosen = which == "first" and first or last
  if not (chosen) then
    return gabc
  end
  local clef = gabc:match("^%s*(%b())")
  local body = gabc:sub(chosen[2] + 1)
  return (clef or "") .. body
end
psalmodia.cutFirstMember = cutFirstMember
local LATIN_LOWER = {
  ["Á"] = "á",
  ["À"] = "à",
  ["Â"] = "â",
  ["Ä"] = "ä",
  ["Ã"] = "ã",
  ["Å"] = "å",
  ["Ā"] = "ā",
  ["Ă"] = "ă",
  ["Ą"] = "ą",
  ["É"] = "é",
  ["È"] = "è",
  ["Ê"] = "ê",
  ["Ë"] = "ë",
  ["Ē"] = "ē",
  ["Ĕ"] = "ĕ",
  ["Ę"] = "ę",
  ["Ě"] = "ě",
  ["Í"] = "í",
  ["Ì"] = "ì",
  ["Î"] = "î",
  ["Ï"] = "ï",
  ["Ī"] = "ī",
  ["Ĭ"] = "ĭ",
  ["Į"] = "į",
  ["Ó"] = "ó",
  ["Ò"] = "ò",
  ["Ô"] = "ô",
  ["Ö"] = "ö",
  ["Õ"] = "õ",
  ["Ō"] = "ō",
  ["Ŏ"] = "ŏ",
  ["Ǫ"] = "ǫ",
  ["Ú"] = "ú",
  ["Ù"] = "ù",
  ["Û"] = "û",
  ["Ü"] = "ü",
  ["Ū"] = "ū",
  ["Ŭ"] = "ŭ",
  ["Ů"] = "ů",
  ["Ý"] = "ý",
  ["Ÿ"] = "ÿ",
  ["Ñ"] = "ñ",
  ["Ç"] = "ç",
  ["Ś"] = "ś",
  ["Š"] = "š",
  ["Ź"] = "ź",
  ["Ż"] = "ż",
  ["Ł"] = "ł",
  ["Ř"] = "ř",
  ["Æ"] = "æ",
  ["Œ"] = "œ"
}
local CLOSING = {
  ["<"] = ">",
  ["("] = ")",
  ["["] = "]"
}
local letterAt
letterAt = function(s, i)
  local b = s:byte(i)
  if not (b) then
    return nil
  end
  if b < 0x80 then
    local c = s:sub(i, i)
    if c:match("^%a$") then
      return c, 1
    end
    return nil
  end
  local n = 2
  if b >= 0xe0 then
    n = 3
  end
  if b >= 0xf0 then
    n = 4
  end
  local c = s:sub(i, i + n - 1)
  if FOLD_ACCENTS[c] or c == "Æ" or c == "æ" or c == "Œ" or c == "œ" then
    return c, n
  end
  return nil
end
local lowerLetter
lowerLetter = function(ch)
  if #ch == 1 then
    return ch:lower()
  end
  return LATIN_LOWER[ch] or ch
end
local firstWordHasNotes
firstWordHasNotes = function(body)
  local i = 1
  local started = false
  while i <= #body do
    local c = body:sub(i, i)
    if CLOSING[c] or c == "%" then
      local close = c == "%" and "\n" or CLOSING[c]
      local stop = body:find(close, i, true)
      if c == "(" and started and stop then
        return true
      end
      i = (stop or #body) + 1
    else
      local letter, n = letterAt(body, i)
      if letter then
        started = true
        i = i + n
      elseif started and c:match("%s") then
        return false
      else
        i = i + 1
      end
    end
  end
  return false
end
local lowerFirstWord
lowerFirstWord = function(body)
  if not (firstWordHasNotes(body)) then
    return body
  end
  local out = { }
  local i = 1
  local first = true
  while i <= #body do
    local _continue_0 = false
    repeat
      local c = body:sub(i, i)
      if c == "<" or c == "(" or c == "[" or c == "%" then
        local close = c == "%" and "\n" or CLOSING[c]
        local stop = body:find(close, i, true)
        if not (stop) then
          stop = #body
        end
        out[#out + 1] = body:sub(i, stop)
        i = stop + 1
        _continue_0 = true
        break
      end
      local letter, n = letterAt(body, i)
      if letter then
        if first then
          first = false
          out[#out + 1] = letter
        else
          out[#out + 1] = lowerLetter(letter)
        end
        i = i + n
        _continue_0 = true
        break
      end
      if not first and c:match("%s") then
        out[#out + 1] = body:sub(i)
        break
      end
      out[#out + 1] = c
      i = i + 1
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return table.concat(out)
end
local withoutInitial
withoutInitial = function(gabc)
  if not (gabc) then
    return gabc
  end
  local source = tostring(gabc)
  local has_header = (source:match("^[ \t]*%%")) or (source:match("\n[ \t]*%%"))
  if not (has_header) then
    return "initial-style: 0;\n%%\n" .. lowerFirstWord(source)
  end
  local out = { }
  local body = { }
  local in_header = true
  local replaced = false
  for line in (source .. "\n"):gmatch("([^\n]*)\n") do
    if in_header and (line:match("^[ \t]*%%+[ \t\r]*$")) then
      if not (replaced) then
        out[#out + 1] = "initial-style: 0;"
      end
      out[#out + 1] = line
      replaced = true
      in_header = false
    elseif in_header and (line:match("^[ \t]*initial%-style[ \t]*:")) then
      if not (replaced) then
        out[#out + 1] = "initial-style: 0;"
        replaced = true
      end
    elseif in_header then
      out[#out + 1] = line
    else
      body[#body + 1] = line
    end
  end
  if #body > 0 then
    out[#out + 1] = lowerFirstWord(table.concat(body, "\n"))
  end
  return table.concat(out, "\n")
end
psalmodia.withoutInitial = withoutInitial
local headerAndBody
headerAndBody = function(source)
  local _list_0 = {
    "\n[ \t]*%%[ \t]*\n",
    "^[ \t]*%%[ \t]*\n",
    "\n[ \t]*%%[ \t]*$",
    "^[ \t]*%%[ \t]*$"
  }
  for _index_0 = 1, #_list_0 do
    local pat = _list_0[_index_0]
    local first, last = source:find(pat)
    if first then
      return source:sub(1, last), source:sub(last + 1)
    end
  end
  local cut = source:find("%%", 1, true)
  if cut then
    return source:sub(1, cut + 1), source:sub(cut + 2)
  end
  return "", source
end
local LABEL_V = "<sp>V/</sp>."
local LABEL_R = "<sp>R/</sp>."
local labelFor
labelFor = function(letter)
  return (tostring(letter):lower() == "v") and LABEL_V or LABEL_R
end
local stripGenreLabel
stripGenreLabel = function(body)
  local prefix, rest = body:match("^(%s*%b()%s*)(.*)$")
  if not (prefix) then
    prefix, rest = "", body
  end
  local _list_0 = {
    "^<i>%s*Ant%.%s*</i>%s*%(%)%s*",
    "^<i>%s*Ant%.%s*</i>%s*",
    "^Ant%.%s*%(%)%s*"
  }
  for _index_0 = 1, #_list_0 do
    local pattern = _list_0[_index_0]
    rest = rest:gsub(pattern, "")
  end
  return prefix .. rest
end
local normalizeOfficeLabels
normalizeOfficeLabels = function(gabc)
  if not (gabc) then
    return gabc
  end
  local header, body = headerAndBody(tostring(gabc))
  body = stripGenreLabel(body)
  body = body:gsub("%$?℣%.?", LABEL_V)
  body = body:gsub("%$?℟%.?", LABEL_R)
  body = body:gsub("<sp>%s*([VvRr])%s*/?%s*</sp>%.?", labelFor)
  body = body:gsub("([VvRr])/%.", labelFor)
  body = body:gsub("(<sp>[VR]/</sp>%.%s*)%( %s*%)", "%1()")
  return header .. body
end
psalmodia.normalizeOfficeLabels = normalizeOfficeLabels
local officeLabel
officeLabel = function(text)
  local s = tostring(text or "")
  if s:match("^%s*[Vv]%.") then
    return "℣"
  end
  if s:match("^%s*[Rr]%.") then
    return "℟"
  end
  return nil
end
psalmodia.officeLabel = officeLabel
local firstSyllable
firstSyllable = function(body)
  local rest = body:gsub("^%s*%b()%s*", "")
  return rest:match("^(.-)%([^%)]*%)") or rest
end
local hasOfficeLabel
hasOfficeLabel = function(body)
  local first = firstSyllable(body)
  while true do
    local stripped = first:gsub("^%s*<[cbi]>%s*", "")
    if stripped == first then
      break
    end
    first = stripped
  end
  if first:match("^%s*[℣℟]") then
    return true
  end
  if first:match("^%s*<sp>%s*[VvRr]%s*/?%s*</sp>") then
    return true
  end
  return (first:match("^%s*[VvRr]%.")) ~= nil
end
local hasInitial
hasInitial = function(header, body)
  if header:match("initial%-style%s*:%s*0%s*;") then
    return false
  end
  local first = (firstSyllable(body)):gsub("<[^>]->", "")
  return (first:match("^%s*%a")) ~= nil
end
local ensureOfficeLabel
ensureOfficeLabel = function(gabc, label)
  if not (gabc and label) then
    return gabc
  end
  label = normalizeOfficeLabels(tostring(label))
  local header, body = headerAndBody(tostring(gabc))
  if hasOfficeLabel(body) then
    return gabc
  end
  if hasInitial(header, body) then
    return gabc
  end
  local prefix, rest = body:match("^(%s*%b()%s*)(.*)$")
  if not (prefix) then
    prefix, rest = "", body
  end
  return header .. prefix .. label .. " " .. rest
end
psalmodia.ensureOfficeLabel = ensureOfficeLabel
local lyricSyllables
lyricSyllables = function(body)
  local syllables = { }
  local pos = 1
  while true do
    local open = body:find("(", pos, true)
    if not (open) then
      break
    end
    local close = body:find(")", open + 1, true)
    if not (close) then
      break
    end
    local text = body:sub(pos, open - 1)
    text = text:gsub("<[^>]->", "")
    local word = text:gsub("[^%a]", "")
    word = word:lower()
    if word ~= "" then
      syllables[#syllables + 1] = {
        start = pos,
        word = word
      }
    end
    pos = close + 1
  end
  return syllables
end
local EUOUAE_LYRIC = {
  "e",
  "u",
  "o",
  "u",
  "a",
  "e"
}
local euouaeStart
euouaeStart = function(body)
  local tagged = nil
  for found in body:gmatch("()<eu>") do
    tagged = found
  end
  if tagged then
    return tagged
  end
  local syllables = lyricSyllables(body)
  if #syllables < 6 then
    return nil
  end
  local first = #syllables - 5
  for i = 1, 6 do
    if syllables[first + i - 1].word ~= EUOUAE_LYRIC[i] then
      return nil
    end
  end
  return syllables[first].start
end
local finishAtDoubleBar
finishAtDoubleBar = function(body)
  local last = nil
  for pos in body:gmatch("()::") do
    last = pos
  end
  if last then
    local close = body:find(")", last + 1, true)
    if close then
      return body:sub(1, close)
    end
  end
  body = body:gsub("%s+$", "")
  local replaced = body:gsub("%(([:;,]?)%)$", "(::)")
  if replaced ~= body then
    return replaced
  end
  return body .. " (::)"
end
local withoutIntonationStar
withoutIntonationStar = function(body)
  body = body:gsub("<v>\\greheightstar</v>", "")
  body = body:gsub("%{%*%}", "")
  return body:gsub("%*", "")
end
local antiphonRepeat
antiphonRepeat = function(gabc)
  if not (gabc) then
    return gabc
  end
  local header, body = headerAndBody(tostring(gabc))
  while true do
    local start = euouaeStart(body)
    if not (start) then
      break
    end
    body = finishAtDoubleBar(body:sub(1, start - 1))
  end
  return header .. withoutIntonationStar(body)
end
psalmodia.antiphonRepeat = antiphonRepeat
local isBarGroup
isBarGroup = function(group)
  local content = group:match("^%((.*)%)$")
  if not (content) then
    return false
  end
  if not (content:match("[:;,]")) then
    return false
  end
  return (content:match("^[%s:;,.%-%+Zz]*$")) ~= nil
end
local findPaschalLabel
findPaschalLabel = function(source)
  local found = nil
  for start, label, stop in source:gmatch("()<i%s*>([^<]*)</i%s*>()") do
    if label:match("^%s*Extra%.?%s+T%.%s*P%.%s*[:%.]?%s*$") then
      found = nil
    elseif label:match("^%s*T%.%s*P%.%s*[:%.]?%s*$") then
      found = {
        start = start,
        stop = stop
      }
    end
  end
  return found
end
local paschalTail
paschalTail = function(gabc, paschal)
  if not (gabc) then
    return gabc
  end
  local source = tostring(gabc)
  local marker = findPaschalLabel(source)
  if not (marker) then
    return source
  end
  local before = source:sub(1, marker.start - 1)
  local after = source:sub(marker.stop + 1)
  if paschal then
    if before:match("%s$") then
      after = after:gsub("^%s+", "")
    end
    return before .. after
  end
  local euouae_start = euouaeStart(after)
  local euouae = euouae_start and after:sub(euouae_start) or ""
  local head = before:gsub("%s+$", "")
  head = head:gsub("(%s*)(%b())(%s*)$", function(space, group, trail)
    if isBarGroup(group) then
      return ""
    else
      return space .. group .. trail
    end
  end)
  head = head:gsub("%s+$", "")
  if (head:match("(%(%s*[:;,.%-%+Zz]*%s*%))$")) then
    head = head:gsub("%(%s*[:;,.%-%+Zz]*%s*%))$", "(::)")
  else
    head = head .. " (::)"
  end
  if euouae ~= "" then
    return head .. " " .. euouae
  else
    return head
  end
end
psalmodia.isBarGroup = isBarGroup
psalmodia.findPaschalLabel = findPaschalLabel
psalmodia.paschalTail = paschalTail
local isDecorationGroup
isDecorationGroup = function(group)
  local content = group:match("^%((.*)%)$")
  if not (content) then
    return false
  end
  if isBarGroup(group) then
    return true
  end
  if content:match("^%s*$") then
    return true
  end
  if content:match("^%s*[cf]b?%d%s*$") then
    return true
  end
  if content:match("^%s*[a-mA-M]%+%s*$") then
    return true
  end
  return (content:match("^%s*[Zz]%s*$")) ~= nil
end
local stripLeadingDecoration
stripLeadingDecoration = function(body)
  body = body:gsub("^%s+", "")
  while true do
    local group, rest = body:match("^(%b())(.*)$")
    if not (group and isDecorationGroup(group)) then
      break
    end
    body = rest:gsub("^%s+", "")
  end
  return body
end
local stripTrailingDecoration
stripTrailingDecoration = function(body)
  body = body:gsub("%s+$", "")
  while true do
    local head, group = body:match("^(.-)%s*(%b())%s*$")
    if not (group) then
      break
    end
    local content = group:match("^%((.*)%)$")
    if not (content and (content:match("^%s*$" or content:match("^%s*[Zz]%s*$" or content:match("^%s*[a-mA-M]%+%s*$"))))) then
      break
    end
    body = head:gsub("%s+$", "")
  end
  return body
end
local endsWithBar
endsWithBar = function(body)
  local _, group = body:match("^(.-)%s*(%b())%s*$")
  return group and isBarGroup(group)
end
local RESPONSORY_LABELS = {
  versus = LABEL_V,
  gloria = LABEL_V,
  repetitio = LABEL_R,
  corpus = LABEL_R
}
psalmodia.RESPONSORY_LABELS = RESPONSORY_LABELS
local stripJunctionStar
stripJunctionStar = function(body)
  body = body:gsub("%s*%*%s*$", "")
  local head, group = body:match("^(.-)%s*%*%s*(%b())%s*$")
  if group and isBarGroup(group) then
    body = (head:gsub("%s+$", "")) .. " " .. group
  end
  if body:match("^%s*%*") then
    body = stripLeadingDecoration((body:gsub("^%s*%*%s*", "")))
  end
  return body
end
local appendResponsoryPart
appendResponsoryPart = function(out, gabc, label)
  local _, body = headerAndBody(withoutInitial(gabc))
  body = stripJunctionStar(stripTrailingDecoration(stripLeadingDecoration(body)))
  if not (body:match("%S")) then
    return false
  end
  if label and not hasOfficeLabel(body) then
    body = label .. " " .. body
  end
  local last = out[#out]
  if not (endsWithBar(last)) then
    out[#out] = last .. " (::)"
  end
  out[#out + 1] = body
  return true
end
local gabcLyricText
gabcLyricText = function(body)
  local out = { }
  local i = 1
  while i <= #body do
    local c = body:sub(i, i)
    if c == "(" or c == "<" or c == "[" or c == "%" then
      local close = c == "%" and "\n" or CLOSING[c]
      local stop = body:find(close, i + 1, true)
      i = (stop or #body) + 1
    elseif c == "{" or c == "}" then
      i = i + 1
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end
local normalizeWords
normalizeWords = function(text)
  local s = foldLatin(text)
  s = s:gsub("ae", "e")
  s = s:gsub("oe", "e")
  s = s:gsub("j", "i")
  s = s:gsub("v", "u")
  s = s:gsub("xpist", "christ")
  s = s:gsub("[^a-z0-9]+", " ")
  s = s:gsub("^%s+", "")
  return (s:gsub("%s+$", "")):gsub("%s+", " ")
end
local stripRepeatIncipit
stripRepeatIncipit = function(gabc, repeat_text)
  if not (gabc and repeat_text) then
    return gabc
  end
  local header, body = headerAndBody(tostring(gabc))
  local pos = body:find("(::)", 1, true)
  if not (pos) then
    return gabc
  end
  local incipit = normalizeWords(gabcLyricText(body:sub(pos + 4)))
  if incipit == "" then
    return gabc
  end
  local repeat_norm = normalizeWords(repeat_text)
  if not (repeat_norm == incipit or repeat_norm:sub(1, #incipit) == incipit) then
    return gabc
  end
  return header .. body:sub(1, pos + 3)
end
local responsoryGabc
responsoryGabc = function(parts, repeat_corpus)
  if repeat_corpus == nil then
    repeat_corpus = true
  end
  if not (parts and #parts > 0) then
    return nil
  end
  for _index_0 = 1, #parts do
    local part = parts[_index_0]
    if not (part.gabc and (tostring(part.gabc):match("%S"))) then
      return nil
    end
  end
  local header, body = headerAndBody(parts[1].gabc)
  body = stripTrailingDecoration(body)
  if not (body:match("%S")) then
    return nil
  end
  local out = {
    header,
    body
  }
  local seen_corpus = false
  for i, part in ipairs(parts) do
    if i > 1 then
      local gabc = part.gabc
      local nxt = parts[i + 1]
      if part.kind == "versus" and nxt and (nxt.kind == "repetitio" or nxt.kind == "corpus") then
        gabc = stripRepeatIncipit(gabc, nxt.text)
      end
      if not (appendResponsoryPart(out, gabc, RESPONSORY_LABELS[part.kind])) then
        return nil
      end
    end
    if repeat_corpus and part.kind == "corpus" and not seen_corpus then
      seen_corpus = true
      if not (appendResponsoryPart(out, part.gabc, LABEL_R)) then
        return nil
      end
    end
  end
  return table.concat(out, " ")
end
psalmodia.responsoryGabc = responsoryGabc
local is_plain_response
is_plain_response = function(line)
  if (line:match("^R%. Deo grátias")) or (line:match("^R%. Amen")) or (line:match("^R%. Et cum spíritu tuo")) then
    return true
  end
  if line:match("^[vr]%. ") then
    return true
  end
  return false
end
local repeated_deus
repeated_deus = function(lines, i, ctx)
  local _list_0 = {
    i - 2,
    i + 2
  }
  for _index_0 = 1, #_list_0 do
    local k = _list_0[_index_0]
    local other = lines[k]
    if other then
      local other_key = fixedKey(other, ctx)
      if other_key and (other_key:match("^deus")) then
        return true
      end
    end
  end
  return false
end
local units
units = function(text)
  local ctx = context(text)
  local hour_ctx = hourContexts(text)
  local blocks
  do
    local _accum_0 = { }
    local _len_0 = 1
    for b in (text .. "\n\n"):gmatch("(.-)\n\n") do
      if b:match("%S") then
        _accum_0[_len_0] = b
        _len_0 = _len_0 + 1
      end
    end
    blocks = _accum_0
  end
  local out = { }
  local hora = nil
  local section = nil
  local antiphon = nil
  local psalm_n = 0
  local canticle = false
  local bi = 0
  local pending_resp = nil
  for _index_0 = 1, #blocks do
    local _continue_0 = false
    repeat
      local block = blocks[_index_0]
      local lines
      do
        local _accum_0 = { }
        local _len_0 = 1
        for line in block:gmatch("[^\n]+") do
          _accum_0[_len_0] = line
          _len_0 = _len_0 + 1
        end
        lines = _accum_0
      end
      if #lines == 0 then
        _continue_0 = true
        break
      end
      bi = bi + 1
      local start = 1
      if pending_resp then
        local first_line = lines[1]
        if first_line and (first_line:match("^R%. ")) and pending_resp.responses[first_line] then
          start = lines[2] == "_" and 3 or 2
        end
        pending_resp = nil
      end
      local i = start
      while i <= #lines do
        local _continue_1 = false
        repeat
          local line = lines[i]
          local hname = line:match("^%-%-%- (.+) %-%-%-$")
          if hname then
            hora = hname == "Vesperæ" and "Vespera" or hname
            ctx = hour_ctx[hora] or ctx
            ctx.hora = hora
            i = i + 1
            _continue_1 = true
            break
          end
          local sname = line:match("^%[(.+)%]$")
          if sname then
            section = sname
            i = i + 1
            _continue_1 = true
            break
          end
          local ant = line:match("^Ant%. (.+)$")
          if ant then
            antiphon = ant
            i = i + 1
            _continue_1 = true
            break
          end
          if (line:match("^!Psalmus")) or (line:match("^!Canticum")) then
            psalm_n = 0
            canticle = ((line:match("^!Canticum")) ~= nil) or (((section or ""):match("^Canticum")) ~= nil)
            i = i + 1
            _continue_1 = true
            break
          end
          if ((section or ""):match("^Capitulum")) and lines[i + 1] and (lines[i + 1]:match("^R%. Deo grátias")) then
            out[#out + 1] = {
              hora = hora,
              genre = "capitulum",
              text = line .. "\n" .. lines[i + 1],
              section = section,
              extra = {
                {
                  block = bi,
                  first = i + 1,
                  last = i + 1
                }
              },
              block = bi,
              first = i,
              last = i
            }
            i = i + 2
            _continue_1 = true
            break
          end
          if hora == "Completorium" and section == "Lectio brevis" and (line:match("^v%. ")) and lines[i + 1] and (lines[i + 1]:match("^V%. Tu autem")) then
            local body = {
              line
            }
            local extra = { }
            local k = i + 1
            while k <= #lines and ((lines[k]:match("^V%. Tu autem")) or (lines[k]:match("^R%. Deo grátias"))) do
              body[#body + 1] = lines[k]
              extra[#extra + 1] = {
                block = bi,
                first = k,
                last = k
              }
              k = k + 1
            end
            out[#out + 1] = {
              hora = hora,
              genre = "lectio_brevis",
              text = table.concat(body, "\n"),
              section = section,
              extra = extra,
              block = bi,
              first = i,
              last = i
            }
            i = k
            _continue_1 = true
            break
          end
          if cantus.is_resp_start(lines, i) then
            local got = cantus.collect_responsory(lines, i)
            local gloria_group, versus_group, repetitio_group = nil, nil, nil
            local _list_0 = got.groups
            for _index_1 = 1, #_list_0 do
              local g = _list_0[_index_1]
              if g.kind == "gloria" then
                gloria_group = g
              end
              if g.kind == "versus" then
                versus_group = g
              end
              if g.kind == "repetitio" and not repetitio_group then
                repetitio_group = g
              end
            end
            local base_last = nil
            if repetitio_group and versus_group then
              base_last = repetitio_group.first
              while lines[base_last + 1] and ((lines[base_last + 1]:sub(1, 1) == "*") or lines[base_last + 1] == "_") do
                base_last = base_last + 1
              end
            elseif versus_group then
              base_last = versus_group.last
            end
            local skip_last = base_last or (i - 1)
            if got.gloria and gloria_group and gloria_group.first == (base_last or gloria_group.first - 1) + 1 then
              skip_last = gloria_group.last
              local nxt = lines[skip_last + 1]
              if nxt and (nxt:match("^R%. ")) then
                skip_last = skip_last + 1
              elseif skip_last >= #lines then
                pending_resp = {
                  responses = got.responses
                }
              end
            elseif not base_last then
              local last_group = got.groups[#got.groups]
              skip_last = last_group and last_group.last or (i - 1)
            end
            i = math.max(i, skip_last + 1)
            _continue_1 = true
            break
          end
          local verse = verse_line(line)
          if verse and antiphon then
            psalm_n = psalm_n + 1
            out[#out + 1] = {
              hora = hora,
              genre = canticle and "canticle_versus" or "psalm_versus",
              text = line,
              antiphon = antiphon,
              verse_index = psalm_n,
              verse_number = verse_number(line),
              canticle = canticle,
              section = section,
              day_name = ctx.day_name,
              rank_name = ctx.rank,
              block = bi,
              first = i,
              last = i,
              ctx_key = fixedKey(line, ctx)
            }
            i = i + 1
            _continue_1 = true
            break
          end
          if (line:match("^V%.? Glória Patri")) or (line:match("^R%. Sicut erat")) then
            if antiphon and psalm_n > 0 then
              out[#out + 1] = {
                hora = hora,
                genre = "gloria",
                text = line,
                antiphon = antiphon,
                verse_index = 0,
                canticle = canticle,
                section = section,
                day_name = ctx.day_name,
                block = bi,
                first = i,
                last = i
              }
            end
            i = i + 1
            _continue_1 = true
            break
          end
          local key = fixedKey(line, ctx)
          if key then
            if (key:match("^deus")) and repeated_deus(lines, i, ctx) then
              i = i + 1
              _continue_1 = true
              break
            end
            local whole = key == "deus_festal" or key == "deus_simple" or key == "domine_labia" or key == "benedicamus_advent" or key == "benedicamus_minor" or key == "benedicamus_1" or key == "benedicamus_2" or key == "benedicamus_3" or key == "benedicamus_1_laudes" or key == "benedicamus_2_laudes" or key == "benedicamus_3_laudes" or key == "benedicamus_feria" or key == "benedicamus_pascha" or key == "benedicamus_completorium" or key == "fidelium_animae" or key == "dominus_vobiscum" or key == "converte_nos" or key == "noctem_quietam"
            local extra = { }
            local unit_text = line
            if (whole or key == "adjutorium_nostrum") and lines[i + 1] and lines[i + 1]:match("^R%. ") then
              extra[#extra + 1] = {
                block = bi,
                first = i + 1,
                last = i + 1
              }
              if key == "adjutorium_nostrum" then
                unit_text = line .. "\n" .. lines[i + 1]
              end
            end
            local incipit_ending = nil
            if whole and key:match("^deus") then
              for j = i + 2, math.min(i + 4, #lines) do
                local nxt = lines[j]
                if (nxt:match("^[vr]%.%s*Glória Patri")) or (nxt:match("^Glória Patri")) or (nxt:match("^[vr]%. Allelúja")) or (nxt:match("^[vr]%. Laus tibi")) or (nxt:match("^Sicut erat")) then
                  extra[#extra + 1] = {
                    block = bi,
                    first = j,
                    last = j
                  }
                end
                if nxt:match("^[vr]%. Allelúja") then
                  incipit_ending = "alleluia"
                elseif nxt:match("^[vr]%. Laus tibi") then
                  incipit_ending = "laus"
                end
              end
            end
            local cut_fidelium = false
            if key:match("^benedicamus") then
              local j = i + 1
              if lines[j] and lines[j]:match("^R%. ") then
                j = j + 1
              end
              cut_fidelium = lines[j] ~= nil and (lines[j]:match("^V%.? Fidélium ánim")) ~= nil
            end
            out[#out + 1] = {
              hora = hora,
              genre = "fixed",
              key = key,
              text = unit_text,
              section = section,
              extra = extra,
              incipit_ending = incipit_ending,
              cut_fidelium = cut_fidelium or nil,
              block = bi,
              first = i,
              last = i
            }
            if key == "domine_exaudi" and lines[i + 1] and lines[i + 1]:match("^R%. ") then
              out[#out + 1] = {
                hora = hora,
                genre = "versicle_response",
                key = "domine_exaudi",
                text = lines[i + 1],
                section = section,
                day_name = ctx.day_name,
                rank_name = ctx.rank,
                block = bi,
                first = i + 1,
                last = i + 1
              }
            end
            i = i + 1
            _continue_1 = true
            break
          end
          if (line:match("^V%. ")) and lines[i + 1] and (lines[i + 1]:match("^R%. ")) then
            local nxt = lines[i + 1]
            if not (is_plain_response(nxt) or #line > 160 or #nxt > 160) then
              if versicleId(line) then
                out[#out + 1] = {
                  hora = hora,
                  genre = "versicle",
                  key = "versicle",
                  text = line,
                  section = section,
                  day_name = ctx.day_name,
                  rank_name = ctx.rank,
                  block = bi,
                  first = i,
                  last = i,
                  extra = {
                    {
                      block = bi,
                      first = i + 1,
                      last = i + 1
                    }
                  }
                }
                i = i + 2
                _continue_1 = true
                break
              end
              for j = i, i + 1 do
                out[#out + 1] = {
                  hora = hora,
                  genre = "versicle",
                  key = "versicle",
                  text = lines[j],
                  section = section,
                  day_name = ctx.day_name,
                  rank_name = ctx.rank,
                  block = bi,
                  first = j,
                  last = j
                }
              end
            end
          end
          i = i + 1
          _continue_1 = true
        until true
        if not _continue_1 then
          break
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return out
end
local replace
replace = function(text, chant)
  return cantus.replaceUnits(text, units(text), chant, "\1psalmodia:")
end
local pointedHtml
pointedHtml = function(segments, escape, number)
  local esc = escape or function(s)
    return s
  end
  local out = { }
  for _index_0 = 1, #segments do
    local seg = segments[_index_0]
    local s = esc(seg.text or "")
    if seg.role == "accent" then
      out[#out + 1] = "<b>" .. tostring(s) .. "</b>"
    elseif seg.role == "prep" then
      out[#out + 1] = "<i>" .. tostring(s) .. "</i>"
    else
      out[#out + 1] = s
    end
  end
  local prefix = number and "<span class=\"w\">" .. tostring(esc(number)) .. "</span> " or ""
  return "<p class=\"psalm-verse\">" .. tostring(prefix) .. tostring(table.concat(out)) .. "</p>"
end
psalmodia.units = units
psalmodia.replace = replace
psalmodia.pointedHtml = pointedHtml
local FIXED = {
  benedicamus_1 = {
    id = 4567,
    page = "LU p. 124 (Benedicamus Domino, I classe, I Vesperis)",
    gabc = [[(f3) BE(fc)ne(ef)di(f)cá(f)mus(f_e) Dó(fhF'Ef.)(,)(hif/ge/fgf.)(,)(hjI//F'hvG'EC'ef)mi(fe)no.(fhG'Ef.) (::)
<sp>R/</sp>. De(fc/ef)o(f_e) grá(fhF'Ef.)(,)(hif/ge/fgf.)(,)(hjI//F'hvG'EC'ef)ti(fe)as.(fhG'Ef.) (::)]]
  },
  benedicamus_1_laudes = {
    id = 612,
    page = "LU p. 124 (Benedicamus Domino, I classe, ad Laudes) ; LA 1960 p. 59*",
    gabc = [[(c4) BE(j')ne(i)di(g')cá(h)mus(g.) Dó(ef!gvv//deDC.)(,)(jvIG'hg.ef!gvv//deDC.)(,)(cdefe)mi(dc)no.(c.) (::) (z-)
<sp>R/</sp>. De(jvIG'h)o(gv.ef!gvv//deDC.) (,) (jvIG'hg.ef!gvv//deDC.) (,) grá(cdefe)ti(dc)as.(c.) (::)]]
  },
  benedicamus_2 = {
    id = 7866,
    page = "LU p. 125 (Benedicamus Domino, II classe, I Vesperis)",
    gabc = [[(f3) BE(fe)ne(f)di(hg)cá(hiHF'E)mus(f.) (,) Dó(j_ijvIH'GF.ghf)mi(ef)no.(f.) (::) (Z-)
<sp>R/</sp>. De(fefhg/hiHF'E)o(f.) (,) grá(j_ijvIH'GF.ghf)ti(ef)as.(f.) (::)]]
  },
  benedicamus_2_laudes = {
    id = 10336,
    page = "LU p. 125 (Benedicamus Domino, II classe, ad Laudes) ; LA 1960 p. 60*",
    gabc = [[(c4) BE(j)ne(hgh')di(ixi)cá(hvGF'g)mus(f.) (,) Dó(ixjkJH'ij./f!gwh/ih)mi(gf)no.(f.) (::) (Z-)
<sp>R/</sp>. De(j)o(ixhgh'ivH'GF'gf.0) (,) grá(ixjkJH'ij./f!gwh/ih)ti(gf)as.(f.) (::)]]
  },
  benedicamus_3 = {
    id = 15698,
    page = "LU p. 126 (Benedicamus Domino, III classe, ad vesperas)",
    gabc = [[(c4) BE(h)ne(g')di(h)cá(gf)mus(e_[oh:h][ll:1]d) Dó(gh!jvIH')mi(g)no.(h.) (::)
<sp>R/</sp>. De(h_ghvGF)o(e_[oh:h][ll:1]d) grá(gh!jvIH')ti(g)as.(h.) (::)]]
  },
  benedicamus_3_laudes = {
    id = 10172,
    page = "LA 1960 p. 61* (Benedicamus Domino, III classe, ad Laudes)",
    gabc = [[(c4)
Be(ixfg@hi)ne(h)di(gh)cá(fe)mus(d) Dó(fvED'e)mi(cd)no.(d.) (::) <sp>R/</sp>. De(ixfg@hi)o(h/ghF'ED) grá(fvED'e)ti(cd)as.(d.) (::)]]
  },
  benedicamus_feria = {
    id = 15741,
    page = "LA 1960 p. 62* (Benedicamus Domino, in Feriis extra Tempus Paschale)",
    gabc = [[(c4) BE(h')ne(h)di(h)cá(fh)mus(h.) Dó(gh)mi(g)no.(gvFE.) (::)
<sp>R/</sp>. De(h')o(h) grá(gh)ti(g)as.(gvFE.) (::)]]
  },
  benedicamus_pascha = {
    id = 8121,
    page = "LU p. 127 (Benedicamus Domino, tempore Paschali)",
    gabc = [[(c3) BE(e)ne(g')di(h)cá(i)mus(i.) Dó(hi_/ji__ig.ivHG'FEfgf')mi(f)no.(e.) (::) (Z-)
<sp>R/</sp>. De(e.g!hwi)o(hi_/ji__ig.ivHG'FE) grá(fgf')ti(f)as.(e.) (::)]]
  },
  fidelium_animae = {
    id = 9847,
    page = "LU p. 240 (Fidelium animæ, extrait du même GABC que le Benedicamus des heures mineures)",
    gabc = [[(c3) Fi(e)dé(e)li(e)um(e) á(e)ni(e)mae(e) per(e) mi(e)se(e)ri(e)cór(e)di(e)am(e) De(e)i(e) re(e)qui(e)é(e)scant(e) in(e) pa(e)ce.(e.) (::)
<sp>R/</sp>. A(e.)men.(e.) (::)]]
  },
  dominus_vobiscum = {
    id = 4487,
    page = "LU p. 98 (Dominus vobiscum, tonus festivus orationum)",
    gabc = [[(c3) DO(h)mi(h)nus(h) vo(h)bís(h)cum.(h.) (::)
<sp>R/</sp>. Et(h) cum(h) spí(h)ri(h)tu(h) tu(h)o.(h.) (::)]]
  }
}
psalmodia.FIXED = FIXED
local fideliumIncipit
fideliumIncipit = function(gabc)
  if not (gabc) then
    return nil
  end
  local source = tostring(gabc)
  local _list_0 = {
    "<sp>[Vv]/</sp>%.%s*[Ff]i",
    "V%.%s*[Ff]i",
    "℣%.?%s*[Ff]i"
  }
  for _index_0 = 1, #_list_0 do
    local pattern = _list_0[_index_0]
    local pos = source:find(pattern)
    if pos then
      return pos
    end
  end
  return nil
end
local cutFidelium
cutFidelium = function(gabc)
  if not (gabc) then
    return gabc
  end
  local source = tostring(gabc)
  local cut = fideliumIncipit(source)
  if not (cut) then
    return source
  end
  local body = source:sub(1, cut - 1):match("^(.*%(::%))")
  return body or source
end
psalmodia.cutFidelium = cutFidelium
local fixed
fixed = function(key, tones)
  local entry = FIXED[key]
  if entry then
    return entry.gabc, entry.id, entry.page
  end
  if key == "benedicamus_completorium" and tones and tones.fixed then
    local gabc, id = tones.fixed("benedicamus_minor")
    if gabc then
      local body = cutFidelium(gabc)
      if body ~= gabc then
        local page = "LU p. 273 (Benedicamus des Complies ; ton simple, LU p. 240, sans Fidelium)"
        return body, id, page
      end
    end
  end
  if tones and tones.fixed then
    return tones.fixed(key)
  end
  return nil, nil, nil
end
psalmodia.fixed = fixed
local splitTail
splitTail = function(tail)
  local cleaned = tail or ""
  return (cleaned:gsub("%s+", "")), (cleaned:gsub("[^%s]", ""))
end
local tailPunctuation
tailPunctuation = function(s)
  return (tostring(s.tail or ""):gsub("%s+", ""))
end
local gabcSyllables
gabcSyllables = function(syls)
  local out = { }
  for _index_0 = 1, #syls do
    local s = syls[_index_0]
    local punc, space = splitTail(s.tail)
    out[#out + 1] = tostring(s.text or "") .. tostring(s.mark or "") .. tostring(punc) .. "(" .. tostring(s.notes or "h") .. ")" .. tostring(space)
  end
  return table.concat(out)
end
local recite
recite = function(syls)
  for _index_0 = 1, #syls do
    local s = syls[_index_0]
    s.notes = "h"
  end
end
local metrumCadence
metrumCadence = function(syls, last)
  local metrum = {
    "h.",
    "h",
    "h",
    "f",
    "g"
  }
  for off = 1, math.min(5, last) do
    syls[last - off + 1].notes = metrum[off]
  end
end
local lessonBody
lessonBody = function(syls)
  recite(syls)
  local colons = { }
  local period = nil
  for i, s in ipairs(syls) do
    local punc = tailPunctuation(s)
    if punc:find(":", 1, true) then
      colons[#colons + 1] = i
    end
    if punc:find(".", 1, true) then
      period = i
    end
  end
  if #colons > 0 then
    local last = colons[#colons]
    metrumCadence(syls, last)
    for c = 1, #colons - 1 do
      local idx = colons[c]
      local member = idx - (colons[c - 1] or 0)
      syls[idx].notes = (member >= 4) and "f." or "h."
    end
  end
  if period then
    syls[period].notes = "d."
  end
end
local tuAutem
tuAutem = function(syls)
  recite(syls)
  local cadence = {
    "h",
    "g",
    "f"
  }
  for i = 1, math.min(3, #syls) do
    syls[i].notes = cadence[i]
  end
  local last_comma = nil
  for i, s in ipairs(syls) do
    if tailPunctuation(s):find(",", 1, true) then
      last_comma = i
    end
  end
  if last_comma then
    syls[last_comma].notes = "h."
  end
  if #syls > 0 then
    syls[#syls].notes = "d."
  end
end
local deoGratias
deoGratias = function(syls)
  recite(syls)
  local n = #syls
  if n >= 2 then
    syls[n - 1].notes = "d"
    syls[n].notes = "d."
  elseif n == 1 then
    syls[n].notes = "d."
  end
end
local lessonGabc
lessonGabc = function(text, tones)
  if not (tones and type(tones.parse_verse) == "function") then
    return nil, "gabc_tones sans parse_verse"
  end
  local body, tu, deo = nil, nil, nil
  for line in (tostring(text or "")):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      local plain = ((line:gsub("^%s+", "")):gsub("^[vVrR]%.%s*", ""))
      if not (plain:match("%S")) then
        _continue_0 = true
        break
      end
      if plain:match("^Tu autem") then
        tu = plain
      elseif plain:match("^Deo grátias") then
        deo = plain
      elseif not body then
        body = plain
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if not (body) then
    return nil, "leçon absente"
  end
  local parsed = tones.parse_verse(body)
  if not (parsed and parsed.syls and #parsed.syls > 0) then
    return nil, "leçon non syllabée"
  end
  lessonBody(parsed.syls)
  local gabc = "(c3) " .. gabcSyllables(parsed.syls) .. " (::) "
  if tu then
    local t = tones.parse_verse(tu)
    if t and t.syls and #t.syls > 0 then
      tuAutem(t.syls)
      gabc = gabc .. (gabcSyllables(t.syls) .. " <sp>R/</sp>(::) ")
    end
  end
  if deo then
    local d = tones.parse_verse(deo)
    if d and d.syls and #d.syls > 0 then
      deoGratias(d.syls)
      gabc = gabc .. (gabcSyllables(d.syls) .. " (::)")
    end
  end
  return gabc
end
psalmodia.lessonGabc = lessonGabc
local wordStart
wordStart = function(syls, i)
  local w = syls[i].word
  if w ~= nil then
    local first = i
    while first > 1 and syls[first - 1].word == w do
      first = first - 1
    end
    return first
  end
  local first = i
  while first > 1 do
    if (tostring(syls[first - 1].tail or "")):match("%s") then
      break
    end
    first = first - 1
  end
  return first
end
local wordEnd
wordEnd = function(syls, i)
  local w = syls[i].word
  if w ~= nil then
    local last = i
    while last < #syls and syls[last + 1].word == w do
      last = last + 1
    end
    return last
  end
  local last = i
  while last < #syls and not ((tostring(syls[last].tail or "")):match("%s")) do
    last = last + 1
  end
  return last
end
local wordAccent
wordAccent = function(syls, first, last)
  local found = nil
  for i = first, last do
    local s = syls[i]
    if s.accent and not s.implicit then
      if found then
        return nil, "plusieurs accents dans le dernier mot"
      end
      found = i
    end
  end
  if found then
    return found, nil
  end
  return nil, "dernier mot sans accent déterminable"
end
local lastIctus
lastIctus = function(syls, stop)
  local first = wordStart(syls, stop)
  local last = wordEnd(syls, first)
  local accent, err = wordAccent(syls, first, last)
  if accent then
    return accent, nil
  end
  if last == first then
    return last, nil
  end
  return nil, err
end
local chapterMetrum
chapterMetrum = function(syls, pause, first)
  local ictus, err = lastIctus(syls, pause)
  if ictus and ictus - 2 >= first then
    syls[ictus - 2].notes = "g"
    syls[ictus - 1].notes = "f"
    for i = ictus, pause do
      syls[i].notes = "h"
    end
    syls[pause].notes = "h."
    return nil
  end
  if not ictus then
    if pause - 2 < first then
      return "metrum impossible sur un membre trop court"
    end
    syls[pause - 2].notes = "g"
    syls[pause - 1].notes = "f"
    syls[pause].notes = "h."
    return nil
  end
  return "metrum impossible sur un membre trop court"
end
local chapterPunctum
chapterPunctum = function(syls, stop, first)
  local ictus, err = lastIctus(syls, stop)
  if ictus and ictus < stop then
    syls[ictus].notes = "f"
    for i = ictus + 1, stop - 1 do
      syls[i].notes = "e"
    end
    syls[stop].notes = "e.f."
    return nil
  end
  local start = math.max(first, stop - 2)
  if start < stop then
    syls[start].notes = "f"
  end
  if start + 1 < stop then
    syls[start + 1].notes = "e"
  end
  syls[stop].notes = "e.f."
  return nil
end
local chapterFlex
chapterFlex = function(syls, pause)
  local wfirst = wordStart(syls, pause)
  local accent = wordAccent(syls, wfirst, pause)
  if accent and accent < pause then
    if pause - accent >= 2 then
      syls[accent + 1].notes = "fr"
    end
    syls[pause].notes = "f."
  else
    syls[pause].notes = "f."
  end
  return nil
end
local placeFlex
placeFlex = function(syls, first, main, stop)
  local ranges = { }
  if main then
    ranges[1] = {
      first,
      main - 1
    }
    ranges[2] = {
      main + 1,
      stop - 1
    }
  else
    ranges[1] = {
      first,
      stop - 1
    }
  end
  for _index_0 = 1, #ranges do
    local _continue_0 = false
    repeat
      local range = ranges[_index_0]
      local lo, hi = range[1], range[2]
      if not (hi - lo + 1 >= 8) then
        _continue_0 = true
        break
      end
      for i = hi, lo, -1 do
        local _continue_1 = false
        repeat
          do
            if not ((tailPunctuation(syls[i])):find(",", 1, true)) then
              _continue_1 = true
              break
            end
            if i - 1 < lo then
              _continue_1 = true
              break
            end
            if syls[i - 1].notes ~= "h" or syls[i].notes ~= "h" then
              _continue_1 = true
              break
            end
            chapterFlex(syls, i)
            return nil
          end
          _continue_1 = true
        until true
        if not _continue_1 then
          break
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return nil
end
local deoGratiasCapitulum
deoGratiasCapitulum = function(syls)
  recite(syls)
  local n = #syls
  if n >= 3 then
    syls[n - 2].notes = "f"
    syls[n - 1].notes = "e"
    syls[n].notes = "e.f."
  elseif n == 2 then
    syls[n - 1].notes = "e"
    syls[n].notes = "e.f."
  elseif n == 1 then
    syls[n].notes = "e.f."
  end
end
local capitulumGabc
capitulumGabc = function(text, tones)
  if not (tones and type(tones.parse_verse) == "function") then
    return nil, "gabc_tones sans parse_verse"
  end
  local body, deo = nil, nil
  for line in (tostring(text or "")):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      local plain = ((line:gsub("^%s+", "")):gsub("^[vVrR]%.%s*", ""))
      if not (plain:match("%S")) then
        _continue_0 = true
        break
      end
      if plain:match("^Deo grátias") then
        deo = plain
      elseif not body then
        body = plain
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if not (body) then
    return nil, "capitule absent"
  end
  local parsed = tones.parse_verse(body)
  if not (parsed and parsed.syls and #parsed.syls > 0) then
    return nil, "capitule non syllabé"
  end
  local syls = parsed.syls
  recite(syls)
  local ends = { }
  for i, s in ipairs(syls) do
    local p = tailPunctuation(s)
    if p:find(".", 1, true) then
      local alone = #(s.text or "") <= 1 and wordStart(syls, i) == i and wordEnd(syls, i) == i
      if not (alone and i < #syls) then
        ends[#ends + 1] = i
      end
    elseif i == #syls and ((p:find("?", 1, true)) or (p:find("!", 1, true))) then
      ends[#ends + 1] = i
    end
  end
  if #ends == 0 or ends[#ends] ~= #syls then
    return nil, "point final absent"
  end
  local previous = 0
  for _index_0 = 1, #ends do
    local stop = ends[_index_0]
    local first = previous + 1
    local colon, semicolon = nil, nil
    for i = first, stop - 1 do
      local p = tailPunctuation(syls[i])
      if p:find(":", 1, true) then
        colon = i
      end
      if p:find(";", 1, true) then
        semicolon = i
      end
    end
    local main = math.max(colon or 0, semicolon or 0)
    if main == 0 then
      main = nil
    end
    if main then
      local err = chapterMetrum(syls, main, first)
      if err then
        return nil, err
      end
    end
    local err = chapterPunctum(syls, stop, first)
    if err then
      return nil, err
    end
    err = placeFlex(syls, first, main, stop)
    if err then
      return nil, err
    end
    previous = stop
  end
  local gabc = "(c3) " .. gabcSyllables(syls) .. " (::) "
  if deo then
    local d = tones.parse_verse(deo)
    if d and d.syls and #d.syls > 0 then
      deoGratiasCapitulum(d.syls)
      gabc = gabc .. (gabcSyllables(d.syls) .. " (::)")
    end
  end
  return gabc
end
psalmodia.capitulumGabc = capitulumGabc
local adjutoriumGabc
adjutoriumGabc = function(text, tones)
  if not (tones and type(tones.parse_verse) == "function") then
    return nil, "gabc_tones sans parse_verse"
  end
  local parts = { }
  for line in (tostring(text or "")):gmatch("[^\n]+") do
    local _continue_0 = false
    repeat
      local label, body = line:match("^%s*([vVrR])%.%s*(.+)$")
      if not (body) then
        label, body = "V", line
      end
      local plain = cleanVerse(body)
      if not (plain:match("%S")) then
        _continue_0 = true
        break
      end
      local parsed = tones.parse_verse(plain)
      if not (parsed and parsed.syls and #parsed.syls > 0) then
        return nil, "partie non syllabée : " .. tostring(plain)
      end
      local syls = parsed.syls
      for _index_0 = 1, #syls do
        local s = syls[_index_0]
        s.notes = "h"
      end
      local last_word = 0
      for _index_0 = 1, #syls do
        local s = syls[_index_0]
        if (s.word or 0) > last_word then
          last_word = s.word
        end
      end
      local accent = nil
      for i, s in ipairs(syls) do
        if (s.word or 0) == last_word and s.accent and not s.implicit then
          if accent then
            return nil, "plusieurs accents dans le dernier mot : " .. tostring(plain)
          end
          accent = i
        end
      end
      if not (accent) then
        return nil, "dernier mot sans accent : " .. tostring(plain)
      end
      local post = { }
      for i = accent + 1, #syls do
        if (syls[i].word or 0) == last_word then
          post[#post + 1] = i
        end
      end
      if #post == 1 then
        syls[post[1]].notes = "f"
      elseif #post == 2 then
        syls[post[1]].notes = "fr"
        syls[post[2]].notes = "f"
      else
        return nil, "cadence finale non donnée (" .. tostring(#post) .. " post-toniques) : " .. tostring(plain)
      end
      parts[#parts + 1] = ("<sp>" .. tostring(label:upper()) .. "/</sp>. ") .. gabcSyllables(syls)
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if #parts == 0 then
    return nil, "aucune partie V./R."
  end
  return "(c3) " .. table.concat(parts, " (::) ") .. " (::)"
end
psalmodia.adjutoriumGabc = adjutoriumGabc
local SEASONAL = {
  hymnus = {
    {
      prefix = "Te lucis ante términum",
      cases = {
        {
          "immaculata",
          11857
        },
        {
          "septem_dolorum",
          2501
        },
        {
          "sacrum_cor",
          2208
        },
        {
          "corpus_christi",
          3010
        },
        {
          "christus_rex",
          2958
        },
        {
          "transfiguratio",
          2764
        },
        {
          "sancta_familia",
          3009
        },
        {
          "epiphania",
          2560
        },
        {
          "nativitas",
          3010
        },
        {
          "adventus",
          2498
        },
        {
          "ascensio",
          2764
        },
        {
          "pentecoste",
          2710
        },
        {
          "tempus_paschale",
          1845
        },
        {
          "bmv",
          11857
        },
        {
          "quadragesima",
          2310
        },
        {
          "passio",
          2501
        }
      },
      default = 1843
    }
  },
  responsorium = {
    {
      prefix = "In manus tuas",
      cases = {
        {
          "adventus",
          9764
        },
        {
          "tempus_paschale",
          12649
        }
      }
    }
  }
}
local seasonalId
seasonalId = function(unit, conditions)
  if not (unit and conditions) then
    return nil
  end
  local entries = SEASONAL[unit.genre]
  if not (entries) then
    return nil
  end
  local text = tostring(unit.text or "")
  for _index_0 = 1, #entries do
    local entry = entries[_index_0]
    if text:find(entry.prefix, 1, true) then
      if entry.cases then
        local _list_0 = entry.cases
        for _index_1 = 1, #_list_0 do
          local case = _list_0[_index_1]
          if conditions[case[1]] then
            return case[2]
          end
        end
      end
      if entry.default then
        return entry.default
      end
    end
  end
  return nil
end
psalmodia.SEASONAL = SEASONAL
psalmodia.seasonalId = seasonalId
return psalmodia
