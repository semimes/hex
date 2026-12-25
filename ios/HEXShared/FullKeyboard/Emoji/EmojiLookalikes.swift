import Foundation

/// Words that name an emoji in one of an index's two languages and mean something else in the
/// other ("cat" is 🐱, Romanian "cât" is "how much"), or only with their marks ("pește" is 🐟,
/// "peste" is "over"). Read from the index's L lines (scripts/emoji-lookalikes-ro.txt); only
/// the Romanian index has any, so every other index mutes nothing.
nonisolated struct EmojiLookalikes: Equatable, Sendable {
    /// The language each folded word names its emoji in: "en" or "ro".
    private(set) var owners: [String: String] = [:]
    /// The spellings that name the emoji, by the word they fold to.
    private(set) var spellings: [String: Set<String>] = [:]

    /// One L line: the rule ("en", "ro" or "spelled"), a tab, and its words.
    mutating func read(_ line: String) {
        let fields = line.split(separator: "\t")
        guard fields.count == 2 else { return }
        for word in fields[1].split(separator: " ").map(String.init) {
            if fields[0] == "spelled" {
                spellings[EmojiText.fold(word), default: []].insert(word)
            } else {
                owners[word] = String(fields[0])
            }
        }
    }

    /// Whether `word`, as typed, isn't the word that names the emoji. `language` is the
    /// sentence's ("en", "ro") and is only asked for a lookalike; a word with Romanian's marks
    /// is Romanian whatever the sentence.
    func mutes(_ word: String, language: () -> String) -> Bool {
        let folded = EmojiText.fold(word)
        let lowered = word.lowercased().precomposedStringWithCanonicalMapping
        if let spelled = spellings[folded] { return !spelled.contains(lowered) }
        guard let owner = owners[folded] else { return false }
        return owner != (folded == lowered ? language() : "ro")
    }

    /// The folded words of `text` that `mutes` holds back, for the panel's row.
    func muted(in text: String, language: () -> String) -> Set<String> {
        guard !owners.isEmpty || !spellings.isEmpty else { return [] }
        var sentence: String?
        let words = text.split { !$0.isLetter }.map(String.init).filter { word in
            mutes(word) {
                let answer = sentence ?? language()
                sentence = answer
                return answer
            }
        }
        return Set(words.map(EmojiText.fold))
    }
}

nonisolated extension EmojiLibrary {
    /// The index a keyboard reads: its language's own, else English's. With Settings › Labs ›
    /// Quick emoji on, Romanian's, which holds English's words too, takes English's place while
    /// Romanian is one of the keyboard's languages.
    static func indexLanguage(typing current: String, among languages: [String] = [], quick: Bool) -> String {
        let own = Self.languages.contains(current) && current != "ro" ? current : "en"
        guard quick, own == "en", current == "ro" || languages.contains("ro") else { return own }
        return "ro"
    }
}

nonisolated extension EmojiSuggester {
    /// A Romanian word's likelier dictionary forms: without its article or case ending
    /// ("câinele" → "câine", "pizzei" → "pizza"). Folded, as the index is.
    static func romanianForms(of word: String) -> [String] {
        let endings: [(ending: String, stems: [String])] = [
            ("urilor", [""]), ("urile", [""]), ("ului", [""]), ("elor", ["a", ""]), ("ilor", ["", "i"]),
            ("ele", ["a", ""]), ("ile", ["i", "a"]), ("uri", [""]), ("lui", [""]), ("aua", ["a"]),
            ("ul", [""]), ("le", [""]), ("ei", ["a"]), ("ii", ["e", "a"]), ("ea", ["e"]),
        ]
        var forms: [String] = []
        for (ending, stems) in endings where word.hasSuffix(ending) && word.count >= ending.count + 3 {
            forms += stems.map { word.dropLast(ending.count) + $0 }
        }
        return forms
    }

    /// `forms(of:language:)`, and on the Romanian index Romanian's too. An ending never leads to
    /// a word that must be spelled with its marks ("marele" isn't "măr"), nor to a lookalike of
    /// the other language ("dealul" isn't "deal", "lifted" isn't "lift", a Romanian 🛗).
    static func forms(of word: String, in library: EmojiLibrary) -> [(String, Float)] {
        let lookalikes = library.lookalikes
        var out = forms(of: word, language: library.language)
            .filter { $0.0 == word || (lookalikes.spellings[$0.0] == nil && lookalikes.owners[$0.0] != "ro") }
        guard library.language == "ro" else { return out }
        for form in romanianForms(of: word)
        where lookalikes.spellings[form] == nil && lookalikes.owners[form] != "en" && !out.contains(where: { $0.0 == form }) {
            out.append((form, 0.85))
        }
        return out
    }

    /// The emoji of a phrase of two to four words just finished ("Crăciun fericit " → 🎄), whose
    /// last word alone would say something else: an emoji's whole name or one of Hex's chat
    /// phrases, never a phrase that is only a keyword ("din nou", "again", is one of 🔄's).
    static func forFinishedPhrase(_ before: String?, library: EmojiLibrary, limit: Int = 1) -> [Int] {
        guard let before, before.hasSuffix(" "), before.dropLast().last?.isLetter == true else { return [] }
        // A phrase stays inside its sentence.
        let sentence = before.suffix(60).split(whereSeparator: { ".,!?;:\n".contains($0) }).last.map(String.init) ?? ""
        let words = EmojiText.words(in: sentence)
        for length in stride(from: min(4, words.count), to: 1, by: -1) {
            let hits = (library.hits(forPhrase: words.suffix(length).joined(separator: " ")) ?? [])
                .filter { $0.weight >= 0.9 }
            if !hits.isEmpty { return hits.prefix(limit).map { Int($0.entry) } }
        }
        return []
    }

    /// Quick emoji's search: the emoji the whole query names, Hex's chat words too ("mersi" →
    /// 🙏), then what `search` finds, then the word without its ending ("câinele"). Your
    /// emoji come first among those that match alike.
    static func quickSearch(_ query: String, library: EmojiLibrary, usage: [Int: Float] = [:], limit: Int = 60) -> [Int] {
        let words = EmojiText.words(in: query)
        let text = words.joined(separator: " ")
        let named = words.count == 1 ? library.hits(forWord: text) : library.hits(forPhrase: text)
        var scores: [Int: Float] = [:]
        for hit in named ?? [] where hit.weight >= strongWeight {
            let entry = Int(hit.entry)
            scores[entry] = hit.weight + 0.3 * min(1, usage[entry] ?? 0)
        }
        var found = scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        found += search(query, library: library, usage: usage, limit: limit).filter { scores[$0] == nil }
        if found.isEmpty, words.count == 1 {
            for (form, _) in forms(of: text, in: library).dropFirst() {
                found = search(form, library: library, usage: usage, limit: limit)
                if !found.isEmpty { break }
            }
        }
        return Array(found.prefix(limit))
    }
}
