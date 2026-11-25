# Helm v1 plan

Helm is Aljan's personal macOS launcher, with the window, keys, and ranking that `docs/spec.md` defines for the features he picked. This plan builds it as 21 stacked PRs. The rule the program enforces is that no PR is verified until Helm, built at the PR head, has been driven live in the `helm-vm` Tart VM and measured against an absolute budget. Only multi-screen lanes run on Aljan's Mac, with his OK.

The core shell is H00, H01, H02, H03, H04, H05, H06, and H07, in that order.

The features follow, smallest first, as H08, H09, H10, H11, H12, H13, H14, H15, H16, H17, H18, H19, and H20.

The product spec is `docs/spec.md`. Every token, rule, and budget below comes from it.

## How to read this

One box is one unit of work. Every box names the evidence that checks it. A nested box is a sub-step of the box above it. Check a box only when its evidence exists, a file, a log line, a screenshot, a test run, or a SHA. The body is a how-to. The appendices explain and record.

The program runs `pstack/skills/poteto-mode/playbooks/autopilot-stack.md`. The operator, Aljan, lands every PR. All 21 PRs, H00 to H20, stop at merge-ready and wait for him.

Claude Code runs this plan, not Cursor. A line in code font that starts with `Skipped in Claude Code` marks a Cursor-only step and says why. "Trunk" in a lane or perf box means the PR's base, which is `main` for H00 and the parent PR's head for every other PR. `session model` means each lane's `Agent` call omits `model`, because the default swarm worker model has no Claude Code mapping.

Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

## Program checklist

### Arm the program

- [ ] State the protocol and this plan to the operator, then stop. Start execution only on the operator's explicit go.
- [ ] The operator's answers are in the Decisions section of `docs/spec.md`. Record each as a row in `.audit/helm-v1.tsv`.
- [ ] With the operator's OK, commit `docs/spec.md` and `docs/plan.md` as the first commit on `main`, and push `main` once the forge exists.
- [ ] Read these from trunk at program start. Re-read them at every tick.
  - [ ] `git show origin/main:docs/plan.md` and `git show origin/main:docs/spec.md`. Without a remote, use `git show main:docs/plan.md`.
  - [ ] `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/poteto-mode/playbooks/autopilot-stack.md` and `autopilot-full.md` beside it. pstack is not in Helm's repository, so the plugin copy stands in for `git show origin/main:pstack/skills/poteto-mode/playbooks/autopilot-stack.md`.
  - [ ] `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/swarm/SKILL.md`.
  - [ ] `Skipped in Claude Code: control skill. No control skill exists for native macOS.` From H01 on, read `git show origin/main:scripts/verify/helmctl.swift` instead, because `helmctl` is the driver every live lane uses.
  - [ ] `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/poteto-mode/playbooks/opening-a-pr.md`.
  - [ ] Each other leaf skill the program uses, under `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/`. They are `no-comments`, `show-me-your-work`, `how`, `interrogate`, `benchmark-checklist`, `principle-prove-it-works`, and `principle-sequence-verifiable-units`.
- [ ] Live runs happen inside `helm-vm` and need no OK. No lane runs on Aljan's own Mac. Multi-screen behavior is a manual check he does by hand.
- [ ] On the operator's go, arm the audit tick as `/loop 1h` with the tick prompt below. Never leave the cadence to memory. Start the loop text with `Execution playbook is autopilot-stack.md, so never merge.` and then the tick prompt, because `autopilot-stack.md` requires every tick prompt to name it.
- [ ] Use this tick prompt, verbatim. "Re-read the execution playbook from trunk. Audit the operation against it and fix drift in this tick. Probe every active lane and judge progress by side effects only. Stand down a stuck lane and dispatch its replacement now. Then post a short status message to the operator in chat only when the audit found a tracked change that no earlier status message reported, such as a PR opened, a code-ready head, a round launched or closed, a verdict, a merge, a stuck agent and the action taken, a blocker added or cleared, or a decision only the operator can make. Name every such change and nothing else. Do not repeat a table, the merged list, or an unchanged blocker. If the audit found none, end the turn with no reply text. Either way, log this tick's row in your decision trail. The row names the items reported, or none."
- [ ] On the operator's hold or stand-down, send every owner a zero-writes order at once.
- [ ] Start the decision trail at `.audit/helm-v1.tsv` per the show-me-your-work skill. Keep it out of git.

### Spawn owners

- [ ] Spawn one owner per PR with the full lifecycle the execution playbook names. Each owner is an `Agent` call with `subagent_type` `pstack:poteto-agent` and `isolation` `worktree`. Owners of H01, H02, H17, H18, and H19 get `model` `opus` and `effort` `xhigh`, because those PRs hold the focus rules, the ranker, the event taps, and the background clipboard writer. Other owners omit `model`.
- [ ] Follow this dependency graph. Start dependent work only after its parent merges, or base it on the parent branch when the execution playbook stacks.
  - [ ] H00 is first. It branches from `main`.
  - [ ] H01 after H00, H02 after H01, H03 after H02, H04 after H03, H05 after H04, H06 after H05, and H07 after H06. The core shell is one stack.
  - [ ] H08, H09, H10, H11, H12, H16, and H20 after H07. Each bases on H07's branch. They are independent of each other.
  - [ ] H13, H14, and H15 after H12. They need H12's Accessibility gate.
  - [ ] H17 and H18 after H15. H18 needs `PasteService` from H15. H17 needs only H12, and bases on H15 so that H19 has one parent.
  - [ ] H19 after H17. It needs `EventTapThread` from H17 and `PasteService` from H15.
- [ ] Hold the file boundaries. H00 to H07 touch any path. A feature PR touches its own folders (`App/<Feature>/**`, `Sources/HelmCore/<Feature>/**`, and `Tests/HelmCoreTests/<Feature>/**`), its own Settings page, `scripts/verify/**`, one line in `App/Registry/AllCommands.swift`, and one line in `Sources/HelmCore/Storage/Migrations.swift`. Any other path it touches is named in its **Files** block, and the owner stays inside that list.
- [ ] Hold the review gate. H01 to H20 change an interaction. They wait for the operator's review in chat with screenshots and a video before merge. H00 changes no interaction.

### PR mechanics, for every PR

- [ ] Resolve the forge once. Default to `gh`; if `command -v origin` succeeds and Origin can resolve the repository, use `origin pr` for every PR operation. Record any fallback to `gh`. Never require `gt`. If the operator declined a remote, each PR is a local branch named `h<nn>-<slug>`, and the merge-ready report names the branch and head SHA in place of a URL.
- [ ] Open the PR ready, never draft, per **Opening a PR**. Use `origin pr create --status open --base <base-branch>` or `gh pr create --base <base-branch>` according to the resolved forge. A stack child targets its parent branch.
- [ ] Run `scripts/check.sh` once before the PR-facing push. It runs `swiftlint --strict`, `swift test`, and the Release app build. Push with hooks on.
- [ ] Run `/deslop` before each commit and `/no-comments` before review. In Claude Code `deslop` is the installed skill, and `no-comments` is read from the pstack plugin folder.
- [ ] Triage every Bugbot and security-reviewer comment per `../references/bugbot-triage.md`. Helm's repository has no Bugbot, so this covers comments from the `review` agent and from the operator.
- [ ] Rebase onto the parent branch (the stack root onto `main`) before the code-ready report and babysit. Keep that merge base in fix rounds. Rebase again only at merge prep, on a `git merge-tree` conflict with the base, or when a known concurrent change to the same files lands.

### Verdict and merge, for every PR

- [ ] A full swarm runs once, at the code-ready head. Another full swarm runs only for new behavior, a redesign, or a large new diff. A rebase, a merge-conflict resolution, or a minor fix gets a single verifier at the new head, and a wording-only change gets none. Run each full swarm per `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/swarm/SKILL.md`. One gates lane runs `scripts/check.sh` at the head. The ten live lanes come from the PR's **Verify, live** block. The perf lane comes from its **Verify, perf** block. Two or more audit lanes use `subagent_type` `review`, each with its own focus, read the diff and the receipts, and distrust the PR body. The root audits the receipts in the merge-ready report before the verdict.
- [ ] Judge every finding by the execution playbook's blocking rule. The verdict is clean when none blocks. A failure on trunk behavior in a lane marked `Regression lane against trunk.` is recorded against trunk and does not block the PR. A new head gets a fresh verdict, except for results that stay valid under the patch-id rule in `playbooks/shipping.md`.
- [ ] Stop at verified. Hand each PR to the operator once its verdict is clean and `scripts/check.sh` passes at its current head, because Helm has no CI. After the handoff, nobody pushes without the operator's go. A restack that leaves a PR's `git patch-id` unchanged keeps its verdict, per step 3 of `playbooks/shipping.md`. A changed patch gets a single verifier at the new head.
- [ ] Measure every perf rule in one session in `helm-vm`, with interleaved runs of trunk, trunk's A/A twin (`build-app.sh <trunk> --twin`, the same code as trunk), and the head: 5 runs each for `perf keystroke` and `perf hotkey`, 20 runs each for `perf cmdk`. A timing rule that compares the head with trunk is decided by `scripts/verify/perf-gate.swift --probe <probe>`: it pools every sample of each build, and the head fails only when its pooled median is above trunk's by more than 1.5 times the twin's gap from trunk, or the probe's floor, whichever is larger. The floors are 0.75 ms for keystroke, 3.5 ms for hotkey, and 3 ms for ⌘K. They keep identical code from failing more than 5% of the time in saved runs; the gate refuses fewer runs than the counts above. The per-run p95 swings by up to 9 ms between identical builds, so it never decides a head-versus-trunk rule. An absolute cap, such as keystroke p95 ≤ 16 ms or ⌘K p95 ≤ 50 ms, is a fixed limit, not a comparison with trunk: it applies to the median of the head's per-run p95 (`perf-gate.swift --cap`). A footprint rule applies to the median of the runs. `helmctl perf keystroke` types one untimed warm-up query before the timed script, in both builds, so the cold first search after launch is not counted.

### Boot recipe, for every live lane

`Skipped in Claude Code: one cloud VM per lane. Claude Code has no cloud VMs.` Every live lane runs in a local Tart VM named `helm-vm`, never on Aljan's own desktop, so no key or click reaches his apps. `helm-vm` is a clone of `mac-test-base` (macOS 27, `sshd` already holds Accessibility, Screen Recording, and Apple Events). `scripts/verify/vm` and `scripts/verify/vmssh` are copied from `/Users/aljan/Developer/lab/aside-handoff/vm/` with the default VM renamed to `helm-vm`; read `aside-handoff/verify-in-vm.md` for their use. Lanes run one at a time in the one VM, because they share its keyboard, pointer, and global hotkey. At most two Tart VMs run on this Mac, so leave the aside VMs alone. `Skipped in Claude Code: control-ui and control-cli. They drive web and terminal surfaces, not native AppKit.` Inside the VM, lanes drive Helm through `helmctl`, which posts `CGEvent` keys, reads `CGWindowListCopyWindowInfo`, and reads Accessibility trees. The window-behavior measurements of 2026-11-17 used the same method. Every `helmctl` command below runs on the host as `scripts/verify/helmctl <args>`, which runs the driver inside the VM.

- [ ] Start the VM with `scripts/verify/vm up`. On first use, `scripts/verify/vm create` clones `mac-test-base`, and H00 grants Accessibility, Input Monitoring, and Screen Recording to `com.aljan.helm.verify` inside the VM the same way `mac-test-base` granted them to `sshd`. `com.aljan.helm.verify-noperm` stays ungranted.
- [ ] The VM has one display. Checks that need two or more screens (H01 screen choice, H12 Next Display) are manual checks Aljan does by hand on his own Mac, and their screen math is also covered by unit tests on fake `NSScreen` frames.
- [ ] Take the driver lock with `scripts/verify/lock.sh acquire <pr-id>-lane-<n>`. A second lane waits until the lock is free.
- [ ] Check out the head with `git -C /Users/aljan/Developer/lab/helm fetch origin <head-branch>` (when the remote exists), then `git -C /Users/aljan/Developer/lab/helm worktree add /tmp/helm-verify/<sha>/src <head SHA>`.
- [ ] Build with `scripts/verify/build-app.sh <sha>`. It writes `/tmp/helm-verify/<sha>/Helm.app`, a Release build with bundle identifier `com.aljan.helm.verify`, signed with the identity in `project.yml`. A lane that needs Helm with no permissions passes `--bundle-id com.aljan.helm.verify-noperm`, which writes `/tmp/helm-verify/<sha>/com.aljan.helm.verify-noperm/Helm.app` and leaves the granted build in place. A trunk build uses the same script with the trunk SHA.
- [ ] Start Helm with `scripts/verify/helmctl launch /tmp/helm-verify/<sha>/Helm.app --data /tmp/helm-verify/<sha>/lane-<n>`. It quits any running `com.aljan.helm.verify`, snapshots the general pasteboard, opens `/tmp/helm-verify/scratch.txt` in TextEdit as the previous app, runs `open -n --env HELM_DATA_DIR=<dir> --env HELM_LAUNCHER_HOTKEY=ctrl+opt+cmd+f19 --env HELM_SKIP_ONBOARDING=1 <app>` (a lane that checks onboarding passes `--env HELM_SKIP_ONBOARDING=0`, which comes later and wins), and waits for the `launcher.ready` log line. `open` makes Helm its own responsible process, so macOS checks Helm's permissions and not the terminal's.
- [ ] Deliver input only through `helmctl hotkey`, `helmctl key`, `helmctl type`, `helmctl click`, and `helmctl warp`. `type` and `key` refuse to post unless a Helm window or the named target app is frontmost and on screen. Read-only diagnostics are `helmctl snap` (windows, frontmost app, mouse screen, as JSON), `helmctl ax` (the Accessibility tree of Helm or of a named app), `helmctl pb get`, `helmctl perf`, and `log show --predicate 'subsystem == "com.aljan.helm"'`.
- [ ] Save every screenshot to `/tmp/swarm-<pr-id>/worker-<n>/<slug>.png` with `helmctl shot`, which captures only Helm's own windows or the scratch TextEdit window through `screencapture -x -o -l <window id>`. A lane whose end state has no Helm window saves its command transcript as `<slug>.log` in the same folder. Return the paths with the report.
- [ ] End the lane with `helmctl teardown <pr-id>-lane-<n>`. It quits Helm Verify, restores the pasteboard snapshot, restores the input source and system appearance if the lane changed them, closes the scratch documents without saving, and releases the lock if this lane holds it.

## Scaffold the Helm package, app target, and check commands (H00)

**Depends on.** None. H00 is the stack root and branches from `main`.

**Files.**

- [ ] Create `Package.swift` with swift-tools 6.0, platform macOS 26, the library `HelmCore`, and the test target `HelmCoreTests`.
- [ ] Create `Sources/HelmCore/DataDirectory.swift`.
- [ ] Create `Tests/HelmCoreTests/DataDirectoryTests.swift`.
- [ ] Create `project.yml` for XcodeGen, with the app target `Helm` from `App/`, `LSUIElement`, Swift 6 strict concurrency, no sandbox, bundle identifier `com.aljan.helm`, and manual signing with `CODE_SIGN_IDENTITY = "Helm Dev"` and an empty `DEVELOPMENT_TEAM`.
- [ ] Create `App/AppDelegate.swift` and `App/Info.plist`.
- [ ] Create `scripts/build.sh`, `scripts/test.sh`, `scripts/lint.sh`, and `scripts/check.sh`.
- [ ] Create `scripts/verify/helmctl`, `scripts/verify/helmctl.swift`, `scripts/verify/build-app.sh`, and `scripts/verify/lock.sh`.
- [ ] Create `.swiftlint.yml`, `.gitignore` (with `.build/`, `DerivedData/`, `*.xcodeproj/`, `.audit/`, `.DS_Store`), and `CLAUDE.md`.

**Build.**

- [ ] `DataDirectory.resolve(environment:bundleIdentifier:)` in `Sources/HelmCore/DataDirectory.swift` returns `HELM_DATA_DIR` when set, else `~/Library/Application Support/<bundle identifier>/`, and creates the folder.
- [ ] `AppDelegate.applicationDidFinishLaunching` in `App/AppDelegate.swift` sets the `.accessory` policy, exits when another process with the same bundle identifier runs (logging `already running, exiting`), resolves the data folder, and logs `launcher.ready launcher_ready_ms=<n>` at notice level.
- [ ] `scripts/check.sh` runs `scripts/lint.sh`, `scripts/test.sh`, and `scripts/build.sh` in order, prints `lint ok`, `test ok`, and `build ok`, and stops at the first failure.
- [ ] `scripts/verify/helmctl` compiles `helmctl.swift` into `/tmp/helm-verify/bin/helmctl` when the source hash changes, then runs it. H00 adds the `launch`, `quit`, `teardown`, `snap`, and `perf idle` subcommands.
- [ ] `scripts/verify/build-app.sh` runs `xcodegen generate` and `xcodebuild -configuration Release` with the bundle identifier override, and fails when `codesign -dv` reports an ad-hoc signature.
- [ ] `CLAUDE.md` names `scripts/check.sh` as the check command and states that live runs happen in `helm-vm` and that Aljan checks multi-screen behavior by hand.

