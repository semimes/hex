import Foundation

/// Romanian typed without diacritics, spelled as it is written with them (`ro.diacritics`, built
/// by `scripts/build-romanian-diacritics.py` from text written with them). Hex's typing model
/// counts text typed without diacritics as words ("sa" commoner than "să"), so it can't choose
/// between spellings; this list counts each spelling of a plain word, and which words before and
/// after it choose one ("ca" before "tine", "că" after "cred").
nonisolated enum RomanianDiacritics {
    /// Log-odds a spelling must beat the one in place by to replace it, tuned on the typing
    /// gate's development sentences, never its held-out ones.
    static let margin = 0.5
    /// How many sightings of a context weigh as much as the spelling's own share.
    static let contextWeight = 2.0

    /// `word` with ă â î ș ț (and the cedilla ş ţ) as a, a, i, s, t.
    static func fold(_ word: String) -> String {
        String(word.map { c -> Character in
            switch c {
            case "ă", "â": "a"
            case "î": "i"
            case "ș", "ş": "s"
            case "ț", "ţ": "t"
            default: c
            }
        })
    }

    static func isPlain(_ word: String) -> Bool { fold(word) == word }

    /// `plain`'s line: its spellings with their counts ("față 76825 fața 25763 …", or one
    /// spelling alone, counted once), then its contexts, "|<previous i n …" or "|>next i n …",
    /// each spelling given as its position among the word's.
    private static func spellings(_ head: Substring) -> [(String, Double)] {
        let parts = head.split(separator: " ")
        if parts.count == 1 { return [(String(parts[0]), 1)] }
        guard parts.count.isMultiple(of: 2) else { return [] }
        return stride(from: 0, to: parts.count, by: 2).compactMap { i in Double(parts[i + 1]).map { (String(parts[i]), $0) } }
    }

    /// The counts after `mark` ("<" or ">") and `word` on `line`, as `family`'s spellings.
    private static func context(_ line: String, _ mark: Character, _ word: String?, family: [(String, Double)]) -> [(String, Double)] {
        guard let word, let start = line.range(of: "|\(mark)\(word) ")?.upperBound else { return [] }
        let end = line[start...].firstIndex(of: "|") ?? line.endIndex
        let parts = line[start..<end].split(separator: " ")
        return stride(from: 0, to: parts.count - 1, by: 2).compactMap { i in
            guard let at = Int(parts[i]), family.indices.contains(at), let n = Double(parts[i + 1]) else { return nil }
            return (family[at].0, n)
        }
    }

    /// The word "before" a sentence's first word and the one "after" its last: the list counts
    /// how each word starts and ends a sentence under them ("Școala" starts far more sentences
    /// than "Școală", which ends far more).
    static let sentenceStart = "^", sentenceEnd = "$"

    /// Whether `ending`, what finishes a word, ends its sentence: a full stop, "!", "?" or return.
    static func endsSentence(_ ending: String) -> Bool { [".", "!", "?", "\n"].contains(ending) }

    /// Each spelling of `plain` (lowercase, no diacritics) with its log odds after the words
    /// around it; empty for a word the list lacks. `previous` and `next` are folded words, or nil;
    /// `previous` is `sentenceStart` for a sentence's first word and `next` `sentenceEnd` for its
    /// last. Beside a word, a spelling starts
    /// from its own share, moved as that word moves every word of its form (`endingOdds`), and
    /// its own sightings there then count against that.
    static func scores(for plain: String, previous: String?, next: String?, in list: HexWordList) -> [(String, Double)] {
        guard let line = list.text(of: plain) else { return [] }
        let family = spellings(line.prefix { $0 != "|" })
        let total = family.reduce(0) { $0 + $1.1 }
        let shares = family.map { ($0.1 + 0.5) / (total + 0.5 * Double(family.count)) }
        let forms = endings(of: family)
        var scores = shares.map { log($0) }
        for (mark, word) in [("<" as Character, previous), (">", next)] {
            let context = context(line, mark, word, family: family)
            var expected = shares
            if forms.contains(where: { $0 != nil }), let odds = endingOdds(mark, word, in: list) {
                expected = zip(shares, forms).map { $0 * ($1 == 0 ? odds.a : $1 == 1 ? odds.ă : 1) }
                let sum = expected.reduce(0, +)
                expected = expected.map { $0 / sum }
            } else if context.isEmpty {
                continue
            }
            let seen = context.reduce(0) { $0 + $1.1 }
            for i in family.indices {
                let here = context.first { $0.0 == family[i].0 }?.1 ?? 0
                scores[i] += log((here + contextWeight * expected[i]) / (seen + contextWeight) / shares[i])
            }
        }
        return zip(family, scores).map { ($0.0, $1) }
    }

    /// The spelling of `plain` the words around it favour over `current`, or nil to keep `current`.
    static func choice(for plain: String, current: String, previous: String?, next: String?, in list: HexWordList) -> String? {
        let scored = scores(for: plain, previous: previous, next: next, in: list)
        guard let best = scored.max(by: { $0.1 < $1.1 }) else { return nil }
        // A marked spelling must beat the plain one, as typed, by `margin`; short of that the
        // plain one stays, or comes back once the next word is in ("fata mea", when the words
        // around can't tell "fata" from "fața"). A plain spelling the list never saw is
        // replaced outright.
        let spelled = scored.first { $0.0 == plain }.map { best.1 - $0.1 >= margin ? best.0 : plain } ?? best.0
        return spelled == current ? nil : spelled
    }

    /// How likely, against the spelling in place, another must be for the strip to offer it.
    static let alternativeOdds = 0.1

    /// The likeliest other spelling of `current`'s plain word, when the words around leave it at
    /// least `alternativeOdds` as likely as `current` ("fața" for "fata", "fata" for "fața").
    static func alternative(to current: String, previous: String?, next: String?, in list: HexWordList) -> String? {
        let scored = scores(for: fold(current), previous: previous, next: next, in: list)
        guard let mine = scored.first(where: { $0.0 == current }),
              let other = scored.filter({ $0.0 != current }).max(by: { $0.1 < $1.1 }),
              other.1 - mine.1 >= log(alternativeOdds) else { return nil }
        return other.0
    }

    /// The share of `plain`'s sightings written with a mark: 0 for a word the list lacks.
    static func markedShare(of plain: String, in list: HexWordList) -> Double {
        let family = list.text(of: plain).map { spellings($0.prefix { $0 != "|" }) } ?? []
        let total = family.reduce(0) { $0 + $1.1 }
        return total > 0 ? family.filter { $0.0 != plain }.reduce(0) { $0 + $1.1 } / total : 0
    }

    /// `plain`'s commonest spelling with a mark; nil for a word the list lacks or only has plain.
    static func marked(_ plain: String, in list: HexWordList) -> String? {
        list.text(of: plain).flatMap { line in spellings(line.prefix { $0 != "|" }).first { $0.0 != plain }?.0 }
    }

    @MainActor static var bundled: HexWordList? { HexWordList.bundled("ro", "diacritics") }
}

