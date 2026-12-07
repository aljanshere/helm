#!/bin/bash
# Usage: build.sh [extra xcodebuild settings, e.g. PRODUCT_BUNDLE_IDENTIFIER=com.aljan.helm.verify]
set -euo pipefail
cd "$(dirname "$0")/.."
# The DSN stays out of the repo, which is public. With no file the build sends no error reports. A setting in "$@"
# comes later on the command line, so it wins.
dsn_file="$HOME/.config/helm/error-reports-dsn"
dsn=""
if [ -f "$dsn_file" ]; then dsn=$(<"$dsn_file"); fi
xcodegen generate --quiet
xcodebuild -project Helm.xcodeproj -scheme Helm -configuration Release -derivedDataPath DerivedData -quiet build \
  HELM_COMMIT="$(git rev-parse --short=7 HEAD)" HELM_ERROR_REPORTS_DSN="$dsn" "$@"
