# Action panel

⌘K on a result opens a 350-point action panel anchored to the launcher's bottom-right corner. It lists the item's actions, filters them as the user types, and runs one with Return or its shortcut. Some actions confirm with a HUD or a toast.

## Sub-features

- `cmdk-open` opens the action panel for the selected row.
- `cmdk-filter` filters actions by typed text.
- `cmdk-esc` clears the filter, then closes the panel with the launcher still visible.
- `cmdk-copy-path` copies the app's path and shows a "Copied Path" HUD.

## How to get to it (user POV)

- Select a result and press ⌘K.
- Click the Actions pill in the launcher footer (`helm.footer.actions`).
- Press ⇧⌘C on an app row to copy its path without opening the panel.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.

- **Open.** Run `helmctl hotkey`, `helmctl type calc`, then `helmctl key cmd+k`. `ax panel` shows `helm.actionPanel`, and `snap` lists a second Helm window titled `Actions`.
- **Proof.** Run `helmctl shot /tmp/helm-verify-evidence/<lane>/cmdk.png`. The PNG covers both windows.
- **Filter.** Run `helmctl type copy`. `ax panel` shows one `helm.actionPanel.row`, "Copy Path".
- **Esc ladder.** Run `helmctl key esc` twice. The filter empties, then the action panel closes and the launcher stays visible.
- **Copy Path.** On the Calculator row, run `helmctl key cmd+shift+c`. `helmctl pb get` reads `/System/Applications/Calculator.app`, and `snap` shows a Helm window at layer 101 (`helm.hud`).

## Gotchas

- `shot` captures the area both windows cover when ⌘K is open, not one window.
- The HUD leaves after a short time. Take `snap` and `shot` right after the key.
- `teardown` restores the pasteboard, so read `pb get` before it.
