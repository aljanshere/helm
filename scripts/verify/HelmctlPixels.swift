import AppKit
import ScreenCaptureKit

/// Posts the key, or jumps the pointer to (px, py) in one move, then reads the mean brightness of the rect (global
/// points, origin top left) as often as a capture allows for `--seconds` (at most 1), and lists each change with its
/// time. A fade shows as several steps, a change at once as one.
func pixels(_ options: Options) {
    let numbers = options.words.dropFirst().compactMap(Double.init)
    guard [5, 7].contains(options.words.count), numbers.count == options.words.count - 1 else {
        fail("usage: helmctl pixels <x> <y> <w> <h> [<px> <py>] [--key <combo>] [--seconds <n>]")
    }
    let rect = CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
    guard let first = meanBrightness(rect) else { fail("could not capture the screen") }
    if let keys = options.keys {
        requireKeyTarget(options, helm: helmPID(options))
        post(combo(keys))
    }
    if numbers.count == 6 {
        CGEvent(
            mouseEventSource: nil, mouseType: .mouseMoved,
            mouseCursorPosition: CGPoint(x: numbers[4], y: numbers[5]), mouseButton: .left
        )?.post(tap: .cghidEventTap)
    }
    let start = DispatchTime.now().uptimeNanoseconds
    var changes: [[String: Double]] = []
    var last = first
    var reads = 0
    while elapsedMS(since: start) < min(options.seconds, 1) * 1000 {
        guard let mean = meanBrightness(rect) else { fail("could not capture the screen") }
        reads += 1
        guard abs(mean - last) > 0.0005 else { continue }
        changes.append(["ms": (elapsedMS(since: start) * 10).rounded() / 10, "mean": (mean * 10000).rounded() / 10000])
        last = mean
    }
    emit(["start": (first * 10000).rounded() / 10000, "reads": reads, "changes": changes])
}

private func meanBrightness(_ rect: CGRect) -> Double? {
    let done = DispatchSemaphore(value: 0)
    nonisolated(unsafe) var image: CGImage?
    Task.detached {
        image = try? await SCScreenshotManager.captureImage(in: rect)
        done.signal()
    }
    done.wait()
    guard let image, let luma = grayPixels(image), !luma.isEmpty else { return nil }
    return Double(luma.reduce(0) { $0 + Int($1) }) / Double(luma.count) / 255
}
