local i18n = { }
i18n.template = function(str, ...)
  local args = {
    ...
  }
  if select("#", ...) == 0 then
    return str
  end
  local result = str:gsub("%%([1-9][0-9]?)", function(i)
    return args[tonumber(i)]
  end)
  return result
end
i18n._ = function(s)
  return s
end
i18n.setTranslator = function(fn)
  i18n._ = fn
end
return i18n