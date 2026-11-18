import AppKit
import SwiftUI

/// FindReplaceBar.tsx: the find row (replace toggle, field, counter, previous/next, close) and the replace row.
struct FindReplaceBar: View {
    let find: FindController

    var body: some View {
        let hasMatches = !find.matches.isEmpty
        let canReplace = !find.term.isEmpty && hasMatches
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                iconButton("chevron.right", "Toggle Replace") { find.isReplaceOpen.toggle() }
                    .rotationEffect(.degrees(find.isReplaceOpen ? 90 : 0))
                BarField(
                    placeholder: "Find", text: find.term, onChange: find.update, onCommand: findCommand,
                    onMake: { field in
                        field.focusesOnAppear = true
                        find.findField = field
                    }
                )
                Text(find.counter)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize()
                iconButton("arrow.left.circle.fill", "Previous Match", action: find.previous).disabled(!hasMatches)
                iconButton("arrow.right.circle.fill", "Next Match", action: find.next).disabled(!hasMatches)
                Divider().frame(height: 14)
                iconButton("xmark.circle.fill", "Close find", action: find.close)
            }
            if find.isReplaceOpen {
                Divider()
                HStack(spacing: 8) {
                    BarField(
                        placeholder: "Replace", text: find.replacement, onChange: { find.replacement = $0 },
                        onCommand: replaceCommand, onMake: { find.replaceField = $0 }
                    )
                    .padding(.leading, 26)
                    iconButton("arrow.left.arrow.right", "Replace", action: find.replaceCurrent).disabled(!canReplace)
                    iconButton("arrow.triangle.2.circlepath", "Replace All", action: find.replaceAll)
                        .disabled(!canReplace)
                }
            }
        }
        .padding(8)
        .frame(width: 340)
        .glassEffect(in: .rect(cornerRadius: 12))
    }

    /// Enter next, ⇧Enter previous, ↓ opens the replace row, Esc closes.
    private func findCommand(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true { find.previous() } else { find.next() }
        case #selector(NSResponder.moveDown(_:)): find.isReplaceOpen = true
        case #selector(NSResponder.cancelOperation(_:)): find.close()
        default: return false
        }
        return true
    }

    /// Enter replaces the active match, Esc closes.
    private func replaceCommand(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): find.replaceCurrent()
        case #selector(NSResponder.cancelOperation(_:)): find.close()
        default: return false
        }
        return true
    }

    private func iconButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.secondary)
        .focusable(false)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// An AppKit field: its field editor tells the keymap the bar has focus, and Enter/⇧Enter/↓/Esc arrive as
/// commands the bar consumes before the editor or the window sees them.
private struct BarField: NSViewRepresentable {
    let placeholder: String
    let text: String
    let onChange: (String) -> Void
    /// A field-editor command; true when handled.
    let onCommand: (Selector) -> Bool
    let onMake: (Field) -> Void

    final class Field: NSTextField {
        /// The find field takes focus, its text selected, when the bar appears (FindReplaceBar.tsx `focusInput`).
        var focusesOnAppear = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard focusesOnAppear, window != nil else { return }
            Task { [weak self] in self?.selectText(nil) }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> Field {
        let field = Field(string: text)
        field.placeholderString = placeholder
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        onMake(field)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: BarField

        init(parent: BarField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.onChange(field.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            parent.onCommand(selector)
        }
    }
}
