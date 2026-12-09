local splitContent
splitContent = require("breviarium.fileutil").splitContent
local store_sqlite = { }
store_sqlite.sqlite = function(db_path)
  local SQ3 = require("lua-ljsqlite3/init")
  local db = SQ3.open(db_path)
  local read_stmt = db:prepare("SELECT content FROM files WHERE path = ?")
  local exists_stmt = db:prepare("SELECT 1 FROM files WHERE path = ? LIMIT 1")
  return {
    read = function(self, path)
      local row = read_stmt:reset():bind(path):step()
      return row and splitContent(row[1]) or { }
    end,
    exists = function(self, path)
      return exists_stmt:reset():bind(path):step() ~= nil
    end,
    close = function(self)
      return db:close()
    end
  }
end
store_sqlite.openBuilder = function(db_path)
  local SQ3 = require("lua-ljsqlite3/init")
  os.remove(db_path)
  local db = SQ3.open(db_path)
  db:exec([[        CREATE TABLE files (path TEXT PRIMARY KEY, content TEXT);
    ]])
  local insert_stmt = db:prepare("INSERT INTO files (path, content) VALUES (?, ?)")
  db:exec("BEGIN")
  return {
    add = function(self, path, content)
      return insert_stmt:reset():bind(path, content):step()
    end,
    finish = function(self)
      db:exec("COMMIT")
      insert_stmt:close()
      return db:close()
    end,
    abort = function(self)
      insert_stmt:close()
      return db:close()
    end
  }
end
store_sqlite.buildSqlite = function(db_path, entries)
  local builder = store_sqlite.openBuilder(db_path)
  for _index_0 = 1, #entries do
    local entry = entries[_index_0]
    builder:add(entry.path, entry.content)
  end
  return builder:finish()
end
return store_sqlite