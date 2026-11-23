import AppKit
import Combine
import HelmCore
import SwiftUI

enum OnboardingStep: Int, CaseIterable {
    case welcome, features, permissions, tryIt

    /// The step dash's accessibility label reads "Go to <name>".
    var name: String {
        switch self {
        case .welcome: "welcome"
        case .features: "features"
        case .permissions: "permissions"
        case .tryIt: "launch"
        }
    }
}

/// Always dark, as one fixed canvas: text on the left and media on the right, or one centered column on the first
/// and last steps. Every size here is measured in `docs/spec.md` § Onboarding.
struct OnboardingView: View {
    static let size = CGSize(width: 1280, height: 760)
    static let background = NSColor(srgbRed: 0x08 / 255, green: 0x09 / 255, blue: 0x08 / 255, alpha: 1)

    let hotkey: () -> KeyCombo?
    let setHotkey: (KeyCombo?) -> String?
    let onStep: (OnboardingStep) -> Void
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = OnboardingStep.welcome
    @State private var recording = false

    var body: some View {
        ZStack {
            EllipticalGradient(
                colors: [Color(red: 0x20 / 255, green: 0x20 / 255, blue: 0x21 / 255), Color(nsColor: Self.background)],
                endRadiusFraction: 0.8
            )
            content
                .id(step)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity))
            bottomBar.frame(maxHeight: .infinity, alignment: .bottom)
        }
        .foregroundStyle(.white)
        .frame(width: Self.size.width, height: Self.size.height)
        // The hidden title bar's safe area would push the bottom bar out of the window.
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("helm.onboarding")
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome: welcome
        case .features:
            columns(tag: "Core Features", title: "Out of the box",
                    text: "Helm opens apps, finds files, does math, and keeps your clipboard, snippets, and notes "
                        + "one hotkey away. Type a feature's name in Helm to try it.") {
                FeatureCards()
            }
        case .permissions:
            columns(tag: "Permissions", title: "Turn on the extras",
                    text: "Helm works without these. Each one turns on a few features. Turn on Helm in the list "
                        + "System Settings opens.") {
                PermissionList().frame(maxHeight: .infinity)
            }
        case .tryIt:
            TryItNow(hotkey: hotkey(), setHotkey: setHotkey, recording: $recording)
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Image(systemName: "helm")
                .font(.system(size: 132, weight: .light))
                .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.7)], startPoint: .top,
                                                endPoint: .bottom))
                .frame(height: 156)
                .padding(.top, 188)
            Text("Welcome to Helm").font(Self.headline).foregroundStyle(Self.headlineColor)
                .padding(.top, 91)
                .accessibilityIdentifier("helm.onboarding.title")
            Text("Let's show you around, and get you set up.").font(Self.body).foregroundStyle(Self.bodyColor)
                .padding(.top, 13)
            Text("Apps, files, math, your clipboard, snippets, and notes, all one hotkey away.")
                .font(Self.body).foregroundStyle(Self.bodyColor)
                .padding(.top, 16)
            Spacer()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 632)
    }

    /// Text on the left, vertically centered, and media on the right from x 528.
    private func columns(
        tag: String, title: String, text: String, @ViewBuilder media: () -> some View
    ) -> some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(tag)
                    .font(Font(Tokens.inter(size: 14, weight: 500)))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .frame(height: 23)
                    .background(.white.opacity(0.1), in: .rect(cornerRadius: 7))
                Text(title).font(Self.headline).foregroundStyle(Self.headlineColor)
                    .padding(.top, 12)
                    .accessibilityIdentifier("helm.onboarding.title")
                Text(text).font(Self.body).foregroundStyle(Self.bodyColor).lineSpacing(1)
                    .padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 392, alignment: .leading)
            .padding(.leading, 56)
            Spacer(minLength: 0)
            media()
                .frame(width: 736)
                .padding(.trailing, 16)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 20) {
            if step != .welcome {
                Button { move(to: step.rawValue - 1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(.white.opacity(0.07), in: .circle)
                        .overlay(Circle().strokeBorder(.white.opacity(0.1)))
                        .contentShape(.circle)
                }
                .buttonStyle(HoverHighlightStyle())
                .accessibilityLabel("Back")
                .accessibilityIdentifier("helm.onboarding.back")
            }
            StepDashes(step: step) { move(to: $0.rawValue) }
                .padding(.leading, step == .welcome ? 16 : 0)
            Spacer()
            HStack(spacing: 29) {
                switch step {
                case .welcome: primary("Get Started", keys: "↵") { move(to: 1) }
                case .features: primary("Continue", keys: "↵") { move(to: 2) }
                case .permissions: primary("Continue", keys: "↵") { move(to: 3) }
                case .tryIt:
                    secondary("Record Another Hotkey", id: "helm.onboarding.record") { recording = true }
                    primary("Open Helm", keys: nil, action: finish)
                }
            }
        }
        .padding(8)
    }

    private func primary(_ title: String, keys: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(Font(Tokens.inter(size: 15, weight: 600)))
                if let keys { KeycapLabel(glyph: keys) }
            }
            .padding(.horizontal, 24)
            .frame(height: 38)
            .background(.white.opacity(0.11), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
            .contentShape(.capsule)
        }
        .buttonStyle(HoverHighlightStyle())
        .keyboardShortcut(keys == nil ? nil : .defaultAction)
        .accessibilityIdentifier("helm.onboarding.next")
    }

    private func secondary(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(HoverHighlightStyle())
            .font(Font(Tokens.inter(size: 14, weight: 400)))
            .foregroundStyle(.white.opacity(0.6))
            .accessibilityIdentifier(id)
    }

    private func move(to index: Int) {
        guard let next = OnboardingStep(rawValue: index), next != step else { return }
        recording = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.33)) { step = next }
        onStep(next)
    }

    static let headline = Font(Tokens.inter(size: 36, weight: 500))
    static let headlineColor = Color.white.opacity(0.85)
    static let body = Font(Tokens.inter(size: 16, weight: 400))
    static let bodyColor = Color.white.opacity(0.5)
}

