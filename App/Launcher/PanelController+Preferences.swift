import AppKit
import ErrorReports
import HelmCore

extension PanelController {
    private static let aliasRule = "Use lowercase letters, digits, and spaces"

    var rootItems: [RootItem] {
        items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var itemPreferences: [ItemID: ItemPreferences] {
        preferences.all
    }

    func launch(_ id: ItemID) {
        guard let item = items.first(where: { $0.id == id }) else {
            log.reportError("hotkey.launch unknown item=\(id.raw, privacy: .public)")
            return
        }
        log.notice("hotkey.launch item=\(id.raw, privacy: .public)")
        switch item.kind {
        case .application(let app):
            open(item, app, recordsVisit: false)
        case .command(let command):
            if openCommand(command, byHotkey: true) { open() }
        case .quicklink(let quicklink):
            // shortcut: a hotkey opens a quicklink with its argument defaults; prompting for them waits for a request.
            quicklinks[quicklink].map { openQuicklink($0, arguments: [], recordsVisit: false) }
        case .systemSetting(let pane):
            openSystemSetting(item, pane, recordsVisit: false)
        case .windowLayout(let id):
            guard let layout = windowLayouts[id] else { return }
            if applyWindowLayout(layout, byHotkey: true) { open() }
        case .file, .calculator, .translation, .color, .snippet, .menuItem, .clipboard, .window, .process:
            break
        }
    }

    func runPreferenceAction(_ action: ItemAction, on item: RootItem) {
        switch action {
        case .open:
            if case .systemSetting(let pane) = item.kind { openSystemSetting(item, pane) }
        case .toggleFavorite:
            closeActionPanel()
            change(keeping: item.id) { try preferences.toggleFavorite(item.id) }
        case .moveFavoriteUp, .moveFavoriteDown:
            closeActionPanel()
            let offset = action == .moveFavoriteUp ? -1 : 1
            let visible = Set(items.map(\.id).filter { preferences[$0].isEnabled })
            change(keeping: item.id) { _ = try preferences.moveFavorite(item.id, by: offset, among: visible) }
        case .disable:
            closeActionPanel()
            if setEnabled(false, for: item.id) { toast.show("\(item.kind.typeLabel) Disabled", style: .success) }
        case .setAlias:
            showAliasEditor(for: item)
        case .setHotkey:
            showHotkeyEditor(for: item)
        case .resetRanking:
            resetRanking(item.id)
        default:
            break
        }
    }

    func setAlias(_ text: String, for item: ItemID) -> String? {
        let alias = Alias(text)
        guard alias != nil || text.trimmingCharacters(in: .whitespaces).isEmpty else { return Self.aliasRule }
        if let alias, let owner = preferences.owner(of: alias, excluding: item) { return "Used by \(title(of: owner))" }
        var changed = preferences[item]
        changed.alias = alias
        return change { try preferences.save([changed]) } ? nil : "Failed to Save"
    }

    @discardableResult
    func setEnabled(_ isEnabled: Bool, for item: ItemID) -> Bool {
        var changed = preferences[item]
        changed.isEnabled = isEnabled
        return change { try preferences.save([changed]) }
    }

    func setFallback(_ isOn: Bool, for item: ItemID) -> [ItemID: ItemPreferences] {
        change { try preferences.setFallback(isOn, for: item) }
        return preferences.all
    }

    func orderFallbacks(_ order: [ItemID]) -> [ItemID: ItemPreferences] {
        change { try preferences.orderFallbacks(order) }
        return preferences.all
    }

    func hotkeyOwner(of combo: KeyCombo, excluding item: ItemID) -> (name: String, canOverwrite: Bool)? {
        switch preferences.owner(of: combo, excluding: item, launcher: hotkeys.current) {
        case .launcher: ("Helm Hotkey", false)
        case .item(let owner): (title(of: owner), true)
        case nil: nil
        }
    }

    /// The launcher hotkey may not take an item's keys, so the item keeps them across relaunch.
    func itemTitle(holding combo: KeyCombo) -> String? {
        guard case .item(let owner) = preferences.owner(of: combo, excluding: nil, launcher: nil) else { return nil }
        return title(of: owner)
    }

    @discardableResult
    func setHotkey(_ combo: KeyCombo?, for item: ItemID) -> Bool {
        var released = combo.flatMap { combo in
            preferences.all.values.first { $0.hotkey == combo && $0.item != item }
        }
        released?.hotkey = nil
        var changed = preferences[item]
        changed.hotkey = combo
        return change { try preferences.save((released.map { [$0] } ?? []) + [changed]) }
    }

    /// The desktop test build registers none, so no global key of its owner's goes to Helm.
    func registerItemHotkeys() {
        guard !DesktopTestBuild.isActive else { return }
        let bound = preferences.all.values.filter(\.isEnabled).compactMap { item in
            item.hotkey.map { (item.item, $0) }
        }
        hotkeys.registerItems(Dictionary(uniqueKeysWithValues: bound))
    }

    private func title(of item: ItemID) -> String {
        items.first { $0.id == item }?.title ?? item.raw
    }

    @discardableResult
    private func change(keeping item: ItemID? = nil, _ body: () throws -> Void) -> Bool {
        do {
            try body()
        } catch {
            log.reportError("preferences.save failed: \(error, privacy: .public)")
            toast.show("Failed to Save", style: .failure)
            return false
        }
        registerItemHotkeys()
        showResults(keeping: item)
        return true
    }

    private func showAliasEditor(for item: RootItem) {
        let editor = InlineAliasField(itemTitle: item.title, alias: preferences[item.id].alias)
        editor.onBack = { [unowned self] in actionList.closeEditor() }
        editor.onSubmit = { [unowned self] text in
            guard let error = setAlias(text, for: item.id) else {
                closeActionPanel()
                log.notice("alias.saved item=\(item.id.raw, privacy: .public)")
                return nil
            }
            log.notice("alias.refused item=\(item.id.raw, privacy: .public) error=\(error, privacy: .public)")
            return error
        }
        actionList.showEditor(editor, height: InlineAliasField.height)
    }

    private func showHotkeyEditor(for item: RootItem) {
        let hotkey = preferences[item.id].hotkey
        let editor = InlineHotkeyRecorder(itemTitle: item.title, hotkey: hotkey) { [unowned self] combo in
            if let combo, let owner = hotkeyOwner(of: combo, excluding: item.id) {
                log.notice("""
                    hotkey.conflict keys=\(combo.description, privacy: .public) \
                    owner=\(owner.name, privacy: .public)
                    """)
                return .taken(owner: owner.name, canOverwrite: owner.canOverwrite)
            }
            if let combo,
               let refusal = HotkeyRefusal(combo, helmOwner: nil, systemShortcuts: SystemShortcuts.enabled()) {
                return .refused(refusal.message)
            }
            return saveHotkey(combo, for: item.id) ? .saved : .failed
        }
        editor.onBack = { [unowned self] in actionList.closeEditor() }
        editor.onOverwrite = { [unowned self] combo in saveHotkey(combo, for: item.id) }
        actionList.showEditor(editor, height: InlineHotkeyRecorder.height)
    }

    @discardableResult
    private func saveHotkey(_ combo: KeyCombo?, for item: ItemID) -> Bool {
        guard setHotkey(combo, for: item) else { return false }
        let keys = combo?.description ?? "none"
        log.notice("hotkey.saved item=\(item.raw, privacy: .public) keys=\(keys, privacy: .public)")
        DispatchQueue.main.async { [self] in closeActionPanel() }
        return true
    }
}
