#!/bin/bash
# run_all_tests.sh
# Lance toute la suite de tests (unitaires, recherche, moteur et performance).

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "all"
