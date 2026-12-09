local splitContent
splitContent = require("breviarium.fileutil").splitContent
local store = { }
store.fromReader = function(readfn)
  return {
    read = function(self, path)
      local content = readfn(path)
      if not (content) then
        return { }
      end
      return splitContent(content)
    end,
    exists = function(self, path)
      return readfn(path) ~= nil
    end
  }
end
local readFile
readFile = function(path)
  local file = io.open(path, "r")
  if not (file) then
    return nil
  end
  local content = file:read("*a")
  file:close()
  return content
end
store.fs = function(base_dir)
  local readfn
  readfn = function(path)
    return readFile(base_dir .. "/" .. path)
  end
  return store.fromReader(readfn)
end
store.sub = function(parent, prefix)
  return {
    read = function(self, path)
      return parent:read(prefix .. "/" .. path)
    end,
    exists = function(self, path)
      return parent:exists(prefix .. "/" .. path)
    end
  }
end
return store