import AppKit
import Darwin

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent().path
let scratchPath = "\(root)/scratch.txt"
let launcherHotkey = "ctrl+opt+cmd+f19"
let panelLayer = 8
let hudLayer = 101
let actionPanelTitle = "Actions"
let notLauncherTitles = [actionPanelTitle, "Confirm", "Tooltip", "Picker"]
let notesTitle = "Notes"
let notesLayer = 3

struct Options {
    var words: [String] = []
    var bundleID = "com.aljan.helm.verify"
    var dataDirectory: String?
    var seconds = 120.0
    var count = 50
    var aliases = 0
    var favorites = 0
    var seedCount = 0
    var into: String?
    var thenType: String?
    var gap = 0.0
    var script: String?
    var keys: String?
    var hotkey: String?
    var fallback = false
    /// `NAME=value` pairs `launch` passes to Helm, such as `HELM_AI_BASE_URL`.
    var environment: [String] = []

    init(_ arguments: [String]) {
        var rest = arguments[...]
        func value(of flag: String) -> String {
            guard let value = rest.popFirst() else { fail("\(flag) needs a value") }
            return value
        }
        func number(of flag: String) -> Double {
            guard let number = Double(value(of: flag)), number > 0 else { fail("\(flag) needs a positive number") }
            return number
        }
        let textFlags: [String: WritableKeyPath<Options, String?>] = [
            "--data": \.dataDirectory, "--into": \.into, "--type": \.thenType, "--script": \.script, "--key": \.keys,
            "--hotkey": \.hotkey
        ]
        let countFlags: [String: WritableKeyPath<Options, Int>] = [
            "--aliases": \.aliases, "--favorites": \.favorites, "--count": \.seedCount
        ]
        while let word = rest.popFirst() {
            if let flag = textFlags[word] {
                self[keyPath: flag] = value(of: word)
                continue
            }
            if let flag = countFlags[word] {
                self[keyPath: flag] = Int(number(of: word))
                continue
            }
            switch word {
            case "--bundle-id": bundleID = value(of: word)
            case "--seconds": seconds = number(of: word)
            case "--gap-ms": gap = number(of: word) / 1000
            case "--n": count = Int(number(of: word).rounded(.up))
            case "--env": environment.append(value(of: word))
            default: words.append(word)
            }
        }
        fallback = words.contains("--fallback")
        words.removeAll { $0 == "--fallback" }
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("helmctl: \(message)\n".utf8))
    releaseModifiers(takeHeldModifiers())
    exit(1)
}

func emit(_ object: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else {
        fail("could not encode \(object)")
    }
    FileHandle.standardOutput.write(data + Data("\n".utf8))
}

func milliseconds(since start: Date) -> Int {
    Int(Date().timeIntervalSince(start) * 1000)
}

func helmProcesses(_ bundleID: String) -> [NSRunningApplication] {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { !$0.isTerminated }
}

func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    return condition()
}

func quit(_ bundleID: String) -> [String: Any] {
    let start = Date()
    let apps = helmProcesses(bundleID)
    apps.forEach { $0.terminate() }
    let gone = waitUntil(timeout: 5) { helmProcesses(bundleID).isEmpty }
    return ["bundle_id": bundleID, "quit": apps.count, "gone": gone, "elapsed_ms": milliseconds(since: start)]
}

func pasteboard(_ options: Options) {
    // A write before any launch still leaves teardown the clipboard to put back.
    if options.words.dropFirst().first != "get" { snapshotPasteboard() }
    switch (options.words.dropFirst().first, options.words.count) {
    case ("get", 2): break
    case ("set", 3):
        setPasteboardText(options.words[2], mark: options.thenType)
        recordPasteboardWrite()
    case ("set-image", 2), ("set-rtf", 2), ("set-long", 2): return pasteboardWrite(options)
    default: fail("usage: helmctl pb get | pb set <text> [--type <uti>] | pb set-image | pb set-rtf | pb set-long")
    }
    emit(["string": NSPasteboard.general.string(forType: .string) ?? NSNull(),
          "change_count": NSPasteboard.general.changeCount])
}

