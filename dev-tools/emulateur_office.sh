#!/bin/sh
# Office chanté (« cum cantu ») d'une date dans l'émulateur KOReader, sous Xvfb.
#
#   dev-tools/emulateur_office.sh <AAAA-MM-JJ> <dossier_sortie> [pages…]
#
# Aucune fenêtre sur l'écran de l'utilisateur : tout tourne dans un Xvfb dédié.
# Le code du worktree COURANT est testé : le lien plugins/breviarium.koplugin
# de l'émulateur est redirigé vers ce dépôt le temps du lancement, puis
# restauré (trap, comme boardgames.koplugin/test/smoke_emulateur.sh). Si
# plugins/ est lui-même un lien vers le checkout KOReader (émulateur neuf), il
# est remplacé le temps du lancement par un vrai dossier de liens vers chaque
# plugin, puis rétabli. Le gabc.koplugin déjà lié n'est jamais redirigé ; si
# aucun gabc utilisable n'est trouvé, un lien temporaire vers une copie de ses
# modules (plus sa base gregobase-office.sqlite) est créé, puis supprimé en
# sortie.
#
# Étapes :
#   1. génération : l'émulateur est lancé à la date demandée (libfaketime,
#      horloge qui avance) ; 20 s après le chargement, la préparation en fond
#      du plugin écrit l'office texte puis l'office cum cantu dans le HOME
#      jetable. Aucun clic de menu n'est nécessaire.
#   2. capture : reader.lua est relancé DIRECTEMENT sur le HTML cum cantu
#      généré, puis chaque page demandée est atteinte par le dialogue
#      « Go to page » (menu, clavier : 6 × Down, Return, numéro, Return) et
#      capturée.
# Le cache de l'office de cette date est effacé avant chaque lancement de
# génération. Les deux lancements sont bornés à 300 s.
#
# Sorties dans <dossier_sortie> : pNNN.png (numéro sur trois chiffres, ex.
# p001.png) et emulateur.log (journaux des deux lancements).
#
# Variables :
#   EMU_W, EMU_H     taille de l'écran simulé (défaut 1072x1448, proche de la
#                    HiBreak). Taille Kobo en portrait : EMU_W=608 EMU_H=1792.
#   EMU_DPI          dpi simulés (défaut 160).
#   EMU_RECITATIVA   si 1, note les pièces récitées (réglage cantus_recitativa).
#   KOROOT           racine du checkout KOReader (déduite du dépôt sinon).
#   EMULATEUR        dossier de l'émulateur (déduit de KOROOT sinon).
#   SDL_LIB          dossier lib de SDL3 (résolu par nix build sinon).
#   LIBFAKETIME      dossier de libfaketime (résolu par nix build sinon).
#   GABC_SRC         gabc.koplugin source (défaut : voisin de ce dépôt).
#   GABC_DB          base GregoBase exportée (requise si gabc est activé).
#   BREVDATA_DB      base liturgique (défaut : celle de l'émulateur).
#   DISPLAY_NUM      écran Xvfb imposé (défaut : premier libre de 90 à 120).
#
# Codes de sortie : 0 = office généré et pages capturées ; 1 = erreur Lua
# dans le journal ; 2 = émulateur non démarré, paramètre invalide ou office
# non généré (jamais un faux OK).
#
# Limites : la navigation clavier du menu (6 × Down) suit l'ordre du menu
# KOReader de ce checkout ; si le menu change, recalibrer. La génération
# dessine à EMU_W (marges déduites) et peut durer ~1 min (plus longue à froid) ;
# au-delà de 300 s le lancement échoue. libfaketime doit venir du même nixpkgs
# que l'émulateur (glibc compatible) : d'où le nix build --inputs-from.
set -u

HERE=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
KO=${KOROOT:-$(cd -- "$HERE/../.." && pwd -P)}
[ -d "$KO/koreader" ] && KO=$KO/koreader

EMU=${EMULATEUR:-}
if [ -z "$EMU" ]; then
    for d in "$KO"/koreader-emulator-*/koreader; do
        if [ -x "$d/luajit" ]; then EMU=$d; break; fi
    done
