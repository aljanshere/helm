# Helm verification map

This folder is the maintained source for verifying Helm's user-facing behavior on the M1 test machines in `scripts/verify/pool` (`m1-vm1`, `m1-vm2`, `m1-desk`). Read this index, then use the matching feature file as the recipe. Commands are written as `helmctl <args>`. Run them as `scripts/verify/helmctl <args>` from the repo root on the host.

The recipes come from the merged H01 to H05 live lanes in `docs/plan.md`. Only the launcher open and screenshot path has been run end to end from this skill. When a step behaves differently, fix the feature file in the same PR as your change.

## Baseline preconditions

- You hold a VM's lock (`scripts/verify/lock.sh acquire-any <lane>` printed its name), every call runs with `HELM_VM=<name>`, and the VM is up (`scripts/verify/vm up`).
- Helm Verify was launched by this run with `helmctl launch /tmp/helm-verify/<sha>/Helm.app --data /Users/admin/helm-verify/lanes/<lane>/data`, a fresh data folder.
- TextEdit is frontmost with the scratch document, and the launcher panel is hidden.
- `helmctl snap` lists one Helm process.
- Never drive a Helm that another lane started.

## Driving conventions

- Open the launcher with `helmctl hotkey`. Type at least 10 ms after it.
- Read state with `helmctl ax panel` and `helmctl snap`, not from pixels.
- Prefer AX identifiers (`helm.search`, `helm.results`, `helm.actionPanel`) over coordinates.
- Type lowercase ASCII only. See the quirks in `../SKILL.md`.
- Quit any app a recipe opened (Calculator, Chess) before the next recipe.

## Proof and skip reporting

- A UI proof is a `helmctl shot` PNG plus the `ax panel` or `snap` JSON taken at the same state.
- A side effect (frontmost app, pasteboard, log line) is proven by the read-only command that shows it.
- Name the feature file and the entry point you used next to every artifact.
- Report an entry point you could not reach with the command you ran and the unmet precondition. Do not report it as verified through another path.

## Feature entry contract

Each feature file starts with an H1 and one paragraph on the user-visible behavior, then four H2 sections in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with helmctl` (starting with `Preconditions:`), and `Gotchas`.

## Features

- [Launcher panel](./launcher.md) covers the hotkey toggle, Esc, typing, and hide on focus loss.
- [Root search](./root-search.md) covers app results, opening an app, and the empty state.
- [Action panel](./action-panel.md) covers ⌘K, its filter, and Copy Path.
- [Settings and menu bar](./settings.md) covers ⌘, the status item menu, and the General page.
- [Quicklinks and pushed screens](./quicklinks.md) covers creating, opening, editing, and deleting quicklinks, and popping screens.
- [Calculator](./calculator.md) covers the inline Calculator row, Copy Answer, Copy Expression, and when the row hides.
- [Translate](./translate.md) covers the inline Translate card, Apple Translation and the Translate model, Copy Translation, and when the card hides.
- [Floating notes](./notes.md) covers ⌥N, Helm Notes, Create Note, Search Notes, the notes ⌘K panel, and the status item's Toggle Notes.
- [Quicklink arguments and fallbacks](./arguments-fallbacks.md) covers inline argument fields, alias plus space, the shake, placeholders, and the fallback section and its Settings.
- [Window management](./window-management.md) covers the move and resize commands, their hotkeys, Restore, the Accessibility permission screen, and the Settings Permissions tab.
- [Color picker and typed colors](./color.md) covers the inline Color row, copying its hex, Pick Color with the loupe, and `helmctl swatch`.
- [System commands](./system-commands.md) covers the ten system commands, their confirm alerts, appearance, mute, and hotkeys.
- [Search Files](./search-files.md) covers Spotlight file search, its actions, Quick Look, the fallback, and its perf probe.
- [Search Menu Items](./menu-search.md) covers the menu bar walk, keycaps, running an item, the target app, a hung app, and the permission screen.
- [AI Chat](./ai-chat.md) covers Quick AI, Ask AI, streaming, chats across a relaunch, retry toasts, the Keychain key, Claude Code sessions, and the stubs.
