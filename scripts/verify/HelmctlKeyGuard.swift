import AppKit

/// The process the guarded key events must reach, set by `requireKeyTarget`. A focus change between two keys, or a
/// floating Helm window above another app's key window, would route a key to that app, so every key re-checks.
nonisolated(unsafe) var keyTargetPID: pid_t?
/// The tap thread sets the target of the last marked key, then signals `guardSaw`.
nonisolated(unsafe) var guardedTarget: pid_t?
let guardSaw = DispatchSemaphore(value: 0)
/// Set by the tap thread when macOS turned the tap off; a key posted then reached its target unchecked.
nonisolated(unsafe) var guardWasOff = false
/// Set by the tap thread to the process of the last marked key it dropped.
nonisolated(unsafe) var guardDropped: pid_t?
let guardLock = NSLock()
nonisolated(unsafe) var guardTap: CFMachPort?
let guardMark: Int64 = 0x48_45_4C_4D

/// An active tap where macOS has annotated each event with its target process. It drops a marked key bound for any
/// process but `keyTargetPID`, so the key never arrives there; a person's own keys carry no mark and pass untouched.
/// It runs on its own thread, so a gap or a slow call on the main thread never leaves a person's keys waiting on it:
/// macOS turns off a tap that answers too slowly, and every later key would then pass unchecked.
let keyGuard: CFMachPort = {
    let ready = DispatchSemaphore(value: 0)
    let thread = Thread {
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guardTap = CGEvent.tapCreate(
            tap: .cgAnnotatedSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: guardCallback, userInfo: nil
        )
        if let guardTap {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, guardTap, 0), .commonModes)
        }
        ready.signal()
        if guardTap != nil { CFRunLoopRun() }
    }
    thread.qualityOfService = .userInteractive
    thread.start()
    ready.wait()
    // Not fail(): its modifier release reads this guard, and with no guard nothing may post.
    guard let guardTap else {
        FileHandle.standardError.write(Data("helmctl: macOS refused the key guard tap\n".utf8))
        exit(1)
    }
    return guardTap
}()

func guardCallback(
    _: CGEventTapProxy, type: CGEventType, event: CGEvent, _: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let guardTap { CGEvent.tapEnable(tap: guardTap, enable: true) }
        guardLock.withLock { guardWasOff = true }
        return Unmanaged.passUnretained(event)
    }
    guard event.getIntegerValueField(.eventSourceUserData) == guardMark else {
        return Unmanaged.passUnretained(event)
    }
    let target = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
    guardedTarget = target
    guardSaw.signal()
    guard target == keyTargetPID else {
        guardLock.withLock { guardDropped = target }
        return nil
    }
    return Unmanaged.passUnretained(event)
}

/// Fails once the guard dropped a key, for keys posted without waiting on it.
func requireNothingDropped() {
    requireGuardOn()
    guard let dropped = guardLock.withLock({ guardDropped }) else { return }
    fail("stopped: a key was bound for pid \(dropped), not the target \(keyTargetPID ?? 0); the guard dropped it")
}

func requireGuardOn() {
    guard guardLock.withLock({ guardWasOff }) else { return }
    fail("macOS turned the key guard off for a moment, so a key may have reached another app unchecked; " +
         "the guard is on again, and this call stopped")
}

/// Posts one key event, and with a key target set, fails once the guard dropped it. A key the guard never sees within
/// 0.2 s was taken before any app, such as a registered hotkey, so it reached no one. A timed hotkey skips that wait,
/// and its caller checks `requireNothingDropped` instead; the guard drops a stray key either way.
/// On a desktop a key with no target is still marked, so the guard drops it wherever it is bound.
func deliver(_ event: CGEvent, waitForGuard: Bool = true) {
    guard onDesktop || keyTargetPID != nil else { return event.post(tap: .cghidEventTap) }
    let target = keyTargetPID ?? 0
    _ = keyGuard
    requireGuardOn()
    event.setIntegerValueField(.eventSourceUserData, value: guardMark)
    guard waitForGuard else { return event.post(tap: .cghidEventTap) }
    // A late signal from an earlier key that timed out must not stand in for this one.
    while guardSaw.wait(timeout: .now()) == .success {}
    guardedTarget = nil
    event.post(tap: .cghidEventTap)
    let seen = guardSaw.wait(timeout: .now() + 0.2) == .success ? guardedTarget : nil
    requireGuardOn()
    if let seen, seen != target {
        fail("refusing to post: a key was bound for pid \(seen), not the target \(target); the guard dropped it")
    }
}

func requireKeyTarget(_ options: Options, helm pid: Int?) {
    if let refusal = keyTargetRefusal(options, helm: pid) { fail(refusal) }
}

/// Sets `keyTargetPID` and returns nil, or returns why no key may post.
func keyTargetRefusal(_ options: Options, helm pid: Int?) -> String? {
    let helmVisible = panelOnScreen(pid) || notesOnScreen(pid)
    guard let target = options.into else {
        guard let pid, helmVisible else { return "refusing to post: no Helm window is on screen" }
        keyTargetPID = pid_t(pid)
        return nil
    }
    guard !helmVisible else { return "refusing to post into \(target): a Helm window is on screen" }
    guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == target,
          windowRecords(.optionOnScreenOnly).contains(where: {
              $0.ownerPID == Int(front.processIdentifier) && $0.layer == 0
          }) else {
        return "refusing to post: \(target) is not frontmost with a window on screen"
    }
    keyTargetPID = front.processIdentifier
    return nil
}