**You see.**

- [ ] `scripts/check.sh` prints `lint ok`, `test ok`, and `build ok`, and exits 0.
- [ ] `helmctl launch` starts Helm with no Dock icon and no window, and the log shows `launcher.ready`.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `Tests/HelmCoreTests/DataDirectoryTests.swift` covers the environment override, the default path, and folder creation. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Run `scripts/check.sh` at trunk and at head. Trunk holds only `docs/`, so record that it has no app and gate the head. Save `h00-check.log`. Pass when the head prints the three ok lines and exits 0.
- [ ] Lane 2. Build from a fresh worktree with no `DerivedData`. Save `h00-clean-build.log`. Pass when `Helm.app` exists and `codesign -dv` names the stable identity, not `adhoc`.
- [ ] Lane 3. Launch with `helmctl launch` and read `helmctl snap`. Save `h00-launch.log`. Pass when the process runs with activation policy `accessory` and owns no on-screen window.
- [ ] Lane 4. Launch with `--data /tmp/helm-verify/<sha>/lane-4`. Save `h00-data-dir.log`. Pass when that folder exists and the modification date of `~/Library/Application Support/com.aljan.helm.verify` did not change.
- [ ] Lane 5. In a scratch copy of the worktree, add a `force_cast` and run `scripts/lint.sh`. Save `h00-lint-red.log`. Pass when it exits non-zero and names the rule.
- [ ] Lane 6. In a scratch copy, flip the expected path in `DataDirectoryTests` and run `scripts/test.sh`. Save `h00-test-red.log`. Pass when it exits non-zero and names the failing test.
- [ ] Lane 7. Run `helmctl quit`. Save `h00-quit.log`. Pass when the process is gone within 2 s.
- [ ] Lane 8. Launch a second instance while one runs. Save `h00-single-instance.log`. Pass when one process remains and the log shows `already running, exiting`.
- [ ] Lane 9. Run `helmctl perf idle --seconds 120`. Save `h00-idle.log`. Pass when the JSON has `phys_footprint`, `cpu_percent`, and `idle_wakeups_per_s`.
- [ ] Lane 10. Run `scripts/verify/lock.sh acquire a` and then `acquire b` from a second shell. Save `h00-lock.log`. Pass when `b` waits until `a` releases and then acquires.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Idle `phys_footprint`, idle CPU percent, and idle wakeups per second of the empty app. Trunk has no app, so the diff-added work is the whole app.
- [ ] Probe. `helmctl perf idle --seconds 120`, three runs at the head. Trunk cannot run it.
- [ ] Baseline. Record the trunk value first as "no app at trunk" in `.audit/helm-v1.tsv`.
- [ ] Rule. Head footprint ≤ 25 MB, CPU ≤ 0.05%, and wakeups ≤ 1 per second in every run. Any run above a limit fails.

**Review gate.** None. H00 is not review-gated.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto `main` after the verdict, patch-id unchanged.
- [ ] The root appends H00 to the base-branch stack and the operator lands it bottom-up.

## Show and hide the launcher panel with the global hotkey (H01)

**Depends on.** H00.

**Files.**

- [ ] Create `Sources/HelmCore/KeyCombo.swift`, `Sources/HelmCore/PanelState.swift`, and `Sources/HelmCore/PanelFrame.swift`.
- [ ] Create `Tests/HelmCoreTests/KeyComboTests.swift`, `Tests/HelmCoreTests/PanelStateTests.swift`, and `Tests/HelmCoreTests/PanelFrameTests.swift`.
- [ ] Create `App/Launcher/LauncherPanel.swift`, `App/Launcher/PanelController.swift`, `App/Launcher/SearchHeader.swift`, `App/Launcher/EmptyStateView.swift`, and `App/Launcher/PanelSurface.swift`.
- [ ] Create `App/Hotkeys/HotkeyCenter.swift`.
- [ ] Create `App/Theme/Tokens.swift`, `App/Resources/InterVariable.ttf`, and `App/Resources/OFL.txt`.
- [ ] Edit `App/AppDelegate.swift` and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `KeyCombo` parses and prints the canonical form, such as `ctrl+opt+cmd+f19`, and maps to Carbon modifiers.
- [ ] `PanelState.reduce` covers the hotkey toggle, resign-key (a resign to an own child window keeps the panel), the Escape table rows that apply at root, `close`, and the pop-to-root timer (default 90 s, at least 5 s at root).
- [ ] `PanelFrame.frame(for:)` returns the 750 by 475 frame, centered on `screen.frame`, with the top gap `0.27 × (height − 475)`, or `0.46 × (height − 475)` below 855 points.
- [ ] `LauncherPanel` applies every row of the panel configuration table in `docs/spec.md`, is built once at launch, and stays ordered out at alpha 0.
- [ ] `HotkeyCenter` registers the launcher hotkey with `RegisterEventHotKey` from `HELM_LAUNCHER_HOTKEY`, or `opt+space` when unset.
- [ ] `PanelController` runs the reducer's effects, resolves the screen under the mouse, records the previous app, and never calls `NSApp.activate`.
- [ ] `SearchHeader` draws the 64-point header with the 22-point `helm` symbol and the 18/350 Inter search field, and guards Return, arrows, and Esc with `hasMarkedText()`.
- [ ] `PanelSurface` is the `.popover` behind-window material under the dark and light tints of spec.md Material, with the 26-point continuous corner.
- [ ] Helm logs `panel.shown` and `panel.hidden` at notice level, and moves `launcher.ready` after the hotkey registers.
- [ ] `helmctl` gains `hotkey`, `key`, `type`, `click`, `warp`, `activate`, `ax panel`, `ax app`, `shot`, and `perf hotkey`.

**You see.**

- [ ] With TextEdit frontmost, the hotkey shows the panel on the screen under the pointer, the menu bar still says TextEdit, and the log shows `panel.shown`.
- [ ] Esc with text clears the field. A second Esc hides the panel. The next typed letter lands in TextEdit.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `KeyComboTests` covers `opt+space`, `ctrl+opt+cmd+f19`, rejection of `opt+` and of unknown key names, and the Carbon modifier bits. Run `scripts/test.sh`.
- [ ] `PanelStateTests` covers the toggle, resign to a child window, Esc with text, Esc with an empty field, the 90 s timer, the 5 s floor at root, and a show that cancels the timer. Run `scripts/test.sh`.
- [ ] `PanelFrameTests` covers 1512 by 982 (top gap 137), 1920 by 1080 (top gap 163), an 800-point screen (0.46 rule), and a screen with a negative origin. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Press the hotkey with TextEdit frontmost at trunk and at head. Trunk has no panel, so record that and gate the head. Save `h01-open.png`. Pass when the head panel is on screen at layer 8, 750 by 475, and the frontmost app is still `com.apple.TextEdit`.
- [ ] Lane 2. On the VM's one screen, `helmctl warp 0`, press the hotkey, read `snap`, press Esc. Save `h01-screen-0.png`. Pass when the panel is on the pointer's screen, x is centered within 1 point, and the top gap equals `round(0.27 × (height − 475))` within 1 point.
- [ ] Manual check for Aljan after H02, on his own Mac. On each of his 3 screens, move the mouse there and press the hotkey. Pass when the panel is centered on that screen and its top sits `0.27 × (screen height − 475)` below the screen's top.
- [ ] Lane 3. Press the hotkey twice. Save `h01-toggle.log`. Pass when the panel is absent from the on-screen list after the second press.
- [ ] Lane 4. Type `abc`, press Esc, read `ax panel`, press Esc again. Save `h01-esc-clear.png` after the first Esc. Pass when the field is empty and the panel visible after the first Esc, and the panel is hidden after the second.
- [ ] Lane 5. Hide with Esc, then `helmctl type x --into com.apple.TextEdit`. Save `h01-focus-return.log`. Pass when TextEdit's text ends with `x` and Helm was never the frontmost app during the lane.
- [ ] Lane 6. Show the panel, then `helmctl activate com.apple.finder`. Save `h01-hide-on-activate.log`. Pass when the panel leaves the on-screen list within 300 ms.
- [ ] Lane 7. Show the panel, then `helmctl click` on the scratch TextEdit window outside the panel. Save `h01-click-outside.log`. Pass when the panel is hidden.
- [ ] Lane 8. Press the hotkey and type `saf` with no delay between the events. Save `h01-early-typing.png`. Pass when `ax panel` reads `saf` in the field.
- [ ] Lane 9. Type `abc`, hide with the hotkey, reopen after 5 s, hide, reopen after 95 s. Save `h01-pop-to-root.png` at the last open. Pass when the field reads `abc` at 5 s and is empty at 95 s.
- [ ] Lane 10. Select the ABC input source, type `a`, post ⌥E (a dead key that leaves marked text), then Esc. Save `h01-ime.png`. Pass when the panel stays visible and the field reads `a` with no committed accent.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Hotkey to panel visible (p50 and p95 over 50 opens), plus idle footprint, CPU, and wakeups. Trunk has no panel, so the hotkey metric exists only at the head.
- [ ] Probe. `helmctl perf hotkey --n 50` at the head, and `helmctl perf idle --seconds 120` at trunk and head, interleaved trunk, head, trunk, head.
- [ ] Baseline. Record the trunk idle footprint, CPU, and wakeups first.
- [ ] Rule. Head hotkey p50 ≤ 25 ms and p95 ≤ 50 ms. Head footprint ≤ 40 MB, CPU ≤ 0.1%, and wakeups ≤ 1 per second. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 2, and 8 screenshots into `/tmp/helm-review/H01-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of the panel opening on each screen, typing, and Esc with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H01-review.mov`.
- [ ] Ask the operator to check the panel material on his Mac against the target backdrop, because the launcher backdrop is unmeasured.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H00's branch after the verdict, patch-id unchanged.
- [ ] The root appends H01 to the base-branch stack and the operator lands it bottom-up.

## Rank root search results and open applications (H02)

**Depends on.** H01.

**Files.**

- [ ] Edit `Package.swift` to add GRDB 7.11.1 and FuzzyMatch 1.4.x, after checking both for known advisories.
- [ ] Create `Sources/HelmCore/Registry/Command.swift` and `Sources/HelmCore/Registry/CommandRegistry.swift`.
- [ ] Create `Sources/HelmCore/Search/RootItem.swift`, `Sources/HelmCore/Search/Matcher.swift`, `Sources/HelmCore/Search/RankKey.swift`, `Sources/HelmCore/Search/RootSearch.swift`, and `Sources/HelmCore/Search/Frecency.swift`.
- [ ] Create `Sources/HelmCore/Storage/Database.swift`, `Sources/HelmCore/Storage/Migrations.swift`, and `Sources/HelmCore/Storage/FrecencyRepository.swift`.
- [ ] Create `Tests/HelmCoreTests/Search/MatcherFixtureTests.swift`, `Tests/HelmCoreTests/Search/Fixtures/app-queries.json`, `Tests/HelmCoreTests/Search/RankKeyTests.swift`, `Tests/HelmCoreTests/Search/FrecencyTests.swift`, and `Tests/HelmCoreTests/Search/RootSearchSectionsTests.swift`.
- [ ] Create `App/Apps/AppIndex.swift` and `App/Apps/IconCache.swift`.
- [ ] Create `App/Launcher/ResultsTableView.swift`, `App/Launcher/ResultRowView.swift`, `App/Launcher/SectionHeaderView.swift`, and `App/Launcher/FooterPills.swift`.
- [ ] Create `App/Registry/AllCommands.swift` and `scripts/verify/root-queries.txt`.
- [ ] Edit `App/Launcher/PanelController.swift` and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `app-queries.json` holds at least 40 query and expected-top-item pairs, such as `ftime` to FaceTime and `vsc` to Visual Studio Code. `MatcherFixtureTests` runs both FuzzyMatch modes, and `Matcher` keeps the mode with more passes. The trail records both pass counts.
- [ ] `RankKey` in `Sources/HelmCore/Search/RankKey.swift` compares the nine fields from `docs/spec.md` in order.
- [ ] `Frecency` implements the 10-day half-life score, the visit rule, and the search-term rules (last 3 unique, score above 1, opened within 17 days).
- [ ] `RootSearch.sections` returns Suggestions, Commands, and Applications for an empty query, and Results for a typed one, with no item twice.
- [ ] `Migrations.swift` registers `frecency_v1`. Migration ids follow `<feature>_v<n>`, so sibling PRs never collide on a number.
- [ ] `AppIndex` scans the six application folders, keeps the first path per bundle identifier, and rescans only folders whose modification date changed since the last panel show.
- [ ] `ResultsTableView` draws rows, section headers, and the running dot per the layout table, and moves selection with ↑, ↓, ⌃P, ⌃N, ⌘↑, and ⌘↓.
- [ ] ↵ on an application opens it, hides the panel, and records a frecency visit 100 ms later with the search text. The log shows `frecency.visit item=<id> term=<text>`.
- [ ] `FooterPills` shows the right pill with the primary action title and ↵.
- [ ] Helm logs `keystroke_render_ms` per keystroke. `helmctl` gains `perf keystroke --script <file>`, and `scripts/verify/root-queries.txt` holds 100 keystrokes of app names.

**You see.**

- [ ] Typing `saf` shows Safari as the first row with the label "Application", and the footer reads "Open Application ↵".
- [ ] ↵ on Calculator opens Calculator, hides the panel, and logs `frecency.visit item=app:com.apple.calculator`.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `MatcherFixtureTests` asserts the top item for every pair in the fixture. Run `scripts/test.sh`.
- [ ] `RankKeyTests` has one case per rule, where the rules above it tie and that rule decides. Run `scripts/test.sh`.
- [ ] `FrecencyTests` covers a first visit (101), half the score after 10 days, two visits, term expiry after 17 days, and the 3-term limit. Run `scripts/test.sh`.
- [ ] `RootSearchSectionsTests` covers empty-query sections, the 5-item Suggestions rule, and no duplicates. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Type `saf` at trunk and head. Trunk shows "No Results", so record that and gate the head. Save `h02-saf.png`. Pass when the head's first row is Safari with the label "Application".
- [ ] Lane 2. Type `calc` and press ↵. Save `h02-open-calculator.log`. Pass when Calculator is frontmost within 1 s and the panel is hidden. Quit Calculator after the lane.
- [ ] Lane 3. In a fresh data folder, type `c`, move to Chess, and press ↵, twice, quitting Chess each time. Then type `c`. Save `h02-learned.png`. Pass when Chess is the first row.
- [ ] Lane 4. After lane 3's data, open with an empty query. Save `h02-empty-root.png`. Pass when the section titles are Suggestions then Applications and the Applications rows are in A to Z order.
- [ ] Lane 5. Type `a`, press ↓ twice and ⌃P once, then ⌘↓. Save `h02-nav.png`. Pass when the selection is row 1 after ⌃P and the first row of the next section after ⌘↓.
- [ ] Lane 6. Type `a` and read the row frames with `ax panel`. Save `h02-row-tokens.png`. Pass when rows are 38 high, inset 8, and icons are 22 by 22, each within 1 point.
- [ ] Lane 7. Type `com.apple.calc`. Save `h02-bundle-id.png`. Pass when Calculator is the first row.
- [ ] Lane 8. Type `zzqxj`. Save `h02-no-results.png`. Pass when the empty state reads "No Results".
- [ ] Lane 9. Open Calculator, then type `calc`. Save `h02-running-dot.png`. Pass when `ax panel` shows the running indicator on the Calculator row.
- [ ] Lane 10. Type `system settings` with 10 ms between keys. Save `h02-rapid.png`. Pass when the field reads exactly `system settings` and the first row is System Settings.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to results drawn (p95 over 100 keystrokes) at the head, and hotkey to visible plus idle footprint at trunk and head. Trunk has no ranking, so the keystroke metric exists only at the head.
- [ ] Probe. `helmctl perf keystroke --script scripts/verify/root-queries.txt` at the head. `helmctl perf hotkey --n 50` and `helmctl perf idle --seconds 120` at trunk, the trunk twin (`build-app.sh <trunk> --twin`), and head, interleaved.
- [ ] Baseline. Record the trunk and twin hotkey pooled medians and trunk footprint first.
- [ ] Rule. Keystroke p95 ≤ 16 ms. Hotkey passes `perf-gate.swift --probe hotkey` against trunk, and hotkey p95 ≤ 50 ms. Footprint ≤ trunk + 15 MB and ≤ 50 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 3, and 4 screenshots into `/tmp/helm-review/H02-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of typing several app names and opening one with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H02-review.mov`.
- [ ] Post the screenshot and video paths in chat, with the fixture pass counts for both FuzzyMatch modes. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H01's branch after the verdict, patch-id unchanged.
- [ ] The root appends H02 to the base-branch stack and the operator lands it bottom-up.

