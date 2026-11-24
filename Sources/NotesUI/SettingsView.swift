import NotesCore
import SwiftUI

/// SettingsView.tsx (NotesSettingsView rows), as a view of the action panel over the notes window.
struct SettingsView: View {
    @Bindable var settings: NotesCore.Settings
    /// The close button and Esc: the panel hides and the note takes the keyboard back.
    let onClose: () -> Void
    let onHeightChange: (CGFloat) -> Void

    var body: some View {
        let escapeLosesFocus = Binding(
            get: { settings.escapeBehavior == .losesFocus },
            set: { settings.escapeBehavior = $0 ? .losesFocus : .closesWindow }
        )
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Settings").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(.rect)
                }
                .buttonStyle(FormatButtonStyle())
                .keyboardShortcut(.cancelAction)
                .help("Close")
                .accessibilityLabel("Close")
            }
            row(
                "Escape Key Loses Focus",
                "When enabled, pressing Escape in Notes makes the window lose focus instead of closing it."
            ) {
                Toggle("", isOn: escapeLosesFocus).toggleStyle(.switch).labelsHidden().tint(Theme.accent)
            }
            row("Zoom", "Adjust the zoom level in the Notes content.") {
                HStack(spacing: 6) {
                    Button {
                        settings.zoom = Zoom.default
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 22, height: 22)
                            .contentShape(.rect)
                    }
                    .buttonStyle(FormatButtonStyle())
                    .help("Reset to Default")
                    .disabled(settings.zoom == Zoom.default)
                    Text("\(Int((settings.zoom * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(minWidth: 32)
                }
            }
        }
        .padding(16)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self, of: \.size.height, action: onHeightChange)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(
        _ title: String, _ description: String, @ViewBuilder control: () -> some View
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(description).font(.system(size: 11)).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
    }
}
