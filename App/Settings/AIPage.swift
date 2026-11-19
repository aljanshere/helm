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
                        field("Name", text: $provider.name, id: "helm.ai.provider.name.\(provider.id)")
                        field("Base URL", text: $provider.baseURL, id: "helm.ai.provider.baseURL.\(provider.id)")
                    }
                    field(
                        "Models", text: models($provider), prompt: Text("Comma-separated"),
                        id: "helm.ai.provider.models.\(provider.id)"
                    )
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
        .textFieldStyle(FieldBoxStyle())
        .onAppear { savedKeys = Set(providers.map(\.id).filter(hasKey)) }
        .onChange(of: providers) { _, providers in save(providers) }
    }

    /// A grouped Form draws a titled text field in its own row style, so the field hides its title and the row's
    /// label shows it, which lets `FieldBoxStyle` draw the field.
    private func field(_ title: String, text: Binding<String>, prompt: Text? = nil, id: String) -> some View {
        FieldRow(title: title) {
            TextField(title, text: text, prompt: prompt)
                .labelsHidden()
                .accessibilityIdentifier(id)
        }
    }

    private func keyRow(_ id: String) -> some View {
        FieldRow(title: "API Key") {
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
