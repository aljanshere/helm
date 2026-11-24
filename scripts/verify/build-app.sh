#!/bin/bash
# Usage: build-app.sh <sha> [--bundle-id <id>] [--twin] | build-app.sh --gc [--apply]
# Builds Helm at <sha>, shortened to 7 characters, from /tmp/helm-verify/<sha>/src (added as a worktree when
# missing) into /tmp/helm-verify/<sha>/Helm.app, with bundle identifier <id> (default com.aljan.helm.verify).
# Another bundle id goes to /tmp/helm-verify/<sha>/<id>/Helm.app, so it never replaces the granted build.
# com.aljan.helm.verify-desktop is the desktop test build (HelmDesktopTestBuild=YES), the only one m1-desk launches.
# A complete build of the same commit and bundle id (Helm.app.done beside it, a valid signature) is reused. One build
# per commit runs at a time; a second caller waits for it, then reuses it. A complete build removes the src worktree
# and its DerivedData, so a build keeps only its apps, done markers, leases, and build.lock.
# Run it as HELM_LANE=<lane> build-app.sh ... to lease the build: the lease is <build>/leases/<lane>, helmctl teardown
# drops it. A lease is live while it was touched in the window below or its lane holds a VM lock (lock.sh).
# --twin builds the A/A twin of <sha> instead: a local commit on top of <sha> with the same tree, never pushed, so
# perf-gate.swift can measure what two builds of the same code differ by. The local ref refs/helm-twin/<sha> holds the
# twin; --gc --apply drops it with the twin's build.
# --gc lists builds with no live lease: of commits merged into origin/main over 3 hours ago (lease window 6 hours), and
# of other commits whose folder and leases are over 3 hours old. --apply unregisters them from Launch Services and
# deletes them.
set -euo pipefail
usage() { echo "usage: build-app.sh <sha> [--bundle-id <id>] [--twin] | build-app.sh --gc [--apply]" >&2; exit 2; }
builds=${HELM_VERIFY_BUILDS:-/tmp/helm-verify}
lane=${HELM_LANE:-}
[ -z "$lane" ] || [[ "$lane" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "build-app: lane '$lane' is not a plain name" >&2; exit 2; }
lock_dir=${HELM_VERIFY_LOCK_DIR:-/tmp/helm-verify}
lease_minutes=360
merged_hours=3
unmerged_minutes=180
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
repo=$(cd "$(dirname "$0")/../.." && git rev-parse --path-format=absolute --git-common-dir)
# Usage: leased <build> <minutes>. $owners lists the lanes that hold a VM lock.
leased() {
  local lease
  [ -z "$(find "$1/leases" -type f -mmin "-$2" 2> /dev/null)" ] || return 0
  for lease in "$1"/leases/*; do
    [ -e "$lease" ] && grep -Fxq "$(basename "$lease")" <<< "$owners" && return 0
  done
  return 1
}

gc() {
  local apply=$1 root name full merged_by merged_at chain window owners
  chain=$(git --git-dir="$repo" rev-list --first-parent origin/main)
  # With no lock held the glob stays literal and cat fails; that must not stop gc.
  owners=$(cat "$lock_dir"/driver*.lock/owner 2> /dev/null | cut -d ' ' -f 1 || true)
  for root in "$builds"/*; do
    name=$(basename "$root")
    [[ -d "$root" && "$name" =~ ^([0-9a-f]{7})(-.+)?$ ]] || continue
    if ! full=$(git --git-dir="$repo" rev-parse --verify -q "${BASH_REMATCH[1]}^{commit}"); then
      echo "keep $root: unknown commit"
      continue
    fi
    if git --git-dir="$repo" merge-base --is-ancestor "$full" origin/main; then
      # The commit reached main with the oldest commit on main's first-parent line that is it or descends from it.
      merged_by=$(grep -Fx -f <(echo "$full"; git --git-dir="$repo" rev-list --ancestry-path "$full..origin/main") <<< "$chain" | tail -1)
      merged_at=$(git --git-dir="$repo" log -1 --format=%ct "$merged_by")
      if [ $(($(date +%s) - merged_at)) -lt $((merged_hours * 3600)) ]; then
        echo "keep $root: merged under $merged_hours hours ago"
        continue
      fi
      window=$lease_minutes
    else
      # A build changes its folder when it starts and when it completes.
      if [ -n "$(find "$root" -maxdepth 0 -mmin "-$unmerged_minutes")" ]; then
        echo "keep $root: not merged into origin/main, built in the last $((unmerged_minutes / 60)) hours"
        continue
      fi
      window=$unmerged_minutes
    fi
    if leased "$root" "$window"; then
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
    if ! lockf -s -t 0 9 || leased "$root" "$window"; then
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
    git --git-dir="$repo" for-each-ref --format='%(refname)' --points-at "$full" refs/helm-twin/ |
      while IFS= read -r ref; do git --git-dir="$repo" update-ref -d "$ref"; done
    exec 9>&-
    echo "deleted $root"
  done
}

sha=""
twin=0
bundle_id=com.aljan.helm.verify
while [ $# -gt 0 ]; do
  case "$1" in
    --gc)
      [ $# -le 2 ] && [ -z "$sha" ] || usage
      case "${2:-}" in --apply) gc 1 ;; "") gc 0 ;; *) usage ;; esac
      exit 0 ;;
    --bundle-id) [ $# -ge 2 ] || usage; bundle_id=$2; shift 2 ;;
    --twin) twin=1; shift ;;
    -*) echo "build-app: unknown option $1" >&2; usage ;;
    *) [ -z "$sha" ] || usage; sha=$1; shift ;;
  esac
done
[[ "$sha" =~ ^[0-9a-f]{7,40}$ ]] || { echo "build-app: <sha> must be 7 to 40 lowercase hex digits" >&2; usage; }
[[ "$bundle_id" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "build-app: bad bundle id $bundle_id" >&2; usage; }
# One commit gets one folder, whatever SHA length the caller passed.
sha=$(git --git-dir="$repo" rev-parse --verify --short=7 "$sha^{commit}")
if [ "$twin" = 1 ]; then
  # Fixed names and dates give one twin commit per <sha>, so a second --twin call reuses its build.
  date=$(git --git-dir="$repo" log -1 --format=%cI "$sha")
  twin_sha=$(GIT_AUTHOR_NAME=helm-verify GIT_AUTHOR_EMAIL=helm-verify@localhost GIT_AUTHOR_DATE=$date \
    GIT_COMMITTER_NAME=helm-verify GIT_COMMITTER_EMAIL=helm-verify@localhost GIT_COMMITTER_DATE=$date \
    git --git-dir="$repo" commit-tree "$sha^{tree}" -p "$sha" -m "A/A twin of $sha")
  # No branch holds the twin, so this ref keeps `git gc` from pruning it while its build lives.
  git --git-dir="$repo" update-ref "refs/helm-twin/$sha" "$twin_sha"
  sha=${twin_sha:0:7}
  echo "twin $sha has the tree of $(git --git-dir="$repo" rev-parse --short=7 "$sha^")"
fi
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
# Lanes use only the app; the worktree and its DerivedData take about 1 GB. A rebuild adds the worktree again.
[ ! -e "$src/.git" ] || git --git-dir="$repo" worktree remove --force "$src" 9>&-
rm -rf "$src"
echo "built $app"
