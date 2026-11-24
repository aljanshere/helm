import AppKit
import ErrorReports
import HelmCore

enum WindowManagementCommands {
    private static let titles: [WindowCommand: String] = [
        .leftHalf: "Left Half",
        .rightHalf: "Right Half",
        .topHalf: "Top Half",
        .bottomHalf: "Bottom Half",
        .centerHalf: "Center Half",
        .firstThird: "First Third",
        .centerThird: "Center Third",
        .lastThird: "Last Third",
        .firstTwoThirds: "First Two Thirds",
        .lastTwoThirds: "Last Two Thirds",
        .topThird: "Top Third",
        .middleThird: "Middle Third",
        .bottomThird: "Bottom Third",
        .topTwoThirds: "Top Two Thirds",
        .bottomTwoThirds: "Bottom Two Thirds",
        .centerTwoThirds: "Center Two Thirds",
        .topCenterTwoThirds: "Top Center Two Thirds",
        .bottomCenterTwoThirds: "Bottom Center Two Thirds",
        .firstFourth: "First Fourth",
        .secondFourth: "Second Fourth",
        .thirdFourth: "Third Fourth",
        .lastFourth: "Last Fourth",
        .firstThreeFourths: "First Three Fourths",
        .centerThreeFourths: "Center Three Fourths",
        .lastThreeFourths: "Last Three Fourths",
        .topFirstFourth: "Top First Fourth",
        .topSecondFourth: "Top Second Fourth",
        .topThirdFourth: "Top Third Fourth",
        .topLastFourth: "Top Last Fourth",
        .topThreeFourths: "Top Three Fourths",
        .bottomThreeFourths: "Bottom Three Fourths",
        .topLeftQuarter: "Top Left Quarter",
        .topRightQuarter: "Top Right Quarter",
        .bottomLeftQuarter: "Bottom Left Quarter",
        .bottomRightQuarter: "Bottom Right Quarter",
        .topLeftSixth: "Top Left Sixth",
        .topCenterSixth: "Top Center Sixth",
        .topRightSixth: "Top Right Sixth",
        .bottomLeftSixth: "Bottom Left Sixth",
        .bottomCenterSixth: "Bottom Center Sixth",
        .bottomRightSixth: "Bottom Right Sixth",
        .maximize: "Maximize",
        .almostMaximize: "Almost Maximize",
        .maximizeHeight: "Maximize Height",
        .maximizeWidth: "Maximize Width",
        .center: "Center",
        .reasonableSize: "Reasonable Size",
        .makeLarger: "Make Larger",
        .makeSmaller: "Make Smaller",
        .moveLeft: "Move Left",
        .moveRight: "Move Right",
        .moveUp: "Move Up",
        .moveDown: "Move Down",
        .nextDisplay: "Next Display",
        .previousDisplay: "Previous Display",
        .toggleFullscreen: "Toggle Fullscreen",
        .restore: "Restore",
        .minimize: "Minimize",
        .minimizeOnDisplay: "Minimize on This Display",
        .resizeWindow: "Resize Window",
        .moveWindow: "Move Window"
    ]

    /// Other names people search for.
    private static let keywords: [WindowCommand: [String]] = [
        .moveUp: ["move top"],
        .moveDown: ["move bottom"],
        .minimize: ["hide", "dock"],
        .minimizeOnDisplay: ["show desktop", "minimize all", "hide", "monitor", "screen"],
        .resizeWindow: ["exact", "size", "dimensions", "resolution", "pixels", "1920x1080"],
        .moveWindow: ["exact", "position", "coordinates", "pixels", "place"]
    ]

    private static let arguments: [WindowCommand: [LinkTemplate.Argument]] = [
        .resizeWindow: [LinkTemplate.Argument(name: "Width"), LinkTemplate.Argument(name: "Height")],
        .moveWindow: [LinkTemplate.Argument(name: "100,100")]
    ]

    private static let commands = Dictionary(uniqueKeysWithValues: titles.map { command, title in
        (CommandID("helm.window." + title.lowercased().replacingOccurrences(of: " ", with: "-")), command)
    })

    static let table = commands.compactMap { id, command in
        titles[command].map { title in
            Command(
                id: id, title: title, subtitle: "Window Management", icon: .window(command),
                keywords: keywords[command] ?? [], arguments: arguments[command] ?? []
            )
        }
    }

    static func title(of command: WindowCommand) -> String {
        titles[command] ?? String(describing: command)
    }

    static func command(for id: CommandID) -> WindowCommand? {
        commands[id]
    }

