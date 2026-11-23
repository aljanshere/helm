import AppKit
import ErrorReports
import HelmCore

extension PanelController {
    var activeList: ResultsTableView? {
        guard let top = navigation.top?.content else { return results }
        return (top as? ListScreenController)?.results
    }

    /// The row ↵, the footer, and ⌘K act on. Kill Process narrows it to a row the user can see (`actionItem`).
    var actionItem: RootItem? {
        if let screen = navigation.top?.content as? KillProcessScreen { return screen.actionItem }
        return activeList?.selectedItem
    }

    /// ⌘1 to ⌘9 select that result of the list or grid on top, then run ↵ on it.
    func openResult(number: Int) -> Bool {
        let grid = navigation.top?.content as? GridScreenController
        guard activeList?.select(number: number) ?? grid?.select(number: number) ?? false else { return false }
        return handle(.primaryAction)
    }

    /// ⌘1 to ⌘9 run a result; ⌘ held alone shows their numbers on the list or grid on top.
    func handleNumberKeys() {
        panel.onNumber = { [unowned self] number in openResult(number: number) }
        // Every list and grid in the stack follows the hold, so one pushed or popped mid-hold never keeps its numbers.
        panel.onNumberHints = { [unowned self] shown in
            results.showsNumbers = shown && navigation.top == nil
            for (index, screen) in navigation.screens.enumerated() {
                let onTop = shown && index == navigation.screens.count - 1
                (screen.content as? ListScreenController)?.results.showsNumbers = onTop
                (screen.content as? GridScreenController)?.showsNumbers = onTop
            }
        }
    }

    var rootSearchTerm: String {
        navigation.top == nil ? header.field.stringValue : ""
    }

    /// Returns whether the command pushed a screen, which a no-view command such as Pick Color, Restart, or AI Chat
    /// does not. `didRun` follows only a command that runs, so a cancelled confirmation records no visit.
    /// A fallback passes the root search text as `query`, which the screen opens with in its field.
    @discardableResult
    func openCommand(
        _ command: CommandID, byHotkey: Bool, query: String? = nil, didRun: @escaping () -> Void = {}
    ) -> Bool {
        if let system = SystemCommand(command) {
            runSystemCommand(system, query: query, didRun: didRun)
            return false
        }
        didRun()
        if openWindowCommand(command) { return false }
        if openAICommand(command, query: query) { return false }
        if command == ColorCommands.pick {
            log.notice("command.open command=\(command.raw, privacy: .public) hotkey=\(byHotkey)")
            pickColor()
            return false
        }
        if let window = WindowManagementCommands.command(for: command) {
            return runWindowCommand(window, id: command, byHotkey: byHotkey)
        }
        let runs: [CommandID: () -> Void] = [
            PanelPositionCommand.reset: resetPanelPosition, OnboardingCommand.show: showOnboarding,
            ScrollToggle.smooth.id: { self.runScrollToggle(.smooth) },
            ScrollToggle.reverse.id: { self.runScrollToggle(.reverse) }
        ]
        if let run = runs[command] {
            log.notice("command.open command=\(command.raw, privacy: .public) hotkey=\(byHotkey)")
            run()
            return false
        }
        if command == SwitchWindowsCommand.id {
            log.notice("command.open command=\(command.raw, privacy: .public) hotkey=\(byHotkey)")
            return openSwitchWindows(byHotkey: byHotkey)
        }
        if command == EmojiCommands.search.id {
            log.notice("command.open command=\(command.raw, privacy: .public) hotkey=\(byHotkey)")
            openEmojiGrid(byHotkey: byHotkey)
            return true
        }
        guard let screen = quicklinkScreen(for: command) ?? fileScreen(for: command) ?? snippetScreen(for: command)
            ?? menuItemsScreen(for: command) ?? clipboardScreen(for: command) ?? windowLayoutScreen(for: command)
            ?? processScreen(for: command)
        else {
            log.reportError("command.open unknown command=\(command.raw, privacy: .public)")
            return false
        }
        log.notice("command.open command=\(command.raw, privacy: .public) hotkey=\(byHotkey)")
        push(screen, command: command, byHotkey: byHotkey)
        guard let query, let list = screen as? ListScreenController else { return true }
        header.field.stringValue = query
        list.filter(query)
        return true
    }

    /// Notes and Settings run in their own windows. Plain **Settings** passes nil, which opens the page shown last.
    private func openWindowCommand(_ command: CommandID) -> Bool {
        if let notesCommand = NotesCommand(command) {
            runNotesCommand(notesCommand)
            return true
        }
        guard command == SettingsPage.openID || SettingsPage(command) != nil else { return false }
        onOpenSettings(SettingsPage(command))
        return true
    }

    func push(_ screen: any PushedScreen, command: CommandID, byHotkey: Bool = false) {
        closeActionPanel()
        cancelAlert()
        if byHotkey {
            navigation.open(screen, byHotkeyOf: command).forEach { $0.content.view.removeFromSuperview() }
        } else {
            navigation.push(screen, command: command, covering: header.field.stringValue)
        }
        header.field.stringValue = ""
        screen.view.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(screen.view, positioned: .below, relativeTo: footer)
        // Quick AI draws its own header and input bar, so it takes the whole panel.
        let top = screen is QuickAIScreen ? surface.topAnchor : header.bottomAnchor
        NSLayoutConstraint.activate([
            screen.view.topAnchor.constraint(equalTo: top),
            screen.view.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            screen.view.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            screen.view.bottomAnchor.constraint(equalTo: surface.bottomAnchor)
        ])
        if let list = screen as? ListScreenController {
            list.results.onClick = { [unowned self] in _ = handle(.primaryAction) }
            list.emptyState.onCreate = { [unowned self] in _ = handle(.primaryAction) }
            list.filter("")
        }
        showTop()
        panel.displayIfNeeded()
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        let raw = command.raw
        perfLog.notice("push_render_ms=\(elapsed, format: .fixed(precision: 2)) command=\(raw, privacy: .public)")
    }

