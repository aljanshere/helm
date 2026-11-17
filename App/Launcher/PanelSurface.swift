import AppKit

final class PanelSurface: NSVisualEffectView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .headerView
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = Tokens.windowRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
