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
    }

    private(set) var current: Toast?
    @ObservationIgnored private var nextID = 0

    /// A failure is also reported with its title, which is always Helm's own text; the message may hold a file name.
    public func show(title: String, message: String? = nil, variant: ToastVariant, fileID: String = #fileID,
                     function: String = #function, line: Int = #line) {
        if variant == .failure {
            let site = ErrorReport.Frame(fileID: fileID, function: function, line: line)
            ErrorReports.record(.toast, .warning, ReportMessage(stringLiteral: Scrubber.scrub(title)), site: site)
        }
        nextID += 1
        let id = nextID
        current = Toast(id: id, title: title, message: message, variant: variant)
        Task {
            try? await Task.sleep(for: .seconds(3))
            if current?.id == id { current = nil }
        }
    }
}

/// InWindowToasts: a centred pill 40 pt below the notes window's top.
struct ToastHost: View {
    private let center = ToastCenter.shared

    var body: some View {
        if let toast = center.current {
            HStack(spacing: 6) {
                icon(toast.variant)
                VStack(alignment: .leading, spacing: 2) {
                    Text(toast.title).font(.system(size: 13)).lineLimit(1)
                    if let message = toast.message {
                        Text(message).font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular.tint(.black.opacity(0.4)), in: .rect(cornerRadius: 12))
            .padding(.horizontal, 56)
            .padding(.top, 40)
            .allowsHitTesting(false)
            .id(toast.id)
        }
    }

    private func icon(_ variant: ToastVariant) -> some View {
        switch variant {
        case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failure: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
        }
    }
}
