#!/bin/bash
# run_performance_tests.sh
# Lance uniquement les tests de performance et affiche les moyennes mesurées.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "performance" "${PERFORMANCE_TESTS[@]}"
