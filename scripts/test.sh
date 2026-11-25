#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/fetch-grammars.sh
# The speed-budget tests run alone after the rest, because tests running beside them slowed every timed run.
speed_tests='Milliseconds|UnderAMicrosecond'
swift test --skip "$speed_tests"
swift test --skip-build --no-parallel --filter "$speed_tests"
swift test --package-path Packages/Grammars
# The verify scripts' own tests use scratch files and stubs, never a VM. build-app-test.sh stays out: it signs with
# the local Helm Dev identity.
scripts/verify/tests/hosts-test.sh
scripts/verify/tests/lock-test.sh
scripts/verify/tests/perf-gate-test.sh
