import AppKit
import SQLite3

/// `pb set <text> --type <uti>` adds an empty `<uti>` beside the text, such as a concealed or transient mark.
func setPasteboardText(_ text: String, mark: String?) {
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    if let mark { item.setData(Data(), forType: NSPasteboard.PasteboardType(mark)) }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects([item])
}

func pasteboardWrite(_ options: Options) {
    let pasteboard = NSPasteboard.general
    switch options.words.dropFirst().first {
    case "set-image":
        let size = 64
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size / 2, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { fail("could not make a bitmap") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.systemRed.setFill()
        NSRect(x: 0, y: 0, width: size, height: size / 2).fill()
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else { fail("could not encode a PNG") }
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
    case "set-rtf":
        let text = NSAttributedString(string: "Rich bold text", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        guard let rtf = text.rtf(from: NSRange(location: 0, length: text.length)) else { fail("could not make RTF") }
        pasteboard.clearContents()
        pasteboard.setData(rtf, forType: .rtf)
        pasteboard.setString(text.string, forType: .string)
    case "set-long":
        guard options.seedCount > 0 else { fail("usage: helmctl pb set-long --count <bytes>") }
        let filler = String(repeating: "lorem ipsum ", count: options.seedCount / 12)
        setPasteboardText(filler + "zebracorn", mark: nil)
    default: fail("usage: helmctl pb set-image | pb set-rtf | pb set-long --count <bytes>")
    }
    recordPasteboardWrite()
    emit(["types": pasteboard.types?.map(\.rawValue) ?? [], "change_count": pasteboard.changeCount])
}

/// Text entries last copied two days ago, so a one-day retention expires them.
func seedClipboard(_ options: Options) {
    guard options.words == ["seed", "clipboard"], let directory = options.dataDirectory, options.seedCount > 0 else {
        fail("usage: helmctl seed clipboard --data <dir> --count <n>")
    }
    let path = "\(directory)/helm.sqlite"
    var database: OpaquePointer?
    guard FileManager.default.fileExists(atPath: path),
          sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        fail("\(path) is missing: launch Helm with --data \(directory) once first")
    }
    defer { sqlite3_close(database) }
    // As in Helm: an FTS5 merge these inserts start must zero the pages it frees.
    sqlite3_exec(database, "PRAGMA secure_delete = ON", nil, nil, nil)
    let insert = """
        INSERT INTO clipboard_entries (id, kind, title, text, content_hash, first_copied_at, last_copied_at)
        VALUES (?1, 'text', ?2, ?2, ?1, strftime('%Y-%m-%d %H:%M:%f', 'now', '-2 days'),
            strftime('%Y-%m-%d %H:%M:%f', 'now', '-2 days'))
        """
    let statement = prepare(insert, in: database, path: path)
    defer { sqlite3_finalize(statement) }
    sqlite3_exec(database, "BEGIN", nil, nil, nil)
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    for index in 0..<options.seedCount {
        sqlite3_bind_text(statement, 1, "seed\(index)-\(UUID().uuidString)", -1, transient)
        sqlite3_bind_text(statement, 2, "seeded entry \(index) with some words to search", -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            fail("seeding entry \(index) failed: \(String(cString: sqlite3_errmsg(database)))")
        }
        sqlite3_reset(statement)
    }
    sqlite3_exec(database, "COMMIT", nil, nil, nil)
    emit(["path": path, "entries": options.seedCount])
}
