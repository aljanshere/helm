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
        // When the rows already show the alias's results, selecting the item skips a search and a full table reload.
        let isShown = shownQuery == header.field.stringValue && !fallbackIDs.contains(item.id)
        if !isShown || !results.select(item.id) { showResults(keeping: item.id) }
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
        return argumentValues(of: quicklink.itemID, LinkTemplate(lenient: quicklink.link).arguments)
    }

    /// The values typed in the argument fields of `item`. Nil while a required argument is empty.
    func argumentValues(of item: ItemID, _ arguments: [LinkTemplate.Argument]) -> [String]? {
        let values = header.arguments.item == item ? header.arguments.values : []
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

    func showResults(keeping kept: ItemID? = nil) {
        shownQuery = header.field.stringValue
        search.follow(header.field.stringValue)
        let sections = search.sections(
            for: header.field.stringValue, items: items, frecency: frecency, preferences: preferences.all, now: Date(),
            pathListing: { [pathListing] in pathListing.listing(for: $0) }
        )
        results.preferences = preferences.all
        startFileQuery()
        startTranslation(for: sections)
        showRootSections(sections, keeping: kept)
        // A preference change on a pushed screen refreshes root search, which stays hidden under the screen.
        let isPushed = navigation.top != nil
        results.isHidden = sections.isEmpty || isPushed
        emptyState.isHidden = !sections.isEmpty || isPushed
    }

    /// The table reports a selection change only for another item, so the same item moving between Results and the
    /// fallback section reports its own, as that shows or hides its argument fields. The panel then takes the size
    /// the query asks for, and an empty query refreshes the compact search bar's favorites.
    func showRootSections(_ sections: [ResultSection], keeping kept: ItemID?) {
        let before = results.selectedItem.map { (id: $0.id, isFallback: fallbackIDs.contains($0.id)) }
        let fallbacks = sections.filter { if case .fallback = $0.kind { true } else { false } }
        fallbackIDs = Set(fallbacks.flatMap(\.rows).map(\.id))
        results.show(sections, keeping: kept)
        if header.field.stringValue.isEmpty {
            header.setFavorites(sections.first { $0.kind == .favorites }?.rows ?? [])
        }
        updatePanelSize()
        // Typing the rest of the selected row's name keeps the row, so the hint is checked on every redraw.
        header.tabCompletes = pathTab != nil
        guard let before, results.selectedItem?.id == before.id,
              fallbackIDs.contains(before.id) != before.isFallback else { return }
        selectionChanged()
    }

    func shake() {
        panel.shake()
        log.notice("panel.shake")
    }
}
