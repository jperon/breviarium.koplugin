#!/usr/bin/env bash
# Génère le corpus de référence epubgen2 (365 jours × 8 heures) à partir d'un
# worktree détaché, en lecture seule, de la branche voulue du checkout
# divinum-officium. Mise en page identique à gencorpus.lua :
# <outdir>/<AAAA-MM-JJ>/<Hora>.html.
#
#   dev-tools/gencorpus_ref.sh <outdir> [année=2026] [ref] [jobs=2]
#
# Les perl tournent sous « nice -n 19 ionice -c3 » (machine partagée) ; garder
# jobs bas par défaut.
#
# Variable DO_REPO : checkout source de divinum-officium (requis).
# Variable DO_REF : référence par défaut du 3e argument (requis s'il est omis).
# Variable REF_DATES : liste optionnelle de dates ISO (séparées par des espaces)
#   pour ne générer que ces jours-là (essai réduit ; défaut : toute l'année).
set -euo pipefail
OUT=${1:?outdir}; YEAR=${2:-2026}; REF=${3:-${DO_REF:-}}; JOBS=${4:-2}
REPO=${DO_REPO:-}
[ -n "$REPO" ] || { echo "gencorpus_ref: DO_REPO manquant (checkout de divinum-officium)" >&2; exit 2; }
[ -n "$REF" ] || { echo "gencorpus_ref: référence manquante : 3e argument ou DO_REF" >&2; exit 2; }
WT=$(mktemp -d "${TMPDIR:-/tmp}/do_ref.XXXXXX")
trap 'git -C "$REPO" worktree remove --force "$WT" >/dev/null 2>&1 || true' EXIT
git -C "$REPO" worktree add -q --detach "$WT" "$REF"
echo "référence : $(git -C "$WT" log -1 --format='%h %cs %s')" >&2
mkdir -p "$OUT"
git -C "$WT" log -1 --format='%H' > "$OUT/REF_COMMIT"
export WT OUT
gen() {
  local iso=$1 hora=$2 y m d
  local -a lowpri=(nice -n 19)
  if command -v ionice >/dev/null 2>&1; then
    lowpri=(nice -n 19 ionice -c3)
  fi
  IFS=- read -r y m d <<<"$iso"
  mkdir -p "$OUT/$iso"
  [ -s "$OUT/$iso/$hora.html" ] && return 0
  (cd "$WT/standalone/tools/epubgen2" &&
    timeout 120 "${lowpri[@]}" prlimit --as=2000000000 perl EofficiumXhtml.pl \
      command=pray"$hora" date1=$((10#$m))-$((10#$d))-"$y" \
      "version=Rubrics 1960 - 1960" lang2=none \
      >"$OUT/$iso/$hora.html.tmp" 2>>"$OUT/$iso/$hora.err") &&
    mv "$OUT/$iso/$hora.html.tmp" "$OUT/$iso/$hora.html"
  [ -s "$OUT/$iso/$hora.err" ] || rm -f "$OUT/$iso/$hora.err"
}
export -f gen
if [ -n "${REF_DATES:-}" ]; then
  read -r -a DATES <<<"$REF_DATES"
else
  DATES=()
  for ((i = 0; i < 366; i++)); do
    iso=$(date -d "$YEAR-01-01 + $i day" +%F)
    [ "${iso:0:4}" = "$YEAR" ] || break
    DATES+=("$iso")
  done
fi
for iso in "${DATES[@]}"; do
  for h in Matutinum Laudes Prima Tertia Sexta Nona Vespera Completorium; do
    echo "$iso $h"
  done
done | nix-shell -p perl perlPackages.CGI --run "xargs -P $JOBS -n 2 bash -c 'gen \"\$0\" \"\$1\"'"
echo "fait : $(find "$OUT" -name '*.html' | wc -l) pages, $(find "$OUT" -name '*.err' | wc -l) avec stderr" >&2
