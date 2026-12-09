#!/usr/bin/env bash
set -euo pipefail

# Lance un script Lua du plugin avec le luajit de l'émulateur KOReader déjà
# construit, dans l'environnement du devShell KOReader. Remplace les deux
# apps de l'ancienne flake KOReader (smoketest et gencorpus).
#
#   dev-tools/emu-luajit.sh <script.lua> [args...]
#
# KOROOT : racine du checkout KOReader (requis).

KOREADER=${KOROOT:-}
if [ -z "$KOREADER" ]; then
  printf '%s: KOROOT manquant (racine du checkout KOReader)\n' "$0" >&2
  exit 2
fi

emulator=( "$KOREADER"/koreader-emulator-*/koreader )
if [ ! -x "${emulator[0]}/luajit" ]; then
  printf '%s: no emulator build found — run '\''nix run .#build'\'' first\n' "$0" >&2
  exit 1
fi

if (( $# < 1 )); then
  printf 'usage: %s <script.lua> [args...]\n' "$0" >&2
  exit 2
fi

plugin_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
script=$1
shift
if [[ $script != /* ]]; then
  script="$plugin_root/$script"
fi

cd -- "${emulator[0]}"
exec nix develop "$KOREADER#emulator" -c ./luajit "$script" "$@"
