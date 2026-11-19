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
        Form {
            Picker("Keep History For", selection: $retentionDays) {
                ForEach(ClipboardRetention.choices, id: \.self) { days in
                    Text(ClipboardRetention.title(days: days)).tag(days)
                }
            }
            .accessibilityIdentifier("helm.settings.clipboard.retention")
            Toggle("Skip Copies That Look Like Secrets", isOn: $skipSecrets)
                .accessibilityIdentifier("helm.settings.clipboard.skipSecrets")
            Section("Ignored Applications") {
                ForEach(ignoredApps, id: \.self) { bundleID in
                    LabeledContent(Self.appName(bundleID)) {
                        Button("Remove") { ignoredApps.removeAll { $0 == bundleID } }
                            .accessibilityIdentifier("helm.settings.clipboard.remove.\(bundleID)")
                    }
                }
                Button("Add Application…", action: addApp)
                    .accessibilityIdentifier("helm.settings.clipboard.addApp")
            }
            LabeledContent("Pasteboard Access", value: Self.accessBehavior)
                .accessibilityIdentifier("helm.settings.clipboard.access")
        }
        .formStyle(.grouped)
        .frame(width: 800)
        .fixedSize()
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
