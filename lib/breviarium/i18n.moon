-- Pure internationalisation helpers for the library: no gettext, no FFI.
--
-- KOReader gets its translations through gettext and its %1..%99 placeholders
-- through ffi/util.template. Neither belongs in lib/: the host injects its
-- own `_` at startup and the same pure template is used by every backend.
-- Standing alone (CLI, redbean, specs), `_` is the identity function and
-- Latin text is returned unchanged.

i18n = {}

-- Verbatim behaviour of KOReader's util.template: with no arguments the
-- string is returned untouched (placeholders included); %1..%99 are
-- substituted by position; a missing argument leaves its placeholder as-is
-- (a Lua gsub replacement returning nil keeps the original match).
i18n.template = (str, ...) ->
    args = {...}
    return str if select("#", ...) == 0
    result = str\gsub "%%([1-9][0-9]?)", (i) -> args[tonumber i]
    result

-- Default translator: Latin source text. A host calls setTranslator with
-- its gettext `_` before loading modules whose labels are built at load
-- time (calendarium's month/weekday names).
i18n._ = (s) -> s
i18n.setTranslator = (fn) -> i18n._ = fn

i18n
