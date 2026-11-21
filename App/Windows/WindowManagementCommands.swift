import AppKit
import HelmCore

enum WindowManagementCommands {
    private static let titles: [WindowCommand: String] = [
        .leftHalf: "Left Half",
        .rightHalf: "Right Half",
        .topHalf: "Top Half",
        .bottomHalf: "Bottom Half",
        .firstThird: "First Third",
        .centerThird: "Center Third",
        .lastThird: "Last Third",
        .firstTwoThirds: "First Two Thirds",
        .lastTwoThirds: "Last Two Thirds",
        .topLeftQuarter: "Top Left Quarter",
        .topRightQuarter: "Top Right Quarter",
        .bottomLeftQuarter: "Bottom Left Quarter",
        .bottomRightQuarter: "Bottom Right Quarter",
        .maximize: "Maximize",
        .center: "Center",
        .reasonableSize: "Reasonable Size",
        .nextDisplay: "Next Display",
        .previousDisplay: "Previous Display",
        .restore: "Restore"
    ]

    private static let commands = Dictionary(uniqueKeysWithValues: titles.map { command, title in
        (CommandID("helm.window." + title.lowercased().replacingOccurrences(of: " ", with: "-")), command)
    })

    static let table = commands.compactMap { id, command in
        titles[command].map { title in
            Command(id: id, title: title, subtitle: "Window Management", icon: .window(command))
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
