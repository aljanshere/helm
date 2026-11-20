import AppKit
import HelmCore

enum SwitchWindowsCommand {
    static let id = CommandID("helm.switch-windows")
    static let icon = IconRef.tile(symbol: "macwindow.on.rectangle", group: .windows)
    static let table = [Command(id: id, title: "Switch Windows", subtitle: "Window Management", icon: icon)]
}

private enum WindowAction: String {
    case switchTo, minimize, close, quit
}

enum WindowActions {
    static let actions = [
        Action(
            id: WindowAction.switchTo.rawValue, title: "Switch to Window",
            shortcut: ShortcutTable.keys(for: .primaryAction)
        ),
        Action(id: WindowAction.minimize.rawValue, title: "Minimize Window"),
        Action(id: WindowAction.close.rawValue, title: "Close Window"),
        Action(id: WindowAction.quit.rawValue, title: "Quit Application")
    ]
}

/// The open windows of other apps, front first, then minimized ones.
final class SwitchWindowsScreen: ListScreenController, PanelShowObserver {
    private static let icon = IconRef.symbol("macwindow")

    private var windows: [ItemID: ListedWindow] = [:]
    private var hasLoaded = false

    func window(for id: ItemID) -> ListedWindow? {
        windows[id]
    }

    /// Runs on push and on each panel show over this screen, because windows open, close, and reorder meanwhile. The
    /// first list of a reload selects the front window; a late answer keeps the selection.
    func reload() {
        Task { [weak self] in
            var isFirst = true
            await WindowList.load { [weak self] listed in
                self?.show(listed, selectingFront: isFirst)
                isFirst = false
            }
        }
    }

    func panelWillShow() {
        reload()
    }

    private func show(_ listed: [ListedWindow], selectingFront: Bool) {
        let items = listed.map { RootItem(window: $0.record, icon: $0.appURL.map(IconRef.file) ?? Self.icon) }
        windows = Dictionary(zip(items.map(\.id), listed)) { first, _ in first }
        hasLoaded = true
        setItems(items, keeping: selectingFront ? items.first?.id : nil)
    }

    /// "No Results" waits for the first list, so it never flashes while the apps answer.
    override func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        super.show(rows, section: title, keeping: kept)
        if !hasLoaded { emptyState.isHidden = true }
    }
}

extension PanelController {
    /// Returns whether it pushed a screen, which it always does: the list or the permission screen.
    func openSwitchWindows(byHotkey: Bool) -> Bool {
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: SwitchWindowsCommand.table.first, permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                push(makeSwitchWindows(), command: SwitchWindowsCommand.id, byHotkey: byHotkey)
            }
            log.notice("switch_windows needs accessibility")
            push(screen, command: SwitchWindowsCommand.id, byHotkey: byHotkey)
            return true
        }
        push(makeSwitchWindows(), command: SwitchWindowsCommand.id, byHotkey: byHotkey)
        return true
    }

    private func makeSwitchWindows() -> SwitchWindowsScreen {
        let screen = SwitchWindowsScreen(
            title: "Switch Windows", icon: SwitchWindowsCommand.icon, sectionTitle: "Windows", sortsByTitle: false
        )
        screen.results.onSelectionChange = { [unowned self] in selectionChanged() }
        screen.reload()
        return screen
    }

    /// Switch to Window hands the keyboard to the chosen window's app on hide, not back to the previous app, and a
    /// floating Helm window such as notes gives it up. The Accessibility calls run off the main thread, so a hung app
    /// never blocks the launcher.
    func runWindowAction(_ action: Action, on item: RootItem) {
        guard let screen = navigation.top?.content as? SwitchWindowsScreen, let window = screen.window(for: item.id)
        else { return }
        closeActionPanel()
        switch WindowAction(rawValue: action.id) {
        case .switchTo:
            send(.windowChosen(pid: window.record.pid, at: Date()))
            Task.detached { WindowControl.raise(window) }
        case .minimize:
            send(.commandRan(closesWindow: true, at: Date()))
            Task.detached { WindowControl.minimize(window) }
        case .close:
            send(.commandRan(closesWindow: true, at: Date()))
            Task.detached { WindowControl.close(window) }
        case .quit:
            send(.commandRan(closesWindow: true, at: Date()))
            NSRunningApplication(processIdentifier: window.record.pid)?.terminate()
        case nil:
            break
        }
    }
}
