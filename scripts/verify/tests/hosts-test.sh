#!/bin/bash
# Exercises vm-host.sh's hosts parsing against a scratch hosts file, never the real one.
set -euo pipefail
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp "$(cd "$(dirname "$0")/.." && pwd)/vm-host.sh" "$scratch/vm-host.sh"
printf '%s\n' 'm1 some-mac' 'desk some-mac /Users/a b  c' 'tabbed	tab-mac	/Users/tab' > "$scratch/hosts"
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }
resolve() (
  vm=$1
  source "$scratch/vm-host.sh"
  printf '%s|%s|%s' "$vm_host" "$guest_home" "$desktop"
)

check "a home with spaces stays whole" "$(resolve desk)" "some-mac|/Users/a b  c|1"
check "a tab-separated line parses" "$(resolve tabbed)" "tab-mac|/Users/tab|1"
check "a VM on a remote host is no desktop" "$(resolve m1-vm1)" "some-mac|/Users/admin|"
check "a local VM has no host" "$(resolve helm-vm)" "|/Users/admin|"
check "an alias alone is not a desktop" "$(resolve m1)" "some-mac|/Users/admin|"
echo "hosts-test: all passed"
