import AppKit
import ErrorReports
import HelmCore

enum SystemCommandRunner {
    private static let osascript = URL(fileURLWithPath: "/usr/bin/osascript")

    /// Returns the HUD text the run reports, such as the volume it set.
    @MainActor
    static func run(_ mechanism: SystemCommand.Mechanism, frontmost: pid_t?) async throws -> String? {
        switch mechanism {
        case .lockScreen: try LockScreen.lock()
        case .toggleMute: try AudioOutput.toggleMute()
        case .appleEvent(let event): try await ChildProcess.run(osascript, ["-e", event.script])
        case .process(let executable, let arguments): try await ChildProcess.run(executable, arguments)
        case .openApplication(let url):
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        case .open(let url):
            guard NSWorkspace.shared.open(url) else {
                throw SystemCommandError("Failed to Open \(url.path)", reason: .openFailed)
            }
        default: return try await runAction(mechanism, frontmost: frontmost)
        }
        return nil
    }

    @MainActor
    private static func runAction(_ mechanism: SystemCommand.Mechanism, frontmost: pid_t?) async throws -> String? {
        switch mechanism {
        case .volume(let change): return SystemCommand.volumeHUD(try AudioOutput.changeVolume(change))
        case .mediaKey(let key): try SystemActions.post(key)
        case .apps(let action): return try await SystemActions.run(action, frontmost: frontmost)
        case .toggleHiddenFiles: return SystemCommand.hiddenFilesHUD(shown: try await SystemActions.toggleHiddenFiles())
        case .toggleStageManager: SystemActions.toggleStageManager()
        case .ejectAllDisks: return try await SystemActions.ejectAllDisks()
        default: break
        }
        return nil
    }
}

extension PanelController {
    /// Runs a no-view system command; a destructive one asks first, over the panel, even from its own hotkey.
    /// Set Volume takes its volume from the fallback `query` or its argument field.
    func runSystemCommand(_ command: SystemCommand, query: String?, didRun: @escaping () -> Void = {}) {
        guard let mechanism = command.mechanism ?? typedMechanism(for: command, query: query) else { return }
        closeActionPanel()
        let front = NSWorkspace.shared.frontmostApplication
        let frontmost = front?.processIdentifier
        guard let alert = command.confirmation?.naming(app: front?.localizedName ?? "the Frontmost App") else {
            didRun()
            return execute(command, mechanism, frontmost: frontmost)
        }
        open()
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            didRun()
            execute(command, mechanism, frontmost: frontmost)
        }
        confirmAlert.show(title: alert.title, message: alert.message, confirmTitle: alert.button, over: panel)
        log.notice("alert.shown title=\(alert.title, privacy: .public)")
    }

    /// Set Volume's mechanism from the fallback query or its argument field. Nil when the field is empty, which
    /// asks again, or when the text is no volume, which a failure toast says.
    private func typedMechanism(for command: SystemCommand, query: String?) -> SystemCommand.Mechanism? {
        let item = RootItem(command: command.command).id
        let typed = query ?? (header.arguments.item == item ? header.arguments.values.first : nil) ?? ""
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else {
            askForArguments(of: item, title: command.command.title)
            return nil
        }
        guard let mechanism = SystemCommand.setVolume(typed: typed) else {
            toast.show("Invalid volume", style: .failure)
            return nil
        }
        header.arguments.clear()
        return mechanism
    }

    /// From the panel, an empty field shakes it or reveals the field. From its hotkey, with the panel hidden, it opens
    /// the panel on the command's row with the caret in its argument field.
    private func askForArguments(of item: ItemID, title: String) {
        guard !panel.isVisible else {
            if !revealArguments(of: item) { shake() }
            return
        }
        open()
        popToRoot()
        header.field.stringValue = title
        showResults(keeping: item)
        if !revealArguments(of: item), results.select(item) { _ = header.moveFocus(by: 1) }
    }

    private func execute(_ command: SystemCommand, _ mechanism: SystemCommand.Mechanism, frontmost: pid_t?) {
        let screen = panel.screen?.frame ?? NSScreen.main?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        log.notice("system_command.run id=\(command.rawValue, privacy: .public)")
        if let event = NSApp.currentEvent, event.type == .keyDown {
            let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
            let id = command.rawValue
            perfLog.notice("system_command_ms=\(elapsed, format: .fixed(precision: 2)) id=\(id, privacy: .public)")
        }
        Task { [weak self, log] in
            do {
                let text = try await SystemCommandRunner.run(mechanism, frontmost: frontmost) ?? command.successHUD
                if let text, let screen { self?.hud.show(text, on: screen) }
            } catch {
                let reason = error.localizedDescription
                log.reportError("""
                    system_command.failed id=\(code: command): \(error, privacy: .public)
                    """)
                if let screen { self?.hud.show(reason, on: screen) }
            }
        }
    }
}
