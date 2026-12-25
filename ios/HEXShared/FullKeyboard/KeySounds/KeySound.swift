import Foundation

/// Which of a pack's three sounds a key plays, as Apple's keyboard has a sound for each.
nonisolated enum KeySoundRole: String, CaseIterable, Sendable {
    case letter
    case delete
    /// Space, shift, return and every other key that types no character.
    case modifier

    /// Bars and panels have no key kind: they sound like a letter.
    init(_ kind: KeyKind?) {
        switch kind {
        case nil, .character: self = .letter
        case .delete: self = .delete
        default: self = .modifier
        }
    }
}

/// The packs Hex ships, made by `scripts/build-key-sounds.py`.
nonisolated enum KeySoundPack: String, CaseIterable, Sendable {
    case thock
    case clicky
    case typewriter
    case bubble
}

/// What a key press plays in place of iOS's click, with Settings › Labs › Key sounds on.
nonisolated enum KeySound: Hashable, Sendable {
    case pack(KeySoundPack)
    /// A clip you imported (`KeySoundClipStore`), the same for every key.
    case clip(UUID)

    init?(rawValue: String) {
        if let pack = KeySoundPack(rawValue: rawValue) {
            self = .pack(pack)
        } else if rawValue.hasPrefix("clip:"), let id = UUID(uuidString: String(rawValue.dropFirst(5))) {
            self = .clip(id)
        } else {
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case .pack(let pack): pack.rawValue
        case .clip(let id): "clip:\(id.uuidString)"
        }
    }

    /// The WAV this plays for `role`.
    func file(for role: KeySoundRole, bundle: Bundle, clips: URL?) -> URL? {
        switch self {
        case .pack(let pack): bundle.url(forResource: "key-\(pack.rawValue)-\(role.rawValue)", withExtension: "wav")
        case .clip(let id): clips?.appendingPathComponent(KeySoundClip.fileName(id))
        }
    }
}

/// Settings › Labs › Key sounds (off by default), in the App Group: the keyboard reads them only
/// with Full Access, which its sounds need too.
@MainActor
struct KeySoundSettings {
    nonisolated static let enabledKey = "experiments.keySounds"
    nonisolated static let soundKey = "settings.keyboardKeySound"
    nonisolated static let volumeKey = "settings.keyboardKeySoundVolume"
    nonisolated static let defaultVolume = 0.5
    /// Simulator scenes pass `--experiment-key-sounds`.
    static let launchArgument = "--experiment-key-sounds"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get { defaults?.bool(forKey: Self.enabledKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    /// Thock until you choose, so turning the lab on is heard.
    var sound: KeySound {
        get { defaults?.string(forKey: Self.soundKey).flatMap(KeySound.init(rawValue:)) ?? .pack(.thock) }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Self.soundKey) }
    }

    /// 0.1 to 1, over iOS's own volume, which a key sound can't exceed.
    var volume: Double {
        get { min(max(defaults?.object(forKey: Self.volumeKey) as? Double ?? Self.defaultVolume, 0.1), 1) }
        nonmutating set { defaults?.set(newValue, forKey: Self.volumeKey) }
    }

    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) { isEnabled = true }
    }
}
