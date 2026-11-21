import AppKit
import HelmCore
import SwiftUI

struct CommandsPage: View {
    private struct Row: Identifiable {
        let item: RootItem
        var id: String { item.id.raw }
    }

    /// A one-line row on the other pages' cards.
    private static let fallbackRowHeight: CGFloat = 46
    let items: [RootItem]
    let setEnabled: (Bool, ItemID) -> Void
    let setAlias: (String, ItemID) -> String?
    let setHotkey: (KeyCombo?, ItemID) -> String?
    let setFallback: (Bool, ItemID) -> [ItemID: ItemPreferences]
    let orderFallbacks: ([ItemID]) -> [ItemID: ItemPreferences]
    @State var preferences: [ItemID: ItemPreferences]
    @State private var filter = ""
    @State private var hoveredFallback: String?
    @Environment(\.colorScheme) private var colorScheme

    private var rows: [Row] {
        let text = filter.trimmingCharacters(in: .whitespaces)
        return items.filter { text.isEmpty || $0.title.localizedStandardContains(text) }.map(Row.init)
    }

    private var fallbackRows: [Row] {
        Fallbacks.ordered(items: items, preferences: preferences).map(Row.init)
    }

    /// A still scroll view as tall as the page, so the toolbar over it draws no fill or rule, as over the other pages.
    var body: some View {
        GeometryReader { page in
            ScrollView {
                content.frame(height: page.size.height)
            }
            .scrollDisabled(true)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Search Commands", text: $filter)
                .textFieldStyle(FieldBoxStyle(isSearch: true))
                .accessibilityIdentifier("helm.commands.search")
            Table(rows) {
                TableColumn("Name") { row in
                    HStack(spacing: 8) {
                        Image(nsImage: row.item.icon.image(in: colorScheme))
                            .resizable()
                            .frame(width: 16, height: 16)
                        Text(row.item.title)
                        Spacer(minLength: 4)
                        // The type sits at the end of the name cell, so the table fits beside the sidebar.
                        Text(row.item.kind.typeLabel).foregroundStyle(Color(nsColor: Tokens.textSecondary))
                    }
                    .lineLimit(1)
                    .frame(height: Tokens.rowHeight)
                    .opacity(isEnabled(row.item.id) ? 1 : 0.3)
                }
                .width(min: 120, ideal: 200)
                TableColumn("Alias") { row in
                    AliasCell(alias: preferences[row.item.id]?.alias?.text ?? "", id: row.id) { text in
                        setAlias(text, row.item.id)
                    }
                }
                .width(64)
                TableColumn("Hotkey") { row in
                    HotkeyCell(saved: preferences[row.item.id]?.hotkey, id: row.id) { combo in
                        let refusal = setHotkey(combo, row.item.id)
                        if refusal == nil {
                            preferences[row.item.id, default: ItemPreferences(item: row.item.id)].hotkey = combo
                        }
                        return refusal
                    }
                }
                .width(104)
                TableColumn("Enabled") { row in
                    Toggle("Enabled", isOn: enabledBinding(row.item.id))
                        .labelsHidden()
                        .accessibilityIdentifier("helm.commands.enabled.\(row.id)")
                }
                .width(48)
                TableColumn("Fallback") { row in
                    if row.item.takesQuery {
                        Toggle("Fallback", isOn: fallbackBinding(row.item.id))
                            .labelsHidden()
                            .accessibilityIdentifier("helm.commands.fallback.\(row.id)")
                    }
                }
                .width(52)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: false))
            .scrollContentBackground(.hidden)
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            SettingsCard(title: "Fallback Commands") {
                List {
                    ForEach(fallbackRows) { row in
                        HStack(spacing: 8) {
                            Image(nsImage: row.item.icon.image(in: colorScheme))
                                .resizable()
                                .frame(width: 16, height: 16)
                            Text(row.item.title)
                            Spacer()
                            Text(row.item.kind.typeLabel).foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        }
                        .font(.settingsBody)
                        .frame(height: Self.fallbackRowHeight)
                        .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                        .listRowBackground(
                            Color(nsColor: hoveredFallback == row.id ? Tokens.selection5 : .clear)
                        )
                        .onHover { hoveredFallback = $0 ? row.id : nil }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("helm.commands.fallbackOrder.\(row.id)")
                    }
                    .onMove { source, destination in
                        var order = fallbackRows.map(\.item.id)
                        order.move(fromOffsets: source, toOffset: destination)
                        preferences = orderFallbacks(order)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.vertical, 0, for: .scrollContent)
                // The card hugs up to four rows and scrolls past them.
                .frame(height: Self.fallbackRowHeight * CGFloat(min(max(fallbackRows.count, 1), 4)))
                .accessibilityIdentifier("helm.commands.fallbacks")
            }
        }
        .font(.settingsBody)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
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
}

private struct HotkeyCell: View {
    let saved: KeyCombo?
    let id: String
    /// Returns why the keys were refused, or nil once they are saved.
    let save: (KeyCombo?) -> String?
    @State private var refusal: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HotkeyRecorderView(
                saved: saved,
                accessibilityIdentifier: "helm.commands.hotkey.\(id)",
                height: Tokens.compactFieldHeight,
                isFilled: true
            ) { combo in
                refusal = save(combo)
                return refusal == nil
            } onRefuse: { refusal = $0 }
            .frame(width: 96, height: Tokens.compactFieldHeight)
            HotkeyRefusalText(text: refusal, id: "helm.commands.hotkey.\(id).message")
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
                if let combo, let refusal = HotkeyRefusal(
                    combo, helmOwner: panelController.hotkeyOwner(of: combo, excluding: item)?.name,
                    systemShortcuts: SystemShortcuts.enabled()
                ) {
                    return refusal.message
                }
                return panelController.setHotkey(combo, for: item) ? nil : "Failed to Save"
            },
            setFallback: panelController.setFallback,
            orderFallbacks: panelController.orderFallbacks,
            preferences: panelController.itemPreferences
        )
    }
}
