import CoreGraphics
import Foundation

/// What a swipe's readings need after the decoder scored them and before they are ranked for
/// the strip: two languages' readings of one stroke as one list (Bilingual swipe,
/// `SwipeTyping+Bilingual`), and Romanian's readings spelled as Romanian is written.
///
/// Both were measured on synthetic swipes of the typing gate's held-out English and Romanian
/// sentences, English's keys with Romanian beside them (`ios/docs/keyboard.md` › Swipe typing):
/// one in ten Romanian words went in with another word's diacritics ("sa" for "să", "in" for
/// "în", "aceasta" for "această"), and an English word after English words lost to a Romanian
/// one on the same keys ("see" to "se", "tell" to "tel").
nonisolated enum SwipeReadings {
    /// The second language's share of the mix with no words before to lean on: a little under
    /// half, so a word both languages read alike stays the keys' own.
    static let partnerBaseShare = 0.4
    /// How far each word before that only one language knows moves the share.
    static let partnerShareStep = 0.12
    /// The share never reaches 0 or 1: a word in the other language stays reachable.
    static let partnerShareRange = 0.1...0.9

    /// The second language's share after words that lean to it by `lean`
    /// (`AutocorrectEngine.languageLean`: above zero to the second language, below to the keys').
    static func partnerShare(lean: Int) -> Double {
        let share = partnerBaseShare + partnerShareStep * Double(lean)
        return min(max(share, partnerShareRange.lowerBound), partnerShareRange.upperBound)
    }

    /// The keys' own readings and the second language's of one stroke as one list, cheapest
    /// first, at most `limit`. A word both read keeps the cheaper gesture and the mixture of
    /// both language costs; a word only one reads takes that one's cost and its share.
    ///
    /// Both languages' costs are weighed alike, with the larger of the two decoders' language
    /// weights. A decoder weighs its language cost by whether its model knows the word before
    /// (`SwipeDecoder.Parameters.contextLmWeight` 1.45, else `lmWeight` 1): after an English
    /// word Romanian's model lacks, English's readings cost 1.45 nats a nat and Romanian's 1,
    /// so the words before that said "English" made Romanian's readings the cheaper ones, by
    /// more than the language's share could take back.
    static func mixed(
        own: [SwipeDecoder.Candidate],
        partner: [SwipeDecoder.Candidate],
        partnerShare: Double,
        limit: Int
    ) -> [SwipeDecoder.Candidate] {
        guard !partner.isEmpty, partnerShare > 0 else { return Array(own.prefix(limit)) }
        let shares = (own: 1 - partnerShare, partner: partnerShare)
        let weight = max(own.first?.lmWeight ?? 0, partner.first?.lmWeight ?? 0)
        struct Entry {
            var candidate: SwipeDecoder.Candidate
            var rest: Double
            var ownLM: Double?
            var partnerLM: Double?
            var order: Int
        }
        var entries: [String: Entry] = [:]
        var order = 0
        func add(_ item: SwipeDecoder.Candidate, partner isPartner: Bool) {
            // What the cost holds besides the language part: the gesture, and any penalty the
            // decoder added (a contraction's, your own word's).
            let rest = item.cost - item.lmWeight * item.lm
            let key = item.text.lowercased()
            if var entry = entries[key] {
                if isPartner { entry.partnerLM = min(entry.partnerLM ?? .infinity, item.lm) } else { entry.ownLM = min(entry.ownLM ?? .infinity, item.lm) }
                if rest < entry.rest {
                    entry.rest = rest
                    entry.candidate = item
                }
                entries[key] = entry
            } else {
                entries[key] = Entry(
                    candidate: item, rest: rest,
                    ownLM: isPartner ? nil : item.lm, partnerLM: isPartner ? item.lm : nil, order: order
                )
                order += 1
            }
        }
        own.forEach { add($0, partner: false) }
        partner.forEach { add($0, partner: true) }

        var result: [(SwipeDecoder.Candidate, Int)] = []
        result.reserveCapacity(entries.count)
        for entry in entries.values {
            var probability = 0.0
            if let lm = entry.ownLM { probability += shares.own * exp(-lm) }
            if let lm = entry.partnerLM { probability += shares.partner * exp(-lm) }
            var candidate = entry.candidate
            let lm = probability > 0 ? -log(probability) : candidate.lm
            candidate.lm = lm
            candidate.lmWeight = weight
            candidate.cost = entry.rest + weight * lm
            result.append((candidate, entry.order))
        }
        return result
            .sorted { $0.0.cost != $1.0.cost ? $0.0.cost < $1.0.cost : $0.1 < $1.1 }
            .prefix(limit)
            .map(\.0)
    }

    /// Romanian readings with each word's odds shared among its spellings as Romanian written
    /// with its diacritics has them (`ro.diacritics`, `RomanianDiacritics.scores`), after the
    /// word before; cheapest first.
    ///
    /// The typing model counts text typed without diacritics as words ("in" commoner than
    /// "în", "sa" than "să"), and a swipe runs over the same keys for every spelling of a plain
    /// word, so the model's counts alone chose between them. Here the readings that share a
    /// plain word keep their odds together and split them by the list's counts instead, with
    /// the cheapest of their costs besides the language part: the same keys are the same
    /// gesture, and the decoder's own penalties for a pair of words it never saw come from the
    /// same counts. A reading the list doesn't count, and one of your own words, stays as it is.
    static func respelled(
        _ candidates: [SwipeDecoder.Candidate],
        previous: String?,
        in list: HexWordList
    ) -> [SwipeDecoder.Candidate] {
        var families: [String: [Int]] = [:]
        var plains: [String] = []
        for (index, candidate) in candidates.enumerated() where !candidate.isOwnWord {
            let plain = RomanianDiacritics.fold(candidate.text.lowercased())
            if families[plain] == nil { plains.append(plain) }
            families[plain, default: []].append(index)
        }
        let before = previous.map { RomanianDiacritics.fold($0.lowercased()) }
        var result = candidates
        var changed = false
        for plain in plains {
            guard let members = families[plain] else { continue }
            let scores = RomanianDiacritics.scores(for: plain, previous: before, next: nil, in: list)
            guard !scores.isEmpty else { continue }
            // The readings the list counts, each with its spelling's log odds.
            let counted: [(index: Int, score: Double)] = members.compactMap { index in
                let text = candidates[index].text.lowercased()
                return scores.first { $0.0 == text }.map { (index, $0.1) }
            }
            // One reading alone keeps its odds: its other spellings aren't words the model has.
            guard counted.count >= 2, let top = counted.map(\.score).max() else { continue }
            let total = counted.reduce(0) { $0 + exp($1.score - top) }
            let odds = counted.reduce(0) { $0 + exp(-candidates[$1.index].lm) }
            let rest = counted.map { candidates[$0.index].cost - candidates[$0.index].lmWeight * candidates[$0.index].lm }.min() ?? 0
            guard total > 0, odds > 0 else { continue }
            for (index, score) in counted {
                let lm = -log(odds * exp(score - top) / total)
                result[index].lm = lm
                result[index].cost = rest + result[index].lmWeight * lm
            }
            changed = true
        }
        guard changed else { return candidates }
        return result.enumerated()
            .sorted { $0.element.cost != $1.element.cost ? $0.element.cost < $1.element.cost : $0.offset < $1.offset }
            .map(\.element)
    }
}

nonisolated extension SwipeDecoder {
    /// How many readings past `limit` a Romanian swipe reads before its spellings are chosen:
    /// the spelling Romanian writes may come that far down the model's own order.
    static let spellingReach = 8

    /// `decode`, with Romanian's readings spelled as Romanian is written (`SwipeReadings.respelled`)
    /// when this is Romanian's decoder and `spellings` its list.
    func readings(
        _ path: [CGPoint],
        times: [TimeInterval]? = nil,
        keys: TypingDecoder.Keys,
        previous: String? = nil,
        startsSentence: Bool = false,
        limit: Int = 4,
        spellings: HexWordList?
    ) -> [Candidate] {
        guard let spellings, model.language == KeyboardLanguage.romanian.rawValue else {
            return decode(path, times: times, keys: keys, previous: previous, startsSentence: startsSentence, limit: limit)
        }
        let found = decode(
            path, times: times, keys: keys, previous: previous, startsSentence: startsSentence,
            limit: limit + Self.spellingReach
        )
        return Array(SwipeReadings.respelled(found, previous: previous, in: spellings).prefix(limit))
    }
}
