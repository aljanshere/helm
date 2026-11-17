import CoreGraphics

/// Where the launcher panel opens, in Cocoa screen coordinates (origin at the bottom left of the primary screen).
public enum PanelFrame {
    public static let size = CGSize(width: 750, height: 475)

    /// The frame of the first screen under `point` by `NSMouseInRect` rules, else the first screen.
    public static func screen(under point: CGPoint, in screens: [CGRect]) -> CGRect? {
        screens.first { screen in
            point.x >= screen.minX && point.x < screen.maxX && point.y > screen.minY && point.y <= screen.maxY
        } ?? screens.first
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
