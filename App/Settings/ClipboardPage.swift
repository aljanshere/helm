import AppKit
import HelmCore
import SwiftUI
import UniformTypeIdentifiers

struct ClipboardPage: View {
    let setRetentionDays: (Int) -> Void
    let setIgnoredApps: ([String]) -> Void
    let setSkipSecrets: (Bool) -> Void
    @State var retentionDays: Int
    @State var ignoredApps: [String]
    @State var skipSecrets: Bool

    var body: some View {
        SettingsForm(header: .clipboard) {
            SettingsCard {
                SettingsRow(title: "Keep History For") {
                    PickerField(
                        options: ClipboardRetention.choices.map { ($0, ClipboardRetention.title(days: $0)) },
                        selection: $retentionDays, identifier: "helm.settings.clipboard.retention"
                    )
                }
                SettingsToggleRow(
                    title: "Skip Copies That Look Like Secrets", isOn: $skipSecrets,
                    identifier: "helm.settings.clipboard.skipSecrets"
                )
            }
            SettingsCard {
                SettingsRow(title: "Ignored Applications", subtitle: "Helm does not save copies made in these apps.") {
                    Button("Add Application…", systemImage: "plus", action: addApp)
                        .labelStyle(.iconOnly)
                        .buttonStyle(SettingsButtonStyle(isIconOnly: true))
                        .help("Add Application…")
                        .accessibilityIdentifier("helm.settings.clipboard.addApp")
                }
                ForEach(ignoredApps, id: \.self) { bundleID in
                    SettingsRow(title: Self.appName(bundleID)) {
                        Button("Remove") { ignoredApps.removeAll { $0 == bundleID } }
                            .buttonStyle(SettingsButtonStyle())
                            .accessibilityIdentifier("helm.settings.clipboard.remove.\(bundleID)")
                    }
                }
            }
            SettingsCard {
                SettingsRow(title: "Pasteboard Access") {
                    Text(Self.accessBehavior)
                        .font(.settingsBody)
                        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("helm.settings.clipboard.access")
                }
            }
        }
        .onChange(of: retentionDays) { _, days in setRetentionDays(days) }
        .onChange(of: ignoredApps) { _, apps in setIgnoredApps(apps) }
        .onChange(of: skipSecrets) { _, skip in setSkipSecrets(skip) }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let bundleID = Bundle(url: url)?.bundleIdentifier,
              !ignoredApps.contains(bundleID) else { return }
        ignoredApps.append(bundleID)
    }

    /// What macOS does when Helm reads the pasteboard without a paste from the user.
    static var accessBehavior: String {
        switch NSPasteboard.general.accessBehavior {
        case .alwaysAllow: "Always allowed"
        case .ask: "macOS asks first. Allow Helm in System Settings, Privacy & Security."
        case .alwaysDeny: "Denied. Allow Helm in System Settings, Privacy & Security."
        case .default: "System default"
        @unknown default: "Unknown"
        }
    }

    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
