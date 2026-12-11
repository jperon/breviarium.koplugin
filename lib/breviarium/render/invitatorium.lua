local cantus = require("breviarium.render.cantus")
local invitatorium = { }
local stripMarks
stripMarks = function(line)
  local s = tostring(line or "")
  s = s:gsub("/:%s*[^:]-%s*:%/", "")
  s = s:gsub("^[VvRr]%.%s*", "")
  return (s:gsub("%s+", " "))
end
invitatorium.stripMarks = stripMarks
local sameAntiphon
sameAntiphon = function(a, b)
  local clean
  clean = function(s)
    return ((tostring(s or ""):gsub("%*", "")):gsub("%s+", " "))
  end
  return clean(a) == clean(b)
end
invitatorium.units = function(text)
  local blocks
  do
    local _accum_0 = { }
    local _len_0 = 1
    for b in (text .. "\n\n"):gmatch("(.-)\n\n") do
      _accum_0[_len_0] = b
      _len_0 = _len_0 + 1
    end
    blocks = _accum_0
  end
  local out = { }
  local hora = nil
  local antiphon = nil
  local in_inv = false
  local verse_lines = { }
  local verse_index = 0
  local bi = 0
  for _index_0 = 1, #blocks do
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
    bi = bi + 1
    local i = 1
    while i <= #lines do
      local _continue_0 = false
      repeat
        local line = lines[i]
        local hname = line:match("^%-%-%- (.+) %-%-%-$")
        if hname then
          if in_inv then
            in_inv = false
            break
          end
          hora = hname
          i = i + 1
          _continue_0 = true
          break
        end
        local sname = line:match("^%[(.+)%]$")
        if sname then
          if in_inv then
            in_inv = false
            break
          end
          in_inv = (sname:match("^Invitatorium")) ~= nil
          i = i + 1
          _continue_0 = true
          break
        end
        if not in_inv then
          i = i + 1
          _continue_0 = true
          break
        end
        if line == "!Hymnus" then
          in_inv = false
          break
        end
        local ant = line:match("^Ant%. (.+)$")
        if ant then
          if not antiphon then
            antiphon = ant
          else
            local kind = sameAntiphon(ant, antiphon) and "echo_full" or "echo_partial"
            out[#out + 1] = {
              hora = hora,
              genre = "invitatorium",
              kind = kind,
              text = line,
              antiphon = antiphon,
              section = section,
              block = bi,
              first = i,
              last = i
            }
          end
          i = i + 1
          _continue_0 = true
          break
        end
        if (line:match("^V%. Glória Patri")) or (line:match("^Glória Patri")) then
          local last = i
          if lines[i + 1] and ((lines[i + 1]:match("^R%. Sicut erat")) or (lines[i + 1]:match("^Sicut erat"))) then
            last = i + 1
          end
          verse_lines[#verse_lines + 1] = stripMarks(line)
          if last > i then
            verse_lines[#verse_lines + 1] = stripMarks(lines[i + 1])
          end
          out[#out + 1] = {
            hora = hora,
            genre = "invitatorium",
            kind = "gloria",
            text = line,
            antiphon = antiphon,
            block = bi,
            first = i,
            last = last,
            verse_index = 0
          }
          i = last + 1
          _continue_0 = true
          break
        end
        if line:match("%S") then
          verse_index = verse_index + 1
          verse_lines[#verse_lines + 1] = stripMarks(line)
          out[#out + 1] = {
            hora = hora,
            genre = "invitatorium",
            kind = "versus",
            text = line,
            antiphon = antiphon,
            block = bi,
            first = i,
            last = i,
            verse_index = verse_index
          }
        end
        i = i + 1
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
  end
  local psalm_text = table.concat(verse_lines, " ")
  for _index_0 = 1, #out do
    local u = out[_index_0]
    u.psalm_text = psalm_text
  end
  return out
end
invitatorium.replace = function(text, chant)
  return cantus.replaceUnits(text, invitatorium.units(text), chant, "\1invitatorium:")
end
local ROMAN = {
  I = 1,
  II = 2,
  III = 3,
  IV = 4,
  V = 5,
  VI = 6,
  VII = 7,
  VIII = 8
}
local splitHeader
splitHeader = function(gabc)
  local source = tostring(gabc or "")
  local head, body = source:match("^(.-)%%%%(.*)$")
  if not (body) then
    return "", source
  end
  return head, body
end
local plainText
plainText = function(source)
  local s = (tostring(source or ""):gsub("%([^%)]*%)", " "))
  s = (s:gsub("%<[^%>]*%>", " "))
  return (s:gsub("%[[^%]]*%]", " "))
end
local toneReference
toneReference = function(source)
  local text = plainText(source)
  local difference, page = text:match("[Mm]ode%s+%d+%.([a-z])%.?%s*p%.%s*([%dIVXLCDM]+)")
  if not (page) then
    page = text:match("[Pp][Ss]%.%s*V.-p%.%s*([%dIVXLCDM]+)")
  end
  return {
    difference = difference,
    page = page
  }
end
local toneHint
toneHint = function(gabc, hit_mode)
  if not (gabc) then
    return nil
  end
  local head, body = splitHeader(gabc)
  local mode = (head:match("mode:%s*(%d)")) or (tostring(hit_mode or ""):match("^(%d)"))
  local code = (head:match("%f[%w][HhWw]%s*(%d+)")) or (body:match("%f[%w][HhWw]%s*(%d+)"))
  local pattern = "Tonus%s+([%a]+)%s*([IVX]+)%.?([a-z]?)%s+p%.%s*([%dXVI]+)"
  local variant, roman, difference, page = head:match(pattern)
  if not (variant) then
    variant, roman, difference, page = body:match(pattern)
  end
  if variant then
    mode = tostring(ROMAN[roman] or mode)
  end
  local reference = toneReference(gabc)
  difference = difference or reference.difference
  page = page or reference.page
  local page_from_book = false
  if not (page) then
    page = head:match("book:[^\n]-p%.%s*([%dIVX]+)")
    page_from_book = page ~= nil
  end
  if not (mode) then
    return nil
  end
  return {
    mode = mode,
    code = code,
    variant = variant,
    difference = difference,
    page = page,
    page_from_book = page_from_book
  }
end
invitatorium.toneHint = toneHint
local partialText
partialText = function(text)
  local s = tostring(text or "")
  s = (s:gsub("^%s*[Aa]nt%.%s*", ""))
  local rest = s:match("^.-%*%s*(.*)$")
  if not (rest) then
    return ""
  end
  rest = (rest:gsub("^[%s%p]+", ""))
  return (rest:gsub("[%s%p]+$", ""))
end
invitatorium.partialText = partialText
local firstPhrase
firstPhrase = function(gabc)
  local source = tostring(gabc or "")
  local head, body = splitHeader(source)
  if not (body) then
    return source
  end
  local start = body:find("(::", 1, true)
  if not (start) then
    return source
  end
  local stop = body:find(")", start, true)
  body = body:sub(1, stop or start)
  return head .. "\n%%\n" .. body
end
invitatorium.firstPhrase = firstPhrase
local firstWord
firstWord = function(text)
  local s = tostring(text or "")
  s = (s:gsub("^%s*[Aa]nt%.%s*", ""))
  s = (s:gsub("^%s*[VvRr]%.%s*", ""))
  local word = s:match("^%s*([^%s%*]+)")
  if not (word) then
    return ""
  end
  word = (word:gsub("^[%s%p]+", ""))
  return (word:gsub("[%s%p]+$", ""))
end
invitatorium.firstWord = firstWord
local prefRank
prefRank = function(version, prefs)
  if not (prefs) then
    return math.huge
  end
  for i, pref in ipairs(prefs) do
    if version == pref then
      return i
    end
  end
  return math.huge
end
local narrow
narrow = function(tones, pred, strict)
  local kept
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #tones do
      local tone = tones[_index_0]
      if pred(tone) then
        _accum_0[_len_0] = tone
        _len_0 = _len_0 + 1
      end
    end
    kept = _accum_0
  end
  if strict then
    return kept, true
  end
  if #kept == 0 or #kept == #tones then
    return tones, false
  end
  return kept, true
end
local toneCandidates
toneCandidates = function(tones, hint, ant_version, prefs, matches)
  if not (tones and hint and hint.mode) then
    return { }, { }
  end
  local mode = tostring(hint.mode)
  local out
  do
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #tones do
      local tone = tones[_index_0]
      if tostring(tone.mode) == mode then
        _accum_0[_len_0] = tone
        _len_0 = _len_0 + 1
      end
    end
    out = _accum_0
  end
  if matches then
    local kept
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #out do
        local tone = out[_index_0]
        if matches(tone) then
          _accum_0[_len_0] = tone
          _len_0 = _len_0 + 1
        end
      end
      kept = _accum_0
    end
    if #kept == 0 then
      return { }, { }
    end
    out = kept
  end
  local applied = { }
  local strict = not matches
  if hint.code then
    local needle = (tostring(hint.code)):lower()
    out, applied.code = narrow(out, (function(tone)
      local label = (tostring(tone.label or "")):lower()
      local note = (tostring(tone.note or "")):lower()
      return label:find(needle, 1, true) or note:find(needle, 1, true)
    end), strict)
  end
  if hint.difference then
    local needle = tostring(mode) .. tostring(tostring(hint.difference))
    out, applied.difference = narrow(out, (function(tone)
      return ((tostring(tone.label or "")):lower()):find(needle, 1, true)
    end), strict)
  end
  if hint.variant then
    local needle = (tostring(hint.variant)):lower()
    out, applied.variant = narrow(out, (function(tone)
      return ((tostring(tone.label or "")):lower()):find(needle, 1, true)
    end), strict)
  end
  if hint.page then
    local wanted = tostring(hint.page)
    local paged
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #out do
        local tone = out[_index_0]
        if tostring(tone.source_page or "") == wanted then
          _accum_0[_len_0] = tone
          _len_0 = _len_0 + 1
        end
      end
      paged = _accum_0
    end
    if #paged > 0 then
      out = paged
      applied.page = true
    elseif not hint.page_from_book then
      out = { }
      applied.page = true
    end
  end
  if #out > 1 and ant_version then
    local same
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #out do
        local t = out[_index_0]
        if t.version == ant_version then
          _accum_0[_len_0] = t
          _len_0 = _len_0 + 1
        end
      end
      same = _accum_0
    end
    if #same > 0 then
      out = same
    end
  end
  if #out > 1 and prefs and #prefs > 0 then
    local best = math.huge
    for _index_0 = 1, #out do
      local tone = out[_index_0]
      best = math.min(best, prefRank(tone.version, prefs))
    end
    local ranked
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #out do
        local t = out[_index_0]
        if prefRank(t.version, prefs) == best then
          _accum_0[_len_0] = t
          _len_0 = _len_0 + 1
        end
      end
      ranked = _accum_0
    end
    if #ranked > 0 then
      out = ranked
    end
  end
  return out, applied
end
invitatorium.toneCandidates = toneCandidates
invitatorium.indicatedTone = function(indication)
  if not (indication) then
    return nil
  end
  local id = tonumber(indication.chant_id)
  if not (id) then
    return nil
  end
  return {
    chant_id = id,
    source_book = indication.source_book,
    source_page = indication.source_page,
    note = indication.note
  }
end
local chooseTone
chooseTone = function(tones, hint, ant_version, prefs, indication, matches)
  local indicated = invitatorium.indicatedTone(indication)
  if indicated then
    if not (matches) then
      return indicated
    end
    if matches(indicated) then
      return indicated
    end
    return nil
  end
  local candidates, applied = toneCandidates(tones, hint, ant_version, prefs, matches)
  if #candidates == 0 then
    return nil
  end
  if #candidates > 1 then
    local decisive = applied.variant or applied.difference or applied.code or applied.page
    if not (decisive) then
      if prefRank(candidates[1].version, prefs) == prefRank(candidates[2].version, prefs) then
        return nil
      end
    end
  end
  return candidates[1]
end
invitatorium.chooseTone = chooseTone
local ACCENTS = {
  ["á"] = "a",
  ["à"] = "a",
  ["ä"] = "a",
  ["â"] = "a",
  ["ã"] = "a",
  ["å"] = "a",
  ["é"] = "e",
  ["è"] = "e",
  ["ë"] = "e",
  ["ê"] = "e",
  ["í"] = "i",
  ["ì"] = "i",
  ["ï"] = "i",
  ["î"] = "i",
  ["ó"] = "o",
  ["ò"] = "o",
  ["ö"] = "o",
  ["ô"] = "o",
  ["ú"] = "u",
  ["ù"] = "u",
  ["ü"] = "u",
  ["û"] = "u",
  ["ý"] = "y",
  ["ÿ"] = "y",
  ["æ"] = "ae",
  ["œ"] = "oe"
}
local utf8Chars
utf8Chars = function(s)
  local src = tostring(s or "")
  local out = { }
  local i = 1
  while i <= #src do
    local b = src:byte(i)
    local n = 1
    if b >= 0xc0 and b < 0xe0 then
      n = 2
    end
    if b >= 0xe0 and b < 0xf0 then
      n = 3
    end
    if b >= 0xf0 then
      n = 4
    end
    out[#out + 1] = src:sub(i, i + n - 1)
    i = i + n
  end
  return out
end
local fold
fold = function(s)
  local out = { }
  local _list_0 = utf8Chars((tostring(s or "")):lower())
  for _index_0 = 1, #_list_0 do
    local ch = _list_0[_index_0]
    out[#out + 1] = ACCENTS[ch] or ch
  end
  local text = table.concat(out)
  text = (text:gsub("v", "u"))
  return (text:gsub("j", "i"))
end
local initialLetters
initialLetters = function(body)
  local out = { }
  local i = 1
  while i <= #body do
    local _continue_0 = false
    repeat
      local c = body:sub(i, i)
      if c == "<" then
        local j = body:find(">", i, true)
        i = (j or i) + 1
        _continue_0 = true
        break
      end
      if c == "(" then
        local j = body:find(")", i, true)
        i = (j or i) + 1
        _continue_0 = true
        break
      end
      if c == "[" then
        local j = body:find("]", i, true)
        i = (j or i) + 1
        _continue_0 = true
        break
      end
      local b = c:byte(1)
      if b < 0x80 and c:match("^%a$") then
        out[#out + 1] = {
          pos = i,
          text = c
        }
        i = i + 1
        _continue_0 = true
        break
      end
      if b >= 0xc0 then
        local n = 2
        if b >= 0xe0 then
          n = 3
        end
        if b >= 0xf0 then
          n = 4
        end
        out[#out + 1] = {
          pos = i,
          text = (body:sub(i, i + n - 1))
        }
        i = i + n
        _continue_0 = true
        break
      end
      if #out > 0 and c:match("%s") then
        break
      end
      i = i + 1
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return out
end
local stripLeadingCustos
stripLeadingCustos = function(body)
  local clef, rest = body:match("^%s*(%(%a+%d[^%)]*%))(.*)$")
  if not (clef) then
    return body
  end
  local stripped = false
  while true do
    local group = rest:match("^%s*%(([^%)]*)%)")
    if not (group) then
      break
    end
    local content = group:gsub("%s", "")
    if not (content == "" or content:match("^[zZ][%+%-0]?$")) then
      break
    end
    rest = (rest:gsub("^%s*%([^%)]*%)%s*", "", 1))
    stripped = true
  end
  if not (stripped) then
    return body
  end
  rest = (rest:gsub("^%s*%%[^\n]*", ""))
  rest = (rest:gsub("^%s+", ""))
  return clef .. "\n" .. rest
end
local normalizeInitial
normalizeInitial = function(body, reference)
  body = stripLeadingCustos(body)
  local letters = initialLetters(body)
  if #letters == 0 then
    return body
  end
  local ref = firstWord(reference)
  local refchars = utf8Chars(ref)
  local plain = table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #letters do
      local letter = letters[_index_0]
      _accum_0[_len_0] = letter.text
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end)())
  if #refchars == #letters and fold(plain) == fold(ref) then
    for i = #letters, 1, -1 do
      local letter = letters[i]
      body = body:sub(1, letter.pos - 1) .. refchars[i] .. body:sub(letter.pos + #letter.text)
    end
  else
    for i = #letters, 2, -1 do
      local letter = letters[i]
      if letter.text:match("^%u$") then
        body = body:sub(1, letter.pos - 1) .. letter.text:lower() .. body:sub(letter.pos + 1)
      end
    end
  end
  return body
end
invitatorium.normalizeInitial = normalizeInitial
local stripSourceMentions
stripSourceMentions = function(body)
  local s = tostring(body or "")
  s = s:gsub("%[%s*[Aa][Ll][Tt]%s*:.-%]", "")
  return (s:gsub("%<[Aa][Ll][Tt]%>.-</[Aa][Ll][Tt]%>", ""))
end
invitatorium.stripSourceMentions = stripSourceMentions
local withoutInitial
withoutInitial = function(gabc, reference)
  local source = tostring(gabc or "")
  if not (source:match("%%%%")) then
    return "initial-style: 0;\n" .. normalizeInitial(stripSourceMentions(source), reference)
  end
  local head, body = splitHeader(source)
  body = stripSourceMentions(body)
  body = (body:gsub("^[\r\n]+", ""))
  local head_lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for line in head:gmatch("[^\n]+") do
      _accum_0[_len_0] = line
      _len_0 = _len_0 + 1
    end
    head_lines = _accum_0
  end
  local kept = { }
  local replaced = false
  for _index_0 = 1, #head_lines do
    local _continue_0 = false
    repeat
      local line = head_lines[_index_0]
      if line:match("^%s*initial%-style%s*:") then
        if not (replaced) then
          kept[#kept + 1] = "initial-style: 0;"
          replaced = true
        end
        _continue_0 = true
        break
      end
      kept[#kept + 1] = line
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  if not (replaced) then
    table.insert(kept, "initial-style: 0;")
  end
  local new_head = table.concat(kept, "\n")
  return new_head .. "\n%%\n" .. normalizeInitial(body, reference)
end
invitatorium.withoutInitial = withoutInitial
local noteHeight
noteHeight = function(letter, clef)
  local position = letter:byte() - string.byte("c")
  local do_position = 2 * clef.line - 1
  if clef.type == "f" then
    do_position = do_position - 3
  end
  return position - do_position
end
local groupNotes
groupNotes = function(content, clef)
  local source = (tostring(content or "")):gsub("%[[^%]]*%]", "")
  source = (source:gsub("%<[^>]*%>", ""))
  if not (clef) then
    return { }
  end
  local out = { }
  for i = 1, #source do
    local letter = (source:sub(i, i)):lower()
    if letter >= "a" and letter <= "m" then
      out[#out + 1] = noteHeight(letter, clef)
    end
  end
  return out
end
local ACCENTS_MAJ = {
  ["Á"] = "a",
  ["À"] = "a",
  ["Ä"] = "a",
  ["Â"] = "a",
  ["Ã"] = "a",
  ["Å"] = "a",
  ["É"] = "e",
  ["È"] = "e",
  ["Ë"] = "e",
  ["Ê"] = "e",
  ["Í"] = "i",
  ["Ì"] = "i",
  ["Ï"] = "i",
  ["Î"] = "i",
  ["Ó"] = "o",
  ["Ò"] = "o",
  ["Ö"] = "o",
  ["Ô"] = "o",
  ["Ú"] = "u",
  ["Ù"] = "u",
  ["Ü"] = "u",
  ["Û"] = "u",
  ["Ý"] = "y",
  ["Ÿ"] = "y",
  ["Æ"] = "ae",
  ["Œ"] = "oe"
}
local lyricLetters
lyricLetters = function(s)
  local source = (tostring(s or "")):gsub("%<[^>]*%>", "")
  source = (source:gsub("%[[^%]]*%]", ""))
  source = (source:gsub("\\%a+", ""))
  local out = { }
  local _list_0 = utf8Chars(source)
  for _index_0 = 1, #_list_0 do
    local ch = _list_0[_index_0]
    local folded = ACCENTS[ch] or ACCENTS_MAJ[ch] or ch
    for letter in folded:gmatch("%a") do
      out[#out + 1] = letter:lower()
    end
  end
  return table.concat(out)
end
local gabcSyllables
gabcSyllables = function(gabc)
  local _, body = splitHeader(gabc)
  local out = { }
  local clef = nil
  local lyric = { }
  local after_bar = false
  local i = 1
  while i <= #body do
    local _continue_0 = false
    repeat
      local ch = body:sub(i, i)
      if ch == "(" then
        local stop = body:find(")", i, true)
        if not (stop) then
          break
        end
        local content = body:sub(i + 1, stop - 1)
        i = stop + 1
        if content:find("::", 1, true) then
          after_bar = true
        end
        local bare = (content:gsub("[%s:;,%|]", ""))
        local clef_type, clef_line = bare:match("^([cCfF])[bB]?([1-4])$")
        if clef_type then
          clef = {
            type = clef_type:lower(),
            line = tonumber(clef_line)
          }
          _continue_0 = true
          break
        end
        local notes = groupNotes(content, clef)
        local text = lyricLetters(table.concat(lyric))
        lyric = { }
        if not (text ~= "" and #notes > 0) then
          _continue_0 = true
          break
        end
        out[#out + 1] = {
          text = text,
          notes = notes,
          after_bar = after_bar
        }
      elseif ch == "%" then
        local stop = body:find("\n", i, true)
        i = (stop or #body) + 1
      else
        lyric[#lyric + 1] = ch
        i = i + 1
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return out
end
local incipitRun
incipitRun = function(gabc, after_bar, last)
  local syllables = gabcSyllables(gabc)
  local expected = "venite"
  local letters = ""
  local owner = { }
  for i, syllable in ipairs(syllables) do
    for _ = 1, #syllable.text do
      owner[#owner + 1] = i
    end
    letters = letters .. syllable.text
  end
  local found = nil
  local start = 1
  while true do
    local pos = letters:find(expected, start, true)
    if not (pos) then
      break
    end
    local first = owner[pos]
    if (not after_bar) or syllables[first].after_bar then
      local notes = { }
      local seen = { }
      for k = pos, pos + #expected - 1 do
        local i = owner[k]
        if not (seen[i]) then
          seen[i] = true
          local _list_0 = syllables[i].notes
          for _index_0 = 1, #_list_0 do
            local note = _list_0[_index_0]
            notes[#notes + 1] = note
          end
        end
      end
      found = notes
      if not (last) then
        break
      end
    end
    start = pos + 1
  end
  return found
end
invitatorium.incipitOf = function(gabc)
  return incipitRun(gabc, true, true)
end
invitatorium.toneIncipit = function(gabc)
  return incipitRun(gabc, false, false)
end
local collapse
collapse = function(notes)
  local out = { }
  for _index_0 = 1, #notes do
    local note = notes[_index_0]
    if #out == 0 or out[#out] ~= note then
      out[#out + 1] = note
    end
  end
  return out
end
invitatorium.incipitMatches = function(incipit, tone_gabc)
  if not (incipit) then
    return true
  end
  local notes = invitatorium.toneIncipit(tone_gabc)
  if not (notes) then
    return false
  end
  incipit = collapse(incipit)
  notes = collapse(notes)
  if not (#notes >= #incipit) then
    return false
  end
  for i = 1, #incipit do
    if not (notes[i] == incipit[i]) then
      return false
    end
  end
  return true
end
invitatorium.incipitText = function(incipit)
  if not (incipit) then
    return "—"
  end
  return table.concat((function()
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #incipit do
      local note = incipit[_index_0]
      _accum_0[_len_0] = tostring(note)
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end)(), " ")
end
return invitatorium
