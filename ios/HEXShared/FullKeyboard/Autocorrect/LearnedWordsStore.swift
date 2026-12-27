import Foundation

/// The words Hex learned to leave alone and to read your taps as, bounded to 10,000 words /
/// 256 KiB per list in the App Group: a word you kept over an autocorrection (the first keep
/// persists words of three or more letters and known two-letter words; unknown two-letter
/// tokens require two keeps), or one no dictionary knows that you typed and left to stand in three
/// keyboard sessions. The sessions on the way (`Pending`) are counted beside the list while
/// Learn how I type is on, so they add up across keyboard processes (iOS ends the keyboard
/// between them more often than not); off, they live in the keyboard's memory and nothing
/// new is stored. Delete what Hex learned removes the words and the counts, and a keyboard
/// that loaded them earlier drops its copy.
///
/// Settings › Typing and gestures › Learned words edits a list (`add`, `respell`, `remove`): the
/// list stays lowercased, with the capitals you gave a word beside it (`spellings`), and a word
/// you deleted joins `RemovedWordsStore`, which every way in here refuses.
@MainActor
final class LearnedWordsStore {
    nonisolated static let defaultsKey = "keyboard.learnedWords"
    nonisolated static let scopedPrefix = defaultsKey + "."
    static let maxWords = 10_000
    static let maxBytes = 256 * 1024
    /// Keyboard sessions a word no dictionary knows is typed and left to stand in before it
    /// is learned: one slip left in a message is one session, the same one again in another
    /// is rare, and a third in a third is rarer than the word being yours.
    static let sessionsToLearn = 3
    /// Explicit keeps (in any session) before an unknown two-letter token is persisted.
    static let shortWordKeepsToLearn = 2
    /// Words on the way at most; past it the ones seen longest ago go first.
    static let maxPending = 300
    /// A word not typed for this many days starts over.
    static let pendingDays = 60

    /// A word on its way to the list: in how many sessions it stood, how many explicit keeps
    /// an unknown two-letter token has received, and the day it was last seen (days since 1970).
    /// No text around it, and no time of day.
    struct Pending: Codable, Equatable {
        var sessions = 0
        var keeps = 0
        var day = 0

        init(sessions: Int = 0, keeps: Int = 0, day: Int = 0) {
            self.sessions = sessions
            self.keeps = keeps
            self.day = day
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            sessions = try container.decodeIfPresent(Int.self, forKey: .sessions) ?? 0
            keeps = try container.decodeIfPresent(Int.self, forKey: .keeps) ?? 0
            day = try container.decodeIfPresent(Int.self, forKey: .day) ?? 0
        }
    }

    /// The keyboard session under way (`beginSession`): a word that stood counts once in each.
    private static var session = 0

    /// The keys met a field (the keyboard came up, or the field changed): a new session.
    static func beginSession() {
        session &+= 1
    }

    private let defaults: UserDefaults?
    /// The words you deleted; one store for every language's list.
    let removed: RemovedWordsStore
    /// The language this list belongs to (`Learn each language separately`); nil is the
    /// shared list every language uses while the experiment is off.
    private let language: String?
    private var storage: [String] = []
    private var wordSet: Set<String> = []
    /// The capitals you gave a word (`respell`), by its lowercase.
    private var spellings: [String: String] = [:]
    private var pending: [String: Pending] = [:]
    /// The words already counted as standing in `countedSession`.
    private var counted: Set<String> = []
    private var countedSession = -1
    private var loadedAt = Date().timeIntervalSince1970
    private var edits: LearnedWordsEdits
    /// The time, for the day a pending word was last seen; tests and replays set their own.
    var now: () -> TimeInterval = { Date().timeIntervalSince1970 }

    init(
        defaults: UserDefaults? = KeyboardBridge.sharedDefaults, language: String? = nil,
        removed: RemovedWordsStore? = nil
    ) {
        self.defaults = defaults
        self.language = language
        self.removed = removed ?? RemovedWordsStore(defaults: defaults)
        edits = LearnedWordsEdits(defaults: defaults)
        load()
    }

