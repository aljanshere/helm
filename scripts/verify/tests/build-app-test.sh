#!/bin/bash
# Exercises build-app.sh against a scratch build folder and a stub build.sh that signs a tiny bundle with Helm Dev,
# never the live /tmp/helm-verify builds.
set -euo pipefail
build_app=$(cd "$(dirname "$0")/.." && pwd)/build-app.sh
repo=$(cd "$(dirname "$0")/../../.." && git rev-parse --path-format=absolute --git-common-dir)
scratch=$(mktemp -d)
test_refs=()
drop_test_refs() { local ref; for ref in ${test_refs[@]+"${test_refs[@]}"}; do git --git-dir="$repo" update-ref -d "$ref" 2> /dev/null || true; done; }
trap 'kill $(jobs -p) 2> /dev/null || true; drop_test_refs; rm -rf "$scratch"' EXIT
export HELM_VERIFY_BUILDS=$scratch/builds
export HELM_VERIFY_LOCK_DIR=$scratch/locks
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }

sha=$(git --git-dir="$repo" rev-parse --short=7 HEAD)
root=$HELM_VERIFY_BUILDS/$sha
cat > "$scratch/build.sh" << 'STUB'
#!/bin/bash
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
echo run >> "$src/../runs"
sleep 2
[ ! -e "$src/../fail" ] || exit 1
app=$src/DerivedData/Build/Products/Release/Helm.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp /usr/bin/true "$app/Contents/MacOS/Helm"
printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
  '<key>CFBundleExecutable</key><string>Helm</string>' "<key>CFBundleIdentifier</key><string>${1#*=}</string>" \
  '</dict></plist>' > "$app/Contents/Info.plist"
codesign -f -s "Helm Dev" "$app" 2> /dev/null
STUB
chmod +x "$scratch/build.sh"
# A complete build removes src, so the stub goes back in before each build, as the real worktree is added back.
stub() { mkdir -p "$root/src/scripts"; cp "$scratch/build.sh" "$root/src/scripts/build.sh"; }
runs() { wc -l < "$root/runs" | tr -d ' '; }

stub
HELM_LANE=one "$build_app" "$sha" > "$scratch/one.log" 2>&1 &
HELM_LANE=two "$build_app" "$sha" > "$scratch/two.log" 2>&1 &
wait
check "two lanes at once build once" "$(runs)" 1
check "both lanes get the app" "$(grep -h '^built ' "$scratch"/one.log "$scratch"/two.log | sort -u)" "built $root/Helm.app"
check "the second lane waited and reused" "$(cat "$scratch"/one.log "$scratch"/two.log | grep -c 'waiting\|reused')" 2
check "both lanes hold a lease" "$(ls "$root/leases" | tr '\n' ' ')" "one two "
check "a complete build keeps only the app, its marker, leases, and the lock" "$(ls "$root" | grep -v '^runs$' | LC_ALL=C sort | tr '\n' ' ')" "Helm.app Helm.app.done build.lock leases "

"$build_app" "${sha}" > /dev/null
check "a complete build is reused without its source" "$(runs)" 1
stub
"$build_app" "$sha" --bundle-id com.aljan.helm.verify-noperm > /dev/null
check "another bundle id builds its own app" "$(runs)" 2
check "it lands in its own folder" "$(cat "$root/com.aljan.helm.verify-noperm/Helm.app.done")" "$sha com.aljan.helm.verify-noperm"
check "and removes the source too" "$([ -e "$root/src" ] && echo yes || echo no)" no

cp /usr/bin/false "$root/Helm.app/Contents/MacOS/Helm"
stub
"$build_app" "$sha" > /dev/null
check "a build whose signature no longer verifies is rebuilt" "$(runs)" 3

# A build killed after the copy leaves the app but no completion marker.
rm "$root/Helm.app.done"
stub
"$build_app" "$sha" > /dev/null
check "an app with no completion marker is rebuilt" "$(runs)" 4

