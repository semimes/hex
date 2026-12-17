import Foundation

@MainActor
extension AutocorrectEngine {
    /// Count at most four words in the current sentence. `commonFrom` is the minimum
    /// length at which model frequency can break a tie between the dictionaries.
    func languageLean(_ partner: AutocorrectEngine, before: String, commonFrom: Int = 3) -> Int {
        let sentence = before.suffix(120).reversed().prefix {
            $0 != "." && $0 != "!" && $0 != "?" && !$0.isNewline
        }.reversed()
        var lean = 0
        for word in sentence.split(whereSeparator: { !$0.isLetter && $0 != "'" }).suffix(4) where word.count >= 2 {
            let text = String(word)
            let mine = checker.isWordValid(text), theirs = partner.checker.isWordValid(text)
            if mine != theirs {
                lean += theirs ? 1 : -1
            } else if mine, word.count >= commonFrom {
                let myCommon = isCommon(text)
                if myCommon != partner.isCommon(text) { lean += myCommon ? -1 : 1 }
            }
        }
        return lean
    }

    func usesBilingualTapRanking(with partner: AutocorrectEngine) -> Bool {
        ((language == .english && partner.language == .romanian) || (language == .romanian && partner.language == .english))
            && decoder?.model.language == language.rawValue && partner.decoder?.model.language == partner.language.rawValue
    }

    func knowsForBilingualTap(_ token: String) -> Bool {
        knowsAsTyped(token) || decoder?.model.index(of: token.lowercased()) != nil
    }

    static func isSpellingForm(_ replacement: String, of token: String) -> Bool {
        func letters(_ text: String) -> String {
            TypingDecoder.withoutAccents(text.lowercased()).filter { $0 != "'" && $0 != "’" }
        }
        return replacement != token && letters(replacement) == letters(token)
    }

    func partnerSuggestionSearch(token: String, before: String?, partner: AutocorrectEngine?) -> SuggestionSearch? {
        guard let partner else { return nil }
        var search = partner.suggestionSearch(token: token, before: before, predictionModel: partner.decoder?.model)
        if usesBilingualTapRanking(with: partner) {
            search.needsPartnerDecision = knowsForBilingualTap(token)
        }
        return search
    }

    static func bilingualLeanBonus(_ lean: Int) -> Double { Double(lean) * 0.25 }

    /// Compare gain over the literal rather than the absolute cost of models with different vocabularies.
    func tapGain(for replacement: String, token: String) -> Double? {
        guard let decision = decoderDecision(for: token),
              decision.replacement?.lowercased() == replacement.lowercased() else { return nil }
        return tapGain(for: replacement, decision: decision)
    }

    private func tapGain(for replacement: String, decision: TypingDecoder.Decision) -> Double? {
        guard let reading = decision.readings.first(where: { $0.text.lowercased() == replacement.lowercased() }),
              let decoder else { return nil }
        return (decision.literalCost - reading.cost) / decoder.parameters.lmWeight
    }

    func bilingualContextualFix(
        for token: String, partner: AutocorrectEngine, lean: Int
    ) -> (engine: AutocorrectEngine, replacement: String, decision: TypingDecoder.Decision)? {
        guard token.count >= 3, token == token.lowercased(), !token.contains("'"),
              let taps = decoderTaps, let keys = decoderGeometricKeys ?? decoderBaselineKeys ?? decoderKeys,
              let previous = Self.previousWord(beforeInput ?? "", token: token),
              mayOffer(token, after: previous), partner.mayOffer(token, after: previous),
              !isName(token), !partner.isName(token),
              !isOwnSpelling(token), !partner.isOwnSpelling(token) else { return nil }

        func candidate(_ engine: AutocorrectEngine) -> (engine: AutocorrectEngine, replacement: String,
                                                         decision: TypingDecoder.Decision, gain: Double)? {
            guard let decoder = engine.decoder, let decision = engine.decoderDecision(for: token, partnerWord: true),
                  let replacement = decision.replacement, !isName(replacement), !partner.isName(replacement),
                  mayOffer(replacement, after: previous), partner.mayOffer(replacement, after: previous),
                  decoder.supportsContextualSlip(typed: token, reading: replacement.lowercased(), previous: previous,
                                                 taps: taps, keys: keys),
                  let gain = engine.tapGain(for: replacement, decision: decision) else { return nil }
            return (engine, replacement, decision, gain)
        }

        let mine = candidate(self), theirs = candidate(partner)
        let winner = if let mine, let theirs {
            theirs.gain + Self.bilingualLeanBonus(lean) > mine.gain ? theirs : mine
        } else {
            mine ?? theirs
        }
        guard let winner else { return nil }
        return (winner.engine, winner.replacement, winner.decision)
    }
}
