import AppKit

/// The lane the host wrapper drives for. Its folder holds the app copy, the shots, and what teardown puts back.
let lane = ProcessInfo.processInfo.environment["HELM_VERIFY_LANE"].flatMap { $0.isEmpty ? nil : $0 }
/// A real Mac's desktop, where the driver must not reach its owner's apps, files, clipboard, or settings.
let onDesktop = ProcessInfo.processInfo.environment["HELM_VERIFY_DESKTOP"] == "1"
let pasteboardSave = "pasteboard.plist"
let appearanceSave = "appearance.plist"
/// lock.sh hands a lock idle this long to another lane, so a save idle this long is a crashed lane's.
let laneIdleLimit: TimeInterval = 15 * 60

func requireDesktopSafe(_ name: String, _ options: Options) {
    guard DesktopPolicy.commands.contains(name) else { fail("\(name) is refused on a real Mac's desktop") }
    guard DesktopPolicy.isVerifyBundleID(options.bundleID) else { fail("\(options.bundleID) is not Helm Verify") }
    guard options.into == nil else { fail("--into is refused on a desktop; keys go only to Helm Verify") }
    guard options.environment.isEmpty else { fail("--env is refused on a desktop") }
}

func laneFolder() -> String {
    guard let lane, DesktopPolicy.isLaneName(lane) else {
        fail("HELM_VERIFY_LANE must name the lane; run the driver through scripts/verify/helmctl")
    }
    return "\(root)/lanes/\(lane)"
}

/// What the lane saved to put back at teardown. It counts only for the lane that saved it, and only while that lane
/// keeps calling: every call touches it, so one idle past the lock's limit is a crashed lane's and gets discarded.
func loadSave(_ name: String) -> [String: Any]? {
    let path = "\(laneFolder())/\(name)"
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
    let modified = attributes[.modificationDate] as? Date ?? .distantPast
    guard let data = FileManager.default.contents(atPath: path),
          let saved = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
          saved["lane"] as? String == lane, Date().timeIntervalSince(modified) < laneIdleLimit else {
        try? FileManager.default.removeItem(atPath: path)
        return nil
    }
    return saved
}

/// Owner-only, because a clipboard save may hold a password.
func save(_ name: String, _ payload: [String: Any]) {
    let saved = payload.merging(["lane": lane ?? "", "saved": Date()]) { $1 }
    guard let data = try? PropertyListSerialization.data(fromPropertyList: saved, format: .binary, options: 0) else {
        fail("could not encode \(name)")
    }
    try? FileManager.default.createDirectory(atPath: laneFolder(), withIntermediateDirectories: true)
    guard FileManager.default.createFile(
        atPath: "\(laneFolder())/\(name)", contents: data, attributes: [.posixPermissions: 0o600]
    ) else { fail("could not write \(name)") }
}

func touchSaves() {
    for name in [pasteboardSave, appearanceSave] where loadSave(name) != nil {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: "\(laneFolder())/\(name)")
    }
}

/// Keeps every item's types in the order its owner wrote them, so rich content reads back as it was.
func snapshotPasteboard() {
    guard loadSave(pasteboardSave) == nil else { return }
    let board = NSPasteboard.general
    let items: [[String: Any]] = (board.pasteboardItems ?? []).map { item in
        let types = item.types.filter { item.data(forType: $0) != nil }
        return ["types": types.map(\.rawValue), "data": types.compactMap { item.data(forType: $0) }]
    }
    save(pasteboardSave, ["items": items, "change_count": board.changeCount])
}

/// "unchanged" leaves the board alone when nothing wrote it since the save, so its owner's copy stays byte for byte.
func restorePasteboard() -> String {
    guard let saved = loadSave(pasteboardSave), let items = saved["items"] as? [[String: Any]] else { return "none" }
    try? FileManager.default.removeItem(atPath: "\(laneFolder())/\(pasteboardSave)")
    let board = NSPasteboard.general
    guard board.changeCount != saved["change_count"] as? Int else { return "unchanged" }
    board.clearContents()
    board.writeObjects(items.map { entry in
        let item = NSPasteboardItem()
        let types = entry["types"] as? [String] ?? []
        zip(types, entry["data"] as? [Data] ?? []).forEach { item.setData($1, forType: .init($0)) }
        return item
    })
    return "restored"
}
