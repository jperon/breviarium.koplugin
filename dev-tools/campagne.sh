#!/usr/bin/env bash
# Campagne de vérification exhaustive de l'Office divin : étapes 1 et 2 du plan
# (docs/agents/todo.md), année par année, dans l'ordre de risque de annees_couverture.
#
#   dev-tools/campagne.sh <racine> [nb_annees|all] [annee...]
#
# <racine> doit être sous /home (jamais /tmp, plein). Les travaux intermédiaires
# vont dans <racine>/tmp (exporté comme TMPDIR) et les données du port dans
# <racine>/brevdata. Sans année explicite, on prend les nb_annees premières
# lignes de dev-tools/annees_couverture (ou toutes avec « all », valeur par
# défaut si l'argument est omis). Chaque sous-étape est reprise si son fichier
# de fin existe. CAMPAGNE_JOURS (dates ISO séparées par des espaces) restreint
# les étapes 2 à 4 à ces jours, pour un essai rapide.
#
# Variables d'environnement :
#   DO_REPO  checkout source de divinum-officium (défaut : voir plus bas) ;
#   DO_REF   référence git de DO utilisée pour le corpus de référence
#            (étape 2 ; défaut : origin/master). Passer la branche de
#            référence du fork pour comparer le port aux mêmes données
#            locales que celles qu'il embarque.
set -euo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$HERE"

DEFAULT_BREVDATA=${BREVDATA_SRC:-}
KOREADER_DIR=${KOREADER_DIR:-$(cd -- "$HERE/../.." && pwd -P)}
DO_REPO=${DO_REPO:-}
# Référence DO du corpus de référence. Le port embarque les données d'une
# branche donnée ; comparer à une autre branche fabrique des écarts de
# calendrier entiers (fêtes locales présentes d'un seul côté).
DO_REF=${DO_REF:-origin/master}
HORAS=(Matutinum Laudes Prima Tertia Sexta Nona Vespera Completorium)

die() { printf '[campagne] ERREUR : %s\n' "$*" >&2; exit 2; }
log() { printf '[campagne] %s %s\n' "$(date '+%F %T')" "$*" >&2; }

LOWP=(nice -n 19)
command -v ionice >/dev/null 2>&1 && LOWP+=(ionice -c3)

