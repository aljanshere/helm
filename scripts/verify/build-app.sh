#!/bin/bash
# Usage: build-app.sh <sha> [--bundle-id <id>] | build-app.sh --gc [--apply]
# Builds Helm at <sha>, shortened to 7 characters, from /tmp/helm-verify/<sha>/src (added as a worktree when
# missing) into /tmp/helm-verify/<sha>/Helm.app, with bundle identifier <id> (default com.aljan.helm.verify).
# Another bundle id goes to /tmp/helm-verify/<sha>/<id>/Helm.app, so it never replaces the granted build.
# com.aljan.helm.verify-desktop is the desktop test build (HelmDesktopTestBuild=YES), the only one m1-desk launches.
# A complete build of the same commit and bundle id (Helm.app.done beside it, a valid signature) is reused. One build
# per commit runs at a time; a second caller waits for it, then reuses it.
# Run it as HELM_LANE=<lane> build-app.sh ... to lease the build: the lease is <build>/leases/<lane>, helmctl teardown
# drops it, and --gc keeps any build with a lease touched in the last 6 hours.
# --gc lists builds of commits merged into origin/main over 3 hours ago with no live lease; --apply unregisters them
# from Launch Services and deletes them.
set -euo pipefail
usage() { echo "usage: build-app.sh <sha> [--bundle-id <id>] | build-app.sh --gc [--apply]" >&2; exit 2; }
builds=${HELM_VERIFY_BUILDS:-/tmp/helm-verify}
lane=${HELM_LANE:-}
[ -z "$lane" ] || [[ "$lane" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "build-app: lane '$lane' is not a plain name" >&2; exit 2; }
lease_minutes=360
merged_hours=3
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
repo=$(cd "$(dirname "$0")/../.." && git rev-parse --path-format=absolute --git-common-dir)
leased() { [ -n "$(find "$1/leases" -type f -mmin "-$lease_minutes" 2> /dev/null)" ]; }

gc() {
  local apply=$1 root name full merged_by merged_at chain
  chain=$(git --git-dir="$repo" rev-list --first-parent origin/main)
  for root in "$builds"/*; do
    name=$(basename "$root")
    [[ -d "$root" && "$name" =~ ^([0-9a-f]{7})(-.+)?$ ]] || continue
    if ! full=$(git --git-dir="$repo" rev-parse --verify -q "${BASH_REMATCH[1]}^{commit}"); then
      echo "keep $root: unknown commit"
      continue
    fi
    if ! git --git-dir="$repo" merge-base --is-ancestor "$full" origin/main; then
      echo "keep $root: not merged into origin/main"
      continue
    fi
    # The commit reached main with the oldest commit on main's first-parent line that is it or descends from it.
    merged_by=$(grep -Fx -f <(echo "$full"; git --git-dir="$repo" rev-list --ancestry-path "$full..origin/main") <<< "$chain" | tail -1)
    merged_at=$(git --git-dir="$repo" log -1 --format=%ct "$merged_by")
    if [ $(($(date +%s) - merged_at)) -lt $((merged_hours * 3600)) ]; then
      echo "keep $root: merged under $merged_hours hours ago"
      continue
    fi
    if leased "$root"; then
      echo "keep $root: leased by $(ls "$root/leases" | tr '\n' ' ')"
      continue
    fi
    if [ "$apply" != 1 ]; then
      echo "would delete $root"
      continue
    fi
    # The build lock keeps a build or reuse of this commit from starting while it goes; a lease taken before the
    # lock was free shows on the second look.
    exec 9>> "$root/build.lock"
    if ! lockf -s -t 0 9 || leased "$root"; then
      echo "keep $root: a lane is building or leasing it"
      exec 9>&-
      continue
    fi
    while IFS= read -r app; do
      # A build no app ever opened was never registered, and lsregister fails on it; deleting it is still right.
      "$lsregister" -u "$app" 2> /dev/null || true
    done < <(find "$root" -name Helm.app -type d -prune)
    [ ! -e "$root/src/.git" ] || git --git-dir="$repo" worktree remove --force "$root/src"
    rm -rf "$root"
    exec 9>&-
    echo "deleted $root"
  done
}

sha=""
bundle_id=com.aljan.helm.verify
while [ $# -gt 0 ]; do
  case "$1" in
    --gc)
      [ $# -le 2 ] && [ -z "$sha" ] || usage
      case "${2:-}" in --apply) gc 1 ;; "") gc 0 ;; *) usage ;; esac
      exit 0 ;;
    --bundle-id) [ $# -ge 2 ] || usage; bundle_id=$2; shift 2 ;;
    -*) echo "build-app: unknown option $1" >&2; usage ;;
    *) [ -z "$sha" ] || usage; sha=$1; shift ;;
  esac
done
[[ "$sha" =~ ^[0-9a-f]{7,40}$ ]] || { echo "build-app: <sha> must be 7 to 40 lowercase hex digits" >&2; usage; }
[[ "$bundle_id" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "build-app: bad bundle id $bundle_id" >&2; usage; }
# One commit gets one folder, whatever SHA length the caller passed.
sha=$(git --git-dir="$repo" rev-parse --verify --short=7 "$sha^{commit}")
root=$builds/$sha
src=$root/src
out=$root
[ "$bundle_id" = com.aljan.helm.verify ] || out=$root/$bundle_id
app=$out/Helm.app
done_marker=$out/Helm.app.done

mkdir -p "$root"
# Held until this script exits. Children run with fd 9 closed, so a build daemon that outlives them cannot keep it.
exec 9>> "$root/build.lock"
if ! lockf -s -t 0 9; then
  echo "build-app: another lane is building $sha; waiting"
  lockf -s 9
fi
[ -e "$root/build.lock" ] || { echo "build-app: --gc deleted $root while this waited; run again" >&2; exit 1; }
if [ -n "$lane" ]; then
  mkdir -p "$root/leases"
  touch "$root/leases/$lane"
fi

signed() {
  local signature
  codesign --verify --strict "$app" 9>&- || return 1
  signature=$(codesign -dvv "$app" 2>&1 9>&-)
  if grep -q "Signature=adhoc" <<< "$signature" || ! grep -q "^Authority=" <<< "$signature"; then
    echo "build-app: $app has an ad-hoc signature" >&2
    echo "$signature" >&2
    return 1
  fi
  if ! grep -qx "Identifier=$bundle_id" <<< "$signature"; then
    echo "build-app: $app is not signed as $bundle_id" >&2
    return 1
  fi
  grep -E "^(Identifier|Authority|TeamIdentifier)=" <<< "$signature"
}

if [ "$(cat "$done_marker" 2> /dev/null)" = "$sha $bundle_id" ] && signed; then
  echo "reused the complete build of $sha"
  echo "built $app"
  exit 0
fi
rm -f "$done_marker"
[ -d "$src" ] || git --git-dir="$repo" worktree add --detach "$src" "$sha" 9>&-
desktop_test=NO
[ "$bundle_id" = com.aljan.helm.verify-desktop ] && desktop_test=YES
"$src/scripts/build.sh" PRODUCT_BUNDLE_IDENTIFIER="$bundle_id" HELM_DESKTOP_TEST_BUILD="$desktop_test" 9>&-
built=$src/DerivedData/Build/Products/Release/Helm.app
mkdir -p "$out"
rm -rf "$app"
ditto "$built" "$app" 9>&-
signed || exit 1
echo "$sha $bundle_id" > "$done_marker"
echo "built $app"
