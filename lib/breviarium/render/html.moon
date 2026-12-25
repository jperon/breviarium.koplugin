-- Pure HTML rendering, extracted verbatim from plugin.moon. The text-level
-- markers are handled by breviarium.render.text; no KOReader module here.
import htmlEscape, normalizeStanzaBreaks, htmlizeLine from require "breviarium.render.text"
cantus = require "breviarium.render.cantus"
psalmodia = require "breviarium.render.psalmodia"
invitatorium = require "breviarium.render.invitatorium"

html = {}

-- Wires the downloaded data (a single SQLite database — see store.moon/fetch.moon) to occurrence.today(), shown for both Laudes and Vespers
-- (each with its own concurrence() resolution — see occurrence.today()).
-- Not the full office yet (the Ordinarium/Scripting engine that
-- assembles a complete hour is still only partially ported — see the
-- design doc), but real, tested liturgical text for what is available.
--
-- Rich layout: rather than a modal viewer, the assembled office is
-- written out as a real standalone .html file and opened with the full
-- ReaderUI/crengine (apps/reader/readerui.lua) — confirmed crengine
-- opens plain .html/.htm files natively as documents, no epub packaging
-- needed (frontend/document/credocument.lua:
-- registry:addProvider("html", "text/html", self, 100)). Chosen over
-- KOReader's TextViewer (this plugin's first approach, since replaced —
-- see git history) explicitly on the user's own judgment: the real
-- ReaderUI gives a genuinely better overall render (crengine's own CSS
-- engine, the one every book in the library already uses) and exposes
-- KOReader's normal document-layout customization (font, multi-column,
-- margins, etc.) for free, none of which TextViewer's fixed modal box
-- offers. Simpler than custom_plugins/bigepub.koplugin's approach too:
-- bigepub unpacks a multi-file epub to disk and juggles chapter
-- switching because a real epub can be too large for crengine to load
-- whole; a single office is one small HTML file, so it's just written
-- directly and opened with `ReaderUI\showReader path` like any other
-- book.
--
-- htmlEscape/normalizeStanzaBreaks/htmlizeLine/htmlizeOffice turn the
-- already-assembled, already-verified plain text (buildOfficePreview's/
-- buildMatutinumPreview's raw output, markers and all) into the body's
-- HTML that mirrors the real divinum-officium rendering as closely as
-- this port's text allows: "--- Hora ---" section separators become
-- <h2>, "[Section]" markers become <h3>, blank-line-separated
-- paragraphs become <p> with <br/> between lines, and each line's own
-- script-engine markers (htmlizeLine, above) become the same CSS
-- classes real `s.css`-styled Perl output uses for the same content —
-- no change to what text is produced, only how it's presented.
-- buildOfficeHtmlDocument (below) wraps this body fragment into a full
-- document with OFFICE_CSS in a normal <head><style>, same class names
-- as the real divinum-officium `s.css`
-- (standalone/tools/epubgen2/data/s.css) for the handful this port
-- actually emits (see htmlizeLine's own doc comment for which markers
-- map to which class).
--
-- Colours here must stay legible on BOTH the white day page and the
-- inverted (black) night page: in KOReader's night mode every non-grey
-- text colour is pre-inverted by crengine (lvtextfm.cpp:6619 ->
-- invertNonGrayscaleColor, lvdrawbuf.h:457) so that the whole-screen
-- inversion of the framebuffer (base/ffi/framebuffer.lua:476-483)
-- gives the colour back — i.e. coloured text keeps its *declared*
-- colour, it is not lightened. A dark colour such as the reference
-- s.css `maroon` (#800000) therefore renders as #800000 on black
-- (measured contrast 1.9:1, invisible). KOReader only asks crengine to
-- do that in its colour buffer (base/cre.cpp:3794-3812), so the
-- 8bpp/grayscale path still inverts normally — but one stylesheet
-- serves both, hence mid-luminance tones (>= 0.15 relative luminance,
-- i.e. >= ~4:1 against either background) rather than the reference's
-- darkest ones. `red` (#FF0000, 0.21) and `gray` (#808080, 0.21) are
-- already fine at night and stay as in s.css.
OFFICE_CSS = [[<style>
.ri{color:red;font-style:italic}
.w{font-size:82%}
.c{font-size:113%;color:#c05050}
.s{font-size:82%;font-style:italic}
.rd{color:red}
.rb{color:#6b6bd6}
.rg{color:gray}
.m{color:#c05050}
em{font-size:63%;color:red}
b{font-weight:bold}
i{font-style:italic}
p{text-indent:0;margin:0.45em 0 0 0;padding-left:0;padding-right:0}
blockquote,stanza,v{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0}
.cantus{text-indent:0;margin-left:0;margin-right:0;padding-left:0;padding-right:0;width:100%}
.cantus{margin-top:0.45em}
p.psalm-verse,.cantus.psalm-verse{margin-top:0}
.cantus img{display:block;width:100%;max-width:100%;height:auto;max-height:none;margin:0;padding:0}
</style>]]

-- Orthographe du texte déjà mis en HTML : `convert` reçoit chaque mot, avec
-- ses balises internes <b>/<i> (syllabes pointées des psaumes). Les autres
-- balises et les blancs séparent les mots et passent intacts, attributs
-- compris. Chaque mot distinct n'est converti qu'une fois.
convertWords = (html, convert) ->
    known = {}
    out = {}
    word = {}
    flush = ->
        return if #word == 0
        text = table.concat word
        known[text] or= convert text
        out[#out + 1] = known[text]
        word = {}
    i = 1
    while i <= #html
        piece = html\match "^<[^>]*>", i
        inline = piece and piece\match "^</?[bi]>$"
        unless piece
            piece = html\match "^[^<%s]+", i
            inline = piece != nil
        piece or= (html\match "^%s+", i) or html\sub i, i
        if inline
            word[#word + 1] = piece
        else
            flush!
            out[#out + 1] = piece
        i += #piece
    flush!
    table.concat out

htmlizeOffice = (text, opts) ->
    -- opts.chant(unit) : découpage « cum cantu » (voir cantus.moon). Sans
    -- opts (ou sans opts.chant), le texte et le rendu sont inchangés au
    -- caractère près : c'est le mode texte historique.
    tokens = nil
    -- Invitatoire : à Matines seulement, un ton d'invitatoire peut couvrir
    -- tout le psaume 94. Cette passe vient avant cantus.replace : elle laisse
    -- la première antienne intacte (cantus la grave) et ne remplace que ses
    -- échos, les versets et le Gloria. Sans ton apparié, rien n'est remplacé.
    if opts and opts.invitatoriumChant
        replaced = invitatorium.replace text, opts.invitatoriumChant
        text = replaced.text
        tokens = replaced.tokens
    -- Psalmodie : un seul verset noté par psaume, les suivants en texte
    -- pointé. Passe AVANT cantus.replace : le ton se lit dans l'antienne
    -- appariée, encore présente dans le texte à ce stade. Les antiennes sont
    -- ensuite remplacées par leur partition, avec des jetons de préfixe
    -- distincts (aucune collision).
    if opts and opts.psalmChant
        replaced = psalmodia.replace text, opts.psalmChant
        text = replaced.text
        tokens or= {}
        for token, value in pairs replaced.tokens
            tokens[token] = value
    if opts and opts.chant
        replaced = cantus.replace text, opts.chant
        text = replaced.text
        tokens or= {}
        for token, value in pairs replaced.tokens
            tokens[token] = value
    text = normalizeStanzaBreaks text
    out = {}
    seen_hora = false
    for block in (text .. "\n\n")\gmatch "(.-)\n\n"
        block_lines = [line for line in block\gmatch "[^\n]+"]
        continue if #block_lines == 0

        hora_title = block_lines[1]\match "^%-%-%- (.+) %-%-%-$"
        if hora_title
            table.remove block_lines, 1
            -- Page/column break between hours, so each hora starts on
            -- its own page on an e-reader (never before the very first
            -- hora, which would otherwise leave a leading blank page).
            table.insert out, "<div style=\"page-break-before:always\"></div>" if seen_hora
            seen_hora = true
            -- Real epubgen2 always shows the day's own liturgical rank
            -- title (e.g. "Die Octavæ Nativitatis Domini ~ I. classis")
            -- in `<span class="rd">` (red — s.css: `.rd {color: red;}`)
            -- BEFORE the hour's own `<span class="c">` (maroon) title,
            -- not after -- verified against real HTML
            -- (epubgen2_corpus_reference_v2/2026-01-01/Matutinum.html:
            -- `<p class="cen"><span class="rd">Die Octavæ Nativitatis
            -- Domini ~ I. classis<br/></span> ... <span
            -- class="c">Matutinum</span>`). Every build*Preview's own
            -- `lines` table starts with hourTitle's own "<winner> ~
            -- <rank>" string right after the "--- Hora ---" marker (see
            -- buildMatutinumPreview/buildOfficePreview/etc.), so it's
            -- always block_lines[1] at this point.
            day_title = block_lines[1]
            if day_title and not day_title\match "^%[.+%]$"
                table.remove block_lines, 1
                table.insert out, "<p><span class=\"rd\">#{htmlizeLine day_title}</span></p>"
            -- Real epubgen2 interleaves the day's informational "Tempora:
            -- <name>" (or "Scriptura: <name>" / "Commemoratio: <name>")
            -- line between the winner's `<span class="rd">` rank title
            -- and the hour's own `<span class="c">` title, not after it
            -- (verified reference corpus 2026-09-05 Laudes: `<span
            -- class="rd">S. Laurentii Justiniani... ~ III.
            -- classis<br/></span><span class="s m">Tempora: Sabbato
            -- infra Hebdomadam XIV post Octavam Pentecostes V.
            -- Augusti</span><br/><br/><span class="c">Laudes</span>`, and
            -- the same `<span class="s m">` wrapper for "Commemoratio:"
            -- headers, e.g. 2026-07-26 Matutinum: `<span class="s m">Commemoratio:
            -- S. Annæ Matris B.M.V.</span>`). Each build*Preview already
            -- places its temporaLine()/Commemoratio result right after
            -- hourTitle in its own `lines` table (so it lands as the next
            -- line here), but htmlizeOffice used to render it as body text
            -- AFTER the hour `<h2>` -- fix the interleaving here so it
            -- renders in the same small-maroon italic line right under the
            -- rank title, before the hour heading. Only these three
            -- informational labels ever occupy this slot (never a real
            -- rubric), so a loose `[TSC]` prefix scan is safe in this
            -- position.
            info_line = block_lines[1] and block_lines[1]\match "^[TSC][^:%s]*:%s+.+$"
            if info_line
                table.remove block_lines, 1
                table.insert out, "<p><span class=\"s m\">#{htmlizeLine info_line}</span></p>"
            table.insert out, "<h2><span class=\"c\">#{htmlEscape hora_title}</span></h2>"

        -- Two consecutive section titles in the same block occur when a
        -- section is reduced to just its title (e.g. [Incipit{omittitur}])
        -- followed immediately by the next section's title ([Psalmi{...}]).
        -- Loop to emit every leading title before processing the body.
        emit_section_title = (title) ->
            -- Real epubgen2 renders an omitted section's title as plain,
            -- unstyled `<em>Title{omittitur}</em>` inline text (verified
            -- against real output, e.g. standalone/tools/epubgen2
            -- `command=praySexta date1=4-3-2026`: `<em>Incipit{omittitur}</em>`,
            -- no `<b>`, no colour class) -- never the same bold-red heading
            -- treatment as a live section title. Matching that here avoids
            -- an omitted section looking like real rubric/content text.
            if title\match "{omittitur}$"
                table.insert out, "<p><em>#{htmlEscape title}</em></p>"
            else
                -- setcomment()'s source annotation is rendered by real
                -- epubgen2 as a SEPARATE italic run after the bold title,
                -- with one space between them: `<b>Psalmi</b> <em>{Psalmi
                -- &amp; antiphonæ  ex Psalterio secundum diem}</em>`
                -- (verified 2026-03-11 Vespera). Glued into the title
                -- itself, as this port first did, it read as part of the
                -- section name. The "{omittitur}" case above is genuinely
                -- glued and stays that way.
                base, comment = title\match "^(.-)%s*({.+})$"
                if comment
                    table.insert out, "<h3><span class=\"ri\">#{htmlEscape base}</span> <em>#{htmlEscape comment}</em></h3>"
                else
                    table.insert out, "<h3><span class=\"ri\">#{htmlEscape title}</span></h3>"
        while block_lines[1] and block_lines[1]\match "^%[(.+)%]$"
            emit_section_title block_lines[1]\match "^%[(.+)%]$"
            table.remove block_lines, 1

        -- A line ending in "~" is CONTINUED: horas.pl:117 strips the
        -- marker (`my $merge_with_next = ($line =~ s/~$//)`) and
        -- accumulates the line into the next one, space-joined
        -- (~196-199), so the two render as a single "<br/>"-separated
        -- unit. Sancti/01-19.txt:13 writes the collect that way
        -- ("...custos áctuum nostrórum:~" + "et mala ópera..."); this
        -- port printed the tilde and broke the line (14 pages).
        merged = {}
        pending = nil
        for line in *block_lines
            if line\sub(-1) == "~"
                pending = (pending or "") .. line\sub(1, -2) .. " "
            else
                table.insert merged, (pending or "") .. line
                pending = nil
        table.insert merged, pending if pending and pending != ""
        block_lines = merged

        if #block_lines > 0
            -- Une partition remplace des lignes entières : elle est rendue
            -- dans son propre bloc `.cantus` (voir OFFICE_CSS et
            -- cantus_support.renderUnit), jamais dans le <p> de texte — dont
            -- le `text-indent:1.2em` de htm.css décalerait l'image. Le <p>
            -- est donc refermé avant chaque jeton, puis rouvert pour les
            -- lignes de texte restantes. Sans jeton, la sortie est celle du
            -- mode texte (un seul <p>, joint par <br/>).
            styled = {}
            flush_paragraph = ->
                return if #styled == 0
                table.insert out, "<p>#{table.concat styled, "<br/>"}</p>"
                styled = {}
            for line in *block_lines
                token = tokens and tokens[line]
                if token
                    flush_paragraph!
                    table.insert out, token
                else
                    table.insert styled, (htmlizeLine line)
            flush_paragraph!
    html = table.concat out, "\n"
    -- opts.convertWord : orthographe de 1962 de l'office chanté, la même que
    -- celle des chants gravés (cantus_support.orthography).
    return convertWords html, opts.convertWord if opts and opts.convertWord
    html

-- Wraps htmlizeOffice's body fragment into a standalone HTML document
-- crengine can open directly (see the doc comment above
-- htmlizeOffice's own block for why a real file/ReaderUI rather than a
-- modal viewer). `lang="la"` on the root element (matching real
-- epubgen2's own `<html xmlns="..." xml:lang="la">`) lets the e-reader's
-- own hyphenation/justification engine treat the whole body as Latin
-- text instead of falling back to its UI locale's rules.
--
-- `key`, when given, is the cache key of the build inputs (data set + plugin
-- code, see office_cache.moon); it is embedded as a <meta> at the very start
-- of the <head>, so a later opening can decide, by reading only these first
-- bytes, whether this file can be reused instead of regenerated.
buildOfficeHtmlDocument = (title, body_html, key) ->
    key_meta = ""
    if key
        key_meta = "<meta name=\"breviarium-key\" content=\"#{htmlEscape key}\"/>"
    "<!DOCTYPE html><html lang=\"la\"><head><meta charset=\"utf-8\"/>#{key_meta}<title>#{htmlEscape title}</title>#{OFFICE_CSS}</head><body>#{body_html}</body></html>"

{
  :OFFICE_CSS, :htmlizeOffice, :buildOfficeHtmlDocument
}
