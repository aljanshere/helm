import AppKit
import HelmCore

/// The root search sources that are not commands, apps, or quicklinks: System Settings pages and Spotlight files.
/// Asking for a new file term stops the running query, and only the newest query's results land, so rows never come
/// from a stale query.
@MainActor
final class RootSources {
    private(set) var systemSettings: [RootItem] = []
    private let spotlight = SpotlightQuery()
    private var fileTerm: String?
    private var generation = 0
    /// Spotlight starts once typing pauses this long. A query on every keystroke competed with the keystrokes for
    /// the CPU and made their p95 about 7 ms slower in a VM without a Spotlight index.
    private static let typingPause: TimeInterval = 0.1

    /// Reading the settings extensions takes about 160 ms cold, so it runs once off the main thread at launch.
    init(onSettingsLoad: @escaping @MainActor () -> Void) {
        Task { [weak self] in
            let panes = await Task.detached(priority: .utility) { SystemSettingsCatalog.panes() }.value
            self?.systemSettings = panes.map(RootItem.init(systemSetting:))
            onSettingsLoad()
        }
    }

    /// Starts Spotlight for `term` after a typing pause unless it already runs for it; nil stops it. `onLand` gets the
    /// results and the keystroke's time, when a keystroke asked.
    func searchFiles(_ term: String?, onLand: @escaping @MainActor ([FileResult], TimeInterval?) -> Void) {
        guard term != fileTerm else { return }
        fileTerm = term
        generation += 1
        spotlight.stop()
        guard let term, let predicates = QueryEscaping.fileNamePredicates(for: term) else { return }
        let ticket = generation
        let event = NSApp.currentEvent
        let start = event?.type == .keyDown ? event?.timestamp : nil
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.typingPause) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, ticket == self.generation else { return }
                self.spotlight.start(predicates) { found in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { [weak self] in
                            guard ticket == self?.generation else { return }
                            onLand(found, start)
                        }
                    }
                }
            }
        }
    }
}

extension PanelController {
    func systemSettingsLoaded() {
        rebuildItems()
        if navigation.top == nil { showResults(keeping: results.pickedItem) }
        log.notice("system_settings.loaded panes=\(self.rootSources.systemSettings.count)")
    }

    func openSystemSetting(_ item: RootItem, _ pane: SystemSettingsPane, recordsVisit: Bool = true) {
        let term = rootSearchTerm
        send(.commandRan(closesWindow: true, at: Date()))
        log.notice("system_setting.open id=\(pane.id, privacy: .public)")
        NSWorkspace.shared.open(pane.url)
        if recordsVisit { recordVisit(item.id, term: term) }
    }

    func startFileQuery() {
        let term = navigation.top == nil ? RootSearch.fileTerm(for: header.field.stringValue) : nil
        rootSources.searchFiles(term) { [weak self] found, start in self?.landFiles(found, start: start) }
    }

    private func landFiles(_ found: [FileResult], start: TimeInterval?) {
        search.files = found
        guard navigation.top == nil else { return }
        // Until the user moves the selection after a keystroke, it follows the best row, so ↵ opens what tops the list.
        showResults(keeping: results.pickedItem)
        results.displayIfNeeded()
        guard let start else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("root_files_ms=\(elapsed, format: .fixed(precision: 2)) files=\(self.search.files.count)")
    }
}
