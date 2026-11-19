import AppKit
import HelmCore

/// The Chat Settings inspector: the model, Claude Code's working folder, and the chat's Additional Instructions.
final class ChatSettingsPane: NSViewController, NSTextFieldDelegate, NSTextViewDelegate {
    var onClose: () -> Void = {}
    var onModel: () -> Void = {}
    /// Returns why the folder was not saved, or nil.
    var onFolder: (String) -> String? = { _ in nil }
    var onInstructions: (String) -> Void = { _ in }
    let modelButton = NSButton()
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
        title.font = Tokens.inter(size: 13, weight: 500)
        title.textColor = Tokens.textSecondary
        let close = NSButton(
            image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close Chat Settings") ?? NSImage(),
            target: self, action: #selector(closePressed)
        )
        close.bezelStyle = .glass
        close.setAccessibilityIdentifier("helm.ai.settings.close")
        configureControls()
        let instructionsBox = makeInstructions()
        let stack = NSStackView(views: [
            Self.label("Model"), modelButton, folderLabel, folderBox, folderError,
            Self.label("Additional Instructions"), instructionsBox
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        for view in [modelButton, folderBox, instructionsBox] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        for spaced in [modelButton, folderBox, folderError] { stack.setCustomSpacing(16, after: spaced) }

        for subview in [title, close, stack] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            // The inspector runs to the window's top, so its header sits on the toolbar row with the traffic lights.
            close.centerYAnchor.constraint(equalTo: content.topAnchor, constant: 26),
            close.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            close.widthAnchor.constraint(equalTo: close.heightAnchor),
            title.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            title.centerYAnchor.constraint(equalTo: close.centerYAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 64),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            instructionsBox.heightAnchor.constraint(equalToConstant: 72)
        ])
        view = content
    }

    private func configureControls() {
        modelButton.bezelStyle = .glass
        modelButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        modelButton.imagePosition = .imageTrailing
        modelButton.imageHugsTitle = false
        modelButton.alignment = .left
        modelButton.target = self
        modelButton.action = #selector(modelPressed)
        modelButton.setAccessibilityIdentifier("helm.ai.model")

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

    private func makeInstructions() -> NSBox {
        instructions.isRichText = false
        instructions.font = Tokens.inter(size: 13, weight: 400)
        instructions.textColor = Tokens.textPrimary
        instructions.drawsBackground = false
        instructions.textContainerInset = NSSize(width: 8, height: 8)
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
        let box = NSBox()
        box.boxType = .custom
        box.cornerRadius = Tokens.fieldRadius
        box.borderWidth = 1
        box.borderColor = Tokens.border
        box.fillColor = Tokens.selection5
        box.contentViewMargins = .zero
        for subview in [scroll, instructionsPlaceholder] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: box.topAnchor, constant: 1),
            scroll.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -1),
            scroll.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 1),
            scroll.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -1),
            instructionsPlaceholder.topAnchor.constraint(equalTo: box.topAnchor, constant: 9),
            instructionsPlaceholder.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
            instructionsPlaceholder.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -14)
        ])
        return box
    }

    private static func label(_ text: String) -> NSTextField {
        NSTextField(labelWithAttributedString: NSAttributedString(string: text, attributes: Tokens.sectionText))
    }

    /// The folder rows show only for Claude Code, which is the one provider that runs in a folder.
    func show(_ thread: ChatThread?, models title: String, isClaudeCode: Bool) {
        loadViewIfNeeded()
        modelButton.title = title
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
