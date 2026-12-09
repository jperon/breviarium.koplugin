-- KOReader-side SQLite adapter, deliberately kept OUT of lib/: it needs
-- ljsqlite3 (FFI, LuaJIT only) and is not part of the portable library.
-- lib/breviarium/store.moon only knows about readfn(path) -> string|nil.
--
-- SQLite-backed store: a single "files" table (path TEXT PRIMARY KEY,
-- content TEXT), built once at fetch time (see fetch.moon) directly from
-- the downloaded archive, without ever writing the individual files to
-- disk loose.

import splitContent from require "breviarium.fileutil"

store_sqlite = {}

store_sqlite.sqlite = (db_path) ->
    SQ3 = require "lua-ljsqlite3/init"
    db = SQ3.open db_path
    read_stmt = db\prepare "SELECT content FROM files WHERE path = ?"
    exists_stmt = db\prepare "SELECT 1 FROM files WHERE path = ? LIMIT 1"

    {
        read: (path) =>
            row = read_stmt\reset!\bind(path)\step!
            row and splitContent(row[1]) or {}
        exists: (path) =>
            exists_stmt\reset!\bind(path)\step! != nil
        close: => db\close!
    }

-- Opens (or replaces) a store.sqlite() database for incremental filling:
-- returns {add: (path, content) =>, finish: =>, abort: =>}. Feeding it one file at a
-- time keeps peak memory at a single file, which matters on RAM-starved
-- readers (an e-ink Kobo has ~250 MB, the unpacked repository is far more).
store_sqlite.openBuilder = (db_path) ->
    SQ3 = require "lua-ljsqlite3/init"
    os.remove db_path
    db = SQ3.open db_path
    db\exec [[
        CREATE TABLE files (path TEXT PRIMARY KEY, content TEXT);
    ]]
    insert_stmt = db\prepare "INSERT INTO files (path, content) VALUES (?, ?)"
    db\exec "BEGIN"
    {
        add: (path, content) =>
            insert_stmt\reset!\bind(path, content)\step!
        finish: =>
            db\exec "COMMIT"
            insert_stmt\close!
            db\close!
        abort: =>
            insert_stmt\close!
            db\close!
    }

-- Builds (or replaces) a store.sqlite() database from a flat list of
-- {path, content} pairs. Prefer store_sqlite.openBuilder when the pairs
-- come from an archive, to avoid holding every file in memory at once.
store_sqlite.buildSqlite = (db_path, entries) ->
    builder = store_sqlite.openBuilder db_path
    for entry in *entries
        builder\add entry.path, entry.content
    builder\finish!

store_sqlite
