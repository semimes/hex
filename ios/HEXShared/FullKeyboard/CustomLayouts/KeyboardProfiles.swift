import Foundation

/// A setting's saved value in a profile: what the App Group holds for its key, or `unset`
/// where it holds nothing, so applying the profile puts that setting back to its default.
nonisolated enum KeyboardProfileValue: Codable, Equatable, Hashable, Sendable {
    case unset
    case bool(Bool)
    case number(Double)
    case string(String)
    case strings([String])
    case table([String: String])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .unset }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([String].self) { self = .strings(value) }
        else { self = .table(try container.decode([String: String].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .unset: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .strings(let value): try container.encode(value)
        case .table(let value): try container.encode(value)
        }
    }

    /// What `defaults` holds for `key`, if a profile can keep it.
    init?(_ object: Any?) {
        switch object {
        case nil: self = .unset
        // NSNumber bridges both: a Bool's own type tells them apart.
        case let value as NSNumber where CFGetTypeID(value) == CFBooleanGetTypeID(): self = .bool(value.boolValue)
        case let value as NSNumber: self = .number(value.doubleValue)
        case let value as String: self = .string(value)
        case let value as [String]: self = .strings(value)
        case let value as [String: String]: self = .table(value)
        default: return nil
        }
    }

    func write(to defaults: UserDefaults, key: String) {
        switch self {
        case .unset: defaults.removeObject(forKey: key)
        case .bool(let value): defaults.set(value, forKey: key)
        case .number(let value):
            // Whole numbers go back as integers, as `integer(forKey:)` readers saved them.
            if value.rounded() == value, abs(value) < Double(Int.max) { defaults.set(Int(value), forKey: key) }
            else { defaults.set(value, forKey: key) }
        case .string(let value): defaults.set(value, forKey: key)
        case .strings(let value): defaults.set(value, forKey: key)
        case .table(let value): defaults.set(value, forKey: key)
        }
    }
}

/// Settings › Keyboard › Profiles: a whole keyboard setup under a name (its languages, each
/// language's layout, custom ones included, and how the keyboard looks, feels and behaves),
/// switched in one tap in Settings or from the Hex key's menu. A profile is a snapshot: it
/// changes only when you save the current setup into it.
nonisolated struct KeyboardProfile: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    /// App Group key to saved value, for the keys in `KeyboardProfileSettings.keys` when it was
    /// saved. A key it doesn't hold (one a later build added) is left as it is when applied.
    var settings: [String: KeyboardProfileValue]

    init(id: UUID = UUID(), name: String, settings: [String: KeyboardProfileValue]) {
        self.id = id
        self.name = name
        self.settings = settings
    }

    /// The theme you made that this profile uses (`settings.keyboardTheme` `custom:<id>`), by id.
    var customThemeID: String? {
        guard case .string(let theme) = settings["settings.keyboardTheme"], theme.hasPrefix("custom:") else { return nil }
        return String(theme.dropFirst("custom:".count))
    }

    /// The Settings › Labs switches this profile's setup needs, which applying it turns on (never
    /// off): Custom layouts for a layout you made, Key colors for a theme other than Automatic,
    /// the compact keyboard's menu for the compact keyboard, Key size for keys not Apple's
    /// size, Sidekick for one pinned beside the keys, and One-handed or Split keyboard for
    /// the mode it has on. Macros, for a layout whose keys run them, is the store's (`KeyboardProfileStore.apply`).
    var labs: [String] {
        var keys: [String] = []
        if !customLayoutIDs.isEmpty { keys.append(CustomLayoutStore.labKey) }
        if case .string(let theme) = settings["settings.keyboardTheme"], theme != KeyboardTheme.automatic.rawValue {
            keys.append("experiments.keyboardThemes")
        }
        if settings["settings.keyboardCompact"] == .bool(true) { keys.append("experiments.compactKeyboard") }
        if KeyboardProfileSettings.keySizeKeys.contains(where: {
            if case .number(let value) = settings[$0] { value != 1 } else { false }
        }) {
            keys.append("experiments.keySize")
        }
        if settings[SidekickSettings.placementKey] == .string(SidekickPlacement.beside.rawValue) { keys.append(SidekickSettings.enabledKey) }
        // One-handed or Split (Settings › Labs) for the mode the profile has on.
        if settings[KeyboardPlacementSettings.oneHandedKey] == .bool(true) { keys.append(KeyboardPlacementSettings.oneHandedLabKey) }
        if settings[KeyboardPlacementSettings.splitKey] == .bool(true) { keys.append(KeyboardPlacementSettings.splitLabKey) }
        return keys
    }

    /// The custom layouts this profile types on (`custom:<id>` in its layout choices).
    var customLayoutIDs: [UUID] {
        guard case .table(let layouts) = settings[LanguageSettings.letterLayoutsKey] else { return [] }
        return layouts.values.sorted().compactMap { value in
            guard value.hasPrefix(CustomLayoutStore.choicePrefix) else { return nil }
            return UUID(uuidString: String(value.dropFirst(CustomLayoutStore.choicePrefix.count)))
        }
    }
}

