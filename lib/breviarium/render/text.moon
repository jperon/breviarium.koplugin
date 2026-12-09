-- Pure rendering helpers and hour previews, extracted verbatim from
-- plugin.moon. T and _ now come from breviarium.i18n; no KOReader module,
-- no gettext and no FFI here.
import splitAll, rtrim from require "breviarium.fileutil"

i18n = require "breviarium.i18n"
_ = i18n._
T = i18n.template

date = require "breviarium.date"
occurrence = require "breviarium.occurrence"

text = {}

-- Constante rubricale que plugin.moon définissait pour tout le module ;
-- les previews déplacées s'en servent toujours pour leurs ctx.
VERSION = "Rubrics 1960 - 1960"

-- setcomment()'s commonest source index: "which proper did this block
-- come from?" -- `$winner =~ /Sancti/ ? 3 : 2` in real Perl (canticum(),
-- oratio(), horas.pl ~544 / orationes.pl ~38).
winnerSourceIndex = (winnerPath) -> (winnerPath or "")\find("Sancti", 1, true) and 3 or 2

htmlEscape = (s) ->
    ((s\gsub "&", "&amp;")\gsub "<", "&lt;")\gsub ">", "&gt;"

-- Strips the Perl scripting engine's own markers (never legitimate
-- Latin prose) from the start of any line: "!" (scripture-citation /
-- generated-title marker, e.g. previewPsalm's own "!Psalmus N" —
-- verified faithful to the real psalm() fixture, see occurrence.moon),
-- "$"/"&" (conclusio/inclusion macros, e.g. Oratio's trailing "$Per
-- Dominum."/"$Qui tecum..." — specials/orationes.pl's delconclusio(),
-- not ported: this port shows every Oratio's own raw conclusion
-- literally rather than deduplicating consecutive ones the way a fully
-- assembled hour would); and "{:some-id:}", an internal hyperlink-anchor
-- tag real corpus hymns carry immediately before their own first verse
-- (e.g. Commune/C1.txt: "{:H-AeternaChristi:}v. Ætérna Christi
-- múnera,..." — 24 real files across the corpus), stripped wherever it
-- appears rather than only at line-start since it's glued directly onto
-- the verse text, not its own line. Real production strips or colorizes
-- all of these in a later rendering stage this port doesn't implement
-- as a script engine; instead, htmlizeLine (below) converts each marker
-- straight to the same HTML/CSS the real EofficiumXhtml.pl rendering
-- produces (verified against real `s.css`-styled output — see
-- htmlizeOffice's own doc comment), done here, once, at the very end of
-- assembly, rather than scattered per field, so it covers Ant/
-- Capitulum/Oratio/Hymnus/Psalm/commemoration text uniformly without
-- touching any of the already-verified occurrence.moon functions that
-- produce this raw (faithful) intermediate text.
--
-- Real hymns use a line containing only "_" as their own stanza
-- separator (e.g. Commune/C1.txt's "Hymnus Vespera": four verse lines,
-- "_" alone, four more verse lines, "_", ... — 25 real files in
-- Commune/ alone) — turned into a blank paragraph break here, which is
-- what it structurally means; must run on the whole text (not per
-- line) since it turns one line into a block boundary.
normalizeStanzaBreaks = (text) -> text\gsub "\n_\n", "\n\n"

-- Converts one already-htmlEscape'd line's remaining script-engine
-- markers into the same HTML/CSS classes real `s.css`-styled Perl
-- output (standalone/tools/epubgen2/EofficiumXhtml.pl) uses for the
-- same content — verified by generating real Vespers/Laudes/Matins
-- HTML (`nix-shell -p perl perlPackages.CGI --run 'perl
-- EofficiumXhtml.pl command=prayVespera date1=3-4-1960 ...'`) and
-- comparing markup, not guessed:
--   - "!..." (scripture-citation/generated-title marker, e.g.
--     previewPsalm's own "!Psalmus N") -> the whole line as
--     `<span class="ri">` (red italic), matching the real
--     `<span class="ri">Psalmus 138(1-13)</span>` psalm-title markup
--     (the real `<em> [N]</em>` running-instance counter has no
--     equivalent here — meaningless outside a whole assembled hour,
--     see occurrence.previewPsalm's own doc comment — so it's omitted,
--     not guessed).
--   - "V."/"R."/"Ant." line-leading labels -> just the label wrapped in
--     `<span class="ri">`, matching the real
--     `<span class="ri">℣.</span> Deus...`/`<span class="ri">Ant.</span>
--     ...` markup (this port always spells these out in Latin-alphabet
--     "V."/"R." rather than the real "℣"/"℟" glyphs — see occurrence.moon
--     — so those are what get matched and styled here).
--   - "/:...:/" (handleverses()'s verse-number/subverse/parenthetical-
--     rubric wrapper) -> `<span class="w">` (small, 82%), matching the
--     real `<span class="w">138:1</span>` verse-number markup. Two
--     passes for the same reason stripScriptMarkers's old two-pass gsub
--     existed: handleverses() deliberately double-wraps "(N)" subverse
--     markers, so one pass alone would leave a literal "/:...:/" behind
--     on those (the resulting nested `<span class="w"><span
--     class="w">...` is harmless — MuPDF's HTML/CSS renderer handles
--     nested spans of the same class fine).
--   - "$"/"&" (conclusio/inclusion macros, e.g. Oratio's trailing "$Per
--     Dominum."/"&Gloria") -> stripped, no styling: the real rendered
--     output shows their expansion as plain unstyled text, confirmed by
--     the real Vespers render above ("Glória Patri..." after "&Gloria"
--     appears with no special class).
--   - "{:some-id:}" hyperlink-anchor tags -> stripped: no visual
--     equivalent (an internal link target only) in either rendering.
--   - trailing ";;N" psalm-number marker -> stripped: not part of the
--     antiphon's own text (see occurrence.pairAntiphonsWithPsalmNumbers).
-- Ports spell_var()'s 196x branch (horascommon.pl ~2174-2205): under the
-- 1960 rubrics, every "J"/"j" in the rendered text is spelled "I"/"i"
-- instead (`tr/Jj/Ii/`, case-preserving) -- e.g. "Iube" not "Jube",
-- "allelúia" not "allelúja". Real Perl explicitly skips inside HTML tags
-- when doing this (it runs on already-tagged output); this port instead
-- runs it here, as htmlizeLine's very first step, on the still-raw plain
-- line -- before any span/tag markup this function itself goes on to
-- insert -- which is exactly equivalent and simpler, since no HTML tags
-- exist yet at this point. The "H-Iesu"/"eúmdem" exceptions real Perl
-- restores afterward are not needed here: "H-Iesu" is a hyperlink-anchor
-- id (`{:H-Iesu:}`) already stripped by the very next line below, before
-- it could ever be affected; "er eúmdem" -> "er eúndem" is a separate,
-- unrelated word-form fix bundled into the same version-gated branch,
-- ported alongside it for the same fidelity reason.
spell1960 = (text) -> (text\gsub "J", "I")\gsub("j", "i")\gsub "er eúmdem", "er eúndem"

-- Uppercases the first character of a string, UTF-8 aware where Lua's
-- string.upper cannot be: string.upper is byte-wise, so it silently
-- leaves every multi-byte UTF-8 sequence untouched. The initial letters
-- this corpus needs raised are the five accented acute vowels and the
-- two ligatures, all two-byte UTF-8 sequences (á C3 A1, é C3 A9, í C3
-- AD, ó C3 B3, ú C3 BA, æ C3 A6, œ C5 93) -- handled here by sub-string
-- comparison of the two leading bytes, never by Lua character classes
-- (which are ASCII-only). Ports the `\u` of specmatins.pl:1349
-- ($rest =~ s/^./\u$&/). For any other leading character (ASCII letters,
-- digits, punctuation) fall back to string.upper, which is correct on
-- the ASCII range.
utf8UpperFirst = (s) ->
    b1, b2 = s\byte(1, 2)
    if b1 == 0xC3
        return "Á" .. s\sub(3) if b2 == 0xA1
        return "É" .. s\sub(3) if b2 == 0xA9
        return "Í" .. s\sub(3) if b2 == 0xAD
        return "Ó" .. s\sub(3) if b2 == 0xB3
        return "Ú" .. s\sub(3) if b2 == 0xBA
        return "Æ" .. s\sub(3) if b2 == 0xA6
    if b1 == 0xC5 and b2 == 0x93
        return "Œ" .. s\sub(3)
    (s\sub(1, 1))\upper! .. s\sub(2)

htmlizeLine = (line) ->
    line = spell1960 line
    -- Strip a WHOLE leading "&"/"$" macro marker (e.g. the stray
    -- "&teDeum" specmatins.pl leaves at the end of some winner files'
    -- own [Lectio94]/[Lectio9] text -- this port's real Te Deum
    -- decision is made independently elsewhere, via occurrence.
    -- tedeumRequired/previewTeDeum, so this marker is always inert
    -- here, never resolved) BEFORE htmlEscape: htmlEscape turns a
    -- literal leading "&" into "&amp;", which no longer matches
    -- "^[$&]" afterward, letting the whole marker leak through as
    -- visible "&amp;teDeum" text instead of vanishing silently.
    -- Consuming the WHOLE bare-identifier line (not just its leading
    -- sigil) matters: an earlier version of this fix stripped only the
    -- "&"/"$" character, leaving the macro's own name ("teDeum")
    -- behind as bare visible text -- confirmed live (2026-05-02
    -- Matutinum, S. Athanasii AND 2026-09-30 Matutinum, S. Hieronymi,
    -- both Lectio9's own trailing "&teDeum": real epubgen2 shows
    -- nothing at all there, the whole line vanishes).
    line = line\gsub "^[$&]%a+$", ""
    line = htmlEscape line
    line = line\gsub "{:[^}]*:}", ""
    -- Strips a trailing raw ";;N(a-b)" psalm-marker. The parenthesized
    -- half-verse range can itself carry a quoted subverse letter (e.g.
    -- Psalm 144's own split at v.13: "144(8-'13a')", "144('13b'-21)")
    -- — a digit/paren/hyphen-only charset here leaves that whole raw
    -- marker as visible leaked text (confirmed live, 2026-03-21 Vespera).
    -- A prior attempt (commit abc0238, reverted in 01488dd) widened the
    -- charset to `[%w%(%)%-']*` instead — broad enough to also eat into
    -- ordinary text before it once matched, which broke Psalm 144's own
    -- split-antiphon structure on 5 other dates (2026-04-11/04-18/05-02/
    -- 05-09/05-16 Vespera). `%b()` instead matches only a *balanced*
    -- parenthesized group verbatim (any content, letters/apostrophes
    -- included) directly after ";;<digits>", so it can never reach past
    -- the marker's own parens into real prose the way the wildcard
    -- charset could — verified against all 6 of the above dates (see
    -- docs/agents/todo.md's "Marqueur ;;N(a-b)" entry for the full history).
    line = line\gsub ";;%d+%b()$", ""
    line = line\gsub ";;%d+$", ""
    bang_rest = line\match "^!(.*)"
    if bang_rest
        -- psalmHeading/previewCanticleQuicumque emit the running psalm
        -- counter as a trailing "[N]"; real divinumofficium renders it
        -- outside the red title span, inside a small <em> (<em> [1]</em>,
        -- s.css `.em {font-size:63%}`) -- matching that layout here.
        base, counter = bang_rest\match "^(.-) %[(%d+)%]$"
        if counter
            return "<span class=\"ri\">#{base}</span><em> [#{counter}]</em>"
        return "<span class=\"ri\">#{bang_rest}</span>"
    -- A lowercase "v. "/"r. " at line-start is not a real Versicle/Response
    -- (this port's own V./R. dialogue markers are always emitted
    -- capitalized -- see occurrence.moon). It's the raw data's own
    -- "first-letter-of-readable-unit" convention (gethymn()'s `s/^(?:v\.
    -- \s*)?(\p{Lu})/v. $1/`, "add initial" -- e.g. Commune/C1.txt's
    -- "[Hymnus Vespera]"/"[Capitulum Laudes]", both starting "v. ..."),
    -- which real rendering turns into a drop-cap on the first letter
    -- (`<span class="a">`/`<b>`) rather than showing any "v."/"r." text.
    -- This port doesn't do drop-caps -- simplest faithful fix is to just
    -- drop the marker text itself instead of leaking it as literal prose.
    line = line\gsub "^[vr]%. ", ""
    -- Real epubgen2 uses the dedicated Unicode versicle/response marks
    -- (℣ U+2123, ℟ U+211F) rather than the bare letters "V."/"R." --
    -- verified across the reference corpus (e.g. 2026-09-03 Matutinum:
    -- `<span class="ri">℣.</span> Deus...`/`<span class="ri">℟.</span>
    -- Dómine...`). "R.br." (the short responsory's relay marker) takes
    -- the same ℟ glyph: the reference corpus renders it as `<span
    -- class="ri">℟.br.</span>` in every one of its 3542 occurrences
    -- (checked exhaustively; no bare-letter "R.br." anywhere), while this
    -- port used to leave it as a plain "R.br." in 1771 of its own files.
    line = line\gsub "^(V%.) ", "<span class=\"ri\">℣.</span> "
    line = line\gsub "^(R%.) ", "<span class=\"ri\">℟.</span> "
    line = line\gsub "^(Absolutio%.) ", "<span class=\"ri\">%1</span> "
    line = line\gsub "^(Benedictio%.) ", "<span class=\"ri\">%1</span> "
    line = line\gsub "^R%.br%. ", "<span class=\"ri\">℟.br.</span> "
    line = line\gsub "^(Ant%.) ", "<span class=\"ri\">%1</span> "
    -- L'espace réservé « N. » (nom du Pape ou du saint, laissé tel quel
    -- par replaceNdot faute de nom) est rendu en gras par epubgen2 :
    -- 148 occurrences « <b>N.</b> » dans le corpus de référence, aucune
    -- en clair. Le motif de frontière « %f[%a] » ne vise que le N en
    -- début de mot, jamais un « N. » interne à un autre mot.
    line = line\gsub "%f[%a]N%.", "<b>N.</b>"
    -- "+"/"++"/"+++" are three distinct sign-of-the-cross markers, per
    -- epubgen2's own setcross() (standalone/tools/epubgen2/Ewebdia.pl):
    -- a space-bounded single "+" -> Latin cross &#10016; (verified
    -- 2026-09-03 Matutinum: "Deus <span class=\"rd\">&#10016;</span> in
    -- adiutórium..."; 2026-12-25 Vespera: "Magníficat <span
    -- class=\"rd\">&#10016;</span> * ánima mea..."); "++" -> Greek cross
    -- (VS15-wrapped "+", literally "︎+︎") -- verified live via
    -- EofficiumXhtml.pl (Rubrics 1960, 3-9-1960 Matutinum incipit):
    -- real data's every-day "[Domine labia]" line ("Dómine, lábia ++ mea
    -- apéries") renders as `<span class="ri">℣.</span> Dómine, lábia
    -- <span class="rd">︎+︎</span> mea apéries.`; "+++" -> outlined
    -- Greek cross &#x2719;&#xFE0E; (same setcross(), not yet observed in
    -- this port's own corpus but ported for parity -- Psalterium/Common/
    -- Prayers.txt's "Convérte nos +++ Deus" uses it). An earlier version
    -- of this comment claimed "++" was instead a Cistercian-only "ter"
    -- repeat-strip marker (horasscripts.pl's `s/\+\+ //` on the SEPARATE
    -- "[Domine labia iij] (rubrica cisterciensis)" entry) and left it
    -- unhandled -- that strip only applies to that distinct Cistercian
    -- variant, never to the plain "[Domine labia]" entry this port
    -- actually renders every day, so the general "++" -> cross rule
    -- above stands. Order matters: "+++" must be matched before "++"
    -- (its own prefix) and "++" before " %+ " (a bare "+" inside "+++"
    -- would otherwise still be flanked by spaces once "++" is consumed).
    line = line\gsub "%+%+%+", "<span class=\"rd\">&#x2719;&#xFE0E;</span>"
    line = line\gsub "%+%+", "<span class=\"rd\">︎+︎</span>"
    line = line\gsub " %+ ", " <span class=\"rd\">&#10016;</span> "
    -- The Te Deum's own inline rubrics, parenthesized and wrapped in the
    -- same `<span class="w">` as the reference (real corpus 2026-05-09
    -- Matutinum: `<span class="w">(Fit reverentia)</span> Sanctus,
    -- Sanctus, Sanctus * Dóminus Deus Sábaoth.`, `<span
    -- class="w">(Sequens versus dicitur flexis genibus)</span> Te ergo
    -- quǽsumus...`, `<span class="w">(Fit reverentia, secundum
    -- consuetudinem)</span> Et laudámus...`). Longest phrase matched
    -- first so "Fit reverentia, secundum consuetudinem" isn't cut short
    -- by the bare "Fit reverentia" rule. These only ever lead a line in
    -- this port's own hardcoded Te Deum text (occurrence.TE_DEUM_TEXT),
    -- so scoping them to line-start is safe.
    line = line\gsub "^(Fit reverentia, secundum consuetudinem) ", "<span class=\"w\">(%1)</span> "
    line = line\gsub "^(Sequens versus dicitur flexis genibus) ", "<span class=\"w\">(%1)</span> "
    line = line\gsub "^(Fit reverentia) ", "<span class=\"w\">(%1)</span> "
    return "<span class=\"w\">#{line}</span>" if line == "Gloria omittitur"
    -- Real epubgen2 wraps this fixed Pater-noster rubric note in
    -- `<span class="w">` (verified 2026-09-03 Matutinum: `<span
    -- class="w"><span class='nigra'>Pater Noster</span> dicitur secreto
    -- usque ad <span class='nigra'>Et ne nos indúcas in
    -- tentatiónem:</span></span>`) -- the inner `nigra` spans have no
    -- CSS rule in the real stylesheet (s.css defines no `.nigra`), so
    -- only the outer `w` sizing is visually load-bearing here.
    return "<span class=\"w\">#{line}</span>" if line == "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:"
    -- Same "w" wrapper for the Holy-Saturday-style "totum secreto"
    -- variant (lectiones()'s "Limit...Benedictio" Rule guard, see
    -- buildMatutinumPreview) -- verified 2026-04-04 Matutinum: `<span
    -- class="w"><span class='nigra'>Pater Noster</span> dicitur totum
    -- secreto.</span>`.
    return "<span class=\"w\">#{line}</span>" if line == "Pater Noster dicitur totum secreto."
    -- A caesura-split half-verse's trailing subverse letter ("a"/"b"/...)
    -- is kept in occurrence.previewPsalm's own raw output (matching real
    -- psalm()'s script-function-level output, verified byte-for-byte
    -- against psalm_reference.txt's real dump -- "109:1a"/"109:1b" both
    -- present there) but does NOT survive into the real fully-rendered
    -- HTML page: confirmed against real epubgen2 output (standalone/
    -- tools/epubgen2, 2026-01-19 Vespera, Psalm 109) -- both half-verses
    -- display as plain "109:1" (letter dropped, base number repeated).
    -- The real display-formatting stage that does this (downstream of
    -- handleverses(), in whatever converts its "/:...:/ " markers to
    -- final HTML) isn't itself ported here, but its net effect is simple
    -- enough to apply at the same span-wrapping step below, without
    -- touching occurrence.previewPsalm's own validated raw output.
    -- A Scripture lesson's raw text (e.g. Commune/C4.txt's "[Lectio1]")
    -- prefixes each verse with a bare "N " at line-start -- no "/:N:/ "
    -- wrapper (that convention is psalms-only, already handled below).
    -- Real epubgen2 wraps this verse number in the same small `<span
    -- class="w">` sizing as psalm verse numbers (verified 2026-09-03
    -- Matutinum, Lectio 1: `<span class="w">1</span> Fidélis sermo...`,
    -- `<span class="w">2</span> Opórtet ergo...`) -- this port previously
    -- left it as plain leading digits with no styling at all.
    -- lectio()'s own per-verse loop (specmatins.pl:1346-1358) also
    -- uppercases the first letter of the verse text itself (`$rest =~
    -- s/^./\u$&/`, specmatins.pl:1349), whatever the source file's own
    -- case -- verified against fresh epubgen2 2026-07-10 Matutinum
    -- ("Mittebátque", "Réddidit" where the data has "mittebátque",
    -- "réddidit"). Applied here, at the same span-wrapping step, since
    -- this is the display stage the Perl rule belongs to. utf8UpperFirst
    -- raises a multi-byte accented initial too (e.g. Jude 1:6's
    -- "ángelos" -> "Ángelos", confirmed against fresh epubgen2
    -- 2026-05-22 Matutinum Lectio 2) where an ASCII-only string.upper
    -- silently leaves it lowercase; the wider "(.+)" capture is required
    -- because Lua's `%a` class matches ASCII letters only and would not
    -- match the two-byte accented initial at all.
    line = line\gsub "^(%d+) (.+)", (num, rest) ->
        "<span class=\"w\">#{num}</span> #{utf8UpperFirst rest}"
    line = line\gsub "^(%d+) ", "<span class=\"w\">%1</span> "
    -- The reference's `$noinnumbers` display option (active in the
    -- epubgen2 reference run) DROPS inline numeric subverse markers like
    -- "(2)" entirely at the final display stage — they never survive to
    -- HTML. occurrence.formatVerseLine faithfully keeps the raw
    -- `/:/:(N):/:/` double-wrapped marker in previewPsalm's validated
    -- script-level output (matching psalm_reference.txt), so the removal
    -- belongs here, at the marker->HTML conversion, not there. Non-numeric
    -- parenthetical rubrics like "(genuflectitur)" have no digits and are
    -- deliberately left alone (the reference keeps them, as `<span
    -- class="w">`). Matches the "/:/:<digits><letter?>/:/" double-wrap
    -- which is exactly what a numeric "(N:a)" becomes after formatVerseLine
    -- first wraps "(N:a)" then re-wraps it in the "any parenthetical" pass.
    line = line\gsub "/:/%:?(%(%d+[a-z]?%)):?:?/:/", ""
    -- Ports horas.pl:189 (`$line =~ s{«\s?(.*?)\s?»}{<span
    -- class='nigra'>$1</span>}eg if $line =~ m{/:.*«.*».*:/}`): inside a
    -- rubric, a guillemet-quoted phrase loses its guillemets and becomes
    -- a `nigra` span instead. Confirmed against the reference corpus
    -- (2026-03-04 Vespera, Oratio: Prayers.txt's raw
    -- `/:secunda «Domine, exaudi» omittitur:/` renders as
    -- `secunda <span class='nigra'>Domine, exaudi</span> omittitur`) --
    -- the port used to leak the raw guillemets. Runs BEFORE the "/:...:/"
    -- -> `<span class="w">` pass, in the same order as real Perl, and is
    -- gated on the same "rubric containing guillemets" test so ordinary
    -- quoted prose elsewhere is untouched. `.nigra` has no rule in the
    -- real stylesheet, so only the outer `w` sizing is visually
    -- load-bearing -- the span is emitted anyway, for fidelity.
    if line\match "/:.*«.*».*:/"
        line = line\gsub "«%s?(.-)%s?»", "<span class='nigra'>%1</span>"
    stripSubverseLetter = (inner) ->
        (inner\gsub("^(%d+:%d+)[a-z]$", "%1"))\gsub("^%((%d+)[a-z]%)$", "(%1)")
    line = line\gsub "/:(.-):/", (inner) -> "<span class=\"w\">#{stripSubverseLetter inner}</span>"
    line = line\gsub "/:(.-):/", (inner) -> "<span class=\"w\">#{stripSubverseLetter inner}</span>"
    -- Italique pour les voyelles muettes des hymnes (horas.pl:193) :
    --   $line =~ s/\[([æaeiou]m?)\]/setfont('italic', $1)/eg;
    -- « æ » est encodé en UTF-8 sur deux octets : une classe Lua
    -- « [æaeiou] » le découperait, d'où le motif séparé.
    line = line\gsub "%[(æm?)%]", "<em>%1</em>"
    line\gsub "%[([aeiou]m?)%]", "<em>%1</em>"

-- rankText's own field[1] (Name;;Class;;Rank;;Extra — the same
-- convention used throughout occurrence.moon) is the office's real
-- human-readable name (e.g. "Dominica III in Quadragesima"), not the
-- bare file path the header used to show on its own.
officeName = (rankText, fallbackPath) ->
    name = rankText and (splitAll(rtrim(rankText), ";;"))[1]
    (name and name != "" and name) or fallbackPath

-- specials/orationes.pl::oratio() ~155: the whole "&Dominus_vobiscum"
-- (rendered "℣. Dómine, exáudi oratiónem meam. ℟. Et clamor meus ad te
-- véniat." for non-priests) + "v. Orémus." preamble that normally
-- precedes the collect is emitted only `if ($rule !~ /Limit.*?Oratio/i)`
-- -- i.e. it is suppressed outright whenever the winner's Rule carries a
-- "Limit ... Oratio" clause: the Sacred Triduum (Tempora/Quad6-4/5/6:
-- "Limit Benedictiones Oratio") and the Officium Defunctorum
-- (Commune/C9.txt, Sancti/11-02.txt). Verified against the real
-- epubgen2 corpus: 2026-04-02/03/04 open the Oratio box straight on the
-- collect at EVERY hour, and 2026-11-02's Laudes/Vespera likewise (its
-- Matutinum's own leading "Dómine, exáudi" comes from inside the
-- collect text itself -- Prayers.txt "[A porta inferi]"'s
-- "&Dominus_vobiscum2" -- not from this preamble). Every builder here
-- used to prepend it unconditionally.
ruleLimitsOratio = (rule) ->
    for line in (rule or "")\gmatch "[^\n]+"
        l = line\lower!
        idx = l\find "limit", 1, true
        continue unless idx
        return true if l\find "oratio", idx, true
    false

-- $officename's informational "Tempora: <name>" line (occurrence.moon's
-- own doc comments: "NOT ported: $officename"), shown right under the
-- header title whenever a Sanctoral office wins outright with no formal
-- Commemoratio -- naming which Temporal office it outranked. Gated on
-- result.trank0 being non-empty: real Perl's own $trank[0] gate
-- (horascommon.pl ~622) is read AFTER occurrence()'s temporal-clearing
-- rule (clearTemporalForFestumDomini, ported in occurrence.moon) may have
-- wiped @trank -- when a I./II. classis Sanctoral (srank[2]>=6) outranks
-- a plain feria (trank[2]<6), @trank is genuinely empty there and NO
-- "Tempora:" line appears. Confirmed via a live `warn()` trace (temporary,
-- in a working copy of horascommon.pl, through standalone/tools/
-- epubgen2) on 2026-09-03 (S. Pius X, I. classis, over the plain feria
-- Tempora/Pent14-4.txt): trank0="" there, and real epubgen2's header
-- carries no "Tempora:" line for that date -- a prior version of this
-- comment wrongly claimed the opposite (that every hour's header shows
-- "Tempora: Feria Quinta infra Hebdomadam XIV post Octavam Pentecostes
-- V. Augusti" there); that claim was false, corrected here. Mutually
-- exclusive with an actual "Commemoratio: ..." line (callers only call
-- this when there isn't one) -- real $officename[1] is a single slot,
-- never both.
-- Also covers the Sanctæ Mariæ Sabbato "Scriptura:" line (precedence()'s
-- `$dayname[2] = "Scriptura: $scriptura{Rank}..."`, horascommon.pl
-- ~1598-1604), fed by occurrence.applySanctaeMariaeSabbato's own
-- `$scriptura = $tname` port (see its doc comment) -- mutually exclusive
-- with the "Tempora:" case since `sanctoraloffice` is always false when
-- result.scripturaPath comes from that block.
temporaLine = (latin, ctx, result) ->
    if result.sanctoraloffice and result.trank0 and result.trank0 != ""
        return T _("Tempora: %1"), result.trank0
    if result.scripturaPath and result.scripturaPath != ""
        rankText = occurrence.readResolvedSection latin, result.scripturaPath, "Rank", ctx
        name = officeName rankText, result.scripturaPath
        return T _("Scriptura: %1"), name
    nil

-- setheadline() (horascommon.pl ~1750-1754): "<winner's own name> ~
-- <rankname()>" -- replaces the old internal "(N, Duplex label)" suffix
-- format (never matched real epubgen2 output) with the real one, e.g.
-- "Die VI infra octavam Paschæ ~ Dies Octavæ I. classis"/"Dominica III
-- Post Pentecosten ~ II. classis". winner_name: officeName's own result
-- (doubles as $latname/wrank0 -- see occurrence.decideRankName's doc
-- comment). ctx needs day/month/year/dayofweek/version already set.
hourTitle = (latin, ctx, result, winner_name) ->
    ok, rankname = pcall occurrence.decideRankName, latin, ctx, result.winner, result.rank, ctx.dayofweek, ctx.hora
    rankname = (ok and rankname and rankname != "" and rankname) or tostring result.rank
    "#{winner_name} ~ #{rankname}"

-- Matins responsory_gloria() leaves a "&Gloria1" script marker on the
-- responsory text (occurrence.responsoryGloria — see its doc comment);
-- the real render stage expands it to the responsory's own Gloria
-- versicle, which the data holds as the distinct "[Gloria1]" section of
-- Psalterium/Common/Prayers (the plain "[Gloria]" psalm doxology has an
-- extra "R. Sicut erat..." line this responsory form does not). Expansion
-- happens here, at presentation time, mirroring previewPsalm's own
-- readResolvedSection("...", "Gloria", ...) read. Returns the text with
-- every &Gloria1 replaced by that section's content -- or, during the
-- Sacred Triduum (occurrence.triduumGloria1Omitted, mirroring
-- adjust_refs()'s own "&Gloria1/&Gloria2" branch, horas.pl ~269-286), by
-- the literal "Gloria omittitur" rubric note instead, matching the real
-- epubgen2 render for Cena Domini/Parasceve Matutinum.
expandGloria1 = (latin, ctx, text, winnerPath, rule) ->
    if occurrence.triduumGloria1Omitted (ctx and ctx.dayname0), winnerPath, rule
        return text\gsub "&Gloria1", "Gloria omittitur"
    gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
    return text unless gloria and gloria != ""
    text\gsub "&Gloria1", gloria

-- Ports the "&Dominus_vobiscum" / "&Dominus_vobiscum2" script macros
-- (horasscripts.pl ~85-95, resolved by adjust_refs(), horas.pl ~274-296)
-- for the non-priest case this port always is:
--   &Dominus_vobiscum  -> the "[Dominus]" prayer's 3rd/4th lines, i.e.
--                         "[Domine exaudi]" ("℣. Dómine, exáudi
--                         oratiónem meam. ℟. Et clamor meus...");
--   &Dominus_vobiscum2 -> the "[Dominus]" prayer's 5th line, the rubric
--                         "secunda «Domine, exaudi» omittitur" (Officium
--                         defunctorum's own second Domine exaudi).
-- Real data carries these markers inline in Oratio sections (e.g.
-- Sancti/11-02's own [Oratio Matutinum], Commune/C9's [Oratio 2]); this
-- port used to leave them as literal "&Dominus_vobiscum..." text.
expandDominusVobiscum = (latin, ctx, text) ->
    return text unless text and text\find "&Dominus_vobiscum"
    dominus = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Dominus", ctx) or ""
    dlines = [l for l in dominus\gmatch "[^\n]+"]
    secunda = dlines[5] or ""
    de = occurrence.prayer(latin, ctx, "Domine exaudi") or ""
    text = text\gsub "&Dominus_vobiscum2", (secunda != "" and (secunda\gsub("%%", "%%%%")) or "")
    text = text\gsub "&Dominus_vobiscum1", (de != "" and (de\gsub("%%", "%%%%")) or "")
    text\gsub "&Dominus_vobiscum", (de != "" and (de\gsub("%%", "%%%%")) or "")

-- specials/orationes.pl ~156: the whole "Kyrie/Pater/&Dominus_vobiscum +
-- Orémus" preamble that normally opens the Oratio box is pushed only
-- `if ($rule !~ /Limit.*?Oratio/i)`. Offices carrying such a Rule (e.g.
-- Sancti/11-02's "Limit Benedictiones Oratio", the Sacred Triduum's own
-- "Limit Benedictiones Oratio") supply their own opening inside the
-- Oratio section itself, so this port must not prepend its fixed
-- "Domine exaudi + Orémus" there.
ruleLimitsOratio = (rule) ->
    for line in (rule or "")\gmatch "[^\n]+"
        l = line\lower!
        idx = l\find "limit", 1, true
        continue unless idx
        return true if l\find "oratio", idx, true
    false

-- specials.pl ~372-377: `if ($item =~ /Conclusio/ && $rule =~ /Special
-- Conclusio/i)` the winner's OWN [Conclusio] section replaces the whole
-- standard conclusion (Domine exaudi/Benedicamus/Fidelium animae, and
-- Prima's own Pretiosa block) -- $skipflag = 1. Used by All Souls
-- (Sancti/11-02: "!Conclusio specialis / &Gloria / V. Requiéscant in
-- pace. / R. Amen.", the &Gloria itself becoming the Requiem doxology
-- under the same file's "Requiem gloria" Rule).
specialConclusio = (latin, ctx, result) ->
    rule = result.winnerRule or ""
    return nil unless rule\lower!\find "special conclusio", 1, true
    text = occurrence.readResolvedSection latin, result.winner, "Conclusio", ctx
    return nil unless text and text != ""
    requiem = rule\lower!\find("requiem gloria", 1, true) != nil
    key = requiem and "Requiem" or "Gloria"
    gloria = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", key, ctx) or ""
    gloria = (gloria\gsub "%s+$", "")
    text = text\gsub "&Gloria", (gloria != "" and (gloria\gsub("%%", "%%%%")) or "")
    text = occurrence.resolveDollarMarkers latin, ctx, text, 0
    (text\gsub "%s+$", "")

-- Matutinum's own preview: unlike Laudes/Vespera (buildOfficePreview),
-- occurrence.today for hora "Matutinum" never touches concurrence() (the
-- substring check only matches "vespera"/"completorium") -- it's a plain
-- decideDay/finalize, the same winning office Laudes uses. Only wires
-- what has REAL assembled text available: the hymn's primary
-- getProprium("Hymnus Matutinum") path (hymnShift/hymnMerge are always
-- false for this port's fixed version -- verified earlier this session,
-- no real Transfer/*.txt entry is ever tagged for "Rubrics 1960 - 1960"
-- -- so the real hymnusmatutinum()'s shift/merge branches are dead here
-- and skipped rather than wired), the 3 Scripture lessons + responsories
-- for an ordinary ferial (occurrence.previewLectio only covers this
-- "happy path" -- see its doc comment), the Nocturn-3 absolutions/
-- benedictions, the Te Deum (fixed universal text, hardcoded and
-- verified like the Preces feriales), and the invitatory (proper
-- antiphon via getProprium, or the generic seasonal/weekday fallback
-- table, substituted into a hardcoded, verified template -- same
-- pattern as the Te Deum/Preces feriales; see
-- occurrence.previewInvitatorium's doc comment). A 9-lesson day (rule
-- containing "9 lectiones"/"12 lectiones") is entirely out of scope for
-- the wired pieces here -- shown as an honest note too, rather than
-- silently producing wrong output from functions that don't cover it.
-- Real epubgen2 renders a "[Prelude <hora>]" section (when the winner's
-- own file carries one) as a leading rubric note, before the Incipit --
-- horas.pl ~599-600 unshifts a "#Prelude" pseudo-item at the head of
-- EVERY hour's script and specials.pl ~123-125 fills it with
-- `$w{"Prelude $hora"}` when that key exists, dropping the item
-- otherwise. Verified against real epubgen2 2026-04-02/03 Vespera
-- (Tempora/Quad6-4.txt / Quad6-5.txt, the Sacred Triduum's own Maundy
-- Thursday/Good Friday Vespers: "Vesperæ ab iis qui Missæ vespertinæ in
-- Cena Domini intersunt, hodie non dicuntur."), and 2026-04-05
-- Matutinum AND Laudes (Tempora/Pasc0-0.txt carries both a
-- "[Prelude Matutinum]" and a "[Prelude Laudes]": "Cum solemnis vigiliæ
-- paschalis celebratio locum obtineat officii nocturni dominicæ
-- Resurrectionis…"), where a Vespera-only guard here dropped 46 words
-- from the head of both pages. The raw data's own "!"-prefixed lines
-- already match htmlizeLine's "!<rest>" -> <span class="ri"> convention,
-- so they're passed through unchanged.
appendPrelude = (lines, latin, result, hora, ctx) ->
    prelude_ok, prelude_text = pcall occurrence.readResolvedSection, latin, result.winner, "Prelude #{hora}", ctx
    return unless prelude_ok and prelude_text and prelude_text != ""
    prelude_text = (prelude_text\gsub "%s+$", "")
    return if prelude_text == ""
    prelude_text = "!#{prelude_text}" unless prelude_text\sub(1, 1) == "!"
    table.insert lines, prelude_text
    table.insert lines, ""

buildMatutinumPreview = (latin, result, weekname, dayofweek, day, month, year) ->
    -- divinumofficium's psalm "[N]" counter ($psalmnum1/
    -- $psalmnum2, officium.pl:183-184 -- reset once per page = once
    -- per hour here, matching the epubgen2 corpus where Matutinum runs
    -- [1..9], Laudes restarts [1..5], Prima [1..3], etc.).
    occurrence.psalm_counter = 0
    -- Gloria() ScriptFunc's Requiem branch (horasscripts.pl ~45-50), same
    -- as buildOfficePreview's own wiring below: every psalm's (and the
    -- Invitatorium's own, occurrence.previewInvitatorium) closing
    -- doxology must be "V. Réquiem ætérnam...R. Et lux perpétua..."
    -- instead of the ordinary Gloria Patri when the winner's Rule carries
    -- "Requiem gloria" -- verified against 2026-11-02 Matutinum (Officium
    -- Defunctorum): every psalm AND the Invitatorium itself close with
    -- this doxology, not Gloria Patri (previously missed entirely here --
    -- previewPsalm already supports ctx.requiemGloria, just never set by
    -- this builder).
    requiem_gloria = ((result.winnerRule or "")\lower!)\find("requiem gloria", 1, true) != nil
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, dayname0: weekname, hora: "Matutinum", missa: false, requiemGloria: requiem_gloria }
    winner_name = officeName result.winnerRankText, result.winner
    lines = { hourTitle latin, ctx, result, winner_name }
    tempora_line = temporaLine latin, ctx, result
    table.insert lines, tempora_line if tempora_line
    table.insert lines, ""

    appendPrelude lines, latin, result, "Matutinum", ctx

    c = {
        winnerPath: result.winner
        communeType: result.communeType, communeFile: result.communeFile
        version: VERSION, followVide: true
        hora: "Matutinum", :day, :month, :year
        dayname0: weekname, :dayofweek
        rank: result.rank, winnerRule: result.winnerRule, votive: ""
        winnerRankText: result.winnerRankText
        scripturaPath: result.scripturaPath
    }

    pr = (name) -> occurrence.prayer latin, ctx, name

    parts = {}

    -- Incipit: V./R. of Domine labia, then Deus in adjutorium (includes
    -- the Gloria doxology), then Alleluia (seasonally substituted, same
    -- fixed data/condition resolution as the other hours). Omitted
    -- outright when the winner's own Rule says so -- e.g. Holy
    -- Saturday's "Omit Incipit Invitatorium Hymnus Capitulum Lectio
    -- Commemoratio Antiphona finalis Preces Suffragium Conclusion
    -- Martyrologium De Officium Capituli" (Tempora/Quad6-6.txt) --
    -- verified against real epubgen2 2026-04-04: "Incipit{omittitur}
    -- Invitatorium{omittitur}", neither block rendered at all.
    table.insert parts, "[#{_("Incipit")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "incipit", "Matutinum"
    unless occurrence.ruleOmits result.winnerRule, "incipit", "Matutinum"
        labia = pr "Domine labia"
        deus = pr "Deus in adjutorium"
        alle = occurrence.previewAlleluiaVersicle latin, ctx, weekname
        incip = {}
        table.insert incip, labia if labia and labia != ""
        table.insert incip, deus if deus and deus != ""
        table.insert incip, alle if alle and alle != ""
        table.insert parts, "[#{_("Incipit")}]\n#{table.concat incip, "\n"}" if #incip > 0

    -- hourscommon.pl ~1805 passe `(($version =~ /196/) + 0)` comme
    -- `$modernstyle` à `monthday()`. Le `false` historique d'ici calculait
    -- le mois liturgique d'octobre dès le samedi précédent (2008-09-28
    -- donnait "101-0" au lieu de "094-0"), ce qui avançait d'une semaine
    -- le passage de l'invitatoire/hymne d'été ("Nocte surgentes" /
    -- "Dóminum, qui fecit nos") à l'hiver ("Primo die" / "Adorémus
    -- Dóminum") : rubrique du Psalterium, cf. Codex n. 19 (premier
    -- dimanche du mois = celui qui tombe du 1er au 7) et n. 166 c.
    modernstyle = VERSION\find("196", 1, true) != nil
    monthday_ok, monthday_key = pcall date.monthday, day, month, year, modernstyle, false
    monthday_key = nil unless monthday_ok

    table.insert parts, "[#{_("Invitatorium")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "invitatorium", "Matutinum"
    unless occurrence.ruleOmits result.winnerRule, "invitatorium", "Matutinum"
        inv_tname = occurrence.gettemporaInvitatorium weekname, dayofweek, day
        inv_index = occurrence.decideInvitatoriumIndex inv_tname, dayofweek, month, monthday_key
        inv_ok, inv_text, inv_src = pcall occurrence.previewInvitatorium, latin, c, ctx, inv_tname, inv_index
        inv_label = occurrence.setcomment latin, ctx, _("Invitatorium"), "Source", (inv_ok and inv_src or ((inv_tname and inv_tname != "") and 1 or 0)), (occurrence.translateTerm latin, ctx, "Antiphona")
        table.insert parts, "[#{inv_label}]\n#{(inv_ok and inv_text and inv_text != "" and inv_text) or _("(nulla antiphona hoc die inventa)")}"

    table.insert parts, "[#{_("Hymnus")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "hymnus", "Matutinum"
    unless occurrence.ruleOmits result.winnerRule, "hymnus", "Matutinum"
        -- specmatins.pl hymnusmatutinum() (~112-117): `$name = 'Hymnus';
        -- $name .= checkmtv(...) unless (exists($winner{'Hymnus
        -- Matutinum'}))` — the winner file's OWN "[Hymnus Matutinum]" (a
        -- proper hymn the office itself carries, e.g. Sancti files with
        -- their own hymn section) suppresses the checkMtv "1" suffix and
        -- the singular office's own hymn is used; otherwise the
        -- "Hymnus1 ..." Commune variant is resolved instead. C4's
        -- "[Hymnus1 Matutinum]" is "@:Hymnus1 Vespera", which chains to
        -- "@:Hymnus Vespera:s/beátas/suprémos/ s/Scándere
        -- sedes/Laudis honóres/" — the Roman-1960 substituted variant.
        -- Verifying against the reference corpus: 2026-09-05 Matutinum
        -- (S. Laurentii Justiniani, Rank "vide C4;mtv", no own hymn)
        -- renders "Hac die lætus méruit suprémos / Laudis honóres.", but
        -- this port, looking up plain "Hymnus Matutinum", showed the
        -- base "beátas ... / Scándere sedes." instead.
        hymn_name = "Hymnus Matutinum"
        unless occurrence.readResolvedSection latin, result.winner, "Hymnus Matutinum", ctx
            hymn_name = "Hymnus#{occurrence.checkMtv VERSION, result.winnerRule} Matutinum"
        hymn_ok, hymn_text = pcall occurrence.getProprium, latin, hymn_name, c, ctx
        -- hymnusmatutinum()'s own setcomment index (specmatins.pl
        -- ~166/185): the proper's own source when it has one, else 1
        -- ("ex Psalterio secundum tempora") -- the `? 1 : 5` ternary
        -- there can never take its "5" branch, since the fallback name
        -- it tests is built to be non-empty in every case.
        hymn_src = (hymn_ok and hymn_text and hymn_text != "") and occurrence.lastPropriumSource or 1
        unless hymn_ok and hymn_text and hymn_text != ""
            hymn_tname = occurrence.gettemporaHymnusMatutinum weekname, dayofweek, day
            hymn_fallback_name = occurrence.decideHymnusMatutinumFallbackName hymn_tname, dayofweek, month, monthday_key
            hymn_ok, hymn_text = pcall occurrence.previewHymnusMatutinumFallback, latin, hymn_fallback_name, ctx
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Hymnus"), "Source", hymn_src}]\n#{occurrence.stripHymnStar hymn_text}" if hymn_ok and hymn_text and hymn_text != ""

    ltype = occurrence.gettype1960 result.rank, result.winner, result.winnerRule, result.winnerRankText
    is_nine_lesson = occurrence.matinsNineLessonsPath result.rank, result.winner, result.winnerRule, result.winnerRankText

    -- `winnerRankText` est le `$dayname[1]` de ant_matutinum_paschal()
    -- (specmatins.pl:1687 = `$officename[1]`, horascommon.pl:518/649) :
    -- sans lui, un saint de I classe qui prend un dimanche du temps
    -- pascal (1er mai 2016/2022) perd ses antiennes propres au profit de
    -- celles du Psautier.
    noct_c = { dayofweek: dayofweek, dayname0: weekname, laudesScheme: result.laudesScheme, winnerPath: result.winner, communeType: result.communeType, communeFile: result.communeFile, version: VERSION, followVide: true, :month, :day, votive: "", rank: result.rank, rule: result.winnerRule, is_nine_lesson: is_nine_lesson, winnerRankText: result.winnerRankText }

    -- lectiones()'s own "Limit...Benedictio" Rule guard (specmatins.pl
    -- ~666/679, e.g. Holy Saturday's "Limit Benedictiones Oratio(rubrica
    -- 1955 aut rubrica 196)" and Officium Defunctorum's own "Limit
    -- Benedictiones Oratio", Commune/C9.txt) -- computed once here, used
    -- by both the 9- and 3-lesson branches below (real lectio()'s own
    -- "unless ($rule =~ /Limit.*?Benedictio/i ...) { ... $Tu autem }"
    -- guard, specmatins.pl ~1237-1242, is the SAME `$rule` test in both
    -- cases, not a 9-lesson-only concern).
    limit_benedictio = ((result.winnerRule or "")\lower!)\match "limit.-benedictio"

    -- Ordinarium/Matutinum.txt: ONE heading "#Psalmi cum lectionibus"
    -- covers the ENTIRE psalmody+lessons+responsories+absolutions/
    -- benedictions block, regardless of the number of nocturns/lessons
    -- (3 or 9) -- confirmed against real epubgen2 output for BOTH cases
    -- (e.g. 2026-07-07, 3 lectiones; 2026-12-25/2026-01-06, 9 lectiones):
    -- no "Nocturnus N"/"Absolutio et Benedictiones"/"Responsorium N"
    -- heading ever appears, only "Lectio N" breaks up the flow. This
    -- port's own Nocturn/Lectio/Responsory/Absolutio CONTENT is already
    -- correct -- only the per-nocturn "[Nocturnus N]" bracket below is
    -- suppressed (kept as plain, unbracketed text) so it stops opening
    -- its own <h3>, matching the Absolutio/Responsorium fix above.
    -- psalmi_matutinum()'s own setcomment call (specmatins.pl ~246-284/326):
    -- prefix translate('Antiphonae'), index 1 by default, and -- when the
    -- winner (or its Commune) supplies its own [Ant Matutinum] set --
    -- that proper's own source with " et Psalmi" appended to the prefix.
    mat_ant, mat_ant_src = occurrence.getAntMatutinum latin, noct_c, ctx
    mat_prefix = occurrence.translateTerm latin, ctx, "Antiphonae"
    mat_src = 1
    if mat_ant and mat_ant != ""
        mat_src = mat_ant_src or 1
        mat_prefix = "#{mat_prefix} #{occurrence.translateTerm latin, ctx, "et Psalmi"}"
    table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Psalmi cum lectionibus"), "Source", mat_src, mat_prefix}]"

    -- alleluiaRequired's own signature is (dayname0, votive); the 3-lesson
    -- branch below already called it with weekname (dayname0) and "" --
    -- kept identical here for the 9-lesson branch's responsories.
    if is_nine_lesson
        gospel_ok, gospel_text = pcall occurrence.previewLectio, latin, 9, c, ctx
        -- Real Perl: $w =~ /!(?:Matt|Marc|Luc|Joannes)/ -- matches the "!"
        -- scripture-reference marker anywhere in the lesson text (e.g. a
        -- citation line "!Joannes 11:47-54"), not just at its very start.
        lectio9_is_gospel = gospel_ok and gospel_text and (gospel_text\find("!Matt", 1, true) or gospel_text\find("!Marc", 1, true) or gospel_text\find("!Luc", 1, true) or gospel_text\find("!Joannes", 1, true)) != nil
        ben_c = { rankText: result.winnerRankText, winnerPath: result.winner, communeFile: result.communeFile, rule: result.winnerRule, lectio9IsGospel: lectio9_is_gospel }

        for noct = 1, 3
            noct_ok, noct_text = pcall occurrence.previewNocturn, noct, latin, noct_c, ctx
            table.insert parts, noct_text if noct_ok and noct_text and noct_text != ""

            -- Each of the 3 lessons of this nocturn gets its own
            -- "V. Iube, Dómine, benedícere."/"Benedictio. <own text>"/
            -- "R. Amen." intercalated right before it (real lectiones(),
            -- same convention as the 3-lesson branch below); Pater noster
            -- + Absolutio only once, before the nocturn's FIRST lesson --
            -- verified against real epubgen2 2026-12-25: benedictions[1/2/3]
            -- ("Benedictióne perpétua..."/"Unigénitus Dei Fílius..."/
            -- "Spíritus Sancti grátia...") each precede their own Lectio
            -- 1/2/3. A prior version of this port only ever showed
            -- benedictions[1]/[2] (citing "$rpn always 2"), placed AFTER
            -- all 3 lessons of the nocturn instead of intercalated before
            -- each -- both wrong, corrected here.
            ben_ok, ben = pcall occurrence.previewNineLessonBenedictions, latin, noct, ben_c, ctx
            ben = nil unless ben_ok and ben
            -- lectiones()'s own "Limit...Benedictio" Rule guard
            -- (specmatins.pl ~666/679): when the winner's Rule matches
            -- (e.g. Holy Saturday's own "Limit Benedictiones
            -- Oratio(rubrica 1955 aut rubrica 196)", Tempora/Quad6-6.txt),
            -- BOTH the per-lesson "V. Iube, Dómine, benedícere."/
            -- "Benedictio."/"R. Amen." trio AND the Absolutio/interrupted-
            -- Pater sequence are suppressed entirely -- only a single
            -- "Pater Noster dicitur totum secreto." appears once, before
            -- the very first lesson, then straight into the lessons
            -- themselves. Verified against real epubgen2 2026-04-04
            -- (Sabbato Sancto): no Absolutio/Benedictio/Iube Domine
            -- anywhere in Matins, just "totum secreto." then "Lectio 1".
            -- Real lectiones() is called once PER NOCTURN for a 9-lesson
            -- office, and pushes its own "$Pater totum secreto" line each
            -- time the Limit guard matches -- not just before the first
            -- nocturn. Verified against real epubgen2 2026-11-02
            -- (Officium Defunctorum, votive/9-lesson): "Pater Noster
            -- dicitur totum secreto." appears 3 times, once before each
            -- of Nocturnus I/II/III's own first lesson (a prior version
            -- of this port only ever emitted it once, before Nocturn 1).
            -- Prayers.txt's "[Pater totum secreto]" section is TWO
            -- lines: the "$rubrica Pater totum secreto" rubric AND the
            -- full "$Pater noster" text right after it (specmatins.pl
            -- ~525 pushes the whole "$Pater totum secreto" reference,
            -- not just its rubric). This port only ever emitted the
            -- rubric, silently dropping the Pater noster itself --
            -- verified against real epubgen2 2026-04-02/03/04 and
            -- 2026-11-02 Matutinum, all of which print "Pater Noster
            -- dicitur totum secreto." immediately followed by "Pater
            -- noster, qui es in cælis, ...Amen." (50 words), once per
            -- nocturn.
            if limit_benedictio
                table.insert parts, "Pater Noster dicitur totum secreto."
                pn_secreto = pr "Pater noster"
                table.insert parts, pn_secreto if pn_secreto and pn_secreto != ""
            for n = (noct - 1) * 3 + 1, noct * 3
                local_n = n - (noct - 1) * 3
                lectio_head = nil
                if (not limit_benedictio) and ben and ben.benedictions and ben.benedictions[local_n]
                    ben_lines = {}
                    if local_n == 1 and ben.absolutio and ben.absolutio != ""
                        table.insert ben_lines, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:"
                        pn = pr "Pater noster Et"
                        table.insert ben_lines, pn if pn and pn != ""
                        table.insert ben_lines, "Absolutio. #{ben.absolutio}"
                        table.insert ben_lines, "R. Amen."
                    -- No "[Absolutio et Benedictiones]" heading -- see the
                    -- 3-lesson branch's own note below for why.
                    table.insert parts, table.concat(ben_lines, "\n") if #ben_lines > 0
                    -- lectiones() (specmatins.pl ~666-700) pushes the
                    -- "Lectio N" label BEFORE the "V. Iube, Dómine,
                    -- benedícere."/"Benedictio."/"R. Amen." trio, which
                    -- therefore opens the lesson's own section -- while
                    -- the (once-only) Pater/Absolutio stays outside it,
                    -- before the label. Verified on 2026-01-05
                    -- Matutinum: the reference's "Lectio 1" section
                    -- reads "℣. Iube, Dómine, benedícere. Benedictio.
                    -- Benedictióne perpétua... ℟. Amen. De Epístola ad
                    -- Romános..." while the Pater and the Absolutio form
                    -- an untitled block ahead of it. This port emitted
                    -- the whole trio before the label, shifting every
                    -- "Lectio N" heading one block down -- some 1400
                    -- misplaced headings across the year.
                    lectio_head = { "V. Iube, Dómine, benedícere.", "Benedictio. #{ben.benedictions[local_n]}", "R. Amen." }
                lec_ok, lec_text, lec_src = pcall occurrence.previewLectio, latin, n, c, ctx
                -- Which hash the lesson came out of, handed on to
                -- occurrence.previewMatinsResponsory: real lectio() reads the
                -- responsory keys off that very same %w (see its own note).
                c.lectioSource = lec_ok and lec_src or nil
                if lec_ok and lec_text and lec_text != ""
                    lectio_body = {}
                    if lectio_head
                        table.insert lectio_body, l for l in *lectio_head
                    table.insert lectio_body, lec_text
                    table.insert parts, "[Lectio #{n}]\n#{table.concat lectio_body, "\n"}"
                    -- specmatins.pl lectio() (~1070-1073): unconditionally
                    -- appends the fixed "$Tu autem" formula ("V. Tu autem,
                    -- Dómine, miserére nobis. R. Deo grátias.",
                    -- Psalterium/Common/Prayers.txt "[Tu autem_]") right
                    -- after EVERY lesson's own text, before the responsory
                    -- that follows it (or before Te Deum on the last
                    -- lesson, which has no responsory at all) -- verified
                    -- against real epubgen2 2026-09-30 and 2026-01-04/11:
                    -- "Tu autem, Dómine, miserére nobis. R. Deo grátias."
                    -- after each and every lesson, real responsory
                    -- musical text following separately. A prior version
                    -- of this port omitted this fixed formula entirely.
                    --
                    -- specmatins.pl lectio() ~1237-1242: this append is
                    -- itself gated `unless ($rule =~ /Limit.*?Benedictio/i
                    -- || exists($winner{'In Finem Lectio'}))` -- when the
                    -- Limit guard matches (limit_benedictio above), "Tu
                    -- autem" is NOT substituted by anything, it's simply
                    -- OMITTED: the lesson flows straight into its
                    -- responsory. Verified against real epubgen2
                    -- 2026-11-02 Matutinum (Officium Defunctorum): no "Tu
                    -- autem" formula anywhere, each Lectio N goes directly
                    -- into its own Responsory N.
                    unless limit_benedictio
                        tu_autem = pr "Tu autem"
                        table.insert parts, tu_autem if tu_autem and tu_autem != ""
                    -- specmatins.pl lectio() (~1076-1077): the responsory
                    -- itself is only added `unless tedeum_required($num)`
                    -- (Monastic/Ordo Praedicatorum always keep it, dead
                    -- here since this port never sets those versions) --
                    -- on the very last lesson (Te Deum sung), there is NO
                    -- responsory at all, just "Tu autem" straight into Te
                    -- Deum. Verified against real epubgen2 2026-09-30
                    -- Lectio 3: "Tu autem...Deo grátias." then "Te Deum"
                    -- directly, no responsory text in between.
                    te_deum_now = occurrence.tedeumRequired n, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText
                    unless te_deum_now
                        resp_ok, resp_text = pcall occurrence.previewMatinsResponsory, latin, n, c, ctx
                        if resp_ok and resp_text and resp_text != ""
                            te_deum_after = occurrence.tedeumRequired n + 1, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText
                            resp_text = occurrence.matinsLectioResponsoryAlleluia resp_text if occurrence.alleluiaRequired weekname, ""
                            resp_text = occurrence.responsoryGloria resp_text, n, VERSION, result.winner, result.winnerRule, te_deum_after
                            resp_text = expandGloria1 latin, ctx, resp_text, result.winner, result.winnerRule
                            -- Responsory data can carry plain "$..."
                            -- prayer references (e.g. Commune/C9's own
                            -- "$Requiem" closing each nocturn's last
                            -- responsory); resolve_refs() expands them at
                            -- render time -- this port dropped the line.
                            resp_text = occurrence.resolveDollarMarkers latin, ctx, resp_text, 0
                            table.insert parts, resp_text
    else
        noct_ok, noct_text = pcall occurrence.previewNocturn1, latin, noct_c, ctx
        table.insert parts, noct_text if noct_ok and noct_text and noct_text != ""

        unless noct_text
            -- Fallback: attempt to read psalm lines from Psalterium when
            -- previewNocturn1 fails (e.g. key mismatch for certain dates/ranks).
            -- This restores the missing psalm antiphons for offices like S. Agnès
            -- and S. Agathe where the normal key selection fails.
            dayofweek = c.dayofweek
            laudesScheme = c.laudesScheme or 1
            key = "Day" .. tostring(dayofweek)
            if laudesScheme == 2 and dayofweek == 3
                key = "Day31"
            psalm_lines = occurrence.readMatinsPsalmiLines latin, dayofweek, c.dayname0, laudesScheme, ctx
            -- Extended: try alternative keys for offices with non-standard psalm assignments
            if not psalm_lines or #psalm_lines == 0
                for alt_key_suffix in *{"", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "31"}
                    alt_day = if alt_key_suffix == "" then dayofweek else (if alt_key_suffix == "31" then 3 else tonumber(alt_key_suffix))
                    alt_psalm_lines = occurrence.readMatinsPsalmiLines(latin, alt_day, c.dayname0, laudesScheme, ctx)
                    if alt_psalm_lines and #alt_psalm_lines > 0
                        psalm_lines = alt_psalm_lines
                        break
            if psalm_lines and #psalm_lines > 0
                ant_lines = {}
                for _, line in ipairs(psalm_lines)
                    if line:find("Ant%.") then
                        table.insert(ant_lines, line)
                if #ant_lines > 0 then
                    table.insert parts, "[Psalmi cum lectionibus]\n" .. table.concat(ant_lines, "\n")

        ben_ok, ben = pcall occurrence.previewNocturn3Benedictions, latin, result.winnerRankText, result.winner, result.communeFile, dayofweek, ctx, result.winnerRule
        if not ben_ok or not ben
            bmv_ok, bmv_lines = pcall occurrence.previewBmvBenedictions, latin, result.winner, ctx
            if bmv_ok and bmv_lines and #bmv_lines > 0
                ben = { absolutio: nil, benedictions: bmv_lines }
        ben = (ben and ben.benedictions and ben) or nil
-- Absolutio et Benedictiones: the Absolutio is said only once, right
        -- before the FIRST benediction -- but each of the 3 lessons gets its
        -- own "V. Iube, Dómine, benedícere."/"Benedictio. <own text>"/"R.
        -- Amen." intercalated immediately before it (real lectiones(),
        -- specmatins.pl: the loop reads benedictions[$rpn] once per lesson,
        -- not just benedictions[1] before the whole group) -- verified
        -- against real epubgen2 output (2026-07-07: "Benedictio. Ille nos
        -- benedícat..." before Lectio 1, "Benedictio. Quorum festum
        -- cólimus..." before Lectio 2, no repeated Absolutio).
        insert_pater = limit_benedictio or (c.rank == 2 and string.find(c.winnerPath or "", "defunctorum")) or string.find(c.winnerPath or "", "defunctorum")
        -- Same two-line "[Pater totum secreto]" block as the 9-lesson
        -- branch above (rubric + the Pater noster itself).
        if insert_pater
            table.insert parts, "Pater Noster dicitur totum secreto."
            pn_secreto3 = pr "Pater noster"
            table.insert parts, pn_secreto3 if pn_secreto3 and pn_secreto3 != ""
        ben = (ben and ben.benedictions and ben) or nil
        -- Absolutio et Benedictiones: the Absolutio is said only once, right
        -- before the FIRST benediction -- but each of the 3 lessons gets its
        -- own "V. Iube, Dómine, benedícere."/"Benedictio. <own text>"/"R.
        -- Amen." intercalated immediately before it (real lectiones(),
        -- specmatins.pl: the loop reads benedictions[$rpn] once per lesson,
        -- not just benedictions[1] before the whole group) -- verified
        -- against real epubgen2 output (2026-07-07: "Benedictio. Ille nos
        -- benedícat..." before Lectio 1, "Benedictio. Quorum festum
        -- cólimus..." before Lectio 2, no repeated Absolutio).
        for n = 1, 3
            lectio_head3 = nil
            if ben and ben.benedictions[n]
                bl = {}
                if n == 1
                    -- "Pater noster" (secreto usque ad "Et ne nos indúcas
                    -- in tentatiónem:") comes right after the V./R. that
                    -- closes the last psalm's antiphon, before the (once
                    -- only) Absolutio -- verified against real epubgen2
                    -- output (2026-07-07: the Pater block sits directly
                    -- before "Absolutio. Ipsíus píetas...").
                    -- specmatins.pl:667 pushes "$rubrica Pater secreto",
                    -- i.e. Rubricae.txt's own [Pater secreto] -- the
                    -- INTERRUPTED Pater ("dicitur secreto usque ad « Et
                    -- ne nos indúcas in tentatiónem: »"), matching the
                    -- "$Pater noster Et" text that follows. The "totum
                    -- secreto" wording belongs to the OTHER branch
                    -- (specmatins.pl:671, "Limit...Benedictio"), and
                    -- using it here contradicted 315 pages of the
                    -- reference corpus.
                    table.insert bl, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:"
                    pn = pr "Pater noster Et"
                    table.insert bl, pn if pn and pn != ""
                    if ben.absolutio
                        table.insert bl, "Absolutio. #{ben.absolutio}"
                        table.insert bl, "R. Amen."
                -- No "[Absolutio et Benedictiones]" section title: real
                -- epubgen2 never shows one (nor "Responsorium N" below) --
                -- only "Lectio N" gets its own visible heading, everything
                -- else flows as plain text (verified: no such <b> heading
                -- appears anywhere across the reference corpus).
                table.insert parts, table.concat(bl, "\n") if #bl > 0
                -- Same ordering as the 9-lesson branch above: the "Lectio N"
                -- label opens the block that begins with "V. Iube, Dómine,
                -- benedícere." (lectiones(), specmatins.pl ~666-700), while
                -- the once-only Pater/Absolutio stays outside it, ahead.
                lectio_head3 = { "V. Iube, Dómine, benedícere.", "Benedictio. #{ben.benedictions[n]}", "R. Amen." }
            lec_ok, lec_text, lec_src = pcall occurrence.previewLectio, latin, n, c, ctx
            -- Which hash the lesson came out of, handed on to
            -- occurrence.previewMatinsResponsory: real lectio() reads the
            -- responsory keys off that very same %w (see its own note).
            c.lectioSource = lec_ok and lec_src or nil
            if lec_ok and lec_text and lec_text != ""
                lectio_body3 = {}
                if lectio_head3
                    table.insert lectio_body3, l for l in *lectio_head3
                table.insert lectio_body3, lec_text
                table.insert parts, "[Lectio #{n}]\n#{table.concat lectio_body3, "\n"}"
                -- Same fixed "$Tu autem" formula as the 9-lesson branch
                -- above (specmatins.pl lectio() ~1070-1073), after every
                -- lesson's text, before its responsory (or before Te Deum
                -- on the last lesson, which then has no responsory at
                -- all) -- EXCEPT omitted entirely under the same
                -- limit_benedictio guard (see the 9-lesson branch's own
                -- note for the real-data verification).
                unless limit_benedictio
                    tu_autem = pr "Tu autem"
                    table.insert parts, tu_autem if tu_autem and tu_autem != ""
                te_deum_now = occurrence.tedeumRequired n, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText
                unless te_deum_now
                    resp_ok, resp_text = pcall occurrence.previewMatinsResponsory, latin, n, c, ctx
                    if resp_ok and resp_text and resp_text != ""
                        te_deum_after = occurrence.tedeumRequired n + 1, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText
                        resp_text = occurrence.matinsLectioResponsoryAlleluia resp_text if occurrence.alleluiaRequired weekname, ""
                        resp_text = occurrence.responsoryGloria resp_text, n, VERSION, result.winner, result.winnerRule, te_deum_after
                        resp_text = expandGloria1 latin, ctx, resp_text, result.winner, result.winnerRule
                        resp_text = occurrence.resolveDollarMarkers latin, ctx, resp_text, 0
                        table.insert parts, resp_text

    te_deum_num = is_nine_lesson and 9 or 3
    te_deum = occurrence.tedeumRequired te_deum_num, result.rank, result.duplex, result.winnerRule, result.winner, result.communeFile, dayofweek, ltype, result.winnerRankText
    te_deum_text = occurrence.previewTeDeum te_deum
    -- Real epubgen2 never shows a "Te Deum" heading (nor any omittitur
    -- marker) when it isn't required (verified 2026-03-22 Matutinum,
    -- ferial Lent: no trace of "Te Deum" anywhere in the page) -- and
    -- when it IS required, it's an inline rubric label (`<span
    -- class="ri">Te Deum</span>`) flowing right before the text, not a
    -- block-level `<h3>` section title. `[Te Deum]`'s bracket-title
    -- convention produced the wrong `<h3>` heading; a bare "!"-prefixed
    -- line matches the real inline placement instead.
    table.insert parts, "!Te Deum\n#{te_deum_text}" if te_deum_text and te_deum_text != ""

    -- Fixed Matins closing rubric, right after the Te Deum (or, when no
    -- Te Deum, after the last lesson's responsory) and before the
    -- Oratio -- the reference renders it always at Matutinum, even for
    -- the 1955/1960 breviary (real corpus: present in all 365 reference
    -- Matutinum files, e.g. 2026-01-01: `<span class="ri">Reliqua
    -- omittuntur, nisi Laudes separandæ sint.</span>` right before
    -- Oratio; 2026-03-22 ferial Lent, which skips the Te Deum, still
    -- carries it). In real data it comes from
    -- Psalterium/Common/Rubricae.txt's own `[Matutinum]` entry
    -- (`Reliqua omittuntur, nisi %Laudes% separandæ sint.`, the
    -- %Laudes% hyperlink reduced here to plain text) -- the port has no
    -- general Rubricae.txt handler, so this single line is hardcoded.
    table.insert parts, "!Reliqua omittuntur, nisi Laudes separandæ sint."

    -- Oratio: specials/orationes.pl ~70-74 checks for an "Oratio
    -- Matutinum" section first (exists in a handful of office files:
    -- All Souls, Holy Saturday, Good Friday, Holy Saturday vigil),
    -- falling back to the regular [Oratio] for the vast majority of
    -- days. Matins gets its own collect but NO commemoration
    -- antiphons/versicles inside the Oratio box (the $horamajor gate
    -- in orationes.pl excludes Matins).
    orat_text = nil
    oratio_mat = occurrence.readResolvedSection latin, result.winner, "Oratio Matutinum", ctx
    if oratio_mat and oratio_mat != ""
        -- "[Oratio Matutinum]" bodies carry their own trailing
        -- conclusion reference ("$Qui tecum", "$Per eumdem", ...) just
        -- like a regular [Oratio] does -- Tempora/Quad6-4.txt ~178-181.
        -- The regular branch below already resolves those; this one
        -- didn't, leaving a literal "$Qui tecum"/"$Per eumdem" in the
        -- rendered Matins of the Sacred Triduum (2026-04-02/04).
        -- Same render-time reference resolution the generic branch below
        -- already does: this section carries "&Dominus_vobiscum",
        -- "$Oremus" and "$Qui vivis" markers (Sancti/11-02) that used to
        -- reach the page as literal text / vanish entirely.
        orat_text = occurrence.resolveDollarMarkers latin, ctx, oratio_mat, 0
    else
        orat_ok, orat_raw = pcall occurrence.previewOratio, latin, c, ctx
        if orat_ok and orat_raw and orat_raw != ""
            orat_text = occurrence.resolveDollarMarkers latin, ctx, orat_raw, 0
    if orat_text and orat_text != "" and orat_text\find "N%."
        winner_name = occurrence.readResolvedSection latin, result.winner, "Name", ctx
        orat_text = occurrence.replaceNdot orat_text, winner_name
    if orat_text and orat_text != ""
        orat_text = expandDominusVobiscum latin, ctx, orat_text
        unless ruleLimitsOratio result.winnerRule
            de = pr "Domine exaudi"
            oremus = pr "Oremus"
            orat_pre = {}
            table.insert orat_pre, de if de and de != ""
            table.insert orat_pre, oremus if oremus and oremus != ""
            orat_text = "#{table.concat orat_pre, "\n"}\n#{orat_text}" if #orat_pre > 0
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Oratio"), "Source", (winnerSourceIndex result.winner)}]\n#{orat_text}"

    -- Conclusio: same fixed Domine exaudi + Benedicamus Domino +
    -- Fidelium animae as Laudes/Vespera (Psalterium/Common/Prayers.txt).
    -- For Rubrics 1960 the "Pater totum secreto" from the Ordinarium
    -- template is omitted (sed rubrica 196 ... omittitur).
    -- La Rule du Triduum (Quad6-4/5/6, "Omit ... Conclusion ...",
    -- specials.pl ~85) supprime la Conclusio entière, y compris sa
    -- forme "specialis".
    -- Quand la Rule omet la Conclusio, specials.pl ~85-105 passe par le
    -- chemin generique "Omit this section" : $skipflag=1, puis
    -- setcomment($label, 'Preces', 1) -- donc le titre est tout de meme
    -- emis seul, "Conclusio{omittitur}". Verifie sur le corpus de
    -- reference 2026-04-02/03/04 (Triduum) a Matutinum, Laudes, Vespera
    -- et aux petites heures ; seule Prima l'emettait dans ce port.
    if occurrence.ruleOmits result.winnerRule, "conclusio", "Matutinum"
        table.insert parts, "[#{_("Conclusio")}{omittitur}]"
    else
        spec_con = specialConclusio latin, ctx, result
        if spec_con
            table.insert parts, "[#{_("Conclusio")}]\n#{spec_con}"
        else
            con = {}
            de = pr "Domine exaudi"
            table.insert con, de if de and de != ""
            bene = pr "Benedicamus Domino"
            table.insert con, bene if bene and bene != ""
            fid = pr "Fidelium animae"
            table.insert con, fid if fid and fid != ""
            table.insert parts, "[#{_("Conclusio")}]\n#{table.concat con, "\n"}" if #con > 0

    table.insert lines, table.concat(parts, "\n\n") if #parts > 0
    table.concat lines, "\n"

-- Builds the preview lines for one hora ("Laudes" or "Vespera"), given
-- occurrence.today()'s result for that hora. Commune-aware (Ant Laudes/
-- Capitulum/Oratio via previewAnt/previewCapitulumMajor/
-- previewOratio, reusing extract_common()'s result exposed as result.
-- communeType/communeFile), falling back to the plain winner-only
-- occurrence.previewHourText if none of them find anything (e.g. the
-- Matutinum/minor-hour sections these don't cover), plus the day's full
-- psalm texts and the commemoration's own text.
buildOfficePreview = (latin, result, weekname, dayofweek, day, month, year, hora) ->
    -- divinumofficium's psalm "[N]" counter ($psalmnum1/
    -- $psalmnum2, officium.pl:183-184 -- reset once per page = once
    -- per hour here, matching the epubgen2 corpus where Matutinum runs
    -- [1..9], Laudes restarts [1..5], Prima [1..3], etc.).
    occurrence.psalm_counter = 0
    -- Gloria() ScriptFunc's Requiem branch (horasscripts.pl ~45-50): every
    -- psalm's own closing doxology at Laudes/Vespera, not just Prima's
    -- (already wired via previewMinorHourPsalmN's own psctx), must be
    -- "V. Réquiem ætérnam...R. Et lux perpétua..." instead of the ordinary
    -- Gloria Patri when the winner's Rule carries "Requiem gloria" (Office
    -- of the Dead) -- verified against 2026-11-02 Vespera: Psalmus 114
    -- closes with the ordinary Gloria Patri instead of this doxology
    -- without this flag (previewPsalm already supports ctx.requiemGloria,
    -- just never set here).
    requiem_gloria = ((result.winnerRule or "")\lower!)\find("requiem gloria", 1, true) != nil
    -- winnerPath/vespera: officestring()'s own monthday-merge "$flag"
    -- (SetupString.pl ~673-698), ported as occurrence.moon's
    -- monthdayTomorrowFlag -- true only when THIS office turned out to be
    -- 1st Vespers of tomorrow's own Temporal office, and only for reads of
    -- the winner's own file (see that function's doc comment).
    -- The "(sed tempore ...)" conditions of the data are evaluated off
    -- dayname[0] (SetupString.pl:170), which at first Vespers is the
    -- FOLLOWING day's season -- concurrence() swaps @dayname wholesale.
    -- Without it the Cross hymn kept its default stanza "In hac triúmphi
    -- glória" at first Vespers of Passion Sunday instead of "Hoc
    -- Passiónis témpore" (2026-03-21 Vespera). effective_weekname is
    -- computed just below for exactly this reason; it is hoisted here so
    -- the office ctx carries it too.
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, dayname0: (result.winnerIsTomorrow and result.tomorrowWeekname or weekname), :hora, missa: false, requiemGloria: requiem_gloria, winnerPath: result.winner, vespera: result.vespera }
    winner_name = officeName result.winnerRankText, result.winner
    lines = { hourTitle latin, ctx, result, winner_name }
    if result.commemoratio and result.commemoratio != "" and not result.commemorationHiddenAtVespers
        comm_name = officeName result.commemoratioRankText, result.commemoratio
        table.insert lines, T(_("Commemoratio: %1 (%2)"), comm_name, tostring result.comrank)
    else
        tempora_line = temporaLine latin, ctx, result
        table.insert lines, tempora_line if tempora_line
    table.insert lines, ""

    -- Real epubgen2 renders a "[Prelude Vespera]" section (when the
    -- winner's own file carries one -- e.g. Tempora/Quad6-4.txt/
    -- Quad6-5.txt, the Sacred Triduum's own Maundy Thursday/Good Friday
    -- Vespers) as a leading rubric note, before the Incipit -- verified
    -- against real epubgen2 2026-04-02/03 Vespera: "Vesperæ ab iis qui
    -- Missæ vespertinæ in Cena Domini intersunt, hodie non dicuntur."/
    -- "...qui solemni Actioni liturgicæ postmeridianæ intersunt, hodie
    -- non dicuntur." each appear as the very first line of the page, in
    -- <span class="ri">. The raw data's own "!"-prefixed line already
    -- matches plugin.moon's own htmlizeLine "!<rest>" -> <span
    -- class="ri"> convention, so it's passed through unchanged.
    appendPrelude lines, latin, result, hora, ctx

    -- When concurrence() swaps Vespers to "de sequenti" (1st Vespers of a
    -- higher-ranked following day), real Perl's @dayname = @tomorrowname
    -- (horascommon.pl ~1082) makes dayname[0] the TOMORROW's weekname --
    -- needed for seasonal fallbacks like gettemporaHymnusMajor, where
    -- today's and tomorrow's weeknames can map to different seasonal
    -- buckets (e.g. Quad4→"Quad" vs Quad5→"Quad5" for Passion Sunday's
    -- 1st Vespers on Saturday). The same pattern is already used for the
    -- Marian antiphon below (line ~1458).
    effective_weekname = result.winnerIsTomorrow and result.tomorrowWeekname or weekname
    c = {
        winnerPath: result.winner
        winnerName: result.winnerName
        communeType: result.communeType, communeFile: result.communeFile
        version: VERSION, followVide: true
        :hora, vespera: result.vespera
        :day, :month, :year
        dayname0: effective_weekname, :dayofweek
        rank: result.rank, winnerRule: result.winnerRule
        commemoratioPath: result.commemoratio
        winnerRankText: result.winnerRankText
    }
    pr = (name) -> occurrence.prayer latin, ctx, name

    -- Incipit: V./R. of Deus in adjutorium (includes the Gloria doxology),
    -- then Alleluia, seasonally replaced by "Laus tibi..." during
    -- Septuagesima-through-Lent (occurrence.previewAlleluiaVersicle),
    -- except the last Vespers at which Alleluia is still said (horas.pl's
    -- Septuagesima_vesp: I Vespers of the Sunday, or II Vespers of a feast
    -- with that Sunday merely commemorated).
    table.insert lines, "[#{_("Incipit")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "incipit", hora
    unless occurrence.ruleOmits result.winnerRule, "incipit", hora
        deus = pr "Deus in adjutorium"
        -- effective_weekname, et non weekname : aux premières Vêpres,
        -- concurrence() a déjà basculé @dayname sur l'office du lendemain,
        -- et c'est ce $dayname[0] que teste Septuagesima_vesp()
        -- (horas.pl:191-196, appelée par horas.pl:429-434). Avec weekname,
        -- le samedi de la semaine de la Septuagésime gardait à tort
        -- l'alléluia (2026-02-07 Vêpres).
        -- result.commemoratio = Perl's $cwinner for the second branch of
        -- Septuagesima_vesp() (second Vespers with Septuagesima merely
        -- commemorated); without it a feast falling on a Saturday IN
        -- Septuagesima time (2092-02-02 Purification; Septuagesima Sunday
        -- 2092-01-27, Alleluia still said at its I Vespers but omitted
        -- from the following Compline, Codex n. 73, n. 195) was mistaken
        -- for first Vespers of that Sunday and got a naked "v.".
        alle = occurrence.previewAlleluiaVersicle latin, ctx, effective_weekname, result.commemoratio
        incip = {}
        table.insert incip, deus if deus and deus != ""
        table.insert incip, alle if alle and alle != ""
        table.insert lines, "[#{_("Incipit")}]\n#{table.concat incip, "\n"}" if #incip > 0
        table.insert lines, ""

    winner_parts = {}
    ant_ok, ant_text, ant_src = pcall occurrence.previewAnt, latin, c, ctx
    unless ant_ok and ant_text and ant_text != ""
        ant_ok, ant_text = pcall occurrence.readResolvedSection, latin, "Psalterium/Laudes", ctx
    -- NOT rendered as its own leading "[Ant Hora]" block: real antetpsalm()
    -- (specials/psalmi.pl ~539-575) opens/closes an antiphon around EACH
    -- psalm individually ("Ant. <text>" / psalm / Gloria Patri / "Ant.
    -- <text minus its '*' mediant marker>"), never as one block up front —
    -- verified against real epubgen2 Laudes/Vespera output (e.g.
    -- 2026-12-25 Laudes: "Ant. Quem vidístis..."/Psalmus 92/Gloria Patri/
    -- "Ant. Quem vidístis...", repeated per psalm). `ant_text` is still
    -- computed here (unchanged) for hasAntiphon/firstAntiphonLine/
    -- antiphon_lines below -- only the leading display block is dropped.

    -- Full psalm text where we can produce it (occurrence.previewPsalm
    -- only handles the standard-Psalterium case — see its doc comment for
    -- what's not ported yet, e.g. canticles get a plain "Psalmus N" title
    -- instead of their proper name); antiphon incipits as a fallback for
    -- entries it can't render. Placed right after the day's antiphon,
    -- before Capitulum — matching the real rendered order (epubgen2:
    -- Psalmi → Capitulum → Hymnus/Versus → Canticum → Oratio), rather
    -- than appended at the very end of the hour as this port previously
    -- did.
    suffix = if hora == "Vespera"
        "Vespera"
    else
        scheme = (result.laudesScheme == 1 or result.laudesScheme == 2) and result.laudesScheme or 1
        "Laudes#{scheme}"

    -- "Psalmi de dominica": today's own ferial psalms unless the winner's
    -- (or Commune's) Rule calls for Sunday's instead.
    communeRule = ""
    if result.communeFile and result.communeFile != ""
        communeRule = (occurrence.readResolvedSection latin, (result.communeFile\gsub "%.txt$", ""), "Rule", ctx) or ""
    firstAntiphonLine = ant_ok and ant_text and (ant_text\match "^[^\n]*") or ""
    -- occurrence.usesDominicaPsalms only ports the real "Psalmi de
    -- dominica" test's outer condition; real Perl only actually applies
    -- its Sunday psalm numbers when an antiphon was found to pair them
    -- with (occurrence.previewAnt's own "ex"-only Commune-chain gate
    -- already matches that -- see usesDominicaPsalms' own doc comment).
    -- Without one, the override is silently inert and the plain ferial
    -- cursus applies regardless -- verified live against a real "vide"
    -- office with no antiphon of its own (S. Irenaeus, 2026-07-03).
    hasAntiphon = ant_ok and ant_text and ant_text != ""
    psalm_dayofweek = if hasAntiphon and occurrence.usesDominicaPsalms result.winnerRule, communeRule, firstAntiphonLine
        0
    else
        dayofweek
    numbers_ok, numbers = pcall occurrence.psalmNumbersForDay, latin, psalm_dayofweek, suffix, ctx
    psalm_parts = {}
    if numbers_ok and numbers and #numbers > 0
        -- The winner's own antiphon (if any) can override individual
        -- psalm numbers via its own ";;N" marker.
        antiphon_lines = ant_ok and ant_text and [line for line in ant_text\gmatch "[^\n]+"] or {}
        if #antiphon_lines == 0 and hora == "Laudes" and ctx.month == 12 and ctx.day > 16 and ctx.day < 24 and dayofweek != 0
            -- Privileged Advent ferias 17-23 December (specials/psalmi.pl
            -- ~336-368): when the winner has no proper antiphon of its
            -- own, Laudes' ordinary weekday antiphons are overridden by
            -- the "Day{N} Laudes3" proper set (same psalm numbers, only
            -- the antiphon text changes) -- confirmed against real
            -- epubgen2 2026-12-18/19/22/23 Laudes (e.g. 12-22 antiphon 1
            -- "Dele iniquitátem meam..." in the port vs. the real "Roráte,
            -- cæli, désuper...").
            special_raw = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi major", "Day#{dayofweek} Laudes3", ctx
            antiphon_lines = special_raw and [line for line in special_raw\gmatch "[^\n]+"] or {}
        if #antiphon_lines == 0
            -- A plain ferial with no proper/Commune antiphon of its own
            -- (e.g. "Feria V infra Hebdomadam III Adventus") still has
            -- real antiphons: the ordinary weekday Psalter cursus itself
            -- (Psalterium/Psalmi/Psalmi major.txt's own "Day{N} {suffix}"
            -- rows, the very ones psalmNumbersForDay above already reads
            -- for their ";;N" markers) carries its own antiphon text per
            -- line -- verified against real epubgen2 output (2026-12-17
            -- Vespera: "Ant. Ecce quam bonum..." etc., byte-identical to
            -- this section's own text). Previously left empty here, so no
            -- antiphon ever framed a plain ferial's psalms at all.
            cursus_raw = occurrence.readResolvedSection latin, "Psalterium/Psalmi/Psalmi major", "Day#{psalm_dayofweek} #{suffix}", ctx
            antiphon_lines = cursus_raw and [line for line in cursus_raw\gmatch "[^\n]+"] or {}
        if occurrence.decideAlleluiaSubstitution weekname, (ant_ok and ant_text and ant_text != ""), result.communeType
            formula_ok, formula = pcall occurrence.previewAlleluiaAntiphon, latin, ctx
            antiphon_lines = occurrence.applyAlleluiaSubstitution antiphon_lines, formula if formula_ok and formula
        numbers = occurrence.pairAntiphonsWithPsalmNumbers antiphon_lines, numbers
        if hora == "Vespera" and numbers[5]
            override = occurrence.decidePsalm5Override result.winnerRule, result.vespera, communeRule, ant_src
            numbers[5] = { n: override } if override
        -- Ports antetpsalm()'s own stateful open/close (specials/psalmi.pl
        -- ~649-693): an antiphon's *closing* repeat is NOT shown right
        -- after its own psalm -- it's deferred and only emitted right
        -- before the NEXT non-blank antiphon opens (or, if none follows,
        -- once at the very end of the whole psalmody group). This matters
        -- whenever a run of psalms shares one antiphon with the later
        -- entries left blank (occurrence.applyAlleluiaSubstitution's own
        -- convention for the paschal-tide single "Allelúja, * allelúja,
        -- allelúja." formula: position 1 gets the full text, every later
        -- position gets "" — psalmi.pl wipes $psalmi[1..3] AND
        -- $psalmi[-1], so all five Vespera/Laudes psalms share the one
        -- antiphon -- verified against real epubgen2 2026-05-07 and
        -- 2026-05-09 Vespera: the Alleluia antiphon appears ONCE before
        -- Psalmus 143(1-8) and its closing repeat once at the end of the
        -- group, with no antiphon at all before the intermediate psalms).
        -- A naive "open+close every psalm with non-blank text"
        -- (this port's own first attempt) wrongly showed a spurious
        -- closing repeat after the FIRST psalm alone.
        lastant = nil
        for i, ref in ipairs numbers
            ant_line = antiphon_lines[i] or ""
            -- Same trailing ";;N(a-b)" marker strip as htmlizeLine
            -- above, and the same %b()-based fix -- see its own doc
            -- comment for why the wildcard-charset widening
            -- previously tried here (abc0238, reverted) broke
            -- Psalm 144's split-antiphon structure elsewhere.
            ant_line = rtrim (ant_line\gsub ";;%d+%b()$", "")
            ant_line = rtrim (ant_line\gsub ";;%d+$", "")
            -- The antiphon is known before the psalm is rendered because
            -- it decides the "‡" dagger on its first verse (occurrence.
            -- applyAntCross, ported from getantcross).
            ps_ok, ps_text = pcall occurrence.previewPsalm, latin, ref.n, ctx, ref.v1, ref.v2, ref.v1suf, ref.v2suf, ant_line
            if ps_ok and ps_text and ps_text != ""
                block = {}
                if ant_line != ""
                    table.insert block, "Ant. #{lastant}" if lastant
                    table.insert block, "Ant. #{occurrence.antWithCross ant_line, ps_text}"
                    lastant = rtrim (ant_line\gsub "%*%s*", "")
                table.insert block, ps_text
                table.insert psalm_parts, table.concat block, "\n"
        table.insert psalm_parts, "Ant. #{lastant}" if lastant
    else
        psalm_ok, psalm_text = pcall occurrence.previewPsalmody, latin, psalm_dayofweek, hora, ctx, result.laudesScheme
        table.insert psalm_parts, psalm_text if psalm_ok and psalm_text and psalm_text != ""
    -- psalmi_major()'s own setcomment call (specials/psalmi.pl ~396/640-642):
    -- prefix translate('Psalmi et antiphonae') WITH its trailing space (so
    -- the rendered label really carries the double space real epubgen2
    -- shows), the antiphon's own source index (0 -- "ex Psalterio secundum
    -- diem" -- when the plain weekday cursus supplied it), and, on an
    -- Advent/Lent/Ember-day Laudes, the extra "Laudes:<scheme> " prefix.
    -- The `$feastflag`/"Psalmi de dominica" branch's own prefix
    -- (translate("Psalmi, antiphonae")) is NOT distinguished here: both
    -- keys render as the same "Psalmi & antiphonæ" in the Latin column.
    if #psalm_parts > 0
        ps_prefix = "#{occurrence.translateTerm latin, ctx, "Psalmi et antiphonae"} "
        if hora == "Laudes" and ((weekname or "")\match("^Adv") or (weekname or "")\match("^Quad") or result.isEmberday)
            ps_prefix = "Laudes:#{(result.laudesScheme == 1 or result.laudesScheme == 2) and result.laudesScheme or 1} #{ps_prefix}"
        -- Source index: psalmi_major()'s `$comment` (specials/psalmi.pl:395,
        -- 410, 439, 486) -- 0 by default, 1 on the 17-23 December Advent
        -- ferias even when no proper antiphon is found (reference 2026-12-17
        -- to 12-19 Laudes: "ex Psalterio secundum tempora"), and the found
        -- antiphon's own provenance when there is one.
        ps_src = occurrence.majorPsalmSourceIndex hora, VERSION, c.month, c.day, dayofweek, (ant_ok and ant_src), result.winnerRule
        ps_label = occurrence.setcomment latin, ctx, _("Psalmi"), "Source", ps_src, ps_prefix
        table.insert winner_parts, "[#{ps_label}]\n#{table.concat psalm_parts, "\n\n"}"

    -- "Capitulum Versum 2" Rule directive (specials.pl ~57-77): on some
    -- offices (e.g. the Easter Octave), the whole Capitulum+Hymnus+Versum
    -- block is replaced by a single antiphon read from the winner's own
    -- "Versum 2" section (via the same proper/Commune "ex" chain as any
    -- other getProprium lookup — e.g. Tempora/Pasc0-5's Rank references
    -- "ex Pasc0-0", whose own [Versum 2] is "Ant. Hæc dies * quam fecit
    -- Dóminus..."). The hora qualifiers ("ad Laudes tantum"/"ad Laudes et
    -- Vesperas") ARE honoured, via occurrence.capitulumVersum2Applies:
    -- the Sacred Triduum's Tempora/Quad6-4/5/6 say "ad Laudes tantum", so
    -- their VESPERS must not get the Versum in loco -- and since those
    -- same Rules also say "Omit ... Capitulum ...", real Perl's own Omit
    -- gate then swallows the whole block, heading included (verified
    -- against the reference corpus: 2026-04-02/03/04 Vespera show no
    -- Capitulum/Hymnus/Versus block at all, while the port emitted the
    -- "Versus (In loco Capituli)" antiphon there). Hence the three-way
    -- branch below, in real Perl's own order: Versum 2 first (it "takes
    -- precedence over the 'Omit' directive"), then Omit, then the
    -- ordinary Capitulum+Hymnus+Versus. No Roman-rite Rule omits the
    -- Laudes/Vespera Capitulum without also carrying "Capitulum Versum
    -- 2" (only Quad6-4/5/6, Sancti/11-02 and the votive Commune/C9 do),
    -- so the middle branch is reached only on those Triduum Vespers.
    -- Ordinarium/Laudes.txt & Vespera.txt: ONE combined heading
    -- "#Capitulum Hymnus Versus" covers the whole Capitulum+Hymnus+Versus
    -- group (never split into separate titles) -- confirmed against real
    -- epubgen2 output (`<b>Capitulum Hymnus Versus</b>`, e.g. 2026-07-07
    -- Laudes). The file also carries a conditional override "(sed rubrica
    -- Monastica nisi votiva C12 aut rubrica cisterciensis) #Capitulum
    -- Responsorium Hymnus Versus" -- verified via SetupString.pl's own
    -- vero()/predicate fallback (an unrecognized predicate word becomes a
    -- literal `$version =~ /$word/i` regex test) that this condition is
    -- gated on "Monastica"/"cisterciensis" specifically, so it NEVER
    -- applies to our target ("Rubrics 1960 - 1960", neither) -- the plain
    -- "Capitulum Hymnus Versus" title is the only one ever used for us
    -- (matches the liturgical fact that Lauds/Vespers have no short
    -- responsory in the Roman rite, unlike the minor hours/Compline).
    cv2, cv2_mute = occurrence.capitulumVersum2Applies result.winnerRule, hora
    -- Quand le remplacement Versum 2 ne s'applique pas, le gate « Omit »
    -- générique de Perl prend le relais : specials.pl ~85-105 met
    -- $skipflag=1 puis setcomment(), donc le TITRE SEUL est émis,
    -- « Capitulum Hymnus Versus{omittitur} » -- vérifié dans le corpus de
    -- référence, 2026-04-03 Vespera (Triduum, « Capitulum Versum 2 ad
    -- Laudes tantum »). Le cas « nisi ad Laudes » aux Laudes, lui, fait
    -- `next` en Perl : rien du tout, pas même le titre.
    -- NE PAS écrire un corps de branche réduit à `nil` : MoonScript le
    -- compile en `_ = nil`, ce qui détruirait le `_` de gettext du module.
    if cv2
        cv2_ok, cv2_text = pcall occurrence.getProprium, latin, "Versum 2", c, ctx
        table.insert winner_parts, "[#{_("Versus (In loco Capituli)")}]\n#{cv2_text}" if cv2_ok and cv2_text and cv2_text != ""
    elseif cv2_mute
        cv2_mute = true
    elseif occurrence.ruleOmits result.winnerRule, "capitulum", hora
        table.insert winner_parts, "[#{_("Capitulum Hymnus Versus")}{omittitur}]"
    else
        chv_parts = {}
        cap_ok, cap_text, cap_src = pcall occurrence.previewCapitulumMajor, latin, c, ctx
        -- The Capitulum's own text ends with a raw "$Deo gratias" macro
        -- (e.g. Commune/C1.txt's "[Capitulum Laudes]") -- resolved here to
        -- "R. Deo grátias." (Psalterium/Common/Prayers.txt), the same
        -- convention already used for Oratio's "$Per Dominum". Left
        -- unresolved, the "$" line was silently stripped by htmlizeLine
        -- instead of showing the response.
        cap_text = occurrence.resolveDollarMarkers latin, ctx, cap_text, 0 if cap_ok and cap_text and cap_text != ""
        table.insert chv_parts, cap_text if cap_ok and cap_text and cap_text != ""
        unless occurrence.ruleOmits result.winnerRule, "hymnus", hora
            -- previewHymnusMajor's own seasonal fallback (gettempora(),
            -- real Perl horascommon.pl ~1987-2045) keys off `dayname[0]`
            -- and the global `$dayofweek`. real Perl's precedence() sets
            -- `@dayname = (getweek($day, $month, $year, 0, ...), ...)` from
            -- TODAY's own date (horascommon.pl ~1622), but concurrence()
            -- then OVERRIDES it with `@dayname = @tomorrowname` (line ~1082)
            -- when the Vespers is "de sequenti" (1st Vespers of a higher-
            -- ranked following day) -- so `$dayname[0]` DOES become
            -- tomorrow's weekname in those cases. The `$dayofweek` global
            -- is separately reset to TODAY's by occurrence($tomorrow=0)
            -- (line ~774), but `$dayname[0]` stays at the swapped value.
            -- `c.dayname0` (= `effective_weekname`, set above) already
            -- reflects this swap when `winnerIsTomorrow` is true, so
            -- gettemporaHymnusMajor sees the correct seasonal bucket.
            -- Without the swap, Passiontide Saturday Vespers (2026-03-21,
            -- Quad4→Quad5) would wrongly map to "Quad" instead of "Quad5",
            -- rendering the ordinary Lent hymn "Audi benigne conditor"
            -- instead of the Passion hymn "Vexilla regis prodeunt". The
            -- two dates previously cited as counter-examples (2026-09-26:
            -- Pent17/Pent18, both →"Day6"; 2026-05-09: Pasc4/Pasc5, both
            -- →"Pasch") happen to work either way because their seasonal
            -- mappings are identical for today and tomorrow.
            hymn_ok, hymn_text, hymn_name = pcall occurrence.previewHymnusMajor, latin, c, ctx
            if hymn_ok and hymn_text and hymn_text != ""
                -- gethymn() (hymni.pl) always prefixes the Laudes/Vespera
                -- hymn with a bare "!Hymnus" label line (`$section =
                -- "_\n!$section"`, independent of $name -- the literal
                -- word "Hymnus" is hardcoded, not derived from the
                -- section's own lookup name) -- confirmed against real
                -- epubgen2 (`<span class="ri">Hymnus</span>` right before
                -- the hymn text, e.g. 2026-04-11/04-18/05-02/05-09/05-16
                -- Vespera's 1st-Vespers-of-Sunday cluster AND ordinary
                -- non-anticipated Vespera alike). htmlizeLine's own
                -- "!<rest>" -> `<span class="ri">` convention (already
                -- used by every other Hymnus insertion in this file, e.g.
                -- line ~459/1264/1439/1601) renders it identically.
                table.insert chv_parts, "!#{_("Hymnus")}\n#{occurrence.stripHymnStar hymn_text}"
                vers_ind = (hora == "Vespera" and result.vespera or 2)
                vers_ok, vers_text = pcall occurrence.previewVersum, latin, vers_ind, c, ctx
                -- versum()'s own last resort, getfrompsalterium('Versum',
                -- $ind) (specials.pl ~634): the SEASON's generic versicle,
                -- when neither the winner nor its Commune has one. Same
                -- fallback occurrence.previewPsalteriumVersum already
                -- serves to the commemoration path. Without it a Lenten or
                -- Advent feria's Laudes/Vespers lost its "℣. Ángelis suis
                -- Deus mandávit de te. ℟. Ut custódiant te in ómnibus viis
                -- tuis." entirely -- verified against a fresh epubgen2
                -- rendering of 2026-03-11 Laudes and Vespera.
                unless vers_ok and vers_text and vers_text != ""
                    vers_ok, vers_text = pcall occurrence.previewPsalteriumVersum, latin, vers_ind, ctx, c.dayname0, weekname, dayofweek, day, VERSION
                table.insert chv_parts, vers_text if vers_ok and vers_text and vers_text != ""
        -- capitulum_major()'s own setcomment (specials/capitulis.pl ~35):
        -- getproprium's source index, 0 when the generic Psalterium
        -- "Major Special" table supplied the chapter instead.
        chv_label = occurrence.setcomment latin, ctx, _("Capitulum Hymnus Versus"), "Source", ((cap_ok and cap_src) or 0)
        table.insert winner_parts, "[#{chv_label}]\n#{table.concat chv_parts, "\n"}" if #chv_parts > 0

    -- Gospel canticle: Benedictus at Laudes (Psalm231), Magnificat at
    -- Vespers (Psalm232), each framed by its own antiphon
    -- (occurrence.previewCanticleAntiphon), doubled before/after like any
    -- other psalm antiphon (canticum()'s own antetpsalm() convention).
    cant_ind = hora == "Vespera" and result.vespera or 2
    cant_num = hora == "Vespera" and 232 or 231
    -- ant123_special()'s Advent "O Antiphon" override (17-23 December) is
    -- tried BEFORE the normal antiphon lookup, not as its fallback.
    oant_ok, oant = pcall occurrence.decideAdventOAntiphon, latin, ctx, day, month, result.winner, hora
    -- Predeclared here (not first-assigned inside the if/else below): a
    -- MoonScript assignment first made inside a conditional block creates
    -- a local scoped to that block, invisible afterward -- silently
    -- discarding the antiphon this port had just found (confirmed live,
    -- 2026-07-07 Vespera: "Isti sunt * viri sancti..." was read correctly
    -- but never reached the render call below).
    cant_ant_ok, cant_ant = nil, nil
    if oant_ok and oant and oant != ""
        cant_ant_ok, cant_ant = true, oant
    else
        cant_ant_ok, cant_ant = pcall occurrence.previewCanticleAntiphon, latin, cant_ind, c, ctx
    if cant_ant_ok and cant_ant and cant_ant\find "N%."
        winner_name = occurrence.readResolvedSection latin, result.winner, "Name", ctx
        cant_ant = occurrence.replaceNdot cant_ant, winner_name
    cant_ok, cant_text = pcall occurrence.previewMinorHourPsalmN, latin, ctx, cant_num, nil, nil
    if cant_ok and cant_text and cant_text != ""
        cant_parts = {}
        if cant_ant_ok and cant_ant and cant_ant != ""
            table.insert cant_parts, "Ant. #{cant_ant}"
        table.insert cant_parts, cant_text
        if cant_ant_ok and cant_ant and cant_ant != ""
            -- antetpsalm()'s own closing form (specials/psalmi.pl ~561,
            -- `$lastant = ($ant =~ s/\* //r)`): the repeat after the
            -- canticle drops the intonation asterisk, exactly as the
            -- psalmody repeats already do here. Kept verbatim, this port
            -- printed a stray "*" on every canticle antiphon repeat of
            -- the year (1093 runs of the 2026 corpus).
            table.insert cant_parts, "Ant. #{rtrim (cant_ant\gsub "%*%s*", "")}"
        cant_title = hora == "Vespera" and "Canticum: Magnificat" or "Canticum: Benedictus"
        -- canticum()'s own setcomment (horas.pl ~544): prefix
        -- translate('Antiphona'), index `$winner =~ /sancti/i ? 3 : 2`.
        cant_label = occurrence.setcomment latin, ctx, _(cant_title), "Source", (winnerSourceIndex result.winner), (occurrence.translateTerm latin, ctx, "Antiphona")
        table.insert winner_parts, "[#{cant_label}]\n#{table.concat cant_parts, "\n"}"

    preces_c = {
        winnerPath: result.winner, winnerRule: result.winnerRule
        duplex: result.duplex, dayname0: weekname, version: VERSION, :hora, :dayofweek
        isEmberday: result.isEmberday, winnerRankText: result.winnerRankText
        commemoratioPath: result.commemoratio, commemoratioRankText: result.commemoratioRankText
        commemoentries: result.commemoentries
    }
    -- Ordinarium/Laudes.txt and Ordinarium/Vespera.txt each carry a
    -- single "#Preces Feriales" template item -- never "Dominicales"
    -- (that flavor is only ever requested by Ordinarium/Completorium.txt
    -- and Ordinarium/Prima.txt's own templates, hora this port doesn't
    -- route through this same Preces block). preces($item)'s own
    -- "Dominicales" branch (specials/preces.pl ~21-49) is gated on
    -- `$item =~ /Dominicales/i`, so it's structurally never reached here
    -- in real Perl -- trying it first (as this port previously did) let
    -- ordinary weekdays with no disqualifying commemoration/octave wrongly
    -- show Preces every day, instead of only Wed/Fri/Ember (Feriales'
    -- own, stricter gate). Placed before the Oratio -- real order is
    -- Psalmi → Capitulum/Hymnus/Versus → Canticum → Preces → Oratio →
    -- Conclusio.
    said_ok, said = pcall occurrence.decidePreces, latin, "Feriales", preces_c, ctx
    said = said_ok and said
    if said
        -- occurrence.getPrecesFeriales reads the raw "$Kyrie"/"$Pater
        -- noster Et"/... script macros faithfully (verified against real
        -- Perl), but they're directives for the (unported) rendering-
        -- stage script engine, not prose. occurrence.previewPrecesFeriales
        -- returns the real assembled text instead, hardcoded and verified
        -- byte-for-byte against real fully-rendered Perl output (see its
        -- doc comment in occurrence.moon).
        -- The Ordinarium item is "#Preces Feriales", so that -- not a bare
        -- "Preces" -- is the heading real epubgen2 renders, with
        -- setcomment($label, 'Preces', $skipflag) appended (specials.pl
        -- ~150-153): {habentur} when they are said.
        table.insert winner_parts, "[#{occurrence.setcomment latin, ctx, _("Preces Feriales"), "Preces", 0}]\n#{occurrence.previewPrecesFeriales said}"
    else
        -- specials.pl ~150-153 calls setcomment() UNCONDITIONALLY in the
        -- Preces branch, and setcomment() always pushes its label onto
        -- @s -- so when the Preces are skipped the title is still
        -- emitted, alone, as "Preces Feriales{omittitur}" (index 1).
        -- Verified in the reference corpus: all 730 Laudes/Vespera of
        -- 2026 carry the line, 36 with {habentur} and 694 with
        -- {omittitur}; the port emitted none of the latter. A body-less
        -- section whose title ends in "{omittitur}" is already rendered
        -- by htmlizeOffice as the plain italic run epubgen2 produces.
        table.insert winner_parts, "[#{occurrence.setcomment latin, ctx, _("Preces Feriales"), "Preces", 1}]"

    orat_ok, orat_text = pcall occurrence.previewOratio, latin, c, ctx
    -- previewOratio faithfully mirrors real oratio()'s own raw output,
    -- macro references left unresolved (verified against oratio_
    -- reference.txt) -- real Perl resolves the trailing "$Per Dominum"/
    -- "$Qui tecum..." conclusion at a later rendering stage this port
    -- doesn't otherwise have; resolved here at the render call site
    -- instead (occurrence.resolveDollarMarkers, the same "$Name"
    -- convention occurrence.prayer already uses for fixed prayers).
    -- Sub unica conclusione (orationes.pl:217-223, Sancti/06-30.txt:16):
    -- at major hours (Laudes/Vespera), if the winner's Rule contains
    -- "sub unica conc" (case-insensitive), strip the winner's oration
    -- conclusion line ($Per ... or $Qui ...) before dollar-marker resolution.
    if orat_ok and orat_text and orat_text != "" and (hora == "Laudes" or hora == "Vespera") then
        rule_lower = (result.winnerRule or "")\lower!
        if rule_lower\find "sub unica conc", 1, true then
            -- orationes.pl:222, branche 196x : `$w =~ s/\$(Per|Qui) .*?\n//`
            -- UNE seule substitution, non globale, avec alternative : seule la
            -- PREMIERE ligne de conclusion disparait. Sur 2026-06-30 la section
            -- [Oratio] du vainqueur inclut deja la commemoraison
            -- (Sancti/06-30.txt : « @Sancti/01-25:Commemoratio4 »), donc le texte
            -- porte DEUX conclusions ; seule celle du vainqueur tombe.
            iPer = orat_text\find "%$Per [^\n]*"
            iQui = orat_text\find "%$Qui [^\n]*"
            cut = iPer
            cut = iQui if iQui and ((not cut) or iQui < cut)
            if cut
                fin = orat_text\find "\n", cut, true
                orat_text = fin and (orat_text\sub(1, cut - 1) .. orat_text\sub(fin + 1)) or orat_text\sub(1, cut - 1)
    orat_text = occurrence.resolveDollarMarkers latin, ctx, orat_text, 0 if orat_ok and orat_text and orat_text != ""
    if orat_ok and orat_text and orat_text != "" and orat_text\find "N%."
        winner_name = occurrence.readResolvedSection latin, result.winner, "Name", ctx
        orat_text = occurrence.replaceNdot orat_text, winner_name
    if orat_ok and orat_text and orat_text != ""
        -- Real Perl (specials/orationes.pl::oratio()) always precedes
        -- the collect itself with the fixed "℣. Dómine, exáudi
        -- oratiónem meam. ℟. Et clamor meus ad te véniat. Orémus."
        -- preamble (confirmed against real epubgen2, e.g. 2026-04-25
        -- Laudes/Vespera) -- this port previously jumped straight to
        -- the collect text, missing the preamble entirely.
        orat_text = expandDominusVobiscum latin, ctx, orat_text
        unless ruleLimitsOratio result.winnerRule
            -- oratio()'s own $precesferiales branch (specials/orationes.pl
            -- ~190-199): when the ferial Preces have just been said, the
            -- collect's preamble is NOT the "℣. Dómine, exáudi..."/"℟. Et
            -- clamor meus..." pair (that pair was already said inside the
            -- Preces) but [Dominus]'s own 5th line, the bare rubric
            -- "secunda «Domine, exaudi» omittitur" -- same substitution
            -- adjust_refs() makes for "&Dominus_vobiscum1" (horas.pl
            -- ~288-296). Verified against a fresh epubgen2 rendering of
            -- 2026-03-11 Laudes (Lenten feria, Preces feriales): its
            -- Oratio opens on that rubric, where this port printed the
            -- versicle pair.
            de = if said
                dominus = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Dominus", ctx) or ""
                ([l for l in dominus\gmatch "[^\n]+"])[5] or ""
            else
                pr "Domine exaudi"
            oremus = pr "Oremus"
            orat_pre = {}
            table.insert orat_pre, de if de and de != ""
            table.insert orat_pre, oremus if oremus and oremus != ""
            orat_text = "#{table.concat orat_pre, "\n"}\n#{orat_text}" if #orat_pre > 0
        table.insert winner_parts, "[#{occurrence.setcomment latin, ctx, _("Oratio"), "Source", (winnerSourceIndex result.winner)}]\n#{orat_text}"

    -- Real Perl (specials/orationes.pl's oratio()) renders a Tempora
    -- commemoration's own antiphon/versicle/oration INSIDE the same
    -- "Oratio" box, right after the winner's own oration -- BEFORE the
    -- separate later "Conclusio" box (Domine exaudi/Benedicamus/Fidelium
    -- animae). This block therefore must be assembled and appended to
    -- winner_parts here, ahead of Conclusio below -- verified against
    -- real epubgen2 (2026-11-30 Vespera, S. Andreæ with a commemorated
    -- Advent feria): the commemoration's antiphon "Leva, Ierúsalem..."/
    -- oration "Excita, quǽsumus..." appear before "Dómine, exáudi
    -- oratiónem meam. ... Fidélium ánimæ...", not after (this port
    -- previously appended it as its own block at the very end, after
    -- Conclusio -- backwards from the real order).
    -- Assembles ONE commemoration's own block, faithful to
    -- getcommemoratio()'s own return value (specials/orationes.pl
    -- ~732: `"!$rank[0]\nAnt. $a\n_\n$v\n_\n\$Oremus\n$o\n"`) -- an
    -- office name, its antiphon, its versicle, "Orémus." and its
    -- collect, and nothing else. The commemorated file's raw whole-hour
    -- dump (occurrence.previewHourText) is deliberately NOT part of it:
    -- feeding it in leaked the file's own unresolved "[Oratio]" section
    -- verbatim (2026-03-04 Laudes showed S. Casimir's collect with a
    -- literal "$Per Dominum" and no "Orémus.", instead of the resolved
    -- collect real epubgen2 renders).
    -- Ports delconclusio($ostr) (specials/orationes.pl ~570-579): a
    -- commemoration's collect keeps its "$Per Dominum"/"$Qui vivis"
    -- conclusion marker OUT of its own block -- oratio() strips it from
    -- every commemoration in turn and pushes only the LAST one it saw
    -- after them all (~560), so a run of commemorations ends with a
    -- single shared conclusion. Verified on real epubgen2 2026-12-04
    -- Laudes: the Advent feria's "Excita, quǽsumus..." stops at
    -- "salvári:", and only S. Barbaræ's collect (the last) carries "Per
    -- Dóminum nostrum... ℟. Amen.".
    -- Returns (text without the marker line, the marker line or nil).
    stripConclusio = (text) ->
        parts = splitAll text, "\n"
        for i = 1, #parts
            line = parts[i]
            continue unless line\sub(1, 1) == "$"
            continue if line\lower!\find "^%$oremus"
            table.remove parts, i
            while parts[i] and (parts[i] == "" or parts[i] == "_")
                table.remove parts, i
            return (rtrim table.concat parts, "\n"), line
        text, nil

    renderCommemoratio = (commemPath, commemRankText, comrank, isConcurrent, forcedInd) ->
        return nil unless commemPath and commemPath != ""

        -- getcommemoratio()'s own two early returns (specials/orationes.pl
        -- ~614-622): no commemoration is ever made of a non-privileged
        -- feria, nor -- on a II. classis or higher Sanctoral day -- of a
        -- day within an octave. Verified against real epubgen2 2026-06-18
        -- Laudes: S. Ephraem outranks "Feria V infra Hebdomadam III post
        -- Octavam Pentecostes" (rank 1) and the office commemorates only
        -- SS. Marcus and Marcellianus, never that feria.
        crank = splitAll rtrim(commemRankText or ""), ";;"
        crank3 = tonumber(crank[3]) or 0
        if crank3 < 2.1 and crank3 != 1.15
            return nil if (crank[2] or "")\find "Feria"
            return nil if ((crank[1] or "")\lower!\find "infra octav") and (result.rank or 0) >= 5 and (result.winner or "")\find "Sancti"

        comm_parts = {}

        commemExtra = (splitAll(rtrim(commemRankText or ""), ";;"))[4] or ""
        -- horascommon.pl:1492-1499: paschal Commun gets a "p" suffix
        -- when the pascal variant file exists (e.g. C2→C2p).
        -- effective_weekname, not weekname: at first Vespers
        -- concurrence() swaps @dayname, making effective_weekname
        -- the correct season indicator for the rendered office.
        -- Without this, commemorations at e.g. 2026-04-17 Laudes
        -- (Sancti/04-17.txt, "vide C2b-1") pick non-pascal C2 instead
        -- of C2p.
        commem_ct, commem_cf = occurrence.extractCommon commemExtra, comrank, VERSION, (effective_weekname\lower!\find("pasc", 1, true) != nil), latin
        -- oratio()'s "my @cvesp = (2); # assume laudes unless otherwise"
        -- default only holds outside Vespera/Completorium -- at Vespera
        -- it's unconditionally reset to "@cvesp = (1, 3); # since we're
        -- in Vespers" (specials/orationes.pl ~454) just before the loop
        -- that calls getcommemoratio($commemo, $cv, $lang) for each
        -- commemoentries candidate. The `isConcurrent` case is oratio()'s
        -- entirely separate `if ($cwinner)` block, which passes
        -- $cvespera -- NOT the winner's own vespera slot but its OPPOSITE
        -- (horascommon.pl's concurrence(): every branch that sets
        -- `$vespera = 1` pairs it with `$cvespera = 3` and vice versa),
        -- i.e. `4 - result.vespera`.
        --
        -- Verified live (2026-11-30 Vespera, S. Andreæ commemorating
        -- "Feria II infra Hebdomadam I Adventus" = Tempora/Adv1-1, an
        -- ordinary non-concurrent-office commemoration): a warn() trace
        -- on a working copy of getcommemoratio() showed ind=3 at
        -- `my $a = $w{"Ant $ind"};`. The `4 - result.vespera` half
        -- verified separately (2026-04-25, S. Marc/II. cl. keeping its
        -- own 2nd Vespers, commemorating "Dominica III Post Pascha").
        commem_ind = forcedInd or ((hora == "Vespera") and (isConcurrent and (4 - result.vespera) or 3) or 2)
        -- getcommemoratio()'s own `officestring($lang, $wday, $ind == 1)`
        -- (specials/orationes.pl ~648): every read of the COMMEMORATED
        -- file itself goes through officestring()'s monthday "$flag" when
        -- $ind == 1, shifting date.monthday() onto the following day.
        -- firstVesperaCtx() only ever changes monthdayTomorrowFlag() for
        -- `commemPath` itself, so the Commune/Psalterium fallbacks read
        -- through the same ctx below are untouched (real Perl reads those
        -- with plain setupstring(), no flag, too).
        cctx = commem_ind == 1 and occurrence.firstVesperaCtx(ctx, commemPath) or ctx
        -- getcommemoratio()'s own 1960 Vespers return (~599-606): on a
        -- I. classis day (rank >= 6), the FOLLOWING day's office (ind ==
        -- 3, i.e. first Vespers) commemorates nothing at all, unless the
        -- commemorated office is itself seasonal/privileged or I. classis
        -- (its Rank matching Adv|Quad|Passio|Epi|Corp|Nat|Cord|Asc|
        -- Dominica|;;6). Verified against a FRESH epubgen2 rendering of
        -- 2026-09-14 Vespera (first Vespers of Septem Dolorum, ;;6):
        -- "In Exaltatione Sanctæ Crucis" (Duplex majus;;4) is NOT
        -- commemorated, where this port commemorated it.
        if hora == "Vespera" and commem_ind == 3 and (result.rank or 0) >= 6
            rank_text = rtrim(commemRankText or "")
            rank_lower = rank_text\lower!
            privileged = false
            for word in *{"adv", "quad", "passio", "epi", "corp", "nat", "cord", "asc", "dominica"}
                privileged = true if rank_lower\find word, 1, true
            return nil unless privileged or rank_text\find ";;6"

        -- The commemorated office's own Rule/dayname0 must travel with
        -- it: getcommemoratio() reads `$w{Oratio}` from the COMMEMORATED
        -- file and, when it has none, honours that file's own "Oratio
        -- Dominica" directive (~658-666, `$wday =~ s/\-[0-9]/-0/`) to
        -- borrow its week's Sunday collect. Passing the day's own
        -- winner Rule (or none at all, as this port did before) left
        -- every "Oratio Dominica" ferial commemoration with no collect
        -- whatsoever -- 2026-12-04 Laudes/Vespera showed the Advent
        -- feria's antiphon alone, missing both the versicle and
        -- "Excita, quǽsumus, Dómine, poténtiam tuam".
        commem_rule = occurrence.readResolvedSection(latin, commemPath, "Rule", cctx) or ""
        commem_dayname0 = commemPath\match "([^/]+)%-%d+$"
        commem_c = { winnerPath: commemPath, communeType: commem_ct, communeFile: commem_cf, version: VERSION, followVide: true, :hora, vespera: commem_ind, :day, :month, :year, :dayofweek, rank: comrank, winnerRule: commem_rule, dayname0: commem_dayname0 }

        -- getcommemoratio()'s own Ant/Versum preamble (specials/
        -- orationes.pl ~582-716): the SAME "Ant <ind>"/"Versum <ind>"
        -- (with the same "4-ind" fallback) lookup already ported as
        -- occurrence.previewCanticleAntiphon/previewVersum -- just aimed
        -- at the commemorated file. Verified against real epubgen2
        -- (2026-11-11, S. Mennæ): "Ant. Qui odit * ánimam suam..."/"V.
        -- Iustus ut palma florébit." come straight from Commune/C2.txt's
        -- own "[Ant 2]"/"[Versum 2]".
        commem_ant_ok, commem_ant = pcall occurrence.previewCanticleAntiphon, latin, commem_ind, commem_c, cctx
        -- getcommemoratio()'s own antiphon fallback (specials/orationes.pl
        -- ~679-682) runs `$w{'Ant ' . (4 - $ind)}` whenever "Ant $ind" is
        -- absent, with no lower bound on $ind. occurrence.
        -- previewCanticleAntiphon guards that fallback with `ind > 1`
        -- (right for its OTHER caller, the winner's own canticle
        -- antiphon), so ind == 1 never reached "Ant 3" here: at Vespers a
        -- commemorated Sunday whose file carries only [Ant 3] (e.g.
        -- Tempora/Pent12-0) lost its antiphon and, with it -- Perl bails
        -- out when there is no antiphon at all -- its whole commemoration
        -- block. Verified against real epubgen2 2026-08-15 Vespera, which
        -- commemorates "Dominica XII Post Pentecosten III. Augusti" with
        -- "Ant. Omnis sapiéntia a Dómino Deo est...".
        unless commem_ant_ok and commem_ant and commem_ant != ""
            commem_ant_ok, commem_ant = pcall occurrence.previewCanticleAntiphon, latin, 4 - commem_ind, commem_c, cctx if commem_ind == 1
        commem_vers_ok, commem_vers = pcall occurrence.previewVersum, latin, commem_ind, commem_c, cctx
        -- getcommemoratio()'s own last resort for the versicle
        -- (`|| getfrompsalterium('Versum', $ind, $lang)`, ~725): the
        -- season's generic Major-Special versicle. Without it an Advent
        -- feria commemoration (no "Versum N" in either Tempora/Adv1-5 or
        -- Tempora/Adv1-0) silently lost its "℣. Vox clamántis in
        -- desérto..." entirely.
        unless commem_vers_ok and commem_vers and commem_vers != ""
            -- getfrompsalterium() (specials.pl:634-648) prefixe ses clefs
            -- par gettempora('getfrompsalterium major'), qui lit le
            -- @dayname GLOBAL, c'est-a-dire la saison DU JOUR, et non le
            -- nom de l'office commemore. Passer commem_dayname0 ici
            -- faisait retomber la recherche sur la clef « Feria », d'ou le
            -- verset ordinaire « Vespertina oratio ascendat ad te,
            -- Domine. » la ou la reference lit « [Pasch Versum 3] » de
            -- Psalterium/Special/Major Special.txt:1617, « Mane nobiscum,
            -- Domine, alleluia. » (verifie au 2026-04-25 Vespera,
            -- commemoraison du Dominica III Post Pascha).
            commem_vers_ok, commem_vers = pcall occurrence.previewPsalteriumVersum, latin, commem_ind, cctx, weekname, commem_dayname0, dayofweek, day, VERSION
        return nil unless commem_ant_ok and commem_ant and commem_ant != ""
        commem_ant = occurrence.replaceNdot commem_ant, (occurrence.readResolvedSection latin, commemPath, "Name", cctx) if commem_ant\find "N%."
        -- orationes.pl ~697-711: the Commemoratio's own antiphon override
        -- for Advent feria days during the "O" Antiphon season (17-23
        -- December).  When the commemorated office is a Tempora (ferial),
        -- the normal antiphon from the office file is REPLACED with the
        -- great "O" antiphon (Vespera) or its Laudes variant (days 21/23
        -- only), exactly as the winner's own canticle antiphon is
        -- overridden above.  Without this, a Sanctoral feast
        -- commemorating a December feria gets the feria's own [Ant 2]
        -- instead (e.g. 2026-12-21 S. Thomas: "Dicit Dóminus:
        -- Pœniténtiam ágite..." instead of "O Óriens..." at Vespers,
        -- and "Dicit Dóminus: Pœniténtiam ágite..." instead of "Nolíte
        -- timére; quinta enim die..." at Laudes -- both wrong).
        if (commemPath or "")\lower!\find("tempora", 1, true) and month == 12 and
                ((hora == "Vespera" and day >= 17 and day <= 23) or
                 (hora == "Laudes" and (day == 21 or day == 23)))
            key = if hora == "Vespera" then "Adv Ant #{day}" else "Adv Ant #{day}L"
            oa = occurrence.readResolvedSection latin, "Psalterium/Special/Major Special", key, cctx
            commem_ant = oa if oa and oa != ""
        -- getcommemoratio()'s own `$a =~ s/\s*\*\s*/ /` (specials/
        -- orationes.pl ~731, non-Monastic only): a commemoration's
        -- antiphon is printed whole, without the intonation asterisk.
        commem_ant = commem_ant\gsub "%s*%*%s*", " "
        -- postprocess_ant (horas.pl:614-621) et postprocess_vr (~625) :
        -- en temps pascal, l'antienne de la commémoraison et son couple
        -- verset/répons reçoivent l'alléluia. Le test alleluia_required
        -- porte sur $dayname[0], variable GLOBALE, donc sur la saison DU
        -- JOUR et non sur celle de l'office commémoré.
        if occurrence.alleluiaRequired weekname, ""
            commem_ant = occurrence.ensureSingleAlleluia commem_ant
            commem_vers = occurrence.postprocessVr commem_vers, weekname, "" if commem_vers_ok and commem_vers and commem_vers != ""
        table.insert comm_parts, "Ant. #{commem_ant}"
        table.insert comm_parts, commem_vers if commem_vers_ok and commem_vers and commem_vers != ""

        commem_orat_ok, commem_orat_text = pcall occurrence.previewOratio, latin, commem_c, cctx
        return nil unless commem_orat_ok and commem_orat_text and commem_orat_text != ""
        commem_orat_text, commem_conclusio = stripConclusio commem_orat_text
        commem_orat_text = occurrence.resolveDollarMarkers latin, cctx, commem_orat_text, 0
        if commem_orat_text and commem_orat_text\find "N%."
            commem_orat_text = occurrence.replaceNdot commem_orat_text, (occurrence.readResolvedSection latin, commemPath, "Name", cctx)
        return nil unless commem_orat_text and commem_orat_text != ""
        commem_oremus = pr "Oremus"
        table.insert comm_parts, commem_oremus if commem_oremus and commem_oremus != ""
        -- Pas de titre de section ici : getcommemoratio()
        -- (specials/orationes.pl ~732) renvoie
        -- `"!$rank[0]\nAnt. $a\n_\n$v\n_\n\$Oremus\n$o\n"`, l'oraison
        -- commémorée suit directement l'« Orémus. » dans la même boîte
        -- Oratio. Le marqueur « [Oratio] » que ce port émettait était
        -- rendu en titre de section surnuméraire.
        table.insert comm_parts, commem_orat_text

        -- Render the commemoration's own inline title with the `!`
        -- prefix (htmlizeLine -> `<span class="ri">`, red italic) rather
        -- than the "--- title ---" hour-heading marker -- that marker is
        -- htmlizeOffice's canonical-hour signal and made it treat the
        -- commemoration as a new hour mid-office (forced page break, the
        -- antiphon promoted to a red day_title). Real epubgen2 renders
        -- the commemoration inline, inside the Oratio box (verified
        -- 2026-09-08 Laudes: `<span class="ri">Commemoratio S. Hadriani
        -- Martyris</span><br/><span class="ri">Ant.</span> Qui odit...`).
        "!#{T(_("Commemoratio %1"), officeName commemRankText, commemPath)}\n#{table.concat(comm_parts, "\n\n")}", commem_conclusio

    -- oratio() renders EVERY entry of @commemoentries, not just the one
    -- occurrence() happened to leave in $commemoratio (specials/
    -- orationes.pl ~406-414, `foreach my $commemo (@centries)`). This
    -- port models the first entry as `result.commemoratio` (with its own
    -- concurrence gating); the remaining entries are rendered here in
    -- the same order, each filtered by concurrence()'s own "Simplex end
    -- after None" Vespers rank limit. Both target dates were missing
    -- exactly one such extra commemoration: S. Barbaræ (Sancti/12-04o)
    -- on 2026-12-04 Laudes, S. Lucii (Sancti/03-04cc) on 2026-03-04
    -- Laudes -- both correctly absent at those days' Vespers, where the
    -- rank limit drops them.
    commem_blocks, commem_conclusio, commem_concls = {}, nil, {}

    -- oratio()'s `@cvesp = (1, 3)` loop, its `$cv == 1` leg (specials/
    -- orationes.pl ~458-462, `my @centries = $cv == 1 ?
    -- @ccommemoentries : @commemoentries`): at Vespers the FOLLOWING
    -- day's own commemorations are rendered too, each with $ind == 1 --
    -- which is also what makes officestring() read them with its
    -- monthday "$flag" set (see occurrence.firstVesperaCtx).
    --
    -- Under 1960 concurrence()'s own filter leaves only Sundays here
    -- (occurrence.commemorationKeptAtFirstVespers), and oratio() sorts
    -- them ahead of today's own commemorations ($key = 7000, i.e. the
    -- lowest 10000-$key of all), hence they are emitted first.
    --
    -- The gap this closes: 2026-10-31 Vespera (1st Vespers of Omnium
    -- Sanctorum) must commemorate "Dominica XXIII Post Pentecosten I.
    -- Novembris" with the antiphon "Vidi Dóminum sedéntem super sólium
    -- excélsum..." -- which lives in Tempora/111-0.txt, the November
    -- scripture series officestring() folds into Tempora/Pent23-0 only
    -- when that "$flag" shifts monthday() onto 1 November.
    if hora == "Vespera"
        for entry in *(result.ccommemoentries or {})
            ectx = occurrence.firstVesperaCtx ctx, entry
            entry_rank_text = rtrim(occurrence.readResolvedSection(latin, entry, "Rank", ectx) or "")
            suffix = occurrence.monthdayNameSuffix latin, entry, ectx
            if suffix != ""
                f = splitAll entry_rank_text, ";;"
                f[1] = (f[1] or "") .. suffix
                entry_rank_text = table.concat f, ";;"
            entry_rank = tonumber((splitAll entry_rank_text, ";;")[3]) or 0
            block, concl = renderCommemoratio entry, entry_rank_text, entry_rank, false, 1
            if block
                table.insert commem_blocks, block
                commem_concls[#commem_blocks] = concl

    if result.commemoratio and result.commemoratio != "" and not result.commemorationHiddenAtVespers
        block, concl = renderCommemoratio result.commemoratio, result.commemoratioRankText, result.comrank, result.commemoratioIsConcurrentOffice
        if block
            table.insert commem_blocks, block
            commem_concls[#commem_blocks] = concl

    -- Guard: this port models @commemoentries' first slot through
    -- `result.commemoratio` alone, so the array is only trustworthy once
    -- occurrence() actually settled on a commemoration. On the days it
    -- concluded "none at all" (`commemoratio == ""`) the leftover entries
    -- are stale -- real epubgen2 shows no commemoration whatsoever on
    -- 2026-01-11, 2026-05-31, 2026-06-28 and 2026-12-24, all of which
    -- still carry a candidate here.
    is_vespers = hora == "Vespera" or hora == "Completorium"
    winner_rank2 = tonumber((splitAll rtrim(result.winnerRankText or ""), ";;")[3]) or 0
    winner_rank_lower = (result.winnerRankText or "")\lower!
    limit1960 = winner_rank2 >= 5 or (winner_rank_lower\find("feria", 1, true) and winner_rank2 >= 4)
    unless limit1960
        for entry in *((result.commemoratio != "" and result.commemoentries) or {})
            continue if entry == result.commemoratio
            continue if is_vespers and not occurrence.commemorationKeptAtVespers latin, ctx, entry, result.wrank0, result.rank
            entry_rank_text = occurrence.readResolvedSection(latin, entry, "Rank", ctx) or ""
            entry_rank = tonumber((splitAll rtrim(entry_rank_text), ";;")[3]) or 0
            block, concl = renderCommemoratio entry, entry_rank_text, entry_rank, false
            if block
                table.insert commem_blocks, block
                commem_concls[#commem_blocks] = concl

    -- "Under the 1960 rubrics, on II. cl and higher days, allow at most
    -- one commemoration" (specials/orationes.pl ~533-543). `$rank[2]` is
    -- the winner's own Rank field, not the precedence-adjusted $rank; the
    -- `$dayname[1] =~ /Feria/i` half of the OR is approximated here with
    -- the day's own Temporal office name (this port keeps no @dayname[1]).
    if #commem_blocks > 1 and (winner_rank2 >= 5 or ((result.trank0 or "")\find("Feria", 1, true) and winner_rank2 >= 4))
        commem_blocks = { commem_blocks[1] }
        commem_concls = { commem_concls[1] }

    -- La conclusion collée au bloc survivant doit être LA SIENNE : quand
    -- la règle de 1960 ci-dessus ne garde que le premier bloc, la
    -- conclusion du dernier bloc supprimé ne doit pas lui être collée
    -- (2026-12-26 Vêpres : « Qui tecum » attendu, « Per eundem » obtenu).
    commem_conclusio = nil
    for i = #commem_blocks, 1, -1
        if commem_concls[i]
            commem_conclusio = commem_concls[i]
            break

    if #commem_blocks > 0 and commem_conclusio
        last = commem_blocks[#commem_blocks]
        commem_blocks[#commem_blocks] = "#{last}\n\n#{occurrence.resolveDollarMarkers latin, ctx, commem_conclusio, 0}"
    for block in *commem_blocks
        table.insert winner_parts, block

    -- Litaniæ Maiores (S. Marci, 25 April): specials.pl ~335-368 --
    -- see occurrence.LITANIAE_MAIORES_TEXT's own doc comment. When
    -- triggered, real Perl's Conclusio keeps ONLY "$Domine exaudi" +
    -- "&Benedicamus_Domino" (no "Fidelium animae" -- that versicle is
    -- already the litany's own closing line) and then appends the
    -- litany as its own titled block, immediately after.
    litania_triggered = occurrence.litaniaeMaioresTriggered hora, month, result.winnerRule, result.commemoratioRule, result.scripturaRule, day, dayofweek, weekname

    -- Conclusio: V./R. Domine exaudi (Dominus vobiscum's own 3rd/4th
    -- lines), Benedicamus Domino, Fidelium animae -- fixed universal
    -- text (Psalterium/Common/Prayers.txt), same convention already
    -- used by buildCompletoriumPreview/buildLittleHourPreview's own
    -- Conclusio.
    -- La Rule du Triduum (Quad6-4/5/6, "Omit ... Conclusion ...",
    -- specials.pl ~85) supprime la Conclusio entière, y compris sa
    -- forme "specialis".
    -- Quand la Rule omet la Conclusio, specials.pl ~85-105 passe par le
    -- chemin generique "Omit this section" : $skipflag=1, puis
    -- setcomment($label, 'Preces', 1) -- donc le titre est tout de meme
    -- emis seul, "Conclusio{omittitur}". Verifie sur le corpus de
    -- reference 2026-04-02/03/04 (Triduum) a Matutinum, Laudes, Vespera
    -- et aux petites heures ; seule Prima l'emettait dans ce port.
    if occurrence.ruleOmits result.winnerRule, "conclusio", hora
        table.insert winner_parts, "[#{_("Conclusio")}{omittitur}]"
    else
        spec_con = specialConclusio latin, ctx, result
        if spec_con
            table.insert winner_parts, "[#{_("Conclusio")}]\n#{spec_con}"
        else
            con = {}
            de = pr "Domine exaudi"
            table.insert con, de if de and de != ""
            bene = pr "Benedicamus Domino"
            -- Benedicamus_Domino() (horasscripts.pl:160-183) doubles the
            -- alleluia during the Paschal octave and at the last Vespers
            -- before Septuagesima -- see occurrence.benedicamusAlleluia.
            -- effective_weekname, not weekname: at first Vespers the
            -- season is the following day's (concurrence() swaps
            -- @dayname), which is the Septuagesima_vesp() `vespera == 1`
            -- branch. The `vespera == 3` branch fires when Septuagesima
            -- is merely commemorated at a I class saint's Vespers, e.g.
            -- 2008-01-19 (S. Melanii, commemoratio Tempora/Quadp1-0),
            -- where effective_weekname is "Epi1" and only the
            -- commemoratio reveals the Septuagesima concurrence.
            if bene and bene != ""
                bene = occurrence.benedicamusAlleluia bene, effective_weekname, dayofweek, hora, (pr "Alleluia Duplex"), result.commemoratio, result.vespera
            table.insert con, bene if bene and bene != ""
            unless litania_triggered
                fid = pr "Fidelium animae"
                table.insert con, fid if fid and fid != ""
            table.insert winner_parts, "[#{_("Conclusio")}]\n#{table.concat con, "\n"}" if #con > 0

    if litania_triggered
        table.insert winner_parts, "[#{_("Litaniæ")}]\n#{occurrence.previewLitaniaeMaiores!}"

    if #winner_parts > 0
        table.insert lines, table.concat winner_parts, "\n\n"
    else
        winner_ok, winner_text = pcall occurrence.previewHourText, latin, result.winner, ctx
        table.insert lines, winner_text if winner_ok and winner_text and winner_text != ""

    table.concat lines, "\n"

-- Completorium (Complies), Roman 1960/1962. Unlike Laudes/Vespera this
-- hour is almost entirely fixed: its framing (incipit blessing, examen/
-- Confiteor block, V. Deus in adjutorium, Oratio "Visita", Conclusio, and
-- the closing Antiphona finalis B.M.V. with a seasonal Marian antiphon)
-- are universal texts, and even its Oratio never comes from a proper --
-- so buildCompletoriumPreview assembles those from fixed, verified data
-- sections (Psalterium/Common/Prayers.txt) rather than through the
-- proper/Commune machinery, which only still feeds the day's psalm/
-- antiphon, Office Hymn, and Capitulum (each with a seasonal fallback).
--
-- c: the winner context (as buildOfficePreview's), so the day's hymn/
-- capitulum can be resolved proper-first.
buildCompletoriumPreview = (latin, result, weekname, dayofweek, day, month, year) ->
    -- divinumofficium's psalm "[N]" counter ($psalmnum1/
    -- $psalmnum2, officium.pl:183-184 -- reset once per page = once
    -- per hour here, matching the epubgen2 corpus where Matutinum runs
    -- [1..9], Laudes restarts [1..5], Prima [1..3], etc.).
    occurrence.psalm_counter = 0
    -- winnerPath/vespera: see buildOfficePreview's own ctx construction
    -- (monthdayTomorrowFlag's doc comment) -- Completorium shares the same
    -- concurrence()-decided winner/vespera as Vespera for the same day.
    -- Same @dayname = @tomorrowname override (horascommon.pl ~1082) as
    -- Laudes/Vespera: when winnerIsTomorrow is true (1st Vespers /
    -- Completorium of a higher-ranked next day), every seasonal fallback
    -- (hymn, capitulum, Alleluia versicle, Marian antiphon, etc.) must
    -- see the TOMORROW's weekname — not today's. Confirmed live:
    -- 2026-01-31 Completorium: today's weekname is "Epi3" but
    -- tomorrowWeekname is "Quadp1"; Perl's Alleluia() sees "Quadp1"
    -- and correctly selects "Laus tibi" (the port previously showed
    -- "Allelúia" by using today's "Epi3" instead).
    effective_weekname = result.winnerIsTomorrow and result.tomorrowWeekname or weekname
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, dayname0: effective_weekname, hora: "Completorium", missa: false, winnerPath: result.winner, vespera: result.vespera }
    winner_name = officeName result.winnerRankText, result.winner
    lines = { hourTitle latin, ctx, result, winner_name }
    tempora_line = temporaLine latin, ctx, result
    table.insert lines, tempora_line if tempora_line
    table.insert lines, ""

    c = {
        winnerPath: result.winner
        communeType: result.communeType, communeFile: result.communeFile
        version: VERSION, followVide: true
        hora: "Completorium", :day, :month, :year
        -- Voir ci-dessus lignes 1955-1967 : concurrence() permute @dayname
        -- (horascommon.pl ~1082) pour Complies, donc la saison vue doit
        -- être celle du lendemain quand winnerIsTomorrow est vrai.
        -- Même logique que pour ctx à la ligne 1967.
        dayname0: effective_weekname, :dayofweek
        rank: result.rank, winnerRule: result.winnerRule
        winnerName: result.winnerName or result.winner
        winnerRankText: result.winnerRankText
    }
    pr = (name) -> occurrence.prayer latin, ctx, name

    -- "Completorium singulare" (Sacred Triduum / Office of the Dead):
    -- real specials()'s early return (specials.pl ~35: `if (!$special &&
    -- exists($w{"Special Completorium"})) { return loadspecial(...); }`)
    -- replaces the ENTIRE hour with the winner's own "[Special
    -- Completorium]" section BEFORE any of the normal Incipit/Lectio
    -- brevis/Psalmi/etc. assembly below ever runs -- not an addition to
    -- it. Verified against real epubgen2 (2026-04-03, Good Friday): the
    -- heading itself is "Completorium singulare" (not "Incipit"), and
    -- the body starts directly with the Confiteor -- no Incipit
    -- blessing at all.
    special_ok, special_text = pcall occurrence.previewSpecialCompletorium, latin, ctx, result.winner
    if special_ok and special_text and special_text != ""
        -- No wrapper title: the section's own first line already IS the
        -- rubric, "!Completorium singulare" (Tempora/Quad6-4.txt:210),
        -- and adding a section heading of the same name printed it
        -- twice -- 2026-04-02/03/04 Completorium.
        table.insert lines, special_text
        return table.concat lines, "\n"

    parts = {}

    -- 1. Incipit blessing. "[benedictio Completorium]" (Psalterium/
    -- Common/Prayers.txt) chains "[Jube domne]" + "[Benedictio
    -- Completorium_]" -- neither carries a trailing "R. Amen.", but real
    -- rendering always shows one after this blessing (verified against
    -- epubgen2 2026-02-01); appended here since resolveDollarMarkers/
    -- readResolvedSection only resolve what the data itself contains.
    jube = pr "benedictio Completorium"
    jube = "#{jube}\nR. Amen." if jube and jube != "" and not jube\find "R%.%s*Amen%.%s*$"
    table.insert parts, "[#{_("Incipit")}]\n#{jube or "Jube, Dómine, benedícere.\nBenedictio. Noctem quiétam et finem perféctum concédat nobis Dóminus omnípotens.\nR. Amen."}"

    -- 2. Lectio brevis block: the real short reading (1 Pet 5:8-9, "Tu
    -- autem" closing) first, then the Adjutorium/Confiteor sequence --
    -- matching real epubgen2's own order (Incipit -> Lectio brevis ->
    -- Psalmi), not appended later under "Capitulum" (see
    -- occurrence.previewCompletoriumLectioBrevis's own doc comment).
    lectio = {}
    lec_ok, lec = pcall occurrence.previewCompletoriumLectioBrevis, latin, ctx
    table.insert lectio, lec if lec_ok and lec and lec != ""
    -- "examen" is a RUBRIC, not a prayer: Ordinarium/Completorium.txt
    -- line 8 reads "(rubrica 196) $rubrica examen", and webdia.pl ~1114
    -- routes the "$rubrica " sigil to rubric() (Rubricae.txt), never to
    -- prayer() (Prayers.txt). Looked up in Prayers.txt it resolved to
    -- nothing and the line "Examen conscientiae vel «Pater Noster» totum
    -- secreto." was missing from 361 of the year's 365 Complines --
    -- real epubgen2 puts it exactly here, between "R. Qui fecit caelum
    -- et terram." and "Pater noster...".
    for name in *{ "Adjutorium nostrum", "$rubrica examen", "Pater noster", "Confiteor", "Misereatur", "Indulgentiam", "Converte nos", "Deus in adjutorium" }
        rub = name\match "^%$rubrica (.+)$"
        t = if rub
            occurrence.rubric latin, ctx, rub
        else
            pr name
        table.insert lectio, t if t and t != ""
    -- The "Allelúia."/"Laus tibi, Dómine, Rex ætérnæ glóriæ." closing
    -- versicle of the Deus in adjutorium sequence: Prayers.txt's own
    -- "[Alleluia]" block carries BOTH fixed lines, and real rendering
    -- shows only one, chosen by season ("Allelúia." outside
    -- Septuagesima-Lent, "Laus tibi..." during it -- confirmed against
    -- epubgen2 2026-09-05 vs 2026-03-04 Completorium). Every other
    -- hour picks via occurrence.previewAlleluiaVersicle, but this
    -- block was naively inserting the whole raw section -- both lines,
    -- unconditionally. Same seasonal pick here.
    alle = occurrence.previewAlleluiaVersicle latin, ctx, effective_weekname
    table.insert lectio, alle if alle and alle != ""
    table.insert parts, "[#{_("Lectio brevis")}]\n#{table.concat lectio, "\n"}" if #lectio > 0

    -- 3. Psalmody
    communeRule = ""
    if result.communeFile and result.communeFile != ""
        communeRule = (occurrence.readResolvedSection latin, (result.communeFile\gsub "%.txt$", ""), "Rule", ctx) or ""
    psal_opts = {
        rank: result.rank, winnerRule: result.winnerRule, communeRule: communeRule
        winnerPath: result.winner, winnerName: result.winnerName or result.winner
        winnerRankText: result.winnerRankText, laudes: result.laudesScheme
        :day, communeType: result.communeType, communeFile: result.communeFile
    }
    psal_ok, psal, psal_src, psal_feastflag = pcall occurrence.previewMinorPsalmody, latin, ctx, "Completorium", dayofweek, effective_weekname, psal_opts
    if psal_ok and psal and psal != ""
        -- psalmi_minor()'s own setcomment (specials/psalmi.pl ~242-259):
        -- no prefix in the ordinary case; the "Psalmi Dominica" feast case
        -- prefixes translate('Psalmi Dominica, antiphonae').
        psal_prefix = psal_feastflag and "#{occurrence.translateTerm latin, ctx, "Psalmi Dominica, antiphonae"} " or nil
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix}]\n#{psal}"

    -- 4. Office Hymn (Rule-omitted during e.g. the Easter octave, same
    -- convention as the other hours -- "Hymnus{omittitur}" verified
    -- against real epubgen2 output, 2026-04-10 Completorium).
    unless occurrence.ruleOmits result.winnerRule, "hymnus", "Completorium"
        hymn_ok, hymn = pcall occurrence.previewMinorHourHymn, latin, ctx, "Completorium", weekname
        table.insert parts, "[#{_("Hymnus")}]\n#{occurrence.stripHymnStar hymn}" if hymn_ok and hymn and hymn != ""
    else
        table.insert parts, "[#{_("Hymnus")}{omittitur}]"

    -- 5. Capitulum + short responsory + versum.
    -- specials.pl (~58-77): for Completorium specifically (non-Dominican
    -- rite), a "Capitulum Versum 2" Rule directive means "the verse
    -- appears later and is handled separately" -- the whole Capitulum/
    -- Responsorium/Versus block is skipped with NO replacement at all
    -- (unlike Laudes/Vespera's own "Capitulum Versum 2", which DOES show
    -- a "Versus (In loco Capituli)" block). The "verse handled
    -- separately" is the Nunc dimittis closing-antiphon override, point
    -- 6 below. Verified against real epubgen2 2026-04-12: nothing at all
    -- appears between "Hymnus{omittitur}" and "Canticum: Nunc dimittis".
    cv2 = ((result.winnerRule or "")\lower!)\find "capitulum versum 2", 1, true
    unless cv2
        cap_parts = {}
        cap_ok, cap = pcall occurrence.previewMinorHourCapitulum, latin, ctx, "Completorium", weekname, dayofweek
        -- Same "$Deo gratias" trailing macro as Laudes/Vespera's own Capitulum
        -- (Commune/C5.txt's "[Capitulum Sexta]"/"[Capitulum Nona]", etc.) --
        -- resolved here, else silently stripped by htmlizeLine instead of
        -- showing "R. Deo grátias.".
        cap = occurrence.resolveDollarMarkers latin, ctx, cap, 0 if cap_ok and cap and cap != ""
        table.insert cap_parts, cap if cap_ok and cap and cap != ""
        resp_ok, resp = pcall occurrence.previewMinorHourResponsory, latin, ctx, "Completorium", weekname, c
        table.insert cap_parts, resp if resp_ok and resp and resp != ""
        -- Completorium: minor_reponsory() appends the fixed "[Versum 4]"
        -- ("Custódi nos...") to the In manus short responsory.
        v4 = occurrence.readResolvedSection latin, "Psalterium/Special/Minor Special", "Versum 4", ctx
        -- postprocess_short_resp()'s own "V/R following short responsory"
        -- branch (horas.pl ~721-724) gives this pair a single Paschaltide
        -- alleluia -- same effect as postprocess_vr() elsewhere.
        v4 = occurrence.postprocessVr v4, ctx.dayname0, ctx.votive if v4 and v4 != ""
        table.insert cap_parts, v4 if v4 and v4 != ""
        -- Ordinarium/Minor.txt & Completorium.txt: "#Capitulum Responsorium
        -- Versus" is the default title (the "(sed rubrica monastica) #Capitulum
        -- Versus" override never applies to our non-monastic target) --
        -- confirmed against Ordinarium/Prima.txt's identical, already-correct
        -- title below.
        table.insert parts, "[#{_("Capitulum Responsorium Versus")}]\n#{table.concat cap_parts, "\n"}" if #cap_parts > 0

    -- 6. Canticum Nunc dimittis (opening/closing antiphon possibly
    -- distinct -- see occurrence.previewMinorHourCanticleAntiphon's own
    -- doc comment).
    cant_ant = occurrence.previewMinorHourCanticleAntiphon latin, c, ctx, weekname, result.vespera
    nunc = occurrence.previewPsalmNuncDimittis latin, ctx
    cant = {}
    opening = cant_ant and cant_ant.opening
    closing = (cant_ant and cant_ant.closing) or opening
    table.insert cant, "Ant. " .. opening if opening and opening != ""
    table.insert cant, nunc if nunc and nunc != ""
    -- La reprise de l'antienne perd son astérisque : specials/psalmi.pl:676,
    -- `$lastant = ($ant =~ s/\* //r)` -- astérisque + une espace, première
    -- occurrence seulement. Même règle que la reprise du Benedictus/Magnificat.
    --
    -- Mais SEULEMENT quand il s'agit bien d'une reprise : `$lastant` est
    -- l'antienne d'ouverture, et quand la section [Ant 4<vespera>] en
    -- fournit une SECONDE, distincte, celle-ci n'est pas une reprise et
    -- garde son astérisque -- 2026-04-05/06 &c. Completorium, où
    -- l'ouverture est « Allelúia, allelúia, allelúia, allelúia. » et la
    -- clôture « Hæc dies * quam fecit Dóminus… » (7 pages).
    closing_text = (closing == opening) and (closing\gsub "%* ", "", 1) or closing
    table.insert cant, "Ant. " .. closing_text if closing and closing != ""
    table.insert parts, "[#{_("Canticum: Nunc dimittis")}]\n#{table.concat cant, "\n"}" if #cant > 0

    -- 7. Oratio (fixed: Visita) -- 1960 bare flow, no Kyrie/Pater/litany.
    -- The &Dominus_vobiscum script macro (horasscripts.pl ~110-126:
    -- "returns the text of the 'Domine exaudi' for non priests") resolves
    -- to the "[Dominus]" prayer's 3rd/4th lines ("V. Dómine, exáudi
    -- oratiónem meam. R. Et clamor meus ad te véniat.") whenever `$priest`
    -- is false -- which this port, generating a page for private/lay
    -- reading, always is; the 1st/2nd-line "Dóminus vobíscum" form is
    -- priest-only and never applies here. Confirmed against real
    -- epubgen2 (2026-09-03 Completorium Oratio/Conclusio both open
    -- "℣. Dómine, exáudi oratiónem meam.") -- this port's previous claim
    -- that "Dóminus vobíscum" was the "fixed, verified universal text"
    -- here was wrong.
    oratio = {}
    de = pr "Domine exaudi"
    table.insert oratio, de if de and de != ""
    for name in *{ "Oremus", "oratio_Visita", "Per Dominum" }
        t = pr name
        table.insert oratio, t if t and t != ""
    table.insert parts, "[Oratio]\n#{table.concat oratio, "\n"}" if #oratio > 0

    -- 8. Conclusio
    spec_con = specialConclusio latin, ctx, result
    if spec_con
        table.insert parts, "[#{_("Conclusio")}]\n#{spec_con}"
    else
        con = {}
        de2 = pr "Domine exaudi"
        table.insert con, de2 if de2 and de2 != ""
        for name in *{ "Benedicamus Domino", "benedictio Completorium Final", "Amen" }
            t = pr name
            table.insert con, t if t and t != ""
        table.insert parts, "[#{_("Conclusio")}]\n#{table.concat con, "\n"}" if #con > 0

    -- 9. Antiphona finalis B.M.V. + Divinum auxilium
    -- When concurrence applies (1st Vespers of a higher-rank next day),
    -- use the effective (tomorrow) weekname for the Marian antiphon,
    -- matching Perl's @dayname = @tomorrowname override in horascommon.pl
    -- (effective_weekname already holds that choice, see above).
    marian = occurrence.previewMarianAntiphon latin, ctx, day, month, year, effective_weekname
    finales = {}
    -- Verified against real epubgen2 output: unlike Martyrologium/Lectio
    -- brevis below (whose titles are the plain Ordinarium.txt text with no
    -- suffix), this one genuinely does render as "Antiphona finalis
    -- B.M.V." literally -- kept as-is (this was a false correction
    -- attempt, reverted after checking the real HTML instead of assuming
    -- from the raw Ordinarium/Completorium.txt "#Antiphona finalis" line
    -- alone).
    table.insert finales, "[#{_("Antiphona finalis B.M.V.")}]"
    table.insert finales, marian if marian and marian != ""
    -- Divinum_auxilium (horasscripts.pl ~669-676): the raw 2-line
    -- [Divinum auxilium] prayer text gets its own V./R. dynamically
    -- prefixed here rather than carried in the data -- second-to-last
    -- line -> "V. ...", last line -> "R. ..." with, for the Roman (non-
    -- Monastic) rite, the response CONTRACTED from "Et cum frátribus
    -- nostris abséntibus. Amen." down to just "R. Amen." (`s/.*\. //`,
    -- greedy up through the final ". ") -- verified against real
    -- epubgen2 output (2026-07-07 Completorium: "R. Amen.", not the full
    -- sentence).
    div = pr "Divinum auxilium"
    if div and div != ""
        div_lines = splitAll div, "\n"
        n = #div_lines
        if n >= 2
            div_lines[n - 1] = "V. #{div_lines[n - 1]}"
            div_lines[n] = div_lines[n]\gsub "^.*%. ", ""
            div_lines[n] = "R. #{div_lines[n]}"
            div = table.concat div_lines, "\n"
    table.insert finales, div if div and div != ""
    table.insert parts, table.concat(finales, "\n") if #finales > 1

    table.insert lines, table.concat(parts, "\n\n") if #parts > 0
    table.concat lines, "\n"

-- The three little hours Tertia/Sexta/Nona (Roman 1960/1962) share a single
-- structure, per Ordinarium/Minor.txt: Incipit (V. Deus in adjutorium +
-- R. + Alleluia), Hymnus, Psalmi (one antiphon + three partial psalms),
-- Capitulum + short Responsorium + Versiculus, the proper Oratio, and a
-- fixed Conclusio (Domine exaudi + Benedicámus + Fidelium ánimae).
-- The 1960 rubrics suppress the ferial Preces and the "Pater noster" post,
-- so neither is emitted. The Oratio — unlike Compline's fixed "Visita" —
-- comes from the day's proper/Commune collect (previewOratio).
buildLittleHourPreview = (latin, result, weekname, dayofweek, day, month, year, hora) ->
    -- divinumofficium's psalm "[N]" counter ($psalmnum1/
    -- $psalmnum2, officium.pl:183-184 -- reset once per page = once
    -- per hour here, matching the epubgen2 corpus where Matutinum runs
    -- [1..9], Laudes restarts [1..5], Prima [1..3], etc.).
    occurrence.psalm_counter = 0
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, dayname0: weekname, :hora, missa: false }
    winner_name = officeName result.winnerRankText, result.winner
    lines = { hourTitle latin, ctx, result, winner_name }
    tempora_line = temporaLine latin, ctx, result
    table.insert lines, tempora_line if tempora_line
    table.insert lines, ""

    c = {
        winnerPath: result.winner
        communeType: result.communeType, communeFile: result.communeFile
        version: VERSION, followVide: true
        :hora, :day, :month, :year
        dayname0: weekname, :dayofweek
        rank: result.rank, winnerRule: result.winnerRule
        winnerName: result.winnerName or result.winner
        winnerRankText: result.winnerRankText
    }
    pr = (name) -> occurrence.prayer latin, ctx, name

    -- "[Special <Hora>]" (Office of the Dead, Sancti/11-02.txt): same
    -- early-return mechanism as Completorium singulare/Prima, generalized
    -- (occurrence.previewSpecialHora) -- replaces the ENTIRE hour. No
    -- Martyrology in Tertia/Sexta/Nona's own "[Special <Hora>]" sections
    -- (that's Prima-only), so martyrCtx is nil here.
    special_ok, special_text = pcall occurrence.previewSpecialHora, latin, ctx, result.winner, hora, nil
    if special_ok and special_text and special_text != ""
        table.insert lines, special_text
        return table.concat lines, "\n"

    parts = {}

    -- 1. Incipit: V. Deus in adjutorium + R. (includes the Gloria Patri
    -- doxology -- Ordinarium/Minor.txt's own "$Deus in adjutorium" key,
    -- not the V./R.-only "...tantum" variant) + Alleluia (1960),
    -- seasonally replaced by "Laus tibi..."
    -- (occurrence.previewAlleluiaVersicle). Verified against real
    -- epubgen2 output (2026-02-17 Tertia): the doxology is present
    -- between R. and "Laus tibi...", which "...tantum" silently omitted.
    -- Omitted outright when the winner's own Rule says so (e.g. the
    -- Sacred Triduum's "Omit Incipit ... Hymnus Capitulum ..." -- verified
    -- against real epubgen2 2026-04-03 Sexta: "Incipit{omittitur}").
    table.insert parts, "[#{_("Incipit")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "incipit", hora
    unless occurrence.ruleOmits result.winnerRule, "incipit", hora
        deus = pr "Deus in adjutorium"
        alle = occurrence.previewAlleluiaVersicle latin, ctx, weekname
        incip = {}
        table.insert incip, deus if deus and deus != ""
        table.insert incip, alle if alle and alle != ""
        table.insert parts, "[#{_("Incipit")}]\n#{table.concat incip, "\n"}" if #incip > 0

    -- 2. Hymnus (omitted when the winner's own Rule says so, e.g. the
    -- Easter Octave's "Omit Hymnus Preces Suffragium").
    table.insert parts, "[#{_("Hymnus")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "hymnus", hora
    unless occurrence.ruleOmits result.winnerRule, "hymnus", hora
        hymn_ok, hymn = pcall occurrence.previewMinorHourHymn, latin, ctx, hora, weekname
        table.insert parts, "[#{_("Hymnus")}]\n#{occurrence.stripHymnStar hymn}" if hymn_ok and hymn and hymn != ""

    -- 3. Psalmody (antiphon + three partial psalms)
    communeRule = ""
    if result.communeFile and result.communeFile != ""
        communeRule = (occurrence.readResolvedSection latin, (result.communeFile\gsub "%.txt$", ""), "Rule", ctx) or ""
    psal_opts = {
        rank: result.rank, winnerRule: result.winnerRule, communeRule: communeRule
        winnerPath: result.winner, winnerName: result.winnerName or result.winner
        winnerRankText: result.winnerRankText, laudes: result.laudesScheme
        :day, communeType: result.communeType, communeFile: result.communeFile
    }
    psal_ok, psal, psal_src, psal_feastflag = pcall occurrence.previewMinorPsalmody, latin, ctx, hora, dayofweek, weekname, psal_opts
    if psal_ok and psal and psal != ""
        -- psalmi_minor()'s own setcomment (specials/psalmi.pl ~242-259):
        -- no prefix in the ordinary case; the "Psalmi Dominica" feast case
        -- prefixes translate('Psalmi Dominica, antiphonae').
        psal_prefix = psal_feastflag and "#{occurrence.translateTerm latin, ctx, "Psalmi Dominica, antiphonae"} " or nil
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix}]\n#{psal}"

    -- 4. Capitulum + short Responsorium + Versiculus. Omitted outright
    -- when the winner's own Rule says so (Sacred Triduum -- verified
    -- against real epubgen2 2026-04-03 Sexta: "Capitulum Responsorium
    -- Versus{omittitur}").
    table.insert parts, "[#{_("Capitulum Responsorium Versus")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "capitulum", hora
    unless occurrence.ruleOmits result.winnerRule, "capitulum", hora
        -- "Capitulum Versum 2" Rule directive (specials.pl ~57-77): on some
        -- offices (e.g. the Easter Octave), the whole Capitulum+Responsorium+
        -- Versus block is replaced by a single antiphon read from the winner's
        -- own "Versum 2" section -- same handling as Laudes/Vespera's own
        -- "Capitulum Versum 2" block (buildOfficePreview ~974-977). Verified
        -- against real epubgen2 2026-04-05 Tertia/Sexta/Nona: "Versus (In loco
        -- Capituli)" with just "Ant. Hæc dies * quam fecit Dóminus...".
        cv2 = occurrence.capitulumVersum2Applies result.winnerRule, hora
        if cv2
            cv2_ok, cv2_text = pcall occurrence.getProprium, latin, "Versum 2", c, ctx
            table.insert parts, "[#{_("Versus (In loco Capituli)")}]\n#{cv2_text}" if cv2_ok and cv2_text and cv2_text != ""
        else
            cap_parts = {}
            cap_ok, cap, cap_src = pcall occurrence.previewMinorHourCapitulum, latin, ctx, hora, weekname, dayofweek, c
            -- Same "$Deo gratias" trailing macro as Laudes/Vespera's own Capitulum
            -- -- resolved here, else silently stripped by htmlizeLine instead of
            -- showing "R. Deo grátias.".
            cap = occurrence.resolveDollarMarkers latin, ctx, cap, 0 if cap_ok and cap and cap != ""
            table.insert cap_parts, cap if cap_ok and cap and cap != ""
            resp_ok, resp, resp_used_proper = pcall occurrence.previewMinorHourResponsory, latin, ctx, hora, weekname, c
            table.insert cap_parts, resp if resp_ok and resp and resp != ""
            -- A proper/Commune-sourced responsory (minor_reponsory()'s own
            -- getproprium("Responsory Breve <hora>") branch) already carries its
            -- own trailing versicle inline (e.g. Commune/C5.txt's "[Responsory
            -- Breve Nona]") -- the separate generic-seasonal Versum below is only
            -- real Perl's OTHER branch's own component (the first if/elsif in
            -- minor_reponsory(), a completely different codepath keyed by season
            -- name, not hora) and would otherwise show a redundant/wrong second
            -- versicle appended after the Commune's own.
            unless resp_ok and resp_used_proper
                vers_ok, vers = pcall occurrence.previewMinorHourVersum, latin, ctx, hora, weekname, dayofweek
                table.insert cap_parts, vers if vers_ok and vers and vers != ""
            -- Ordinarium/Minor.txt & Completorium.txt: "#Capitulum Responsorium
            -- Versus" is the default title (the "(sed rubrica monastica) #Capitulum
            -- Versus" override never applies to our non-monastic target) --
            -- confirmed against Ordinarium/Prima.txt's identical, already-correct
            -- title below.
            -- capitulum_minor()'s own setcomment (specials/capitulis.pl
            -- ~251): the proper's source when it supplied the chapter,
            -- else the generic table's own 5 ("Per Annum", for the plain
            -- Dominica/Feria keys) or 1 ("ex Psalterio secundum tempora",
            -- for a seasonal one). Never emitted for Completorium there.
            table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Capitulum Responsorium Versus"), "Source", ((cap_ok and cap_src) or 0)}]\n#{table.concat cap_parts, "\n"}" if #cap_parts > 0

    -- 5. Oratio (proper/Commune collect of the day)
    orat_ok, orat = pcall occurrence.previewOratio, latin, c, ctx
    if orat_ok and orat and orat != ""
        orat = occurrence.resolveDollarMarkers latin, ctx, orat, 0
        if orat\find "N%."
            winner_name = occurrence.readResolvedSection latin, result.winner, "Name", ctx
            orat = occurrence.replaceNdot orat, winner_name
        -- Same fixed "℣. Dómine, exáudi.../℟. Et clamor meus.../Orémus."
        -- preamble as Laudes/Vespera's own Oratio -- see buildOfficePreview's
        -- own note; confirmed missing here too against real epubgen2.
        orat = expandDominusVobiscum latin, ctx, orat
        unless ruleLimitsOratio result.winnerRule
            de = pr "Domine exaudi"
            oremus = pr "Oremus"
            orat_pre = {}
            table.insert orat_pre, de if de and de != ""
            table.insert orat_pre, oremus if oremus and oremus != ""
            orat = "#{table.concat orat_pre, "\n"}\n#{orat}" if #orat_pre > 0
        -- oratio()'s own setcomment (specials/orationes.pl ~38):
        -- 'Source', ($winner =~ /Sancti/) + 2.
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Oratio"), "Source", (winnerSourceIndex result.winner)}]\n#{orat}"

    -- 6. Conclusio (Domine exaudi + Benedicámus + Fidelium ánimae) --
    -- same &Dominus_vobiscum-resolves-to-"Domine exaudi"-for-non-priests
    -- fix as Completorium's own Oratio/Conclusio above; verified against
    -- real epubgen2 (2026-09-03 Tertia/Sexta/Nona all open their own
    -- Conclusio "℣. Dómine, exáudi oratiónem meam.", never "Dóminus
    -- vobíscum").
    -- La Rule du Triduum (Quad6-4/5/6, "Omit ... Conclusion ...",
    -- specials.pl ~85) supprime la Conclusio entière, y compris sa
    -- forme "specialis".
    -- Quand la Rule omet la Conclusio, specials.pl ~85-105 passe par le
    -- chemin generique "Omit this section" : $skipflag=1, puis
    -- setcomment($label, 'Preces', 1) -- donc le titre est tout de meme
    -- emis seul, "Conclusio{omittitur}". Verifie sur le corpus de
    -- reference 2026-04-02/03/04 (Triduum) a Matutinum, Laudes, Vespera
    -- et aux petites heures ; seule Prima l'emettait dans ce port.
    if occurrence.ruleOmits result.winnerRule, "conclusio", hora
        table.insert parts, "[#{_("Conclusio")}{omittitur}]"
    else
        spec_con = specialConclusio latin, ctx, result
        if spec_con
            table.insert parts, "[#{_("Conclusio")}]\n#{spec_con}"
        else
            con = {}
            de = pr "Domine exaudi"
            table.insert con, de if de and de != ""
            bene = pr "Benedicamus Domino"
            table.insert con, bene if bene and bene != ""
            fid = pr "Fidelium animae"
            table.insert con, fid if fid and fid != ""
            table.insert parts, "[#{_("Conclusio")}]\n#{table.concat con, "\n"}" if #con > 0

    table.insert lines, table.concat(parts, "\n\n") if #parts > 0
    table.concat lines, "\n"

-- Prima (Prime), Roman 1960/1962. Shares shape with the little hours but
-- adds its own openings and the Martyrologium/Officium Capituli. This
-- builds the full Prima matching the reference generator (epubgen2) for
-- the Roman 1960 rite: Incipit (Deus in adjutorium + Gloria + Laus tibi),
-- Hymnus, Psalmody, Capitulum (the [Dominica] section of Prima Special)
-- + short Responsorium + Versiculus, the fixed Oratio, the day's
-- Martyrologium, the De Officio Capituli (threefold Deus, Kyrie, Pater,
-- respice, the Dirigere collect), the Lectio brevis (Per Annum), and the
-- Conclusio. Matches prayerPrima()'s output for VERSION=1960 — verified
-- against `perl EofficiumXhtml.pl command=prayPrima`.
buildPrimaPreview = (latin, result, weekname, dayofweek, day, month, year) ->
    -- divinumofficium's psalm "[N]" counter ($psalmnum1/
    -- $psalmnum2, officium.pl:183-184 -- reset once per page = once
    -- per hour here, matching the epubgen2 corpus where Matutinum runs
    -- [1..9], Laudes restarts [1..5], Prima [1..3], etc.).
    occurrence.psalm_counter = 0
    hora = "Prima"
    ctx = { version: VERSION, :day, :month, :year, :dayofweek, dayname0: weekname, :hora, missa: false }
    winner_name = officeName result.winnerRankText, result.winner
    lines = { hourTitle latin, ctx, result, winner_name }
    tempora_line = temporaLine latin, ctx, result
    table.insert lines, tempora_line if tempora_line
    table.insert lines, ""

    pr = (name) -> occurrence.prayer latin, ctx, name
    stripV = (t) -> (select(1, t\gsub("^[vVrR]%.%s*", "")))
    addLines = (target, text) ->
        for tl in text\gmatch "[^\n]+"
            line = (select(1, tl\gsub("%s+$", "")))
            table.insert target, line if line != ""

    -- "[Special Prima]" (Office of the Dead, Sancti/11-02.txt): same
    -- early-return mechanism as Completorium singulare, generalized
    -- (occurrence.previewSpecialHora) -- replaces the ENTIRE hour.
    -- Verified against real epubgen2 2026-11-02: no Incipit at all
    -- (omitted under our rubric), straight into Psalmus 87.
    special_ok, special_text = pcall occurrence.previewSpecialHora, latin, ctx, result.winner, "Prima", { :day, :month, :year }
    if special_ok and special_text and special_text != ""
        table.insert lines, special_text
        return table.concat lines, "\n"

    parts = {}

    -- 1. Incipit: V./R. of Deus in adjutorium (kept, with "+"), the Gloria
    -- doxology with its own V./R. labels dropped, then the fixed Laus tibi.
    -- Omitted outright when the winner's own Rule says so (e.g. the
    -- Sacred Triduum's "Omit Incipit ... Hymnus ...").
    table.insert parts, "[#{_("Incipit")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "incipit", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "incipit", "Prima"
        incip = {}
        deus = pr "Deus in adjutorium"
        if deus and deus != ""
            n = 0
            for dl in deus\gmatch "[^\n]+"
                n += 1
                table.insert incip, (select(1, dl\gsub("%s+$", ""))) if n <= 2
        gloria = pr "Gloria"
        if gloria and gloria != ""
            for gl in gloria\gmatch "[^\n]+"
                addLines incip, stripV(gl)
        -- The closing versicle is "Laus tibi, Dómine, Rex ætérnæ glóriæ."
        -- only during Septuagesima-through-Lent; the rest of the year
        -- (including outside Paschaltide -- unlike Matins/Vespera/the
        -- minor hours, Prima's own Ordinarium never says plain
        -- "Alleluia" during Paschaltide either, since the Paschal
        -- Alleluia is added separately, right after this versicle, by
        -- Ordinarium/Prima.txt's own rubric) this was WRONGLY hardcoded
        -- to the Lenten text unconditionally -- confirmed live (2026-09-
        -- 03, S. Pius X, weekname "Pent14": real epubgen2's Prima
        -- Incipit ends "...sæculórum. Amen. Allelúia.", not "Laus tibi,
        -- Dómine, Rex ætérnæ glóriæ."). occurrence.previewAlleluiaVersicle
        -- already implements exactly this seasonal test and is used by
        -- every other hour's own Incipit.
        alle = occurrence.previewAlleluiaVersicle latin, ctx, weekname
        table.insert incip, (alle and alle != "" and alle) or "Laus tibi, Dómine, Rex ætérnæ glóriæ."
        table.insert parts, "[#{_("Incipit")}]\n#{table.concat incip, "\n"}" if #incip > 0

    -- 2. Hymnus (from Prima Special: "Hymnus Prima")
    table.insert parts, "[#{_("Hymnus")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "hymnus", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "hymnus", "Prima"
        hymn = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", "Hymnus Prima", ctx
        if hymn and hymn != ""
            table.insert parts, "[#{_("Hymnus")}]\n#{occurrence.stripHymnStar hymn}"

    -- 3. Psalmody (Sunday: 3 psalms + 118 whole; ferial: curling set)
    communeRule = ""
    if result.communeFile and result.communeFile != ""
        communeRule = (occurrence.readResolvedSection latin, (result.communeFile\gsub "%.txt$", ""), "Rule", ctx) or ""
    psal_opts = {
        rank: result.rank, winnerRule: result.winnerRule, communeRule: communeRule
        winnerPath: result.winner, winnerName: result.winnerName or result.winner
        winnerRankText: result.winnerRankText, laudes: result.laudesScheme
        :day, communeType: result.communeType, communeFile: result.communeFile
    }
    psal_ok, psal, psal_src, psal_feastflag = pcall occurrence.previewMinorPsalmody, latin, ctx, hora, dayofweek, weekname, psal_opts
    if psal_ok and psal and psal != ""
        -- psalmi_minor()'s own setcomment (specials/psalmi.pl ~242-259):
        -- no prefix in the ordinary case; the "Psalmi Dominica" feast case
        -- prefixes translate('Psalmi Dominica, antiphonae').
        psal_prefix = psal_feastflag and "#{occurrence.translateTerm latin, ctx, "Psalmi Dominica, antiphonae"} " or nil
        table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Psalmi"), "Source", (psal_src or 0), psal_prefix}]\n#{psal}"

    -- 4. Capitulum (Prima Special [Dominica]) + short Responsorium +
    -- Versiculus. The scriptural-source "!..." line is kept (rendered as
    -- an "ri" title), the "v. " Capitulum label is dropped, "R. Deo
    -- grátias." follows. The short responsory is [Responsory] stripped of
    -- its Ordo Praedicatorum (Dominican-rite) "sed rubrica"/"Jesu Christe"
    -- alternates and expanded of its "&Gloria1" marker; the Verse is
    -- [Versum], both read straight from Prima Special. Omitted outright
    -- when the winner's own Rule says so (e.g. the Sacred Triduum's
    -- "Omit ... Capitulum ..." -- verified against real epubgen2 2026-04-03
    -- Prima: "Capitulum Responsorium Versus{omittitur}").
    -- "Capitulum Versum 2" Rule directive (specials.pl ~57-78): the whole
    -- Capitulum+Responsorium+Versus block is replaced by the winner's own
    -- "Versum 2" section. specials.pl runs this test BEFORE the "Omit"
    -- test ("takes precedence over the 'Omit' directive, and so we handle
    -- this first"), and it is hora-generic (only Completorium is special-
    -- cased out), so Prima gets it exactly like Tertia/Sexta/Nona --
    -- verified against real epubgen2 2026-04-06..09 Prima (Easter Octave,
    -- Tempora/Pasc0-1..4, Rule "Capitulum Versum 2", "Versum 2" inherited
    -- via "ex Pasc0-0"): "Versus (In loco Capituli)" holding just "Ant.
    -- Hæc dies * quam fecit Dóminus: exsultémus et lætémur in ea.".
    -- The qualifier suffixes ARE honoured here: the Sacred Triduum's
    -- Tempora/Quad6-4..6 say "Capitulum Versum 2 ad Laudes tantum", which
    -- must NOT fire at Prima (those days' Rule omits the Capitulum
    -- outright instead -- real epubgen2 2026-04-03 Prima: "Capitulum
    -- Responsorium Versus{omittitur}").
    -- Shared with Laudes/Vespera and the minor hours since the qualifier
    -- handling was factored out (occurrence.capitulumVersum2Applies):
    -- hora is Prima here, never Laudes/Vespera, so "ad Laudes tantum" and
    -- "ad Laudes et Vesperas" both exclude us.
    primaCv2 = occurrence.capitulumVersum2Applies result.winnerRule, "Prima"
    if primaCv2
        cv2_ok, cv2_text = pcall occurrence.getProprium, latin, "Versum 2", {
            winnerPath: result.winner
            communeType: result.communeType, communeFile: result.communeFile
            version: VERSION, followVide: true
            :hora, :day, :month, :year
            dayname0: weekname, :dayofweek
            rank: result.rank, winnerRule: result.winnerRule
            winnerName: result.winnerName or result.winner
            winnerRankText: result.winnerRankText
        }, ctx
        table.insert parts, "[#{_("Versus (In loco Capituli)")}]\n#{cv2_text}" if cv2_ok and cv2_text and cv2_text != ""
    table.insert parts, "[#{_("Capitulum Responsorium Versus")}{omittitur}]" if not primaCv2 and occurrence.ruleOmits result.winnerRule, "capitulum", "Prima"
    if not primaCv2 and not occurrence.ruleOmits result.winnerRule, "capitulum", "Prima"
        cap = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", "Dominica", ctx
        cap_parts = {}
        -- capitulum_prima()'s own setcomment($label, 'Source', $key eq
        -- 'Feria') (specials/specprima.pl ~83). Its `$key` is gated on
        -- `$version !~ /196[03]/`, so under this port's fixed 1960
        -- rubrics it is ALWAYS 'Dominica' (the very key read above) and
        -- the index is therefore always 0, "ex Psalterio secundum diem"
        -- -- confirmed against the reference corpus (2026-03-11 Prima, a
        -- Lenten feria, still shows "{ex Psalterio secundum diem}").
        cap_label = occurrence.setcomment latin, ctx, _("Capitulum Responsorium Versus"), "Source", 0
        if cap and cap != ""
            for cl in cap\gmatch "[^\n]+"
                cval = cl\gsub "%s+$", ""
                continue if cval == ""
                table.insert cap_parts, cval if cl\match "^!"
                c2 = stripV cval
                table.insert cap_parts, (select(1, c2\gsub("%s+$", ""))) if not cl\match("^!") and c2 != ""
            table.insert cap_parts, "R. Deo grátias."
        resp = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", "Responsory", ctx
        if resp and resp != ""
            gloria1 = occurrence.readResolvedSection(latin, "Psalterium/Common/Prayers", "Gloria1", ctx)
            -- Prima Special.txt's own "[Responsory <Season>]" sections
            -- (Adv/Nat/Epi/Pasch/Asc/Pent) each hold just the seasonal
            -- replacement text for the fixed "V. Qui sedes ad déxteram
            -- Patris." versicle inside [Responsory] -- verified against
            -- real epubgen2 2026-01-06 (Epiphany): "V. Qui apparuísti
            -- hódie." in place of the plain default. Not ported: "Corp"/
            -- "Heart" (Corpus Christi/Sacred Heart octaves), which need a
            -- specific-date check this port doesn't have a season key for.
            season = occurrence.capitulumMinorSeason weekname, dayofweek, day
            -- get_prima_responsory() (specials/specprima.pl:111-131)
            -- overrides the season key with the "Doxology=" directive of
            -- the winner's own Rule -- or of the commemoration's --
            -- before reading [Responsory <key>]:
            --   if ($rule =~ /Doxology=(Nat|Epi|Pasch|Asc|Corp|Heart)/i
            --    || $commemoratio{Rule} =~ /Doxology=(...)/i) { $key = $1 }
            --   ...
            --   if ($version =~ /196/ && $key =~ /Corp|Heart/) { $key = '' }
            -- Sancti/02-02.txt (In Purificatione B.M.V.) carries
            -- "Doxology=Nat", so its Prime versicle is "Qui natus es de
            -- María Vírgine." where this port printed the plain default
            -- "Qui sedes ad déxteram Patris." -- 21 pages of the year
            -- (2026-02-02, 2026-02-11 &c.).
            --
            -- The same function's 1960 Advent override (Dec 9-15 except
            -- the 12th) and final reset (Corp/Heart cleared, and a Nat key
            -- dropped on a Sunday after Pentecost) live in
            -- occurrence.primaResponsorySeason.
            dox_key = ((result.winnerRule or "")\match "[Dd]oxology=(%a+)") or
                ((result.commemoratioRule or "")\match "[Dd]oxology=(%a+)")
            season = occurrence.primaResponsorySeason season, dox_key, month, day, result.winnerRankText, VERSION
            seasonal_versum = nil
            if season == "Adv" or season == "Nat" or season == "Epi" or season == "Pasch" or season == "Asc" or season == "Pent"
                seasonal_versum = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", "Responsory #{season}", ctx
            -- specprima.pl:88-99 — if the winner has its own [Versum Prima],
            -- it overrides the seasonal versicle (step 2 of the Perl logic).
            winner_versum = occurrence.readResolvedSection latin, result.winner, "Versum Prima", ctx
            if winner_versum and winner_versum != ""
                -- Strip any leading "V. " or "v. " to avoid double-prefixing;
                -- the loop below (line ~2665) adds "V. " unconditionally.
                winner_versum = winner_versum\gsub "^[Vv]%.%s*", ""
                if winner_versum != ""
                    seasonal_versum = winner_versum
            -- The lines are gathered first, with "&Gloria1" left as-is,
            -- so that postprocess_short_resp() (horas.pl ~697-726) can
            -- run on them the way real Perl does: its flip-flop relies on
            -- the doxology line matching neither ^V. nor ^R.
            resp_lines = {}
            for rl in resp\gmatch "[^\n]+"
                rs = rl\gsub "%s+$", ""
                continue if rs == ""
                continue if rs\find("sed rubrica", 1, true) or rs\find("Ordo Praedicatorum", 1, true)
                continue if rs\find("Jesu Christ", 1, true)
                if seasonal_versum and seasonal_versum != "" and rs\match "^V%."
                    rs = "V. #{seasonal_versum}"
                table.insert resp_lines, rs
            resp_text = occurrence.postprocessShortResp latin, ctx, (table.concat resp_lines, "\n"), result.winnerRule, "Prima", ctx.dayname0, ctx.votive
            for rs in resp_text\gmatch "[^\n]+"
                if rs == "&Gloria1"
                    -- Same adjust_refs() "&Gloria[12]" Passiontide rubric
                    -- as occurrence.previewMinorHourResponsory's (verified
                    -- against real epubgen2 2026-03-22/23/28 Prima).
                    if occurrence.triduumGloria1Omitted (ctx and ctx.dayname0), result.winner, result.winnerRule
                        table.insert cap_parts, "Gloria omittitur"
                    else
                        addLines(cap_parts, gloria1) if gloria1 and gloria1 != ""
                else
                    table.insert cap_parts, rs
        vers = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", "Versum", ctx
        -- Same "V/R following short responsory" single alleluia as at
        -- Compline (horas.pl ~721-724 / postprocess_vr).
        vers = occurrence.postprocessVr vers, ctx.dayname0, ctx.votive if vers and vers != ""
        addLines(cap_parts, vers) if vers and vers != ""
        table.insert parts, "[#{cap_label}]\n#{table.concat cap_parts, "\n"}" if #cap_parts > 0

    -- 5. Oratio: normally the fixed 1960 collect (oratio_Domine), with
    -- the Oremus invocation and the Per Dominum conclusion -- UNLESS the
    -- winner's own Rule says "Limit ... Oratio" (e.g. the Sacred
    -- Triduum's `Tempora/Quad6-5.txt`: "Limit Benedictiones Oratio"),
    -- which real Perl reads as "don't use the default here either, use
    -- this file's own [Oratio]" -- Good Friday's own "Christus factus
    -- est pro nobis obédiens usque ad mortem, mortem autem crucis."
    -- (the "mortem autem crucis" clause itself a literal-substitution
    -- inclusion of Maundy Thursday's shorter text, already ported —
    -- see occurrence.applySpecialSubstitution). Verified against real
    -- epubgen2 2026-04-03: title becomes "Oratio {specialis}".
    ruleLower = (result.winnerRule or "")\lower!
    hasLimitOratio = ruleLower\find("limit", 1, true) and ruleLower\find("oratio", 1, true)
    oratio = {}
    if hasLimitOratio
        specialC = {
            winnerPath: result.winner
            communeType: result.communeType, communeFile: result.communeFile
            version: VERSION, followVide: true
            :hora, :day, :month, :year
            dayname0: weekname, :dayofweek
            rank: result.rank, winnerRule: result.winnerRule
        }
        orat_ok, orat_text = pcall occurrence.previewOratio, latin, specialC, ctx
        orat_text = occurrence.resolveDollarMarkers latin, ctx, orat_text, 0 if orat_ok and orat_text and orat_text != ""
        if orat_ok and orat_text and orat_text != ""
            -- No "℣. Dómine, exáudi.../Orémus." preamble here: this
            -- branch runs precisely when the Rule carries "Limit ...
            -- Oratio", which is exactly the case orationes.pl ~155
            -- suppresses it in (see ruleLimitsOratio). Real epubgen2
            -- 2026-04-02/04 Prima opens straight on "Christus factus
            -- est pro nobis obédiens usque ad mortem."
            addLines oratio, orat_text
            table.insert parts, "[#{_("Oratio")} {specialis}]\n#{table.concat oratio, "\n"}"
    unless hasLimitOratio and #oratio > 0
        table.insert oratio, "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat."
        oremus = pr "Oremus"
        table.insert oratio, stripV(oremus) if oremus and oremus != ""
        collect = pr "oratio_Domine"
        table.insert oratio, stripV(collect) if collect and collect != ""
        perdom = pr "Per Dominum"
        if perdom and perdom != ""
            firstl = true
            for pl in perdom\gmatch "[^\n]+"
                table.insert oratio, (firstl and stripV(pl) or pl)
                firstl = false
        table.insert oratio, "V. Dómine, exáudi oratiónem meam.\nR. Et clamor meus ad te véniat."
        bene = pr "Benedicamus Domino"
        table.insert oratio, bene if bene and bene != ""
        table.insert parts, "[#{_("Oratio")}]\n#{table.concat oratio, "\n"}" if #oratio > 0

    -- 6. Martyrologium (reads the next day's file, prefixes the lunar epoch --
    -- always the anticipated form, see occurrence.previewPrimaMartyrologium's
    -- own doc comment). The title itself always carries the "{anticipatur}"
    -- suffix too -- re-verified against real epubgen2 output on 3 separate
    -- dates (2026-04-14/07-07/12-25), all showing "Martyrologium
    -- {anticipatur}" literally; a prior version of this port's own comment
    -- claimed the visible title stayed plain, which this correction
    -- supersedes. Omitted per Rule (Sacred Triduum) -- verified against
    -- real epubgen2 2026-04-03: "Martyrologium {omittitur}" (no
    -- "{anticipatur}" shown there either, so the guard below must run
    -- before appending the suffix, not after).
    table.insert parts, "[#{_("Martyrologium")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "martyrologium", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "martyrologium", "Prima"
        martyr = occurrence.previewPrimaMartyrologium latin, ctx, day, month, year, result.winnerRule, result.winnerRankText
        if martyr and martyr != ""
            -- martyrologium()'s own setcomment($label, 'Martyrologium', 0)
            -- (specials.pl ~299) -> "{anticipatur}".
            table.insert parts, "[#{occurrence.setcomment latin, ctx, _("Martyrologium"), "Martyrologium", 0}]\n#{martyr}"

    -- 7. De Officio Capituli: threefold Deus in adjutorium, Gloria, Kyrie,
    -- the Pater noster (with its rubric), respice, Gloria, the Dirigere
    -- collect. Omitted per Rule (the real Rule text spells it "De Officium
    -- Capituli", not "De Officio Capituli" -- matched literally here since
    -- occurrence.ruleOmits does a plain substring search) -- verified
    -- against real epubgen2 2026-04-03: "De Officio Capituli{omittitur}".
    table.insert parts, "[#{_("De Officio Capituli")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "de officium capituli", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "de officium capituli", "Prima"
        off = {}
        iij = pr "Deus in adjutorium iij"
        addLines(off, iij) if iij and iij != ""
        gloria = pr "Gloria"
        addLines(off, gloria) if gloria and gloria != ""
        kyr = pr "Kyrie"
        table.insert off, stripV(kyr) if kyr and kyr != ""
        table.insert off, "Pater Noster dicitur secreto usque ad Et ne nos indúcas in tentatiónem:"
        pn = pr "Pater noster Et"
        if pn and pn != ""
            firstl = true
            for pl in pn\gmatch "[^\n]+"
                table.insert off, (firstl and stripV(pl) or pl)
                firstl = false
        respice = pr "respice"
        addLines(off, respice) if respice and respice != ""
        gloria = pr "Gloria"
        addLines(off, gloria) if gloria and gloria != ""
        oremus = pr "Oremus"
        table.insert off, stripV(oremus) if oremus and oremus != ""
        dir = pr "dirigere"
        table.insert off, stripV(dir) if dir and dir != ""
        amen = pr "Amen"
        table.insert off, amen if amen and amen != ""
        table.insert parts, "[#{_("De Officio Capituli")}]\n#{table.concat off, "\n"}" if #off > 0

    -- 8. Lectio brevis (Per Annum — 2 Thess 3:5), prayed "in choro". Omitted
    -- per Rule -- verified against real epubgen2 2026-04-03: "Lectio brevis
    -- {omittitur}".
    table.insert parts, "[#{_("Lectio brevis")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "lectio", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "lectio", "Prima"
        lectio = {}
        table.insert lectio, "V. Iube, Dómine, benedícere."
        ben = pr "benedictio Prima_"
        addLines(lectio, ben) if ben and ben != ""
        -- Seasonal override (Advent/Christmastide/Epiphanytide/Lent/
        -- Ascensiontide/Paschaltide/Pentecost -- same key convention
        -- already ported for the Capitulum/Responsory of the minor
        -- hours, occurrence.capitulumMinorSeason). Only the true season
        -- keys override "Per Annum" -- capitulumMinorSeason's own
        -- "Dominica"/"Feria" ordinary-time fallback does NOT apply here
        -- (this file's own "[Dominica]"/"[Feria]" entries are a distinct,
        -- unrelated pair, verified unused by the real Lectio brevis
        -- lookup: the real reference keeps "Per Annum"'s "2 Thess 3:5"
        -- on ordinary ferias/Sundays alike). Verified against real
        -- epubgen2 2026-03-03 (Lent feria): "Isa 55:6" (the "[Quad]"
        -- entry), not "2 Thess 3:5".
        pa_season = occurrence.capitulumMinorSeason weekname, dayofweek, day
        pa_key = (pa_season != "Dominica" and pa_season != "Feria") and pa_season or "Per Annum"
        pa = occurrence.readResolvedSection latin, "Psalterium/Special/Prima Special", pa_key, ctx
        if pa and pa != ""
            for pl in pa\gmatch "[^\n]+"
                pval = pl\gsub "%s+$", ""
                continue if pval == ""
                table.insert lectio, pval if pl\match "^!"
                p2 = stripV pval
                table.insert lectio, (select(1, p2\gsub("%s+$", ""))) if not pl\match("^!") and p2 != ""
        tu = pr "Tu autem"
        addLines(lectio, tu) if tu and tu != ""
        -- Ordinarium/Prima.txt's plain "#Lectio brevis" title (the "Regula
        -- vel Lectio brevis"/"Regula vel Evangelium" variants are Monastic/
        -- Ordo Praedicatorum only, neither our target -- see
        -- previewPrimaLectioBrevis for the "Per Annum"-only scope caveat,
        -- kept as a code comment there, not leaked into the visible title)
        -- lectio_brevis_prima()'s own comment (specials/specprima.pl ~14,
        -- fed to setcomment at specials.pl ~227): 5 ("Per Annum") when the
        -- "Per Annum" entry supplies the reading, else 1 ("ex Psalterio
        -- secundum tempora") for a seasonal one. Its proper/Commune
        -- override ($comment 3/4) is 1955/196x-excluded, hence unreachable.
        lb_label = occurrence.setcomment latin, ctx, _("Lectio brevis"), "Source", (pa_key == "Per Annum" and 5 or 1)
        table.insert parts, "[#{lb_label}]\n#{table.concat lectio, "\n"}" if #lectio > 0

    -- 9. Conclusio: Adjutorium nostrum, Benedicite, the Prima benediction,
    -- Amen. Omitted per Rule (the real Rule text spells it "Conclusion",
    -- not "Conclusio" -- matched literally) -- verified against real
    -- epubgen2 2026-04-03: "Conclusio{omittitur}".
    con = {}
    table.insert parts, "[#{_("Conclusio")}{omittitur}]" if occurrence.ruleOmits result.winnerRule, "conclusion", "Prima"
    unless occurrence.ruleOmits result.winnerRule, "conclusion", "Prima"
        adj = pr "Adjutorium nostrum"
        addLines(con, adj) if adj and adj != ""
        benedicite = pr "Benedicite"
        addLines(con, benedicite) if benedicite and benedicite != ""
        ben2 = pr "benedictio Prima2"
        addLines(con, ben2) if ben2 and ben2 != ""
        amen = pr "Amen"
        table.insert con, amen if amen and amen != ""
        table.insert parts, "[#{_("Conclusio")}]\n#{table.concat con, "\n"}" if #con > 0

    table.insert lines, table.concat(parts, "\n\n") if #parts > 0
    table.concat lines, "\n"

{
  :winnerSourceIndex, :htmlEscape, :normalizeStanzaBreaks, :spell1960
  :utf8UpperFirst, :htmlizeLine, :officeName, :ruleLimitsOratio
  :temporaLine, :hourTitle, :expandGloria1, :expandDominusVobiscum
  :specialConclusio, :appendPrelude, :buildMatutinumPreview
  :buildOfficePreview
  :buildCompletoriumPreview
  :buildLittleHourPreview
  :buildPrimaPreview
}
