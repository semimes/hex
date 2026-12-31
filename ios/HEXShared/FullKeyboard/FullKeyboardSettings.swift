import Foundation

/// How hard the keys' haptic tap is (Settings › Keyboard › Strength). Light by default: testers
/// found Medium, the default until TestFlight in November 2026, too strong.
nonisolated enum KeyHapticStrength: String, CaseIterable, Sendable {
    case light
    case medium
    case strong
}

/// Settings › Keyboard › Haptics' feel pad: how hard each key's tap is (`intensity`) and how
/// crisp (`sharpness`, a dull thud at 0 to a click at 1), as Core Haptics plays a transient.
nonisolated struct KeyHapticFeel: Equatable, Hashable, Sendable {
    /// Below this a tap is too faint to feel on an iPhone's Taptic Engine.
    static let intensityRange: ClosedRange<Double> = 0.15...1
    static let sharpnessRange: ClosedRange<Double> = 0...1

    let intensity: Double
    let sharpness: Double

    init(intensity: Double, sharpness: Double) {
        self.intensity = min(max(intensity, Self.intensityRange.lowerBound), Self.intensityRange.upperBound)
        self.sharpness = min(max(sharpness, Self.sharpnessRange.lowerBound), Self.sharpnessRange.upperBound)
    }

    /// The feel Light, Medium and Strong played (`CoreHapticsKeyTickDriver`), so a strength
    /// chosen before the pad keeps its feel.
    init(_ strength: KeyHapticStrength) {
        switch strength {
        case .light: self.init(intensity: 0.45, sharpness: 0.85)
        case .medium: self.init(intensity: 0.75, sharpness: 0.85)
        case .strong: self.init(intensity: 1.0, sharpness: 0.65)
        }
    }
}

/// Settings › Keyboard › Auto-start, while the dictation bar is chosen: whether the bar starts
/// dictating by itself as it shows, so Dictate needs no tap.
nonisolated enum DictationBarAutoStart: String, CaseIterable, Sendable {
    case never
    /// Only when you switch to Hex from another keyboard in the same field
    /// (`KeyboardSwitchGuess`), not when a field opens with Hex already chosen.
    case whenSwitching
    case always
}

/// Settings › Labs › Korean keyboard (두벌식), read where the pure language helpers need
/// it before a keyboard exists (Settings' Languages list, Automatic). Stored as
/// `experiments.koreanKeyboard`, off by default like every experiment.
nonisolated enum KoreanKeyboardExperiment {
    static let key = "experiments.koreanKeyboard"

    static var isEnabled: Bool {
        KeyboardBridge.sharedDefaults?.bool(forKey: key) ?? false
    }

    /// The flag in a store a caller already owns (LanguageSettings' injected defaults), so a
    /// test's own suite decides without touching the App Group.
    static func isEnabled(in defaults: UserDefaults?) -> Bool {
        guard let defaults else { return isEnabled }
        return defaults.object(forKey: key) as? Bool ?? false
    }
}

/// The full keyboard's switches in the shared App Group.
///
/// Without Full Access an iPhone may not let the keyboard read the App Group (the simulator
/// does), so every switch's default must work there: the full keyboard, which types
/// without Full Access.
@MainActor
struct FullKeyboardSettings {
    static let launchArgument = "--experiment-full-keyboard"
    static let emojiLaunchArgument = "--experiment-emoji"
    static let emojiLettersLaunchArgument = "--experiment-emoji-letters"
    /// Simulator scenes pass `--experiment-keyboard-themes` for Settings › Labs ›
    /// Key colors.
    static let keyboardThemesLaunchArgument = "--experiment-keyboard-themes"
    /// Simulator scenes pass `--keyboard-theme <automatic|black|white|navy|forest|ember>` for
    /// the full keyboard's theme (with the experiment on).
    static let keyboardThemeLaunchArgument = "--keyboard-theme"
    static let swipeLaunchArgument = "--experiment-swipe"
    static let twoThumbSelectionLaunchArgument = "--experiment-two-thumb-selection"
    static let trackpadHapticsLaunchArgument = "--experiment-trackpad-haptics"
    static let coreHapticsKeyTicksLaunchArgument = "--experiment-core-haptics-key-ticks"
    /// Simulator scenes pass `--hex-key left` (or `right`) for Settings › Keyboard › Hex key.
    static let hexKeyLaunchArgument = "--hex-key"
    /// Simulator scenes pass `--keyboard dictation-bar` (or `full`) to pick the keyboard.
    static let keyboardLaunchArgument = "--keyboard"
    /// Simulator scenes pass `--number-row on` (or `off`) for Settings › Keyboard › Number row.
    static let numberRowLaunchArgument = "--number-row"
    /// Simulator scenes pass `--join-unfolded-keyboard on` (or `off`) for Settings ›
    /// Labs › Join the keyboard when unfolded.
    static let joinUnfoldedKeyboardLaunchArgument = "--join-unfolded-keyboard"
    /// Simulator scenes pass `--experiment-dvorak-punctuation` for Settings › Labs ›
    /// Dvorak punctuation keys.
    static let dvorakPunctuationLaunchArgument = "--experiment-dvorak-punctuation"
    /// Simulator scenes pass `--experiment-comma-period-keys` for Settings › Labs ›
    /// Comma and period keys.
    static let commaPeriodKeysLaunchArgument = "--experiment-comma-period-keys"
    /// Simulator scenes pass `--experiment-no-comma-key` for Settings › Labs › No comma key.
    static let noCommaKeyLaunchArgument = "--experiment-no-comma-key"
    /// Simulator scenes pass `--experiment-macros` for Settings › Labs › Macros.
    static let macrosLaunchArgument = "--experiment-macros"
    /// Simulator scenes pass `--experiment-learned-words` for Settings › Labs › Edit learned words.
    static let learnedWordsLaunchArgument = "--experiment-learned-words"
    /// Simulator scenes pass `--experiment-typed-shortcuts` for Settings › Labs ›
    /// Shortcuts as you type.
    static let typedShortcutsLaunchArgument = "--experiment-typed-shortcuts"
    /// Simulator scenes pass `--experiment-delete-slider` for Settings › Labs › Delete slider.
    static let deleteSliderLaunchArgument = "--experiment-delete-slider"
    /// Simulator scenes pass `--experiment-live-words` for Settings › Labs › Words fix
    /// themselves as you type.
    static let liveWordsLaunchArgument = "--experiment-live-words"
    /// Simulator scenes pass `--experiment-period-punctuation` for Settings › Labs ›
    /// Punctuation on the period key.
    static let periodPunctuationLaunchArgument = "--experiment-period-punctuation"
    /// Simulator scenes pass `--experiment-emoji-favourites` for Settings › Labs ›
    /// Emoji favourites.
    static let emojiFavouritesLaunchArgument = "--experiment-emoji-favourites"
    /// Simulator scenes pass `--experiment-hold-space-dictates` for Settings › Labs ›
    /// Hold space to dictate.
    static let holdSpaceDictatesLaunchArgument = "--experiment-hold-space-dictates"
    /// Simulator scenes pass `--experiment-row-one-numbers` for Settings › Labs ›
    /// Numbers on row 1.
    static let rowOneNumbersLaunchArgument = "--experiment-row-one-numbers"
    /// Simulator scenes pass `--experiment-quick-accents` for Settings › Labs ›
    /// Quick accents.
    static let quickAccentsLaunchArgument = "--experiment-quick-accents"
    /// Simulator scenes pass `--experiment-smart-context` for Settings › Labs ›
    /// Smart context autocorrect.
    static let smartContextLaunchArgument = "--experiment-smart-context"

