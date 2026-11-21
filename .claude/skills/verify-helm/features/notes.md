# Floating notes

Helm has a floating notes window. ⌥N, the Helm Notes command, and the menu bar item's Toggle Notes show and hide it. Create Note shows it with an empty note, and Search Notes shows it with Browse Notes open. It floats above other apps, keeps its text across a hide and a relaunch, and stores notes in `notes.sqlite` in Helm's data folder.

## Sub-features

- `notes-toggle` shows and hides the window with ⌥N, Helm Notes in root search, or the status item.
- `notes-persist` keeps the typed text after a hide, a show, and a relaunch on the same data folder.
- `notes-create` makes an empty note current, or keeps the current one when it is already empty.
- `notes-search` opens Browse Notes over the window. ↵ on a row makes that note current.
- `notes-cmdk` opens the notes action panel as a child window of the notes window.
- `notes-float` keeps the window on screen while another app comes to the front; ⌥N then focuses it instead of hiding it.
- `notes-coexist` shows the launcher above the notes window, and Esc hides only the launcher.

## How to get to it (user POV)

- Press ⌥N anywhere.
- Type "helm notes" (or "toggle notes", "notes", "floating notes"), "create note", or "search notes" in root search and press Return.
- Click the menu bar item and choose Toggle Notes.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- The build includes H10. `snap` lists the notes window as a Helm window named `Notes` at layer 3.

- **Toggle.** `helmctl key opt+n --into com.apple.TextEdit` shows the window. With it shown, `helmctl key opt+n` hides it. Each call prints `notes_visible`.
- **From root search.** `helmctl hotkey`, `helmctl type "helm notes"`, `helmctl key return`. `snap` shows the `Notes` window and no launcher.
- **Type.** With the window shown, `helmctl type hello` types into the note. `helmctl ax panel` holds the editor text.
- **Status item.** `helmctl press helm.statusItem`, then `helmctl press "Toggle Notes"`.
- **⌘K.** With the window shown, `helmctl key cmd+k`. `snap` shows a second, smaller layer 3 window whose top sits 88 pt below the top of `Notes`.
- **Data path.** `scripts/verify/vmssh -- "ls -l <data dir>"` lists `notes.sqlite` next to `helm.sqlite`.
- **Perf.** `helmctl perf window --hotkey opt+n --n 20` with the window hidden. The first press is untimed, because Helm builds the window on first use.

## Gotchas

- The window does not activate Helm, so `snap` still reports TextEdit as frontmost while the window is key.
- `key opt+n --into com.apple.TextEdit` refuses while the notes window shows, because a Helm window is on screen. Drop `--into` then.
- `key` reads `notes_visible` 0.3 s after the post, and the hide can still be fading then. Read `snap` 0.5 s later to judge a toggle.
- In the notes ⌘K panel and Browse Notes, Esc first clears the search, then closes the panel. A second ⌘K also closes it.
- Notes keep their own settings (zoom, Escape behavior, window position and size) in `notes.sqlite`, not in Helm's Settings.
- A new data folder starts with one empty note.
