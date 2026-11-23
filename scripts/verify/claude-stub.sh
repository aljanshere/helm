#!/bin/bash
# Stands in for `claude -p --output-format stream-json --verbose --include-partial-messages` in verify runs, so no
# lane spends Claude quota. Point Helm at it with HELM_CLAUDE_BIN. Each call appends its arguments, its working folder,
# and the session it resumed to claude-stub.log in the guest root, one folder above this script's bin. A call without
# --resume starts a new session id. CLAUDE_STUB_EXIT=<n> makes it print an error to stderr and exit n instead.
# CLAUDE_STUB_DELTAS=<n> sends a long turn instead: n thinking deltas, n text deltas, a tool call, a subagent line,
# then n more text deltas, CLAUDE_STUB_DELAY_MS (default 50) apart. CLAUDE_STUB_TOOLS=<n> makes the short turn call n
# tools in a row (Bash, Read, Grep, ...). CLAUDE_STUB_SYSTEM_EVENT=<name> adds a system line whose "event" is that
# string, which the parser could not read (the ui.render line of a newer CLI).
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
pause=$(printf '0.%03d' "${CLAUDE_STUB_DELAY_MS:-50}")
line() { printf '%s\n' "$1"; sleep "$pause"; }
event() {
  line "{\"type\":\"stream_event\",\"event\":$1,\"session_id\":\"$session\",\"parent_tool_use_id\":${2:-null}}"
}
delta() { event "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"$1\"}}"; }
line "{\"type\":\"system\",\"subtype\":\"init\",\"cwd\":\"$PWD\",\"session_id\":\"$session\",\"tools\":[\"Bash\"]}"
if [ -n "${CLAUDE_STUB_SYSTEM_EVENT:-}" ]; then
  line "{\"type\":\"system\",\"subtype\":\"status\",\"event\":\"$CLAUDE_STUB_SYSTEM_EVENT\",\"session_id\":\"$session\"}"
fi
if [ -n "${CLAUDE_STUB_DELTAS:-}" ]; then
  n=$CLAUDE_STUB_DELTAS
  event '{"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","content":[]}}'
  event '{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}'
  for i in $(seq "$n"); do
    event "{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"thought $i \"}}"
  done
  event '{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"c2ln"}}'
  event '{"type":"content_block_stop","index":0}'
  event '{"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}'
  for i in $(seq "$n"); do delta "word$i "; done
  event '{"type":"content_block_stop","index":1}'
  line "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"toolu_live\",\"name\":\"Bash\",\"input\":{\"command\":\"ls\"}}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
  event '{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"SUBAGENT "}}' '"toolu_live"'
  line "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"toolu_live\",\"content\":\"notes.txt\"}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
  for i in $(seq "$n"); do delta "after$i "; done
  line "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"done\",\"session_id\":\"$session\"}"
  exit 0
fi
delta "Looking at the folder. "
tools=(Bash Read Grep)
for i in $(seq "${CLAUDE_STUB_TOOLS:-1}"); do
  name=${tools[$(( (i - 1) % 3 ))]}
  line "{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"toolu_stub$i\",\"name\":\"$name\",\"input\":{\"command\":\"ls\"}}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
  line "{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"toolu_stub$i\",\"content\":\"notes.txt\"}]},\"session_id\":\"$session\",\"parent_tool_use_id\":null}"
done
delta "Claude stub reply."
line "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Claude stub reply.\",\"session_id\":\"$session\"}"
