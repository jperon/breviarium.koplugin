#!/usr/bin/env bash
# Test de fumée de l'interface breviarium DANS L'ÉMULATEUR KOReader.
# Aucune fenêtre sur l'écran de l'utilisateur : Xvfb uniquement.
#
#   dev-tools/smoke_ui.sh <répertoire-de-sortie> [étape ...]
#
# Le répertoire de sortie contient :
#   koreader/     copie isolée de l'émulateur (liens symboliques absolus)
#   home/         HOME jettable (réglages, données, fichiers d'office)
#   emulateur.log journal complet de l'émulateur
#   00-start.png, puis une PNG par étape "shot NOM"
#
# Étapes (même grammaire que boardgames.koplugin/test/smoke_emulateur.sh) :
#   click X Y   clic gauche dans le repère KOReader (fenêtre remise en 0,0)
#   wait S      attendre S secondes
#   shot NOM    capture de l'écran virtuel -> <sortie>/NOM.png
#   key K       touche xdotool
#   type TEXTE  frappe TEXTE (xdotool type ; pas d'espace)
#   hold X Y    appui long (1,5 s)
#
# Le plugin testé est TOUJOURS celui du dépôt contenant ce script : la copie
# isolée de l'émulateur a son propre répertoire plugins/ dont le lien
# breviarium.koplugin pointe sur ce dépôt. L'installation partagée n'est pas
# modifiée. Le journal doit contenir "FM loaded plugin breviarium at
# plugins/breviarium.koplugin" : avec le contrôle du lien ci-dessous, cela
# prouve que c'est bien ce worktree qui a été chargé.
#
# Les données liturgiques sont lues (jamais écrites) depuis
# $BREVDATA_SRC/current.sqlite3 (défaut : verif-office/brevdata). Seuls le
# terminal et les réglages de la copie jettable sont modifiés.
#
# Codes de sortie : 0 = parcours sans erreur Lua ; 1 = erreur Lua détectée ;
# 2 = émulateur non démarré / mauvais plugin chargé / paramètre invalide.
#
# Variables : KOROOT (racine du checkout KOReader), BREVDATA_SRC, SMOKE_W,
# SMOKE_H (défaut 800x1100).
#
# Options désactivées par défaut :
#   SMOKE_GABC=1        lie aussi gabc.koplugin (API de gravure) dans la copie
#                       jetable, pour tester « Officium cum cantu… ». La base
#                       exportée est liée dans un data/ du lien : ni le dépôt
#                       gabc ni l'installation partagée ne sont modifiés.
#                       GABC_SRC / GABC_DB surchargent le plugin et la base.
#   SMOKE_FAKETIME="AAAA-MM-JJ HH:MM:SS"
#                       lance l'émulateur à cette date (libfaketime, préchargé
#                       par LD_PRELOAD), pour ouvrir un office d'un autre jour
#                       que celui de la machine. FAKETIME_DONT_FAKE_MONOTONIC
#                       garde les horloges monotones réelles (pas de blocage
#                       des temporisations).
set -u

PLUGIN=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
KOROOT=${KOROOT:-$(cd -- "$PLUGIN/../.." && pwd -P)}
EMU=$KOROOT/koreader-emulator-x86_64-unknown-linux-gnu-debug/koreader
OUT=${1:?répertoire de sortie manquant}
shift
BREVDATA_SRC=${BREVDATA_SRC:-}

die() { echo "smoke_ui: $*" >&2; exit 2; }
[ -n "$BREVDATA_SRC" ] || die "BREVDATA_SRC manquant (dossier brevdata de divinum-officium)"
[ -x "$EMU/luajit" ] || die "émulateur introuvable ($EMU/luajit)"
[ -f "$EMU/reader.lua" ] || die "reader.lua introuvable dans $EMU"
[ -f "$BREVDATA_SRC/data/current.sqlite3" ] || die "base liturgique introuvable ($BREVDATA_SRC/data/current.sqlite3)"
[ -f "$PLUGIN/main.lua" ] || die "plugin non compilé ($PLUGIN/main.lua)"
command -v nix >/dev/null || die "nix introuvable"
command -v xdotool >/dev/null || die "xdotool introuvable"
command -v Xvfb >/dev/null || die "Xvfb introuvable"
command -v import >/dev/null || die "import (ImageMagick) introuvable"

mkdir -p -- "$OUT"
OUT=$(cd -- "$OUT" && pwd -P)
LOG="$OUT/emulateur.log"
EMU_COPY="$OUT/koreader"
HOME_DIR="$OUT/home"

