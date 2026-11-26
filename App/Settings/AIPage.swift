import HelmCore
import SwiftUI

/// The providers AI Chat lists models from. A key is written to the Keychain on Save Key and never read back into
/// the page, which shows only whether one is saved.
struct AIPage: View {
    private static let fieldWidth: CGFloat = 280
    let save: ([AIProviderConfig]) -> Void
    /// Returns why the key failed to save, or nil once it is saved. An empty key removes it.
    let saveKey: (_ key: String, _ provider: String) async -> String?
    let hasKey: (String) async -> Bool
    let saveTranslateModel: (AIModelChoice) -> Void
    @State var providers: [AIProviderConfig]
    @State var translateModel: AIModelChoice?
    @State private var typedKeys: [String: String] = [:]
    @State private var keyErrors: [String: String] = [:]
    @State private var savedKeys: Set<String> = []
    @State private var modelTexts: [String: String] = [:]

    var body: some View {
        SettingsForm(header: .aiChat) {
            ForEach($providers) { $provider in
                SettingsCard(title: provider.name) {
                    if provider.kind != .claudeCode {
                        field("Name", text: $provider.name, id: "helm.ai.provider.name.\(provider.id)")
                        field("Base URL", text: $provider.baseURL, id: "helm.ai.provider.baseURL.\(provider.id)")
                    }
                    field(
                        "Models", text: models($provider), prompt: Text("Comma-separated"),
                        id: "helm.ai.provider.models.\(provider.id)"
                    )
                    if provider.kind != .claudeCode {
                        keyRow(provider.id)
                        SettingsRow(title: "Remove Provider") {
                            Button("Remove", role: .destructive) { remove(provider.id) }
                                .buttonStyle(SettingsButtonStyle())
                                .foregroundStyle(Color(nsColor: Tokens.red))
                                .accessibilityLabel("Remove Provider")
                                .accessibilityIdentifier("helm.ai.provider.remove.\(provider.id)")
                        }
                    }
                }
            }
            SettingsCard {
                SettingsRow(title: "Add Provider") {
                    Menu("Add Provider") {
                        Button("Anthropic") { providers.append(.new(.anthropic)) }
                        Button("OpenAI-Compatible") { providers.append(.new(.openAICompatible)) }
                    }
                    .menuStyle(.button)
                    .buttonStyle(SettingsButtonStyle())
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("helm.ai.addProvider")
                }
            }
            translateCard
        }
        .textFieldStyle(FieldBoxStyle())
        .task {
            for id in providers.map(\.id) where await hasKey(id) { savedKeys.insert(id) }
        }
        .onChange(of: providers) { _, providers in save(providers) }
    }

    /// Apple Translation covers most languages offline; this model translates the rest, such as Azerbaijani. Claude
    /// Code is left out.
    private var translateCard: some View {
        let providers = AIModelChoice.translationProviders(providers)
        let choices = AIModelChoice.all(providers)
        let options = choices.map { (value: $0, title: ModelPickerController.title(of: $0, in: providers)) }
        return SettingsCard(title: "Translate") {
            SettingsRow(title: "Model", subtitle: "Translates the languages Apple Translation does not have.") {
                if let first = choices.first {
                    PickerField(
                        options: options, selection: translateSelection(in: providers, or: first),
                        identifier: "helm.ai.translateModel"
                    )
                    .id(options.map(\.title))
                } else {
                    Text("Add an Anthropic or OpenAI-Compatible Provider")
                        .font(.settingsDetail)
                        .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                }
            }
        }
    }

    /// Built only with a choice to fall back on, because SwiftUI reads `get` as soon as the binding is made.
    private func translateSelection(
        in providers: [AIProviderConfig], or first: AIModelChoice
    ) -> Binding<AIModelChoice> {
        Binding(
            get: { AIModelChoice.current(saved: translateModel, in: providers) ?? first },
            set: { choice in
                translateModel = choice
                saveTranslateModel(choice)
            }
        )
    }

    private func field(_ title: String, text: Binding<String>, prompt: Text? = nil, id: String) -> some View {
        SettingsRow(title: title) {
            TextField(title, text: text, prompt: prompt)
                .labelsHidden()
                .frame(width: Self.fieldWidth)
                .accessibilityIdentifier(id)
        }
    }

    private func keyRow(_ id: String) -> some View {
        SettingsRow(title: "API Key") {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 8) {
                    SecureField(
                        "API Key", text: typedKey(id), prompt: Text(savedKeys.contains(id) ? "Saved" : "Not Set")
                    )
                    .labelsHidden()
                    .accessibilityIdentifier("helm.ai.provider.key.\(id)")
                    .onSubmit { storeKey(id) }
                    Button("Save Key") { storeKey(id) }
                        .buttonStyle(SettingsButtonStyle())
                        .fixedSize()
                        .accessibilityIdentifier("helm.ai.provider.saveKey.\(id)")
                }
                if let error = keyErrors[id] {
                    Text(error).font(.settingsDetail).foregroundStyle(Color(nsColor: Tokens.red))
                }
            }
            .frame(width: Self.fieldWidth)
            .alignmentGuide(VerticalAlignment.center) { $0[.top] + Tokens.fieldHeight / 2 }
        }
    }

    private func storeKey(_ id: String) {
        let key = (typedKeys[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            keyErrors[id] = await saveKey(key, id)
            guard keyErrors[id] == nil else { return }
            typedKeys[id] = ""
            if key.isEmpty { savedKeys.remove(id) } else { savedKeys.insert(id) }
        }
    }

    private func remove(_ id: String) {
        Task {
            keyErrors[id] = await saveKey("", id)
            guard keyErrors[id] == nil else { return }
            providers.removeAll { $0.id == id }
        }
    }

    private func typedKey(_ id: String) -> Binding<String> {
        Binding(get: { typedKeys[id] ?? "" }, set: { typedKeys[id] = $0 })
    }

    /// The typed text is kept as typed, so a trailing comma survives until the next model name.
    private func models(_ provider: Binding<AIProviderConfig>) -> Binding<String> {
        let id = provider.wrappedValue.id
        return Binding(
            get: { modelTexts[id] ?? provider.wrappedValue.models.joined(separator: ", ") },
            set: { text in
                modelTexts[id] = text
                provider.wrappedValue.models = text.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
        )
    }
}
