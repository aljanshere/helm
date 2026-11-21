import AppKit

/// On a real Mac's desktop, TextEdit may hold its owner's documents, so teardown quits only the one launch started.
let onDesktop = ProcessInfo.processInfo.environment["HELM_VERIFY_DESKTOP"] == "1"
let laneTextEditPID = "\(root)/textedit.pid"

func laneTextEdit() -> NSRunningApplication? {
    guard let saved = FileManager.default.contents(atPath: laneTextEditPID),
          let text = String(bytes: saved, encoding: .utf8), let pid = Int32(text) else { return nil }
    return helmProcesses("com.apple.TextEdit").first { $0.processIdentifier == pid }
}

func openScratchDocument() {
    let textEdits = helmProcesses("com.apple.TextEdit")
    if onDesktop, !textEdits.isEmpty, laneTextEdit() == nil {
        fail("TextEdit is open on this desktop; launch needs it closed, so teardown never quits its owner's documents")
    }
    FileManager.default.createFile(atPath: scratchPath, contents: Data())
    run("/usr/bin/open", ["-a", "TextEdit", scratchPath])
    _ = waitUntil(timeout: 5) { !helmProcesses("com.apple.TextEdit").isEmpty }
    if onDesktop, textEdits.isEmpty, let started = helmProcesses("com.apple.TextEdit").first {
        FileManager.default.createFile(atPath: laneTextEditPID, contents: Data("\(started.processIdentifier)".utf8))
    }
}

func quitScratchTextEdit() {
    guard onDesktop else {
        helmProcesses("com.apple.TextEdit").forEach { $0.forceTerminate() }
        return
    }
    laneTextEdit()?.forceTerminate()
    try? FileManager.default.removeItem(atPath: laneTextEditPID)
}

/// Opens n blank TextEdit documents, scratch2.txt and on, next to the scratch document.
func openDocs(_ options: Options) {
    guard let count = options.words.dropFirst().first.flatMap(Int.init), count > 0 else {
        fail("usage: helmctl open-docs <n>")
    }
    let paths = (2...count + 1).map { "\(root)/scratch\($0).txt" }
    for path in paths { FileManager.default.createFile(atPath: path, contents: Data()) }
    run("/usr/bin/open", ["-a", "TextEdit"] + paths)
    emit(["opened": paths])
}

/// Empties the scratch document and deletes the ones `open-docs` made, so TextEdit's window restoration cannot bring
/// them back in a later lane.
func resetScratchDocuments() {
    FileManager.default.createFile(atPath: scratchPath, contents: Data())
    let names = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
    for name in names where name.range(of: #"^scratch\d+\.txt$"#, options: .regularExpression) != nil {
        try? FileManager.default.removeItem(atPath: "\(root)/\(name)")
    }
}
