#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/fetch-grammars.sh
swift test
swift test --package-path Packages/Grammars