    /// The list's create command, such as Create Snippet from Search Snippets.
    func openCreate(of list: ListScreenController) -> Bool {
        guard let create = list.emptyList?.create else { return false }
        openCommand(create.command, byHotkey: false)
        return true
    }

    func escape(searchHasText: Bool) {
        aboutPill.hideTooltip()
        guard !quickLook.isShowing else { return quickLook.close() }
        send(.escape(EscapeContext(searchHasText: searchHasText, navigation: navigation.context), at: Date()))
    }

    func popScreen() {
        guard let (popped, text) = navigation.pop() else { return }
        cancelAlert()
        popped.content.view.removeFromSuperview()
        header.field.stringValue = text
        if let list = navigation.top?.content as? ListScreenController {
            list.filter(text, keeping: list.results.pickedItem)
        }
        showTop()
        log.notice("screen.popped depth=\(self.navigation.screens.count)")
    }

    func popToRoot() {
        closeActionPanel()
        cancelAlert()
        navigation.popToRoot().forEach { $0.content.view.removeFromSuperview() }
        header.field.stringValue = ""
        header.arguments.clear()
        showTop()
    }

    /// The alert belongs to the screen and focus it opened over, so leaving either cancels it.
    func cancelAlert() {
        guard confirmAlert.isVisible else { return }
        confirmAlert.onCancel()
    }

    func dismissAlert() {
        confirmAlert.dismiss()
        panel.makeKey()
    }

    func showTop() {
        let top = navigation.top?.content
        for screen in navigation.screens { screen.content.view.isHidden = screen.content !== top }
        startFileQuery()
        if top == nil {
            showResults()
        } else {
            results.isHidden = true
            emptyState.isHidden = true
        }
        let custom = top as? HeaderCustomizing
        header.show(
            isPushed: top != nil, showsField: !(top is FormScreenController),
            placeholder: top == nil ? SearchHeader.rootPlaceholder : custom?.searchPlaceholder ?? "Search…"
        )
        header.setAccessory(custom?.headerAccessory)
        if let top { screenPill.show(top) }
        updatePanelSize()
        header.isHidden = top is QuickAIScreen
        footer.isHidden = top is QuickAIScreen
        updateLeftPill()
        selectionChanged()
        focusTop()
    }

    func focusTop() {
        if let chat = quickAIScreen { return chat.focus() }
        guard let form = navigation.top?.content as? FormScreenController else {
            header.field.selectText(nil)
            return
        }
        form.focus()
    }

    func updateLeftPill() {
        let isPushed = navigation.top != nil
        aboutPill.isHidden = !toast.isHidden || isPushed
        screenPill.isHidden = !toast.isHidden || !isPushed || quickAIScreen != nil
    }

    /// A fallback row gets the query as its argument, and the compact panel shows no rows, so neither shows argument
    /// fields.
    func selectionChanged() {
        let item = activeList?.selectedItem
        quickLook.close(unlessPreviewing: item)
        let isFallback = navigation.top == nil && item.map { fallbackIDs.contains($0.id) } == true
        header.showArguments(isFallback || isCompact ? [] : item?.arguments ?? [], for: item)
        header.tabCompletes = pathCompletion != nil
        updateFooter()
    }

    /// What the paste actions name: where the keyboard was when the panel last showed.
    var pasteDestination: PasteDestination? { PasteService.destination(of: pasteTarget) }

    func focus(_ target: PasteService.Target?, as event: String) {
        guard let target else { return }
        PasteService.focus(target)
        log.notice("panel.\(event, privacy: .public) target=\(PasteService.name(of: target), privacy: .public)")
    }

    /// Also runs when the paste target changes, because the paste title names it.
    func updateFooter() {
        let form = navigation.top?.content as? FormScreenController
        footer.showsActions = form == nil
        if let form {
            footer.primaryTitle = form.submitTitle
            footer.primaryKeys = ShortcutTable.keys(for: .secondaryAction)
            return
        }
        // An empty list offers only its create command, and its header shows no field.
        let emptyList = (navigation.top?.content as? ListScreenController).flatMap { $0.isShowingEmptyList ? $0 : nil }
        if header.field.isHidden != (emptyList != nil) {
            header.field.isHidden = emptyList != nil
            // Hiding the focused field hands the keyboard to the window, where Esc reaches nothing.
            if emptyList != nil { header.field.selectText(nil) }
        }
        footer.showsActions = emptyList == nil
        screenPill.isDimmed = emptyList != nil
        if let create = emptyList?.emptyList?.create {
            footer.primaryTitle = create.title
            footer.primaryKeys = ShortcutTable.keys(for: create.shortcut)
            return
        }
        let isPermission = navigation.top?.content is PermissionScreen
        let gridTitle = (navigation.top?.content as? GridScreenController)?.primaryTitle
        footer.primaryTitle = isPermission ? "Open System Settings" : gridTitle ?? selectedActions.first?.title
        footer.primaryKeys = ShortcutTable.keys(for: .primaryAction)
    }
}
