import Foundation

/// The words you edit by hand: ones you deleted are never suggested or corrected to
/// (`RemovedWordsStore`), and a learned word goes in with the capitals you gave it.
@MainActor
extension AutocorrectEngine {
    /// `language`'s offensive words and the ones you deleted for it, which every suggestion, swipe
    /// and correction already leaves out. A word in your vocabulary stays: you added it by hand.
    func loadOffensiveWords() {
        let own = Set(Self.vocabularyWords(vocabulary).map { $0.lowercased() })
        offensiveWords = OffensiveWords.bundled(language.rawValue)
            .adding(removed: learnedWords.removed.words(in: language.rawValue).filter { !own.contains($0) })
    }

    /// Whether you deleted `candidate`, or one of its words.
    func isRemoved(_ candidate: String) -> Bool {
        offensiveWords.isRemoved(candidate)
    }

    /// Your Contacts names and vocabulary, less the names you deleted.
    var offeredTerms: [String] {
        offensiveWords.hasRemoved ? lexiconTerms.filter { !isRemoved($0) } : lexiconTerms
    }

    func offered(_ fix: String?) -> String? {
        fix.flatMap { isRemoved($0) ? nil : $0 }
    }

    /// The strip's words for `token`: `withoutAddedCapitals`, less the ones you deleted. A
    /// shortcut's text (`replacement`) or your own capitals, first in `pool`, stay as space will
    /// put them in.
    func offered(_ pool: [String], typed token: String, replacement: String?) -> [String] {
        let first = (replacement ?? learnedSpelling(for: token)).map { [$0] } ?? []
        return first + withoutAddedCapitals(Array(pool.dropFirst(first.count)), typed: token).filter { !isRemoved($0) }
    }

    /// What space puts in for `token`, a learned word you gave capitals ("mckenna" -> "McKenna"),
    /// with Autocorrect on and unless you turned that down; nil when it's typed that way already.
    func learnedSpelling(for token: String) -> String? {
        let lower = token.lowercased()
        guard isEnabled, let spelling = learnedWords.spelling(of: lower),
              !suppressedInSession.contains(lower), !learning.rejected.contains(lower) else { return nil }
        return Self.vocabularySpelling(of: token, as: spelling)
    }

    /// Whether holding `word` in the bar can delete it: a word or two, not your vocabulary's or a
    /// shortcut's text, which their own pages edit.
    func canRemove(_ word: String, before: String?) -> Bool {
        guard word.contains(where: \.isLetter), word.count <= 40, word.split(separator: " ").count <= 2,
              !isRemoved(word) else { return false }
        let own = Self.vocabularyWords(vocabulary)
        guard !own.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else { return false }
        return textReplacement(before: before)?.replacement != word
    }

    /// Deletes a word held in the bar: off the learned words and never suggested again in the
    /// languages typed here, since the bar doesn't say which of the two it came from.
    func removeWord(_ word: String) {
        let word = SmartPunctuation.plain(word)
        let languages = [language.rawValue] + (partner.map { [$0.language.rawValue] } ?? [])
        learnedWords.remove(word, in: languages)
        if let theirs = partner?.learnedWords, theirs !== learnedWords { theirs.forget(word) }
        ownWordsEdited()
    }

    /// Takes in what Settings › Learned words changed since the keys last looked. True when
    /// something did.
    func syncWordEdits() -> Bool {
        let mine = learnedWords.takeEdits()
        let theirs = partner.map { $0.learnedWords !== learnedWords && $0.learnedWords.takeEdits() } ?? false
        guard mine || theirs else { return false }
        // A word kept earlier in this session and since deleted or respelled there starts afresh.
        suppressedInSession.removeAll()
        partner?.suppressedInSession.removeAll()
        ownWordsEdited()
        return true
    }

    private func ownWordsEdited() {
        loadOffensiveWords()
        partner?.loadOffensiveWords()
        learnedWordsChanged()
    }
}

nonisolated extension OffensiveWords {
    /// These and `words` you deleted. A slur stays one.
    func adding(removed words: [String]) -> OffensiveWords {
        guard !words.isEmpty else { return self }
        return OffensiveWords(entries: entries.merging(words.map { ($0, .removed) }) { listed, _ in
            listed == .slur ? .slur : .removed
        }, hasRemoved: true)
    }

    /// Whether `candidate`, or one of its words, is one you deleted.
    func isRemoved(_ candidate: String) -> Bool {
        guard hasRemoved else { return false }
        if kind(of: candidate) == .removed { return true }
        return candidate.split(whereSeparator: { $0 == " " || $0 == "-" }).contains { kind(of: String($0)) == .removed }
    }
}