    /// This list's words for one language, made on first use and seeded from the shared list.
    func scoped(to language: String) -> LearnedWordsStore {
        let store = LearnedWordsStore(defaults: defaults, language: language, removed: removed)
        store.now = now
        return store
    }

    nonisolated static func key(for language: String) -> String {
        defaultsKey + "." + language
    }

    /// Whether `key` is a language's own list (`keyboard.learnedWords.<code>`) or a list's
    /// pending counts (`….pending`): everything Delete what Hex learned removes with the
    /// shared list.
    nonisolated static func isScopedKey(_ key: String) -> Bool {
        key.hasPrefix(scopedPrefix)
    }

    private var storageKey: String {
        language.map { Self.key(for: $0) } ?? Self.defaultsKey
    }

    /// Where this list's pending counts are kept, under `scopedPrefix` so `isScopedKey` finds it.
    private var pendingKey: String {
        storageKey + ".pending"
    }

    private var spellingsKey: String {
        storageKey + ".spellings"
    }

    /// The words, oldest first, each with the capitals you gave it.
    var words: [String] {
        dropIfErased()
        return spellings.isEmpty ? storage : storage.map { spellings[$0] ?? $0 }
    }

    /// The capitals you gave `word`; nil when it isn't learned or has none of its own.
    func spelling(of word: String) -> String? {
        dropIfErased()
        return spellings.isEmpty ? nil : spellings[word.lowercased()]
    }

    func contains(_ word: String) -> Bool {
        dropIfErased()
        return wordSet.contains(word.lowercased())
    }

    /// The count of a word on its way, for tests and Settings; nil when there is none.
    func pendingCounts(for word: String) -> Pending? {
        dropIfErased()
        readPending()
        return pending[word.lowercased()]
    }

    /// Records an explicit keep (via `"quoted"` chip or Backspace-revert). Words of three or
    /// more letters and known two-letter words persist on the first keep; an unknown two-letter
    /// token requires `shortWordKeepsToLearn` keeps (in any session) before being learned.
    /// Returns true when the word is in the learned list after this call.
    @discardableResult
    func recordExplicitKeep(_ raw: String, isKnown: Bool = false) -> Bool {
        dropIfErased()
        let key = raw.lowercased()
        guard key.count >= 2, key.count <= 40 else { return false }
        guard !wordSet.contains(key) else { return true }
        guard !removed.contains(key, in: language) else { return false }
        if key.count >= 3 || isKnown {
            learn(key)
            return true
        }
        readPending()
        var entry = pending[key] ?? Pending()
        entry.keeps += 1
        entry.day = today
        pending[key] = entry
        guard entry.keeps >= Self.shortWordKeepsToLearn else {
            writePending()
            return false
        }
        learn(key)
        return true
    }

    /// Whether `recordStood` would count `raw` now: not learned yet, and not counted in this
    /// session already.
    func countsStanding(_ raw: String) -> Bool {
        dropIfErased()
        let key = raw.lowercased()
        guard key.count >= 2, key.count <= 40, !wordSet.contains(key),
              !removed.contains(key, in: language) else { return false }
        syncSession()
        return !counted.contains(key)
    }

    /// Records that `raw`, a word no dictionary knows, was typed as it is and left to stand:
    /// once a session, however often it is typed in it. True when that made it a learned word.
    @discardableResult
    func recordStood(_ raw: String) -> Bool {
        guard countsStanding(raw) else { return false }
        let key = raw.lowercased()
        counted.insert(key)
        readPending()
        var entry = pending[key] ?? Pending()
        entry.sessions += 1
        entry.day = today
        pending[key] = entry
        guard entry.sessions >= Self.sessionsToLearn else {
            writePending()
            return false
        }
        learn(key)
        return true
    }