## Open the ⌘K action panel and show toasts and HUDs (H03)

**Depends on.** H02.

**Files.**

- [ ] Create `Sources/HelmCore/Actions/Action.swift`, `Sources/HelmCore/Actions/ActionFilter.swift`, and `Sources/HelmCore/Actions/ShortcutTable.swift`.
- [ ] Create `Tests/HelmCoreTests/Actions/ActionFilterTests.swift` and `Tests/HelmCoreTests/Actions/ShortcutTableTests.swift`.
- [ ] Create `App/ActionPanel/ActionPanelWindow.swift` and `App/ActionPanel/ActionPanelViewController.swift`.
- [ ] Create `App/Feedback/ToastPill.swift` and `App/Feedback/HUDWindow.swift`.
- [ ] Create `App/Apps/AppActions.swift`.
- [ ] Edit `Sources/HelmCore/PanelState.swift`, `Tests/HelmCoreTests/PanelStateTests.swift`, `App/Launcher/FooterPills.swift`, `App/Launcher/PanelController.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] Before coding, measure the target ⌘K panel and HUD with `helmctl ax app <bundle id>` and `helmctl snap`, with the operator's OK. Record the search field position, the HUD position, and the HUD duration in the trail and in `docs/spec.md`.
- [ ] `ActionPanelWindow` is a child `NSPanel`, 350 wide, at most 280 high, radius 18, with its bottom-right corner 8 points inside the launcher's bottom-right corner.
- [ ] `ActionFilter` filters fuzzily and flattens sections while a filter is typed.
- [ ] `ShortcutTable` holds every shortcut in the spec's keyboard table. The panel and the search field read it.
- [ ] Esc in ⌘K clears its filter first, then closes. A click outside closes both windows. The launcher's resign-key handler ignores a resign to its own child.
- [ ] `AppActions` builds Open Application, Show in Finder, Copy Path, Quit Application and Force Quit Application (only while running), and Reset Ranking. The first two are ↵ and ⌘↵.
- [ ] `ToastPill` replaces the left pill and dismisses after 3 s with a 200 ms fade. `HUDWindow` shows after the panel hides, at level 101.
- [ ] `PanelState` caps the pop-to-root delay at 15 s when an action ran less than 2 s before the hide.
- [ ] `helmctl` gains `perf cmdk`, `pb get`, and `pb set <text>`.

**You see.**

- [ ] ⌘K on the Calculator row shows a 350-wide panel with "Open Application ↵" and "Show in Finder ⌘↵", and the launcher stays visible.
- [ ] ⇧⌘C on Calculator hides the panel and shows the HUD "Copied Path".

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `ActionFilterTests` covers flattening, whole-word preference, and an empty filter. Run `scripts/test.sh`.
- [ ] `ShortcutTableTests` asserts no two actions in one context share a shortcut. Run `scripts/test.sh`.
- [ ] `PanelStateTests` gains the 15 s cap after an action and the child-window resign case. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Press ⌘K on the Calculator row at trunk and head. Trunk has no action panel, so record that and gate the head. Save `h03-cmdk.png`. Pass when a child window is on screen, its visible width is 350, and its bottom-right corner is 8 points inside the launcher's, within 1 point.
- [ ] Lane 2. In ⌘K, type `copy`. Save `h03-filter.png`. Pass when one row "Copy Path" shows and no section title shows.
- [ ] Lane 3. In ⌘K, type `co`, press Esc, then Esc again. Save `h03-esc-ladder.png`. Pass when the filter is empty after the first Esc and ⌘K is closed with the launcher still visible and key after the second.
- [ ] Lane 4. Press ⌘↵ on the Calculator row. Save `h03-secondary.log`. Pass when Finder is frontmost and the launcher is hidden.
- [ ] Lane 5. Press ⇧⌘C on the Calculator row. Save `h03-hud.png`. Pass when `helmctl pb get` reads `/System/Applications/Calculator.app` and a Helm window at level 101 shows "Copied Path".
- [ ] Lane 6. Repeat lane 5 and time the HUD. Save `h03-hud-timing.log`. Pass when the HUD leaves the screen within the duration recorded in `docs/spec.md`, plus 0.3 s.
- [ ] Lane 7. Run Reset Ranking from ⌘K. Save `h03-toast.png`. Pass when a toast replaces the left pill and disappears after 3 s, within 0.3 s.
- [ ] Lane 8. Open ⌘K, then `helmctl click` outside both windows. Save `h03-click-outside.log`. Pass when both windows are hidden.
- [ ] Lane 9. Type `calc`, press ↵, then reopen after 10 s and again after 16 s. Save `h03-after-action.png`. Pass when the field reads `calc` at 10 s and is empty at 16 s.
- [ ] Lane 10. Open ⌘K on Calculator while it runs and after it quits. Save `h03-quit-visible.png`. Pass when "Quit Application" shows only while Calculator runs.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. ⌘K press to child window visible (p95 over 30), plus keystroke to results, hotkey to visible, and idle footprint at trunk and head. Trunk has no ⌘K, so that metric exists only at the head.
- [ ] Probe. `helmctl perf cmdk --n 30` at the head. `perf keystroke`, `perf hotkey`, and `perf idle` at trunk, trunk's A/A twin, and head, interleaved.
- [ ] Baseline. Record trunk keystroke and hotkey pooled medians and per-run p95, and footprint first.
- [ ] Rule. ⌘K p95 ≤ 50 ms. Keystroke passes `perf-gate.swift --probe keystroke` against trunk, and keystroke p95 ≤ 16 ms. Hotkey passes `perf-gate.swift --probe hotkey` against trunk. Footprint ≤ trunk + 5 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 5, and 7 screenshots into `/tmp/helm-review/H03-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of ⌘K, filtering, a HUD, and a toast with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H03-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H02's branch after the verdict, patch-id unchanged.
- [ ] The root appends H03 to the base-branch stack and the operator lands it bottom-up.

## Open Settings from the menu bar, start at login, and follow the appearance (H04)

**Depends on.** H03.

**Files.**

- [ ] Create `Sources/HelmCore/Settings/SettingKey.swift`, `Sources/HelmCore/Settings/SettingsStore.swift`, and `Sources/HelmCore/Settings/PolicyTokens.swift`.
- [ ] Create `Tests/HelmCoreTests/Settings/SettingKeyTests.swift`, `Tests/HelmCoreTests/Settings/PolicyTokensTests.swift`, and `Tests/HelmCoreTests/Settings/HotkeyRecorderModelTests.swift`.
- [ ] Create `Sources/HelmCore/Settings/HotkeyRecorderModel.swift`.
- [ ] Create `App/Settings/SettingsWindowController.swift`, `App/Settings/GeneralPage.swift`, and `App/Settings/HotkeyRecorderView.swift`.
- [ ] Create `App/MenuBar/StatusItemController.swift`, `App/ActivationPolicy.swift`, and `App/About/AboutMenu.swift`.
- [ ] Edit `Sources/HelmCore/Storage/Migrations.swift`, `App/Launcher/PanelController.swift`, `App/Launcher/FooterPills.swift`, `App/Hotkeys/HotkeyCenter.swift`, `App/Theme/Tokens.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `SettingKey` gives each key a type and a default. `SettingsStore` reads and writes the `settings` table from migration `settings_v1`. A stored value that fails to parse logs an error and reads as the default.
- [ ] `PolicyTokens` counts open regular windows and the panel's accessory override. `ActivationPolicy` applies it.
- [ ] `SettingsWindowController` owns a titled `NSWindow` whose content is a SwiftUI `Form`. ⌘, opens it. Closing it tears the SwiftUI tree down.
- [ ] `GeneralPage` has the launcher hotkey recorder, **Launch at Login** over `SMAppService.mainApp`, **Show Menu Bar Icon**, and the pop-to-root timeout.
- [ ] `HotkeyRecorderModel` saves 1.5 s after the last key change or on ↵, and Backspace clears. Recording that ends early any way but Esc saves the pending keys. `HotkeyCenter` re-registers on change.
- [ ] `StatusItemController` shows **Open Helm**, **Settings…**, and **Quit Helm**.
- [ ] `AboutMenu` opens from the left pill at root and from ⇧⌘K.
- [ ] `Tokens` follows `effectiveAppearance` and logs `appearance=<dark|light>` on change.
- [ ] `helmctl` gains `perf settings`, and `helmctl teardown` restores the system appearance a lane changed.

**You see.**

- [ ] ⌘, opens Settings with a Dock icon. Closing Settings removes the Dock icon.
- [ ] The menu bar shows Helm's icon with Open Helm, Settings…, and Quit Helm.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `SettingKeyTests` covers every default, a round trip per type, and a corrupt value. Run `scripts/test.sh`.
- [ ] `PolicyTokensTests` covers open, close, nested windows, and the panel override. Run `scripts/test.sh`.
- [ ] `HotkeyRecorderModelTests` covers the 1.5 s save, ↵, Backspace, and a modifier-only press that saves nothing. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Press ⌘, in the panel at trunk and head. Trunk has no Settings, so record that and gate the head. Save `h04-settings.png`. Pass when the Settings window shows and Helm's activation policy is `regular`.
- [ ] Lane 2. Close Settings. Save `h04-policy.log`. Pass when the policy reads `accessory` within 1 s.
- [ ] Lane 3. In the recorder, post ⌃⌥⌘F18 and wait 1.6 s. Save `h04-recorder.png`. Pass when ⌃⌥⌘F18 opens the panel and ⌃⌥⌘F19 no longer does.
- [ ] Lane 4. Turn **Launch at Login** on, then off. Save `h04-login.png`. Pass when the log shows `login_item status=enabled` and then `status=notRegistered`.
- [ ] Lane 5. Click the status item. Save `h04-status-menu.png`. Pass when `ax app` lists Open Helm, Settings…, and Quit Helm.
- [ ] Lane 6. Turn **Show Menu Bar Icon** off. Save `h04-no-status-item.log`. Pass when Helm owns no window at the status bar layer.
- [ ] Lane 7. Flip the system appearance through System Events, then flip it back. Save `h04-light.png`. Pass when the log shows the matching `appearance=` lines and the screenshot shows the light tokens.
- [ ] Lane 8. With Settings open, press the hotkey. Save `h04-over-settings.png`. Pass when the panel shows, the frontmost app stays TextEdit, and the policy reads `accessory` while the panel shows.
- [ ] Lane 9. Press ⇧⌘K at root. Save `h04-about.png`. Pass when the menu lists Settings… and Quit Helm.
- [ ] Lane 10. Set the timeout to 5 s, type `abc`, hide, and reopen after 6 s. Save `h04-timeout.log`. Pass when the field is empty.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. ⌘, to Settings window visible (p95 over 10), and idle footprint after Settings opened and closed once. Trunk has no Settings, so the open time exists only at the head.
- [ ] Probe. `helmctl perf settings --n 10` at the head. `helmctl perf idle --seconds 120` at trunk and head, interleaved, with one Settings open and close before the head runs.
- [ ] Baseline. Record trunk footprint and hotkey p95 first.
- [ ] Rule. Settings open p95 ≤ 300 ms. Footprint after closing Settings ≤ trunk + 12 MB, with no Settings object alive after close and no growth over 10 open and close cycles. The first Settings open loads SwiftUI once, which measured about +10 MB. Hotkey p95 ≤ 50 ms. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 5, and 7 screenshots into `/tmp/helm-review/H04-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of Settings, the recorder, the menu bar item, and an appearance flip with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H04-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H03's branch after the verdict, patch-id unchanged.
- [ ] The root appends H04 to the base-branch stack and the operator lands it bottom-up.

## Configure commands with aliases, hotkeys, favorites, and switches (H05)

**Depends on.** H04.

**Files.**

- [ ] Create `Sources/HelmCore/Registry/Alias.swift` and `Sources/HelmCore/Storage/PreferencesRepository.swift`.
- [ ] Create `Tests/HelmCoreTests/Registry/AliasTests.swift`, `Tests/HelmCoreTests/Storage/PreferencesRepositoryTests.swift`, and `Tests/HelmCoreTests/Registry/HotkeyConflictTests.swift`.
- [ ] Create `App/ActionPanel/InlineAliasField.swift` and `App/ActionPanel/InlineHotkeyRecorder.swift`.
- [ ] Create `App/Settings/CommandsPage.swift` and `App/Launcher/AliasBadge.swift`.
- [ ] Edit `Sources/HelmCore/Search/RootSearch.swift`, `Tests/HelmCoreTests/Search/RootSearchSectionsTests.swift`, `Sources/HelmCore/Storage/Migrations.swift`, `App/Hotkeys/HotkeyCenter.swift`, `App/Apps/AppActions.swift`, `App/Launcher/ResultRowView.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `helmctl` gains `seed prefs --aliases <n> --favorites <n>`.
- [ ] `Alias` accepts lowercase letters, digits, and spaces only.
- [ ] `PreferencesRepository` reads and writes `item_preferences` from migration `preferences_v1`, with unique aliases and unique hotkeys.
- [ ] `RootSearch` adds the Favorites section, hides disabled items, and feeds aliases to `RankKey`.
- [ ] ⌘K gains Add to Favorites (⇧⌘F), Move Up and Move Down (⇧⌘↑, ⇧⌘↓), Configure Command with Set Alias and Set Hotkey as inline editors, and Disable Command (⇧⌘D).
- [ ] `InlineHotkeyRecorder` shows a conflict in red with the owner's name and an **Overwrite** action, and offers no Overwrite against the launcher hotkey.
- [ ] `HotkeyCenter` registers every item hotkey. A hotkey launch records no frecency visit. A screen opened by its hotkey closes the panel on Esc.
- [ ] `ResultRowView` draws the alias badge and shows hotkey keycaps on the selected row only.
- [ ] `CommandsPage` lists every root item with its enabled switch, alias, and hotkey.

**You see.**

- [ ] After setting alias `cc` on Calculator, typing `cc` shows Calculator first with a `cc` badge.
- [ ] ⇧⌘F on Calculator puts it in a Favorites section at the top of the empty query.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `AliasTests` covers valid aliases, uppercase input, punctuation, and the "␣" display of a space. Run `scripts/test.sh`.
- [ ] `PreferencesRepositoryTests` covers favorite order, unique alias and hotkey constraints, and disable. Run `scripts/test.sh`.
- [ ] `HotkeyConflictTests` covers a free combo, a conflict with an item, and a conflict with the launcher hotkey. Run `scripts/test.sh`.
- [ ] `RootSearchSectionsTests` gains Favorites first and disabled items hidden. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Open ⌘K on Calculator at trunk and head. Trunk has no Configure Command, so record that and gate the head after setting alias `cc`. Save `h05-alias.png`. Pass when `cc` shows Calculator first with a `cc` badge.
- [ ] Lane 2. With alias `cc`, type `c`. Save `h05-alias-prefix.png`. Pass when Calculator ranks above every item without an alias match.
- [ ] Lane 3. Try alias `C!`. Save `h05-alias-invalid.png`. Pass when the field shows an error and no alias is stored.
- [ ] Lane 4. Press ⇧⌘F on Calculator, then clear the query. Save `h05-favorites.png`. Pass when the first section is Favorites with Calculator.
- [ ] Lane 5. Favorite Chess, then press ⇧⌘↑ on it. Save `h05-favorite-order.png`. Pass when Chess is above Calculator.
- [ ] Lane 6. Set ⌃⌥⌘F17 on Calculator, hide the panel, and post ⌃⌥⌘F17. Save `h05-hotkey.log`. Pass when Calculator is frontmost and no `frecency.visit` line was logged.
- [ ] Lane 7. Try ⌃⌥⌘F17 on Chess. Save `h05-conflict.png`. Pass when the recorder is red, names Calculator, and offers Overwrite.
- [ ] Lane 8. Try ⌃⌥⌘F19 on Chess. Save `h05-launcher-conflict.png`. Pass when the recorder is red and offers no Overwrite.
- [ ] Lane 9. Press ⇧⌘D on Chess, type `chess`, then re-enable it on the Commands page. Save `h05-disable.png`. Pass when Chess is absent while disabled and present after.
- [ ] Lane 10. Quit and relaunch with the same data folder. Save `h05-persist.log`. Pass when the alias, the favorite, and the hotkey still work.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to results drawn with 50 aliases and 20 favorites seeded, plus hotkey to visible and idle footprint at trunk and head.
- [ ] Probe. `helmctl seed prefs --aliases 50 --favorites 20` before launch, then `helmctl perf keystroke`, `perf hotkey`, and `perf idle` at trunk, the trunk twin (`build-app.sh <trunk> --twin`), and head, interleaved. Trunk ignores the seeded table.
- [ ] Baseline. Record trunk keystroke p95, the trunk and twin hotkey pooled medians, and footprint first.
- [ ] Rule. Keystroke p95 ≤ 16 ms. Hotkey passes `perf-gate.swift --probe hotkey` against trunk. Footprint ≤ trunk + 3 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 4, and 7 screenshots into `/tmp/helm-review/H05-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of setting an alias, a hotkey, and a favorite with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H05-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H04's branch after the verdict, patch-id unchanged.
- [ ] The root appends H05 to the base-branch stack and the operator lands it bottom-up.