func exitStatus(_ path: String, _ arguments: [String]) -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    do { try process.run() } catch { fail("\(path) failed: \(error)") }
    process.waitUntilExit()
    return process.terminationStatus
}

func run(_ path: String, _ arguments: [String]) {
    let status = exitStatus(path, arguments)
    guard status == 0 else { fail("\(path) \(arguments) exited \(status)") }
}

func openScratchDocument() {
    FileManager.default.createFile(atPath: scratchPath, contents: Data())
    run("/usr/bin/open", ["-a", "TextEdit", scratchPath])
    _ = waitUntil(timeout: 5) { !helmProcesses("com.apple.TextEdit").isEmpty }
}

func readyLine(stream: Process, pipe: Pipe, timeout: TimeInterval) -> LogEntry? {
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { stream.terminate() }
    var buffer = Data()
    while true {
        let chunk = pipe.fileHandleForReading.availableData
        if chunk.isEmpty { return nil }
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[..<newline]
            buffer.removeSubrange(...newline)
            guard let entry = LogEntry(ndjson: Data(line)), entry.message.hasPrefix("launcher.ready") else { continue }
            stream.terminate()
            return entry
        }
    }
}

func launch(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl launch <Helm.app> --data <dir> [--env NAME=value]...") }
    let app = options.words[1]
    guard let bundleID = Bundle(path: app)?.bundleIdentifier else { fail("\(app) is not an app bundle") }
    guard let dataDirectory = options.dataDirectory else { fail("launch needs --data <dir>") }
    if onDesktop {
        guard DesktopPolicy.isVerifyBundleID(bundleID) else { fail("\(bundleID) is not a Helm Verify build") }
        guard DesktopPolicy.isInside(app, laneFolder()), DesktopPolicy.isInside(dataDirectory, laneFolder()) else {
            fail("on a desktop the app and --data must be inside \(laneFolder())")
        }
    }
    let previous = quit(bundleID)
    snapshotPasteboard()
    if !onDesktop { openScratchDocument() }

    let stream = Process()
    let pipe = Pipe()
    stream.executableURL = URL(fileURLWithPath: "/usr/bin/log")
    stream.arguments = ["stream", "--style", "ndjson", "--predicate", "subsystem == \"com.aljan.helm\""]
    stream.standardOutput = pipe
    do { try stream.run() } catch { fail("log stream failed: \(error)") }
    Thread.sleep(forTimeInterval: 1)

    let start = Date()
    run("/usr/bin/open", [
        "-n", "--env", "HELM_DATA_DIR=\(dataDirectory)",
        "--env", "HELM_LAUNCHER_HOTKEY=\(launcherHotkey)"
    ] + (["HELM_SKIP_ONBOARDING=1"] + options.environment).flatMap { ["--env", $0] } + [app])
    guard let entry = readyLine(stream: stream, pipe: pipe, timeout: 15) else {
        fail("no launcher.ready line within 15 s")
    }
    emit([
        "bundle_id": bundleID, "pid": entry.processID, "ready": entry.message,
        "open_to_ready_ms": milliseconds(since: start), "quit_before_launch": previous["quit"] ?? 0
    ])
}

func teardown(_ options: Options) {
    let released = modifiersHeldInSession()
    releaseModifiers(released)
    let quitResult = quit(options.bundleID)
    let unregistered = unregisterLaneApps()
    let pasteboard = restorePasteboard()
    if !onDesktop {
        helmProcesses("com.apple.TextEdit").forEach { $0.forceTerminate() }
        resetScratchDocuments()
    }
    emit(["quit": quitResult, "pasteboard": pasteboard, "appearance_restored": restoreAppearance(),
          "released_modifiers": released.sorted(), "unregistered_apps": unregistered])
}

