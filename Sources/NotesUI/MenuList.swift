import SwiftUI

public enum MenuAccessory {
    case none
    /// One key cap per glyph (`Shortcut.glyphs`).
    case shortcut([String])
    /// A checkmark before the key caps (the bottom bar's format menus).
    case checkedShortcut([String])
    case checkmark
    case custom(AnyView)
}

public struct MenuRow: Identifiable {
    public let id: String
    /// SF Symbol name.
    public var icon: String?
    public var title: String
    public var subtitle: String?
    /// A small accent dot before the subtitle (Browse's current note).
    public var subtitleDot: Bool
    public var accessory: MenuAccessory
    public var disabled: Bool
    public var destructive: Bool

    public init(
        id: String, icon: String? = nil, title: String, subtitle: String? = nil, subtitleDot: Bool = false,
        accessory: MenuAccessory = .none, disabled: Bool = false, destructive: Bool = false
    ) {
        self.id = id
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.subtitleDot = subtitleDot
        self.accessory = accessory
        self.disabled = disabled
        self.destructive = destructive
    }
}

public struct MenuSection {
    public var title: String?
    public var rows: [MenuRow]

    public init(title: String? = nil, rows: [MenuRow]) {
        self.title = title
        self.rows = rows
    }
}

/// menu.tsx's filtering and keyboard selection. Selection is by id and always lands on an enabled visible row.
public struct MenuListModel {
    /// All sections, or while searching one untitled section of the matching rows (like the target app).
    public let sections: [MenuSection]
    public private(set) var selectedID: String?

    // ponytail: substring match on title, like menu.tsx; port the target app's ranked fuzzy matcher if relevance matters.
    public init(sections: [MenuSection], term: String = "", selectedID: String? = nil) {
        let query = term.trimmingCharacters(in: .whitespaces)
        self.sections = query.isEmpty ? sections : [
            MenuSection(rows: sections.flatMap(\.rows).filter { $0.title.localizedCaseInsensitiveContains(query) })
        ]
        let rows = self.sections.flatMap(\.rows)
        self.selectedID = rows.contains { $0.id == selectedID && !$0.disabled }
            ? selectedID : rows.first { !$0.disabled }?.id
    }

    public var rows: [MenuRow] {
        sections.flatMap(\.rows)
    }

    public var selectedRow: MenuRow? {
        rows.first { $0.id == selectedID }
    }

    /// ↑ (-1) / ↓ (+1): the next enabled row, wrapping around.
    public mutating func move(by direction: Int) {
        step(from: rows.firstIndex { $0.id == selectedID } ?? -1, direction)
    }

    public mutating func moveToFirst() {
        step(from: -1, 1)
    }

    public mutating func moveToLast() {
        step(from: rows.count, -1)
    }

    private mutating func step(from start: Int, _ direction: Int) {
        let rows = rows
        guard !rows.isEmpty else { return }
        for distance in 1...rows.count {
            let row = rows[((start + direction * distance) % rows.count + rows.count) % rows.count]
            if !row.disabled {
                selectedID = row.id
                return
            }
        }
    }
}

/// the target app's menu list (menu.tsx + list-item.tsx): optional search field, sections, keyboard and hover selection.
public struct MenuList: View {
    static let searchHeight: CGFloat = 44

    let searchPlaceholder: String?
    let sections: [MenuSection]
    /// The caller's own selection (to decorate or act on the selected row); the list keeps its own otherwise.
    let selection: Binding<String?>?
    /// Set when the caller filters (e.g. server-side search): `sections` are then shown unfiltered.
    let onSearchChange: ((String) -> Void)?
    /// Above the rows (e.g. a banner).
    let header: AnyView?
    let onActivate: (MenuRow) -> Void
    let onEscape: () -> Void
    /// The natural height (search field + every row), reported on change so a host window can fit it.
    let onHeightChange: (CGFloat) -> Void

    @State private var term = ""
    @State private var ownSelectedID: String?
    @FocusState private var isSearchFocused: Bool
    /// Without a search field the list itself takes focus, so the keys below reach it.
    @FocusState private var isListFocused: Bool

    public init(
        searchPlaceholder: String?, sections: [MenuSection], selection: Binding<String?>? = nil,
        onSearchChange: ((String) -> Void)? = nil, header: AnyView? = nil, onActivate: @escaping (MenuRow) -> Void,
        onEscape: @escaping () -> Void, onHeightChange: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.searchPlaceholder = searchPlaceholder
        self.sections = sections
        self.selection = selection
        self.onSearchChange = onSearchChange
        self.header = header
        self.onActivate = onActivate
        self.onEscape = onEscape
        self.onHeightChange = onHeightChange
    }

