# Search Files

Search Files is its own command over Spotlight; root search shows the same rows, at most 8, in its own **Files** section (see [root-search.md](./root-search.md)). With an empty field it lists up to 50 files used in the last 7 days under **Recent Files**. Each keystroke stops the running search and starts one `MDQuery` query for names that hold the text, scoped to the home folder and `/Applications`; only when it reaches 200 names do three narrower `kMDItemFSName` queries start (`mdquery.start` logs all four predicates). The rows show as the queries find them, and rows that arrive later join the list: a name equal to the query first, then the query plus an extension (shortest first), names that start with it, names with a word that starts with it, then the rest; within each of these by FuzzyMatch on the name, then by last-used date. A row shows the file icon, the name, and the parent folder with `~` for home.

## Sub-features

- `files-recent` lists recent files for an empty field.
- `files-search` lists name matches under **Files**, best name match first.
- `files-typo` lists names a few edits from a text of 5 letters or more below the other rows, once those end with fewer than 8 (`mdquery.typo start` and `mdquery.typo end names=<n> kept=<n>` in the log).
- `files-cancel` stops each superseded query (`mdquery.stop` in the log), and only the newest query's rows show.
- `files-escape` escapes `\`, `"`, `*`, and `?` before the text enters the predicate (`mdquery.start predicate=...`).
- `files-actions` are ↵ Open, ⌘↵ Show in Finder, Open With… (submenu of apps), ⇧⌘C Copy Path, ⌘Y Quick Look, and ⌃X Move to Trash with a confirm alert.
- `files-quicklook` opens the Quick Look panel above the launcher. The launcher stays key; Esc, ⌘Y, another row, a pop, ⌘K, ⌃X, or hiding the panel closes the preview.
- `files-preview` shows the selected row's preview right of the list: an image (Quick Look's thumbnail or the icon; decorative, so only a shot shows it), the first 4 KB of a text file (`helm.files.preview.text`), or a folder's children (`helm.files.preview.folder`), over Information rows read as `helm.files.preview.<label>` (Name, Kind, Size or Items, Modified, Created, Where).
- `files-fallback` makes Search Files a fallback. ↵ on it in `Use “<term>” with…` opens Search Files with the term in its field.

## How to get to it (user POV)

- Type "search files" in root search and press Return.
- Turn on its Fallback switch in Settings, Commands, then type a query with no match at root.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- `mac-test-base` ships with Spotlight indexing off, and then every query returns nothing. Check with `scripts/verify/vmssh -- "mdutil -s /System/Volumes/Data"`. Turn it on with `scripts/verify/vmssh -- "sudo mdutil -i on / && sudo mdutil -i on /System/Volumes/Data"`; a fresh VM finishes indexing in seconds. Indexing a mounted disk image instead hangs `mdutil`.
- Spotlight does not index `/tmp`, so seed files under the VM user's home, in a lane folder. Open two of them once, so they have a last-used date for **Recent Files**, then wait until Spotlight returns them:

  ```bash
  scripts/verify/vmssh -- "mkdir -p ~/h16-lane/docs ~/h16-lane/app ~/h16-lane/plan && echo s > ~/h16-lane/docs/spec.md && echo p > ~/h16-lane/docs/plan.md && echo '{}' > ~/h16-lane/app/package.json && echo n > ~/h16-lane/plan/notes.md && echo x > ~/h16-lane/my-plan-draft.txt && echo t > ~/h16-lane/trash-me.txt"
  scripts/verify/vmssh -- "open -g -a TextEdit ~/h16-lane/docs/spec.md ~/h16-lane/docs/plan.md; sleep 3; osascript -e 'quit app \"TextEdit\" saving no'; mdimport ~/h16-lane"
  scripts/verify/vmssh -- "mdfind -onlyin ~/h16-lane -name spec.md"   # repeat until it prints the path
  ```