fi

die() { echo "emulateur_office: $*" >&2; exit 2; }
note() { echo "emulateur_office: $*" >&2; }

[ -n "$EMU" ] && [ -x "$EMU/luajit" ] || die "émulateur introuvable sous $KO"
[ -f "$EMU/reader.lua" ] || die "reader.lua introuvable dans $EMU"

[ "$#" -ge 2 ] || die "usage : emulateur_office.sh <AAAA-MM-JJ> <dossier_sortie> [pages…]"
DATE=$1 OUT=$2
shift 2
PAGES=$*
[ -n "$PAGES" ] || PAGES=1
case "$DATE" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    *) die "date invalide : $DATE (attendu AAAA-MM-JJ)" ;;
esac
date -d "$DATE" "+%Y-%m-%d" >/dev/null 2>&1 || die "date invalide : $DATE"
for p in $PAGES; do
    case "$p" in
        *[!0-9]*|"") die "page invalide : $p (numéro attendu)" ;;
    esac
done

W=${EMU_W:-1072}
H=${EMU_H:-1448}
DPI=${EMU_DPI:-160}

for cmd in Xvfb xdotool import flock setsid timeout date; do
    command -v "$cmd" >/dev/null 2>&1 || die "$cmd introuvable"
done

mkdir -p -- "$OUT"
OUT=$(cd -- "$OUT" && pwd -P)

# Un seul émulateur à la fois (deux Xvfb et deux instances se marcheraient dessus).
mkdir -p -- "$HERE/tmp"
exec 9>"$HERE/tmp/emulateur-office.lock"
flock 9

TMP=$HERE/tmp/emulateur-office.$$
mkdir -p -- "$TMP"

EPID= XPID= WID=
LINK=$EMU/plugins/breviarium.koplugin
GABC_LINK=$EMU/plugins/gabc.koplugin
ORIG= LINK_NEW=0 GABC_NEW=0 PLUGINS_LINK_TARGET=

# Tue le groupe de processus d'un lancement (setsid : EPID est le chef de
# groupe) : TERM d'abord, puis KILL si des processus y survivent encore. Un
# reader.lua qui ignore TERM ne doit jamais rester orphelin après un échec ou
# un timeout. `kill -0 -PGID` teste le groupe entier, pas seulement son chef :
# le chef peut être mort alors qu'un enfant tourne encore.
kill_group() {
    pid=${1:-}
    [ -n "$pid" ] || return 0
    kill -TERM "-$pid" 2>/dev/null
    i=0
    while kill -0 "-$pid" 2>/dev/null && [ "$i" -lt 10 ]; do
        sleep 1
        i=$((i + 1))
    done
    if kill -0 "-$pid" 2>/dev/null; then
        kill -KILL "-$pid" 2>/dev/null
        i=0
        while kill -0 "-$pid" 2>/dev/null && [ "$i" -lt 5 ]; do
            sleep 1
            i=$((i + 1))
        done
    fi
    wait "$pid" 2>/dev/null
    return 0
}

cleanup() {
    if [ -n "$EPID" ]; then
        kill_group "$EPID"
        EPID=
    fi
    if [ "$LINK_NEW" = 1 ]; then
        rm -f -- "$LINK"
    elif [ -n "$ORIG" ]; then
        ln -sfn -- "$ORIG" "$LINK"
    fi
    [ "$GABC_NEW" = 1 ] && rm -f -- "$GABC_LINK"
    if [ -n "$PLUGINS_LINK_TARGET" ]; then
        rm -rf -- "$EMU/plugins"
        ln -s -- "$PLUGINS_LINK_TARGET" "$EMU/plugins"
    fi
    [ -n "$XPID" ] && kill "$XPID" 2>/dev/null
    # L'émulateur peut encore écrire dans son HOME juste après le SIGTERM :
    # réessayer plutôt que laisser un dossier temporaire derrière soi.
    i=0
    while [ -d "$TMP" ] && [ "$i" -lt 5 ]; do
        rm -rf -- "$TMP" 2>/dev/null
        [ -d "$TMP" ] && sleep 1
        i=$((i + 1))
    done
    return 0
}
trap cleanup EXIT INT TERM

