#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swiftlint lint --strict --quiet
# Helm's files describe Helm only, so the old model-app name and its Ray prefixes stay out.
# The [a] and [e] classes keep this pattern from matching its own line.
pattern='(?i:r[a]ycast|r[a]ynotes|referenc[e] launcher)|\bR[a]y[A-Z]'
status=0
git grep -n -I -P "$pattern" || status=$?
if [ "$status" -ne 1 ]; then
    echo "lint: tracked files name the old model app, or git grep failed (exit $status)" >&2
    exit 1
fi
paths=$(git ls-files)
named=$(perl -ne "print if /$pattern/" <<<"$paths")
if [ -n "$named" ]; then
    echo "$named"
    echo "lint: tracked paths name the old model app" >&2
    exit 1
fi
