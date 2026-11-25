import AppKit
import ErrorReports
import HelmCore

enum QuicklinkCommands {
    static let create = CommandID("helm.create-quicklink")
    static let search = CommandID("helm.search-quicklinks")
    static let icon = IconRef.tile(symbol: "link", group: .quicklinks)

    static let table = [
        Command(
            id: create, title: "Create Quicklink", subtitle: "Quicklinks",
            icon: .tile(symbol: "link.badge.plus", group: .quicklinks)
        ),
        Command(id: search, title: "Search Quicklinks", subtitle: "Quicklinks", icon: icon)
    ]
}

extension PanelController {
    func quicklinkScreen(for command: CommandID) -> (any PushedScreen)? {
        switch command {
        case QuicklinkCommands.create: makeQuicklinkForm(editing: nil)
        case QuicklinkCommands.search: makeQuicklinkList()
        default: nil
        }
    }

    var quicklinkRootItems: [RootItem] {
        quicklinks.all.map { RootItem(quicklink: $0, icon: QuicklinkOpener.icon(for: $0)) }
    }

    private var quicklinkListItems: [RootItem] {
        quicklinks.all.map { RootItem(quicklink: $0, subtitle: $0.link, icon: QuicklinkOpener.icon(for: $0)) }
    }

    private func makeQuicklinkList() -> ListScreenController {
        let list = ListScreenController(
            title: "Search Quicklinks", icon: QuicklinkCommands.icon, sectionTitle: "Quicklinks"
        )
        list.emptyList = EmptyList(
            title: "No Quicklinks Found", description: "Save frequently used links for quick access.",
            create: .init(title: "Create Quicklink", command: QuicklinkCommands.create, shortcut: .create)
        )
        list.results.onSelectionChange = { [unowned self] in selectionChanged() }
        list.setItems(quicklinkListItems)
        return list
    }

    /// Create Quicklink from another Helm window, such as the notes ⌘K: the launcher opens on the filled-in form.
    func createQuicklink(name: String, link: String) {
        push(makeQuicklinkForm(editing: nil, name: name, link: link), command: QuicklinkCommands.create, byHotkey: true)
        open()
    }

    private static let linkHint =
        "Include placeholders such as {argument} or {clipboard} to fill in text you type or copy when the link opens"

    private func makeQuicklinkForm(editing quicklink: Quicklink?, name: String = "", link: String = "")
        -> FormScreenController {
        let model = FormModel(fields: [
            .init(id: "link", title: "Link", kind: .longText(placeholder: "https://www.google.com/search?q={argument}"),
                  isRequired: true, hint: Self.linkHint, value: quicklink?.link ?? link),
            .init(id: "name", title: "Name", kind: .text(placeholder: "Quicklink name"), isRequired: true,
                  value: quicklink?.name ?? name),
            .init(id: "openWith", title: "Open With", kind: .dropdown(openWithOptions(keeping: quicklink?.openWith)),
                  value: quicklink?.openWith ?? "")
        ])
        let form = FormScreenController(
            title: quicklink == nil ? "Create Quicklink" : "Edit Quicklink", icon: QuicklinkCommands.icon,
            submitTitle: "Save Quicklink", model: model
        )
        form.onSubmit = { [unowned self] model in save(model, editing: quicklink?.id) }
        form.onEscape = { [unowned self] in escape(searchHasText: false) }
        return form
    }

    /// "Default" opens the link in the app macOS picks for it; then the default browser, the other browsers, and
    /// every other app.
    private func openWithOptions(keeping saved: String?) -> [FormModel.Option] {
        let web = URL(string: "https://example.com")
        let browsers = (web.flatMap(NSWorkspace.shared.urlForApplication(toOpen:)).map { [$0] } ?? [])
            + (web.map(NSWorkspace.shared.urlsForApplications(toOpen:)) ?? [])
        let browserOptions = browsers.compactMap { url -> FormModel.Option? in
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { return nil }
            return FormModel.Option(title: FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: ""), value: bundleID)
        }
        let appOptions = apps.compactMap { item -> FormModel.Option? in
            guard case .application(let app) = item.kind, let bundleID = app.bundleID else { return nil }
            return FormModel.Option(title: app.displayName, value: bundleID)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        var seen: Set<String> = []
        var options = ([FormModel.Option(title: "Default", value: "")] + browserOptions + appOptions)
            .filter { seen.insert($0.value).inserted }
        if let saved, !seen.contains(saved) { options.append(FormModel.Option(title: saved, value: saved)) }
        return options
    }

