#!/bin/bash
# Exercises lock.sh against a scratch lock, never the live lane lock.
set -euo pipefail
lock_sh=$(cd "$(dirname "$0")/.." && pwd)/lock.sh
scratch=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null || true; rm -rf "$scratch"' EXIT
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
for command in launch shot hotkey; do
  HELM_LANE='../c' "$(dirname "$lock_sh")/helmctl" "$command" /x 2> "$scratch/$command.err" && refused=no || refused=yes
  check "$command refuses lane '../c'" "$refused" yes
  check "$command with lane '../c' stops at the name check" "$(grep -c 'is not a plain name' "$scratch/$command.err")" 1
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

# acquire-any runs against a scratch pool of local VM names and a tart stub that reports which of them run.
unset HELM_VERIFY_LOCK
export HELM_VERIFY_LOCK_DIR=$scratch/locks HELM_VERIFY_POOL=$scratch/pool
mkdir -p "$scratch/stub" "$HELM_VERIFY_LOCK_DIR"
printf '%s\n' 'p-0 perf' 'f-1 functional' 'f-off functional' 'f-2 functional' 'f-3 functional' 'd-1 desktop perf' \
  > "$HELM_VERIFY_POOL"
printf '%s\n' '#!/bin/bash' '[ "$1" = list ] && printf "local %s x running\n" p-0 f-1 f-2 f-3 d-1 && echo "local f-off x stopped"' > "$scratch/stub/tart"
chmod +x "$scratch/stub/tart"
export PATH=$scratch/stub:$PATH
free_all() { rm -rf "$HELM_VERIFY_LOCK_DIR"/*; }

check "acquire-any prints only the VM name" "$("$lock_sh" acquire-any solo 2> /dev/null)" f-1
check "the VM's own lock names the lane" "$(HELM_VM=f-1 "$lock_sh" status)" solo
check "acquire-any skips a busy VM" "$("$lock_sh" acquire-any next 2> /dev/null)" f-2
check "acquire-any --kind perf takes the perf VM" "$("$lock_sh" acquire-any perfer --kind perf 2> /dev/null)" p-0
check "a second perf lane takes the line that lists perf second" \
  "$("$lock_sh" acquire-any perfer2 --kind perf 2> /dev/null)" d-1
HELM_VM=p-0 "$lock_sh" release perfer > /dev/null
check "a freed first perf VM is taken first again" "$("$lock_sh" acquire-any perfer3 --kind perf 2> /dev/null)" p-0
HELM_VM=d-1 "$lock_sh" release perfer2 > /dev/null
check "acquire-any --kind desktop takes the line that lists desktop first" \
  "$("$lock_sh" acquire-any desk --kind desktop 2> /dev/null)" d-1
HELM_VM=d-1 "$lock_sh" release desk > /dev/null
HELM_VERIFY_POOL=$scratch/commented-pool
printf '%s\n' '# d-1 desktop' '#d-1 desktop' '  # d-1 desktop' 'p-0 perf # desktop' > "$HELM_VERIFY_POOL"
"$lock_sh" acquire-any commented --kind desktop --timeout 0 2> "$scratch/commented.err" && refused=no || refused=yes
check "a comment, indented or mid-line, lists no VM" "$refused$(grep -c 'lists no desktop VM' "$scratch/commented.err")" yes1
HELM_VERIFY_POOL=$scratch/pool
HELM_VM=f-1 "$lock_sh" release solo > /dev/null
check "release by VM frees it for acquire-any" "$("$lock_sh" acquire-any again 2> /dev/null)" f-1
"$lock_sh" acquire-any last --timeout 0 > /dev/null 2>&1
"$lock_sh" acquire-any none --timeout 0 2> "$scratch/none.err" && refused=no || refused=yes
check "a full pool fails at the timeout" "$refused" yes
check "a stopped VM is skipped, never taken" "$(grep -c 'skipping f-off' "$scratch/none.err")" 1
check "the stopped VM's lock stays free" "$(HELM_VM=f-off "$lock_sh" status)" free

"$lock_sh" acquire-any waiter --timeout 30 > "$scratch/waiter.out" 2> /dev/null &
sleep 2
HELM_VM=f-2 "$lock_sh" release next > /dev/null
wait $!
check "a waiting acquire-any takes the VM that frees" "$(cat "$scratch/waiter.out")" f-2
free_all

# Race: many lanes at once must get distinct VMs, and exactly as many as run.
for round in $(seq 1 10); do
  for lane in $(seq 1 12); do "$lock_sh" acquire-any "r$round-$lane" --timeout 0 > "$scratch/race-$lane" 2> /dev/null & done
  wait || true
  won=$(cat "$scratch"/race-* | sort)
  check "race round $round: three lanes win" "$(wc -l <<< "$won" | tr -d ' ')" 3
  check "race round $round: winners hold distinct VMs" "$(tr '\n' ' ' <<< "$won")" "f-1 f-2 f-3 "
  for vm in f-1 f-2 f-3; do
    lane=$(HELM_VM=$vm "$lock_sh" status)
    check "race round $round: $vm's holder printed $vm" "$(cat "$scratch/race-${lane#r$round-}")" "$vm"
  done
  rm -f "$scratch"/race-*
  free_all
done

# Race on a stale lock: one waiter clears it, and only one lane ends up holding it.
printf '%s\n' 'f-1 functional' > "$HELM_VERIFY_POOL"
for round in $(seq 1 10); do
  HELM_VM=f-1 "$lock_sh" acquire crashed > /dev/null
  touch -t "$(date -v-20M +%Y%m%d%H%M)" "$HELM_VERIFY_LOCK_DIR/driver-f-1.lock/owner"
  for lane in $(seq 1 12); do "$lock_sh" acquire-any "s$round-$lane" --timeout 0 > "$scratch/race-$lane" 2> /dev/null & done
  wait || true
  check "stale round $round: one lane wins" "$(cat "$scratch"/race-* | wc -l | tr -d ' ')" 1
  check "stale round $round: the lock names a lane that printed f-1" \
    "$(cat "$scratch/race-$(HELM_VM=f-1 "$lock_sh" status | sed "s/^s$round-//")")" f-1
  rm -f "$scratch"/race-*
  free_all
done
echo "lock-test: all passed"
