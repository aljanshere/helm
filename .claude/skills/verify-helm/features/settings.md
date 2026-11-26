# Settings and menu bar

Helm's Settings window holds the General page (launcher hotkey, Launch at Login, Show Menu Bar Icon, Pop to Root Search) and the Commands page (aliases, item hotkeys, enable switches). The menu bar item opens Helm, Settings, or quits.

## Sub-features

- `settings-open` opens Settings with ⌘, from the launcher.
- `settings-status-menu` lists Open Helm, Settings…, and Quit Helm from the menu bar item.
- `settings-general` changes a General switch or picker.
- `settings-commands` searches and edits rows on the Commands page (`helm.commands.search`, `helm.commands.alias.<id>`). No recipe yet.

## How to get to it (user POV)

- Press ⌘, in the launcher.
- Click the menu bar item, then Settings….
- Press ⇧⌘K at root, then Settings….

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.

- **Open.** Run `helmctl hotkey`, then `helmctl key cmd+,`. `snap` lists a Settings window, and `helmctl ax panel` shows `helm.settings.hotkey`.
- **Proof.** Run `helmctl shot /tmp/helm-verify-evidence/<lane>/settings.png`. It captures the Settings window.
- **Status menu.** Run `helmctl press helm.statusItem`. `helmctl ax panel` lists Open Helm, Settings…, and Quit Helm. Close it with `helmctl key esc`.
- **General switch.** Run `helmctl press helm.settings.showMenuBarIcon`. Helm's log shows the change: `scripts/verify/vm sh "/usr/bin/log show --last 1m --predicate 'subsystem == \"com.aljan.helm\"'"`. Press it again to restore.

## Gotchas

- Helm stays `accessory` while Settings shows: `helmctl snap` reports `"activation_policy":"accessory"`.
- Recording a new launcher hotkey in `helm.settings.hotkey` replaces ctrl+opt+cmd+f19, so `helmctl hotkey` stops working for that data folder. Use a fresh `--data` folder after such a recipe.
- Setting changes persist in the data folder, not in the app bundle.
