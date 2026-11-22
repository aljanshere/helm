#!/bin/bash
# Usage: grant-tcc.sh <Helm.app>
# Grants Accessibility, Input Monitoring, and Screen Recording to the app's bundle identifier inside helm-vm,
# the way mac-test-base granted them to sshd: rows in the system TCC.db, which SIP (off in the VM) leaves writable.
# The rows pin the app's designated requirement, so they hold across rebuilds signed with the same identity.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
app=${1:?usage: grant-tcc.sh <Helm.app>}
bundle_id=$(defaults read "$app/Contents/Info.plist" CFBundleIdentifier)
vm=${HELM_VM:-helm-vm}
source "$dir/vm-host.sh"
# SIP keeps a real Mac's TCC.db read-only, so on a desktop this only reports what its owner granted in Settings.
if [ -n "$desktop" ]; then
  granted=$("$dir/vmssh" -- "sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \
    \"SELECT service FROM access WHERE client = '$bundle_id' AND auth_value = 2\"")
  missing=0
  for service in kTCCServiceAccessibility kTCCServiceListenEvent kTCCServiceScreenCapture; do
    if grep -qx "$service" <<< "$granted"; then echo "granted $service"; else echo "missing $service"; missing=1; fi
  done
  [ "$missing" = 0 ] || echo "grant-tcc: $vm is a real Mac; grant $bundle_id the missing rows in System Settings" >&2
  exit "$missing"
fi
requirement=$(codesign -d -r- "$app" 2>&1 | sed -n 's/^designated => //p')
[ -n "$requirement" ] || { echo "grant-tcc: no designated requirement in $app" >&2; exit 1; }
blob=$(mktemp)
csreq -r- -b "$blob" <<< "$requirement"
hex=$(xxd -p "$blob" | tr -d '\n')
rm -f "$blob"
sql="BEGIN;"
for service in kTCCServiceAccessibility kTCCServiceListenEvent kTCCServiceScreenCapture; do
  sql+="INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, csreq, flags)"
  sql+=" VALUES ('$service', '$bundle_id', 0, 2, 4, 1, X'$hex', 0);"
done
sql+="COMMIT;"
"$dir/vmssh" -- "sudo sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \"$sql\" && sudo killall tccd"
"$dir/vmssh" -- "sudo sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \
  \"SELECT service, client, auth_value FROM access WHERE client = '$bundle_id'\""
echo "granted $bundle_id ($requirement)"
