# System commands

Ten no-view commands run from root search: Lock Screen, Sleep, Sleep Displays, Restart, Shut Down, Log Out, Start Screen Saver, Empty Trash, Toggle System Appearance, and Toggle Mute. Each row shows "Command" and a red icon tile. ↵ hides the panel and runs the command. Restart, Shut Down, Log Out, and Empty Trash first show a confirm alert over the panel, also when run from their own hotkey. A failure shows its error text in the HUD.

## Sub-features

- `system-list` shows each title as a root row with the type label "Command" and subtitle "System".
- `system-confirm` shows the confirm alert with a red button named after the command. Esc or Cancel closes it and runs nothing.
- `system-appearance` flips the system appearance through System Events.
- `system-mute` flips the mute of the default output device through Core Audio.
- `system-hotkey` runs a command from its own hotkey without showing the panel (a confirmed command shows the panel and the alert).
- `system-failure` shows the error text in the HUD, for example a missing Automation grant or an output device with no mute control.

## How to get to it (user POV)

- Type a title, such as "lock" or "toggle mute", in root search and press Return.
- Give a command a hotkey with ⌘K, Configure Command, Set Hotkey.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- Never confirm Lock Screen, Sleep, Sleep Displays, Start Screen Saver, Restart, Shut Down, Log Out, or Empty Trash. Each would lock, stop, or blank the VM, or destroy data. Type their titles, take the shot, and press Esc.

- **List.** Run `helmctl hotkey`, then `helmctl type "lock"`. The first `helm.results` row in `ax panel` is "Lock Screen". Press `helmctl key esc` twice.
- **Confirm and cancel.** Type "restart" and press `helmctl key return`. `ax panel` shows `helm.alert`, `helm.alert.title`, `helm.alert.cancel`, and `helm.alert.confirm`. `helmctl key esc` closes it, and Helm's log shows `alert.cancelled` and no `system_command.run`.
- **Appearance.** Read `scripts/verify/vmssh -- "defaults read -g AppleInterfaceStyle"` (it fails in light mode), run Toggle System Appearance, and read it again. Teardown restores the appearance.
- **Mute.** Read `scripts/verify/vmssh -- "osascript -e 'output muted of (get volume settings)'"` before and after each run of Toggle Mute.
- **Hotkey.** With the panel hidden and TextEdit frontmost, post the command's hotkey with `helmctl key <combo> --into com.apple.TextEdit`. `snap` shows no visible panel afterward.
- **Still up.** Before and after the confirm lanes, read `scripts/verify/vmssh -- "sysctl -n kern.boottime; stat -f %Su /dev/console"`. Both must stay the same.
- **Perf.** Helm logs `system_command_ms` (Return to the mechanism starting) under the `perf` category for a command run by a key press.

## Gotchas

- The first Apple Event from Helm makes macOS ask for Automation (System Events, Finder, loginwindow). The prompt is a system dialog that `helmctl click` will not touch. Grant it ahead in the guest's user TCC database (`~/Library/Application Support/com.apple.TCC/TCC.db`, service `kTCCServiceAppleEvents`, with the target bundle id as `indirect_object_identifier`), then run `killall tccd`.
- Toggle Mute fails with "The Output Device Has No Mute Control" when the VM's output device has no mute property.
- The panel is hidden while a system command runs, so `helmctl shot` has no window. Use `scripts/verify/vm shot` or save the transcript as a `.log`.
