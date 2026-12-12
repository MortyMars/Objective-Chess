#!/bin/bash
# run_test.sh
# Lance un ou plusieurs tests précis.
#
# Exemples :
#   ./Test_tools/tests/run_test.sh --list
#   ./Test_tools/tests/run_test.sh testCoupDuBerger
#   ./Test_tools/tests/run_test.sh testInitialPosition testEnPassantMakeUnmake
#   ./Test_tools/tests/run_test.sh ChessTests/testCoupDuBerger
#   ./Test_tools/tests/run_test.sh ChessTests/ChessTests/testCoupDuBerger

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

if [[ $# -lt 1 ]]; then
   echo "Usage : $0 <nom_du_test> [autre_test ...]" >&2
   echo "        $0 --list" >&2
   echo
   echo "Exemples :"
   echo "  $0 testCoupDuBerger"
   echo "  $0 testInitialPosition testEnPassantMakeUnmake"
   exit 2
fi

if [[ "$1" == "--list" ]]; then
   echo "Tests disponibles :"
   print_known_tests
   exit 0
fi

TESTS=()
TEST_NAME=""
for arg in "$@"; do
   TEST_NAME="$arg"
   TEST_NAME="${TEST_NAME#ChessTests/ChessTests/}"
   TEST_NAME="${TEST_NAME#ChessTests/}"

   if ! test_name_is_known "$TEST_NAME"; then
      echo "Erreur : test inconnu « $TEST_NAME »." >&2
      echo >&2
      echo "Tests disponibles :" >&2
      print_known_tests >&2
      exit 2
   fi

   TESTS+=("$TEST_NAME")
done

run_xcodebuild "single-test" "${TESTS[@]}"
