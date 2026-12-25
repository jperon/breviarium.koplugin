-- Assemblage pur des heures canoniques d'une date : même boucle et même
-- traitement des alléluias que l'ancien showOfficeForDate, déplacés sans
-- changement de logique. Le store (fichiers, SQLite, assets) est injecté.
date = require "breviarium.date"
directorium = require "breviarium.directorium"
occurrence = require "breviarium.occurrence"
import buildMatutinumPreview, buildOfficePreview, buildCompletoriumPreview, buildLittleHourPreview, buildPrimaPreview from require "breviarium.render.text"

office_hours = {}

-- year, month, day : date grégorienne ; opts.latin, opts.tabulae : stores
-- (read(path)/exists(path)), opts.version : version rubricale.
-- Les huit heures canoniques, dans l'ordre d'assemblage : la progression
-- rapportée à opts.progress (facultatif) compte des heures, pas des sections
-- -- une heure dont la résolution échoue avance quand même le compteur, sinon
-- un dialogue de progression resterait bloqué à 7/8.
office_hours.HOUR_COUNT = 8

office_hours.office = (year, month, day, opts) ->
    latin = opts.latin
    version = opts.version
    directorium.setStore opts.tabulae, latin

    progress = opts.progress
    done_hours = 0
    report = ->
        done_hours += 1
        progress done_hours, office_hours.HOUR_COUNT if progress

    dayofweek = date.dayOfWeek day, month, year
    weekname = date.getWeek day, month, year, false, false

    sections = {}
    matutinum_ok, matutinum_result = pcall occurrence.today, latin, version, day, month, year, "Matutinum"
    if matutinum_ok and matutinum_result
        matutinum_result.in_communi = opts.in_communi and true or false
        matutinum_preview = buildMatutinumPreview latin, matutinum_result, weekname, dayofweek, day, month, year
        table.insert sections, "--- Matutinum ---\n#{matutinum_preview}"
    report!

    ok, result = pcall occurrence.today, latin, version, day, month, year, "Laudes"
    if ok and result
        result.in_communi = opts.in_communi and true or false
        preview = buildOfficePreview latin, result, weekname, dayofweek, day, month, year, "Laudes"
        table.insert sections, "--- Laudes ---\n#{preview}"
    report!

    prima_ok, prima_result = pcall occurrence.today, latin, version, day, month, year, "Prima"
    if prima_ok and prima_result
        prima_result.in_communi = opts.in_communi and true or false
        prima_preview = buildPrimaPreview latin, prima_result, weekname, dayofweek, day, month, year
        table.insert sections, "--- Prima ---\n#{prima_preview}"
    report!

    for hora in *{ "Tertia", "Sexta", "Nona" }
        ok, result = pcall occurrence.today, latin, version, day, month, year, hora
        if ok and result
            result.in_communi = opts.in_communi and true or false
            preview = buildLittleHourPreview latin, result, weekname, dayofweek, day, month, year, hora
            table.insert sections, "--- #{hora} ---\n#{preview}"
        report!

    ok, result = pcall occurrence.today, latin, version, day, month, year, "Vespera"
    if ok and result
        result.in_communi = opts.in_communi and true or false
        preview = buildOfficePreview latin, result, weekname, dayofweek, day, month, year, "Vespera"
        -- Display title is plural ("Vesperæ", like "Laudes") even though
        -- the internal hora identifier stays singular "Vespera" (used
        -- throughout occurrence/concurrence/buildOfficePreview logic).
        table.insert sections, "--- Vesperæ ---\n#{preview}"
    report!

    compl_ok, compl_result = pcall occurrence.today, latin, version, day, month, year, "Completorium"
    if compl_ok and compl_result
        compl_result.in_communi = opts.in_communi and true or false
        compl_preview = buildCompletoriumPreview latin, compl_result, weekname, dayofweek, day, month, year
        table.insert sections, "--- Completorium ---\n#{compl_preview}"
    report!

    -- webdia.pl:681 runs process_inline_alleluias() over the WHOLE page
    -- text, once, just before rendering -- so this port does too, at its
    -- own single funnel. The gate is Perl's own bare `$dayname[0] =~
    -- /Pasc/`, not alleluia_required() (which additionally excludes the
    -- C9/C12 votive offices).
    -- ...and webdia.pl:684 runs suppress_alleluia() right AFTER it, in
    -- Septuagesima/Lent: the order matters, since process_inline_
    -- alleluias() removes the whole bracketed group "(Allelúia.)" that
    -- suppress_alleluia() would otherwise gut into a bare "(.)".
    --
    -- Both are applied per HOUR rather than to the whole page, because
    -- suppress_alleluia()'s Septuagesima_vesp() exception (horas.pl
    -- ~216-221) is hora-specific -- first Vespers of Septuagesima Sunday
    -- keeps its alleluia while every other hour of that same Saturday
    -- loses it -- and real Perl renders one hour per page. Each section
    -- here opens with its own "--- <Hora> ---" marker (gencorpus.lua
    -- splits on it), so the hour is read back off that marker.
    paschal = (weekname or "")\lower!\find("pasc", 1, true) != nil
    for i = 1, #sections
        hname = sections[i]\match "^%-%-%- (%a+) %-%-%-"
        sections[i] = occurrence.processInlineAlleluias sections[i], paschal
        if occurrence.suppressAlleluiaRequired weekname, dayofweek, hname
            sections[i] = occurrence.suppressAlleluia sections[i]

    sections

office_hours
