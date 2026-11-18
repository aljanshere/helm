import AppKit
import HelmCore

struct SystemCommandError: LocalizedError {
    let errorDescription: String?

    init(_ text: String) {
        errorDescription = text
    }
}

enum SystemCommandRunner {
    private static let osascript = URL(fileURLWithPath: "/usr/bin/osascript")

    @MainActor
    static func run(_ mechanism: SystemCommand.Mechanism) async throws {
        switch mechanism {
        case .lockScreen: try LockScreen.lock()
        case .toggleMute: try AudioMute.toggle()
        case .appleEvent(let event): try await runProcess(osascript, ["-e", event.script])
        case .process(let executable, let arguments): try await runProcess(executable, arguments)
        case .openApplication(let url):
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    /// A child process keeps a slow Apple Event (Finder emptying a full Trash) off the main thread.
    private static func runProcess(_ executable: URL, _ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { process in
                guard process.terminationStatus != 0 else { return continuation.resume() }
                let data = errors.fileHandleForReading.readDataToEndOfFile()
                let text = String(bytes: data, encoding: .utf8) ?? ""
                // osascript prefixes the error with the script range, as in "0:34: execution error: ".
                let reason = (text.components(separatedBy: "error: ").last ?? text)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let fallback = "\(executable.lastPathComponent) Stopped with Status \(process.terminationStatus)"
                continuation.resume(throwing: SystemCommandError(reason.isEmpty ? fallback : reason))
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

extension PanelController {
    /// Runs a no-view system command; a destructive one asks first, over the panel, even from its own hotkey.
    func runSystemCommand(_ command: SystemCommand) {
        closeActionPanel()
        guard let message = confirmationMessage(for: command) else { return execute(command) }
        open()
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            execute(command)
        }
        confirmAlert.show(title: command.title, message: message, confirmTitle: command.title, over: panel)
        log.notice("alert.shown title=\(command.title, privacy: .public)")
    }

    private func confirmationMessage(for command: SystemCommand) -> String? {
        guard command.needsConfirmation else { return nil }
        return switch command {
        case .restart: "Are you sure you want to restart your computer?"
        case .shutDown: "Are you sure you want to shut down your computer?"
        case .logOut: "Are you sure you want to log out?"
        case .emptyTrash: "Are you sure you want to permanently erase the items in the Trash?"
        default: nil
        }
    }

    private func execute(_ command: SystemCommand) {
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
                try await SystemCommandRunner.run(command.mechanism)
            } catch {
                let reason = error.localizedDescription
                log.error("system_command.failed id=\(command.rawValue, privacy: .public): \(reason, privacy: .public)")
                if let screen { self?.hud.show(reason, on: screen) }
            }
        }
    }
}
