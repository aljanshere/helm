import AppKit
import HelmCore

/// A plain `NSImageView` adds the symbol's alignment insets.
final class SymbolImageView: NSImageView {
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

    // NSImageView reports its frame outset by 1 point to Accessibility.
    override func accessibilityFrame() -> NSRect {
        NSAccessibility.screenRect(fromView: self, rect: bounds)
    }
}

final class SearchHeader: NSView, NSTextFieldDelegate {
    static let rootPlaceholder = "Search for apps or commands…"

    let field = NSTextField()
    var onEscape: () -> Void = {}
    var onBack: () -> Void = {}
    var onChange: () -> Void = {}
    var onShortcut: (Shortcut) -> Bool = { _ in false }
    var onDeleteInEmptyField: () -> Void = {}
    private let logo = SymbolImageView()
    private let backButton = NSButton()

    /// The field editor turns keys like ↑, ⌃P, and ↵ into commands before the panel sees them, so a command is read
    /// back as the key that sent it. Keypad Enter and ⇧↵ also send `insertNewline:`, so they act as ↵.
    static func shortcut(in textView: NSTextView, for selector: Selector) -> Shortcut? {
        guard !textView.hasMarkedText(), let event = NSApp.currentEvent, event.type == .keyDown else { return nil }
        if let shortcut = ShortcutTable.shortcut(for: KeyCombo(event: event)) { return shortcut }
        return selector == #selector(NSResponder.insertNewline(_:)) ? .primaryAction : nil
    }

    init() {
        super.init(frame: .zero)
        let font = Tokens.inter(size: 18, weight: 350)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.font = font
        field.textColor = Tokens.textPrimary
        setPlaceholder(Self.rootPlaceholder)
        field.delegate = self
        field.setAccessibilityIdentifier("helm.search")

        logo.image = NSImage(systemSymbolName: "helm", accessibilityDescription: "Helm")
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.contentTintColor = Tokens.textTertiary

        backButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")
        backButton.isBordered = false
        backButton.contentTintColor = Tokens.textSecondary
        backButton.toolTip = "Esc to go back, ⌘Esc to go to root search"
        backButton.target = self
        backButton.action = #selector(backPressed)
        backButton.setAccessibilityIdentifier("helm.back")
        backButton.isHidden = true

        let hairline = NSBox()
        hairline.boxType = .custom
        hairline.borderWidth = 0
        hairline.fillColor = Tokens.separator

        for view in [logo, backButton, field, hairline] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Tokens.headerHeight),
            logo.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.headerPadding),
            logo.centerYAnchor.constraint(equalTo: centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: Tokens.logoSize),
            logo.heightAnchor.constraint(equalToConstant: Tokens.logoSize),
            backButton.centerXAnchor.constraint(equalTo: logo.centerXAnchor),
            backButton.centerYAnchor.constraint(equalTo: logo.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: Tokens.logoSize),
            backButton.heightAnchor.constraint(equalToConstant: Tokens.logoSize),
            field.leadingAnchor.constraint(equalTo: logo.trailingAnchor, constant: Tokens.headerGap),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.headerPadding),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            hairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: bottomAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(isPushed: Bool, showsField: Bool, placeholder: String) {
        logo.isHidden = isPushed
        backButton.isHidden = !isPushed
        field.isHidden = !showsField
        setPlaceholder(placeholder)
    }

    private func setPlaceholder(_ text: String) {
        field.placeholderAttributedString = NSAttributedString(string: text, attributes: [
            .font: Tokens.inter(size: 18, weight: 350), .foregroundColor: Tokens.textPlaceholder, .kern: -0.1
        ])
    }

    @objc private func backPressed() {
        onBack()
    }

    func controlTextDidChange(_ notification: Notification) {
        onChange()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(deleteBackward(_:)), field.stringValue.isEmpty, !textView.hasMarkedText() {
            onDeleteInEmptyField()
            return true
        }
        guard selector == #selector(cancelOperation(_:)) else {
            guard let shortcut = Self.shortcut(in: textView, for: selector) else { return false }
            return onShortcut(shortcut)
        }
        // A dead key commits its accent before passing Esc on, so hasMarkedText() is already false here.
        if let marked = (textView.window as? LauncherPanel)?.markedRangeAtKeyDown {
            textView.insertText("", replacementRange: marked)
        } else {
            onEscape()
        }
        return true
    }
}
