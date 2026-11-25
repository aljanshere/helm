import Foundation

/// A no-view system command: one row of `allCases`. The App layer runs its `mechanism`, after a confirmation alert
/// when `confirmation` is set, and shows `successHUD` or the HUD its mechanism reports.
public struct SystemCommand: Hashable, Sendable {
    public let rawValue: String
    public let title: String
    public let symbol: String
    public let keywords: [String]
    /// Nil only for Set Volume, whose mechanism comes from its typed volume (`setVolume(typed:)`).
    public let mechanism: Mechanism?
    /// The alert before the command runs; nil runs it at once.
    public let confirmation: Confirmation?
    /// The HUD after a run, for a command whose mechanism reports no text of its own.
    public let successHUD: String?
    /// The one inline argument field, only on Set Volume.
    public let argument: LinkTemplate.Argument?

    /// A `confirmation` question asks in an alert titled with the command, with a button of the same name.
    init(
        _ rawValue: String, _ title: String, symbol: String, keywords: [String] = [], mechanism: Mechanism?,
        confirmation: String? = nil, alert: Confirmation? = nil, successHUD: String? = nil,
        argument: LinkTemplate.Argument? = nil
    ) {
        self.rawValue = rawValue
        self.title = title
        self.symbol = symbol
        self.keywords = keywords
        self.mechanism = mechanism
        self.confirmation = alert ?? confirmation.map { Confirmation(title: title, message: $0, button: title) }
        self.successHUD = successHUD
        self.argument = argument
    }

    public var confirmationMessage: String? { confirmation?.message }

    public enum Mechanism: Hashable, Sendable {
        /// `SACLockScreenImmediate` from the private `login.framework`.
        case lockScreen
        case appleEvent(AppleEvent)
        case process(executable: URL, arguments: [String])
        case openApplication(URL)
        /// Opens the file or folder in its default app, as Finder for a folder.
        case open(URL)
        /// The Core Audio mute property of the default output device.
        case toggleMute
        /// The Core Audio main volume of the default output device.
        case volume(VolumeChange)
        /// The hardware media key event, which the system routes to the app that plays.
        case mediaKey(MediaKey)
        case apps(AppGroupAction)
        /// Finder's `AppleShowAllFiles` preference, then a Finder relaunch so its windows follow.
        case toggleHiddenFiles
        /// The Window Manager's `GloballyEnabled` preference, which it watches.
        case toggleStageManager
        /// Unmounts and ejects every ejectable volume.
        case ejectAllDisks
    }

    public enum AppleEvent: Hashable, Sendable {
        case sleep
        case restart
        case shutDown
        case logOut
        case emptyTrash
        case toggleAppearance

        /// The bundle identifier of the app that receives the event.
        public var target: String {
            switch self {
            case .sleep, .toggleAppearance: "com.apple.systemevents"
            case .restart, .shutDown, .logOut: "com.apple.loginwindow"
            case .emptyTrash: "com.apple.finder"
            }
        }

        /// The AppleScript that sends the event; loginwindow takes the raw `kAERestart`, `kAEShutDown`, and
        /// `kAEReallyLogOut` codes.
        public var script: String {
            let body = switch self {
            case .sleep: "sleep"
            case .restart: "«event aevtrest»"
            case .shutDown: "«event aevtshut»"
            case .logOut: "«event aevtrlgo»"
            case .emptyTrash: "empty trash"
            case .toggleAppearance: "tell appearance preferences to set dark mode to not dark mode"
            }
            return "tell application id \"\(target)\" to \(body)"
        }
    }

    public enum VolumeChange: Hashable, Sendable {
        /// A percent from 0 to 100.
        case set(Int)
        case stepUp
        case stepDown

        /// A step moves the volume 5 points, from 0 to 1.
        public func applied(to volume: Double) -> Double {
            switch self {
            case .set(let percent): Double(percent) / 100
            case .stepUp: min(1, volume + 0.05)
            case .stepDown: max(0, volume - 0.05)
            }
        }
    }

    public enum MediaKey: Hashable, Sendable {
        case playPause, nextTrack, previousTrack
    }

    public enum AppGroupAction: Hashable, Sendable {
        case hideAllExceptFrontmost
        case unhideAll
        case quitAll
        case quitAllExceptFrontmost
        case restartFrontmost

        /// The apps the action hides, unhides, quits, or restarts, from the running regular apps. Never Helm, and a
        /// quit never Finder, which macOS keeps running.
        public func targets(
            among apps: [(pid: Int32, bundleID: String?)], frontmost: Int32?, helm: Int32
        ) -> [Int32] {
            let others = apps.map(\.pid).filter { $0 != helm }
            let quittable = apps.filter { $0.pid != helm && $0.bundleID != "com.apple.finder" }.map(\.pid)
            return switch self {
            case .unhideAll: others
            case .hideAllExceptFrontmost: others.filter { $0 != frontmost }
            case .quitAll: quittable
            case .quitAllExceptFrontmost: quittable.filter { $0 != frontmost }
            case .restartFrontmost: others.filter { $0 == frontmost }
            }
        }
    }

