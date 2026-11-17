import AppKit

final class PanelSurface: NSVisualEffectView {
    init(cornerRadius: CGFloat = Tokens.windowRadius) {
        super.init(frame: .zero)
        material = .headerView
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
