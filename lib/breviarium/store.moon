-- Abstracts "read a file from the data tree" behind one small interface, so
-- swapping the storage backend (loose files during tests/dev; a SQLite
-- database in production; LoadAsset from a zip under redbean) never requires
-- touching office.moon/directorium.moon/occurrence.moon — only this module
-- and the caller supplying the reader.
--
-- A store is any table with:
--   :read(path)   -> array of lines (fileutil.splitContent's contract: no
--                     trailing empty lines), or {} if the path is missing.
--   :exists(path) -> true if a *file* (not a directory) exists at path.
--
-- `path` is always relative to the store's root, forward-slash-separated,
-- without a leading slash (e.g. "Sancti/01-01.txt", "data.txt").
--
-- Deliberately free of KOReader modules (lfs, sqlite FFI): this is the seam
-- through which hosts inject their own way of reading a path.

import splitContent from require "breviarium.fileutil"

store = {}

-- Turns any `readfn(path) -> string|nil` into a store; `exists` is derived
-- from the same call (nil means missing). The string is split with the same
-- BOM/CRLF/trailing-blank rules as fileutil.doRead.
store.fromReader = (readfn) ->
    {
        read: (path) =>
            content = readfn path
            return {} unless content
            splitContent content
        exists: (path) => readfn(path) != nil
    }

-- Reads a whole file as a string. On Linux io.open succeeds on a directory
-- but read fails with "Is a directory", which also gives the right answer
-- for the derived `exists`: such a path counts as missing.
readFile = (path) ->
    file = io.open path, "r"
    return nil unless file
    content = file\read "*a"
    file\close!
    content

-- Filesystem-backed store, rooted at base_dir. Used for the local dev
-- Tabulae/Latin checkout and for spec fixtures.
store.fs = (base_dir) ->
    readfn = (path) -> readFile base_dir .. "/" .. path
    store.fromReader readfn

-- A store rooted deeper inside another store — e.g. the divinum-officium
-- archive keeps everything under "web/www/horas/Latin/...", so
-- store.sub(archive_store, "web/www/horas/Latin") gives office.moon/
-- occurrence.moon the plain "Sancti/01-01.txt"-relative view they expect,
-- without those modules ever knowing the real repo layout.
store.sub = (parent, prefix) ->
    {
        read: (path) => parent\read prefix .. "/" .. path
        exists: (path) => parent\exists prefix .. "/" .. path
    }

store
