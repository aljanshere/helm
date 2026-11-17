#!/bin/bash
# Usage: build-app.sh <sha>
# Builds Helm at <sha> from /tmp/helm-verify/<sha>/src (added as a worktree when missing) into
# /tmp/helm-verify/<sha>/Helm.app, with bundle identifier com.aljan.helm.verify.
set -euo pipefail
sha=${1:?usage: build-app.sh <sha>}
repo=$(cd "$(dirname "$0")/../.." && git rev-parse --path-format=absolute --git-common-dir)
root=/tmp/helm-verify/$sha
src=$root/src
[ -d "$src" ] || git --git-dir="$repo" worktree add --detach "$src" "$sha"
"$src/scripts/build.sh" PRODUCT_BUNDLE_IDENTIFIER=com.aljan.helm.verify
built=$src/DerivedData/Build/Products/Release/Helm.app
rm -rf "$root/Helm.app"
ditto "$built" "$root/Helm.app"
signature=$(codesign -dvv "$root/Helm.app" 2>&1)
if grep -q "Signature=adhoc" <<< "$signature" || ! grep -q "^Authority=" <<< "$signature"; then
  echo "build-app: $root/Helm.app has an ad-hoc signature" >&2
  echo "$signature" >&2
  exit 1
fi
grep -E "^(Identifier|Authority|TeamIdentifier)=" <<< "$signature"
echo "built $root/Helm.app"
