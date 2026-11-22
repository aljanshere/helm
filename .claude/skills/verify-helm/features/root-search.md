# Root search

Typing in the launcher ranks installed applications by name and bundle id, Return opens the selected one, and a query with no match shows "No Results".

## Sub-features

- `search-apps` ranks app rows labeled "Application" for a typed query.
- `search-open` opens the selected app with Return and hides the panel.
- `search-bundle-id` matches a bundle id such as `com.apple.calc`.
- `search-empty` shows "No Results" for a query with no match.
- `search-root` shows Suggestions then Applications for an empty query.
- `search-settings` lists System Settings pages labeled "System Setting" with the subtitle "System Settings"; Return opens that page.
- `search-files` lists at most 8 Spotlight files and folders under **Files**, after Results and before `Use "<term>" with…`, for a query of 3 or more characters; apps and `node_modules` stay out.

## How to get to it (user POV)

- Open the launcher with the hotkey and type.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds, and Calculator is not running.

- **Match.** Run `helmctl hotkey`, then `helmctl type saf`. `helmctl ax panel` shows Safari as the first row under `helm.results` with the label "Application".
- **Proof.** Run `helmctl shot /tmp/helm-verify-evidence/<lane>/search-saf.png`.
- **Open.** Clear with `helmctl key esc`, run `helmctl type calc`, then `helmctl key return`. `helmctl snap` shows `com.apple.calculator` frontmost within 1 s and the panel hidden.
- **Empty state.** Reopen, clear, and run `helmctl type zzqxj`. `ax panel` shows "No Results".
- **Settings page.** Clear, `helmctl type "login items"`, `helmctl key return`. `snap` shows `com.apple.systempreferences` frontmost, and `scripts/verify/vmssh -- "osascript -e 'tell application \"System Events\" to get name of front window of process \"System Settings\"'"` prints `Login Items`. `HELM_LANE=<lane> scripts/verify/settings-pages.sh` opens every page Helm lists and prints the window each reached.
- **Files.** Spotlight must index the VM (see [search-files.md](./search-files.md)). Seed `~/<lane>/login.py` and `~/<lane>/login/`, run `mdimport ~/<lane>`, type `login`, wait a second, and `ax panel` lists them under the `Files` header row. The `perf` log category has `root_files_ms` from the keystroke to the drawn rows.
- **Cleanup.** Run `scripts/verify/vm quit Calculator`.

## Gotchas

- The panel keeps the query after a hide. Press `esc` once to clear before a new query.
- Opening an app makes it frontmost, so `type` and `key` refuse to post until the panel is back. Reopen with `hotkey`.
- Ranking learns from opens in the data folder. Use a fresh `--data` folder when the order matters.
- `scripts/verify/root-queries.txt` is the query list for `helmctl perf keystroke --script`.
