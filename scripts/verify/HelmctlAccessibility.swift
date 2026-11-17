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
          AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &extent) else { return nil }
    return frame(CGRect(origin: origin, size: extent))
}

func axTree(_ element: AXUIElement, depth: Int, into nodes: inout [[String: Any]]) {
    guard depth < 16, nodes.count < 500 else { return }
    var node: [String: Any] = ["depth": depth, "role": axText(element, kAXRoleAttribute) ?? ""]
    let attributes = [("id", "AXIdentifier"), ("title", kAXTitleAttribute), ("description", kAXDescriptionAttribute),
                      ("value", kAXValueAttribute), ("selected", kAXSelectedAttribute)]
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
    let app = AXUIElementCreateApplication(pid_t(pid))
    AXUIElementSetMessagingTimeout(app, 2)
    var nodes: [[String: Any]] = []
    for window in axValue(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        axTree(window, depth: 0, into: &nodes)
    }
    var output: [String: Any] = ["pid": pid, "elements": nodes]
    if options.words[1] == "panel" {
        output["search"] = nodes.first { $0["id"] as? String == "helm.search" }.map { $0["value"] ?? "" } ?? NSNull()
        let entries = tableRows(nodes, tableID: "helm.results")
        output["sections"] = entries.filter { ($0["images"] as? [Any])?.isEmpty ?? true }.map { $0["texts"] ?? [] }
        output["rows"] = entries.filter { !(($0["images"] as? [Any])?.isEmpty ?? true) }
    }
    emit(output)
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
    let owner = options.into.map { helmProcesses($0).first.map { Int($0.processIdentifier) } } ?? helmPID(options)
    let layer = options.into == nil ? panelLayer : 0
    guard let owner, let window = windowRecords(.optionOnScreenOnly).first(where: {
        $0.ownerPID == owner && $0.layer == layer
    }) else { fail("no on-screen window to capture") }
    try? FileManager.default.createDirectory(
        atPath: (out as NSString).deletingLastPathComponent, withIntermediateDirectories: true
    )
    run("/usr/sbin/screencapture", ["-x", "-o", "-l", String(window.number), out])
    emit(["path": out, "window": json(window)])
}
