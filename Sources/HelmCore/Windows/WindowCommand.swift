import CoreGraphics

/// A move or resize of the frontmost window. Frames are in Cocoa screen coordinates (origin at the bottom left
/// of the primary screen, y up), and each screen is given as its `visibleFrame`.
public enum WindowCommand: CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case topLeftQuarter, topRightQuarter, bottomLeftQuarter, bottomRightQuarter
    case maximize, center, reasonableSize
    case nextDisplay, previousDisplay
    case restore

    private static let reasonableSizeCap = CGSize(width: 1025, height: 900)

    private static let third = 1.0 / 3

    /// Each tiling command's frame in fractions of the visible frame, y up.
    private static let tiles: [Self: CGRect] = [
        .leftHalf: CGRect(x: 0, y: 0, width: 0.5, height: 1),
        .rightHalf: CGRect(x: 0.5, y: 0, width: 0.5, height: 1),
        .topHalf: CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
        .bottomHalf: CGRect(x: 0, y: 0, width: 1, height: 0.5),
        .firstThird: CGRect(x: 0, y: 0, width: third, height: 1),
        .centerThird: CGRect(x: third, y: 0, width: third, height: 1),
        .lastThird: CGRect(x: 2 * third, y: 0, width: third, height: 1),
        .firstTwoThirds: CGRect(x: 0, y: 0, width: 2 * third, height: 1),
        .lastTwoThirds: CGRect(x: third, y: 0, width: 2 * third, height: 1),
        .topLeftQuarter: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5),
        .topRightQuarter: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        .bottomLeftQuarter: CGRect(x: 0, y: 0, width: 0.5, height: 0.5),
        .bottomRightQuarter: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
    ]

    /// The part of the visible frame a tiling command fills, in fractions of it, y up. Nil for the other commands.
    public var tile: CGRect? { Self.tiles[self] }

    /// The frame `window` should take. Nil for `.restore`, whose frame the app remembers, and when `screens` is empty.
    public func frame(window: CGRect, screens: [CGRect]) -> CGRect? {
        guard let visible = Self.screen(of: window, in: screens) else { return nil }
        if let tile = Self.tiles[self] { return Self.place(tile, in: visible) }
        switch self {
        case .maximize: return visible
        case .center:
            let size = CGSize(width: min(window.width, visible.width), height: min(window.height, visible.height))
            return Self.centered(size, in: visible)
        case .reasonableSize:
            let size = CGSize(
                width: min((visible.width * 0.6).rounded(), Self.reasonableSizeCap.width),
                height: min((visible.height * 0.6).rounded(), Self.reasonableSizeCap.height)
            )
            return Self.centered(size, in: visible)
        case .nextDisplay: return Self.move(window, from: visible, by: 1, among: screens)
        case .previousDisplay: return Self.move(window, from: visible, by: -1, among: screens)
        default: return nil
        }
    }

    /// The screen holding the largest part of `window`, else the first screen.
    private static func screen(of window: CGRect, in screens: [CGRect]) -> CGRect? {
        let area = { (screen: CGRect) in
            let overlap = screen.intersection(window)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let best = screens.max(by: { area($0) < area($1) }), area(best) > 0 else { return screens.first }
        return best
    }

    /// Maps a rectangle in fractions of `visible` to points. Edges are rounded as offsets from the screen's origin,
    /// so adjacent tiles share an edge and a screen with a negative origin rounds like one at zero.
    private static func place(_ unit: CGRect, in visible: CGRect) -> CGRect {
        let minX = (unit.minX * visible.width).rounded()
        let maxX = (unit.maxX * visible.width).rounded()
        let minY = (unit.minY * visible.height).rounded()
        let maxY = (unit.maxY * visible.height).rounded()
        return CGRect(x: visible.minX + minX, y: visible.minY + minY, width: maxX - minX, height: maxY - minY)
    }

    private static func centered(_ size: CGSize, in visible: CGRect) -> CGRect {
        CGRect(
            x: visible.minX + ((visible.width - size.width) / 2).rounded(),
            y: visible.minY + ((visible.height - size.height) / 2).rounded(),
            width: size.width,
            height: size.height
        )
    }

    /// Keeps the frame relative to its visible frame on the neighbor screen. Screens are ordered left to right,
    /// then top to bottom, and the order wraps around. The offset and the size are each rounded once, so a move to
    /// a larger screen and back lands on the starting frame.
    private static func move(_ window: CGRect, from source: CGRect, by step: Int, among screens: [CGRect]) -> CGRect? {
        let ordered = screens.sorted { ($0.minX, -$0.maxY) < ($1.minX, -$1.maxY) }
        guard let index = ordered.firstIndex(of: source) else { return nil }
        let target = ordered[(index + step + ordered.count) % ordered.count]
        let scaleX = target.width / source.width
        let scaleY = target.height / source.height
        return CGRect(
            x: target.minX + ((window.minX - source.minX) * scaleX).rounded(),
            y: target.minY + ((window.minY - source.minY) * scaleY).rounded(),
            width: (window.width * scaleX).rounded(),
            height: (window.height * scaleY).rounded()
        )
    }
}
