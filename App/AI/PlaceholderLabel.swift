import AppKit

/// A placeholder drawn over a text view. Clicks pass through to the text view under it, so a click on the
/// placeholder focuses the text view.
final class PlaceholderLabel: NSTextField {
    convenience init(_ text: String) {
        self.init(wrappingLabelWithString: text)
        isSelectable = false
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
