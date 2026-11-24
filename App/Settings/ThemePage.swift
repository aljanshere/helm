import AppKit
import HelmCore
import NotesUI
import SwiftUI

/// One look for every Helm window: a change shows at once in the launcher and the notes window, open or not.
struct ThemePage: View {
    let setGlass: (ThemeGlass) -> Void
    let setAppearance: (ThemeAppearance) -> Void
    let setAccent: (ThemeAccent) -> Void
    @State var glass: ThemeGlass
    @State var appearance: ThemeAppearance
    @State var accent: ThemeAccent

    var body: some View {
        SettingsForm {
            SettingsCard {
                SettingsRow(title: "Appearance", subtitle: "System follows macOS.") {
                    PickerField(
                        options: [(.system, "System"), (.light, "Light"), (.dark, "Dark")],
                        selection: $appearance, identifier: "helm.settings.themeAppearance"
                    )
                }
                SettingsRow(title: "Glass", subtitle: "Clear shows more of the desktop behind the window.") {
                    PickerField(
                        options: [(.clear, "Clear"), (.dark, "Dark")],
                        selection: $glass, identifier: "helm.settings.themeGlass"
                    )
                }
                SettingsRow(title: "Accent Color", subtitle: "Text selection, Notes caret, switches, on buttons.") {
                    PickerField(
                        options: ThemeAccent.allCases.map { ($0, $0.rawValue.capitalized) },
                        selection: $accent, identifier: "helm.settings.themeAccent"
                    )
                }
            }
        }
        .onChange(of: glass) { _, glass in setGlass(glass) }
        .onChange(of: appearance) { _, appearance in setAppearance(appearance) }
        .onChange(of: accent) { _, accent in setAccent(accent) }
    }
}

extension AppDelegate {
    func makeThemePage(_ settings: SettingsStore) -> ThemePage {
        ThemePage(
            setGlass: { [unowned self] in save($0, for: .themeGlass); applyTheme(settings) },
            setAppearance: { [unowned self] in save($0, for: .themeAppearance); applyTheme(settings) },
            setAccent: { [unowned self] in save($0, for: .themeAccent); applyTheme(settings) },
            glass: settings.value(.themeGlass), appearance: settings.value(.themeAppearance),
            accent: settings.value(.themeAccent)
        )
    }

    /// The fonts and the saved theme, before any window is built.
    func setUpLook(_ settings: SettingsStore) {
        do {
            try Tokens.registerFonts()
        } catch {
            exitWithFault("font registration failed: \(error, privacy: .public)")
        }
        applyTheme(settings)
    }

    /// Puts the saved theme on every Helm window: the ones showing now, and the ones built later.
    func applyTheme(_ settings: SettingsStore) {
        GlassSurface.glass = settings.value(.themeGlass)
        Accent.shared.color = settings.value(.themeAccent).color
        NSApp.appearance = settings.value(.themeAppearance).appKit
        for window in NSApp.windows {
            (window as? any GlassWindow)?.showGlass()
            (window as? AIChatWindow)?.showGlass()
            window.contentView.map(Self.showTheme(in:))
        }
        appLog.notice("""
            theme glass=\(GlassSurface.glass.rawValue, privacy: .public) \
            appearance=\(settings.value(.themeAppearance).rawValue, privacy: .public) \
            accent=\(settings.value(.themeAccent).rawValue, privacy: .public)
            """)
    }

    /// The selection color is set on each text view and the glass on each surface, so a change has to reach every one.
    private static func showTheme(in view: NSView) {
        if let text = view as? NSTextView { Theme.applySelectionAccent(to: text) }
        (view as? ThemeSurface)?.showGlass()
        view.subviews.forEach(showTheme)
    }
}

private extension ThemeAccent {
    var color: NSColor? {
        switch self {
        case .system: nil
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .pink: .systemPink
        case .orange: .systemOrange
        case .green: .systemGreen
        case .graphite: .systemGray
        }
    }
}

private extension ThemeAppearance {
    var appKit: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
