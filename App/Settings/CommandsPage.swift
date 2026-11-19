import AppKit
import HelmCore
import SwiftUI

struct CommandsPage: View {
    private struct Row: Identifiable {
        let item: RootItem
        var id: String { item.id.raw }
    }

    let items: [RootItem]
    let setEnabled: (Bool, ItemID) -> Void
    let setAlias: (String, ItemID) -> String?
    let setHotkey: (KeyCombo?, ItemID) -> String?
    let setFallback: (Bool, ItemID) -> [ItemID: ItemPreferences]
    let orderFallbacks: ([ItemID]) -> [ItemID: ItemPreferences]
    @State var preferences: [ItemID: ItemPreferences]
    @State private var filter = ""
    @FocusState private var filterFocused: Bool

    private var rows: [Row] {
        let text = filter.trimmingCharacters(in: .whitespaces)
        return items.filter { text.isEmpty || $0.title.localizedStandardContains(text) }.map(Row.init)
    }

    private var fallbackRows: [Row] {
        Fallbacks.ordered(items: items, preferences: preferences).map(Row.init)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search Commands", text: $filter)
                .textFieldStyle(.roundedBorder)
                .focused($filterFocused)
                .accessibilityIdentifier("helm.commands.search")
            Table(rows) {
                TableColumn("Name") { row in
                    HStack(spacing: 8) {
                        Image(nsImage: icon(for: row.item))
                            .resizable()
                            .frame(width: 18, height: 18)
                        Text(row.item.title)
                    }
                    .opacity(isEnabled(row.item.id) ? 1 : 0.3)
                }
                .width(min: 160, ideal: 200)
                TableColumn("Type") { row in Text(row.item.kind.typeLabel).foregroundStyle(.secondary) }
                    .width(90)
                TableColumn("Alias") { row in
                    AliasCell(alias: preferences[row.item.id]?.alias?.text ?? "", id: row.id) { text in
                        setAlias(text, row.item.id)
                    }
                }
                .width(110)
                TableColumn("Hotkey") { row in
                    HotkeyRecorderView(
                        saved: preferences[row.item.id]?.hotkey,
                        accessibilityIdentifier: "helm.commands.hotkey.\(row.id)"
                    ) { combo in
                        let refusal = setHotkey(combo, row.item.id)
                        if refusal == nil {
                            preferences[row.item.id, default: ItemPreferences(item: row.item.id)].hotkey = combo
                        }
                        return refusal
                    }
                    .frame(width: 140, height: 24)
                }
                .width(150)
                TableColumn("Enabled") { row in
                    Toggle("Enabled", isOn: enabledBinding(row.item.id))
                        .labelsHidden()
                        .accessibilityIdentifier("helm.commands.enabled.\(row.id)")
                }
                .width(70)
                TableColumn("Fallback") { row in
                    if row.item.takesQuery {
                        Toggle("Fallback", isOn: fallbackBinding(row.item.id))
                            .labelsHidden()
                            .accessibilityIdentifier("helm.commands.fallback.\(row.id)")
                    }
                }
                .width(70)
            }
            Text("Fallback Commands").font(.headline)
            List {
                ForEach(fallbackRows) { row in
                    Text(row.item.title).accessibilityIdentifier("helm.commands.fallbackOrder.\(row.id)")
                }
                .onMove { source, destination in
                    var order = fallbackRows.map(\.item.id)
                    order.move(fromOffsets: source, toOffset: destination)
                    preferences = orderFallbacks(order)
                }
            }
            .frame(height: 120)
            .accessibilityIdentifier("helm.commands.fallbacks")
        }
        .padding(20)
        // The window sets focus after the page appears, so the search field asks on the next turn.
        .onAppear { DispatchQueue.main.async { filterFocused = true } }
    }

    private func isEnabled(_ item: ItemID) -> Bool {
        preferences[item]?.isEnabled ?? true
    }

    private func enabledBinding(_ item: ItemID) -> Binding<Bool> {
        Binding(get: { isEnabled(item) }, set: { isOn in
            setEnabled(isOn, item)
            preferences[item, default: ItemPreferences(item: item)].isEnabled = isOn
        })
    }

    private func fallbackBinding(_ item: ItemID) -> Binding<Bool> {
        Binding(get: { preferences[item]?.fallbackOrder != nil }, set: { isOn in
            preferences = setFallback(isOn, item)
        })
    }

    private func icon(for item: RootItem) -> NSImage {
        switch item.icon {
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        case .tile(let symbol, let color): TileIcon.image(symbol: symbol, color: color)
        }
    }
}

private struct AliasCell: View {
    let id: String
    let save: (String) -> String?
    @State private var text: String
    @State private var error: String?

    init(alias: String, id: String, save: @escaping (String) -> String?) {
        self.id = id
        self.save = save
        _text = State(initialValue: alias)
    }

    var body: some View {
        TextField("Alias", text: $text)
            .textFieldStyle(.plain)
            .foregroundStyle(error == nil ? Color.primary : Color.red)
            .help(error ?? "Lowercase letters, digits, and spaces")
            .onSubmit { error = save(text) }
            .onChange(of: text) { error = nil }
            .accessibilityIdentifier("helm.commands.alias.\(id)")
    }
}

extension CommandsPage {
    init(_ panelController: PanelController) {
        self.init(
            items: panelController.rootItems,
            setEnabled: { panelController.setEnabled($0, for: $1) },
            setAlias: panelController.setAlias,
            setHotkey: { combo, item in
                if let combo, let owner = panelController.hotkeyOwner(of: combo, excluding: item) {
                    return "Used by \(owner.name)"
                }
                return panelController.setHotkey(combo, for: item) ? nil : "Failed to Save"
            },
            setFallback: panelController.setFallback,
            orderFallbacks: panelController.orderFallbacks,
            preferences: panelController.itemPreferences
        )
    }
}
