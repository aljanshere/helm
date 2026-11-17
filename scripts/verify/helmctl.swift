import AppKit
import Darwin

let root = "/tmp/helm-verify"
let pasteboardSnapshot = "\(root)/pasteboard.plist"
let scratchPath = "\(root)/scratch.txt"

struct Options {
    var words: [String] = []
    var bundleID = "com.aljan.helm.verify"
    var dataDirectory: String?
    var seconds = 120.0

    init(_ arguments: [String]) {
        var rest = arguments[...]
        func value(of flag: String) -> String {
            guard let value = rest.popFirst() else { fail("\(flag) needs a value") }
            return value
        }
        while let word = rest.popFirst() {
            switch word {
            case "--bundle-id": bundleID = value(of: word)
            case "--data": dataDirectory = value(of: word)
            case "--seconds":
                guard let number = Double(value(of: word)) else { fail("--seconds needs a number") }
                seconds = number
            default: words.append(word)
            }
        }
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("helmctl: \(message)\n".utf8))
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

func snapshotPasteboard() {
    guard !FileManager.default.fileExists(atPath: pasteboardSnapshot) else { return }
    let items = (NSPasteboard.general.pasteboardItems ?? []).map { item in
        Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
            item.data(forType: type).map { (type.rawValue, $0) }
        })
    }
    guard let data = try? PropertyListSerialization.data(fromPropertyList: items, format: .binary, options: 0) else {
        fail("could not encode the pasteboard snapshot")
    }
    FileManager.default.createFile(atPath: pasteboardSnapshot, contents: data)
}

func restorePasteboard() -> Bool {
    guard let data = FileManager.default.contents(atPath: pasteboardSnapshot),
          let items = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Data]] else {
        return false
    }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects(items.map { entries in
        let item = NSPasteboardItem()
        entries.forEach { item.setData($0.value, forType: NSPasteboard.PasteboardType($0.key)) }
        return item
    })
    try? FileManager.default.removeItem(atPath: pasteboardSnapshot)
    return true
}

func run(_ path: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    do { try process.run() } catch { fail("\(path) failed: \(error)") }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fail("\(path) \(arguments) exited \(process.terminationStatus)") }
}

func openScratchDocument() {
    FileManager.default.createFile(atPath: scratchPath, contents: Data())
    run("/usr/bin/open", ["-a", "TextEdit", scratchPath])
    _ = waitUntil(timeout: 5) { !helmProcesses("com.apple.TextEdit").isEmpty }
}

func readyLine(stream: Process, pipe: Pipe, timeout: TimeInterval) -> [String: Any]? {
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { stream.terminate() }
    var buffer = Data()
    while true {
        let chunk = pipe.fileHandleForReading.availableData
        if chunk.isEmpty { return nil }
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = buffer[..<newline]
            buffer.removeSubrange(...newline)
            guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let message = entry["eventMessage"] as? String,
                  message.hasPrefix("launcher.ready") else { continue }
            stream.terminate()
            return entry
        }
    }
}

func launch(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl launch <Helm.app> --data <dir>") }
    let app = options.words[1]
    guard let bundleID = Bundle(path: app)?.bundleIdentifier else { fail("\(app) is not an app bundle") }
    guard let dataDirectory = options.dataDirectory else { fail("launch needs --data <dir>") }
    let previous = quit(bundleID)
    snapshotPasteboard()
    openScratchDocument()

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
        "--env", "HELM_LAUNCHER_HOTKEY=ctrl+opt+cmd+f19", app
    ])
    guard let entry = readyLine(stream: stream, pipe: pipe, timeout: 15) else {
        fail("no launcher.ready line within 15 s")
    }
    emit([
        "bundle_id": bundleID, "pid": entry["processID"] ?? -1, "ready": entry["eventMessage"] ?? "",
        "open_to_ready_ms": milliseconds(since: start), "quit_before_launch": previous["quit"] ?? 0
    ])
}

func teardown(_ options: Options) {
    let quitResult = quit(options.bundleID)
    let restored = restorePasteboard()
    helmProcesses("com.apple.TextEdit").forEach { $0.forceTerminate() }
    FileManager.default.createFile(atPath: scratchPath, contents: Data())
    emit(["quit": quitResult, "pasteboard_restored": restored])
}

func frame(_ rect: CGRect) -> [String: Double] {
    ["x": rect.origin.x, "y": rect.origin.y, "width": rect.width, "height": rect.height]
}

func windows(of pid: pid_t) -> [[String: Any]] {
    let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    return all.filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid }.map { window in
        let bounds = (window[kCGWindowBounds as String] as? NSDictionary)
            .flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) } ?? .zero
        return [
            "id": window[kCGWindowNumber as String] ?? 0,
            "layer": window[kCGWindowLayer as String] ?? 0,
            "alpha": window[kCGWindowAlpha as String] ?? 0,
            "onscreen": window[kCGWindowIsOnscreen as String] as? Bool ?? false,
            "name": window[kCGWindowName as String] ?? "",
            "frame": frame(bounds)
        ]
    }
}

func snap(_ options: Options) {
    let policies: [NSApplication.ActivationPolicy: String] = [
        .regular: "regular", .accessory: "accessory", .prohibited: "prohibited"
    ]
    let helm: [[String: Any]] = helmProcesses(options.bundleID).map { app in
        let owned = windows(of: app.processIdentifier)
        return [
            "pid": app.processIdentifier,
            "activation_policy": policies[app.activationPolicy] ?? "unknown",
            "windows": owned,
            "onscreen_windows": owned.filter { $0["onscreen"] as? Bool == true }.count
        ]
    }
    let mouse = NSEvent.mouseLocation
    let screens = NSScreen.screens
    let front = NSWorkspace.shared.frontmostApplication
    emit([
        "bundle_id": options.bundleID,
        "helm": helm,
        "frontmost": ["bundle_id": front?.bundleIdentifier ?? "", "pid": front?.processIdentifier ?? -1],
        "mouse": ["x": mouse.x, "y": mouse.y, "screen": screens.firstIndex { $0.frame.contains(mouse) } ?? -1],
        "screens": screens.map { frame($0.frame) }
    ])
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

let options = Options(Array(CommandLine.arguments.dropFirst()))
switch options.words.first {
case "launch": launch(options)
case "quit": emit(quit(options.bundleID))
case "teardown": teardown(options)
case "snap": snap(options)
case "perf" where options.words.dropFirst().first == "idle": perfIdle(options)
default: fail("usage: helmctl launch|quit|teardown|snap|perf idle [--bundle-id <id>]")
}
