#!/bin/bash
# common.sh
# Fonctions et listes de tests partagées par les scripts de Test_tools/tests.
# Ce fichier n'est pas destiné à être exécuté directement : il est sourcé par
# les scripts run_*.sh.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

PROJECT="$ROOT_DIR/Objective-Chess.xcodeproj"
SCHEME="${SCHEME:-Objective-Chess Debug}"
DESTINATION="${DESTINATION:-platform=macOS}"
RESULTS_ROOT="${RESULTS_ROOT:-$SCRIPT_DIR/results}"

# ==================================================================================================
# Familles de tests
# ==================================================================================================

# Règles, plateau, évaluation, make/unmake, roque, e.p., promotion, échec.
UNIT_TESTS=(
   testInitialPosition
   testInitialMoves
   testMakeUnmakeInvolution
   testFonctEvaluation
   testCastlingMakeUnmake
   testEnPassantMakeUnmake
   testPromotionMakeUnmake
   testCheckDetection
   testPuzzleBoardsAreValid
)

# Recherche, tactique et exercices de mat.
SEARCH_TESTS=(
   testCoupDuBerger
   test1MatEn20CoupsMax
   test2MatEn20CoupsMax
   testNegamaxFS
)

# Mesures de performance (XCTest measureBlock).
PERFORMANCE_TESTS=(
   testPerformanceBestMoveFS
   testPerformancePossibleMoveFS
   testPerformancePerformMove
   testPerformanceEvalBoardFS
   testPerformanceNegamaxFS
   testPerformanceTestEchecRoiSide
   testPerformanceIsKingInCheck
)

# Auto-test du moteur (séquence de coups + annulations).
ENGINE_TESTS=(
   testrunEngineSelfTest
)

# Tous les tests sauf les mesures de performance.
QUICK_TESTS=(
   "${UNIT_TESTS[@]}"
   "${SEARCH_TESTS[@]}"
   "${ENGINE_TESTS[@]}"
)

# Liste complète des noms de tests, utilisée pour valider run_test.sh.
ALL_TEST_NAMES=(
   "${UNIT_TESTS[@]}"
   "${SEARCH_TESTS[@]}"
   "${PERFORMANCE_TESTS[@]}"
   "${ENGINE_TESTS[@]}"
)

test_name_is_known() {
   local candidate="$1"
   local known
   for known in "${ALL_TEST_NAMES[@]}"; do
      if [[ "$known" == "$candidate" ]]; then
         return 0
      fi
   done
   return 1
}

print_known_tests() {
   local known
   for known in "${ALL_TEST_NAMES[@]}"; do
      echo "  $known"
   done
}

# ==================================================================================================
# Exécution
# ==================================================================================================

# Filtre appliqué à la sortie de xcodebuild en mode normal. Le journal complet
# reste disponible dans le fichier .log.
TEST_OUTPUT_FILTER='Test Case|Test Suite|Executed |measured \[Time|error:|warning:.*ChessTests|Failing tests:|\*\* TEST|Testing started|Test session results'

