---
name: verify-helm
description: Launch and drive the Helm macOS launcher inside the Tart VM helm-vm with scripts/verify (vm, lock.sh, build-app.sh, helmctl) to prove behavior with screenshots, Accessibility trees, and perf numbers. Use for any live check, verify lane, perf measurement, or screenshot of Helm, never on the host desktop.
---

# Verify Helm in helm-vm

Every live run happens in the Tart VM `helm-vm`. Nothing touches the host desktop. Never open Helm, post keys, click, or take screenshots on the host Mac. Every command below runs on the host from the repo root (`/Users/aljan/Developer/lab/helm` or a worktree of it), and each one reaches into the VM over `tart exec` and SSH.

`scripts/verify/helmctl` is a host wrapper. It compiles the driver, copies it into the VM, and runs it there. Call it as `scripts/verify/helmctl <args>`, not through `vm sh`.

Other agents share each VM, its keyboard, and its hotkey. Always take the lock before you drive, and always end with `teardown`.

`scripts/verify/pool` lists the VMs, one `<vm> <kind>...` per line. `helm-vm` takes perf lanes, and `m1-desk` (`desktop perf`) takes a second perf lane when `helm-vm` is busy. `helm-vm2`, `m1-vm1` and `m1-vm2` take functional lanes; the `m1-*` VMs run on a second Mac (`scripts/verify/hosts`), and the scripts reach them over SSH. Each VM has its own lock. A lane does not pick its VM: `lock.sh acquire-any` (Launch step 2) takes the first free, running VM of the lane's kind and prints its name. Run every later `vm`, `vmssh`, `lock.sh`, `grant-tcc.sh`, and `helmctl` call of the lane with `HELM_VM=<that name>` in the same shell command, because each tool call starts a new shell. `HELM_VM=m1-vm1 scripts/verify/lock.sh status` shows that VM's holder.

`HELM_VM=m1-desk` is Aljan's real M1 desktop, not a VM: its `scripts/verify/hosts` line gives the SSH host and the home folder, so commands run over plain `ssh aljans-macbook-pro` and the guest root is `/Users/aljanshere/helm-verify`. It is the pool's one `desktop` lane and its second `perf` lane: take it with `lock.sh acquire-any <lane> --kind desktop`, or get it from `acquire-any <lane> --kind perf` when `helm-vm` is busy, never from a plain `acquire-any`, and only for a check that fits the rules below. `vm` runs only `status` and `sh` there; `vm shot` would capture his whole screen, so use `helmctl shot`, which captures only Helm's windows. `helmctl` runs only `launch`, `quit`, `teardown`, `snap`, `hotkey`, `key`, `type`, `ax panel`, `press`, `shot`, `click`, `dclick`, `caret`, `perf idle`, `perf keystroke`, `perf hotkey` and `perf cmdk` there, and refuses `--into`, `--env`, and any `--bundle-id` but Helm Verify. `launch` there takes only the desktop test build, `build-app.sh <sha> --bundle-id com.aljan.helm.verify-desktop`, which `--bundle-id` defaults to there. Its Info.plist sets `HelmDesktopTestBuild`, and Helm then runs only actions that stay inside Helm (`DesktopTestBuild` in HelmCore); every other action shows the HUD "Disabled in desktop test build" and does nothing. `launch` also needs a `--data` folder inside the lane's folder (symlinks resolved), opens no TextEdit, and refuses to start while a build of that id runs from outside the lane; `launch`, `quit` and `teardown` quit only the lane's own copy. `shot` there captures each Helm window by its window id, never a screen area: the first goes to the given path and each further one to `<name>-1.png` and on beside it. Every key goes through a guard that drops it and fails the call when macOS routes it to any process but Helm Verify, the `hotkey` toggle included. A combo such as `cmd+k` posts no modifier key events: its key-down carries the modifiers and its key-up does not, so no ⌘ stays held. A modifier release (`key cmd:up`, `teardown`, a failed call) carries the guard mark too, so the guard drops one bound for any other app. `look-shots.sh` and `ai-stub.sh` refuse to run there. `grant-tcc.sh` only reports the rows there, because SIP keeps the TCC database read-only; Aljan grants them in System Settings. Never quit his apps, never change a setting you do not restore, and hold the lock at most 15 minutes.

## Doctor