    /// `raw` stood but doesn't count (it looks like a slip): nothing asks about it again
    /// this session.
    func passOver(_ raw: String) {
        syncSession()
        counted.insert(raw.lowercased())
    }

    func learn(_ raw: String) {
        dropIfErased()
        let key = raw.lowercased()
        guard !key.isEmpty, !wordSet.contains(key), !removed.contains(key, in: language) else { return }
        // A learned word is no longer on its way, however it got here.
        readPending()
        let wasPending = pending.removeValue(forKey: key) != nil
        storage.append(key)
        wordSet.insert(key)
        while storage.count > Self.maxWords {
            let evicted = storage.removeFirst()
            wordSet.remove(evicted)
        }
        save()
        if wasPending { writePending() }
    }

    // MARK: - Your edits (Settings › Typing and gestures › Learned words)

    /// `raw` as a word this list can hold: 2 to 40 characters with a letter among them, no spaces,
    /// a straight apostrophe (as the keys read text). Nil when it isn't one.
    static func word(from raw: String) -> String? {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
        guard (2...40).contains(word.count), word.contains(where: \.isLetter),
              !word.contains(where: \.isWhitespace) else { return nil }
        return word
    }

    /// Learns `word` with its capitals, allowing it again if you had deleted it. A word already
    /// here takes the new capitals.
    func add(_ word: String) {
        dropIfErased()
        removed.allow(word, in: language)
        learn(word)
        setSpelling(word)
        edits.mark()
    }

    /// Gives a learned word other capitals ("mckenna" -> "McKenna"). False, changing nothing,
    /// when the letters differ or the word isn't here.
    @discardableResult
    func respell(as word: String) -> Bool {
        dropIfErased()
        guard wordSet.contains(word.lowercased()) else { return false }
        setSpelling(word)
        edits.mark()
        return true
    }

    /// Takes `word` off the list and its count with it, and keeps it off, unsuggested, in
    /// `languages` (`RemovedWordsStore.everyLanguage` for all of them).
    func remove(_ word: String, in languages: [String]) {
        removed.add(word, in: languages)
        forget(word)
    }

    /// Lets a deleted word be learned and suggested here again.
    func allowAgain(_ word: String) {
        removed.allow(word, in: language)
    }

    /// Takes `word` off this list alone.
    func forget(_ word: String) {
        dropIfErased()
        readPending()
        let key = word.lowercased()
        if wordSet.remove(key) != nil {
            storage.removeAll { $0 == key }
            save()
        }
        if spellings.removeValue(forKey: key) != nil { writeSpellings() }
        if pending.removeValue(forKey: key) != nil { writePending() }
        edits.mark()
    }

    /// Whether another process edited the words since this was last asked, for a keyboard to
    /// rebuild what it made from them.
    func takeEdits() -> Bool {
        dropIfErased()
        return edits.take()
    }

    private func setSpelling(_ word: String) {
        let key = word.lowercased()
        guard wordSet.contains(key), spellings[key] != (word == key ? nil : word) else { return }
        spellings[key] = word == key ? nil : word
        writeSpellings()
    }

