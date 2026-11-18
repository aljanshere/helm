import AppKit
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
        watcher = ClipboardWatcher(repository: repository) { Set(settings.value(.clipboardIgnoredApps)) }
        watcher.start()
        log.notice("clipboard.access_behavior=\(NSPasteboard.general.accessBehavior.rawValue)")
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
                log.error("clipboard.purge failed: \(error, privacy: .public)")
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
            retentionDays: settings.value(.clipboardRetentionDays), ignoredApps: settings.value(.clipboardIgnoredApps)
        )
    }

    private func save<Value>(_ value: Value, for key: SettingKey<Value>) {
        do {
            try settings.set(value, for: key)
        } catch {
            log.error("setting \(key.name, privacy: .public) failed to save: \(error)")
        }
    }
}