    private enum Key {
        static let fullKeyboard = "experiments.fullKeyboard"
        static let autocorrect = "settings.keyboardAutocorrect"
        static let autoCapitalization = "settings.keyboardAutoCapitalization"
        static let spatialAutocorrect = "experiments.spatialAutocorrect"
        static let germanSpatialAutocorrect = "experiments.germanSpatialAutocorrect"
        static let koreanKeyboard = KoreanKeyboardExperiment.key
        static let keyPopups = "settings.keyboardKeyPopups"
        static let animateSuggestions = "settings.keyboardAnimateSuggestions"
        static let haptics = "settings.keyboardHaptics"
        static let hapticStrength = "settings.keyboardHapticStrength"
        static let hapticIntensity = "settings.keyboardHapticIntensity"
        static let hapticSharpness = "settings.keyboardHapticSharpness"
        static let suggestSwearWords = "settings.keyboardSuggestSwearWords"
        static let emoji = "experiments.emoji"
        static let emojiSuggestions = "settings.keyboardEmojiSuggestions"
        static let emojiLettersUnderEmojiKey = "experiments.emojiLettersUnderEmojiKey"
        static let keyboardThemes = "experiments.keyboardThemes"
        static let keyboardTheme = "settings.keyboardTheme"
        static let swipeTyping = "experiments.swipeTyping"
        static let swipeMoreLanguages = "experiments.swipeMoreLanguages"
        static let swipeDeleteLetterByLetter = "experiments.swipeDeleteLetterByLetter"
        static let twoThumbSelection = "experiments.twoThumbSelection"
        static let trackpadHaptics = "experiments.trackpadHaptics"
        static let adaptiveTouchHitTest = "experiments.adaptiveTouchHitTest"
        static let coreHapticsKeyTicks = "experiments.coreHapticsKeyTicks"
        static let coreHapticsKeyTicksMigration = "migrations.steadierKeyHapticsOn.v1"
        static let hideWordSuggestions = "experiments.hideWordSuggestions"
        static let hexKeyOnLeft = "settings.keyboardHexKeyLeft"
        static let numberRow = "settings.keyboardNumberRow"
        static let gboardLayout = "settings.keyboardGboardLayout"
        static let compactKeyboard = "settings.keyboardCompact"
        static let spaceSwipeSwitchesLanguage = "settings.keyboardSpaceSwipeSwitchesLanguage"
        static let compactKeyboardMenu = "experiments.compactKeyboard"
        static let numberRowHeight = "settings.keyboardNumberRowHeight"
        static let keySizeLab = "experiments.keySize"
        static let keyHeight = "settings.keyboardKeyHeight"
        static let keySpacing = "settings.keyboardKeySpacing"
        static let keyRoundness = "settings.keyboardKeyRoundness"
        static let landscapeKeyHeight = "settings.keyboardLandscapeKeyHeight"
        static let periodComma = "experiments.periodComma"
        static let gboardDelete = "experiments.gboardDelete"
        static let autocorrectStrength = "experiments.autocorrectStrength"
        static let steadySuggestionBar = "experiments.steadySuggestionBar"
        static let bilingualSpaceLabel = "experiments.bilingualSpaceLabel"
        static let hapticFeelPad = "experiments.hapticFeelPad"
        static let bilingualSwipe = "experiments.bilingualSwipe"
        static let romanianSpatialAutocorrect = "experiments.romanianSpatialAutocorrect"
        static let keyFlicks = "settings.keyboardKeyFlicks"
        static let dictationBarAutoStart = "settings.dictationBarAutoStart"
        static let joinKeyboardWhenUnfolded = "experiments.joinKeyboardWhenUnfolded"
        static let dvorakPunctuation = "experiments.dvorakPunctuation"
        static let commaPeriodKeys = "experiments.commaPeriodKeys"
        static let noCommaKey = "experiments.noCommaKey"
        static let macros = "experiments.macros"
        static let editsLearnedWords = "experiments.editLearnedWords"
        static let typedShortcuts = "experiments.typedShortcuts"
        static let deleteSlider = "experiments.deleteSlider"
        static let liveWords = "experiments.liveWords"
        static let periodPunctuation = "experiments.periodPunctuation"
        static let emojiFavourites = "experiments.emojiFavourites"
        static let holdSpaceDictates = "experiments.holdSpaceDictates"
        static let rowOneNumbers = "experiments.rowOneNumbers"
        static let quickAccents = "experiments.quickAccents"
        static let emojiShortcodes = "experiments.emojiShortcodes"
        static let smartContextAutocorrect = "experiments.smartContextAutocorrect"
        static let customLayouts = CustomLayoutStore.labKey
        static let keyboardProfiles = "experiments.keyboardProfiles"
    }

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Settings › Keyboard: Full (true) or Dictation bar (false). The full keyboard (letters,
    /// numbers, symbols, autocorrect and the Hex key) by default; the dictation bar (space,
    /// delete, return and Dictate) only once it was chosen. Stored as
    /// `experiments.fullKeyboard`, from when the full keyboard was an experiment: unset or
    /// true is the full keyboard and false the dictation bar, so testers who never touched
    /// the experiment get the full keyboard and those who turned it off keep the bar.
    var isEnabled: Bool {
        get { defaults?.object(forKey: Key.fullKeyboard) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.fullKeyboard) }
    }

