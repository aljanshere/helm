import HelmCore
import SwiftUI

/// The providers AI Chat lists models from. A key is written to the Keychain on Save Key and never read back into
/// the page, which shows only whether one is saved.
struct AIPage: View {
    let save: ([AIProviderConfig]) -> Void
    /// Returns why the key failed to save, or nil once it is saved. An empty key removes it.
    let saveKey: (_ key: String, _ provider: String) -> String?
    let hasKey: (String) -> Bool
    @State var providers: [AIProviderConfig]
    @State private var typedKeys: [String: String] = [:]
    @State private var keyErrors: [String: String] = [:]
    @State private var savedKeys: Set<String> = []
    @State private var modelTexts: [String: String] = [:]

    var body: some View {
        Form {
            ForEach($providers) { $provider in
                Section(provider.name) {
                    if provider.kind != .claudeCode {
                        TextField("Name", text: $provider.name)
                            .accessibilityIdentifier("helm.ai.provider.name.\(provider.id)")
                        TextField("Base URL", text: $provider.baseURL)
                            .accessibilityIdentifier("helm.ai.provider.baseURL.\(provider.id)")
                    }
                    TextField("Models", text: models($provider), prompt: Text("Comma-separated"))
                        .accessibilityIdentifier("helm.ai.provider.models.\(provider.id)")
                    if provider.kind != .claudeCode {
                        keyRow(provider.id)
                        Button("Remove Provider", role: .destructive) { remove(provider.id) }
                            .accessibilityIdentifier("helm.ai.provider.remove.\(provider.id)")
                    }
                }
            }
            Section {
                Menu("Add Provider") {
                    Button("Anthropic") { providers.append(.new(.anthropic)) }
                    Button("OpenAI-Compatible") { providers.append(.new(.openAICompatible)) }
                }
                .accessibilityIdentifier("helm.ai.addProvider")
            }
        }
        .formStyle(.grouped)
        .frame(width: 600)
        .frame(minHeight: 320)
        .onAppear { savedKeys = Set(providers.map(\.id).filter(hasKey)) }
        .onChange(of: providers) { _, providers in save(providers) }
    }

    private func keyRow(_ id: String) -> some View {
        LabeledContent("API Key") {
            HStack {
                SecureField("API Key", text: typedKey(id), prompt: Text(savedKeys.contains(id) ? "Saved" : "Not Set"))
                    .labelsHidden()
                    .accessibilityIdentifier("helm.ai.provider.key.\(id)")
                    .onSubmit { storeKey(id) }
                Button("Save Key") { storeKey(id) }
                    .accessibilityIdentifier("helm.ai.provider.saveKey.\(id)")
            }
            if let error = keyErrors[id] { Text(error).foregroundStyle(.red) }
        }
    }

    private func storeKey(_ id: String) {
        let key = (typedKeys[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        keyErrors[id] = saveKey(key, id)
        guard keyErrors[id] == nil else { return }
        typedKeys[id] = ""
        if key.isEmpty { savedKeys.remove(id) } else { savedKeys.insert(id) }
    }

    private func remove(_ id: String) {
        keyErrors[id] = saveKey("", id)
        guard keyErrors[id] == nil else { return }
        providers.removeAll { $0.id == id }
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
