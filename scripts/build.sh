#!/bin/bash
# Usage: build.sh [extra xcodebuild settings, e.g. PRODUCT_BUNDLE_IDENTIFIER=com.aljan.helm.verify]
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
log=$(mktemp)
trap 'rm -f "$log"' EXIT
xcodebuild -project Helm.xcodeproj -scheme Helm -configuration Release -derivedDataPath DerivedData -quiet build "$@" \
    2>&1 | tee "$log"
# xcodebuild can stop on "error: the following command failed with exit code 0" and still exit 0.
if grep -q '^error:' "$log"; then
    echo "build failed: xcodebuild printed an error" >&2
    exit 1
fi