func systemEvents(_ script: String) -> String {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", "tell application \"System Events\" to tell appearance preferences to \(script)"]
    process.standardOutput = pipe
    do { try process.run() } catch { fail("osascript failed: \(error)") }
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fail("System Events \(script) exited \(process.terminationStatus)") }
    return (String(bytes: output, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

func appearance(_ options: Options) {
    guard options.words.count == 2, ["dark", "light"].contains(options.words[1]) else {
        fail("usage: helmctl appearance dark|light")
    }
    let before = systemEvents("get dark mode")
    if loadSave(appearanceSave) == nil { save(appearanceSave, ["dark": before == "true"]) }
    _ = systemEvents("set dark mode to \(options.words[1] == "dark")")
    emit(["dark_before": before == "true", "dark": systemEvents("get dark mode") == "true"])
}

func restoreAppearance() -> Bool {
    guard let dark = loadSave(appearanceSave)?["dark"] as? Bool else { return false }
    try? FileManager.default.removeItem(atPath: "\(laneFolder())/\(appearanceSave)")
    _ = systemEvents("set dark mode to \(dark)")
    return true
}

func frame(_ rect: CGRect) -> [String: Double] {
    ["x": rect.origin.x, "y": rect.origin.y, "width": rect.width, "height": rect.height]
}

func windowRecords(_ option: CGWindowListOption = .optionAll, _ window: CGWindowID = kCGNullWindowID)
    -> [WindowRecord] {
    (CGWindowListCopyWindowInfo(option, window) as? [[String: Any]] ?? []).compactMap(WindowRecord.init)
}

func json(_ window: WindowRecord) -> [String: Any] {
    ["id": window.number, "layer": window.layer, "alpha": window.alpha, "onscreen": window.isOnScreen,
     "name": window.name, "frame": frame(window.frame)]
}

func helmPID(_ options: Options) -> Int? {
    helmProcesses(options.bundleID).first.map { Int($0.processIdentifier) }
}

func panel(of pid: Int) -> WindowRecord? {
    windowRecords().first { window in
        window.ownerPID == pid && window.layer == panelLayer && !notLauncherTitles.contains(window.name)
    }
}

func actionPanel(of pid: Int) -> WindowRecord? {
    windowRecords().first { $0.ownerPID == pid && $0.layer == panelLayer && $0.name == actionPanelTitle }
}

func panelOnScreen(_ pid: Int?) -> Bool {
    pid.flatMap(panel(of:))?.isOnScreen ?? false
}

func notesOnScreen(_ pid: Int?) -> Bool {
    windowRecords(.optionOnScreenOnly).contains { $0.ownerPID == pid && $0.name == notesTitle }
}

func frontmostBundleID() -> String {
    NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
}

func snap(_ options: Options) {
    let policies: [NSApplication.ActivationPolicy: String] = [
        .regular: "regular", .accessory: "accessory", .prohibited: "prohibited"
    ]
    let screens = NSScreen.screens
    let all = windowRecords()
    let helm: [[String: Any]] = helmProcesses(options.bundleID).map { app in
        let owned = all.filter { $0.ownerPID == Int(app.processIdentifier) }
        var entry: [String: Any] = [
            "pid": app.processIdentifier,
            "activation_policy": policies[app.activationPolicy] ?? "unknown",
            "windows": owned.map(json),
            "onscreen_windows": owned.filter(\.isOnScreen).count
        ]
        let pid = Int(app.processIdentifier)
        if let panel = panel(of: pid) {
            var summary: [String: Any] = ["visible": panel.isOnScreen, "frame": frame(panel.frame)]
            if let placement = Placement(window: panel.frame, screens: screens.map(\.frame)) {
                summary["screen"] = placement.screen
                summary["top_gap"] = placement.topGap
                summary["center_offset_x"] = placement.centerOffsetX
            }
            entry["panel"] = summary
            if let child = actionPanel(of: pid) {
                entry["action_panel"] = [
                    "visible": child.isOnScreen, "frame": frame(child.frame),
                    "inset_right": panel.frame.maxX - child.frame.maxX,
                    "inset_bottom": panel.frame.maxY - child.frame.maxY
                ]
            }
        }
        entry["hud"] = owned.filter { $0.layer == hudLayer && $0.isOnScreen }.map(json)
        return entry
    }
    let front = NSWorkspace.shared.frontmostApplication
    emit([
        "bundle_id": options.bundleID,
        "helm": helm,
        "frontmost": ["bundle_id": front?.bundleIdentifier ?? "", "pid": front?.processIdentifier ?? -1],
        "mouse": mouseJSON(),
        "screens": screens.map { frame($0.frame) }
    ])
}

func mouseJSON() -> [String: Any] {
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.firstIndex { NSMouseInRect(mouse, $0.frame, false) } ?? -1
    return ["x": mouse.x, "y": mouse.y, "screen": screen]
}

func usage(of pid: pid_t) -> rusage_info_v4 {
    var info = rusage_info_v4()
    let result = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
    }
    guard result == 0 else { fail("proc_pid_rusage(\(pid)) failed: \(String(cString: strerror(errno)))") }
    return info
}

func perfIdle(_ options: Options) {
    guard let app = helmProcesses(options.bundleID).first else { fail("\(options.bundleID) is not running") }
    let pid = app.processIdentifier
    var timebase = mach_timebase_info_data_t()
    mach_timebase_info(&timebase)
    let before = usage(of: pid)
    let start = Date()
    Thread.sleep(forTimeInterval: options.seconds)
    let after = usage(of: pid)
    let elapsed = Date().timeIntervalSince(start)
    let ticks = (after.ri_user_time + after.ri_system_time) - (before.ri_user_time + before.ri_system_time)
    let cpuSeconds = Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1e9
    emit([
        "pid": pid,
        "seconds": elapsed,
        "phys_footprint": after.ri_phys_footprint,
        "phys_footprint_mb": Double(after.ri_phys_footprint) / 1_048_576,
        "cpu_percent": cpuSeconds / elapsed * 100,
        "idle_wakeups_per_s": Double(after.ri_pkg_idle_wkups - before.ri_pkg_idle_wkups) / elapsed,
        "interrupt_wakeups_per_s": Double(after.ri_interrupt_wkups - before.ri_interrupt_wkups) / elapsed
    ])
}

@main
enum Helmctl {
    static func main() {
        let commands: [String: (Options) -> Void] = [
            "launch": launch, "quit": { emit(quit($0.bundleID)) }, "teardown": teardown, "snap": snap,
            "hotkey": hotkey, "key": key, "type": type, "click": click, "warp": warp, "activate": activate,
            "ax": ax, "shot": shot, "pb": pasteboard, "watch": watch, "perf idle": perfIdle, "caret": caret,
            "perf hotkey": perfHotkey, "perf keystroke": perfKeystroke, "perf cmdk": perfCmdK, "open-docs": openDocs,
            "perf settings": perfSettings, "appearance": appearance, "press": press, "seed prefs": seedPreferences,
            "seed quicklinks": seedQuicklinks, "perf push": perfPush, "perf argfocus": perfArgFocus, "drag": drag,
            "swatch": swatch, "perf sampler": perfSampler, "windows": windows, "perf window": perfWindow,
            "hid mapping": hidMapping, "capslock": capsLock, "tap listen": tapListen, "perf ai": perfAI,
            "seed clipboard": seedClipboard, "move": move, "scroll": scroll, "dclick": click
        ]
        let argv = UnsafeBufferPointer(start: CommandLine.unsafeArgv, count: Int(CommandLine.argc)).dropFirst()
        guard let arguments = utf8Arguments(argv) else { fail("an argument is not valid UTF-8 text") }
        let options = Options(arguments)
        let twoWords = ["perf", "seed", "hid", "tap"].contains(options.words.first)
        let name = options.words.prefix(twoWords ? 2 : 1).joined(separator: " ")
        guard let command = commands[name] else {
            fail("usage: helmctl \(commands.keys.sorted().joined(separator: "|")) [--bundle-id <id>]")
        }
        if onDesktop {
            requireDesktopSafe(name == "ax" ? options.words.prefix(2).joined(separator: " ") : name, options)
        }
        releaseModifiersOnSignals()
        command(options)
    }
}
