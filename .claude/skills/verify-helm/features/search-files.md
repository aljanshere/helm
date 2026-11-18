# Search Files

Search Files is its own command over Spotlight, never part of root search. With an empty field it lists up to 50 files used in the last 7 days under **Recent Files**. Each keystroke stops the running `MDQuery` and starts a new one on `kMDItemFSName`, scoped to the home folder and `/Applications`, and the rows rerank by FuzzyMatch on the name, then by last-used date. A row shows the file icon, the name, and the parent folder with `~` for home.

## Sub-features

- `files-recent` lists recent files for an empty field.
- `files-search` lists name matches under **Files**, best name match first.
- `files-cancel` stops each superseded query (`mdquery.stop` in the log), and only the newest query's rows show.
- `files-escape` escapes `\`, `"`, `*`, and `?` before the text enters the predicate (`mdquery.start predicate=...`).
- `files-actions` are ↵ Open, ⌘↵ Show in Finder, Open With… (submenu of apps), ⇧⌘C Copy Path, ⌘Y Quick Look, and ⌃X Move to Trash with a confirm alert.
- `files-quicklook` opens the Quick Look panel above the launcher. The launcher stays key; Esc, ⌘Y, another row, a pop, or hiding the panel closes the preview.
- `files-fallback` makes Search Files a fallback. ↵ on it in `Use "<term>" with…` opens Search Files with the term in its field.

## How to get to it (user POV)

- Type "search files" in root search and press Return.
- Turn on its Fallback switch in Settings, Commands, then type a query with no match at root.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- Spotlight does not index `/tmp`, so seed files under the VM user's home, in a lane folder, and wait until Spotlight returns them:

  ```bash
  scripts/verify/vmssh -- "mkdir -p ~/h16-lane/docs ~/h16-lane/app && echo s > ~/h16-lane/docs/spec.md && echo p > ~/h16-lane/docs/plan.md && echo '{}' > ~/h16-lane/app/package.json && mdimport ~/h16-lane"
  scripts/verify/vmssh -- "mdfind -onlyin ~/h16-lane -name spec.md"   # repeat until it prints the path
  ```

- Open the screen: `helmctl hotkey`, `helmctl type "search files"`, `helmctl key return`. `ax panel` shows `helm.back` and `helm.footer.screen` reads `Search Files`.
- **Search.** `helmctl type spec.md`, wait about a second, then `ax panel`. A row reads `spec.md` with subtitle `~/h16-lane/docs`.
- **Cancel.** `helmctl type pac --gap-ms 10`, then `helmctl type kage.json --gap-ms 10`. Read the `files` category of Helm's log: each `mdquery.start` before the last one is followed by an `mdquery.stop` with the same predicate.
- **Escaping.** Type `a"b` with `helmctl pb set 'a"b'` and `helmctl key cmd+v`, because `"` needs shift. The log shows `predicate=kMDItemFSName == "*a\"b*"cd`, and `snap` still lists Helm.
- **Reveal and copy.** Select the row, then `helmctl key cmd+return` (Finder becomes frontmost, `helmctl ax app com.apple.finder` shows the folder) or `helmctl key shift+cmd+c` (`helmctl pb get` reads the full path).
- **Quick Look.** `helmctl key cmd+y`, then `scripts/verify/vm shot <path.png>`, because `helmctl shot` captures only Helm's windows. `helmctl key esc` closes it; the panel stays.
- **Fallback.** Quit Helm, set the fallback in the data folder, relaunch: `echo "INSERT INTO item_preferences (item_id, is_enabled, fallback_order) VALUES ('cmd:helm.search-files', 1, 0) ON CONFLICT(item_id) DO UPDATE SET fallback_order = 0;" | scripts/verify/vmssh -- "sqlite3 <data dir>/helm.sqlite"`. Type `spec.md` at root, select the Search Files row in `Use "spec.md" with…`, press Return. `helm.search` reads `spec.md` on the Search Files screen.
- **Perf.** Open Search Files first, then `helmctl perf keystroke --script <abs path of scripts/verify/file-queries.txt> --gap-ms 400`. Its JSON gives the field echo (`keystroke_render_ms`). Read `file_results_ms` for the same window from the `perf` log category, because `perf keystroke` reports only `keystroke_render_ms`.

## Gotchas

- `file_results_ms` is logged only for a query whose rows were drawn. At a 10 to 50 ms gap most keystrokes are superseded, so use a 400 ms gap for the results metric.
- A fresh VM may still be indexing. `mdfind` returning the seeded path is the only safe signal.
- Esc with text clears the field and lists recent files again; Esc on an empty field pops the screen.
