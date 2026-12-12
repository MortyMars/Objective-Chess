#!/bin/bash
# run_search_tests.sh
# Lance les tests de recherche, de tactique et d'exercices de mat.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "search" "${SEARCH_TESTS[@]}"
