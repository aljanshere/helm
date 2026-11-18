import Foundation
import SQLite3

/// Installed apps as Helm names them, `app:<bundle id>`, with a lowercase alias stem from the app name.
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

/// Writes aliases and favorites into the `item_preferences` table of a data folder Helm has already opened once, so
/// the table exists. Helm reads it at its next launch.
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
