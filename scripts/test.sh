#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/fetch-grammars.sh
# The speed-budget tests run alone after the rest, because tests running beside them slowed every timed run.
# Every test that asserts on elapsed time must match this pattern.
speed_tests='Milliseconds|UnderAMicrosecond|StaysFastOnAdversarialInput|InOnePass'
swift test --skip "$speed_tests"
# GitHub's runner is a shared virtual machine. Its speed changes up to 2 times from run to run, so the budgets fail
# there with no change in the code.
if [ "${GITHUB_ACTIONS:-}" != true ]; then
    swift test --skip-build --no-parallel --filter "$speed_tests"
fi
swift test --package-path Packages/Grammars
# The verify scripts' own tests use scratch files and stubs, never a VM. build-app-test.sh stays out: it signs with
# the local Helm Dev identity.
scripts/verify/tests/hosts-test.sh
scripts/verify/tests/lock-test.sh
scripts/verify/tests/perf-gate-test.sh
