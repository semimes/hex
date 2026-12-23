import Foundation
import NaturalLanguage

/// The models Settings › Dictation › Speech model offers for many languages, which they hear
/// without being told which.
nonisolated enum MultilingualModel: String, CaseIterable, Sendable {
    /// Parakeet Ultra: the more accurate one, and the one Multilingual always was.
    case ultra
    /// NVIDIA's Parakeet TDT 0.6B v3: about 150 MB smaller.
    case v3
    /// GigaAM Multilingual v2: other languages, fewer errors, and the largest. Not FluidAudio's:
    /// Hex runs it itself (`GigaAMRuntime`).
    case gigaAM

    /// The languages it knows (ISO 639-1).
    var languages: Set<String> {
        switch self {
        case .ultra, .v3:
            [
                "bg", "cs", "da", "de", "el", "en", "es", "et", "fi", "fr", "hr", "hu", "it",
                "lt", "lv", "mt", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "uk",
            ]
        case .gigaAM:
            [
                "az", "ba", "be", "de", "en", "es", "fr", "hy", "it", "ka", "kk", "ky", "nl",
                "pl", "pt", "ro", "ru", "tg", "tk", "tt", "uz",
            ]
        }
    }

    func supports(_ language: String?) -> Bool {
        guard let language, let code = Locale(identifier: language).language.languageCode?.identifier else {
            return false
        }
        return languages.contains(code)
    }
}

/// Settings › Dictation › Model: Multilingual, in the shared App Group so the keyboard reads
/// it too. Off by default. While it's on and Hex has the model ready, Hex dictates the picked
/// model's languages with it (`ParakeetUltraTranscriber`), which hears them mixed within a
/// sentence (Dutch with English words). The keyboard dictates them itself: with Parakeet Ultra
/// once Settings › Dictation › Speech model in keyboard has it loaded there, and with Apple's
/// speech recognition until then or wherever it can't load (`KeyboardParakeetPlan`). Until
/// it's ready, Hex dictates as it would with the experiment off.
nonisolated struct MultilingualParakeetSettings {
    static let enabledKey = "experiments.multilingualParakeet"
    static let modelKey = "experiments.multilingualParakeet.model"
    static let launchArgument = "--experiment-multilingual-parakeet"

    /// As Parakeet V2: 6 GB iPhones report about 5.5 GB, 4 GB ones (iPhone 12, 13) under 4 GB.
    static let minimumPhysicalMemory: UInt64 = 5 << 30

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get { defaults?.bool(forKey: Self.enabledKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    /// The picked one of the models. Ultra until another is picked.
    var model: MultilingualModel {
        get { defaults?.string(forKey: Self.modelKey).flatMap(MultilingualModel.init(rawValue:)) ?? .ultra }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Self.modelKey) }
    }

    /// Turned off by the person, as stored: never set reads false here, and so does an App
    /// Group iOS doesn't let Hex read yet (a launch before the iPhone's first unlock), which
    /// must not delete a model that is on.
    var isTurnedOff: Bool {
        defaults?.object(forKey: Self.enabledKey) as? Bool == false
    }

    /// Whether this iPhone has the memory to load it at all.
    static func fits(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Bool {
        physicalMemory >= minimumPhysicalMemory
    }

    /// The language (BCP 47) the picked model dictates in, or nil while it doesn't dictate: the
    /// experiment off, an iPhone without the memory, or a language it doesn't know, which
    /// stays with the engine Hex uses without it. The one set, else the keyboard's language
    /// Automatic follows, else the iPhone's first language.
    func language(
        set: String? = LanguageSettings().dictationLanguage,
        keyboard: String? = LanguageSettings().keyboardDictationLanguage(),
        preferred: [String] = Locale.preferredLanguages,
        physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) -> String? {
        guard isEnabled, Self.fits(physicalMemory: physicalMemory) else { return nil }
        guard let wanted = set ?? keyboard ?? preferred.first else { return nil }
        return model.supports(wanted) ? wanted : nil
    }

    /// The language (BCP 47) `text` came out in, for the steps after it (fillers, spoken
    /// punctuation, numbers, cleanup). The model hears its languages without being told which;
    /// on Automatic the text itself decides between `language` and the keyboard's other languages
    /// the model knows (with none, the iPhone's next), so none has to be selected. A language
    /// picked by hand stays, unless Labs › Two-language dictation is on. `language` too when
    /// there is no other language, or the text is unclear.
    func language(
        of text: String,
        dictatedIn language: String,
        preferred: [String] = Locale.preferredLanguages
    ) -> String {
        let settings = LanguageSettings(defaults: defaults)
        guard settings.dictationLanguage == nil || TwoLanguageDictationSettings(defaults: defaults).isEnabled else {
            return language
        }
        func code(_ identifier: String) -> String? { Locale(identifier: identifier).language.languageCode?.identifier }
        let model = model
        guard let primary = code(language) else { return language }
        func isOther(_ identifier: String) -> Bool { code(identifier) != primary && model.supports(identifier) }
        var others = settings.keyboardDictationLanguages(preferred: preferred).filter(isOther)
        if others.isEmpty { others = Array(preferred.filter(isOther).prefix(1)) }
        guard !others.isEmpty else { return language }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = ([primary] + others.compactMap(code)).map { NLLanguage($0) }
        recognizer.processString(text)
        guard let heard = recognizer.languageHypotheses(withMaximum: 1).first, heard.value >= Self.clearlyOther else {
            return language
        }
        return others.first { code($0) == heard.key.rawValue } ?? language
    }

    /// How sure the text must be in the other language: "OK" or a name alone stays with the
    /// dictation language.
    static let clearlyOther = 0.8

    /// Simulator scenes pass `--experiment-multilingual-parakeet` to turn the experiment on.
    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) {
            isEnabled = true
        }
    }
}
