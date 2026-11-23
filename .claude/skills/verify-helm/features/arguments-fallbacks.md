# Quicklink arguments and fallbacks

A quicklink link can hold `{argument}` fields and dynamic placeholders. When the selected row has arguments, the search header shows up to 3 argument fields after the search text. Typing the quicklink's alias and a space moves the caret into the first field, and ↵ fills the link and opens it. A typed query also lists the enabled fallbacks under `Use “<term>” with…`, and ↵ on one runs it with the query as its argument.

## Sub-features

- `args-alias-space` focuses the first argument field after alias plus space. The space does not stay in the search text.
- `args-tab` moves between the search field and the argument fields with Tab and ⇧Tab.
- `args-open` fills the link and opens it. A URL link percent-encodes the values; a path link does not.
- `args-shake` shakes the panel on ↵ while a required argument is empty, and opens nothing.
- `placeholder-clipboard` fills `{clipboard}` from the pasteboard.
- `fallback-section` lists enabled fallbacks by fallback order, without rows already in Results. A fresh data folder has Search Google as the only fallback.
- `fallback-run` opens a fallback row with the query as its argument.
- `fallback-settings` is the Fallback switch and the drag-to-order list on the Commands page in Settings.

## How to get to it (user POV)

- Create a quicklink whose link has `{argument name="name"}`, give it an alias with ⌘K, Configure Command, Set Alias, then type the alias and a space at root.
- Type any query with no match to see the fallback section.
- Open Settings with ⌘,, then the Commands tab. Each one-argument quicklink has a Fallback switch, and **Fallback Commands** below the table lists the order.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- The target files exist in the guest: `scripts/verify/vmssh -- "mkdir -p /Users/admin/helm-verify/lanes/<lane> && cd /Users/admin/helm-verify/lanes/<lane> && echo a > alpha.txt && echo b > 'a b.txt' && echo c > beta.txt && echo g > gamma.txt"`.
- A link has `{`, `"`, and `=`, which `helmctl type` cannot send. Paste it with `helmctl pb set '<link>'` and `helmctl key cmd+v` in the Link field, or seed it: quit Helm, then pipe SQL into `scripts/verify/vmssh -- "sqlite3 /Users/admin/helm-verify/lanes/<lane>/data/helm.sqlite"` that inserts into `quicklinks` (id, name, link, open_with, created_at, updated_at) and `item_preferences` (item_id `quicklink:<id>`, alias, fallback_order), and relaunch.

- **Alias plus space.** `helmctl hotkey --type on --gap-ms 20`, then `helmctl key space`, then `helmctl type alpha`. `ax panel` shows `helm.search` as `on` and `helm.argument.0` as `alpha`. `helmctl key return` opens the link; `helmctl ax app com.apple.TextEdit` lists `alpha.txt`.
- **Tab.** With the fields showing, `helmctl key tab` and `helmctl key shift+tab`, then type a letter; `ax panel` shows which `helm.argument.<n>` got it. Focus puts the caret at the end of the field, so the letter adds to what was there.
- **Shake.** Select the quicklink with its field empty, then `helmctl watch panel --key return --seconds 0.6`. Pass when `min_x` and `max_x` differ from `start_x`, `end_x` equals `start_x`, `last_moved_ms` is under 400, and `panel_visible` stays true. A second ↵ during the shake is ignored, so the panel still rests at `start_x`.
- **Fallbacks.** Type `zzqxj`; `ax panel` `sections` reads `Use “zzqxj” with…` and `rows` lists the fallbacks. Fallback rows show no `helm.argument.*` fields.
- **Settings.** `helmctl key cmd+,`, click the Commands tab (`ax panel` lists it as the `command` radio button), and type a filter with `helmctl type <text> --into com.aljan.helm.verify`, because `ax panel` stops at 500 elements and the full table hides the list. Turn a switch on with `helmctl press helm.commands.fallback.quicklink:<id>`. Reorder with `helmctl drag <x> <y of the lower row> <x> <y of the upper row>`; the rows are `helm.commands.fallbackOrder.quicklink:<id>` in order. Close Settings with `helmctl key cmd+w --into com.aljan.helm.verify`, then `helmctl activate com.apple.TextEdit` before the next hotkey.
- **Perf.** Launch once, quit, `helmctl seed quicklinks --data <dir> --count 10 --fallback` (aliases `fb0` to `fb9`), relaunch, then `helmctl perf keystroke --script <abs path>` and `helmctl perf argfocus --n 20`.

## Gotchas

- The fields keep their values while the same item stays selected, and clear after a run. Root search with an empty query can select a visited argument quicklink in Suggestions, so the fields can show at root too.
- Esc in an argument field acts like Esc in the search field: it clears the search text and puts the caret back in the search field.
- Trunk builds before H07 have no fallbacks and show "No Results" for `zzqxj`.