@MainActor
extension AutocorrectEngine {
    /// Whether Romanian's spellings apply to `token` here: this engine types Romanian, or English
    /// with Romanian beside it and the word is no English word, or the words around lean Romanian
    /// (`romanianLean`). With Romanian typing and English beside it, a word English knows stays
    /// among words that lean English, whichever dictionaries know it ("Cant wait" is English's
    /// "Can't wait", not Romanian "Cânt"). `around` are the sentence's words beside it; `fixed` when
    /// English's own autocorrect already changed the word ("ti" to "to"), which stands unless the
    /// words around lean Romanian.
    func romanianDiacriticsApply(to token: String, around: [String], fixed: Bool = false) -> Bool {
        guard isEnabled, token.count >= 2, RomanianDiacritics.isPlain(token.lowercased()) else { return false }
        // Even, the bilingual lean decides: it knows each language's commonest words ("cred").
        func lean(english: AutocorrectEngine, romanian: AutocorrectEngine) -> Int {
            let own = romanianLean(around, english: english, romanian: romanian)
            guard own == 0 else { return own }
            let words = around.joined(separator: " ")
            return romanian === self ? -languageLean(english, before: words) : languageLean(romanian, before: words)
        }
        if language == .romanian {
            guard let partner = workingPartner else { return true }
            return lean(english: partner, romanian: self) >= 0
        }
        guard let partner = workingPartner, partner.language == .romanian else { return false }
        let leans = lean(english: self, romanian: partner)
        guard leans == 0 else { return leans > 0 }
        if fixed { return false }
        if !knowsAsTyped(token) { return true }
        // A word rare in English that Romanian nearly always writes with its marks ("si" is "și"),
        // and uses at least as much as English uses the plain word: "tie", "rational" and "polite"
        // stay, as "ție", "rațional" and "polițe" are the rarer. The share alone without both models.
        guard !isCommon(token), let list = RomanianDiacritics.bundled else { return false }
        let plain = RomanianDiacritics.fold(token.lowercased())
        guard RomanianDiacritics.markedShare(of: plain, in: list) >= 0.95 else { return false }
        guard let english = modelCost(of: token), let marked = RomanianDiacritics.marked(plain, in: list),
              let romanian = partner.modelCost(of: marked) else { return true }
        return romanian <= english && romanian < .infinity
    }

    /// -ln P of `word` in this language's typing model (`isCommon`'s): infinite for a word it
    /// lacks, nil without a model.
    private func modelCost(of word: String) -> Double? {
        guard let model = contextModel ?? decoder?.model, model.language == language.rawValue else { return nil }
        return model.index(of: word.lowercased()).map { model.unigramCost($0) } ?? .infinity
    }

