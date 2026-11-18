import AppKit
import HelmCore

/// Up to 3 inline fields after the search text, one per argument of the selected item. The typed values stay while
/// the same item with the same arguments stays selected.
final class ArgumentFieldsView: NSStackView {
    private static let height: CGFloat = 30
    private static let padding: CGFloat = 8
    /// 3 fields at this width leave the search field about 190 points of the 750-point panel.
    private static let maxWidth: CGFloat = 140
    private static let font = Tokens.inter(size: 14, weight: 400)

    let fields: [NSTextField]
    private let boxes: [NSView]
    private let widths: [NSLayoutConstraint]
    private(set) var item: ItemID?
    private var arguments: [LinkTemplate.Argument] = []

    init() {
        fields = (0..<LinkTemplate.argumentLimit).map { index in
            let field = NSTextField()
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.font = Self.font
            field.textColor = Tokens.textPrimary
            field.setAccessibilityIdentifier("helm.argument.\(index)")
            field.translatesAutoresizingMaskIntoConstraints = false
            return field
        }
        boxes = fields.map { field in
            let box = ArgumentBox()
            box.addSubview(field)
            NSLayoutConstraint.activate([
                box.heightAnchor.constraint(equalToConstant: Self.height),
                field.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: Self.padding),
                field.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -Self.padding),
                field.centerYAnchor.constraint(equalTo: box.centerYAnchor)
            ])
            return box
        }
        widths = fields.map { $0.widthAnchor.constraint(equalToConstant: 0) }
        super.init(frame: .zero)
        NSLayoutConstraint.activate(widths)
        orientation = .horizontal
        spacing = 8
        boxes.forEach(addArrangedSubview)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var visibleFields: ArraySlice<NSTextField> {
        fields.prefix(arguments.count)
    }

    /// One value per argument, in the template's order.
    var values: [String] {
        visibleFields.map(\.stringValue)
    }

    func clear() {
        fields.forEach { $0.stringValue = "" }
    }

    /// A new item or new arguments clear the typed values.
    func show(_ arguments: [LinkTemplate.Argument], for item: ItemID?) {
        guard item != self.item || arguments != self.arguments else { return }
        self.item = arguments.isEmpty ? nil : item
        self.arguments = arguments
        for (index, field) in fields.enumerated() {
            field.stringValue = ""
            boxes[index].isHidden = index >= arguments.count
            guard index < arguments.count else { continue }
            let title = arguments[index].name ?? "Argument"
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            field.placeholderAttributedString = NSAttributedString(string: title, attributes: [
                .font: Self.font, .foregroundColor: Tokens.textPlaceholder, .paragraphStyle: paragraph
            ])
            field.setAccessibilityLabel(title)
            let width = ceil(field.placeholderAttributedString?.size().width ?? 0) + 4
            widths[index].constant = min(max(60, width), Self.maxWidth)
        }
        isHidden = arguments.isEmpty
    }
}

/// The rounded border of one argument field.
private final class ArgumentBox: NSView {
    override var wantsUpdateLayer: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func updateLayer() {
        layer?.borderColor = Tokens.border.cgColor
        layer?.backgroundColor = Tokens.surface.cgColor
    }
}
