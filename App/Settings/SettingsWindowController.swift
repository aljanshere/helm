import AppKit
import HelmCore
import NotesUI
import SwiftUI

@MainActor
@Observable
final class SettingsNavigation {
    var history = SettingsHistory()
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private static let size = NSSize(width: 800, height: 786)
    private let onClose: () -> Void
    private let navigation = SettingsNavigation()

    /// `page` builds a page's view from the saved settings each time the sidebar shows it, so a page never shows
    /// values from an earlier visit.
    init(page: @escaping (SettingsPage) -> AnyView, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "Helm Settings"
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: SettingsView(navigation: navigation, page: page))
        // The hosting controller writes the window's minimum on every layout, zero unless it owns `.minSize`, so
        // the minimum comes from the view's frame and not from `NSWindow.minSize`.
        content.sizingOptions = [.minSize]
        content.sceneBridgingOptions = [.toolbars]
        window.contentViewController = content
        window.setContentSize(Self.size)
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ page: SettingsPage) {
        navigation.history.show(page)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        onClose()
    }
}

/// A sidebar of pages with a search field, Helm's own pages first, then one page per feature. Both columns draw the
/// launcher panel's surface, as AI Chat's panes do: the sidebar shows it, the page covers it with the chat pane's fill.
private struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation
    let page: (SettingsPage) -> AnyView
    @State private var search = ""
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationSplitView {
            let pages = SettingsPage.matching(search)
            VStack(spacing: 0) {
                TextField("Search settings...", text: $search)
                    .textFieldStyle(FieldBoxStyle(isSearch: true))
                    .padding(.horizontal, 10)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .accessibilityIdentifier("helm.settings.search")
                ScrollView {
                    VStack(spacing: 16) {
                        rows(pages.filter { !$0.isFeature })
                        rows(pages.filter(\.isFeature))
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
                .overlay {
                    if pages.isEmpty { ContentUnavailableView.search }
                }
                // Set on the list alone, because an identifier on the column would also replace the search field's.
                .accessibilityIdentifier("helm.settings.sidebar")
            }
            .background(PanelSurfaceBackground())
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(232)
        } detail: {
            page(navigation.history.current)
                .id(navigation.history.current)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(PanelSurfaceBackground(isContent: true))                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
                        Button("Back", systemImage: "chevron.left") { navigation.history.goBack() }
                            .disabled(!navigation.history.canGoBack)
                            .help("Back")
                            .accessibilityIdentifier("helm.settings.back")
                        Button("Forward", systemImage: "chevron.right") { navigation.history.goForward() }
                            .disabled(!navigation.history.canGoForward)
                            .help("Forward")
                            .accessibilityIdentifier("helm.settings.forward")
                    }
                }
        }
        .frame(minWidth: 760, minHeight: 480)
        .tint(Theme.accent)
    }

    /// The launcher's row fills: `selection10` on the shown page and `selection5` under the pointer, never the
    /// accent color.
    private func rows(_ pages: [SettingsPage]) -> some View {
        VStack(spacing: 2) {
            ForEach(pages, id: \.self) { page in
                SidebarRow(page: page, isSelected: page == navigation.history.current, colorScheme: colorScheme) {
                    navigation.history.show(page)
                }
            }
        }
    }
}

private struct SidebarRow: View {
    let page: SettingsPage
    let isSelected: Bool
    let colorScheme: ColorScheme
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(nsImage: page.icon.image(in: colorScheme))
                Text(page.title).font(.settingsBody)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(Fill(isSelected: isSelected, isHovered: isHovered))
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("helm.settings.page.\(page.rawValue)")
    }

    /// A held row takes one step more than it shows: `selection10` over a row, `selection15` over the shown page.
    private struct Fill: ButtonStyle {
        let isSelected: Bool
        let isHovered: Bool

        func makeBody(configuration: Configuration) -> some View {
            let color = switch (configuration.isPressed, isSelected) {
            case (true, true): Tokens.selection15
            case (true, false), (false, true): Tokens.selection10
            case (false, false): isHovered ? Tokens.selection5 : .clear
            }
            return configuration.label.background(
                Color(nsColor: color), in: RoundedRectangle(cornerRadius: Tokens.rowRadius, style: .continuous)
            )
        }
    }
}
