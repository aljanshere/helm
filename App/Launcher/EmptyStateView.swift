import AppKit

final class EmptyStateView: NSView {
    init() {
        super.init(frame: .zero)
        let image = SymbolImageView()
        image.image = NSImage(systemSymbolName: "rectangle.and.text.magnifyingglass", accessibilityDescription: nil)
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 64, weight: .ultraLight)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.contentTintColor = Tokens.textTertiary

        let title = NSTextField(labelWithAttributedString: NSAttributedString(string: "No Results", attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textSecondary, .kern: 0.1
        ]))

        let stack = NSStackView(views: [image, title])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 100),
            image.heightAnchor.constraint(equalToConstant: 78),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
