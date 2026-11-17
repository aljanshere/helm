#!/bin/bash
# Usage: lock.sh acquire <name> | release | status
# One live lane drives the VM's keyboard, pointer, and global hotkey at a time.
set -euo pipefail
lock=/tmp/helm-verify/driver.lock
mkdir -p /tmp/helm-verify
case "${1:-}" in
  acquire)
    name=${2:?usage: lock.sh acquire <name>}
    waited=0
    until mkdir "$lock" 2> /dev/null; do
      [ "$waited" = 0 ] && echo "lock: waiting for $(cat "$lock/owner" 2> /dev/null || echo unknown)"
      waited=1
      sleep 1
    done
    echo "$name" > "$lock/owner"
    echo "lock: acquired by $name" ;;
  release)
    [ -d "$lock" ] || { echo "lock: not held"; exit 0; }
    owner=$(cat "$lock/owner" 2> /dev/null || echo unknown)
    rm -f "$lock/owner"
    rmdir "$lock"
    echo "lock: released by $owner" ;;
  status) cat "$lock/owner" 2> /dev/null || echo "free" ;;
  *) sed -n '2,3p' "$0"; exit 2 ;;
esac
