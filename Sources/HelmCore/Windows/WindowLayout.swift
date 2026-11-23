import CoreGraphics
import Foundation

public struct WindowLayoutID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }

    static func make(at date: Date) -> WindowLayoutID {
        WindowLayoutID(ulid(at: date))
    }
}

/// A display by its CoreGraphics UUID, which stays the same when displays are rearranged or plugged in another order.
/// The name is for the editor and for errors.
public struct DisplayRef: Codable, Hashable, Sendable {
    public let uuid: String
    public let name: String

    public init(uuid: String, name: String) {
        self.uuid = uuid
        self.name = name
    }
}

/// A connected display and its visible frame, in Cocoa screen coordinates.
public struct Display: Equatable, Sendable {
    public let ref: DisplayRef
    public let visibleFrame: CGRect

    public init(ref: DisplayRef, visibleFrame: CGRect) {
        self.ref = ref
        self.visibleFrame = visibleFrame
    }
}

/// A named set of app windows placed at once, each on its own display.
public struct WindowLayout: Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var bundleID: String
        /// Kept so an error can name an app that is no longer installed.
        public var appName: String
        public var region: WindowCommand
        public var display: DisplayRef

        public init(bundleID: String, appName: String, region: WindowCommand, display: DisplayRef) {
            self.bundleID = bundleID
            self.appName = appName
            self.region = region
            self.display = display
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            bundleID = try container.decode(String.self, forKey: .bundleID)
            appName = try container.decode(String.self, forKey: .appName)
            region = try container.decode(WindowCommand.self, forKey: .region)
            display = try container.decode(DisplayRef.self, forKey: .display)
            guard WindowLayout.regions.contains(region) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .region, in: container, debugDescription: "\(region) is not a layout region"
                )
            }
        }

        /// The frame a tiling command gives on the entry's display, found by UUID; nil when it is not connected.
        public func frame(among displays: [Display]) -> CGRect? {
            guard let visible = displays.first(where: { $0.ref.uuid == display.uuid })?.visibleFrame else { return nil }
            return region.frame(window: visible, screens: [visible])
        }
    }

    /// The commands an entry can use: the ones with a fixed tile, and Maximize.
    public static let regions = WindowCommand.allCases.filter { $0.tile != nil } + [.maximize]
    /// As many as the editor shows in the launcher panel.
    public static let maxEntries = 5

    public let id: WindowLayoutID
    public var name: String
    public var entries: [Entry]

    public init(id: WindowLayoutID, name: String, entries: [Entry]) {
        self.id = id
        self.name = name
        self.entries = entries
    }

    public var itemID: ItemID { ItemID("layout:\(id.raw)") }

    /// An on-screen window that Save Current Layout turns into an entry.
    public struct ShownWindow: Equatable, Sendable {
        public let bundleID: String
        public let appName: String
        public let frame: CGRect

        public init(bundleID: String, appName: String, frame: CGRect) {
            self.bundleID = bundleID
            self.appName = appName
            self.frame = frame
        }
    }

    /// One entry per app for the front window of each, front first, up to `maxEntries`. Each entry takes the display
    /// holding the window's middle (else the first display) and the region whose edges lie closest to the window's.
    public static func entries(capturing windows: [ShownWindow], displays: [Display]) -> [Entry] {
        var seen: Set<String> = []
        let front = windows.filter { seen.insert($0.bundleID).inserted }
        return front.prefix(maxEntries).compactMap { window in
            let middle = CGPoint(x: window.frame.midX, y: window.frame.midY)
            guard let display = displays.first(where: { $0.visibleFrame.contains(middle) }) ?? displays.first,
                  let region = regions.min(by: { lhs, rhs in
                      distance(lhs, to: window.frame, on: display) < distance(rhs, to: window.frame, on: display)
                  }) else { return nil }
            return Entry(bundleID: window.bundleID, appName: window.appName, region: region, display: display.ref)
        }
    }

    private static func distance(_ region: WindowCommand, to frame: CGRect, on display: Display) -> CGFloat {
        let visible = display.visibleFrame
        guard let tile = region.frame(window: visible, screens: [visible]) else { return .infinity }
        return abs(tile.minX - frame.minX) + abs(tile.maxX - frame.maxX) + abs(tile.minY - frame.minY)
            + abs(tile.maxY - frame.maxY)
    }
}

/// Why an entry was not placed. Applying places every other entry.
public enum LayoutProblem: Equatable, Sendable {
    case appNotInstalled(String)
    case displayNotConnected(String)
    case noWindow(String)
    case couldNotMove(String)

    public var message: String {
        switch self {
        case .appNotInstalled(let app): "\(app) Is Not Installed"
        case .displayNotConnected(let display): "\(display) Is Not Connected"
        case .noWindow(let app): "\(app) Has No Window"
        case .couldNotMove(let app): "Could Not Move \(app)"
        }
    }

    /// The HUD after applying: the first problem and how many more, or "Layout Applied".
    public static func summary(_ problems: [LayoutProblem]) -> String {
        guard let first = problems.first else { return "Layout Applied" }
        return problems.count == 1 ? first.message : "\(first.message) (+\(problems.count - 1) More)"
    }
}
