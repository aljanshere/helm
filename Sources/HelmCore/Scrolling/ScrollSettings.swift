import Foundation

extension Modifiers: Codable {}

/// How a smooth scroll moves. `step` is the least distance in points one wheel tick scrolls, `speed` multiplies the
/// tick's distance, and `duration` is the time in seconds the scroll takes to cover 95% of its distance.
public struct ScrollTuning: Codable, Hashable, Sendable {
    public static let stepRange = 1.0...300
    public static let speedRange = 1.0...10
    public static let durationRange = 0.1...1.0

    public var step: Double
    public var speed: Double
    public var duration: Double

    /// The defaults give a tick what step 40 and speed 1 gave it with the speed-up key held.
    public init(step: Double = 120, speed: Double = 3, duration: Double = 0.35) {
        self.step = step.clamped(to: Self.stepRange)
        self.speed = speed.clamped(to: Self.speedRange)
        self.duration = duration.clamped(to: Self.durationRange)
    }

    /// A stored value outside the ranges, such as a hand-edited one, is clamped on the way in.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            step: try container.decode(Double.self, forKey: .step),
            speed: try container.decode(Double.self, forKey: .speed),
            duration: try container.decode(Double.self, forKey: .duration)
        )
    }
}

public struct AxisFlags: Codable, Hashable, Sendable {
    public var vertical: Bool
    public var horizontal: Bool

    public init(vertical: Bool, horizontal: Bool) {
        self.vertical = vertical
        self.horizontal = horizontal
    }

    public static let both = AxisFlags(vertical: true, horizontal: true)
    public static let none = AxisFlags(vertical: false, horizontal: false)

    public var isAnyOn: Bool { vertical || horizontal }
}

/// What Helm does to a mouse wheel. Each flag names the wheel the user turns, so a scroll turned horizontal by its
/// modifier key keeps the vertical wheel's smoothing and direction.
public struct ScrollProfile: Codable, Hashable, Sendable {
    public var smooth: AxisFlags
    public var reverse: AxisFlags
    public var tuning: ScrollTuning

    public init(smooth: AxisFlags = .both, reverse: AxisFlags = .none, tuning: ScrollTuning = ScrollTuning()) {
        self.smooth = smooth
        self.reverse = reverse
        self.tuning = tuning
    }
}

/// The modifier held while scrolling for each effect, or nil for none.
public struct ScrollKeys: Codable, Hashable, Sendable {
    public var speedUp: Modifiers?
    public var noSmoothing: Modifiers?
    public var horizontal: Modifiers?

    public init(speedUp: Modifiers? = .opt, noSmoothing: Modifiers? = .cmd, horizontal: Modifiers? = .shift) {
        self.speedUp = speedUp
        self.noSmoothing = noSmoothing
        self.horizontal = horizontal
    }
}

/// An app's own profile, copied from the global one when the app is added, so a lookup is one read.
public struct AppScrollRule: Codable, Hashable, Sendable {
    public var bundleID: String
    public var profile: ScrollProfile

    public init(bundleID: String, profile: ScrollProfile) {
        self.bundleID = bundleID
        self.profile = profile
    }
}

public struct ScrollSettings: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var profile: ScrollProfile
    public var keys: ScrollKeys
    public var apps: [AppScrollRule]

    public init(
        isEnabled: Bool = false, profile: ScrollProfile = ScrollProfile(), keys: ScrollKeys = ScrollKeys(),
        apps: [AppScrollRule] = []
    ) {
        self.isEnabled = isEnabled
        self.profile = profile
        self.keys = keys
        self.apps = apps
    }

    /// The profile for the app the scroll goes to: its own rule, else the global profile.
    public func profile(for bundleID: String?) -> ScrollProfile {
        apps.first { $0.bundleID == bundleID }?.profile ?? profile
    }
}

extension SettingKey where Value == ScrollSettings {
    public static var mouseScrolling: Self {
        Self(
            name: "mouse_scrolling",
            defaultValue: ScrollSettings(),
            parse: { try? JSONDecoder().decode(ScrollSettings.self, from: Data($0.utf8)) },
            format: { value in
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                return (try? encoder.encode(value)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "{}"
            }
        )
    }
}

extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