# ---------------------------------------------------------------------------
# Copie isolée de l'émulateur : seuls les liens sont copiés, les répertoires
# où KOReader peut écrire sont recréés vides. Les liens relatifs de l'émulateur
# sont résolus en absolus, sinon ils pointeraient dans le vide depuis $OUT.
# ---------------------------------------------------------------------------
mkdir -p -- "$EMU_COPY/plugins" "$EMU_COPY/cache" "$EMU_COPY/data" \
    "$EMU_COPY/settings" "$EMU_COPY/screenshots" "$EMU_COPY/ota"
for entry in "$EMU"/* "$EMU"/.[!.]*; do
    [ -e "$entry" ] || continue
    base=${entry##*/}
    case "$base" in
        .|..|plugins|cache|data|settings|screenshots|ota) continue ;;
    esac
    ln -sfn -- "$(readlink -f -- "$entry")" "$EMU_COPY/$base"
done
for entry in "$EMU"/plugins/*; do
    [ -e "$entry" ] || continue
    ln -sfn -- "$(readlink -f -- "$entry")" "$EMU_COPY/plugins/${entry##*/}"
done
ln -sfn -- "$PLUGIN" "$EMU_COPY/plugins/breviarium.koplugin"
[ "$(readlink -f -- "$EMU_COPY/plugins/breviarium.koplugin")" = "$PLUGIN" ] ||
    die "le lien du plugin ne pointe pas sur $PLUGIN"

# ---------------------------------------------------------------------------
# gabc.koplugin (optionnel) : lien vers l'installation, plus un data/ local
# qui pointe la base exportée. Le plugin d'origine n'est jamais écrit.
# ---------------------------------------------------------------------------
if [ "${SMOKE_GABC:-}" = 1 ]; then
    GABC_SRC=${GABC_SRC:-$KOROOT/custom_plugins/gabc.koplugin}
    GABC_DB=${GABC_DB:-}
    [ -n "$GABC_DB" ] || die "GABC_DB manquant (base exportée GregoBase)"
    [ -d "$GABC_SRC" ] || die "gabc.koplugin introuvable ($GABC_SRC)"
    [ -f "$GABC_SRC/gabc_api.lua" ] || die "API gabc absente ($GABC_SRC/gabc_api.lua)"
    [ -f "$GABC_DB" ] || die "base gabc introuvable ($GABC_DB)"
    GABC_LINK="$OUT/gabc.koplugin"
    rm -rf -- "$GABC_LINK"
    mkdir -p -- "$GABC_LINK/data"
    for entry in "$GABC_SRC"/* "$GABC_SRC"/.[!.]*; do
        [ -e "$entry" ] || continue
        base=${entry##*/}
        [ "$base" = data ] && continue
        ln -sfn -- "$(readlink -f -- "$entry")" "$GABC_LINK/$base"
    done
    # gabc.koplugin récent : son cœur vit dans engine/ ; la copie doit le
    # lier aussi (l'ancien gabc n'en a pas, un chemin absent est ignoré).
    if [ -d "$GABC_SRC/engine" ] && [ ! -e "$GABC_LINK/engine" ]; then
        die "engine/ non lié dans la copie de gabc.koplugin ($GABC_SRC)"
    fi
    ln -sfn -- "$GABC_DB" "$GABC_LINK/data/gregobase-office.sqlite"
    ln -sfn -- "$GABC_LINK" "$EMU_COPY/plugins/gabc.koplugin"
    echo "smoke_ui: gabc.koplugin lié ($GABC_SRC, base $GABC_DB)" >&2
fi

# Date simulée (optionnelle) : libfaketime préchargé dans l'émulateur seul.
FAKETIME_PRELOAD=
if [ -n "${SMOKE_FAKETIME:-}" ]; then
    FT=$(nix build --no-link --print-out-paths 'nixpkgs#libfaketime' 2>/dev/null | tail -1)
    [ -n "$FT" ] && [ -f "$FT/lib/libfaketime.so.1" ] || die "libfaketime introuvable"
    FAKETIME_PRELOAD="$FT/lib/libfaketime.so.1"
    echo "smoke_ui: date simulée $SMOKE_FAKETIME (libfaketime)" >&2
fi

