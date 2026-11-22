import AppKit
import HelmCore

/// ⌘↵ submits; the launcher routes it here through its shortcut table.
/// The field column, 362 wide, centers in the panel, with labels 23 to its left; one-line fields are 56 apart, and each
/// label centers on its field's first line [V helm-vm2].
final class FormScreenController: NSViewController, PushedScreen, NSTextFieldDelegate, NSTextViewDelegate {
    private static let titleWidth: CGFloat = 160
    private static let titleGap: CGFloat = 23
    private static let controlWidth: CGFloat = 362
    private static let top: CGFloat = 7
    private static let rowGap: CGFloat = 22
    private static let longTextHeight: CGFloat = 102
    private static let longTextInset: CGFloat = 9
    private static let sharedGap: CGFloat = 8
    /// The gap between the field column and an accessory to its right, and between that accessory and the panel edge.
    private static let accessoryGap: CGFloat = 16

    let navigationTitle: String
    let icon: HelmCore.IconRef
    let submitTitle: String
    var onSubmit: (FormModel) -> Void = { _ in }
    var onEscape: () -> Void = {}
    /// Styles each text area's text on load and after any field changes, such as a language dropdown.
    var styleTextArea: (NSTextStorage, FormModel) -> Void = { _, _ in }
    /// Runs after a dropdown changes, such as to redraw `accessory`.
    var onPick: (FormModel) -> Void = { _ in }
    /// A view right of the field column, top aligned with it, such as a preview.
    var accessory: NSView?
    private var model: FormModel
    private var controls: [String: NSView] = [:]
    private var errorLabels: [String: NSTextField] = [:]
    private var errorRows: [String: NSGridRow] = [:]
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
        grid.rowSpacing = 0
        grid.columnSpacing = Self.titleGap
        grid.yPlacement = .top
        let rows = model.fields.reduce(into: [[FormModel.Field]]()) { rows, field in
            if field.sharesRow, !rows.isEmpty { rows[rows.count - 1].append(field) } else { rows.append([field]) }
        }
        for fields in rows {
            addRow(of: fields)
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
            grid.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.top),
            grid.trailingAnchor.constraint(
                equalTo: container.centerXAnchor, constant: Self.controlWidth / 2
            )
        ])
        if let accessory {
            accessory.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(accessory)
            NSLayoutConstraint.activate([
                accessory.topAnchor.constraint(equalTo: grid.topAnchor),
                accessory.leadingAnchor.constraint(equalTo: grid.trailingAnchor, constant: Self.accessoryGap),
                accessory.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Self.accessoryGap)
            ])
        }
        view = container
    }

    /// One field, or fields that share a row, split its width, under the first field's title.
    private func addRow(of fields: [FormModel.Field]) {
        let title = NSTextField(
            labelWithAttributedString: NSAttributedString(string: fields[0].title, attributes: Tokens.formLabelText)
        )
        let width = (Self.controlWidth - Self.sharedGap * CGFloat(fields.count - 1)) / CGFloat(fields.count)
        let boxes = fields.map { field in
            let control = makeControl(for: field)
            Self.keyView(of: control).setAccessibilityIdentifier("helm.form.\(field.id)")
            controls[field.id] = control
            let box = FieldBox(
                control, height: Self.height(of: field.kind), radius: Tokens.formFieldRadius, style: .form
            )
            // A scroll view has no width of its own, so the grid would shrink a text area when a row below relayouts.
            box.widthAnchor.constraint(equalToConstant: width).isActive = true
            return box
        }
        let content = boxes.count == 1 ? boxes[0] : NSStackView(views: boxes)
        (content as? NSStackView)?.spacing = Self.sharedGap
        let row = grid.addRow(with: [title, content])
        row.topPadding = grid.numberOfRows == 1 ? 0 : Self.rowGap
        row.cell(at: 0).yPlacement = .none
        title.centerYAnchor.constraint(equalTo: content.topAnchor, constant: Tokens.fieldHeight / 2).isActive = true
        for field in fields {
            addErrorAndHint(of: field)
        }
    }

    private func addErrorAndHint(of field: FormModel.Field) {
        let error = NSTextField(labelWithString: "")
        error.setAccessibilityIdentifier("helm.form.\(field.id).error")
        errorLabels[field.id] = error
        let errorRow = grid.addRow(with: [NSGridCell.emptyContentView, error])
        errorRow.topPadding = 6
        errorRow.isHidden = true
        errorRows[field.id] = errorRow
        guard let hint = field.hint else { return }
        let hintRow = grid.addRow(with: [NSGridCell.emptyContentView, Self.hintLabel(hint)])
        hintRow.topPadding = 7
        hintRow.bottomPadding = 1
    }

    /// A text area fills its box; every other field is one 34-point line, or a fixed block for long text.
    private static func height(of kind: FormModel.Kind) -> CGFloat? {
        switch kind {
        case .textArea: nil
        case .longText: longTextHeight
        case .text, .dropdown: Tokens.fieldHeight
        }
    }

    /// Placeholders such as `{argument}` show in the link color.
    private static func hintLabel(_ hint: String) -> NSTextField {
        let text = NSMutableAttributedString(string: hint, attributes: [
            .font: Tokens.inter(size: 11, weight: 400), .foregroundColor: Tokens.textSecondary, .kern: 0.1
        ])
        for range in hint.ranges(of: /\{[^}]*\}/) {
            text.addAttribute(.foregroundColor, value: Tokens.link, range: NSRange(range, in: hint))
        }
        let label = NSTextField(wrappingLabelWithString: "")
        label.attributedStringValue = text
        label.preferredMaxLayoutWidth = controlWidth
        return label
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
            let text = makeTextField(value: field.value, placeholder: placeholder)
            text.usesSingleLineMode = true
            text.cell?.isScrollable = true
            return text
        case .longText(let placeholder):
            // The box centers its content, so a field shorter by twice the inset starts its first line there.
            let text = makeTextField(value: field.value, placeholder: placeholder)
            text.cell?.wraps = true
            text.heightAnchor.constraint(equalToConstant: Self.longTextHeight - Self.longTextInset * 2).isActive = true
            return text
        case .dropdown(let options):
            let picker = PickerButton(identifier: "helm.form.\(field.id)", fillsField: true)
            picker.takesKeyboardFocus = true
            picker.options = options.map {
                PickerOption(value: $0.value, title: $0.title, icon: $0.icon, group: $0.group)
            }
            picker.selected = options.contains { $0.value == field.value } ? field.value : options.first?.value ?? ""
            picker.onPick = { [unowned self] value in
                model.set(value, for: field.id)
                showErrors()
                restyleTextAreas()
                onPick(model)
            }
            return picker
        }
    }

    private func makeTextField(value: String, placeholder: String) -> InputField {
        let text = InputField(string: value)
        text.font = Tokens.inter(size: 13, weight: 400)
        text.placeholderString = placeholder
        text.isBordered = false
        text.drawsBackground = false
        text.delegate = self
        return text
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
        for field in model.fields {
            let error = model.errors[field.id]
            errorLabels[field.id]?.attributedStringValue = NSAttributedString(
                string: error ?? "", attributes: Tokens.errorText
            )
            errorRows[field.id]?.isHidden = error == nil
        }
    }
}