# Sur un émulateur neuf, plugins/ est un lien vers le dossier plugins du
# checkout KOReader : y créer notre lien écrirait dans ce dépôt. On le
# remplace le temps du lancement par un vrai dossier de liens vers chaque
# plugin (le lien d'origine est rétabli en sortie). Le gabc éventuellement
# lié dans l'émulateur d'origine reste alors intact.
if [ -L "$EMU/plugins" ]; then
    PLUGINS_LINK_TARGET=$(readlink "$EMU/plugins")
    plugins_target=$(readlink -f "$EMU/plugins")
    [ -n "$PLUGINS_LINK_TARGET" ] && [ -d "$plugins_target" ] ||
        die "lien plugins/ invalide ($EMU/plugins)"
    rm -f -- "$EMU/plugins"
    mkdir -p -- "$EMU/plugins"
    for entry in "$plugins_target"/* "$plugins_target"/.[!.]*; do
        [ -e "$entry" ] || continue
        ln -sfn -- "$(readlink -f -- "$entry")" "$EMU/plugins/${entry##*/}"
    done
fi

# ---------------------------------------------------------------------------
# SDL3 et libfaketime : épinglés au nixpkgs du flake KOReader, comme
# dev-tools/smoke_ui.sh et dev-tools/runspec.sh. SDL_LIB / LIBFAKETIME court-
#-circuitent la résolution (utile hors ligne).
# ---------------------------------------------------------------------------
if [ -z "${SDL_LIB:-}" ]; then
    SDL_LIB=$(cd -- "$KO" && nice -n 19 ionice -c3 nix build --inputs-from . \
        'nixpkgs#sdl3.lib' --print-out-paths --no-link 2>/dev/null | tail -1) ||
        die "SDL3 introuvable via nix build"
fi
[ -d "$SDL_LIB/lib" ] || die "bibliothèque SDL3 introuvable ($SDL_LIB/lib)"

if [ -z "${LIBFAKETIME:-}" ]; then
    LIBFAKETIME=$(cd -- "$KO" && nice -n 19 ionice -c3 nix build --inputs-from . \
        'nixpkgs#libfaketime' --print-out-paths --no-link 2>/dev/null | tail -1) ||
        die "libfaketime introuvable via nix build"
fi
FT_SO=$LIBFAKETIME/lib/libfaketime.so.1
[ -f "$FT_SO" ] || die "libfaketime introuvable ($FT_SO)"

# ---------------------------------------------------------------------------
# Xvfb dédié (jamais l'écran de l'utilisateur) ; DISPLAY exporté dans ce shell.
# ---------------------------------------------------------------------------
D=${DISPLAY_NUM:-}
if [ -z "$D" ]; then
    n=90
    while [ "$n" -le 120 ]; do
        [ -e "/tmp/.X11-unix/X$n" ] || { D=$n; break; }
        n=$((n + 1))
    done
fi
[ -n "$D" ] || die "aucun écran virtuel libre (90..120)"
Xvfb ":$D" -screen 0 $((W + 128))x$((H + 152))x24 -nolisten tcp >"$TMP/xvfb.log" 2>&1 &
XPID=$!
sleep 2
export DISPLAY=":$D"
unset WAYLAND_DISPLAY

# ---------------------------------------------------------------------------
# Lien du plugin testé : redirigé vers CE worktree, restauré en sortie.
# ---------------------------------------------------------------------------
if [ -e "$LINK" ] || [ -L "$LINK" ]; then
    [ -L "$LINK" ] || die "$LINK existe et n'est pas un lien ; refus d'y toucher"
    ORIG=$(readlink "$LINK")
else
    LINK_NEW=1
fi
ln -sfn -- "$HERE" "$LINK"

