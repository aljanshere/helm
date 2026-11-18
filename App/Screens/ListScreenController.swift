import AppKit
import HelmCore

/// A screen on the navigation stack. The launcher's search header and footer stay; the screen fills the space
/// between them.
@MainActor
protocol PushedScreen: NSViewController {
    var navigationTitle: String { get }
    var icon: HelmCore.IconRef { get }
}

class ListScreenController: NSViewController, PushedScreen {
    let navigationTitle: String
    let icon: HelmCore.IconRef
    let results = ResultsTableView()
    let emptyState = EmptyStateView()
    private let sectionTitle: String
    private let matcher = Matcher()
    private var items: [RootItem] = []
    private var searchText = ""

    init(title: String, icon: HelmCore.IconRef, sectionTitle: String) {
        navigationTitle = title
        self.icon = icon
        self.sectionTitle = sectionTitle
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
            results.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Tokens.listPadding)
        ])
        view = container
    }

    /// Keeps `kept` selected when it is still listed, so an edit or a duplicate selects its row.
    func setItems(_ items: [RootItem], keeping kept: ItemID? = nil) {
        self.items = items
        filter(searchText, keeping: kept ?? results.selectedItem?.id)
    }

    func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        let rows = Matcher.normalize(text).isEmpty
            ? items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            : matcher.matches(for: text, in: items).sorted { lhs, rhs in
                lhs.match.score != rhs.match.score
                    ? lhs.match.score > rhs.match.score
                    : lhs.item.title.localizedStandardCompare(rhs.item.title) == .orderedAscending
            }.map(\.item)
        show(rows, section: sectionTitle, keeping: kept)
    }

    func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        let sections = rows.isEmpty ? [] : [ResultSection(kind: .results, title: title, rows: rows)]
        loadViewIfNeeded()
        results.show(sections, keeping: kept)
        results.isHidden = rows.isEmpty
        emptyState.isHidden = !rows.isEmpty
    }
}
