import AppKit
import HelmCore
import os

@MainActor
final class ActivationPolicy {
    private let log = Logger(subsystem: "com.aljan.helm", category: "app")
    private var tokens = PolicyTokens()
    private var menuBarOwner: NSKeyValueObservation?

    init() {
        let workspace = NSWorkspace.shared
        menuBarOwner = workspace.observe(\.menuBarOwningApplication, options: [.initial]) { [weak self] workspace, _ in
            let owns = workspace.menuBarOwningApplication?.processIdentifier == getpid()
            DispatchQueue.main.async { self?.update { $0.ownsMenuBar = owns } }
        }
    }

    func update(_ change: (inout PolicyTokens) -> Void) {
        let before = tokens.policy
        change(&tokens)
        guard tokens.policy != before else { return }
        NSApp.setActivationPolicy(tokens.policy == .regular ? .regular : .accessory)
        log.notice("activation_policy=\(self.tokens.policy.rawValue, privacy: .public)")
    }
}
