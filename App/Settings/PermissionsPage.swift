import AppKit
import SwiftUI

/// The status is read again whenever Helm becomes active, such as on the way back from System Settings.
struct PermissionsPage: View {
    @State private var isAccessibilityGranted = PermissionCenter.isGranted(.accessibility)

    var body: some View {
        SettingsForm {
            SettingsCard {
                SettingsRow(title: Permission.accessibility.title, subtitle: "Window Management") {
                    HStack(spacing: 8) {
                        Text(isAccessibilityGranted ? "Granted" : "Not Granted")
                            .font(.settingsBody)
                            .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                            .accessibilityIdentifier("helm.settings.permission.accessibility")
                        if !isAccessibilityGranted {
                            Button("Open System Settings") { PermissionCenter.openSettings(for: .accessibility) }
                                .buttonStyle(SettingsButtonStyle())
                        }
                    }
                }
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        isAccessibilityGranted = PermissionCenter.isGranted(.accessibility)
    }
}
