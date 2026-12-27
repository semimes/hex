import Foundation

/// Romanian typed without diacritics, spelled as it is written with them (`ro.diacritics`, built
/// by `scripts/build-romanian-diacritics.py` from text written with them). Hex's typing model
/// counts text typed without diacritics as words ("sa" commoner than "să"), so it can't choose
/// between spellings; this list counts each spelling of a plain word, and which words before and
/// after it choose one ("ca" before "tine", "că" after "cred").
nonisolated enum RomanianDiacritics {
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

    /// Each spelling of `plain` (lowercase, no diacritics) with its log odds after the words
    /// around it; empty for a word the list lacks. `previous` and `next` are folded words, or nil.
    private static func scores(for plain: String, previous: String?, next: String?, in list: HexWordList,
                               automatic: Bool = false) -> [(String, Double)] {
        guard let line = list.text(of: plain) else { return [] }
        let family = spellings(line.prefix { $0 != "|" })
        let total = family.reduce(0) { $0 + $1.1 }
        let left = context(line, "<", previous, family: family), right = context(line, ">", next, family: family)
        // The table stores exceptional pairs, not all pairs. Forms of “a vrea”
        // introduce the subjunctive “să”, not the possessive “sa”.
        if automatic, plain == "sa", let previous, ["vreau", "vrei", "vrea", "vrem", "vreti", "vor"].contains(previous),
           family.contains(where: { $0.0 == "să" }) {
            return [("să", 0)]
        }
        // Ignore occasional unmarked copies of overwhelmingly marked words (stiu/știu),
        // but don't pick among real alternatives (masa/masă, fata/față/fața) by frequency.
        if automatic, left.isEmpty, right.isEmpty, !family.contains(where: { $0.1 >= 0.95 * total }) {
            return [(plain, 0)]
        }
        return family.map { spelling, n in
            let prior = (n + 0.5) / (total + 0.5 * Double(family.count))
            var score = log(prior)
            for context in [left, right] where !context.isEmpty {
                let seen = context.reduce(0) { $0 + $1.1 }
                let here = context.first { $0.0 == spelling }?.1 ?? 0
                score += log((here + contextWeight * prior) / (seen + contextWeight) / prior)
            }
            return (spelling, score)
        }
    }

    /// The spelling of `plain` the words around it favour over `current`, or nil to keep `current`.
    static func choice(for plain: String, current: String, previous: String?, next: String?, in list: HexWordList,
                       atBoundary: Bool = true) -> String? {
        let scored = scores(for: plain, previous: previous, next: next, in: list, automatic: atBoundary)
        guard let best = scored.max(by: { $0.1 < $1.1 }) else { return nil }
        // Keep the existing preview ranking while a word is still being typed.
        if !atBoundary {
            let preview = scored.first { $0.0 == plain }.map { best.1 - $0.1 >= 0.5 ? best.0 : plain } ?? best.0
            return preview == current ? nil : preview
        }
        // Require at least 3:1 over every rival, including other marked spellings.
        let uncertain = scored.contains { $0.0 != best.0 && best.1 - $0.1 < log(3.0) }
        let spelled = uncertain ? plain : best.0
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
        // A word rare in English that Romanian nearly always writes with its marks ("si" is "și").
        guard !isCommon(token), let list = RomanianDiacritics.bundled else { return false }
        return RomanianDiacritics.markedShare(of: RomanianDiacritics.fold(token.lowercased()), in: list) >= 0.95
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
    func romanianSpelling(of word: String, typed token: String, previous: String?, next: String?, startsSentence: Bool,
                          around: [String], atBoundary: Bool = true) -> String? {
        let lower = word.lowercased()
        let caseOf = RomanianDiacritics.fold(lower) == RomanianDiacritics.fold(token.lowercased()) ? token : word
        // Single letters don't vote in romanianLean. Protect English in "a cat"
        // as well as at a bilingual sentence start.
        if (around.isEmpty || (atBoundary && !around.contains { $0.count >= 2 })), let partner = workingPartner {
            let english = language == .romanian ? partner : self
            guard atBoundary, language == .romanian || partner.language == .romanian,
                  !english.knowsAsTyped(token), !english.isCommon(token) else { return nil }
        }
        let fixed = RomanianDiacritics.fold(lower) != RomanianDiacritics.fold(token.lowercased())
        // A name `ro.spellings` capitalises ("bucurești") keeps the decoder's marks: the list
        // counts lowercase words only, so it sees a name's plain links and file names alone.
        guard RomanianDiacritics.isPlain(lower) || modelSpelling(of: lower) == nil,
              romanianDiacriticsApply(to: token, around: around, fixed: fixed), !word.contains(" "), !word.contains("'"),
              (atBoundary && caseOf.allSatisfy(\.isUppercase)) || (!caseOf.dropFirst().contains(where: \.isUppercase)
                  && (startsSentence || caseOf.first?.isUppercase != true)),
              !suppressedInSession.contains(token.lowercased()), !learning.rejected.contains(token.lowercased()),
              let list = RomanianDiacritics.bundled,
              let spelled = RomanianDiacritics.choice(
                  for: RomanianDiacritics.fold(lower), current: lower,
                  previous: previous.map { RomanianDiacritics.fold($0.lowercased()) },
                  next: next.map { RomanianDiacritics.fold($0.lowercased()) }, in: list, atBoundary: atBoundary
              ) else { return nil }
        return Self.matchCase(of: caseOf, onto: spelled)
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
