import CoreGraphics
import Foundation

/// Space and closing marks decide a word on the main thread, and while you type the
/// suggestion strip has usually just decided the same word, from the same taps, on its own
/// queue. Decoding it again cost one run of the spatial decoder on the main thread for every
/// word, and two to four with a second language. `decide` reads nothing but its search, so a
/// finished search that reads exactly as the new one has the same answer: space takes it, and
/// decodes as before when anything differs or the strip hasn't finished.
nonisolated extension SuggestionSearch {
    /// Whether `decide` reads the same from `other` as from this search: every input of its
    /// own but `valid`, which the caller passes.
    func decidesAs(_ other: SuggestionSearch) -> Bool {
        guard token == other.token, taps == other.taps, previous == other.previous,
              keys == other.keys, baseline == other.baseline,
              vocabularySpellings == other.vocabularySpellings else { return false }
        switch (decoder, other.decoder) {
        case (nil, nil): return true
        case let (mine?, theirs?): return mine.readsAs(theirs)
        default: return false
        }
    }

    /// `decide(valid:)`, taken from `finished` when that is the answer to this very search.
    func decide(valid: Bool, reusing finished: Result?) -> TypingDecoder.Decision? {
        guard let finished, let ran = finished.search, ran.decidesAs(self) else { return decide(valid: valid) }
        if valid == ran.valid { return finished.decision }
        // A word the partner knows was also read as a word (`run`).
        if valid, ran.needsPartnerDecision { return finished.partnerDecision }
        return decide(valid: valid)
    }
}

nonisolated extension TypingDecoder {
    /// Whether `other` reads taps as this decoder does: the same model and settings, the same
    /// words of yours, blocked words and names, and the neural odds of the same boundary (one
    /// `scoringKey`, as `AutocorrectEngine` keys its own last answer).
    func readsAs(_ other: TypingDecoder) -> Bool {
        model === other.model && parameters == other.parameters
            && userWords.codes == other.userWords.codes && userWords.texts == other.userWords.texts
            && neverSuggest == other.neverSuggest && properNouns === other.properNouns
            && neural?.scoringKey == other.neural?.scoringKey
            && recordsNeuralDiagnostic == other.recordsNeuralDiagnostic
    }
}

/// What `AutocorrectEngine.decoderDecision` keeps between questions: its own last answer with
/// what it was for, and the strip's last finished search. Both go whenever your words, the
/// language or a model change (`decoderCache = nil`).
nonisolated struct DecoderDecisionCache {
    var entry: (before: String, taps: [CGPoint], partnerWord: Bool, neural: String?, decision: TypingDecoder.Decision?)?
    var strip: SuggestionSearch.Result?

    /// `cache` holding the strip's `finished` search; as it was while the strip has none.
    static func keeping(_ finished: SuggestionSearch.Result?, in cache: DecoderDecisionCache?) -> DecoderDecisionCache? {
        guard let finished else { return cache }
        return DecoderDecisionCache(entry: cache?.entry, strip: finished)
    }
}
