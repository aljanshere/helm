import AppKit
import Combine
import HelmCore
import SwiftUI

enum OnboardingStep: Int, CaseIterable {
    case welcome, hotkey, permissions, clipboard, snippets, windows, aiChat, notes, done
}

/// One feature screen of the tour: what it does, and what to type in the launcher to try it.
private struct TourPage {
    let symbol: String
    let title: String
    let text: String
    let tryCommand: String

    static func page(for step: OnboardingStep) -> TourPage? {
        switch step {
        case .clipboard: TourPage(
            symbol: "doc.on.clipboard", title: "Clipboard History",
            text: "Helm keeps the text and images you copy. Search them and paste any one again.",
            tryCommand: "Clipboard History"
        )
        case .snippets: TourPage(
            symbol: "text.quote", title: "Snippets",
            text: "Save text you type often. Give a snippet a keyword such as ;sig, and Helm types the text for you.",
            tryCommand: "Create Snippet"
        )
        case .windows: TourPage(
            symbol: "rectangle.split.2x1", title: "Window Commands",
            text: "Move the front window to a half, a quarter, or the whole screen, or switch between windows.",
            tryCommand: "Left Half"
        )
        case .aiChat: TourPage(
            symbol: "sparkles", title: "AI Chat",
            text: "Type a question in the launcher and press Tab to ask AI. Add a provider in Settings, AI first.",
            tryCommand: "AI Chat"
        )
        case .notes: TourPage(
            symbol: "doc.text", title: "Notes",
            text: "A small note window that stays on screen while you work in other apps.",
            tryCommand: "Toggle Notes"
        )
        case .welcome, .hotkey, .permissions, .done: nil
        }
    }
}

struct OnboardingView: View {
    static let size = CGSize(width: 640, height: 440)

    let hotkey: () -> KeyCombo?
    let notesHotkey: KeyCombo?
    let setHotkey: (KeyCombo?) -> String?
    let finish: (_ skipped: Bool) -> Void
    @State private var step = OnboardingStep.welcome
    @State private var hotkeyRefusal: String?

    var body: some View {
        VStack(spacing: 0) {
            // A fixed top keeps the icon and title in place from step to step.
            content
                .padding(.top, 64)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 48)
                .id(step)
            bottomBar
        }
        .frame(width: Self.size.width, height: Self.size.height)
        // The hidden title bar's safe area would push the bottom bar out of the window.
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("helm.onboarding")
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            screen("helm", "Welcome to Helm",
                   "Helm opens apps, runs commands, and keeps your clipboard, snippets, and notes one hotkey away. "
                       + "Setup takes a minute.")
        case .hotkey:
            screen("keyboard", "Pick Your Hotkey", "Press the keys that open Helm from any app.") {
                VStack(spacing: 6) {
                    HotkeyRecorderView(
                        saved: hotkey(), accessibilityIdentifier: "helm.onboarding.hotkey", focusesOnAppear: true
                    ) { combo in
                        hotkeyRefusal = setHotkey(combo)
                        return hotkeyRefusal == nil
                    } onRefuse: { hotkeyRefusal = $0 }
                    .frame(width: 220, height: 32)
                    .focusable()
                    HotkeyRefusalText(text: hotkeyRefusal, id: "helm.onboarding.hotkey.message")
                }
            }
        case .permissions:
            screen("lock.shield", "Permissions",
                   "Helm works without these. Each one turns on a few features. Turn on Helm in the list "
                       + "System Settings opens.") {
                PermissionRows()
            }
        case .done:
            screen("checkmark.circle", "You Are Ready",
                   "Press \(hotkeyText(hotkey()) ?? "your hotkey") to open Helm. Type \"Show Onboarding\" to see "
                       + "this again, or \"Settings\" to change anything.")
        case .clipboard, .snippets, .windows, .aiChat, .notes:
            if let page = TourPage.page(for: step) { tour(page) }
        }
    }

    private func tour(_ page: TourPage) -> some View {
        screen(page.symbol, page.title, page.text) {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("Try it:").foregroundStyle(Color(nsColor: Tokens.textSecondary))
                    if let keys = hotkey() { KeycapRow(keys: keys) }
                    Text("then type \"\(page.tryCommand)\"")
                }
                if step == .notes, let notesHotkey {
                    HStack(spacing: 6) {
                        Text("Or press").foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        KeycapRow(keys: notesHotkey)
                        Text("anywhere")
                    }
                }
            }
            .font(Font(Tokens.inter(size: 13, weight: 400)))
            .accessibilityIdentifier("helm.onboarding.try")
        }
    }

    private func screen(
        _ symbol: String, _ title: String, _ text: String, @ViewBuilder extra: () -> some View = { EmptyView() }
    ) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .ultraLight))
                .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                .frame(height: 56)
            Text(title)
                .font(Font(Tokens.inter(size: 22, weight: 600)))
                .accessibilityIdentifier("helm.onboarding.title")
            Text(text)
                .font(Font(Tokens.inter(size: 13, weight: 400)))
                .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
                .fixedSize(horizontal: false, vertical: true)
            extra().padding(.top, 12)
        }
        .foregroundStyle(Color(nsColor: Tokens.textPrimary))
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            StepDots(step: step)
                .padding(.leading, Tokens.footerInset + Tokens.buttonPadding)
            Spacer()
            HStack(spacing: 0) {
                if step != .done {
                    pillButton("Skip", id: "helm.onboarding.skip") { finish(true) }
                        .keyboardShortcut(.cancelAction)
                }
                if step != .welcome {
                    pillButton("Back", id: "helm.onboarding.back") { move(by: -1) }
                }
                pillButton(step == .done ? "Get Started" : "Continue", id: "helm.onboarding.next", keys: "↵") {
                    step == .done ? finish(false) : move(by: 1)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Tokens.pillPadding)
            .frame(height: Tokens.pillHeight)
            .glassEffect(.regular, in: .capsule)
            .padding(.trailing, Tokens.footerInset)
        }
        .frame(height: Tokens.footerHeight + Tokens.footerInset)
    }

    private func pillButton(
        _ title: String, id: String, keys: String? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Tokens.buttonTitlePadding * 2) {
                Text(title).font(Font(Tokens.inter(size: 12, weight: 400)))
                if let keys { KeycapLabel(glyph: keys) }
            }
            .padding(.leading, Tokens.buttonPadding + Tokens.buttonTitlePadding)
            .padding(.trailing, Tokens.buttonPadding + (keys == nil ? Tokens.buttonTitlePadding : 0))
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(nsColor: Tokens.textPrimary))
        .accessibilityIdentifier(id)
    }

    private func move(by offset: Int) {
        step = OnboardingStep(rawValue: step.rawValue + offset) ?? step
    }

    private func hotkeyText(_ keys: KeyCombo?) -> String? {
        keys.map { $0.description.split(separator: "+").map { Keycap.glyphs[String($0)] ?? $0.uppercased() }.joined() }
    }
}