Run this first, and again whenever something looks off. All of it is read-only, so it needs no lock. Prefix each line with `HELM_VM=<vm>` for any VM but `helm-vm`. If the lock names a lane but `snap` shows no Helm, that lane may be between runs; wait anyway, because `lock.sh acquire` clears a lock that no `helmctl` call (other than `snap`) renewed for 15 minutes.

```bash
scripts/verify/vm status              # "running, macOS 27.x"
scripts/verify/lock.sh status         # "free" or the lane that holds it
scripts/verify/helmctl snap           # JSON: helm processes, windows, frontmost app, screens
scripts/verify/vmssh -- "sudo sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \"SELECT service, client, auth_value FROM access WHERE client LIKE 'com.aljan.helm.verify%'\""
```

The TCC query must show `auth_value` 2 for `kTCCServiceAccessibility`, `kTCCServiceListenEvent`, and `kTCCServiceScreenCapture` on `com.aljan.helm.verify`. If a row is missing, run `scripts/verify/grant-tcc.sh /tmp/helm-verify/<sha>/Helm.app` once after the build. The grant pins the signing identity, so it survives rebuilds. `com.aljan.helm.verify-noperm` stays ungranted on purpose.

The VM sometimes crashes on its own. If `vm status` says `stopped` or "not answering", run `scripts/verify/vm up`. It boots the VM headless if needed and waits until it answers (up to about 3 minutes). Never run `scripts/verify/vm down`, `tart stop`, or `tart delete`. Leave the `aside-*` VMs alone.

## Launch

Run each step as its own command. `<sha>` is a 7 to 40 character lowercase hex SHA. `build-app.sh` shortens it to 7 characters, so use that form in every later path, for example `git rev-parse --short=7 origin/main`. `<lane>` is any short name for your run, for example `skill-check-1`.

1. Build. `HELM_LANE=<lane> scripts/verify/build-app.sh <sha>`. It runs only on the host, so build before you take the lock. Builds are shared: when a complete build of that commit and bundle id already exists, the script reuses it in a second and prints `reused the complete build of <sha>`. When another lane is building the same commit, it prints `build-app: another lane is building <sha>; waiting`, then reuses that build. Otherwise it adds a detached worktree at `/tmp/helm-verify/<sha>/src` when missing, runs a Release build with bundle id `com.aljan.helm.verify`, copies it to `/tmp/helm-verify/<sha>/Helm.app`, writes `Helm.app.done` beside it, and removes the `src` worktree with its DerivedData (about 1 GB), so the build keeps only the app. Do not run anything from `src` after a build. It fails if the app is ad-hoc signed or its signature does not verify, and on success prints the `Identifier=`, `Authority=` lines and `built /tmp/helm-verify/<sha>/Helm.app`. A build takes a few minutes, and xcodebuild warnings about several destinations are harmless. `HELM_LANE` leases the build (`/tmp/helm-verify/<sha>/leases/<lane>`), so cleanup never deletes it while your lane runs; `teardown` drops the lease. While your lane holds a VM lock, cleanup counts its leases as live however old they are. Add `--bundle-id com.aljan.helm.verify-noperm` for the ungranted build, which goes to `/tmp/helm-verify/<sha>/com.aljan.helm.verify-noperm/Helm.app`. A trunk build uses the same script with the trunk SHA.
2. Take a VM. `scripts/verify/lock.sh acquire-any <lane>` for a functional lane, or `scripts/verify/lock.sh acquire-any <lane> --kind perf` for a perf lane. It takes the lock of the first free VM of that kind that is running, skips a stopped VM, and prints only that VM's name on stdout, for example `m1-vm1`; its notes go to stderr. When every VM of the kind is busy, it prints `lock: every running <kind> VM is busy; waiting` once and takes the first one that frees. It gives up after 540 seconds (`--timeout <s>` changes that) with `lock: no <kind> VM came free`; then run it again. Run it with a 10 minute tool timeout. Write down the printed name: from here on, run every call of the lane with `HELM_VM=<name>` in the same shell command, and every `helmctl` call as `HELM_VM=<name> HELM_LANE=<lane> scripts/verify/helmctl ...`; the tables and recipes leave both prefixes out. Every call except `snap` renews the lock, and fails unless your lane holds it. Another lane may take a lock idle for 15 minutes, so do not pause longer than that while you hold it. `lock.sh acquire <lane>` still takes the one VM `HELM_VM` names, for a check that needs that VM.
3. Make sure the VM runs. `HELM_VM=<name> scripts/verify/vm up`. It is a no-op when the VM is already up.
4. Launch. `scripts/verify/helmctl launch /tmp/helm-verify/<sha>/Helm.app --data /Users/admin/helm-verify/lanes/<lane>/data`. It copies the app into the lane's folder in the VM (`lanes/<lane>/app`), quits any running Helm Verify, saves the VM pasteboard (owner-only, in the lane's folder), opens `scratch.txt` from the guest root in TextEdit as the previous app, starts Helm with `HELM_DATA_DIR=<dir>` and `HELM_LAUNCHER_HOTKEY=ctrl+opt+cmd+f19`, and waits up to 15 s for the `launcher.ready` log line. Ready means it printed JSON with `"ready":"launcher.ready ..."` and a `pid`. Helm has no Dock icon and no window until you press the hotkey.

