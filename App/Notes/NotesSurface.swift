import AppKit
import NotesUI

/// The notes window's glass with `content` inside it, clipped to the window's corners. The tint was measured against
/// the reference over the same backdrop: black at 45 % in dark mode, white at 35 % in light mode. `Theme.windowShade`
/// darkens the top half on top of it.
final class NotesSurface: NSView {
    init(content: NSView) {
        super.init(frame: NSRect(x: 0, y: 0, width: Theme.windowWidth, height: 181))
        wantsLayer = true
        layer?.cornerRadius = Theme.windowRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let glass = StableGlass(frame: bounds)
        glass.autoresizingMask = [.width, .height]
        glass.cornerRadius = Theme.windowRadius
        glass.tintColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? .black.withAlphaComponent(0.45) : .white.withAlphaComponent(0.35)
        }
        content.frame = glass.bounds
        content.autoresizingMask = [.width, .height]
        glass.contentView = content
        addSubview(glass)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