## Create and open quicklinks from pushed screens (H06)

**Depends on.** H05.

**Files.**

- [ ] Create `Sources/HelmCore/Navigation/NavigationStack.swift` and `Sources/HelmCore/Forms/FormModel.swift`.
- [ ] Create `Sources/HelmCore/Quicklinks/Quicklink.swift` and `Sources/HelmCore/Quicklinks/QuicklinksRepository.swift`.
- [ ] Create `Tests/HelmCoreTests/Navigation/NavigationStackTests.swift`, `Tests/HelmCoreTests/Forms/FormModelTests.swift`, and `Tests/HelmCoreTests/Quicklinks/QuicklinksRepositoryTests.swift`.
- [ ] Create `App/Screens/ListScreenController.swift`, `App/Screens/FormScreenController.swift`, and `App/Screens/ConfirmAlert.swift`.
- [ ] Create `App/Quicklinks/QuicklinkCommands.swift` and `App/Quicklinks/QuicklinkOpener.swift`.
- [ ] Edit `Sources/HelmCore/PanelState.swift`, `Tests/HelmCoreTests/PanelStateTests.swift`, `Sources/HelmCore/Search/RootSearch.swift`, `Sources/HelmCore/Storage/Migrations.swift`, `App/Launcher/PanelController.swift`, `App/Launcher/SearchHeader.swift`, `App/Launcher/FooterPills.swift`, `App/Registry/AllCommands.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `NavigationStack` pushes and pops `Screen` values. `PanelState` routes Esc, ⌘Esc, and Backspace in an empty field per the Escape table.
- [ ] `SearchHeader` shows the back button on pushed screens. `FooterPills` shows the screen's icon and title in the left pill.
- [ ] `FormModel` holds text and dropdown fields, validates on submit, and keeps errors per field.
- [ ] `FormScreenController` draws the form in AppKit and submits on ⌘↵.
- [ ] `ConfirmAlert` is a child panel with a red destructive button and Cancel.
- [ ] `QuicklinksRepository` stores quicklinks from migration `quicklinks_v1`.
- [ ] `QuicklinkCommands` registers Create Quicklink and Search Quicklinks. Each quicklink is a root item with the label "Quicklink".
- [ ] Search Quicklinks offers Open (↵), Edit (⌘E), Duplicate (⌘D, named "<name> Copy"), and Delete (⌃X, with confirmation).
- [ ] `QuicklinkOpener` opens a URL, a path, or a deeplink with `NSWorkspace`, in the Open With app when set. Placeholders wait for H07.
- [ ] `helmctl` gains `seed quicklinks --count <n>` and `perf push`.

**You see.**

- [ ] Create Quicklink with Name "Helm Target", Link `file:///tmp/helm-verify/target.txt`, and Open With TextEdit. Typing `helm target` shows it with "Quicklink", and ↵ opens the file in TextEdit.
- [ ] Esc on a pushed screen pops to root search.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `NavigationStackTests` covers push, pop, pop to root, and a hotkey-opened screen. Run `scripts/test.sh`.
- [ ] `FormModelTests` covers required fields, errors shown only after submit, and a valid submit. Run `scripts/test.sh`.
- [ ] `QuicklinksRepositoryTests` covers insert, update, duplicate naming, and delete. Run `scripts/test.sh`.
- [ ] `PanelStateTests` gains Esc on a pushed screen and Esc on a hotkey-opened screen. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Search `create quicklink` at trunk and head. Trunk has no such command, so record that and gate the head through creating "Helm Target" and opening it from root search. Save `h06-quicklink-root.png`. Pass when the row shows "Quicklink" and ↵ makes TextEdit show `target.txt`.
- [ ] Lane 2. Press ⌘↵ in the form with Name empty. Save `h06-form-error.png`. Pass when an error shows under Name and the form stays.
- [ ] Lane 3. Press Esc in the form, then Backspace in the empty field of Search Quicklinks. Save `h06-pop.log`. Pass when each key pops one screen.
- [ ] Lane 4. Press ⌘Esc in Search Quicklinks. Save `h06-pop-to-root.png`. Pass when root search shows with an empty field.
- [ ] Lane 5. Press ⌘E on "Helm Target" and rename it "Helm Target Two". Save `h06-edit.png`. Pass when the list shows the new name.
- [ ] Lane 6. Press ⌘D on it. Save `h06-duplicate.png`. Pass when "Helm Target Two Copy" appears.
- [ ] Lane 7. Press ⌃X, then Cancel, then ⌃X and Delete. Save `h06-delete-confirm.png` with the alert open. Pass when Cancel keeps the row and Delete removes it.
- [ ] Lane 8. Give Search Quicklinks a hotkey, press it, then press Esc. Save `h06-hotkey-screen.log`. Pass when the screen opens directly and Esc hides the panel.
- [ ] Lane 9. Click the back button. Save `h06-back-button.png`. Pass when one screen pops.
- [ ] Lane 10. Read the footer on Search Quicklinks. Save `h06-footer.png`. Pass when the left pill reads "Search Quicklinks" and the right pill reads "Open Quicklink ↵".

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. ↵ on a view command to its screen drawn (p95 over 20), keystroke to results in Search Quicklinks with 200 quicklinks, and idle footprint at trunk and head.
- [ ] Probe. `helmctl seed quicklinks --count 200`, then `helmctl perf push --n 20` and `perf keystroke` at the head, and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk footprint and root keystroke p95 first.
- [ ] Rule. Push p95 ≤ 50 ms. Keystroke p95 ≤ 16 ms. Footprint ≤ trunk + 5 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 7, and 10 screenshots into `/tmp/helm-review/H06-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of creating, opening, and deleting a quicklink with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H06-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H05's branch after the verdict, patch-id unchanged.
- [ ] The root appends H06 to the base-branch stack and the operator lands it bottom-up.

## Fill quicklink arguments inline and run fallback commands (H07)

**Depends on.** H06.

**Files.**

- [ ] Create `Sources/HelmCore/Templates/LinkTemplate.swift`, `Sources/HelmCore/Templates/PlaceholderResolver.swift`, and `Sources/HelmCore/Search/Fallbacks.swift`.
- [ ] Create `Tests/HelmCoreTests/Templates/LinkTemplateTests.swift`, `Tests/HelmCoreTests/Templates/PlaceholderResolverTests.swift`, and `Tests/HelmCoreTests/Search/FallbacksTests.swift`.
- [ ] Create `App/Launcher/ArgumentFieldsView.swift`.
- [ ] Edit `Sources/HelmCore/Search/RootSearch.swift`, `Sources/HelmCore/Storage/Migrations.swift`, `App/Quicklinks/QuicklinkOpener.swift`, `App/Launcher/PanelController.swift`, `App/Launcher/SearchHeader.swift`, `App/Settings/CommandsPage.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `LinkTemplate` parses `{argument}`, `{argument name="…" default="…"}`, `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, and `{uuid}`, at most 3 arguments, and rejects an unclosed brace.
- [ ] `PlaceholderResolver` fills values and percent-encodes argument values in URL links only.
- [ ] `ArgumentFieldsView` shows up to 3 fields beside the search text when the selected item has arguments. Tab and ⇧Tab move. An alias plus a space focuses the first field. ↵ with an empty required field shakes the panel.
- [ ] `Fallbacks` builds the `Use "<term>" with…` section from enabled fallbacks by fallback order, without items already in Results.
- [ ] Migration `quicklinks_v2_seed` adds Search Google and marks it as the only fallback, once.
- [ ] `CommandsPage` gains the fallback switch and drag to reorder.
- [ ] `helmctl` gains `seed quicklinks --fallback` and `perf argfocus`.

**You see.**

- [ ] A query with no match shows `Use "zzqxj" with…` and Search Google.
- [ ] Typing the alias of a quicklink with an argument, then a space, moves the caret into its argument field.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `LinkTemplateTests` covers every placeholder, defaults, the 3-argument limit, and an unclosed brace. Run `scripts/test.sh`.
- [ ] `PlaceholderResolverTests` covers percent-encoding of `a b&c` in a URL, no encoding in a path, and `{clipboard}`. Run `scripts/test.sh`.
- [ ] `FallbacksTests` covers order, disabled fallbacks, and exclusion of items already in Results. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Type `zzqxj` at trunk and head. Trunk shows "No Results", so record that and gate the head. Save `h07-fallback.png`. Pass when the head shows `Use "zzqxj" with…` and Search Google. The lane never presses ↵ on it.
- [ ] Lane 2. Create "Open Named" with Link `file:///tmp/helm-verify/{argument name="name"}.txt`, Open With TextEdit, and alias `on`. Type `on`, a space, `alpha`, and ↵. Save `h07-args.png` before ↵. Pass when TextEdit shows `alpha.txt`.
- [ ] Lane 3. Select "Open Named" with its field empty and press ↵. Save `h07-shake.log`. Pass when the panel's x moves and returns within 400 ms and nothing opens.
- [ ] Lane 4. Create a quicklink with two arguments, then press Tab and ⇧Tab. Save `h07-tab.png`. Pass when focus moves to the second field and back.
- [ ] Lane 5. Run "Open Named" with `a b`. Save `h07-space-path.log`. Pass when TextEdit shows `a b.txt`.
- [ ] Lane 6. Set the pasteboard to `beta` and run a quicklink with `file:///tmp/helm-verify/{clipboard}.txt`. Save `h07-clipboard.log`. Pass when TextEdit shows `beta.txt`.
- [ ] Lane 7. Mark "Open Named" as a fallback and drag it above Search Google. Save `h07-fallback-order.png`. Pass when the fallback section lists "Open Named" first.
- [ ] Lane 8. Type `gamma`, select the "Open Named" fallback, and press ↵. Save `h07-fallback-run.log`. Pass when TextEdit shows `gamma.txt`.
- [ ] Lane 9. Turn the Search Google fallback off. Save `h07-fallback-off.png`. Pass when the fallback section no longer lists it.
- [ ] Lane 10. Type `open named`. Save `h07-no-duplicate.png`. Pass when "Open Named" shows in Results and not in the fallback section.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to results drawn with 10 fallbacks enabled, alias plus space to argument field focused (`argument_focus_ms`), and idle footprint at trunk and head.
- [ ] Probe. `helmctl seed quicklinks --count 10 --fallback`, then `helmctl perf keystroke` and `helmctl perf argfocus --n 20` at the head, and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk keystroke p95 and footprint first.
- [ ] Rule. Keystroke p95 ≤ 16 ms. Argument focus p95 ≤ 16 ms. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 2, and 7 screenshots into `/tmp/helm-review/H07-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of an argument quicklink and the fallback section with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H07-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H06's branch after the verdict, patch-id unchanged.
- [ ] The root appends H07 to the base-branch stack and the operator lands it bottom-up.

## Pick a color from the screen and read typed colors (H08)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/Color/ColorValue.swift`.
- [ ] Create `Tests/HelmCoreTests/Color/ColorValueTests.swift`.
- [ ] Create `App/Color/ColorCommands.swift` and `App/Color/ColorRowView.swift`.
- [ ] Create `scripts/verify/color-queries.txt`.
- [ ] Edit `Sources/HelmCore/Search/RootSearch.swift`, `App/Registry/AllCommands.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `ColorValue` parses `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb()`, `rgba()`, and `hsl()`, and prints uppercase hex, RGB, and HSL.
- [ ] `RootSearch` adds the inline Color section above Results when the query parses.
- [ ] `ColorRowView` is 124 high with a swatch and the three forms. ↵ copies the hex and shows the HUD.
- [ ] `ColorCommands` registers Pick Color, which hides the panel, shows `NSColorSampler`, copies the pick as `#RRGGBB`, and shows "Copied Color #RRGGBB". A cancel changes nothing.
- [ ] `helmctl` gains `swatch <hex> <x> <y>`, which shows a solid borderless window from the driver process, and `perf sampler`.

**You see.**

- [ ] Typing `#4FA3F8` shows a Color row with the swatch and `rgb(79, 163, 248)`.
- [ ] Pick Color over a red swatch copies `#FF6363` and shows the HUD.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `ColorValueTests` covers every format, short hex expansion, alpha, invalid digits, and out-of-range values. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Type `#4FA3F8` at trunk and head. Trunk shows only fallbacks, so record that and gate the head. Save `h08-color-row.png`. Pass when the head's first section is Color with a 124-high row that reads `rgb(79, 163, 248)`.
- [ ] Lane 2. Press ↵ on that row. Save `h08-copy-hex.log`. Pass when `pb get` reads `#4FA3F8` and the HUD showed.
- [ ] Lane 3. Type `#fff`. Save `h08-short-hex.png`. Pass when the row reads `#FFFFFF`.
- [ ] Lane 4. Type `hsl(210, 100%, 50%)`. Save `h08-hsl.png`. Pass when the row shows a hex within 1 per channel of `#0080FF`.
- [ ] Lane 5. Type `#ggg`. Save `h08-invalid.log`. Pass when no Color section shows.
- [ ] Lane 6. Show `helmctl swatch FF6363`, run Pick Color, and click the swatch. Save `h08-pick.png`. Pass when `pb get` reads `#FF6363` within 1 per channel and the HUD reads "Copied Color".
- [ ] Lane 7. Run Pick Color and press Esc. Save `h08-pick-cancel.log`. Pass when the pasteboard is unchanged and no HUD showed.
- [ ] Lane 8. During lane 6, list on-screen windows. Save `h08-no-prompt.log`. Pass when no permission alert window from `UserNotificationCenter` or `tccd` appeared.
- [ ] Lane 9. Type `#4FA3F8` with a quicklink named "4FA3F8 notes" present. Save `h08-order.png`. Pass when the Color section is above Results.
- [ ] Lane 10. Set alias `pc` on Pick Color, type `pc`, press ↵, then Esc in the loupe. Save `h08-alias.log`. Pass when the sampler opened.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to results drawn with color parsing on, ↵ on Pick Color to the sampler on screen, and idle footprint at trunk and head.
- [ ] Probe. `perf keystroke` with `scripts/verify/color-queries.txt` and `helmctl perf sampler --n 10` at the head, and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk keystroke p95 and footprint first.
- [ ] Rule. Keystroke p95 ≤ 16 ms. Sampler p95 ≤ 200 ms. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 6, and 9 screenshots into `/tmp/helm-review/H08-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of a typed color and a pick with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H08-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H08 to the base-branch stack and the operator lands it bottom-up.

## Run system commands (H09)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/System/SystemCommand.swift`.
- [ ] Create `Tests/HelmCoreTests/System/SystemCommandTests.swift`.
- [ ] Create `App/System/SystemCommandRunner.swift`, `App/System/LockScreen.swift`, and `App/System/AudioMute.swift`.
- [ ] Edit `App/Info.plist` and `App/Registry/AllCommands.swift`.

**Build.**

- [ ] `SystemCommand` is one table of the ten commands in `docs/spec.md`, each with its title, icon, mechanism, and confirmation flag.
- [ ] `SystemCommandRunner` hides the panel, asks `ConfirmAlert` first for Restart, Shut Down, Log Out, and Empty Trash, and shows a failure toast with the error text on failure.
- [ ] `LockScreen` loads `SACLockScreenImmediate` from `login.framework` with `dlopen`, and fails with a toast when the symbol is missing.
- [ ] `AudioMute` toggles the mute property of the default output device.
- [ ] `Info.plist` gains `NSAppleEventsUsageDescription`.

**You see.**

- [ ] Typing `lock` shows Lock Screen with the label "Command".
- [ ] Restart shows a confirmation alert, and Cancel does nothing.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `SystemCommandTests` asserts ten commands, unique ids, and confirmation exactly for Restart, Shut Down, Log Out, and Empty Trash. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. No lane runs Lock Screen, Sleep, Sleep Displays, Start Screen Saver, or a confirmed Restart, Shut Down, Log Out, or Empty Trash, because each would interrupt the run or destroy data.

