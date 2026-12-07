#!/bin/bash
# bench.sh
# Compile et lance le banc d'essai moteur (sans interface graphique).
# Usage : ./Tools/bench.sh ["FEN"] [profondeur] [profondeur_perft]
#
# Exemple :
#   ./Tools/bench.sh "r2q1rk1/pp2ppbp/2np1np1/8/3NP3/2N1BP2/PPPQ2PP/2KR3R w - - 0 11" 5

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${TMPDIR:-/private/tmp}/objective-chess-bench"
BIN="$BUILD_DIR/engine_bench"

mkdir -p "$BUILD_DIR"

# On compile tous les fichiers du moteur, sauf main.m qui contient le point d'entrée de l'application.
SOURCES=()
while IFS= read -r -d '' f; do
   case "$(basename "$f")" in
      main.m) ;;
      *) SOURCES+=("$f") ;;
   esac
done < <(find "$ROOT_DIR/Chess" -maxdepth 1 -name '*.m' -print0)

clang -fobjc-arc -fblocks -O2 -g \
   -I "$ROOT_DIR/Chess" \
   -include "$ROOT_DIR/Chess/chess-Prefix.pch" \
   ${EXTRA_CFLAGS:-} \
   -framework Cocoa \
   "${SOURCES[@]}" "$ROOT_DIR/Tools/EngineBench.m" \
   -o "$BIN"

exec "$BIN" "$@"
