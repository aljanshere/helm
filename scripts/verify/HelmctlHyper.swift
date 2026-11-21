import AppKit

let capsLockUsage = 0x7_0000_0039
let f18Usage = 0x7_0000_006D

/// Reads the mapping through hidutil rather than Helm's own code, so a lane checks what macOS holds.
func hidMapping(_ options: Options) {
    guard options.words == ["hid", "mapping"] else { fail("usage: helmctl hid mapping") }
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
    process.arguments = ["property", "--get", "UserKeyMapping"]
    process.standardOutput = pipe
    do { try process.run() } catch { fail("hidutil failed: \(error)") }
    let output = String(bytes: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fail("hidutil exited \(process.terminationStatus)") }
    let entries = mappingEntries(in: output)
    let helm = entries.filter { $0.source == capsLockUsage && $0.destination == f18Usage }.count
    emit([
        "entries": entries.map { ["src": hex($0.source), "dst": hex($0.destination)] },
        "helm_entries": helm,
        "raw": output
    ])
}

/// hidutil prints each service's mapping as old-style plist dictionaries with decimal usages.
func mappingEntries(in output: String) -> [(source: Int, destination: Int)] {
    output.split(separator: "{").dropFirst().compactMap { chunk in
        let body = chunk.prefix { $0 != "}" }
        func number(_ key: String) -> Int? {
            guard let range = body.range(of: "\(key) = ") else { return nil }
            return Int(body[range.upperBound...].prefix { $0.isNumber })
        }
        guard let source = number("HIDKeyboardModifierMappingSrc"),
              let destination = number("HIDKeyboardModifierMappingDst") else { return nil }
        return (source, destination)
    }
}

func hex(_ value: Int) -> String {
    "0x" + String(value, radix: 16, uppercase: true)
}

func capsLock(_ options: Options) {
    guard options.words == ["capslock"] else { fail("usage: helmctl capslock") }
    emit(["on": CGEventSource.flagsState(.hidSystemState).contains(.maskAlphaShift)])
}

/// Posts steps such as `cmd:down cmd+k`, `--gap-ms` apart, in one call, since each helmctl call takes seconds. Releases
/// alone always post, even with the panel gone, so a ⌘3 that opened an app never leaves ⌘ held in the VM.
func keySteps(_ options: Options) {
    let steps = options.words[1].split(separator: " ").map(String.init)
    let pid = helmPID(options)
    if !steps.allSatisfy({ ModifierStep($0)?.isDown == false }) { requireKeyTarget(options, helm: pid) }
    for (index, step) in steps.enumerated() {
        if index > 0 { Thread.sleep(forTimeInterval: options.gap) }
        guard let modifier = ModifierStep(step) else {
            post(combo(step))
            continue
        }
        let event = modifierEvent(modifier)
        if modifier.isDown { deliver(event) } else { event.post(tap: .cghidEventTap) }
    }
    Thread.sleep(forTimeInterval: 0.05)
    emit(["posted": options.words[1], "panel_visible": panelOnScreen(pid), "frontmost": frontmostBundleID()])
}

func modifierEvent(_ modifier: ModifierStep) -> CGEvent {
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: modifier.keyCode, keyDown: modifier.isDown) else {
        fail("could not create a key event")
    }
    event.type = .flagsChanged
    event.flags = modifier.flags
    return event
}

/// A lane killed between `key cmd:down` and `key cmd:up` leaves the modifier held, so teardown releases every one.
func releaseModifiers() -> [String] {
    let held = CGEventSource.flagsState(.combinedSessionState)
    let names = ["cmd": CGEventFlags.maskCommand, "shift": .maskShift, "opt": .maskAlternate, "ctrl": .maskControl]
    let released = names.filter { held.contains($0.value) }.keys.sorted()
    for name in released {
        guard let step = ModifierStep("\(name):up") else { continue }
        modifierEvent(step).post(tap: .cghidEventTap)
    }
    return released
}

/// Each step is a key combination, optionally with `:down`, `:repeat` (an auto-repeat down) or `:up`, such as
/// `f18:down j f18:up`. A listen-only tap after every session tap, Helm's included, records what apps receive.
func tapListen(_ options: Options) {
    guard options.words == ["tap", "listen"], let keys = options.keys else {
        fail("usage: helmctl tap listen --key '<step> <step> ...' --into <bundle id>")
    }
    requireKeyTarget(options, helm: helmPID(options))
    let steps = keys.split(separator: " ").map { step in
        let parts = step.split(separator: ":").map(String.init)
        let directions: [Bool] = switch parts.dropFirst().first {
        case nil: [true, false]
        case "down", "repeat": [true]
        case "up": [false]
        default: fail("\(step) is not <combo>, <combo>:down, <combo>:repeat, or <combo>:up")
        }
        return (combo(parts[0]), directions, parts.dropFirst().first == "repeat")
    }
    let mask = [CGEventType.keyDown, .keyUp].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    guard let tap = CGEvent.tapCreate(
        tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: mask,
        callback: { _, type, event, _ in
            heard.append(HeardKey(type: type, event: event))
            return Unmanaged.passUnretained(event)
        }, userInfo: nil
    ) else { fail("macOS refused the listen tap") }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    for (pressed, directions, isRepeat) in steps {
        postKey(pressed.keyCode, modifiers: pressed.modifiers, directions: directions, isRepeat: isRepeat)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    emit(["posted": keys, "heard": heard.map { ["key": $0.combo.description, "down": $0.isDown] }])
}

struct HeardKey {
    let isDown: Bool
    let combo: KeyCombo

    init(type: CGEventType, event: CGEvent) {
        let flags = [(Modifiers.ctrl, CGEventFlags.maskControl), (.opt, .maskAlternate), (.shift, .maskShift),
                     (.cmd, .maskCommand)]
        let modifiers = flags.filter { event.flags.contains($0.1) }.reduce(into: Modifiers()) { $0.insert($1.0) }
        isDown = type == .keyDown
        combo = KeyCombo(keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)), modifiers: modifiers)
    }
}

nonisolated(unsafe) var heard: [HeardKey] = []
