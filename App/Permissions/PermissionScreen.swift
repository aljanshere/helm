import AppKit
import HelmCore
import os

/// Pushed in place of a command that needs a permission Helm lacks. It polls the permission every 0.3 s only while
/// it is on screen, and calls `onGranted` once when the permission arrives.
final class PermissionScreen: NSViewController, PushedScreen {
    private static let pollInterval: TimeInterval = 0.3
    private static let log = Logger(subsystem: "com.aljan.helm", category: "permissions")

    let navigationTitle: String
    let icon: HelmCore.IconRef
    var onGranted: () -> Void = {}
    private let permission: Permission
    private var timer: Timer?
    private var isObservingOcclusion = false

    init(command: Command?, permission: Permission) {
        navigationTitle = command?.title ?? permission.title
        icon = command?.icon ?? .symbol("lock.shield")
        self.permission = permission
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let container = VisibilityView()
        container.onChange = { [unowned self] in updatePolling() }
        let image = SymbolImageView()
        image.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 48, weight: .ultraLight)
        image.contentTintColor = Tokens.textTertiary
        let title = NSTextField(labelWithAttributedString: NSAttributedString(
            string: "Helm Needs \(permission.title) Access", attributes: Tokens.bodyText
        ))
        let message = NSTextField(wrappingLabelWithString: "Turn on Helm in System Settings › Privacy & Security › "
            + "\(permission.title). The command runs as soon as access is granted.")
        message.font = Tokens.inter(size: 13, weight: 400)
        message.textColor = Tokens.textSecondary
        message.alignment = .center
        message.preferredMaxLayoutWidth = 420
        let button = NSButton(title: "Open System Settings", target: self, action: #selector(openSettings))
        button.setAccessibilityIdentifier("helm.permission.open")
        let stack = NSStackView(views: [image, title, message, button])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(24, after: image)
        stack.setCustomSpacing(20, after: message)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setAccessibilityIdentifier("helm.permission")
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        view = container
    }

    @objc func openSettings() {
        PermissionCenter.openSettings(for: permission)
    }

    @objc private func updatePolling() {
        let isShowing = view.window?.occlusionState.contains(.visible) == true && !view.isHiddenOrHasHiddenAncestor
        if let window = view.window, !isObservingOcclusion {
            isObservingOcclusion = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(updatePolling), name: NSWindow.didChangeOcclusionStateNotification,
                object: window
            )
        }
        guard isShowing != (timer != nil) else { return }
        timer?.invalidate()
        timer = nil
        Self.log.notice("permission.polling \(isShowing ? "on" : "off", privacy: .public)")
        guard isShowing else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    private func poll() {
        guard PermissionCenter.isGranted(permission) else { return }
        timer?.invalidate()
        timer = nil
        Self.log.notice("permission.granted \(self.permission.title, privacy: .public)")
        onGranted()
    }
}

/// Reports every change that can show or hide the screen: moving into or out of a window, and being hidden.
private final class VisibilityView: NSView {
    var onChange: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onChange()
    }

    override func viewDidHide() {
        super.viewDidHide()
        onChange()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        onChange()
    }
}
