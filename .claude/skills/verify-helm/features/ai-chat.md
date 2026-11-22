# AI Chat, Quick AI, and Ask AI

AI Chat is one window, and every picker and list opens inside it: a sidebar (Search chats, Recent, Archive), the chat with an "Ask anything…" input bar and + at its left, a Chat Settings inspector (model, Claude Code working folder, Additional Instructions), the model picker's two cards, and the ⌘K action list. ↵ sends, ⇧↵ adds a line, and ⌘N starts a chat. In root search, Tab shows the chat inside the launcher as Quick AI and sends the query, and the header shows "Quick AI ⇥" while Tab would do that. Ask AI is a fallback row that does the same. Replies stream in. Claude Code chats resume their CLI session and show tool calls as collapsed rows. Lanes never reach a paid provider: they use `scripts/verify/ai-stub.swift` and `scripts/verify/claude-stub.sh`.

## Sub-features

- `quick-ai` shows the chat inside the launcher from root search with Tab and sends the query; ⌘O moves it to the window.
- `ask-ai` sends the query from the Ask AI row of the `Use "<query>" with…` section.
- `streaming` draws the reply as chunks arrive. `multiline` sends one message with two lines after ⇧↵.
- `new-chat` (⌘N) adds a chat to the list. `persist` keeps chats and messages across a relaunch.
- `retry` shows a yellow "<provider> Error 500, Retrying" toast, then a red "<provider> Error 500" toast.
- `keychain` keeps API keys only in the Keychain item with service `com.aljan.helm.verify` and account `ai`.
- `claude-code` resumes the CLI session on the second message and shows `▸ Bash` collapsed.
- `policy` makes Helm `regular` while AI Chat is open and `accessory` after it closes.
- `model-picker` (⇧⌘M) filters models as you type and picks one with ↵, saved as `ai_default_model`.
- `instructions` saves Additional Instructions per chat and sends them as the system prompt.
- `folder` refuses a path that is no folder with "No Such Folder" and saves a real one.
- `actions` (⌘K) lists Change Model…, Chat Settings…, Open AI Settings, Archive Chat, Delete Chat.
- `archive` moves a chat under Archive; `search` filters the sidebar by title.

## How to get to it (user POV)

- Type a query in root search and press Tab, or pick Ask AI under `Use "<query>" with…`.
- Type "ai chat" and press Return to open the window with no message.
- Settings, AI tab: Add Provider adds Anthropic or an OpenAI-compatible provider. Save Key stores its key.
- The sliders button at the top right opens Chat Settings. Its Model button opens the model picker; Working Folder shows for Claude Code.
- The ⌘ button at the top right, the + in the input bar, and ⌘K open the action list.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds, except for the launch line below.
- Start the stubs with `scripts/verify/ai-stub.sh start --key sk-stub-h20` (add `--chunks 10 --delay-ms 100` or `--fail 2` for those lanes; `start` replaces a running stub). It also copies `claude-stub.sh` into the VM.
- Launch with `helmctl launch <app> --data <dir> --env HELM_AI_BASE_URL=http://127.0.0.1:8765 --env HELM_CLAUDE_BIN=/Users/admin/helm-verify/bin/claude-stub.sh`.
- A fresh data folder has only the Claude Code provider, so replies come from `claude-stub.sh`. To use the HTTP stub, add a provider in Settings, or write it before the launch with `scripts/verify/vmssh -- "sqlite3 <dir>/helm.sqlite \"INSERT OR REPLACE INTO settings VALUES ('ai_providers','[{\\\"id\\\":\\\"stub\\\",\\\"kind\\\":\\\"openAICompatible\\\",\\\"name\\\":\\\"Stub\\\",\\\"baseURL\\\":\\\"http://127.0.0.1:8765\\\",\\\"models\\\":[\\\"stub\\\"]}]'), ('ai_default_model','stub/stub')\""` after one launch created the database.