private struct StepDots: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.self) { dot in
                Circle()
                    .fill(Color(nsColor: dot == step ? Tokens.textPrimary : Tokens.textTertiary))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
    }
}

/// One row per permission, read again every second while it shows, so a grant in System Settings shows at once.
private struct PermissionRows: View {
    private static let uses: [Permission: String] = [
        .accessibility: "Window commands, paste, menu bar search, Hyper key",
        .inputMonitoring: "Snippet keywords that expand as you type"
    ]

    @State private var granted = Set(Permission.allCases.filter(PermissionCenter.isGranted))
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Permission.allCases, id: \.self) { permission in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(permission.title).foregroundStyle(Color(nsColor: Tokens.textPrimary))
                        // The button is wider than "Granted", so a use can wrap only before the grant; the
                        // reserved line keeps the card one height in both states.
                        Text(Self.uses[permission] ?? "").foregroundStyle(Color(nsColor: Tokens.textSecondary))
                            .lineLimit(2, reservesSpace: true)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if granted.contains(permission) {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color(nsColor: Tokens.green))
                            .accessibilityIdentifier("helm.onboarding.permission.\(permission).granted")
                    } else {
                        Button("Open System Settings") { PermissionCenter.openSettings(for: permission) }
                            .accessibilityIdentifier("helm.onboarding.permission.\(permission).open")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                if permission != Permission.allCases.last { Divider().overlay(Color(nsColor: Tokens.separator)) }
            }
        }
        .font(Font(Tokens.inter(size: 13, weight: 400)))
        .background(Color(nsColor: Tokens.selection5), in: .rect(cornerRadius: Tokens.rowRadius))
        .frame(width: 480)
        .onReceive(timer) { _ in granted = Set(Permission.allCases.filter(PermissionCenter.isGranted)) }
    }
}

private struct KeycapRow: View {
    let keys: KeyCombo

    var body: some View {
        HStack(spacing: Tokens.buttonTitlePadding) {
            ForEach(Array(keys.description.split(separator: "+").enumerated()), id: \.offset) { _, key in
                KeycapLabel(glyph: Keycap.glyphs[String(key)] ?? key.uppercased())
            }
        }
    }
}

/// The launcher's AppKit `Keycap`, drawn in SwiftUI.
private struct KeycapLabel: View {
    let glyph: String

    var body: some View {
        Text(glyph)
            .font(Font(Tokens.inter(size: 10, weight: 400)))
            .foregroundStyle(Color(nsColor: Tokens.textSecondary))
            .padding(.horizontal, 4)
            .frame(minWidth: 18, minHeight: 18, maxHeight: 18)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(nsColor: Tokens.border)))
    }
}