- [ ] Lane 1. Regression lane against trunk. Type `lock` at trunk and head. Trunk has no system commands, so record that and gate the head. Save `h09-list.png`. Pass when Lock Screen shows with "Command" and the lane does not run it.
- [ ] Lane 2. Run Toggle System Appearance twice. Save `h09-appearance.png` after the first run. Pass when `defaults read -g AppleInterfaceStyle` flips and flips back. If macOS asks for Automation, the operator answers it and the lane records that.
- [ ] Lane 3. Run Toggle Mute twice. Save `h09-mute.log`. Pass when `output muted of (get volume settings)` reads true, then false.
- [ ] Lane 4. Run Restart and press Cancel. Save `h09-restart-confirm.png` with the alert open. Pass when the alert shows a red Restart button and nothing happens after Cancel.
- [ ] Lane 5. Run Shut Down and press Cancel. Save `h09-shutdown-confirm.png`. Pass when the alert shows and nothing happens after Cancel.
- [ ] Lane 6. Run Log Out and press Cancel. Save `h09-logout-confirm.png`. Pass when the alert shows and nothing happens after Cancel.
- [ ] Lane 7. Run Empty Trash and press Cancel. Save `h09-trash-confirm.png`. Pass when the alert shows and nothing happens after Cancel.
- [ ] Lane 8. Type each of the ten titles in turn. Save `h09-titles.png` for the last one. Pass when each title is the first row with "Command" and a colored icon tile.
- [ ] Lane 9. Give Toggle Mute the hotkey ⌃⌥⌘F16, hide the panel, and press it twice. Save `h09-hotkey.log`. Pass when mute flips and flips back with no panel shown.
- [ ] Lane 10. After lanes 4 to 7, read `sysctl kern.boottime` and the console user. Save `h09-still-up.log`. Pass when both are unchanged from the lane start.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. ↵ on a command to its mechanism starting (`system_command_ms`), keystroke to results, and idle footprint at trunk and head.
- [ ] Probe. Ten runs of Toggle Mute at the head reading `system_command_ms`, then `perf keystroke` and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk keystroke p95 and footprint first.
- [ ] Rule. Command start p95 ≤ 100 ms. Keystroke p95 ≤ 16 ms. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 4, and 8 screenshots into `/tmp/helm-review/H09-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of the command list, an alert, and Toggle Mute with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H09-review.mov`.
- [ ] Ask the operator to run Lock Screen, Sleep, Sleep Displays, and Start Screen Saver once by hand, and to confirm Empty Trash when the Trash holds nothing he needs.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H09 to the base-branch stack and the operator lands it bottom-up.

## Open floating notes from Helm (H10)

**Depends on.** H07.

**Files.**

- [ ] Edit `Package.swift` to add the targets `NotesCore`, `NotesUI`, `NotesCoreTests`, and `NotesUITests`, and swift-markdown 0.9.0.
- [ ] Create `Sources/NotesCore/**`, `Sources/NotesUI/**`, `Tests/NotesCoreTests/**`, and `Tests/NotesUITests/**` from the standalone notes app's Swift package (Appendix D). Its `Sources/*Core`, `Sources/*UI`, `Tests/*CoreTests`, and `Tests/*UITests` folders map one-to-one to `NotesCore`, `NotesUI`, `NotesCoreTests`, and `NotesUITests`.
- [ ] Create `App/Notes/NotesPanel.swift`, `App/Notes/NotesActionPanelWindow.swift`, `App/Notes/WindowAutoSizer.swift`, and `App/Notes/EditMenu.swift`, ported from the standalone notes app's `App/` folder.
- [ ] Create `App/Notes/NotesCommands.swift`.
- [ ] Edit `Sources/NotesCore/Database.swift`, `Sources/NotesUI/SettingsView.swift`, and `Sources/NotesCore/Settings.swift`.
- [ ] Edit `App/MenuBar/StatusItemController.swift`, `App/Registry/AllCommands.swift`, `Sources/HelmCore/Storage/Migrations.swift`, and `scripts/verify/helmctl.swift`.
- [ ] Edit `App/Launcher/LauncherPanel.swift` to use `PanelSurface` from `NotesUI`.
- [ ] Delete the app-local `App/Launcher/PanelSurface.swift`.

**Build.**

- [ ] Copy the two library targets and their tests unchanged first, and run `scripts/test.sh` before any edit.
- [ ] `Database.defaultURL` takes Helm's data folder and opens `notes.sqlite` there.
- [ ] `SettingsView` loses the `KeyboardShortcuts` recorder row and the menu bar toggle row. `Settings.showMenuBarToggle` goes with it, and the `KeyboardShortcuts` dependency leaves `Package.swift`.
- [ ] `NotesCommands` registers Toggle Notes, Create Note, and Search Notes. Migration `notes_v1_hotkey` gives Toggle Notes the hotkey `opt+n`.
- [ ] `StatusItemController` gains **Toggle Notes**.
- [ ] `LauncherPanel` uses `PanelSurface` from `NotesUI`, and the app-local `PanelSurface` is deleted in the same PR.
- [ ] `helmctl` gains `perf window --hotkey <combo>`.

**You see.**

- [ ] ⌥N shows the notes window. Text typed there survives a hide and a relaunch.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] The absorbed `NotesCoreTests` and `NotesUITests` pass unchanged, except tests of the removed settings rows. Run `swift test --filter Notes`.
- [ ] `Tests/HelmCoreTests/Notes/NotesDataPathTests.swift` asserts `notes.sqlite` under `HELM_DATA_DIR`. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Type `toggle notes` at trunk and head. Trunk has no notes, so record that and gate the head. Save `h10-notes.png`. Pass when ↵ shows a Helm-owned notes window on screen.
- [ ] Lane 2. Type `hello` in the note, hide it, show it, then quit and relaunch with the same data folder. Save `h10-persist.png`. Pass when the note reads `hello` both times.
- [ ] Lane 3. Post ⌥N twice. Save `h10-hotkey.log`. Pass when the notes window shows, then hides.
- [ ] Lane 4. Run Create Note. Save `h10-create.png`. Pass when an empty note is current.
- [ ] Lane 5. Run Search Notes, select the `hello` note, and press ↵. Save `h10-search.png`. Pass when the notes window shows that note.
- [ ] Lane 6. Show the notes window, then `helmctl activate com.apple.TextEdit`. Save `h10-floats.png`. Pass when the notes window stays on screen, and a following ⌥N keeps it on screen and focuses it.
- [ ] Lane 7. Press ⌘K in the notes window. Save `h10-notes-cmdk.png`. Pass when the notes action panel shows as its child.
- [ ] Lane 8. Use the status item's **Toggle Notes**. Save `h10-status-item.log`. Pass when the window toggles.
- [ ] Lane 9. List the data folders after lane 2. Save `h10-data-path.log`. Pass when `notes.sqlite` is under the lane's data folder and the standalone notes app's `notes.sqlite` has an unchanged modification date.
- [ ] Lane 10. With notes shown, press the launcher hotkey, then Esc. Save `h10-coexist.png` with both shown. Pass when the launcher is above the notes window and the notes window stays after Esc.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Notes hotkey to window visible (p95 over 20), and idle footprint with notes closed at trunk and head.
- [ ] Probe. `helmctl perf window --hotkey opt+n --n 20` at the head, and `perf idle` at trunk and head, interleaved, after one notes open and close at the head.
- [ ] Baseline. Record trunk footprint first.
- [ ] Rule. Notes show p95 ≤ 100 ms. Footprint with notes closed ≤ trunk + 15 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 7, and 10 screenshots into `/tmp/helm-review/H10-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of notes through the hotkey, Search Notes, and ⌘K with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H10-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H10 to the base-branch stack and the operator lands it bottom-up.

## Evaluate calculator expressions in root search (H11)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/Calculator/Lexer.swift`, `Sources/HelmCore/Calculator/Parser.swift`, `Sources/HelmCore/Calculator/Evaluator.swift`, `Sources/HelmCore/Calculator/Units.swift`, and `Sources/HelmCore/Calculator/CalcResult.swift`.
- [ ] Create `Tests/HelmCoreTests/Calculator/CalculatorTests.swift` and `Tests/HelmCoreTests/Calculator/UnitsTests.swift`.
- [ ] Create `App/Calculator/CalculatorRowView.swift` and `scripts/verify/calc-queries.txt`.
- [ ] Edit `Sources/HelmCore/Search/RootSearch.swift`.

**Build.**

- [ ] `Parser` is a recursive-descent parser for the grammar in `docs/spec.md`, with no `NSExpression`.
- [ ] `Evaluator` handles percentages, functions, and constants, and returns an error value, not a crash, for division by zero and domain errors.
- [ ] `Units` converts `<number> <unit> in|to <unit>` with Foundation `Measurement` for the eight unit families.
- [ ] `RootSearch` shows the inline Calculator section for a valid expression, hides it for a lone number, and hides it when a Results title or alias starts with the query.
- [ ] `CalculatorRowView` is 124 high with the expression left and the answer right. ↵ copies the answer with the HUD "Copied to Clipboard". ⇧⌘C copies the expression.

**You see.**

- [ ] Typing `2+2*3` shows a Calculator row with `8`.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `CalculatorTests` has at least 60 expressions with expected answers or errors, including precedence, unary minus, percentages, functions, incomplete input, and division by zero. Run `scripts/test.sh`.
- [ ] `UnitsTests` covers each unit family, unknown units, and mismatched families. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Type `2+2*3` at trunk and head. Trunk shows only fallbacks, so record that and gate the head. Save `h11-calc.png`. Pass when the head shows a 124-high Calculator row with `8`.
- [ ] Lane 2. Press ↵ on that row. Save `h11-copy.log`. Pass when `pb get` reads `8` and the HUD showed.
- [ ] Lane 3. Type `20% of 50`. Save `h11-percent.png`. Pass when the answer is `10`.
- [ ] Lane 4. Type `10 km in mi`. Save `h11-units.png`. Pass when the answer starts with `6.2137`.
- [ ] Lane 5. Type `100 f to c`. Save `h11-temperature.png`. Pass when the answer starts with `37.77`.
- [ ] Lane 6. Type `1`. Save `h11-lone-number.log`. Pass when no Calculator section shows.
- [ ] Lane 7. Type `(2+3`. Save `h11-incomplete.log`. Pass when no Calculator section shows.
- [ ] Lane 8. Type `sqrt(2)^2`. Save `h11-float.png`. Pass when the answer reads `2`.
- [ ] Lane 9. Create a quicklink named "3*3 grid", then type `3*3`. Save `h11-hidden.png`. Pass when no Calculator section shows and the quicklink is in Results.
- [ ] Lane 10. Press ⇧⌘C on `2+2*3`. Save `h11-copy-expression.log`. Pass when `pb get` reads `2+2*3`.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to results drawn while typing 60-character expressions, evaluation time of the fixture, and idle footprint at trunk and head.
- [ ] Probe. `perf keystroke --script scripts/verify/calc-queries.txt` at the head, a `CalculatorTests` timing case over 10,000 expressions, and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk keystroke p95 and footprint first.
- [ ] Rule. Keystroke p95 ≤ 16 ms. 10,000 evaluations ≤ 100 ms. Footprint ≤ trunk + 1 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 4, and 9 screenshots into `/tmp/helm-review/H11-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of several expressions and a copy with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H11-review.mov`.
- [ ] Post the screenshot and video paths in chat, with the operator's answer to the currency question. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H11 to the base-branch stack and the operator lands it bottom-up.

## Move and resize the frontmost window (H12)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/Windows/WindowCommand.swift`.
- [ ] Create `Tests/HelmCoreTests/Windows/WindowCommandTests.swift`.
- [ ] Create `App/Windows/AXWindow.swift` and `App/Windows/WindowManagementCommands.swift`.
- [ ] Create `App/Permissions/PermissionCenter.swift`, `App/Permissions/PermissionScreen.swift`, and `App/Settings/PermissionsPage.swift`.
- [ ] Edit `App/Registry/AllCommands.swift` and `scripts/verify/build-app.sh`.

**Build.**

- [ ] `WindowCommand` is a `CaseIterable` enum with one pure `frame(visible:current:screens:)` per command in the spec's table, including Reasonable Size's 1025 by 900 cap and the next and previous display mapping.
- [ ] `AXWindow` reads and sets the focused window's frame of the frontmost app, turning `AXEnhancedUserInterface` off and back on around the change.
- [ ] `WindowManagementCommands` registers every command. Each hides the panel first, then applies the frame and logs `window_command_ms`. Restore frames stay in memory.
- [ ] `PermissionCenter` reports each permission's status. `PermissionScreen` shows **Open System Settings** and polls `AXIsProcessTrusted()` every 0.3 s only while it shows.
- [ ] `PermissionsPage` lists Accessibility with its live status.
- [ ] `build-app.sh` accepts `--bundle-id` so a lane can run an ungranted build.

**You see.**

- [ ] Left Half moves the scratch TextEdit window to the left half of its screen's visible frame.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `WindowCommandTests` covers every command on a 1512 by 950 and a 1920 by 1055 visible frame, odd widths, the size cap, and next and previous display with three screens. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. Every lane moves only the scratch TextEdit window.

