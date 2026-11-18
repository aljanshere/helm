#!/bin/bash
# Exercises lock.sh against a scratch lock, never the live lane lock.
set -euo pipefail
lock_sh=$(cd "$(dirname "$0")/.." && pwd)/lock.sh
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
export HELM_VERIFY_LOCK=$scratch/driver.lock
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }

"$lock_sh" acquire a > /dev/null
check "acquire records the owner" "$("$lock_sh" status)" a

"$lock_sh" release b 2> /dev/null && refused=no || refused=yes
check "release by another lane is refused" "$refused" yes
check "refused release keeps the owner" "$("$lock_sh" status)" a

"$lock_sh" acquire b > "$scratch/b.log" &
sleep 2
check "second lane waits while the first holds" "$("$lock_sh" status)" a
"$lock_sh" release a > /dev/null
wait $!
check "second lane acquires after release" "$("$lock_sh" status)" b
"$lock_sh" release b > /dev/null
check "release frees the lock" "$("$lock_sh" status)" free

# perl is a non-shell parent that exits at once, so the recorded owner pid is dead.
perl -e 'exit system @ARGV' "$lock_sh" acquire crashed > /dev/null
check "crashed lane holds the lock" "$("$lock_sh" status)" crashed
"$lock_sh" acquire c > "$scratch/c.log"
check "stale lock is recovered" "$(grep -c 'recovering stale lock of crashed' "$scratch/c.log")" 1
check "recovering lane owns the lock" "$("$lock_sh" status)" c

# A crashed subagent leaves its live parent's pid behind, so only the idle time frees its lock.
touch -t "$(date -v-20M +%Y%m%d%H%M)" "$HELM_VERIFY_LOCK/owner"
"$lock_sh" renew
"$lock_sh" acquire d > /dev/null &
sleep 2
check "a renewed lock is not idle" "$("$lock_sh" status)" c
touch -t "$(date -v-20M +%Y%m%d%H%M)" "$HELM_VERIFY_LOCK/owner"
wait $!
check "an idle lock with a live owner is recovered" "$("$lock_sh" status)" d
echo "lock-test: all passed"
