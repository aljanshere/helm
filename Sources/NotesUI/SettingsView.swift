import KeyboardShortcuts
import NotesCore
import SwiftUI

public extension KeyboardShortcuts.Name {
    static let toggleNotes = Self("toggleNotes", initial: .init(.n, modifiers: [.option]))
}

public extension Notification.Name {
    /// ⌘,, "Open Notes Settings", or the status item's "Settings…": `NotesView` shows the sheet.
    static let settingsOpen = Notification.Name("settings:open")
}

/// SettingsView.tsx (NotesSettingsView rows plus the clone's Toggle Hotkey row), as a sheet on the notes window.
struct SettingsView: View {
    @Bindable var settings: NotesCore.Settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let escapeLosesFocus = Binding(
            get: { settings.escapeBehavior == .losesFocus },
            set: { settings.escapeBehavior = $0 ? .losesFocus : .closesWindow }
        )
        Form {
            row(
                "Show Notes Toggle Button in Menu Bar",
                "Display a button in the menu bar to quickly toggle the Notes window."
            ) {
                Toggle("", isOn: $settings.showMenuBarToggle).toggleStyle(.switch).labelsHidden()
            }
            row(
                "Escape Key Loses Focus",
                "When enabled, pressing Escape in Notes makes the window lose focus instead of closing it."
            ) {
                Toggle("", isOn: escapeLosesFocus).toggleStyle(.switch).labelsHidden()
            }
            row("Zoom", "Adjust the zoom level in the Notes content.") {
                HStack(spacing: 6) {
                    Button {
                        settings.zoom = Zoom.default
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Reset to Default")
                    .disabled(settings.zoom == Zoom.default)
                    Text("\(Int((settings.zoom * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(minWidth: 32)
                }
            }
            row("Toggle Hotkey", "Shortcut that shows and hides the Notes window. Press Enter to apply.") {
                KeyboardShortcuts.Recorder(for: .toggleNotes)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onExitCommand { dismiss() }
    }

    private func row(
        _ title: String, _ description: String, @ViewBuilder control: () -> some View
    ) -> some View {
        LabeledContent {
            control()
        } label: {
            Text(title)
            Text(description)
        }
    }
}