- [ ] Lane 1. Regression lane against trunk. Run `left half` at trunk and head. Trunk has no such command, so record that and gate the head. Save `h12-left-half.png` of the TextEdit window. Pass when its frame equals the left half of the visible frame within 1 point.
- [ ] Lane 2. Run Right Half, Top Half, and Bottom Half. Save `h12-halves.png`. Pass when each frame matches within 1 point.
- [ ] Lane 3. Run the three thirds and the two two-thirds commands. Save `h12-thirds.png`. Pass when each frame matches within 1 point.
- [ ] Lane 4. Run the four quarter commands. Save `h12-quarters.png`. Pass when each frame matches within 1 point.
- [ ] Lane 5. Run Maximize, then Center. Save `h12-center.png`. Pass when Maximize equals the visible frame and Center keeps the size and centers it.
- [ ] Lane 6. Run Reasonable Size on the largest screen. Save `h12-reasonable.png`. Pass when the size is 60% of the visible frame capped at 1025 by 900 and centered.
- [ ] Lane 7. Run Next Display. Save `h12-next-display.png`. Pass when the window is on the next screen with the same relative frame.
- [ ] Lane 8. Run Restore after lanes 2 to 7. Save `h12-restore.png`. Pass when the frame equals the frame at lane start.
- [ ] Lane 9. Build with `--bundle-id com.aljan.helm.verify-noperm` and run Left Half. Save `h12-permission-screen.png`. Pass when the permission screen shows and the TextEdit frame did not change.
- [ ] Lane 10. Give Left Half the hotkey ⌃⌥⌘F15 and press it with the panel hidden. Save `h12-hotkey.log`. Pass when the frame changes and `window_command_ms` is logged.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Command to frame applied (`window_command_ms`, p95 over 20), idle wakeups, and idle footprint at trunk and head.
- [ ] Probe. Twenty Left Half and Right Half runs at the head, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk wakeups and footprint first.
- [ ] Rule. Command p95 ≤ 100 ms. Wakeups ≤ trunk + 0.1 per second, which fails if trust polling runs while no permission screen shows. Footprint ≤ trunk + 3 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 6, and 9 screenshots into `/tmp/helm-review/H12-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of halves, thirds, and Next Display with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H12-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H12 to the base-branch stack and the operator lands it bottom-up.

## Switch to any open window (H13)

**Depends on.** H12.

**Files.**

- [ ] Create `Sources/HelmCore/Windows/WindowOrdering.swift`.
- [ ] Create `Tests/HelmCoreTests/Windows/WindowOrderingTests.swift`.
- [ ] Create `App/Windows/WindowList.swift` and `App/Windows/SwitchWindowsScreen.swift`.
- [ ] Edit `App/Registry/AllCommands.swift` and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `helmctl` gains `open-docs <n>`, which opens n blank TextEdit documents under `/tmp/helm-verify/`.
- [ ] `WindowOrdering` merges the front-to-back `CGWindowListCopyWindowInfo` order with Accessibility windows and puts minimized windows last.
- [ ] `WindowList` builds `WindowRecord` values for regular apps, skips Helm's own windows, and logs `window_list_ms`.
- [ ] `SwitchWindowsScreen` lists title, app icon, and app name. ↵ raises the window, makes it main, and activates its app. ⌘K offers Minimize Window, Close Window, and Quit Application.

**You see.**

- [ ] Switch Windows lists `scratch.txt` with TextEdit as subtitle.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `WindowOrderingTests` covers z-order, minimized last, own windows skipped, and a window missing from Accessibility. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. The lanes open extra TextEdit documents under `/tmp/helm-verify/` and act only on those.

- [ ] Lane 1. Regression lane against trunk. Run `switch windows` at trunk and head. Trunk has no such command, so record that and gate the head. Save `h13-list.png`. Pass when a row reads `scratch.txt` with TextEdit as subtitle.
- [ ] Lane 2. Open `scratch2.txt`, then switch to `scratch.txt`. Save `h13-switch.log`. Pass when TextEdit's main window title is `scratch.txt`.
- [ ] Lane 3. Minimize `scratch2.txt`, then switch to it. Save `h13-minimized.png` with the list open. Pass when it is listed after visible windows and is unminimized after ↵.
- [ ] Lane 4. Run Close Window on `scratch2.txt`. Save `h13-close.log`. Pass when TextEdit no longer has that window.
- [ ] Lane 5. Run Minimize Window on `scratch.txt`. Save `h13-minimize.log`. Pass when its `AXMinimized` reads true.
- [ ] Lane 6. Type `scr2` with both documents open. Save `h13-filter.png`. Pass when `scratch2.txt` is the first row.
- [ ] Lane 7. Show the list with Helm's Settings window open. Save `h13-no-own.png`. Pass when no Helm window is listed.
- [ ] Lane 8. Activate `scratch2.txt`, then open the list. Save `h13-order.png`. Pass when `scratch2.txt` is first.
- [ ] Lane 9. Save every scratch document, then run Quit Application on TextEdit. Save `h13-quit.log`. Pass when TextEdit is not running.
- [ ] Lane 10. Run Switch Windows in the ungranted build. Save `h13-permission.png`. Pass when the permission screen shows.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. List built (`window_list_ms`, p95 over 20) with 20 TextEdit documents open, and idle footprint at trunk and head.
- [ ] Probe. `helmctl open-docs 20`, twenty list opens at the head, and `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk footprint first.
- [ ] Rule. List p95 ≤ 100 ms. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 3, and 8 screenshots into `/tmp/helm-review/H13-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of switching between windows with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H13-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H12's branch after the verdict, patch-id unchanged.
- [ ] The root appends H13 to the base-branch stack and the operator lands it bottom-up.

## Search the frontmost app's menu items (H14)

**Depends on.** H12.

**Files.**

- [ ] Create `Sources/HelmCore/MenuSearch/MenuItemRecord.swift` and `Sources/HelmCore/MenuSearch/MenuShortcut.swift`.
- [ ] Create `Tests/HelmCoreTests/MenuSearch/MenuShortcutTests.swift` and `Tests/HelmCoreTests/MenuSearch/MenuPathTests.swift`.
- [ ] Create `App/MenuSearch/MenuWalker.swift` and `App/MenuSearch/MenuItemsScreen.swift`.
- [ ] Edit `App/Registry/AllCommands.swift`.

**Build.**

- [ ] `MenuShortcut` decodes `AXMenuItemCmdChar`, `AXMenuItemCmdModifiers`, and `AXMenuItemCmdGlyph` into a `KeyCombo` label.
- [ ] `MenuWalker` walks the frontmost app's menu bar off the main thread, skips separators and disabled items, delivers rows per top-level menu, and logs `menu_first_rows_ms`.
- [ ] `MenuItemsScreen` shows the path and keycaps, the loading bar while walking, and runs `AXPress` after hiding the panel.

**You see.**

- [ ] With TextEdit frontmost, Search Menu Items lists "Format › Font › Bold" with ⌘B.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `MenuShortcutTests` covers ⌘ letters, ⇧⌘, ⌥⌘, glyph keys such as Delete and arrows, and no shortcut. Run `scripts/test.sh`.
- [ ] `MenuPathTests` covers nested paths and the "›" separator. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Run `search menu items` with TextEdit frontmost at trunk and head. Trunk has no such command, so record that and gate the head. Save `h14-menu.png`. Pass when "Format › Font › Bold" shows with ⌘B.
- [ ] Lane 2. Type `select all` in the scratch document context and press ↵. Save `h14-press.log`. Pass when TextEdit's selected range covers the whole text.
- [ ] Lane 3. Open the list in a fresh scratch document. Save `h14-disabled.log`. Pass when "Edit › Undo" is absent.
- [ ] Lane 4. Find "Format › Font › Show Fonts". Save `h14-keycaps.png`. Pass when its keycaps read ⌘T.
- [ ] Lane 5. Run it with Finder frontmost. Save `h14-loading.png` while walking. Pass when the loading bar shows before the first rows.
- [ ] Lane 6. Read the log during lane 1. Save `h14-target.log`. Pass when the walked app is TextEdit, not Helm.
- [ ] Lane 7. Type `bold`. Save `h14-fuzzy.png`. Pass when Bold is the first row.
- [ ] Lane 8. Run it with TextEdit frontmost, then with Finder frontmost. Save `h14-targets.png`. Pass when the two lists differ and each holds only its app's menus.
- [ ] Lane 9. Select all text, then open the list again. Save `h14-fresh.png`. Pass when "Edit › Copy" is listed.
- [ ] Lane 10. Run it in the ungranted build. Save `h14-permission.png`. Pass when the permission screen shows.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Open to first rows (`menu_first_rows_ms`, p95 over 10) for Finder and TextEdit, and idle footprint at trunk and head.
- [ ] Probe. Ten opens per app at the head, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk footprint first.
- [ ] Rule. First rows p95 ≤ 300 ms for both apps. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 5, and 7 screenshots into `/tmp/helm-review/H14-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of searching and running a menu item with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H14-review.mov`.
- [ ] Ask the operator to try it once in his own browser, because Safari's budget is measured only with his OK.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H12's branch after the verdict, patch-id unchanged.
- [ ] The root appends H14 to the base-branch stack and the operator lands it bottom-up.

## Paste emoji and symbols into the previous app (H15)

**Depends on.** H12.

**Files.**

- [ ] Create `scripts/gen-emoji.swift` and `App/Resources/emoji.json`.
- [ ] Create `Sources/HelmCore/Emoji/EmojiRecord.swift` and `Sources/HelmCore/Emoji/EmojiIndex.swift`.
- [ ] Create `Tests/HelmCoreTests/Emoji/EmojiIndexTests.swift` and `Tests/HelmCoreTests/Emoji/EmojiDataTests.swift`.
- [ ] Create `App/Screens/GridScreenController.swift`, `App/Emoji/EmojiGridScreen.swift`, `App/Paste/PasteService.swift`, and `scripts/verify/emoji-queries.txt`.
- [ ] Edit `App/Registry/AllCommands.swift` and `App/AppDelegate.swift`.

**Build.**

- [ ] `gen-emoji.swift` reads Unicode `emoji-test.txt` and the CLDR English annotations, adds the symbol list, and writes `emoji.json`. The file is committed with the source versions in the commit message.
- [ ] `EmojiIndex` searches names and keywords and puts a Frequently Used section first, by frecency on `emoji:<value>` items.
- [ ] `GridScreenController` is an `NSCollectionView` with 8 columns and arrow-key navigation.
- [ ] `PasteService` writes the value, hides the panel, waits until the previous app's window is key, and posts ⌘V. Without Accessibility it pushes the permission screen.
- [ ] `EmojiGridScreen` offers Paste (↵), Copy (⌘↵), and Paste and Keep Window Open (⇧⌘↵).
- [ ] `AppDelegate` draws one emoji at launch to load the emoji font. Helm logs `emoji_first_frame_ms`.

**You see.**

- [ ] Searching `thumbs up` and pressing ↵ types 👍 into the scratch TextEdit document.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `EmojiIndexTests` covers name search, keyword search, and Frequently Used order. Run `scripts/test.sh`.
- [ ] `EmojiDataTests` asserts at least 3,700 entries, no duplicate values, and a category on every entry. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Run `search emoji` at trunk and head. Trunk has no such command, so record that and gate the head. Save `h15-grid.png`. Pass when the grid shows 8 columns with Frequently Used or Smileys first.
- [ ] Lane 2. Type `thumbs up`. Save `h15-search.png`. Pass when 👍 is the first cell.
- [ ] Lane 3. Press ↵ on 👍. Save `h15-paste.png` of the TextEdit window. Pass when TextEdit's text ends with 👍 and the panel is hidden.
- [ ] Lane 4. Press ⌘↵ on 🎉. Save `h15-copy.log`. Pass when `pb get` reads 🎉 and TextEdit's text did not change.
- [ ] Lane 5. Press ⇧⌘↵ on 🎉. Save `h15-keep-open.png`. Pass when TextEdit's text ends with 🎉 and the panel is visible again.
- [ ] Lane 6. Paste 🎉 three times, then reopen the grid. Save `h15-frequent.png`. Pass when 🎉 is the first Frequently Used cell.
- [ ] Lane 7. Type `command`. Save `h15-symbols.png`. Pass when ⌘ is among the first 5 cells.
- [ ] Lane 8. Press → once and ↓ once from the first cell. Save `h15-grid-nav.png`. Pass when the selection is index 1, then index 9.
- [ ] Lane 9. Press ↵ in the ungranted build. Save `h15-permission.png`. Pass when the permission screen shows and ⌘↵ still copies.
- [ ] Lane 10. Type `flag`. Save `h15-flags.png`. Pass when at least 250 cells match.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Grid open to first frame (`emoji_first_frame_ms`), keystroke to grid drawn over about 3,800 entries, and idle footprint at trunk and head.
- [ ] Probe. Twenty grid opens and `perf keystroke --script scripts/verify/emoji-queries.txt` at the head, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk footprint first.
- [ ] Rule. First frame p95 ≤ 50 ms. Keystroke p95 ≤ 16 ms. Footprint ≤ trunk + 10 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 3, and 6 screenshots into `/tmp/helm-review/H15-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of searching and pasting emoji with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H15-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H12's branch after the verdict, patch-id unchanged.
- [ ] The root appends H15 to the base-branch stack and the operator lands it bottom-up.

## Search files with Spotlight (H16)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/Files/QueryEscaping.swift` and `Sources/HelmCore/Files/FileRanker.swift`.
- [ ] Create `Tests/HelmCoreTests/Files/QueryEscapingTests.swift` and `Tests/HelmCoreTests/Files/FileRankerTests.swift`.
- [ ] Create `App/Files/SpotlightQuery.swift`, `App/Files/SearchFilesScreen.swift`, and `App/Files/QuickLook.swift`.
- [ ] Create `scripts/proto/mdq.swift`, copied from `/tmp/helm-proto/mdq.swift`, and `scripts/verify/file-queries.txt`.
- [ ] Edit `App/Registry/AllCommands.swift`.

**Build.**

- [ ] `QueryEscaping` escapes `\`, `"`, `*`, and `?` in the user's text before it enters the `kMDItemFSName` predicate, because the query string is a trust boundary.
- [ ] `SpotlightQuery` runs one `MDQuery` at a time on a serial queue with `MDQuerySetMaxCount(200)`, scoped to the home folder and `/Applications`, stops it on the next keystroke, and logs `file_results_ms` and `mdquery.stop`.
- [ ] `FileRanker` reranks by FuzzyMatch on the name, then by last-used date.
- [ ] `SearchFilesScreen` shows recent files for an empty query and offers Open, Show in Finder, Open With…, Copy Path, Quick Look, and Move to Trash with confirmation.
- [ ] Search Files is a fallback command that receives the query.

**You see.**

- [ ] Search Files with `spec.md` lists `spec.md` with `~/Developer/lab/helm/docs` as its subtitle.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `QueryEscapingTests` covers quotes, backslashes, asterisks, question marks, and plain text. Run `scripts/test.sh`.
- [ ] `FileRankerTests` covers name match over path match and last-used ties. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. The lanes search for Helm's own repository files and never open, move, or trash a file.

- [ ] Lane 1. Regression lane against trunk. Run Search Files with `spec.md` at trunk and head. Trunk has no such command, so record that and gate the head. Save `h16-spec.png`. Pass when a row reads `spec.md` with `~/Developer/lab/helm/docs`.
- [ ] Lane 2. Open Search Files with an empty query. Save `h16-recent.png`. Pass when 1 to 50 rows show.
- [ ] Lane 3. Type `pac` and then `kage.json` with 10 ms between keys. Save `h16-cancel.log`. Pass when the log shows a stop for each superseded query and the rows match only `package.json`.
- [ ] Lane 4. Type `a"b`. Save `h16-quote.png`. Pass when Helm keeps running and the log shows the escaped predicate.
- [ ] Lane 5. Press ⌘↵ on `spec.md`. Save `h16-reveal.log`. Pass when Finder is frontmost with `spec.md` selected.
- [ ] Lane 6. Press ⇧⌘C on `spec.md`. Save `h16-copy-path.log`. Pass when `pb get` reads its full path.
- [ ] Lane 7. Press ⌘Y on `spec.md`, then Esc. Save `h16-quicklook.png` with the preview open. Pass when the Quick Look panel shows and then closes.
- [ ] Lane 8. Type `spec.md` in root search and choose the Search Files fallback. Save `h16-fallback.png`. Pass when Search Files opens with `spec.md` in its field.
- [ ] Lane 9. Read `file_results_ms` for the first query after launch. Save `h16-cold.log`. Pass when it is ≤ 2,000 ms.
- [ ] Lane 10. Type `plan`. Save `h16-rerank.png`. Pass when `plan.md` ranks above files whose path but not name matches.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keystroke to file results drawn (`file_results_ms`, warm p95 over 30), root keystroke echo while a query runs, and idle footprint at trunk and head.
- [ ] Probe. `perf keystroke --script scripts/verify/file-queries.txt` at the head after one warm-up query, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk keystroke p95 and footprint first.
- [ ] Rule. File results warm p95 ≤ 300 ms. Field echo p95 ≤ 16 ms while a query runs. Footprint ≤ trunk + 10 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 7, and 10 screenshots into `/tmp/helm-review/H16-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of searching files and Quick Look with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H16-review.mov`.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H16 to the base-branch stack and the operator lands it bottom-up.

## Turn Caps Lock into a Hyper key (H17)

**Depends on.** H15. The Hyper key needs only H12's Accessibility gate. It bases on H15 so that H19 gets `PasteService` and `EventTapThread` from one parent.

**Files.**

