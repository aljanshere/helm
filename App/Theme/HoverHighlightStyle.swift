import SwiftUI

/// A plain SwiftUI button that lights in one frame under the pointer, as `HoverButton` does, whatever its shape: a
/// copy of the label adds half its own light on top. Brightness alone left the onboarding's white 11 % fills unchanged,
/// because white cannot get brighter.
struct HoverHighlightStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Hoverable(label: configuration.label)
    }

    private struct Hoverable: View {
        let label: ButtonStyleConfiguration.Label
        @State private var isHovered = false

        var body: some View {
            label
                .overlay {
                    if isHovered {
                        label.opacity(0.5).blendMode(.plusLighter).allowsHitTesting(false)
                    }
                }
                .onHover { isHovered = $0 }
        }
    }
}
