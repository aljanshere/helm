import AppKit
import SwiftUI

/// Expansion needs Input Monitoring for the listen-only tap and Accessibility to post keys. The page reads both
/// again whenever Helm becomes active, such as on the way back from System Settings, and starts the tap then.
struct SnippetsPage: View {
    /// Returns whether expansion runs.
    let setEnabled: (Bool) -> Bool
    @State var isEnabled: Bool
    @State private var missing: [Permission] = []

    var body: some View {
        SettingsForm(header: .snippets) {
            SettingsCard {
                SettingsToggleRow(
                    title: "Expand Keywords",
                    subtitle: "Typing a snippet’s keyword in any app replaces it with the snippet",
                    isOn: $isEnabled, identifier: "helm.settings.snippets.expand"
                )
                ForEach(missing, id: \.title) { permission in
                    SettingsRow(title: "Helm needs \(permission.title) access") {
                        Button("Open System Settings") { PermissionCenter.openSettings(for: permission) }
                            .buttonStyle(SettingsButtonStyle())
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("helm.settings.snippets.missing.\(permission.title)")
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: isEnabled) { _, isOn in
            if isOn, !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
            refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        _ = setEnabled(isEnabled)
        let needed: [Permission] = isEnabled ? [.inputMonitoring, .accessibility] : []
        missing = needed.filter { !PermissionCenter.isGranted($0) }
    }
}
