import SwiftUI

/// A plain SwiftUI button that lights in one frame under the pointer, as `HoverButton` does, whatever its shape: a
/// copy of the label adds half its own light on top, and all of it while the button is held. Brightness alone left
/// the onboarding's white 11 % fills unchanged, because white cannot get brighter.
struct HoverHighlightStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Hoverable(label: configuration.label, isPressed: configuration.isPressed)
    }

    private struct Hoverable: View {
        let label: ButtonStyleConfiguration.Label
        let isPressed: Bool
        @State private var isHovered = false

        var body: some View {
            label
                .overlay {
                    if isHovered || isPressed {
                        label.opacity(isPressed ? 1 : 0.5).blendMode(.plusLighter).allowsHitTesting(false)
                    }
                }
                .onHover { isHovered = $0 }
        }
    }
}
