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
    let field = NSTextField()
    var onEscape: () -> Void = {}
    var onChange: () -> Void = {}
    var onShortcut: (Shortcut) -> Bool = { _ in false }

    /// The field editor turns ↑, ↓, ⌃P, ⌃N, ⌘↑, ⌘↓, and ↵ into these commands before the panel sees the key.
    static let shortcuts: [Selector: Shortcut] = [
        #selector(NSResponder.moveUp(_:)): .previousRow,
        #selector(NSResponder.moveDown(_:)): .nextRow,
        #selector(NSResponder.moveToBeginningOfDocument(_:)): .previousSection,
        #selector(NSResponder.moveToEndOfDocument(_:)): .nextSection,
        #selector(NSResponder.insertNewline(_:)): .primaryAction
    ]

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
        field.placeholderAttributedString = NSAttributedString(string: "Search for apps or commands…", attributes: [
            .font: font, .foregroundColor: Tokens.textPlaceholder, .kern: -0.1
        ])
        field.delegate = self
        field.setAccessibilityIdentifier("helm.search")

        let logo = SymbolImageView()
        logo.image = NSImage(systemSymbolName: "helm", accessibilityDescription: "Helm")
        logo.imageScaling = .scaleProportionallyUpOrDown
        logo.contentTintColor = Tokens.textTertiary

        let hairline = NSBox()
        hairline.boxType = .custom
        hairline.borderWidth = 0
        hairline.fillColor = Tokens.separator

        for view in [logo, field, hairline] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Tokens.headerHeight),
            logo.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.headerPadding),
            logo.centerYAnchor.constraint(equalTo: centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: Tokens.logoSize),
            logo.heightAnchor.constraint(equalToConstant: Tokens.logoSize),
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

    func controlTextDidChange(_ notification: Notification) {
        onChange()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(cancelOperation(_:)) else {
            guard !textView.hasMarkedText(), let shortcut = Self.shortcuts[selector] else { return false }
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
