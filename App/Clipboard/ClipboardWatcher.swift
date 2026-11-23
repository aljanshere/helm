import AppKit
import ErrorReports
import HelmCore
import os

/// Polls the pasteboard's `changeCount` every 500 ms on the main run loop and stores each new copy through
/// `ClipboardCapture` on a background task. Captures run one at a time, in the order the copies landed.
/// Posts `didStore` on the main thread after each stored copy.
@MainActor
final class ClipboardWatcher {
    static let didStore = Notification.Name("com.aljan.helm.clipboard.didStore")
    private static let interval: TimeInterval = 0.5
    private let log = Logger(subsystem: "com.aljan.helm", category: "clipboard")
    private let repository: ClipboardRepository
    private let ignoredApps: () -> Set<String>
    private let skipSecrets: () -> Bool
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var capture: Task<Void, Never>?

    /// The copy on the pasteboard at launch was made before Helm watched, so it is not stored.
    init(
        repository: ClipboardRepository, ignoredApps: @escaping () -> Set<String>, skipSecrets: @escaping () -> Bool
    ) {
        self.repository = repository
        self.ignoredApps = ignoredApps
        self.skipSecrets = skipSecrets
    }

    func start() {
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let changeCount = NSPasteboard.general.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount
        // shortcut: a copy made less than 500 ms before a Helm paste is overwritten before this poll sees it, and
        // the restore that puts it back is skipped; upgrade to reading in PasteService before it writes if missed.
        if changeCount == PasteService.restoredChangeCount {
            log.notice("clipboard.skipped reason=restore")
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let source = front?.processIdentifier == getpid() ? Bundle.main.bundleIdentifier : front?.bundleIdentifier
        let previous = capture
        let ignored = ignoredApps()
        let skipSecrets = skipSecrets()
        let repository = repository
        let detectedAt = ProcessInfo.processInfo.systemUptime
        capture = Task.detached(priority: .utility) { [log] in
            await previous?.value
            do {
                let outcome = try ClipboardCapture.capture(
                    changeCount: changeCount, sourceBundleID: source, ignoredApps: ignored, skipSecrets: skipSecrets,
                    into: repository
                )
                ClipboardCapture.describe(
                    outcome, elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - detectedAt) * 1000
                )
                guard case .stored = outcome else { return }
                await MainActor.run { NotificationCenter.default.post(name: Self.didStore, object: nil) }
            } catch {
                log.reportError("clipboard.store failed: \(error, privacy: .public)")
            }
        }
    }
}
