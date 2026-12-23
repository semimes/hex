import Foundation

@MainActor
extension AutocorrectEngine {
    /// Count at most four words in the current sentence. `commonFrom` is the minimum
    /// length at which model frequency can break a tie between the dictionaries.
    /// The partner's model is Spatial's unless contextual English fixes ask for it separately.
    func languageLean(
        _ partner: AutocorrectEngine, before: String, commonFrom: Int = 3, usePartnerContextModel: Bool = false
    ) -> Int {
        let context = before.suffix(120)
        let boundary = context.indices.reversed().first { index in
            let character = context[index]
            if character == "!" || character == "?" || character.isNewline { return true }
            guard character == "." else { return false }
            let next = context.index(after: index)
            guard index != context.startIndex, next != context.endIndex else { return true }
            let previous = context.index(before: index)
            return context[previous].unicodeScalars.first?.properties.numericType != .decimal
                || context[next].unicodeScalars.first?.properties.numericType != .decimal
        }
        let sentence = boundary.map { context.suffix(from: context.index(after: $0)) } ?? context
        var lean = 0
        for word in sentence.split(whereSeparator: { !$0.isLetter && $0 != "'" }).suffix(4) where word.count >= 2 {
            let text = String(word)
            let mine = checker.isWordValid(text), theirs = partner.checker.isWordValid(text)
            if mine != theirs {
                lean += theirs ? 1 : -1
            } else if mine, word.count >= commonFrom,
                      (contextModel ?? decoder?.model)?.language == language.rawValue {
                let myCommon = isCommon(text)
                if myCommon != partner.isCommon(text, useContextModel: usePartnerContextModel) { lean += myCommon ? -1 : 1 }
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

    func gboardLanguageLean(_ partner: AutocorrectEngine, before: String?, token: String = "") -> Double {
        guard gboardModelsReadField, usesBilingualTapRanking(with: partner), let before, before.hasSuffix(token),
              let odds = gboardLanguageID?.odds(before: String(before.dropLast(token.count))) else { return 0 }
        return partner.language == .romanian ? odds.romanianPreference : -odds.romanianPreference
    }

    static func bilingualLeanBonus(_ lean: Double) -> Double { lean * 0.25 }

    /// Both languages can fix the typo: the partner's fix when the words before are in its
    /// language, or, without a lean, when its fix is clearly the cheaper slip on these keys.
    func prefersPartner(_ lean: Int, token: String, own: String, theirs: String) -> Bool {
        let bilingualTap = workingPartner.map { usesBilingualTapRanking(with: $0) } == true && decoderTaps?.count == token.count
        let contextualLean = Double(lean) + (workingPartner.map {
            gboardLanguageLean($0, before: beforeInput, token: token)
        } ?? 0)
        if bilingualTap, let partner = workingPartner,
           let mine = tapGain(for: own, token: token), let other = partner.tapGain(for: theirs, token: token) {
            return other + Self.bilingualLeanBonus(contextualLean) > mine
        }
        if !bilingualTap, lean != 0 { return lean > 0 }
        let lower = token.lowercased()
        func cost(_ fix: String) -> Double {
            let normalized = fix.replacingOccurrences(of: "'", with: "").lowercased()
            return Self.singleEditKeyboardCost(from: lower, to: normalized, language: layoutLanguage, letters: layoutLetters, coordinates: layoutCoordinates) ?? 1.0
        }
        let bonus = bilingualTap ? Self.bilingualLeanBonus(contextualLean) : 0
        return cost(theirs) + 0.2 < cost(own) + bonus
    }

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
        for token: String, partner: AutocorrectEngine, lean: Double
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