- [ ] Create `Sources/HelmCore/HyperKey/HyperState.swift`.
- [ ] Create `Tests/HelmCoreTests/HyperKey/HyperStateTests.swift`.
- [ ] Create `App/Input/EventTapThread.swift`, `App/HyperKey/KeyMapping.swift`, and `App/HyperKey/HyperKeyController.swift`.
- [ ] Create `App/Settings/HyperKeyPage.swift`.
- [ ] Edit `App/AppDelegate.swift`, `App/Launcher/ResultRowView.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] `HyperState` is a pure reducer over F18 down, F18 up, and other key events. It returns the flags to add and whether a quick press toggles Caps Lock.
- [ ] `EventTapThread` owns one thread and run loop for event taps and re-enables a tap after `kCGEventTapDisabledByTimeout`. H19 reuses it.
- [ ] `KeyMapping` sets and removes Helm's Caps Lock to F18 entry in `UserKeyMapping` on every keyboard service, keeping entries it did not add.
- [ ] `HyperKeyController` runs an active tap on `EventTapThread`, adds ⌃⌥⌘ (and ⇧ when set), swallows F18, toggles Caps Lock on a quick press, and logs `hyper_tap_us`.
- [ ] `AppDelegate` sets or removes the mapping at every launch to match `hyperKeyEnabled`, and removes it on quit.
- [ ] `ResultRowView` labels the Hyper combination "Hyper".
- [ ] `helmctl` gains `hid mapping` (reads `hidutil property --get UserKeyMapping`), `capslock`, and `tap listen`.

**You see.**

- [ ] With the Hyper key on, F18 held with J reaches apps as ⌃⌥⌘⇧J.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `HyperStateTests` covers hold plus key, Include Shift off, a quick press, a press with a key in between, and a key repeat. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. Every lane ends with `helmctl hid mapping` reading no Helm entry, because a left-over mapping breaks Caps Lock for the operator.

- [ ] Lane 1. Regression lane against trunk. Open Settings at trunk and head. Trunk has no Hyper Key page, so record that and gate the head after turning the Hyper key on. Save `h17-settings.png`. Pass when `helmctl hid mapping` shows `0x700000039` to `0x70000006D`.
- [ ] Lane 2. With `helmctl tap listen` running, post F18 down, J, and F18 up. Save `h17-flags.log`. Pass when the listener sees J with ⌃⌥⌘⇧ and sees no F18.
- [ ] Lane 3. Turn **Include Shift** off and repeat lane 2. Save `h17-no-shift.log`. Pass when the listener sees J with ⌃⌥⌘ only.
- [ ] Lane 4. Post a quick F18 press twice. Save `h17-capslock.log`. Pass when `helmctl capslock` reads on, then off.
- [ ] Lane 5. Give Search Emoji the hotkey ⌃⌥⌘⇧K, hide the panel, then post F18 with K. Save `h17-hotkey.png`. Pass when the emoji grid shows.
- [ ] Lane 6. Turn the Hyper key off. Save `h17-disable.log`. Pass when the mapping has no Helm entry.
- [ ] Lane 7. Turn it on and quit Helm. Save `h17-quit.log`. Pass when the mapping has no Helm entry.
- [ ] Lane 8. Turn it on, `kill -9` Helm, read the mapping, relaunch, then relaunch again with the setting off. Save `h17-crash.log`. Pass when the entry survives the kill, matches the setting after each launch, and is gone at the end.
- [ ] Lane 9. Select the Search Emoji row after lane 5. Save `h17-label.png`. Pass when its keycaps read "Hyper K".
- [ ] Lane 10. With the Hyper key on, type `abc` into TextEdit. Save `h17-plain-typing.log`. Pass when TextEdit receives `abc`.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Tap callback time (`hyper_tap_us`, p99 over 1,000 events), idle wakeups, and idle footprint at trunk and head.
- [ ] Probe. `helmctl type` of 1,000 characters into TextEdit with the Hyper key on at the head, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk wakeups and footprint first.
- [ ] Rule. Tap callback p99 ≤ 1,000 µs. Wakeups ≤ trunk + 0.1 per second. Footprint ≤ trunk + 2 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 5, and 9 screenshots into `/tmp/helm-review/H17-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of the Hyper key settings and a Hyper hotkey with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H17-review.mov`.
- [ ] Ask the operator to press the physical Caps Lock key with and without another key, because posted F18 events skip the HID mapping.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H15's branch after the verdict, patch-id unchanged.
- [ ] The root appends H17 to the base-branch stack and the operator lands it bottom-up.

## Keep clipboard history (H18)

**Depends on.** H15.

**Files.**

- [ ] Create `Sources/HelmCore/Clipboard/ClipboardEntry.swift`, `Sources/HelmCore/Clipboard/ClipboardClassifier.swift`, `Sources/HelmCore/Clipboard/ClipboardRepository.swift`, and `Sources/HelmCore/Clipboard/Retention.swift`.
- [ ] Create `Tests/HelmCoreTests/Clipboard/ClipboardClassifierTests.swift`, `Tests/HelmCoreTests/Clipboard/ClipboardRepositoryTests.swift`, and `Tests/HelmCoreTests/Clipboard/RetentionTests.swift`.
- [ ] Create `App/Clipboard/ClipboardWatcher.swift`, `App/Clipboard/ClipboardCapture.swift`, `App/Clipboard/ClipboardHistoryScreen.swift`, and `App/Clipboard/ClipboardDetailView.swift`.
- [ ] Create `App/Settings/ClipboardPage.swift`.
- [ ] Edit `App/Registry/AllCommands.swift`, `Sources/HelmCore/Storage/Migrations.swift`, and `scripts/verify/helmctl.swift`.

**Build.**

- [ ] First, build Helm Verify with a one-line read of `NSPasteboard.general.accessBehavior` at launch, copy text in TextEdit, and record what macOS 27 in `helm-vm` shows on Helm's first background read. Record the value, any alert, and a VM screenshot in Appendix A and in `docs/spec.md`.
- [ ] `ClipboardClassifier` picks the kind, applies the skip rules (concealed, transient, auto-generated, ignored apps, over 25 MB), and hashes the primary representation.
- [ ] `ClipboardRepository` stores entries and representations from migration `clipboard_v1`, moves a duplicate to the top, orders pinned entries first, and searches with FTS5.
- [ ] `Retention` deletes unpinned entries older than the setting at launch and every 24 hours. Delete All removes every unpinned entry.
- [ ] `ClipboardWatcher` reads `changeCount` every 500 ms on the main run loop and hands changes to `ClipboardCapture` off the main thread. Helm logs `clipboard_store_ms`.
- [ ] `ClipboardHistoryScreen` is a list with `ClipboardDetailView` (a SwiftUI leaf), the ⌘P type filter, and the actions in `docs/spec.md`. Paste goes through `PasteService`.
- [ ] `ClipboardPage` holds retention, ignored apps, and the current access behavior.
- [ ] `helmctl` gains `pb set --type <uti>`, `pb set-image`, `pb set-rtf`, and `seed clipboard`.

**You see.**

- [ ] Copying `alpha` in TextEdit puts `alpha` at the top of Clipboard History within 600 ms.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `ClipboardClassifierTests` covers each kind, each skip rule, and the 25 MB limit. Run `scripts/test.sh`.
- [ ] `ClipboardRepositoryTests` covers duplicates, copy count, pinned order, FTS search, and cascade delete of representations. Run `scripts/test.sh`.
- [ ] `RetentionTests` covers each retention choice, unlimited, pinned entries kept, and Delete All. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe.

- [ ] Lane 1. Regression lane against trunk. Run `helmctl pb set alpha`, then open Clipboard History at trunk and head. Trunk has no history, so record that and gate the head. Save `h18-history.png`. Pass when `alpha` is the top entry and `clipboard_store_ms` is ≤ 600.
- [ ] Lane 2. Run `helmctl pb set secret --type org.nspasteboard.ConcealedType`. Save `h18-concealed.log`. Pass when no entry is stored.
- [ ] Lane 3. Add TextEdit to ignored apps and copy text in TextEdit. Save `h18-ignored.log`. Pass when no entry is stored.
- [ ] Lane 4. Copy a PNG with `helmctl pb set-image`. Save `h18-image.png`. Pass when an image entry shows its size in the detail pane and its PNG file exists in the lane's data folder.
- [ ] Lane 5. Press ↵ on `alpha` with TextEdit as the previous app. Save `h18-paste.log`. Pass when TextEdit's text ends with `alpha` and the entry is first.
- [ ] Lane 6. Copy rich text with `helmctl pb set-rtf`, then press ⌥↵. Save `h18-plain.log`. Pass when Helm wrote only `public.utf8-plain-text` before the paste.
- [ ] Lane 7. Pin `alpha` with ⌘., seed 50 entries older than 1 day, and set retention to 1 day. Save `h18-pin.png`. Pass when `alpha` stays first and the seeded entries are gone after the purge.
- [ ] Lane 8. Press ⌘P and choose Images. Save `h18-filter.png`. Pass when only image entries show.
- [ ] Lane 9. Press ⌃⇧X and confirm. Save `h18-delete-all.png`. Pass when only pinned entries remain.
- [ ] Lane 10. Copy 2 MB of text, then search a word from its end. Save `h18-large.png`. Pass when the entry is stored and found.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Copy to stored (`clipboard_store_ms`, p95 over 30), keystroke in Clipboard History with 2,000 entries, and idle CPU, wakeups, and footprint at trunk and head.
- [ ] Probe. Thirty `pb set` calls and `helmctl seed clipboard --count 2000` with `perf keystroke` at the head, then `perf idle --seconds 120` at trunk and head, interleaved.
- [ ] Baseline. Record trunk CPU, wakeups, and footprint first.
- [ ] Rule. Store p95 ≤ 600 ms. Keystroke p95 ≤ 16 ms. CPU ≤ 0.1%. Wakeups ≤ trunk + 2.5 per second. Footprint with 2,000 entries ≤ trunk + 15 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 4, and 7 screenshots into `/tmp/helm-review/H18-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of copying, searching, pinning, and pasting with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H18-review.mov`.
- [ ] Show the operator the pasteboard privacy result from the first Build box.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H15's branch after the verdict, patch-id unchanged.
- [ ] The root appends H18 to the base-branch stack and the operator lands it bottom-up.

## Expand snippets as you type (H19)

**Depends on.** H17. Snippets need `EventTapThread` from H17 and `PasteService` from H15, and H17's branch carries both.

**Files.**

- [ ] Create `Sources/HelmCore/Snippets/Snippet.swift`, `Sources/HelmCore/Snippets/SnippetsRepository.swift`, `Sources/HelmCore/Snippets/KeywordBuffer.swift`, and `Sources/HelmCore/Snippets/SnippetExpander.swift`.
- [ ] Create `Tests/HelmCoreTests/Snippets/KeywordBufferTests.swift`, `Tests/HelmCoreTests/Snippets/SnippetExpanderTests.swift`, and `Tests/HelmCoreTests/Snippets/SnippetsRepositoryTests.swift`.
- [ ] Create `App/Snippets/SnippetHighlighter.swift`. Add `tree-sitter/swift-tree-sitter` (0.25.0) and the eight grammars in `project.yml`, pinned: tree-sitter-json 0.24.8, tree-sitter-bash 0.25.1, alex-pinkus/tree-sitter-swift `0.7.4-with-generated-files`, tree-sitter-javascript 0.25.0, tree-sitter-typescript 0.23.2, tree-sitter-python 0.25.0, DerekStride/tree-sitter-sql at gh-pages commit `2d08852` (its tags lack the generated parser), and tree-sitter-html 0.23.2. The JavaScript and Python manifests add `src/scanner.c` only when the build's working directory is the grammar's own folder, so as dependencies they fail to link; check this in the Xcode build, and if it fails, wrap the pinned sources in a local `Packages/Grammars` package that lists `parser.c` and `scanner.c`. The repo keeps only the pins (`Packages/Grammars/grammars.pins`, with each archive's sha256); `scripts/fetch-grammars.sh` fetches the sources into git-ignored folders, and `scripts/test.sh` and XcodeGen's `preGenCommand` run it.
- [ ] Create `App/Snippets/KeywordMonitor.swift`, `App/Snippets/SnippetCommands.swift`, and `App/Snippets/SearchSnippetsScreen.swift`.
- [ ] Create `App/Settings/SnippetsPage.swift`.
- [ ] Edit `App/Paste/PasteService.swift`, `App/Registry/AllCommands.swift`, and `Sources/HelmCore/Storage/Migrations.swift`.

**Build.**

- [ ] `KeywordBuffer` keeps the last 64 typed characters, clears on a click, an arrow, a ⌘ combination, or an app switch, and reports a keyword at the buffer's end.
- [ ] `SnippetExpander` fills `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, `{uuid}`, and `{cursor}` through `PlaceholderResolver`, and returns the caret offset for `{cursor}`.
- [ ] `SnippetsRepository` stores snippets from migration `snippets_v1` with unique keywords.
- [ ] `KeywordMonitor` is a listen-only key-down tap on `EventTapThread` that skips events while Helm's panel is key, posts one Backspace per keyword character, pastes the expansion, and logs `snippet_expand_ms` and `keyword_tap_us`.
- [ ] `PasteService` gains a restore option that puts the previous pasteboard contents back 300 ms after the paste and marks its own write with `org.nspasteboard.TransientType`.
- [ ] `SnippetExpander` also returns the ranges of the placeholders in a snippet's text, without filling them.
- [ ] `SnippetLanguage` in HelmCore is an enum of the nine values in the `snippets.language` CHECK, stored by `SnippetsRepository`.
- [ ] `SnippetHighlighter` takes the text and its `SnippetLanguage`. For Plain Text it only colors placeholders. Otherwise it parses with that language's tree-sitter grammar, maps `highlights.scm` captures (keyword, string, number, comment, type, function, property) to system colors, then lays the accent color over `SnippetExpander`'s placeholder ranges. It loads a grammar and compiles its query on first use per language, because loading all eight costs about 29 MB. It logs `snippet_highlight_ms`.
- [ ] `SnippetCommands` registers Create Snippet and Search Snippets, adds the **Language** dropdown to the form, and colors the **Snippet** field and the detail pane through `SnippetHighlighter`. Changing **Language** recolors the field at once. `SnippetsPage` holds **Expand Keywords** and shows missing permissions.

**You see.**

- [ ] With snippet `;sig` set to `Best, Aljan`, typing `;sig` in TextEdit leaves `Best, Aljan` in its place.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `KeywordBufferTests` covers a match, each clear trigger, overlapping keywords, and the 64-character limit. Run `scripts/test.sh`.
- [ ] `SnippetExpanderTests` covers every placeholder and the `{cursor}` offset. Run `scripts/test.sh`.
- [ ] `SnippetsRepositoryTests` covers unique keywords, the 65,536-character limit, keyword validation, and the language surviving a write and a read. Run `scripts/test.sh`.
- [ ] `SnippetExpanderTests` also covers placeholder ranges: none, several, one inside a JSON string, and an unknown `{name}` that is not a placeholder. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Eleven lanes on `session model` at the PR head, per the boot recipe. Lanes type only into the scratch TextEdit document.

- [ ] Lane 1. Regression lane against trunk. Create `;sig` set to `Best, Aljan` at the head, then type `;sig` into TextEdit at trunk and head. Trunk has no snippets, so record that `;sig` stays and gate the head. Save `h19-expand.png` of the TextEdit window. Pass when the head's text ends with `Best, Aljan` and not with `;sig`.
- [ ] Lane 2. Expand a snippet `Today {date}, clip {clipboard}` with the pasteboard set to `beta`. Save `h19-placeholders.log`. Pass when the text has today's date and `beta`.
- [ ] Lane 3. Expand `Hi {cursor}!`. Save `h19-cursor.log`. Pass when TextEdit's caret sits before `!`.
- [ ] Lane 4. Set the pasteboard to `keep`, expand `;sig`, and wait 500 ms. Save `h19-restore.log`. Pass when `pb get` reads `keep`.
- [ ] Lane 5. Type `;si`, click in the document, then type `g`. Save `h19-buffer-reset.log`. Pass when no expansion happens.
- [ ] Lane 6. Turn **Expand Keywords** off and type `;sig`. Save `h19-off.log`. Pass when `;sig` stays.
- [ ] Lane 7. Open Search Snippets and press ↵ on `;sig`. Save `h19-search.png` before ↵. Pass when TextEdit's text ends with `Best, Aljan`.
- [ ] Lane 8. Save a snippet with keyword `my sig`. Save `h19-keyword-invalid.png`. Pass when the form shows a keyword error.
- [ ] Lane 9. Type `;sig` in Helm's own search field. Save `h19-own-field.png`. Pass when the field reads `;sig`.
- [ ] Lane 10. Open the Snippets page in the ungranted build. Save `h19-permission.png`. Pass when it names Input Monitoring and Accessibility as missing.
- [ ] Lane 11. Create a snippet `{"name": "{clipboard}", "count": 3}` with **Language** JSON and a snippet `Hi {date}` with Plain Text, then open Search Snippets on each. Save `h19-highlight-json.png` and `h19-highlight-prose.png`. Pass when the JSON pane is monospaced with colored keys, strings, and numbers and an accent `{clipboard}`, the prose pane is plain apart from an accent `{date}`, and pasting the JSON snippet gives plain text.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Keyword to expanded text (`snippet_expand_ms`, p95 over 20), tap callback time (`keyword_tap_us`, p99), dropped characters while typing, idle CPU at trunk and head, and `snippet_highlight_ms` (p95 over 20 highlights of a 65,536-character JSON snippet).
- [ ] Probe. Twenty expansions and `helmctl type --into com.apple.TextEdit` of 200 characters at the head, then `perf idle` at trunk and head, interleaved.
- [ ] Baseline. Record trunk CPU and footprint first.
- [ ] Rule. Expansion p95 ≤ 150 ms. Tap callback p99 ≤ 1,000 µs. Zero dropped characters. Highlight p95 ≤ 16 ms. CPU ≤ 0.1%. Idle footprint ≤ trunk + 3 MB; footprint after showing the JSON snippet ≤ trunk + 15 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 7, and 10 screenshots into `/tmp/helm-review/H19-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of creating a snippet and expanding it in TextEdit with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H19-review.mov`.
- [ ] Ask the operator to type a snippet keyword in one of his own apps with the Azerbaijani input source on.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H17's branch after the verdict, patch-id unchanged.
- [ ] The root appends H19 to the base-branch stack and the operator lands it bottom-up.

## Chat with AI from the launcher (H20)

**Depends on.** H07.

**Files.**

