#!/usr/bin/env bash
# Lance la suite busted du plugin breviarium contre un émulateur KOReader
# construit, sans passer par `nix run .#test`.
#
#   dev-tools/runspec.sh [args busted supplémentaires]
#
# Pourquoi ce script : le dépôt koreader parent a supprimé (commit 91fbe1ba8)
# les liens spec/unit/breviarium_spec.lua et spec/unit/breviarium_fixtures,
# donc `nix run .#test -- front breviarium` répond « test name does not match
# any test » ; et `nix run .#test` n'exporte pas CUSTOM_PLUGINS=1, d'où
# « ln: .../plugins: cannot overwrite directory » quand l'émulateur a été
# construit avec les plugins personnalisés.
#
# Principe : reconstruire une suite privée spec/brev-<pid> dans le dossier de
# build de l'émulateur (spec/config.lua découvre toute suite spec/<nom>/unit)
# dont l'arborescence laisse le spec calculer
# plugin_path = spec_dir .. "../../custom_plugins/breviarium.koplugin".
# Le plugin testé est celui de CE dépôt (donc du worktree courant).
#
# Le nom de la suite porte le PID : le dossier de build est partagé par tous
# les worktrees, et un nom fixe (spec/brev) faisait que deux lancements
# simultanés se volaient le lien — le trap du premier supprimait la suite
# pendant que le second la lisait, d'où une cascade de « No such file or
# directory » sur les fixtures relatives en cours de suite (constaté le
# 2026-11-22 : deux agents, un run complet + un run filtré).
#
# KOREADER_DIR : racine du checkout koreader (défaut : deux niveaux au-dessus
# du plugin ; à renseigner depuis un worktree, où ce défaut ne pointe pas sur
# koreader).
#
# GABC : dossier d'un gabc.koplugin, ajouté en fin de LUA_PATH (après les
# chemins du plugin, que le spec ajoute en tête) avec son sous-dossier
# engine/ s'il existe. Sert à éprouver les specs cantus/psalmodia contre un
# gabc donné, ancien (modules à la racine) ou récent (cœur dans engine/) :
#   GABC=<gabc.koplugin> dev-tools/runspec.sh --filter="render cantus"
#
# Rappel : après édition de spec/unit/breviarium_spec.moon, recompiler
#   moonc -p spec/unit/breviarium_spec.moon > spec/unit/breviarium_spec.lua
# sans quoi busted charge le .lua commité et fait tourner les anciennes
# assertions en silence.
#
# Priorité : le luajit/xvfb-run final tourne sous « nice -n 19 ionice -c3 »
# (machine partagée).
set -euo pipefail

PLUGIN=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
KO=${KOREADER_DIR:-$(cd -- "$PLUGIN/../.." && pwd -P)}
EMU=$KO/koreader-emulator-x86_64-unknown-linux-gnu-debug/koreader
SUITE=brev-$$
SUITE_LINK=$EMU/spec/$SUITE

die() {
    echo "runspec: $*" >&2
    exit 2
}

command -v nix >/dev/null || die "nix introuvable"
command -v nix-shell >/dev/null || die "nix-shell introuvable"

[ -f "$KO/flake.nix" ] ||
    die "racine koreader introuvable ($KO, pas de flake.nix) — renseigner KOREADER_DIR"
[ -x "$EMU/luajit" ] ||
    die "émulateur absent ($EMU) — construire d'abord : nix run .#build (dans $KO)"
[ -d "$EMU/spec" ] || die "pas de dossier spec dans l'émulateur ($EMU/spec)"
[ -f "$PLUGIN/spec/unit/breviarium_spec.lua" ] ||
    die "$PLUGIN/spec/unit/breviarium_spec.lua absent (recompiler le .moon ?)"
[ -d "$PLUGIN/spec/unit/breviarium_fixtures" ] ||
    die "$PLUGIN/spec/unit/breviarium_fixtures absent"
[ -f "$KO/spec/unit/commonrequire.lua" ] ||
    die "$KO/spec/unit/commonrequire.lua absent — KOREADER_DIR incorrect ?"

