import AppKit
import HelmCore

/// The model picker popover: a search field, the models of each configured provider under its name, and a card about
/// the highlighted model. ↑ and ↓ move from the field, ↵ or a click picks.
final class ModelPickerController: NSViewController, NSTableViewDataSource, NSTableViewDelegate,
    NSSearchFieldDelegate {
    private enum Row: Equatable {
        case provider(String)
        case model(AIModelChoice)
    }

    private let providers: [AIProviderConfig]
    private let current: AIModelChoice?
    private let onPick: (AIModelChoice) -> Void
    private let search = NSSearchField()
    private let table = NSTableView()
    private let cardTitle = NSTextField(labelWithString: "")
    private let cardText = NSTextField(wrappingLabelWithString: "")
    private var rows: [Row] = []

    init(providers: [AIProviderConfig], current: AIModelChoice?, onPick: @escaping (AIModelChoice) -> Void) {
        self.providers = providers
        self.current = current
        self.onPick = onPick
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Claude Code's default model passes no `--model`, so it shows as the provider alone.
    static func title(of choice: AIModelChoice, in providers: [AIProviderConfig]) -> String {
        let provider = providers.first { $0.id == choice.providerID }
        let name = provider?.name ?? choice.providerID
        let isDefault = provider?.kind == .claudeCode && choice.model == AIProviderConfig.claudeCodeDefaultModel
        return isDefault ? name : "\(name) · \(choice.model)"
    }

    override func loadView() {
        let content = NSView()
        search.placeholderString = "Search…"
        search.delegate = self
        search.setAccessibilityIdentifier("helm.ai.modelPicker.search")
        search.focusRingType = .none
        table.addTableColumn(NSTableColumn(identifier: .init("model")))
        table.headerView = nil
        table.style = .plain
        table.rowHeight = 36
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.setAccessibilityIdentifier("helm.ai.modelPicker")
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let divider = NSBox()
        divider.boxType = .separator
        let card = makeCard()
        for subview in [search, scroll, divider, card] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            // At 520 pt AppKit pulled the popover inside the window, arrow and all, off the Model button; at 440 pt
            // it stays centered on the button.
            content.widthAnchor.constraint(equalToConstant: 440),
            content.heightAnchor.constraint(equalToConstant: 300),
            search.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            search.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            search.widthAnchor.constraint(equalToConstant: 250),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: search.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -6),
            divider.topAnchor.constraint(equalTo: content.topAnchor),
            divider.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: 10),
            card.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: divider.trailingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16)
        ])
        view = content
        reload()
        if let current, let index = rows.firstIndex(of: .model(current)) { highlight(index) }
    }

    private func makeCard() -> NSStackView {
        cardTitle.font = Tokens.inter(size: 13, weight: 650)
        cardTitle.textColor = Tokens.textPrimary
        cardTitle.lineBreakMode = .byTruncatingTail
        cardTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cardText.font = Tokens.inter(size: 11, weight: 400)
        cardText.textColor = Tokens.textSecondary
        cardText.setAccessibilityIdentifier("helm.ai.modelPicker.card")
        let card = NSStackView(views: [cardTitle, cardText])
        card.orientation = .vertical
        card.alignment = .leading
        card.spacing = 6
        return card
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeKey()
        view.window?.makeFirstResponder(search)
    }

    private func reload() {
        let query = search.stringValue.trimmingCharacters(in: .whitespaces)
        rows = providers.flatMap { provider -> [Row] in
            let models = provider.models.map { AIModelChoice(providerID: provider.id, model: $0) }.filter { choice in
                query.isEmpty || Self.title(of: choice, in: providers).localizedStandardContains(query)
            }
            return models.isEmpty ? [] : [.provider(provider.name)] + models.map(Row.model)
        }
        table.reloadData()
        highlight(rows.firstIndex { if case .model = $0 { true } else { false } })
    }

    private func highlight(_ index: Int?) {
        guard let index, case .model(let choice) = rows[index] else {
            table.deselectAll(nil)
            showCard(nil)
            return
        }
        table.selectRowIndexes([index], byExtendingSelection: false)
        table.scrollRowToVisible(index)
        showCard(choice)
    }

    private func showCard(_ choice: AIModelChoice?) {
        guard let choice, let provider = providers.first(where: { $0.id == choice.providerID }) else {
            let hasModels = !AIModelChoice.all(providers).isEmpty
            cardTitle.stringValue = hasModels ? "No Matching Models" : "No Models"
            cardText.stringValue = hasModels ? "Try another search." : "Add a provider and its models in Settings, AI."
            return
        }
        cardTitle.stringValue = Self.title(of: choice, in: providers)
        cardText.stringValue = switch provider.kind {
        case .claudeCode:
            choice.model == AIProviderConfig.claudeCodeDefaultModel
                ? "Runs the claude CLI on this Mac with your Claude Code model, in the chat's working folder."
                : "Runs the claude CLI on this Mac with --model \(choice.model), in the chat's working folder."
        case .anthropic: "\(choice.model) through the Anthropic Messages API at \(provider.baseURL)."
        case .openAICompatible: "\(choice.model) through the OpenAI-compatible API at \(provider.baseURL)."
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        reload()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(by: 1)
        case #selector(NSResponder.moveUp(_:)): move(by: -1)
        case #selector(NSResponder.insertNewline(_:)): pickHighlighted()
        default: return false
        }
        return true
    }

    private func move(by offset: Int) {
        let models = rows.indices.filter { if case .model = rows[$0] { true } else { false } }
        guard !models.isEmpty else { return }
        let position = models.firstIndex(of: table.selectedRow) ?? -offset
        highlight(models[min(max(position + offset, 0), models.count - 1)])
    }

    private var highlighted: AIModelChoice? {
        guard rows.indices.contains(table.selectedRow), case .model(let choice) = rows[table.selectedRow] else {
            return nil
        }
        return choice
    }

    private func pickHighlighted() {
        if let highlighted { onPick(highlighted) }
    }

    @objc private func clicked() {
        guard rows.indices.contains(table.clickedRow), case .model(let choice) = rows[table.clickedRow] else { return }
        onPick(choice)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard case .model = rows[row] else { return false }
        return true
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if let highlighted { showCard(highlighted) }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let title: NSTextField
        switch rows[row] {
        case .provider(let name):
            title = NSTextField(
                labelWithAttributedString: NSAttributedString(string: name, attributes: Tokens.sectionText)
            )
        case .model(let choice):
            let isDefault = choice.model == AIProviderConfig.claudeCodeDefaultModel
                && providers.first { $0.id == choice.providerID }?.kind == .claudeCode
            title = NSTextField(labelWithString: isDefault ? "Default" : choice.model)
            title.font = Tokens.inter(size: 13, weight: choice == current ? 600 : 400)
            title.textColor = Tokens.textPrimary
        }
        title.lineBreakMode = .byTruncatingTail
        title.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(title)
        cell.textField = title
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            title.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }
}
