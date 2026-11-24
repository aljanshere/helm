#!/bin/bash
# Exercises perf-gate.swift against scratch perf JSON files.
set -euo pipefail
gate=$(cd "$(dirname "$0")/.." && pwd)/perf-gate.swift
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }
# Usage: runs <name> <count> <extra json fields> <p95> <sample>...: writes <name>1.json to <name><count>.json.
runs() {
  local name=$1 count=$2 extra=$3 p95=$4 i
  shift 4
  for i in $(seq "$count"); do
    printf '{%s"p95_ms":%s,"samples_ms":[%s]}\n' "$extra" "$p95" "$(IFS=,; echo "$*")" > "$scratch/$name$i.json"
  done
}
status() { "$gate" "$@" > "$scratch/out" 2>&1 && echo 0 || echo $?; }
k='"keystrokes":100,'

runs main 5 "$k" 9 5 6 7 8 9
runs twin 5 "$k" 9 5 6 7 8 9
runs slow 5 "$k" 12 8 9 10 11 12
runs drift 5 "$k" 9 6 7 7.7 8 9
runs wide 5 "$k" 9 6 7 8 9 10
runs wider 5 "$k" 9 6 7 8.6 9 10
runs short 4 "$k" 9 5 6 7 8 9
runs nosamples 5 "$k" 9
runs hk 5 "" 9 5 6 7 8 9
runs hk3 5 "" 12 8 9 10 11 12
runs hk4 5 "" 13 9 10 11 12 13
runs named 5 '"probe":"cmdk",' 9 5 6 7 8 9
runs cmdk 20 "" 30 25 30 35
s=$scratch
ks() { status --probe keystroke --main "$s"/main?.json "$@"; }

check "an A/A twin as head passes" "$(ks --twin "$s"/twin?.json --head "$s"/twin?.json)" 0
check "a head 3 ms slower fails" "$(ks --twin "$s"/twin?.json --head "$s"/slow?.json)" 1
grep -q "head gap (head - main): +3.00 ms" "$s/out" || { cat "$s/out"; echo "FAIL: gap line" >&2; exit 1; }
check "a 0.7 ms keystroke gap stays under the 0.75 ms floor" "$(ks --twin "$s"/main?.json --head "$s"/drift?.json)" 0
check "a 1 ms keystroke gap fails while A/A is 0" "$(ks --twin "$s"/main?.json --head "$s"/wide?.json)" 1
check "a 1 ms gap passes while A/A is 1 ms, under the 1.5 ms limit" "$(ks --twin "$s"/wide?.json --head "$s"/wide?.json)" 0
check "a 1.6 ms gap fails while A/A is 1 ms" "$(ks --twin "$s"/wide?.json --head "$s"/wider?.json)" 1
check "a faster head passes" "$(status --probe keystroke --main "$s"/slow?.json --twin "$s"/slow?.json --head "$s"/main?.json)" 0
check "a head p95 above --cap fails" "$(ks --twin "$s"/twin?.json --head "$s"/twin?.json --cap 8)" 1
check "a head p95 at --cap passes" "$(ks --twin "$s"/twin?.json --head "$s"/twin?.json --cap 9)" 0
check "a 3 ms hotkey gap stays under the 3.5 ms floor" "$(status --probe hotkey --main "$s"/hk?.json --twin "$s"/hk?.json --head "$s"/hk3?.json)" 0
check "a 4 ms hotkey gap fails" "$(status --probe hotkey --main "$s"/hk?.json --twin "$s"/hk?.json --head "$s"/hk4?.json)" 1
check "20 ⌘K runs a build are enough" "$(status --probe cmdk --main "$s"/cmdk*.json --twin "$s"/cmdk*.json --head "$s"/cmdk*.json)" 0
check "5 ⌘K runs a build are bad input" "$(status --probe cmdk --main "$s"/hk?.json --twin "$s"/hk?.json --head "$s"/hk?.json)" 2
check "4 keystroke runs a build are bad input" "$(ks --twin "$s"/twin?.json --head "$s"/short?.json)" 2
check "2 runs a build are bad input" "$(ks --twin "$s"/twin?.json --head "$s"/twin1.json "$s"/twin2.json)" 2
check "a run without samples is bad input" "$(ks --twin "$s"/twin?.json --head "$s"/nosamples?.json)" 2
check "a missing twin is bad input" "$(ks --head "$s"/twin?.json)" 2
check "a missing --probe is bad input" "$(status --main "$s"/main?.json --twin "$s"/twin?.json --head "$s"/twin?.json)" 2
check "an unknown probe is bad input" "$(status --probe idle --main "$s"/main?.json --twin "$s"/twin?.json --head "$s"/twin?.json)" 2
check "a hotkey run in a keystroke gate is bad input" "$(ks --twin "$s"/twin?.json --head "$s"/hk?.json)" 2
check "a keystroke run in a hotkey gate is bad input" "$(status --probe hotkey --main "$s"/hk?.json --twin "$s"/hk?.json --head "$s"/main?.json)" 2
check "a run that names another probe is bad input" "$(status --probe hotkey --main "$s"/hk?.json --twin "$s"/hk?.json --head "$s"/named?.json)" 2
for bad in nan inf -inf 0 -1 x; do
  check "--cap $bad is bad input" "$(ks --twin "$s"/twin?.json --head "$s"/twin?.json --cap "$bad")" 2
done
echo "perf-gate-test: all passed"
