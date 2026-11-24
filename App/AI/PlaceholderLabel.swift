import AppKit

/// A placeholder drawn over a text view. Clicks pass through to the text view under it, so a click on the
/// placeholder focuses the text view.
final class PlaceholderLabel: NSTextField {
    convenience init(_ text: String) {
        self.init(wrappingLabelWithString: text)
        isSelectable = false
    }

    /// Puts the placeholder on the text view's first line, inside the text view, so it stays on the caret's line
    /// however the text view scrolls or resizes. Set the text view's inset and line padding first.
    func show(in textView: NSTextView) {
        translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(self)
        // Accessibility does not see a text view's subviews, so VoiceOver reads the hint from the text view.
        textView.setAccessibilityPlaceholderValue(stringValue)
        let inset = textView.textContainerInset
        let trailing = trailingAnchor.constraint(equalTo: textView.trailingAnchor)
        // The text view has no width before its scroll view lays it out.
        trailing.priority = .defaultHigh
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: textView.topAnchor, constant: inset.height),
            leadingAnchor.constraint(
                equalTo: textView.leadingAnchor,
                constant: inset.width + (textView.textContainer?.lineFragmentPadding ?? 0)
            ),
            trailing
        ])
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

extension NSWindow {
    /// Tab and ⇧Tab in AI Chat's text views move to the next or previous field instead of typing a tab.
    func moveFocus(for selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertTab(_:)): selectNextKeyView(nil)
        case #selector(NSResponder.insertBacktab(_:)): selectPreviousKeyView(nil)
        default: return false
        }
        return true
    }
}
