import AppKit
import HelmCore

/// ⌘↵ submits; the launcher routes it here through its shortcut table.
final class FormScreenController: NSViewController, PushedScreen, NSTextFieldDelegate, NSTextViewDelegate {
    enum Layout {
        /// The field column, 362 wide, centers in the panel, with labels 23 to its left; one-line fields are 56 apart,
        /// and each label centers on its field's first line [V helm-vm2].
        case labelsBeside
        /// Two 309-point columns 22 apart, each label above its field: the first field fills the left column and the
        /// others stack in the right, 80 apart. An error sits on its field's label row and turns the field's edge red,
        /// so nothing moves [V, measured on the target's Create Snippet].
        case columns
    }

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
    private static let textAreaHeight: CGFloat = 124
    private static let columnWidth: CGFloat = 309
    private static let columnGap: CGFloat = 22
    private static let columnsTop: CGFloat = 23
    private static let columnPitch: CGFloat = 80
    private static let columnsTextAreaHeight: CGFloat = 274
    /// A label's frame starts 1 point inside its field, so its first glyph sits 1.5 points inside the field's edge.
    private static let columnLabelInset: CGFloat = 1
    private static let columnLabelBaseline: CGFloat = 12
    /// The error's baseline sits 1 point under its label's [V].
    private static let columnErrorDrop: CGFloat = 1
    /// The least room between a label and its error; a longer error truncates rather than cross the label.
    private static let columnErrorGap: CGFloat = 8
    private static let columnHintBaseline: CGFloat = 18

    let navigationTitle: String
    let icon: HelmCore.IconRef
    let submitTitle: String
    let layout: Layout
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
    /// The fields whose edge turns red with an error; only the columns layout has them.
    private var errorEdges: [String: FieldBox] = [:]
    private let grid = NSGridView()

    init(
        title: String, icon: HelmCore.IconRef, submitTitle: String, model: FormModel, layout: Layout = .labelsBeside
    ) {
        navigationTitle = title
        self.icon = icon
        self.submitTitle = submitTitle
        self.layout = layout
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let container = NSView()
        switch layout {
        case .labelsBeside: placeBeside(in: container)
        case .columns: placeInColumns(in: container)
        }
        let order = model.fields.compactMap { controls[$0.id].map(Self.keyView) }
        for (control, next) in zip(order, order.dropFirst() + order.prefix(1)) { control.nextKeyView = next }
        restyleTextAreas()
        view = container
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
    private static func hintLabel(_ hint: String, width: CGFloat) -> NSTextField {
        let text = NSMutableAttributedString(string: hint, attributes: [
            .font: Tokens.inter(size: 11, weight: 400), .foregroundColor: Tokens.textSecondary, .kern: 0.1
        ])
        for range in hint.ranges(of: /\{[^}]*\}/) {
            text.addAttribute(.foregroundColor, value: Tokens.link, range: NSRange(range, in: hint))
        }
        let label = NSTextField(wrappingLabelWithString: "")
        label.attributedStringValue = text
        label.preferredMaxLayoutWidth = width
        return label
    }

    private static func keyView(of control: NSView) -> NSView {
        (control as? FormTextArea)?.textView ?? control
    }

    private func makeControl(for field: FormModel.Field) -> NSView {
        switch field.kind {
        case .textArea:
            let boxHeight = layout == .columns ? Self.columnsTextAreaHeight : Self.textAreaHeight
            let area = FormTextArea(text: field.value, height: boxHeight - Tokens.focusRingWidth * 2)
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
        var placeholderAttributes: [NSAttributedString.Key: Any] = [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textPlaceholder
        ]
        if layout == .columns {
            text.textColor = Tokens.textPrimary
            text.tracking = Tokens.formColumnTracking
            placeholderAttributes[.kern] = Tokens.formColumnTracking
        }
        text.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: placeholderAttributes)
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
                string: error ?? "", attributes: layout == .columns ? Tokens.formErrorText : Tokens.errorText
            )
            errorRows[field.id]?.isHidden = error == nil
            errorEdges[field.id]?.showsError = error != nil
        }
    }
}