# ---------------------------------------------------------------------------
# HOME jettable : la base de données du port est partagée en lecture seule ;
# office/, cache/ et settings.lua sont propres à ce lancement.
# ---------------------------------------------------------------------------
# SMOKE_REUSE=1 conserve un HOME existant : permet de relancer l'émulateur
# sur le même répertoire pour vérifier la persistance des réglages.
if [ "${SMOKE_REUSE:-}" != 1 ] || [ ! -d "$HOME_DIR/breviarium" ]; then
    mkdir -p -- "$HOME_DIR/breviarium/data" "$HOME_DIR/breviarium/cache" \
        "$HOME_DIR/breviarium/office" "$HOME_DIR/breviarium/plugins"
    ln -sfn -- "$BREVDATA_SRC/data/current.sqlite3" "$HOME_DIR/breviarium/data/current.sqlite3"
    fetched_at=$(grep -o '\["fetched_at"\] = [0-9]*' "$BREVDATA_SRC/settings.lua" | grep -o '[0-9]*' | head -1)
    content_length=$(grep -o '\["content_length"\] = [0-9]*' "$BREVDATA_SRC/settings.lua" | grep -o '[0-9]*' | head -1)
    {
        echo 'return {'
        printf '    ["fetched_at"] = %s,\n' "${fetched_at:-$(date +%s)}"
        printf '    ["content_length"] = %s,\n' "${content_length:-0}"
        echo '}'
    } >"$HOME_DIR/breviarium/settings.lua"
    # Tous les plugins autres que breviarium sont désactivés : un HOME vierge
    # fait échouer l'initialisation de statistics (table SQLite absente), dont le
    # stack traceback ferait échouer le test à tort. On garde le langage de
    # l'émulateur pour que les libellés de menu soient ceux de l'utilisateur.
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
    } >"$HOME_DIR/settings.reader.lua"
else
    echo "smoke_ui: réutilisation du HOME $HOME_DIR (SMOKE_REUSE=1)"
fi

# SDL3 est épinglé par le flake : 'nix-build <nixpkgs>' donnerait un glibc
# incompatible. Même méthode que dev-tools/runspec.sh.
SDL=$(cd -- "$KOROOT" && nice -n 19 ionice -c3 nix build --inputs-from . 'nixpkgs#sdl3.lib' --print-out-paths --no-link) ||
    die "SDL3 introuvable via nix build"
[ -d "$SDL/lib" ] || die "bibliothèque SDL3 introuvable ($SDL/lib)"

# Xvfb dédié : le DISPLAY est exporté dans CE shell, sinon xdotool/import
# tourneraient sans écran (xvfb-run ne l'exporterait qu'à son enfant).
if [ -n "${DISPLAY_NUM:-}" ]; then D=$DISPLAY_NUM
else
    D=
    for n in $(seq 90 120); do
        [ -e "/tmp/.X11-unix/X$n" ] || { D=$n; break; }
    done
fi
[ -n "$D" ] || die "aucun écran virtuel libre (90..120)"
exec 9>"$OUT/.lock"
flock 9
Xvfb ":$D" -screen 0 1100x1500x24 -nolisten tcp >"$OUT/xvfb.log" 2>&1 &
XPID=$!
sleep 2

EPID=
XPID=$XPID
cleanup() {
    # Ne tue que les processus créés ci-dessous (groupe setsid + Xvfb).
    [ -n "$EPID" ] && kill -- "-$EPID" 2>/dev/null
    [ -n "$XPID" ] && kill "$XPID" 2>/dev/null
}
trap cleanup EXIT INT TERM

: >"$LOG"
# KO_HOME, pas HOME : sans lui DataStorage:getDataDir() vaut "." (le cwd de
# l'émulateur) et les réglages jettable ci-dessus seraient ignorés.
export KO_HOME="$HOME_DIR"
export HOME="$HOME_DIR"
export DISPLAY=":$D"
export TMPDIR="$OUT"
export LC_ALL=en_US.UTF-8
export SDL_VIDEODRIVER=x11
unset WAYLAND_DISPLAY

setsid env \
    LD_LIBRARY_PATH="$SDL/lib:${LD_LIBRARY_PATH:-}" \
    LD_PRELOAD="${FAKETIME_PRELOAD:-}" \
    FAKETIME="${SMOKE_FAKETIME:-}" \
    FAKETIME_DONT_FAKE_MONOTONIC=1 \
    EMULATE_READER_W=${SMOKE_W:-800} EMULATE_READER_H=${SMOKE_H:-1100} \
    EMULATE_READER_DPI=160 \
    nice -n 19 ionice -c3 \
    sh -c 'cd "$1" && exec ./luajit reader.lua -d "$2"' sh \
    "$EMU_COPY" "$HOME_DIR" >"$LOG" 2>&1 &