rm "$root/Helm.app.done"
touch "$root/fail"
stub
"$build_app" "$sha" > /dev/null 2>&1 && failed=no || failed=yes
check "a failed build fails" "$failed" yes
check "a failed build leaves no completion marker" "$([ -e "$root/Helm.app.done" ] && echo yes || echo no)" no
rm "$root/fail"
"$build_app" "$sha" > /dev/null
check "the build after a failure runs again" "$(runs)" 6
"$build_app" "$sha" > /dev/null
check "and is reused once complete" "$(runs)" 6

# --gc: fake builds of real commits. The old one was merged over 3 hours ago; the unmerged one is a new commit.
old=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --format=%h --abbrev=7 origin/main)
old_leased=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --skip=1 --format=%h --abbrev=7 origin/main)
old_busy=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --skip=2 --format=%h --abbrev=7 origin/main)
unmerged=$(git --git-dir="$repo" commit-tree -m build-app-test "origin/main^{tree}" | cut -c 1-7)
unmerged_stale=$(git --git-dir="$repo" commit-tree -m build-app-test-stale "origin/main^{tree}" | cut -c 1-7)
unmerged_owned=$(git --git-dir="$repo" commit-tree -m build-app-test-owned "origin/main^{tree}" | cut -c 1-7)
for name in "$old" "$old-hand" "$old_leased" "$old_busy" "$unmerged" "$unmerged_stale" "$unmerged_owned" bin; do
  mkdir -p "$HELM_VERIFY_BUILDS/$name/Helm.app"
done
mkdir -p "$HELM_VERIFY_BUILDS/$old_leased/leases"
touch "$HELM_VERIFY_BUILDS/$old_leased/leases/lane-x"
four_hours_ago=$(date -v-4H +%Y%m%d%H%M)
mkdir -p "$HELM_VERIFY_BUILDS/$old/leases" "$HELM_VERIFY_BUILDS/$unmerged_stale/leases" "$HELM_VERIFY_BUILDS/$unmerged_owned/leases"
touch -t "$(date -v-7H +%Y%m%d%H%M)" "$HELM_VERIFY_BUILDS/$old/leases/crashed-lane"
touch -t "$four_hours_ago" "$HELM_VERIFY_BUILDS/$unmerged_stale/leases/gone-lane" "$HELM_VERIFY_BUILDS/$unmerged_owned/leases/long-lane"
touch -t "$four_hours_ago" "$HELM_VERIFY_BUILDS/$unmerged_stale" "$HELM_VERIFY_BUILDS/$unmerged_owned"
"$build_app" --gc > "$scratch/nolock.log"
check "a dry run with no lock held still names the old build" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$old$" "$scratch/nolock.log")" 1

mkdir -p "$HELM_VERIFY_LOCK_DIR/driver-vm-x.lock"
echo long-lane > "$HELM_VERIFY_LOCK_DIR/driver-vm-x.lock/owner"

"$build_app" --gc > "$scratch/dry.log"
check "a dry run names the old build" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$old$" "$scratch/dry.log")" 1
check "a dry run names a suffixed old build" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$old-hand$" "$scratch/dry.log")" 1
check "a dry run names an unmerged build with only stale leases" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$unmerged_stale$" "$scratch/dry.log")" 1
check "a dry run deletes nothing" "$(ls "$HELM_VERIFY_BUILDS" | wc -l | tr -d ' ')" 9
check "a leased build is kept" "$(grep -c "keep $HELM_VERIFY_BUILDS/$old_leased: leased by lane-x" "$scratch/dry.log")" 1
check "a recent unmerged build is kept" "$(grep -c "keep $HELM_VERIFY_BUILDS/$unmerged: not merged" "$scratch/dry.log")" 1
check "an old unmerged build whose lane holds a VM lock is kept" "$(grep -c "keep $HELM_VERIFY_BUILDS/$unmerged_owned: leased by long-lane" "$scratch/dry.log")" 1

