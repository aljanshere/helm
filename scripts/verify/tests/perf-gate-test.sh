#!/bin/bash
# Exercises perf-gate.swift against scratch perf JSON files.
set -euo pipefail
gate=$(cd "$(dirname "$0")/.." && pwd)/perf-gate.swift
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }
# Usage: run <name> <p95> <sample>...
run() {
  local name=$1 p95=$2
  shift 2
  printf '{"p95_ms":%s,"samples_ms":[%s]}\n' "$p95" "$(IFS=,; echo "$*")" > "$scratch/$name.json"
}
status() { "$gate" "$@" > "$scratch/out" 2>&1 && echo 0 || echo $?; }

run main1 9 5 6 7 8 9
run main2 9 6 6 7 8 9
run twin1 9 5 6 7 8 9
run twin2 9 6 7 7 8 9
run slow1 12 8 9 10 11 12
run slow2 12 9 9 10 11 12
run drift 9 6 7 7.4 8 9
run wide 9 6 7 8 9 10
run nosamples 9
s=$scratch

check "an A/A twin as head passes" "$(status --main "$s"/main*.json --twin "$s"/twin*.json --head "$s"/twin*.json)" 0
check "a head 3 ms slower fails" "$(status --main "$s"/main*.json --twin "$s"/twin*.json --head "$s"/slow*.json)" 1
grep -q "head gap (head - main): +3.00 ms" "$s/out" || { cat "$s/out"; echo "FAIL: gap line" >&2; exit 1; }
check "a 0.4 ms gap stays under the 0.5 ms floor" "$(status --main "$s"/main*.json --twin "$s"/main*.json --head "$s"/drift.json)" 0
check "a 1 ms gap fails while A/A is 0" "$(status --main "$s"/main*.json --twin "$s"/main*.json --head "$s"/wide.json)" 1
check "a 1 ms gap passes while A/A is 1 ms" "$(status --main "$s"/main*.json --twin "$s"/wide.json --head "$s"/wide.json)" 0
check "a faster head passes" "$(status --main "$s"/slow*.json --twin "$s"/slow*.json --head "$s"/main*.json)" 0
check "a head p95 above --cap fails" "$(status --main "$s"/main*.json --twin "$s"/twin*.json --head "$s"/twin*.json --cap 8)" 1
check "a head p95 at --cap passes" "$(status --main "$s"/main*.json --twin "$s"/twin*.json --head "$s"/twin*.json --cap 9)" 0
check "a run without samples is bad input" "$(status --main "$s"/main*.json --twin "$s"/twin*.json --head "$s"/nosamples.json)" 2
check "a missing twin is bad input" "$(status --main "$s"/main*.json --head "$s"/twin*.json)" 2
echo "perf-gate-test: all passed"
