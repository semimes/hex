import Foundation

/// Settings › Keyboard › Layouts: your custom layouts, kept in the App Group as one JSON array
/// (`keyboard.customLayouts`) so the keyboard reads what Hex saved. A language types on one
/// when Settings › Keyboard › Languages › Layout picks it, stored beside the built-in choices
/// as `custom:<id>` (`LanguageSettings.letterLayout(for:)`); a build without custom layouts
/// reads that as unknown and types on the language's own layout.
nonisolated struct CustomLayoutStore {
    static let key = "keyboard.customLayouts"
    /// Settings › Labs › Custom layouts (`FullKeyboardSettings.customLayouts`), read here
    /// without the main actor.
    static let labKey = "experiments.customLayouts"
    static let choicePrefix = "custom:"

    private let defaults: UserDefaults?
    /// The store the layouts are kept in, for what's kept beside them.
    var storage: UserDefaults? { defaults }

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Every saved layout, in the order made. One that can't be read (a newer build's, a
    /// damaged entry) is skipped, not the whole list, and stays saved until the list is written.
    var layouts: [CustomKeyboardLayout] {
        guard let data = defaults?.data(forKey: Self.key),
              let entries = try? JSONDecoder().decode([Lossy<CustomKeyboardLayout>].self, from: data) else { return [] }
        return entries.compactMap { $0.value?.sanitized() }
    }

    func layout(id: UUID) -> CustomKeyboardLayout? {
        layouts.first { $0.id == id }
    }

    func layouts(for language: KeyboardLanguage) -> [CustomKeyboardLayout] {
        layouts.filter { $0.language == language }
    }

    /// Adds `layout`, or replaces the saved one with its id.
    func save(_ layout: CustomKeyboardLayout) {
        var all = layouts
        let clean = layout.sanitized()
        if let index = all.firstIndex(where: { $0.id == clean.id }) {
            all[index] = clean
        } else {
            all.append(clean)
        }
        write(all)
    }

    /// Removes the layout; a language typing on it goes back to the layout it was copied from.
    func delete(id: UUID) {
        let all = layouts
        guard let removed = all.first(where: { $0.id == id }) else { return }
        write(all.filter { $0.id != id })
        let settings = LanguageSettings(defaults: defaults)
        if settings.customLayoutID(for: removed.language) == id {
            settings.setLetterLayout(removed.base, for: removed.language)
        }
    }

    private func write(_ layouts: [CustomKeyboardLayout]) {
        guard let data = try? JSONEncoder().encode(layouts) else { return }
        defaults?.set(data, forKey: Self.key)
    }
}

/// One entry of a list that decodes to nil instead of failing the list.
nonisolated struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

extension LanguageSettings {
    /// The custom layout Settings › Keyboard › Languages › Layout picked for `language`, if
    /// it still exists and types that language.
    /// Off with Settings › Labs › Custom layouts: the keys type on the layout it was copied from,
    /// and nothing you made is deleted.
    func customLayout(for language: KeyboardLanguage) -> CustomKeyboardLayout? {
        guard storage?.bool(forKey: CustomLayoutStore.labKey) == true else { return nil }
        return savedCustomLayout(for: language)
    }

    /// The custom layout picked for `language`, with the lab on or off.
    func savedCustomLayout(for language: KeyboardLanguage) -> CustomKeyboardLayout? {
        guard let id = customLayoutID(for: language),
              let layout = CustomLayoutStore(defaults: storage).layout(id: id),
              layout.language == language else { return nil }
        return layout
    }

    func customLayoutID(for language: KeyboardLanguage) -> UUID? {
        guard let stored = letterLayouts[language.rawValue], stored.hasPrefix(CustomLayoutStore.choicePrefix) else { return nil }
        return UUID(uuidString: String(stored.dropFirst(CustomLayoutStore.choicePrefix.count)))
    }

    /// Picks a custom layout for its language.
    func setCustomLayout(_ layout: CustomKeyboardLayout) {
        var all = letterLayouts
        all[layout.language.rawValue] = CustomLayoutStore.choicePrefix + layout.id.uuidString
        storage?.set(all, forKey: Self.letterLayoutsKey)
    }
}
