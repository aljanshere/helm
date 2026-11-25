import AppKit
import SwiftUI

struct InformationRow {
    let label: String
    let value: String
    var icon: NSImage?
}

/// The Information list under a detail pane's preview: one row a fact, on alternate fills.
struct InformationList: View {
    /// Fg 2 %, so a striped row reads 34 over the dark pane's 30 and 241 over the light pane's 246 [V helm-vm2].
    private static let stripe = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return (isDark ? NSColor.white : NSColor.black).withAlphaComponent(0.02)
    }

    let rows: [InformationRow]
    /// Each value's Accessibility identifier is this prefix, a dot, and its label.
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Information")
                .font(.custom("InterVariable", size: 11))
                .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                .padding(.leading, 8)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.label) { index, row in
                    HStack(spacing: 6) {
                        Text(row.label).foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        Spacer(minLength: 16)
                        if let icon = row.icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        Text(row.value)
                            .foregroundStyle(Color(nsColor: Tokens.textPrimary))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("\(identifier).\(row.label)")
                    }
                    .font(.custom("InterVariable", size: 11))
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: index.isMultiple(of: 2) ? Self.stripe : .clear))
                    )
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
}
