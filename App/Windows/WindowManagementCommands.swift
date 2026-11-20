import AppKit
import HelmCore

enum WindowManagementCommands {
    private static let entries: [WindowCommand: (title: String, symbol: String)] = [
        .leftHalf: ("Left Half", "rectangle.lefthalf.filled"),
        .rightHalf: ("Right Half", "rectangle.righthalf.filled"),
        .topHalf: ("Top Half", "rectangle.tophalf.filled"),
        .bottomHalf: ("Bottom Half", "rectangle.bottomhalf.filled"),
        .firstThird: ("First Third", "rectangle.leadingthird.inset.filled"),
        .centerThird: ("Center Third", "rectangle.split.3x1"),
        .lastThird: ("Last Third", "rectangle.trailingthird.inset.filled"),
        .firstTwoThirds: ("First Two Thirds", "rectangle.leadinghalf.inset.filled"),
        .lastTwoThirds: ("Last Two Thirds", "rectangle.trailinghalf.inset.filled"),
        .topLeftQuarter: ("Top Left Quarter", "rectangle.inset.topleft.filled"),
        .topRightQuarter: ("Top Right Quarter", "rectangle.inset.topright.filled"),
        .bottomLeftQuarter: ("Bottom Left Quarter", "rectangle.inset.bottomleft.filled"),
        .bottomRightQuarter: ("Bottom Right Quarter", "rectangle.inset.bottomright.filled"),
        .maximize: ("Maximize", "rectangle.inset.filled"),
        .center: ("Center", "rectangle.center.inset.filled"),
        .reasonableSize: ("Reasonable Size", "rectangle.arrowtriangle.2.inward"),
        .nextDisplay: ("Next Display", "rectangle.righthalf.inset.filled.arrow.right"),
        .previousDisplay: ("Previous Display", "rectangle.lefthalf.inset.filled.arrow.left"),
        .restore: ("Restore", "arrow.uturn.backward")
    ]

    private static let commands = Dictionary(uniqueKeysWithValues: entries.map { command, entry in
        (CommandID("helm.window." + entry.title.lowercased().replacingOccurrences(of: " ", with: "-")), command)
    })

    static let table = commands.compactMap { id, command in
        entries[command].map { entry in
            Command(
                id: id, title: entry.title, subtitle: "Window Management",
                icon: .tile(symbol: entry.symbol, group: .windows)
            )
        }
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
    /// the permission screen.
    func runWindowCommand(_ command: WindowCommand, id: CommandID, byHotkey: Bool) -> Bool {
        let target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: AllCommands.registry.commands[id], permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                apply(command, to: target)
            }
            log.notice("window.command needs accessibility command=\(id.raw, privacy: .public)")
            push(screen, command: id, byHotkey: byHotkey)
            return true
        }
        apply(command, to: target)
        return false
    }

    private func apply(_ command: WindowCommand, to pid: pid_t?) {
        let start = ProcessInfo.processInfo.systemUptime
        let screen = NSScreen.main?.frame
        let name = String(describing: command)
        send(.commandRan(closesWindow: true, at: Date()))
        guard let pid, let window = AXWindow(focusedIn: pid), let current = window.frame else {
            log.error("window.command no focused window pid=\(pid ?? 0)")
            if let screen { hud.show("No Focused Window", on: screen) }
            return
        }
        // Only after the target answered, so a hung app costs at most the one timeout of the lookup above.
        restoreFrames.forget(windowsOf: { AXWindow.pid(of: $0) == pid }, where: AXWindow.isClosed)
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let frame = restoreFrames.target(of: command, window: window.element, current: current, screens: screens)
        else {
            log.notice("window.command unchanged command=\(name, privacy: .public)")
            return
        }
        guard window.setFrame(frame) else {
            log.error("window.command failed command=\(name, privacy: .public) pid=\(pid)")
            if let screen { hud.show("Could Not Move Window", on: screen) }
            return
        }
        restoreFrames.moved(window.element, by: command, from: current)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("window_command_ms=\(elapsed, format: .fixed(precision: 2)) command=\(name, privacy: .public)")
    }
}
