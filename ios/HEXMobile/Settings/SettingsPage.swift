import SwiftUI

/// Settings' pages: Home's groups, named for what they change (as Clink's are), and Labs. Each
/// group ends with its labs' switches (`LabsSection`), which Labs lists too under the same names.
/// `keyboard` is Keys and layout: its raw value stays what links and scenes have always opened.
enum SettingsPage: String, Hashable, CaseIterable {
    case dictation
    case speechModel
    case look
    case keyboard
    case languages
    case typing
    case haptics
    case sidekick
    case profiles
    case statistics
    case privacy
    case experiments

    /// Home's cards of pages: dictation, the keyboard, then everything else.
    static let homeCards: [[SettingsPage]] = [
        [.dictation, .speechModel],
        [.look, .keyboard, .languages, .typing, .haptics, .sidekick],
        [.profiles, .statistics, .privacy, .experiments],
    ]

    var title: String {
        switch self {
        case .dictation: String(localized: "Dictation")
        case .speechModel: String(localized: "Speech model")
        case .look: String(localized: "Look")
        case .keyboard: String(localized: "Keys and layout")
        case .languages: String(localized: "Keyboard languages")
        case .typing: String(localized: "Typing and gestures")
        case .haptics: String(localized: "Haptics")
        case .sidekick: String(localized: "Sidekick")
        case .profiles: String(localized: "Profiles and rules")
        case .statistics: String(localized: "Typing statistics")
        case .privacy: String(localized: "Privacy")
        case .experiments: String(localized: "Labs")
        }
    }

    var icon: String {
        switch self {
        case .dictation: "waveform"
        case .speechModel: "cpu"
        case .look: "paintpalette"
        case .keyboard: "keyboard"
        case .languages: "globe"
        case .typing: "character.cursor.ibeam"
        case .haptics: "iphone.radiowaves.left.and.right"
        case .sidekick: "square.grid.2x2"
        case .profiles: "person.2"
        case .statistics: "chart.bar"
        case .privacy: "lock"
        case .experiments: "testtube.2"
        }
    }

    /// What Home says is on the page, under its title.
    @MainActor
    var summary: String {
        switch self {
        case .dictation: String(localized: "Style, formatting, words, microphone")
        case .speechModel: SpeechModelOption.current.summary
        case .look: String(localized: "Colors, key size, pop-ups")
        case .keyboard: KeyboardSettingsPage.runsOnIPad
            ? String(localized: "Layouts, key flicks, one-handed, split")
            : String(localized: "Layouts, number row, one-handed, split")
        case .languages: String(localized: "The languages you type, and switching")
        case .typing: String(localized: "Autocorrect, swipe, emoji")
        case .haptics: String(localized: "Key taps and how strong they feel")
        case .sidekick: SidekickSettings().isEnabled
            ? String(localized: "Panels, clipboard and macros")
            : String(localized: "Clipboard history · Sidekick is off")
        case .profiles: String(localized: "Saved setups and automatic changes")
        case .statistics: TypingStatsSettings().isEnabled
            ? String(localized: "\(TypingStatsSettings().summary.today.words) words today")
            : String(localized: "Words, speed and streak")
        case .privacy: String(localized: "Learning, typing logs, feedback")
        case .experiments: String(localized: "New features, each with its switch")
        }
    }
}