echo "runspec: rappel — recompiler spec/unit/breviarium_spec.lua depuis le .moon (moonc -p) après toute édition." >&2
if [ -f "$PLUGIN/spec/unit/breviarium_spec.moon" ] &&
    [ "$PLUGIN/spec/unit/breviarium_spec.moon" -nt "$PLUGIN/spec/unit/breviarium_spec.lua" ]; then
    echo "runspec: ATTENTION — breviarium_spec.moon est plus récent que breviarium_spec.lua :" >&2
    echo "runspec:   moonc -p spec/unit/breviarium_spec.moon > spec/unit/breviarium_spec.lua" >&2
fi

F=$(mktemp -d "${TMPDIR:-/tmp}/breviarium-runspec.XXXXXX")
cleanup() {
    rm -f -- "$SUITE_LINK"
    rm -rf -- "$F"
}
trap cleanup EXIT

mkdir -p -- "$F/spec/unit" "$F/custom_plugins" "$F/kohome"

# Le spec calcule plugin_path depuis spec_dir : on lui donne le plugin de ce
# dépôt, pas celui de KOREADER_DIR (sinon un worktree testerait le checkout
# principal).
ln -s -- "$PLUGIN" "$F/custom_plugins/breviarium.koplugin"
ln -s -- \
    "$PLUGIN/spec/unit/breviarium_spec.lua" \
    "$PLUGIN/spec/unit/breviarium_fixtures" \
    "$KO/spec/unit/commonrequire.lua" \
    "$F/spec/unit/"

# Suite privée dans le dossier de build (jamais dans le dépôt).
ln -sfn -- "$F/spec" "$SUITE_LINK"

# SDL3 épinglé par le flake : nix-build '<nixpkgs>' sortirait un glibc
# incompatible.
SDL=$(cd -- "$KO" && nix build --inputs-from . 'nixpkgs#sdl3.lib' --print-out-paths --no-link)
[ -n "$SDL" ] && [ -d "$SDL/lib" ] || die "SDL3 introuvable via nix build (dans $KO)"

# Arguments transmis au busted interne, sans ré-interpolation fragile : un
# fichier NUL-séparé, relu dans la fonction exportée.
: >"$F/args"
for arg in "$@"; do
    printf '%s\0' "$arg" >>"$F/args"
done

run_busted() {
    local -a extra=()
    local -a lowpri=(nice -n 19)
    local arg gabc_path=
    if [ -n "${GABC:-}" ]; then
        gabc_path="$GABC/?.lua;$GABC/?/init.lua;$GABC/engine/?.lua;$GABC/engine/?/init.lua"
    fi
    if command -v ionice >/dev/null 2>&1; then
        lowpri=(nice -n 19 ionice -c3)
    fi
    if [ -s "$F/args" ]; then
        while IFS= read -r -d '' arg; do
            extra+=("$arg")
        done <"$F/args"
    fi
    cd -- "$EMU" || return 1
    "${lowpri[@]}" xvfb-run -a env \
        LD_LIBRARY_PATH="$SDL/lib" \
        LUA_CPATH='?.so;common/?.so;spec/rocks/lib/lua/5.1/?.so' \
        LUA_PATH="?.lua;common/?.lua;frontend/?.lua;spec/rocks/share/lua/5.1/?.lua;spec/rocks/share/lua/5.1/?/init.lua${gabc_path:+;$gabc_path}" \
        TESSDATA_PREFIX="$EMU/data" \
        KO_HOME="$F/kohome" \
        ./luajit -e 'require "busted.runner" {standalone = false}' /dev/null \
        --output=gtest \
        --run="$SUITE" \
        --config-file=spec/config.lua \
        --exclude-tags=notest \
        --helper=spec/helper.lua \
        --loaders=lua \
        --lazy \
        ${extra[@]+"${extra[@]}"}
}
export -f run_busted
export SDL EMU F SUITE

# Xvfb headless obligatoire : jamais l'écran de l'utilisateur.
nix-shell -p xvfb-run --run 'run_busted'