# ---------------------------------------------------------------------------
# gabc.koplugin : celui déjà lié reste intact. Si aucun gabc utilisable
# (API + base) n'est trouvé, une copie temporaire de liens est liée à sa
# place, avec data/gregobase-office.sqlite ; elle est supprimée en sortie.
# ---------------------------------------------------------------------------
gabc_ready=0
for d in "$EMU/plugins/gabc.koplugin" "$EMU/gabc.koplugin" \
    "$KO/plugins/gabc.koplugin" "$KO/custom_plugins/gabc.koplugin"; do
    if [ -f "$d/gabc_api.lua" ] && [ -f "$d/data/gregobase-office.sqlite" ]; then
        gabc_ready=1
        break
    fi
done
if [ "$gabc_ready" = 0 ]; then
    if [ -e "$GABC_LINK" ] || [ -L "$GABC_LINK" ]; then
        die "gabc.koplugin est lié mais sans data/gregobase-office.sqlite : office chanté impossible"
    fi
    GABC_SRC=${GABC_SRC:-$KO/custom_plugins/gabc.koplugin}
    GABC_DB=${GABC_DB:-}
    [ -n "$GABC_DB" ] || die "GABC_DB manquant (base exportée GregoBase)"
    [ -f "$GABC_SRC/gabc_api.lua" ] || die "gabc.koplugin introuvable ($GABC_SRC/gabc_api.lua)"
    [ -f "$GABC_DB" ] || die "base GregoBase introuvable ($GABC_DB)"
    mkdir -p -- "$TMP/gabc.koplugin/data"
    for entry in "$GABC_SRC"/* "$GABC_SRC"/.[!.]*; do
        [ -e "$entry" ] || continue
        base=${entry##*/}
        [ "$base" = data ] && continue
        ln -sfn -- "$(readlink -f -- "$entry")" "$TMP/gabc.koplugin/$base"
    done
    # gabc.koplugin récent : son cœur vit dans engine/ ; la copie doit le
    # lier aussi (l'ancien gabc n'en a pas, un chemin absent est ignoré).
    if [ -d "$GABC_SRC/engine" ] && [ ! -e "$TMP/gabc.koplugin/engine" ]; then
        die "engine/ non lié dans la copie de gabc.koplugin ($GABC_SRC)"
    fi
    ln -sfn -- "$GABC_DB" "$TMP/gabc.koplugin/data/gregobase-office.sqlite"
    ln -sfn -- "$TMP/gabc.koplugin" "$GABC_LINK"
    GABC_NEW=1
    note "gabc.koplugin temporaire lié ($GABC_SRC, base $GABC_DB)"
fi

# ---------------------------------------------------------------------------
# HOME jetable : base liturgique partagée en lecture seule, office/cache
# propres à ce lancement, tous les autres plugins désactivés (un HOME vierge
# ferait sinon échouer l'initialisation de statistics et son traceback
# masquerait les erreurs du plugin testé).
# ---------------------------------------------------------------------------
HOMEDIR=$TMP/home
OFFDIR=$HOMEDIR/breviarium/office
mkdir -p -- "$HOMEDIR/breviarium/data" "$OFFDIR" "$HOMEDIR/breviarium/cache" \
    "$HOMEDIR/cache/gabc"
DB_SRC=${BREVDATA_DB:-$EMU/breviarium/data/current.sqlite3}
[ -f "$DB_SRC" ] || die "base liturgique introuvable ($DB_SRC)"
ln -sfn -- "$DB_SRC" "$HOMEDIR/breviarium/data/current.sqlite3"
language=$(grep -o '\["language"\] = "[^"]*"' "$EMU/settings.reader.lua" 2>/dev/null | head -1 | sed 's/.*= //')
{
    echo 'return {'
    printf '    ["language"] = %s,\n' "${language:-\"en_GB\"}"
    echo '    ["color_rendering"] = true,'
    echo '    ["plugins_disabled"] = {'
    for entry in "$EMU"/plugins/*.koplugin; do
        [ -e "$entry" ] || continue
        name=${entry##*/}
        name=${name%.koplugin}
        [ "$name" = breviarium ] && continue
        printf '        ["%s"] = true,\n' "$name"
    done
    echo '    },'
    echo '}'
} >"$HOMEDIR/settings.reader.lua"