    /// Settings › Keyboard › Auto-capitalization, as Apple's switch of the same name. On by
    /// default: shift turns itself on where the field asks (the start of a field or sentence,
    /// after "." "!" "?"). Off, Hex never adds a capital you didn't type: shift stays off
    /// whatever the field's `autocapitalizationType`, and autocorrect and swipe typing keep
    /// words lowercase ("i", "i'm", "monday") unless they're your own spelling. Dictation
    /// keeps its own Lowercase setting.
    var autoCapitalization: Bool {
        get { AdaptiveRules.active.autoCapitalization ?? defaults?.object(forKey: Key.autoCapitalization) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.autoCapitalization) }
    }

    /// Cautious autocorrect on space. On by default.
    var autocorrect: Bool {
        get { AdaptiveRules.active.autocorrect ?? defaults?.object(forKey: Key.autocorrect) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.autocorrect) }
    }

    /// Settings › Keyboard › Spatial autocorrect: autocorrect reads your taps with a language
    /// model (`TypingDecoder`) instead of `UITextChecker`'s one-edit guesses, in English,
    /// Spanish and French (France). On by default. Stored as `experiments.spatialAutocorrect`, from when it was an
    /// experiment (off by default) that only its switch ever wrote: unset or true is on and
    /// false off, so testers who never touched it get it and those who turned it off keep it off.
    var spatialAutocorrect: Bool {
        get { defaults?.object(forKey: Key.spatialAutocorrect) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.spatialAutocorrect) }
    }

    /// Settings › Labs › German spatial autocorrect: lets the Deutsch layout read your
    /// taps with the German model Android ships (`TypingDecoder`), as English, Spanish and
    /// French already do. Off by default, like every experiment: a keyboard without it types German
    /// exactly as before (the dictionary engine, and no word list for the letter odds, the
    /// strip or a bilingual partner). Stored as `experiments.germanSpatialAutocorrect`.
    var germanSpatialAutocorrect: Bool {
        get { defaults?.object(forKey: Key.germanSpatialAutocorrect) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.germanSpatialAutocorrect) }
    }

    /// Settings › Labs › Korean keyboard (두벌식): adds 한국어 to Settings › Keyboard ›
    /// Languages, typed on the standard two-set layout and composed as Hangul while the run is
    /// in the field (`HangulComposer`). Off by default: 한국어 isn't offered, Automatic never
    /// picks it, and a stored "ko" is ignored.
    var koreanKeyboard: Bool {
        get { defaults?.object(forKey: Key.koreanKeyboard) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.koreanKeyboard) }
    }

    /// The typing model the keyboard may read `language`'s taps with: its bundled model, with
    /// German's only while both Spatial autocorrect and the German experiment are on. English,
    /// Spanish and French never wait on the experiment; Canada's and Switzerland's French
    /// (`fr-CA`, `fr-CH`) have no file of their own and keep `UITextChecker`. The keyboard asks this for the word list, the
    /// decoder and a bilingual partner, so one gate keeps a German model out of everything
    /// until it is chosen; `TypingDecoderModel.bundled` still loads any bundled file for tests.
    func typingModel(for language: KeyboardLanguage) -> TypingDecoderModel? {
        if language == .german, !(spatialAutocorrect && germanSpatialAutocorrect) { return nil }
        if language == .romanian, !romanianSpatialAutocorrect { return nil }
        return TypingDecoderModel.bundled(language.rawValue)
    }

    /// Whether a swipe reads `language`'s layout: English and Spanish as ever, and with
    /// Settings › Labs › Swipe typing in more languages on every language
    /// `typingModel(for:)` has a model for (French (France), Polish, and German while its model
    /// is chosen). Elsewhere a drag stays a slide to another key.
    func swipesIn(_ language: KeyboardLanguage) -> Bool {
        swipeMoreLanguages ? typingModel(for: language) != nil : language.supportsSwipeTyping
    }

    /// Suggestions and autocorrect may offer swear words (`OffensiveWords`); slurs never.
    /// Off by default, like Apple's keyboard.
    var suggestSwearWords: Bool {
        get { defaults?.bool(forKey: Key.suggestSwearWords) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.suggestSwearWords) }
    }

    /// The enlarged letter that pops up over a pressed key. On by default.
    var keyPopups: Bool {
        get { defaults?.object(forKey: Key.keyPopups) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.keyPopups) }
    }

    /// Settings › Keyboard › Animate suggestions: the strip's words spring into place as they
    /// change. On by default; off, they fade instead, as under Reduce Motion
    /// (`StripMotion.reduced`).
    var animateSuggestions: Bool {
        get { defaults?.object(forKey: Key.animateSuggestions) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.animateSuggestions) }
    }

    /// A light tap under your finger for each key press. On by default.
    var haptics: Bool {
        get { defaults?.object(forKey: Key.haptics) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.haptics) }
    }

    /// Settings › Keyboard › Strength, under Haptics: how hard each key's tap is. Light until
    /// you choose one; a choice is kept, whichever it is.
    var hapticStrength: KeyHapticStrength {
        get { defaults?.string(forKey: Key.hapticStrength).flatMap(KeyHapticStrength.init(rawValue:)) ?? .light }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Key.hapticStrength) }
    }

    /// Settings › Keyboard › Haptics' feel pad: the key tap's strength and sharpness. Until the
    /// pad is touched, the feel of `hapticStrength` (Light by default).
    var hapticFeel: KeyHapticFeel {
        get {
            guard hapticFeelPad, let intensity = defaults?.object(forKey: Key.hapticIntensity) as? Double,
                  let sharpness = defaults?.object(forKey: Key.hapticSharpness) as? Double
            else { return KeyHapticFeel(hapticStrength) }
            return KeyHapticFeel(intensity: intensity, sharpness: sharpness)
        }
        nonmutating set {
            defaults?.set(newValue.intensity, forKey: Key.hapticIntensity)
            defaults?.set(newValue.sharpness, forKey: Key.hapticSharpness)
        }
    }

    /// Settings › Keyboard › Emoji key: the emoji key on the full keyboard and the dictation
    /// bar, whose panel suggests emoji for what you just typed, from what the words mean and
    /// what you use. On by default. Stored as `experiments.emoji`, from when it was an
    /// experiment (off by default) that only its switch ever wrote: unset or true is on and
    /// false off, so testers who turned it off keep it off. It used to be the strip's emoji
    /// suggestions too (`emojiSuggestions`), which follow it until they are set.
    var emojiKey: Bool {
        get { defaults?.object(forKey: Key.emoji) as? Bool ?? true }
        nonmutating set {
            // Suggestions never set keep the value they had from this switch, so turning the
            // key off leaves them as they were.
            if defaults?.object(forKey: Key.emojiSuggestions) == nil {
                defaults?.set(emojiKey, forKey: Key.emojiSuggestions)
            }
            defaults?.set(newValue, forKey: Key.emoji)
        }
    }

    /// Settings › Keyboard › Emoji suggestions: the strip's emoji for the word typed ("cry"
    /// offers 😭) and just finished, and Emoji shortcodes' while that experiment is on, with
    /// or without the emoji key. Unset, it follows `emojiKey`, the one switch both used to
    /// be, so whoever had emoji on or off keeps both as they were, in the app
    /// and the keyboard alike, whichever runs first.
    var emojiSuggestions: Bool {
        get { defaults?.object(forKey: Key.emojiSuggestions) as? Bool ?? emojiKey }
        nonmutating set { defaults?.set(newValue, forKey: Key.emojiSuggestions) }
    }

    /// Settings › Labs › ABC under the emoji key: the emoji panel's ABC sits where the
    /// emoji key that opened it was, so switching back to the letters needs no thumb move.
    /// Off by default; a panel with no emoji key behind it (the dictation bar's, a standalone
    /// panel) keeps ABC at the bar's leading end. Stored as
    /// `experiments.emojiLettersUnderEmojiKey`.
    var emojiLettersUnderEmojiKey: Bool {
        get { defaults?.object(forKey: Key.emojiLettersUnderEmojiKey) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.emojiLettersUnderEmojiKey) }
    }

    /// Settings › Labs › Key colors: the full keyboard draws its own opaque
    /// colours (black, white, navy, forest or ember) instead of translucent keycaps over
    /// iOS's glass. Off by default, so the keyboard keeps the system look; the dictation bar
    /// and iOS's own strip above the keyboard keep it either way. Stored as
    /// `experiments.keyboardThemes`.
    var keyboardThemesEnabled: Bool {
        get { defaults?.object(forKey: Key.keyboardThemes) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.keyboardThemes) }
    }

    /// Settings › Labs › Key colors: the theme the full keyboard draws with, a preset or one
    /// made in the builder (`custom:<UUID>`, kept in `KeyboardThemeLibrary`). Automatic when
    /// unset, unknown, or without the App Group.
    var keyboardTheme: KeyboardThemeSelection {
        get {
            defaults?.string(forKey: Key.keyboardTheme).flatMap(KeyboardThemeSelection.init(rawValue:)) ?? .automatic
        }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Key.keyboardTheme) }
    }

    /// The keys the full keyboard actually draws: Automatic until the experiment is turned on,
    /// whatever theme is stored, and Automatic for a made theme that's no longer in the library.
    var effectiveKeyStyle: KeyboardKeyStyle {
        guard keyboardThemesEnabled else { return .automatic }
        switch keyboardTheme {
        case .preset(let preset):
            return KeyboardKeyStyle(preset: preset)
        case .custom(let id):
            return KeyboardThemeLibrary(defaults: defaults).theme(id: id)?.style ?? .automatic
        }
    }

    /// Settings › Labs › Shift key targets: while Adaptive touch has a profile in use, a touch
    /// near a key's border is read with your own centres, so a thumb that lands off a key
    /// still types it (`FullKeyboardEngine.personalKey`). On by default: unset or true is on
    /// and false off, so anyone who turned it off keeps it off. Stored as
    /// `experiments.adaptiveTouchHitTest`; off, or with Adaptive touch off, every touch
    /// types the key drawn under it.
    var adaptiveTouchHitTest: Bool {
        get { defaults?.object(forKey: Key.adaptiveTouchHitTest) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.adaptiveTouchHitTest) }
    }

    /// Settings › Labs › Two-thumb selection: while the space bar is the trackpad, a
    /// second thumb selects — each thumb moves one end, shown in the strip, with Delete, Cut,
    /// Copy, Dictate and Cancel once both lift. Off by default. Stored as
    /// `experiments.twoThumbSelection`; off, a second finger is ignored as it always was.
    var twoThumbSelection: Bool {
        get { defaults?.object(forKey: Key.twoThumbSelection) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.twoThumbSelection) }
    }

    /// Settings › Labs › Trackpad haptics: selection ticks on word starts and line breaks while
    /// moving the space bar's trackpad, and a crisp stop at the start or end of the text. On by
    /// default: unset or true is on and false off, so anyone who turned it off keeps it off; the
    /// hold's own latch pop follows Haptics. Stored as `experiments.trackpadHaptics`.
    var trackpadHaptics: Bool {
        get { defaults?.object(forKey: Key.trackpadHaptics) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.trackpadHaptics) }
    }

    /// Settings › Labs › Steadier key haptics: drives key-down ticks through `CHHapticEngine`
    /// with prebuilt transient players instead of `UIImpactFeedbackGenerator`. On by default:
    /// unset or true is on and false off, so anyone who turned it off keeps it off; follows
    /// Allow Full Access, Haptics, and Strength as the UIKit path does. Stored as
    /// `experiments.coreHapticsKeyTicks`.
    var coreHapticsKeyTicks: Bool {
        get { defaults?.object(forKey: Key.coreHapticsKeyTicks) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.coreHapticsKeyTicks) }
    }

    func enableSteadierKeyHapticsOnce() {
        guard let defaults, !defaults.bool(forKey: Key.coreHapticsKeyTicksMigration) else { return }
        if !coreHapticsKeyTicks { coreHapticsKeyTicks = true }
        defaults.set(true, forKey: Key.coreHapticsKeyTicksMigration)
    }

    /// Settings › Labs › Hide word suggestions: the strip above the keys stops suggesting
    /// words (typing and next-word suggestions, swipe readings, the finished word's emoji, and
    /// the chip that keeps what you typed while a correction is still ahead), while the Hex key,
    /// Undo, status, notices and the Paste chip stay. Autocorrect still corrects on space, and
    /// the chip that puts back what a correction replaced stays after Delete; holding a strip
    /// word to add it to Custom vocabulary needs a suggestion, so it goes. Off by default.
    /// Stored as `experiments.hideWordSuggestions`; off, the strip suggests exactly as it did.
    var hideWordSuggestions: Bool {
        get { defaults?.object(forKey: Key.hideWordSuggestions) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.hideWordSuggestions) }
    }

    /// Settings › Keyboard › Swipe typing: slide through a word's letters to type it, on the
    /// English and Spanish layouts (`SwipeTyping`), and with Swipe typing in more languages on
    /// also every layout with a typing model (`swipesIn(_:)`). On by default. Stored as
    /// `experiments.swipeTyping`, from when it was an experiment (off by default): unset or
    /// true is on and false off, so testers who turned it off keep it off.
    var swipeTyping: Bool {
        get { AdaptiveRules.active.swipeTyping ?? defaults?.object(forKey: Key.swipeTyping) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.swipeTyping) }
    }

    /// Settings › Labs › Swipe typing in more languages: a swipe reads the layout
    /// language's own word list wherever one is bundled, not only on English and Spanish (see
    /// `swipesIn(_:)`). On by default: unset or true is on and false off, so anyone who turned
    /// it off keeps only English and Spanish. Stored as `experiments.swipeMoreLanguages`.
    var swipeMoreLanguages: Bool {
        get { defaults?.object(forKey: Key.swipeMoreLanguages) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.swipeMoreLanguages) }
    }

    /// Settings › Labs › Delete swiped words letter by letter: delete right after a swipe
    /// acts as anywhere else and takes one character, instead of the whole swiped word and the
    /// space the swipe added before it (`FullKeyboardEngine.deleteBackward`). The swipe's record
    /// clears with that delete, as with any delete, so what remains types like ordinary text.
    /// Off by default, like every experiment. Stored as
    /// `experiments.swipeDeleteLetterByLetter`; off, delete takes the whole word back as before.
    var deletesSwipedWordsLetterByLetter: Bool {
        get { defaults?.object(forKey: Key.swipeDeleteLetterByLetter) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.swipeDeleteLetterByLetter) }
    }

    /// Settings › Keyboard › Hex key: Right (false, the default) or Left. Left puts the Hex key
    /// at the strip's leading end, for people who type with their left thumb; everything
    /// tied to it (the recording bar's ✕ and ✓, its menu, the Full Access hint) follows.
    var hexKeyOnLeft: Bool {
        get { defaults?.bool(forKey: Key.hexKeyOnLeft) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.hexKeyOnLeft) }
    }

    /// Settings › Keyboard › Number row: 1 to 0 in a row of their own above the letters on an
    /// iPhone, on every page but 123 (whose top row is the same digits). On by default;
    /// the keyboard grows upward by the row and every row below stays where it was.
    var numberRow: Bool {
        get { AdaptiveRules.active.numberRow ?? defaults?.object(forKey: Key.numberRow) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.numberRow) }
    }

    /// Settings › Keyboard › Gboard layout: an iPhone's keys in Gboard's proportions (taller
    /// keycaps, tighter gaps, shift, delete, 123 and return a pitch and a half wide;
    /// `KeyboardMetrics.gboarded`) rather than Apple's. On by default.
    var gboardLayout: Bool {
        get { defaults?.object(forKey: Key.gboardLayout) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.gboardLayout) }
    }

    /// Settings › Keyboard › Swipe space bar to switch language: with two or more languages, a
    /// quick swipe along the space bar switches them. Off by default: as on Apple's keyboard,
    /// only holding the space bar does anything (it moves the cursor), and the Hex menu's
    /// Keyboard language row switches.
    var spaceSwipeSwitchesLanguage: Bool {
        get { defaults?.bool(forKey: Key.spaceSwipeSwitchesLanguage) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.spaceSwipeSwitchesLanguage) }
    }

    /// Settings › Keyboard › Number row height: the number row's pitch as a share of a letter
    /// row's, 0.6 to 1 (`KeyboardMetrics.numberRowRatioRange`); 0.85 until changed.
    var numberRowRatio: CGFloat {
        get {
            let stored = (defaults?.object(forKey: Key.numberRowHeight) as? Double).map { CGFloat($0) }
            let ratio = stored ?? KeyboardMetrics.numberRowPitchRatio
            return min(max(ratio, KeyboardMetrics.numberRowRatioRange.lowerBound), KeyboardMetrics.numberRowRatioRange.upperBound)
        }
        nonmutating set { defaults?.set(Double(newValue), forKey: Key.numberRowHeight) }
    }

    /// Settings › Labs › Key size (off by default): shows Settings › Keyboard › Key size, and
    /// the keyboard uses its size (`activeKeySize`). Off, the chosen size is kept for later.
    var keySizeLab: Bool {
        get { defaults?.object(forKey: Key.keySizeLab) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.keySizeLab) }
    }

    /// The keys' size as the keyboard draws them: Key size's while its lab is on, Apple's otherwise.
    var activeKeySize: KeyboardKeySize { keySizeLab ? keySize : .standard }

    /// Settings › Keyboard › Key size: the keys' height upright and turned, their spacing and
    /// their roundness, each a share of Apple's (`KeyboardKeySize`); Apple's keys until changed.
    var keySize: KeyboardKeySize {
        get {
            func value(_ key: String) -> CGFloat { (defaults?.object(forKey: key) as? Double).map { CGFloat($0) } ?? 1 }
            return KeyboardKeySize(
                height: value(Key.keyHeight), spacing: value(Key.keySpacing),
                roundness: value(Key.keyRoundness), landscapeHeight: value(Key.landscapeKeyHeight)
            )
        }
        nonmutating set {
            defaults?.set(Double(newValue.height), forKey: Key.keyHeight)
            defaults?.set(Double(newValue.spacing), forKey: Key.keySpacing)
            defaults?.set(Double(newValue.roundness), forKey: Key.keyRoundness)
            defaults?.set(Double(newValue.landscapeHeight), forKey: Key.landscapeKeyHeight)
        }
    }

    /// Settings › Labs › Your tweaks › Steady suggestion bar (on by default): the bar keeps its
    /// height in every app (the keys give way when iOS gives less room) and its three words share
    /// one size (`KeyboardMetrics.keepsStripHeight`, `KeyboardStripView.steadyBar`).
    var steadySuggestionBar: Bool {
        get { defaults?.object(forKey: Key.steadySuggestionBar) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.steadySuggestionBar) }
    }

    /// Settings › Labs › Your tweaks › Both languages on the space bar: while bilingual
    /// autocorrect types two languages at once, the space bar names both ("EN · RO", the one
    /// typing first) rather than only the current one (`KeyboardKeyPlaneView.spaceBilingualLabel`).
    var bilingualSpaceLabel: Bool {
        get { defaults?.object(forKey: Key.bilingualSpaceLabel) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.bilingualSpaceLabel) }
    }

    /// Settings › Labs › Your tweaks › Autocorrect strength, 0 (Careful) to 1 (Bold); 0.5, the
    /// tuned margins, until changed (`TypingDecoder.Parameters.withStrength`).
    var autocorrectStrength: Double {
        get { min(max(defaults?.object(forKey: Key.autocorrectStrength) as? Double ?? TypingDecoder.Parameters.defaultStrength, 0), 1) }
        nonmutating set { defaults?.set(newValue, forKey: Key.autocorrectStrength) }
    }

    /// Settings › Labs › Your tweaks › Gboard delete (on by default): a held delete moves on to
    /// whole words at 0.85 s, after about seven letters, rather than Apple's 1.4 s.
    var gboardDelete: Bool {
        get { defaults?.object(forKey: Key.gboardDelete) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.gboardDelete) }
    }

    /// Settings › Labs › Your tweaks › Comma, ! and ? on a held period (on by default): a held
    /// period on the letters page offers `. , … ! ?`, with upstream's Punctuation on the period
    /// key or without it (`AccentCatalog.options(periodComma:)`).
    var periodComma: Bool {
        get { defaults?.object(forKey: Key.periodComma) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.periodComma) }
    }

    /// Settings › Labs › Compact keyboard (on by default): the Hex menu offers Compact keyboard.
    /// Off, the row is gone and the keyboard keeps its strip and number row.
    var compactKeyboardMenu: Bool {
        get { defaults?.object(forKey: Key.compactKeyboardMenu) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.compactKeyboardMenu) }
    }

    /// Compact keyboard as the keyboard draws it: chosen in the Hex menu, and offered by Labs.
    var compactKeyboardActive: Bool { compactKeyboardMenu && compactKeyboard }

    /// Settings › Labs › Haptic feel pad (on by default): Settings › Keyboard › Haptics shows the
    /// feel pad (`hapticFeel`). Off, it shows Light, Medium and Strong, and keys feel as those do.
    var hapticFeelPad: Bool {
        get { defaults?.object(forKey: Key.hapticFeelPad) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.hapticFeelPad) }
    }

    /// Settings › Labs › Bilingual swipe (on by default): a swipe reads bilingual autocorrect's
    /// second language too (`SwipeTyping+Bilingual`). Off, it reads the keys' language alone.
    var bilingualSwipe: Bool {
        get { defaults?.object(forKey: Key.bilingualSwipe) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.bilingualSwipe) }
    }

    /// Settings › Labs › Romanian typing model (on by default): Română reads taps and swipes with
    /// `ro.hextm` (Spatial autocorrect, diacritics, names' capitals, swipe). Off, it keeps the
    /// dictionary engine alone, as before the model.
    var romanianSpatialAutocorrect: Bool {
        get { defaults?.object(forKey: Key.romanianSpatialAutocorrect) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.romanianSpatialAutocorrect) }
    }

    /// The Hex menu's Compact keyboard: on an iPhone, no suggestion strip or number row
    /// (`KeyboardMetrics.compacted`). Off by default.
    var compactKeyboard: Bool {
        get { defaults?.bool(forKey: Key.compactKeyboard) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.compactKeyboard) }
    }

    /// Settings › Keyboard › Key flicks (iPad): pulling a docked iPad key down types the
    /// character over its letter, as Apple's keyboard does (`KeyboardFlicks`). On by default, as
    /// Apple's Enable Key Flicks is; a keyboard extension can't read that one.
    var keyFlicks: Bool {
        get { defaults?.object(forKey: Key.keyFlicks) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.keyFlicks) }
    }

    /// Settings › Labs › Join the keyboard when unfolded: on the Duo unfolded and held
    /// upright, Hex normally splits its keyboard as Apple's does there, since an extension
    /// can't read Apple's Split Keyboard preference. On, it draws the joined keyboard instead,
    /// at the same row heights and unfoldedTall's side inset. Off by default. Stored as
    /// `experiments.joinKeyboardWhenUnfolded`.
    var joinsKeyboardWhenUnfolded: Bool {
        get { defaults?.bool(forKey: Key.joinKeyboardWhenUnfolded) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.joinKeyboardWhenUnfolded) }
    }

    /// Settings › Labs › Dvorak punctuation keys (off by default): English's Dvorak
    /// letters gain comma and period on row 1, ahead of P, and a semicolon left of the space
    /// bar, which type `<`, `>` and `:` with shift. Stored as `experiments.dvorakPunctuation`.
    var dvorakPunctuation: Bool {
        get { defaults?.bool(forKey: Key.dvorakPunctuation) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.dvorakPunctuation) }
    }

    /// Settings › Labs › Comma and period keys (on by default): a comma just left of the
    /// space bar and a period just right of it, both a letter wide, on an iPhone's letters page
    /// in a text field. Where Dvorak punctuation is drawn its row 1 already has both, so they
    /// aren't added again. Stored as `experiments.commaPeriodKeys`.
    var commaPeriodKeys: Bool {
        get { defaults?.object(forKey: Key.commaPeriodKeys) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.commaPeriodKeys) }
    }

    /// Settings › Labs › No comma key (off by default): the comma goes and the period stays,
    /// wherever Hex draws a comma of its own — the comma and period beside the space bar
    /// (`commaPeriodKeys`) and the 123 and #+= pages' punctuation row — with its width given
    /// back to the space bar or the row beside it. A docked iPad's Apple rows keep their own
    /// keys as Apple draws them. Stored as `experiments.noCommaKey`.
    var noCommaKey: Bool {
        get { defaults?.bool(forKey: Key.noCommaKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.noCommaKey) }
    }

    /// Whether macros run (`KeyboardMacro`): with Settings › Labs › Sidekick, or on their own for a
    /// custom layout's macro keys, which an applied profile turns on. Stored as
    /// `experiments.macros`; the macros themselves are `KeyboardMacroStore`'s.
    var macros: Bool {
        get { defaults?.bool(forKey: Key.macros) == true || SidekickSettings(defaults: defaults).isEnabled }
        nonmutating set { defaults?.set(newValue, forKey: Key.macros) }
    }

    /// Settings › Labs › Edit learned words (off by default): the Learned words page, and holding a
    /// suggestion in the bar to delete it. Off, words you deleted stay deleted. Stored as
    /// `experiments.editLearnedWords`.
    var editsLearnedWords: Bool {
        get { defaults?.bool(forKey: Key.editsLearnedWords) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.editsLearnedWords) }
    }

    /// Settings › Labs › Shortcuts as you type (off by default): a macro's shortcut puts its text in
    /// (`TypedShortcuts`), with or without Sidekick. Stored as `experiments.typedShortcuts`.
    var typedShortcuts: Bool {
        get { defaults?.bool(forKey: Key.typedShortcuts) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.typedShortcuts) }
    }

    /// Settings › Labs › Delete slider (off by default): held and slid left, delete's row turns into
    /// a ruler and the strip crosses out the words it takes (`DeleteSliderView`). Stored as
    /// `experiments.deleteSlider`.
    var deleteSlider: Bool {
        get { defaults?.bool(forKey: Key.deleteSlider) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.deleteSlider) }
    }

    /// Settings › Labs › Words fix themselves as you type: the word being typed is read again
    /// as a whole after every letter, so a slip corrects itself before space
    /// (`FullKeyboardEngine+LiveWords`). Off by default; it reads taps with Spatial autocorrect's
    /// model, so it does nothing without it. Stored as `experiments.liveWords`.
    var liveWords: Bool {
        get { defaults?.bool(forKey: Key.liveWords) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.liveWords) }
    }

    /// Settings › Labs › Punctuation on the period key (off by default): a held period on the
    /// letters page offers `?` and `!` beside its own and `…`, as SwiftKey's does, where
    /// Android's period already holds both. Off, it offers `.` and `…` as before. Stored as
    /// `experiments.periodPunctuation`.
    var periodPunctuation: Bool {
        get { defaults?.bool(forKey: Key.periodPunctuation) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.periodPunctuation) }
    }

    /// Settings › Labs › Emoji favourites (off by default): a long press on an emoji in the panel
    /// offers to pin it, pinned emoji sit in a Favourites section above Frequently used in the
    /// order they were pinned, and the same long press takes one out again. Off, the panel is
    /// exactly as before. Stored as `experiments.emojiFavourites`.
    var emojiFavourites: Bool {
        get { defaults?.bool(forKey: Key.emojiFavourites) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.emojiFavourites) }
    }

    /// Settings › Labs › Hold space to dictate (off by default): a still hold on the space bar
    /// starts a dictation where Apple's moves the cursor, and letting go types no space. A slide
    /// before the hold still switches language, and a tap still types one. On an iPhone the
    /// space bar has no language list to fall back to, so this is the other thing a hold can do.
    /// Stored as `experiments.holdSpaceDictates`.
    var holdSpaceDictates: Bool {
        get { defaults?.bool(forKey: Key.holdSpaceDictates) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.holdSpaceDictates) }
    }

    /// Settings › Labs › Numbers on row 1 (off by default): on an iPhone, 1 to 0 sit on the
    /// top-row letters and a pull straight down types them, as a docked iPad's key flicks do
    /// (`KeyboardFlicks.onPhone`); a long-press accent menu this touch opened closes for the
    /// digit. Rows 2 and 3 and the 123 page keep their letters and symbols, and every other
    /// keyboard and posture is unchanged. Stored as `experiments.rowOneNumbers`.
    var rowOneNumbers: Bool {
        get { defaults?.bool(forKey: Key.rowOneNumbers) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.rowOneNumbers) }
    }

    /// Settings › Labs › Quick accents: a held letter's callout opens on its language's
    /// preferred accent (Spanish "o" → "ó"), or the first variant after the key's own where the
    /// language has none, so letting go types it. Sliding still picks another, and the 123 and
    /// #+= pages' held symbols are unchanged. Off by default, like every experiment. Stored as
    /// `experiments.quickAccents`.
    var quickAccents: Bool {
        get { defaults?.bool(forKey: Key.quickAccents) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.quickAccents) }
    }

    /// Settings › Labs › Emoji shortcodes: the strip offers emoji for a ":name" typed
    /// after a space or at the start of the field (":pizza"), a tap takes the whole token back
    /// and types the emoji, and the closing ":" of a name typed in full (":pizza:") types it
    /// instead. Off by default, so a keyboard without it types colons exactly as before; without
    /// Full Access the App Group reads false, which is off. Stored as
    /// `experiments.emojiShortcodes`.
    var emojiShortcodes: Bool {
        get { defaults?.object(forKey: Key.emojiShortcodes) as? Bool ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.emojiShortcodes) }
    }

    /// Settings › Labs › Smart context autocorrect: autocorrect also reads the sentence before
    /// the word, with a typing model Hex downloads over Wi-Fi (`TypingLMModelStore`) and the
    /// keyboard runs on the iPhone (`KeyboardNeuralLM`). On by default on eligible iPhones
    /// (`TypingLMHardwareGate.isEligible()`, 6 GB or more): unset or true is on and false off,
    /// so anyone who turned it off keeps it off. Without Full Access, on ineligible iPhones, or
    /// before the model is there, the keyboard corrects exactly as before. Stored as
    /// `experiments.smartContextAutocorrect`.
    var smartContextAutocorrect: Bool {
        get { defaults?.object(forKey: Key.smartContextAutocorrect) as? Bool ?? true }
        nonmutating set { defaults?.set(newValue, forKey: Key.smartContextAutocorrect) }
    }

    /// Settings › Keyboard › Auto-start: when the dictation bar starts dictating by itself.
    /// When switching by default.
    var dictationBarAutoStart: DictationBarAutoStart {
        get {
            defaults?.string(forKey: Key.dictationBarAutoStart).flatMap(DictationBarAutoStart.init(rawValue:))
                ?? .whenSwitching
        }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Key.dictationBarAutoStart) }
    }

    /// Where the full keyboard's Hex key sits for `hexKeyOnLeft`.
    var hexKeyPlacement: HexKeyPlacement {
        hexKeyOnLeft ? .stripLeading : .stripTrailing
    }

    /// Simulator scenes pass `--experiment-full-keyboard` or `--keyboard full|dictation-bar`
    /// to pick the keyboard, `--experiment-emoji` to turn Emoji on, `--experiment-swipe` for
    /// Swipe typing (both on by default; the arguments override a stored off),
    /// `--experiment-emoji-letters` for ABC under the emoji key,
    /// `--experiment-keyboard-themes` for Key colors and `--keyboard-theme <raw>` for
    /// the theme it draws,
    /// `--hex-key left|right` for the Hex key's side, `--number-row on|off` for the number row,
    /// `--join-unfolded-keyboard on|off` for the joined keyboard on the Duo unfolded,
    /// `--experiment-dvorak-punctuation` for the Dvorak punctuation keys,
    /// `--experiment-comma-period-keys` for the comma and period keys,
    /// `--experiment-quick-accents` for the quick accents,
    /// `--experiment-row-one-numbers` for the numbers on the iPhone's row 1, and
    /// `--experiment-smart-context` for Smart context autocorrect.
    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) {
            isEnabled = true
        }
        if let index = arguments.firstIndex(of: Self.keyboardLaunchArgument), index + 1 < arguments.count {
            switch arguments[index + 1] {
            case "full": isEnabled = true
            case "dictation-bar": isEnabled = false
            default: break
            }
        }
        if arguments.contains(Self.emojiLaunchArgument) {
            emojiKey = true
            emojiSuggestions = true
        }
        if arguments.contains(Self.emojiLettersLaunchArgument) {
            emojiLettersUnderEmojiKey = true
        }
        if arguments.contains(Self.dvorakPunctuationLaunchArgument) {
            dvorakPunctuation = true
        }
        if arguments.contains(Self.commaPeriodKeysLaunchArgument) {
            commaPeriodKeys = true
        }
        if arguments.contains(Self.noCommaKeyLaunchArgument) {
            noCommaKey = true
        }
        if arguments.contains(Self.macrosLaunchArgument) {
            macros = true
        }
        if arguments.contains(Self.learnedWordsLaunchArgument) {
            editsLearnedWords = true
        }
        if arguments.contains(Self.typedShortcutsLaunchArgument) {
            typedShortcuts = true
        }
        if arguments.contains(Self.deleteSliderLaunchArgument) {
            deleteSlider = true
        }
        if arguments.contains(Self.liveWordsLaunchArgument) {
            liveWords = true
        }
        if arguments.contains(Self.periodPunctuationLaunchArgument) {
            periodPunctuation = true
        }
        if arguments.contains(Self.emojiFavouritesLaunchArgument) {
            emojiFavourites = true
        }
        if arguments.contains(Self.holdSpaceDictatesLaunchArgument) {
            holdSpaceDictates = true
        }
        if arguments.contains(Self.rowOneNumbersLaunchArgument) {
            rowOneNumbers = true
        }
        if arguments.contains(Self.quickAccentsLaunchArgument) {
            quickAccents = true
        }
        if arguments.contains(Self.smartContextLaunchArgument) {
            smartContextAutocorrect = true
        }
        if arguments.contains(Self.keyboardThemesLaunchArgument) {
            keyboardThemesEnabled = true
        }
        // `--keyboard-theme navy` picks a preset; `--keyboard-theme '{"format":"hex.keyboard-theme",…}'`
        // saves that theme file to the library and picks it.
        if let index = arguments.firstIndex(of: Self.keyboardThemeLaunchArgument), index + 1 < arguments.count {
            let value = arguments[index + 1]
            if let preset = KeyboardTheme(rawValue: value) {
                keyboardTheme = .preset(preset)
            } else if let theme = try? KeyboardThemeDocument.read(Data(value.utf8)) {
                KeyboardThemeLibrary(defaults: defaults).save(theme)
                keyboardTheme = .custom(theme.id)
            }
        }
        if arguments.contains(Self.swipeLaunchArgument) {
            swipeTyping = true
        }
        if arguments.contains(Self.twoThumbSelectionLaunchArgument) {
            twoThumbSelection = true
        }
        if arguments.contains(Self.trackpadHapticsLaunchArgument) {
            trackpadHaptics = true
        }
        if arguments.contains(Self.coreHapticsKeyTicksLaunchArgument) {
            coreHapticsKeyTicks = true
        }
        if let index = arguments.firstIndex(of: Self.hexKeyLaunchArgument), index + 1 < arguments.count {
            switch arguments[index + 1] {
            case "left": hexKeyOnLeft = true
            case "right": hexKeyOnLeft = false
            default: break
            }
        }
        if let index = arguments.firstIndex(of: Self.numberRowLaunchArgument), index + 1 < arguments.count {
            switch arguments[index + 1] {
            case "on": numberRow = true
            case "off": numberRow = false
            default: break
            }
        }
        if let index = arguments.firstIndex(of: Self.joinUnfoldedKeyboardLaunchArgument), index + 1 < arguments.count {
            switch arguments[index + 1] {
            case "on": joinsKeyboardWhenUnfolded = true
            case "off": joinsKeyboardWhenUnfolded = false
            default: break
            }
        }
    }

    /// Settings › Labs › Custom layouts: Settings › Keyboard › Layouts, and the keys typing on a
    /// layout you made. Off by default; off, every language types on its built-in layout and the
    /// layouts you made stay saved.
    var customLayouts: Bool {
        get { defaults?.bool(forKey: Key.customLayouts) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.customLayouts) }
    }

    /// Settings › Labs › Keyboard profiles: Settings › Keyboard › Profiles and the Hex menu's
    /// Profile page. Off by default; off, profiles stay saved and the setup stays as it is.
    var keyboardProfiles: Bool {
        get { defaults?.bool(forKey: Key.keyboardProfiles) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.keyboardProfiles) }
    }
}
