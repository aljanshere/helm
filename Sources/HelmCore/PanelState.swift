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

    public init(searchHasText: Bool) {
        self.searchHasText = searchHasText
    }
}

public enum PopToRootKind: Equatable, Sendable {
    case `default`, immediate
}

public enum PanelEvent: Equatable, Sendable {
    case hotkey(Date)
    case resignedKey(toOwnChildWindow: Bool, at: Date)
    case escape(EscapeContext, at: Date)
    case close(PopToRootKind, at: Date)
    case commandRan(closesWindow: Bool, at: Date)
    case timerFired
}

public enum PanelEffect: Equatable, Sendable {
    case show, hide, clearSearch, popToRoot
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
            return (.hidden(popToRootAt: popAt), [.hide, .scheduleTimer(popAt)])
        }
        switch (self, event) {
        case (.hidden(let popToRootAt), .hotkey):
            return (.shown(actionRanAt: nil), popToRootAt == nil ? [.show] : [.cancelTimer, .show])
        case (.shown(let actionRanAt), .hotkey(let now)),
             (.shown(let actionRanAt), .resignedKey(toOwnChildWindow: false, let now)),
             (.shown(let actionRanAt), .close(.default, let now)):
            return hide(at: now, actionRanAt: actionRanAt)
        case (.shown(let actionRanAt), .escape(let context, let now)):
            return context.searchHasText ? (self, [.clearSearch]) : hide(at: now, actionRanAt: actionRanAt)
        case (.shown, .close(.immediate, _)):
            return (.hidden(popToRootAt: nil), [.hide, .popToRoot])
        case (.shown, .commandRan(closesWindow: true, let now)):
            return hide(at: now, actionRanAt: now)
        case (.shown, .commandRan(closesWindow: false, let now)):
            return (.shown(actionRanAt: now), [])
        case (.hidden(.some), .timerFired):
            return (.hidden(popToRootAt: nil), [.popToRoot])
        default:
            return (self, [])
        }
    }
}
