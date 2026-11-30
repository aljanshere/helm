import AppKit
import os
import SwiftUI

/// A progressive blur over whatever the window draws beneath it: `radius` at each edge, falling linearly to none at
/// `top` and `bottom` points from that edge. No public API blurs in-window content inside the glass, so this uses the
/// private `CABackdropLayer` and `CAFilter` `variableBlur` by Aljan's choice; when this macOS lacks either, it draws
/// nothing and the edges only fade.
struct EdgeBlur: NSViewRepresentable, Equatable {
    let top: CGFloat
    let bottom: CGFloat
    let radius: CGFloat

    func makeNSView(context: Context) -> BlurView {
        BlurView()
    }

    func updateNSView(_ view: BlurView, context: Context) {
        view.blur = self
    }

    final class BlurView: NSView {
        var blur = EdgeBlur(top: 0, bottom: 0, radius: 0) {
            didSet { if blur != oldValue { needsLayout = true } }
        }

        private let backdrop = VariableBlur.isAvailable
            ? (NSClassFromString("CABackdropLayer") as? CALayer.Type)?.init()
            : nil

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            if let backdrop { layer?.addSublayer(backdrop) }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func layout() {
            super.layout()
            guard let backdrop else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backdrop.frame = bounds
            backdrop.filters = VariableBlur.filter(
                height: bounds.height, top: blur.top, bottom: blur.bottom, radius: blur.radius
            ).map { [$0] }
            CATransaction.commit()
        }
    }
}

/// Core Animation's private variable blur, looked up at runtime.
@MainActor
enum VariableBlur {
    private static let filterClass = NSClassFromString("CAFilter") as? NSObject.Type

    static let isAvailable: Bool = {
        let types = filterClass?.perform(NSSelectorFromString("filterTypes"))?.takeUnretainedValue() as? [String]
        let available = NSClassFromString("CABackdropLayer") != nil && types?.contains("variableBlur") == true
        if !available {
            Logger(subsystem: "com.aljan.helm", category: "notes")
                .error("CABackdropLayer or the variableBlur CAFilter is missing: the notes edges fade without blur")
        }
        return available
    }()

    /// Blurs by `radius` where the mask is opaque, fading to none where it is clear.
    static func filter(height: CGFloat, top: CGFloat, bottom: CGFloat, radius: CGFloat) -> NSObject? {
        guard height >= 1, let mask = mask(height: height, top: top, bottom: bottom) else { return nil }
        let filter = filterClass?.perform(NSSelectorFromString("filterWithType:"), with: "variableBlur")?
            .takeUnretainedValue() as? NSObject
        filter?.setValue(radius, forKey: "inputRadius")
        filter?.setValue(mask, forKey: "inputMaskImage")
        filter?.setValue(true, forKey: "inputNormalizeEdges")
        return filter
    }

    /// One pixel wide, one row per point, top row first. Black with the strength as alpha, because CGImage rejects an
    /// alpha-only image with a colour space.
    private static func mask(height: CGFloat, top: CGFloat, bottom: CGFloat) -> CGImage? {
        let rows = Int(height.rounded(.up))
        let pixels = (0 ..< rows).flatMap { row -> [UInt8] in
            let point = CGFloat(row) + 0.5
            let strength = max(1 - point / max(top, 1), 1 - (height - point) / max(bottom, 1), 0)
            return [0, 0, 0, UInt8((min(strength, 1) * 255).rounded())]
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: 1, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
