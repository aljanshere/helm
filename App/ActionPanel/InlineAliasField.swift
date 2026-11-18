import AppKit
import HelmCore

/// The ⌘K editor behind Set Alias. ↵ saves (an empty field clears the alias), Esc goes back to the actions.
final class InlineAliasField: NSView, NSTextFieldDelegate {
    static let height: CGFloat = 112
    private static let hint = "Lowercase letters, digits, and spaces"

    /// Returns an error to show, or nil once the alias is saved.
    var onSubmit: (String) -> String? = { _ in nil }
    var onBack: () -> Void = {}

    private let field = NSTextField()
    private let message = NSTextField(labelWithString: "")

    init(itemTitle: String, alias: Alias?) {
        super.init(frame: .zero)
        let title = NSTextField(labelWithAttributedString: NSAttributedString(
            string: "Set Alias for \(itemTitle)", attributes: Tokens.sectionText
        ))
        field.font = Tokens.inter(size: 13, weight: 400)
        field.textColor = Tokens.textPrimary
        field.stringValue = alias?.text ?? ""
        field.placeholderString = "Alias"
        field.focusRingType = .none
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.delegate = self
        field.setAccessibilityIdentifier("helm.actionPanel.alias")
        message.setAccessibilityIdentifier("helm.actionPanel.aliasMessage")
        show(Self.hint, isError: false)
        for subview in [title, field, message] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        let inset = Tokens.listPadding + Tokens.rowPadding
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: Tokens.sectionGapAbove + Tokens.listPadding),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            field.topAnchor.constraint(equalTo: title.bottomAnchor, constant: Tokens.sectionGapBelow),
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            message.topAnchor.constraint(equalTo: field.bottomAnchor, constant: Tokens.sectionGapBelow),
            message.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            message.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -inset)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(field)
    }

    private func show(_ text: String, isError: Bool) {
        message.attributedStringValue = NSAttributedString(
            string: text, attributes: isError ? Tokens.errorText : Tokens.secondaryText
        )
    }

    func controlTextDidChange(_ notification: Notification) {
        show(Self.hint, isError: false)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(cancelOperation(_:)):
            onBack()
        case #selector(insertNewline(_:)):
            if let error = onSubmit(field.stringValue) { show(error, isError: true) }
        default:
            return false
        }
        return true
    }
}
