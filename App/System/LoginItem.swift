import ErrorReports
import os
import ServiceManagement

/// Launch at Login, shared by Settings and onboarding. The user can change it in System Settings, so callers read
/// `isEnabled` each time they show it.
enum LoginItem {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "settings")

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns the status macOS reports afterwards, which can differ from `isOn` when it refused.
    static func set(_ isOn: Bool) -> Bool {
        let service = SMAppService.mainApp
        guard isOn != isEnabled else { return isOn }
        do {
            if isOn {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            log.reportError("login_item \(isOn ? "register" : "unregister", privacy: .public) failed: \(error)")
        }
        log.notice("login_item status=\(name(of: service.status), privacy: .public)")
        return isEnabled
    }

    private static func name(of status: SMAppService.Status) -> String {
        switch status {
        case .enabled: "enabled"
        case .notRegistered: "notRegistered"
        case .requiresApproval: "requiresApproval"
        case .notFound: "notFound"
        @unknown default: "unknown"
        }
    }
}
