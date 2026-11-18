#!/bin/bash
# Usage: lock.sh acquire <name> | release <name> | renew | status
# One live lane drives a VM's keyboard, pointer, and global hotkey at a time. Each VM ($HELM_VM) has its own lock.
set -euo pipefail
vm=${HELM_VM:-helm-vm}
if [ "$vm" = helm-vm ]; then default_lock=/tmp/helm-verify/driver.lock; else default_lock=/tmp/helm-verify/driver-$vm.lock; fi
lock=${HELM_VERIFY_LOCK:-$default_lock}
mkdir -p "$(dirname "$lock")"
# A lock idle this long is stale. Subagents share their parent's process, so a dead owner pid alone misses a crashed
# subagent; every helmctl call renews the lock.
idle_minutes=15
# The owner is the first ancestor that is not a shell or a command wrapper such as timeout (the agent or terminal),
# because each tool call runs in a fresh shell.
owner_pid() {
  local pid=$PPID name
  while name=$(ps -o comm= -p "$pid" 2> /dev/null); do
    name=${name##*/}
    case "${name#-}" in
      sh | bash | zsh | dash | rtk | timeout | gtimeout | env | nohup | time | caffeinate) pid=$(ps -o ppid= -p "$pid" | tr -d ' ') ;;
      *) echo "$pid"; return ;;
    esac
  done
  echo "$PPID"
}
case "${1:-}" in
  acquire)
    name=${2:?usage: lock.sh acquire <name>}
    waited=0
    until mkdir "$lock" 2> /dev/null; do
      read -r holder pid < "$lock/owner" 2> /dev/null || true
      # shortcut: two waiters that both see the same dead owner can race on the rm; add a CAS if lanes ever run 3+ wide.
      stale=""
      if [ -n "${pid:-}" ] && ! kill -0 "$pid" 2> /dev/null; then
        stale="pid $pid is gone"
      elif [ -n "$(find "$lock/owner" -mmin "+$idle_minutes" 2> /dev/null)" ]; then
        stale="idle over $idle_minutes minutes"
      fi
      if [ -n "$stale" ]; then
        echo "lock: recovering stale lock of $holder ($stale)"
        rm -rf "$lock"
        continue
      fi
      [ "$waited" = 0 ] && echo "lock: waiting for ${holder:-unknown}"
      waited=1
      sleep 1
    done
    echo "$name $(owner_pid)" > "$lock/owner"
    echo "lock: acquired by $name" ;;
  release)
    name=${2:?usage: lock.sh release <name>}
    [ -d "$lock" ] || { echo "lock: not held"; exit 0; }
    read -r holder _ < "$lock/owner" 2> /dev/null || true
    if [ "${holder:-}" != "$name" ]; then
      echo "lock: held by ${holder:-unknown}, not $name; not released" >&2
      exit 1
    fi
    rm -rf "$lock"
    echo "lock: released by $name" ;;
  renew)
    { read -r holder pid < "$lock/owner"; } 2> /dev/null || exit 0
    if [ "$pid" != "$(owner_pid)" ]; then
      echo "lock: held by $holder (pid $pid), not this caller; not renewed" >&2
      exit 1
    fi
    touch "$lock/owner" ;;
  status) cut -d ' ' -f 1 "$lock/owner" 2> /dev/null || echo "free" ;;
  *) sed -n '2,3p' "$0"; exit 2 ;;
esac