/// The settings a profile keeps. Add a keyboard setting's App Group key here when it belongs to
/// the keyboard's setup (layout, size, feel, typing behaviour) rather than to you (what Hex
/// learned, privacy, dictation), so profiles carry it. Profiles saved before a key was added
/// leave that setting alone.
nonisolated enum KeyboardProfileSettings {
    static let keys: [String] = [
        // Languages and layouts (`LanguageSettings`).
        "settings.keyboardLanguages",
        "settings.keyboardLayout",
        LanguageSettings.letterLayoutsKey,
        // Layout and size (`FullKeyboardSettings`).
        "settings.keyboardNumberRow",
        "settings.keyboardNumberRowHeight",
        "settings.keyboardGboardLayout",
        "settings.keyboardCompact",
        "settings.keyboardHexKeyLeft",
        "settings.keyboardKeyFlicks",
        // One-handed and split (Settings › Keyboard, `KeyboardPlacementSettings`).
        KeyboardPlacementSettings.oneHandedKey,
        KeyboardPlacementSettings.oneHandedSideKey,
        KeyboardPlacementSettings.oneHandedWidthKey,
        KeyboardPlacementSettings.splitKey,
        KeyboardPlacementSettings.splitGapKey,
        // Feel.
        "settings.keyboardHaptics",
        "settings.keyboardHapticStrength",
        "settings.keyboardHapticIntensity",
        "settings.keyboardHapticSharpness",
        "settings.keyboardKeyPopups",
        "settings.keyboardAnimateSuggestions",
        "settings.keyboardTheme",
        // Typing behaviour.
        "settings.keyboardAutocorrect",
        "settings.keyboardAutoCapitalization",
        "experiments.spatialAutocorrect",
        "experiments.swipeTyping",
        "settings.keyboardSpaceSwipeSwitchesLanguage",
        "settings.keyboardSuggestSwearWords",
        "settings.keyboardEmojiSuggestions",
        "experiments.hideWordSuggestions",
        // Whether Sidekick is pinned beside the keys (`SidekickSettings.placement`). Its panels,
        // their order, rules and macros are yours.
        SidekickSettings.placementKey,
    ] + keySizeKeys

    /// Settings › Keyboard › Key size (`FullKeyboardSettings.keySize`), each a share of Apple's.
    static let keySizeKeys = [
        "settings.keyboardKeyHeight",
        "settings.keyboardKeySpacing",
        "settings.keyboardKeyRoundness",
        "settings.keyboardLandscapeKeyHeight",
    ]
}

