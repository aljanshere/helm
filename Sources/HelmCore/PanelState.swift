import Foundation

public enum PanelState: Equatable, Sendable {
    case hidden(popToRootAt: Date?)
    case shown(actionRanAt: Date?)

    public static let initial = PanelState.hidden(popToRootAt: nil)
    public static let minimumPopToRootDelayAtRoot: TimeInterval = 5
    public static let maximumPopToRootDelayAfterAction: TimeInterval = 15
    public static let recentActionWindow: TimeInterval = 2
}

public struct EscapeContext: Equatable, Sendable {
    public let searchHasText: Bool
    public let navigation: NavigationContext

    public init(searchHasText: Bool, navigation: NavigationContext = .root) {
        self.searchHasText = searchHasText
        self.navigation = navigation
    }
}

public enum PopToRootKind: Equatable, Sendable {
    case `default`, immediate
}

public enum PanelEvent: Equatable, Sendable {
    case hotkey(Date)
    case resignedKey(toOwnChildWindow: Bool, at: Date)
    case escape(EscapeContext, at: Date)
    case popToRootRequested
    case backspaceInEmptyField(NavigationContext)
    case close(PopToRootKind, at: Date)
    case commandRan(closesWindow: Bool, at: Date)
    /// A command that shows one of Helm's own windows, such as notes or Settings, which takes the keyboard.
    case helmWindowOpened(at: Date)
    /// Switch to Window on a window of the app `pid`, which gets the keyboard.
    case windowChosen(pid: pid_t, at: Date)
    case timerFired

    /// Where the keyboard goes when this event hides the panel. A resign already sent it where the user wanted, and a
    /// Helm window takes it on purpose.
    var focusOnHide: PanelEffect? {
        switch self {
        case .resignedKey, .helmWindowOpened: nil
        case .windowChosen(let pid, _): .focusApp(pid)
        default: .handFocusBack
        }
    }
}

public enum PanelEffect: Equatable, Sendable {
    case show, hide, clearSearch, popToRoot, popScreen
    /// Give the keyboard back to where it was before the panel showed, because a floating Helm window would take it.
    case handFocusBack
    /// Give the keyboard to the app `pid`, for the same reason.
    case focusApp(pid_t)
    case scheduleTimer(Date), cancelTimer
}

extension PanelState {
    public func reduce(_ event: PanelEvent, popToRootTimeout: TimeInterval = 90) -> (PanelState, [PanelEffect]) {
        func hide(at now: Date, actionRanAt: Date?) -> (PanelState, [PanelEffect]) {
            var delay = popToRootTimeout
            if let actionRanAt, now.timeIntervalSince(actionRanAt) < Self.recentActionWindow {
                delay = min(delay, Self.maximumPopToRootDelayAfterAction)
            }
            let popAt = now.addingTimeInterval(max(delay, Self.minimumPopToRootDelayAtRoot))
            let focus = event.focusOnHide.map { [$0] } ?? []
            return (.hidden(popToRootAt: popAt), [.hide] + focus + [.scheduleTimer(popAt)])
        }
        switch (self, event) {
        case (.hidden(let popToRootAt), .hotkey):
            return (.shown(actionRanAt: nil), popToRootAt == nil ? [.show] : [.cancelTimer, .show])
        case (.shown(let actionRanAt), .hotkey(let now)),
             (.shown(let actionRanAt), .resignedKey(toOwnChildWindow: false, let now)),
             (.shown(let actionRanAt), .close(.default, let now)):
            return hide(at: now, actionRanAt: actionRanAt)
        case (.shown(let actionRanAt), .escape(let context, let now)):
            return escape(context) ?? hide(at: now, actionRanAt: actionRanAt)
        case (.shown, .popToRootRequested):
            return (self, [.popToRoot])
        case (.shown, .backspaceInEmptyField(let navigation)):
            return (self, navigation == .root ? [] : [.popScreen])
        case (.shown, .close(.immediate, _)):
            return (.hidden(popToRootAt: nil), [.hide, .handFocusBack, .popToRoot])
        case (.shown, .commandRan(closesWindow: true, let now)), (.shown, .helmWindowOpened(let now)),
             (.shown, .windowChosen(_, let now)):
            return hide(at: now, actionRanAt: now)
        case (.shown, .commandRan(closesWindow: false, let now)):
            return (.shown(actionRanAt: now), [])
        case (.hidden(.some), .timerFired):
            return (.hidden(popToRootAt: nil), [.popToRoot])
        default:
            return (self, [])
        }
    }

    /// The Escape table below the ⌘K and IME rows; nil means hide.
    private func escape(_ context: EscapeContext) -> (PanelState, [PanelEffect])? {
        guard !context.searchHasText else { return (self, [.clearSearch]) }
        switch context.navigation {
        case .openedByHotkey: return (.hidden(popToRootAt: nil), [.hide, .handFocusBack, .popToRoot])
        case .pushed: return (self, [.popScreen])
        case .root: return nil
        }
    }
}
