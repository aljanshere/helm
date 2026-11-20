import AppKit
import HelmCore
import SwiftUI

@MainActor
@Observable
final class SettingsNavigation {
    var history = SettingsHistory()
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void
    private let navigation = SettingsNavigation()

    /// `page` builds a page's view from the saved settings each time the sidebar shows it, so a page never shows
    /// values from an earlier visit.
    init(page: @escaping (SettingsPage) -> AnyView, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1010, height: 640),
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
        window.setContentSize(NSSize(width: 1010, height: 640))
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

/// A sidebar of pages with a search field, Helm's own pages first, then one page per feature.
private struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation
    let page: (SettingsPage) -> AnyView
    @State private var search = ""

    private var selection: Binding<SettingsPage?> {
        Binding(get: { navigation.history.current }, set: { page in
            if let page { navigation.history.show(page) }
        })
    }

    var body: some View {
        NavigationSplitView {
            let pages = SettingsPage.matching(search)
            List(selection: selection) {
                Section { rows(pages.filter { !$0.isFeature }) }
                Section { rows(pages.filter(\.isFeature)) }
            }
            .overlay {
                if pages.isEmpty { ContentUnavailableView.search }
            }
            // Set on the list alone, because an identifier on the column would also replace the search field's.
            .accessibilityIdentifier("helm.settings.sidebar")
            .safeAreaInset(edge: .top) {
                TextField("Search settings...", text: $search)
                    .textFieldStyle(FieldBoxStyle(isSearch: true))
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("helm.settings.search")
            }
            .navigationSplitViewColumnWidth(232)
        } detail: {
            page(navigation.history.current)
                .id(navigation.history.current)
                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
                        Button("Back", systemImage: "chevron.left") { navigation.history.goBack() }
                            .disabled(!navigation.history.canGoBack)
                            .accessibilityIdentifier("helm.settings.back")
                        Button("Forward", systemImage: "chevron.right") { navigation.history.goForward() }
                            .disabled(!navigation.history.canGoForward)
                            .accessibilityIdentifier("helm.settings.forward")
                    }
                }
        }
        .frame(minWidth: 860, minHeight: 480)
    }

    private func rows(_ pages: [SettingsPage]) -> some View {
        ForEach(pages, id: \.self) { page in
            Label {
                Text(page.title)
            } icon: {
                Image(systemName: page.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color(white: 0.32), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .frame(minHeight: 32)
            .accessibilityIdentifier("helm.settings.page.\(page.rawValue)")
        }
    }
}
