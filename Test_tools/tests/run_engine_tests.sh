#!/bin/bash
# run_engine_tests.sh
# Lance l'auto-test du moteur : séquence de coups réels suivie d'annulations
# en ordre inverse.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "engine" "${ENGINE_TESTS[@]}"
