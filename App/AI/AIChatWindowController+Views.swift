import AppKit
import HelmCore

extension AIChatWindowController {
    func makeContent() -> NSView {
        let content = NSView()
        let sidebar = makeSidebar()
        let header = makeHeader()
        let inputScroll = makeInput()
        let lines = [NSBox(), NSBox(), NSBox()]
        for line in lines {
            line.boxType = .custom
            line.borderWidth = 0
            line.fillColor = Tokens.separator
        }
        for view in [sidebar, header, transcript, inputScroll, toast] + lines as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        let (listLine, headerLine, inputLine) = (lines[0], lines[1], lines[2])
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            sidebar.topAnchor.constraint(equalTo: content.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: Self.listWidth),
            listLine.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            listLine.topAnchor.constraint(equalTo: content.topAnchor),
            listLine.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            listLine.widthAnchor.constraint(equalToConstant: 1),
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            header.heightAnchor.constraint(equalToConstant: 28),
            headerLine.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            transcript.topAnchor.constraint(equalTo: headerLine.bottomAnchor),
            transcript.bottomAnchor.constraint(equalTo: inputLine.topAnchor),
            inputScroll.topAnchor.constraint(equalTo: inputLine.bottomAnchor),
            inputScroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            inputScroll.heightAnchor.constraint(equalToConstant: 76),
            headerLine.heightAnchor.constraint(equalToConstant: 1),
            inputLine.heightAnchor.constraint(equalToConstant: 1),
            toast.leadingAnchor.constraint(equalTo: listLine.trailingAnchor, constant: Tokens.footerInset),
            toast.bottomAnchor.constraint(equalTo: inputLine.topAnchor, constant: -Tokens.footerInset)
        ] + [headerLine, transcript, inputLine, inputScroll].flatMap { view in
            [view.leadingAnchor.constraint(equalTo: listLine.trailingAnchor),
             view.trailingAnchor.constraint(equalTo: content.trailingAnchor)]
        })
        return content
    }

    private func makeSidebar() -> NSView {
        let sidebar = NSVisualEffectView()
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        chatList.addTableColumn(NSTableColumn(identifier: .init("chat")))
        chatList.headerView = nil
        chatList.rowHeight = 32
        chatList.style = .sourceList
        chatList.dataSource = self
        chatList.delegate = self
        chatList.setAccessibilityIdentifier("helm.ai.chats")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Delete Chat", action: #selector(deleteClickedChat), keyEquivalent: ""))
        chatList.menu = menu
        let scroll = NSScrollView()
        scroll.documentView = chatList
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 8),
            scroll.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor)
        ])
        return sidebar
    }

    private func makeHeader() -> NSView {
        modelPicker.target = self
        modelPicker.action = #selector(modelPicked)
        modelPicker.setAccessibilityIdentifier("helm.ai.model")
        folderButton.bezelStyle = .push
        folderButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Working Folder")
        folderButton.imagePosition = .imageLeading
        folderButton.target = self
        folderButton.action = #selector(pickFolder)
        folderButton.setAccessibilityIdentifier("helm.ai.folder")
        let header = NSStackView(views: [folderButton, modelPicker])
        header.spacing = 8
        return header
    }

    private func makeInput() -> NSScrollView {
        input.isRichText = false
        input.font = Tokens.inter(size: 14, weight: 400)
        input.textColor = Tokens.textPrimary
        input.drawsBackground = false
        input.textContainerInset = NSSize(width: 16, height: 12)
        input.isVerticallyResizable = true
        input.autoresizingMask = [.width]
        input.delegate = self
        input.setAccessibilityIdentifier("helm.ai.input")
        let scroll = NSScrollView()
        scroll.documentView = input
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        return scroll
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        repository.chats.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let title = NSTextField(labelWithString: repository.chats[row].title)
        title.font = Tokens.inter(size: 13, weight: 400)
        title.lineBreakMode = .byTruncatingTail
        title.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(title)
        cell.textField = title
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            title.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = chatList.selectedRow
        guard repository.chats.indices.contains(row), repository.chats[row].id != selected else { return }
        select(repository.chats[row].id)
    }

    @objc private func deleteClickedChat() {
        let row = chatList.clickedRow
        guard repository.chats.indices.contains(row) else { return }
        let chat = repository.chats[row].id
        if active?.chat == chat { stopReply() }
        do {
            try repository.delete(chat)
        } catch {
            log.error("ai.chat.delete failed: \(error, privacy: .public)")
            showToast("Failed to Delete Chat", style: .failure)
            return
        }
        select(selected == chat ? repository.chats.first?.id : selected)
    }
}
