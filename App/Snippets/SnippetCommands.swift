import AppKit
import Carbon.HIToolbox
import ErrorReports
import HelmCore

enum SnippetCommands {
    static let create = CommandID("helm.create-snippet")
    static let search = CommandID("helm.search-snippets")
    static let icon = IconRef.tile(symbol: "text.quote", group: .snippets)

    static let table = [
        Command(
            id: create, title: "Create Snippet", subtitle: "Snippets",
            icon: .tile(symbol: "text.badge.plus", group: .snippets)
        ),
        Command(id: search, title: "Search Snippets", subtitle: "Snippets", icon: icon)
    ]

    static let languageTitles: [(SnippetLanguage, String)] = [
        (.plain, "Plain Text"), (.json, "JSON"), (.shell, "Shell"), (.swift, "Swift"), (.javascript, "JavaScript"),
        (.typescript, "TypeScript"), (.python, "Python"), (.sql, "SQL"), (.html, "HTML")
    ]
}

private enum SnippetAction: String {
    case paste, copy, edit, duplicate, delete
}

enum SnippetActions {
    static func actions(pastingTo destination: PasteDestination?) -> [Action] {
        [
            Action(
                id: SnippetAction.paste.rawValue, title: PasteDestination.pasteTitle(to: destination),
                shortcut: ShortcutTable.keys(for: .primaryAction), icon: destination?.icon
            ),
            Action(
                id: SnippetAction.copy.rawValue, title: "Copy to Clipboard",
                shortcut: ShortcutTable.keys(for: .secondaryAction)
            ),
            Action(id: SnippetAction.edit.rawValue, title: "Edit Snippet", shortcut: ShortcutTable.keys(for: .edit)),
            Action(
                id: SnippetAction.duplicate.rawValue, title: "Duplicate Snippet",
                shortcut: ShortcutTable.keys(for: .duplicate)
            ),
            Action(
                id: SnippetAction.delete.rawValue, title: "Delete Snippet", shortcut: ShortcutTable.keys(for: .delete),
                style: .destructive
            )
        ]
    }
}

extension PanelController {
    func snippetScreen(for command: CommandID) -> (any PushedScreen)? {
        switch command {
        case SnippetCommands.create: makeSnippetForm(editing: nil)
        case SnippetCommands.search: makeSnippetList()
        default: nil
        }
    }

    private var snippetListItems: [RootItem] {
        snippets.all.map(RootItem.init(snippet:))
    }

    private func snippet(for item: ItemID) -> Snippet? {
        snippets.all.first { RootItem(snippet: $0).id == item }
    }

    private func makeSnippetList() -> SearchSnippetsScreen {
        let list = SearchSnippetsScreen { [unowned self] in snippet(for: $0) }
        list.results.onSelectionChange = { [unowned self, unowned list] in
            list.showDetail()
            selectionChanged()
        }
        list.setItems(snippetListItems)
        return list
    }

    private static let snippetHint =
        "Include {Dynamic Placeholders} for context like the copied text or the current date"

    private func makeSnippetForm(editing snippet: Snippet?) -> FormScreenController {
        let languages = SnippetCommands.languageTitles.map { FormModel.Option(title: $1, value: $0.rawValue) }
        let model = FormModel(fields: [
            .init(id: "text", title: "Snippet", kind: .textArea, isRequired: true, hint: Self.snippetHint,
                  value: snippet?.text ?? ""),
            .init(id: "name", title: "Name", kind: .text(placeholder: "Snippet name"), isRequired: true,
                  value: snippet?.name ?? ""),
            .init(id: "keyword", title: "Keyword", kind: .text(placeholder: "Keyword"), value: snippet?.keyword ?? ""),
            .init(id: "language", title: "Language", kind: .dropdown(languages),
                  value: (snippet?.language ?? .plain).rawValue)
        ])
        let form = FormScreenController(
            title: snippet == nil ? "Create Snippet" : "Edit Snippet", icon: SnippetCommands.icon,
            submitTitle: "Save Snippet", model: model, layout: .columns
        )
        form.styleTextArea = { storage, model in
            SnippetHighlighter.highlight(
                storage, language: SnippetLanguage(rawValue: model["language"]) ?? .plain, textColor: Tokens.textPrimary
            )
        }
        form.onSubmit = { [unowned self, unowned form] model in save(model, editing: snippet?.id, in: form) }
        form.onEscape = { [unowned self] in escape(searchHasText: false) }
        return form
    }

