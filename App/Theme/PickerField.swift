import HelmCore
import SwiftUI

/// The shared dropdown in a SwiftUI form: `PickerButton` over a binding, so Settings opens the same picker as the
/// launcher.
struct PickerField<Value: Hashable>: NSViewRepresentable {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    let identifier: String

    func makeNSView(context: Context) -> PickerButton {
        let button = PickerButton(identifier: identifier)
        button.takesKeyboardFocus = true
        button.options = options.indices.map { PickerOption(value: String($0), title: options[$0].title) }
        return button
    }

    /// As wide as its title, so the form's value column ends with it instead of stretching it.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView button: PickerButton, context: Context) -> CGSize? {
        button.fittingSize
    }

    func updateNSView(_ button: PickerButton, context: Context) {
        button.selected = options.firstIndex { $0.value == selection }.map(String.init) ?? ""
        button.onPick = { value in
            guard let index = Int(value), options.indices.contains(index) else { return }
            selection = options[index].value
        }
    }
}
