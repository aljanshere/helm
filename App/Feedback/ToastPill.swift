import AppKit
import ErrorReports

final class ToastPill: NSView {
    enum Style {
        case success, warning, failure

        var color: NSColor {
            switch self {
            case .success: Tokens.green
            case .warning: Tokens.yellow
            case .failure: Tokens.red
            }
        }
    }

    private let indicator = NSView()
    private let title = NSTextField(labelWithString: "")
    private var dismissal: DispatchWorkItem?
    var onHiddenChange: (Bool) -> Void = { _ in }

    override var isHidden: Bool {
        didSet { onHiddenChange(isHidden) }
    }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityIdentifier("helm.toast")
        wantsLayer = true
        indicator.wantsLayer = true
        indicator.layer?.cornerRadius = 4
        indicator.layer?.shadowOpacity = 1
        indicator.layer?.shadowRadius = 4
        indicator.layer?.shadowOffset = .zero
        let content = NSStackView(views: [indicator, title])
        content.spacing = Tokens.buttonPadding + Tokens.buttonTitlePadding
        content.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = content
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        NSLayoutConstraint.activate([
            indicator.widthAnchor.constraint(equalToConstant: 8),
            indicator.heightAnchor.constraint(equalToConstant: 8),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(equalToConstant: Tokens.pillHeight)
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A failure is also reported, with the literal text and the caller as its site.
    func show(_ text: ReportMessage, style: Style, fileID: StaticString = #fileID,
              function: StaticString = #function, line: Int = #line) {
        if style == .failure {
            ErrorReports.record(.toast, .warning, text, site: .init(fileID: fileID, function: function, line: line))
        }
        let text = text.shown
        dismissal?.cancel()
        let color = style.color
        effectiveAppearance.performAsCurrentDrawingAppearance {
            indicator.layer?.backgroundColor = color.cgColor
            indicator.layer?.shadowColor = color.cgColor
        }
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.actionText)
        setAccessibilityLabel(text)
        let wasHidden = isHidden
        isHidden = false
        if wasHidden { slideIn() } else { alphaValue = 1 }
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.toastStay - Motion.toastOut, execute: work)
    }

    func dismiss() {
        dismissal?.cancel()
        isHidden = true
    }

    /// Fades in while it slides down `Motion.toastRise` points into place; under Reduce Motion it shows at once.
    private func slideIn() {
        alphaValue = 1
        guard !Motion.isReduced, let layer else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.y")
        slide.fromValue = Motion.toastRise
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        let group = CAAnimationGroup()
        group.animations = [slide, fade]
        group.duration = Motion.toastIn
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(group, forKey: "slideIn")
    }

    private func fadeOut() {
        Motion.animate(Motion.toastOut, { animator().alphaValue = 0 }, completion: { [weak self] in
            guard let self, self.alphaValue == 0 else { return }
            self.isHidden = true
        })
    }
}
