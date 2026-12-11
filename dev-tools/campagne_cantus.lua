local saved_print = _G.print
_G.print = function() end
require("ffi/loadlib")
_G.print = saved_print
local SCRIPT_DIR = os.getenv("MOONRUN_DIR" or ".")
do
  package.moonpath = (tostring(SCRIPT_DIR) .. "/?.moon;") .. (package.moonpath or "")
end
local common = require("cantus_common")
local VERSION = common.VERSION
local PREFS = common.PREFS
local need = common.need
local trim = common.trim
local DEFAULT_WORK = os.getenv("GABC_WORK") or ""
local DEFAULT_DATES_FILE = SCRIPT_DIR .. "/campagne_cantus_dates.txt"
local HOURS_ORDER = {
  "Matutinum",
  "Laudes",
  "Prima",
  "Tertia",
  "Sexta",
  "Nona",
  "Vespera",
  "Completorium"
}
local HOUR_RANK = { }
for i, hora in ipairs(HOURS_ORDER) do
  HOUR_RANK[hora] = i
end
local STATUSES = {
  "notée",
  "texte seul",
  "absente de la base"
}
local PSALM_STATUSES = {
  "psalmodié",
  "texte seul"
}
local PSALM_GENRE = "psaume/cantique"
local parse_args
parse_args = function()
  local opts = {
    dates = nil,
    dates_file = nil,
    db = os.getenv("BREVIARIUM_DB") or "",
    gabc = os.getenv("GABC_SRC") or "",
    gregobase = os.getenv("GABC_DB") or "",
    work = DEFAULT_WORK,
    out = nil
  }
  local i = 1
  while arg and arg[i] do
    local a = arg[i]
    if a == "--dates" then
      i = i + 1
      opts.dates = arg[i]
    elseif a == "--dates-file" then
      i = i + 1
      opts.dates_file = arg[i]
    elseif a == "--db" then
      i = i + 1
      opts.db = arg[i]
    elseif a == "--gabc" then
      i = i + 1
      opts.gabc = arg[i]
    elseif a == "--gregobase" then
      i = i + 1
      opts.gregobase = arg[i]
    elseif a == "--work" then
      i = i + 1
      opts.work = arg[i]
    elseif a == "--out" then
      i = i + 1
      opts.out = arg[i]
    else
      io.stderr:write("option inconnue : " .. tostring(a) .. "\n")
      os.exit(2)
    end
    i = i + 1
  end
  return opts
end
local valid_date
valid_date = function(date)
  return (date:match("^%d%d%d%d%-%d%d%-%d%d$")) ~= nil
