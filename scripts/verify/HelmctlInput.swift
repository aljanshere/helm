import AppKit

func combo(_ text: String) -> KeyCombo {
    guard let combo = KeyCombo(text) else { fail("\(text) is not a key combination like cmd+k or esc") }
    return combo
}

let functionKeyCodes = Set((1...20).compactMap { KeyCombo.keyCodes["f\($0)"] })

/// Function keys carry the fn flag, as a real keyboard sends them; without it Carbon never matches an F19 hotkey.
func postKey(
    _ keyCode: UInt16, modifiers: Modifiers = [], text: String? = nil, directions: [Bool] = [true, false],
    isRepeat: Bool = false
) {
    var flags = [(Modifiers.ctrl, CGEventFlags.maskControl), (.opt, .maskAlternate), (.shift, .maskShift),
                 (.cmd, .maskCommand)].filter { modifiers.contains($0.0) }.reduce(CGEventFlags()) { $0.union($1.1) }
    if functionKeyCodes.contains(keyCode) { flags.insert(.maskSecondaryFn) }
    for isDown in directions {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: isDown) else {
            fail("could not create a key event")
        }
        event.flags = flags
        if isRepeat { event.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
        if let text {
            let units = Array(text.utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        event.post(tap: .cghidEventTap)
    }
}

func post(_ combo: KeyCombo) {
    postKey(combo.keyCode, modifiers: combo.modifiers)
}

func postText(_ text: String) {
    for character in text {
        let typed = typedKey(character)
        if let keyCode = KeyCombo.keyCodes[typed.key] {
            postKey(keyCode, modifiers: typed.shift ? .shift : [])
        } else {
            postKey(0, text: String(character))
        }
    }
}

func requireKeyTarget(_ options: Options, helm pid: Int?) {
    let helmVisible = panelOnScreen(pid) || notesOnScreen(pid)
    guard let target = options.into else {
        guard helmVisible else { fail("refusing to post: no Helm window is on screen") }
        return
    }
    guard !helmVisible else { fail("refusing to post into \(target): a Helm window is on screen") }
    guard let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier == target,
          windowRecords(.optionOnScreenOnly).contains(where: {
              $0.ownerPID == Int(front.processIdentifier) && $0.layer == 0
          }) else {
        fail("refusing to post: \(target) is not frontmost with a window on screen")
    }
}

func waitForPanelChange(_ pid: Int?, from before: Bool, timeout: TimeInterval) -> Int? {
    let start = Date()
    return waitUntil(timeout: timeout) { panelOnScreen(pid) != before } ? milliseconds(since: start) : nil
}

func hotkey(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    let before = panelOnScreen(pid)
    post(combo(launcherHotkey))
    if let text = options.thenType {
        Thread.sleep(forTimeInterval: options.gap)
        postText(text)
    }
    let changedMS = waitForPanelChange(pid, from: before, timeout: 1)
    emit(["visible_before": before, "visible": panelOnScreen(pid), "changed_ms": changedMS ?? NSNull(),
          "typed": options.thenType ?? "", "gap_ms": options.gap * 1000, "frontmost": frontmostBundleID()])
}

func key(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl key <combo> [--into <bundle id>]") }
    if let step = ModifierStep(options.words[1]) { return hold(step, options) }
    let pressed = combo(options.words[1])
    let pid = helmPID(options)
    requireKeyTarget(options, helm: pid)
    let before = panelOnScreen(pid)
    post(pressed)
    let changedMS = waitForPanelChange(pid, from: before, timeout: 0.3)
    emit(["posted": pressed.description, "panel_visible": panelOnScreen(pid), "notes_visible": notesOnScreen(pid),
          "changed_ms": changedMS ?? NSNull(), "frontmost": frontmostBundleID()])
}

/// A release always posts, even with the panel gone, so a ⌘3 that opened an app never leaves ⌘ held in the VM.
func hold(_ step: ModifierStep, _ options: Options) {
    let pid = helmPID(options)
    if step.isDown { requireKeyTarget(options, helm: pid) }
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: step.keyCode, keyDown: step.isDown) else {
        fail("could not create a key event")
    }
    event.type = .flagsChanged
    event.flags = step.flags
    event.post(tap: .cghidEventTap)
    Thread.sleep(forTimeInterval: 0.05)
    emit(["posted": options.words[1], "panel_visible": panelOnScreen(pid), "frontmost": frontmostBundleID()])
}

func type(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl type <text> [--into <bundle id>] [--gap-ms <n>]") }
    let pid = helmPID(options)
    requireKeyTarget(options, helm: pid)
    for character in options.words[1] {
        postText(String(character))
        Thread.sleep(forTimeInterval: options.gap)
    }
    Thread.sleep(forTimeInterval: 0.15)
    emit(["typed": options.words[1], "panel_visible": panelOnScreen(pid), "frontmost": frontmostBundleID()])
}

/// The hit test reads app layers up to the panel's, because system overlays above it (Notification Center's) let
/// clicks through. `dclick` posts a double click: a second press with click state 2, 80 ms after the first.
func click(_ options: Options) {
    let presses: Int64 = options.words.first == "dclick" ? 2 : 1
    guard options.words.count == 3, let left = Double(options.words[1]), let top = Double(options.words[2]) else {
        fail("usage: helmctl click|dclick <x> <y>")
    }
    let point = CGPoint(x: left, y: top)
    guard let hit = windowRecords(.optionOnScreenOnly).first(where: {
        (0...panelLayer).contains($0.layer) && $0.frame.contains(point) && $0.alpha > 0
    }) else { fail("no window at \(left),\(top)") }
    let pid = helmPID(options)
    let allowed = [pid].compactMap { $0 } + helmProcesses("com.apple.TextEdit").map { Int($0.processIdentifier) }
    guard allowed.contains(hit.ownerPID) || hit.name == swatchTitle else {
        fail("refusing to click: the window at \(left),\(top) belongs to pid \(hit.ownerPID), not Helm, TextEdit, " +
             "or a swatch")
    }
    let before = panelOnScreen(pid)
    for state in 1...presses {
        if state > 1 { Thread.sleep(forTimeInterval: 0.08) }
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            // A text field or a dropdown ignores a press whose click count is 0.
            event?.setIntegerValueField(.mouseEventClickState, value: state)
            event?.post(tap: .cghidEventTap)
        }
    }
    let changedMS = waitForPanelChange(pid, from: before, timeout: 1)
    emit(["clicked_window": json(hit), "panel_visible": panelOnScreen(pid), "changed_ms": changedMS ?? NSNull(),
          "frontmost": frontmostBundleID()])
}