    private var selectedID: String? {
        get { selection?.wrappedValue ?? ownSelectedID }
        nonmutating set {
            if let selection { selection.wrappedValue = newValue } else { ownSelectedID = newValue }
        }
    }

    public var body: some View {
        let model = MenuListModel(
            sections: sections, term: onSearchChange == nil ? term : "", selectedID: selectedID
        )
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if let searchPlaceholder {
                    TextField(searchPlaceholder, text: $term)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($isSearchFocused)
                        .padding(.horizontal, 16)
                        .frame(height: Self.searchHeight)
                        .overlay(alignment: .bottom) { Divider() }
                        .onChange(of: term) {
                            selectedID = nil
                            onSearchChange?(term)
                        }
                        .onAppear { isSearchFocused = true }
                }
                ScrollView {
                    // ponytail: the header scrolls with the rows, so one measurement covers both.
                    VStack(spacing: 0) {
                        header
                        list(model)
                    }
                    .padding(8)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                        onHeightChange(height + (searchPlaceholder == nil ? 0 : Self.searchHeight))
                    }
                }
            }
            .focusable(searchPlaceholder == nil)
            .focused($isListFocused)
            .focusEffectDisabled()
            .onAppear { isListFocused = searchPlaceholder == nil }
            .onKeyPress(keys: [.upArrow, .downArrow, .home, .end]) { press in
                var next = model
                switch press.key {
                case .upArrow: next.move(by: -1)
                case .downArrow: next.move(by: 1)
                case .home: next.moveToFirst()
                default: next.moveToLast()
                }
                selectedID = next.selectedID
                if let id = next.selectedID { proxy.scrollTo(id) }
                return .handled
            }
            .onKeyPress(.return) {
                guard let row = model.selectedRow else { return .ignored }
                onActivate(row)
                return .handled
            }
            // menu.tsx: Esc first clears the search, then reaches the host.
            .onExitCommand {
                if term.isEmpty { onEscape() } else { term = "" }
            }
        }
    }

    @ViewBuilder
    private func list(_ model: MenuListModel) -> some View {
        if model.rows.isEmpty {
            Text("No Results")
                .font(.system(size: 13))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(model.sections.enumerated()), id: \.offset) { index, section in
                    if index > 0 {
                        Divider().padding(.vertical, 8)
                    }
                    if let title = section.title {
                        // the target app's section header: 12 tall, 12 above (4 after a separator), 8 below.
                        Text(title)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                            .frame(height: 12)
                            .padding(.horizontal, 8)
                            .padding(.top, index == 0 ? 12 : 4)
                            .padding(.bottom, 8)
                    }
                    ForEach(section.rows) { row in
                        rowView(row, isSelected: row.id == model.selectedID)
                    }
                }
            }
        }
    }

    private func rowView(_ row: MenuRow, isSelected: Bool) -> some View {
        let color = row.destructive ? Color.red : Theme.foreground
        let title = Text(row.title).font(.system(size: 13)).foregroundStyle(color).lineLimit(1)
        return HStack(spacing: 8) {
            if let icon = row.icon {
                Image(systemName: icon).foregroundStyle(color).frame(width: 16)
            }
            if let subtitle = row.subtitle {
                VStack(alignment: .leading, spacing: 2) {
                    title
                    HStack(spacing: 4) {
                        if row.subtitleDot {
                            Circle().fill(Theme.accent).frame(width: 5, height: 5)
                        }
                        Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                }
            } else {
                title
            }
            Spacer(minLength: 8)
            accessory(row.accessory)
        }
        .padding(.horizontal, 8)
        .frame(height: row.subtitle == nil ? 36 : 58)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.selection)
            }
        }
        .opacity(row.disabled ? 0.5 : 1)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside, !row.disabled { selectedID = row.id }
        }
        .onTapGesture {
            if !row.disabled { onActivate(row) }
        }
        .id(row.id)
    }

    @ViewBuilder
    private func accessory(_ accessory: MenuAccessory) -> some View {
        switch accessory {
        case .none:
            EmptyView()
        case .shortcut(let glyphs), .checkedShortcut(let glyphs):
            HStack(spacing: 2) {
                if case .checkedShortcut = accessory {
                    Image(systemName: "checkmark").foregroundStyle(Theme.secondary).padding(.trailing, 6)
                }
                ForEach(glyphs, id: \.self) { glyph in
                    Text(glyph)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 18, minHeight: 18)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Theme.secondary.opacity(0.3))
                        }
                }
            }
        case .checkmark:
            Image(systemName: "checkmark").foregroundStyle(Theme.secondary)
        case .custom(let view):
            view
        }
    }
}

/// A small ghost icon button for a row's accessories (Browse, Recently Deleted).
struct MenuIconButton: View {
    let icon: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.secondary)
        .help(help)
    }
}
