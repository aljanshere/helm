import AppKit
import HelmCore
import os
import SwiftUI

/// Each keystroke starts a new Spotlight search, which stops the one before it. Rows show only for the newest search,
/// and they show as its queries find them.
final class SearchFilesScreen: ListScreenController, PanelShowObserver, HeaderCustomizing {
    let searchPlaceholder = "Search files…"
    private let spotlight = SpotlightQuery()
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let filterButton = PickerButton(identifier: "helm.files.filter")
    private var kind: FileKind?
    private var searchText = ""
    private var generation = 0
    /// The search whose first rows have shown.
    private var shown = 0
    /// The text whose last rows have not shown yet. A hide stops its queries, so the next show runs them again.
    private var pending: String?
    /// The queries of the rows on screen, so a text that finds the same files does not search again.
    private var searchedQueries: [String]?
    private var searchedFolder: String?
    private let previewModel = FilePreviewModel()
    private var previewTask: Task<Void, Never>?
    /// The file whose preview shows or is loading, so returning to a row cancels the one still loading.
    private var previewURL: URL?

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

    override func loadView() {
        loadSplitView(detail: NSHostingView(rootView: FilePreviewView(model: previewModel)))
    }

    /// Runs on each selection change. Only the newest selection's preview lands; moving on cancels the one loading.
    func showPreview() {
        guard case .file(let file)? = results.selectedItem?.kind else {
            previewTask?.cancel()
            previewURL = nil
            previewModel.preview = nil
            return
        }
        guard file.url != previewURL else { return }
        previewTask?.cancel()
        previewURL = file.url
        let scale = view.window?.backingScaleFactor ?? 2
        // The preview area of the 750 point panel less its padding.
        let size = CGSize(width: 420, height: ClipboardDetailView.previewHeight - 48)
        previewTask = Task { [weak self] in
            let preview = await FilePreview.load(file, size: size, scale: scale)
            guard !Task.isCancelled else { return }
            self?.previewModel.preview = preview
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        results.isHidden = true
        emptyState.isHidden = true
    }

    override func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        let typed = FileNameQuery(text)
        let predicate = QueryEscaping.fileNamePredicates(for: typed.name)
        let queries = (predicate ?? [SpotlightQuery.recentFilesPredicate]).map { FileKind.restricting($0, to: kind) }
        // A space before or after the text finds the same files, so the list and the user's row stay.
        guard queries != searchedQueries || typed.folder != searchedFolder else { return }
        searchedQueries = queries
        searchedFolder = typed.folder
        generation += 1
        let ticket = generation
        let event = NSApp.currentEvent
        let start = event?.type == .keyDown ? event?.timestamp : nil
        pending = text
        let typo = TypoMatch.predicate(for: typed.name).map { FileKind.restricting($0, to: kind) }
        spotlight.start(queries, typo: typo, text: text) { [weak self] matches, isLast in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.show(matches, isRecent: predicate == nil, isLast: isLast, ticket: ticket, start: start)
                }
            }
        }
    }

    private func show(_ matches: FileMatches, isRecent: Bool, isLast: Bool, ticket: Int, start: TimeInterval?) {
        guard ticket == generation else { return }
        if isLast { pending = nil }
        let isFirst = shown != ticket
        shown = ticket
        let rows = isRecent ? FileRanker.recent(matches.rows) : matches.rows
        // The first rows of a search select the top row. Rows that join later keep the row the user moved to.
        let kept = isFirst ? nil : results.pickedItem
        show(rows.map(RootItem.init(file:)), section: isRecent ? "Recently Used" : "Files", keeping: kept)
        results.displayIfNeeded()
        guard isFirst, let start else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let length = matches.text.count
        perfLog.notice(
            "file_results_ms=\(elapsed, format: .fixed(precision: 2)) rows=\(rows.count) query_length=\(length)"
        )
    }

    func stop() {
        generation += 1
        // A search cut short listed only part of its rows, so the same text must search again.
        if pending != nil { searchedQueries = nil }
        spotlight.stop()
    }

    /// Searches the same text again, so a file moved away leaves the rows.
    func searchAgain() {
        searchedQueries = nil
        filter(searchText)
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