    private func save(_ model: FormModel, editing id: QuicklinkID?) {
        let name = model["name"].trimmingCharacters(in: .whitespaces)
        // The Link field wraps, so a pasted line break stays in its text.
        let link = model["link"].trimmingCharacters(in: .whitespacesAndNewlines)
        let openWith = model["openWith"].isEmpty ? nil : model["openWith"]
        do {
            _ = try LinkTemplate(link)
        } catch LinkTemplate.ParseError.tooManyArguments {
            toast.show("A Link Takes at Most 3 Arguments", style: .failure)
            return
        } catch {
            toast.show("The Link Has an Unclosed Brace", style: .failure)
            return
        }
        if let id, quicklinks[id] == nil {
            log.reportError("quicklink.save missing id=\(id.raw, privacy: .public)")
            popScreen()
            toast.show("Quicklink No Longer Exists", style: .failure)
            return
        }
        let saved: Quicklink
        do {
            if let id, var quicklink = quicklinks[id] {
                quicklink.name = name
                quicklink.link = link
                quicklink.openWith = openWith
                try quicklinks.update(quicklink)
                saved = quicklink
            } else {
                saved = try quicklinks.insert(name: name, link: link, openWith: openWith)
            }
        } catch {
            log.reportError("quicklink.save failed: \(error, privacy: .public)")
            toast.show("Failed to Save Quicklink", style: .failure)
            return
        }
        log.notice("quicklink.saved id=\(saved.id.raw, privacy: .public) name=\(saved.name, privacy: .public)")
        quicklinksChanged(keeping: saved.itemID)
        if id == nil {
            popToRoot()
            toast.show("Created Quicklink", style: .success)
        } else {
            popScreen()
            toast.show("Saved Quicklink", style: .success)
        }
    }

    func runQuicklinkAction(_ action: ItemAction, on id: QuicklinkID) {
        guard let quicklink = quicklinks[id] else { return }
        closeActionPanel()
        switch action {
        case .open:
            guard let values = argumentValues(for: quicklink) else {
                if !revealArguments(of: quicklink.itemID) { shake() }
                return
            }
            openQuicklink(quicklink, arguments: values, recordsVisit: true)
            header.arguments.clear()
        case .edit: push(makeQuicklinkForm(editing: quicklink), command: QuicklinkCommands.create)
        case .duplicate: duplicate(quicklink)
        case .delete: confirmDelete(quicklink)
        default: break
        }
    }

    func openQuicklink(_ quicklink: Quicklink, arguments: [String], recordsVisit: Bool) {
        let term = rootSearchTerm
        let screen = panel.screen?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        log.notice("quicklink.open id=\(quicklink.id.raw, privacy: .public)")
        Task { [weak self, log] in
            do {
                try await QuicklinkOpener.open(quicklink, arguments: arguments)
            } catch {
                log.reportError("""
                    quicklink.open failed id=\(quicklink.id.raw, privacy: .public): \(error, privacy: .public)
                    """)
                if let screen { self?.hud.show("Failed to Open Quicklink", on: screen) }
                return
            }
            if recordsVisit { self?.recordVisit(quicklink.itemID, term: term) }
        }
    }

    private func duplicate(_ quicklink: Quicklink) {
        let copy: Quicklink?
        do {
            copy = try quicklinks.duplicate(quicklink.id)
        } catch {
            log.reportError("quicklink.duplicate failed: \(error, privacy: .public)")
            toast.show("Failed to Duplicate Quicklink", style: .failure)
            return
        }
        quicklinksChanged(keeping: copy?.itemID)
        toast.show("Duplicated Quicklink", style: .success)
    }

    private func confirmDelete(_ quicklink: Quicklink) {
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            delete(quicklink)
        }
        confirmAlert.show(
            title: "Delete Quicklink", message: "Are you sure you want to delete “\(quicklink.name)”?",
            confirmTitle: "Delete", over: panel
        )
        log.notice("alert.shown title=Delete Quicklink")
    }

    private func delete(_ quicklink: Quicklink) {
        let item = quicklink.itemID
        do {
            try quicklinks.delete(quicklink.id)
            try preferences.remove(item)
        } catch {
            log.reportError("quicklink.delete failed: \(error, privacy: .public)")
            toast.show("Failed to Delete Quicklink", style: .failure)
            return
        }
        forgetFrecency(item)
        registerItemHotkeys()
        quicklinksChanged()
        toast.show("Deleted Quicklink", style: .success)
        log.notice("quicklink.deleted id=\(quicklink.id.raw, privacy: .public)")
    }

    func quicklinksChanged(keeping kept: ItemID? = nil) {
        rebuildItems()
        for screen in navigation.screens {
            (screen.content as? ListScreenController)?.setItems(quicklinkListItems, keeping: kept)
        }
        if navigation.top == nil { showResults(keeping: kept) }
        selectionChanged()
    }
}
