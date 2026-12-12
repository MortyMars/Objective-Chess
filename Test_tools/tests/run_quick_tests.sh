#!/bin/bash
# run_quick_tests.sh
# Lance tous les tests fonctionnels et de recherche, sans les mesures de
# performance. C'est la famille à privilégier pendant le développement.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

run_xcodebuild "quick" "${QUICK_TESTS[@]}"
