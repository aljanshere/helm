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

"$lock_sh" renew c 2> /dev/null && refused=no || refused=yes
check "renew of a free lock is refused" "$refused" yes

# Sibling subagents share one process, so only the lane name may tell them apart.
"$lock_sh" acquire c > /dev/null
"$lock_sh" renew d 2> "$scratch/renew.err" && refused=no || refused=yes
check "renew by another lane is refused" "$refused" yes
check "refused renew names the holder" "$(grep -c 'held by c, not d' "$scratch/renew.err")" 1
"$lock_sh" renew 2> /dev/null && refused=no || refused=yes
check "renew with no lane is refused" "$refused" yes
HELM_LANE=d "$(dirname "$lock_sh")/helmctl" hotkey 2> "$scratch/drive.err" && refused=no || refused=yes
check "helmctl driving as another lane is refused" "$refused" yes
check "refused drive names the holder" "$(grep -c 'held by c, not d' "$scratch/drive.err")" 1
# teardown deletes <guest root>/lanes/<lane> in the guest, so a name that is not one plain folder must stop it first.
"$(dirname "$lock_sh")/helmctl" teardown '' 2> /dev/null && refused=no || refused=yes
check "teardown refuses an empty lane" "$refused" yes
for odd in '../c' '.' '..' 'a/b' 'a b' '-rf'; do
  "$(dirname "$lock_sh")/helmctl" teardown "$odd" 2> "$scratch/teardown.err" && refused=no || refused=yes
  check "teardown refuses lane '$odd'" "$refused" yes
  check "teardown of '$odd' stops at the name check" "$(grep -c 'is not a plain name' "$scratch/teardown.err")" 1
done
check "refused teardowns keep the owner" "$("$lock_sh" status)" c

# A crashed lane leaves no process to check, so only the idle time frees its lock.
touch -t "$(date -v-20M +%Y%m%d%H%M)" "$HELM_VERIFY_LOCK/owner"
"$lock_sh" renew c
"$lock_sh" acquire d > /dev/null &
sleep 2
check "a renewed lock is not idle" "$("$lock_sh" status)" c
touch -t "$(date -v-20M +%Y%m%d%H%M)" "$HELM_VERIFY_LOCK/owner"
wait $!
check "an idle lock is recovered" "$("$lock_sh" status)" d
"$lock_sh" release d > /dev/null
echo "lock-test: all passed"
