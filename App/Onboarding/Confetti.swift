import AppKit
import QuartzCore

/// Full-screen confetti for about 2 s when onboarding ends, in a window that clicks pass through. Skipped under
/// Reduce Motion.
@MainActor
enum Confetti {
    private static let burst: TimeInterval = 0.25
    private static let duration: TimeInterval = 2.2
    /// Pieces are drawn at 2x, so they stay sharp on Retina screens at their size in points.
    private nonisolated static let imageScale: CGFloat = 2
    private static var window: NSWindow?

    static func show(on screen: NSScreen?) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let screen = screen ?? NSScreen.main else { return }
        window?.close()
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        let emitter = emitter(width: screen.frame.width, top: screen.frame.height)
        view.layer?.addSublayer(emitter)
        window.contentView = view
        window.orderFrontRegardless()
        self.window = window
        DispatchQueue.main.asyncAfter(deadline: .now() + burst) { emitter.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            window.close()
            if Self.window === window { Self.window = nil }
        }
    }

    /// A burst over the screen's top 40 %, so pieces cover the screen at once and then fall through all of it.
    private static func emitter(width: CGFloat, top: CGFloat) -> CAEmitterLayer {
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .rectangle
        emitter.emitterPosition = CGPoint(x: width / 2, y: top * 0.8)
        emitter.emitterSize = CGSize(width: width, height: top * 0.4)
        emitter.beginTime = CACurrentMediaTime()
        let colors = [Tokens.tilePink, Tokens.tileGreen, Tokens.tileBlue, Tokens.tileYellow, Tokens.tilePurple,
                      Tokens.tileOrange]
        emitter.emitterCells = colors.flatMap { color in Shape.allCases.map { cell($0, color: color) } }
        return emitter
    }

    private static func cell(_ shape: Shape, color: NSColor) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = shape.image
        cell.contentsScale = imageScale
        cell.color = (color.usingColorSpace(.sRGB) ?? color).cgColor
        cell.birthRate = 25
        cell.lifetime = Float(duration)
        cell.velocity = 220
        cell.velocityRange = 200
        cell.emissionRange = 2 * .pi
        cell.yAcceleration = -700
        cell.spin = 3
        cell.spinRange = 8
        cell.scale = 1
        cell.scaleRange = 0.4
        cell.alphaSpeed = -0.25
        return cell
    }

    private enum Shape: CaseIterable {
        case strip, sliver, square, circle, ellipse, triangle

        /// White, so the cell's color tints it.
        var image: CGImage? {
            let size = switch self {
            case .strip: CGSize(width: 6, height: 20)
            case .sliver: CGSize(width: 2.5, height: 22)
            case .square: CGSize(width: 12, height: 12)
            case .circle: CGSize(width: 9, height: 9)
            case .ellipse: CGSize(width: 7, height: 13)
            case .triangle: CGSize(width: 13, height: 12)
            }
            let scale = Confetti.imageScale
            guard let context = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.scaleBy(x: scale, y: scale)
            context.setFillColor(.white)
            let rect = CGRect(origin: .zero, size: size)
            switch self {
            case .strip, .sliver, .square: context.fill(rect)
            case .circle, .ellipse: context.fillEllipse(in: rect)
            case .triangle:
                context.move(to: CGPoint(x: rect.midX, y: rect.maxY))
                context.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                context.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                context.fillPath()
            }
            return context.makeImage()
        }
    }
}
