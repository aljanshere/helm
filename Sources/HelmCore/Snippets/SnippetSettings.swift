extension SettingKey where Value == Bool {
    public static var snippetExpansionEnabled: Self {
        Self(name: "snippet_expansion_enabled", defaultValue: true, parse: { Bool($0) }, format: { String($0) })
    }
}