Use a fresh `--data` folder per run so runs do not share state.

### Guest data

Everything a lane keeps inside the VM lives under the guest root `/Users/admin/helm-verify` (`scripts/verify/guest-root.sh`), never in the guest's `/tmp`, which macOS clears at boot. So after a VM crash and `vm up`, the lane's data folder, seeded files, and logs are still there. Put your lane's data folders and seeded files in `/Users/admin/helm-verify/lanes/<lane>/`; `teardown <lane>` deletes that folder and nothing else. The driver keeps its binary, the stubs, and their logs in `bin/` and the guest root, shared by all lanes. The app copy that `launch` makes lives in the lane's folder, and every `launch` copies it again.

## Drive

All input goes through `helmctl` and lands in the VM. `--bundle-id <id>` works on every command (default `com.aljan.helm.verify`).

| Command | What it does |
|---|---|
| `helmctl hotkey [--type <text>] [--gap-ms <n>]` | Posts ctrl+opt+cmd+f19 to toggle the launcher, then optionally types `<text>` after `n` ms. Prints `visible_before`, `visible`, `changed_ms`. |
| `helmctl type <text> [--into <bundle id>] [--gap-ms <n>]` | Types into Helm's panel, or into the named frontmost app. Refuses unless that target is frontmost with a window on screen. |
| `helmctl key <combo> [--into <bundle id>]` | Posts keys such as `esc`, `return`, `down`, `cmd+k`, `cmd+,`, `opt+e`. Same target rule as `type`. |
| `helmctl key cmd:down` / `key cmd:up` | Holds a lone modifier (`cmd`, `shift`, `opt`, `ctrl`) across later calls, such as a `shot` while ⌘ is held, then releases it. The release posts even with no panel, so always end with it. `key 'cmd:down cmd+k' --gap-ms <n>` posts several steps `n` ms apart in one call, because each helmctl call takes seconds. |
| `helmctl click <x> <y>` | Clicks at global top-left coordinates, only on a Helm or TextEdit window. |
| `helmctl dclick <x> <y>` | Double clicks there, with the same window rule. |
| `helmctl move <x> <y>` | Moves the pointer to global top-left coordinates in mouse-moved steps, so hover fires. |
| `helmctl scroll <lines> [--axis v\|h] [--continuous] [--block-main] [--gap-ms <n>]` | Posts wheel ticks at the pointer, `--gap-ms` apart (default 20); a positive count shows later rows. A listen-only tap after Helm's prints what apps receive: `heard`, `helm_events` (steps Helm posted), `continuous_heard`, `sum_points` and `sum_lines` per axis, `span_ms`, `latency_ms` per tick with p50 and p95, `events_ms`, and `targets`. `--continuous` posts trackpad-like phased pixel events, which Helm passes. `--block-main` first sleeps Helm's main thread for 2 s (needs `--env HELM_DEBUG_HOOKS=1` at launch). |
| `helmctl debug block-main` | Sleeps Helm's main thread for 2 s through the debug hook and prints Helm's `debug.block_main start` and `end` lines as `block_main_log`; `scroll --block-main` prints the same. |
| `helmctl seed scrolling --data <dir> --json '<json>'` | Writes the `mouse_scrolling` setting into a data folder Helm opened once; relaunch Helm to read it. |
| `helmctl drag <x1> <y1> <x2> <y2> [--gap-ms <n>]` | Presses on a Helm window, moves in steps, holds `n` ms, and releases, such as a drag to reorder in Settings or a panel drag a shot catches mid-way. |
| `helmctl watch panel --key <combo>` | Posts the key, then samples the panel's x every 5 ms, so a shake shows as `min_x` and `max_x` around `start_x`. |
| `helmctl frames <ax id> --key <combo> [--seconds <n>]` | Posts the key, then reads the element's frame every 5 ms for up to 3 s and lists each change with its time, so an animation such as a pane sliding in shows frame by frame. |
| `helmctl warp <screen>` | Moves the pointer to the center of a screen. The VM has one, `0`. |
| `helmctl activate <bundle id>` | Brings an app to the front and times when the panel hides. |
| `helmctl press <ax id or title>` | AX-presses a Helm element, for example `helm.statusItem`. |
| `helmctl snap` | JSON of Helm's windows, panel frame, frontmost app, pointer screen. |
| `helmctl ax panel` / `helmctl ax app <bundle id>` | Accessibility tree as JSON. Read the search text from the `helm.search` element. |
| `helmctl shot <abs path.png> [--into <bundle id>]` | Captures Helm's on-screen windows (panel, HUD, and Settings), or that app's front window, and copies the PNG to that path on the host. Fails with "no on-screen window to capture" when no Helm window shows. |
| `scripts/verify/vm shot <path.png>` | The whole VM screen, saved on the host. |
| `helmctl pb get` / `helmctl pb set <text>` | Reads or writes the VM's general pasteboard. |
| `helmctl appearance dark\|light` | Sets the system appearance. Teardown puts it back. |
| `helmctl seed prefs --data <dir> --aliases <n> --favorites <n>` | Writes aliases and favorites into a data folder Helm already opened once. |
| `helmctl seed quicklinks --data <dir> --count <n> [--fallback]` | Writes quicklinks into a data folder Helm already opened once. `--fallback` gives each one argument, the alias `fb<i>`, and a fallback order. |
| `helmctl perf hotkey\|cmdk\|settings\|push\|argfocus --n <count>`, `perf keystroke --script <file>`, `perf idle --seconds <n>` | Timing and resource probes as JSON with p50 and p95. |
| `helmctl perf window --hotkey <combo> --n <count>` | Times the hotkey to the Helm window it shows, such as `opt+n` for notes, after one untimed open. |
| `helmctl perf files --type <text> --n <count>` | With the panel at root or on Search Files: types the text, waits up to 3 s (`--seconds`), and clears it, `count` times. Prints p50 and p95 of the last key to the first file rows, and `missed` for searches that landed none. Not on `m1-desk`. |
| `helmctl perf move --n <count> [--gap-ms <n>]` | With the panel showing a list: posts `count` arrow keys 80 ms apart, ten down then ten up, and prints p50 and p95 of `list_move_ms`, the key to the moved selection drawn. `perf-gate.swift --probe move` and `--probe files` decide these two, with floors not yet calibrated by a bootstrap. |
| `helmctl seed files --data <dir> --count <n>` | Writes `n` empty files with made-up names under a folder inside the lane's guest folder, for a Spotlight index as large as a real home folder. |
| `helmctl swatch <RRGGBB> <x> <y> [--seconds <n>]` | Shows a solid sRGB square from the driver process for Pick Color to read. Run it in the background. |
| `helmctl windows` | Every on-screen window with its owner process name, as JSON. |
| `helmctl caret` | The focused field's frame and the field editor's rect for its selection (`AXBoundsForRange`), as JSON. The rect's `y` reads one line height above the drawn caret, so the caret's top is `y + height`. On a VM, `drawn` reads the pixels of the field: the `caret` rows, the `text` rows beside it (the placeholder of an empty field, else the typed text, from the top of the letters to their baseline), and `offset`, the caret center minus the text center in points. `drawn` is null when no selection is collapsed or the field shows no text. |
| `helmctl perf sampler --n <count>` | ↵ on Pick Color to the loupe on screen, then Esc, as JSON with p50 and p95. |
| `helmctl quit` | Quits Helm Verify and reports how long it took. |

