import AppKit
import CoreGraphics
import HelmCore
import os
import Synchronization

/// The settings the tap thread reads. The main thread swaps the whole value, so the tap never waits on main.
private final class SharedScrollSettings: Sendable {
    let value = Mutex(ScrollSettings())
}

/// While mouse scrolling is on, an active tap on the event-tap thread takes each notched wheel tick, reverses or
/// turns it as the profile of the app under it says, and hands it to a smoother whose timer runs on the same thread.
/// Trackpad and Magic Mouse scrolls pass untouched.
@MainActor
final class MouseScrollController {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "scrolling")
    private let thread: EventTapThread
    private let settings = SharedScrollSettings()
    private let engine: ScrollEngine
    private var tap: EventTapThread.Tap?

    init(thread: EventTapThread) {
        self.thread = thread
        engine = ScrollEngine(settings: settings)
    }

    /// Returns whether Helm handles the wheel. Without Accessibility macOS refuses the tap, and nothing changes. The
    /// desktop test build never installs the tap, which would change scrolling in every app on its owner's Mac.
    @discardableResult
    func apply(_ next: ScrollSettings) -> Bool {
        settings.value.withLock { $0 = next }
        if next.isEnabled, tap == nil, !DesktopTestBuild.isActive {
            tap = thread.add(
                [.scrollWheel, .leftMouseDown], at: .cgAnnotatedSessionEventTap, options: .defaultTap,
                handler: engine.handle
            )
        } else if !next.isEnabled, let tap {
            thread.remove(tap)
            self.tap = nil
        }
        Self.log.notice("mouse_scrolling.applied on=\(self.tap != nil) wanted=\(next.isEnabled)")
        return tap != nil
    }
}

