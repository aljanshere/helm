import Foundation

/// The ten no-view system commands. The App layer runs each one's `mechanism`, after a confirmation alert when
/// `confirmationMessage` is set.
public enum SystemCommand: String, CaseIterable, Sendable {
    case lockScreen = "lock-screen"
    case sleep
    case sleepDisplays = "sleep-displays"
    case restart
    case shutDown = "shut-down"
    case logOut = "log-out"
    case startScreenSaver = "start-screen-saver"
    case emptyTrash = "empty-trash"
    case toggleSystemAppearance = "toggle-system-appearance"
    case toggleMute = "toggle-mute"

    public enum Mechanism: Hashable, Sendable {
        /// `SACLockScreenImmediate` from the private `login.framework`.
        case lockScreen
        case appleEvent(AppleEvent)
        case process(executable: URL, arguments: [String])
        case openApplication(URL)
        /// The Core Audio mute property of the default output device.
        case toggleMute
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

    public static let table = allCases.map(\.command)

    public init?(_ id: CommandID) {
        guard id.raw.hasPrefix("helm.") else { return nil }
        self.init(rawValue: String(id.raw.dropFirst("helm.".count)))
    }

    public var id: CommandID { CommandID("helm.\(rawValue)") }

    public var title: String {
        switch self {
        case .lockScreen: "Lock Screen"
        case .sleep: "Sleep"
        case .sleepDisplays: "Sleep Displays"
        case .restart: "Restart"
        case .shutDown: "Shut Down"
        case .logOut: "Log Out"
        case .startScreenSaver: "Start Screen Saver"
        case .emptyTrash: "Empty Trash"
        case .toggleSystemAppearance: "Toggle System Appearance"
        case .toggleMute: "Toggle Mute"
        }
    }

    public var symbol: String {
        switch self {
        case .lockScreen: "lock.fill"
        case .sleep: "moon.zzz.fill"
        case .sleepDisplays: "display"
        case .restart: "arrow.clockwise"
        case .shutDown: "power"
        case .logOut: "rectangle.portrait.and.arrow.right"
        case .startScreenSaver: "sparkles.tv"
        case .emptyTrash: "trash.fill"
        case .toggleSystemAppearance: "circle.lefthalf.filled"
        case .toggleMute: "speaker.slash.fill"
        }
    }

    public var keywords: [String] {
        switch self {
        case .restart: ["reboot"]
        case .shutDown: ["power off", "turn off"]
        case .logOut: ["sign out"]
        case .toggleSystemAppearance: ["dark mode", "light mode", "theme"]
        case .toggleMute: ["sound", "volume", "unmute"]
        default: []
        }
    }

    public var mechanism: Mechanism {
        switch self {
        case .lockScreen: .lockScreen
        case .sleep: .appleEvent(.sleep)
        case .sleepDisplays:
            .process(executable: URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
        case .restart: .appleEvent(.restart)
        case .shutDown: .appleEvent(.shutDown)
        case .logOut: .appleEvent(.logOut)
        case .startScreenSaver:
            .openApplication(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
        case .emptyTrash: .appleEvent(.emptyTrash)
        case .toggleSystemAppearance: .appleEvent(.toggleAppearance)
        case .toggleMute: .toggleMute
        }
    }

    /// The question the confirmation alert asks before the command runs; nil runs it at once.
    public var confirmationMessage: String? {
        switch self {
        case .restart: "Are you sure you want to restart your computer?"
        case .shutDown: "Are you sure you want to shut down your computer?"
        case .logOut: "Are you sure you want to log out?"
        case .emptyTrash: "Are you sure you want to permanently erase the items in the Trash?"
        case .lockScreen, .sleep, .sleepDisplays, .startScreenSaver, .toggleSystemAppearance, .toggleMute: nil
        }
    }

    public var needsConfirmation: Bool { confirmationMessage != nil }

    public var command: Command {
        Command(
            id: id, title: title, subtitle: "System", icon: .tile(symbol: symbol, group: .system), keywords: keywords
        )
    }
}
