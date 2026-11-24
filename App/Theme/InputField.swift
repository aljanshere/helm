import AppKit
import NotesUI

/// The text field for every editable field, so its placeholder, caret, and typed text share one baseline.
final class InputField: NSTextField {
    override static var cellClass: AnyClass? {
        get { InputFieldCell.self }
        set { _ = newValue }
    }

    /// Extra space after each character, in points, for typed text both while and after editing. Set `font` and
    /// `textColor` first.
    var tracking: CGFloat {
        get { (cell as? InputFieldCell)?.tracking ?? 0 }
        set {
            (cell as? InputFieldCell)?.tracking = newValue
            stringValue = stringValue
        }
    }

    /// The field editor drops the tracking from the text it inserts after the first character.
    override func textDidChange(_ notification: Notification) {
        super.textDidChange(notification)
        guard let editor = currentEditor() else { return }
        (cell as? InputFieldCell)?.track(editor)
    }
}

/// In single-line mode AppKit draws a non-system font on the baseline of a 13-point system font, in the cell and in the
/// field editor's placeholder, while the caret and typed text use the font's own ascender. The flag is also what turns
/// typed or pasted line breaks into spaces, which the field editor asks for while editing and outside drawing, so only
/// that question gets single-line mode.
private final class InputFieldCell: NSTextFieldCell {
    var tracking: CGFloat = 0

    /// Ending an edit sets the plain string, so the tracking is applied here rather than once.
    override var stringValue: String {
        get { super.stringValue }
        set {
            guard tracking != 0, let font else {
                super.stringValue = newValue
                return
            }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .kern: tracking]
            attributes[.foregroundColor] = textColor
            attributedStringValue = NSAttributedString(string: newValue, attributes: attributes)
        }
    }

    /// The field editor gets the plain string, so its text and typing attributes take the tracking here.
    override func select(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: rect, in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength
        )
        track(textObj)
    }

    override func edit(
        withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?
    ) {
        super.edit(withFrame: rect, in: controlView, editor: textObj, delegate: delegate, event: event)
        track(textObj)
    }

    /// AppKit resets the shared field editor's selection colors here at each edit start. The window's
    /// `fieldEditor(_:for:)` is no place for the accent: every label asks it while the window's key state changes.
    override func setUpFieldEditorAttributes(_ textObj: NSText) -> NSText {
        let editor = super.setUpFieldEditorAttributes(textObj)
        if let editor = editor as? NSTextView { Theme.applySelectionAccent(to: editor) }
        return editor
    }

    func track(_ editor: NSText) {
        guard tracking != 0, let editor = editor as? NSTextView, let storage = editor.textStorage else { return }
        editor.typingAttributes[.kern] = tracking
        storage.addAttribute(.kern, value: tracking, range: NSRange(location: 0, length: storage.length))
    }

    override var usesSingleLineMode: Bool {
        get {
            super.usesSingleLineMode && NSGraphicsContext.current == nil
                && (controlView as? NSTextField)?.currentEditor() != nil
        }
        set { super.usesSingleLineMode = newValue }
    }
}