/// Presses at the first point, moves to the second in small steps, and releases, so a list's drag to reorder starts.
func drag(_ options: Options) {
    let numbers = options.words.dropFirst().compactMap(Double.init)
    guard options.words.count == 5, numbers.count == 4 else { fail("usage: helmctl drag <x1> <y1> <x2> <y2>") }
    let from = CGPoint(x: numbers[0], y: numbers[1])
    let target = CGPoint(x: numbers[2], y: numbers[3])
    guard let hit = windowRecords(.optionOnScreenOnly).first(where: {
        (0...panelLayer).contains($0.layer) && $0.frame.contains(from) && $0.alpha > 0
    }), hit.ownerPID == helmPID(options) else { fail("refusing to drag: no Helm window at \(from.x),\(from.y)") }
    func mouse(_ type: CGEventType, at point: CGPoint) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.setIntegerValueField(.mouseEventClickState, value: 1)
        event?.post(tap: .cghidEventTap)
    }
    CGWarpMouseCursorPosition(from)
    mouse(.leftMouseDown, at: from)
    Thread.sleep(forTimeInterval: 0.3)
    let steps = 30
    for step in 1...steps {
        let fraction = Double(step) / Double(steps)
        mouse(.leftMouseDragged, at: CGPoint(x: from.x + (target.x - from.x) * fraction,
                                             y: from.y + (target.y - from.y) * fraction))
        Thread.sleep(forTimeInterval: 0.02)
    }
    Thread.sleep(forTimeInterval: 0.3 + options.gap)
    mouse(.leftMouseUp, at: target)
    emit(["dragged_window": json(hit), "from": [from.x, from.y], "to": [target.x, target.y]])
}

/// Moves the pointer to the point in small mouse-moved steps, so hover tracking sees each step as a user's move would.
func move(_ options: Options) {
    let numbers = options.words.dropFirst().compactMap(Double.init)
    guard options.words.count == 3, numbers.count == 2 else { fail("usage: helmctl move <x> <y>") }
    let target = CGPoint(x: numbers[0], y: numbers[1])
    let start = CGEvent(source: nil)?.location ?? target
    let steps = 10
    for step in 1...steps {
        let fraction = Double(step) / Double(steps)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(
            x: start.x + (target.x - start.x) * fraction, y: start.y + (target.y - start.y) * fraction
        ), mouseButton: .left)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.01)
    }
    Thread.sleep(forTimeInterval: 0.1)
    emit(["mouse": mouseJSON()])
}

