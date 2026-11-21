import AppKit
import HelmCore
import SwiftUI

/// The features step's media: two columns of cards, one per Helm feature, that rise into place when the step opens.
struct FeatureCards: View {
    private struct Card {
        let title: String
        let hero: [HelmCore.IconRef]
        /// Launcher rows drawn faintly behind the hero, as the feature's own list would show them.
        let rows: [String]
    }

    private static let apps = ["/System/Library/CoreServices/Finder.app", "/Applications/Safari.app",
                               "/System/Applications/System Settings.app"]
    private static let cards = [
        Card(title: "App Launcher", hero: apps.map { .file(URL(fileURLWithPath: $0)) },
             rows: ["Finder", "Safari", "System Settings"]),
        Card(title: "File Search", hero: [FileCommands.icon], rows: ["Search Files", "Recent Files", "Downloads"]),
        Card(title: "Calculator", hero: [.tile(symbol: "plus.forwardslash.minus", group: .helm)],
             rows: ["12 × 34 = 408", "100 USD in EUR", "5 km in miles"]),
        Card(title: "Emoji", hero: [.tile(symbol: "face.smiling", group: .emoji)],
             rows: ["Search Emoji", "Smileys", "Animals and Nature"]),
        Card(title: "Clipboard History", hero: [ClipboardCommands.icon],
             rows: ["Clipboard History", "Copied Text", "Copied Image"]),
        Card(title: "Snippets", hero: [SnippetCommands.icon], rows: ["Create Snippet", "Search Snippets", ";sig"]),
        Card(title: "Notes", hero: [.tile(symbol: "note.text", group: .notes)],
             rows: ["Helm Notes", "Create Note", "Search Notes"]),
        Card(title: "Quicklinks", hero: [QuicklinkCommands.icon],
             rows: ["Search Google", "Create Quicklink", "Search Quicklinks"]),
        Card(title: "Window Management", hero: [.tile(symbol: "rectangle.lefthalf.filled", group: .windows)],
             rows: ["Left Half", "Right Half", "Maximize"]),
        Card(title: "AI Chat", hero: [.tile(symbol: "sparkles", group: .aiChat)],
             rows: ["AI Chat", "Ask AI", "Quick AI"])
    ]

    static let cardSize = CGSize(width: 360, height: 200)
    static let gap: CGFloat = 16

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(Self.cardSize.width), spacing: Self.gap), count: 2),
                spacing: Self.gap
            ) {
                ForEach(Array(Self.cards.enumerated()), id: \.offset) { index, card in
                    cardView(card)
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 32)
                        .animation(
                            reduceMotion ? nil : .easeOut(duration: 0.35).delay(Double(index / 2) * 0.05),
                            value: shown
                        )
                }
            }
            .padding(.vertical, Self.gap)
        }
        .scrollIndicators(.never)
        .onAppear { shown = true }
        .accessibilityIdentifier("helm.onboarding.features")
    }

    private func cardView(_ card: Card) -> some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(card.rows, id: \.self) { row in
                    HStack(spacing: Tokens.rowIconGap) {
                        icon(card.hero[0], size: Tokens.rowIconSize)
                        Text(row).font(Font(Tokens.inter(size: 13, weight: 400)))
                        Spacer()
                        Text("Command").font(Font(Tokens.inter(size: 12, weight: 400)))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(height: Tokens.rowHeight)
                    .padding(.horizontal, 16)
                }
                Spacer()
            }
            .padding(.top, 12)
            .opacity(0.3)
            .blur(radius: 1.5)
            HStack(spacing: 14) {
                ForEach(Array(card.hero.enumerated()), id: \.offset) { index, ref in
                    icon(ref, size: card.hero.count > 1 && index != 1 ? 64 : card.hero.count > 1 ? 76 : 58)
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                }
            }
            .offset(y: -14)
            Text(card.title)
                .font(Font(Tokens.inter(size: 20, weight: 500)))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 14)
        }
        .foregroundStyle(.white)
        .frame(width: Self.cardSize.width, height: Self.cardSize.height)
        .background(.white.opacity(0.03), in: .rect(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.08)))
        .clipShape(.rect(cornerRadius: 13))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.title)
    }

    /// An app icon's artwork fills about 80 % of its image, so it draws larger to match a tile's size.
    private func icon(_ ref: HelmCore.IconRef, size: CGFloat) -> some View {
        let isFile = if case .file = ref { true } else { false }
        return Image(nsImage: ref.image(in: .dark))
            .resizable()
            .frame(width: isFile ? size * 1.25 : size, height: isFile ? size * 1.25 : size)
            .frame(width: size, height: size)
    }
}
