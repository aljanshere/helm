#!/bin/bash
# Usage: build-app.sh <sha> [--bundle-id <id>]
# Builds Helm at <sha>, shortened to 7 characters, from /tmp/helm-verify/<sha>/src (added as a worktree when
# missing) into /tmp/helm-verify/<sha>/Helm.app, with bundle identifier <id> (default com.aljan.helm.verify).
# Another bundle id goes to /tmp/helm-verify/<sha>/<id>/Helm.app, so it never replaces the granted build.
set -euo pipefail
usage() { echo "usage: build-app.sh <sha> [--bundle-id <id>]" >&2; exit 2; }
sha=""
bundle_id=com.aljan.helm.verify
while [ $# -gt 0 ]; do
  case "$1" in
    --bundle-id) [ $# -ge 2 ] || usage; bundle_id=$2; shift 2 ;;
    -*) echo "build-app: unknown option $1" >&2; usage ;;
    *) [ -z "$sha" ] || usage; sha=$1; shift ;;
  esac
done
[[ "$sha" =~ ^[0-9a-f]{7,40}$ ]] || { echo "build-app: <sha> must be 7 to 40 lowercase hex digits" >&2; usage; }
[[ "$bundle_id" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "build-app: bad bundle id $bundle_id" >&2; usage; }
repo=$(cd "$(dirname "$0")/../.." && git rev-parse --path-format=absolute --git-common-dir)
# One commit gets one folder, whatever SHA length the caller passed.
sha=$(git --git-dir="$repo" rev-parse --verify --short=7 "$sha^{commit}")
root=/tmp/helm-verify/$sha
src=$root/src
[ -d "$src" ] || git --git-dir="$repo" worktree add --detach "$src" "$sha"
"$src/scripts/build.sh" PRODUCT_BUNDLE_IDENTIFIER="$bundle_id"
built=$src/DerivedData/Build/Products/Release/Helm.app
out=$root
[ "$bundle_id" = com.aljan.helm.verify ] || out=$root/$bundle_id
mkdir -p "$out"
rm -rf "$out/Helm.app"
ditto "$built" "$out/Helm.app"
signature=$(codesign -dvv "$out/Helm.app" 2>&1)
if grep -q "Signature=adhoc" <<< "$signature" || ! grep -q "^Authority=" <<< "$signature"; then
  echo "build-app: $out/Helm.app has an ad-hoc signature" >&2
  echo "$signature" >&2
  exit 1
fi
grep -E "^(Identifier|Authority|TeamIdentifier)=" <<< "$signature"
echo "built $out/Helm.app"
