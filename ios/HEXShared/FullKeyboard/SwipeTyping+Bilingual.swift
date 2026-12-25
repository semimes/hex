import Foundation

/// Bilingual swipe: with a second language beside the keys' own (bilingual autocorrect's
/// partner, `KeyboardLanguageList.partner`) that swipes too (`FullKeyboardSettings.swipesIn`),
/// a swipe reads both languages' words, as Gboard's multilingual mode does. Gboard mixes the
/// chosen languages' models into one on the device and leaves language switches to that mix
/// ("Writing Across the World's Languages: Deep Internationalization for Gboard", 2019,
/// §5.3). Hex's decoder keeps one word list per model, so each language's decoder reads the
/// same stroke and their readings meet in one list: a word's language cost becomes the
/// mixture -ln(share · P(word in this language) + (1 − share) · P(word in the other)), its
/// gesture cost unchanged (`SwipeReadings.mixed`). The shares follow the words before, as
/// bilingual autocorrect's do (`AutocorrectEngine.languageLean`).
@MainActor
extension SwipeTyping {
    /// The second language's share of the mix with no words before to lean on: a little under
    /// half, so a word both languages read alike stays the keys' own.
    nonisolated static let partnerBaseShare = 0.4
    /// How far each word before that only one language knows moves the share.
    nonisolated static let partnerShareStep = 0.12
    /// The share never reaches 0 or 1: a word in the other language stays reachable.
    nonisolated static let partnerShareRange = 0.1...0.9

    /// The second language's share for the words before the cursor.
    func partnerShare() -> Double {
        guard let partner = engine.autocorrect.partner else { return 0 }
        let lean = engine.autocorrect.languageLean(partner, before: engine.swipeLeftContext)
        return Self.partnerShare(lean: lean)
    }

    nonisolated static func partnerShare(lean: Int) -> Double {
        let share = partnerBaseShare + partnerShareStep * Double(lean)
        return min(max(share, partnerShareRange.lowerBound), partnerShareRange.upperBound)
    }

    /// The second language's decoder for `model`, or none: kept while the model is the same,
    /// so its words aren't configured again on every settings sync.
    func setPartnerModel(_ model: TypingDecoderModel?) {
        guard let model, model.language != decoder.model.language else {
            partnerDecoder = nil
            return
        }
        guard partnerDecoder?.model !== model else { return }
        partnerDecoder = SwipeDecoder(model: model)
        partnerWordsRevision = -1
        syncPartnerWords()
    }

    /// The second language's never-offered words and your words in it, as `syncWords` keeps
    /// the keys' own.
    func syncPartnerWords() {
        guard var partnerDecoder, let partner = engine.autocorrect.partner else { return }
        let revision = partner.ownWordsRevision
        guard revision != partnerWordsRevision else { return }
        partnerWordsRevision = revision
        let model = partnerDecoder.model
        let blocked = TypingDecoder.NeverSuggest(
            partner.offensiveWords.blocked(allowSwearing: partner.allowsSwearing), model: model
        )
        var extra = SwipeDecoder.ExtraWords()
        if model.language == KeyboardLanguage.english.rawValue {
            extra.add(AutocorrectEngine.englishContractions, cost: { SwipeDecoder.costOfContraction($0) }, model: model, contractions: true)
        }
        extra.add(partner.ownWords, cost: SwipeDecoder.ownWordCost, model: model)
        partnerDecoder.configureWords(neverSuggest: blocked, extraWords: extra)
        self.partnerDecoder = partnerDecoder
    }
}