/// One dash per step; the current one is a long pill. Each dash jumps to its step.
private struct StepDashes: View {
    let step: OnboardingStep
    let select: (OnboardingStep) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(OnboardingStep.allCases, id: \.self) { dash in
                Button { select(dash) } label: {
                    Capsule()
                        .fill(.white.opacity(dash == step ? 0.9 : 0.16))
                        .frame(width: dash == step ? 52 : 14, height: 3)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                }
                .buttonStyle(HoverHighlightStyle())
                .accessibilityLabel("Go to \(dash.name)")
                .accessibilityAddTraits(dash == step ? .isSelected : [])
                .accessibilityIdentifier("helm.onboarding.dash.\(dash.rawValue + 1)")
            }
        }
    }
}

/// One row each for Open at Login and every permission Helm uses. Permission status is read again every second
/// while it shows, so a grant in System Settings shows at once.
private struct PermissionList: View {
    private static let uses: [Permission: String] = [
        .accessibility: "Window commands, paste, menu bar search, Hyper key",
        .inputMonitoring: "Snippet keywords that expand as you type"
    ]
    private static let icons: [Permission: HelmCore.IconRef] = [
        .accessibility: .tile(symbol: "accessibility", group: .clipboard),
        .inputMonitoring: .tile(symbol: "keyboard", group: .windows)
    ]

    @State private var granted = Set(Permission.allCases.filter(PermissionCenter.isGranted))
    @State private var openAtLogin = LoginItem.isEnabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            row(.tile(symbol: "power", group: .snippets), "Open at Login", "Helm is ready as soon as you log in") {
                Toggle("Open at Login", isOn: $openAtLogin)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityIdentifier("helm.onboarding.openAtLogin")
            }
            ForEach(Permission.allCases, id: \.self) { permission in
                Divider().overlay(.white.opacity(0.07))
                row(Self.icons[permission] ?? .symbol("lock"), permission.title, Self.uses[permission] ?? "") {
                    if granted.contains(permission) {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .font(Font(Tokens.inter(size: 14, weight: 500)))
                            .foregroundStyle(Color(nsColor: Tokens.green))
                            .accessibilityIdentifier("helm.onboarding.permission.\(permission).granted")
                    } else {
                        Button { PermissionCenter.openSettings(for: permission) } label: {
                            Text("Grant Access")
                                .font(Font(Tokens.inter(size: 14, weight: 500)))
                                .frame(width: 156, height: 32)
                                .background(.white.opacity(0.1), in: .rect(cornerRadius: 6))
                                .contentShape(.rect)
                        }
                        .buttonStyle(HoverHighlightStyle())
                        .accessibilityIdentifier("helm.onboarding.permission.\(permission).open")
                    }
                }
            }
        }
        .frame(width: 704)
        .onChange(of: openAtLogin) { _, isOn in openAtLogin = LoginItem.set(isOn) }
        .onReceive(timer) { _ in granted = Set(Permission.allCases.filter(PermissionCenter.isGranted)) }
    }

    private func row(
        _ icon: HelmCore.IconRef, _ title: String, _ use: String, @ViewBuilder control: () -> some View
    ) -> some View {
        HStack(spacing: 24) {
            Image(nsImage: icon.image(in: .dark)).resizable().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Font(Tokens.inter(size: 16, weight: 500)))
                Text(use).font(Font(Tokens.inter(size: 13, weight: 400))).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            control()
        }
        .frame(height: 108)
    }
}

/// The launcher's AppKit `Keycap`, drawn in SwiftUI.
struct KeycapLabel: View {
    let glyph: String

    var body: some View {
        Text(glyph)
            .font(Font(Tokens.inter(size: 10, weight: 400)))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 4)
            .frame(minWidth: 18, minHeight: 18, maxHeight: 18)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.3)))
    }
}
