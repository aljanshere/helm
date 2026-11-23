import AppKit

/// A borderless panel has no close button, so AppKit disables File > Close (⌘W, and ⌘Q in Helm's menu) for it, even
/// with `.closable`. This panel keeps Close enabled and runs `onClose` for it.
open class ClosablePanel: NSPanel {
    public var onClose: () -> Void = {}

    override open func performClose(_ sender: Any?) {
        onClose()
    }

    override open func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(performClose(_:)) || super.validateMenuItem(item)
    }
}
