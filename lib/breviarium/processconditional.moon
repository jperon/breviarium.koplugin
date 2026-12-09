-- Port of process_conditional_lines / parse_conditional / conditional_regex
-- (DivinumOfficium/SetupString.pl): resolves the "@{...}"-style conditional
-- directives embedded *inside* an office-file section's running text — bare
-- "(stopword? condition scope?)" lines that switch subsequent lines in or
-- out depending on vero(condition), with a Latin vocabulary of scope words
-- controlling how far backwards/forwards the switch reaches:
--   sed/vero/atque/attamen  - stopwords with implicit "this line only" backscope
--   si/deinde               - stopwords without implicit backscope
--   dicitur/dicuntur        - "is/are said" (no backward removal)
--   omittitur/omittuntur    - "is/are omitted" (removes the preceding
--                              line/chunk when the condition holds)
--   loco huius versus / loco horum versuum - "instead of this line/these
--                              lines" (widens the backward removal to the
--                              whole preceding conditional block)
--
-- ctx is the same liturgical context table condition.vero() takes.

condition = require "breviarium.condition"
import trim, collapseSpaces from require "breviarium.fileutil"

processconditional = {}

SCOPE_NULL = 0
SCOPE_LINE = 1
SCOPE_CHUNK = 2
SCOPE_NEST = 3

COND_NOT_YET_AFFIRMATIVE = 0
COND_AFFIRMATIVE = 1
COND_DUMMY_FRAME = 2


STOPWORDS = { "attamen", "atque", "vero", "sed", "deinde", "si" }
STOPWORD_WEIGHT = { attamen: 3, atque: 2, vero: 1, sed: 1, deinde: 1, si: 0 }
BACKSCOPED_STOPWORD = { sed: true, vero: true, atque: true, attamen: true }

extractStopword = (s) ->
    word, rest = s\match "^(%a+)%s+(.*)$"
    if word
        lw = word\lower!
        for sw in *STOPWORDS
            return sw, rest if lw == sw
    "", s

LOCO_PREFIXES = { "loco huius versus ", "loco hujus versus ", "loco horum versuum " }
DICITUR_CORES = { "dicitur semper", "dicitur", "dicuntur semper", "dicuntur" }
OMITTITUR_CORES = { "hic versus omittitur", "hoc versus omittitur", "omittitur" }
OMITTUNTUR_CORES = { "hæc versus omittuntur", "hi versus omittuntur", "haec versus omittuntur", "omittuntur" }

SCOPE_CANDIDATES = do
    cores = {}
    for list in *{ DICITUR_CORES, OMITTITUR_CORES, OMITTUNTUR_CORES }
        for core in *list
            table.insert cores, core
    all = {}
    for core in *cores
        table.insert all, core
        for loco in *LOCO_PREFIXES
            table.insert all, loco .. core
    table.sort all, (a, b) -> #a > #b -- longest (most specific) first
    all

