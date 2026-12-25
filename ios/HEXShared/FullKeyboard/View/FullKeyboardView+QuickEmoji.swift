import Foundation

/// Settings › Labs › Quick emoji in the full keyboard: which index it reads, and what the strip
/// offers for a word that means something else in the keyboard's other language. The search and
/// the word rules are `EmojiLookalikes.swift`'s; the latest emoji and tone `EmojiUsageStore`'s.
extension FullKeyboardView {
    func syncQuickEmoji() {
        let quick = FullKeyboardSettings().quickEmoji
        if quick != quickEmojiEnabled {
            quickEmojiEnabled = quick
            currentEmojiUsage.isQuick = quick
        }
    }

    /// The index is ready before the first word needs it, wherever the strip offers emoji.
    func warmQuickEmoji() {
        guard quickEmojiEnabled, showsEmojiSuggestions, emojiLibrary?.language != emojiIndexLanguage else { return }
        EmojiLibrary.warm(language: emojiIndexLanguage, bundle: Bundle(for: FullKeyboardView.self))
    }

    var emojiIndexLanguage: String {
        EmojiLibrary.indexLanguage(
            typing: engine.language.rawValue,
            among: languages.languages.map(\.rawValue),
            quick: quickEmojiEnabled
        )
    }

    /// The strip's one emoji after a finished word: the phrase it ends, else the word itself.
    func quickEmojiForFinishedWord(_ before: String, library: EmojiLibrary) -> [Int] {
        let phrase = EmojiSuggester.forFinishedPhrase(before, library: library)
        guard phrase.isEmpty else { return phrase }
        let word = before.dropLast().split { !$0.isLetter }.last.map(String.init) ?? ""
        guard !mutesEmoji(for: word, library: library) else { return [] }
        return EmojiSuggester.forFinishedWord(before, library: library, limit: 1)
    }

    /// Whether `word`, just before the cursor, only looks like the word that names the emoji.
    func mutesEmoji(for word: String, library: EmojiLibrary) -> Bool {
        library.lookalikes.mutes(word) {
            let before = engine.typingContext ?? engine.textBefore ?? ""
            // The word itself is in question, so the ones before it say the language.
            let end = before.range(of: word, options: .backwards)?.lowerBound ?? before.endIndex
            return sentenceLanguage(before: String(before[..<end]))
        }
    }

    /// The language the sentence so far leans to, as bilingual autocorrect reads it, or the
    /// keyboard's own when it says nothing.
    func sentenceLanguage(before: String) -> String {
        let autocorrect = engine.autocorrect
        guard let partner = autocorrect.workingPartner,
              autocorrect.languageLean(partner, before: before) > 0 else { return engine.language.rawValue }
        return partner.language.rawValue
    }
}
