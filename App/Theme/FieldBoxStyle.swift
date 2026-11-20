import SwiftUI

/// `FieldBox` for the SwiftUI text fields in Settings: the same fill, edge, radius, height, and focus ring. A search
/// field is a pill with a magnifier, as the AI Chat sidebar's search is.
@MainActor
struct FieldBoxStyle: @preconcurrency TextFieldStyle {
    var isSearch = false

    // swiftlint:disable:next identifier_name
    func _body(configuration: TextField<_Label>) -> some View {
        FieldBoxFrame(field: configuration, isSearch: isSearch)
    }
}

/// A grouped Form row for a field-high control. The Form lines a row's label up with the top of a 34-point control,
/// so the label is made as tall as the field and centers on it.
struct FieldRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        LabeledContent {
            content
        } label: {
            Text(title).frame(height: Tokens.fieldHeight)
        }
    }
}

private struct FieldBoxFrame<Field: View>: View {
    let field: Field
    let isSearch: Bool
    @FocusState private var isFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: isSearch ? Tokens.fieldHeight / 2 : Tokens.fieldRadius, style: .continuous
        )
        HStack(spacing: 6) {
            if isSearch {
                Image(systemName: "magnifyingglass").foregroundStyle(Color(nsColor: Tokens.textSecondary))
            }
            // In a sidebar the field draws its own rounded bezel inside the box unless it is told to be plain.
            field
                .textFieldStyle(.plain)
                .focused($isFocused)
                .focusEffectDisabled()
        }
        .padding(.horizontal, isSearch ? Tokens.fieldPadding + 2 : Tokens.fieldPadding)
        .frame(height: Tokens.fieldHeight)
        .background(Color(nsColor: Tokens.selection5), in: shape)
        .overlay {
            shape.strokeBorder(
                Color(nsColor: isFocused ? Tokens.focusRing : Tokens.border),
                lineWidth: isFocused ? Tokens.focusRingWidth : 1
            )
        }
    }
}
