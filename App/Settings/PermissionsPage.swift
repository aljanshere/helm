import AppKit
import SwiftUI

/// The status is read again whenever Helm becomes active, such as on the way back from System Settings.
struct PermissionsPage: View {
    @State private var isAccessibilityGranted = PermissionCenter.isGranted(.accessibility)

    var body: some View {
        Form {
            LabeledContent {
                HStack {
                    Text(isAccessibilityGranted ? "Granted" : "Not Granted")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("helm.settings.permission.accessibility")
                    if !isAccessibilityGranted {
                        Button("Open System Settings") { PermissionCenter.openSettings(for: .accessibility) }
                    }
                }
            } label: {
                Text(Permission.accessibility.title)
                Text("Window Management")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .fixedSize()
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        isAccessibilityGranted = PermissionCenter.isGranted(.accessibility)
    }
}