/// Where each field's label, box, error, and hint go in the form's two layouts.
extension FormScreenController {
    private func placeBeside(in container: NSView) {
        grid.rowSpacing = 0
        grid.columnSpacing = Self.titleGap
        grid.yPlacement = .top
        let rows = model.fields.reduce(into: [[FormModel.Field]]()) { rows, field in
            if field.sharesRow, !rows.isEmpty { rows[rows.count - 1].append(field) } else { rows.append([field]) }
        }
        for fields in rows {
            addRow(of: fields)
        }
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
    }

    /// Two columns: the first field fills the left one, the others stack in the right.
    private func placeInColumns(in container: NSView) {
        for (index, field) in model.fields.enumerated() {
            let isLeft = index == 0
            let leading = isLeft ? -(Self.columnGap / 2 + Self.columnWidth) : Self.columnGap / 2
            let top = Self.columnsTop + (isLeft ? 0 : CGFloat(index - 1) * Self.columnPitch)
            let title = Self.titleLabel(field.title)
            let box = makeBox(for: field, width: Self.columnWidth)
            let error = makeErrorLabel(for: field)
            error.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            errorEdges[field.id] = box
            var views = [title, box, error]
            var constraints = [
                box.leadingAnchor.constraint(equalTo: container.centerXAnchor, constant: leading),
                box.topAnchor.constraint(equalTo: container.topAnchor, constant: top),
                title.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: Self.columnLabelInset),
                title.firstBaselineAnchor.constraint(equalTo: box.topAnchor, constant: -Self.columnLabelBaseline),
                error.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -Self.columnLabelInset),
                error.leadingAnchor.constraint(
                    greaterThanOrEqualTo: title.trailingAnchor, constant: Self.columnErrorGap
                ),
                error.firstBaselineAnchor.constraint(equalTo: title.firstBaselineAnchor, constant: Self.columnErrorDrop)
            ]
            if let hint = field.hint {
                let label = Self.hintLabel(hint, width: Self.columnWidth - Self.columnLabelInset * 2)
                views.append(label)
                constraints += [
                    label.leadingAnchor.constraint(equalTo: title.leadingAnchor),
                    label.firstBaselineAnchor.constraint(equalTo: box.bottomAnchor, constant: Self.columnHintBaseline)
                ]
            }
            for view in views {
                view.translatesAutoresizingMaskIntoConstraints = false
                container.addSubview(view)
            }
            NSLayoutConstraint.activate(constraints)
        }
    }

    private static func titleLabel(_ title: String) -> NSTextField {
        NSTextField(labelWithAttributedString: NSAttributedString(string: title, attributes: Tokens.formLabelText))
    }

    private func makeBox(for field: FormModel.Field, width: CGFloat) -> FieldBox {
        let control = makeControl(for: field)
        Self.keyView(of: control).setAccessibilityIdentifier("helm.form.\(field.id)")
        controls[field.id] = control
        let box = FieldBox(
            control, height: Self.height(of: field.kind), radius: Tokens.formFieldRadius,
            style: layout == .columns ? .formColumns : .form
        )
        (control as? PickerButton)?.onHover = { [unowned box] in box.showsHover = $0 }
        // A scroll view has no width of its own, so the grid would shrink a text area when a row below relayouts.
        box.widthAnchor.constraint(equalToConstant: width).isActive = true
        return box
    }

    private func makeErrorLabel(for field: FormModel.Field) -> NSTextField {
        let error = NSTextField(labelWithString: "")
        error.setAccessibilityIdentifier("helm.form.\(field.id).error")
        errorLabels[field.id] = error
        return error
    }

    /// One field, or fields that share a row, split its width, under the first field's title.
    private func addRow(of fields: [FormModel.Field]) {
        let title = Self.titleLabel(fields[0].title)
        let width = (Self.controlWidth - Self.sharedGap * CGFloat(fields.count - 1)) / CGFloat(fields.count)
        let boxes = fields.map { makeBox(for: $0, width: width) }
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
        let errorRow = grid.addRow(with: [NSGridCell.emptyContentView, makeErrorLabel(for: field)])
        errorRow.topPadding = 6
        errorRow.isHidden = true
        errorRows[field.id] = errorRow
        guard let hint = field.hint else { return }
        let hintRow = grid.addRow(with: [NSGridCell.emptyContentView, Self.hintLabel(hint, width: Self.controlWidth)])
        hintRow.topPadding = 7
        hintRow.bottomPadding = 1
    }
}
