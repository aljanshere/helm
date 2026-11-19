import AppKit
import os
import NotesCore
import SwiftUI

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

/// Whether the notes window, or a window over it (⌘K, a popover, a sheet), has the keyboard. The window's chrome
/// (top pill, format bar toggle) shows only then; the notes window sets it.
@MainActor @Observable
public final class NotesWindowFocus {
    // shortcut: one notes window, so one shared state; pass an instance if a second window appears.
    public static let shared = NotesWindowFocus()
    public var isFocused = false
}

public struct NotesView: View {
    let store: NoteStore
    let settings: NotesCore.Settings
    /// Runs a keymap action by id: the bottom bar's Link button and the top pill's New Note.
    let onAction: (String) -> Void
    /// Opens an action panel view: the top pill's ⌘ (`root`) and Browse Notes (`browse`).
    let onOpenPanel: (String) -> Void
    /// The text, note, zoom, find bar or deleted preview changed: window auto-size re-measures.
    let onContentChange: () -> Void
    private let find = FindController.shared
    private let focus = NotesWindowFocus.shared
    @State private var isSettingsOpen = false

    public init(
        store: NoteStore, settings: NotesCore.Settings, onAction: @escaping (String) -> Void = { _ in },
        onOpenPanel: @escaping (String) -> Void = { _ in }, onContentChange: @escaping () -> Void = {}
    ) {
        self.store = store
        self.settings = settings
        self.onAction = onAction
        self.onOpenPanel = onOpenPanel
        self.onContentChange = onContentChange
    }

    public var body: some View {
        let preview = store.previewingDeletedNote
        // Edge to edge: the text scrolls under the title area and the bottom bar (`NotesEditor.chromeInsets`).
        Group {
            if let preview {
                DeletedNotePreview(note: preview) { promptRestore(preview, in: $0) }
            } else {
                NotesEditor(store: store)
            }
        }
            .overlay(alignment: .top) {
                Text(Format.untitled((preview ?? store.currentNote)?.title))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 112)
                    .frame(maxWidth: .infinity)
                    .frame(height: NotesEditor.chromeInsets.top)
                    .opacity(focus.isFocused ? 1 : 0.6)
                    .zoomed(by: settings)
            }
            .overlay(alignment: .topTrailing) {
                if focus.isFocused {
                    TopPill(onAction: onAction, onOpenPanel: onOpenPanel).zoomed(by: settings)
                }
            }
            .overlay(alignment: .top) {
                if let preview {
                    DeletedNoteBanner { restore(preview) }
                }
            }
            .overlay(alignment: .bottom) {
                if preview == nil {
                    BottomBar(isFocused: focus.isFocused) { onAction("format-link") }.zoomed(by: settings)
                }
            }
            .overlay(alignment: .topTrailing) {
                if preview == nil, find.isVisible {
                    FindReplaceBar(find: find)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                            WindowAutoSize.findBarHeight = height
                            onContentChange()
                        }
                        .onDisappear {
                            WindowAutoSize.findBarHeight = 0
                            onContentChange()
                        }
                        .padding(.top, NotesEditor.chromeInsets.top)
                        .padding(.trailing, 16)
                        .zoomed(by: settings)
                }
            }
            .overlay(alignment: .topLeading) {
                if preview == nil, !EmojiSuggestions.shared.items.isEmpty {
                    EmojiSuggestionsRow(model: .shared)
                }
            }
            .overlay(alignment: .top) { ToastHost() }
            .ignoresSafeArea()
            .environment(\.notesZoom, settings.zoom)
            .sheet(isPresented: $isSettingsOpen, onDismiss: focusEditor) { SettingsView(settings: settings) }
            .onReceive(NotificationCenter.default.publisher(for: .settingsOpen)) { _ in isSettingsOpen = true }
            .onAppear(perform: onContentChange)
            .onChange(of: store.currentNote?.id, onContentChange)
            .onChange(of: preview?.id, onContentChange)
            .onChange(of: settings.zoom, onContentChange)
            .onReceive(NotificationCenter.default.publisher(for: NSText.didChangeNotification)) {
                if $0.object is NotesTextView { onContentChange() }
            }
    }

    /// SettingsView.tsx `onClose`: the editor takes the keyboard back.
    private func focusEditor() {
        guard let textView = FindController.shared.textView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    /// commands.ts `restoreDeletedNote`; opening the restored note ends the preview.
    private func restore(_ note: Note) {
        Task {
            do {
                try await store.restoreNote(note.id)
            } catch {
                log.error("Could not restore note: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func promptRestore(_ note: Note, in window: NSWindow) {
        let alert = confirmationAlert(
            "Restore this note to edit it", "This note is in Recently Deleted. Restore it to make changes.",
            button: "Restore"
        )
        Task {
            if await alert.beginSheetModal(for: window) == .alertFirstButtonReturn { restore(note) }
        }
    }
}

/// NotesView.tsx `DeletedNoteBanner`, below the title area.
private struct DeletedNoteBanner: View {
    static let top: CGFloat = 48
    static let height: CGFloat = 36

    let onRestore: () -> Void

    var body: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "trash").resizable().scaledToFit().frame(width: 14, height: 14)
                    .foregroundStyle(.tertiary)
                Text("You are viewing an archived note").foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button("Restore", action: onRestore).controlSize(.mini)
        }
        .padding(.horizontal, 16)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) { Divider() }
        .padding(.top, Self.top)
    }
}

/// The deleted note's markdown in a read-only editor that never saves; a click asks to restore it.
private struct DeletedNotePreview: NSViewRepresentable {
    let note: Note
    let onClick: (NSWindow) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = NotesTextView()
        textView.isEditable = false
        textView.addGestureRecognizer(
            NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.click))
        )
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.automaticallyAdjustsContentInsets = false
        var insets = NotesEditor.chromeInsets
        insets.top = DeletedNoteBanner.top + DeletedNoteBanner.height
        scrollView.contentInsets = insets
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onClick = onClick
        (scrollView.documentView as? NotesTextView)?.apply(zoom: context.environment.notesZoom)
        guard context.coordinator.noteId != note.id, let textView = scrollView.documentView as? NotesTextView else {
            return
        }
        context.coordinator.noteId = note.id
        textView.textStorage?.setAttributedString(Bridge.fromMarkdown(note.text, zoom: textView.zoom))
    }

    @MainActor
    final class Coordinator: NSObject {
        var noteId: String?
        var onClick: (NSWindow) -> Void = { _ in }

        @objc func click(_ recognizer: NSClickGestureRecognizer) {
            if let window = recognizer.view?.window { onClick(window) }
        }
    }
}
