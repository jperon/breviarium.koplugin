local fileutil = { }
fileutil.splitContent = function(content)
  if not (content and content ~= "") then
    return { }
  end
  content = content:gsub("^\239\187\191", "")
  content = content:gsub("\r\n", "\n")
  if content == "" then
    return { }
  end
  local lines
  do
    local _accum_0 = { }
    local _len_0 = 1
    for line in (content .. "\n"):gmatch("(.-)\n") do
      _accum_0[_len_0] = line
      _len_0 = _len_0 + 1
    end
    lines = _accum_0
  end
  while #lines > 0 and lines[#lines] == "" do
    table.remove(lines)
  end
  return lines
end
fileutil.doRead = function(path)
  local file = io.open(path, "r")
  if not (file) then
    return { }
  end
  local content = file:read("*a")
  file:close()
  return fileutil.splitContent(content)
end
fileutil.splitAll = function(str, sep)
  local parts = { }
  local start = 1
  while true do
    local pos = str:find(sep, start, true)
    if not (pos) then
      table.insert(parts, str:sub(start))
      break
    end
    table.insert(parts, str:sub(start, pos - 1))
    start = pos + #sep
  end
  return parts
end
fileutil.splitTwo = function(str, sep)
  local parts = fileutil.splitAll(str, sep)
  return parts[1], parts[2]
end
fileutil.splitFirst = function(str, sep)
  local pos = str:find(sep, 1, true)
  if not (pos) then
    return str, nil
  end
  return str:sub(1, pos - 1), str:sub(pos + #sep)
end
fileutil.trim = function(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end
fileutil.rtrim = function(s)
  return (s:gsub("%s+$", ""))
end
fileutil.collapseSpaces = function(s)
  return (s:gsub("%s+", " "))
end
return fileutil