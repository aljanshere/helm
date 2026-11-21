import AppKit
import HelmCore

/// A screen on the navigation stack. The launcher's search header and footer stay; the screen fills the space
/// between them.
@MainActor
protocol PushedScreen: NSViewController {
    var navigationTitle: String { get }
    var icon: HelmCore.IconRef { get }
}

/// A screen that refreshes its rows each time the launcher shows over it.
@MainActor
protocol PanelShowObserver {
    func panelWillShow()
}

class ListScreenController: NSViewController, PushedScreen {
    let navigationTitle: String
    let icon: HelmCore.IconRef
    let results = ResultsTableView()
    let emptyState = EmptyStateView()
    /// Shown instead of "No Results" while the screen holds no items at all.
    var emptyList: EmptyList?
    private let sectionTitle: String
    private let sortsByTitle: Bool
    private let matcher = Matcher()
    private var items: [RootItem] = []
    private var searchText = ""

    /// The header hides its field then, and ↵ runs the empty list's create command.
    var isShowingEmptyList: Bool { emptyList != nil && items.isEmpty }

    /// Without `sortsByTitle`, an empty search keeps the items in the order `setItems` gave them.
    init(title: String, icon: HelmCore.IconRef, sectionTitle: String, sortsByTitle: Bool = true) {
        navigationTitle = title
        self.icon = icon
        self.sectionTitle = sectionTitle
        self.sortsByTitle = sortsByTitle
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let container = NSView()
        for subview in [emptyState, results] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            emptyState.topAnchor.constraint(equalTo: container.topAnchor),
            emptyState.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            results.topAnchor.constraint(equalTo: container.topAnchor),
            results.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Tokens.listPadding),
            results.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        view = container
    }

    /// Keeps `kept` selected when it is still listed, so an edit or a duplicate selects its row. Without `kept`, the
    /// row the user moved to stays, else the top row is selected.
    func setItems(_ items: [RootItem], keeping kept: ItemID? = nil) {
        self.items = items
        filter(searchText, keeping: kept ?? results.pickedItem)
    }

    func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        guard Matcher.normalize(text).isEmpty else {
            let rows = matcher.matches(for: text, in: items).sorted { lhs, rhs in
                lhs.match.score != rhs.match.score
                    ? lhs.match.score > rhs.match.score
                    : lhs.item.title.localizedStandardCompare(rhs.item.title) == .orderedAscending
            }.map(\.item)
            return show(rows, section: sectionTitle, keeping: kept)
        }
        let rows = sortsByTitle
            ? items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            : items
        show(rows, section: sectionTitle, keeping: kept)
    }

    func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        let sections = rows.isEmpty ? [] : [ResultSection(kind: .results, title: title, rows: rows)]
        loadViewIfNeeded()
        results.show(sections, keeping: kept)
        results.isHidden = rows.isEmpty
        emptyState.isHidden = !rows.isEmpty
        emptyState.show(isShowingEmptyList ? emptyList : nil)
    }
}
