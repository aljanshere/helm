extension SettingKey where Value == Bool {
    public static var hyperKeyEnabled: Self {
        Self(name: "hyper_key_enabled", defaultValue: false, parse: { Bool($0) }, format: { String($0) })
    }

    public static var hyperKeyIncludeShift: Self {
        Self(name: "hyper_key_include_shift", defaultValue: true, parse: { Bool($0) }, format: { String($0) })
    }
}