    private func readSpellings(from key: String) {
        guard let data = defaults?.data(forKey: key), data.count <= Self.maxBytes,
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            spellings = [:]
            return
        }
        spellings = decoded.filter { wordSet.contains($0.key) && $0.value.lowercased() == $0.key }
    }

    private func writeSpellings() {
        spellings = spellings.filter { wordSet.contains($0.key) }
        guard let defaults else { return }
        if spellings.isEmpty {
            defaults.removeObject(forKey: spellingsKey)
        } else if let data = try? JSONEncoder().encode(spellings) {
            defaults.set(data, forKey: spellingsKey)
        }
    }

    private var today: Int {
        Int((now() / 86_400).rounded(.down))
    }

    private func syncSession() {
        guard countedSession != Self.session else { return }
        countedSession = Self.session
        counted.removeAll(keepingCapacity: true)
    }

    /// Drops what Delete what Hex learned erased, and takes the list as another process edited it,
    /// so saving a new word never brings back one you deleted there.
    private func dropIfErased() {
        let erasedAt = TypingJournalSettings(defaults: defaults).erasedAt
        if erasedAt > loadedAt {
            storage = []
            wordSet = []
            spellings = [:]
            pending = [:]
            counted = []
            loadedAt = erasedAt
        }
        // After the erasing: a word added since is on disk.
        if edits.sync() { load() }
    }

    private func load() {
        loadWords()
        readPending()
    }

    private func loadWords() {
        if let data = defaults?.data(forKey: storageKey), data.count <= Self.maxBytes,
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            storage = Array(decoded.suffix(Self.maxWords))
            wordSet = Set(storage)
            readSpellings(from: spellingsKey)
            return
        }
        storage = []
        wordSet = []
        spellings = [:]
        guard language != nil else { return }
        // A language's list starts with the shared words, and remembers that it was made so a
        // later shared keep doesn't leak into it.
        if let data = defaults?.data(forKey: Self.defaultsKey), data.count <= Self.maxBytes,
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            storage = decoded.suffix(Self.maxWords).filter { !removed.contains($0, in: language) }
            wordSet = Set(storage)
            readSpellings(from: Self.defaultsKey + ".spellings")
            writeSpellings()
        }
        save()
    }

    private func save() {
        guard let defaults else { return }
        // Keep the newest suffix in one pass. Include JSON quotes, separators and escapes
        // before encoding, rather than re-encoding the whole list for each evicted word.
        var bytes = 2 // []
        var kept = 0
        for word in storage.reversed() {
            let cost = 2 + (kept == 0 ? 0 : 1) + word.utf8.reduce(0) { size, byte in
                switch byte {
                case 0..<32: size + 6 // Conservative: budget a six-byte Unicode escape for every control byte.
                case 34, 92: size + 2
                default: size + 1
                }
            }
            guard bytes + cost <= Self.maxBytes else { break }
            bytes += cost
            kept += 1
        }
        if kept < storage.count {
            storage.removeFirst(storage.count - kept)
            wordSet = Set(storage)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        guard let data = try? encoder.encode(storage), data.count <= Self.maxBytes else { return }
        defaults.set(data, forKey: storageKey)
    }

    /// Whether the counts on the way outlive this keyboard process: only while Learn how I
    /// type is on (Privacy).
    private var storesPending: Bool {
        TypingJournalSettings(defaults: defaults).isEnabled
    }

    /// Takes the counts as stored (another keyboard process may have added to them), less the
    /// stale ones. Without an App Group, or with Learn how I type off, they live in this
    /// process only.
    private func readPending() {
        guard let defaults, storesPending else { return }
        guard let data = defaults.data(forKey: pendingKey), data.count <= Self.maxBytes,
              let decoded = try? JSONDecoder().decode([String: Pending].self, from: data) else {
            pending = [:]
            return
        }
        let oldest = today - Self.pendingDays
        pending = decoded.filter { $0.value.day >= oldest && !wordSet.contains($0.key) }
    }

    private func writePending() {
        if pending.count > Self.maxPending {
            // The ones seen longest ago go first; among those, the ones with the fewest sessions.
            let ranked = pending.sorted {
                ($0.value.day, $0.value.keeps, $0.value.sessions, $1.key) > ($1.value.day, $1.value.keeps, $0.value.sessions, $0.key)
            }
            pending = Dictionary(uniqueKeysWithValues: ranked.prefix(Self.maxPending).map { ($0.key, $0.value) })
        }
        guard let defaults, storesPending else { return }
        if pending.isEmpty {
            defaults.removeObject(forKey: pendingKey)
        } else if let data = try? JSONEncoder().encode(pending) {
            defaults.set(data, forKey: pendingKey)
        }
    }
}