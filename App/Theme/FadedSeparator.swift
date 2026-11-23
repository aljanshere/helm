import AppKit

/// A 1-point `separator` line across its view that fades out at both ends: clear 4 points in from each edge, full
/// from 48 points in.
final class FadedSeparator: NSView {
    private static let clearInset: CGFloat = 4
    private static let fullInset: CGFloat = 48
    private let line = CAGradientLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        line.startPoint = CGPoint(x: 0, y: 0.5)
        line.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let color = Tokens.separator.cgColor
        line.colors = [color.copy(alpha: 0), color, color, color.copy(alpha: 0)].compactMap { $0 }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let width = max(bounds.width, 1)
        line.frame = CGRect(x: 0, y: ((bounds.height - 1) / 2).rounded(.down), width: bounds.width, height: 1)
        line.locations = [Self.clearInset, Self.fullInset, width - Self.fullInset, width - Self.clearInset]
            .map { NSNumber(value: Double(min(max($0 / width, 0), 1))) }
    }
}
