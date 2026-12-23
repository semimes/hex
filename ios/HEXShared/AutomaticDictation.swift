import Foundation

/// What Automatic hears with the speech model picked: of the languages the keyboard types, the
/// ones the model knows, all of them without one being picked, and the ones it doesn't. The Hex
/// key menu, the dictation bar and Settings › Dictation name them from here.
nonisolated struct AutomaticDictation: Equatable, Sendable {
    /// The keyboard's languages the model knows (BCP 47), the one Automatic starts from first.
    /// Empty when it doesn't know that one: then it dictates nothing.
    var hears: [String]
    /// The keyboard's languages it doesn't know, which come out as words of one it does.
    var misses: [String]
    /// Another of Hex's models knows them all, so the keyboard offers it.
    var hasBetterModel: Bool

    /// Nil where Apple's speech recognition may dictate, which hears one language at a time
    /// (`LanguageSettings.automaticDictationLanguage`).
    static func current(
        defaults: UserDefaults? = KeyboardBridge.sharedDefaults,
        preferred: [String] = Locale.preferredLanguages,
        physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory,
        multilingualOnDisk: (MultilingualModel, String) -> MultilingualModel? = { picked, language in
            let model = SpeechModelStore.multilingualOnDisk(picked: picked, language: language)
            return SpeechModelStore.isComplete(SpeechModelStore.availableFolder(of: model)) ? model : nil
        }
    ) -> AutomaticDictation? {
        let own = OwnSpeechModelsSettings(defaults: defaults)
        guard own.isActive(physicalMemory: physicalMemory) else { return nil }
        let settings = LanguageSettings(defaults: defaults)
        guard let first = settings.keyboardDictationLanguage(preferred: preferred) ?? preferred.first else { return nil }
        let multilingual = MultilingualParakeetSettings(defaults: defaults)
        // Until the picked model is here, English's dictates.
        let model = multilingual.isEnabled ? multilingualOnDisk(multilingual.model, first) : nil
        let takesCohereNano = own.takesCohereNano
        func knows(_ language: String) -> Bool {
            if takesCohereNano { return CohereNanoSettings.tokenID(for: language) != nil }
            return model?.supports(language) ?? SpeechLanguagePicker.isEnglish(language)
        }
        let firstCode = code(first)
        let languages = [first] + settings.keyboardDictationLanguages(preferred: preferred).filter { code($0) != firstCode }
        let picksAll = multilingual.isEnabled && !takesCohereNano && languages.allSatisfy(multilingual.model.supports)
        return AutomaticDictation(
            hears: knows(first) ? languages.filter(knows) : [],
            misses: languages.filter { !knows($0) },
            hasBetterModel: !languages.allSatisfy(knows) && !picksAll
                && MultilingualParakeetSettings.fits(physicalMemory: physicalMemory)
                && MultilingualModel.allCases.contains { languages.allSatisfy($0.supports) }
        )
    }

    func misses(_ language: String) -> Bool {
        misses.contains { Self.code($0) == Self.code(language) }
    }

    private static func code(_ identifier: String) -> String? {
        Locale(identifier: identifier).language.languageCode?.identifier
    }

    /// "English + Română", "English + 2 more", or "English only" where it misses one. Nil when
    /// it hears none.
    func summary(naming name: (String) -> String = DictationLanguageSwitch.nativeName(for:)) -> String? {
        guard let first = hears.first.map(name) else { return nil }
        switch hears.count {
        case 1: return misses.isEmpty ? first : String(localized: "\(first) only")
        case 2: return "\(first) + \(name(hears[1]))"
        default: return String(localized: "\(first) + \(hears.count - 1) more")
        }
    }

    /// "Română", or "Română, Polski", for the offer of a model that knows them.
    func missing(naming name: (String) -> String = DictationLanguageSwitch.nativeName(for:)) -> String {
        misses.map(name).joined(separator: ", ")
    }
}
