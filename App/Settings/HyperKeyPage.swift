import SwiftUI

struct HyperKeyPage: View {
    /// Returns whether the Hyper key turned on, which needs Accessibility.
    let setEnabled: (_ isOn: Bool, _ includeShift: Bool) -> Bool
    @State var isEnabled: Bool
    @State var includeShift: Bool
    @State private var needsAccessibility = false

    var body: some View {
        SettingsForm {
            SettingsCard {
                SettingsToggleRow(
                    title: "Hyper Key",
                    subtitle: includeShift ? "Hold Caps Lock to press ⌃⌥⇧⌘" : "Hold Caps Lock to press ⌃⌥⌘",
                    isOn: $isEnabled, identifier: "helm.settings.hyperKey"
                )
                SettingsToggleRow(
                    title: "Include Shift (⇧)", isOn: $includeShift,
                    identifier: "helm.settings.hyperKey.includeShift"
                )
                if needsAccessibility {
                    SettingsRow(title: "Helm needs Accessibility access") {
                        Button("Open System Settings") { PermissionCenter.openSettings(for: .accessibility) }
                            .buttonStyle(SettingsButtonStyle())
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("helm.settings.hyperKey.permission")
                }
            }
        }
        .onChange(of: isEnabled) { _, isOn in apply(isOn) }
        .onChange(of: includeShift) { _, _ in apply(isEnabled) }
    }

    /// A refused switch flips back to off, which runs this again with false, so only a request to turn on
    /// changes the note.
    private func apply(_ isOn: Bool) {
        let turnedOn = setEnabled(isOn, includeShift)
        if isOn { needsAccessibility = !turnedOn }
        isEnabled = turnedOn
    }
}
