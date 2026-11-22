# Window management

Root search lists the Window Management commands (halves, thirds, fourths, quarters, sixths, the Maximize family, Center, Reasonable Size, Make Larger and Smaller, the four moves, Toggle Fullscreen, Next Display, Previous Display, Restore). ↵ on one hides the panel and moves the focused window of the frontmost app, here the scratch TextEdit window, inside its screen's visible frame. A command's own hotkey runs it with the panel hidden. Without Accessibility, the command pushes a permission screen instead and runs once trust arrives.

## Sub-features

- `window-tile` moves the window to a half, third, two thirds, or quarter of the visible frame.
- `window-size` runs Maximize, Center (same size, centered), and Reasonable Size (60% of the visible frame, at most 1025 by 900, centered).
- `window-display` runs Next Display and Previous Display. The VM has one screen, so both keep the frame.
- `window-restore` puts back the frame from before Helm first moved the window, once.
- `window-hotkey` runs a command from its own hotkey while the panel is hidden.
- `window-permission` shows the permission screen on the ungranted build, polls only while it is on screen, and runs the command once trust arrives.
- `settings-permissions` is the Settings Permissions tab with Accessibility's status.

## How to get to it (user POV)

- Type the command title in root search, such as "left half", and press Return.
- Give a command a hotkey with ⌘K, Configure Command, Set Hotkey, then press it from any app.
- Open Settings with ⌘, and pick the Permissions tab.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- Read the screen's visible frame once, because the expected frames come from it: `scripts/verify/vmssh -- "osascript -l JavaScript -e 'ObjC.import(\"AppKit\"); var v=\$.NSScreen.screens.js[0].visibleFrame; JSON.stringify([v.origin.x,v.origin.y,v.size.width,v.size.height])'"`. It is Cocoa, origin at the bottom left. `helm-vm` reads `[0,82,1600,888]`, which is `(0,30,1600,888)` with the origin at the top left.

- **Run a command.** `helmctl hotkey --type "left half" --gap-ms 20`, then `helmctl key return`. Wait about 0.5 s.
- **Read the frame.** `helmctl ax app com.apple.TextEdit` lists each `AXWindow` with its `frame`, origin at the top left. Pick the one titled `scratch.txt`. Left Half on `helm-vm` gives `x 0, y 30, width 800, height 887`.
- **Time it.** Each run logs `window_command_ms=<ms> command=<case>` in the `perf` category: `echo "log show --last 5m --predicate 'subsystem == \"com.aljan.helm\" AND category == \"perf\"'" | scripts/verify/vmssh -- bash -s`.
- **Hotkey.** In the launcher, type "left half", `helmctl key cmd+k`, type "configure", `helmctl key return`, `helmctl key down`, `helmctl key return`, then `helmctl key ctrl+opt+cmd+f15`. The log shows `hotkey.saved item=cmd:helm.window.left-half`. Hide the panel, then `helmctl key ctrl+opt+cmd+f15 --into com.apple.TextEdit`. The log shows `hotkey.launch` and `window_command_ms`, and `snap` keeps the panel hidden.
- **Permission screen.** Build with `--bundle-id com.aljan.helm.verify-noperm`, launch it, and pass `--bundle-id com.aljan.helm.verify-noperm` to every `helmctl` call. Run Left Half. `ax panel` shows `helm.permission.open` and `helm.footer.primary` "Open System Settings", and the TextEdit frame does not change. The `permissions` log category shows `permission.polling on` while the screen shows and `permission.polling off` once the panel hides.
- **Trust arrives.** With the permission screen on screen, run `scripts/verify/grant-tcc.sh <noperm Helm.app>`, then post the distributed notification that System Settings posts on a change: `scripts/verify/vmssh -- "osascript -l JavaScript -e 'ObjC.import(\"Foundation\"); \$.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately(\"com.apple.accessibility.api\", \$(), \$(), true)'"`. The log shows `permission.granted Accessibility` and `window_command_ms`. Revoke the grant afterwards, because the noperm build stays ungranted: `scripts/verify/vmssh -- "sudo sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \"DELETE FROM access WHERE client = 'com.aljan.helm.verify-noperm'\" && sudo killall tccd"`.
- **Settings.** `helmctl key cmd+,` in the launcher, `helmctl press Permissions`, then `ax panel` shows `helm.settings.permission.accessibility` with "Granted". `scripts/verify/vm shot` captures it.
- **Perf.** Twenty Left Half and Right Half runs at the head, read from `window_command_ms`. Then `helmctl perf idle --seconds 20` at trunk and head, interleaved, with the panel hidden.

- **Window layouts.** `helmctl hotkey --type "create window layout" --gap-ms 20`, `key return`, type the name, then for each dropdown `key tab`, `key space`, type the app or position (such as `chess`, `top right quarter`), and `key return`. `ax panel` reads each dropdown's value from `helm.form.app<i>` and `helm.form.place<i>`, and the preview's tiles from the label of `helm.layout.preview`. `key cmd+return` saves. In root search, type the layout name and `key return` to apply, then read each app's frame with `ax app <bundle id>` and the result from the `layout.applied` log line or `hud` in `ax panel`. To test a missing app or display, seed a row into `window_layouts` with `sqlite3` in the VM, then relaunch Helm, because it reads layouts at launch. Quit the apps the layout launched before teardown.

## Gotchas

- The TextEdit window keeps its frame across Helm relaunches, so read the start frame at the top of each run.
- TextEdit lands one point short of a full-height frame (887 for 888). The lanes pass within 1 point.
- `grant-tcc.sh` alone does not flip `AXIsProcessTrusted()` in a running Helm. The `com.apple.accessibility.api` notification does.
- Restore with no remembered frame logs `window.command unchanged command=restore` and leaves the window.
- `helmctl shot` in `helm-vm2` raised a macOS "bypass the system private window picker" alert for `sshd-session` on 2026-11-18, which took focus and hid the panel. Run screenshot lanes in `helm-vm` until that alert is allowed in `helm-vm2`.
- zsh does not split an unquoted `$var`, so write `--bundle-id com.aljan.helm.verify-noperm` out in full.
