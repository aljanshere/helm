import AppKit
import ErrorReports
import HelmCore

enum FileCommands {
    static let search = CommandID("helm.search-files")
    static let icon = IconRef.tile(symbol: "doc.text.magnifyingglass", group: .files)

    static let table = [
        Command(id: search, title: "Search Files", subtitle: "File Search", icon: icon, fallback: .takesQuery)
    ]
}

private enum FileAction: String {
    case open, showInFinder, openWith, openInTerminal, copyPath, quickLook, moveToTrash

    static let openWithPrefix = "openWith:"
}

enum FileActions {
    static var terminal: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") }
    /// Every file row's first action. The footer names it on each selection change, so it comes without the rest.
    static let open = Action(
        id: FileAction.open.rawValue, title: "Open", shortcut: ShortcutTable.keys(for: .primaryAction)
    )

    /// The Open With list reads the name of every app that opens the file, which takes about 3 ms.
    static func actions(for file: FileResult) -> [Action] {
        let apps = NSWorkspace.shared.urlsForApplications(toOpen: file.url).map { app in
            Action(
                id: FileAction.openWithPrefix + app.path,
                title: FileManager.default.displayName(atPath: app.path).replacingOccurrences(of: ".app", with: ""),
                icon: .file(app)
            )
        }
        let terminal = file.url.hasDirectoryPath ? FileActions.terminal.map { app in
            [Action(id: FileAction.openInTerminal.rawValue, title: "Open in Terminal", icon: .file(app))]
        } ?? [] : []
        return [
            open,
            Action(
                id: FileAction.showInFinder.rawValue, title: "Show in Finder",
                shortcut: ShortcutTable.keys(for: .secondaryAction)
            ),
            Action(
                id: FileAction.openWith.rawValue, title: "Open With…",
                kind: .submenu([ActionSection(title: nil, actions: apps)])
            )
        ] + terminal + [
            Action(id: FileAction.copyPath.rawValue, title: "Copy Path", shortcut: ShortcutTable.keys(for: .copy)),
            Action(
                id: FileAction.quickLook.rawValue, title: "Quick Look", shortcut: ShortcutTable.keys(for: .quickLook)
            ),
            Action(
                id: FileAction.moveToTrash.rawValue, title: "Move to Trash", shortcut: ShortcutTable.keys(for: .delete),
                style: .destructive
            )
        ]
    }
}

extension PanelController {
    func fileScreen(for command: CommandID) -> (any PushedScreen)? {
        guard command == FileCommands.search else { return nil }
        let screen = SearchFilesScreen(kind: settings.value(.fileKindFilter)) { [unowned self] kind in
            do {
                try settings.set(kind, for: .fileKindFilter)
            } catch {
                log.reportError("setting file_kind_filter failed to save: \(error)")
            }
        }
        screen.results.onSelectionChange = { [unowned self, unowned screen] in
            selectionChanged()
            screen.showPreview()
        }
        return screen
    }

    func runFileAction(_ action: Action, on file: FileResult) {
        closeActionPanel()
        if action.id.hasPrefix(FileAction.openWithPrefix) {
            let app = URL(fileURLWithPath: String(action.id.dropFirst(FileAction.openWithPrefix.count)))
            open(file, with: app)
            return
        }
        switch FileAction(rawValue: action.id) {
        case .open: open(file, with: nil)
        case .showInFinder:
            send(.commandRan(closesWindow: true, at: Date()))
            NSWorkspace.shared.activateFileViewerSelecting([file.url])
        case .copyPath:
            let screen = panel.screen?.frame
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(file.url.path, forType: .string)
            send(.commandRan(closesWindow: true, at: Date()))
            if let screen { hud.show("Copied Path", on: screen) }
        case .openInTerminal: open(file, with: FileActions.terminal)
        case .quickLook: quickLook.toggle(file.url, above: panel)
        case .moveToTrash: confirmTrash(file)
        case .openWith, nil: break
        }
    }

    private func open(_ file: FileResult, with app: URL?) {
        let screen = panel.screen?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        log.notice("file.open app=\(app?.path ?? "default", privacy: .public)")
        Task { [weak self, log] in
            do {
                if let app {
                    try await NSWorkspace.shared.open([file.url], withApplicationAt: app, configuration: .init())
                } else {
                    try await NSWorkspace.shared.open(file.url, configuration: .init())
                }
            } catch {
                log.reportError("file.open failed: \(error, privacy: .public)")
                if let screen { self?.hud.show("Failed to Open File", on: screen) }
            }
        }
    }

    private func confirmTrash(_ file: FileResult) {
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            trash(file)
        }
        confirmAlert.show(
            title: "Move to Trash", message: "Are you sure you want to move “\(file.name)” to the Trash?",
            confirmTitle: "Move to Trash", over: panel
        )
        log.notice("alert.shown title=Move to Trash")
    }

    private func trash(_ file: FileResult) {
        do {
            try FileManager.default.trashItem(at: file.url, resultingItemURL: nil)
        } catch {
            log.reportError("file.trash failed: \(error, privacy: .public)")
            toast.show("Failed to Move to Trash", style: .failure)
            return
        }
        log.notice("file.trashed")
        toast.show("Moved to Trash", style: .success)
        pathListing.rereadNext()
        if navigation.top == nil { showResults(keeping: results.pickedItem) }
        (navigation.top?.content as? SearchFilesScreen)?.filter(header.field.stringValue)
        search.files.removeAll { $0.url == file.url || $0.url.path.hasPrefix(file.url.path + "/") }
        if navigation.top == nil { showResults() }
    }
}
