import AppKit

/// The ⌘1 to ⌘9 number a row or cell shows while ⌘ is held alone.
final class NumberHint: NSView {
    private static let duration = 0.12
    private static let hiddenScale: CGFloat = 0.9

    private(set) var number: Int?
    /// Called with whether the hint shows, when that changes.
    var onShownChange: (Bool) -> Void = { _ in }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        isHidden = true
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityIdentifier("helm.numberHint")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Shows `number`, or hides for nil. Showing or hiding fades and scales over 0.12 s, at once under Reduce Motion.
    func show(_ number: Int?, animated: Bool = true) {
        guard number != self.number else { return }
        let wasShown = self.number != nil
        self.number = number
        if let number {
            subviews.forEach { $0.removeFromSuperview() }
            let cap = Keycap(String(number))
            cap.translatesAutoresizingMaskIntoConstraints = false
            addSubview(cap)
            NSLayoutConstraint.activate([
                cap.topAnchor.constraint(equalTo: topAnchor),
                cap.bottomAnchor.constraint(equalTo: bottomAnchor),
                cap.leadingAnchor.constraint(equalTo: leadingAnchor),
                cap.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
            setAccessibilityValue(String(number))
        }
        let shows = number != nil
        guard shows != wasShown else { return }
        onShownChange(shows)
        fade(in: shows, animated: animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private func fade(in shows: Bool, animated: Bool) {
        isHidden = false
        alphaValue = shows ? 1 : 0
        guard animated, let layer else {
            isHidden = !shows
            return
        }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        var small = CATransform3DMakeTranslation(center.x, center.y, 0)
        small = CATransform3DScale(small, Self.hiddenScale, Self.hiddenScale, 1)
        small = CATransform3DTranslate(small, -center.x, -center.y, 0)
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = shows ? 0 : 1
        opacity.toValue = shows ? 1 : 0
        let scale = CABasicAnimation(keyPath: "transform")
        scale.fromValue = shows ? small : CATransform3DIdentity
        scale.toValue = shows ? CATransform3DIdentity : small
        let group = CAAnimationGroup()
        group.animations = [opacity, scale]
        group.duration = Self.duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.number == nil else { return }
                self.isHidden = true
            }
        }
        layer.add(group, forKey: "numberHint")
        CATransaction.commit()
    }
}

/// A row or cell that can show its ⌘1 to ⌘9 number.
protocol NumberHinting: NSView {
    var numberHint: NumberHint { get }
}

extension NumberHinting {
    /// Places the hint at the row's trailing end, where a type label ends.
    func addNumberHint() {
        addSubview(numberHint)
        NSLayoutConstraint.activate([
            numberHint.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            numberHint.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
}
