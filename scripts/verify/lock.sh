#!/bin/bash
# Usage: lock.sh acquire <lane> | acquire-any <lane> [--kind functional|perf|desktop] [--timeout <s>] | release <lane> | renew <lane> | status
# One live lane drives a VM's keyboard, pointer, and global hotkey at a time. Each VM ($HELM_VM) has its own lock.
# acquire-any takes the lock of the first free, running VM that lists that kind (default functional) in scripts/verify/pool,
# waits up to <s> seconds (default 540) for one, and prints only its name on stdout: vm=$(lock.sh acquire-any <lane>).
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
lock_dir=${HELM_VERIFY_LOCK_DIR:-/tmp/helm-verify}
pool=${HELM_VERIFY_POOL:-$dir/pool}
lock_of() { if [ "$1" = helm-vm ]; then echo "$lock_dir/driver.lock"; else echo "$lock_dir/driver-$1.lock"; fi; }
vm=${HELM_VM:-}
# acquire-any picks its VM from the pool; every other command works on $HELM_VM's lock, which vm-host.sh requires.
case "${1:-}" in acquire | release | renew | status) [ -n "${HELM_VERIFY_LOCK:-}" ] || source "$dir/vm-host.sh" ;; esac
lock=${HELM_VERIFY_LOCK:-$(lock_of "$vm")}
mkdir -p "$(dirname "$lock")"
# The lane name is the owner. Sibling subagents share one agent process, so a pid cannot tell lanes apart or show
# that a subagent crashed. A lock idle this long is stale; every helmctl call but snap renews it.
idle_minutes=15
holder() { read -r holder _ < "$lock/owner" 2> /dev/null || holder=""; }
stale() { [ -n "$(find "$lock/owner" -mmin "+$idle_minutes" 2> /dev/null)" ]; }
# One try at $lock for lane $1; succeeds only when this call took it.
take() {
  if mkdir "$lock" 2> /dev/null; then
    echo "$1" > "$lock/owner"
    return 0
  fi
  stale || return 1
  # Only one waiter may clear a stale lock, or a second one would delete the lock the first just took. A guard
  # older than a minute belongs to a waiter that died mid-recovery.
  find "$lock.recover" -maxdepth 0 -mmin +1 -exec rmdir {} \; 2> /dev/null || true
  mkdir "$lock.recover" 2> /dev/null || return 1
  if stale; then
    holder
    echo "lock: recovering stale lock of $holder (idle over $idle_minutes minutes)"
    rm -rf "$lock"
  fi
  rmdir "$lock.recover"
  mkdir "$lock" 2> /dev/null || return 1
  echo "$1" > "$lock/owner"
}
running() (
  vm=$1
  source "$dir/vm-host.sh"
  # A desktop is no VM; it runs while its Mac answers.
  if [ -n "$desktop" ]; then
    ssh -T -o BatchMode=yes -o ConnectTimeout=10 "$vm_host" true 2> /dev/null
    return
  fi
  tart_vm list 2> /dev/null | grep -E "^local +$vm " | grep -q running
)
case "${1:-}" in
  acquire)
    name=${2:?usage: lock.sh acquire <lane>}
    waited=0
    until take "$name"; do
      holder
      [ "$waited" = 0 ] && echo "lock: waiting for ${holder:-unknown}"
      waited=1
      sleep 1
    done
    echo "lock: acquired by $name" ;;
  acquire-any)
    usage="usage: lock.sh acquire-any <lane> [--kind functional|perf|desktop] [--timeout <s>]"
    name=${2:?$usage}
    shift 2
    kind=functional
    timeout=540
    while [ $# -gt 0 ]; do
      case "$1" in
        --kind) kind=${2:?$usage}; shift 2 ;;
        --timeout) timeout=${2:?$usage}; shift 2 ;;
        *) echo "$usage" >&2; exit 2 ;;
      esac
    done
    [[ "$kind" =~ ^(functional|perf|desktop)$ && "$timeout" =~ ^[0-9]+$ ]] || { echo "$usage" >&2; exit 2; }
    # A line may list several kinds, such as `m1-desk desktop perf`; the file's order is the order of the tries, and
    # # starts a comment that runs to the end of the line.
    vms=$(awk -v kind="$kind" '{ sub(/#.*/, ""); for (i = 2; i <= NF; i++) if ($i == kind) { print $1; next } }' "$pool")
    [ -n "$vms" ] || { echo "lock: $pool lists no $kind VM" >&2; exit 1; }
    deadline=$((SECONDS + timeout))
    said=""
    while :; do
      for candidate in $vms; do
        lock=$(lock_of "$candidate")
        # A held lock needs no tart call, which costs an SSH round trip for a remote VM.
        if [ -d "$lock" ] && ! stale; then continue; fi
        if ! running "$candidate"; then
          [[ "$said" == *" $candidate "* ]] || echo "lock: skipping $candidate, it is not running" >&2
          said+=" $candidate "
          continue
        fi
        if take "$name" >&2; then
          echo "lock: acquired $candidate by $name" >&2
          echo "$candidate"
          exit 0
        fi
      done
      if [ "$SECONDS" -ge "$deadline" ]; then
        echo "lock: no $kind VM came free in ${timeout}s; run acquire-any again" >&2
        exit 1
      fi
      [[ "$said" == *" (waiting) "* ]] || echo "lock: every running $kind VM is busy; waiting" >&2
      said+=" (waiting) "
      sleep 1
    done ;;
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
  *) sed -n '2,5p' "$0"; exit 2 ;;
esac
