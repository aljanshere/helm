import AppKit
import HelmCore
import os

@MainActor
final class ActivationPolicy {
    private let log = Logger(subsystem: "com.aljan.helm", category: "app")
    private var tokens = PolicyTokens()

    func update(_ change: (inout PolicyTokens) -> Void) {
        let before = tokens.policy
        change(&tokens)
        guard tokens.policy != before else { return }
        NSApp.setActivationPolicy(tokens.policy == .regular ? .regular : .accessory)
        log.notice("activation_policy=\(self.tokens.policy.rawValue, privacy: .public)")
    }
}
