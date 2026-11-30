import AppKit
import ErrorReports
import os
import NotesCore
import SwiftUI

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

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
    /// The pointer is over the window: its controls show.
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                NotesEditor(store: store, onFold: onContentChange)
            }
        }
            .overlay {
                EdgeBlur(top: edges.top.upperBound, bottom: edges.bottom.upperBound, radius: 4 * CGFloat(settings.zoom))
                    .allowsHitTesting(false)
            }
            .mask { EdgeFade(top: edges.top, bottom: edges.bottom) }
            .overlay(alignment: .top) {
                Text(Format.untitled((preview ?? store.currentNote)?.title))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.foreground.opacity(0.66))
                    .lineLimit(1)
                    .padding(.horizontal, 124)
                    .frame(maxWidth: .infinity)
                    .frame(height: NotesChrome.size + NotesChrome.inset * 2)
                    .zoomed(by: settings)
            }
            .overlay(alignment: .top) {
                if isHovered {
                    TopChrome(onAction: onAction, onOpenPanel: onOpenPanel)
                        .zoomed(by: settings)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                if let preview {
                    DeletedNoteBanner { restore(preview) }
                }
            }
            .overlay(alignment: .bottom) {
                if preview == nil {
                    BottomBar(isHovered: isHovered, shareText: store.currentNote?.text ?? "", onAction: onAction)
                        .zoomed(by: settings)
                }
            }
            .overlay(alignment: .topTrailing) {
                ZStack {
                    if preview == nil, find.isVisible {
                        findBar.transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : NotesChrome.fade, value: find.isVisible)
            }
            .overlay(alignment: .topLeading) {
                if preview == nil, !EmojiSuggestions.shared.items.isEmpty {
                    EmojiSuggestionsRow(model: .shared)
                }
            }
            .overlay(alignment: .top) { ToastHost() }
            .tint(Theme.accent)
            .clipShape(.rect(cornerRadius: Theme.windowRadius, style: .continuous))
            .ignoresSafeArea()
            .background(PointerHover { hovering in
                withAnimation(reduceMotion ? nil : NotesChrome.fade) { isHovered = hovering }
            })
            .environment(\.notesZoom, settings.zoom)
            .onAppear(perform: onContentChange)
            .onChange(of: store.currentNote?.id, onContentChange)
            .onChange(of: preview?.id, onContentChange)
            .onChange(of: settings.zoom, onContentChange)
            .onReceive(NotificationCenter.default.publisher(for: NSText.didChangeNotification)) {
                if $0.object is NotesTextView { onContentChange() }
            }
    }

    /// How far from the top and bottom edges the text fades in: clear up to the range's start, opaque from its end,
    /// which is the scroll view's content inset. The editor's fade starts below the title and bar glyphs; the deleted
    /// preview cuts the text at its banner's divider, because the banner's text sits right above it.
    private var edges: (top: ClosedRange<CGFloat>, bottom: ClosedRange<CGFloat>) {
        let insets = NotesEditor.chromeInsets
        if store.previewingDeletedNote != nil {
            let banner = DeletedNoteBanner.top + DeletedNoteBanner.height
            return (banner ... banner, insets.bottom / 2 ... insets.bottom)
        }
        let zoom = CGFloat(settings.zoom)
        return (insets.top / 2 * zoom ... insets.top * zoom, insets.bottom / 2 * zoom ... insets.bottom * zoom)
    }

    /// Fades in and out with the window's other chrome, or shows and hides at once under Reduce Motion.
    private var findBar: some View {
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

    /// commands.ts `restoreDeletedNote`; opening the restored note ends the preview.
    private func restore(_ note: Note) {
        Task {
            do {
                try await store.restoreNote(note.id)
            } catch {
                log.reportError("Could not restore note: \(error, privacy: .public)")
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

/// The text's alpha over the scroll view: clear at each edge, fading in across `top` and `bottom` (distances from
/// that edge), so the title and the bottom bar read over scrolled text. `EdgeBlur` blurs the text from each edge to the
/// end of its band.
private struct EdgeFade: View {
    let top: ClosedRange<CGFloat>
    let bottom: ClosedRange<CGFloat>

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: top.lowerBound)
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: top.upperBound - top.lowerBound)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: bottom.upperBound - bottom.lowerBound)
            Color.clear.frame(height: bottom.lowerBound)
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
