local condition = require("breviarium.condition")
local trim, collapseSpaces
do
  local _obj_0 = require("breviarium.fileutil")
  trim, collapseSpaces = _obj_0.trim, _obj_0.collapseSpaces
end
local processconditional = { }
local SCOPE_NULL = 0
local SCOPE_LINE = 1
local SCOPE_CHUNK = 2
local SCOPE_NEST = 3
local COND_NOT_YET_AFFIRMATIVE = 0
local COND_AFFIRMATIVE = 1
local COND_DUMMY_FRAME = 2
local STOPWORDS = {
  "attamen",
  "atque",
  "vero",
  "sed",
  "deinde",
  "si"
}
local STOPWORD_WEIGHT = {
  attamen = 3,
  atque = 2,
  vero = 1,
  sed = 1,
  deinde = 1,
  si = 0
}
local BACKSCOPED_STOPWORD = {
  sed = true,
  vero = true,
  atque = true,
  attamen = true
}
local extractStopword
extractStopword = function(s)
  local word, rest = s:match("^(%a+)%s+(.*)$")
  if word then
    local lw = word:lower()
    for _index_0 = 1, #STOPWORDS do
      local sw = STOPWORDS[_index_0]
      if lw == sw then
        return sw, rest
      end
    end
  end
  return "", s
end
local LOCO_PREFIXES = {
  "loco huius versus ",
  "loco hujus versus ",
  "loco horum versuum "
}
local DICITUR_CORES = {
  "dicitur semper",
  "dicitur",
  "dicuntur semper",
  "dicuntur"
}
local OMITTITUR_CORES = {
  "hic versus omittitur",
  "hoc versus omittitur",
  "omittitur"
}
local OMITTUNTUR_CORES = {
  "hæc versus omittuntur",
  "hi versus omittuntur",
  "haec versus omittuntur",
  "omittuntur"
}
local SCOPE_CANDIDATES
do
  local cores = { }
  local _list_0 = {
    DICITUR_CORES,
    OMITTITUR_CORES,
    OMITTUNTUR_CORES
  }
  for _index_0 = 1, #_list_0 do
    local list = _list_0[_index_0]
    for _index_1 = 1, #list do
      local core = list[_index_1]
      table.insert(cores, core)
    end
  end
  local all = { }
  for _index_0 = 1, #cores do
    local core = cores[_index_0]
    table.insert(all, core)
    for _index_1 = 1, #LOCO_PREFIXES do
      local loco = LOCO_PREFIXES[_index_1]
      table.insert(all, loco .. core)
    end
  end
  table.sort(all, function(a, b)
    return #a > #b
  end)
  SCOPE_CANDIDATES = all
