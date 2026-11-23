import AppKit
import HelmCore
import os

/// Each keystroke starts a new Spotlight query, which stops the one before it. Rows show only for the newest query.
final class SearchFilesScreen: ListScreenController, PanelShowObserver, HeaderCustomizing {
    let searchPlaceholder = "Search files…"
    private let spotlight = SpotlightQuery()
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let filterButton = PickerButton(identifier: "helm.files.filter")
    private var kind: FileKind?
    private var searchText = ""
    private var generation = 0
    /// The text whose rows have not shown yet. A hide stops its query, so the next show runs it again.
    private var pending: String?

    var headerAccessory: NSView { filterButton }

    /// `onKindChange` saves the picked kind, which the next screen starts with.
    init(kind: FileKind?, onKindChange: @escaping (FileKind?) -> Void) {
        self.kind = kind
        super.init(title: "Search Files", icon: FileCommands.icon, sectionTitle: "Files")
        filterButton.options = [PickerOption(value: "", title: "All Types", icon: .symbol("list.bullet"))]
            + FileKind.allCases.map { kind in
                PickerOption(value: kind.rawValue, title: kind.title, icon: .symbol(kind.symbol), group: 1)
            }
        filterButton.selected = kind?.rawValue ?? ""
        filterButton.onPick = { [unowned self] value in
            self.kind = FileKind(rawValue: value)
            onKindChange(self.kind)
            filter(searchText)
        }
    }

    /// ⌘P opens and closes the type filter.
    func openFilter() {
        filterButton.toggle()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        results.isHidden = true
        emptyState.isHidden = true
    }

    override func filter(_ text: String, keeping kept: ItemID? = nil) {
        generation += 1
        searchText = text
        let ticket = generation
        let event = NSApp.currentEvent
        let start = event?.type == .keyDown ? event?.timestamp : nil
        let predicate = QueryEscaping.fileNamePredicates(for: text)
        pending = text
        let queries = (predicate ?? [SpotlightQuery.recentFilesPredicate]).map { FileKind.restricting($0, to: kind) }
        spotlight.start(queries) { [weak self] results in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.show(results, for: text, isRecent: predicate == nil, ticket: ticket, start: start)
                }
            }
        }
    }

    private func show(_ found: [FileResult], for text: String, isRecent: Bool, ticket: Int, start: TimeInterval?) {
        guard ticket == generation else { return }
        pending = nil
        let rows = isRecent ? FileRanker.recent(found) : FileRanker.rank(found, query: text)
        show(rows.map(RootItem.init(file:)), section: isRecent ? "Recently Used" : "Files", keeping: nil)
        results.displayIfNeeded()
        guard let start else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice(
            "file_results_ms=\(elapsed, format: .fixed(precision: 2)) rows=\(rows.count) query_length=\(text.count)"
        )
    }

    func stop() {
        generation += 1
        spotlight.stop()
    }

    func panelWillShow() {
        guard let pending else { return }
        filter(pending)
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        stop()
    }
}