# Réglages du plugin (LuaSettings, lu par fetch.getSettings) : avec
# EMU_RECITATIVA=1, les pièces récitées sont notées comme le ferait le menu
# « Versus et recitativa notare ».
if [ "${EMU_RECITATIVA:-}" = 1 ]; then
    printf 'return { ["cantus_recitativa"] = true, }\n' \
        >"$HOMEDIR/breviarium/settings.lua"
fi

export KO_HOME="$HOMEDIR"
export HOME="$HOMEDIR"
export TMPDIR="$TMP"
export LC_ALL=C.UTF-8
export SDL_VIDEODRIVER=x11

TEXT=$OFFDIR/$DATE.html
CANTUS=$OFFDIR/$DATE-cantus.html
LOG1=$TMP/generation.log
LOG2=$TMP/capture.log

clear_office() {
    rm -f -- "$TEXT" "$CANTUS"
    rm -rf -- "$OFFDIR/$DATE.sdr" "$OFFDIR/$DATE-cantus.sdr"
    for d in "$OFFDIR/$DATE-cantus"*.files; do
        [ -e "$d" ] && rm -rf -- "$d"
    done
    return 0
}

# Attend le premier rafraîchissement (ou une erreur Lua) dans un journal.
wait_refresh() {
    i=0
    while [ "$i" -lt 120 ]; do
        grep -q "refresh on logical rectangle" "$1" 2>/dev/null && return 0
        grep -q "luajit:" "$1" 2>/dev/null && return 1
        sleep 1
        i=$((i + 1))
    done
    return 1
}

# ---------------------------------------------------------------------------
# Lancement 1 : génération de l'office cum cantu à la date demandée.
# ---------------------------------------------------------------------------
note "génération de l'office cum cantu du $DATE (écran ${W}x${H})"
clear_office
setsid env \
    SDL_VIDEODRIVER=x11 \
    EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI="$DPI" \
    LD_LIBRARY_PATH="$SDL_LIB/lib:${LD_LIBRARY_PATH:-}" \
    LD_PRELOAD="$FT_SO" \
    FAKETIME="@$DATE 10:00:00" \
    FAKETIME_DONT_FAKE_MONOTONIC=1 \
    nice -n 19 ionice -c3 \
    timeout -k 10 300 sh -c 'cd "$1" && exec ./luajit reader.lua -d "$2"' \
    sh "$EMU" "$HOMEDIR" >>"$LOG1" 2>&1 &
EPID=$!

# Seul le HTML cum cantu est attendu : c'est lui qui est capturé ensuite.
# Le HTML texte n'est qu'un intermédiaire, et il peut disparaître avant même
# que le cum cantu n'apparaisse : à la fin de la génération cantus,
# fetch.purgeOldOffices compare les mtime réels des fichiers à os.time, que
# libfaketime avance à la date demandée ; pour une date future, l'office
# texte vient d'être écrit mais paraît vieux de plus de trois jours et est
# supprimé (mesuré : texte présent de t=25 s à t=40 s, cum cantu écrit à
# t=41 s). Exiger les deux simultanément ne réussissait donc jamais pour
# une autre date que le jour réel.
t0=$(date +%s)
gen_ok=0
while :; do
    if [ -s "$CANTUS" ]; then gen_ok=1; break; fi
    if ! kill -0 "$EPID" 2>/dev/null; then break; fi
    if grep -q "generatio officii defecit\|luajit:" "$LOG1" 2>/dev/null; then break; fi
    if [ $(( $(date +%s) - t0 )) -ge 290 ]; then break; fi
    sleep 2
done
kill_group "$EPID"
EPID=

if [ "$gen_ok" != 1 ]; then
    echo "emulateur_office: ÉCHEC : office cum cantu non généré sous 300 s (journal : $LOG1)" >&2
    tail -20 "$LOG1" >&2
    exit 2
fi
if ! grep -q '<div class="cantus">' "$CANTUS"; then
    echo "emulateur_office: ÉCHEC : $CANTUS ne contient aucune partition" >&2
    exit 2
