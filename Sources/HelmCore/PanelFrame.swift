import CoreGraphics

/// Where the launcher panel opens, in Cocoa screen coordinates (origin at the bottom left of the primary screen).
public enum PanelFrame {
    public static let size = CGSize(width: 750, height: 475)
    /// The search bar's height, the whole panel in compact mode.
    public static let compactHeight: CGFloat = 64

    /// `frame` at `size`'s height with its top-left corner kept, moved back inside `visible` when growing pushed it
    /// past the bottom.
    public static func resized(_ frame: CGRect, to size: PanelSize, visible: CGRect) -> CGRect {
        let height = size.height
        return clamped(CGRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height), to: visible)
    }

    /// The frame of the first screen under `point` by `NSMouseInRect` rules, else the first screen.
    public static func screen(under point: CGPoint, in screens: [CGRect]) -> CGRect? {
        screens.first { screen in
            point.x >= screen.minX && point.x < screen.maxX && point.y > screen.minY && point.y <= screen.maxY
        } ?? screens.first
    }

    /// The opening frame: the place `saved` from a drag (see `offset(of:on:)`), clamped into `visible`, else the
    /// default.
    public static func frame(for screen: CGRect, visible: CGRect, saved: CGPoint?) -> CGRect {
        guard let saved else { return frame(for: screen) }
        let origin = CGPoint(x: screen.minX + saved.x, y: screen.maxY - saved.y - size.height)
        return clamped(CGRect(origin: origin, size: size), to: visible)
    }

    /// A dragged panel's place, kept as its top-left corner's distance from the screen's top-left corner, so a moved
    /// screen keeps it.
    public static func offset(of frame: CGRect, on screen: CGRect) -> CGPoint {
        CGPoint(x: frame.minX - screen.minX, y: screen.maxY - frame.maxY)
    }

    /// Moves `frame` fully inside `visible`. A panel taller or wider than `visible` keeps its top and left edges in.
    public static func clamped(_ frame: CGRect, to visible: CGRect) -> CGRect {
        var frame = frame
        frame.origin.x = max(min(frame.minX, visible.maxX - frame.width), visible.minX)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        return frame
    }

    public static let snapDistance: CGFloat = 8

    public struct Drag: Equatable, Sendable {
        public let frame: CGRect
        /// Whether the panel's center sits on the screen's vertical or horizontal center line.
        public let onVerticalCenter: Bool
        public let onHorizontalCenter: Bool
    }

    /// A drag's frame: within `snapDistance` of a screen center line it snaps onto it, then it is clamped into
    /// `visible`.
    public static func dragged(_ frame: CGRect, screen: CGRect, visible: CGRect) -> Drag {
        var frame = frame
        if abs(frame.midX - screen.midX) <= snapDistance { frame.origin.x = screen.midX - frame.width / 2 }
        if abs(frame.midY - screen.midY) <= snapDistance { frame.origin.y = screen.midY - frame.height / 2 }
        frame = clamped(frame, to: visible)
        return Drag(
            frame: frame, onVerticalCenter: frame.midX == screen.midX, onHorizontalCenter: frame.midY == screen.midY
        )
    }

    public static func frame(for screen: CGRect) -> CGRect {
        let freeHeight = screen.height - size.height
        let topGap = ((screen.height < 855 ? 0.46 : 0.27) * freeHeight).rounded()
        return CGRect(
            x: (screen.minX + (screen.width - size.width) / 2).rounded(.down),
            y: screen.maxY - topGap - size.height,
            width: size.width,
            height: size.height
        )
    }
}