    public static let lockScreen = Self("lock-screen", "Lock Screen", symbol: "lock.fill", mechanism: .lockScreen)
    public static let sleep = Self("sleep", "Sleep", symbol: "moon.zzz.fill", mechanism: .appleEvent(.sleep))
    public static let sleepDisplays = Self(
        "sleep-displays", "Sleep Displays", symbol: "display",
        mechanism: .process(executable: URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
    )
    public static let restart = Self(
        "restart", "Restart", symbol: "arrow.clockwise", keywords: ["reboot"], mechanism: .appleEvent(.restart),
        confirmation: "Are you sure you want to restart your computer?"
    )
    public static let shutDown = Self(
        "shut-down", "Shut Down", symbol: "power", keywords: ["power off", "turn off"],
        mechanism: .appleEvent(.shutDown), confirmation: "Are you sure you want to shut down your computer?"
    )
    public static let logOut = Self(
        "log-out", "Log Out", symbol: "rectangle.portrait.and.arrow.right", keywords: ["sign out"],
        mechanism: .appleEvent(.logOut), confirmation: "Are you sure you want to log out?"
    )
    public static let startScreenSaver = Self(
        "start-screen-saver", "Start Screen Saver", symbol: "sparkles.tv",
        mechanism: .openApplication(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
    )
    public static let emptyTrash = Self(
        "empty-trash", "Empty Trash", symbol: "trash.fill", mechanism: .appleEvent(.emptyTrash),
        confirmation: "Are you sure you want to permanently erase the items in the Trash?"
    )
    public static let toggleSystemAppearance = Self(
        "toggle-system-appearance", "Toggle System Appearance", symbol: "circle.lefthalf.filled",
        keywords: ["dark mode", "light mode", "theme"], mechanism: .appleEvent(.toggleAppearance)
    )
    public static let toggleMute = Self(
        "toggle-mute", "Toggle Mute", symbol: "speaker.slash.fill", keywords: ["sound", "volume", "unmute"],
        mechanism: .toggleMute
    )
    public static let openTrash = Self(
        "open-trash", "Open Trash", symbol: "trash.fill",
        mechanism: .open(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash"))
    )
    public static let playPause = Self(
        "play-pause", "Play / Pause", symbol: "playpause.fill", mechanism: .mediaKey(.playPause)
    )
    public static let nextTrack = Self(
        "next-track", "Next Track", symbol: "forward.fill", mechanism: .mediaKey(.nextTrack),
        successHUD: "Playing next track"
    )
    public static let previousTrack = Self(
        "previous-track", "Previous Track", symbol: "backward.fill", mechanism: .mediaKey(.previousTrack),
        successHUD: "Playing previous track"
    )
    public static let turnVolumeUp = Self(
        "turn-volume-up", "Turn Volume Up", symbol: "speaker.plus.fill", mechanism: .volume(.stepUp)
    )
    public static let turnVolumeDown = Self(
        "turn-volume-down", "Turn Volume Down", symbol: "speaker.minus.fill", mechanism: .volume(.stepDown)
    )
    public static let setVolume = Self(
        "set-volume", "Set Volume", symbol: "speaker.wave.2.fill", mechanism: nil,
        argument: LinkTemplate.Argument(name: "Volume (0-100)", defaultValue: nil)
    )
    public static let setVolume0 = fixedVolume(0, symbol: "speaker.slash.fill")
    public static let setVolume25 = fixedVolume(25, symbol: "speaker.wave.2.fill")
    public static let setVolume50 = fixedVolume(50, symbol: "speaker.wave.2.fill")
    public static let setVolume75 = fixedVolume(75, symbol: "speaker.wave.2.fill")
    public static let setVolume100 = fixedVolume(100, symbol: "speaker.wave.2.fill")
    public static let hideAllAppsExceptFrontmost = Self(
        "hide-all-apps-except-frontmost", "Hide All Apps Except Frontmost", symbol: "eye.slash.fill",
        mechanism: .apps(.hideAllExceptFrontmost)
    )
    public static let unhideAllHiddenApps = Self(
        "unhide-all-hidden-apps", "Unhide All Hidden Apps", symbol: "eye.fill", mechanism: .apps(.unhideAll)
    )
    public static let quitAllApps = Self(
        "quit-all-apps", "Quit All Apps", symbol: "xmark", mechanism: .apps(.quitAll),
        alert: Confirmation(
            title: "Quit All Apps", message: "Are you sure you want to quit all apps?", button: "Quit All"
        )
    )
    public static let quitAllAppsExceptFrontmost = Self(
        "quit-all-apps-except-frontmost", "Quit All Apps Except Frontmost", symbol: "xmark",
        mechanism: .apps(.quitAllExceptFrontmost), alert: Confirmation(
            title: "Quit All Apps", message: "Are you sure you want to quit all apps except {app}?",
            button: "Quit All Except {app}"
        )
    )
    public static let restartFrontmostApp = Self(
        "restart-frontmost-app", "Restart Frontmost App", symbol: "arrow.triangle.2.circlepath",
        keywords: ["application", "relaunch", "reopen", "reload", "active app", "current app", "quit and reopen"],
        mechanism: .apps(.restartFrontmost)
    )
    public static let showDesktop = Self(
        "show-desktop", "Show Desktop", symbol: "menubar.dock.rectangle",
        mechanism: .process(
            executable: URL(fileURLWithPath: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control"),
            arguments: ["1"]
        )
    )
    public static let toggleHiddenFiles = Self(
        "toggle-hidden-files", "Toggle Hidden Files", symbol: "eye.circle", mechanism: .toggleHiddenFiles
    )
    public static let toggleStageManager = Self(
        "toggle-stage-manager", "Toggle Stage Manager", symbol: "squares.leading.rectangle",
        mechanism: .toggleStageManager
    )
    public static let ejectAllDisks = Self(
        "eject-all-disks", "Eject All Disks", symbol: "eject.fill", mechanism: .ejectAllDisks,
        successHUD: "Disks ejected"
    )

    public static let allCases: [Self] = [
        lockScreen, sleep, sleepDisplays, restart, shutDown, logOut, startScreenSaver, emptyTrash,
        toggleSystemAppearance, toggleMute, openTrash, playPause, nextTrack, previousTrack, turnVolumeUp,
        turnVolumeDown, setVolume, setVolume0, setVolume25, setVolume50, setVolume75, setVolume100,
        hideAllAppsExceptFrontmost, unhideAllHiddenApps, quitAllApps, quitAllAppsExceptFrontmost,
        restartFrontmostApp, showDesktop, toggleHiddenFiles, toggleStageManager, ejectAllDisks
    ]

    public static let table = allCases.map(\.command)

    private static func fixedVolume(_ percent: Int, symbol: String) -> Self {
        Self("set-volume-\(percent)", "Set Volume to \(percent)%", symbol: symbol, mechanism: .volume(.set(percent)))
    }

    public init?(_ id: CommandID) {
        guard id.raw.hasPrefix("helm."), let command = Self.allCases.first(where: { $0.id == id }) else { return nil }
        self = command
    }

    public var id: CommandID { CommandID("helm.\(rawValue)") }

    public var needsConfirmation: Bool { confirmationMessage != nil }

    public var command: Command {
        Command(
            id: id, title: title, subtitle: "System Actions", icon: .tile(symbol: symbol, group: .system),
            keywords: keywords, fallback: argument == nil ? .none : .takesQuery, arguments: argument.map { [$0] } ?? []
        )
    }

    /// Set Volume's mechanism for the typed text: a number from 0, rounded and capped at 100, with an optional
    /// trailing `%`. Nil for any other text.
    public static func setVolume(typed text: String) -> Mechanism? {
        var number = text.trimmingCharacters(in: .whitespaces)
        if number.hasSuffix("%") { number = String(number.dropLast()).trimmingCharacters(in: .whitespaces) }
        guard number.wholeMatch(of: /\d+(\.\d+)?/) != nil, let value = Double(number), value.isFinite else {
            return nil
        }
        return .volume(.set(Int(min(100, value).rounded())))
    }

    /// The HUD after a volume change, with the volume from 0 to 1 read back from the device.
    public static func volumeHUD(_ volume: Double) -> String {
        "Volume set to \(Int((volume * 100).rounded()))%"
    }

    public static func hiddenFilesHUD(shown: Bool) -> String {
        shown ? "Hidden files shown" : "Hidden files hidden"
    }
}

extension SystemCommand {
    public struct Confirmation: Hashable, Sendable {
        public let title: String
        public let message: String
        public let button: String

        /// Puts the front app's name where the text says `{app}`.
        public func naming(app: String) -> Self {
            Self(
                title: title, message: message.replacingOccurrences(of: "{app}", with: app),
                button: button.replacingOccurrences(of: "{app}", with: app)
            )
        }
    }
}

extension SystemCommand: CustomStringConvertible {
    public var description: String { rawValue }
}

/// A closed set of ids, so a failure report keeps the command as `\(code: command)`.
extension SystemCommand: RawRepresentable, CaseIterable {
    public init?(rawValue: String) {
        guard let command = Self.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = command
    }
}