# Twin refs pin a twin commit for as long as its build lives.
test_refs+=(refs/helm-twin/build-app-test-stale refs/helm-twin/build-app-test-recent)
git --git-dir="$repo" update-ref refs/helm-twin/build-app-test-stale "$unmerged_stale"
git --git-dir="$repo" update-ref refs/helm-twin/build-app-test-recent "$unmerged"

# A build in progress holds the build lock.
mkdir -p "$scratch/busy"
(exec 9>> "$HELM_VERIFY_BUILDS/$old_busy/build.lock"; lockf -s 9; touch "$scratch/busy/held"; exec sleep 30) &
holder=$!
until [ -e "$scratch/busy/held" ]; do sleep 0.1; done
"$build_app" --gc --apply > "$scratch/apply.log"
kill "$holder"; wait "$holder" 2> /dev/null || true
check "apply deletes the old build" "$([ -e "$HELM_VERIFY_BUILDS/$old" ] && echo kept || echo gone)" gone
check "apply deletes the suffixed old build" "$([ -e "$HELM_VERIFY_BUILDS/$old-hand" ] && echo kept || echo gone)" gone
check "apply keeps the leased build" "$([ -e "$HELM_VERIFY_BUILDS/$old_leased" ] && echo kept || echo gone)" kept
check "apply keeps a build that is building" "$(grep -c "keep $HELM_VERIFY_BUILDS/$old_busy: a lane is building" "$scratch/apply.log")" 1
check "apply keeps the recent unmerged build" "$([ -e "$HELM_VERIFY_BUILDS/$unmerged" ] && echo kept || echo gone)" kept
check "apply deletes the stale unmerged build" "$([ -e "$HELM_VERIFY_BUILDS/$unmerged_stale" ] && echo kept || echo gone)" gone
check "apply keeps the unmerged build a lane holds" "$([ -e "$HELM_VERIFY_BUILDS/$unmerged_owned" ] && echo kept || echo gone)" kept
check "apply keeps a folder that is no build" "$([ -e "$HELM_VERIFY_BUILDS/bin" ] && echo kept || echo gone)" kept
check "apply drops the twin ref of a build it deletes" "$(git --git-dir="$repo" rev-parse -q --verify refs/helm-twin/build-app-test-stale || echo gone)" gone
check "apply keeps the twin ref of a build it keeps" "$(git --git-dir="$repo" rev-parse -q --verify refs/helm-twin/build-app-test-recent | cut -c 1-7)" "$unmerged"

# The twin the script must make: the same tree, <sha> as parent, fixed names and dates.
date=$(git --git-dir="$repo" log -1 --format=%cI "$sha")
twin=$(GIT_AUTHOR_NAME=helm-verify GIT_AUTHOR_EMAIL=helm-verify@localhost GIT_AUTHOR_DATE=$date \
  GIT_COMMITTER_NAME=helm-verify GIT_COMMITTER_EMAIL=helm-verify@localhost GIT_COMMITTER_DATE=$date \
  git --git-dir="$repo" commit-tree "$sha^{tree}" -p "$sha" -m "A/A twin of $sha" | cut -c 1-7)
root=$HELM_VERIFY_BUILDS/$twin
git --git-dir="$repo" rev-parse -q --verify "refs/helm-twin/$sha" > /dev/null || test_refs+=("refs/helm-twin/$sha")
stub
"$build_app" "$sha" --twin > "$scratch/twin.log"
check "--twin names its twin" "$(head -1 "$scratch/twin.log")" "twin $twin has the tree of $sha"
check "--twin builds the twin" "$(tail -1 "$scratch/twin.log")" "built $root/Helm.app"
check "the twin has the tree of <sha>" "$(git --git-dir="$repo" rev-parse "$twin^{tree}")" "$(git --git-dir="$repo" rev-parse "$sha^{tree}")"
check "a local ref holds the twin" "$(git --git-dir="$repo" rev-parse --short=7 "refs/helm-twin/$sha")" "$twin"
"$build_app" "$sha" --twin > /dev/null
check "a second --twin reuses the twin's build" "$(runs)" 1
echo "build-app-test: all passed"
