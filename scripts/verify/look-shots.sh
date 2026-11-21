#!/bin/bash
# Usage: HELM_LANE=<lane> scripts/verify/look-shots.sh <Helm.app> <out dir>
# Opens every screen kind in dark and then light mode and saves <out>/<mode>-<screen>.png, so one run shows whether
# the screens share one look. The lane must hold the lock; run teardown afterwards.
set -euo pipefail
app=$1
out=$2
lane=${HELM_LANE:?HELM_LANE must name the lane that holds the lock}
dir=$(cd "$(dirname "$0")" && pwd)
source "$dir/guest-root.sh"
[ -z "$desktop" ] || { echo "look-shots: $vm is a real Mac's desktop; it quits Spotlight and sets the appearance" >&2; exit 1; }
helm=com.aljan.helm.verify
mkdir -p "$out"
ctl() { "$dir/helmctl" "$@" > /dev/null; }
# The whole screen, because `helmctl shot` draws one window on its own but several as the screen area, and a
# behind-window material looks different in the two.
shot() { "$dir/vm" shot "$out/$mode-$1.png" > /dev/null && echo "$out/$mode-$1.png"; }
# Every screen starts from a hidden launcher, so one failed step does not leak into the next shot.
fresh() {
  # A VM restarted after a crash can leave the Spotlight bar open over the screens.
  "$dir/vmssh" -- "killall Spotlight 2> /dev/null || true"
  ctl launch "$app" --data "$data"
  ctl appearance "$mode"
}
open_root() {
  ctl hotkey
  sleep 0.4
}
run() {
  ctl type "$1"
  ctl key return
  sleep 0.8
}
for mode in dark light; do
  data=$guest_root/lanes/$lane/look-$mode
  ctl launch "$app" --data "$data"
  ctl seed quicklinks --data "$data" --count 3
  ctl seed clipboard --data "$data" --count 5
  fresh
  open_root && shot root
  ctl type clip && sleep 0.4 && shot root-query
  ctl key cmd+k && sleep 0.5 && shot cmdk
  fresh
  open_root && run "clipboard history" && shot list-detail
  fresh
  open_root && run "search quicklinks" && shot list
  fresh
  open_root && run "create quicklink" && shot form-focused
  fresh
  open_root && ctl key cmd+, && sleep 1 && shot settings
  fresh
  open_root && run "ai chat" && sleep 0.5 && shot ai-chat
  fresh
  ctl key opt+n --into com.apple.TextEdit && sleep 0.8 && shot notes
  ctl type "Look check" && sleep 0.3 && shot notes-typed
  ctl key cmd+k && sleep 0.6 && shot notes-cmdk
  fresh
  open_root && run "search notes" && shot notes-browse
done
ctl quit --bundle-id "$helm"