`scripts/verify/caret-walk.sh [launcher|forms|ai|settings|notes]...` walks Helm's text fields with `helmctl caret`, empty and with typed text, prints one line per reading, and exits 1 when a caret center is more than 1 point from the text center. Its header names the launch it needs. Run it after a change to a text field, a placeholder, or a field's box.

Stable handles in `ax panel`: `helm.search`, `helm.results`, `helm.footer.primary`, `helm.footer.actions`, `helm.actionPanel`, `helm.actionPanel.search`, `helm.actionPanel.row`, `helm.hud`, `helm.toast`, `helm.statusItem`, `helm.settings.hotkey`, `helm.commands.search`. Helm's own log: `scripts/verify/vm sh "log show --last 2m --predicate 'subsystem == \"com.aljan.helm\"'"`.

The feature recipes live in [features/index.md](features/index.md). Read the index, then the feature file you need.

### Quirks

- Leave a gap of at least 10 ms between the hotkey and the first typed key. Keys sent sooner reach TextEdit, because the panel is not key yet (issue #3). Use `hotkey --type <text> --gap-ms 10` or a separate `type` call.
- `helmctl type` types ASCII letters, digits, and symbols as US-layout keys, with shift where needed, and posts any other character as a Unicode string. It refuses an argument that is not valid UTF-8.
- TextEdit capitalizes the first word of a sentence, so `type 'ə x'` reads back as `Ə x`. Start the text with an uppercase word when you compare it.
- `helmctl click` posts only mouse down and up, with no mouse move first, so hover states and tracking areas do not fire. Use `helmctl move` first to hover.
- `shot` and `perf keystroke --script` paths must be absolute. `shot` writes the picture in the lane's folder in the VM (`lanes/<lane>/shots`) and copies it to the given path on the host.
- `helmctl` recompiles itself with `swiftc` on the host, and recopies itself into the VM, the first time after its sources change, so that call is slower.
- The panel does not activate Helm, so `hotkey` and `snap` report TextEdit as frontmost while the panel shows. That is expected.
- `teardown` prints `"appearance_restored":false` when the run never changed the appearance. That is expected.
- `teardown` releases the lock through an exit trap even when the teardown itself fails, and `lock.sh release` refuses a name that does not hold the lock.

## Evidence

Save screenshots to `/tmp/swarm-<pr-id>/worker-<n>/<slug>.png`, or for an ad-hoc run to `/tmp/helm-verify-evidence/<lane>/<slug>.png`. These paths sit outside `/tmp/helm-verify/<sha>`, so cleanup never deletes them. A step whose end state has no Helm window saves the command transcript (the JSON each `helmctl` call printed) as `<slug>.log` in the same folder. Return the paths in your report.

Proof standards:

- Drive the real user path: the hotkey, typed keys, clicks. No test-only switches.
- Capture the action and the resulting state. Pair a screenshot with the `ax panel` or `snap` JSON that shows the field text, the rows, or the frontmost app.
- Check side effects too: the frontmost app after opening something, `pb get` after a copy, Helm's log lines after a setting change.

## Perf

Measure every perf rule in one session with three builds: trunk, trunk's A/A twin, and the head. `build-app.sh <trunk> --twin` builds the twin, a local commit on top of trunk with the same tree, and prints `twin <sha> has the tree of <trunk>`; the twin's app is at `/tmp/helm-verify/<twin sha>/Helm.app`. The local ref `refs/helm-twin/<trunk>` keeps the twin commit, and `build-app.sh --gc --apply` drops it with the twin's build. Build trunk and head with `build-app.sh` as usual. Run each build 5 times in `helm-vm` for `perf keystroke` and `perf hotkey`, and 20 times for `perf cmdk`, interleaved (trunk, twin, head, then head, twin, trunk, ...). Relaunch the matching build before each run, use a fresh `--data` folder for each, and save each run's JSON in a file whose name holds the probe, such as `keystroke-r3-<sha>.json`, because the JSON itself does not say which probe wrote it.

Decide a timing rule with `scripts/verify/perf-gate.swift --probe keystroke|hotkey|cmdk --main <trunk json>... --twin <twin json>... --head <head json>... [--cap <ms>]`. Give it only files of that probe. It pools all samples of each build and takes the median of the pool. The A/A gap is the twin's median minus trunk's: what two builds of the same code differ by in this session. The head fails when its median is above trunk's by more than 1.5 times the A/A gap or the probe's floor, whichever is larger.

| Probe | Runs a build | Floor | A/A fail | Caught at +1 / +2 / +5 ms |
| --- | --- | --- | --- | --- |
| keystroke | 5 | 0.75 ms | 4.2% | 72% / 96% / 100% |
| hotkey | 5 | 3.5 ms | 4.4% | 4% / 13% / 65% |
| cmdk | 20 | 3 ms | 4.2% | 0% / 3% / 76% |

The numbers come from a bootstrap of saved runs of identical code: 10,000 draws of trunk, twin, and head runs, the worst of 2 to 7 saved sessions per probe. "A/A fail" is how often identical code fails; "caught" is how often a head slowed by that much fails. One twin's A/A gap is itself noisy, so the gate multiplies it by 1.5 and keeps a floor; without them identical code failed 9% (keystroke) to 21% (hotkey) of the time. ⌘K needs 20 runs because its samples fall into two frame groups and the pooled median moves by several ms with the mix; at 5 runs no limit under 5% A/A fail caught a 5 ms slowdown more than 35% of the time. The gate refuses fewer runs than the table (exit 2). Hotkey still misses a 5 ms slowdown about a third of the time at 5 runs; 10 runs with a 3 ms floor catch 79% at 3.4% A/A fail.

The per-run p95 swings by up to 9 ms between identical builds, because the few keys that miss a frame by chance set it, so it never decides a head-versus-trunk rule. An absolute cap, such as keystroke ≤ 16 ms or ⌘K ≤ 50 ms, is a fixed limit, not a comparison with trunk: `--cap <ms>` fails the head when the median of its per-run p95 is above the cap. The relative rule uses pooled medians; the cap uses per-run p95. The script prints each build's pooled median and every run's p95, then `pass` (exit 0) or a `FAIL:` line (exit 1); put its whole output in the report. A footprint rule (`perf idle`) has no samples and applies to the median of the runs. `perf keystroke` types one untimed warm-up query before the timed script in both builds. `scripts/verify/root-queries.txt` is a ready query script for `perf keystroke --script`.

`acquire-any <lane> --kind perf` returns `helm-vm` when it is free and `m1-desk` otherwise. On `m1-desk` only `perf idle`, `perf keystroke`, `perf hotkey` and `perf cmdk` run, with the desktop test build for trunk, twin, and head: build each with `build-app.sh <sha> --bundle-id com.aljan.helm.verify-desktop` (add `--twin` for the twin), because `launch` there refuses any other build. Each key of those runs goes through the desktop key guard, and the run stops on the first key macOS would route to any process but Helm Verify. Run all runs of one trunk, twin, and head set on the same lane, never part on `helm-vm` and part on `m1-desk`, and report which lane ran them. Before and after each run on `m1-desk`, `ssh aljans-macbook-pro sysctl -n vm.loadavg` must show a 1-minute load under 6; there it takes the place of this Mac's load.

## Cleanup

1. `HELM_VM=<name> scripts/verify/helmctl teardown <lane>`. It releases any modifier a `key <mod>:down` left held, quits Helm Verify, restores the pasteboard and appearance (or leaves the pasteboard alone when nothing wrote it, `"pasteboard":"unchanged"`), force-quits the scratch TextEdit, empties `scratch.txt`, deletes `/Users/admin/helm-verify/lanes/<lane>` in the VM, drops the lane's build leases, and releases the lock. It refuses a lane name that is not one plain folder name (letters, digits, `.`, `_`, `-`). Run it on every path, including after a failure.
2. Check `HELM_VM=<name> scripts/verify/lock.sh status` no longer names your lane.
3. Leave your build in place, because other lanes reuse it. The disk is tight, so run `scripts/verify/build-app.sh --gc`. It lists the builds it would delete, and the builds it keeps with the reason. It deletes a build of a commit merged into origin/main over 3 hours ago that no lane leased in the last 6 hours, and a build of an unmerged commit whose folder and leases are all over 3 hours old. A lease of a lane that holds a VM lock always keeps the build. Then `scripts/verify/build-app.sh --gc --apply` unregisters those builds from Launch Services, removes their worktrees, and deletes them. It skips a build that a lane is building or leases at that moment. Never delete a build folder by hand, do not run `git worktree prune` (it drops other lanes' entries too), and never delete the evidence folder.
4. Do not stop the VM.
