import AppKit
import HelmCore

/// The Chat Settings inspector: the model, Claude Code's working folder, and the chat's Additional Instructions.
final class ChatSettingsPane: NSViewController, NSTextFieldDelegate, NSTextViewDelegate {
    var onClose: () -> Void = {}
    var onModel: () -> Void = {}
    /// Returns why the folder was not saved, or nil.
    var onFolder: (String) -> String? = { _ in nil }
    var onInstructions: (String) -> Void = { _ in }
    private let modelButton = NSButton()
    /// The Model button's box, which the model picker opens under.
    private(set) lazy var modelBox = FieldBox(modelButton, radius: 10, style: .dropdown)
    private let modelIcon = SymbolImageView()
    private let modelTitle = NSTextField(labelWithString: "")
    private lazy var modelTitleLeading = modelTitle.leadingAnchor.constraint(equalTo: modelBox.leadingAnchor)
    private let modelChevron = SymbolImageView()
    private let folderLabel = ChatSettingsPane.label("Working Folder")
    private let folderField = NSTextField()
    private lazy var folderBox = FieldBox(folderField)
    private let folderError = NSTextField(labelWithString: "")
    private let instructions = NSTextView()
    private let instructionsPlaceholder = PlaceholderLabel("Pass additional instructions for the current chat.")
    private var chat: ChatID?

