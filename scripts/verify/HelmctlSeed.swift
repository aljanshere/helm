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

func prepare(_ sql: String, in database: OpaquePointer?, path: String) -> OpaquePointer? {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
        fail("a table is missing in \(path): \(String(cString: sqlite3_errmsg(database)))")
    }
    return statement
}

func seedQuicklinks(_ options: Options) {
    guard options.words == ["seed", "quicklinks"], let directory = options.dataDirectory, options.seedCount > 0 else {
        fail("usage: helmctl seed quicklinks --data <dir> --count <n> [--fallback]")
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
    let statement = prepare(insert, in: database, path: path)
    defer { sqlite3_finalize(statement) }
    // A fallback seed takes the query as its one argument, gets the alias fb<n>, and follows Search Google.
    let fallbackStatement = prepare("""
        INSERT INTO item_preferences (item_id, alias, fallback_order) VALUES (?, ?, ?)
        ON CONFLICT(item_id) DO UPDATE SET alias = excluded.alias, fallback_order = excluded.fallback_order
        """, in: database, path: path)
    defer { sqlite3_finalize(fallbackStatement) }
    let words = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel", "india", "juliet"]
    sqlite3_exec(database, "BEGIN", nil, nil, nil)
    for index in 0..<options.seedCount {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let name = "Seed \(words[index % words.count]) \(index)"
        let id = String(format: "SEED%022d", index)
        sqlite3_bind_text(statement, 1, id, -1, transient)
        sqlite3_bind_text(statement, 2, name, -1, transient)
        let link = "https://example.com/\(index)" + (options.fallback ? "?q={argument}" : "")
        sqlite3_bind_text(statement, 3, link, -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            fail("seeding \(name) failed: \(String(cString: sqlite3_errmsg(database)))")
        }
        sqlite3_reset(statement)
        guard options.fallback else { continue }
        sqlite3_bind_text(fallbackStatement, 1, "quicklink:\(id)", -1, transient)
        sqlite3_bind_text(fallbackStatement, 2, "fb\(index)", -1, transient)
        sqlite3_bind_double(fallbackStatement, 3, Double(index + 2))
        guard sqlite3_step(fallbackStatement) == SQLITE_DONE else {
            fail("seeding the fallback \(name) failed: \(String(cString: sqlite3_errmsg(database)))")
        }
        sqlite3_reset(fallbackStatement)
    }
    sqlite3_exec(database, "COMMIT", nil, nil, nil)
    emit(["path": path, "quicklinks": options.seedCount, "fallback": options.fallback])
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

/// SplitMix64, so every `seed files` run writes the same names.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// Writes `--count` empty files with made-up names in folders under `--data`, a folder inside the lane's folder, so
/// Spotlight indexes as many names as a real home folder holds; the VMs hold too few to show a slow file search.
/// A name is one or two words from the system word list, now and then a common file word, joined the ways file
/// names join words.
func seedFiles(_ options: Options) {
    guard options.words == ["seed", "files"], let folder = options.dataDirectory, options.seedCount > 0 else {
        fail("usage: helmctl seed files --data <dir> --count <n>")
    }
    guard DesktopPolicy.isInside(folder, laneFolder()) else { fail("--data must be inside \(laneFolder())") }
    guard let list = try? String(contentsOfFile: "/usr/share/dict/words", encoding: .utf8) else {
        fail("/usr/share/dict/words is missing")
    }
    let words = list.split(separator: "\n").map { $0.lowercased() }.filter { (2...10).contains($0.count) }
    let common = [
        "doc", "docs", "document", "develop", "developer", "config", "index", "main", "test", "readme", "notes",
        "report", "build", "data", "image", "photo", "draft", "final", "backup", "plan", "spec", "todo", "download",
        "invoice", "project", "screenshot", "budget", "resume", "meeting", "summary"
    ]
    let extensions = ["txt", "md", "pdf", "png", "jpg", "json", "swift", "js", "html", "csv"]
    let joins: [(String, String) -> String] = [
        { first, _ in first }, { first, _ in first }, { "\($0)-\($1)" }, { "\($0)_\($1)" }, { "\($0) \($1)" },
        { $0 + $1.capitalized }, { $0 + $1 }
    ]
    var generator = SeededGenerator(state: 91)
    func word() -> String {
        let list = Int.random(in: 0..<50, using: &generator) == 0 ? common : words
        return list[Int.random(in: 0..<list.count, using: &generator)]
    }
    var parent = folder
    for index in 0..<options.seedCount {
        if index.isMultiple(of: 300) {
            parent = "\(folder)/\(word())/\(word())-\(index / 300)"
            do {
                try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
            } catch {
                fail("could not create \(parent): \(error)")
            }
        }
        let name = joins[Int.random(in: 0..<joins.count, using: &generator)](word(), word())
        let type = extensions[Int.random(in: 0..<extensions.count, using: &generator)]
        guard FileManager.default.createFile(atPath: "\(parent)/\(name).\(type)", contents: nil) else {
            fail("could not create a file in \(parent)")
        }
    }
    emit(["path": folder, "files": options.seedCount])
}

/// The last key of a typed text to the first file rows of its search, at root or on Search Files, whichever shows,
/// read from Helm's `root_files_ms` and `file_results_ms` lines. Esc clears the text after each search, so each one
/// types the whole text again. A search that lands no rows within `--seconds` (at most 3) counts as missed.
func perfFiles(_ options: Options) {
    guard let pid = helmPID(options), panelOnScreen(pid), let text = options.thenType else {
        fail("usage: helmctl perf files --type <text> [--n <count>] [--gap-ms <n>] [--seconds <n>], panel showing")
    }
    guardPerfKeys(pid)
    let search = {
        for character in text {
            guard panelOnScreen(pid) else { fail("the panel hid during the run; stopped typing") }
            postText(String(character))
            Thread.sleep(forTimeInterval: options.gap > 0 ? options.gap : 0.04)
        }
        Thread.sleep(forTimeInterval: min(options.seconds, 3))
        post(combo("esc"))
        Thread.sleep(forTimeInterval: 0.4)
    }
    // An untimed first search keeps the cold first query after launch out of the samples.
    search()
    Thread.sleep(forTimeInterval: 1.1)
    let start = Date()
    (0..<options.count).forEach { _ in search() }
    Thread.sleep(forTimeInterval: 1)
    let messages = logMessages(since: start, category: "perf", pid: pid)
    let samples = fileRowTimes(in: messages, textLength: text.count)
    emit([
        "probe": "files",
        "text": text,
        "n": samples.count,
        "missed": options.count - samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "samples_ms": samples
    ])
}

/// Arrow keys over the shown list, ten down then ten up, read from Helm's `list_move_ms` lines: the key to the moved
/// selection drawn.
func perfMove(_ options: Options) {
    guard let pid = helmPID(options), panelOnScreen(pid) else {
        fail("usage: helmctl perf move [--n <count>] [--gap-ms <n>], panel showing a list")
    }
    guardPerfKeys(pid)
    let gap = options.gap > 0 ? options.gap : 0.08
    // `log show --start` reads whole seconds, so a move from just before the run would count.
    Thread.sleep(forTimeInterval: 1.1)
    let start = Date()
    for step in 0..<options.count {
        guard panelOnScreen(pid) else { fail("the panel hid during the run") }
        post(combo(step % 20 < 10 ? "down" : "up"))
        Thread.sleep(forTimeInterval: gap)
    }
    Thread.sleep(forTimeInterval: 1)
    let samples = logMessages(since: start, category: "perf", pid: pid).compactMap { metric("list_move_ms", in: $0) }
    emit([
        "probe": "move",
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "gap_ms": gap * 1000,
        "samples_ms": samples
    ])
}

/// Alias plus space to the caret in the first argument field, read from Helm's `argument_focus_ms` lines. Esc clears
/// the search text after each run, which hides the argument fields again.
func perfArgFocus(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    if !panelOnScreen(pid) {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the panel did not show") }
        Thread.sleep(forTimeInterval: 0.05)
    }
    let focus = {
        for character in options.thenType ?? "fb0" {
            postText(String(character))
            Thread.sleep(forTimeInterval: 0.05)
        }
        Thread.sleep(forTimeInterval: 0.2)
        post(combo("space"))
        Thread.sleep(forTimeInterval: 0.3)
        guard panelOnScreen(pid) else { fail("the panel hid during the run") }
        post(combo("esc"))
        Thread.sleep(forTimeInterval: 0.2)
    }
    focus()
    Thread.sleep(forTimeInterval: 1.1)
    let start = Date()
    (0..<options.count).forEach { _ in focus() }
    Thread.sleep(forTimeInterval: 1)
    let samples = logMessages(since: start, category: "perf", pid: pid)
        .compactMap { metric("argument_focus_ms", in: $0) }
    emit([
        "n": samples.count,
        "p50_ms": percentile(0.5, of: samples) ?? -1,
        "p95_ms": percentile(0.95, of: samples) ?? -1,
        "max_ms": samples.max() ?? -1,
        "samples_ms": samples
    ])
}
