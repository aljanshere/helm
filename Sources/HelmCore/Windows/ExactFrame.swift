import CoreGraphics
import Foundation

/// The frames Resize Window and Move Window give from the points typed in their arguments.
extension WindowCommand {
    /// The window keeps its top left corner and takes the typed size. Nil unless both are positive numbers.
    public static func resized(_ window: CGRect, width: String, height: String) -> CGRect? {
        guard let width = points(width), let height = points(height), width > 0, height > 0 else { return nil }
        return CGRect(x: window.minX, y: window.maxY - height, width: width, height: height)
    }

    /// The typed "x,y" is the top left corner, in points from the top left of the window's screen, y down. Nil
    /// when the text is not two numbers or there is no screen.
    public static func moved(_ window: CGRect, to position: String, screens: [CGRect]) -> CGRect? {
        let parts = position.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
        guard parts.count == 2, let left = points(parts[0]), let down = points(parts[1]),
              let visible = screen(of: window, in: screens) else { return nil }
        let origin = CGPoint(x: visible.minX + left, y: visible.maxY - down - window.height)
        return CGRect(origin: origin, size: window.size)
    }

    private static func points(_ text: String) -> CGFloat? {
        Double(text.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? CGFloat($0) : nil }
    }
}
