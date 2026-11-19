#!/bin/bash
# Usage: lock.sh acquire <lane> | release <lane> | renew <lane> | status
# One live lane drives a VM's keyboard, pointer, and global hotkey at a time. Each VM ($HELM_VM) has its own lock.
set -euo pipefail
vm=${HELM_VM:-helm-vm}
if [ "$vm" = helm-vm ]; then default_lock=/tmp/helm-verify/driver.lock; else default_lock=/tmp/helm-verify/driver-$vm.lock; fi
lock=${HELM_VERIFY_LOCK:-$default_lock}
mkdir -p "$(dirname "$lock")"
# The lane name is the owner. Sibling subagents share one agent process, so a pid cannot tell lanes apart or show
# that a subagent crashed. A lock idle this long is stale; every helmctl call but snap renews it.
idle_minutes=15
holder() { read -r holder _ < "$lock/owner" 2> /dev/null || holder=""; }
case "${1:-}" in
  acquire)
    name=${2:?usage: lock.sh acquire <lane>}
    waited=0
    until mkdir "$lock" 2> /dev/null; do
      holder
      # shortcut: two waiters that both see the same idle owner can race on the rm; add a CAS if lanes ever run 3+ wide.
      if [ -n "$(find "$lock/owner" -mmin "+$idle_minutes" 2> /dev/null)" ]; then
        echo "lock: recovering stale lock of $holder (idle over $idle_minutes minutes)"
        rm -rf "$lock"
        continue
      fi
      [ "$waited" = 0 ] && echo "lock: waiting for ${holder:-unknown}"
      waited=1
      sleep 1
    done
    echo "$name" > "$lock/owner"
    echo "lock: acquired by $name" ;;
  release)
    name=${2:?usage: lock.sh release <lane>}
    [ -d "$lock" ] || { echo "lock: not held"; exit 0; }
    holder
    if [ "$holder" != "$name" ]; then
      echo "lock: held by ${holder:-unknown}, not $name; not released" >&2
      exit 1
    fi
    rm -rf "$lock"
    echo "lock: released by $name" ;;
  renew)
    name=${2:-}
    [ -n "$name" ] || { echo "lock: no lane given; run helmctl as HELM_LANE=<lane> helmctl ..." >&2; exit 1; }
    holder
    if [ "$holder" != "$name" ]; then
      echo "lock: held by ${holder:-nobody}, not $name; run lock.sh acquire $name first" >&2
      exit 1
    fi
    touch "$lock/owner" ;;
  status) cut -d ' ' -f 1 "$lock/owner" 2> /dev/null || echo "free" ;;
  *) sed -n '2,3p' "$0"; exit 2 ;;
esac
