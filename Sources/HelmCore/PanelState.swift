import Foundation

public enum PanelState: Equatable, Sendable {
    case hidden(popToRootAt: Date?)
    case shown

    public static let initial = PanelState.hidden(popToRootAt: nil)
    public static let minimumPopToRootDelayAtRoot: TimeInterval = 5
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
    case timerFired
}

public enum PanelEffect: Equatable, Sendable {
    case show, hide, clearSearch, popToRoot
    case scheduleTimer(Date), cancelTimer
}

extension PanelState {
    public func reduce(_ event: PanelEvent, popToRootTimeout: TimeInterval = 90) -> (PanelState, [PanelEffect]) {
        func hide(at now: Date) -> (PanelState, [PanelEffect]) {
            let popAt = now.addingTimeInterval(max(popToRootTimeout, Self.minimumPopToRootDelayAtRoot))
            return (.hidden(popToRootAt: popAt), [.hide, .scheduleTimer(popAt)])
        }
        switch (self, event) {
        case (.hidden(let popToRootAt), .hotkey):
            return (.shown, popToRootAt == nil ? [.show] : [.cancelTimer, .show])
        case (.shown, .hotkey(let now)),
             (.shown, .resignedKey(toOwnChildWindow: false, let now)),
             (.shown, .close(.default, let now)):
            return hide(at: now)
        case (.shown, .escape(let context, let now)):
            return context.searchHasText ? (self, [.clearSearch]) : hide(at: now)
        case (.shown, .close(.immediate, _)):
            return (.hidden(popToRootAt: nil), [.hide, .popToRoot])
        case (.hidden(.some), .timerFired):
            return (.hidden(popToRootAt: nil), [.popToRoot])
        default:
            return (self, [])
        }
    }
}