-- Splits "condition [scope-keyword]" (already stopword-stripped) into
-- (condition, scope-keyword-or-"").
extractScope = (s) ->
    s = collapseSpaces trim s
    lower = s\lower!
    for cand in *SCOPE_CANDIDATES
        clen = #cand
        continue if #lower < clen
        continue unless lower\sub(-clen) == cand
        continue unless #lower == clen or lower\sub(-clen - 1, -clen - 1) == " "
        return trim(s\sub(1, #s - clen)), s\sub(#s - clen + 1)
    s, ""

-- parse_conditional(): returns strength, result, backscope, forwardscope,
-- condition_text.
-- Strips a leading stopword (sed/vero/atque/attamen/si/deinde) and a
-- trailing scope keyword from a header's or directive's raw "(...)" text,
-- leaving the bare condition vero() understands. Exposed for
-- setupstring.moon's "[Section] (condition)" header matching, which needs
-- the same stripping but not the stopword/scope *semantics*.
processconditional.extractCondition = (paren_content) ->
    trimmed = collapseSpaces trim paren_content
    _, after_stopword = extractStopword trimmed
    cond_text, _ = extractScope after_stopword
    cond_text

parseConditionalDirective = (paren_content, ctx) ->
    trimmed = collapseSpaces trim paren_content
    stopword, after_stopword = extractStopword trimmed
    cond_text, scope_text = extractScope after_stopword

    strength = STOPWORD_WEIGHT[stopword] or 0
    result = condition.vero cond_text, ctx
    implicit_backscope = BACKSCOPED_STOPWORD[stopword] or false
    scope_lower = scope_text\lower!

    backscope = if scope_lower\find("versuum", 1, true) or scope_lower\find("omittuntur", 1, true)
        SCOPE_NEST
    elseif scope_lower\find("versus", 1, true) or scope_lower\find("omittitur", 1, true)
        SCOPE_CHUNK
    elseif (not scope_lower\find("semper", 1, true)) and implicit_backscope
        SCOPE_LINE
    else
        SCOPE_NULL

    forwardscope = if scope_lower\find("omittitur", 1, true) or scope_lower\find("omittuntur", 1, true)
        SCOPE_NULL
    elseif scope_lower\find("dicuntur", 1, true)
        (backscope == SCOPE_CHUNK) and SCOPE_CHUNK or SCOPE_NEST
    else
        (backscope == SCOPE_CHUNK or backscope == SCOPE_NEST) and SCOPE_CHUNK or SCOPE_LINE

    strength, result, backscope, forwardscope

isBlank = (line) -> line\match("^%s*_?%s*$") != nil

-- processConditionalLines(lines, ctx) -> resolved lines, directives removed
-- and switched-out text dropped.
processconditional.processConditionalLines = (lines, ctx) ->
    output = {}
    stack = { { COND_AFFIRMATIVE, SCOPE_NEST } }
    offsets = { -1 } -- offsets[i + 1] == Perl's conditional_offsets[i]

    for raw_line in *lines
        line = raw_line
        paren_content, sequel = line\match "^%s*%((.-)%)%s*(.*)$"

        if paren_content
            strength, result, backscope, forwardscope = parseConditionalDirective paren_content, ctx
            line = sequel

            top = stack[#stack]
            offsets_last = #offsets - 1 -- Perl's $#conditional_offsets
            if top[1] == COND_AFFIRMATIVE or strength >= offsets_last
                if strength >= offsets_last
                    stack = {}
                elseif strength >= offsets_last - (#stack - 1)
                    newlen = offsets_last - strength
                    for i = #stack, newlen + 1, -1
                        stack[i] = nil

                if result
                    fence = (offsets_last >= strength) and offsets[strength + 1] or -1
                    if backscope == SCOPE_LINE
                        table.remove output if (#output - 1) > fence
                    elseif backscope == SCOPE_CHUNK
                        while (#output - 1) > fence and not isBlank(output[#output])
                            table.remove output
                        while (#output - 1) > fence and isBlank(output[#output])
                            table.remove output
                    elseif backscope == SCOPE_NEST
                        for i = #output, fence + 2, -1
                            output[i] = nil

                if forwardscope == SCOPE_NULL
                    forwardscope = SCOPE_NEST
                    result = true

                if result
                    for i = 0, strength
                        offsets[i + 1] = #output - 1

                while strength < (#offsets - 1) - #stack - 1
                    table.insert stack, { COND_DUMMY_FRAME, forwardscope }

                table.insert stack, { (result and COND_AFFIRMATIVE or COND_NOT_YET_AFFIRMATIVE), forwardscope }

            continue if not line or line == ""

        line = line\gsub "^~", ""
        top = stack[#stack]
        table.insert output, line if top[1] == COND_AFFIRMATIVE

        while true
            top = stack[#stack]
            break unless top
            should_pop = top[2] == SCOPE_LINE or (top[2] == SCOPE_CHUNK and isBlank line)
            break unless should_pop
            repeat_pop = true
            while repeat_pop
                table.remove stack
                repeat_pop = (#stack > 0) and stack[#stack][1] == COND_DUMMY_FRAME
            if #stack == 0
                table.insert stack, { COND_AFFIRMATIVE, SCOPE_NEST }

    output

processconditional
