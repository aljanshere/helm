import AppKit
import HelmCore

/// The favorites as icons on the right of the compact search bar. A click runs the favorite. Past five, the fifth
/// place is "…", whose tooltip names the rest.
final class HeaderFavorites: NSStackView {
    /// App icons carry a margin, so 26 points draw about 21 points of artwork, 30 points apart.
    static let iconSize: CGFloat = 26
    static let maximumCount = 5
    static let trailingInset: CGFloat = 18

    var onRun: (RootItem) -> Void = { _ in }
    private var ids: [ItemID] = []
    private var items: [RootItem] = []

    init() {
        super.init(frame: .zero)
        orientation = .horizontal
        spacing = 4
        setAccessibilityIdentifier("helm.favorites")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isEmpty: Bool { ids.isEmpty }

    /// Rebuilds the icons only when the favorites changed, so showing the panel does no work here. Returns whether
    /// they changed.
    func show(_ items: [RootItem]) -> Bool {
        guard items.map(\.id) != ids else { return false }
        ids = items.map(\.id)
        arrangedSubviews.forEach { $0.removeFromSuperview() }
        let shown = items.count > Self.maximumCount ? Array(items.prefix(Self.maximumCount - 1)) : items
        for (index, item) in shown.enumerated() {
            let button = Self.button(image: nil, tooltip: "\(item.title) ⌘\(index + 1)")
            button.image = Self.icon(of: item) { [weak button] in button?.image = $0 }
            button.setAccessibilityLabel(item.title)
            button.target = self
            button.action = #selector(pressed)
            button.tag = index
            addArrangedSubview(button)
        }
        // ⌘1 to ⌘9 reach the first nine rows, which are the favorites.
        let rest = items.enumerated().dropFirst(shown.count).map { $1.title + ($0 < 9 ? " ⌘\($0 + 1)" : "") }
        if !rest.isEmpty {
            let ellipsis = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: nil)
            let more = Self.button(image: ellipsis, tooltip: rest.joined(separator: "\n"))
            more.contentTintColor = Tokens.textSecondary
            more.setAccessibilityLabel("More Favorites")
            addArrangedSubview(more)
        }
        self.items = shown
        return true
    }

    @objc private func pressed(_ sender: NSButton) {
        onRun(items[sender.tag])
    }

    private static func button(image: NSImage?, tooltip: String) -> NSButton {
        let button = HoverButton()
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyUpOrDown
        button.image = image
        button.toolTip = tooltip
        button.setAccessibilityIdentifier("helm.favorites.item")
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: iconSize),
            button.heightAnchor.constraint(equalToConstant: iconSize)
        ])
        return button
    }

    /// A file icon that is not cached yet comes later through `loaded`.
    private static func icon(of item: RootItem, loaded: @escaping @MainActor (NSImage) -> Void) -> NSImage? {
        switch item.icon {
        case .file(let url): IconCache.shared.icon(for: url, loaded: loaded)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): ContentIcon.thumbnail(url, loaded: loaded)
        case .window(let command): WindowIcon.image(command)
        }
    }
}
