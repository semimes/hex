import Foundation

/// The settings a setup file carries: what a profile keeps, and the keyboard's Labs switches, so a
/// setup looks and types the same on another device. Only these are ever written to a file or
/// read from one. Left out on purpose: anything Hex learned or recorded and the switches for it
/// (typing journal, logs, statistics, Adaptive touch, clipboard history), dictation, and Smart
/// context autocorrect, which depends on the device and downloads a model.
nonisolated enum KeyboardSetupSettings {
    static let keys: [String] = KeyboardProfileSettings.keys + [
        // Keys and layout.
        "experiments.fullKeyboard",
        "experiments.emoji",
        CustomLayoutStore.labKey,
        "experiments.compactKeyboard",
        KeyboardPlacementSettings.oneHandedLabKey,
        KeyboardPlacementSettings.splitLabKey,
        "experiments.joinKeyboardWhenUnfolded",
        "experiments.commaPeriodKeys",
        "experiments.noCommaKey",
        "experiments.rowOneNumbers",
        "experiments.dvorakPunctuation",
        "experiments.periodPunctuation",
        "experiments.periodComma",
        "experiments.emojiLettersUnderEmojiKey",
        // Look.
        "experiments.keyboardThemes",
        "experiments.keySize",
        "experiments.steadySuggestionBar",
        // Keyboard languages.
        "experiments.bilingualSpaceLabel",
        "experiments.bilingualSwipe",
        "experiments.romanianSpatialAutocorrect",
        KoreanKeyboardExperiment.key,
        "experiments.swipeMoreLanguages",
        "experiments.germanSpatialAutocorrect",
        // Typing and gestures.
        "experiments.autocorrectStrength",
        "experiments.liveWords",
        "experiments.twoThumbSelection",
        "experiments.gboardDelete",
        "experiments.swipeDeleteLetterByLetter",
        "experiments.holdSpaceDictates",
        "experiments.quickAccents",
        "experiments.emojiShortcodes",
        "experiments.emojiFavourites",
        // Haptics.
        "experiments.hapticFeelPad",
        "experiments.coreHapticsKeyTicks",
        "experiments.trackpadHaptics",
        // Sidekick, profiles and rules.
        SidekickSettings.enabledKey,
        "keyboard.sidekick.panels",
        "keyboard.sidekick.hiddenPanels",
        "experiments.macros",
        "experiments.keyboardProfiles",
        "experiments.adaptiveRules",
    ]

    /// What `defaults` holds now, a setting never changed as `unset`.
    @MainActor
    static func current(in defaults: UserDefaults?) -> [String: KeyboardProfileValue] {
        var settings: [String: KeyboardProfileValue] = [:]
        for key in keys {
            if let value = KeyboardProfileValue(defaults?.object(forKey: key)) { settings[key] = value }
        }
        // Unset, Sidekick follows older labs' switches, which the file doesn't carry.
        settings[SidekickSettings.enabledKey] = .bool(SidekickSettings(defaults: defaults).isEnabled)
        return settings
    }

    /// The settings `file` changes from `device`, each name once, with On or Off for a switch.
    static func changes(
        from device: [String: KeyboardProfileValue], to file: [String: KeyboardProfileValue]
    ) -> [(title: String, value: String?)] {
        var changes: [(title: String, value: String?)] = []
        for key in keys {
            guard let value = file[key], value != device[key] ?? .unset else { continue }
            let title = title(key)
            guard !changes.contains(where: { $0.title == title }) else { continue }
            let shown: String? = switch value {
            case .bool(true): String(localized: "On")
            case .bool(false): String(localized: "Off")
            case .unset: String(localized: "Default")
            default: nil
            }
            changes.append((title, shown))
        }
        return changes
    }

    /// The setting's name in Settings. A key a later change adds without one still imports.
    static func title(_ key: String) -> String {
        switch key {
        case "settings.keyboardLanguages", "settings.keyboardLayout": String(localized: "Languages")
        case LanguageSettings.letterLayoutsKey: String(localized: "Layout of each language")
        case "settings.keyboardNumberRow": String(localized: "Number row")
        case "settings.keyboardNumberRowHeight": String(localized: "Number row height")
        case "settings.keyboardGboardLayout": String(localized: "Gboard layout")
        case "settings.keyboardCompact": String(localized: "Compact keyboard in use")
        case "settings.keyboardHexKeyLeft": String(localized: "Hex key on the left")
        case "settings.keyboardKeyFlicks": String(localized: "Key flicks")
        case KeyboardPlacementSettings.oneHandedKey: String(localized: "One-handed")
        case KeyboardPlacementSettings.oneHandedSideKey: String(localized: "One-handed side")
        case KeyboardPlacementSettings.oneHandedWidthKey: String(localized: "One-handed width")
        case KeyboardPlacementSettings.splitKey: String(localized: "Split")
        case KeyboardPlacementSettings.splitGapKey: String(localized: "Split gap")
        case "settings.keyboardHaptics": String(localized: "Haptics")
        case "settings.keyboardHapticStrength", "settings.keyboardHapticIntensity", "settings.keyboardHapticSharpness":
            String(localized: "Haptic strength")
        case "settings.keyboardKeyPopups": String(localized: "Key pop-ups")
        case "settings.keyboardAnimateSuggestions": String(localized: "Animate suggestions")
        case "settings.keyboardTheme": String(localized: "Theme")
        case "settings.keyboardAutocorrect": String(localized: "Autocorrect")
        case "settings.keyboardAutoCapitalization": String(localized: "Auto-capitalization")
        case "experiments.spatialAutocorrect": String(localized: "Spatial autocorrect")
        case "experiments.swipeTyping": String(localized: "Swipe typing")
        case "settings.keyboardSpaceSwipeSwitchesLanguage": String(localized: "Swipe space bar to switch language")
        case "settings.keyboardSuggestSwearWords": String(localized: "Suggest swear words")
        case "settings.keyboardEmojiSuggestions": String(localized: "Emoji suggestions")
        case "experiments.hideWordSuggestions": String(localized: "Hide word suggestions")
        case SidekickSettings.placementKey: String(localized: "Sidekick placement")
        case _ where KeyboardProfileSettings.keySizeKeys.contains(key): String(localized: "Size of the keys")
        case "experiments.fullKeyboard": String(localized: "Full keyboard")
        case "experiments.emoji": String(localized: "Emoji key")
        case CustomLayoutStore.labKey: String(localized: "Custom layouts")
        case "experiments.compactKeyboard": String(localized: "Compact keyboard")
        case KeyboardPlacementSettings.oneHandedLabKey: String(localized: "One-handed keyboard")
        case KeyboardPlacementSettings.splitLabKey: String(localized: "Split keyboard")
        case "experiments.joinKeyboardWhenUnfolded": String(localized: "Join the keyboard when unfolded")
        case "experiments.commaPeriodKeys": String(localized: "Comma and period keys")
        case "experiments.noCommaKey": String(localized: "No comma key")
        case "experiments.rowOneNumbers": String(localized: "Numbers on row 1")
        case "experiments.dvorakPunctuation": String(localized: "Dvorak punctuation keys")
        case "experiments.periodPunctuation": String(localized: "Punctuation on the period key")
        case "experiments.periodComma": String(localized: "Comma, ! and ? on a held period")
        case "experiments.emojiLettersUnderEmojiKey": String(localized: "ABC under the emoji key")
        case "experiments.keyboardThemes": String(localized: "Key colors")
        case "experiments.keySize": String(localized: "Key size")
        case "experiments.steadySuggestionBar": String(localized: "Steady suggestion bar")
        case "experiments.bilingualSpaceLabel": String(localized: "Both languages on the space bar")
        case "experiments.bilingualSwipe": String(localized: "Bilingual swipe")
        case "experiments.romanianSpatialAutocorrect": String(localized: "Romanian typing model")
        case KoreanKeyboardExperiment.key: String(localized: "Korean keyboard (두벌식)")
        case "experiments.swipeMoreLanguages": String(localized: "Swipe typing in more languages")
        case "experiments.germanSpatialAutocorrect": String(localized: "German spatial autocorrect")
        case "experiments.autocorrectStrength": String(localized: "Autocorrect strength")
        case "experiments.liveWords": String(localized: "Words fix themselves as you type")
        case "experiments.twoThumbSelection": String(localized: "Two-thumb selection")
        case "experiments.gboardDelete": String(localized: "Gboard delete")
        case "experiments.swipeDeleteLetterByLetter": String(localized: "Delete swiped words letter by letter")
        case "experiments.holdSpaceDictates": String(localized: "Hold space to dictate")
        case "experiments.quickAccents": String(localized: "Quick accents")
        case "experiments.emojiShortcodes": String(localized: "Emoji shortcodes")
        case "experiments.emojiFavourites": String(localized: "Emoji favourites")
        case "experiments.hapticFeelPad": String(localized: "Haptic feel pad")
        case "experiments.coreHapticsKeyTicks": String(localized: "Steadier key haptics")
        case "experiments.trackpadHaptics": String(localized: "Trackpad haptics")
        case SidekickSettings.enabledKey: String(localized: "Sidekick")
        case "keyboard.sidekick.panels", "keyboard.sidekick.hiddenPanels": String(localized: "Order of Sidekick's panels")
        case "experiments.macros": String(localized: "Macro keys")
        case "experiments.keyboardProfiles": String(localized: "Keyboard profiles")
        case "experiments.adaptiveRules": String(localized: "Adaptive rules")
        default: String(localized: "Another setting")
        }
    }
}
