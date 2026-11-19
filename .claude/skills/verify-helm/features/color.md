# Color picker and typed colors

A root query that parses as `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb()`, `rgba()`, `hsl()`, or `hsla()` shows a **Color** section above Results with one 124-high row: a swatch, the uppercase hex, and the RGB and HSL forms. ↵ on it copies the hex and shows the HUD "Copied Color <hex>". The **Pick Color** command hides the panel and shows the system loupe (`NSColorSampler`). A click copies the color under it as `#RRGGBB` and shows the same HUD. Esc in the loupe changes nothing.

## Sub-features

- `color-row` is the inline Color section for a typed color, first above Results and the fallbacks.
- `color-copy` is ↵ (or ⌘K, Copy Hex) on the row: the pasteboard gets the hex, the HUD shows, the panel hides.
- `pick-color` is the Pick Color command: loupe, click, pasteboard, HUD.
- `pick-cancel` is Esc in the loupe: no pasteboard change, no HUD.

## How to get to it (user POV)

- Type `#4FA3F8` or `hsl(210, 100%, 50%)` at root.
- Type `pick color` at root and press ↵, or give Pick Color an alias or hotkey with ⌘K, Configure Command.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- For a pick, a known color is on screen: `helmctl swatch FF6363 300 300 --seconds 90 &` in the background shows a 160-point sRGB square at top-left 300,300 from the driver process. Its JSON gives the `center` to click. Kill the background job when the lane ends.

- **Color row.** `helmctl hotkey --type '#4FA3F8' --gap-ms 20`. `ax panel` `sections` starts with `Color`; the first row's texts are `#4FA3F8`, `rgb(79, 163, 248)`, and `hsl(210, 92%, 64%)`, with one image (the swatch). The row's AX frame is 124 high.
- **Copy.** `helmctl key return`, then `helmctl pb get` reads `#4FA3F8`, and `helmctl watch helm.hud` or a `shot` within 1 s shows the HUD.
- **Pick.** `helmctl hotkey --type 'pick color' --gap-ms 20`, `helmctl key return`, then `helmctl click <center x> <center y>` on the swatch. `pb get` reads the swatch hex, and `ax panel` right after the click shows `helm.hud` with `Copied Color #FF6363`.
- **Cancel.** Same, but `helmctl key esc --into com.apple.TextEdit` in place of the click. `pb get` keeps its earlier string and the log has `color.sampler cancelled` and no `color.copied`.
- **Hotkey in the loupe.** With the loupe up, `helmctl hotkey` prints `"visible":false`, the log has `hotkey.ignored during color sampler`, and a `click` on the swatch still copies its hex. Helm's hotkeys work again after the pick or Esc. With the loupe up, `scripts/verify/vmssh -- "killall -9 ColorSampler"` takes the loupe away with no callback; the next `helmctl hotkey` shows the panel and the log has `color.sampler gone`.
- **Loupe on screen.** `helmctl windows` lists every on-screen window with its owner. The loupe is a full-screen window owned by `ColorSampler` (AppKit's `ColorSampler.xpc`), not by Helm.
- **No prompt.** Launch the `com.aljan.helm.verify-noperm` build (quit the granted one first, because both use the same hotkey), pick, and run `helmctl windows`. No window may belong to `UserNotificationCenter` or `tccd`.
- **Perf.** With the launcher hidden, `helmctl perf sampler --n 10` times ↵ on Pick Color to the `ColorSampler` window on screen. `helmctl perf keystroke --script scripts/verify/color-queries.txt` mixes colors and plain words.

## Gotchas

- The panel hides when the loupe opens, so `key` refuses to post unless `--into com.apple.TextEdit` names the frontmost app. The loupe takes the key anyway.
- `click` allows a swatch window by its title `helmctl swatch`, and the loupe takes the click there.
- Run `swatch` with the tool's own background mode, not `( … &)`. A detached shell loses the lock owner, so `lock.sh renew` refuses it.
- The VM's pasteboard follows the host's clipboard, so `pb get` can show a host value a few seconds after a step, and `change_count` can grow by itself. Read `pb get` right after the step, and back it with the `color.copied` log line.
- The fuzzy matcher needs every typed character, `#` included, so `#4FA3F8` matches a quicklink named `#4FA3F8 notes` but not `4FA3F8 notes`.
- Trunk builds before H08 show only fallbacks for `#4FA3F8`, and have no Pick Color.
