import AppKit

/// The lane the host wrapper drives for. Its folder holds the app copy, the shots, and what teardown puts back.
let lane = ProcessInfo.processInfo.environment["HELM_VERIFY_LANE"].flatMap { $0.isEmpty ? nil : $0 }
/// A real Mac's desktop, where the driver must not reach its owner's apps, files, clipboard, or settings.
let onDesktop = ProcessInfo.processInfo.environment["HELM_VERIFY_DESKTOP"] == "1"
/// The desktop test build (`HelmDesktopTestBuild=YES`), the only Helm a desktop lane launches.
let desktopBundleID = "com.aljan.helm.verify-desktop"
let pasteboardSave = "pasteboard.plist"
let pasteboardWriteSave = "pasteboard-write.plist"
let appearanceSave = "appearance.plist"

func requireDesktopSafe(_ name: String, _ options: Options) {
    guard DesktopPolicy.commands.contains(name) else { fail("\(name) is refused on a real Mac's desktop") }
    guard DesktopPolicy.isVerifyBundleID(options.bundleID) else { fail("\(options.bundleID) is not Helm Verify") }
    guard options.into == nil else { fail("--into is refused on a desktop; keys go only to Helm Verify") }
    guard options.environment.isEmpty else { fail("--env is refused on a desktop") }
}

/// On a desktop every key of a perf run or a `hotkey` call goes through the guard, bound for Helm Verify, so the run
/// stops on the first key macOS would route to another app, and the guard drops that key.
func guardPerfKeys(_ pid: Int) {
    if onDesktop { keyTargetPID = pid_t(pid) }
}

/// Only the desktop test build keeps every effect inside Helm; a plain Helm Verify can sleep the Mac or paste into
/// its owner's app. A build of the same id that its owner runs stays up, so launch refuses rather than quit it.
func requireDesktopLaunch(app: String, bundleID: String, dataDirectory: String) {
    guard DesktopPolicy.isVerifyBundleID(bundleID) else { fail("\(bundleID) is not a Helm Verify build") }
    guard Bundle(path: app)?.object(forInfoDictionaryKey: "HelmDesktopTestBuild") as? String == "YES" else {
        fail("\(app) is not a desktop test build; build it with build-app.sh <sha> --bundle-id \(desktopBundleID)")
    }
    guard DesktopPolicy.isInside(app, laneFolder()), DesktopPolicy.isInside(dataDirectory, laneFolder()) else {
        fail("on a desktop the app and --data must be inside \(laneFolder())")
    }
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter(isOutsideLane)
    guard others.isEmpty else {
        fail("\(bundleID) already runs from \(others.compactMap(\.bundleURL?.path)), outside this lane; I leave it")
    }
}

func isOutsideLane(_ app: NSRunningApplication) -> Bool {
    !(app.bundleURL.map { DesktopPolicy.isInside($0.path, laneFolder()) } ?? false)
}

func laneFolder() -> String {
    guard let lane, DesktopPolicy.isLaneName(lane) else {
        fail("HELM_VERIFY_LANE must name the lane; run the driver through scripts/verify/helmctl")
    }
    return "\(root)/lanes/\(lane)"
}

let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/"
    + "lsregister"

/// Every launch registers the lane's app copy with LaunchServices, where it claims helm: links. The wrapper deletes
/// the copy after teardown, so its registration goes first; a failed unregister shows as a nonzero status.
func unregisterLaneApps() -> [String: Int32] {
    let folder = "\(laneFolder())/app"
    let apps = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }
    return Dictionary(uniqueKeysWithValues: apps.map { name in
        ("\(folder)/\(name)", exitStatus(lsregister, ["-u", "\(folder)/\(name)"]))
    })
}

/// What the lane saved to put back at teardown. It belongs to the lane whose folder and name it carries, however long
/// that lane paused, so only its own teardown uses it.
func loadSave(_ name: String) -> [String: Any]? {
    let path = "\(laneFolder())/\(name)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    guard let data = FileManager.default.contents(atPath: path),
          let saved = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
          saved["lane"] as? String == lane else {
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

/// Every item's types in the order its owner wrote them, so rich content reads back as it was.
func boardItems() -> [[(type: String, data: Data)]] {
    (NSPasteboard.general.pasteboardItems ?? []).map { item in
        item.types.compactMap { type in item.data(forType: type).map { (type.rawValue, $0) } }
    }
}

func snapshotPasteboard() {
    guard loadSave(pasteboardSave) == nil else { return }
    let items: [[String: Any]] = boardItems().map { ["types": $0.map(\.type), "data": $0.map(\.data)] }
    save(pasteboardSave, ["items": items, "change_count": NSPasteboard.general.changeCount])
}

/// Every lane write to the board calls this, so teardown can tell the lane's last write from a later copy.
func recordPasteboardWrite() {
    save(pasteboardWriteSave, [
        "change_count": NSPasteboard.general.changeCount, "digest": PasteboardRestore.digest(boardItems())
    ])
}

/// Puts the saved board back only while the board still holds the lane's last write, byte for byte.
func restorePasteboard() -> String {
    defer {
        for name in [pasteboardSave, pasteboardWriteSave] {
            try? FileManager.default.removeItem(atPath: "\(laneFolder())/\(name)")
        }
    }
    guard let saved = loadSave(pasteboardSave), let items = saved["items"] as? [[String: Any]],
          let savedChangeCount = saved["change_count"] as? Int else { return "none" }
    let written = loadSave(pasteboardWriteSave)
    let lastWrite = (written?["change_count"] as? Int).flatMap { count in
        (written?["digest"] as? String).map { PasteboardRestore.Write(changeCount: count, digest: $0) }
    }
    let board = NSPasteboard.general
    let decision = PasteboardRestore.decide(
        savedChangeCount: savedChangeCount, lastWrite: lastWrite, changeCount: board.changeCount
    ) { PasteboardRestore.digest(boardItems()) }
    guard decision == .restored else { return decision.rawValue }
    board.clearContents()
    board.writeObjects(items.map { entry in
        let item = NSPasteboardItem()
        let types = entry["types"] as? [String] ?? []
        zip(types, entry["data"] as? [Data] ?? []).forEach { item.setData($1, forType: .init($0)) }
        return item
    })
    return decision.rawValue
}

/// ⌘C, ⌘X and ⌘V would read or replace the owner's clipboard, and a shot would carry what was pasted to the host.
func refuseClipboardKeys(_ steps: String) {
    let clipboardKeys = Set(["c", "x", "v"].compactMap { KeyCombo.keyCodes[$0] })
    for step in steps.split(separator: " ") {
        guard let pressed = KeyCombo(String(step)), pressed.modifiers.contains(.cmd),
              clipboardKeys.contains(pressed.keyCode) else { continue }
        fail("\(step) is refused on a real Mac's desktop: it reaches the owner's clipboard")
    }
}
