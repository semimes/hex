import SwiftUI
import UIKit

/// What Home's search finds. Titles and details are the rows' own strings, so they come
/// translated; `SettingsSearchTests` fails when a settings row is missing here.
extension SettingsSearch {
    static let items: [Item] = dictation + speechModel + look + keyboard + languages + typing + haptics
        + sidekick + profiles + statistics + privacy + labs

    private static var fullKeyboard: Bool { FullKeyboardSettings().isEnabled }
    /// `KeyboardSettingsPage.runsOnIPad`: the number row there, key flicks here.
    private static var isIPad: Bool { UIDevice.current.model.hasPrefix("iPad") }

    private static var dictation: [Item] {
        let vocabulary = String(localized: "Custom vocabulary")
        let vocabularyOn: @MainActor () -> Bool = { CustomVocabularySettings().isEnabled }
        var items = [
            Item(page: .dictation, title: String(localized: "Style"), keywords: "casual polished verbatim tone formal"),
            Item(
                page: .dictation, title: String(localized: "Dictation language"),
                keywords: "automatic english romanian two languages bilingual"
            ),
            Item(
                page: .dictation, title: String(localized: "Translate what I say"),
                detail: String(localized: "Speak one language, insert another"), keywords: "translation"
            ),
            Item(page: .dictation, title: String(localized: "Lowercase"), keywords: "capitals uppercase case"),
            Item(
                page: .dictation, title: String(localized: "Format lists"),
                detail: String(localized: "Say “first, second” or “bullet” for a list"), keywords: "numbered points"
            ),
            Item(
                page: .dictation, title: String(localized: "Spoken punctuation"),
                detail: String(localized: "Say “comma” or “question mark”"), keywords: "period"
            ),
            Item(
                page: .dictation, title: String(localized: "Numbers as digits"),
                detail: String(localized: "“Five point five” becomes 5.5"), keywords: "numerals"
            ),
            Item(page: .dictation, title: String(localized: "End with a period"), keywords: "full stop punctuation"),
        ]
        if #available(iOS 26.0, *) {
            items.append(Item(
                page: .dictation, title: String(localized: "Live words"),
                keywords: "preview streaming real time into field in bar"
            ))
        }
        return items + [
            Item(
                page: .dictation, title: String(localized: "Clean up what I say"),
                detail: String(localized: "Drops ums, repeats and corrected words"), keywords: "cleanup filler uh"
            ),
            Item(
                page: .dictation, title: vocabulary,
                detail: String(localized: "Spell names and terms your way"), keywords: "dictionary words spelling"
            ),
            Item(
                page: .dictation, title: String(localized: "Word replacements"),
                detail: String(localized: "Words Hex hears, and what to write instead"),
                keywords: "replace snippets", under: vocabulary, isShown: vocabularyOn
            ),
            Item(
                page: .dictation, title: String(localized: "Words file"),
                detail: String(localized: "Open, share or save your words"),
                keywords: "import export backup", under: vocabulary, isShown: vocabularyOn
            ),
            Item(
                page: .dictation, title: String(localized: "Keep mic warm"),
                keywords: "background session microphone music minutes hour",
                under: String(localized: "Microphone"),
                isShown: { DictationController.shared.showsKeepMicWarm }
            ),
            Item(
                page: .dictation, title: String(localized: "Microphone"),
                keywords: "input bluetooth airpods headset car"
            ),
        ] + [
            lab(String(localized: "While dictating"), nil, "music audio pause duck lower volume other apps"),
            lab(String(localized: "Two-language dictation"), nil, "bilingual multilingual second language"),
            lab(String(localized: "Show what goes in"), nil, "preview final text"),
            lab(String(localized: "Voice isolation"), nil, "noise mic mode background"),
            lab(String(localized: "Clean up with Apple Intelligence"), String(localized: "Fixes misheard words on device"), "cleanup ai"),
            lab(String(localized: "Signature"), String(localized: "Add a line to the end of each dictation, such as “Sent from Hex”")),
            lab(String(localized: "Hinglish (Hindi in Latin letters)"), String(localized: "Adds Hinglish to dictation languages")),
            lab(String(localized: "Greeklish (Greek in Latin letters)"), String(localized: "Adds Greeklish to dictation languages")),
        ].map { $0.on(.dictation) }
    }

    private static var speechModel: [Item] {
        [
            Item(
                page: .speechModel, title: String(localized: "Speech model in keyboard"),
                detail: String(localized: "Dictates right in the keyboard, with Hex closed"), keywords: "offline local"
            ),
            Item(
                page: .speechModel, title: String(localized: "Speech model"),
                keywords: "parakeet ultra v3 v2 110m small cohere nano multilingual download asr engine languages benchmark accuracy speed storage remove"
            ),
            lab(
                String(localized: "Only Hex's speech models"),
                String(localized: "Apple's speech recognition never writes your words. Until Hex's model is ready, dictation waits for it."),
                "siri parakeet cohere"
            ).on(.speechModel),
            lab(String(localized: "Live words from the speech model"), nil, "preview battery").on(.speechModel),
        ]
    }

    private static var look: [Item] {
        let full: @MainActor () -> Bool = { fullKeyboard }
        let colors = String(localized: "Key colors")
        return [
            Item(page: .look, title: String(localized: "Key pop-ups"), keywords: "popups preview bubble", isShown: full),
            Item(page: .look, title: String(localized: "Animate suggestions"), keywords: "motion animation", isShown: full),
            lab(colors, String(localized: "Themes for the keys: presets, or your own colors and material"), "theme colours keyboard appearance")
                .on(.look),
            Item(
                page: .look, title: String(localized: "Theme"), keywords: "color colour keys builder gloss glass custom",
                under: colors, isShown: { FullKeyboardSettings().keyboardThemesEnabled }
            ),
            lab(
                String(localized: "Key size"),
                String(localized: "Presets and sliders for the keys’ height, spacing and roundness"),
                "height spacing roundness compact roomy bigger smaller"
            ).on(.look),
            lab(String(localized: "Steady suggestion bar"), String(localized: "The bar keeps its height in every app, and its three words share one size"))
                .on(.look),
        ]
    }

    private static var keyboard: [Item] {
        let mode = String(localized: "Keyboard")
        let full: @MainActor () -> Bool = { fullKeyboard }
        let numberRow = String(localized: "Number row")
        let layouts = String(localized: "Custom layouts")
        let oneHandedLab = String(localized: "One-handed keyboard")
        let oneHanded = String(localized: "One-handed")
        var items = [
            Item(page: .keyboard, title: mode, keywords: "full dictation bar mode layout"),
            Item(
                page: .keyboard, title: String(localized: "Auto-start"), keywords: "dictation bar automatic",
                under: mode, isShown: { !fullKeyboard }
            ),
            Item(page: .keyboard, title: String(localized: "Hex key"), keywords: "left right side", under: mode, isShown: full),
        ]
        if isIPad {
            items.append(Item(
                page: .keyboard, title: String(localized: "Key flicks"),
                detail: String(localized: "Pull a key down to type the character above its letter"),
                under: mode, isShown: full
            ))
        } else {
            items += [
                Item(
                    page: .keyboard, title: numberRow, detail: String(localized: "Shows 1 to 0 above the letters"),
                    keywords: "digits", under: mode, isShown: full
                ),
                Item(
                    page: .keyboard, title: String(localized: "Number row height"), keywords: "size digits",
                    under: numberRow, isShown: { fullKeyboard && FullKeyboardSettings().numberRow }
                ),
            ]
        }
        items += [
            Item(page: .keyboard, title: String(localized: "Emoji key"), keywords: "smiley"),
            lab(
                layouts,
                String(localized: "Make your own keyboard layouts, every page. Off, the keyboard goes back to its built-in layout and keeps what you made"),
                "keys rows editor remap"
            ).on(.keyboard),
            Item(
                page: .keyboard, title: String(localized: "Layouts"), keywords: "custom layout keys rows editor",
                under: layouts, isShown: { FullKeyboardSettings().customLayouts }
            ),
            lab(String(localized: "Gboard layout"), String(localized: "iOS's keys with Gboard's rows: wider shift, delete, 123 and return"), "google")
                .on(.keyboard),
            lab(String(localized: "Compact keyboard"), String(localized: "The Hex key's menu can hide the suggestions and number row"), "small height")
                .on(.keyboard),
            lab(oneHandedLab, String(localized: "Holds the keys under one thumb, from here or the Hex key's menu"), "thumb reach")
                .on(.keyboard),
            Item(
                page: .keyboard, title: oneHanded, keywords: "thumb reach width left right",
                under: oneHandedLab, isShown: { KeyboardPlacementSettings().oneHandedLab }
            ),
            Item(
                page: .keyboard, title: String(localized: "Side"), keywords: "one-handed left right",
                under: oneHanded, isShown: { KeyboardPlacementSettings().oneHandedLab && KeyboardPlacementSettings().oneHandedOn }
            ),
            lab(String(localized: "Split keyboard"), String(localized: "Splits the keys to both sides, from here or the Hex key's menu"), "halves gap landscape ipad")
                .on(.keyboard),
        ]
        if FullKeyboardView.isFoldable {
            items.append(lab(
                String(localized: "Join the keyboard when unfolded"),
                String(localized: "On the iPhone Duo unfolded, keeps the keys on one keyboard instead of splitting them")
            ).on(.keyboard))
        }
        return items + [
            lab(String(localized: "Comma and period keys"), String(localized: "Comma and period beside the space bar"), "punctuation"),
            lab(String(localized: "No comma key"), String(localized: "Leaves the comma off the keys beside space and the 123 page, and keeps the period")),
            lab(String(localized: "Numbers on row 1"), String(localized: "Hold a top-row letter and pull straight down to type its number"), "digits"),
            lab(String(localized: "Dvorak punctuation keys"), String(localized: "Adds comma, period and semicolon keys to the English Dvorak keyboard")),
            lab(String(localized: "Punctuation on the period key"), String(localized: "Holding the period offers ? and ! as well as …")),
            lab(String(localized: "Comma, ! and ? on a held period"), String(localized: "Hold the period beside the space bar for , … ! ?"), "punctuation"),
            lab(String(localized: "ABC under the emoji key"), String(localized: "In the emoji panel, ABC takes the emoji key's place")),
        ].map { $0.on(.keyboard) }
    }

    private static var languages: [Item] {
        [
            Item(
                page: .languages, title: String(localized: "Languages"),
                keywords: "qwertz azerty dvorak letter layout romanian english bilingual switch",
                isShown: { fullKeyboard }
            ),
            lab(String(localized: "Swipe space bar to switch language"), nil, "slide cursor"),
            lab(String(localized: "Both languages on the space bar"), String(localized: "While typing two languages at once, the space bar shows both, like EN · RO"), "bilingual"),
            lab(String(localized: "Bilingual swipe"), String(localized: "A swipe reads your second keyboard language too, as Gboard mixes its languages"), "two languages"),
            lab(String(localized: "Romanian typing model"), String(localized: "Spatial autocorrect, names' capitals and swipe in Română"), "diacritics"),
            lab(String(localized: "Korean keyboard (두벌식)"), String(localized: "Adds 한국어, composing syllables as you type"), "hangul"),
            lab(String(localized: "Swipe typing in more languages"), String(localized: "French and Polish, and German with German spatial autocorrect"), "glide"),
            lab(String(localized: "German spatial autocorrect"), String(localized: "Needs Spatial autocorrect")),
            lab(String(localized: "Learn each language separately"), String(localized: "Learned words and fixes stay with their language")),
        ].map { $0.on(.languages) }
    }

    private static var typing: [Item] {
        let full: @MainActor () -> Bool = { fullKeyboard }
        let autocorrect = String(localized: "Autocorrect")
        let adaptive = String(localized: "Adaptive touch")
        let learnedWords = String(localized: "Edit learned words")
        let typedShortcuts = String(localized: "Shortcuts as you type")
        return [
            Item(page: .typing, title: String(localized: "Auto-capitalization"), keywords: "uppercase capitals shift", isShown: full),
            Item(
                page: .typing, title: autocorrect, detail: String(localized: "Fixes typos when you press space"),
                keywords: "correction spelling", isShown: full
            ),
            Item(
                page: .typing, title: String(localized: "Spatial autocorrect"), keywords: "typos correction taps",
                under: autocorrect, isShown: { fullKeyboard && FullKeyboardSettings().autocorrect }
            ),
            Item(page: .typing, title: String(localized: "Swipe typing"), keywords: "glide slide gesture", isShown: full),
            Item(page: .typing, title: String(localized: "Suggest swear words"), keywords: "profanity curse offensive", isShown: full),
            Item(
                page: .typing, title: String(localized: "Vocabulary"),
                detail: String(localized: "Words autocorrect keeps and suggests"), keywords: "dictionary learned", isShown: full
            ),
            Item(
                page: .typing, title: String(localized: "Emoji suggestions"),
                detail: String(localized: "Suggests 😭 as you type cry"), isShown: full
            ),
            Item(
                page: .typing, title: String(localized: "Clear emoji history"), keywords: "delete reset recent",
                isShown: { FullKeyboardSettings().emojiKey || (fullKeyboard && FullKeyboardSettings().emojiSuggestions) }
            ),
        ] + [
            lab(String(localized: "Autocorrect strength"), String(localized: "How sure Spatial autocorrect must be before it replaces a word, even one that's already a word"), "careful bold"),
            lab(String(localized: "Smart context autocorrect"), String(localized: "Understands the sentence to catch wrong words across languages")),
            lab(
                String(localized: "Words fix themselves as you type"),
                String(localized: "Reads the whole word from your taps, so a slip corrects itself before you press space"),
                "autocorrect live typo"
            ),
            lab(learnedWords, String(localized: "Add, fix or delete the words the keyboard learned. Hold a suggestion to delete it"), "remove forget dictionary"),
            Item(
                page: .typing, title: String(localized: "Learned words"), keywords: "dictionary forget remove delete",
                under: learnedWords, isShown: { FullKeyboardSettings().editsLearnedWords }
            ),
            lab(typedShortcuts, String(localized: "Type adr and a space to put in your address"), "text replacement expansion snippets macros"),
            Item(
                page: .typing, title: String(localized: "Shortcuts"), keywords: "text replacement expansion snippets macros",
                under: typedShortcuts, isShown: { FullKeyboardSettings().typedShortcuts }
            ),
            lab(adaptive, String(localized: "Learns where you tap each key"), "reset touch learning"),
            Item(
                page: .typing, title: String(localized: "Shift key targets"),
                detail: String(localized: "Moves each key's tap area slightly to match where your thumbs land"),
                under: adaptive,
                isShown: { AdaptiveTouchSettings().isEnabled(fullAccess: KeyboardBridge().fullAccessSeenAt != nil) }
            ),
            lab(String(localized: "Two-thumb selection"), String(localized: "On the space bar trackpad, a second thumb selects text")),
            lab(String(localized: "Gboard delete"), String(localized: "Holding delete moves on to whole words sooner, after about seven letters"), "backspace"),
            lab(String(localized: "Delete slider"), String(localized: "Hold delete and slide left to cross out words, or back to keep them"), "backspace"),
            lab(String(localized: "Delete swiped words letter by letter"), nil, "backspace"),
            lab(String(localized: "Hold space to dictate"), String(localized: "Instead of moving the cursor. A slide still switches language, and a tap still types a space")),
            lab(String(localized: "Quick accents"), String(localized: "Holding a letter selects its main accent, so letting go types it. Slide to pick another."), "diacritics"),
            lab(String(localized: "Hide word suggestions"), String(localized: "Autocorrect still works"), "predictions bar"),
            lab(String(localized: "Emoji shortcodes"), String(localized: "Type a colon and a name, like :pizza, to pick an emoji")),
            lab(String(localized: "Emoji favourites"), String(localized: "Hold an emoji in the panel to pin it above your frequently used ones"), "favorites"),
        ].map { $0.on(.typing) }
    }

    private static var haptics: [Item] {
        let haptics = String(localized: "Haptics")
        return [
            Item(page: .haptics, title: haptics, keywords: "vibration feedback taps"),
            Item(
                page: .haptics, title: String(localized: "Strength"), keywords: "haptics vibration light medium strong",
                under: haptics, isShown: { FullKeyboardSettings().haptics && !FullKeyboardSettings().hapticFeelPad }
            ),
            lab(String(localized: "Haptic feel pad"), String(localized: "Set key taps' strength and sharpness on a pad, in place of Strength"), "vibration")
                .on(.haptics),
            lab(String(localized: "Steadier key haptics"), String(localized: "A different way to play key taps. Try it if taps drop while you type fast."), "vibration")
                .on(.haptics),
            lab(String(localized: "Trackpad haptics"), String(localized: "On the space bar trackpad, ticks at words, lines, and edges"), "vibration")
                .on(.haptics),
        ]
    }

    private static var sidekick: [Item] {
        let clipboard = String(localized: "Clipboard history")
        let clipboardOn: @MainActor () -> Bool = { ClipboardHistorySettings().isEnabled }
        return [
            Item(page: .sidekick, title: String(localized: "Panels"), keywords: "calculator symbols javascript custom tools order hide"),
            Item(
                page: .sidekick, title: clipboard,
                detail: String(localized: "Keeps recent copies and dictations on this device. Hold Paste or tap the clipboard icon to open."),
                keywords: "copy paste"
            ),
            Item(
                page: .sidekick, title: String(localized: "Keep clips for"), keywords: "clipboard retention days",
                under: clipboard, isShown: clipboardOn
            ),
            Item(
                page: .sidekick, title: String(localized: "Search and groups"),
                detail: String(localized: "Search your clips from the panel, and keep clips in named groups. Hold a clip, then tap Group."),
                keywords: "clipboard find folders", under: clipboard, isShown: clipboardOn
            ),
            Item(page: .sidekick, title: String(localized: "Macros"), keywords: "snippets text expansion shortcuts script"),
            lab(
                String(localized: "Sidekick"),
                String(localized: "Slide off the Hex key for dictation, your clipboard, macros, a calculator, symbols and keyboard settings. Let go on what you want."),
                "tools in the bar toolbar menu side column panel undo ipad"
            ).on(.sidekick),
        ]
    }

    private static var profiles: [Item] {
        let profiles = String(localized: "Keyboard profiles")
        return [
            lab(
                profiles,
                String(localized: "Save keyboard setups under names and switch them from the Hex key's menu. Off, your profiles stay saved"),
                "presets setups switch"
            ).on(.profiles),
            Item(
                page: .profiles, title: String(localized: "Profiles"), keywords: "keyboard setups presets switch import export",
                under: profiles, isShown: { FullKeyboardSettings().keyboardProfiles }
            ),
            lab(
                String(localized: "Adaptive rules"),
                String(localized: "Change a few keyboard settings by field, orientation, width or language, only while a rule matches"),
                "context conditions automatic"
            ).on(.profiles),
        ]
    }

    private static var statistics: [Item] {
        [
            lab(
                String(localized: "Typing statistics"),
                String(localized: "Counts the words you type with Hex each day, your speed and your streak, on this device. Never what you type."),
                "stats words per minute wpm streak count"
            ).on(.statistics),
        ]
    }

    private static var privacy: [Item] {
        let logs = String(localized: "Record typing logs")
        return [
            Item(
                page: .privacy, title: String(localized: "Learn how I type"),
                detail: String(localized: "Learns on this iPhone from your taps and the words you use and fix in Hex"),
                keywords: "learning data journal"
            ),
            Item(
                page: .privacy, title: logs,
                detail: String(localized: "Keeps 14 days of taps and typed text on this iPhone, to export"),
                keywords: "history data"
            ),
            Item(
                page: .privacy, title: String(localized: "Typing logs"), keywords: "export delete",
                under: logs, isShown: { TypingLogSettings().isEnabled }
            ),
        ]
    }

    /// This app's own labs; every other lab is on its group's page.
    private static var labs: [Item] {
        [
            lab(String(localized: "Meetings"), String(localized: "Record in-person meetings from Home: transcripts and speaker labels made on this iPhone, copied to a folder you pick"), "record transcript speaker"),
            lab(String(localized: "Settings search"), String(localized: "A search field on Hex's home screen that finds any setting"), "find"),
        ]
    }

    /// A lab's switch, found by "lab" or "labs" too; `on(_:)` puts it on its group's page.
    private static func lab(_ title: String, _ detail: String? = nil, _ keywords: String = "") -> Item {
        Item(page: .experiments, title: title, detail: detail, keywords: keywords + " lab labs experiment")
    }
}

private extension SettingsSearch.Item {
    func on(_ page: SettingsPage) -> SettingsSearch.Item {
        SettingsSearch.Item(page: page, title: title, detail: detail, keywords: keywords, under: under, isShown: isShown)
    }
}
