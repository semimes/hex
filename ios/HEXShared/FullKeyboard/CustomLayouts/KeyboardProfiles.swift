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
        // Key size (Settings › Keyboard › Key size, `FullKeyboardSettings.keySize`).
        "settings.keyboardKeyHeight",
        "settings.keyboardKeySpacing",
        "settings.keyboardKeyRoundness",
        "settings.keyboardLandscapeKeyHeight",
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
    /// `KeyboardProfileSettings.keys`, so a file can't change anything else.
    func apply(_ profile: KeyboardProfile) {
        guard let defaults else { return }
        let allowed = Set(KeyboardProfileSettings.keys)
        for (key, value) in profile.settings where allowed.contains(key) {
            value.write(to: defaults, key: key)
        }
        defaults.set(profile.id.uuidString, forKey: Self.activeKey)
    }

    private func write(_ profiles: [KeyboardProfile]) {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        defaults?.set(data, forKey: Self.key)
    }
}

/// The file Settings exports and imports (`.json`): custom layouts and profiles, alone or
/// together, so one file shares a layout, a profile with the layouts it types on, or everything
/// as a backup.
nonisolated struct KeyboardSetupFile: Codable, Equatable, Sendable {
    static let format = "hex.keyboard-setup"
    static let version = 1

    var format: String = Self.format
    var version: Int = Self.version
    var layouts: [CustomKeyboardLayout]
    var profiles: [KeyboardProfile]

    init(layouts: [CustomKeyboardLayout] = [], profiles: [KeyboardProfile] = []) {
        self.layouts = layouts
        self.profiles = profiles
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
        layouts = (try container.decodeIfPresent([Lossy<CustomKeyboardLayout>].self, forKey: .layouts) ?? []).compactMap(\.value)
        profiles = (try container.decodeIfPresent([Lossy<KeyboardProfile>].self, forKey: .profiles) ?? []).compactMap(\.value)
    }

    static func read(_ data: Data) throws(ImportError) -> KeyboardSetupFile {
        guard let file = try? JSONDecoder().decode(KeyboardSetupFile.self, from: data), file.format == format else {
            throw .unreadable
        }
        guard file.version <= version else { throw .newerVersion }
        guard !file.layouts.isEmpty || !file.profiles.isEmpty else { throw .empty }
        return file
    }

    func data() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }

    /// The file for `profiles`, with the custom layouts they type on.
    static func exporting(profiles: [KeyboardProfile], layouts store: CustomLayoutStore) -> KeyboardSetupFile {
        let ids = Set(profiles.flatMap(\.customLayoutIDs))
        return KeyboardSetupFile(layouts: store.layouts.filter { ids.contains($0.id) }, profiles: profiles)
    }

    /// Saves the file's layouts and profiles beside yours; one with the id of one you have
    /// replaces it (a backup restored, or a newer copy of a layout shared before).
    func importInto(layouts: CustomLayoutStore, profiles: KeyboardProfileStore) {
        self.layouts.forEach(layouts.save)
        self.profiles.forEach(profiles.save)
    }
}
