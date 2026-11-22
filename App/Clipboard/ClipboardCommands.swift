import AppKit
import ErrorReports
import HelmCore
import os

enum ClipboardCommands {
    static let icon = IconRef.tile(symbol: "doc.on.clipboard.fill", group: .clipboard)
    static let history = Command(
        id: CommandID("helm.clipboard-history"), title: "Clipboard History", subtitle: "Clipboard History", icon: icon
    )
    static let table = [history]
    static let log = Logger(subsystem: "com.aljan.helm", category: "clipboard")
}

enum ClipboardAction: String {
    case paste, copy, pastePlainText, edit, pin, delete, deleteAll

    private static let shortcuts: [ClipboardAction: Shortcut] = [
        .paste: .primaryAction, .copy: .secondaryAction, .pastePlainText: .pasteAsPlainText, .pin: .pin,
        .edit: .edit, .delete: .delete, .deleteAll: .deleteAll
    ]

    private func title(isPinned: Bool, destination: PasteDestination?) -> String {
        switch self {
        case .paste: PasteDestination.pasteTitle(to: destination)
        case .copy: "Copy to Clipboard"
        case .pastePlainText: PasteDestination.pasteTitle(to: destination, suffix: " as Plain Text")
        case .edit: "Edit"
        case .pin: isPinned ? "Unpin Entry" : "Pin Entry"
        case .delete: "Delete Entry"
        case .deleteAll: "Delete All Entries"
        }
    }

    /// Paste as Plain Text and Edit only for text, links, emails, and colors.
    static func actions(for entry: ClipboardEntry, pastingTo destination: PasteDestination?) -> [Action] {
        let isText = ClipboardRepository.editableKinds.contains(entry.kind)
        let all: [ClipboardAction] = [.paste, .copy] + (isText ? [.pastePlainText, .edit] : [])
            + [.pin, .delete, .deleteAll]
        return all.map { action in
            Action(
                id: action.rawValue, title: action.title(isPinned: entry.isPinned, destination: destination),
                shortcut: shortcuts[action].map(ShortcutTable.keys(for:)),
                style: [.delete, .deleteAll].contains(action) ? .destructive : .regular,
                icon: [.paste, .pastePlainText].contains(action) ? destination?.icon : nil
            )
        }
    }
}

extension PanelController {
    func clipboardScreen(for command: CommandID) -> (any PushedScreen)? {
        guard command == ClipboardCommands.history.id, let clipboard else { return nil }
        let screen = ClipboardHistoryScreen(repository: clipboard)
        screen.results.onSelectionChange = { [unowned self, unowned screen] in
            selectionChanged()
            screen.showDetail()
        }
        return screen
    }

    /// A key that began before the panel showed, or a repeat of a held one, runs nothing, so a held ↵ never pastes
    /// twice and a held ⌃X never deletes a run of entries.
    func runClipboardAction(_ action: Action, on entry: ClipboardEntry) {
        closeActionPanel()
        if let event = NSApp.currentEvent, event.type == .keyDown,
           !AlertKeyGate(shownAt: panel.shownAt).admits(pressedAt: event.timestamp, isRepeat: event.isARepeat) {
            return
        }
        guard let clipboard, let screen = navigation.top?.content as? ClipboardHistoryScreen, !screen.isChanging
        else { return }
        switch ClipboardAction(rawValue: action.id) {
        case .paste: pasteClipboardEntry(entry, plainText: false)
        case .pastePlainText: pasteClipboardEntry(entry, plainText: true)
        case .copy: copyClipboardEntry(entry)
        case .edit: editClipboardEntry(entry, in: clipboard)
        case .pin:
            change(clipboard, screen) { _ = try $0.togglePin(entry.id) }
        case .delete:
            change(clipboard, screen) { try $0.delete(entry.id) }
        case .deleteAll: confirmDeleteAll(clipboard, screen)
        case nil: break
        }
    }

    /// The write runs off the main thread, because deleting a large copy frees and zeroes thousands of pages.
    private func change(
        _ clipboard: ClipboardRepository, _ screen: ClipboardHistoryScreen,
        _ body: @escaping @Sendable (ClipboardRepository) throws -> Void
    ) {
        screen.isChanging = true
        Task { [weak self, weak screen] in
            do {
                try await Task.detached { try body(clipboard) }.value
            } catch {
                ClipboardCommands.log.reportError("clipboard.change failed: \(error, privacy: .public)")
                self?.toast.show("Failed to Change Entry", style: .failure)
            }
            screen?.isChanging = false
            screen?.reload()
        }
    }

