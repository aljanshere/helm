import AppKit
import SQLite3

/// The value Helm's `ScrollMarker` puts in `eventSourceUserData` on every scroll step it posts.
let helmScrollMarker: Int64 = 0x48_45_4C_4D

nonisolated(unsafe) var heardScrolls: [HeardScroll] = []
nonisolated(unsafe) var scrollStart: UInt64 = 0

/// Posts <lines> wheel ticks at the pointer, `--gap-ms` apart (default 20), while a listen-only tap after every
/// session tap, Helm's included, records what apps receive. A positive count shows later rows. `--axis h` turns
/// the horizontal wheel. `--continuous` posts trackpad-like pixel events with a scroll phase instead of wheel
/// ticks. `--block-main` first asks a Helm started with `HELM_DEBUG_HOOKS=1` to sleep its main thread for 2 s.
func scroll(_ options: Options) {
    guard options.words.count == 2, let lines = Int32(options.words[1]), lines != 0 else {
        fail("usage: helmctl scroll <lines> [--axis v|h] [--continuous] [--block-main] [--gap-ms <n>] [--move-dx <n>]")
    }
    let horizontal = options.axis == "h"
    guard ["v", "h"].contains(options.axis) else { fail("--axis is v or h") }
    let tap = listenToScrolls()
    let posted = Date()
    if options.blockMain {
        postBlockMain()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    }
    let gap = options.gap > 0 ? options.gap : 0.02
    let direction: Int32 = lines > 0 ? -1 : 1
    scrollStart = DispatchTime.now().uptimeNanoseconds
    var ticks: [Double] = []
    for index in 0..<abs(lines) {
        if index > 0 { RunLoop.current.run(until: Date().addingTimeInterval(gap)) }
        ticks.append(elapsedMS(since: scrollStart))
        let phase: Int64 = index == 0 ? 1 : 2
        postScrollTick(direction * (options.continuous ? 10 : 1), horizontal: horizontal,
                       continuousPhase: options.continuous ? phase : nil)
    }
    if options.continuous { postScrollTick(0, horizontal: horizontal, continuousPhase: 4) }
    let pointer = options.moveDX > 0 ? traceMove(step: options.moveDX) : [:]
    waitForQuiet(quietMS: 300, cap: 3)
    CGEvent.tapEnable(tap: tap, enable: false)
    // The end line comes once main wakes, 2 s after the post.
    if options.blockMain { Thread.sleep(until: posted.addingTimeInterval(2.3)) }
    let report = ScrollReport(ticksMS: ticks, heard: heardScrolls)
    let targets = Set(heardScrolls.map(\.targetPID)).sorted().map { pid in
        NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier ?? "pid \(pid)"
    }
    let latencies = report.latenciesMS.compactMap { $0 }
    emit([
        "scrolled_lines": lines, "axis": options.axis, "continuous_posted": options.continuous,
        "block_main": options.blockMain, "ticks": ticks.count, "heard": report.heard,
        "helm_events": report.helmEvents, "continuous_heard": report.continuous,
        "sum_points": ["v": report.sumPoints.vertical, "h": report.sumPoints.horizontal],
        "sum_lines": ["v": report.sumLines.vertical, "h": report.sumLines.horizontal],
        "span_ms": report.spanMS, "latency_ms": report.latenciesMS.map { $0.map { $0 as Any } ?? NSNull() },
        "latency_p50_ms": percentile(0.5, of: latencies) ?? -1,
        "latency_p95_ms": percentile(0.95, of: latencies) ?? -1,
        "events_ms": heardScrolls.map(\.atMS), "targets": targets, "mouse": mouseJSON(),
        "block_main_log": options.blockMain ? blockMainLog(since: posted, options) : [],
        "pointer": pointer
    ])
}

/// Right after the last tick, moves the pointer `step` points right every 8 ms, 60 times. Each step starts from where
/// the pointer is, as a mouse's own move does, and the pointer is read before each step, so anything that pulls it
/// off its path shows as `pulled` readings and as `moved_dx` short of `expected_dx`.
private func traceMove(step: Double) -> [String: Any] {
    let steps = 60
    let start = CGEvent(source: nil)?.location ?? .zero
    var expected = start
    var pulled = 0
    var trace: [[Double]] = []
    for _ in 0..<steps {
        RunLoop.current.run(until: Date().addingTimeInterval(0.008))
        let now = CGEvent(source: nil)?.location ?? .zero
        trace.append([elapsedMS(since: scrollStart), now.x, now.y])
        if abs(now.x - expected.x) > 0.5 || abs(now.y - expected.y) > 0.5 { pulled += 1 }
        expected = CGPoint(x: now.x + step, y: now.y)
        let event = CGEvent(
            mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: expected, mouseButton: .left
        )
        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(step))
        event?.post(tap: .cghidEventTap)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.008))
    let end = CGEvent(source: nil)?.location ?? .zero
    return [
        "start": [start.x, start.y], "end": [end.x, end.y], "expected_dx": Double(steps) * step,
        "moved_dx": end.x - start.x, "drift_y": end.y - start.y, "pulled": pulled, "steps": steps,
        "trace": trace
    ]
}

