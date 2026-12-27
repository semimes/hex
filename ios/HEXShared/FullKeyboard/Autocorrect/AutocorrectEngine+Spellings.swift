import Foundation

/// The typing model's own spellings (`HEXKeyboard/TypingModel/<lang>.spellings`, written by
/// `scripts/build-typing-model.py` and byte-identical to Android's): words people write with
/// capitals the model's lowercase word list can't hold ("chatgpt" -> "ChatGPT", "github" ->
/// "GitHub", "figma" -> "Figma"), whatever the phone's dictionary knows.
@MainActor
extension AutocorrectEngine {
    /// `word`, all lowercase, as the layout language's model spells it; nil when it has no
    /// spelling of its own.
    func modelSpelling(of word: String) -> String? {
        guard word == word.lowercased(), let model = contextModel ?? decoder?.model,
              model.language == language.rawValue else { return nil }
        guard let spelled = HexWordList.bundled(model.language, "spellings")?.text(of: word) else { return nil }
        return language == .romanian && Self.romanianAccentedForms(of: word).contains(where: { model.index(of: $0) != nil })
            ? nil : spelled
    }

    /// Romanian written without diacritics: the list's "si" (SI), "rau" (RAU), "maine"
    /// (Maine) and "usa" (USA) are how people type și, rău, mâine and ușa, so a spelling whose
    /// plain word has an accented form in the model is never put in. Up to 64 forms of `word`
    /// with ă or â for a, î for i, ș for s and ț for t, the word itself left out.
    nonisolated static func romanianAccentedForms(of word: String) -> [String] {
        let marks: [Character: [Character]] = ["a": ["ă", "â"], "i": ["î"], "s": ["ș"], "t": ["ț"]]
        var forms: [String] = [""]
        for letter in word {
            let options = [letter] + (marks[letter] ?? [])
            forms = forms.flatMap { form in options.map { form + String($0) } }
            if forms.count > 64 { return [] }
        }
        return forms.filter { $0 != word }
    }

    /// A model word (lowercase) as the strip offers it before it is cased like what you typed:
    /// its own spelling, or the capital of a name the dictionary knows only capitalised ("mary"
    /// -> "Mary"), as space and Swipe typing put them in.
    func stripSpelling(of word: String) -> String {
        if let spelled = modelSpelling(of: word) { return spelled }
        guard word.count >= 2, word == word.lowercased(), let first = word.first else { return word }
        let capitalised = first.uppercased() + word.dropFirst()
        return checker.isWordValid(capitalised) && !checker.isWordValid(word) ? capitalised : word
    }

    /// The English contractions Hex corrects to or offers ("I'm", "don't", "we'll"), which
    /// Swipe typing reads as common words.
    static let englishContractions: [String] = Set(
        unambiguousFixes.values.filter { $0.contains("'") } + suggestOnlyContractions.values
    ).sorted()
}
