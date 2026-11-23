import HelmCore
import SwiftUI

/// The last step: the launcher hotkey as big keycaps. A click on them, or Record Another Hotkey, opens a popover
/// with the Settings recorder, saved through the same path. Pressing the hotkey itself ends onboarding.
struct TryItNow: View {
    private static let modifiers = ["ctrl": ("⌃", "control"), "opt": ("⌥", "option"), "shift": ("⇧", "shift"),
                                    "cmd": ("⌘", "command")]
    private static let commandSpace = KeyCombo("cmd+space")

    @State var hotkey: KeyCombo?
    let setHotkey: (KeyCombo?) -> String?
    @Binding var recording: Bool
    @State private var refusal: String?

    private var parts: [String] { hotkey?.description.split(separator: "+").map(String.init) ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            Text("Try it now").font(OnboardingView.headline).foregroundStyle(OnboardingView.headlineColor)
                .padding(.top, 126)
                .accessibilityIdentifier("helm.onboarding.title")
            subtitle.font(OnboardingView.body).padding(.top, 10)
            // The keycaps stay at y 346 whether or not the panel behind them shows.
            keys
                .padding(.horizontal, 40)
                .padding(.vertical, 44)
                .background(.white.opacity(recording ? 0.07 : 0), in: .rect(cornerRadius: 16))
                .contentShape(.rect)
                .onTapGesture { recording = true }
                .popover(isPresented: $recording, arrowEdge: .top) { popover }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Helm Hotkey")
                .accessibilityValue(hotkey?.description ?? "")
                .accessibilityAction { recording = true }
                .accessibilityIdentifier("helm.onboarding.hotkey")
                .padding(.top, 146 - 44)
            HotkeyRefusalText(text: refusal, id: "helm.onboarding.hotkey.message").padding(.top, -28)
            if hotkey != Self.commandSpace {
                Button { _ = save(Self.commandSpace) } label: {
                    Text("Use ⌘ Space").underline()
                }
                .buttonStyle(HoverHighlightStyle())
                .font(Font(Tokens.inter(size: 12, weight: 400)))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.top, refusal == nil ? 52 - 44 : 20)
                .accessibilityIdentifier("helm.onboarding.useCommandSpace")
            }
            Spacer()
        }
    }

    /// "Press ⌥ + Space to open Helm from anywhere.", the keys in white.
    private var subtitle: Text {
        guard hotkey != nil else { return Text("Pick the keys that open Helm from anywhere.").foregroundStyle(gray) }
        let names = parts.map { Self.modifiers[$0]?.0 ?? ($0.count == 1 ? $0.uppercased() : $0.capitalized) }
        let keys = names.enumerated().reduce(Text("")) { text, item in
            let key = Text(item.element).foregroundStyle(.white).fontWeight(.semibold)
            return item.offset == 0 ? key : Text("\(text) + \(key)")
        }
        return Text("Press \(keys) to open Helm from anywhere.").foregroundStyle(gray)
    }

    private var gray: Color { OnboardingView.bodyColor }

    private var keys: some View {
        HStack(spacing: 20) {
            if parts.isEmpty { BigKeycap(glyph: nil, name: "Record Hotkey", width: 360) }
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Text("+").font(Font(Tokens.inter(size: 18, weight: 400))).foregroundStyle(.white.opacity(0.45))
                }
                if let modifier = Self.modifiers[part] {
                    BigKeycap(glyph: modifier.0, name: modifier.1)
                } else if part == "space" {
                    BigKeycap(glyph: nil, name: nil, width: 360)
                } else {
                    BigKeycap(glyph: Keycap.glyphs[part] ?? part.uppercased(), name: part.count == 1 ? nil : part)
                }
            }
        }
    }

    private var popover: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HotkeyRecorderView(
                    saved: hotkey, accessibilityIdentifier: "helm.onboarding.recorder", focusesOnAppear: true,
                    onSave: save
                ) { refusal = $0 }
                .frame(width: 200, height: Tokens.fieldHeight)
                Text("Press the keys you want").font(Font(Tokens.inter(size: 13, weight: 400)))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxHeight: .infinity)
            Divider().overlay(.white.opacity(0.1))
            HStack(spacing: 6) {
                Image(systemName: "helm").font(.system(size: 13))
                Text("Helm").font(Font(Tokens.inter(size: 12, weight: 500)))
                Spacer()
                Text("Close").foregroundStyle(.white.opacity(0.55))
                closeButton("Esc", .cancelAction)
                Text("or").foregroundStyle(.white.opacity(0.55))
                closeButton("↵", .defaultAction)
            }
            .font(Font(Tokens.inter(size: 12, weight: 400)))
            .padding(.horizontal, 12)
            .frame(height: 40)
        }
        .frame(width: 318, height: 169)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func closeButton(_ glyph: String, _ shortcut: KeyboardShortcut) -> some View {
        Button { recording = false } label: { KeycapLabel(glyph: glyph) }
            .buttonStyle(HoverHighlightStyle())
            .keyboardShortcut(shortcut)
    }

    /// Returns false when the keys were refused, and shows why under the keycaps.
    private func save(_ combo: KeyCombo?) -> Bool {
        refusal = setHotkey(combo)
        if refusal == nil { hotkey = combo }
        return refusal == nil
    }
}

/// A 96 pt keycap: the glyph at the top left and the key's name at the bottom left, or a wide blank space bar.
private struct BigKeycap: View {
    let glyph: String?
    let name: String?
    var width: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let glyph { Text(glyph).font(.system(size: 22)) }
            Spacer(minLength: 0)
            if let name {
                Text(name).font(Font(Tokens.inter(size: 17, weight: 400))).foregroundStyle(.white.opacity(0.95))
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(minWidth: width, maxWidth: width == 96 ? nil : width, minHeight: 96, maxHeight: 96, alignment: .leading)
        .fixedSize(horizontal: width == 96, vertical: false)
        .background(
            LinearGradient(colors: [Color(white: 0.14), Color(white: 0.094)], startPoint: .top, endPoint: .bottom),
            in: .rect(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom)
            )
        )
    }
}
