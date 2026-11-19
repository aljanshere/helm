import AppKit

/// The text field for every editable field, so its placeholder, caret, and typed text share one baseline.
final class InputField: NSTextField {
    override static var cellClass: AnyClass? {
        get { InputFieldCell.self }
        set { _ = newValue }
    }
}

/// In single-line mode AppKit draws a non-system font on the baseline of a 13-point system font, in the cell and in the
/// field editor's placeholder, while the caret and typed text use the font's own ascender. The flag is also what turns
/// typed or pasted line breaks into spaces, which the field editor asks for while editing and outside drawing, so only
/// that question gets single-line mode.
private final class InputFieldCell: NSTextFieldCell {
    override var usesSingleLineMode: Bool {
        get {
            super.usesSingleLineMode && NSGraphicsContext.current == nil
                && (controlView as? NSTextField)?.currentEditor() != nil
        }
        set { super.usesSingleLineMode = newValue }
    }
}