# --- Arguments : racine, sélection des années -------------------------------
[[ $# -ge 1 ]] || die "usage : dev-tools/campagne.sh <racine> [nb_annees|all] [annee...]"
ROOT=$(realpath -m -- "$1")
# La racine des travaux doit rester sous /home : /tmp est plein sur la machine.
HOME_PREFIX=/home
case "$ROOT" in
  "$HOME_PREFIX"/*) ;;
  *) die "la racine doit être sous /home (pas $ROOT) : /tmp est plein" ;;
esac
shift

mapfile -t ALL_YEARS < <(dev-tools/annees_couverture | awk -F '\t' 'NR > 1 { print $2 }')
YEARS=()
if [[ $# -gt 0 ]]; then
  SEL=$1
  shift
  if [[ $SEL == all || $SEL =~ ^[0-9]+$ ]]; then
    # Le premier argument est un compte (ou « all ») : les arguments
    # suivants, s'ils existent, sont des années explicites qui l'emportent.
    if [[ $# -gt 0 ]]; then
      YEARS=("$@")
    elif [[ $SEL == all ]]; then
      YEARS=("${ALL_YEARS[@]}")
    else
      (( SEL <= ${#ALL_YEARS[@]} )) || die "$SEL années demandées mais ${#ALL_YEARS[@]} disponibles (utiliser « 0 <année> » pour une année isolée)"
      YEARS=("${ALL_YEARS[@]:0:$SEL}")
    fi
  else
    YEARS=("$SEL" "$@")
  fi
else
  YEARS=("${ALL_YEARS[@]}")
fi
((${#YEARS[@]} > 0)) || die "aucune année à mesurer"
for y in "${YEARS[@]}"; do
  [[ $y =~ ^[0-9]{4}$ ]] || die "année invalide : $y"
done

# --- Répertoires, TMPDIR et données du port ---------------------------------
mkdir -p "$ROOT" "$ROOT/tmp"
export TMPDIR="$ROOT/tmp"
DATADIR="$ROOT/brevdata"
if [[ ! -d "$DATADIR" ]]; then
  SRC=${BREVDATA_SRC:-$DEFAULT_BREVDATA}
  [[ -n $SRC && -d $SRC ]] || die "BREVDATA_SRC manquant ou introuvable : ${SRC:-non défini}"
  log "copie des données du port : $SRC -> $DATADIR"
  cp -a "$SRC" "$DATADIR"
fi
export GENCORPUS_DATADIR="$DATADIR"

CAMPAGNE_JOURS=${CAMPAGNE_JOURS:-}
CAMPAGNE_DAYS=()
if [[ -n $CAMPAGNE_JOURS ]]; then
  read -r -a CAMPAGNE_DAYS <<<"$CAMPAGNE_JOURS"
  for d in "${CAMPAGNE_DAYS[@]}"; do
    [[ $d =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "date CAMPAGNE_JOURS invalide : $d"
  done
  log "essai réduit : ${CAMPAGNE_DAYS[*]}"
fi

# --- Outils : luajit de l'émulateur, worktree DO frais ----------------------
[[ -d $KOREADER_DIR ]] || die "checkout koreader introuvable : $KOREADER_DIR"
mapfile -t LJ_CANDIDATES < <(find "$KOREADER_DIR" -maxdepth 5 -type f -name luajit -perm -u+x 2>/dev/null | sort)
((${#LJ_CANDIDATES[@]} > 0)) || die "aucun luajit d'émulateur sous $KOREADER_DIR"
LUAJIT=${LJ_CANDIDATES[0]}
for c in "${LJ_CANDIDATES[@]}"; do
  if [[ $c == *x86_64* ]]; then LUAJIT=$c; break; fi
done
# compare_transfers.lua dirige lui-même package.path vers les .lua du dépôt ;
# on ASSIGNE LUA_PATH au même endroit (pas d'ajout de chemins système) pour
# cette commande seulement : l'émulateur a besoin de son propre package.path.
LUA_PATH_PLUGIN="$HERE/?.lua;$HERE/?/init.lua"
log "luajit : $LUAJIT"

[[ -n $DO_REPO && -d $DO_REPO/.git ]] || die "dépôt divinum-officium introuvable : DO_REPO=${DO_REPO:-non défini}"
log "fetch unique de origin dans $DO_REPO"
git -C "$DO_REPO" fetch -q origin
DO_WT=$(mktemp -d "$TMPDIR/do_campagne.XXXXXX")
git -C "$DO_REPO" worktree add -q --detach "$DO_WT" "$DO_REF"
cleanup() {
  git -C "$DO_REPO" worktree remove --force "$DO_WT" >/dev/null 2>&1 || true
  rm -rf "$DO_WT"
}
trap cleanup EXIT
DO_WWW="$DO_WT/web/www"
log "référence DO : $(git -C "$DO_WT" log -1 --format='%h %cs')"

# --- Fonctions --------------------------------------------------------------
# Année -> Pâques (MM-DD), bissextile (oui/non), lettre, lettre alternative,
# clé MDD, clé MDD alternative (comput de directorium.lua:255-286).
# Arithmétique bash : mêmes opérations que l'ancien calcul Python, toutes
# positives (années 1583-4999), donc division et modulo entiers identiques.
year_info() {
  local y=$1 a b c d e f g h i k l m month day num letter leap alt altnum
  a=$((y % 19)); b=$((y / 100)); c=$((y % 100))
  d=$((b / 4)); e=$((b % 4))
  f=$(((b + 8) / 25))
  g=$(((b - f + 1) / 3))
  h=$(((19 * a + b - d - g + 15) % 30))
  i=$((c / 4)); k=$((c % 4))
  l=$(((32 + 2 * e + 2 * i - h - k) % 7))
  m=$(((a + 11 * h + 22 * l) / 451))
  month=$(((h + l - 7 * m + 114) / 31))
  day=$((((h + l - 7 * m + 114) % 31) + 1))
  num=$((month * 100 + day))
  local month_adj=0
  ((month == 4)) && month_adj=1
  letter=$(((num - 319 + month_adj) % 7))
  if (( (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 )); then
    leap=oui
  else
    leap=non
  fi
  letters=abcdefg
  if [[ $leap == oui ]]; then
    alt=${letters:$(((letter + 1) % 7)):1}
  else
    alt=
  fi
  altnum=$((num + 1))
  ((altnum == 332)) && altnum=401
  printf '%02d-%02d\t%s\t%s\t%s\t%03d\t%03d\n' \
    "$month" "$day" "$leap" "${letters:$letter:1}" "$alt" "$num" "$altnum"
}

check_table_file() {
  local type=$1 name=$2 path="$DO_WWW/Tabulae/$1/$2.txt"
  if [[ -f $path ]]; then
    printf '  %-28s PRÉSENT\n' "$type/$name.txt"
  else
    printf '  %-28s MANQUANT\n' "$type/$name.txt"
  fi
}

# Étape 1 : tables de translation de DO + comparaison au calcul.
step_tables() {
  local y=$1 dir=$2 start=$SECONDS easter leap main alt num altnum rc
  if [[ -f $dir/tables.DONE ]]; then
    log "$y étape 1 : SAUTÉ (tables.DONE)"
    return 0
  fi
  log "$y étape 1 : tables de DO et compare_transfers"
  IFS=$'\t' read -r easter leap main alt num altnum < <(year_info "$y")
  {
    printf '# année %s — Pâques %s, bissextile %s, lettre(s) %s%s\n' \
      "$y" "$easter" "$leap" "$main" "${alt:+ $alt}"
    printf '# worktree DO : %s (%s)\n' "$DO_WT" "$(git -C "$DO_WT" rev-parse --short HEAD)"
    printf '# fichiers attendus :\n'
    check_table_file Transfer "$main"
    check_table_file Transfer "$num"
    check_table_file Stransfer "$main"
    check_table_file Stransfer "$num"
    if [[ -n $alt ]]; then
      check_table_file Transfer "$alt"
      check_table_file Transfer "$altnum"
      check_table_file Stransfer "$alt"
      check_table_file Stransfer "$altnum"
    fi
    printf '# commande : %s\n' "luajit dev-tools/compare_transfers.lua --data $DO_WWW --from $y --to $y -v"
    set +e
    LUA_PATH="$LUA_PATH_PLUGIN" "$LUAJIT" dev-tools/compare_transfers.lua \
      --data "$DO_WWW" --from "$y" --to "$y" -v
    rc=$?
    set -e
    printf '# code=%s\n' "$rc"
  } >"$dir/tables.txt" 2>&1
  touch "$dir/tables.DONE"
  log "$y étape 1 : fin (code=$rc, $((SECONDS - start)) s)"
}

# Étape 2 : corpus de référence epubgen2.
step_ref() {
  local y=$1 dir=$2 start=$SECONDS
  if [[ -f $dir/ref/DONE ]]; then
    log "$y étape 2 : SAUTÉ (ref/DONE)"
    return 0
  fi
  log "$y étape 2 : corpus de référence"
  mkdir -p "$dir/ref"
  if [[ -n $CAMPAGNE_JOURS ]]; then
    REF_DATES="$CAMPAGNE_JOURS" "${LOWP[@]}" dev-tools/gencorpus_ref.sh \
      "$dir/ref" "$y" "$DO_REF" 2 >>"$dir/ref.log" 2>&1
  else
    "${LOWP[@]}" dev-tools/gencorpus_ref.sh \
      "$dir/ref" "$y" "$DO_REF" 2 >>"$dir/ref.log" 2>&1
  fi
  touch "$dir/ref/DONE"
  log "$y étape 2 : fin ($((SECONDS - start)) s)"
}

expected_dates() {
  local y=$1 i iso d
  if ((${#CAMPAGNE_DAYS[@]} > 0)); then
    for d in "${CAMPAGNE_DAYS[@]}"; do printf '%s\n' "$d"; done
  else
    for ((i = 0; i < 366; i++)); do
      iso=$(date -d "$y-01-01 + $i day" +%F)
      [[ ${iso:0:4} == "$y" ]] || break
      printf '%s\n' "$iso"
    done
  fi
}

day_ok() {
  local outdir=$1 iso=$2 h
  [[ -e $outdir/$iso/ERROR.txt ]] && return 1
  for h in "${HORAS[@]}"; do
    [[ -s $outdir/$iso/$h.html ]] || return 1
  done
  return 0
}

first_incomplete() {
  local outdir=$1 y=$2 iso
  while IFS= read -r iso; do
    day_ok "$outdir" "$iso" || { printf '%s\n' "$iso"; return 0; }
  done < <(expected_dates "$y")
  return 1
}

# Lancement du port depuis le checkout koreader : c'est sa flake qui lit
# custom_plugins/breviarium.koplugin (checkout principal, branche master).
# Si le store Nix n'a plus la place de construire l'application, on retombe sur
# l'émulateur déjà construit (même gencorpus.lua, même plugin).
NIX_APP_OK=1
run_port() {
  local mode=$1 outdir=$2 extra=${3:-} xvfb_run sdl sdl_lib libs=() p emu app
  # shellcheck disable=SC2086  # $extra est un fragment de commande env voulu
  if (( NIX_APP_OK )); then
    if ( cd "$KOREADER_DIR" && "${LOWP[@]}" nix-shell -p xvfb-run --run \
        "xvfb-run -a env -u LUA_PATH GENCORPUS_YEAR=$Y GENCORPUS_OUTDIR='$outdir' GENCORPUS_DATADIR='$DATADIR' GENCORPUS_TRANSFERS=$mode $extra KOROOT='$KOREADER_DIR' '$HERE/dev-tools/emu-luajit.sh' gencorpus.lua" ); then
      return 0
    fi
    NIX_APP_OK=0
    log "$Y $mode : nix run impossible (store plein), repli sur l'émulateur construit"
  fi
  xvfb_run=$(find /nix/store -maxdepth 3 -type f -path '*/bin/xvfb-run' 2>/dev/null | head -1)
  sdl=$(find /nix/store -maxdepth 1 -type d -name '*-sdl3-3.2.20-lib' 2>/dev/null | head -1)
  [[ -n $xvfb_run && -n $sdl ]] || die "$Y $mode : ni nix run, ni émulateur pré-construit disponible"
  sdl_lib="$sdl/lib"
  while IFS= read -r p; do
    [[ $p == *glibc* || ! -d $p/lib ]] && continue
    libs+=("$p/lib")
  done < <(nix-store -q --references "$sdl" 2>/dev/null)
  emu="$KOREADER_DIR/koreader-emulator-x86_64-unknown-linux-gnu-debug/koreader"
  app="$KOREADER_DIR/custom_plugins/breviarium.koplugin/gencorpus.lua"
  for p in "${libs[@]}"; do sdl_lib+=":$p"; done
  # shellcheck disable=SC2086  # $extra est un fragment de commande env voulu
  ( cd "$emu" && env -u LD_LIBRARY_PATH -u LUA_PATH "$xvfb_run" -a env \
      LC_MESSAGES=C SDL_VIDEODRIVER=x11 \
      LD_LIBRARY_PATH="$sdl_lib" \
      GENCORPUS_YEAR="$Y" GENCORPUS_OUTDIR="$outdir" GENCORPUS_DATADIR="$DATADIR" \
      GENCORPUS_TRANSFERS="$mode" $extra \
      ./luajit "$app" )
}

# Étape 3 : deux corpus du port (tables commitées / calcul 1960).
step_ports() {
  local y=$1 dir=$2 mode outdir logfile start extra missing rc attempt d
  for mode in tables calcul; do
    outdir="$dir/port-$mode"
    [[ -f $outdir/DONE ]] && { log "$y étape 3 $mode : SAUTÉ (DONE)"; continue; }
    log "$y étape 3 $mode : corpus du port"
    start=$SECONDS
    mkdir -p "$outdir"
    logfile="$outdir/generation.log"
    Y=$y
    export Y
    if ((${#CAMPAGNE_DAYS[@]} > 0)); then
      for d in "${CAMPAGNE_DAYS[@]}"; do
        if ! run_port "$mode" "$outdir" "GENCORPUS_ONLY_DATE=$d" >>"$logfile" 2>&1; then
          die "$y $mode : génération de $d a échoué (voir $logfile)"
        fi
        day_ok "$outdir" "$d" || die "$y $mode : $d incomplet (voir $logfile)"
      done
    else
      extra=""
      attempt=0
      while :; do
        set +e
        run_port "$mode" "$outdir" "$extra" >>"$logfile" 2>&1
        rc=$?
        set -e
        (( rc == 0 )) || log "$y $mode : génération interrompue (code=$rc)"
        if ! missing=$(first_incomplete "$outdir" "$y"); then break; fi
        attempt=$((attempt + 1))
        (( attempt <= 8 )) || die "$y $mode : reprise impossible depuis $missing (voir $logfile)"
        log "$y $mode : reprise depuis $missing (tentative $attempt)"
        extra="GENCORPUS_FROM_DATE=$missing"
      done
    fi
    touch "$outdir/DONE"
    log "$y étape 3 $mode : fin ($((SECONDS - start)) s)"
  done
}

diff_count() {
  awk '/difference runs/ { for (i = 1; i <= NF; i++) if ($i == "difference") { print $(i - 1); exit } }' "$1"
}

# Nombre de séries inexpliquées annoncées par strictcompare --erreurs-do.
unexplained_count() {
  awk '/ inexpliquées$/ { gsub(/[^0-9]/, "", $(NF - 1)); print $(NF - 1); exit }' "$1"
}

# Étape 4 : comparaisons strictes.
step_compare() {
  local y=$1 dir=$2 start=$SECONDS
  if [[ -f $dir/m.DONE ]]; then
    log "$y étape 4 : SAUTÉ (m.DONE)"
    return 0
  fi
  log "$y étape 4 : strictcompare --erreurs-do (m1 = port tables, m3 = port calcul)"
  local rc1=0 rc3=0
  "${LOWP[@]}" dev-tools/strictcompare --erreurs-do \
    --port "$dir/port-tables" --reference "$dir/ref" --top 40 >"$dir/m1.txt" 2>&1 || rc1=$?
  "${LOWP[@]}" dev-tools/strictcompare --erreurs-do \
    --port "$dir/port-calcul" --reference "$dir/ref" --top 40 >"$dir/m3.txt" 2>&1 || rc3=$?
  touch "$dir/m.DONE"
  if (( rc1 != 0 || rc3 != 0 )); then
    log "$y étape 4 : écarts inexpliqués (codes m1=$rc1, m3=$rc3) — voir $dir/m1.txt et $dir/m3.txt"
  fi
  log "$y étape 4 : fin ($((SECONDS - start)) s)"
}

# Étape 5 : une ligne par année dans resultats.tsv.
step_result() {
  local y=$1 dir=$2 easter leap code d1 d3 u1 u3 header tmp
  if [[ -f $ROOT/resultats.tsv ]] && cut -f1 "$ROOT/resultats.tsv" | grep -qx -- "$y"; then
    log "$y étape 5 : SAUTÉ (déjà dans resultats.tsv)"
    return 0
  fi
  local start=$SECONDS
  log "$y étape 5 : résultat"
  IFS=$'\t' read -r easter leap _ < <(year_info "$y")
  code=$(sed -n 's/^# code=\([0-9][0-9]*\)$/\1/p' "$dir/tables.txt" | tail -1)
  d1=$(diff_count "$dir/m1.txt")
  d3=$(diff_count "$dir/m3.txt")
  u1=$(unexplained_count "$dir/m1.txt")
  u3=$(unexplained_count "$dir/m3.txt")
  header=$'annee\tpaques\tbissextile\tcode_transfers\tecarts_m1\tecarts_m3\tdate_heure\tinexpliques_m1\tinexpliques_m3'
  if [[ ! -f $ROOT/resultats.tsv ]]; then
    printf '%s\n' "$header" >"$ROOT/resultats.tsv"
  elif ! head -1 "$ROOT/resultats.tsv" | grep -q $'\tinexpliques_m1\t'; then
    # Migration d'un tableau de campagne antérieur aux colonnes de classification.
    tmp="$ROOT/resultats.tsv.tmp.$$"
    awk -v h="$header" 'BEGIN { FS = OFS = "\t" } NR == 1 { print h; next } { print $0, "?", "?" }' \
      "$ROOT/resultats.tsv" >"$tmp"
    mv "$tmp" "$ROOT/resultats.tsv"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$y" "$easter" "$leap" "${code:-?}" "${d1:-0}" "${d3:-0}" "$(date '+%F %T')" \
    "${u1:-?}" "${u3:-?}" >>"$ROOT/resultats.tsv"
  log "$y étape 5 : fin ($((SECONDS - start)) s)"
}

# --- Campagne ---------------------------------------------------------------
for Y in "${YEARS[@]}"; do
  export Y
  DIR="$ROOT/$Y"
  mkdir -p "$DIR"
  log "===== année $Y : début ====="
  step_tables "$Y" "$DIR"
  step_ref "$Y" "$DIR"
  step_ports "$Y" "$DIR"
  step_compare "$Y" "$DIR"
  step_result "$Y" "$DIR"
  log "===== année $Y : fin ====="
done
log "campagne terminée : ${#YEARS[@]} année(s)"
