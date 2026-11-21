import AppKit

/// The process the guarded key events must reach, set by `requireKeyTarget`. A focus change between two keys, or a
/// floating Helm window above another app's key window, would route a key to that app, so every key re-checks.
nonisolated(unsafe) var keyTargetPID: pid_t?
nonisolated(unsafe) var guardedTarget: pid_t?
let guardMark: Int64 = 0x48_45_4C_4D

/// An active tap where macOS has annotated each event with its target process. It drops a marked key bound for any
/// process but `keyTargetPID`, so the key never arrives there; a person's own keys carry no mark and pass untouched.
let keyGuard: CFMachPort = {
    let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    guard let tap = CGEvent.tapCreate(
        tap: .cgAnnotatedSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
        callback: { _, _, event, _ in
            guard event.getIntegerValueField(.eventSourceUserData) == guardMark else {
                return Unmanaged.passUnretained(event)
            }
            let target = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
            guardedTarget = target
            return target == keyTargetPID ? Unmanaged.passUnretained(event) : nil
        }, userInfo: nil
    ) else { fail("macOS refused the key guard tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    return tap
}()

/// Posts one key event, and with a key target set, fails once the guard dropped it. A key the guard never sees within
/// 0.2 s was taken before any app, such as a registered hotkey, so it reached no one.
func deliver(_ event: CGEvent) {
    guard let target = keyTargetPID else { return event.post(tap: .cghidEventTap) }
    _ = keyGuard
    event.setIntegerValueField(.eventSourceUserData, value: guardMark)
    guardedTarget = nil
    event.post(tap: .cghidEventTap)
    _ = waitUntil(timeout: 0.2) { guardedTarget != nil }
    if let seen = guardedTarget, seen != target {
        fail("refusing to post: a key was bound for pid \(seen), not the target \(target); the guard dropped it")
    }
}

func requireKeyTarget(_ options: Options, helm pid: Int?) {
    let helmVisible = panelOnScreen(pid) || notesOnScreen(pid)
    guard let target = options.into else {
        guard let pid, helmVisible else { fail("refusing to post: no Helm window is on screen") }
        keyTargetPID = pid_t(pid)
        return
    }
    guard !helmVisible else { fail("refusing to post into \(target): a Helm window is on screen") }
    guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == target,
          windowRecords(.optionOnScreenOnly).contains(where: {
              $0.ownerPID == Int(front.processIdentifier) && $0.layer == 0
          }) else {
        fail("refusing to post: \(target) is not frontmost with a window on screen")
    }
    keyTargetPID = front.processIdentifier
}
