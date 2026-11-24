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

/// A pushed screen with its own search placeholder and a dropdown at the header's right end, such as a filter.
@MainActor
protocol HeaderCustomizing {
    var searchPlaceholder: String { get }
    var headerAccessory: NSView { get }
    /// ⌘P opens and closes the dropdown.
    func openFilter()
}

final class SearchHeader: NSView, NSTextFieldDelegate {
    static let rootPlaceholder = "Search for apps or commands…"
    /// The Quick AI keycap ends 20 from the header's right edge, 4 further in than the header padding [V helm-vm2].
    private static let quickAIHintInset: CGFloat = 20

    let field = InputField()
    var onEscape: () -> Void = {}
    var onBack: () -> Void = {}
    var onChange: () -> Void = {}
    var onShortcut: (Shortcut) -> Bool = { _ in false }
    var onDeleteInEmptyField: () -> Void = {}
    let arguments = ArgumentFieldsView()
    private let quickAIHint = NSStackView(views: [NSTextField(labelWithString: "Quick AI"), Keycap("⇥", size: 20)])
    private let logo = SymbolImageView()
    private let backButton = HoverButton()
    private lazy var quickAIHintWidth = quickAIHint.fittingSize.width + Tokens.headerGap
    /// Tab completes a typed path and never opens Quick AI for one, so the hint names that in place of Quick AI.
    var tabCompletes = false {
        didSet {
            guard tabCompletes != oldValue else { return }
            let title = tabCompletes ? "Complete" : "Quick AI"
            (quickAIHint.views.first as? NSTextField)?.stringValue = title
            quickAIHint.setAccessibilityLabel("\(title) ⇥")
            quickAIHintWidth = quickAIHint.fittingSize.width + Tokens.headerGap
            updateQuickAIHint()
        }
    }
    let favorites = HeaderFavorites()
    /// The compact search bar shows the favorites in place of the Quick AI hint.
    var showsFavorites = false {
        didSet { if showsFavorites != oldValue { updateQuickAIHint() } }
    }
    private var placeholder = rootPlaceholder
    private var accessory: NSView?
    /// Below required, so a header accessory's required edge stops the field short of it.
    private lazy var fillsHeader = {
        let constraint = field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.headerPadding)
        constraint.priority = .init(999)
        return constraint
    }()
    private lazy var fitsText = field.widthAnchor.constraint(equalToConstant: 0)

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

        for view in [logo, backButton, field, arguments, quickAIHint, favorites] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        layoutArguments()
        layoutQuickAIHint()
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
            field.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func layoutArguments() {
        arguments.fields.forEach { $0.delegate = self }
        // Below the window's stay-put priority, so a long query shrinks the field instead of widening the panel.
        fitsText.priority = .init(NSLayoutConstraint.Priority.windowSizeStayPut.rawValue - 1)
        field.setContentCompressionResistancePriority(fitsText.priority, for: .horizontal)
        // Below required, so the hidden fields never fight the field that fills the header.
        let fitsHeader = arguments.trailingAnchor.constraint(
            lessThanOrEqualTo: trailingAnchor, constant: -Tokens.headerPadding
        )
        fitsHeader.priority = .init(999)
        NSLayoutConstraint.activate([
            fillsHeader,
            fitsHeader,
            arguments.leadingAnchor.constraint(equalTo: field.trailingAnchor, constant: Tokens.headerGap),
            arguments.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    func show(isPushed: Bool, showsField: Bool, placeholder: String) {
        logo.isHidden = isPushed
        backButton.isHidden = !isPushed
        field.isHidden = !showsField
        self.placeholder = placeholder
        setPlaceholder(placeholder)
        updateQuickAIHint()
    }

    func setAccessory(_ view: NSView?) {
        guard view !== accessory else { return }
        accessory?.removeFromSuperview()
        accessory = view
        guard let view else { return }
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.headerPadding),
            view.centerYAnchor.constraint(equalTo: centerYAnchor),
            field.trailingAnchor.constraint(lessThanOrEqualTo: view.leadingAnchor, constant: -Tokens.headerGap)
        ])
    }

    private func layoutQuickAIHint() {
        if let label = quickAIHint.views.first as? NSTextField {
            // The target's hint reads 1 wider and 0.5 higher [V m1-vm1]; a 1-point baseline offset centers 0.5 higher.
            label.attributedStringValue = NSAttributedString(string: "Quick AI", attributes: [
                .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textTertiary, .kern: 0.12,
                .baselineOffset: 1
            ])
        }
        quickAIHint.spacing = 8
        quickAIHint.isHidden = true
        quickAIHint.setAccessibilityElement(true)
        quickAIHint.setAccessibilityRole(.staticText)
        quickAIHint.setAccessibilityLabel("Quick AI ⇥")
        quickAIHint.setAccessibilityIdentifier("helm.quickAI")
        favorites.isHidden = true
        NSLayoutConstraint.activate([
            quickAIHint.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.quickAIHintInset),
            quickAIHint.centerYAnchor.constraint(equalTo: centerYAnchor),
            favorites.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -HeaderFavorites.trailingInset),
            favorites.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    /// Tab opens Quick AI in root search, unless argument fields take it. The search field stops short of the hint,
    /// so a long query never runs under it.
    private func updateQuickAIHint() {
        let atRoot = backButton.isHidden && arguments.visibleFields.isEmpty
        favorites.isHidden = !atRoot || !showsFavorites
        quickAIHint.isHidden = !atRoot || showsFavorites
        let hintWidth = if !favorites.isHidden {
            favorites.fittingSize.width + HeaderFavorites.trailingInset - Tokens.headerPadding + Tokens.headerGap
        } else {
            quickAIHint.isHidden ? 0 : quickAIHintWidth + Self.quickAIHintInset - Tokens.headerPadding
        }
        let constant = -Tokens.headerPadding - hintWidth
        if fillsHeader.constant != constant { fillsHeader.constant = constant }
    }

    func setFavorites(_ items: [RootItem]) {
        if favorites.show(items) { updateQuickAIHint() }
    }

    /// With arguments, the search field shrinks to its text so the fields follow it, and its placeholder becomes the
    /// item's title. Focus in a field that goes away returns to the search field.
    func showArguments(_ list: [LinkTemplate.Argument], for item: RootItem?) {
        let focused = arguments.fields.firstIndex { $0.currentEditor() != nil }
        arguments.show(list, for: item?.id)
        fillsHeader.isActive = list.isEmpty
        fitsText.isActive = !list.isEmpty
        setPlaceholder(list.isEmpty ? placeholder : item?.title ?? placeholder)
        updateQuickAIHint()
        fitField()
        if let focused, focused >= list.count { field.selectText(nil) }
    }

    /// Moves focus along the search field and the argument fields. Returns false when no argument fields show.
    func moveFocus(by offset: Int) -> Bool {
        let chain = [field] + arguments.visibleFields
        guard chain.count > 1 else { return false }
        let current = chain.firstIndex { $0.currentEditor() != nil } ?? 0
        let target = chain[min(max(current + offset, 0), chain.count - 1)]
        // makeFirstResponder selects all, so the next Backspace would erase the whole value.
        guard window?.makeFirstResponder(target) == true else { return true }
        target.currentEditor()?.selectedRange = NSRange(location: (target.stringValue as NSString).length, length: 0)
        return true
    }

    private func fitField() {
        guard fitsText.isActive else { return }
        let text = field.stringValue.isEmpty ? field.placeholderAttributedString?.string ?? "" : field.stringValue
        let width = NSAttributedString(string: text, attributes: [.font: field.font ?? NSFont.systemFont(ofSize: 18)])
            .size().width
        fitsText.constant = ceil(width) + 8
    }

    private func setPlaceholder(_ text: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        field.placeholderAttributedString = NSAttributedString(string: text, attributes: [
            .font: Tokens.inter(size: 18, weight: 350), .foregroundColor: Tokens.textPlaceholder, .kern: 0.1,
            .paragraphStyle: paragraph
        ])
    }

    @objc private func backPressed() {
        onBack()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSTextField === field else { return }
        // A hidden field, as on an empty list, keeps the keyboard but takes no text, so Esc pops at once.
        guard !field.isHidden else { return field.stringValue = "" }
        onChange()
        fitField()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(deleteBackward(_:)), (control as? NSTextField)?.stringValue.isEmpty == true,
           !textView.hasMarkedText() {
            if control === field {
                onDeleteInEmptyField()
            } else {
                _ = moveFocus(by: -1)
            }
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
