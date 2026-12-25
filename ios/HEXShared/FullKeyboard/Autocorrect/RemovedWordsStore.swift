import Foundation

/// The words you told Hex to forget, on the Learned words page or by holding a suggestion: never
/// learned again and never suggested or corrected to, in the languages you deleted them for,
/// until you allow them again. A dictionary word typed in full stays as typed. Kept on this
/// device, and apart from the learned words, so Delete what Hex learned doesn't bring them back.
@MainActor
final class RemovedWordsStore {
    nonisolated static let defaultsKey = "keyboard.removedWords"
    /// In place of a language: every one (the shared list's words, with Learn each language
    /// separately off).
    nonisolated static let everyLanguage = "*"
    static let maxWords = 5_000

    struct Entry: Codable, Equatable {
        /// Lowercased.
        var word: String
        var languages: [String]
    }

    private let defaults: UserDefaults?
    /// Oldest first.
    private var entries: [Entry] = []
    private var languages: [String: Set<String>] = [:]
    private var edits: LearnedWordsEdits

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
        edits = LearnedWordsEdits(defaults: defaults)
        load()
    }

    /// Whether `word` was deleted for `language`; with none, for any.
    func contains(_ word: String, in language: String?) -> Bool {
        sync()
        guard !languages.isEmpty, let deleted = languages[word.lowercased()] else { return false }
        return language.map { deleted.contains($0) || deleted.contains(Self.everyLanguage) } ?? true
    }

    /// The words deleted for `language` (with none, for any), newest first.
    func words(in language: String?) -> [String] {
        sync()
        return entries.reversed().map(\.word).filter { contains($0, in: language) }
    }

    func add(_ word: String, in added: [String]) {
        sync()
        let key = word.lowercased()
        guard !key.isEmpty, !added.isEmpty else { return }
        let all = (languages[key] ?? []).union(added)
        entries.removeAll { $0.word == key }
        entries.append(Entry(word: key, languages: all.contains(Self.everyLanguage) ? [Self.everyLanguage] : all.sorted()))
        entries.removeFirst(max(0, entries.count - Self.maxWords))
        save()
    }

    /// Lets `word` be learned and suggested again in `language`. A word deleted for every
    /// language, or allowed with none given, is allowed in all of them.
    func allow(_ word: String, in language: String?) {
        sync()
        let key = word.lowercased()
        guard let index = entries.firstIndex(where: { $0.word == key }) else { return }
        let left = entries[index].languages.filter { $0 != language && $0 != Self.everyLanguage }
        if language == nil || left.isEmpty {
            entries.remove(at: index)
        } else {
            entries[index].languages = left
        }
        save()
    }

    private func sync() {
        if edits.sync() { load() }
    }

    private func load() {
        entries = defaults?.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        index()
    }

    private func index() {
        languages = Dictionary(entries.map { ($0.word, Set($0.languages)) }, uniquingKeysWith: { $0.union($1) })
    }

    private func save() {
        index()
        guard let defaults else { return }
        if entries.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
        edits.mark()
    }
}

/// When your words were last edited by hand, in the App Group, so a store that loaded them before
/// (a keyboard still running while you edit in Hex) reads them again.
@MainActor
struct LearnedWordsEdits {
    nonisolated static let defaultsKey = "keyboard.wordsEditedAt"

    private let defaults: UserDefaults?
    private var seen: Double
    private var untaken = false

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        seen = defaults?.double(forKey: Self.defaultsKey) ?? 0
    }

    /// Whether someone else edited the words since this last looked. Never for an edit made here,
    /// even where it couldn't be saved (a keyboard without Full Access keeps it in memory).
    mutating func sync() -> Bool {
        let edited = defaults?.double(forKey: Self.defaultsKey) ?? 0
        guard edited > seen else { return false }
        seen = edited
        untaken = true
        return true
    }

    /// Whether an edit came in (`sync`) since this was last asked.
    mutating func take() -> Bool {
        defer { untaken = false }
        return untaken
    }

    /// The words on disk were just edited here.
    mutating func mark() {
        guard let defaults else { return }
        seen = max(Date().timeIntervalSince1970, defaults.double(forKey: Self.defaultsKey).nextUp)
        defaults.set(seen, forKey: Self.defaultsKey)
    }
}
