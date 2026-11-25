import HelmCore
import NotesUI
import SwiftUI

extension Font {
    static let settingsBody = Font(Tokens.inter(size: 13, weight: 400))
    static let settingsDetail = Font(Tokens.inter(size: 11, weight: 400))
    static let settingsTitle = Font(Tokens.inter(size: 24, weight: 700))
}

/// A Settings page: cards on the content surface, scrolling as one. A feature page opens with its tile, title, and
/// summary over the cards.
struct SettingsForm<Content: View>: View {
    var header: SettingsPage?
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let header { SettingsHeader(page: header) }
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.never)
    }
}

private struct SettingsHeader: View {
    let page: SettingsPage
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: page.icon.image(in: colorScheme))
                .resizable()
                .frame(width: 54, height: 54)
            Text(page.title)
                .font(.settingsTitle)
                .padding(.top, 14)
            Text(page.summary)
                .font(.settingsBody)
                .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                .padding(.top, 5.5)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 50)
    }
}

/// Rows on one rounded fill, a hairline between each two, under an optional section title.
struct SettingsCard<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.settingsBody)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle()
                                .fill(Color(nsColor: Tokens.selection5))
                                .frame(height: 1 / displayScale)
                                .padding(.horizontal, 12)
                        }
                        row
                    }
                }
            }
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// A label, with an optional line under it, on the left and its control on the right. The control centers on the
/// label's first line.
struct SettingsRow<Control: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.settingsBody)
                if let subtitle {
                    Text(subtitle)
                        .font(.settingsDetail)
                        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            // Centered on the title's line and left out of the row's height, so a popup or a field sets no height.
            control.frame(height: Self.titleLine)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12.5)
        .frame(minHeight: 46)
    }

    /// The line height of Inter 13.
    private static var titleLine: CGFloat { 16 }
}

/// A switch row. The switch keeps the title as its Accessibility label.
struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    let identifier: String

    var body: some View {
        SettingsRow(title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .accessibilityIdentifier(identifier)
        }
    }
}

/// The filled pill of the hotkey recorder, for the buttons beside it and on the cards. An icon-only button is a
/// 24-point square.
struct SettingsButtonStyle: ButtonStyle {
    var isIconOnly = false

    func makeBody(configuration: Configuration) -> some View {
        Pill(configuration: configuration, isIconOnly: isIconOnly)
    }

    private struct Pill: View {
        let configuration: Configuration
        let isIconOnly: Bool
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.settingsBody)
                .padding(.horizontal, isIconOnly ? 0 : 8)
                .frame(minWidth: Tokens.compactFieldHeight, minHeight: Tokens.compactFieldHeight)
                .background(
                    Color(nsColor: Tokens.pillFill(pressed: configuration.isPressed, hovered: isHovered && isEnabled)),
                    in: RoundedRectangle(cornerRadius: Tokens.fieldRadius, style: .continuous)
                )
                .opacity(isEnabled ? 1 : 0.5)
                .onHover { isHovered = $0 }
        }
    }
}

extension Tokens {
    /// A Settings pill (button or hotkey recorder): `selection10` at rest, the `border` tone under the pointer, and
    /// `pillPressed` while held.
    static func pillFill(pressed: Bool, hovered: Bool) -> NSColor {
        pressed ? pillPressed : hovered ? border : selection10
    }
}

/// The launcher panel's surface, as under each AI Chat pane; the content side adds the chat pane's fill over it.
struct PanelSurfaceBackground: View {
    var isContent = false

    var body: some View {
        ZStack {
            Surface()
            if isContent { Color(nsColor: Tokens.chatPaneFill) }
        }
        .ignoresSafeArea()
    }

    private struct Surface: NSViewRepresentable {
        func makeNSView(context: Context) -> ThemeSurface { ThemeSurface(cornerRadius: 0, content: NSView()) }
        func updateNSView(_ view: ThemeSurface, context: Context) {}
    }
}

private extension SettingsPage {
    var summary: String {
        switch self {
        case .aiChat: "Chat with models from the providers you add."
        case .clipboard: "Search what you copied before and paste it again."
        case .snippets: "Type a keyword in any app to insert saved text."
        case .windowManagement: "Move and resize the windows of other apps."
        case .general, .theme, .commands, .hyperKey, .mouseScrolling, .permissions: ""
        }
    }
}
