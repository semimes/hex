import Foundation

/// Settings › Labs › Your tweaks › Only Hex's speech models, in the App Group so the keyboard
/// reads it too. On by default. While it's active, Apple's speech recognition writes nothing: not
/// the text, not the live words, not while a model of Hex's downloads, loads or can't load. The
/// keyboard then waits for its model, or says why it can't dictate with Open Hex
/// (`KeyboardSelfDictation.Reason.ownModel`). Never active on an iPhone without the memory for
/// Hex's models, where Apple's is the only one there is.
nonisolated struct OwnSpeechModelsSettings {
    static let enabledKey = "experiments.ownSpeechModelsOnly"
    /// How long a dictation waits for a model that is still loading in the keyboard, under
    /// `KeyboardJobWatchdog.transcription`.
    static let loadPatience: TimeInterval = 90

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get { defaults?.object(forKey: Self.enabledKey) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    func isActive(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Bool {
        isEnabled && KeyboardParakeetSettings.fits(physicalMemory: physicalMemory, english: .picked(defaults))
    }

    /// The longest recording a model of Hex's reads in the keyboard: `cap` where Apple's speech
    /// recognition takes longer ones, else ten minutes. The memory it needs is still checked
    /// (`KeyboardParakeetBudget.allowsTranscription`).
    func longestAudio(cap: TimeInterval) -> TimeInterval {
        isActive() ? max(cap, 600) : cap
    }

    /// Whether the keyboard has a model of Hex's it can dictate with now or once it has loaded:
    /// picked, on the iPhone, for this language, and not one the keyboard last said it can't use.
    func keyboardHasModel() -> Bool {
        if takesCohereNano { return CohereNanoSettings(defaults: defaults).keyboardState?.state != .unavailable }
        guard let model = KeyboardParakeetPlan.current(defaults: defaults).modelChoice?.model else { return false }
        let settings = KeyboardParakeetSettings(defaults: defaults)
        return settings.keyboardState?.state != .unavailable
            || settings.keyboardStateIsMultilingual != model.isMultilingual
            || settings.purgesCompiled
    }

    /// The same conditions as the keyboard's own pick of the 14-language model
    /// (`KeyboardCohereNano.choice`).
    private var takesCohereNano: Bool {
        CohereNanoSettings(defaults: defaults).isEnabled
            && KeyboardParakeetSettings(defaults: defaults).isEnabled
            && CohereNanoModelStore.isKeyboardEligible()
            && !ParakeetLoadGuard(model: "keyboardCohereNano", defaults: defaults ?? .standard).lastLoadWasInterrupted
            && CohereNanoSettings.resolvedLanguage(settings: LanguageSettings(defaults: defaults)) != nil
            && CohereNanoModelStore.isInstalled()
    }
}