end
local read_dates
read_dates = function(opts)
  local list = { }
  if opts.dates then
    for d in opts.dates:gmatch("[^,]+") do
      d = trim(d)
      if d ~= "" then
        list[#list + 1] = d
      end
    end
  else
    local path = opts.dates_file or DEFAULT_DATES_FILE
    local ok, err = pcall(function()
      for line in io.lines(path) do
        local _continue_0 = false
        repeat
          line = trim((line:gsub("#.*$", "")))
          if line == "" then
            _continue_0 = true
            break
          end
          for d in line:gmatch("%S+") do
            list[#list + 1] = d
          end
          _continue_0 = true
        until true
        if not _continue_0 then
          break
        end
      end
    end)
    if not (ok) then
      io.stderr:write("liste de dates illisible (" .. tostring(path) .. ") : " .. tostring(tostring(err)) .. "\n")
      os.exit(2)
    end
  end
  local seen = { }
  local unique = { }
  for _index_0 = 1, #list do
    local d = list[_index_0]
    if not (valid_date(d)) then
      io.stderr:write("date invalide : " .. tostring(d) .. "\n")
      os.exit(2)
    end
    if not (seen[d]) then
      seen[d] = true
      unique[#unique + 1] = d
    end
  end
  return unique
end
local LU_PATTERN = "Liber Usualis, Solesmes, 1961, p%.%s*%[?(%d+)"
local lu_page
lu_page = function(sources)
  if not (sources) then
    return ""
  end
  return (tostring(sources):match(LU_PATTERN)) or ""
end
local open_work
open_work = function(path)
  local deps = require("gabc_env").get()
  local ok, db = pcall(deps.open_db, path)
  if not (ok and db) then
    io.stderr:write("base de travail GregoBase illisible (" .. tostring(path) .. ") : " .. tostring(tostring(db)) .. "\n")
    os.exit(2)
  end
  return db
end
local prepare_work
prepare_work = function(db)
  return {
    info = db:prepare([[            SELECT c.version, c.mode, c.sources, l.lyrics
            FROM chants c LEFT JOIN chant_lyrics l ON l.chant_id = c.id
            WHERE c.id = ?]]),
    lu = db:prepare([[            SELECT c.version, c.sources
            FROM do_matches m JOIN chants c ON c.id = m.gregobase_id
            WHERE m.key = ?]])
  }
end
local word_set
word_set = function(s)
  local seen = { }
  local order = { }
  for word in s:gmatch("%S+") do
    if not (seen[word]) then
      seen[word] = true
      order[#order + 1] = word
    end
  end
  return {
    seen = seen,
    order = order,
    n = #order
  }
end
local strip_euouae
strip_euouae = function(s)
  s = tostring(s or "")
  while true do
    local stripped = s:gsub("%s*e%s+u%s+o%s+u%s+a%s+e%s*$", " ")
    if stripped == s then
      break
    end
    s = stripped
  end
  return s
end
local compare_text
compare_text = function(norm, a, b)
  local A = word_set(norm.normalize_text(tostring(a or "")))
  local B = word_set(strip_euouae(norm.normalize_text(tostring(b or ""))))
  if A.n == 0 or B.n == 0 then
    return nil
  end
  local shared = 0
  local _list_0 = A.order
  for _index_0 = 1, #_list_0 do
    local word = _list_0[_index_0]
    if B.seen[word] then
      shared = shared + 1
    end
  end
  return {
    dice = 2 * shared / (A.n + B.n),
    coverage = shared / B.n,
    missing_in_do = (function()
      local _accum_0 = { }
      local _len_0 = 1
      local _list_1 = B.order
      for _index_0 = 1, #_list_1 do
        local word = _list_1[_index_0]
        if not A.seen[word] then
          _accum_0[_len_0] = word
          _len_0 = _len_0 + 1
        end
      end
      return _accum_0
    end)(),
    missing_in_gabc = (function()
      local _accum_0 = { }
      local _len_0 = 1
      local _list_1 = A.order
      for _index_0 = 1, #_list_1 do
        local word = _list_1[_index_0]
        if not B.seen[word] then
          _accum_0[_len_0] = word
          _len_0 = _len_0 + 1
        end
      end
      return _accum_0
    end)()
  }
end
local gabc_lyrics
gabc_lyrics = function(gabc)
  local body = tostring(gabc or "")
  body = (body:match("^.-%%%%\n(.*)$")) or body
  body = body:gsub("<sp>.-</sp>", " ")
  body = body:gsub("%b()", " ")
  body = body:gsub("%b{}", " ")
  body = body:gsub("<[^>]*>", " ")
  return body
end
local campaign_genre
campaign_genre = function(u, pass)
  if pass == "psalm" then
    if u.genre == "capitulum" then
      return "capitule"
    end
    if u.genre == "lectio_brevis" then
      return "leçon brève"
    end
  end
  local label = common.labelOf(u, pass)
  if label == "répons long" then
    return "grand répons"
  end
  return label
end
local is_noted
is_noted = function(value)
  if type(value) == "table" then
    for _index_0 = 1, #value do
      local part = value[_index_0]
      if type(part) == "string" and (part:find("<div class=\"cantus\">", 1, true)) then
        return true
      end
    end
    return false
  end
  return type(value) == "string" and (value:find("<div class=\"cantus\">", 1, true)) ~= nil
end
local campaign
campaign = function(opts)
  local dates = read_dates(opts)
  local norm, psalmodia, invit, db, support
  do
    local _obj_0 = common.openAuditDeps(opts)
    norm, psalmodia, invit, db, support = _obj_0.norm, _obj_0.psalmodia, _obj_0.invit, _obj_0.db, _obj_0.support
  end
  local cantus = require("breviarium.render.cantus")
  local tones = require("gabc_tones")
  local work_db = open_work(opts.work)
  local stmts = prepare_work(work_db)
  local info_cache = { }
  local lu_cache = { }
  local chant_info
  chant_info = function(id)
    id = tonumber(id)
    if not (id) then
      return nil
    end
    local cached = info_cache[id]
    if not (cached == nil) then
      return cached or nil
    end
    local row = stmts.info:reset():bind(id):step()
    if row then
      info_cache[id] = {
        version = row[1] or "",
        mode = row[2] and tostring(row[2]) or "",
        sources = row[3] or "",
        lyrics = row[4]
      }
    else
      info_cache[id] = false
    end
    return info_cache[id] or nil
  end
  local lu_versions
  lu_versions = function(key)
    if not key or key == "" then
      return { }
    end
    local cached = lu_cache[key]
    if cached then
      return cached
    end
    local out = { }
    local seen = { }
    local row = stmts.lu:reset():bind(key):step()
    while row do
      local page = lu_page(row[2])
      if page ~= "" then
        local label = tostring(row[1] or '?') .. " (p. " .. tostring(page) .. ")"
        if not (seen[label]) then
          seen[label] = true
          out[#out + 1] = label
        end
      end
      row = stmts.lu:step()
    end
    lu_cache[key] = out
    return out
  end
  local events = { }
  local proxy = setmetatable({ }, {
    __index = function(self, key)
      local value = db[key]
      if type(value) == "function" then
        return function(...)
          local args = {
            ...
          }
          if args[1] == self then
            args[1] = db
          end
          local result = value(unpack(args))
          if key == "lookup" or key == "lookup_responsory" then
            events[#events + 1] = {
              key = key,
              args = args,
              result = result
            }
          end
          return result
        end
      else
        return value
      end
    end
  })
  local hours = { }
  local _list_0 = support.HOURS
  for _index_0 = 1, #_list_0 do
    local entry = _list_0[_index_0]
    hours[entry[1]] = true
  end
  local n_render = 0
  local ctx = {
    api = {
      render_png = function(gabc, o)
        n_render = n_render + 1
        return "campagne/segment-" .. tostring(n_render) .. ".png"
      end
    },
    base = need(opts.gregobase, "--gregobase / GABC_DB"),
    lookup_db = proxy,
    hours = hours,
    prefs = PREFS,
    width = 772,
    note = 1,
    text = 1,
    nabc = 1
  }
  local makeC = support.makeChant(ctx, "campagne.files", "campagne.files")
  local makeP = support.makePsalmChant(ctx, "campagne.files", "campagne.files")
  local makeI = support.makeInvitatoriumChant(ctx, "campagne.files", "campagne.files")
  local meta_cache = { }
  local tone_cache = { }
  local all_rows = { }
  local flags_by_date = { }
  local current_date = nil
  local n_units = 0
  local psalm_groups = { }
  local current_psalm = nil
  local last_psalm_hora = nil
  local select_meta
  select_meta = function(captured)
    local hit = nil
    local parts = nil
    local absent = false
    for _index_0 = 1, #captured do
      local event = captured[_index_0]
      if event.key == "lookup_responsory" then
        if event.result then
          local _list_1 = event.result
          for _index_1 = 1, #_list_1 do
            local part = _list_1[_index_1]
            if part.chant_id then
              parts = event.result
              break
            end
          end
        end
      elseif event.key == "lookup" then
        if not (event.result) then
          absent = true
        end
        if not hit and event.result then
          hit = event.result
        end
      end
    end
    return {
      hit = hit,
      parts = parts,
      absent = absent
    }
  end
  local make_meta
  make_meta = function(sel)
    local meta = {
      absent = sel.absent
    }
    if sel.parts then
      local _list_1 = sel.parts
      for _index_0 = 1, #_list_1 do
        local part = _list_1[_index_0]
        if part.chant_id then
          meta.id = tonumber(part.chant_id)
          meta.gabc = meta.gabc or part.gabc
          break
        end
      end
    elseif sel.hit then
      meta.id = tonumber(sel.hit.id)
      meta.version = sel.hit.version and tostring(sel.hit.version) or ""
      meta.mode = sel.hit.mode and tostring(sel.hit.mode) or ""
      meta.gabc = sel.hit.gabc
    end
    local info = meta.id and chant_info(meta.id)
    if info then
      if (meta.version or "") == "" and info.version ~= "" then
        meta.version = info.version
      end
      if (meta.mode or "") == "" and info.mode ~= "" then
        meta.mode = info.mode
      end
      meta.sources = info.sources
      meta.lyrics = info.lyrics
    end
    return meta
  end
  local declared_mode
  declared_mode = function(gabc, db_mode)
    local annotation = gabc and (gabc:match("annotation:%s*(%d)"))
    if annotation then
      return annotation
    end
    local header = gabc and (gabc:match("mode:%s*(%d+)"))
    if header then
      return header
    end
    return tostring(db_mode or ""):match("^(%d+)")
  end
  local piece_mode
  piece_mode = function(gabc, db_mode)
    local header = gabc and (gabc:match("mode:%s*(%d+)"))
    if header then
      return header
    end
    return tostring(db_mode or ""):match("^(%d+)")
  end
  local incipit
  incipit = function(text)
    local s = norm.normalize_text(tostring(text or ""))
    s = (s:gsub("%s+", " ")):gsub("^%s+", "")
    return s:sub(1, 60)
  end
  local flag_seen = { }
  local add_flag
  add_flag = function(row, kind, motif)
    if kind ~= "texte seul" and kind ~= "absente de la base" then
      local signature = tostring(row.date) .. "\0" .. tostring(row.hora) .. "\0" .. tostring(kind) .. "\0" .. tostring(row.chant_id) .. "\0" .. tostring(row.text_key)
      if flag_seen[signature] then
        return 
      end
      flag_seen[signature] = true
    end
    row.flags[#row.flags + 1] = {
      kind = kind,
      motif = motif
    }
  end
  local missing_words
  missing_words = function(words)
    words = words or { }
    if #words == 0 then
      return "aucun"
    end
    local shown
    do
      local _accum_0 = { }
      local _len_0 = 1
      for i, w in ipairs(words) do
        if i <= 10 then
          _accum_0[_len_0] = w
          _len_0 = _len_0 + 1
        end
      end
      shown = _accum_0
    end
    local text = table.concat(shown, " ")
    if #words > 10 then
      text = text .. " … (" .. tostring(#words - 10) .. " de plus)"
    end
    return text
  end
  local flag_row
  flag_row = function(row)
    if row.statut ~= "notée" then
      add_flag(row, row.statut, row.statut == "texte seul" and "texte seul" or "absente de la base")
    end
    if row.chant_id ~= "" then
      local version = row.version
      if version ~= "" and version ~= "Solesmes" and version ~= "Solesmes 1961" then
        local lus = lu_versions(row.text_key)
        if #lus > 0 then
          add_flag(row, "version", "version " .. tostring(version) .. " alors que " .. tostring(table.concat(lus, ', ')) .. " avec LU 1961 existe")
        end
      end
      if row.similarite and row.similarite < 0.9 then
        local motif = string.format("similarité %.2f < 0.9", row.similarite)
        if row.sim_detail then
          motif = motif .. (" ; absents du DO : " .. missing_words(row.sim_detail.missing_in_do))
          motif = motif .. (" ; absents du GABC : " .. missing_words(row.sim_detail.missing_in_gabc))
        end
        add_flag(row, "similarité", motif)
      end
      if row.lu == "" then
        add_flag(row, "page LU", "pas de page LU 1961")
      end
    end
    if row.mode_flag then
      return add_flag(row, "mode", row.mode_flag)
    end
  end
  local verse_content
  verse_content = function(text)
    return (tostring(text or ""):match("^/:%d+:%d+[a-z]?:/%s+(.+)$")) or tostring(text or "")
  end
  local record
  record = function(u, value, pass, captured)
    if not (u and u.hora) then
      return 
    end
    local sel = select_meta(captured)
    local tone = nil
    if pass == "psalm" and u.antiphon then
      local antiphon_key = tostring(u.hora) .. "\0" .. tostring(norm.text_key(norm.normalize_text(u.antiphon)))
      if tone_cache[antiphon_key] == nil then
        if sel.hit then
          local t = psalmodia.tone(tones, sel.hit.gabc, psalmodia.modeFor(sel.hit.mode, u.antiphon), {
            hora = u.hora,
            day_name = u.day_name
          })
          tone_cache[antiphon_key] = t and {
            name = t.name,
            mode = t.mode,
            fallback = t.fallback
          } or false
        else
          tone_cache[antiphon_key] = false
        end
      end
      tone = tone_cache[antiphon_key] or nil
    end
    if value == "" then
      return 
    end
    n_units = n_units + 1
    local noted = is_noted(value)
    local genre = campaign_genre(u, pass)
    local raw_text = tostring(u.text or "")
    local cmp_text = raw_text
    if u.genre == "responsorium" and u.raw then
      cmp_text = tostring(u.raw or "")
    end
    if (pass == "psalm" or pass == "invit") and u.antiphon then
      cmp_text = tostring(u.antiphon)
    end
    local key_genre = u.genre or "autre"
    if (pass == "psalm" and u.antiphon) or u.genre == "invitatorium" then
      key_genre = "antiphona"
    end
    local meta_key = tostring(u.hora) .. "\0" .. tostring(key_genre) .. "\0" .. tostring(norm.text_key(norm.normalize_text(cmp_text)))
    local invit_verse = pass == "invit" and u.antiphon and not (norm.normalize_text(u.text or ""):find(norm.normalize_text(u.antiphon), 1, true))
    local meta = nil
    if invit_verse then
      meta = {
        absent = false
      }
    else
      meta = meta_cache[meta_key]
      if not (meta) then
        meta = make_meta(sel)
        meta_cache[meta_key] = meta
      end
    end
    if genre == PSALM_GENRE then
      local new_group = u.hora ~= last_psalm_hora or not current_psalm or u.verse_index == 1 or (u.verse_index ~= 0 and u.verse_index ~= (current_psalm.last_index or 0) + 1)
      if new_group then
        current_psalm = {
          date = current_date,
          hora = u.hora,
          genre = genre,
          incipit = incipit(verse_content(raw_text)),
          statut = tone and "psalmodié" or "texte seul",
          chant_id = meta.id and tostring(meta.id) or "",
          version = meta.version or "",
          mode = piece_mode(meta.gabc, meta.mode) or "",
          ton = tone and tone.name or "",
          similarite = nil,
          lu = meta.sources and lu_page(meta.sources) or "",
          text_key = norm.text_key(norm.normalize_text(cmp_text)),
          last_index = u.verse_index,
          flags = { },
          seq = n_units
        }
        psalm_groups[#psalm_groups + 1] = current_psalm
        last_psalm_hora = u.hora
      else
        current_psalm.last_index = u.verse_index
        if tone and current_psalm.ton == "" then
          current_psalm.ton = tone.name
          current_psalm.statut = "psalmodié"
        end
      end
      return 
    end
    local row = {
      date = current_date,
      hora = u.hora,
      genre = genre,
      incipit = incipit(raw_text),
      statut = noted and "notée" or (meta.id and "texte seul") or (meta.absent and "absente de la base") or "texte seul",
      chant_id = meta.id and tostring(meta.id) or "",
      version = meta.version or "",
      mode = piece_mode(meta.gabc, meta.mode) or "",
      ton = "",
      similarite = nil,
      sim_detail = nil,
      lu = meta.sources and lu_page(meta.sources) or "",
      text_key = norm.text_key(norm.normalize_text(cmp_text)),
      flags = { },
      seq = n_units
    }
    if pass ~= "psalm" and not invit_verse and meta.id then
      local sim = compare_text(norm, cmp_text, meta.lyrics or gabc_lyrics(meta.gabc))
      if sim then
        if u.genre == "responsorium" then
          row.similarite = math.max(sim.dice, sim.coverage)
        else
          row.similarite = sim.dice
        end
        row.sim_detail = sim
      end
    end
    if pass == "cantus" and u.genre == "antiphona" then
      local antiphon_key = tostring(u.hora) .. "\0" .. tostring(norm.text_key(norm.normalize_text(u.text)))
      tone = tone_cache[antiphon_key]
      if tone then
        row.ton = tone.name
        local declared = declared_mode(meta.gabc, meta.mode)
        if declared and tone.mode and tonumber(declared) ~= tonumber(tone.mode) then
          row.mode_flag = "mode " .. tostring(declared) .. " ≠ ton rendu " .. tostring(tone.name)
        end
      elseif tone == false then
        local declared = declared_mode(meta.gabc, meta.mode)
        if declared then
          row.mode_flag = "mode " .. tostring(declared) .. " sans ton psalmodique rendu"
        end
      end
    end
    flag_row(row)
    all_rows[#all_rows + 1] = row
    local bucket = flags_by_date[current_date]
    if not (bucket) then
      bucket = { }
      flags_by_date[current_date] = bucket
    end
    bucket[#bucket + 1] = row
  end
  local flush_psalms
  flush_psalms = function()
    for _index_0 = 1, #psalm_groups do
      local group = psalm_groups[_index_0]
      if group.ton == "" then
        group.flags[#group.flags + 1] = {
          kind = "psaume sans ton",
          motif = "psaume/cantique sans ton psalmodique rendu"
        }
      end
      all_rows[#all_rows + 1] = group
      local bucket = flags_by_date[group.date]
      if not (bucket) then
        bucket = { }
        flags_by_date[group.date] = bucket
      end
      bucket[#bucket + 1] = group
    end
    psalm_groups = { }
    current_psalm = nil
    last_psalm_hora = nil
  end
  local wrap
  wrap = function(fn, pass)
    return function(u)
      local before = #events
      local value = fn(u)
      local captured = { }
      for i = before + 1, #events do
        captured[#captured + 1] = events[i]
      end
      record(u, value, pass, captured)
      return value
    end
  end
  local chantC = wrap(makeC, "cantus")
  local chantP = wrap(makeP, "psalm")
  local chantI = wrap(makeI, "invit")
  local out
  if opts.out then
    out = io.open(opts.out, "w")
  else
    out = io.stdout
  end
  if not (out) then
    io.stderr:write("sortie impossible : " .. tostring(opts.out) .. "\n")
    os.exit(2)
  end
  out:write("date\thora\tgenre\tincipit\tstatut\tchant_id\tversion\tmode\tton_psalmique\tsimilarite\tlu_1961\n")
  local cell
  cell = function(value)
    return (tostring(value or ""):gsub("[\t\r\n]+", " "))
  end
  local t0 = os.time()
  for _index_0 = 1, #dates do
    local date = dates[_index_0]
    current_date = date
    local y, m, d = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    local text = common.office_text(need(opts.db, "--db / BREVIARIUM_DB"), tonumber(y), tonumber(m), tonumber(d))
    invit.replace(text, chantI)
    psalmodia.replace(text, chantP)
    flush_psalms()
    cantus.replace(text, chantC)
    local rows = flags_by_date[date] or { }
    table.sort(rows, function(a, b)
      local ra = HOUR_RANK[a.hora] or 99
      local rb = HOUR_RANK[b.hora] or 99
      if ra ~= rb then
        return ra < rb
      end
      return a.seq < b.seq
    end)
    for _index_1 = 1, #rows do
      local row = rows[_index_1]
      out:write(table.concat({
        cell(row.date),
        cell(row.hora),
        cell(row.genre),
        cell(row.incipit),
        cell(row.statut),
        cell(row.chant_id),
        cell(row.version),
        cell(row.mode),
        cell(row.ton),
        row.similarite and string.format("%.2f", row.similarite) or "",
        cell(row.lu)
      }, "\t"))
      out:write("\n")
    end
  end
  local elapsed = os.time() - t0
  if out ~= io.stdout then
    out:close()
  end
  local flag_counts
  flag_counts = function(rows)
    local counts = { }
    for _index_0 = 1, #rows do
      local row = rows[_index_0]
      local _list_1 = row.flags
      for _index_1 = 1, #_list_1 do
        local flag = _list_1[_index_1]
        counts[flag.kind] = (counts[flag.kind] or 0) + 1
      end
    end
    return counts
  end
  local is_psalm
  is_psalm = function(row)
    return row.genre == PSALM_GENRE
  end
  local status_counts
  status_counts = function(rows)
    local counts = { }
    for _index_0 = 1, #STATUSES do
      local status = STATUSES[_index_0]
      counts[status] = 0
    end
    for _index_0 = 1, #rows do
      local _continue_0 = false
      repeat
        local row = rows[_index_0]
        if is_psalm(row) then
          _continue_0 = true
          break
        end
        counts[row.statut] = (counts[row.statut] or 0) + 1
        _continue_0 = true
      until true
      if not _continue_0 then
        break
      end
    end
    return counts
  end
  local psalm_status_line
  psalm_status_line = function(rows)
    local psalms
    do
      local _accum_0 = { }
      local _len_0 = 1
      for _index_0 = 1, #rows do
        local row = rows[_index_0]
        if is_psalm(row) then
          _accum_0[_len_0] = row
          _len_0 = _len_0 + 1
        end
      end
      psalms = _accum_0
    end
    if #psalms == 0 then
      return nil
    end
    local counts = { }
    for _index_0 = 1, #PSALM_STATUSES do
      local status = PSALM_STATUSES[_index_0]
      counts[status] = 0
    end
    for _index_0 = 1, #psalms do
      local row = psalms[_index_0]
      counts[row.statut] = (counts[row.statut] or 0) + 1
    end
    local parts = { }
    for _index_0 = 1, #PSALM_STATUSES do
      local status = PSALM_STATUSES[_index_0]
      parts[#parts + 1] = tostring(status) .. " " .. tostring(counts[status] or 0)
    end
    return "psaumes/cantiques : " .. tostring(table.concat(parts, ' ; ')) .. " ; total " .. tostring(#psalms)
  end
  local status_line
  status_line = function(rows)
    local counts = status_counts(rows)
    local parts = { }
    for _index_0 = 1, #STATUSES do
      local status = STATUSES[_index_0]
      parts[#parts + 1] = tostring(status) .. " " .. tostring(counts[status] or 0)
    end
    local n_pieces = 0
    for _index_0 = 1, #rows do
      local row = rows[_index_0]
      if not is_psalm(row) then
        n_pieces = n_pieces + 1
      end
    end
    local line = tostring(table.concat(parts, ' ; ')) .. " ; total " .. tostring(n_pieces)
    local psalm_line = psalm_status_line(rows)
    if psalm_line then
      line = line .. (" || " .. psalm_line)
    end
    return line
  end
  local flag_line
  flag_line = function(rows)
    local counts = flag_counts(rows)
    local kinds
    do
      local _accum_0 = { }
      local _len_0 = 1
      for kind in pairs(counts) do
        _accum_0[_len_0] = kind
        _len_0 = _len_0 + 1
      end
      kinds = _accum_0
    end
    table.sort(kinds)
    local parts = { }
    for _index_0 = 1, #kinds do
      local kind = kinds[_index_0]
      parts[#parts + 1] = tostring(kind) .. " " .. tostring(counts[kind])
    end
    return table.concat(parts, " ; ")
  end
  local err = io.stderr
  for _index_0 = 1, #dates do
    local date = dates[_index_0]
    local rows = flags_by_date[date] or { }
    err:write("\n== " .. tostring(date) .. "\n")
    err:write("   statut : " .. tostring(status_line(rows)) .. "\n")
    err:write("   drapeaux : " .. tostring(flag_line(rows)) .. "\n")
    for _index_1 = 1, #rows do
      local row = rows[_index_1]
      local _list_1 = row.flags
      for _index_2 = 1, #_list_1 do
        local flag = _list_1[_index_2]
        err:write("   " .. tostring(row.hora) .. "\t" .. tostring(row.genre) .. "\t" .. tostring(row.incipit) .. "\t" .. tostring(flag.motif) .. "\n")
      end
    end
  end
  err:write("\n== Global\n")
  err:write("   statut : " .. tostring(status_line(all_rows)) .. "\n")
  err:write("   drapeaux : " .. tostring(flag_line(all_rows)) .. "\n")
  err:write("   " .. tostring(#dates) .. " dates, " .. tostring(#all_rows) .. " lignes, " .. tostring(n_render) .. " gravures factices, " .. tostring(elapsed) .. " s\n")
  work_db:close()
  return db:close()
end
local opts = parse_args()
if not (opts.work ~= "") then
  io.stderr:write("--work / GABC_WORK manquant : le passer en option ou par variable d'environnement\n")
  os.exit(2)
end
return campaign(opts)
