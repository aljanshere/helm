import NotesCore
import SwiftUI

public enum Theme {
    // The notes window radius and the action panel radius.
    public static let windowRadius: CGFloat = 28
    public static let panelRadius: CGFloat = 18
    /// The notes window's width at first use; its height follows the text.
    public static let windowWidth: CGFloat = 440

    // Editor sizes at zoom 1, measured from rendered text widths.
    public static let bodySize: CGFloat = 14.5
    public static let h1Size: CGFloat = 25.2
    public static let h2Size: CGFloat = 20.5
    public static let h3Size: CGFloat = 16.25
    public static let codeSize: CGFloat = 12.5
    /// Body line height: 1.4 × the body size, the space between wrapped lines of one paragraph.
    public static let bodyLineHeight: CGFloat = 20.3
    // Editor padding: 4 vertical, 24 horizontal, so text starts 29 points in from the window edge.
    public static let editorInset = CGSize(width: 24, height: 4)

    // shortcut: system placeholder colors until a palette pass picks Helm's own.
    public static let foreground = Color.primary
    public static let secondary = Color.secondary
    /// Selected menu row fill.
    public static let selection = Color.primary.opacity(0.1)
    /// A button's fill under the pointer, as the launcher's `selection5`.
    public static let hover = Color.primary.opacity(0.05)
    /// A pressed button's fill over its `selection` fill, one more 5 % step.
    public static let pressed = Color.primary.opacity(0.15)
    /// Settings › Theme's accent. A view body that reads it draws again when it changes.
    public static var accent: Color { Color(nsColor: Accent.shared.color ?? .controlAccentColor) }

    /// Puts the accent on `textView`'s text selection. AppKit asks a window for its field editor often, so an
    /// unchanged accent sets nothing and draws nothing again.
    @MainActor public static func applySelectionAccent(to textView: NSTextView) {
        let selection = Accent.shared.color?.withAlphaComponent(0.45) ?? .selectedTextBackgroundColor
        if textView.selectedTextAttributes[.backgroundColor] as? NSColor != selection {
            textView.selectedTextAttributes[.backgroundColor] = selection
        }
    }
}

/// The accent Settings › Theme picks for every Helm window; nil follows the macOS accent color.
@Observable
public final class Accent: @unchecked Sendable {
    // shortcut: unchecked, because Helm reads and writes it on the main thread only; draw code off the main actor
    // (TextKit fragments, the styler) reads it too, so it cannot be @MainActor without touching those.
    public static let shared = Accent()
    public var color: NSColor?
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
