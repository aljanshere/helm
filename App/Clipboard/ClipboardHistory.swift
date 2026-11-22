import AppKit
import ErrorReports
import GRDB
import HelmCore
import os

/// Clipboard history from launch: the watcher, the store, and retention, which expires old entries now and every
/// 24 hours.
@MainActor
final class ClipboardHistory {
    let repository: ClipboardRepository
    private let settings: SettingsStore
    private let log = Logger(subsystem: "com.aljan.helm", category: "clipboard")
    private let watcher: ClipboardWatcher
    private var purgeTimer: Timer?

    init(database: any DatabaseWriter, dataDirectory: URL, settings: SettingsStore) {
        repository = ClipboardRepository(database, imagesDirectory: dataDirectory.appending(path: "clipboard"))
        self.settings = settings
        watcher = ClipboardWatcher(
            repository: repository,
            ignoredApps: { Set(settings.value(.clipboardIgnoredApps)) },
            skipSecrets: { settings.value(.clipboardSkipSecrets) }
        )
        // The desktop test build never reads its owner's clipboard.
        if !DesktopTestBuild.isActive { watcher.start() }
        log.notice("clipboard.access_behavior=\(NSPasteboard.general.accessBehavior.rawValue)")
        Task.detached(priority: .utility) { [repository, log] in
            do {
                let count = try repository.removeLeftovers()
                log.notice("clipboard.leftovers removed_images=\(count)")
            } catch {
                log.reportError("clipboard.leftovers failed: \(error, privacy: .public)")
            }
        }
        purge()
        let timer = Timer(timeInterval: ClipboardRetention.purgeInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.purge() }
        }
        timer.tolerance = 3600
        RunLoop.main.add(timer, forMode: .common)
        purgeTimer = timer
    }

    private func purge() {
        let days = settings.value(.clipboardRetentionDays)
        Task.detached(priority: .utility) { [repository, log] in
            do {
                let count = try ClipboardRetention.purge(repository, days: days)
                log.notice("clipboard.purged count=\(count) retention_days=\(days)")
            } catch {
                log.reportError("clipboard.purge failed: \(error, privacy: .public)")
            }
        }
    }

    /// Quit waits up to `timeout` for queued writes, so it never stops a delete between its rows and its image files.
    func finishWrites(timeout: TimeInterval) async {
        let repository = repository
        let log = log
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.global().async {
                    try? repository.waitForWrites()
                    done.signal()
                }
                if done.wait(timeout: .now() + timeout) == .timedOut {
                    log.reportError("clipboard.quit writes still running after \(timeout)s")
                }
                continuation.resume()
            }
        }
    }

    func makePage() -> ClipboardPage {
        ClipboardPage(
            setRetentionDays: { [unowned self] days in
                save(days, for: .clipboardRetentionDays)
                purge()
            },
            setIgnoredApps: { [unowned self] apps in save(apps, for: .clipboardIgnoredApps) },
            setSkipSecrets: { [unowned self] skip in save(skip, for: .clipboardSkipSecrets) },
            retentionDays: settings.value(.clipboardRetentionDays), ignoredApps: settings.value(.clipboardIgnoredApps),
            skipSecrets: settings.value(.clipboardSkipSecrets)
        )
    }

    private func save<Value>(_ value: Value, for key: SettingKey<Value>) {
        do {
            try settings.set(value, for: key)
        } catch {
            log.reportError("setting \(key.name, privacy: .public) failed to save: \(error)")
        }
    }
}
