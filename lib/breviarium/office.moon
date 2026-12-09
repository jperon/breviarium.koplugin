-- Small office-file utilities from horas/horascommon.pl and
-- DivinumOfficium/SetupString.pl, used by occurrence()/precedence() to turn
-- a Directorium lookup (e.g. "Tempora/Adv1-0") into an actual file under the
-- downloaded Latin data tree, following the folder-fallback hierarchy
-- OCist => OSB ("M") => Roman.
--
-- Scope: 'horas' only (the Office), not 'missa' (the Mass propers) — this
-- plugin generates the breviary, not the missal, so missa.pl's extra
-- redirect handling in checkfile/checklatinfile is not ported.

office = {}

-- subdirname($subdir, $version) from horascommon.pl.
office.subdirname = (subdir, version) ->
    return "#{subdir}Cist/" if version\find "Cisterciensis"
    return "#{subdir}M/" if version\match "^Monastic"
    return "#{subdir}OP/" if version\match "^Ordo Praedicatorum"
    "#{subdir}/"

FOLDERS = { "Sancti", "Tempora", "Commune" }

-- Lua patterns have no alternation, so (Sancti|Tempora|Commune) is tried as
-- three separate patterns; first match wins, mirroring the regex.
-- replacement defaults to "" (the M/OP -> Roman case); the Cist -> M case
-- passes replacement = "M".
substituteFolderSuffix = (file, suffix, replacement) ->
    replacement or= ""
    for folder in *FOLDERS
        prefix = folder .. suffix
        if file\sub(1, #prefix) == prefix
            return folder .. replacement .. file\sub(#prefix + 1), 1
    file, 0

-- checklatinfile($file_ref) from DivinumOfficium/SetupString.pl, minus the
-- missa-only $redirect handling.
--
-- latin: a store (store.moon) rooted at the .../Latin directory.
-- file: a path relative to latin's root, e.g. "TemporaCist/Nat1-0tt" (with
-- or without a trailing ".txt").
--
-- Returns the resolved relative path (with the same trailing ".txt"-or-not
-- shape as the input) if found anywhere in the OCist => OSB => Roman
-- fallback chain, or nil if it exists nowhere.
office.checkLatinFile = (latin, file) ->
    had_txt = (file\match "%.txt$") and true or false
    file = file\gsub "%.txt$", "" if had_txt

    finish = (f) -> f .. (had_txt and ".txt" or "")

    return finish file if latin\exists file .. ".txt"

    cist_sub, n = substituteFolderSuffix file, "Cist", "M"
    if n > 0
        file = cist_sub
        return finish file if latin\exists file .. ".txt"

    m_sub, n2 = substituteFolderSuffix file, "M"
    if n2 == 0
        m_sub, n2 = substituteFolderSuffix file, "OP"
    if n2 > 0
        file = m_sub
        return finish file if latin\exists file .. ".txt"

    nil

office
