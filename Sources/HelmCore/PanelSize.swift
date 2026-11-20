import CoreGraphics

/// How the launcher opens, from Settings > General > Window Mode.
public enum WindowMode: String, CaseIterable, Sendable {
    case `default`, compact
}

/// The launcher panel's height. In compact mode the panel is the search bar alone while root search is empty; a
/// query, a pushed screen, or ↑ or ↓ (which reveal the list) grow it to the full panel.
public enum PanelSize: Equatable, Sendable {
    case compact, expanded

    public init(mode: WindowMode, query: String, isPushed: Bool, listRevealed: Bool) {
        let searchBarOnly = mode == .compact && query.isEmpty && !isPushed && !listRevealed
        self = searchBarOnly ? .compact : .expanded
    }

    public var height: CGFloat {
        switch self {
        case .compact: PanelFrame.compactHeight
        case .expanded: PanelFrame.size.height
        }
    }
}