/// Lives on the event-tap thread: the tap's handler and the smoothing timer both run on its run loop, so nothing
/// here is shared with another thread except the settings.
private final class ScrollEngine: @unchecked Sendable {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "scrolling")
    private static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private static let interval = 1.0 / 120

    private let settings: SharedScrollSettings
    private var scroller = SmoothScroller()
    private var timer: CFRunLoopTimer?
    private var lastStep: UInt64 = 0
    private var targetPID: Int64 = -1
    private var targetBundleID: String?
    private var flags = CGEventFlags()

    init(settings: SharedScrollSettings) {
        self.settings = settings
    }

    func handle(_ type: CGEventType, _ event: CGEvent) -> CGEvent? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            let reason = type == .tapDisabledByTimeout ? "timeout" : "user_input"
            Self.log.notice("scroll_tap.reenabled reason=\(reason, privacy: .public)")
            stop()
            return event
        case .leftMouseDown:
            stop()
            return event
        case .scrollWheel:
            guard event.getIntegerValueField(.eventSourceUserData) != ScrollMarker.value else { return event }
            let start = DispatchTime.now().uptimeNanoseconds
            defer { Self.perfLog.notice("scroll_tap_us=\((DispatchTime.now().uptimeNanoseconds - start) / 1000)") }
            return scroll(event)
        default:
            return event
        }
    }

    private func scroll(_ event: CGEvent) -> CGEvent? {
        let settings = settings.value.withLock { $0 }
        guard settings.isEnabled else { return event }
        let source = ScrollSource(
            scrollPhase: event.getIntegerValueField(.scrollWheelEventScrollPhase),
            momentumPhase: event.getIntegerValueField(.scrollWheelEventMomentumPhase),
            isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        )
        guard source == .wheel else { return event }
        follow(pid: event.getIntegerValueField(.eventTargetUnixProcessID))
        let profile = settings.profile(for: targetBundleID)
        let held = Self.modifiers(event.flags)
        let decision = ScrollDecision(source: source, held: held, keys: settings.keys, profile: profile)
        let lines = decision.split(Self.read(event, .scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2))
        let fixed = decision.split(Self.readDouble(event))
        let points = decision.split(
            Self.read(event, .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2)
        )
        // Helm turned the wheel itself, so the app must not turn it again on seeing the key.
        if decision.vertical.axis == .horizontal, let key = settings.keys.horizontal {
            event.flags.subtract(Self.flags(key))
        }
        Self.write(event, lines: lines.passed, fixed: fixed.passed, points: points.passed)
        // shortcut: a tick under one point takes its fixed-point distance, which the step minimum then lifts.
        let smoothed = points.smoothed.isZero ? fixed.smoothed : points.smoothed
        guard !smoothed.isZero else { return event }
        scroller.add(smoothed, tuning: profile.tuning, gain: decision.gain)
        // The speed-up key did its work here, so an app never reads the smoothed steps as an Option scroll.
        flags = event.flags.subtracting(settings.keys.speedUp.map(Self.flags) ?? [])
        if timer == nil { start() }
        return lines.passed.isZero && points.passed.isZero ? nil : event
    }

    /// A scroll aimed at another app stops the one running, and the new app's rule applies from its first tick.
    private func follow(pid: Int64) {
        guard pid != targetPID else { return }
        stop()
        targetPID = pid
        targetBundleID = NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier
        Self.log.notice("scroll.target pid=\(pid) bundle=\(self.targetBundleID ?? "none", privacy: .public)")
    }

    /// The first step posts from the tap callback, so the scroll starts with the tick instead of a timer later.
    private func start() {
        lastStep = DispatchTime.now().uptimeNanoseconds
        if let delta = scroller.step(elapsed: Self.interval) { post(delta) }
        let timer = CFRunLoopTimerCreateWithHandler(
            nil, CFAbsoluteTimeGetCurrent() + Self.interval, Self.interval, 0, 0
        ) { [self] _ in tick() }
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
        self.timer = timer
    }

    private func tick() {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = Double(now - lastStep) / 1e9
        lastStep = now
        guard settings.value.withLock({ $0.isEnabled }), let delta = scroller.step(elapsed: elapsed) else {
            return stop()
        }
        post(delta)
    }

    private func stop() {
        scroller.stop()
        if let timer { CFRunLoopTimerInvalidate(timer) }
        timer = nil
    }

    /// A new event already sits at the pointer, so the step scrolls what is under it now. Setting a saved location
    /// would move the pointer back to it on every post.
    private func post(_ delta: ScrollDelta) {
        guard !delta.isZero, let event = CGEvent(
            scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(delta.vertical),
            wheel2: Int32(delta.horizontal), wheel3: 0
        ) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: ScrollMarker.value)
        event.flags = flags
        event.post(tap: .cgSessionEventTap)
    }

    private static func read(_ event: CGEvent, _ vertical: CGEventField, _ horizontal: CGEventField) -> ScrollDelta {
        ScrollDelta(
            vertical: Double(event.getIntegerValueField(vertical)),
            horizontal: Double(event.getIntegerValueField(horizontal))
        )
    }

    private static func readDouble(_ event: CGEvent) -> ScrollDelta {
        ScrollDelta(
            vertical: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
            horizontal: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2)
        )
    }

    /// Lines first, so the other two keep their own values even where setting lines recomputes them.
    private static func write(_ event: CGEvent, lines: ScrollDelta, fixed: ScrollDelta, points: ScrollDelta) {
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(lines.vertical))
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Int64(lines.horizontal))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: fixed.vertical)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fixed.horizontal)
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(points.vertical))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(points.horizontal))
    }

    private static let flagTable: [(Modifiers, CGEventFlags)] = [
        (.ctrl, .maskControl), (.opt, .maskAlternate), (.shift, .maskShift), (.cmd, .maskCommand)
    ]

    private static func modifiers(_ flags: CGEventFlags) -> Modifiers {
        flagTable.filter { flags.contains($0.1) }.reduce(into: Modifiers()) { $0.insert($1.0) }
    }

    private static func flags(_ modifiers: Modifiers) -> CGEventFlags {
        flagTable.filter { modifiers.contains($0.0) }.reduce(into: CGEventFlags()) { $0.formUnion($1.1) }
    }
}
