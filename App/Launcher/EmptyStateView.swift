import AppKit
import HelmCore

/// What a list screen shows while it holds no items at all, such as "No Snippets Found" with a Create Snippet button.
/// A search that matches nothing still shows "No Results".
struct EmptyList {
    struct Create {
        let title: String
        let command: CommandID
        /// The key the footer names; ↵ also creates while the list is empty.
        let shortcut: Shortcut
    }

    let title: String
    /// Line breaks are kept, so each line ends where the text says.
    let description: String
    let create: Create?
}

final class EmptyStateView: NSView {
    var onCreate: () -> Void = {}
    private let noResults: NSStackView
    private let list: NSStackView
    private let title = NSTextField(labelWithString: "")
    private let details = NSTextField(labelWithString: "")
    private let button = EmptyStateButton()

    init() {
        let image = SymbolImageView()
        image.image = NSImage(systemSymbolName: "rectangle.and.text.magnifyingglass", accessibilityDescription: nil)
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 64, weight: .ultraLight)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.contentTintColor = Tokens.textTertiary
        let label = NSAttributedString(string: "No Results", attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textSecondary, .kern: 0.1
        ])
        noResults = NSStackView(views: [image, NSTextField(labelWithAttributedString: label)])
        noResults.spacing = 24
        let art = EmptyListArt()
        list = NSStackView(views: [art, title, details, button])
        list.setCustomSpacing(36.5, after: art)
        list.setCustomSpacing(8, after: title)
        list.setCustomSpacing(22.5, after: details)
        super.init(frame: .zero)
        details.alignment = .center
        details.maximumNumberOfLines = 0
        button.onClick = { [unowned self] in onCreate() }
        for stack in [noResults, list] {
            stack.orientation = .vertical
            stack.alignment = .centerX
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
        }
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 100),
            image.heightAnchor.constraint(equalToConstant: 78),
            noResults.centerXAnchor.constraint(equalTo: centerXAnchor),
            noResults.centerYAnchor.constraint(equalTo: centerYAnchor),
            list.centerXAnchor.constraint(equalTo: centerXAnchor),
            // Centered on the whole panel, header included, so it sits half a header above this view's middle.
            list.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.headerHeight / 2 + 1)
        ])
        show(nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Nil shows "No Results".
    func show(_ empty: EmptyList?) {
        noResults.isHidden = empty != nil
        list.isHidden = empty == nil
        guard let empty else { return }
        title.attributedStringValue = NSAttributedString(string: empty.title, attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textSecondary, .kern: 0.1
        ])
        let lines = NSMutableParagraphStyle()
        lines.alignment = .center
        lines.minimumLineHeight = 16
        lines.maximumLineHeight = 16
        details.attributedStringValue = NSAttributedString(string: empty.description, attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textTertiary, .kern: 0.1,
            .paragraphStyle: lines
        ])
        button.title = empty.create?.title ?? ""
        button.isHidden = empty.create == nil
    }
}

/// A window with a magnifying glass over its top left corner.
private final class EmptyListArt: NSView {
    /// 100 wide with 10 empty on the right, so the art sits 5 left of the text's center line.
    private static let size = NSSize(width: 100, height: 65)
    /// The window fills the bottom right; the glass's 40-point ring covers its top left corner.
    private static let window = NSRect(x: 10, y: 0, width: 80, height: 52)
    private static let lens = NSRect(x: 3.5, y: 29, width: 32.5, height: 32.5)
    private let windowLayer = CALayer()
    private let lensLayer = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        windowLayer.cornerRadius = 4
        windowLayer.frame = Self.window
        // The title bar: its bottom edge 10 below the window's top, and three window buttons.
        let titleBarEdge = CALayer()
        titleBarEdge.frame = NSRect(x: 0, y: Self.window.height - 11, width: Self.window.width, height: 1)
        titleBarEdge.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        windowLayer.addSublayer(titleBarEdge)
        for index in 0..<3 {
            let button = CALayer()
            button.frame = NSRect(x: 3 + CGFloat(index) * 6, y: Self.window.height - 6.5, width: 3, height: 3)
            button.cornerRadius = 1.5
            button.backgroundColor = NSColor.white.withAlphaComponent(0.25).cgColor
            windowLayer.addSublayer(button)
        }
        lensLayer.cornerRadius = Self.lens.width / 2
        lensLayer.frame = Self.lens
        layer?.addSublayer(windowLayer)
        layer?.addSublayer(lensLayer)
        let glass = SymbolImageView()
        glass.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        glass.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 52, weight: .regular)
        glass.imageScaling = .scaleProportionallyUpOrDown
        glass.contentTintColor = Tokens.textSecondary
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        // The symbol image pads its glyph by about 6 points, so the image starts that far outside the art.
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.size.width),
            heightAnchor.constraint(equalToConstant: Self.size.height),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -6),
            glass.topAnchor.constraint(equalTo: topAnchor, constant: -6),
            glass.widthAnchor.constraint(equalToConstant: 61),
            glass.heightAnchor.constraint(equalToConstant: 61)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        windowLayer.backgroundColor = Tokens.surface.cgColor
        // The lens tints what lies under it, as `border` does.
        lensLayer.backgroundColor = Tokens.border.cgColor
    }
}

/// The empty list's create button, drawn as a focused field: a 2 point ring around the surface fill.
private final class EmptyStateButton: NSControl {
    var onClick: () -> Void = {}
    private let label = NSTextField(labelWithString: "")
    /// The footer buttons' hover and pressed fills, over the surface fill.
    private let overlay = CALayer()
    private var isHovered = false {
        didSet { if isHovered != oldValue { needsDisplay = true } }
    }
    private var isPressed = false {
        didSet { if isPressed != oldValue { needsDisplay = true } }
    }

    var title = "" {
        didSet {
            label.attributedStringValue = NSAttributedString(string: title, attributes: [
                .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textPrimary, .kern: 0.1
            ])
            setAccessibilityLabel(title)
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = Tokens.focusRingWidth
        overlay.cornerRadius = 10
        // Under the label's layer, which AppKit adds later.
        overlay.zPosition = -1
        layer?.addSublayer(overlay)
        // The panel never activates Helm, so the area has to track while another app is active.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 17.5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -17.5),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 36)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("helm.emptyState.create")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    /// The fills switch in one frame, as the footer buttons' do.
    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer?.backgroundColor = Tokens.surface.cgColor
        layer?.borderColor = Tokens.focusRing.cgColor
        overlay.backgroundColor = isPressed ? Tokens.selection10.cgColor : isHovered ? Tokens.selection5.cgColor : nil
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        overlay.frame = bounds
        CATransaction.commit()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    /// A button hidden, or a panel hidden, under the pointer gets no exit event, so either clears the hover.
    override func viewDidHide() {
        super.viewDidHide()
        isHovered = false
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowResignedKey), name: NSWindow.didResignKeyNotification, object: window
        )
    }

    @objc private func windowResignedKey() {
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
    }

    /// Runs on release inside, as a button does.
    override func mouseUp(with event: NSEvent) {
        defer { isPressed = false }
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
