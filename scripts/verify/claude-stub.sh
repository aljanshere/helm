#!/bin/bash
# Stands in for `claude -p --output-format stream-json --verbose --include-partial-messages` in verify runs, so no
# lane spends Claude quota. Point Helm at it with HELM_CLAUDE_BIN. Each call appends its arguments, its working folder,
# and the session it resumed to claude-stub.log in the guest root, one folder above this script's bin. A call without
# --resume starts a new session id. CLAUDE_STUB_EXIT=<n> makes it print an error to stderr and exit n instead.
set -euo pipefail
log=$(cd "$(dirname "$0")/.." && pwd)/claude-stub.log
session=""
previous=""
for arg in "$@"; do
  [ "$previous" = "--resume" ] && session=$arg
  previous=$arg
done
prompt=$(cat)
resumed=${session:-none}
[ -n "$session" ] || session=$(uuidgen | tr '[:upper:]' '[:lower:]')
echo "call args=[$*] cwd=$PWD resumed=$resumed session=$session prompt_chars=${#prompt}" >> "$log"
if [ -n "${CLAUDE_STUB_EXIT:-}" ]; then
  echo "Error: claude stub failed on purpose" >&2
  exit "$CLAUDE_STUB_EXIT"
fi
line() { printf '%s\n' "$1"; sleep 0.05; }
delta() {
  line "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"$1\"}},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
}
line "{\"type\":\"system\",\"subtype\":\"init\",\"cwd\":\"$PWD\",\"session_id\":\"$session\",\"tools\":[\"Bash\"]}"
delta "Looking at the folder. "
line "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"toolu_stub\",\"name\":\"Bash\",\"input\":{\"command\":\"ls\"}}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
line "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"toolu_stub\",\"content\":\"notes.txt\"}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
delta "Claude stub reply."
line "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Claude stub reply.\",\"session_id\":\"$session\"}"
