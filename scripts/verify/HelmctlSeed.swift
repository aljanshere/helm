import Foundation
import SQLite3

func installedApps() -> [(item: String, stem: String)] {
    let folders = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities"]
    let apps = folders.flatMap { folder in
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return names.filter { $0.hasSuffix(".app") }.compactMap { name -> (item: String, stem: String)? in
            guard let bundleID = Bundle(path: "\(folder)/\(name)")?.bundleIdentifier else { return nil }
            let letters = name.dropLast(4).lowercased().filter { ("a"..."z").contains($0) }
            return ("app:\(bundleID)", String(letters.prefix(3)))
        }
    }
    var seen = Set<String>()
    return apps.filter { seen.insert($0.item).inserted }.sorted { $0.item < $1.item }
}

func seedPreferences(_ options: Options) {
    guard options.words == ["seed", "prefs"], let directory = options.dataDirectory else {
        fail("usage: helmctl seed prefs --data <dir> --aliases <n> --favorites <n>")
    }
    let path = "\(directory)/helm.sqlite"
    var database: OpaquePointer?
    guard FileManager.default.fileExists(atPath: path),
          sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        fail("\(path) is missing: launch Helm with --data \(directory) once first")
    }
    defer { sqlite3_close(database) }
    let apps = installedApps()
    guard apps.count >= max(options.aliases, options.favorites) else { fail("only \(apps.count) apps are installed") }
    let upsert = """
        INSERT INTO item_preferences (item_id, alias, favorite_order) VALUES (?, ?, ?)
        ON CONFLICT(item_id) DO UPDATE SET alias = excluded.alias, favorite_order = excluded.favorite_order
        """
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, upsert, -1, &statement, nil) == SQLITE_OK else {
        fail("item_preferences is missing in \(path): \(String(cString: sqlite3_errmsg(database)))")
    }
    defer { sqlite3_finalize(statement) }
    sqlite3_exec(database, "BEGIN", nil, nil, nil)
    for (index, app) in apps.prefix(max(options.aliases, options.favorites)).enumerated() {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, app.item, -1, transient)
        if index < options.aliases {
            sqlite3_bind_text(statement, 2, "\(app.stem)\(index)", -1, transient)
        } else {
            sqlite3_bind_null(statement, 2)
        }
        if index < options.favorites {
            sqlite3_bind_double(statement, 3, Double(index + 1))
        } else {
            sqlite3_bind_null(statement, 3)
        }
        guard sqlite3_step(statement) == SQLITE_DONE else {
            fail("seeding \(app.item) failed: \(String(cString: sqlite3_errmsg(database)))")
        }
        sqlite3_reset(statement)
    }
    sqlite3_exec(database, "COMMIT", nil, nil, nil)
    emit(["path": path, "aliases": options.aliases, "favorites": options.favorites])
}

func seedQuicklinks(_ options: Options) {
    guard options.words == ["seed", "quicklinks"], let directory = options.dataDirectory, options.seedCount > 0 else {
        fail("usage: helmctl seed quicklinks --data <dir> --count <n>")
    }
    let path = "\(directory)/helm.sqlite"
    var database: OpaquePointer?
    guard FileManager.default.fileExists(atPath: path),
          sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        fail("\(path) is missing: launch Helm with --data \(directory) once first")
    }
    defer { sqlite3_close(database) }
    let insert = """
        INSERT INTO quicklinks (id, name, link, open_with, created_at, updated_at)
        VALUES (?, ?, ?, NULL, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000')
        """
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, insert, -1, &statement, nil) == SQLITE_OK else {
        fail("quicklinks is missing in \(path): \(String(cString: sqlite3_errmsg(database)))")
    }
    defer { sqlite3_finalize(statement) }
    let words = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel", "india", "juliet"]
    sqlite3_exec(database, "BEGIN", nil, nil, nil)
    for index in 0..<options.seedCount {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let name = "Seed \(words[index % words.count]) \(index)"
        sqlite3_bind_text(statement, 1, String(format: "SEED%022d", index), -1, transient)
        sqlite3_bind_text(statement, 2, name, -1, transient)
        sqlite3_bind_text(statement, 3, "https://example.com/\(index)", -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            fail("seeding \(name) failed: \(String(cString: sqlite3_errmsg(database)))")
        }
        sqlite3_reset(statement)
    }
    sqlite3_exec(database, "COMMIT", nil, nil, nil)
    emit(["path": path, "quicklinks": options.seedCount])
}

/// ↵ on a view command at root to its screen drawn, read from Helm's `push_render_ms` lines. Esc pops back to root,
/// which gives the query back, so each ↵ pushes the same command again.
func perfPush(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    if !panelOnScreen(pid) {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the panel did not show") }
        Thread.sleep(forTimeInterval: 0.05)
    }
    for character in options.thenType ?? "search quicklinks" {
        postText(String(character))
        Thread.sleep(forTimeInterval: 0.03)
    }
    let push = {
        Thread.sleep(forTimeInterval: 0.3)
        post(combo("return"))
        Thread.sleep(forTimeInterval: 0.3)
        guard panelOnScreen(pid) else { fail("the panel hid after ↵: the top row is not a view command") }
        post(combo("esc"))
    }
    push()
    Thread.sleep(forTimeInterval: 1.1)
    let start = Date()
    (0..<options.count).forEach { _ in push() }
    Thread.sleep(forTimeInterval: 1)
    let samples = logMessages(since: start, category: "perf", pid: pid).compactMap { metric("push_render_ms", in: $0) }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "samples_ms": samples
    ])
}
