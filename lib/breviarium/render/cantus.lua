local cantus = { }
local HORA_IDS = {
  Matutinum = "Matutinum",
  Laudes = "Laudes",
  Prima = "Prima",
  Tertia = "Tertia",
  Sexta = "Sexta",
  Nona = "Nona",
  ["Vesperæ"] = "Vespera",
  Completorium = "Completorium"
}
cantus.HORA_IDS = HORA_IDS
local section_name
section_name = function(line)
  local title = line:match("^%[(.+)%]$")
  if not (title) then
    return nil
  end
  return (title:match("^(.-)%s*{")) or title
end
local resp_part
resp_part = function(line)
  if line:match("^V%. Glória Patri") then
    return "gloria"
  end
  if line:match("^R%.br%. ") then
    return "rbr"
  end
  if line:match("^R%. ") then
    return "r"
  end
  if line:sub(1, 1) == "*" then
    return "star"
  end
  if line:match("^V%. ") then
    return "v"
  end
  if line == "_" then
    return "sep"
  end
  return nil
end
local is_resp_start
is_resp_start = function(lines, i)
  local line = lines[i]
  if not (line) then
    return false
  end
  if not (line:match("^R%.")) then
    return false
  end
  if line:match("^R%.br%.") then
    return true
  end
  local nxt = lines[i + 1]
  if not (nxt) then
    return false
  end
  if nxt:sub(1, 1) == "*" then
    return true
  end
  return (line:find("*", 1, true)) and ((nxt:match("^V%. ")) ~= nil)
