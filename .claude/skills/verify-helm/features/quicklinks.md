# Quicklinks and pushed screens

Create Quicklink and Search Quicklinks push a screen over root search. The header shows a back button, and the footer's left pill shows the screen's icon and title. A quicklink opens its link or file path with ↵ from root search or from Search Quicklinks. Edit, duplicate, and delete live on the Search Quicklinks rows. Esc and Backspace in an empty field pop one screen, and ⌘Esc pops to root.

## Sub-features

- `quicklink-create` saves the Create Quicklink form with ⌘↵, pops to root, and shows "Created Quicklink".
- `quicklink-required` shows "Name is required" and "Link is required" under empty fields.
- `quicklink-open` opens the quicklink from root search, with its Open With app.
- `quicklink-edit` (⌘E), `quicklink-duplicate` (⌘D), and `quicklink-delete` (⌃X, then a confirm alert) act on a Search Quicklinks row.
- `screen-pop` pops one screen with Esc, Backspace in an empty field, or the back button. `screen-root` pops to root with ⌘Esc.
- `screen-hotkey` opens Search Quicklinks from its own hotkey. Esc then hides the panel and pops to root.

## How to get to it (user POV)

- Type "create quicklink" or "search quicklinks" in root search and press Return.
- On a Search Quicklinks row, press ⌘K to see the quicklink actions.
- Set a hotkey on Search Quicklinks with ⌘K, Configure Command, Set Hotkey.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- The file link target exists in the guest: `scripts/verify/vmssh -- "mkdir -p /Users/admin/helm-verify/lanes/<lane> && echo target > /Users/admin/helm-verify/lanes/<lane>/target.txt"`.

- **Create.** Run `helmctl hotkey`, `helmctl type "create quicklink"`, and `helmctl key return`. Type the name, `helmctl key tab`, type the link, `helmctl key tab`, `helmctl key space`, type `TextEdit`, and `helmctl key return`. `ax panel` shows `helm.form.name`, `helm.form.link`, and `helm.form.openWith` with those values. Run `helmctl key cmd+return` to save.
- **Required errors.** Run `helmctl key cmd+return` on the empty form. `ax panel` shows `helm.form.name.error` and `helm.form.link.error`.
- **Open.** At root, type the quicklink's name and press Return. `helmctl ax app com.apple.TextEdit` lists a `target.txt` window.
- **Row actions.** Open Search Quicklinks, then run `helmctl key cmd+e`, `cmd+d`, or `ctrl+x`. The delete alert has `helm.alert`, `helm.alert.cancel`, and `helm.alert.confirm`. Esc cancels, and Return deletes.
- **Pop.** `ax panel` shows `helm.back` only on a pushed screen. `helm.footer.screen` holds the screen title.
- **Perf.** `helmctl seed quicklinks --data <dir> --count 200` with Helm quit, then `helmctl perf push --n 20` with "search quicklinks" typed at root.

## Gotchas

- Create leaves the panel visible at root. A `helmctl hotkey` right after it hides the panel, so press Esc first, or type straight into the field.
- `snap` lists the confirm alert as a second Helm window titled `Confirm`. helmctl skips it when it finds the panel.
- macOS 27 binds ⌘Esc to the Games overlay. Helm holds ⌘Esc only while the panel shows, so ⌘Esc with the panel hidden opens Games.
- A click needs a click state, or text fields and popups ignore it. `helmctl click` sets it.
