import SwiftUI

struct HyperKeyPage: View {
    /// Returns whether the Hyper key turned on, which needs Accessibility.
    let setEnabled: (_ isOn: Bool, _ includeShift: Bool) -> Bool
    @State var isEnabled: Bool
    @State var includeShift: Bool
    @State private var needsAccessibility = false

    var body: some View {
        Form {
            Toggle(isOn: $isEnabled) {
                Text("Hyper Key")
                Text(includeShift ? "Hold Caps Lock to press ⌃⌥⇧⌘" : "Hold Caps Lock to press ⌃⌥⌘")
            }
            .accessibilityIdentifier("helm.settings.hyperKey")
            Toggle("Include Shift", isOn: $includeShift)
                .accessibilityIdentifier("helm.settings.hyperKey.includeShift")
            if needsAccessibility {
                LabeledContent("Helm needs Accessibility access") {
                    Button("Open System Settings") { PermissionCenter.openSettings(for: .accessibility) }
                }
                .accessibilityIdentifier("helm.settings.hyperKey.permission")
            }
        }
        .formStyle(.grouped)
        .frame(width: 700)
        .fixedSize()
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