end
local collect_responsory
collect_responsory = function(lines, i)
  local parts = { }
  local raw_lines = { }
  local groups = { }
  local responses = { }
  local gloria = false
  local state = "corpus"
  local group_first = i
  local close_group
  close_group = function(kind, last)
    if last < group_first then
      return 
    end
    local slice
    do
      local _accum_0 = { }
      local _len_0 = 1
      for k = group_first, last do
        _accum_0[_len_0] = lines[k]
        _len_0 = _len_0 + 1
      end
      slice = _accum_0
    end
    groups[#groups + 1] = {
      kind = kind,
      first = group_first,
      last = last,
      text = table.concat(slice, "\n")
    }
  end
  local j = i
  while j <= #lines do
    local _continue_0 = false
    repeat
      local line = lines[j]
      local kind = resp_part(line)
      if not (kind) then
        break
      end
      if kind == "gloria" then
        close_group(state, j - 1)
        groups[#groups + 1] = {
          kind = "gloria",
          first = j,
          last = j,
          text = line
        }
        raw_lines[#raw_lines + 1] = "&Gloria1"
        state = "after_gloria"
        gloria = true
        group_first = j + 1
        j = j + 1
        _continue_0 = true
        break
      end
      if gloria and kind == "r" then
        parts[#parts + 1] = line
        raw_lines[#raw_lines + 1] = line
        close_group("corpus", j)
        j = j + 1
        break
      end
      if state == "corpus" and kind == "v" then
        close_group("corpus", j - 1)
        state = "versus"
        group_first = j
      elseif state == "versus" and kind == "r" then
        close_group("versus", j - 1)
        state = "repetitio"
        group_first = j
      elseif state == "repetitio" and kind == "r" then
        close_group("repetitio", j - 1)
        state = "final"
        group_first = j
      end
      parts[#parts + 1] = line
      if kind == "star" and #raw_lines > 0 then
        local target = #raw_lines
        while target > 0 and raw_lines[target] == "_" do
          target = target - 1
        end
        if target > 0 then
          raw_lines[target] = raw_lines[target] .. " " .. line
        else
          raw_lines[#raw_lines + 1] = line
        end
      else
        raw_lines[#raw_lines + 1] = line
      end
      if kind == "r" or kind == "rbr" then
        responses[line] = true
      end
      j = j + 1
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  close_group(state, j - 1)
  return {
    parts = parts,
    raw_lines = raw_lines,
    groups = groups,
    next = j,
    responses = responses,
    gloria = gloria
  }
end
local trim_versicle
trim_versicle = function(lines)
  local n = #lines
  while n >= 2 and (lines[n]:match("^R%. ")) and (lines[n - 1]:match("^V%. ")) do
    n = n - 2
  end
  return n
end
local is_token
is_token = function(line)
  return line:sub(1, 1) == "\1"
end
local is_rubric
is_rubric = function(line)
  return line:match("^/:.*:/$") ~= nil
end
cantus.units = function(text)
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
  local units = { }
  local hora = nil
  local section = nil
  local hymn_armed = false
  local invit_done = false
  local pending = nil
  local bi = 0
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
      if pending then
        local first_line = lines[1]
        if first_line and (first_line:match("^R%. ")) and pending.responses[first_line] then
          pending.parts[#pending.parts + 1] = first_line
          pending.raw_lines[#pending.raw_lines + 1] = first_line
          pending.groups[#pending.groups + 1] = {
            kind = "corpus",
            block = bi,
            first = 1,
            last = 1,
            text = first_line
          }
          units[#units + 1] = {
            hora = pending.hora,
            genre = "responsorium",
            text = table.concat(pending.parts, "\n"),
            raw = table.concat(pending.raw_lines, "\n"),
            groups = pending.groups,
            block = pending.block,
            first = pending.first,
            last = pending.last,
            extra = {
              {
                block = bi,
                first = 1,
                last = 1
              }
            }
          }
          start = lines[2] == "_" and 3 or 2
        else
          units[#units + 1] = {
            hora = pending.hora,
            genre = "responsorium",
            text = table.concat(pending.parts, "\n"),
            raw = table.concat(pending.raw_lines, "\n"),
            groups = pending.groups,
            block = pending.block,
            first = pending.first,
            last = pending.last,
            extra = { }
          }
        end
        pending = nil
      end
      local i = start
      while i <= #lines do
        local _continue_1 = false
        repeat
          local line = lines[i]
          local hora_name = line:match("^%-%-%- (.+) %-%-%-$")
          if hora_name then
            hora = HORA_IDS[hora_name] or hora_name
            i = i + 1
            _continue_1 = true
            break
          end
          local name = section_name(line)
          if name then
            section = name
            hymn_armed = name == "Hymnus"
            invit_done = false
            i = i + 1
            _continue_1 = true
            break
          end
          if line == "!Hymnus" or hymn_armed then
            local body_start = i + 1
            if hymn_armed then
              body_start = i
            end
            hymn_armed = false
            local n = trim_versicle(lines)
            while body_start <= n and (is_token(lines[body_start]) or is_rubric(lines[body_start])) do
              body_start = body_start + 1
            end
            while n >= body_start and (is_token(lines[n]) or is_rubric(lines[n])) do
              n = n - 1
            end
            if n >= body_start then
              local body = { }
              for k = body_start, n do
                local _continue_2 = false
                repeat
                  if is_token(lines[k]) then
                    _continue_2 = true
                    break
                  end
                  body[#body + 1] = lines[k]
                  _continue_2 = true
                until true
                if not _continue_2 then
                  break
                end
              end
              if #body > 0 then
                units[#units + 1] = {
                  hora = hora,
                  genre = "hymnus",
                  text = table.concat(body, "\n"),
                  block = bi,
                  first = body_start,
                  last = n
                }
              end
            end
            i = #lines + 1
            _continue_1 = true
            break
          end
          if line == "!Te Deum" then
            local body = { }
            for k = i + 1, #lines do
              body[#body + 1] = lines[k]
            end
            if #body > 0 then
              units[#units + 1] = {
                hora = hora,
                genre = "hymnus",
                text = table.concat(body, "\n"),
                block = bi,
                first = i + 1,
                last = #lines
              }
            end
            i = #lines + 1
            _continue_1 = true
            break
          end
          if section == "Antiphona finalis B.M.V." then
            local body = { }
            local k = i
            while k <= #lines and not (lines[k]:match("^[VRvr]%. ")) do
              if not (lines[k] == "_") then
                body[#body + 1] = lines[k]
              end
              k = k + 1
            end
            if #body > 0 then
              units[#units + 1] = {
                hora = hora,
                genre = "antiphona",
                text = table.concat(body, "\n"),
                block = bi,
                first = i,
                last = k - 1
              }
            end
            section = nil
            i = k
            _continue_1 = true
            break
          end
          if is_resp_start(lines, i) then
            local got = collect_responsory(lines, i)
            local _list_0 = got.groups
            for _index_1 = 1, #_list_0 do
              local group = _list_0[_index_1]
              group.block = bi
            end
            if got.gloria and got.next > #lines then
              pending = {
                hora = hora,
                parts = got.parts,
                raw_lines = got.raw_lines,
                groups = got.groups,
                block = bi,
                first = i,
                last = #lines,
                responses = got.responses
              }
            else
              units[#units + 1] = {
                hora = hora,
                genre = "responsorium",
                text = table.concat(got.parts, "\n"),
                raw = table.concat(got.raw_lines, "\n"),
                groups = got.groups,
                block = bi,
                first = i,
                last = got.next - 1
              }
            end
            i = got.next
            _continue_1 = true
            break
          end
          local ant = line:match("^Ant%. (.+)$")
          if ant then
            local genre = "antiphona"
            if section == "Invitatorium" then
              genre = "invitatorium"
              if invit_done then
                i = i + 1
                _continue_1 = true
                break
              end
              invit_done = true
            end
            units[#units + 1] = {
              hora = hora,
              genre = genre,
              text = ant,
              block = bi,
              first = i,
              last = i
            }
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
  return units
end
cantus.replaceUnits = function(text, units, chant, prefix)
  local repls = { }
  local tokens = { }
  local n = 0
  prefix = prefix or "\1cantus:"
  local putRepl
  putRepl = function(block, first, last, token)
    local _update_0 = block
    repls[_update_0] = repls[_update_0] or { }
    repls[block][first] = {
      last = last,
      token = token
    }
  end
  for _index_0 = 1, #units do
    local _continue_0 = false
    repeat
      local u = units[_index_0]
      local value = chant(u)
      if not (value) then
        _continue_0 = true
        break
      end
      if u.groups and type(value) == "table" then
        for i, part in ipairs(u.groups) do
          local _continue_1 = false
          repeat
            local html = value[i]
            if not (html) then
              _continue_1 = true
              break
            end
            local token = nil
            if html ~= "" then
              n = n + 1
              token = tostring(prefix) .. tostring(n) .. "\1"
              tokens[token] = html
            end
            putRepl(part.block, part.first, part.last, token)
            _continue_1 = true
          until true
          if not _continue_1 then
            break
          end
        end
        _continue_0 = true
        break
      end
      local token = nil
      if value ~= "" then
        n = n + 1
        token = tostring(prefix) .. tostring(n) .. "\1"
        tokens[token] = value
      end
      putRepl(u.block, u.first, u.last, token)
      local _list_0 = (u.extra or { })
      for _index_1 = 1, #_list_0 do
        local e = _list_0[_index_1]
        putRepl(e.block, e.first, e.last, nil)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local out = { }
  local bi = 0
  for block in (text .. "\n\n"):gmatch("(.-)\n\n") do
    local _continue_0 = false
    repeat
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
        out[#out + 1] = block
        _continue_0 = true
        break
      end
      bi = bi + 1
      local r = repls[bi]
      if not (r) then
        out[#out + 1] = block
        _continue_0 = true
        break
      end
      local kept = { }
      local i = 1
      while i <= #lines do
        local rep = r[i]
        if rep then
          if rep.token then
            kept[#kept + 1] = rep.token
          end
          i = rep.last + 1
        else
          kept[#kept + 1] = lines[i]
          i = i + 1
        end
      end
      out[#out + 1] = table.concat(kept, "\n")
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  local result = table.concat(out, "\n\n")
  local trailing = 0
  while trailing < #text and text:sub(#text - trailing, #text - trailing) == "\n" do
    trailing = trailing + 1
  end
  if trailing % 2 == 1 then
    result = result .. "\n"
  end
  return {
    text = result,
    tokens = tokens
  }
end
cantus.replace = function(text, chant)
  return cantus.replaceUnits(text, cantus.units(text), chant)
end
cantus.is_resp_start = is_resp_start
cantus.collect_responsory = collect_responsory
return cantus
