import AppKit
import HelmCore
import SwiftUI
import UniformTypeIdentifiers

struct MouseScrollingPage: View {
    /// Returns what was applied: mouse scrolling stays off without Accessibility.
    let apply: (ScrollSettings) -> ScrollSettings
    @State var settings: ScrollSettings
    @State private var needsAccessibility = !PermissionCenter.isGranted(.accessibility)

    private static let keyChoices: [(value: Modifiers?, title: String)] = [
        (.ctrl, "Control"), (.opt, "Option"), (.shift, "Shift"), (.cmd, "Command"), (nil, "None")
    ]

    var body: some View {
        Form {
            Toggle(isOn: $settings.isEnabled) {
                Text("Mouse Scrolling")
                Text("Smooth and reverse a mouse wheel. Trackpads pass untouched.")
            }
            .accessibilityIdentifier("helm.settings.mouseScrolling")
            if needsAccessibility {
                LabeledContent("Helm needs Accessibility access") {
                    Button("Open System Settings") { PermissionCenter.openSettings(for: .accessibility) }
                        .buttonStyle(SettingsButtonStyle())
                }
                .accessibilityIdentifier("helm.settings.mouseScrolling.permission")
            }
            ScrollProfileSection(profile: $settings.profile, identifier: "helm.settings.mouseScrolling")
            Section("Modifier Keys") {
                keyPicker("Speed Up", \.speedUp, "speedUp")
                keyPicker("No Smoothing", \.noSmoothing, "noSmoothing")
                keyPicker("Scroll Horizontally", \.horizontal, "horizontal")
            }
            Section("Applications") {
                ForEach($settings.apps, id: \.bundleID) { $rule in
                    DisclosureGroup(Self.appName(rule.bundleID)) {
                        ScrollProfileSection(
                            profile: $rule.profile, identifier: "helm.settings.mouseScrolling.app.\(rule.bundleID)"
                        )
                        Button("Remove") { settings.apps.removeAll { $0.bundleID == rule.bundleID } }
                            .buttonStyle(SettingsButtonStyle())
                            .accessibilityIdentifier("helm.settings.mouseScrolling.remove.\(rule.bundleID)")
                    }
                }
                Button("Add Application…", action: addApp)
                    .buttonStyle(SettingsButtonStyle())
                    .accessibilityIdentifier("helm.settings.mouseScrolling.addApp")
            }
        }
        .formStyle(.grouped)
        .onChange(of: settings) { _, next in
            let applied = apply(next)
            if next.isEnabled { needsAccessibility = !applied.isEnabled }
            if applied != next { settings = applied }
        }
    }

    private func keyPicker(
        _ title: String, _ key: WritableKeyPath<ScrollKeys, Modifiers?>, _ name: String
    ) -> some View {
        LabeledContent(title) {
            PickerField(
                options: Self.keyChoices, selection: $settings.keys[dynamicMember: key],
                identifier: "helm.settings.mouseScrolling.key.\(name)"
            )
        }
    }

    /// A new app starts from the global profile, so its rule changes only what the user then changes.
    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let bundleID = Bundle(url: url)?.bundleIdentifier,
              !settings.apps.contains(where: { $0.bundleID == bundleID }) else { return }
        settings.apps.append(AppScrollRule(bundleID: bundleID, profile: settings.profile))
    }

    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

/// Smoothing and reverse per wheel and the three tuning sliders, for the global profile or one app's.
private struct ScrollProfileSection: View {
    @Binding var profile: ScrollProfile
    let identifier: String

    var body: some View {
        Section {
            Toggle("Smooth Vertical Scrolling", isOn: $profile.smooth.vertical)
                .accessibilityIdentifier("\(identifier).smooth.vertical")
            Toggle("Smooth Horizontal Scrolling", isOn: $profile.smooth.horizontal)
                .accessibilityIdentifier("\(identifier).smooth.horizontal")
            Toggle("Reverse Vertical Scrolling", isOn: $profile.reverse.vertical)
                .accessibilityIdentifier("\(identifier).reverse.vertical")
            Toggle("Reverse Horizontal Scrolling", isOn: $profile.reverse.horizontal)
                .accessibilityIdentifier("\(identifier).reverse.horizontal")
            slider("Step", $profile.tuning.step, ScrollTuning.stepRange, "\(Int(profile.tuning.step)) pt", "step")
            slider(
                "Speed", $profile.tuning.speed, ScrollTuning.speedRange,
                profile.tuning.speed.formatted(.number.precision(.fractionLength(1))) + "×", "speed"
            )
            slider(
                "Duration", $profile.tuning.duration, ScrollTuning.durationRange,
                "\(Int((profile.tuning.duration * 1000).rounded())) ms", "duration"
            )
        }
    }

    private func slider(
        _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ shown: String, _ name: String
    ) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range).frame(width: 200)
                Text(shown).monospacedDigit().frame(width: 56, alignment: .trailing)
            }
        }
        .accessibilityIdentifier("\(identifier).\(name)")
    }
}
