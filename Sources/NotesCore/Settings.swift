import ErrorReports
import Foundation
import Observation
import os

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

/// ui.ts `EscapeBehavior`: what Escape does in the notes window outside the find bar.
public enum EscapeBehavior: String, Sendable {
    case losesFocus, closesWindow
}

/// Zoom, Esc behavior and the window position and size, over the `settings` table.
/// A failed write is logged; the in-memory value stays.
@MainActor @Observable
public final class Settings {
    @ObservationIgnored private let repository: NotesRepository

    public var zoom: Double {
        didSet { save("zoom", String(zoom)) }
    }

    public var escapeBehavior: EscapeBehavior {
        didSet { save("escapeBehavior", escapeBehavior.rawValue) }
    }

    /// The notes window's top-left corner (`window.x`/`window.y`); nil until the window was first hidden.
    public var windowOrigin: CGPoint? {
        didSet {
            guard let windowOrigin else { return }
            save("window.x", String(Double(windowOrigin.x)))
            save("window.y", String(Double(windowOrigin.y)))
        }
    }

    /// The notes window's frame size (`window.width`/`window.height`); nil until the window was first hidden.
    public var windowSize: CGSize? {
        didSet {
            guard let windowSize else { return }
            save("window.width", String(Double(windowSize.width)))
            save("window.height", String(Double(windowSize.height)))
        }
    }

    public init(repository: NotesRepository) throws {
        self.repository = repository
        zoom = Zoom.clamp(try repository.settingsGet(key: "zoom").flatMap(Double.init))
        escapeBehavior = try repository.settingsGet(key: "escapeBehavior").flatMap(EscapeBehavior.init) ?? .closesWindow
        let left = try repository.settingsGet(key: "window.x").flatMap(Double.init)
        let top = try repository.settingsGet(key: "window.y").flatMap(Double.init)
        windowOrigin = if let left, let top { CGPoint(x: left, y: top) } else { nil }
        let width = try repository.settingsGet(key: "window.width").flatMap(Double.init)
        let height = try repository.settingsGet(key: "window.height").flatMap(Double.init)
        windowSize = if let width, let height { CGSize(width: width, height: height) } else { nil }
    }

    /// Moves a window position stored in `UserDefaults` by earlier builds into the table, once.
    public func migrateWindowOrigin(from defaults: UserDefaults) {
        guard let left = defaults.object(forKey: "window.x") as? Double,
              let top = defaults.object(forKey: "window.y") as? Double
        else { return }
        if windowOrigin == nil { windowOrigin = CGPoint(x: left, y: top) }
        defaults.removeObject(forKey: "window.x")
        defaults.removeObject(forKey: "window.y")
    }

    private func save(_ key: String, _ value: String) {
        do {
            try repository.settingsSet(key: key, value: value)
        } catch {
            log.reportError("Could not save setting \(key, privacy: .public): \(error, privacy: .public)")
        }
    }
}
