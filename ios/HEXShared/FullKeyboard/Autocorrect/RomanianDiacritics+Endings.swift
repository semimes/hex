import Foundation

/// Romanian words whose last letter is "a" or "ă" by their form, not their meaning: a noun with
/// its article or without it ("școala", "școală"), a verb's infinitive or past and its present
/// ("asculta", "ascultă"). The words around choose the form the same way for all of them ("o"
/// before takes "ă", "mea" after takes "a", a sentence mostly starts with "a"), so `ro.diacritics`
/// also counts each context over the whole class: "-a" holds how often the class ends in "a" and in
/// "ă", "-a<o" and "-a>mea" the same after "o" and before "mea". A word seen too rarely beside
/// another to have a count of its own there ("seringa", "biblioteca") then takes the class's.
extension RomanianDiacritics {
    /// How many sightings of a context the class's usual share weighs as much as.
    static let endingWeight = 10.0
    /// The share of a pair its rarer form needs for the pair to be the class's: "daca" beside
    /// "dacă" is a word typed without its mark, not a form of it.
    static let endingShare = 0.05

    /// Which of `family`'s spellings are a pair of forms: 0 for the one ending in "a", 1 for the
    /// one in "ă", nil for the rest. Words of four letters or more, as the builder counts them
    /// (`a_class`): "sa" and "să", "ca" and "că" are other words, not forms.
    static func endings(of family: [(String, Double)]) -> [Int?] {
        var sides = [Int?](repeating: nil, count: family.count)
        for (i, (spelling, n)) in family.enumerated() where spelling.count >= 4 && spelling.hasSuffix("a") {
            let other = String(spelling.dropLast()) + "ă"
            guard let j = family.firstIndex(where: { $0.0 == other }) else { continue }
            let m = family[j].1
            guard min(n, m) >= endingShare * (n + m) else { continue }
            sides[i] = 0
            sides[j] = 1
        }
        return sides
    }

    /// How much likelier than usual the class ends in "a", and in "ă", beside `word` (`mark` "<"
    /// for the word before, ">" for the one after); nil when the list has no count for it.
    static func endingOdds(_ mark: Character, _ word: String?, in list: HexWordList) -> (a: Double, ă: Double)? {
        guard let word, let all = counts("-a", in: list), all.0 > 0, all.1 > 0,
              let here = counts("-a\(mark)\(word)", in: list) else { return nil }
        let total = all.0 + all.1, seen = here.0 + here.1
        let share = (all.0 / total, all.1 / total)
        return ((here.0 + endingWeight * share.0) / (seen + endingWeight) / share.0,
                (here.1 + endingWeight * share.1) / (seen + endingWeight) / share.1)
    }

    /// The two counts on `key`'s line: sightings ending in "a", then in "ă".
    private static func counts(_ key: String, in list: HexWordList) -> (Double, Double)? {
        guard let parts = list.text(of: key)?.split(separator: " "), parts.count == 2,
              let a = Double(parts[0]), let ă = Double(parts[1]) else { return nil }
        return (a, ă)
    }
}
