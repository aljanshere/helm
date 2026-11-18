import NotesCore
import SwiftUI

public enum Theme {
    // the target app --radius-window-macos-26 (notes window) and the action panel radius.
    public static let windowRadius: CGFloat = 26
    public static let panelRadius: CGFloat = 18

    // Editor sizes at zoom 1, from the target app's text-statistics CSS.
    public static let bodySize: CGFloat = 14
    public static let h1Size: CGFloat = 22
    public static let h2Size: CGFloat = 18
    public static let h3Size: CGFloat = 16
    public static let codeSize: CGFloat = 12.5
    // the target app notes-editor padding: space-4 vertical, space-16 horizontal.
    public static let editorInset = CGSize(width: 16, height: 4)

    // ponytail: system placeholders until the T17 parity pass picks the target app's palette.
    public static let foreground = Color.primary
    public static let secondary = Color.secondary
    /// Selected menu row fill.
    public static let selection = Color.primary.opacity(0.1)
    /// Follows the macOS accent colour (System Settings › Appearance).
    public static let accent = Color(nsColor: .controlAccentColor)
}

public extension View {
    /// ui.ts `--zoom` on `.scaled-tokens`: chrome laid out at zoom 1 in 1/zoom of the space, then scaled up.
    func zoomed(by settings: NotesCore.Settings) -> some View {
        modifier(ZoomModifier(settings: settings))
    }
}

private struct ZoomModifier: ViewModifier {
    let settings: NotesCore.Settings

    func body(content: Content) -> some View {
        let zoom = CGFloat(settings.zoom)
        ZoomLayout(zoom: zoom) { content.scaleEffect(zoom, anchor: .topLeading) }
    }
}

/// Sizes its single subview at 1/zoom and reports it at zoom; the subview's `scaleEffect` draws it at that size.
private struct ZoomLayout: Layout {
    let zoom: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let unscaled = ProposedViewSize(
            width: proposal.width.map { $0 / zoom }, height: proposal.height.map { $0 / zoom }
        )
        let size = subviews.first?.sizeThatFits(unscaled) ?? .zero
        return CGSize(width: size.width * zoom, height: size.height * zoom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = ProposedViewSize(width: bounds.width / zoom, height: bounds.height / zoom)
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: size)
    }
}