- Open the screen: `helmctl hotkey`, `helmctl type "search files"`, `helmctl key return`. `ax panel` shows `helm.back` and `helm.footer.screen` reads `Search Files`.
- **Search.** `helmctl type spec.md`, wait about a second, then `ax panel`. A row reads `spec.md` with subtitle `~/h16-lane/docs`.
- **Cancel.** `helmctl type pac --gap-ms 10`, then `helmctl type kage.json --gap-ms 10`. Read the `files` category of Helm's log: each `mdquery.start` before the last one is followed by an `mdquery.stop` with the same predicate.
- **Escaping.** Type `a"b` with `helmctl pb set 'a"b'` and `helmctl key cmd+v`, because `"` needs shift. The log shows `predicate=kMDItemFSName == "*a\"b*"cd`, and `snap` still lists Helm.
- **Reveal and copy.** Select the row, then `helmctl key cmd+return` (Finder becomes frontmost, and `helmctl ax app com.apple.finder` shows an `AXWindow` titled `docs` with the `spec.md` image `selected`) or `helmctl key shift+cmd+c` (`helmctl pb get` reads the full path). Asking Finder through `osascript` over SSH times out, so read it through AX. Close the Finder window before the next lane.
- **Quick Look.** `helmctl key cmd+y`, then `scripts/verify/vm shot <path.png>`, because `helmctl shot` captures only Helm's windows. `snap` lists an extra on-screen Helm window at layer 9 above the panel's layer 8. `helmctl key esc` closes it; the panel stays with its text and rows.
- **Actions and trash.** `helmctl key cmd+k` lists Open, Show in Finder, Open With…, Copy Path, Quick Look, and Move to Trash; type `open with` and Return for the app list. On `trash-me.txt`, `helmctl key ctrl+x` shows `helm.alert`, Return confirms, the toast reads `Moved to Trash`, and the row goes away. Move the file back with `mv ~/.Trash/trash-me.txt ~/h16-lane/` in the VM.
- **Fallback.** Quit Helm, set the fallback in the data folder, relaunch: `echo "INSERT INTO item_preferences (item_id, is_enabled, fallback_order) VALUES ('cmd:helm.search-files', 1, 0) ON CONFLICT(item_id) DO UPDATE SET fallback_order = 0;" | scripts/verify/vmssh -- "sqlite3 <data dir>/helm.sqlite"`. Type `spec.md` at root, select the Search Files row in `Use “spec.md” with…`, press Return. `helm.search` reads `spec.md` on the Search Files screen.
- **Perf.** Open Search Files first, then `helmctl perf keystroke --script <abs path of scripts/verify/file-queries.txt> --gap-ms 400`. Its JSON gives the field echo (`keystroke_render_ms`). `helmctl perf files --type <text> --n 20` gives the last key to the first file rows (`file_results_ms` here, `root_files_ms` at root) as p50 and p95. With rows listed, `helmctl perf move --n 50` gives the arrow key to the moved selection drawn (`list_move_ms`); both JSONs name their probe for `perf-gate.swift --probe files|move`.
- **Preview.** Select a row, wait about half a second, then `ax panel`: `helm.files.preview.Name` reads the selected row's name. For a stale-preview check, `helmctl key 'down down ...' --gap-ms 10` and read the same element against the selected row.
- **Big index.** The VMs hold too few files to show a slow search. `helmctl seed files --data /Users/admin/helm-verify/lanes/<lane>/files --count 300000` writes that many empty files with made-up names; wait until `mdfind -count -onlyin <that folder> 'kMDItemContentTypeTree == "public.item"'` stops growing (a name query with only `*` counts nothing). `teardown` deletes them.

## Gotchas

- `file_results_ms` is logged once for a search, when its first rows are drawn. At a 10 ms gap most keystrokes are superseded before that.
- A fresh VM may still be indexing. `mdfind` returning the seeded path is the only safe signal.
- A query that finishes before the next key leaves no `mdquery.stop`; its rows are dropped instead, so it logs no `file_results_ms` either.
- Each `helmctl` call takes most of a second, longer than a query, so a hide or pop while a query runs cannot be timed from the host.
- The VM's home holds `~/actions-runner`, which adds many `package.json` and `package-spec.md` rows below the seeded ones.
- Esc with text clears the field and lists recent files again; Esc on an empty field pops the screen.
