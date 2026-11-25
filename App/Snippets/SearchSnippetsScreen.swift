import AppKit
import HelmCore

/// The snippet list with the selected snippet's text beside it, colored as in the editor.
final class SearchSnippetsScreen: ListScreenController {
    private static let listFraction: CGFloat = 0.4

    private let snippet: (ItemID) -> Snippet?
    private let detail = NSTextView(usingTextLayoutManager: true)
    private var panes: [NSView] = []

    init(snippet: @escaping (ItemID) -> Snippet?) {
        self.snippet = snippet
        super.init(title: "Search Snippets", icon: SnippetCommands.icon, sectionTitle: "Snippets")
        emptyList = EmptyList(
            title: "No Snippets Found",
            description: "Write faster by storing and inserting frequently used text.\n"
                + "Create your first snippet to get started.",
            create: .init(title: "Create Snippet", command: SnippetCommands.create, shortcut: .primaryAction)
        )
    }

    override func loadView() {
        super.loadView()
        let list = view
        let scroll = NSScrollView()
        detail.isEditable = false
        detail.drawsBackground = false
        detail.textContainerInset = NSSize(width: 12, height: 12)
        detail.isVerticallyResizable = true
        detail.autoresizingMask = [.width]
        detail.textContainer?.widthTracksTextView = true
        detail.setAccessibilityIdentifier("helm.snippets.detail")
        scroll.documentView = detail
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let divider = NSBox()
        divider.boxType = .separator
        let container = NSView()
        // The empty state spans both panes, which hide while it shows.
        for subview in [list, divider, scroll, emptyState] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(subview)
        }
        panes = [divider, scroll]
        NSLayoutConstraint.activate([
            emptyState.topAnchor.constraint(equalTo: container.topAnchor),
            emptyState.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            list.topAnchor.constraint(equalTo: container.topAnchor),
            list.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            list.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: Self.listFraction),
            divider.topAnchor.constraint(equalTo: container.topAnchor),
            divider.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: list.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        view = container
    }

    override func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        super.show(rows, section: title, keeping: kept)
        for pane in panes { pane.isHidden = rows.isEmpty }
        showDetail()
    }

    func showDetail() {
        let selected = results.selectedItem.flatMap { snippet($0.id) }
        detail.textStorage?.setAttributedString(
            selected.map { SnippetHighlighter.attributedString($0.text, language: $0.language) } ?? NSAttributedString()
        )
    }
}
