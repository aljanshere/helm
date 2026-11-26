import AppKit
import HelmCore
import SwiftUI

struct CommandsPage: View {
    /// The root items of one kind, on one card under a header that folds them away.
    private struct ItemGroup: Identifiable {
        let label: String
        let items: [RootItem]
        var id: String { label }
    }

    /// A one-line row on the cards.
    private static let rowHeight: CGFloat = 46
    let items: [RootItem]
    let setEnabled: (Bool, ItemID) -> Void
    let setAlias: (String, ItemID) -> String?
    let setHotkey: (KeyCombo?, ItemID) -> String?
    let setFallback: (Bool, ItemID) -> [ItemID: ItemPreferences]
    let orderFallbacks: ([ItemID]) -> [ItemID: ItemPreferences]
    @State var preferences: [ItemID: ItemPreferences]
    @State private var filter = ""
    @State private var folded: Set<String> = []
    @State private var hoveredFallback: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The kinds in the order root items list them, each with the items the filter keeps.
    private var groups: [ItemGroup] {
        let text = filter.trimmingCharacters(in: .whitespaces)
        let shown = items.filter { text.isEmpty || $0.title.localizedStandardContains(text) }
        let byKind = Dictionary(grouping: shown, by: \.kind.typeLabel)
        var labels: [String] = []
        for item in shown where !labels.contains(item.kind.typeLabel) { labels.append(item.kind.typeLabel) }
        return labels.map { ItemGroup(label: $0, items: byKind[$0] ?? []) }
    }

    private var fallbackItems: [RootItem] {
        Fallbacks.ordered(items: items, preferences: preferences)
    }

    var body: some View {
        SettingsForm {
            // The fallback order leads, because the groups below run to hundreds of rows.
            fallbackCard
            TextField("Search Commands", text: $filter)
                .textFieldStyle(FieldBoxStyle(isSearch: true))
                .accessibilityIdentifier("helm.commands.search")
            ForEach(groups) { group in
                card(group)
            }
        }
        .font(.settingsBody)
    }

    private func card(_ group: ItemGroup) -> some View {
        // A filter shows every match, so it unfolds the groups.
        let isFolded = folded.contains(group.id) && filter.isEmpty
        return VStack(spacing: 0) {
            Button {
                if folded.remove(group.id) == nil { folded.insert(group.id) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: Self.symbol(group.label))
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        .frame(width: 16, height: 16)
                        .padding(.trailing, 2)
                    Text("\(group.label)s")
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        .rotationEffect(.degrees(isFolded ? -90 : 0))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .frame(height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(GroupHeaderStyle())
            // The fill, and so the pointer's area, reaches 6 into the card's margin and leaves 6 above and below.
            .padding(.horizontal, -6)
            .padding(.vertical, 6)
            .accessibilityValue(isFolded ? "Collapsed" : "Expanded")
            .accessibilityIdentifier("helm.commands.group.\(group.label.lowercased())")
            if !isFolded {
                columnHeader(hasFallbacks: group.items.contains(where: \.takesQuery))
                Hairline()
                LazyVStack(spacing: 0) {
                    ForEach(group.items, id: \.id.raw) { item in
                        row(item).overlay(alignment: .top) {
                            if item.id != group.items.first?.id { Hairline() }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isFolded)
    }

    private func columnHeader(hasFallbacks: Bool) -> some View {
        HStack(spacing: 0) {
            Text("Name").frame(maxWidth: .infinity, alignment: .leading)
            Text("Alias").padding(.leading, Tokens.cellPadding).frame(width: Column.alias, alignment: .leading)
            Text("Hotkey").padding(.leading, Tokens.cellPadding).frame(width: Column.hotkey, alignment: .leading)
            Text(hasFallbacks ? "Fallback" : "").frame(width: Column.fallback, alignment: .leading)
            // The enabled checkbox at the row's end has no header.
            Color.clear.frame(width: Column.enabled)
        }
        .font(.settingsDetail)
        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
        .padding(.top, 4)
        .frame(height: 25)
    }

    private func row(_ item: RootItem) -> some View {
        let id = item.id.raw
        return HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: item.icon.image(in: colorScheme))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(item.title).lineLimit(1)
            }
            .opacity(isEnabled(item.id) ? 1 : 0.3)
            .frame(maxWidth: .infinity, alignment: .leading)
            AliasCell(alias: preferences[item.id]?.alias?.text ?? "", id: id) { text in
                setAlias(text, item.id)
            }
            .frame(width: Column.alias - 6, alignment: .leading)
            .frame(width: Column.alias, alignment: .leading)
            HotkeyCell(saved: preferences[item.id]?.hotkey, id: id) { combo in
                let refusal = setHotkey(combo, item.id)
                if refusal == nil {
                    preferences[item.id, default: ItemPreferences(item: item.id)].hotkey = combo
                }
                return refusal
            }
            .frame(width: Column.hotkey, alignment: .leading)
            ZStack {
                if item.takesQuery {
                    Toggle("Fallback", isOn: fallbackBinding(item.id))
                        .toggleStyle(CheckboxStyle())
                        .accessibilityIdentifier("helm.commands.fallback.\(id)")
                }
            }
            .frame(width: Column.fallback, alignment: .leading)
            Toggle("Enabled", isOn: enabledBinding(item.id))
                .toggleStyle(CheckboxStyle())
                .accessibilityIdentifier("helm.commands.enabled.\(id)")
                .frame(width: Column.enabled)
        }
        .frame(minHeight: Self.rowHeight)
    }

    private var fallbackCard: some View {
        SettingsCard(title: "Fallback Commands") {
            List {
                ForEach(fallbackItems, id: \.id.raw) { item in
                    HStack(spacing: 8) {
                        Image(nsImage: item.icon.image(in: colorScheme))
                            .resizable()
                            .frame(width: 16, height: 16)
                        Text(item.title)
                        Spacer()
                        Text(item.kind.typeLabel).foregroundStyle(Color(nsColor: Tokens.textSecondary))
                    }
                    .font(.settingsBody)
                    .frame(height: Self.rowHeight)
                    .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                    .listRowBackground(
                        Color(nsColor: hoveredFallback == item.id.raw ? Tokens.selection5 : .clear)
                    )
                    .onHover { hoveredFallback = $0 ? item.id.raw : nil }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("helm.commands.fallbackOrder.\(item.id.raw)")
                }
                .onMove { source, destination in
                    var order = fallbackItems.map(\.id)
                    order.move(fromOffsets: source, toOffset: destination)
                    preferences = orderFallbacks(order)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.vertical, 0, for: .scrollContent)
            // The card hugs up to four rows and scrolls past them.
            .frame(height: Self.rowHeight * CGFloat(min(max(fallbackItems.count, 1), 4)))
            .accessibilityIdentifier("helm.commands.fallbacks")
        }
    }

    private static func symbol(_ kindLabel: String) -> String {
        switch kindLabel {
        case "Application": "square.grid.2x2"
        case "Quicklink": "link"
        default: "command"
        }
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

/// Column widths of the Commands table; the name takes the rest. A cell's text starts `cellPadding` into its column,
/// so its fill can reach left of the text.
private enum Column {
    static let alias: CGFloat = 86
    static let hotkey: CGFloat = 100
    static let fallback: CGFloat = 64
    static let enabled: CGFloat = 16
}

private struct Hairline: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: Tokens.selection5))
            .frame(height: 1 / displayScale)
    }
}

/// A group header lights as a sidebar row does: a rounded fill, `selection5` under the pointer and `selection10` while
/// held.
private struct GroupHeaderStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Header(configuration: configuration)
    }

