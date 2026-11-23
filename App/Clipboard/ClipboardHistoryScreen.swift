import AppKit
import ErrorReports
import HelmCore
import SwiftUI

/// The list of clipboard entries by day, with a detail pane. Each keystroke runs one FTS5 query that reads no entry
/// text, and the detail pane loads the selected entry off the main thread.
final class ClipboardHistoryScreen: ListScreenController, HeaderCustomizing {
    private static let allTypes = "all"
    private static let filters: [PickerOption<String>] = [
        PickerOption(value: allTypes, title: "All Types", icon: .symbol("list.bullet")),
        PickerOption(value: ClipboardKind.text.rawValue, title: "Text Only", icon: .symbol("T"), group: 1),
        PickerOption(value: ClipboardKind.image.rawValue, title: "Images Only", icon: .symbol("photo"), group: 1),
        PickerOption(value: ClipboardKind.file.rawValue, title: "Files Only", icon: .symbol("doc"), group: 1),
        PickerOption(value: ClipboardKind.link.rawValue, title: "Links Only", icon: .symbol("link"), group: 1),
        PickerOption(value: ClipboardKind.email.rawValue, title: "Emails Only", icon: .symbol("at"), group: 1),
        PickerOption(value: ClipboardKind.color.rawValue, title: "Colors Only", icon: .symbol("eyedropper"), group: 1)
    ]
    private static let dayFormat: DateFormatter = {
        let format = DateFormatter()
        format.dateStyle = .medium
        format.doesRelativeDateFormatting = true
        return format
    }()

    let repository: ClipboardRepository
    let searchPlaceholder = "Type to filter entries…"
    private let filterButton = PickerButton(identifier: "helm.clipboard.filter")
    private let detailModel = ClipboardDetailModel()
    private var searchText = ""
    private var kind: ClipboardKind?
    private var detailGeneration = 0
    /// True from a pin or delete until the list reloads, so a fast ↵ or ⌃X never acts on a row being deleted.
    var isChanging = false

    var headerAccessory: NSView { filterButton }

    init(repository: ClipboardRepository) {
        self.repository = repository
        super.init(title: "Clipboard History", icon: ClipboardCommands.icon, sectionTitle: "Clipboard History")
        filterButton.options = Self.filters
        filterButton.selected = Self.allTypes
        filterButton.onPick = { [unowned self] value in
            kind = ClipboardKind(rawValue: value)
            filter(searchText)
        }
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
        for subview in [emptyState, results, separator, detail] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            results.topAnchor.constraint(equalTo: container.topAnchor),
            results.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Tokens.listPadding),
            // The list pane takes 38% of the width, 285 of the 750 point panel; the list's own right padding holds
            // its scroller, so the rows end at 277 and the divider stands at 284 [V helm-vm2].
            results.widthAnchor.constraint(
                equalTo: container.widthAnchor, multiplier: 0.38, constant: -Tokens.listPadding
            ),
            emptyState.topAnchor.constraint(equalTo: container.topAnchor),
            emptyState.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            separator.leadingAnchor.constraint(equalTo: results.trailingAnchor, constant: -1),
            separator.topAnchor.constraint(equalTo: container.topAnchor),
            separator.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            separator.widthAnchor.constraint(equalToConstant: 1),
            detail.topAnchor.constraint(equalTo: container.topAnchor),
            // The footer pills float over the bottom of the screen, so the metadata ends above them.
            detail.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Tokens.footerHeight),
            detail.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            detail.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        view = container
    }

    /// ⌘P opens and closes the type filter.
    func openFilter() {
        filterButton.toggle()
    }

    override func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        loadViewIfNeeded()
        let entries: [ClipboardEntry]
        do {
            entries = try repository.entries(matching: text, kind: kind)
        } catch {
            ClipboardCommands.log.reportError("clipboard.search failed: \(error, privacy: .public)")
            entries = []
        }
        let row = { [repository] (entry: ClipboardEntry) in
            RootItem(clipboard: entry, imageFile: repository.imageFile(of: entry))
        }
        let pinned = ResultSection(kind: .results, title: "Pinned", rows: entries.filter(\.isPinned).map(row))
        let days = ClipboardDays.group(entries.filter { !$0.isPinned }).map { day in
            ResultSection(kind: .results, title: Self.dayFormat.string(from: day.day), rows: day.entries.map(row))
        }
        results.show(([pinned] + days).filter { !$0.rows.isEmpty }, keeping: kept)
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
