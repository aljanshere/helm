import Foundation
import HelmCore

/// `SACLockScreenImmediate` is private, so a macOS update can remove it; then Lock Screen fails instead of crashing.
enum LockScreen {
    private typealias LockFunction = @convention(c) () -> Int32
    private static let framework = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"

    static func lock() throws {
        guard let handle = dlopen(framework, RTLD_NOW), let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            throw SystemCommandError("Lock Screen Is Not Available on This macOS", reason: .lockScreenUnavailable)
        }
        let status = unsafeBitCast(symbol, to: LockFunction.self)()
        guard status == 0 else {
            throw SystemCommandError("Lock Screen Failed (\(status))", reason: .lockScreenFailed, status: status)
        }
    }
}