    override func loadView() {
        let content = NSView()
        let title = NSTextField(labelWithString: "Chat Settings")
        title.font = Tokens.inter(size: 13, weight: 400)
        title.textColor = Tokens.textTertiary
        let close = NSButton(
            image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close Chat Settings") ?? NSImage(),
            target: self, action: #selector(closePressed)
        )
        // A glass circle, as the toolbar's buttons beside it.
        close.bezelStyle = .glass
        close.borderShape = .circle
        close.controlSize = .large
        close.setAccessibilityIdentifier("helm.ai.settings.close")
        configureControls()
        let instructionsBox = makeInstructions()
        let modelLabel = Self.label("Model")
        let modelRow = makeModelRow()
        let stack = NSStackView(views: [
            modelLabel, modelRow, folderLabel, folderBox, folderError,
            Self.label("Additional Instructions"), instructionsBox
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        for view in [modelRow, folderBox, instructionsBox] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        stack.setCustomSpacing(5, after: modelLabel)
        for spaced in [modelRow, folderBox, folderError] { stack.setCustomSpacing(24, after: spaced) }

        for subview in [title, close, stack] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            // The inspector runs to the window's top, so its header sits on the toolbar row with the traffic lights.
            close.centerYAnchor.constraint(equalTo: content.topAnchor, constant: 26),
            close.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8),
            close.widthAnchor.constraint(equalToConstant: 36),
            close.heightAnchor.constraint(equalToConstant: 36),
            title.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            title.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 68),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            instructionsBox.heightAnchor.constraint(equalToConstant: 80)
        ])
        view = content
    }

    private func configureControls() {
        configureModelBox()

        folderField.placeholderString = "~"
        folderField.delegate = self
        folderField.font = Tokens.inter(size: 13, weight: 400)
        folderField.isBordered = false
        folderField.drawsBackground = false
        folderField.setAccessibilityIdentifier("helm.ai.folder")
        folderError.attributedStringValue = NSAttributedString(string: "", attributes: Tokens.errorText)
        folderError.setAccessibilityIdentifier("helm.ai.folder.error")
        folderError.isHidden = true
    }

    /// A dropdown in a field's box: the model's symbol and name on the left, a small chevron on the right. They draw
    /// under a transparent button, which takes the click and names the model to Accessibility.
    private func configureModelBox() {
        modelButton.isTransparent = true
        modelButton.heightAnchor.constraint(equalToConstant: Tokens.fieldHeight - 2).isActive = true
        modelButton.target = self
        modelButton.action = #selector(modelPressed)
        modelButton.setAccessibilityIdentifier("helm.ai.model")
        modelIcon.contentTintColor = Tokens.textPrimary
        modelChevron.contentTintColor = Tokens.textPrimary
        modelTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        showPickerOpen(false)
        for view in [modelIcon, modelTitle, modelChevron] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.setAccessibilityElement(false)
            modelBox.addSubview(view, positioned: .below, relativeTo: modelButton)
        }
        // The symbol is centered 21 in, `show` starts the title's first glyph 37 in, and the chevron's image pads its
        // glyph 1.5 at the right, so the glyph ends 14 from the box's right edge.
        NSLayoutConstraint.activate([
            modelIcon.centerXAnchor.constraint(equalTo: modelBox.leadingAnchor, constant: 21),
            modelIcon.centerYAnchor.constraint(equalTo: modelBox.centerYAnchor),
            modelTitleLeading,
            modelTitle.centerYAnchor.constraint(equalTo: modelBox.centerYAnchor),
            modelTitle.trailingAnchor.constraint(lessThanOrEqualTo: modelChevron.leadingAnchor, constant: -8),
            modelChevron.trailingAnchor.constraint(equalTo: modelBox.trailingAnchor, constant: -12.5),
            modelChevron.centerYAnchor.constraint(equalTo: modelBox.centerYAnchor)
        ])
    }

    /// The Model box reaches 1 point past the other fields on each side, as the target's dropdown does.
    private func makeModelRow() -> NSView {
        let row = NSView()
        row.addSubview(modelBox)
        NSLayoutConstraint.activate([
            modelBox.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: -1),
            modelBox.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: 1),
            modelBox.topAnchor.constraint(equalTo: row.topAnchor),
            modelBox.bottomAnchor.constraint(equalTo: row.bottomAnchor)
        ])
        return row
    }

    private func makeInstructions() -> FieldBox {
        instructions.isRichText = false
        instructions.font = Tokens.inter(size: 13, weight: 400)
        instructions.textColor = Tokens.textPrimary
        instructions.drawsBackground = false
        instructions.textContainerInset = NSSize(width: 0, height: 7)
        instructions.isVerticallyResizable = true
        instructions.autoresizingMask = [.width]
        instructions.delegate = self
        instructions.isEditable = false
        instructions.setAccessibilityIdentifier("helm.ai.instructions")
        let scroll = NSScrollView()
        scroll.documentView = instructions
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        instructionsPlaceholder.font = Tokens.inter(size: 13, weight: 400)
        instructionsPlaceholder.textColor = Tokens.textPlaceholder
        let box = FieldBox(scroll, height: nil)
        instructionsPlaceholder.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(instructionsPlaceholder)
        // The text view's line padding is 5 points, so the placeholder starts where typed text starts.
        NSLayoutConstraint.activate([
            instructionsPlaceholder.topAnchor.constraint(equalTo: box.topAnchor, constant: 9),
            instructionsPlaceholder.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 5),
            instructionsPlaceholder.trailingAnchor.constraint(equalTo: scroll.trailingAnchor)
        ])
        return box
    }

    private static func label(_ text: String) -> NSTextField {
        NSTextField(labelWithAttributedString: NSAttributedString(string: text, attributes: Tokens.sectionText))
    }

    /// While the model picker is open the chevron points up and the box shows its focus ring.
    func showPickerOpen(_ open: Bool) {
        let chevron = open ? "chevron.up" : "chevron.down"
        modelChevron.image = NSImage(systemSymbolName: chevron, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 7, weight: .bold))
        modelBox.showsRing = open
    }

    /// The folder rows show only for Claude Code, which is the one provider that runs in a folder.
    func show(_ thread: ChatThread?, models title: String, isClaudeCode: Bool) {
        loadViewIfNeeded()
        modelButton.title = title
        let text = NSAttributedString(string: title, attributes: Tokens.bodyText)
        modelTitle.attributedStringValue = text
        modelTitleLeading.constant = 37 - text.inkOffset
        let symbol = ModelPickerController.symbol(for: isClaudeCode ? .claudeCode : .anthropic)
        modelIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        for view in [folderLabel, folderBox] { view.isHidden = !isClaudeCode }
        showFolderError(nil)
        folderField.stringValue = thread?.folder ?? "~"
        // The same chat keeps the instructions being typed.
        guard thread?.id != chat else { return }
        chat = thread?.id
        instructions.string = thread?.instructions ?? ""
        instructionsPlaceholder.isHidden = !instructions.string.isEmpty
        instructions.isEditable = thread != nil
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === folderField else { return }
        showFolderError(onFolder(folderField.stringValue))
    }

    private func showFolderError(_ error: String?) {
        folderError.attributedStringValue = NSAttributedString(string: error ?? "", attributes: Tokens.errorText)
        folderError.isHidden = error == nil
    }

    /// The field ⇧⌘, focuses: Working Folder while it shows, else Additional Instructions.
    var firstField: NSView { folderBox.isHidden ? instructions : folderField }
    var keyViews: [NSView] { [folderField, instructions] }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        textView.window?.moveFocus(for: selector) ?? false
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        textView.window?.moveFocus(for: selector) ?? false
    }

    func textDidChange(_ notification: Notification) {
        instructionsPlaceholder.isHidden = !instructions.string.isEmpty
        onInstructions(instructions.string)
    }

    @objc private func modelPressed() {
        onModel()
    }

    @objc private func closePressed() {
        onClose()
    }
}
