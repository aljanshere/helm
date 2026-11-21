import HelmCore
import SwiftUI

struct GeneralPage: View {
    private static let timeoutLabels = [
        0: "Immediately", 5: "5 seconds", 15: "15 seconds", 30: "30 seconds", 60: "1 minute", 90: "90 seconds",
        120: "2 minutes", 180: "3 minutes"
    ]

    private static let defaultHotkey = SettingKey<KeyCombo?>.launcherHotkey.defaultValue

    let setHotkey: (KeyCombo?) -> String?
    let setShowMenuBarIcon: (Bool) -> Void
    let setPopToRootTimeout: (Int) -> Void
    let setWindowMode: (WindowMode) -> Void
    let setShowFavoritesInCompactMode: (Bool) -> Void
    @State var hotkey: KeyCombo?
    @State var showMenuBarIcon: Bool
    @State var popToRootTimeout: Int
    @State var windowMode: WindowMode
    @State var showFavoritesInCompactMode: Bool
    @State private var launchAtLogin = false
    @State private var refusal: String?

    var body: some View {
        SettingsForm {
            SettingsCard {
                SettingsToggleRow(
                    title: "Launch at Login", isOn: $launchAtLogin, identifier: "helm.settings.launchAtLogin"
                )
                SettingsToggleRow(
                    title: "Show Menu Bar Icon", isOn: $showMenuBarIcon, identifier: "helm.settings.showMenuBarIcon"
                )
                SettingsRow(title: "Helm Hotkey") {
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 8) {
                            HotkeyRecorderView(
                                saved: hotkey, height: Tokens.compactFieldHeight, isFilled: true, onSave: save
                            ) { refusal = $0 }
                            .fixedSize()
                            Button("Reset Hotkey", systemImage: "arrow.counterclockwise") {
                                _ = save(Self.defaultHotkey)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(SettingsButtonStyle(isIconOnly: true))
                            .help("Reset to \(Self.defaultHotkey?.description ?? "none")")
                            .disabled(hotkey == Self.defaultHotkey)
                            .accessibilityIdentifier("helm.settings.hotkey.reset")
                        }
                        HotkeyRefusalText(text: refusal, id: "helm.settings.hotkey.message")
                    }
                    // The pill, not the pill and the refusal under it, centers on the title's line.
                    .alignmentGuide(VerticalAlignment.center) { $0[.top] + Tokens.compactFieldHeight / 2 }
                }
            }
            SettingsCard {
                SettingsRow(
                    title: "Pop to Root Search",
                    subtitle: "How long after the window closes Helm goes back to root search."
                ) {
                    PickerField(
                        options: SettingKey<Int>.popToRootTimeoutChoices.map { seconds in
                            (seconds, Self.timeoutLabels[seconds] ?? "\(seconds) seconds")
                        },
                        selection: $popToRootTimeout, identifier: "helm.settings.popToRootTimeout"
                    )
                }
            }
            SettingsCard(title: "Window Mode") {
                SettingsRow(title: "Window Mode") {
                    PickerField(
                        options: [(WindowMode.default, "Default"), (WindowMode.compact, "Compact")],
                        selection: $windowMode, identifier: "helm.settings.windowMode"
                    )
                }
                SettingsToggleRow(
                    title: "Show Favorites in Compact Mode", isOn: $showFavoritesInCompactMode,
                    identifier: "helm.settings.showFavoritesInCompactMode"
                )
                .disabled(windowMode != .compact)
            }
        }
        .onAppear { launchAtLogin = LoginItem.isEnabled }
        .onChange(of: launchAtLogin) { _, isOn in launchAtLogin = LoginItem.set(isOn) }
        .onChange(of: showMenuBarIcon) { _, isOn in setShowMenuBarIcon(isOn) }
        .onChange(of: popToRootTimeout) { _, seconds in setPopToRootTimeout(seconds) }
        .onChange(of: windowMode) { _, mode in setWindowMode(mode) }
        .onChange(of: showFavoritesInCompactMode) { _, isOn in setShowFavoritesInCompactMode(isOn) }
    }

    /// Returns false when the keys were refused, and shows why under the recorder.
    private func save(_ combo: KeyCombo?) -> Bool {
        refusal = setHotkey(combo)
        if refusal == nil { hotkey = combo }
        return refusal == nil
    }

}
