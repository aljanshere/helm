import AppKit
import ErrorReports
import HelmCore
import Testing

struct SystemCommandTests {
    @Test func tableHoldsTheSpecTitlesInOrder() {
        #expect(SystemCommand.table.map(\.title) == [
            "Lock Screen", "Sleep", "Sleep Displays", "Restart", "Shut Down", "Log Out", "Start Screen Saver",
            "Empty Trash", "Toggle System Appearance", "Toggle Mute", "Open Trash", "Play / Pause", "Next Track",
            "Previous Track", "Turn Volume Up", "Turn Volume Down", "Set Volume", "Set Volume to 0%",
            "Set Volume to 25%", "Set Volume to 50%", "Set Volume to 75%", "Set Volume to 100%",
            "Hide All Apps Except Frontmost", "Unhide All Hidden Apps", "Quit All Apps",
            "Quit All Apps Except Frontmost", "Restart Frontmost App", "Show Desktop", "Toggle Hidden Files",
            "Toggle Stage Manager", "Eject All Disks"
        ])
    }

    @Test func idsAreUniqueAndRegisterWithoutClash() {
        let ids = SystemCommand.table.map(\.id)
        #expect(Set(ids).count == 31)
        #expect(CommandRegistry(tables: [SystemCommand.table]).commands.count == 31)
    }

    @Test func setVolumeAloneTakesOneRequiredArgumentAndHasNoFixedMechanism() {
        let withArguments = SystemCommand.allCases.filter { !$0.command.arguments.isEmpty }
        #expect(withArguments == [.setVolume])
        #expect(SystemCommand.setVolume.command.arguments.map(\.name) == ["Volume (0-100)"])
        #expect(SystemCommand.setVolume.command.arguments.first?.isRequired == true)
        #expect(RootItem(command: SystemCommand.setVolume.command).takesQuery)
        #expect(SystemCommand.allCases.filter { $0.mechanism == nil } == [.setVolume])
    }

    @Test(arguments: [
        ("50", 50), (" 42.6 ", 43), ("0", 0), ("100%", 100), ("75 %", 75), ("250", 100), ("12.5", 13),
        ("99999999999999999999", 100), ("99999999999999999999.5%", 100)
    ])
    func setVolumeParsesATypedNumber(typed: String, percent: Int) {
        #expect(SystemCommand.setVolume(typed: typed) == .volume(.set(percent)))
    }

    @Test(arguments: [
        "", "abc", "-5", "mute", "1e2", "5.", ".5", "50%%", "inf", "nan", String(repeating: "9", count: 400)
    ])
    func setVolumeRejectsTextThatIsNoVolume(typed: String) {
        #expect(SystemCommand.setVolume(typed: typed) == nil)
    }

    @Test func fixedVolumeCommandsSetTheirPercent() {
        let fixed = [SystemCommand.setVolume0, .setVolume25, .setVolume50, .setVolume75, .setVolume100]
        #expect(fixed.map(\.mechanism) == [0, 25, 50, 75, 100].map { .volume(.set($0)) })
        #expect(fixed.map(\.rawValue) == ["set-volume-0", "set-volume-25", "set-volume-50", "set-volume-75",
                                          "set-volume-100"])
    }

    @Test(arguments: [
        (0.5, SystemCommand.VolumeChange.stepUp, 0.55), (0.5, .stepDown, 0.45), (0.97, .stepUp, 1),
        (0.03, .stepDown, 0), (1, .stepUp, 1), (0, .stepDown, 0), (0.3, .set(80), 0.8)
    ])
    func volumeStepsMoveFivePointsWithinRange(volume: Double, change: SystemCommand.VolumeChange, expected: Double) {
        #expect(abs(change.applied(to: volume) - expected) < 1e-9)
    }

    @Test func volumeAndHiddenFilesHUDsMatchTheirState() {
        #expect(SystemCommand.volumeHUD(0.55) == "Volume set to 55%")
        #expect(SystemCommand.volumeHUD(0.4249) == "Volume set to 42%")
        #expect(SystemCommand.hiddenFilesHUD(shown: true) == "Hidden files shown")
        #expect(SystemCommand.hiddenFilesHUD(shown: false) == "Hidden files hidden")
        #expect(SystemCommand.nextTrack.successHUD == "Playing next track")
        #expect(SystemCommand.previousTrack.successHUD == "Playing previous track")
        #expect(SystemCommand.ejectAllDisks.successHUD == "Disks ejected")
    }

    @Test func mediaCommandsPostTheirKey() {
        #expect(SystemCommand.playPause.mechanism == .mediaKey(.playPause))
        #expect(SystemCommand.nextTrack.mechanism == .mediaKey(.nextTrack))
        #expect(SystemCommand.previousTrack.mechanism == .mediaKey(.previousTrack))
    }

    private static let apps: [(pid: Int32, bundleID: String?)] = [
        (1, "com.aljan.helm"), (2, "com.apple.finder"), (3, "com.apple.TextEdit"), (4, "com.apple.Preview"), (5, nil)
    ]

    @Test(arguments: [
        (SystemCommand.AppGroupAction.quitAll, [3, 4, 5]),
        (.quitAllExceptFrontmost, [4, 5]),
        (.hideAllExceptFrontmost, [2, 4, 5]),
        (.unhideAll, [2, 3, 4, 5]),
        (.restartFrontmost, [3])
    ])
    func appGroupActionsNeverTouchHelmAndQuitsSpareFinder(action: SystemCommand.AppGroupAction, pids: [Int32]) {
        #expect(action.targets(among: Self.apps, frontmost: 3, helm: 1) == pids)
    }

    @Test func restartFrontmostRestartsNothingWhenHelmIsInFront() {
        #expect(SystemCommand.AppGroupAction.restartFrontmost.targets(among: Self.apps, frontmost: 1, helm: 1).isEmpty)
    }

    @Test func appGroupCommandsRunTheirAction() {
        #expect(SystemCommand.hideAllAppsExceptFrontmost.mechanism == .apps(.hideAllExceptFrontmost))
        #expect(SystemCommand.unhideAllHiddenApps.mechanism == .apps(.unhideAll))
        #expect(SystemCommand.quitAllApps.mechanism == .apps(.quitAll))
        #expect(SystemCommand.quitAllAppsExceptFrontmost.mechanism == .apps(.quitAllExceptFrontmost))
        #expect(SystemCommand.restartFrontmostApp.mechanism == .apps(.restartFrontmost))
    }

    @Test func desktopAndDiskCommandsRunTheirMechanism() {
        #expect(SystemCommand.openTrash.mechanism
            == .open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")))
        #expect(SystemCommand.showDesktop.mechanism == .process(
            executable: URL(fileURLWithPath: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control"),
            arguments: ["1"]
        ))
        #expect(SystemCommand.toggleHiddenFiles.mechanism == .toggleHiddenFiles)
        #expect(SystemCommand.toggleStageManager.mechanism == .toggleStageManager)
        #expect(SystemCommand.ejectAllDisks.mechanism == .ejectAllDisks)
        #expect(SystemCommand.turnVolumeUp.mechanism == .volume(.stepUp))
        #expect(SystemCommand.turnVolumeDown.mechanism == .volume(.stepDown))
    }

    @Test(arguments: SystemCommand.allCases)
    func eachSymbolExists(command: SystemCommand) {
        #expect(NSImage(systemSymbolName: command.symbol, accessibilityDescription: nil) != nil)
    }

    @Test(arguments: SystemCommand.allCases)
    func idRoundTripsToTheSameCommand(command: SystemCommand) {
        #expect(SystemCommand(command.id) == command)
    }

    @Test func idsOutsideTheTableMatchNoCommand() {
        #expect(SystemCommand(CommandID("helm.create-quicklink")) == nil)
        #expect(SystemCommand(CommandID("misc.lock-screen")) == nil)
    }

    @Test func onlyPowerEmptyTrashAndQuitAllNeedConfirmation() {
        let confirmed = Set(SystemCommand.allCases.filter(\.needsConfirmation))
        #expect(confirmed == [.restart, .shutDown, .logOut, .emptyTrash, .quitAllApps, .quitAllAppsExceptFrontmost])
    }

    @Test(arguments: [
        SystemCommand.restart, .shutDown, .logOut, .emptyTrash, .quitAllApps, .quitAllAppsExceptFrontmost
    ])
    func eachConfirmedCommandAsksAQuestion(command: SystemCommand) {
        #expect(command.confirmationMessage?.hasPrefix("Are you sure you want to") == true)
    }

    @Test func aFailingOsascriptKeepsTheAppThatFailedInItsError() async {
        let stderr = "0:47: execution error: System Events got an error: Not authorized. (-1743)"
        let error = await #expect(throws: SystemCommandError.self) {
            try await ChildProcess.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "echo '\(stderr)' >&2; exit 1"])
        }
        #expect(error?.errorDescription == "System Events got an error: Not authorized. (-1743)")
        #expect(error.map { ReportedError($0).value } == "processFailed status=1")
    }

    @Test func aFailureReportsItsReasonAndNoText() {
        let error = SystemCommandError("The Output Device Has No Mute Control", reason: .noMuteControl)
        #expect(ReportedError(error) == ReportedError(type: "HelmCore.SystemCommandError", value: "noMuteControl"))
    }

    /// The same template as the runner's failure line.
    @Test(arguments: SystemCommandError.Reason.allCases)
    func eachReasonReachesTheReportAsItsCode(reason: SystemCommandError.Reason) {
        let error = SystemCommandError("Could not eject Secret Disk: in use", reason: reason, status: -47)
        let message: ReportMessage = "system_command.failed id=\(code: SystemCommand.ejectAllDisks): \(error)"
        let reported = ReportedError(type: "HelmCore.SystemCommandError", value: "\(reason.rawValue) status=-47")
        #expect(message.errors == [reported])
        #expect(!message.reported.contains("Secret"))
    }

    @Test func aPartialEjectReportsCountsAndNoDiskName() {
        let error = SystemCommandError(
            "Could not eject Secret Disk: in use", reason: .ejectFailed, status: -47, count: (failed: 1, of: 3)
        )
        #expect(ReportedError(error).value == "ejectFailed status=-47 failed=1 of=3")
        let withoutStatus = SystemCommandError("Could not eject Secret Disk", reason: .ejectFailed, count: (2, 2))
        #expect(ReportedError(withoutStatus).value == "ejectFailed failed=2 of=2")
    }

    /// The pipe holds 64 KB, so the child writes more; its alarm ends a child blocked on a full pipe after 10 s.
    @Test func aChildWritingMoreThanAPipeOfStderrExitsWithAllOfIt() async {
        let error = await #expect(throws: SystemCommandError.self) {
            try await ChildProcess.run(
                URL(fileURLWithPath: "/usr/bin/perl"), ["-e", "alarm 10; print STDERR 'x' x 200000; exit 1"]
            )
        }
        #expect(error?.errorDescription?.count == 200_000)
    }

    @Test func eachCommandRunsTheSpecMechanism() {
        #expect(SystemCommand.lockScreen.mechanism == .lockScreen)
        #expect(SystemCommand.sleep.mechanism == .appleEvent(.sleep))
        #expect(SystemCommand.sleepDisplays.mechanism == .process(
            executable: URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"]
        ))
        #expect(SystemCommand.restart.mechanism == .appleEvent(.restart))
        #expect(SystemCommand.shutDown.mechanism == .appleEvent(.shutDown))
        #expect(SystemCommand.logOut.mechanism == .appleEvent(.logOut))
        #expect(SystemCommand.startScreenSaver.mechanism == .openApplication(
            URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        ))
        #expect(SystemCommand.emptyTrash.mechanism == .appleEvent(.emptyTrash))
        #expect(SystemCommand.toggleSystemAppearance.mechanism == .appleEvent(.toggleAppearance))
        #expect(SystemCommand.toggleMute.mechanism == .toggleMute)
    }

    @Test func appleEventsGoToTheSpecTargets() {
        #expect(SystemCommand.AppleEvent.sleep.target == "com.apple.systemevents")
        #expect(SystemCommand.AppleEvent.toggleAppearance.target == "com.apple.systemevents")
        #expect(SystemCommand.AppleEvent.restart.target == "com.apple.loginwindow")
        #expect(SystemCommand.AppleEvent.shutDown.target == "com.apple.loginwindow")
        #expect(SystemCommand.AppleEvent.logOut.target == "com.apple.loginwindow")
        #expect(SystemCommand.AppleEvent.emptyTrash.target == "com.apple.finder")
    }

    /// `rest` and `shut` act at once; the look-alike `rrst` and `rsdn` only show the system's own dialog.
    @Test func loginwindowEventsCarryTheCoreEventCodes() {
        #expect(SystemCommand.AppleEvent.restart.script
            == "tell application id \"com.apple.loginwindow\" to «event aevtrest»")
        #expect(SystemCommand.AppleEvent.shutDown.script
            == "tell application id \"com.apple.loginwindow\" to «event aevtshut»")
        #expect(SystemCommand.AppleEvent.logOut.script
            == "tell application id \"com.apple.loginwindow\" to «event aevtrlgo»")
        #expect(SystemCommand.AppleEvent.emptyTrash.script == "tell application id \"com.apple.finder\" to empty trash")
    }

    /// Compiling resolves each target's dictionary without sending the event.
    @Test(arguments: [
        SystemCommand.AppleEvent.sleep, .restart, .shutDown, .logOut, .emptyTrash, .toggleAppearance
    ])
    func scriptCompiles(event: SystemCommand.AppleEvent) throws {
        var error: NSDictionary?
        let script = try #require(NSAppleScript(source: event.script))
        let compiled = script.compileAndReturnError(&error)
        #expect(compiled, "\(String(describing: error))")
    }

    @Test func commandsCarrySystemActionsSubtitleRedTileAndKeywords() {
        let mute = SystemCommand.toggleMute.command
        #expect(SystemCommand.table.allSatisfy { $0.subtitle == "System Actions" })
        #expect(mute.icon == .tile(symbol: "speaker.slash.fill", group: .system))
        #expect(mute.keywords.contains("volume"))
        #expect(SystemCommand.restart.command.keywords == ["reboot"])
        #expect(SystemCommand.restartFrontmostApp.command.keywords.contains("relaunch"))
        #expect(SystemCommand.lockScreen.command.keywords.isEmpty)
    }

    @Test func powerAlertsTakeTheCommandTitleAndQuitAlertsNameTheFrontApp() {
        let restart = SystemCommand.restart.confirmation
        #expect(restart?.title == "Restart" && restart?.button == "Restart")
        let all = SystemCommand.quitAllApps.confirmation?.naming(app: "TextEdit")
        #expect([all?.title, all?.message, all?.button]
            == ["Quit All Apps", "Are you sure you want to quit all apps?", "Quit All"])
        let others = SystemCommand.quitAllAppsExceptFrontmost.confirmation?.naming(app: "TextEdit")
        #expect([others?.title, others?.message, others?.button] == [
            "Quit All Apps", "Are you sure you want to quit all apps except TextEdit?", "Quit All Except TextEdit"
        ])
    }
}