/// Profiles in the App Group (`keyboard.profiles`, a JSON array) and the one last applied
/// (`keyboard.profiles.active`).
nonisolated struct KeyboardProfileStore {
    static let key = "keyboard.profiles"
    static let activeKey = "keyboard.profiles.active"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var profiles: [KeyboardProfile] {
        guard let data = defaults?.data(forKey: Self.key),
              let entries = try? JSONDecoder().decode([Lossy<KeyboardProfile>].self, from: data) else { return [] }
        return entries.compactMap(\.value)
    }

    /// The profile last applied, while it still exists.
    var activeID: UUID? {
        guard let id = defaults?.string(forKey: Self.activeKey).flatMap(UUID.init(uuidString:)),
              profiles.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    /// The keyboard's setup now, as a profile named `name`.
    func capture(name: String, id: UUID = UUID()) -> KeyboardProfile {
        var settings: [String: KeyboardProfileValue] = [:]
        for key in KeyboardProfileSettings.keys {
            if let value = KeyboardProfileValue(defaults?.object(forKey: key)) { settings[key] = value }
        }
        return KeyboardProfile(id: id, name: name, settings: settings)
    }

    /// Adds `profile`, or replaces the saved one with its id.
    func save(_ profile: KeyboardProfile) {
        var all = profiles
        if let index = all.firstIndex(where: { $0.id == profile.id }) { all[index] = profile } else { all.append(profile) }
        write(all)
    }

    func delete(id: UUID) {
        write(profiles.filter { $0.id != id })
        if defaults?.string(forKey: Self.activeKey) == id.uuidString { defaults?.removeObject(forKey: Self.activeKey) }
    }

    /// Makes `profile` the keyboard's setup: each setting it keeps written back, only those in
    /// `KeyboardProfileSettings.keys`, so a file can't change anything else, and the Labs
    /// switches it needs turned on (`KeyboardProfile.labs`).
    func apply(_ profile: KeyboardProfile) {
        guard let defaults else { return }
        let allowed = Set(KeyboardProfileSettings.keys)
        for (key, value) in profile.settings where allowed.contains(key) {
            value.write(to: defaults, key: key)
        }
        for key in profile.labs { defaults.set(true, forKey: key) }
        let layouts = Set(profile.customLayoutIDs)
        if CustomLayoutStore(defaults: defaults).layouts.contains(where: { layouts.contains($0.id) && !$0.macroIDs.isEmpty }) {
            defaults.set(true, forKey: "experiments.macros")
        }
        defaults.set(profile.id.uuidString, forKey: Self.activeKey)
    }

    private func write(_ profiles: [KeyboardProfile]) {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        defaults?.set(data, forKey: Self.key)
    }
}

/// Any JSON value, kept as it was read: themes you made (`keyboard.themes`, each a
/// `"hex.keyboard-theme"` document with an `id`) travel in a setup file without this file
/// knowing their fields.
nonisolated indirect enum SetupJSON: Codable, Equatable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([SetupJSON])
    case object([String: SetupJSON])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([SetupJSON].self) { self = .array(value) }
        else { self = .object(try container.decode([String: SetupJSON].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// An object's string field.
    subscript(_ key: String) -> String? {
        guard case .object(let fields) = self, case .string(let value)? = fields[key] else { return nil }
        return value
    }
}

/// Settings › Keyboard › Key colors' themes you made, as the App Group keeps them
/// (`keyboard.themes`, a JSON array of `"hex.keyboard-theme"` documents), read and written whole.
nonisolated struct SavedKeyboardThemes {
    static let key = "keyboard.themes"
    static let format = "hex.keyboard-theme"
    let defaults: UserDefaults?

    var themes: [SetupJSON] {
        guard let data = defaults?.data(forKey: Self.key),
              case .array(let themes)? = try? JSONDecoder().decode(SetupJSON.self, from: data) else { return [] }
        return themes
    }

    /// Adds each theme, or replaces the saved one with its id; only theme documents with an id.
    func save(_ incoming: [SetupJSON]) {
        var all = themes
        for theme in incoming where theme["format"] == Self.format {
            guard let id = theme["id"] else { continue }
            if let index = all.firstIndex(where: { $0["id"] == id }) { all[index] = theme } else { all.append(theme) }
        }
        guard let data = try? JSONEncoder().encode(SetupJSON.array(all)) else { return }
        defaults?.set(data, forKey: Self.key)
    }
}

/// The file Settings exports and imports (`.json`): custom layouts, profiles and the themes they
/// use, alone or together, so one file shares a layout, a profile with the layouts and theme it
/// uses, or everything as a backup. Settings › Labs › Keyboard setup file adds panels, rules and
/// the settings in use (`KeyboardSetupItem`), still version 1: an older Hex reads what it knows.
nonisolated struct KeyboardSetupFile: Codable, Equatable, Sendable {
    static let format = "hex.keyboard-setup"
    static let version = 1

    var format: String = Self.format
    var version: Int = Self.version
    var layouts: [CustomKeyboardLayout]
    var profiles: [KeyboardProfile]
    /// Themes you made that the profiles use (`SavedKeyboardThemes`). A profile whose theme is
    /// missing draws Automatic.
    var themes: [SetupJSON]
    /// Macros the layouts' keys run (`KeyAction.macro`, Settings › Labs › Macros).
    var macros: [KeyboardMacro]
    /// Sidekick's script panels, never the state they saved.
    var panels: [KeyboardPanel]
    var rules: [AdaptiveRule]
    /// The settings in use, by App Group key (`KeyboardSetupSettings.keys`).
    var settings: [String: KeyboardProfileValue]?
    /// How many entries this Hex couldn't read and left out.
    var skipped = 0

    init(
        layouts: [CustomKeyboardLayout] = [], profiles: [KeyboardProfile] = [], themes: [SetupJSON] = [], macros: [KeyboardMacro] = [],
        panels: [KeyboardPanel] = [], rules: [AdaptiveRule] = [], settings: [String: KeyboardProfileValue]? = nil
    ) {
        self.layouts = layouts
        self.profiles = profiles
        self.themes = themes
        self.macros = macros
        self.panels = panels
        self.rules = rules
        self.settings = settings
    }

    private enum CodingKeys: String, CodingKey {
        case format, version, layouts, profiles, themes, macros, panels, rules, settings
    }

    enum ImportError: Error, Equatable {
        /// Not JSON, or not a Hex keyboard file.
        case unreadable
        /// A later Hex's file.
        case newerVersion
        case empty
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decode(String.self, forKey: .format)
        version = try container.decode(Int.self, forKey: .version)
        // One layout or profile Hex can't read doesn't lose the rest.
        var skipped = 0
        func entries<Value: Decodable>(_ key: CodingKeys) throws -> [Value] {
            let all = try container.decodeIfPresent([Lossy<Value>].self, forKey: key) ?? []
            let read = all.compactMap(\.value)
            skipped += all.count - read.count
            return read
        }
        layouts = try entries(.layouts)
        profiles = try entries(.profiles)
        themes = try entries(.themes)
        macros = try (entries(.macros) as [KeyboardMacro]).map(\.clamped)
        panels = try (entries(.panels) as [KeyboardPanel]).map(\.clamped)
        rules = try (entries(.rules) as [AdaptiveRule]).map(\.clamped)
        settings = try container.decodeIfPresent([String: Lossy<KeyboardProfileValue>].self, forKey: .settings)?
            .compactMapValues(\.value)
        self.skipped = skipped
    }

    static func read(_ data: Data) throws(ImportError) -> KeyboardSetupFile {
        guard let file = try? JSONDecoder().decode(KeyboardSetupFile.self, from: data), file.format == format else {
            throw .unreadable
        }
        guard file.version <= version else { throw .newerVersion }
        guard !file.layouts.isEmpty || !file.profiles.isEmpty || !file.themes.isEmpty || !file.macros.isEmpty
            || !file.panels.isEmpty || !file.rules.isEmpty || file.settings?.isEmpty == false else { throw .empty }
        return file
    }

    func data() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }

    /// The file for `profiles`, with the custom layouts they type on, the macros those layouts'
    /// keys run and the themes they use.
    static func exporting(profiles: [KeyboardProfile], layouts store: CustomLayoutStore, themes: SavedKeyboardThemes? = nil) -> KeyboardSetupFile {
        let ids = Set(profiles.flatMap(\.customLayoutIDs))
        let themeIDs = Set(profiles.compactMap(\.customThemeID))
        let themes = (themes ?? SavedKeyboardThemes(defaults: store.storage)).themes.filter { $0["id"].map(themeIDs.contains) == true }
        let layouts = store.layouts.filter { ids.contains($0.id) }
        let macroIDs = Set(layouts.flatMap(\.macroIDs))
        let macros = KeyboardMacroStore.saved(in: store.storage).filter { macroIDs.contains($0.id) }
        return KeyboardSetupFile(layouts: layouts, profiles: profiles, themes: themes, macros: macros)
    }

    /// Saves the file's layouts, profiles, themes and macros beside yours; one with the id of one
    /// you have replaces it (a backup restored, or a newer copy of a layout shared before).
    func importInto(layouts: CustomLayoutStore, profiles: KeyboardProfileStore) {
        self.layouts.forEach(layouts.save)
        self.profiles.forEach(profiles.save)
        SavedKeyboardThemes(defaults: layouts.storage).save(themes)
        if !macros.isEmpty {
            var all = KeyboardMacroStore.saved(in: layouts.storage)
            for macro in macros {
                if let index = all.firstIndex(where: { $0.id == macro.id }) { all[index] = macro } else { all.append(macro) }
            }
            KeyboardMacroStore.save(all, in: layouts.storage)
        }
    }
}
