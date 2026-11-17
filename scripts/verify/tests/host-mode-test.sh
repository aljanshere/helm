#!/bin/bash
# Checks that HELMCTL_HOST=1 refuses every command that could reach the user's own apps. The wrapper runs from a
# scratch copy with no driver sources beside it, so a missing refusal fails to build instead of posting input.
set -uo pipefail
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp "$(cd "$(dirname "$0")/.." && pwd)/helmctl" "$scratch/helmctl"
refused() {
  local status
  HELMCTL_HOST=1 "$scratch/helmctl" "$@" > /dev/null 2>&1
  status=$?
  [ "$status" = 2 ] || { echo "FAIL: helmctl $* exited $status, want 2" >&2; exit 1; }
  echo "ok: refused helmctl $*"
}

refused click 10 10
refused type x
refused activate com.apple.finder
refused ax app com.apple.TextEdit
refused perf hotkey --n 1
refused quit
refused hotkey --type x
refused key esc --into com.apple.TextEdit
refused shot /tmp/x.png --into com.apple.TextEdit
