# Search Menu Items

Search Menu Items lists every enabled leaf item of the menu bar of the app the launcher opened over, as rows such as "Format › Font › Bold" with the item's shortcut in keycaps. The Apple menu, separators, and disabled items are left out. The walk runs off the main thread with a loading bar under the header, and rows arrive one top-level menu at a time. ↵ hides the panel, activates that app, and presses the item. Without Accessibility, the command pushes the permission screen.

## Sub-features

- `menu-list` lists the target app's items in menu order, with keycaps on every row that has a shortcut.
- `menu-run` presses the selected item in the target app.
- `menu-target` walks the app that was frontmost when the launcher showed, never Helm.
- `menu-hung` keeps the launcher responsive when the target app is stopped, and ends the walk after one Accessibility timeout.
- `menu-permission` shows the permission screen on the ungranted build.

## How to get to it (user POV)

- Type "search menu items" in root search and press Return, then type to filter and press Return on an item.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.

- **List.** `helmctl hotkey --type "search menu items" --gap-ms 20`, then `helmctl key return`. `ax panel` lists rows whose titles are the paths; a row's shortcut is the `helm.rowMenuShortcut` group, whose value reads like `⌘B`. The `menus` log category shows `menu.walk start target=<bundle id>`, `menu.walk done pid=<pid> items=<n>`, and `menu.walk shown rows=<n>`. The `perf` category shows `menu_first_rows_ms=<ms> target=<bundle id>`.
- **Run.** Type a filter such as `select all` and `helmctl key return`. The log shows `menu.press path=Edit › Select All`, and `snap` shows TextEdit frontmost with the panel hidden. `helmctl ax app` does not read TextEdit's selection, so open the list again and check that "Edit › Copy", which TextEdit enables only with a selection, is listed.
- **Other app.** Make Finder frontmost with `helmctl activate com.apple.finder` before the hotkey.
- **Hung app.** Stop TextEdit with `scripts/verify/vmssh -- "pkill -STOP -x TextEdit"` before opening the list, and `pkill -CONT -x TextEdit` afterwards. The log shows `menu.walk hung`, and typing into the panel still updates `helm.search` at once.
- **Permission screen.** Use the `com.aljan.helm.verify-noperm` build, as in [window-management.md](./window-management.md).

## Gotchas

- The list is walked again each time the launcher shows over it, because enabled items follow the app's state, such as Copy after a selection.
- Run an item at least 15 s after the last one, or open the command again: the launcher pops to root that long after a run, so a later `hotkey` shows root search, not the list.
- `ax panel` lists only the rows the table has drawn, about 80, so filter before you look for a row.
- A held ↵ is safe to test with `helmctl tap listen --key 'return:down return:repeat return:up'`. The repeats log `action.run` but press nothing.
- Prove a stopped app costs one timeout with the `menu.walk start` and `menu.walk hung` lines, 1 s apart.
