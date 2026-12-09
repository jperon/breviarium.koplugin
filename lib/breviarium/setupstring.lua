local doRead, splitAll, rtrim
do
  local _obj_0 = require("breviarium.fileutil")
  doRead, splitAll, rtrim = _obj_0.doRead, _obj_0.splitAll, _obj_0.rtrim
end
local condition = require("breviarium.condition")
local processconditional = require("breviarium.processconditional")
local setupstring = { }
local matchSectionHeader
matchSectionHeader = function(line)
  local name, rest = line:match("^%s*%[([^%]]+)%]%s*(.-)%s*$")
  if not (name) then
    return nil, nil
  end
  if rest == "" then
    return name, nil
  end
  local paren_content = rest:match("^%((.*)%)$")
  if not (paren_content) then
    return name, nil
  end
  return name, processconditional.extractCondition(paren_content)
end
setupstring.parseFile = function(lines, ctx)
  local sections = {
    __preamble = { }
  }
  local key = "__preamble"
  local use_this_section = true
  for _index_0 = 1, #lines do
    local line = lines[_index_0]
    local name, cond = matchSectionHeader(line)
    if name then
      use_this_section = (not cond) or condition.vero(cond, ctx)
      if use_this_section then
        key = name
        sections[key] = { }
      end
    elseif use_this_section then
      table.insert(sections[key], line)
    end
  end
  local result = { }
  for name, raw_lines in pairs(sections) do
    local resolved = processconditional.processConditionalLines(raw_lines, ctx)
    result[name] = #resolved == 0 and "" or (table.concat(resolved, "\n") .. "\n")
  end
  return result
end
setupstring.parseFilePath = function(path, ctx)
  return setupstring.parseFile(doRead(path), ctx)
end
setupstring.setupstring = function(lines, ctx)
  local sections = setupstring.parseFile(lines, ctx)
  if sections.Officium then
    local rank_fields = splitAll(sections.Rank or "", ";;")
    rank_fields[1] = rtrim(sections.Officium)
    sections.Rank = table.concat(rank_fields, ";;")
  end
  return sections
end
setupstring.setupstringPath = function(path, ctx)
  return setupstring.setupstring((doRead(path)), ctx)
end
return setupstring