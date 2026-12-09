local office = { }
office.subdirname = function(subdir, version)
  if version:find("Cisterciensis") then
    return tostring(subdir) .. "Cist/"
  end
  if version:match("^Monastic") then
    return tostring(subdir) .. "M/"
  end
  if version:match("^Ordo Praedicatorum") then
    return tostring(subdir) .. "OP/"
  end
  return tostring(subdir) .. "/"
end
local FOLDERS = {
  "Sancti",
  "Tempora",
  "Commune"
}
local substituteFolderSuffix
substituteFolderSuffix = function(file, suffix, replacement)
  replacement = replacement or ""
  for _index_0 = 1, #FOLDERS do
    local folder = FOLDERS[_index_0]
    local prefix = folder .. suffix
    if file:sub(1, #prefix) == prefix then
      return folder .. replacement .. file:sub(#prefix + 1), 1
    end
  end
  return file, 0
end
office.checkLatinFile = function(latin, file)
  local had_txt = (file:match("%.txt$")) and true or false
  if had_txt then
    file = file:gsub("%.txt$", "")
  end
  local finish
  finish = function(f)
    return f .. (had_txt and ".txt" or "")
  end
  if latin:exists(file .. ".txt") then
    return finish(file)
  end
  local cist_sub, n = substituteFolderSuffix(file, "Cist", "M")
  if n > 0 then
    file = cist_sub
    if latin:exists(file .. ".txt") then
      return finish(file)
    end
  end
  local m_sub, n2 = substituteFolderSuffix(file, "M")
  if n2 == 0 then
    m_sub, n2 = substituteFolderSuffix(file, "OP")
  end
  if n2 > 0 then
    file = m_sub
    if latin:exists(file .. ".txt") then
      return finish(file)
    end
  end
  return nil
end
return office