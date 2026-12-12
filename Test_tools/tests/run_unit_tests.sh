#!/bin/bash
# run_unit_tests.sh
# Lance les tests des règles, du plateau, de l'évaluation et des mécanismes
# de make/unmake (roque, prise en passant, promotion, échec).

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "unit" "${UNIT_TESTS[@]}"
