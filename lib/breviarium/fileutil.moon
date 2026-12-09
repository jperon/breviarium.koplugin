-- Shared file-reading and string-splitting helpers used across the port —
-- factored out here rather than duplicated per module (the original Perl
-- doesn't need this since split/do_read are builtins/imports).

fileutil = {}

-- Mirrors Directorium.pm's do_read (DivinumOfficium/FileIO.pm) once the whole
-- file has been obtained by the caller (io.open here, LoadAsset or a SQLite
-- row elsewhere): UTF-8 BOM stripped, CRLF normalised, split into lines.
-- Perl's split(/\r?\n/) drops *all* trailing empty fields (not just one
-- trailing newline), so e.g. "a\n\n" (one content line, one truly blank
-- line, then EOF) reads back as just {"a"} — interior blank lines are
-- unaffected.
fileutil.splitContent = (content) ->
    return {} unless content and content != ""
    content = content\gsub "^\239\187\191", ""
    content = content\gsub "\r\n", "\n"
    return {} if content == ""

    -- content\gmatch("([^\n]*)\n?") looks equivalent but a pattern that can
    -- match the empty string always fires once more at end-of-string,
    -- producing a spurious trailing "" line; appending a guaranteed final
    -- "\n" and matching "(.-)\n" avoids that.
    lines = [line for line in (content .. "\n")\gmatch "(.-)\n"]
    while #lines > 0 and lines[#lines] == ""
        table.remove lines
    lines

-- Filesystem convenience wrapper: read the whole file, then hand its content
-- to the pure splitContent above.
fileutil.doRead = (path) ->
    file = io.open path, "r"
    return {} unless file
    content = file\read "*a"
    file\close!
    fileutil.splitContent content

-- Mirrors Perl's `split(/sep/, str)` with no limit (sep taken literally,
-- not as a pattern): every occurrence, empty fields kept, none dropped
-- except by Perl's own trailing-empty-field rule — callers needing that
-- behaviour (as data.txt/data.txt-style CSV rows do) get it for free since
-- trailing empty splits from a string with no trailing separator simply
-- don't occur.
fileutil.splitAll = (str, sep) ->
    parts = {}
    start = 1
    while true
        pos = str\find sep, start, true
        unless pos
            table.insert parts, str\sub start
            break
        table.insert parts, str\sub start, pos - 1
        start = pos + #sep
    parts

-- Mirrors `my ($a, $b) = split(/sep/)` with NO limit: split on every
-- occurrence, then keep only the first two fields (anything after the
-- second separator is discarded, not merged back into $b).
fileutil.splitTwo = (str, sep) ->
    parts = fileutil.splitAll str, sep
    parts[1], parts[2]

-- Mirrors `split(/sep/, $str, 2)`: split on the FIRST occurrence only,
-- keeping the remainder of the string intact in the second part.
fileutil.splitFirst = (str, sep) ->
    pos = str\find sep, 1, true
    return str, nil unless pos
    str\sub(1, pos - 1), str\sub(pos + #sep)

fileutil.trim = (s) -> (s\gsub("^%s+", "")\gsub("%s+$", ""))
fileutil.rtrim = (s) -> (s\gsub "%s+$", "")
fileutil.collapseSpaces = (s) -> (s\gsub "%s+", " ")

fileutil
