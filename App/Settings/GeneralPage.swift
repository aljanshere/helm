import HelmCore
import os
import ServiceManagement
import SwiftUI

struct GeneralPage: View {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "settings")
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
        Form {
            FieldRow(title: "Helm Hotkey") {
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 6) {
                        HotkeyRecorderView(saved: hotkey, onSave: save) { refusal = $0 }
                            .fixedSize()
                        Button("Reset Hotkey", systemImage: "arrow.counterclockwise") {
                            _ = save(Self.defaultHotkey)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Reset to \(Self.defaultHotkey?.description ?? "none")")
                        .disabled(hotkey == Self.defaultHotkey)
                        .accessibilityIdentifier("helm.settings.hotkey.reset")
                    }
                    // The Form aligns rows on text baselines and the AppKit recorder has none, so it centers on
                    // the label's capitals instead of hanging from its baseline.
                    .alignmentGuide(.firstTextBaseline) { dimensions in
                        dimensions[VerticalAlignment.center]
                            + NSFont.systemFont(ofSize: NSFont.systemFontSize).capHeight / 2
                    }
                    HotkeyRefusalText(text: refusal, id: "helm.settings.hotkey.message")
                }
            }
            Toggle("Launch at Login", isOn: $launchAtLogin)
                .accessibilityIdentifier("helm.settings.launchAtLogin")
            Toggle("Show Menu Bar Icon", isOn: $showMenuBarIcon)
                .accessibilityIdentifier("helm.settings.showMenuBarIcon")
            LabeledContent("Pop to Root Search") {
                PickerField(
                    options: SettingKey<Int>.popToRootTimeoutChoices.map { seconds in
                        (seconds, Self.timeoutLabels[seconds] ?? "\(seconds) seconds")
                    },
                    selection: $popToRootTimeout, identifier: "helm.settings.popToRootTimeout"
                )
            }
            LabeledContent("Window Mode") {
                PickerField(
                    options: [(WindowMode.default, "Default"), (WindowMode.compact, "Compact")],
                    selection: $windowMode, identifier: "helm.settings.windowMode"
                )
            }
            Toggle("Show Favorites in Compact Mode", isOn: $showFavoritesInCompactMode)
                .disabled(windowMode != .compact)
                .accessibilityIdentifier("helm.settings.showFavoritesInCompactMode")
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
        .onChange(of: launchAtLogin) { _, isOn in setLaunchAtLogin(isOn) }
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

    /// The user can change the login item in System Settings, so the switch shows the status macOS reports.
    private func setLaunchAtLogin(_ isOn: Bool) {
        let service = SMAppService.mainApp
        guard isOn != (service.status == .enabled) else { return }
        do {
            if isOn {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            Self.log.error("login_item \(isOn ? "register" : "unregister", privacy: .public) failed: \(error)")
        }
        Self.log.notice("login_item status=\(Self.name(of: service.status), privacy: .public)")
        launchAtLogin = service.status == .enabled
    }

    private static func name(of status: SMAppService.Status) -> String {
        switch status {
        case .enabled: "enabled"
        case .notRegistered: "notRegistered"
        case .requiresApproval: "requiresApproval"
        case .notFound: "notFound"
        @unknown default: "unknown"
        }
    }
}
