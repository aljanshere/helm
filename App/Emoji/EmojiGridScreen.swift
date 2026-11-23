import AppKit
import ErrorReports
import HelmCore

enum EmojiCommands {
    static let search = Command(
        id: CommandID("helm.search-emoji"), title: "Search Emoji & Symbols", subtitle: "Emoji",
        icon: .tile(symbol: "face.smiling", group: .emoji)
    )
    static let table = [search]
    /// A category's value is its title, which no "all" can match.
    static let filters = [PickerOption(value: "all", title: "All Categories", icon: .symbol("square.grid.3x3.square"))]
        + EmojiCategory.allCases.map {
            PickerOption(value: $0.rawValue, title: $0.rawValue, icon: .symbol($0.symbol), group: 1)
        }

    static func item(_ value: String) -> ItemID {
        ItemID("emoji:\(value)")
    }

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

/// A grid action's id: the shortcut a key row runs, or the effect a row without keys names.
private enum EmojiAction: String {
    case primaryAction, secondaryAction, tertiaryAction, resetRanking
}

extension PanelController {
    func openEmojiGrid(byHotkey: Bool) {
        let start = ProcessInfo.processInfo.systemUptime
        let actions = { [unowned self] (cell: GridCell?) -> [ActionSection] in
            let destination = pasteDestination
            let rows: [(title: String, shortcut: Shortcut)] = [
                (PasteDestination.pasteTitle(to: destination), .primaryAction),
                ("Copy", .secondaryAction),
                (PasteDestination.pasteTitle(to: destination, suffix: " and Keep Window Open"), .tertiaryAction)
            ]
            let main = ActionSection(title: cell?.name, actions: rows.map { row in
                Action(
                    id: "\(row.shortcut)", title: row.title, shortcut: ShortcutTable.keys(for: row.shortcut),
                    icon: row.shortcut == .secondaryAction ? nil : destination?.icon
                )
            })
            guard let cell, frecency[EmojiCommands.item(cell.value)] != nil else { return [main] }
            return [main, ActionSection(title: nil, actions: [ItemAction.resetRanking.action()])]
        }
        let screen = GridScreenController(
            command: EmojiCommands.search, placeholder: "Search Emoji & Symbols…", filters: EmojiCommands.filters,
            actions: actions
        ) { [unowned self] query, filter in
            EmojiCommands.index.sections(
                for: query, frecency: Array(frecency.values), category: EmojiCategory(rawValue: filter)
            ).map(GridSection.init)
        }
        screen.onAction = { [unowned self] cell, action in runEmojiAction(action, on: cell.value) }
        push(screen, command: EmojiCommands.search.id, byHotkey: byHotkey)
        // Only once the grid sits in the panel: the layout cannot place a cell at zero width.
        screen.filter("")
        panel.displayIfNeeded()
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("emoji_first_frame_ms=\(elapsed, format: .fixed(precision: 2))")
    }

    private func runEmojiAction(_ action: Action, on value: String) -> Bool {
        switch EmojiAction(rawValue: action.id) {
        case .primaryAction: pasteEmoji(value, keepsWindowOpen: false)
        case .secondaryAction:
            copy(value, hud: "Copied to Clipboard")
            recordVisit(EmojiCommands.item(value), term: "")
        case .tertiaryAction: pasteEmoji(value, keepsWindowOpen: true)
        case .resetRanking: confirmResetRanking(value)
        case nil: return false
        }
        return true
    }

    private func confirmResetRanking(_ value: String) {
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            resetRanking(EmojiCommands.item(value))
        }
        confirmAlert.show(
            title: "Reset Ranking?",
            message: "\(value) will no longer rank higher in search results. Using it again raises its ranking "
                + "over time.",
            confirmTitle: "Reset", over: panel
        )
        log.notice("alert.shown title=Reset Ranking")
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
            log.reportError("emoji.paste no paste target")
            return
        }
        send(.commandRan(closesWindow: true, at: Date()))
        Task { [weak self] in
            if await PasteService.paste(value, into: target) { self?.recordVisit(EmojiCommands.item(value), term: "") }
            if keepsWindowOpen { self?.open() }
        }
    }
}