/// Posts <lines> one-line wheel steps at the pointer; a positive count shows later rows, as a swipe up does.
func scroll(_ options: Options) {
    guard options.words.count == 2, let lines = Int32(options.words[1]), lines != 0 else {
        fail("usage: helmctl scroll <lines>")
    }
    for _ in 0..<abs(lines) {
        CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines > 0 ? -1 : 1, wheel2: 0,
                wheel3: 0)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.02)
    }
    Thread.sleep(forTimeInterval: 0.3)
    emit(["scrolled_lines": lines, "mouse": mouseJSON()])
}

func warp(_ options: Options) {
    let screens = NSScreen.screens
    guard options.words.count == 2, let index = Int(options.words[1]), screens.indices.contains(index) else {
        fail("usage: helmctl warp <screen index 0..\(screens.count - 1)>")
    }
    let screen = screens[index].frame
    CGWarpMouseCursorPosition(CGPoint(x: screen.midX, y: screens[0].frame.maxY - screen.midY))
    emit(["screen": index, "mouse": mouseJSON()])
}

func activate(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl activate <bundle id>") }
    let target = options.words[1]
    let pid = helmPID(options)
    let before = panelOnScreen(pid)
    let start = Date()
    run("/usr/bin/open", ["-b", target])
    let isFront = waitUntil(timeout: 2) { frontmostBundleID() == target }
    let frontmostMS = milliseconds(since: start)
    let hidden = waitUntil(timeout: 2) { !panelOnScreen(pid) }
    let hiddenMS = milliseconds(since: start)
    emit(["bundle_id": target, "frontmost": isFront, "frontmost_ms": frontmostMS, "panel_visible_before": before,
          "panel_hidden": hidden, "hidden_ms": hiddenMS, "hidden_after_frontmost_ms": hiddenMS - frontmostMS])
}

func elapsedMS(since start: UInt64) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
}

func perfKeystroke(_ options: Options) {
    guard let path = options.script, let script = try? String(contentsOfFile: path, encoding: .utf8) else {
        fail("usage: helmctl perf keystroke --script <file> [--gap-ms <n>]")
    }
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    let lines = script.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    let gap = options.gap > 0 ? options.gap : 0.05
    if !panelOnScreen(pid) {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the panel did not show") }
    }
    let typeQuery = { (line: String) in
        for character in line {
            guard panelOnScreen(pid) else { fail("the panel hid during the run; stopped typing") }
            postText(String(character))
            Thread.sleep(forTimeInterval: gap)
        }
        post(combo("esc"))
        Thread.sleep(forTimeInterval: 0.2)
    }
    // An untimed first query keeps the cold first search after launch out of the samples. `log show --start` reads
    // whole seconds, so the timed run starts more than a second after the warm-up's last sample.
    typeQuery(lines.first ?? "")
    Thread.sleep(forTimeInterval: 1.1)
    let start = Date()
    lines.forEach(typeQuery)
    post(combo("esc"))
    Thread.sleep(forTimeInterval: 1)
    let samples = logMessages(since: start, category: "perf", pid: pid)
        .compactMap { metric("keystroke_render_ms", in: $0) }
    emit([
        "keystrokes": lines.joined().count,
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "gap_ms": gap * 1000,
        "samples_ms": samples
    ])
}

func logMessages(since start: Date, category: String, pid: Int) -> [String] {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    process.arguments = [
        "show", "--style", "ndjson", "--start", formatter.string(from: start),
        "--predicate", "subsystem == \"com.aljan.helm\" AND category == \"\(category)\""
    ]
    process.standardOutput = pipe
    do { try process.run() } catch { fail("log show failed: \(error)") }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return output.split(separator: UInt8(ascii: "\n")).compactMap { LogEntry(ndjson: Data($0)) }
        .filter { $0.processID == pid }.map(\.message)
}

