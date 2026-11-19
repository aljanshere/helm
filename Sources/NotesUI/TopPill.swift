import NotesCore
import SwiftUI

/// The glass pill at the notes window's top right: actions (⌘K), Browse Notes (⌘P) and New Note (⌘N).
struct TopPill: View {
    let onAction: (String) -> Void
    let onOpenPanel: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("command", "Actions", .toggleActionPanel) { onOpenPanel("root") }
            button("rectangle.on.rectangle", "Browse Notes", .browse) { onOpenPanel("browse") }
            button("plus", "New Note", .new) { onAction("new") }
        }
        .padding(.horizontal, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding([.top, .trailing], 8)
    }

    private func button(
        _ icon: String, _ label: String, _ shortcut: Shortcut, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(width: 28, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help("\(label) \(shortcut.displayString)")
        .accessibilityLabel(label)
    }
}
