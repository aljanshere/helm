import NotesCore
import SwiftUI

/// The notes window's controls, shown while the pointer is over the window.
enum NotesChrome {
    /// Each control is a 32-point square or circle, inset 14 points from the window's edges.
    static let size: CGFloat = 32
    static let inset: CGFloat = 14
    /// Fade in and out with the pointer; `NotesView` skips it under Reduce Motion.
    static let fade = Animation.easeOut(duration: 0.12)
    /// The hover and pressed fill: a circle the size of the on fill, inside the 32-point round button.
    static let chip = FormatButtonStyle(inset: 2, shape: AnyShape(Circle()))

    /// An on button's fill: the accent at 39 % over a lighter (dark mode) or darker (light mode) base, which matches
    /// the measured reference colour over the glass in both appearances.
    private static var onFill: some View {
        ZStack {
            Circle().fill(Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? .white.withAlphaComponent(0.27) : .black.withAlphaComponent(0.16)
            }))
            Circle().fill(Theme.accent.opacity(0.39))
        }
    }

    /// A borderless 32-point button with an SF Symbol, filled with the accent colour when `isOn`.
    static func button(
        _ icon: String, _ help: String, isOn: Bool = false, action: @escaping () -> Void
    ) -> some View {
        button(Image(systemName: icon).font(.system(size: 14)), help, isOn: isOn, action: action)
    }

    static func button(
        _ label: some View, _ help: String, isOn: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            label
                .foregroundStyle(isOn ? Color.white : Theme.foreground.opacity(0.85))
                .frame(width: size - 4, height: size - 4)
                .background { if isOn { onFill } }
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(chip)
        .focusable(false)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// The close button at the top left; actions (⌘K), Browse Notes (⌘P) and New Note (⌘N) at the top right.
struct TopChrome: View {
    let onAction: (String) -> Void
    let onOpenPanel: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            NotesChrome.button("xmark", "Close") { onAction("close-window") }
                .glassEffect(.regular.interactive(), in: .circle)
            Spacer()
            HStack(spacing: 0) {
                NotesChrome.button("command", "Actions \(Shortcut.toggleActionPanel.displayString)") {
                    onOpenPanel("root")
                }
                NotesChrome.button("square.on.square", "Browse Notes \(Shortcut.browse.displayString)") {
                    onOpenPanel("browse")
                }
                NotesChrome.button("plus", "New Note \(Shortcut.new.displayString)") { onAction("new") }
            }
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(NotesChrome.inset)
    }
}