func perfCmdK(_ options: Options) {
    guard let pid = helmPID(options), panelOnScreen(pid) else { fail("show the launcher with a row selected first") }
    let cmdK = combo("cmd+k")
    func waitForActionPanel(onScreen: Bool) -> Bool {
        waitUntil(timeout: 1) { (actionPanel(of: pid)?.isOnScreen ?? false) == onScreen }
    }
    post(cmdK)
    guard waitForActionPanel(onScreen: true), let window = actionPanel(of: pid) else {
        fail("⌘K showed no panel")
    }
    post(cmdK)
    guard waitForActionPanel(onScreen: false) else { fail("⌘K did not close the panel") }
    func isOnScreen() -> Bool {
        windowRecords(.optionIncludingWindow, CGWindowID(window.number)).first?.isOnScreen ?? false
    }
    var samples: [Double] = []
    var pollCosts: [Double] = []
    for _ in 0..<options.count {
        Thread.sleep(forTimeInterval: 0.25)
        let start = DispatchTime.now().uptimeNanoseconds
        post(cmdK)
        while true {
            let pollStart = DispatchTime.now().uptimeNanoseconds
            let visible = isOnScreen()
            pollCosts.append(elapsedMS(since: pollStart))
            if visible { break }
            guard elapsedMS(since: start) < 2000 else { fail("the ⌘K panel did not show within 2 s") }
            usleep(250)
        }
        samples.append(elapsedMS(since: start))
        post(cmdK)
        guard waitUntil(timeout: 1, { !isOnScreen() }) else { fail("the ⌘K panel did not close within 1 s") }
        guard panelOnScreen(pid) else { fail("the launcher hid during the run") }
    }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "min_ms": samples.min() ?? -1,
        "max_ms": samples.max() ?? -1,
        "poll_cost_ms_mean": pollCosts.reduce(0, +) / Double(pollCosts.count),
        "poll_cost_ms_max": pollCosts.max() ?? -1,
        "samples_ms": samples
    ])
}

func perfSettings(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    func settingsOnScreen() -> Bool {
        windowRecords(.optionOnScreenOnly).contains { $0.ownerPID == pid && $0.layer == 0 }
    }
    guard !settingsOnScreen(), !panelOnScreen(pid) else { fail("close Settings and the launcher before the run") }
    var samples: [Double] = []
    for _ in 0..<options.count {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the launcher did not show") }
        Thread.sleep(forTimeInterval: 0.25)
        let start = DispatchTime.now().uptimeNanoseconds
        post(combo("cmd+,"))
        while !settingsOnScreen() {
            guard elapsedMS(since: start) < 2000 else { fail("Settings did not show within 2 s") }
            usleep(250)
        }
        samples.append(elapsedMS(since: start))
        Thread.sleep(forTimeInterval: 0.25)
        post(combo("cmd+w"))
        guard waitUntil(timeout: 1, { !settingsOnScreen() }) else { fail("⌘W did not close Settings within 1 s") }
        Thread.sleep(forTimeInterval: 0.25)
    }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "min_ms": samples.min() ?? -1,
        "max_ms": samples.max() ?? -1,
        "samples_ms": samples
    ])
}

func perfHotkey(_ options: Options) {
    guard let pid = helmPID(options), let window = panel(of: pid) else { fail("Helm and its panel are not running") }
    let hotkey = combo(launcherHotkey)
    func isOnScreen() -> Bool {
        windowRecords(.optionIncludingWindow, CGWindowID(window.number)).first?.isOnScreen ?? false
    }
    guard waitUntil(timeout: 1, { !isOnScreen() }) else { fail("the panel is on screen before the run") }
    var samples: [Double] = []
    var pollCosts: [Double] = []
    for _ in 0..<options.count {
        Thread.sleep(forTimeInterval: 0.25)
        let start = DispatchTime.now().uptimeNanoseconds
        post(hotkey)
        while true {
            let pollStart = DispatchTime.now().uptimeNanoseconds
            let visible = isOnScreen()
            pollCosts.append(elapsedMS(since: pollStart))
            if visible { break }
            guard elapsedMS(since: start) < 2000 else { fail("the panel did not show within 2 s") }
            usleep(250)
        }
        samples.append(elapsedMS(since: start))
        post(hotkey)
        guard waitUntil(timeout: 1, { !isOnScreen() }) else { fail("the panel did not hide within 1 s") }
    }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "min_ms": samples.min() ?? -1,
        "max_ms": samples.max() ?? -1,
        "poll_cost_ms_mean": pollCosts.reduce(0, +) / Double(pollCosts.count),
        "poll_cost_ms_max": pollCosts.max() ?? -1,
        "samples_ms": samples
    ])
}
