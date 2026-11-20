import AppKit
import HelmCore
import SwiftUI

/// The list of clipboard entries with a detail pane. Each keystroke runs one FTS5 query that reads no entry text,
/// and the detail pane loads the selected entry off the main thread.
final class ClipboardHistoryScreen: ListScreenController {
    private static let filters: [(title: String, kind: ClipboardKind?)] = [
        ("All Types", nil), ("Text", .text), ("Images", .image), ("Files", .file), ("Links", .link),
        ("Colors", .color)
    ]

    let repository: ClipboardRepository
    private let detailModel = ClipboardDetailModel()
    private let filterButton = NSPopUpButton()
    private var searchText = ""
    private var kind: ClipboardKind?
    private var detailGeneration = 0
    /// True from a pin or delete until the list reloads, so a fast ↵ or ⌃X never acts on a row being deleted.
    var isChanging = false

    init(repository: ClipboardRepository) {
        self.repository = repository
        super.init(title: "Clipboard History", icon: ClipboardCommands.icon, sectionTitle: "Clipboard History")
        // A copy that lands while the screen is open shows at once, keeping the selected row.
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload), name: ClipboardWatcher.didStore, object: nil
        )
    }

    override func loadView() {
        let container = NSView()
        let detail = NSHostingView(rootView: ClipboardDetailView(model: detailModel))
        let separator = NSBox()
        separator.boxType = .custom
        separator.borderWidth = 0
        separator.fillColor = Tokens.separator
        filterButton.addItems(withTitles: Self.filters.map(\.title))
        filterButton.controlSize = .small
        filterButton.target = self
        filterButton.action = #selector(filterChosen)
        filterButton.setAccessibilityIdentifier("helm.clipboard.filter")
        for subview in [emptyState, results, separator, detail, filterButton] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            results.topAnchor.constraint(equalTo: container.topAnchor),
            results.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Tokens.listPadding),
            // The list's own right padding holds its scroller, so the list is that much wider than its rows.
            results.widthAnchor.constraint(
                equalTo: container.widthAnchor, multiplier: 0.4, constant: Tokens.listPadding
            ),
            emptyState.topAnchor.constraint(equalTo: container.topAnchor),
            emptyState.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            separator.topAnchor.constraint(equalTo: container.topAnchor),
            separator.bottomAnchor.constraint(equalTo: detail.bottomAnchor),
            separator.leadingAnchor.constraint(equalTo: results.trailingAnchor),
            separator.widthAnchor.constraint(equalToConstant: 1),
            filterButton.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            filterButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Tokens.listPadding),
            detail.topAnchor.constraint(equalTo: filterButton.bottomAnchor, constant: 4),
            // The footer pills float over the bottom of the screen, so the metadata ends above them.
            detail.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Tokens.footerHeight),
            detail.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            detail.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        view = container
    }

    /// Opens the type filter's menu; choosing a type filters at once.
    func openFilter() {
        filterButton.performClick(nil)
    }

    @objc private func filterChosen() {
        kind = Self.filters[filterButton.indexOfSelectedItem].kind
        filter(searchText)
    }

    override func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        loadViewIfNeeded()
        let entries: [ClipboardEntry]
        do {
            entries = try repository.entries(matching: text, kind: kind)
        } catch {
            ClipboardCommands.log.error("clipboard.search failed: \(error, privacy: .public)")
            entries = []
        }
        let pinned = entries.filter(\.isPinned).map(RootItem.init(clipboard:))
        let rest = entries.filter { !$0.isPinned }.map(RootItem.init(clipboard:))
        let restTitle = kind == nil ? "Recent" : Self.filters.first { $0.kind == kind }?.title ?? ""
        let sections = [
            ResultSection(kind: .results, title: "Pinned", rows: pinned),
            ResultSection(kind: .results, title: restTitle, rows: rest)
        ].filter { !$0.rows.isEmpty }
        results.show(sections, keeping: kept)
        results.isHidden = entries.isEmpty
        emptyState.isHidden = !entries.isEmpty
        showDetail()
    }

    @objc func reload() {
        filter(searchText, keeping: results.selectedItem?.id)
    }

    func showDetail() {
        detailGeneration += 1
        let generation = detailGeneration
        guard case .clipboard(let entry)? = results.selectedItem?.kind else {
            detailModel.content = nil
            return
        }
        let repository = repository
        Task.detached(priority: .userInitiated) { [weak self] in
            let content = try? ClipboardDetailContent.load(entry, from: repository)
            await MainActor.run {
                guard let self, generation == self.detailGeneration else { return }
                self.detailModel.content = content
            }
        }
    }
}
