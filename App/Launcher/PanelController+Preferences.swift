import AppKit
import HelmCore

/// Favorites, aliases, hotkeys, and the enabled switch, edited from ⌘K and from the Settings Commands page.
extension PanelController {
    private static let aliasRule = "Use lowercase letters, digits, and spaces"

    /// Every root item A to Z, for the Settings Commands page.
    var rootItems: [RootItem] {
        (commands + apps).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var itemPreferences: [ItemID: ItemPreferences] {
        preferences.all
    }

    /// Runs an item from its own hotkey. That launch records no frecency visit.
    func launch(_ id: ItemID) {
        guard let item = (commands + apps).first(where: { $0.id == id }), case .application(let app) = item.kind else {
            log.error("hotkey.launch unknown item=\(id.raw, privacy: .public)")
            return
        }
        log.notice("hotkey.launch item=\(id.raw, privacy: .public)")
        open(item, app, recordsVisit: false)
    }

    func runPreferenceAction(_ action: AppAction, on item: RootItem) {
        switch action {
        case .toggleFavorite:
            closeActionPanel()
            change(keeping: item.id) { try preferences.toggleFavorite(item.id) }
        case .moveFavoriteUp, .moveFavoriteDown:
            closeActionPanel()
            let offset = action == .moveFavoriteUp ? -1 : 1
            change(keeping: item.id) { _ = try preferences.moveFavorite(item.id, by: offset) }
        case .disable:
            closeActionPanel()
            if setEnabled(false, for: item.id) { toast.show("Command Disabled", style: .success) }
        case .setAlias:
            showAliasEditor(for: item)
        case .setHotkey:
            showHotkeyEditor(for: item)
        default:
            break
        }
    }

    /// Returns an error to show, or nil once saved. Empty text clears the alias.
    func setAlias(_ text: String, for item: ItemID) -> String? {
        let alias = Alias(text)
        guard alias != nil || text.trimmingCharacters(in: .whitespaces).isEmpty else { return Self.aliasRule }
        if let alias, let owner = preferences.owner(of: alias, other: item) { return "Used by \(title(of: owner))" }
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

    /// Who holds `combo` already, by name, and whether Overwrite may take it from them.
    func hotkeyOwner(of combo: KeyCombo, other item: ItemID) -> (name: String, canOverwrite: Bool)? {
        switch preferences.owner(of: combo, other: item, launcher: hotkeys.current) {
        case .launcher: ("Helm Hotkey", false)
        case .item(let owner): (title(of: owner), true)
        case nil: nil
        }
    }

    /// Saves `combo` for `item`, taking it from any other item that holds it.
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

    func registerItemHotkeys() {
        let bound = preferences.all.values.filter(\.isEnabled).compactMap { item in
            item.hotkey.map { (item.item, $0) }
        }
        hotkeys.registerItems(Dictionary(uniqueKeysWithValues: bound))
    }

    private func title(of item: ItemID) -> String {
        (commands + apps).first { $0.id == item }?.title ?? item.raw
    }

    @discardableResult
    private func change(keeping item: ItemID? = nil, _ body: () throws -> Void) -> Bool {
        do {
            try body()
        } catch {
            log.error("preferences.save failed: \(error, privacy: .public)")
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
            if let combo, let owner = hotkeyOwner(of: combo, other: item.id) {
                log.notice("""
                    hotkey.conflict keys=\(combo.description, privacy: .public) \
                    owner=\(owner.name, privacy: .public)
                    """)
                return .taken(owner: owner.name, canOverwrite: owner.canOverwrite)
            }
            saveHotkey(combo, for: item.id)
            return .saved
        }
        editor.onBack = { [unowned self] in actionList.closeEditor() }
        editor.onOverwrite = { [unowned self] combo in saveHotkey(combo, for: item.id) }
        actionList.showEditor(editor, height: InlineHotkeyRecorder.height)
    }

    /// The recorder is still handling its key, so the editor closes on the next turn.
    private func saveHotkey(_ combo: KeyCombo?, for item: ItemID) {
        guard setHotkey(combo, for: item) else { return }
        let keys = combo?.description ?? "none"
        log.notice("hotkey.saved item=\(item.raw, privacy: .public) keys=\(keys, privacy: .public)")
        DispatchQueue.main.async { [self] in closeActionPanel() }
    }
}
