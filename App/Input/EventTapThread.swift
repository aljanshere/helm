import CoreGraphics
import Foundation

/// One thread with its own run loop for every Helm event tap, so a busy main thread never times a tap out. Each
/// handler runs on this thread and returns the event to pass on, or nil to swallow it.
final class EventTapThread: @unchecked Sendable {
    typealias Handler = (CGEventType, CGEvent) -> CGEvent?

    final class Tap {
        fileprivate let handler: Handler
        fileprivate var port: CFMachPort?
        fileprivate var source: CFRunLoopSource?

        fileprivate init(handler: @escaping Handler) {
            self.handler = handler
        }
    }

    private let runLoop: CFRunLoop

    init() {
        let started = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var runLoop: CFRunLoop?
        let thread = Thread {
            runLoop = CFRunLoopGetCurrent()
            // A run loop with no source returns at once, so a port that never fires keeps it waiting.
            RunLoop.current.add(Port(), forMode: .default)
            started.signal()
            CFRunLoopRun()
        }
        thread.name = "com.aljan.helm.event-taps"
        thread.qualityOfService = .userInteractive
        thread.start()
        started.wait()
        self.runLoop = runLoop!
    }

    /// Returns nil when macOS refuses the tap, which happens without Accessibility. A tap at
    /// `.cgAnnotatedSessionEventTap` sees each event's target process.
    func add(
        _ events: [CGEventType], at location: CGEventTapLocation = .cgSessionEventTap, options: CGEventTapOptions,
        handler: @escaping Handler
    ) -> Tap? {
        let tap = Tap(handler: handler)
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: location, place: .headInsertEventTap, options: options, eventsOfInterest: mask,
            callback: tapCallback, userInfo: Unmanaged.passUnretained(tap).toOpaque()
        ) else { return nil }
        tap.port = port
        tap.source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(runLoop, tap.source, .commonModes)
        return tap
    }

    /// The removal runs on the tap thread, so no callback is still running for a tap whose handler is gone.
    func remove(_ tap: Tap) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
            guard let port = tap.port else { return }
            CGEvent.tapEnable(tap: port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), tap.source, .commonModes)
            CFMachPortInvalidate(port)
            tap.port = nil
        }
        CFRunLoopWakeUp(runLoop)
    }
}

/// macOS turns a tap off when a callback runs too long or the user's input outpaces it. The tap goes back on at
/// once, and its handler still sees the event so it can drop state it can no longer trust.
private func tapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<EventTapThread.Tap>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput, let port = tap.port {
        CGEvent.tapEnable(tap: port, enable: true)
    }
    return tap.handler(type, event).map { Unmanaged.passUnretained($0) }
}