    /// Above zero the words lean Romanian: a word with ă, â, î, ș or ț, or one only Romanian
    /// knows, counts for it; one only English knows, against. The bilingual lean
    /// (`languageLean`) weighs both dictionaries' commonest words, and read "Să ma" as English.
    func romanianLean(_ words: [String], english: AutocorrectEngine, romanian: AutocorrectEngine) -> Int {
        words.reduce(0) { lean, word in
            guard word.count >= 2 else { return lean }
            if !RomanianDiacritics.isPlain(word.lowercased()) { return lean + 1 }
            let en = english.knowsAsTyped(word), ro = romanian.knowsAsTyped(word)
            return lean + (en == ro ? 0 : ro ? 1 : -1)
        }
    }

    /// The words of `text`'s last sentence, up to `limit` of them, last first dropped as asked.
    static func sentenceWords(_ text: String, limit: Int = 4) -> [String] {
        let sentence = text.split(omittingEmptySubsequences: false, whereSeparator: { ".!?\n".contains($0) }).last ?? ""
        return Array(sentence.split(whereSeparator: { !$0.isLetter }).map(String.init).suffix(limit))
    }

    /// `word` (what space is about to leave, typed as `token`) spelled as Romanian written with
    /// its diacritics, after `previous`; nil to leave it. A capital typed mid-sentence is a name's,
    /// and a word you put back or keep stays. A capital autocorrect gave a word you typed in
    /// lowercase (English's "Maine" for "maine") goes with the respelling. `around` are the
    /// sentence's words beside it (`romanianDiacriticsApply`). A name the decoder spelled is left.
    /// A sentence's first word (`startsSentence`, no `previous`) is chosen as one.
    func romanianSpelling(of word: String, typed token: String, previous: String?, next: String?, startsSentence: Bool,
                          around: [String]) -> String? {
        let lower = word.lowercased()
        let caseOf = RomanianDiacritics.fold(lower) == RomanianDiacritics.fold(token.lowercased()) ? token : word
        // With two languages, a sentence's first word waits for the next to say which it is in
        // (a sentence of one word has none: "Cat." stays).
        if next == nil || next == RomanianDiacritics.sentenceEnd, around.isEmpty, workingPartner != nil { return nil }
        let fixed = RomanianDiacritics.fold(lower) != RomanianDiacritics.fold(token.lowercased())
        // A name `ro.spellings` capitalises ("bucurești") keeps the decoder's marks: the list
        // counts lowercase words only, so it sees a name's plain links and file names alone.
        guard RomanianDiacritics.isPlain(lower) || modelSpelling(of: lower) == nil,
              romanianDiacriticsApply(to: token, around: around, fixed: fixed), !word.contains(" "), !word.contains("'"),
              !caseOf.dropFirst().contains(where: \.isUppercase),
              startsSentence || caseOf.first?.isUppercase != true,
              !suppressedInSession.contains(token.lowercased()), !learning.rejected.contains(token.lowercased()),
              let list = RomanianDiacritics.bundled,
              let spelled = RomanianDiacritics.choice(
                  for: RomanianDiacritics.fold(lower), current: lower,
                  previous: previous.map { RomanianDiacritics.fold($0.lowercased()) }
                      ?? (startsSentence ? RomanianDiacritics.sentenceStart : nil),
                  next: next.map { RomanianDiacritics.fold($0.lowercased()) }, in: list
              ) else { return nil }
        return Self.matchCase(of: caseOf, onto: spelled)
    }

    /// `romanianSpelling` as `ending` (a space, a closing mark, or "\n" for return) finishes
    /// `token`, which autocorrect left as `word`: after the word before it, and before its
    /// sentence's end when `ending` is one.
    func romanianSpelling(of word: String, typed token: String, ending: String) -> String? {
        let before = beforeInput ?? ""
        return romanianSpelling(
            of: word, typed: token, previous: Self.previousWord(before, token: token),
            next: RomanianDiacritics.endsSentence(ending) ? RomanianDiacritics.sentenceEnd : nil,
            startsSentence: Self.startsSentence(before: before, token: token),
            around: Self.sentenceWords(before.hasSuffix(token) ? String(before.dropLast(token.count)) : before)
        )
    }

    /// The other spelling the strip offers for `word`, finished between `previous` and `next`
    /// (`RomanianDiacritics.alternative`), where Romanian's spellings apply to it; nil for a
    /// name (a capital mid-sentence, or one `ro.spellings` gives).
    func romanianAlternative(to word: String, previous: String?, next: String?, around: [String]) -> String? {
        let lower = word.lowercased()
        guard !word.dropFirst().contains(where: \.isUppercase), previous == nil || word.first?.isUppercase != true,
              modelSpelling(of: lower) == nil,
              romanianDiacriticsApply(to: RomanianDiacritics.fold(lower), around: around),
              let list = RomanianDiacritics.bundled,
              let other = RomanianDiacritics.alternative(
                  to: lower, previous: previous.map { RomanianDiacritics.fold($0.lowercased()) },
                  next: next.map { RomanianDiacritics.fold($0.lowercased()) }, in: list
              ) else { return nil }
        return Self.matchCase(of: word, onto: other)
    }
}
