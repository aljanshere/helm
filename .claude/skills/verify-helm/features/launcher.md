# Launcher panel

The global hotkey shows a floating launcher panel centered on the pointer's screen without taking the frontmost app away. Esc clears the query, then hides the panel. The panel hides when another app activates or the user clicks outside it.

## Sub-features

- `launcher-toggle` shows the panel on the first hotkey press and hides it on the second.
- `launcher-esc` clears a non-empty query on the first Esc and hides the panel on the second.
- `launcher-focus-return` leaves the previous app frontmost, so typing after hide reaches it.
- `launcher-hide-on-activate` hides the panel when another app comes to the front.
- `launcher-click-outside` hides the panel on a click outside it.

## How to get to it (user POV)

- Press ctrl+opt+cmd+f19 (the verify build's hotkey, set by `HELM_LAUNCHER_HOTKEY`).
- Choose Open Helm from the menu bar item (see [settings.md](./settings.md)).

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds, and the panel is hidden.

- **Open.** Press the hotkey. Run `helmctl hotkey`. The JSON shows `"visible":true`, and `snap` shows the panel at layer 8, 750 by 475, with `com.apple.TextEdit` still frontmost.
- **Type.** Run `helmctl type abc`. `helmctl ax panel` shows `abc` as the value of `helm.search`.
- **Proof.** Run `helmctl shot /tmp/helm-verify-evidence/<lane>/launcher-open.png`. The PNG shows the panel with `abc` in the field.
- **Esc ladder.** Run `helmctl key esc`. The field is empty and the panel stays visible. Run `helmctl key esc` again. The JSON shows `"panel_visible":false`.
- **Focus return.** Run `helmctl type x --into com.apple.TextEdit`. TextEdit's text ends with `x` (`helmctl ax app com.apple.TextEdit`).
- **Toggle.** Run `helmctl hotkey` twice. The second JSON shows `"visible":false`.
- **Hide on activate.** Open the panel, then run `helmctl activate com.apple.finder`. The JSON shows `"panel_hidden":true`.

## Gotchas

- Keys typed less than 10 ms after the hotkey reach TextEdit (issue #3). Use a separate `type` call or `hotkey --type <text> --gap-ms 10`.
- `shot` fails with "no on-screen window to capture" once the panel is hidden. Capture before Esc.
- The query survives a hide and reopen until the pop-to-root timeout passes, so a reopened panel can still show old text.
- The VM has one screen. Multi-screen placement is a manual check on Aljan's Mac.