private func listenToScrolls() -> CFMachPort {
    guard let tap = CGEvent.tapCreate(
        tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
        eventsOfInterest: 1 << CGEventType.scrollWheel.rawValue,
        callback: { _, type, event, _ in
            guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
            heardScrolls.append(HeardScroll(
                atMS: elapsedMS(since: scrollStart),
                lines: (event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
                        event.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
                points: (event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
                         event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)),
                isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,
                isHelms: event.getIntegerValueField(.eventSourceUserData) == helmScrollMarker,
                targetPID: event.getIntegerValueField(.eventTargetUnixProcessID)
            ))
            return Unmanaged.passUnretained(event)
        }, userInfo: nil
    ) else { fail("macOS refused the listen tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    return tap
}

/// A wheel tick is one line; a continuous step is `amount` points with a scroll phase (1 began, 2 changed, 4 ended).
private func postScrollTick(_ amount: Int32, horizontal: Bool, continuousPhase: Int64?) {
    let units: CGScrollEventUnit = continuousPhase == nil ? .line : .pixel
    guard let event = CGEvent(
        scrollWheelEvent2Source: nil, units: units, wheelCount: 2, wheel1: horizontal ? 0 : amount,
        wheel2: horizontal ? amount : 0, wheel3: 0
    ) else { fail("could not create a scroll event") }
    if let continuousPhase {
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: continuousPhase)
    }
    event.post(tap: .cghidEventTap)
}

/// Runs the run loop until no scroll arrived for `quietMS`, at most `cap` seconds after the last tick.
private func waitForQuiet(quietMS: Double, cap: TimeInterval) {
    let deadline = Date().addingTimeInterval(cap)
    var lastCount = -1
    var quietSince = Date()
    while Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        if heardScrolls.count != lastCount {
            lastCount = heardScrolls.count
            quietSince = Date()
        } else if Date().timeIntervalSince(quietSince) * 1000 >= quietMS {
            return
        }
    }
}

private func postBlockMain() {
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("com.aljan.helm.debug.block-main"), object: nil, userInfo: nil, deliverImmediately: true
    )
}

/// Sleeps Helm's main thread for 2 s, when Helm runs with `HELM_DEBUG_HOOKS=1`. Helm logs `debug.block_main start`
/// and `end`.
func debugBlockMain(_ options: Options) {
    guard options.words == ["debug", "block-main"] else { fail("usage: helmctl debug block-main") }
    guard helmPID(options) != nil else { fail("\(options.bundleID) is not running") }
    let posted = Date()
    postBlockMain()
    Thread.sleep(forTimeInterval: 2.5)
    emit(["posted": "com.aljan.helm.debug.block-main", "block_main_log": blockMainLog(since: posted, options)])
}

/// Helm's `debug.block_main start` and `end` lines since the post, so a lane sees the hook really slept main.
private func blockMainLog(since posted: Date, _ options: Options) -> [String] {
    guard let pid = helmPID(options) else { return [] }
    // `log show --start` reads whole seconds, so start one second early.
    return logMessages(since: posted.addingTimeInterval(-1), category: "debug", pid: pid)
        .filter { $0.hasPrefix("debug.block_main") }
}

/// Writes Helm's `mouse_scrolling` setting into a data folder Helm opened once; relaunch Helm to read it. The JSON
/// has the setting's own shape, such as `{"isEnabled":true,"profile":{...},"keys":{...},"apps":[...]}`.
func seedScrolling(_ options: Options) {
    guard options.words == ["seed", "scrolling"], let directory = options.dataDirectory,
          let json = options.settingsJSON else {
        fail("usage: helmctl seed scrolling --data <dir> --json '<mouse_scrolling JSON>'")
    }
    guard (try? JSONSerialization.jsonObject(with: Data(json.utf8))) is [String: Any] else {
        fail("--json is not a JSON object")
    }
    let path = "\(directory)/helm.sqlite"
    var database: OpaquePointer?
    guard FileManager.default.fileExists(atPath: path),
          sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        fail("\(path) is missing: launch Helm with --data \(directory) once first")
    }
    defer { sqlite3_close(database) }
    let statement = prepare(
        "INSERT OR REPLACE INTO settings (key, value) VALUES ('mouse_scrolling', ?)", in: database, path: path
    )
    defer { sqlite3_finalize(statement) }
    sqlite3_bind_text(statement, 1, json, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    guard sqlite3_step(statement) == SQLITE_DONE else {
        fail("seeding mouse_scrolling failed: \(String(cString: sqlite3_errmsg(database)))")
    }
    emit(["path": path, "mouse_scrolling": json])
}
