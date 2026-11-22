#!/bin/bash
# Exercises build-app.sh against a scratch build folder and a stub build.sh that signs a tiny bundle with Helm Dev,
# never the live /tmp/helm-verify builds.
set -euo pipefail
build_app=$(cd "$(dirname "$0")/.." && pwd)/build-app.sh
repo=$(cd "$(dirname "$0")/../../.." && git rev-parse --path-format=absolute --git-common-dir)
scratch=$(mktemp -d)
trap 'kill $(jobs -p) 2> /dev/null; rm -rf "$scratch"' EXIT
export HELM_VERIFY_BUILDS=$scratch/builds
check() { [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2', want '$3')" >&2; exit 1; }; echo "ok: $1"; }

sha=$(git --git-dir="$repo" rev-parse --short=7 HEAD)
root=$HELM_VERIFY_BUILDS/$sha
mkdir -p "$root/src/scripts"
cat > "$root/src/scripts/build.sh" << 'STUB'
#!/bin/bash
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
echo run >> "$src/runs"
sleep 2
[ ! -e "$src/fail" ] || exit 1
app=$src/DerivedData/Build/Products/Release/Helm.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp /usr/bin/true "$app/Contents/MacOS/Helm"
printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
  '<key>CFBundleExecutable</key><string>Helm</string>' "<key>CFBundleIdentifier</key><string>${1#*=}</string>" \
  '</dict></plist>' > "$app/Contents/Info.plist"
codesign -f -s "Helm Dev" "$app" 2> /dev/null
STUB
chmod +x "$root/src/scripts/build.sh"
runs() { wc -l < "$root/src/runs" | tr -d ' '; }

HELM_LANE=one "$build_app" "$sha" > "$scratch/one.log" 2>&1 &
HELM_LANE=two "$build_app" "$sha" > "$scratch/two.log" 2>&1 &
wait
check "two lanes at once build once" "$(runs)" 1
check "both lanes get the app" "$(grep -h '^built ' "$scratch"/one.log "$scratch"/two.log | sort -u)" "built $root/Helm.app"
check "the second lane waited and reused" "$(cat "$scratch"/one.log "$scratch"/two.log | grep -c 'waiting\|reused')" 2
check "both lanes hold a lease" "$(ls "$root/leases" | tr '\n' ' ')" "one two "

"$build_app" "${sha}" > /dev/null
check "a complete build is reused" "$(runs)" 1
"$build_app" "$sha" --bundle-id com.aljan.helm.verify-noperm > /dev/null
check "another bundle id builds its own app" "$(runs)" 2
check "it lands in its own folder" "$(cat "$root/com.aljan.helm.verify-noperm/Helm.app.done")" "$sha com.aljan.helm.verify-noperm"

cp /usr/bin/false "$root/Helm.app/Contents/MacOS/Helm"
"$build_app" "$sha" > /dev/null
check "a build whose signature no longer verifies is rebuilt" "$(runs)" 3

# A build killed after the copy leaves the app but no completion marker.
rm "$root/Helm.app.done"
"$build_app" "$sha" > /dev/null
check "an app with no completion marker is rebuilt" "$(runs)" 4

rm "$root/Helm.app.done"
touch "$root/src/fail"
"$build_app" "$sha" > /dev/null 2>&1 && failed=no || failed=yes
check "a failed build fails" "$failed" yes
check "a failed build leaves no completion marker" "$([ -e "$root/Helm.app.done" ] && echo yes || echo no)" no
rm "$root/src/fail"
"$build_app" "$sha" > /dev/null
check "the build after a failure runs again" "$(runs)" 6
"$build_app" "$sha" > /dev/null
check "and is reused once complete" "$(runs)" 6

# --gc: fake builds of real commits. The old one was merged over 3 hours ago; the unmerged one is a new commit.
old=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --format=%h --abbrev=7 origin/main)
old_leased=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --skip=1 --format=%h --abbrev=7 origin/main)
old_busy=$(git --git-dir="$repo" log --first-parent --before="4 hours ago" -1 --skip=2 --format=%h --abbrev=7 origin/main)
unmerged=$(git --git-dir="$repo" commit-tree -m build-app-test "origin/main^{tree}" | cut -c 1-7)
for name in "$old" "$old-hand" "$old_leased" "$old_busy" "$unmerged" bin; do mkdir -p "$HELM_VERIFY_BUILDS/$name/Helm.app"; done
mkdir -p "$HELM_VERIFY_BUILDS/$old_leased/leases"
touch "$HELM_VERIFY_BUILDS/$old_leased/leases/lane-x"
mkdir -p "$HELM_VERIFY_BUILDS/$old/leases"
touch -t "$(date -v-7H +%Y%m%d%H%M)" "$HELM_VERIFY_BUILDS/$old/leases/crashed-lane"

"$build_app" --gc > "$scratch/dry.log"
check "a dry run names the old build" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$old$" "$scratch/dry.log")" 1
check "a dry run names a suffixed old build" "$(grep -c "would delete $HELM_VERIFY_BUILDS/$old-hand$" "$scratch/dry.log")" 1
check "a dry run deletes nothing" "$(ls "$HELM_VERIFY_BUILDS" | wc -l | tr -d ' ')" 7
check "a leased build is kept" "$(grep -c "keep $HELM_VERIFY_BUILDS/$old_leased: leased by lane-x" "$scratch/dry.log")" 1
check "an unmerged build is kept" "$(grep -c "keep $HELM_VERIFY_BUILDS/$unmerged: not merged" "$scratch/dry.log")" 1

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
check "apply keeps the unmerged build" "$([ -e "$HELM_VERIFY_BUILDS/$unmerged" ] && echo kept || echo gone)" kept
check "apply keeps a folder that is no build" "$([ -e "$HELM_VERIFY_BUILDS/bin" ] && echo kept || echo gone)" kept
echo "build-app-test: all passed"
