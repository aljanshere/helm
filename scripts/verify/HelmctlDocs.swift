import Foundation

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
