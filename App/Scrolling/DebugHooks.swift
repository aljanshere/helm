import Foundation
import os

/// Hooks for verify runs only, on when Helm starts with `HELM_DEBUG_HOOKS=1`. The block-main notification sleeps the
/// main thread for 2 s, so a lane can show that the event taps keep working while main is busy.
@MainActor
enum DebugHooks {
    static let blockMain = Notification.Name("com.aljan.helm.debug.block-main")
    private nonisolated static let log = Logger(subsystem: "com.aljan.helm", category: "debug")

    static func install(environment: [String: String]) {
        guard environment["HELM_DEBUG_HOOKS"] == "1" else { return }
        _ = DistributedNotificationCenter.default().addObserver(forName: blockMain, object: nil, queue: .main) { _ in
            log.notice("debug.block_main start")
            Thread.sleep(forTimeInterval: 2)
            log.notice("debug.block_main end")
        }
        log.notice("debug.hooks installed")
    }
}
