#!/bin/bash
# Usage: ai-stub.sh start [ai-stub flags] | stop | log
# Builds scripts/verify/ai-stub.swift on the host, copies it into the test VM ($HELM_VM, else helm-vm), and runs it
# there on 127.0.0.1 in the background, logging to ai-stub.log in the guest root (guest-root.sh).
# `start` replaces a running stub. It also copies claude-stub.sh to the guest root's bin. Launch Helm with
# `--env HELM_AI_BASE_URL=http://127.0.0.1:8765 --env HELM_CLAUDE_BIN=<guest root>/bin/claude-stub.sh`.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
source "$dir/guest-root.sh"
[ -z "$desktop" ] || { echo "ai-stub: $vm is a real Mac's desktop; a stub server must not outlive the lane there" >&2; exit 1; }
bin=/tmp/helm-verify/bin
guest_bin=$guest_root/bin
log=$guest_root/ai-stub.log
guest() { "$dir/vmssh" -- "$@"; }
case "${1:-}" in
  start)
    shift
    hash=$(shasum -a 256 "$dir/ai-stub.swift" | cut -d ' ' -f 1)
    if [ "$(cat "$bin/ai-stub.hash" 2> /dev/null)" != "$hash" ]; then
      mkdir -p "$bin"
      swiftc -O -o "$bin/ai-stub" "$dir/ai-stub.swift"
      echo "$hash" > "$bin/ai-stub.hash"
    fi
    cp "$dir/claude-stub.sh" "$bin/claude-stub.sh"
    tar -C "$bin" -cf - ai-stub claude-stub.sh | guest "mkdir -p $guest_bin && tar -C $guest_bin -xf -"
    quoted=""
    for arg in "$@"; do quoted+=" $(printf '%q' "$arg")"; done
    guest "pkill -x ai-stub || true; nohup $guest_bin/ai-stub$quoted > $log 2>&1 < /dev/null & sleep 1; cat $log"
    ;;
  stop) guest "pkill -x ai-stub || true" ;;
  log) guest "cat $log" ;;
  *) echo "usage: ai-stub.sh start [flags] | stop | log" >&2; exit 2 ;;
esac
