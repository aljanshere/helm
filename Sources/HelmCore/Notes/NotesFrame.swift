import CoreGraphics

/// Where the notes window shows, in Cocoa screen coordinates (origin at the bottom left of the primary screen).
public enum NotesFrame {
    public struct Screen: Equatable, Sendable {
        public let frame: CGRect
        public let visible: CGRect

        public init(frame: CGRect, visible: CGRect) {
            self.frame = frame
            self.visible = visible
        }
    }

    /// The window shows on `active`, the screen under the pointer. A `saved` frame already on `active` stays. One on
    /// another screen moves to the same place relative to the visible frames, keeps its size unless it does not fit,
    /// and stays inside `active.visible`. A frame on no screen in `screens` is centered on `active`.
    public static func placed(_ saved: CGRect, active: Screen, screens: [Screen]) -> CGRect {
        let size = CGSize(
            width: min(saved.width, active.visible.width), height: min(saved.height, active.visible.height)
        )
        guard let old = screen(of: saved, in: screens) else {
            return CGRect(
                x: active.visible.midX - size.width / 2, y: active.visible.midY - size.height / 2,
                width: size.width, height: size.height
            )
        }
        if old == active { return saved }
        let fractionX = (saved.minX - old.visible.minX) / old.visible.width
        let fractionY = (old.visible.maxY - saved.maxY) / old.visible.height
        let top = active.visible.maxY - fractionY * active.visible.height
        let frame = CGRect(
            x: active.visible.minX + fractionX * active.visible.width, y: top - size.height,
            width: size.width, height: size.height
        )
        return PanelFrame.clamped(frame, to: active.visible)
    }

    /// The screen that holds most of `frame`, as AppKit picks `NSWindow.screen`, or nil when it is on none.
    static func screen(of frame: CGRect, in screens: [Screen]) -> Screen? {
        let areas = screens.map { screen -> (Screen, CGFloat) in
            let overlap = frame.intersection(screen.frame)
            return (screen, overlap.isNull ? 0 : overlap.width * overlap.height)
        }
        guard let best = areas.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        return best.0
    }
}
