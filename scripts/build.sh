#!/bin/bash
# Usage: build.sh [extra xcodebuild settings, e.g. PRODUCT_BUNDLE_IDENTIFIER=com.aljan.helm.verify]
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Helm.xcodeproj -scheme Helm -configuration Release -derivedDataPath DerivedData -quiet build \
  HELM_COMMIT="$(git rev-parse --short=7 HEAD)" "$@"
