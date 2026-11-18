/// Where a paste goes: the window or app that had the keyboard before Helm's launcher took it. A floating notes window
/// is a nonactivating panel, so it can hold the keyboard while another app stays frontmost.
public enum PasteTarget<Window: AnyObject, App> {
    case window(Window)
    case app(App)

    /// `keyWindow` is Helm's own key window and wins over the frontmost app; `otherApp` is the frontmost app when it is
    /// not Helm. Nil when neither had the keyboard.
    public init?(keyWindow: Window?, otherApp: App?) {
        if let keyWindow {
            self = .window(keyWindow)
        } else if let otherApp {
            self = .app(otherApp)
        } else {
            return nil
        }
    }

    /// Whether ⌘V would reach the target now. An app gets keys only while no Helm window holds key.
    public func hasKeys(keyWindow: Window?, isFrontmost: (App) -> Bool) -> Bool {
        switch self {
        case .window(let window): keyWindow === window
        case .app(let app): keyWindow == nil && isFrontmost(app)
        }
    }
}
