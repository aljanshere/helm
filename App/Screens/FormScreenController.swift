import AppKit
import HelmCore

/// ⌘↵ submits; the launcher routes it here through its shortcut table.
final class FormScreenController: NSViewController, PushedScreen, NSTextFieldDelegate, NSTextViewDelegate {
    private static let titleWidth: CGFloat = 160
    private static let controlWidth: CGFloat = 380

    let navigationTitle: String
    let icon: HelmCore.IconRef
    let submitTitle: String
    var onSubmit: (FormModel) -> Void = { _ in }
    var onEscape: () -> Void = {}
    /// Styles each text area's text on load and after any field changes, such as a language dropdown.
    var styleTextArea: (NSTextStorage, FormModel) -> Void = { _, _ in }
    private var model: FormModel
    private var controls: [String: NSView] = [:]
    private var errorLabels: [String: NSTextField] = [:]
    private let grid = NSGridView()

    init(title: String, icon: HelmCore.IconRef, submitTitle: String, model: FormModel) {
        navigationTitle = title
        self.icon = icon
        self.submitTitle = submitTitle
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let container = NSView()
        grid.rowSpacing = 6
        grid.columnSpacing = 16
        grid.yPlacement = .center
        for field in model.fields {
            let title = NSTextField(
                labelWithAttributedString: NSAttributedString(string: field.title, attributes: Tokens.secondaryText)
            )
            let control = makeControl(for: field)
            Self.keyView(of: control).setAccessibilityIdentifier("helm.form.\(field.id)")
            controls[field.id] = control
            let box = FieldBox(control, height: control is FormTextArea ? nil : Tokens.fieldHeight)
            // A scroll view has no width of its own, so the grid would shrink a text area when a row below relayouts.
            box.widthAnchor.constraint(equalToConstant: Self.controlWidth).isActive = true
            grid.addRow(with: [title, box])
            let error = NSTextField(labelWithString: "")
            error.setAccessibilityIdentifier("helm.form.\(field.id).error")
            errorLabels[field.id] = error
            grid.addRow(with: [NSGridCell.emptyContentView, error])
            grid.row(at: grid.numberOfRows - 1).isHidden = true
        }
        let order = model.fields.compactMap { controls[$0.id].map(Self.keyView) }
        for (control, next) in zip(order, order.dropFirst() + order.prefix(1)) { control.nextKeyView = next }
        restyleTextAreas()
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = Self.titleWidth
        grid.column(at: 1).width = Self.controlWidth
        grid.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            grid.centerXAnchor.constraint(equalTo: container.centerXAnchor, constant: -Self.titleWidth / 4)
        ])
        view = container
    }

    private static func keyView(of control: NSView) -> NSView {
        (control as? FormTextArea)?.textView ?? control
    }

    private func makeControl(for field: FormModel.Field) -> NSView {
        switch field.kind {
        case .textArea:
            let area = FormTextArea(text: field.value)
            area.textView.delegate = self
            area.textView.identifier = NSUserInterfaceItemIdentifier(field.id)
            return area
        case .text(let placeholder):
            let text = InputField(string: field.value)
            text.font = Tokens.inter(size: 13, weight: 400)
            text.placeholderString = placeholder
            text.isBordered = false
            text.drawsBackground = false
            text.usesSingleLineMode = true
            text.cell?.isScrollable = true
            text.delegate = self
            return text
        case .dropdown(let options):
            let popUp = FormPopUpButton()
            popUp.isBordered = false
            popUp.font = Tokens.inter(size: 13, weight: 400)
            for option in options {
                // `addItem(withTitle:)` drops an earlier item with the same title, and two apps can share a name.
                popUp.menu?.addItem(withTitle: option.title, action: nil, keyEquivalent: "")
                popUp.lastItem?.representedObject = option.value
            }
            popUp.selectItem(at: options.firstIndex { $0.value == field.value } ?? 0)
            popUp.target = self
            popUp.action = #selector(popUpChanged(_:))
            popUp.identifier = NSUserInterfaceItemIdentifier(field.id)
            return popUp
        }
    }

    func focus() {
        guard let first = model.fields.first.flatMap({ controls[$0.id] }) else { return }
        view.window?.makeFirstResponder(Self.keyView(of: first))
    }

    func submit() {
        let passed = model.submit()
        showErrors()
        if passed { onSubmit(model) }
    }

    func showError(_ error: String, for id: String) {
        model.setError(error, for: id)
        showErrors()
    }

    @objc private func popUpChanged(_ popUp: NSPopUpButton) {
        guard let id = popUp.identifier?.rawValue else { return }
        model.set(popUp.selectedItem?.representedObject as? String ?? "", for: id)
        restyleTextAreas()
    }

    func textDidChange(_ notification: Notification) {
        guard let textView = notification.object as? NSTextView, let id = textView.identifier?.rawValue else { return }
        model.set(textView.string, for: id)
        showErrors()
        restyleTextAreas()
    }

    /// Tab and ⇧Tab leave a text area as they leave a text field; Esc closes the form.
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(insertTab(_:)): view.window?.selectNextKeyView(nil)
        case #selector(insertBacktab(_:)): view.window?.selectPreviousKeyView(nil)
        case #selector(cancelOperation(_:)): onEscape()
        default: return false
        }
        return true
    }

    private func restyleTextAreas() {
        for case let area as FormTextArea in controls.values {
            guard let storage = area.textView.textStorage else { continue }
            styleTextArea(storage, model)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let text = notification.object as? NSTextField,
              let id = controls.first(where: { $0.value === text })?.key else { return }
        model.set(text.stringValue, for: id)
        showErrors()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(cancelOperation(_:)):
            onEscape()
        case #selector(insertNewline(_:)):
            break
        default:
            return false
        }
        return true
    }

    private func showErrors() {
        for (index, field) in model.fields.enumerated() {
            let error = model.errors[field.id]
            errorLabels[field.id]?.attributedStringValue = NSAttributedString(
                string: error ?? "", attributes: Tokens.errorText
            )
            grid.row(at: index * 2 + 1).isHidden = error == nil
        }
    }
}

/// Tab reaches a dropdown even with Keyboard Navigation off, and Space opens its menu, where typing picks an item.
private final class FormPopUpButton: NSPopUpButton {
    override var canBecomeKeyView: Bool { true }
}
