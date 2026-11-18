import AppKit
import HelmCore
import Quartz

/// Previews one file in the shared Quick Look panel. The launcher stays key, so Esc, ⌘Y, and the arrows keep going
/// to Helm.
@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    private(set) var url: URL?

    var isShowing: Bool {
        url != nil && QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible
    }

    func toggle(_ url: URL, above window: NSWindow) {
        if isShowing, self.url == url {
            close()
            return
        }
        self.url = url
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        // An activating preview leaves no key window over the other app, so the launcher would hide.
        panel.styleMask.insert(.nonactivatingPanel)
        panel.becomesKeyOnlyIfNeeded = true
        panel.reloadData()
        panel.orderFront(nil)
    }

    func close() {
        guard url != nil else { return }
        url = nil
        guard QLPreviewPanel.sharedPreviewPanelExists() else { return }
        QLPreviewPanel.shared().orderOut(nil)
    }

    /// The preview belongs to the selected row, so selecting another row or leaving the screen closes it.
    func close(unlessPreviewing item: RootItem?) {
        guard let url else { return }
        if case .file(let file)? = item?.kind, file.url == url { return }
        close()
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { url == nil ? 0 : 1 }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { url as NSURL? }
    }
}

/// Quick Look asks the key window's responder chain, which ends at the launcher's delegate, for its controller.
extension PanelController {
    /// The Quick Look panel takes key when it shows. Key goes back to the launcher, so its keys keep working; a
    /// resign to any other window is a real focus loss.
    func takeKeyBackFromQuickLook() {
        DispatchQueue.main.async { [self] in
            guard QLPreviewPanel.shared().isKeyWindow else {
                return send(.resignedKey(toOwnChildWindow: false, at: Date()))
            }
            panel.makeKey()
        }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = quickLook
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
    }
}