fi
if grep -q "Traceback\|attempt to\|luajit:\|stack traceback" "$LOG1"; then
    echo "emulateur_office: ÉCHEC : erreur Lua pendant la génération (journal : $LOG1)" >&2
    grep -n -B1 -A8 "luajit:\|attempt to\|stack traceback\|Traceback" "$LOG1" | head -40 >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Lancement 2 : ouverture directe du HTML généré et capture des pages.
# ---------------------------------------------------------------------------
note "capture des pages : $PAGES"
rm -rf -- "$OFFDIR/$DATE-cantus.sdr"
setsid env \
    SDL_VIDEODRIVER=x11 \
    EMULATE_READER_W="$W" EMULATE_READER_H="$H" EMULATE_READER_DPI="$DPI" \
    LD_LIBRARY_PATH="$SDL_LIB/lib:${LD_LIBRARY_PATH:-}" \
    nice -n 19 ionice -c3 \
    timeout -k 10 300 sh -c 'cd "$1" && exec ./luajit reader.lua -d "$2"' \
    sh "$EMU" "$CANTUS" >>"$LOG2" 2>&1 &
EPID=$!

if ! wait_refresh "$LOG2"; then
    echo "emulateur_office: ÉCHEC : l'émulateur n'a pas ouvert $CANTUS (journal : $LOG2)" >&2
    tail -20 "$LOG2" >&2
    exit 2
fi
sleep 4
for w in $(xdotool search --onlyvisible --name . 2>/dev/null); do
    xdotool windowmove "$w" 0 0 2>/dev/null
done
sleep 1
WID=$(xdotool search --onlyvisible --name . 2>/dev/null | head -1)
[ -n "$WID" ] || die "fenêtre de l'émulateur introuvable (xdotool)"

# Dialogue « Go to page » : menu (barre du haut), puis 6 × Down jusqu'à
# l'entrée, Return, numéro, Return. Vérifié sur ce KOReader : l'ordre du menu
# est Table of contents, Bookmarks, Settings, Book map, Page browser,
# Go to page, …
goto_page() {
    xdotool mousemove $((W / 2)) 25 click 1
    sleep 2
    xdotool key --delay 200 Down Down Down Down Down Down
    sleep 1
    xdotool key Return
    sleep 1
    xdotool type --delay 80 "$1"
    sleep 1
    xdotool key Return
    sleep 3
    # crengine journalise la page réellement atteinte : une page hors document
    # est silencieusement ramenée à la dernière, ce qui produirait une capture
    # fausse (p9999.png montrant la page 137). Jamais un faux OK.
    effective=$(grep -o "CreDocument: goto page [0-9]*" "$LOG2" | tail -1 | grep -o '[0-9]*$')
    if [ "$effective" != "$1" ]; then
        echo "emulateur_office: ÉCHEC : page $1 demandée, page ${effective:-?} atteinte (hors document ?)" >&2
        return 1
    fi
    return 0
}

first=1
for p in $PAGES; do
    if [ "$p" != 1 ] || [ "$first" != 1 ]; then
        goto_page "$p" || exit 2
        if grep -q "page number too high: $p!" "$LOG2"; then
            echo "emulateur_office: ÉCHEC : page $p au-delà du document" >&2
            exit 2
        fi
    fi
    first=0
    shot=$(printf 'p%03d.png' "$p")
    import -window "$WID" "$OUT/$shot" 2>>"$TMP/import.log" ||
        { echo "emulateur_office: ÉCHEC : capture $shot impossible" >&2; exit 2; }
    note "capturé $OUT/$shot"
done

kill_group "$EPID"
EPID=

# Journal des deux lancements, pour le dossier de sortie.
{
    echo "=== génération ($DATE) ==="
    cat -- "$LOG1"
    echo "=== capture ==="
    cat -- "$LOG2"
} >"$OUT/emulateur.log"

if grep -q "Traceback\|attempt to\|luajit:\|stack traceback" "$LOG2"; then
    echo "emulateur_office: ÉCHEC : erreur Lua pendant la capture (journal : $LOG2)" >&2
    grep -n -B1 -A8 "luajit:\|attempt to\|stack traceback\|Traceback" "$LOG2" | head -40 >&2
    exit 1
fi

note "OK : captures dans $OUT (journal $OUT/emulateur.log)"
exit 0
