#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftlint lint --strict --quiet
# Helm's files describe Helm only, so the old model-app name and its Ray prefixes stay out.
if git grep -n -I -P '(?i:the target app|target|notes-app)|\bRay[A-Z]' -- ':!scripts/lint.sh'; then
    echo "lint: tracked files name the old model app" >&2
    exit 1
fi