- **Quick AI.** Run `helmctl hotkey`, `helmctl type hello`, and `helmctl key tab`. The chat shows inside the launcher panel, so drive it with plain `key`, `type`, `ax panel`, and `shot`: `ax panel` shows `helm.back`, `helm.ai.title`, `helm.ai.model`, `helm.ai.openInWindow`, `helm.ai.transcript`, `helm.ai.plus`, `helm.ai.input`, and `helm.ai.actions`. Esc goes back to root search; Tab again shows the same chat. ⌘K lists the Quick AI actions; ⇧⌘C copies the last reply (`pb get`). ⌘O moves the chat to the AI Chat window, mid-reply too: the log shows `ai.action id=openInWindow`, `ai_chat.shown`, then one `ai.reply.finished` and no `ai.reply.stopped`.
- **AI Chat window.** Type "ai chat" and Return. The window is a layer 0 Helm window, so drive it with `--into com.aljan.helm.verify`: `helmctl ax app com.aljan.helm.verify` shows `helm.ai.transcript`, `helm.ai.input`, `helm.ai.chats`, and `helm.ai.model`. `helmctl shot <png> --into com.aljan.helm.verify` captures it.
- **Tool runs.** Launch with `--env CLAUDE_STUB_TOOLS=3`: the short stub turn calls Bash, Read, and Grep. Quick AI and the AI Chat window show them as one row, "Bash, Read, Grep" with a 3 badge, which a click opens.
- **Streaming.** The log has one `ai.text_drawn length=<n>` line per drawn chunk, then `ai.reply.finished`. Read it with `echo "log show --last 2m --predicate 'subsystem == \"com.aljan.helm\" AND category == \"ai\"'" | scripts/verify/vmssh -- bash -s`.
- **Thinking.** Add `--env CLAUDE_STUB_DELTAS=40 --env CLAUDE_STUB_DELAY_MS=100` to the launch: the stub then streams 40 thinking deltas, 40 text deltas, a Bash call, a subagent line, and 40 more text deltas. Sample `helm.ai.transcript` with `ax app` while it streams: "Thinking…" grows, then turns into "▸ Thought for Ns" when the text starts, and "SUBAGENT" never shows.
- **Multiline.** `helmctl type "line one" --into com.aljan.helm.verify`, `helmctl key shift+return --into com.aljan.helm.verify`, `helmctl type "line two" --into ...`, `helmctl key return --into ...`. The log line `ai.sent ... lines=2` proves one message with two lines.
- **New chat.** `helmctl key cmd+n --into com.aljan.helm.verify`, type, and Return. `ax app` shows two rows under `helm.ai.chats`.
- **Persist.** `helmctl quit`, then launch again with the same `--data` and the same `--env` pair, and open "ai chat".
- **Retry.** `ai-stub.sh start --fail 2` and an HTTP provider. The log shows `ai.toast style=warning` and then `ai.toast style=failure text=<provider> Error 500`. `ai-stub.sh log` shows two `status=500` requests.
- **Key.** In Settings, AI tab, Add Provider, Anthropic, type the key into `helm.ai.provider.key.<id>`, and press Save Key. `scripts/verify/vmssh -- "security find-generic-password -s com.aljan.helm.verify -a ai"` finds the item. The stub logs `key_ok=true`. Search Helm's log for the key afterwards: it must not match.
- **Claude Code.** Send two messages in one chat. `scripts/verify/vmssh -- "cat /Users/admin/helm-verify/claude-stub.log"` shows `resumed=none` for the first call and the first call's session id for the second.
- **Policy.** `helmctl snap` reports the activation policy, and the log has `activation_policy=regular` on open and `accessory` after `helmctl key cmd+w --into com.aljan.helm.verify`.
- **Model picker.** `helmctl key shift+cmd+m --into ...`, `helmctl type large --into ...`, `helmctl key return --into ...`. `helmctl shot --into` captures only the window, so capture the picker's cards with `scripts/verify/vm shot <png>`. Read the pick with `sqlite3 <dir>/helm.sqlite "SELECT value FROM settings WHERE key='ai_default_model'"`.
- **Instructions and folder.** Find `helm.ai.instructions` and `helm.ai.folder` frames in `ax app`, `helmctl click` into them, and type. A Claude Code call then logs `--append-system-prompt <text>` and `cwd=<folder>` in `claude-stub.log`; `ai_chats` holds `instructions` and `folder`. `helm.ai.folder.error` reads "No Such Folder" for a bad path.
- **Actions.** `helmctl key cmd+k --into ...` shows `helm.actionPanel.row` rows in `ax app` (their `description` is the title). Type to filter and Return to run.
- **Perf.** `helmctl perf ai --n 20` types `hello` and presses Tab each time. A build that opens the window is timed to the window on screen and closed with ⌘W; a build with Quick AI in the launcher goes back and hides with Esc twice. It prints Tab to window on screen, `ai_window_ms`, `quick_ai_render_ms` (Helm's `push_render_ms` for `helm.quick-ai`), and `ai_first_token_ms`.

## Gotchas

- The window title is the chat's title ("New Chat" for an empty one). `helmctl key` and `type` refuse to post into it without `--into com.aljan.helm.verify`, because the launcher panel is hidden then.
- The Keychain item trusts the app at the path that wrote it. A build at another `/tmp/helm-verify/<sha>` path that reads it raises a SecurityAgent password prompt that helmctl cannot click. Before a new build reads the key, run `scripts/verify/vmssh -- "security delete-generic-password -s com.aljan.helm.verify -a ai"` and save the key again from Settings. If the prompt is already up, quit Helm and run `scripts/verify/vmssh -- "sudo -n pkill -9 -x SecurityAgent"`.
- Use `helmctl press <ax id or title>` for the Settings AI page and the model picker menu items. A `click` can land on a system alert window and be refused.
- `screencapture -v` over SSH waits on a system alert that asks to let `sshd-session` record the screen, so it records nothing.
- The retry waits one second, and `helmctl shot` takes longer than that, so read the warning toast from the log, not from a screenshot.
- Quick AI with a query starts a new chat unless the shown chat is still empty; with no query it shows the chat it showed last.
- The stub listens on 127.0.0.1:8765 inside the VM, not on the host. Stop it with `ai-stub.sh stop` at the end.
- `claude-stub.sh` sleeps 50 ms per line, so a Claude Code reply takes about 300 ms.
