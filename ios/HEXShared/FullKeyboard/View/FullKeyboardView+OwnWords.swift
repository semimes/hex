import UIKit

/// Your own words from the keyboard: hold a suggestion to delete it (Labs › Edit learned words),
/// and shortcuts that go in as you type (Labs › Shortcuts as you type).
@MainActor
extension FullKeyboardView {
    /// Applied on every settings sync, so words and shortcuts edited in Hex work the next time the
    /// keyboard shows.
    func syncOwnWords(_ settings: FullKeyboardSettings) {
        let autocorrect = engine.autocorrect
        autocorrect.savesKeptWords = { [weak self] in self?.savesTypedWords == true }
        if settings.typedShortcuts, let shortcuts = TypedShortcuts(KeyboardMacroStore().macros) {
            autocorrect.typedShortcut = { [weak self] typed in
                shortcuts.text(for: typed).flatMap { self?.inPrivateField == false ? $0 : nil }
            }
        } else {
            autocorrect.typedShortcut = nil
        }
        if autocorrect.syncWordEdits() { engine.refreshSuggestions() }
    }

    /// Whether what's typed here may change your words: in the keyboard itself, never in Hex's own
    /// previews of it (which no input controller hosts), a password, a code or a card number.
    private var savesTypedWords: Bool { hostController != nil && !inPrivateField }

    private var inPrivateField: Bool {
        ClipboardPrivacy.isSensitiveField(
            isSecureTextEntry: engine.target.isSecureTextEntry, textContentType: engine.target.textContentType
        )
    }

    /// A suggestion held in the bar: what you typed offers itself to your vocabulary, any other
    /// word offers to go.
    func holdSuggestion(_ suggestion: KeyboardSuggestion) {
        switch suggestion.kind {
        case .primary, .secondary, .nextWord, .swiped: offerRemoval(suggestion.replacement)
        case .keepLiteral, .emoji, .revert, .clip: offerVocabulary(suggestion)
        }
    }

    private func offerRemoval(_ word: String) {
        guard FullKeyboardSettings().editsLearnedWords, savesTypedWords,
              engine.autocorrect.canRemove(word, before: engine.typingContext) else { return }
        typingLog?.ui("word_remove_offer")
        selectionFeedback()
        removalOffer = word
        refreshStrip()
    }

    var removalNotice: KeyboardStripNotice? {
        guard let word = removalOffer else { return nil }
        return KeyboardStripNotice(
            title: "“\(word)”",
            detail: model.hasFullAccess
                ? String(localized: "Never suggested again")
                : String(localized: "Until the keyboard closes, without Full Access"),
            button: String(localized: "Remove word")
        )
    }

    func removeOfferedWord(_ word: String) {
        typingLog?.ui("word_remove")
        removalOffer = nil
        engine.autocorrect.removeWord(word)
        if engine.journal != nil { TypingJournal.forgetKeeps(of: word) }
        engine.refreshSuggestions()
        refreshStrip()
    }
}