    @MainActor static func forgetWindowsOfQuitApps() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) {
            guard let app = $0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { restoreFrames.forget { AXWindow.pid(of: $0) == pid } }
        }
    }
}

/// Lost when Helm quits.
@MainActor private var restoreFrames = RestoreFrames<AXUIElement>()

extension PanelController {
    /// The command acts on the frontmost app, read before the panel hides. The panel never activates Helm, so that
    /// is the app under the panel, or Helm itself when its Settings window is in front. Returns whether it pushed
    /// the permission screen. A command with arguments does not run while one is empty.
    func runWindowCommand(_ command: WindowCommand, id: CommandID, byHotkey: Bool) -> Bool {
        let target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let item = ItemID("cmd:\(id.raw)")
        guard let values = argumentValues(of: item, AllCommands.registry.commands[id]?.arguments ?? []) else {
            if !revealArguments(of: item) { shake() }
            return false
        }
        header.arguments.clear()
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: AllCommands.registry.commands[id], permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                apply(command, to: target, arguments: values)
            }
            log.notice("window.command needs accessibility command=\(id.raw, privacy: .public)")
            push(screen, command: id, byHotkey: byHotkey)
            return true
        }
        apply(command, to: target, arguments: values)
        return false
    }

    private var windowSettings: WindowSettings {
        WindowSettings(
            windowGap: CGFloat(settings.value(.windowGap)), screenGap: CGFloat(settings.value(.screenGap)),
            cycling: settings.value(.windowCycling)
        )
    }

    private func apply(_ command: WindowCommand, to pid: pid_t?, arguments: [String]) {
        let start = ProcessInfo.processInfo.systemUptime
        let screen = NSScreen.main?.frame
        let name = String(describing: command)
        send(.commandRan(closesWindow: true, at: Date()))
        if command == .minimizeOnDisplay {
            let display = (panel.screen ?? NSScreen.main)?.frame
            if let display { Task { await WindowList.minimizeWindows(on: display) } }
            return logElapsed(since: start, command: name)
        }
        guard let pid, let window = AXWindow(focusedIn: pid), let current = window.frame else {
            log.reportError("window.command no focused window pid=\(pid ?? 0)")
            if let screen { hud.show("No Focused Window", on: screen) }
            return
        }
        if command == .toggleFullscreen || command == .minimize {
            return toggle(command, of: window, pid: pid, since: start)
        }
        // Only after the target answered, so a hung app costs at most the one timeout of the lookup above.
        restoreFrames.forget(windowsOf: { AXWindow.pid(of: $0) == pid }, where: AXWindow.isClosed)
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let frame = target(of: command, window: window, current: current, screens: screens, arguments: arguments)
        else {
            log.notice("window.command unchanged command=\(name, privacy: .public)")
            return
        }
        guard frame.size == current.size || window.isResizable else {
            log.notice("window.command unchanged fixed size command=\(name, privacy: .public)")
            return
        }
        guard window.setFrame(frame) else {
            log.reportError("window.command failed command=\(name, privacy: .public) pid=\(pid)")
            if let screen { hud.show("Could Not Move Window", on: screen) }
            return
        }
        window.place(given: frame, screens: screens)
        restoreFrames.moved(window.element, by: command, from: current)
        logElapsed(since: start, command: name)
    }

    /// Toggle Fullscreen and Minimize change the window's state, not its frame, so Restore does not remember them.
    private func toggle(_ command: WindowCommand, of window: AXWindow, pid: pid_t, since start: TimeInterval) {
        let name = String(describing: command)
        guard command == .minimize ? window.minimize() : window.toggleFullScreen() else {
            log.reportError("window.command failed command=\(code: command) pid=\(pid)")
            if let screen = NSScreen.main?.frame, command == .toggleFullscreen {
                hud.show("Could Not Change Fullscreen", on: screen)
            }
            return
        }
        logElapsed(since: start, command: name)
    }

    private func target(
        of command: WindowCommand, window: AXWindow, current: CGRect, screens: [CGRect], arguments: [String]
    ) -> CGRect? {
        switch command {
        case .resizeWindow: WindowCommand.resized(current, width: arguments[0], height: arguments[1])
        case .moveWindow: WindowCommand.moved(current, to: arguments[0], screens: screens)
        default: restoreFrames.target(
            of: command, window: window.element, current: current, screens: screens, settings: windowSettings
        )
        }
    }

    private func logElapsed(since start: TimeInterval, command name: String) {
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("window_command_ms=\(elapsed, format: .fixed(precision: 2)) command=\(name, privacy: .public)")
    }
}
