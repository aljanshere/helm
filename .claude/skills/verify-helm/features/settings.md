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
- **Proof.** `helmctl shot` captures only the panel and HUD layers, not the Settings window. Run `helmctl shot /tmp/helm-verify-evidence/<lane>/settings.png --into com.aljan.helm.verify`, which captures the app's front window at layer 0, and if that fails, run `scripts/verify/vm shot /tmp/helm-verify-evidence/<lane>/settings.png` for the whole VM screen.
- **Status menu.** Run `helmctl press helm.statusItem`. `helmctl ax panel` lists Open Helm, Settings…, and Quit Helm. Close it with `helmctl key esc`.
- **General switch.** Run `helmctl press helm.settings.showMenuBarIcon`. Helm's log shows the change: `scripts/verify/vm sh "log show --last 1m --predicate 'subsystem == \"com.aljan.helm\"'"`. Press it again to restore.

## Gotchas

- Settings switches Helm's activation policy to `regular` while it shows and back to `accessory` after it closes.
- Recording a new launcher hotkey in `helm.settings.hotkey` replaces ctrl+opt+cmd+f19, so `helmctl hotkey` stops working for that data folder. Use a fresh `--data` folder after such a recipe.
- Setting changes persist in the data folder, not in the app bundle.