EPID=$!

# Attente du premier rafraîchissement (jamais de faux OK).
i=0
while [ "$i" -lt 120 ]; do
    grep -q "refresh on logical rectangle" "$LOG" 2>/dev/null && break
    grep -q "luajit:" "$LOG" 2>/dev/null && break
    sleep 1
    i=$((i+1))
done
sleep 3
if ! grep -q "refresh on logical rectangle" "$LOG"; then
    echo "smoke_ui: ÉCHEC — l'émulateur n'a pas démarré (journal : $LOG)" >&2
    tail -25 "$LOG" >&2
    exit 2
fi

# Fenêtre remise à (0,0) : les clics sont alors dans le repère KOReader.
for w in $(xdotool search --onlyvisible --name . 2>/dev/null); do
    xdotool windowmove "$w" 0 0 2>/dev/null
done
sleep 1
import -window root "$OUT/00-start.png" 2>>"$OUT/import.log"

if ! grep -Fq "FM loaded plugin breviarium at plugins/breviarium.koplugin" "$LOG"; then
    echo "smoke_ui: ÉCHEC — le plugin chargé n'est pas celui de $PLUGIN (journal : $LOG)" >&2
    grep -n "Plugin loaded\|breviarium" "$LOG" | tail -20 >&2
    exit 2
fi

run_step() {
    set -- $1
    case "$1" in
        click) xdotool mousemove "$2" "$3" click 1; sleep 1 ;;
        wait)  sleep "$2" ;;
        shot)  import -window root "$OUT/$2.png" 2>>"$OUT/import.log" ;;
        key)   xdotool key "$2"; sleep 1 ;;
        type)  xdotool type --clearmodifiers --delay 12 "$2"; sleep 1 ;;
        hold)  xdotool mousemove "$2" "$3" mousedown 1; sleep 1.5; xdotool mouseup 1; sleep 2 ;;
        *)     echo "smoke_ui: étape inconnue : $*" >&2 ;;
    esac
}
for etape in "$@"; do run_step "$etape"; done

# Laisse les événements asynchrones (fermeture de document, etc.) s'achever
# avant d'analyser le journal : le SIGTERM du nettoyage n'intervient qu'après.
sleep 8
import -window root "$OUT/final.png" 2>>"$OUT/import.log"
FILTER_LOG="$OUT/.parcours-filtre.log"
cp -- "$LOG" "$FILTER_LOG"

# Désaccord connu de l'émulateur : son frontend (commit 0deae5003, 2026-10-09)
# appelle getEPubCFIFromXPointer(), absente de la libkoreader-cre.so construite
# le 17 septembre (sous-module base plus ancien). Ce n'est NI un défaut du
# plugin NI un défaut de KOReader cohérent : on avertit et on ignore CETTE
# seule erreur quand le symbole manque dans la lib. Toute autre erreur Lua
# reste un échec ; si le symbole existe, l'erreur redevient un échec.
CRE_SO="$EMU_COPY/libs/libkoreader-cre.so"
if ! strings "$CRE_SO" 2>/dev/null | grep -q getEPubCFIFromXPointer; then
    if grep -q "getEPubCFIFromXPointer.*a nil value" "$FILTER_LOG"; then
        echo "smoke_ui: AVERTISSEMENT — libkoreader-cre.so sans getEPubCFIFromXPointer : erreur connue de fermeture ignorée (frontend 0deae5003 plus récent que la lib ; pas un défaut du plugin)." >&2
        awk '
            /getEPubCFIFromXPointer.*a nil value/ { skipping=1; next }
            skipping && /^stack traceback:/ { next }
            skipping && /^\t/ { next }
            skipping { skipping=0 }
            { print }
        ' "$FILTER_LOG" >"$FILTER_LOG.tmp"
        mv -- "$FILTER_LOG.tmp" "$FILTER_LOG"
    fi
fi
if grep -q "Traceback\|attempt to\|luajit:\|stack traceback" "$FILTER_LOG"; then
    echo "smoke_ui: ÉCHEC — erreur Lua dans l'émulateur (journal : $LOG)" >&2
    grep -n -B1 -A8 "luajit:\|attempt to\|stack traceback\|Traceback" "$FILTER_LOG" | head -60 >&2
    exit 1
fi
echo "smoke_ui: OK — journal sans erreur non connue ($LOG) ; captures dans $OUT"
exit 0
