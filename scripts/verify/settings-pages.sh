#!/bin/bash
# Usage: HELM_VM=<vm> HELM_LANE=<lane> scripts/verify/settings-pages.sh [title...]
# Lists the System Settings pages that root search finds on the VM's macOS, opens each page's URL in the VM, and
# prints one tab-separated line per page: id, Helm's title, the System Settings window title, and ok or CHECK.
# A General page such as Login Items titles its window by its longer name, so CHECK lines need a look.
# With titles given, it opens only those pages. The lane must hold the lock.
set -euo pipefail
: "${HELM_LANE:?HELM_LANE must name the lane that holds the lock}"
dir=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$(dirname "$dir")")
source "$dir/guest-root.sh"
"$dir/lock.sh" renew "$HELM_LANE" > /dev/null
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cat "$repo/Sources/HelmCore/System/SystemSettingsPane.swift" > "$scratch/main.swift"
cat >> "$scratch/main.swift" << 'EOF'
for pane in SystemSettingsCatalog.panes() {
    print([pane.id, pane.title, pane.keywords.first ?? ""].joined(separator: "\t"))
}
EOF
swiftc -O "$scratch/main.swift" -o "$scratch/settings-pages"
lister=$guest_root/lanes/$HELM_LANE/settings-pages
"$dir/vmssh" -- "mkdir -p $guest_root/lanes/$HELM_LANE && cat > $lister && chmod +x $lister" < "$scratch/settings-pages"
"$dir/vmssh" -- "$lister" | sort -t$'\t' -k2 > "$scratch/pages.tsv"
echo "$(wc -l < "$scratch/pages.tsv" | tr -d ' ') pages" >&2
while IFS=$'\t' read -r id title other; do
  if [ $# -gt 0 ] && ! printf '%s\n' "$@" | grep -qxF "$title"; then continue; fi
  window=$("$dir/vmssh" -- "open 'x-apple.systempreferences:$id'; sleep 2.5; osascript -e 'tell application \"System Events\" to get name of front window of process \"System Settings\"'" 2>&1 < /dev/null || true)
  "$dir/lock.sh" renew "$HELM_LANE" > /dev/null
  verdict=CHECK
  if [ "$window" = "$title" ] || { [ -n "$other" ] && [ "$window" = "$other" ]; }; then verdict=ok; fi
  printf '%s\t%s\t%s\t%s\n' "$id" "$title" "$window" "$verdict"
done < "$scratch/pages.tsv"
"$dir/vmssh" -- "osascript -e 'quit app \"System Settings\"'" > /dev/null 2>&1 || true