- [ ] Create `Sources/HelmCore/AI/ChatRepository.swift` and `Sources/HelmCore/AI/StreamParser.swift`.
- [ ] Create `Tests/HelmCoreTests/AI/StreamParserTests.swift`, `Tests/HelmCoreTests/AI/Fixtures/`, and `Tests/HelmCoreTests/AI/ChatRepositoryTests.swift`.
- [ ] Create `Sources/HelmCore/AI/ChatProvider.swift` and `Tests/HelmCoreTests/AI/ClaudeCodeParserTests.swift`.
- [ ] Create `App/AI/AIChatWindowController.swift`, `App/AI/ChatTranscriptView.swift`, `App/AI/ProviderClient.swift`, `App/AI/ClaudeCodeProvider.swift`, `App/AI/KeychainStore.swift`, and `App/AI/AICommands.swift`.
- [ ] Create `scripts/verify/claude-stub.sh`.
- [ ] Create `App/Settings/AIPage.swift` and `scripts/verify/ai-stub.swift`.
- [ ] Edit `App/Launcher/PanelController.swift`, `App/Launcher/SearchHeader.swift`, `App/Registry/AllCommands.swift`, and `Sources/HelmCore/Storage/Migrations.swift`.

**Build.**

- [ ] `ChatProvider` is the one protocol every provider kind implements. It streams text deltas, tool-use rows, a finish event, and error events.
- [ ] `StreamParser` parses Anthropic Messages SSE and OpenAI-compatible chat-completion SSE into `ChatProvider` events.
- [ ] `ClaudeCodeProvider` runs the `claude` CLI in print mode with streaming JSON output, keeps the CLI session id per chat and resumes it, runs in the chat's working folder, and maps tool-use events to collapsed rows. Confirm the flags with `claude --help` and record them in the PR. `HELM_CLAUDE_BIN` points it at `scripts/verify/claude-stub.sh` in verify runs.
- [ ] `ChatRepository` stores chats and messages from migration `ai_v1`.
- [ ] `ProviderClient` streams one reply, retries once with a warning toast, then fails with a toast naming the status code and the provider. `HELM_AI_BASE_URL` points it at the stub in verify runs.
- [ ] `KeychainStore` keeps the API key under service `<bundle identifier>` and account `ai`. No code path logs it.
- [ ] `AIChatWindowController` owns the one AI Chat window, takes a `.regular` policy token while open, and renders Markdown with `AttributedString(markdown:)`. Everything opens inside it (2026-11-19 rebuild): an `NSSplitViewController` with the sidebar (Search chats, Recent, Archive), the chat with its "Ask anything…" input bar, and the Chat Settings inspector (model, Claude Code folder, Additional Instructions); the model picker popover; and the launcher's action list for ⌘K. Migration `ai_v3` adds each chat's instructions and archive flag.
- [ ] `PanelController` opens AI Chat with the query on Tab when the query is not empty. `SearchHeader` shows "Quick AI ⇥" then. `AICommands` registers AI Chat and the Ask AI fallback.

**You see.**

- [ ] Typing `hello` and pressing Tab opens AI Chat with `hello` sent and the reply streaming in.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] `StreamParserTests` covers split chunks, multi-byte characters across chunks, a finish event, and an error event, from recorded fixtures. Run `scripts/test.sh`.
- [ ] `ChatRepositoryTests` covers create, append, ordering, and cascade delete. Run `scripts/test.sh`.
- [ ] `ClaudeCodeParserTests` covers recorded `claude` stream-JSON fixtures, a session id capture, a tool-use event, and a non-zero exit. Run `scripts/test.sh`.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `session model` at the PR head, per the boot recipe. Lanes talk only to `scripts/verify/ai-stub.swift` on 127.0.0.1, so no lane spends money.

- [ ] Lane 1. Regression lane against trunk. Type `hello` and press Tab at trunk and head. Trunk has no Quick AI, so record that and gate the head. Save `h20-quick-ai.png`. Pass when the AI Chat window shows `hello` and the stub's full reply.
- [ ] Lane 2. Have the stub send its reply in 10 chunks 100 ms apart. Save `h20-streaming.log`. Pass when the transcript text grows at least 3 times before the finish event.
- [ ] Lane 3. Type a line, press ⇧↵, type a second line, press ↵. Save `h20-multiline.png`. Pass when one message with two lines was sent.
- [ ] Lane 4. Press ⌘N and send a message. Save `h20-new-chat.png`. Pass when the chat list shows two chats.
- [ ] Lane 5. Quit and relaunch with the same data folder. Save `h20-persist.png`. Pass when both chats and their messages show.
- [ ] Lane 6. Type `what is helm` and choose the Ask AI fallback. Save `h20-ask-ai.png`. Pass when AI Chat opens with that message.
- [ ] Lane 7. Have the stub return HTTP 500 twice. Save `h20-error.png`. Pass when a warning toast shows, then a failure toast that names 500 and the provider.
- [ ] Lane 8. Store the stub key, run lanes 1 to 7, then search the log for it. Save `h20-key.log`. Pass when `log show` has no match and `security find-generic-password -s com.aljan.helm.verify -a ai` finds the item.
- [ ] Lane 9. Pick the Claude Code model, send two messages in one chat against `claude-stub.sh`. Save `h20-claude-code.log`. Pass when the second stub call receives the session id from the first, and a tool-use row shows collapsed.
- [ ] Lane 10. Open AI Chat, then close it. Save `h20-policy.log`. Pass when the policy reads `regular` while open and `accessory` after.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Stub first chunk to first text drawn (`ai_first_token_ms`), Tab to chat window visible, and idle footprint with the window closed at trunk and head.
- [ ] Probe. Twenty Quick AI runs against the stub at the head, then `perf idle` at trunk and head, interleaved, after one open and close at the head.
- [ ] Baseline. Record trunk footprint first.
- [ ] Rule. First text p95 ≤ 50 ms after the stub sends. Window p95 ≤ 300 ms. Footprint with the window closed ≤ trunk + 5 MB. A value above any limit fails.

**Review gate.** The operator reviews before merge.

- [ ] Copy lane 1, 4, and 7 screenshots into `/tmp/helm-review/H20-review-<slug>.png`.
- [ ] Inside `helm-vm`, record a 30 to 60 second video of Quick AI and a streamed reply with `screencapture -v -V 45`. Save it as `/tmp/helm-review/H20-review.mov`.
- [ ] With the operator's OK, send one real message through the Claude Code provider and one through each provider he has configured a key for, because those calls cost money or quota.
- [ ] Post the screenshot and video paths in chat. Stop at merge-ready. Wait for the operator's click.

**Merge.**

- [ ] Root's clean verdict at the exact head SHA.
- [ ] Bugbot triage done, or `Skipped in Claude Code: Bugbot triage. Helm's repository has no Bugbot check.` recorded in the PR body.
- [ ] Rebased onto H07's branch after the verdict, patch-id unchanged.
- [ ] The root appends H20 to the base-branch stack and the operator lands it bottom-up.

## Close the program

- [ ] Every box above is checked with its evidence.
- [ ] Reply to the operator with the report the execution playbook names. For autopilot-stack, that is each PR with its verdict, in place of what merged.

## Appendix A. Prototype evidence

These questions were settled before the plan. None has a branch or SHA, because the probes are scratch scripts outside any repository.

- **Spotlight query API.** `/tmp/helm-proto/mdq.swift` on 2026-11-17, macOS 27.2.1, M4 Pro. `MDQuery` with `MDQuerySetMaxCount(200)`, synchronous and warm, took 13 to 35 ms for 1 or 2 letter queries and 100 to 250 ms for "read" and "package.json". The first cold run took 1.6 s. `NSMetadataQuery` worked on 27.2.1 but took 5.1 s for "re" and has no maximum count. The "zero results on 26.5" report did not reproduce. Decision is `MDQuery`, async, cancelled on each keystroke, in Search Files only. H16 copies the script into `scripts/proto/`.
- **Pasteboard access.** `/tmp/helm-proto/pb.swift` read `NSPasteboard.accessBehavior` as `alwaysAllow` (2) for the terminal.
- **Helm's background pasteboard read (H18).** On 2026-11-18 in `helm-vm` (macOS 27.2), Helm Verify at `6ee6692` logged `clipboard.access_behavior=2` (`alwaysAllow`) at launch. Copying text in TextEdit stored it within 8 ms of the poll, and macOS showed no alert or prompt: the window list held no alert window, and the whole-screen capture `/tmp/helm-verify-evidence/h18/h18-access-first-read.png` shows none.
- **Launcher window behavior.** Measured on 2026-11-17 with `CGEvent` and `CGWindowListCopyWindowInfo` on three screens. The panel never activates its app. It opens on the screen under the pointer, centered on `screen.frame`, with the top gap `0.27 × (height − 475)` (137 points on 1512 by 982, 163 on 1920 by 1080). The hotkey toggles it. Esc clears text first and hides second. Another app activating hides it. ⌘K is a 350-wide child window at layer 8, anchored 8 points inside the bottom-right corner. Results are in the focus and screens notes in `/Users/aljan/Developer/lab/launcher-research/`.

These stay unproven, and the PR named settles each one:

- Whether the `PanelSurface` tint meets a light-mode target, which has no sample yet.
- The ⌘K search field position and the HUD position and duration (H03, first Build box).
- What Carbon does when Helm and another app both register ⌥Space (Aljan frees ⌥Space for daily use; verify runs avoid it with `ctrl+opt+cmd+f19`).
- Whether `NSColorSampler` needs a Screen Recording grant (H08 lane 8).
- Each system command mechanism on 27.2.1 (H09 lanes and the operator's manual runs).
- The FuzzyMatch mode and minimum score (H02 fixture).
- The 0.46 top-gap rule on screens shorter than 855 points (H01 unit test only; no such screen is attached).
- The physical Caps Lock remap (H17 review gate).
- Behavior over full-screen apps (excluded until the operator gives an explicit OK).

## Appendix B. Alternatives rejected

- **SwiftUI `List` for results.** Selection, key handling, and per-keystroke replacement are where SwiftUI fails in a nonactivating panel. `NSTableView` with known row heights wins.
- **A WebView UI.** A WebView launcher uses 350 to 450 MB. Helm targets 100 MB.
- **A Rust core.** Swift FuzzyMatch ranks 1,000 items in under 1 ms, and file search uses Spotlight.
- **`NSMetadataQuery`.** No maximum count, and 5.1 s for a 2-letter query.
- **Helm's own file index.** Weeks of FSEvents, exclusion, and Full Disk Access work for a feature Aljan uses at medium frequency.
- **The KeyboardShortcuts package.** It stores hotkeys in `UserDefaults`, which verify runs cannot isolate with `HELM_DATA_DIR`, and its recorder does not match Helm's design. Carbon `RegisterEventHotKey` is about 100 lines.
- **Linking the standalone notes app as a path dependency.** The folder has no commits, its window code is in its app target, and two apps would mean two menu bar items. See the spec's Floating notes section.
- **SwiftData.** Reference-type models and main-actor defaults fight a background clipboard writer. GRDB is already in the standalone notes app.
- **`NSExpression` for the calculator.** It raises Objective-C exceptions on bad input.
- **An active tap for snippets.** A stalled Helm would block all typing. The listen-only tap cannot.
- **One flat stack of 21 PRs.** It would invent dependencies between unrelated features and serialize their owners. The graph keeps only real dependencies.
- **Quicklinks as a feature outside the core.** Snippets would then need two parents, quicklinks for forms and placeholders and emoji for `PasteService`. Moving quicklinks into the core stack gives every feature one parent.
- **A shared Accessibility and paste PR in the core.** `PasteService` would ship with no caller until emoji. The first feature that needs each piece builds it.
- **Ad-hoc signing.** macOS drops Accessibility grants on every rebuild.
- **Driving Helm by launching its binary from the terminal.** The terminal would become the responsible process and mask Helm's permission bugs. Lanes use `open -n --env`.

## Appendix C. Risks

- **Real key events (H00 to H20).** The standalone notes app's `CLAUDE.md` records that driving an app on 2026-10-12 typed into other apps, and on 2026-11-17 a ⌘K meant for another app reached Finder. Lanes therefore run in `helm-vm`. Only multi-screen lanes run on Aljan's Mac, with his OK, the driver lock, and the frontmost-window check in `helmctl`.
- **VM differs from a real Mac (all PRs).** The VM has one display, may draw Liquid Glass and vibrancy more weakly (seen in the aside projects), and runs slower. Owners judge behavior, layout, sizes, and text in the VM. Aljan judges material and glass on his Mac at the review gate. Perf budgets are measured in the VM; a budget that fails only in the VM is re-measured once on Aljan's Mac with his OK before it blocks.
- **VM permission grants (H00).** If granting Accessibility to `com.aljan.helm.verify` in the VM cannot be scripted the way `mac-test-base` did for `sshd`, the H00 owner stops and reports, because H12 to H19 depend on it.
- **No control skill for native macOS (H00, H01).** `helmctl` is the substitute. A wrong reading in `helmctl` would pass a broken lane, so H00 and H01 unit-test its JSON parsing and owners spot-check one lane by screenshot.
- **Serial lanes (all PRs).** Ten lanes per PR run one at a time, and H01 lane 9 waits 95 s. A full swarm takes about 30 to 60 minutes. The tick prompt's stuck rule uses that runtime.
- **Screenshots and video (all review gates).** They are taken inside `helm-vm` and need no OK.
- **Permission grants (H12 to H19).** Grants follow the signing identity and the bundle identifier. The operator grants `com.aljan.helm.verify` once. `com.aljan.helm.verify-noperm` must stay ungranted.
- **Another app holds ⌥Space (H01).** Verify runs use `ctrl+opt+cmd+f19`. The daily Helm takes ⌥Space after Aljan frees it.
- **Left-over Caps Lock mapping (H17).** A crash leaves Caps Lock as F18 until Helm relaunches. Every H17 lane ends by reading the mapping, and teardown removes Helm's entry.
- **Pasteboard privacy (H18).** If macOS alerts on each background read, the clipboard design changes. H18 measures this first.
- **Private API (H09).** `SACLockScreenImmediate` can disappear in a macOS update. Lock Screen then fails with a toast, not a crash.
- **Destructive system commands (H09).** Lanes never confirm them. The operator runs them by hand.
- **Shared system state (H04, H09, H18, H19).** Lanes flip appearance and mute and write the pasteboard. Teardown restores each one. Another clipboard manager on the Mac records test strings during H18 and H19.
- **Absorbed notes code (H10).** Helm's notes code and the standalone notes app can drift, and two apps writing one notes database would corrupt the in-memory state. The standalone app is retired, and Helm uses its own empty `notes.sqlite`.
- **Spotlight predicate injection (H16).** User text enters a query string. `QueryEscaping` is the guard, with unit tests.
- **AI cost (H20).** Lanes use the local stub. One real call happens only with the operator's OK.
- **Carbon, Accessibility, and event tap callbacks under Swift 6 (H01, H12, H17, H19).** C callbacks arrive off the main actor. Owners hop to the main actor explicitly, and strict concurrency checking stays on.
- **FuzzyMatch is young (H02).** First release in February 2026, one company. The owner checks advisories before adding it, and the matcher sits behind `Matcher` so a swap touches one file.
- **No CI (all PRs).** `scripts/check.sh` at the head is the gate. A PR whose check was not run at its exact head is not green.
- **Sibling conflicts (features).** Siblings each add one line to `AllCommands.swift` and `Migrations.swift`. Restacking resolves these as trivial conflicts, and migration ids never collide because they are named by feature.
- **Full-screen apps (H01).** Untested until the operator gives an explicit OK.

## Appendix D. Links and reading list

Read before editing:

- `docs/spec.md`, the product spec.
- The main-window notes in `/Users/aljan/Developer/lab/launcher-research/` for tokens, ranking, and ⌘K.
- The focus and screens notes in the same folder for focus, screens, hide rules, and the live results.
- `/Users/aljan/Developer/lab/launcher-research/stack.md` and `fuzzy-search.md` for the stack choices.
- `/Users/aljan/Developer/lab/launcher-research/community.md` for builder pitfalls (IME, Spaces, clipboard privacy, idle leaks).
- The public-docs notes in the same folder for documented feature behavior.
- `/Users/aljan/Developer/lab/launcher-research/named-projects.md` (Tinycast's architecture and ranker) and `other-launchers.md` (panel and clipboard patterns).
- The standalone notes app's Swift package for H10. It is the one folder under `/Users/aljan/Developer/lab/`, other than Helm, that has a `Package.swift` and a `Sources/*UI` folder (`ls -d /Users/aljan/Developer/lab/*/Sources/*UI`). The Tauri notes folder next to it is not it.
- `/tmp/helm-proto/` for the driver method and the prototypes.

Run `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/how/SKILL.md` before H01, H02, H12, H17, H18, and H19, because each crosses several functions with a new design. Run `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/interrogate/SKILL.md` on the H02 ranker, the H17 key mapping lifecycle, and the H19 expansion path.

The decision trail is `.audit/helm-v1.tsv` in the repository, kept out of git, per `/Users/aljan/.claude/plugins/cache/cursor-plugins/pstack/0.15.36/skills/show-me-your-work/SKILL.md`.
