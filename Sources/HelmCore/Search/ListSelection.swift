import CoreGraphics

/// The selected row of a result list. It follows the top row until the user moves it, so rows that arrive late
/// never leave ↵ on a weaker row. After the user moves it, it stays on the user's row while that row is listed.
public struct ListSelection: Equatable, Sendable {
    /// The row the user moved to, or a row the list kept on purpose. Nil while the selection follows the top row.
    public private(set) var picked: ItemID?
    /// Set by `hold`: the held row stays picked even after it leaves the rows, and nothing else is selected, until the
    /// user moves or a new search starts.
    public private(set) var isHeld = false
    /// Set where ↵ acts on a row that must be the user's own: the user's row that leaves the rows is then held, as
    /// `hold` holds it, so the top row never takes its place.
    public var holdsLeftRows = false

    public init() {}

    /// Selects `kept` when it is listed, else the top row. Pass `picked` as `kept` when the rows change under the
    /// same search, and nil for a new search. While held, or under `holdsLeftRows`, a missing `kept` selects nothing.
    public mutating func show(_ rows: [ItemID], keeping kept: ItemID?) -> ItemID? {
        if isHeld || holdsLeftRows, let kept {
            picked = kept
            return rows.contains(kept) ? kept : nil
        }
        isHeld = false
        picked = kept.flatMap { rows.contains($0) ? $0 : nil }
        return picked ?? rows.first
    }

    public mutating func userMoved(to row: ItemID?) {
        picked = row
        isHeld = false
    }

    /// Keeps `row` as the selection after an action that may end it, so a row that moves into its place is never
    /// selected for the user.
    public mutating func hold(_ row: ItemID) {
        picked = row
        isHeld = true
    }

    /// Where an arrow press lands while the user scrolled the selected row fully out of view: on the hovered row, else
    /// on the first fully visible row going down or the last going up. Nil while any part of the selection shows, so
    /// the press moves from it as usual. `visible` lists the fully visible rows from the top.
    public static func arrowStart<Row>(selectionShows: Bool, visible: [Row], hovered: Row?, down: Bool) -> Row? {
        guard !selectionShows, !visible.isEmpty else { return nil }
        return hovered ?? (down ? visible.first : visible.last)
    }

    /// Whether a row or cell counts as fully visible for `arrowStart`. Layout can leave a frame up to a point past the
    /// visible rect, as the last grid column's half point is, and that frame still shows to the eye.
    public static func showsFully(_ frame: CGRect, in shown: CGRect) -> Bool {
        shown.insetBy(dx: -1, dy: -1).contains(frame)
    }
}
