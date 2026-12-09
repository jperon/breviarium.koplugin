-- Partial port of setupstring_parse_file (DivinumOfficium/SetupString.pl):
-- splits an office text file into named [Section] blocks, picking among
-- several same-named blocks via their optional "(condition)" through
-- condition.vero(), then resolves the in-text "(...)" directives of each
-- section via processconditional.processConditionalLines().
--
-- setupstring.setupstring() also ports the part of setupstring() (not just
-- setupstring_parse_file) that matters for a Latin-only setup: filling
-- Rank's first (name) field in from the [Officium] section, when present —
-- setupstring() does this unconditionally for every file when there is no
-- base/translation language layer underneath, which is always true here
-- since this plugin only ever reads Latin. NOT ported: the "@file:section"
-- cross-file inclusion mechanism, the base-language layering itself (both
-- irrelevant Latin-only), and the "Hymnus" pre-Urban-translation fill-in
-- (only matters for non-Latin languages too) — belongs to the text-assembly
-- sub-project since it requires reading and recursively parsing other
-- office files.

import doRead, splitAll, rtrim from require "breviarium.fileutil"
condition = require "breviarium.condition"
processconditional = require "breviarium.processconditional"

setupstring = {}

-- "[Section Name]" optionally followed by "(condition)". Perl restricts
-- section names to [\pL\pN_ #,:-]; approximated here as "anything but ']'",
-- which matches every name actually used in the corpus.
matchSectionHeader = (line) ->
    name, rest = line\match "^%s*%[([^%]]+)%]%s*(.-)%s*$"
    return nil, nil unless name
    return name, nil if rest == ""
    paren_content = rest\match "^%((.*)%)$"
    return name, nil unless paren_content
    -- Header conditions may carry the same optional stopword prefix / scope
    -- suffix as in-text directives (e.g. "(sed rubrica tridentina)"); only
    -- the bare condition in between is what vero() takes.
    name, processconditional.extractCondition paren_content

-- parseFile(lines, ctx) -> { section_name = "line1\nline2\n...\n", ... }
setupstring.parseFile = (lines, ctx) ->
    sections = { __preamble: {} }
    key = "__preamble"
    use_this_section = true

    for line in *lines
        name, cond = matchSectionHeader line
        if name
            use_this_section = (not cond) or condition.vero(cond, ctx)
            if use_this_section
                key = name
                sections[key] = {}
        elseif use_this_section
            table.insert sections[key], line

    result = {}
    for name, raw_lines in pairs sections
        resolved = processconditional.processConditionalLines raw_lines, ctx
        result[name] = #resolved == 0 and "" or (table.concat(resolved, "\n") .. "\n")
    result

-- Convenience: read and parse a file in one call.
setupstring.parseFilePath = (path, ctx) ->
    setupstring.parseFile doRead(path), ctx

-- setupstring($lang, $fname) for lang = "Latin": parseFile() plus the
-- Officium -> Rank[0] fill-in.
setupstring.setupstring = (lines, ctx) ->
    sections = setupstring.parseFile lines, ctx
    if sections.Officium
        rank_fields = splitAll sections.Rank or "", ";;"
        rank_fields[1] = rtrim sections.Officium
        sections.Rank = table.concat rank_fields, ";;"
    sections

setupstring.setupstringPath = (path, ctx) ->
    setupstring.setupstring (doRead path), ctx

setupstring
