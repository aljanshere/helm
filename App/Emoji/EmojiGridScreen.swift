import AppKit
import HelmCore

enum EmojiCommands {
    static let search = Command(
        id: CommandID("helm.search-emoji"), title: "Search Emoji & Symbols", subtitle: "Emoji",
        icon: .tile(symbol: "face.smiling", group: .emoji)
    )
    static let table = [search]

    /// Built on first use; `AppDelegate` touches it off the main thread at launch.
    static let index: EmojiIndex = {
        guard let url = Bundle.main.url(forResource: "emoji", withExtension: "json") else {
            preconditionFailure("emoji.json is missing from the app bundle")
        }
        do {
            return EmojiIndex(records: try JSONDecoder().decode([EmojiRecord].self, from: Data(contentsOf: url)))
        } catch {
            preconditionFailure("emoji.json failed to load: \(error)")
        }
    }()
}

extension GridSection {
    init(_ section: EmojiSection) {
        let title = switch section.kind {
        case .frequentlyUsed: "Frequently Used"
        case .category(let category): category.rawValue
        case .results: "Results"
        }
        self.init(title: title, cells: section.records.map { GridCell(value: $0.value, name: $0.name) })
    }
}

extension PanelController {
    func openEmojiGrid(byHotkey: Bool) {
        let start = ProcessInfo.processInfo.systemUptime
        let actions = { [unowned self] () -> [Action] in
            let destination = pasteDestination
            let rows: [(title: String, shortcut: Shortcut)] = [
                (PasteDestination.pasteTitle(to: destination), .primaryAction),
                ("Copy", .secondaryAction),
                (PasteDestination.pasteTitle(to: destination, suffix: " and Keep Window Open"), .tertiaryAction)
            ]
            return rows.map { row in
                Action(
                    id: "\(row.shortcut)", title: row.title, shortcut: ShortcutTable.keys(for: row.shortcut),
                    icon: row.shortcut == .secondaryAction ? nil : destination?.icon
                )
            }
        }
        let screen = GridScreenController(command: EmojiCommands.search, actions: actions) { [unowned self] in
            EmojiCommands.index.sections(for: $0, frecency: Array(frecency.values)).map(GridSection.init)
        }
        screen.onAction = { [unowned self] cell, shortcut in runEmojiAction(shortcut, on: cell.value) }
        push(screen, command: EmojiCommands.search.id, byHotkey: byHotkey)
        // Only once the grid sits in the panel: the layout cannot place a cell at zero width.
        screen.filter("")
        panel.displayIfNeeded()
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("emoji_first_frame_ms=\(elapsed, format: .fixed(precision: 2))")
    }

    private func runEmojiAction(_ shortcut: Shortcut, on value: String) -> Bool {
        switch shortcut {
        case .primaryAction: pasteEmoji(value, keepsWindowOpen: false)
        case .secondaryAction:
            copy(value, hud: "Copied to Clipboard")
            recordVisit(ItemID("emoji:\(value)"), term: "")
        case .tertiaryAction: pasteEmoji(value, keepsWindowOpen: true)
        default: return false
        }
        return true
    }

    /// Paste and Keep Window Open shows the panel again only after the paste restored the pasteboard, so the ⌘V
    /// reaches the previous app before the panel takes key back.
    private func pasteEmoji(_ value: String, keepsWindowOpen: Bool) {
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: EmojiCommands.search, permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                pasteEmoji(value, keepsWindowOpen: keepsWindowOpen)
            }
            log.notice("emoji.paste needs accessibility")
            push(screen, command: EmojiCommands.search.id)
            return
        }
        guard let target = pasteTarget else {
            log.error("emoji.paste no paste target")
            return
        }
        send(.commandRan(closesWindow: true, at: Date()))
        Task { [weak self] in
            if await PasteService.paste(value, into: target) { self?.recordVisit(ItemID("emoji:\(value)"), term: "") }
            if keepsWindowOpen { self?.open() }
        }
    }
}
