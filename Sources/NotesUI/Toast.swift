import ErrorReports
import NotesCore
import SwiftUI

/// toast.tsx: one toast at a time in the notes window; a new one replaces the current, each dismisses after 3 s.
@MainActor @Observable
public final class ToastCenter {
    public static let shared = ToastCenter()

    struct Toast {
        let id: Int
        let title: String
        let message: String?
        let variant: ToastVariant
        /// An SF Symbol drawn in the accent colour instead of the variant's icon.
        let symbol: String?
    }

    private(set) var current: Toast?
    @ObservationIgnored private var nextID = 0

    /// A failure is also reported with its title's literal text; the message may hold a file name, so it never is.
    public func show(title: ReportMessage, message: String? = nil, variant: ToastVariant, symbol: String? = nil,
                     fileID: StaticString = #fileID, function: StaticString = #function, line: Int = #line) {
        if variant == .failure {
            let site = ErrorReport.Frame(fileID: fileID, function: function, line: line)
            ErrorReports.record(.toast, .warning, title, site: site)
        }
        nextID += 1
        let id = nextID
        current = Toast(id: id, title: title.shown, message: message, variant: variant, symbol: symbol)
        Task {
            try? await Task.sleep(for: .seconds(3))
            if current?.id == id { current = nil }
        }
    }
}

/// A capsule centred in the notes window.
struct ToastHost: View {
    private let center = ToastCenter.shared

    var body: some View {
        if let toast = center.current {
            HStack(spacing: 6) {
                icon(toast)
                VStack(alignment: .leading, spacing: 2) {
                    Text(toast.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    if let message = toast.message {
                        Text(message).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect(.regular.tint(tint(toast)), in: .capsule)
            .padding(.horizontal, 56)
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
            .id(toast.id)
        }
    }

    private func tint(_ toast: ToastCenter.Toast) -> Color {
        toast.symbol == nil ? .black.opacity(0.4) : Theme.accent.opacity(0.18)
    }

    @ViewBuilder
    private func icon(_ toast: ToastCenter.Toast) -> some View {
        if let symbol = toast.symbol {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
        } else {
            switch toast.variant {
            case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .failure: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            }
        }
    }
}
