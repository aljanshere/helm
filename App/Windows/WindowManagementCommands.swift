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
            Command(id: id, title: entry.title, subtitle: "Window Management", icon: .symbol(entry.symbol))
        }
    }

    static func command(for id: CommandID) -> WindowCommand? {
        commands[id]
    }
}

/// Each window's frame before Helm first moved it, for Restore. Lost when Helm quits.
@MainActor private var restoreFrames: [AXUIElement: CGRect] = [:]

extension PanelController {
    /// The command acts on the app that was frontmost before Helm showed, so it is read before the panel hides.
    func runWindowCommand(_ command: WindowCommand, id: CommandID, byHotkey: Bool) {
        let front = NSWorkspace.shared.frontmostApplication
        guard let target = front?.processIdentifier == getpid() ? previousApp : front else {
            log.error("window.command no target app")
            return
        }
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: AllCommands.registry.commands[id], permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                apply(command, to: target.processIdentifier)
            }
            log.notice("window.command needs accessibility command=\(id.raw, privacy: .public)")
            push(screen, command: id, byHotkey: byHotkey)
            if byHotkey { open() }
            return
        }
        apply(command, to: target.processIdentifier)
    }

    private func apply(_ command: WindowCommand, to pid: pid_t) {
        let start = ProcessInfo.processInfo.systemUptime
        let screen = NSScreen.main?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        guard let window = AXWindow(focusedIn: pid), let current = window.frame else {
            log.error("window.command no focused window pid=\(pid)")
            if let screen { hud.show("No Focused Window", on: screen) }
            return
        }
        let frame = command == .restore
            ? restoreFrames.removeValue(forKey: window.element)
            : command.frame(window: current, screens: NSScreen.screens.map(\.visibleFrame))
        guard let frame else {
            log.notice("window.command unchanged command=\(String(describing: command), privacy: .public)")
            return
        }
        if command != .restore, restoreFrames[window.element] == nil { restoreFrames[window.element] = current }
        window.setFrame(frame)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let name = String(describing: command)
        perfLog.notice("window_command_ms=\(elapsed, format: .fixed(precision: 2)) command=\(name, privacy: .public)")
    }
}
