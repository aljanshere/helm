import AppKit
import SwiftUI

/// Reports whether the pointer is over the view, also when the view grows under a still pointer. A tracking area made
/// while the pointer is already inside never sends `mouseEntered`, and so never `mouseExited` either. `onHover` stops
/// reporting after the window resizes, or a window over it opens or closes, under the pointer, until the pointer
/// leaves the window and comes back, so every notes button lights through this instead.
struct PointerHover: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        TrackingView()
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onChange = onChange
    }

    final class TrackingView: NSView {
        var onChange: (Bool) -> Void = { _ in }
        private var isInside = false

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            let pointer = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
            let inside = pointer.map(bounds.contains) ?? false
            let options: NSTrackingArea.Options = inside
                ? [.mouseEnteredAndExited, .activeAlways, .assumeInside] : [.mouseEnteredAndExited, .activeAlways]
            addTrackingArea(NSTrackingArea(rect: bounds, options: options, owner: self))
            // AppKit asks during layout, which may run inside a SwiftUI update; the state change waits for it to end.
            Task { @MainActor [weak self] in self?.report(inside) }
        }

        override func mouseEntered(with event: NSEvent) { report(true) }
        override func mouseExited(with event: NSEvent) { report(false) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func report(_ inside: Bool) {
            guard inside != isInside else { return }
            isInside = inside
            onChange(inside)
        }
    }
}
