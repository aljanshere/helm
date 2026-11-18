import AppKit
import HelmCore

extension PanelController {
    /// Typing the alias of an item with arguments, then a space, selects that item and moves the caret into its first
    /// argument field. The space does not stay in the search text.
    func focusArgumentsOnAliasSpace() -> Bool {
        let text = header.field.stringValue
        guard navigation.top == nil, text.last == " ", let alias = Alias(String(text.dropLast())),
              let owner = preferences.all.values.first(where: { $0.alias == alias && $0.isEnabled })?.item,
              let item = items.first(where: { $0.id == owner }), !item.arguments.isEmpty else { return false }
        header.field.stringValue = String(text.dropLast())
        showResults(keeping: item.id)
        _ = header.moveFocus(by: 1)
        panel.displayIfNeeded()
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return true }
        let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        perfLog.notice("argument_focus_ms=\(elapsed, format: .fixed(precision: 2))")
        return true
    }

    /// The values ↵ opens a quicklink with: the query on a fallback row, else the argument fields. Nil while a
    /// required argument is empty.
    func argumentValues(for quicklink: Quicklink) -> [String]? {
        if navigation.top == nil, fallbackIDs.contains(quicklink.itemID) {
            return [header.field.stringValue.trimmingCharacters(in: .whitespaces)]
        }
        let values = header.arguments.item == quicklink.itemID ? header.arguments.values : []
        let arguments = (try? LinkTemplate(quicklink.link))?.arguments ?? []
        let missing = arguments.indices.contains { index in
            arguments[index].isRequired
                && (values.indices.contains(index) ? values[index] : "").trimmingCharacters(in: .whitespaces).isEmpty
        }
        return missing ? nil : values
    }

    /// Tab and ⇧Tab move along the search field and the argument fields while the selected item has arguments.
    func moveArgumentFocus(_ shortcut: Shortcut) -> Bool {
        switch shortcut {
        case .nextField: header.moveFocus(by: 1)
        case .previousField: header.moveFocus(by: -1)
        default: false
        }
    }

    func shake() {
        let origin = panel.frame.origin
        let animation = CAKeyframeAnimation()
        animation.values = [0, -12, 12, -8, 8, -4, 4, 0].map { NSValue(point: NSPoint(x: origin.x + $0, y: origin.y)) }
        animation.duration = 0.3
        panel.animations = ["frameOrigin": animation]
        panel.animator().setFrameOrigin(origin)
        log.notice("panel.shake")
    }
}