    /// A form with the entry's text; ⌘↵ saves it in place and returns to the list, Esc goes back unchanged.
    private func editClipboardEntry(_ entry: ClipboardEntry, in clipboard: ClipboardRepository) {
        let text: String
        do {
            text = try clipboard.plainText(of: entry.id) ?? ""
        } catch {
            ClipboardCommands.log.reportError("clipboard.edit read failed: \(error, privacy: .public)")
            return toast.show("Failed to Open Entry", style: .failure)
        }
        let model = FormModel(fields: [
            .init(id: "text", title: "Content", kind: .textArea, isRequired: true, value: text)
        ])
        let form = FormScreenController(
            title: "Edit Entry", icon: ClipboardCommands.icon, submitTitle: "Save", model: model
        )
        form.onSubmit = { [unowned self] model in
            let edited = model["text"]
            Task { [weak self] in
                do {
                    _ = try await Task.detached { try clipboard.update(entry.id, text: edited) }.value
                } catch {
                    ClipboardCommands.log.reportError("clipboard.edit failed: \(error, privacy: .public)")
                    self?.toast.show("Failed to Save Entry", style: .failure)
                    return
                }
                self?.popScreen()
                (self?.navigation.top?.content as? ClipboardHistoryScreen)?.reload()
            }
        }
        form.onEscape = { [unowned self] in escape(searchHasText: false) }
        push(form, command: ClipboardCommands.history.id)
    }

    private func confirmDeleteAll(_ clipboard: ClipboardRepository, _ screen: ClipboardHistoryScreen) {
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            change(clipboard, screen) {
                _ = try $0.deleteAllUnpinned()
                ClipboardCommands.log.notice("clipboard.deleted_all")
            }
        }
        confirmAlert.show(
            title: "Delete All Entries", message: "Pinned entries stay. This cannot be undone.",
            confirmTitle: "Delete All", over: panel
        )
        log.notice("alert.shown title=Delete All Entries")
    }

    /// The entry's types as pasteboard items: one item per file, else one item with every stored type.
    private nonisolated static func items(
        of entry: ClipboardEntry, plainText: Bool, in clipboard: ClipboardRepository
    ) throws -> [[NSPasteboard.PasteboardType: Data]] {
        if plainText { return [[.string: Data((try clipboard.plainText(of: entry.id) ?? "").utf8)]] }
        let representations = try clipboard.representations(of: entry.id)
        if let urls = representations.first(where: { $0.uti == ClipboardType.fileURL }),
           let lines = String(data: urls.data, encoding: .utf8) {
            return lines.split(separator: "\n").map { [.fileURL: Data($0.utf8)] }
        }
        return [Dictionary(representations.map { (NSPasteboard.PasteboardType($0.uti), $0.data) }) { old, _ in old }]
    }

    private func pasteClipboardEntry(_ entry: ClipboardEntry, plainText: Bool) {
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: ClipboardCommands.history, permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                pasteClipboardEntry(entry, plainText: plainText)
            }
            log.notice("clipboard.paste needs accessibility")
            push(screen, command: ClipboardCommands.history.id)
            return
        }
        guard let target = pasteTarget, let clipboard else {
            log.reportError("clipboard.paste no paste target")
            return
        }
        send(.commandRan(closesWindow: true, at: Date()))
        Task {
            do {
                let items = try await Task.detached { try Self.items(of: entry, plainText: plainText, in: clipboard) }
                    .value
                let types = Set(items.flatMap(\.keys).map(\.rawValue)).sorted().joined(separator: ",")
                ClipboardCommands.log.notice("clipboard.paste types=\(types, privacy: .public)")
                if await PasteService.paste(items, into: target) {
                    try await Task.detached { try clipboard.touch(entry.id) }.value
                }
            } catch {
                ClipboardCommands.log.reportError("clipboard.paste failed: \(error, privacy: .public)")
            }
        }
    }

    /// The copy is an ordinary write, so the watcher moves the entry to the top and counts it.
    private func copyClipboardEntry(_ entry: ClipboardEntry) {
        guard let clipboard else { return }
        let screen = panel.screen?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        Task { [weak self] in
            do {
                let items = try await Task.detached { try Self.items(of: entry, plainText: false, in: clipboard) }
                    .value
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects(items.map { types in
                    let item = NSPasteboardItem()
                    for (type, data) in types { item.setData(data, forType: type) }
                    return item
                })
                if let screen { self?.hud.show("Copied to Clipboard", on: screen) }
            } catch {
                ClipboardCommands.log.reportError("clipboard.copy failed: \(error, privacy: .public)")
            }
        }
    }
}