run_xcodebuild() {
   local name="$1"
   shift

   local -a tests=("$@")
   local -a args=(
      test
      -project "$PROJECT"
      -scheme "$SCHEME"
      -destination "$DESTINATION"
   )

   if [[ ${#tests[@]} -gt 0 ]]; then
      local test_name
      for test_name in "${tests[@]}"; do
         args+=("-only-testing:ChessTests/ChessTests/$test_name")
      done
   fi

   local run_id
   run_id="$(date +%Y%m%d-%H%M%S)-$$"
   local safe_name
   safe_name="$(printf '%s' "$name" | tr ' /:' '___')"
   local result_bundle="$RESULTS_ROOT/${run_id}-${safe_name}.xcresult"
   local log_file="$RESULTS_ROOT/${run_id}-${safe_name}.log"

   mkdir -p "$RESULTS_ROOT"
   rm -rf "$result_bundle"

   args+=("-resultBundlePath" "$result_bundle")

   echo "============================================================"
   echo " Famille de tests : $name"
   echo " Projet           : $PROJECT"
   echo " Schéma           : $SCHEME"
   echo " Destination      : $DESTINATION"
   if [[ ${#tests[@]} -gt 0 ]]; then
      echo " Tests            : ${tests[*]}"
   else
      echo " Tests            : tous"
   fi
   echo " Résultats        : $result_bundle"
   echo " Journal          : $log_file"
   echo "============================================================"
   echo

   set +e
   if [[ "${VERBOSE:-0}" == "1" ]]; then
      xcodebuild "${args[@]}" 2>&1 | tee "$log_file"
   else
      xcodebuild "${args[@]}" 2>&1 | tee "$log_file" | grep -E "$TEST_OUTPUT_FILTER"
   fi
   local status=${PIPESTATUS[0]}
   set -e

   print_summary "$name" "$result_bundle" "$log_file" "$status"
   return "$status"
}

print_summary() {
   local name="$1"
   local result_bundle="$2"
   local log_file="$3"
   local status="$4"

   echo
   echo "============================================================"
   echo " BILAN — $name"
   echo "============================================================"

   if [[ "$status" -eq 0 ]]; then
      echo " Statut          : SUCCÈS"
   else
      echo " Statut          : ÉCHEC (code $status)"
   fi

   echo " Résultat XCTest : $result_bundle"
   echo " Journal complet : $log_file"

   if [[ ! -d "$result_bundle" ]]; then
      echo " Bundle de résultats introuvable."
      echo "============================================================"
      return
   fi

   if command -v jq >/dev/null 2>&1; then
      local summary
      summary="$(xcrun xcresulttool get test-results summary --path "$result_bundle" 2>/dev/null || true)"
      if [[ -n "$summary" ]]; then
         printf '%s\n' "$summary" | jq -r \
            '" Tests           : \(.passedTests) réussis, \(.failedTests) échoués, \(.skippedTests) ignorés (total \(.totalTestCount))"' \
            2>/dev/null || true

         printf '%s\n' "$summary" | jq -r \
            '.testFailures[]? | " Échec           : \(.testName) — \(.failureText)"' \
            2>/dev/null || true
      fi
   else
      echo " (jq absent : bilan détaillé via xcrun xcresulttool)"
   fi

   print_performance_metrics "$result_bundle" "$log_file"

   echo "============================================================"
}

print_performance_metrics() {
   local result_bundle="$1"
   local log_file="$2"

   local metrics
   metrics="$(xcrun xcresulttool get test-results metrics --path "$result_bundle" 2>/dev/null || true)"

   local compact_metrics
   compact_metrics="$(printf '%s' "$metrics" | tr -d '[:space:]')"

   if [[ -z "$compact_metrics" || "$compact_metrics" == "[]" ]]; then
      return
   fi

   echo
   echo " Métriques de performance (moyenne sur les itérations) :"

   if command -v jq >/dev/null 2>&1; then
      printf '%s\n' "$metrics" | jq -r \
         '.[] |
          .testIdentifier as $test |
          .testRuns[].metrics[] |
          [$test, .displayName,
           ((.measurements | add) / (.measurements | length)),
           .unitOfMeasurement] |
          @tsv' 2>/dev/null |
      LC_ALL=C awk -F '\t' '{
         printf "   %-52s %-6s %12.6f %s\n", $1, $2, $3, $4
      }' || true
   else
      echo "   (jq absent, valeurs brutes extraites du journal)"
      grep "measured \[Time" "$log_file" 2>/dev/null | sed 's/^/   /' || true
   fi
}

usage_common() {
   echo "Usage : $0"
   echo
   echo "Variables d'environnement reconnues :"
   echo "  SCHEME         Schéma Xcode (défaut : Objective-Chess Debug)"
   echo "  DESTINATION    Destination xcodebuild (défaut : platform=macOS)"
   echo "  RESULTS_ROOT   Dossier des résultats (défaut : Test_tools/tests/results)"
   echo "  VERBOSE=1      Affiche toute la sortie de xcodebuild"
}