    private struct Header: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            let color = configuration.isPressed ? Tokens.selection10 : isHovered ? Tokens.selection5 : .clear
            configuration.label
                .background(
                    Color(nsColor: color), in: RoundedRectangle(cornerRadius: Tokens.rowRadius, style: .continuous)
                )
                .onHover { isHovered = $0 }
        }
    }
}

/// A 16-point checkbox drawn in the text color rather than the accent, with a stronger edge under the pointer.
private struct CheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Box(configuration: configuration)
    }

    private struct Box: View {
        let configuration: Configuration
        @State private var isHovered = false
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
            Button {
                configuration.isOn.toggle()
            } label: {
                shape
                    .fill(colorScheme == .dark ? Color.white.opacity(0.03) : Color.white)
                    .overlay { shape.strokeBorder(Color(nsColor: edge), lineWidth: 1) }
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold))
                        }
                    }
                    .frame(width: 16, height: 16)
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        }

        /// The edge reads lighter on the light card, and one step stronger under the pointer.
        private var edge: NSColor {
            switch (colorScheme == .dark, isHovered) {
            case (true, false): Tokens.textTertiary
            case (true, true): Tokens.textSecondary
            case (false, false): Tokens.border
            case (false, true): Tokens.textTertiary
            }
        }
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
                look: .cell
            ) { combo in
                refusal = save(combo)
                return refusal == nil
            } onRefuse: { refusal = $0 }
            .frame(width: Column.hotkey - 16, height: Tokens.compactFieldHeight)
            HotkeyRefusalText(text: refusal, id: "helm.commands.hotkey.\(id).message")
        }
    }
}

/// Bare text that shows a fill under the pointer and a ring while it edits.
private struct AliasCell: View {
    let id: String
    let save: (String) -> String?
    @State private var text: String
    @State private var error: String?
    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    init(alias: String, id: String, save: @escaping (String) -> String?) {
        self.id = id
        self.save = save
        _text = State(initialValue: alias)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.cellRadius, style: .continuous)
        TextField("Alias", text: $text, prompt: Text("Alias").foregroundStyle(Color(nsColor: Tokens.textPlaceholder)))
            .textFieldStyle(.plain)
            .focused($isFocused)
            .focusEffectDisabled()
            .foregroundStyle(error == nil ? Color.primary : Color.red)
            .padding(.horizontal, Tokens.cellPadding)
            .frame(height: Tokens.compactFieldHeight)
            .background(Color(nsColor: isHovered || isFocused ? Tokens.selection5 : .clear), in: shape)
            .overlay {
                if isFocused { shape.strokeBorder(Color(nsColor: Tokens.focusRing), lineWidth: Tokens.focusRingWidth) }
            }
            .onHover { isHovered = $0 }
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
