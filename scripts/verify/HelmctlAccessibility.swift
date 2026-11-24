import AppKit
import ApplicationServices

func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
}

func axText(_ element: AXUIElement, _ attribute: String) -> String? {
    switch axValue(element, attribute) {
    case let string as String: string
    case let number as NSNumber: number.stringValue
    default: nil
    }
}

func axFrame(_ element: AXUIElement) -> [String: Double]? {
    var origin = CGPoint.zero
    var extent = CGSize.zero
    guard let position = axValue(element, kAXPositionAttribute), let size = axValue(element, kAXSizeAttribute),
          CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
          AXValueGetValue(unsafeBitCast(position, to: AXValue.self), .cgPoint, &origin),
          AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &extent),
          // A SwiftUI lazy stack reports rows it has not laid out at an infinite position, which JSON cannot hold.
          [origin.x, origin.y, extent.width, extent.height].allSatisfy(\.isFinite) else { return nil }
    return frame(CGRect(origin: origin, size: extent))
}

func axTree(_ element: AXUIElement, depth: Int, into nodes: inout [[String: Any]]) {
    guard depth < 16, nodes.count < 500 else { return }
    var node: [String: Any] = ["depth": depth, "role": axText(element, kAXRoleAttribute) ?? ""]
    let attributes = [("id", "AXIdentifier"), ("title", kAXTitleAttribute), ("description", kAXDescriptionAttribute),
                      ("value", kAXValueAttribute), ("selected", kAXSelectedAttribute),
                      ("main", kAXMainAttribute), ("minimized", kAXMinimizedAttribute),
                      ("focused", kAXFocusedAttribute), ("help", kAXHelpAttribute),
                      ("placeholder", "AXPlaceholderValue")]
    for (key, attribute) in attributes {
        if let text = axText(element, attribute), !text.isEmpty { node[key] = text }
    }
    if let frame = axFrame(element) { node["frame"] = frame }
    nodes.append(node)
    for child in axValue(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        axTree(child, depth: depth + 1, into: &nodes)
    }
}

func ax(_ options: Options) {
    let pid: Int?
    switch (options.words.dropFirst().first, options.words.count) {
    case ("panel", 2): pid = helmPID(options)
    case ("app", 3): pid = helmProcesses(options.words[2]).first.map { Int($0.processIdentifier) }
    default: fail("usage: helmctl ax panel | ax app <bundle id>")
    }
    guard let pid else { fail("the app is not running") }
    let nodes = axNodes(of: pid)
    var output: [String: Any] = ["pid": pid, "elements": nodes]
    if options.words[1] == "panel" {
        func value(_ id: String) -> Any {
            nodes.first { $0["id"] as? String == id }.map { $0["value"] ?? "" } ?? NSNull()
        }
        output["search"] = value("helm.search")
        let entries = tableRows(nodes, tableID: "helm.results")
        output["sections"] = entries.filter { ($0["images"] as? [Any])?.isEmpty ?? true }.map { $0["texts"] ?? [] }
        output["rows"] = entries.filter { !(($0["images"] as? [Any])?.isEmpty ?? true) }
        output["action_search"] = value("helm.actionPanel.search")
        output["action_sections"] = nodes.filter { $0["id"] as? String == "helm.actionPanel.section" }
            .map { $0["value"] ?? "" }
        output["action_rows"] = nodes.filter { $0["id"] as? String == "helm.actionPanel.row" }.map { row in
            ["title": row["description"] ?? "", "selected": row["selected"] as? String == "1"]
        }
        output["toast"] = nodes.first { $0["id"] as? String == "helm.toast" }.map { $0["description"] ?? "" }
            ?? NSNull()
        output["hud"] = value("helm.hud")
    }
    emit(output)
}

/// The focused text field's frame and the field editor's rect for the selection, which is the caret's line when
/// nothing is selected. On macOS 27 the rect's y is one line height above the drawn caret.
func caret(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    let app = AXUIElementCreateApplication(pid_t(pid))
    AXUIElementSetMessagingTimeout(app, 2)
    guard let focused = axValue(app, kAXFocusedUIElementAttribute) else { fail("no focused element") }
    let field = unsafeBitCast(focused, to: AXUIElement.self)
    func bounds(of range: CFTypeRef) -> CGRect? {
        var value: CFTypeRef?
        var rect = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(
            field, kAXBoundsForRangeParameterizedAttribute as CFString, range, &value
        ) == .success, let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(unsafeBitCast(value, to: AXValue.self), .cgRect, &rect) else { return nil }
        return rect
    }
    guard let range = axValue(field, kAXSelectedTextRangeAttribute), let rect = bounds(of: range) else {
        fail("the focused element has no text range bounds")
    }
    var selection = CFRange()
    var typed: CGRect?
    if AXValueGetValue(unsafeBitCast(range, to: AXValue.self), .cfRange, &selection), selection.location > 0 {
        var before = CFRange(location: 0, length: selection.location)
        typed = AXValueCreate(.cfRange, &before).flatMap { bounds(of: $0) }
    }
    var position = CGPoint.zero
    var size = CGSize.zero
    var drawn: [String: Any]?
    if let origin = axValue(field, kAXPositionAttribute), let extent = axValue(field, kAXSizeAttribute),
       AXValueGetValue(unsafeBitCast(origin, to: AXValue.self), .cgPoint, &position),
       AXValueGetValue(unsafeBitCast(extent, to: AXValue.self), .cgSize, &size) {
        drawn = drawnCaret(field: CGRect(origin: position, size: size), caret: rect, typed: typed)
    }
    emit([
        "id": axText(field, "AXIdentifier") ?? "", "value": axText(field, kAXValueAttribute) ?? "",
        "field": axFrame(field) ?? NSNull(), "caret": frame(rect), "drawn": drawn ?? NSNull()
    ])
}