    private func save(_ model: FormModel, editing id: String?, in form: FormScreenController) {
        let keyword = model["keyword"].trimmingCharacters(in: .whitespaces)
        if let id, snippets[id] == nil {
            log.reportError("snippet.save missing id=\(id, privacy: .public)")
            popScreen()
            toast.show("Snippet No Longer Exists", style: .failure)
            return
        }
        let edited = Snippet(
            id: id ?? "", name: model["name"].trimmingCharacters(in: .whitespaces), text: model["text"],
            keyword: keyword.isEmpty ? nil : keyword, language: SnippetLanguage(rawValue: model["language"]) ?? .plain
        )
        let saved: Snippet
        do {
            if id == nil {
                saved = try snippets.insert(
                    name: edited.name, text: edited.text, keyword: edited.keyword, language: edited.language
                )
            } else {
                try snippets.update(edited)
                saved = edited
            }
        } catch let error as SnippetError {
            show(error, keyword: keyword, in: form)
            return
        } catch {
            log.reportError("snippet.save failed: \(error, privacy: .public)")
            toast.show("Failed to Save Snippet", style: .failure)
            return
        }
        log.notice("snippet.saved id=\(saved.id, privacy: .public)")
        snippetsChanged(keeping: RootItem(snippet: saved).id)
        if id == nil {
            popToRoot()
            toast.show("Created Snippet", style: .success)
        } else {
            popScreen()
            toast.show("Saved Snippet", style: .success)
        }
    }

    private func show(_ error: SnippetError, keyword: String, in form: FormScreenController) {
        switch error {
        case .textTooLong:
            form.showError("Snippet is longer than 65,536 characters", for: "text")
        case .invalidKeyword where keyword.count > KeywordBuffer.capacity:
            form.showError("Keyword is longer than \(KeywordBuffer.capacity) characters", for: "keyword")
        case .invalidKeyword:
            form.showError("Keyword can’t contain spaces, quotes, or backticks", for: "keyword")
        case .keywordTaken(let owner):
            form.showError("Used by \(owner)", for: "keyword")
        }
    }

    func runSnippetAction(_ action: Action, on id: String) {
        guard let snippet = snippets[id] else { return }
        closeActionPanel()
        switch SnippetAction(rawValue: action.id) {
        case .paste: paste(snippet)
        case .copy: copy(KeywordMonitor.expand(snippet).text, hud: "Copied to Clipboard")
        case .edit: push(makeSnippetForm(editing: snippet), command: SnippetCommands.create)
        case .duplicate: duplicate(snippet)
        case .delete: confirmDelete(snippet)
        case nil: break
        }
    }

    private func paste(_ snippet: Snippet) {
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: SnippetCommands.table.last, permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                paste(snippet)
            }
            log.notice("snippet.paste needs accessibility")
            push(screen, command: SnippetCommands.search)
            return
        }
        guard let target = pasteTarget else {
            log.reportError("snippet.paste no paste target")
            return
        }
        let expansion = KeywordMonitor.expand(snippet)
        send(.commandRan(closesWindow: true, at: Date()))
        log.notice("snippet.paste id=\(snippet.id, privacy: .public)")
        Task {
            await PasteService.paste(expansion.text, into: target) {
                PasteService.post(kVK_LeftArrow, times: expansion.caretOffsetFromEnd)
            }
        }
    }

    private func duplicate(_ snippet: Snippet) {
        let copy: Snippet?
        do {
            copy = try snippets.duplicate(snippet.id)
        } catch {
            log.reportError("snippet.duplicate failed: \(error, privacy: .public)")
            toast.show("Failed to Duplicate Snippet", style: .failure)
            return
        }
        snippetsChanged(keeping: copy.map { RootItem(snippet: $0).id })
        toast.show("Duplicated Snippet", style: .success)
    }

    private func confirmDelete(_ snippet: Snippet) {
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert()
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            delete(snippet)
        }
        confirmAlert.show(
            title: "Delete Snippet", message: "Are you sure you want to delete “\(snippet.name)”?",
            confirmTitle: "Delete", over: panel
        )
        log.notice("alert.shown title=Delete Snippet")
    }

    private func delete(_ snippet: Snippet) {
        do {
            try snippets.delete(snippet.id)
        } catch {
            log.reportError("snippet.delete failed: \(error, privacy: .public)")
            toast.show("Failed to Delete Snippet", style: .failure)
            return
        }
        snippetsChanged()
        toast.show("Deleted Snippet", style: .success)
        log.notice("snippet.deleted id=\(snippet.id, privacy: .public)")
    }

    private func snippetsChanged(keeping kept: ItemID? = nil) {
        for screen in navigation.screens {
            (screen.content as? SearchSnippetsScreen)?.setItems(snippetListItems, keeping: kept)
        }
        onSnippetsChange()
        selectionChanged()
    }
}