end
local extractScope
extractScope = function(s)
  s = collapseSpaces(trim(s))
  local lower = s:lower()
  for _index_0 = 1, #SCOPE_CANDIDATES do
    local _continue_0 = false
    repeat
      do
        local cand = SCOPE_CANDIDATES[_index_0]
        local clen = #cand
        if #lower < clen then
          _continue_0 = true
          break
        end
        if not (lower:sub(-clen) == cand) then
          _continue_0 = true
          break
        end
        if not (#lower == clen or lower:sub(-clen - 1, -clen - 1) == " ") then
          _continue_0 = true
          break
        end
        return trim(s:sub(1, #s - clen)), s:sub(#s - clen + 1)
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return s, ""
end
processconditional.extractCondition = function(paren_content)
  local trimmed = collapseSpaces(trim(paren_content))
  local _, after_stopword = extractStopword(trimmed)
  local cond_text
  cond_text, _ = extractScope(after_stopword)
  return cond_text
end
local parseConditionalDirective
parseConditionalDirective = function(paren_content, ctx)
  local trimmed = collapseSpaces(trim(paren_content))
  local stopword, after_stopword = extractStopword(trimmed)
  local cond_text, scope_text = extractScope(after_stopword)
  local strength = STOPWORD_WEIGHT[stopword] or 0
  local result = condition.vero(cond_text, ctx)
  local implicit_backscope = BACKSCOPED_STOPWORD[stopword] or false
  local scope_lower = scope_text:lower()
  local backscope
  if scope_lower:find("versuum", 1, true) or scope_lower:find("omittuntur", 1, true) then
    backscope = SCOPE_NEST
  elseif scope_lower:find("versus", 1, true) or scope_lower:find("omittitur", 1, true) then
    backscope = SCOPE_CHUNK
  elseif (not scope_lower:find("semper", 1, true)) and implicit_backscope then
    backscope = SCOPE_LINE
  else
    backscope = SCOPE_NULL
  end
  local forwardscope
  if scope_lower:find("omittitur", 1, true) or scope_lower:find("omittuntur", 1, true) then
    forwardscope = SCOPE_NULL
  elseif scope_lower:find("dicuntur", 1, true) then
    forwardscope = (backscope == SCOPE_CHUNK) and SCOPE_CHUNK or SCOPE_NEST
  else
    forwardscope = (backscope == SCOPE_CHUNK or backscope == SCOPE_NEST) and SCOPE_CHUNK or SCOPE_LINE
  end
  return strength, result, backscope, forwardscope
end
local isBlank
isBlank = function(line)
  return line:match("^%s*_?%s*$") ~= nil
end
processconditional.processConditionalLines = function(lines, ctx)
  local output = { }
  local stack = {
    {
      COND_AFFIRMATIVE,
      SCOPE_NEST
    }
  }
  local offsets = {
    -1
  }
  for _index_0 = 1, #lines do
    local _continue_0 = false
    repeat
      local raw_line = lines[_index_0]
      local line = raw_line
      local paren_content, sequel = line:match("^%s*%((.-)%)%s*(.*)$")
      if paren_content then
        local strength, result, backscope, forwardscope = parseConditionalDirective(paren_content, ctx)
        line = sequel
        local top = stack[#stack]
        local offsets_last = #offsets - 1
        if top[1] == COND_AFFIRMATIVE or strength >= offsets_last then
          if strength >= offsets_last then
            stack = { }
          elseif strength >= offsets_last - (#stack - 1) then
            local newlen = offsets_last - strength
            for i = #stack, newlen + 1, -1 do
              stack[i] = nil
            end
          end
          if result then
            local fence = (offsets_last >= strength) and offsets[strength + 1] or -1
            if backscope == SCOPE_LINE then
              if (#output - 1) > fence then
                table.remove(output)
              end
            elseif backscope == SCOPE_CHUNK then
              while (#output - 1) > fence and not isBlank(output[#output]) do
                table.remove(output)
              end
              while (#output - 1) > fence and isBlank(output[#output]) do
                table.remove(output)
              end
            elseif backscope == SCOPE_NEST then
              for i = #output, fence + 2, -1 do
                output[i] = nil
              end
            end
          end
          if forwardscope == SCOPE_NULL then
            forwardscope = SCOPE_NEST
            result = true
          end
          if result then
            for i = 0, strength do
              offsets[i + 1] = #output - 1
            end
          end
          while strength < (#offsets - 1) - #stack - 1 do
            table.insert(stack, {
              COND_DUMMY_FRAME,
              forwardscope
            })
          end
          table.insert(stack, {
            (result and COND_AFFIRMATIVE or COND_NOT_YET_AFFIRMATIVE),
            forwardscope
          })
        end
        if not line or line == "" then
          _continue_0 = true
          break
        end
      end
      line = line:gsub("^~", "")
      local top = stack[#stack]
      if top[1] == COND_AFFIRMATIVE then
        table.insert(output, line)
      end
      while true do
        top = stack[#stack]
        if not (top) then
          break
        end
        local should_pop = top[2] == SCOPE_LINE or (top[2] == SCOPE_CHUNK and isBlank(line))
        if not (should_pop) then
          break
        end
        local repeat_pop = true
        while repeat_pop do
          table.remove(stack)
          repeat_pop = (#stack > 0) and stack[#stack][1] == COND_DUMMY_FRAME
        end
        if #stack == 0 then
          table.insert(stack, {
            COND_AFFIRMATIVE,
            SCOPE_NEST
          })
        end
      end
      _continue_0 = true
    until true
    if not _continue_0 then
      break
    end
  end
  return output
end
return processconditional