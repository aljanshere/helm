import Carbon.HIToolbox
import CoreGraphics
import ErrorReports
import HelmCore
import IOKit.hidsystem
import os

/// While Caps Lock is mapped to F18, the tap swallows F18, adds the Hyper modifiers to every key pressed while F18
/// is down, and toggles the real Caps Lock on a quick press.
@MainActor
final class HyperKeyController {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "hyperKey")
    private nonisolated static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let thread: EventTapThread
    private var tap: EventTapThread.Tap?

    init(thread: EventTapThread) {
        self.thread = thread
    }

    /// Returns whether the Hyper key is on. It stays off when macOS refuses the tap, so Caps Lock never sends F18
    /// with nothing to read it.
    @discardableResult
    func apply(enabled: Bool, includeShift: Bool) -> Bool {
        if let tap { thread.remove(tap) }
        tap = enabled ? thread.add([.keyDown, .keyUp], options: .defaultTap, handler: Self.handler(includeShift)) : nil
        let isOn = tap != nil
        let refused = KeyMapping.set(enabled: isOn)
        Self.log.notice("""
            hyper_key.applied on=\(isOn) wanted=\(enabled) include_shift=\(includeShift) \
            services_refused=\(refused)
            """)
        return isOn
    }

    private nonisolated static func handler(_ includeShift: Bool) -> EventTapThread.Handler {
        var state = HyperState.initial
        let capsLock = CapsLock()
        return { type, event in
            let start = DispatchTime.now().uptimeNanoseconds
            let isF18 = event.getIntegerValueField(.keyboardEventKeycode) == kVK_F18
            let input: HyperEvent = switch (type, isF18) {
            case (.keyDown, true): .hyperDown(at: Date())
            case (.keyUp, true): .hyperUp(at: Date())
            case (.keyDown, false): .otherKeyDown
            case (.keyUp, false): .otherKeyUp
            default: .reset
            }
            let (next, output) = state.reduce(input, includeShift: includeShift)
            state = next
            if output.togglesCapsLock { capsLock.toggle() }
            event.flags.formUnion(flags(output.addedModifiers))
            let micros = (DispatchTime.now().uptimeNanoseconds - start) / 1000
            perfLog.notice("hyper_tap_us=\(micros)")
            return isF18 ? nil : event
        }
    }

    private nonisolated static func flags(_ modifiers: Modifiers) -> CGEventFlags {
        [(Modifiers.ctrl, CGEventFlags.maskControl), (.opt, .maskAlternate), (.shift, .maskShift), (.cmd, .maskCommand)]
            .filter { modifiers.contains($0.0) }
            .reduce(into: CGEventFlags()) { $0.formUnion($1.1) }
    }
}

/// The Caps Lock state lives in IOHIDSystem, so flipping it there lights the key and changes what keys type.
private final class CapsLock {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "hyperKey")
    private var connect: io_connect_t = 0

    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        defer { IOObjectRelease(service) }
        let result = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect)
        if result != KERN_SUCCESS { Self.log.reportError("caps_lock.open failed kern_return=\(result)") }
    }

    deinit { IOServiceClose(connect) }

    func toggle() {
        var isOn = false
        let read = IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &isOn)
        let write = IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), !isOn)
        Self.log.notice("caps_lock.toggled on=\(!isOn) read=\(read) write=\(write)")
    }
}