/// The app's windows and its menu bar item. On macOS 27 the menu bar item owns no CGWindow, so this is the only
/// reading of it. The main menu stays out, because its Settings… and Quit Helm items would read as the status menu.
func axRoots(of pid: Int) -> [AXUIElement] {
    let app = AXUIElementCreateApplication(pid_t(pid))
    AXUIElementSetMessagingTimeout(app, 2)
    let windows = axValue(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    let extras = axValue(app, "AXExtrasMenuBar").map { [unsafeBitCast($0, to: AXUIElement.self)] } ?? []
    return windows + extras
}

func axNodes(of pid: Int) -> [[String: Any]] {
    var nodes: [[String: Any]] = []
    for root in axRoots(of: pid) {
        axTree(root, depth: 0, into: &nodes)
    }
    return nodes
}

/// The first Helm element whose identifier, title, or description is `name`.
func axElement(named name: String, in pid: Int) -> AXUIElement? {
    func find(_ element: AXUIElement, depth: Int) -> AXUIElement? {
        let names = ["AXIdentifier", kAXTitleAttribute, kAXDescriptionAttribute].compactMap { axText(element, $0) }
        if names.contains(name) { return element }
        guard depth < 16 else { return nil }
        return (axValue(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).lazy
            .compactMap { find($0, depth: depth + 1) }.first
    }
    return axRoots(of: pid).lazy.compactMap { find($0, depth: 0) }.first
}

/// Posts the key, then reads the element's frame every 5 ms, so an animation shows as the frames it draws. Only
/// changes are kept, each with its time since the key.
func frames(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl frames <ax id> --key <combo> [--seconds <n>]") }
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    guard let element = axElement(named: options.words[1], in: pid) else {
        fail("no Helm element named \(options.words[1])")
    }
    AXUIElementSetMessagingTimeout(element, 0.5)
    let first = axFrame(element)
    if let keys = options.keys {
        requireKeyTarget(options, helm: pid)
        post(combo(keys))
    }
    let start = DispatchTime.now().uptimeNanoseconds
    var samples: [[String: Any]] = []
    var last = first
    var reads = 0
    while elapsedMS(since: start) < min(options.seconds, 3) * 1000 {
        let current = axFrame(element)
        reads += 1
        if let current, current != last {
            samples.append(["ms": (elapsedMS(since: start) * 10).rounded() / 10, "frame": current])
            last = current
        }
        usleep(5000)
    }
    emit(["id": options.words[1], "key": options.keys ?? NSNull(), "start": first ?? NSNull(), "reads": reads,
          "changes": samples])
}

/// A press that opens a menu returns only when the menu closes, so a timeout after the press is reported, not
/// treated as a failure.
func press(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl press <ax id or title>") }
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    guard let target = axElement(named: options.words[1], in: pid) else {
        fail("no Helm element named \(options.words[1])")
    }
    AXUIElementSetMessagingTimeout(target, 1)
    let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
    Thread.sleep(forTimeInterval: 0.3)
    emit(["pressed": options.words[1], "ax_result": result.rawValue, "frontmost": frontmostBundleID()])
}

func watch(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl watch <ax id> [--key <combo>] [--seconds <n>]") }
    let id = options.words[1]
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    let panelX = panel(of: pid)?.frame.minX
    if let keys = options.keys {
        let pressed = combo(keys)
        requireKeyTarget(options, helm: pid)
        post(pressed)
    }
    let start = DispatchTime.now().uptimeNanoseconds
    if id == "panel" {
        guard let panelX else { fail("the panel is not on screen") }
        watchPanelOrigin(pid, from: panelX, since: start, seconds: options.seconds)
        return
    }
    var seenAt: Double?
    var lastSeenAt: Double?
    var goneAt: Double?
    var pollCosts: [Double] = []
    while elapsedMS(since: start) < options.seconds * 1000 {
        let pollStart = DispatchTime.now().uptimeNanoseconds
        let present = axNodes(of: pid).contains { $0["id"] as? String == id }
        pollCosts.append(elapsedMS(since: pollStart))
        let now = elapsedMS(since: start)
        if present {
            seenAt = seenAt ?? now
            lastSeenAt = now
        } else if seenAt != nil {
            goneAt = now
            break
        }
        usleep(10_000)
    }
    emit([
        "id": id, "key": options.keys ?? NSNull(), "seen_ms": seenAt ?? NSNull(),
        "last_seen_ms": lastSeenAt ?? NSNull(),
        "gone_ms": goneAt ?? NSNull(), "visible_ms": goneAt.flatMap { gone in seenAt.map { gone - $0 } } ?? NSNull(),
        "poll_cost_ms_max": pollCosts.max() ?? -1
    ])
}

/// Samples the panel's x every 5 ms, so a shake shows as the x leaving its start and coming back.
func watchPanelOrigin(_ pid: Int, from startX: Double, since start: UInt64, seconds: Double) {
    var origins: [Double] = []
    var lastMovedAt: Double?
    while elapsedMS(since: start) < seconds * 1000 {
        guard let left = panel(of: pid)?.frame.minX else { break }
        origins.append(left)
        if left != startX { lastMovedAt = elapsedMS(since: start) }
        usleep(5000)
    }
    emit([
        "start_x": startX, "min_x": origins.min() ?? startX, "max_x": origins.max() ?? startX,
        "end_x": origins.last ?? NSNull(),
        "samples": origins.count, "last_moved_ms": lastMovedAt ?? NSNull(), "panel_visible": panelOnScreen(pid)
    ])
}

/// The rows of the table with `tableID`, each with the texts and images nested under it. A row with no image is a
/// section header.
func tableRows(_ nodes: [[String: Any]], tableID: String) -> [[String: Any]] {
    guard let table = nodes.firstIndex(where: { $0["id"] as? String == tableID }),
          let tableDepth = nodes[table]["depth"] as? Int else { return [] }
    let inside = nodes[(table + 1)...].prefix { ($0["depth"] as? Int ?? 0) > tableDepth }
    return inside.indices.compactMap { index in
        guard nodes[index]["role"] as? String == kAXRowRole else { return nil }
        let depth = nodes[index]["depth"] as? Int ?? 0
        let nested = nodes[(index + 1)..<inside.endIndex].prefix { ($0["depth"] as? Int ?? 0) > depth }
        return [
            "selected": nodes[index]["selected"] as? String == "1",
            "frame": nodes[index]["frame"] ?? NSNull(),
            "texts": nested.compactMap { $0["value"] as? String },
            "images": nested.filter { $0["role"] as? String == kAXImageRole }.map { image in
                ["description": image["description"] ?? "", "frame": image["frame"] ?? NSNull()]
            }
        ]
    }
}

func shot(_ options: Options) {
    guard options.words.count == 2 else { fail("usage: helmctl shot <out.png> [--into <bundle id>]") }
    let out = options.words[1]
    if onDesktop, !DesktopPolicy.isInside(out, laneFolder()) { fail("on a desktop, shots go inside \(laneFolder())") }
    let owner = options.into.map { helmProcesses($0).first.map { Int($0.processIdentifier) } } ?? helmPID(options)
    let layers = options.into == nil ? [0, notesLayer, panelLayer, hudLayer] : [0]
    guard let owner else { fail("no on-screen window to capture") }
    let windows = windowRecords(.optionOnScreenOnly).filter { $0.ownerPID == owner && layers.contains($0.layer) }
    guard let first = windows.first else { fail("no on-screen window to capture") }
    try? FileManager.default.createDirectory(
        atPath: (out as NSString).deletingLastPathComponent, withIntermediateDirectories: true
    )
    // One window keeps its transparent corners. On a VM the launcher with ⌘K is captured as the screen area they
    // cover; on a desktop that area can show its owner's windows, so each window goes to its own file, <name>-1.png on.
    var paths = [out]
    if windows.count == 1 {
        run("/usr/sbin/screencapture", ["-x", "-o", "-l", String(first.number), out])
    } else if onDesktop {
        let stem = (out as NSString).deletingPathExtension
        paths += (1..<windows.count).map { "\(stem)-\($0).png" }
        for (window, path) in zip(windows, paths) {
            run("/usr/sbin/screencapture", ["-x", "-o", "-l", String(window.number), path])
        }
    } else {
        let area = windows.map(\.frame).reduce(first.frame) { $0.union($1) }
        run("/usr/sbin/screencapture", ["-x", "-R", "\(area.minX),\(area.minY),\(area.width),\(area.height)", out])
    }
    emit(["path": out, "paths": paths, "windows": windows.map(json)])
}
