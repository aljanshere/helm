import AppKit
import HelmCore

final class Keycap: NSView {
    /// Between two keycaps of one shortcut in the footer and its tooltip, a 20-point pitch as measured.
    static let gap: CGFloat = 2
    static let glyphs = [
        "ctrl": "⌃", "opt": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↵", "esc": "⎋", "tab": "⇥", "space": "␣",
        "delete": "⌫", "up": "↑", "down": "↓", "left": "←", "right": "→"
    ]

    static func caps(for keys: KeyCombo) -> [Keycap] {
        keys.description.split(separator: "+").map { Keycap(glyphs[String($0)] ?? $0.uppercased()) }
    }

    private let label: NSTextField

    /// `size` is the keycap's height and least width; the Quick AI hint's is 20 [V helm-vm2].
    init(_ key: String, size: CGFloat = 18) {
        label = NSTextField(labelWithAttributedString: NSAttributedString(string: key, attributes: Tokens.keycapText))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 4
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)
        let snug = widthAnchor.constraint(equalToConstant: size)
        snug.priority = .defaultLow
        NSLayoutConstraint.activate([
            snug,
            heightAnchor.constraint(equalToConstant: size),
            widthAnchor.constraint(greaterThanOrEqualToConstant: size),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 4)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A tooltip's keycaps are filled, have no border, and draw their glyph in the primary text color.
    var isFilled = false {
        didSet {
            var text = Tokens.keycapText
            text[.foregroundColor] = isFilled ? Tokens.textPrimary : Tokens.textSecondary
            label.attributedStringValue = NSAttributedString(string: label.stringValue, attributes: text)
            needsDisplay = true
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.borderWidth = isFilled ? 0 : 1
        layer?.borderColor = Tokens.border.cgColor
        layer?.backgroundColor = isFilled ? Tokens.selection10.cgColor : nil
    }
}
