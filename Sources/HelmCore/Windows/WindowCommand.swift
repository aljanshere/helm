import CoreGraphics

/// A move or resize of the frontmost window. Frames are in Cocoa screen coordinates (origin at the bottom left
/// of the primary screen, y up), and each screen is given as its `visibleFrame`.
public enum WindowCommand: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf, centerHalf
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case topThird, middleThird, bottomThird, topTwoThirds, bottomTwoThirds
    case centerTwoThirds, topCenterTwoThirds, bottomCenterTwoThirds
    case firstFourth, secondFourth, thirdFourth, lastFourth
    case firstThreeFourths, centerThreeFourths, lastThreeFourths
    case topFirstFourth, topSecondFourth, topThirdFourth, topLastFourth, topThreeFourths, bottomThreeFourths
    case topLeftQuarter, topRightQuarter, bottomLeftQuarter, bottomRightQuarter
    case topLeftSixth, topCenterSixth, topRightSixth, bottomLeftSixth, bottomCenterSixth, bottomRightSixth
    case maximize, almostMaximize, maximizeHeight, maximizeWidth, center, reasonableSize
    case makeLarger, makeSmaller
    case moveLeft, moveRight, moveUp, moveDown
    case nextDisplay, previousDisplay
    case toggleFullscreen
    case restore
    case minimize, minimizeOnDisplay
    /// Take typed points as arguments, see `resized(_:width:height:)` and `moved(_:to:screens:)`.
    case resizeWindow, moveWindow

    private static let reasonableSizeCap = CGSize(width: 1025, height: 900)
    /// Almost Maximize fills this fraction of each side of the visible frame, centered.
    private static let almostMaximizeScale = 0.9
    /// Make Larger and Make Smaller move each edge by this many points. Make Smaller stops at a quarter of each side
    /// of the visible frame.
    private static let resizeStep: CGFloat = 16

    private static let third = 1.0 / 3
    private static let sixth = 1.0 / 6

    /// Each tiling command's frame in fractions of the visible frame, y up.
    private static let tiles: [Self: CGRect] = [
        .leftHalf: CGRect(x: 0, y: 0, width: 0.5, height: 1),
        .rightHalf: CGRect(x: 0.5, y: 0, width: 0.5, height: 1),
        .topHalf: CGRect(x: 0, y: 0.5, width: 1, height: 0.5),
        .bottomHalf: CGRect(x: 0, y: 0, width: 1, height: 0.5),
        .centerHalf: CGRect(x: 0.25, y: 0, width: 0.5, height: 1),
        .firstThird: CGRect(x: 0, y: 0, width: third, height: 1),
        .centerThird: CGRect(x: third, y: 0, width: third, height: 1),
        .lastThird: CGRect(x: 2 * third, y: 0, width: third, height: 1),
        .firstTwoThirds: CGRect(x: 0, y: 0, width: 2 * third, height: 1),
        .lastTwoThirds: CGRect(x: third, y: 0, width: 2 * third, height: 1),
        .topThird: CGRect(x: 0, y: 2 * third, width: 1, height: third),
        .middleThird: CGRect(x: 0, y: third, width: 1, height: third),
        .bottomThird: CGRect(x: 0, y: 0, width: 1, height: third),
        .topTwoThirds: CGRect(x: 0, y: third, width: 1, height: 2 * third),
        .bottomTwoThirds: CGRect(x: 0, y: 0, width: 1, height: 2 * third),
        .centerTwoThirds: CGRect(x: sixth, y: 0, width: 2 * third, height: 1),
        .topCenterTwoThirds: CGRect(x: sixth, y: third, width: 2 * third, height: 2 * third),
        .bottomCenterTwoThirds: CGRect(x: sixth, y: 0, width: 2 * third, height: 2 * third),
        .firstFourth: CGRect(x: 0, y: 0, width: 0.25, height: 1),
        .secondFourth: CGRect(x: 0.25, y: 0, width: 0.25, height: 1),
        .thirdFourth: CGRect(x: 0.5, y: 0, width: 0.25, height: 1),
        .lastFourth: CGRect(x: 0.75, y: 0, width: 0.25, height: 1),
        .firstThreeFourths: CGRect(x: 0, y: 0, width: 0.75, height: 1),
        .centerThreeFourths: CGRect(x: 0.125, y: 0, width: 0.75, height: 1),
        .lastThreeFourths: CGRect(x: 0.25, y: 0, width: 0.75, height: 1),
        .topFirstFourth: CGRect(x: 0, y: 0.75, width: 1, height: 0.25),
        .topSecondFourth: CGRect(x: 0, y: 0.5, width: 1, height: 0.25),
        .topThirdFourth: CGRect(x: 0, y: 0.25, width: 1, height: 0.25),
        .topLastFourth: CGRect(x: 0, y: 0, width: 1, height: 0.25),
        .topThreeFourths: CGRect(x: 0, y: 0.25, width: 1, height: 0.75),
        .bottomThreeFourths: CGRect(x: 0, y: 0, width: 1, height: 0.75),
        .topLeftQuarter: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5),
        .topRightQuarter: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        .bottomLeftQuarter: CGRect(x: 0, y: 0, width: 0.5, height: 0.5),
        .bottomRightQuarter: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
        .topLeftSixth: CGRect(x: 0, y: 0.5, width: third, height: 0.5),
        .topCenterSixth: CGRect(x: third, y: 0.5, width: third, height: 0.5),
        .topRightSixth: CGRect(x: 2 * third, y: 0.5, width: third, height: 0.5),
        .bottomLeftSixth: CGRect(x: 0, y: 0, width: third, height: 0.5),
        .bottomCenterSixth: CGRect(x: third, y: 0, width: third, height: 0.5),
        .bottomRightSixth: CGRect(x: 2 * third, y: 0, width: third, height: 0.5)
    ]

    /// The part of the visible frame a tiling command fills, in fractions of it, y up. Nil for the other commands.
    public var tile: CGRect? { Self.tiles[self] }

    /// Each half command's sizes, in the order repeated runs step through them when cycling is on.
    private static let cycles: [Self: [Self]] = [
        .leftHalf: [.leftHalf, .firstTwoThirds, .firstThird],
        .rightHalf: [.rightHalf, .lastTwoThirds, .lastThird],
        .topHalf: [.topHalf, .topTwoThirds, .topThird],
        .bottomHalf: [.bottomHalf, .bottomTwoThirds, .bottomThird],
        .centerHalf: [.centerHalf, .centerTwoThirds, .centerThird]
    ]
    /// With display cycling, the tile a repeated command gives on the neighbor display, and which way that display
    /// lies along x.
    private static let crossings: [Self: (tile: Self, step: CGFloat)] = [
        .leftHalf: (.rightHalf, -1),
        .rightHalf: (.leftHalf, 1)
    ]
    /// How far a window may sit from a size of the cycle and still count as on it, because some apps round their
    /// height down by a point.
    private static let cycleTolerance: CGFloat = 2

    /// The frame `window` should take. Nil for `.restore`, whose frame the app remembers, for `.toggleFullscreen`
    /// and the minimize commands, which the app runs instead, when `screens` is empty, and when display cycling has
    /// no display left in the command's direction.
    public func frame(window: CGRect, screens: [CGRect], settings: WindowSettings = WindowSettings()) -> CGRect? {
        guard let visible = Self.screen(of: window, in: screens) else { return nil }
        if Self.tiles[self] != nil { return tiled(window, in: visible, among: screens, settings: settings) }
        if let edge = Self.pushes[self] { return Self.push(window, to: edge, in: visible) }
        switch self {
        case .nextDisplay: return Self.move(window, from: visible, by: 1, among: screens)
        case .previousDisplay: return Self.move(window, from: visible, by: -1, among: screens)
        case .maximize: return Self.place(CGRect(x: 0, y: 0, width: 1, height: 1), in: visible, settings: settings)
        default: return sized(window, in: visible)
        }
    }

    /// A window already on one size of its cycle takes the next one; any other window takes the first. With display
    /// cycling, a window already on a crossing command's tile takes the mirror tile on the neighbor display.
    private func tiled(_ window: CGRect, in visible: CGRect, among screens: [CGRect], settings: WindowSettings)
        -> CGRect? {
        let steps = settings.cycling == .sizes ? Self.cycles[self] ?? [self] : [self]
        let frames = steps.compactMap { Self.tiles[$0] }.map { Self.place($0, in: visible, settings: settings) }
        let isOn = { (frame: CGRect) in
            [frame.minX - window.minX, frame.minY - window.minY, frame.maxX - window.maxX, frame.maxY - window.maxY]
                .allSatisfy { abs($0) <= Self.cycleTolerance }
        }
        guard let index = frames.firstIndex(where: isOn) else { return frames[0] }
        guard settings.cycling == .displays, let crossing = Self.crossings[self], let tile = Self.tiles[crossing.tile]
        else { return frames[(index + 1) % frames.count] }
        return Self.neighbor(of: visible, step: crossing.step, among: screens).map {
            Self.place(tile, in: $0, settings: settings)
        }
    }

    /// The nearest screen wholly left (`step` -1) or right (`step` 1) of `source`, so a screen arranged above or
    /// below it never counts.
    private static func neighbor(of source: CGRect, step: CGFloat, among screens: [CGRect]) -> CGRect? {
        let beside = screens.filter { step < 0 ? $0.maxX <= source.minX : $0.minX >= source.maxX }
        let distance = { (screen: CGRect) in (abs(screen.midX - source.midX), abs(screen.midY - source.midY)) }
        return beside.min { distance($0) < distance($1) }
    }

    /// Where a window that kept another size than `given` goes, keeping its size. Along each axis it takes the same
    /// place in the room its screen leaves as `given` takes, so a window in a middle tile stays centered on it and
    /// one in an edge tile stays on that edge, whether it is larger or smaller than the tile. It starts at `given`'s
    /// left or top edge when `given` spans that axis of the screen.
    public static func placed(_ landed: CGRect, given: CGRect, screens: [CGRect]) -> CGRect {
        guard let visible = screen(of: given, in: screens) else { return landed }
        let roomX = visible.width - given.width
        let shareX = roomX > 0 ? (given.minX - visible.minX) / roomX : 0
        let roomY = visible.height - given.height
        let shareY = roomY > 0 ? (visible.maxY - given.maxY) / roomY : 0
        let left = (given.minX - (landed.width - given.width) * shareX).rounded()
        let top = (given.maxY + (landed.height - given.height) * shareY).rounded()
        return CGRect(origin: CGPoint(x: left, y: top - landed.height), size: landed.size)
    }

    /// The edge each move command pushes the window to, as a unit direction, y up.
    private static let pushes: [Self: CGVector] = [
        .moveLeft: CGVector(dx: -1, dy: 0),
        .moveRight: CGVector(dx: 1, dy: 0),
        .moveUp: CGVector(dx: 0, dy: 1),
        .moveDown: CGVector(dx: 0, dy: -1)
    ]

    private static func push(_ window: CGRect, to edge: CGVector, in visible: CGRect) -> CGRect {
        let fitted = clamped(window, in: visible)
        let shiftX = edge.dx < 0 ? visible.minX - fitted.minX : edge.dx > 0 ? visible.maxX - fitted.maxX : 0
        let shiftY = edge.dy < 0 ? visible.minY - fitted.minY : edge.dy > 0 ? visible.maxY - fitted.maxY : 0
        return fitted.offsetBy(dx: shiftX, dy: shiftY)
    }

    /// The frame of a command that picks a size, or nil for one that does not.
    private func sized(_ window: CGRect, in visible: CGRect) -> CGRect? {
        switch self {
        case .almostMaximize:
            let size = CGSize(
                width: (visible.width * Self.almostMaximizeScale).rounded(),
                height: (visible.height * Self.almostMaximizeScale).rounded()
            )
            return Self.centered(size, in: visible)
        case .maximizeHeight:
            return CGRect(x: window.minX, y: visible.minY, width: window.width, height: visible.height)
        case .maximizeWidth:
            return CGRect(x: visible.minX, y: window.minY, width: visible.width, height: window.height)
        case .makeLarger: return Self.clamped(window.insetBy(dx: -Self.resizeStep, dy: -Self.resizeStep), in: visible)
        case .makeSmaller:
            let size = CGSize(
                width: max(window.width - 2 * Self.resizeStep, (visible.width / 4).rounded()),
                height: max(window.height - 2 * Self.resizeStep, (visible.height / 4).rounded())
            )
            return CGRect(
                x: (window.midX - size.width / 2).rounded(),
                y: (window.midY - size.height / 2).rounded(),
                width: size.width,
                height: size.height
            )
        case .center:
            let size = CGSize(width: min(window.width, visible.width), height: min(window.height, visible.height))
            return Self.centered(size, in: visible)
        case .reasonableSize:
            let size = CGSize(
                width: min((visible.width * 0.6).rounded(), Self.reasonableSizeCap.width),
                height: min((visible.height * 0.6).rounded(), Self.reasonableSizeCap.height)
            )
            return Self.centered(size, in: visible)
        default: return nil
        }
    }

    /// The screen holding the largest part of `window`, else the first screen.
    static func screen(of window: CGRect, in screens: [CGRect]) -> CGRect? {
        let area = { (screen: CGRect) in
            let overlap = screen.intersection(window)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let best = screens.max(by: { area($0) < area($1) }), area(best) > 0 else { return screens.first }
        return best
    }

    /// Maps a rectangle in fractions of `visible` to points. Edges are rounded as offsets from the screen's origin,
    /// so adjacent tiles share an edge and a screen with a negative origin rounds like one at zero. An edge on the
    /// screen's edge moves in by the screen gap, any other edge by half the window gap.
    private static func place(_ unit: CGRect, in visible: CGRect, settings: WindowSettings) -> CGRect {
        let minX = (unit.minX * visible.width).rounded()
        let maxX = (unit.maxX * visible.width).rounded()
        let minY = (unit.minY * visible.height).rounded()
        let maxY = (unit.maxY * visible.height).rounded()
        let gap = { (onScreenEdge: Bool) in onScreenEdge ? settings.screenGap : settings.windowGap / 2 }
        let left = minX + gap(unit.minX == 0)
        let bottom = minY + gap(unit.minY == 0)
        let right = maxX - gap(unit.maxX > 0.999)
        let top = maxY - gap(unit.maxY > 0.999)
        return CGRect(x: visible.minX + left, y: visible.minY + bottom, width: right - left, height: top - bottom)
    }

    /// Shrinks `frame` to fit `visible`, then shifts it inside.
    private static func clamped(_ frame: CGRect, in visible: CGRect) -> CGRect {
        let width = min(frame.width, visible.width)
        let height = min(frame.height, visible.height)
        return CGRect(
            x: min(max(frame.minX, visible.minX), visible.maxX - width),
            y: min(max(frame.minY, visible.minY), visible.maxY - height),
            width: width,
            height: height
        )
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
