#!/bin/bash
# bench.sh
# Compile et lance le banc d'essai moteur (sans interface graphique).
# Usage : ./Test_tools/bench/bench.sh ["FEN"] [profondeur] [profondeur_perft]
#
# Exemples :
#   ./Test_tools/bench/bench.sh selftest
#   ./Test_tools/bench/bench.sh "r2q1rk1/pp2ppbp/2np1np1/8/3NP3/2N1BP2/PPPQ2PP/2KR3R w - - 0 11" 5

set -euo pipefail

# Détection fiable de la racine du projet (deux niveaux au-dessus de Test_tools/)
SCRIPT_PATH="${BASH_SOURCE[0]:-$0}"
ROOT_DIR="$(cd "$(dirname "$SCRIPT_PATH")/../.." && pwd)"
echo "Racine détectée : $ROOT_DIR"

BUILD_DIR="${TMPDIR:-/private/tmp}/objective-chess-bench"
BIN="$BUILD_DIR/engine_bench"

mkdir -p "$BUILD_DIR"

# Recherche récursive des fichiers .m dans Chess/_src (sauf main.m)
SOURCES=()
while IFS= read -r -d '' f; do
  case "$(basename "$f")" in
    main.m) ;;
    *) SOURCES+=("$f") ;;
  esac
done < <(find "$ROOT_DIR/Chess/_src" -name '*.m' -print0)

if [ ${#SOURCES[@]} -eq 0 ]; then
  echo "Erreur : aucun fichier .m trouvé dans $ROOT_DIR/Chess/_src" >&2
  exit 1
fi

# Récupération des sous-dossiers pour les #import de fichiers .h
INCLUDE_FLAGS=()
while IFS= read -r -d '' d; do
  INCLUDE_FLAGS+=("-I" "$d")
done < <(find "$ROOT_DIR/Chess/_src" -type d -print0)

clang -fobjc-arc -fblocks -O2 -g \
  -I "$ROOT_DIR/Chess" \
  "${INCLUDE_FLAGS[@]}" \
  -include "$ROOT_DIR/Chess/chess-Prefix.pch" \
  ${EXTRA_CFLAGS:-} \
  -framework Cocoa \
  "${SOURCES[@]}" "$ROOT_DIR/Test_tools/bench/EngineBench.m" \
  -o "$BIN"

exec "$BIN" "$@"





