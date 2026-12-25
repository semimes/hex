import UIKit
import XCTest
@testable import HEX

/// Labs › Edit learned words and Labs › Shortcuts as you type, below the keyboard's view: the
/// learned words you edit, the ones you delete, and shortcuts going in at the end of a word.
@MainActor
final class OwnWordsTests: XCTestCase {
    private final class Checker: TextChecking {
        func isWordValid(_ word: String) -> Bool { ["the", "word", "hello", "is"].contains(word.lowercased()) }
        func guesses(for word: String) -> [String] { ["wrod": ["word"], "teh": ["the"]][word.lowercased()] ?? [] }
        func completions(for prefix: String) -> [String] { prefix.lowercased() == "hel" ? ["hello"] : [] }
    }

    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "OwnWordsTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private let everyLanguage = [RemovedWordsStore.everyLanguage]

    /// A store as another process, or the next launch, would open it.
    private func open(_ language: String? = nil) -> LearnedWordsStore {
        LearnedWordsStore(defaults: defaults, language: language)
    }

    private func engine() -> AutocorrectEngine {
        AutocorrectEngine(checker: Checker(), learnedWords: open())
    }

    private func onSpace(_ engine: AutocorrectEngine, _ typed: String) -> String? {
        engine.replacementOnSpace(beforeInput: typed, field: .text, autocorrectionType: .default)?.replacement
    }

    private func bar(_ engine: AutocorrectEngine, _ typed: String) -> [String] {
        engine.suggestions(beforeInput: typed, field: .text, autocorrectionType: .default).map(\.replacement)
    }

    // MARK: - Editing the list

    func testADeletedWordStaysDeletedInARunningKeyboardAndAfterErasing() {
        let keyboard = open()
        keyboard.learn("zorblat")
        keyboard.learn("quorvex")

        open().remove("Zorblat", in: everyLanguage)
        // The keyboard still running saves its list again, without the word.
        keyboard.learn("moonquill")
        XCTAssertEqual(open().words, ["quorvex", "moonquill"])

        XCTAssertFalse(keyboard.recordExplicitKeep("zorblat"))
        for _ in 0..<LearnedWordsStore.sessionsToLearn {
            LearnedWordsStore.beginSession()
            XCTAssertFalse(keyboard.recordStood("zorblat"))
        }
        XCTAssertFalse(open().contains("zorblat"))

        let settings = TypingJournalSettings(defaults: defaults)
        settings.erasedAt = Date().timeIntervalSince1970.nextUp
        settings.eraseLearnedWords()
        XCTAssertEqual(keyboard.words, [])
        keyboard.learn("zorblat")
        XCTAssertFalse(open().contains("zorblat"), "Delete what Hex learned doesn't bring it back")

        open().allowAgain("zorblat")
        keyboard.learn("zorblat")
        XCTAssertTrue(open().contains("zorblat"))
    }

    func testAWordAddedAfterErasingReachesARunningKeyboard() {
        let keyboard = open()
        keyboard.learn("quorvex")
        let settings = TypingJournalSettings(defaults: defaults)
        settings.erasedAt = Date().timeIntervalSince1970.nextUp
        settings.eraseLearnedWords()
        open().add("McKenna")
        XCTAssertEqual(keyboard.words, ["McKenna"])
        keyboard.learn("moonquill")
        XCTAssertEqual(open().words, ["McKenna", "moonquill"])
    }

    func testAWordDeletedInOneLanguageStaysInTheOthers() {
        open("en").learn("zorblat")
        open("ro").learn("zorblat")
        open("ro").remove("zorblat", in: ["ro"])
        XCTAssertTrue(open("en").contains("zorblat"))
        XCTAssertFalse(open("ro").contains("zorblat"))
        // Deleted while the languages shared one list, it doesn't come along to a language's own.
        open().learn("quorvex")
        open().remove("quorvex", in: everyLanguage)
        XCTAssertFalse(open("fr").contains("quorvex"))
        open("fr").learn("quorvex")
        XCTAssertFalse(open("fr").contains("quorvex"))
    }

    func testWordsTheListCanHold() {
        XCTAssertEqual(LearnedWordsStore.word(from: "  O\u{2019}Brien "), "O'Brien")
        XCTAssertNil(LearnedWordsStore.word(from: "x"))
        XCTAssertNil(LearnedWordsStore.word(from: "two words"))
        XCTAssertNil(LearnedWordsStore.word(from: "1234"))
        XCTAssertNil(LearnedWordsStore.word(from: String(repeating: "a", count: 41)))
    }

    // MARK: - Capitals

    func testALearnedWordGoesInWithTheCapitalsYouGaveIt() throws {
        // A list saved before words had capitals.
        defaults.set(try JSONEncoder().encode(["mckenna"]), forKey: LearnedWordsStore.defaultsKey)
        let keyboard = engine()
        XCTAssertNil(onSpace(keyboard, "mckenna"))

        XCTAssertTrue(open().respell(as: "McKenna"))
        XCTAssertFalse(open().respell(as: "Quorvex"), "not a word it learned")
        XCTAssertTrue(keyboard.syncWordEdits())
        XCTAssertFalse(keyboard.syncWordEdits(), "taken in once")
        XCTAssertEqual(onSpace(keyboard, "mckenna"), "McKenna")
        XCTAssertEqual(bar(keyboard, "mckenna").prefix(2), ["mckenna", "McKenna"])
        XCTAssertNil(onSpace(keyboard, "McKenna"))
        XCTAssertNil(onSpace(keyboard, "MCKENNA"), "all capitals stay")

        keyboard.suppressAndKeep("mckenna")
        XCTAssertNil(onSpace(keyboard, "mckenna"), "turned down")
        XCTAssertEqual(onSpace(engine(), "mckenna"), "McKenna", "the next keyboard")
    }

    // MARK: - Deleted words in suggestions

    func testADeletedWordIsNeverSuggestedOrCorrectedTo() {
        let keyboard = engine()
        XCTAssertEqual(onSpace(keyboard, "wrod"), "word")
        keyboard.removeWord("word")
        for keyboard in [keyboard, engine()] {
            XCTAssertNil(onSpace(keyboard, "wrod"))
            XCTAssertFalse(bar(keyboard, "wrod").contains("word"))
            XCTAssertNil(onSpace(keyboard, "word"), "typed in full, it stays")
            XCTAssertEqual(onSpace(keyboard, "teh"), "the", "other words still go in")
        }
    }

    func testADeletedMistakeIsCorrectedAgain() {
        let keyboard = engine()
        keyboard.suppressAndKeep("teh")
        XCTAssertNil(onSpace(keyboard, "teh"))
        open().remove("teh", in: everyLanguage)
        XCTAssertTrue(keyboard.syncWordEdits())
        XCTAssertEqual(onSpace(keyboard, "teh"), "the")
    }

    func testAContactsNameCanBeDeletedAndAVocabularyWordCannot() {
        let keyboard = engine()
        keyboard.loadLexiconEntries([("Zorblat", "Zorblat"), ("omw", "On my way")])
        XCTAssertTrue(bar(keyboard, "zorb").contains("Zorblat"))
        XCTAssertTrue(keyboard.canRemove("Zorblat", before: "zorb"))
        keyboard.removeWord("Zorblat")
        XCTAssertFalse(bar(keyboard, "zorb").contains { $0.caseInsensitiveCompare("zorblat") == .orderedSame })
        XCTAssertFalse(keyboard.ownWords.contains("Zorblat"))
        XCTAssertFalse(keyboard.canRemove("On my way", before: "omw"), "a text replacement's own text")

        keyboard.setVocabulary(["Zorblat"])
        XCTAssertTrue(bar(keyboard, "zorb").contains("Zorblat"), "added by hand since")
        XCTAssertFalse(keyboard.canRemove("Zorblat", before: "zorb"))
    }

    func testAHyphenatedWordIsDeletedWhole() {
        let words = OffensiveWords().adding(removed: ["well-known"])
        XCTAssertTrue(words.blocks("Well-known", allowSwearing: true))
        XCTAssertFalse(words.blocks("well", allowSwearing: true))
        XCTAssertFalse(words.blocks("known", allowSwearing: true, after: "well"))
    }

    // MARK: - Fields that teach nothing

    func testAKeptWordIsntSavedWhereItMayNot() {
        let keyboard = engine()
        keyboard.savesKeptWords = { false }
        keyboard.suppressAndKeep("teh")
        XCTAssertNil(onSpace(keyboard, "teh"), "kept for now")
        XCTAssertFalse(open().contains("teh"))
    }

    // MARK: - Shortcuts

    private func shortcut(_ typed: String, _ text: String, script: String? = nil) -> KeyboardMacro {
        KeyboardMacro(name: typed, text: text, script: script, shortcut: typed)
    }

    func testShortcutsReadMacrosSavedBeforeThemAndSkipTheOnesThatCantGoIn() throws {
        let old = #"[{"id":"00004D41-0000-4000-8000-000000000001","name":"Date","text":"{date}"}]"#
        let macros = try JSONDecoder().decode([KeyboardMacro].self, from: Data(old.utf8))
        XCTAssertNil(macros[0].shortcut)
        XCTAssertNil(TypedShortcuts(macros))

        let shortcuts = try XCTUnwrap(TypedShortcuts([
            shortcut("adr", "12 Main Street"), shortcut("ADR", "second"), shortcut("sig", "Best,{cursor}\nSam"),
            shortcut("run", "x", script: "function transform(t) { return t }"), shortcut("clip", "{clipboard}"),
        ]))
        XCTAssertEqual(shortcuts.text(for: "Adr"), "12 Main Street", "the first of two keeps it")
        XCTAssertEqual(shortcuts.text(for: "sig"), "Best,\nSam")
        XCTAssertNil(shortcuts.text(for: "run"))
        XCTAssertNil(shortcuts.text(for: "clip"))
        XCTAssertEqual(TypedShortcuts.label("Best,\nSam"), "Best,…")

        XCTAssertEqual(shortcut(" o\u{2019}c ", "x").clamped.shortcut, "o'c")
        XCTAssertNil(shortcut("a", "x").clamped.shortcut)
        XCTAssertNil(shortcut("a b", "x").clamped.shortcut)
    }

    func testAShortcutEndsAWordAsATextReplacementDoes() throws {
        let keyboard = engine()
        keyboard.isEnabled = false
        let shortcuts = try XCTUnwrap(TypedShortcuts([shortcut("adr", "12 Main Street"), shortcut("a.d", "dotted")]))
        keyboard.typedShortcut = { shortcuts.text(for: $0) }
        XCTAssertEqual(onSpace(keyboard, "to adr"), "12 Main Street", "with Autocorrect off too")
        XCTAssertEqual(onSpace(keyboard, "(ADR"), "12 Main Street")
        XCTAssertEqual(onSpace(keyboard, "a.d"), "dotted")
        XCTAssertNil(onSpace(keyboard, "xadr"), "never the end of a longer word")
        XCTAssertEqual(bar(keyboard, "adr"), ["adr", "12 Main Street"])
        keyboard.removeWord("street")
        XCTAssertEqual(bar(keyboard, "adr"), ["adr", "12 Main Street"], "your own text, whatever words you deleted")
    }

    func testAShortcutTypedOnTheKeysGoesInAndIsNotLearned() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let journal = TypingJournal(directory: directory, settings: TypingJournalSettings(defaults: defaults))
        let target = FixtureTextTarget()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let keys = FullKeyboardEngine(suggestionExecution: .immediate, target: target, autocorrect: engine())
        keys.width = 393
        keys.journal = journal
        keys.configureForField()
        let shortcuts = try XCTUnwrap(TypedShortcuts([shortcut("adr", "12 Main Street")]))
        keys.autocorrect.typedShortcut = { shortcuts.text(for: $0) }
        func type(_ text: String) throws {
            for character in text {
                let kind: KeyKind = character == " " ? .space : .character(String(character))
                let frame = try XCTUnwrap(keys.layout.key(kind)).frame
                let point = CGPoint(x: frame.midX, y: frame.midY)
                keys.touchBegan(id: 1, at: point)
                keys.touchEnded(id: 1, at: point)
            }
        }
        try type("adr ")
        XCTAssertEqual(target.text, "12 Main Street ")
        try type("adr")
        keys.acceptSuggestion(try XCTUnwrap(keys.suggestions.last))
        XCTAssertEqual(target.text, "12 Main Street 12 Main Street ")
        try type("adr")
        keys.acceptSuggestion(try XCTUnwrap(keys.suggestions.first))
        XCTAssertEqual(target.text, "12 Main Street 12 Main Street adr ", "what you typed, picked")
        XCTAssertFalse(journal.current.corrections.contains { ($0.typed + $0.final).contains("Main") })
    }

    // MARK: - Forgetting a keep

    func testDeletingAWordForgetsThatYouKeptIt() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = TypingJournalSettings(defaults: defaults)
        let journal = TypingJournal(directory: directory, settings: settings)
        journal.record(.keptTyped, typed: "the", final: "Teh")
        journal.record(.keptTyped, typed: "word", final: "wrod")
        journal.flush()
        XCTAssertEqual(journal.typingLearning.rejected, ["teh", "wrod"])
        _ = journal.writeCount
        TypingJournal.forgetKeeps(of: "teh", in: directory, settings: settings)
        let stored = TypingJournal.load(from: directory.appendingPathComponent(TypingJournal.fileName))
        XCTAssertEqual(stored.corrections.map(\.final), ["wrod"])
    }

    func testAPasswordFieldTeachesTheJournalNothing() {
        let target = FixtureTextTarget()
        XCTAssertTrue(TypingJournal.allows(field: .text, target: target))
        target.isSecureTextEntry = true
        XCTAssertFalse(TypingJournal.allows(field: .text, target: target))
    }
}

/// Holding a suggestion in the bar to delete it.
@MainActor
final class RemoveSuggestionTests: XCTestCase {
    private let suiteName = "RemoveSuggestionTests"

    func testHoldingASuggestionOffersToDeleteItOnlyInTheKeyboardItself() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let settings = FullKeyboardSettings()
        let wasOn = settings.editsLearnedWords
        defer {
            settings.editsLearnedWords = wasOn
            defaults.removePersistentDomain(forName: suiteName)
        }
        let target = FixtureTextTarget(text: "hel")
        let view = FullKeyboardView(
            model: KeyboardViewModel(), target: target,
            autocorrect: AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        )
        let held = KeyboardSuggestion(displayText: "hello", replacement: "hello", kind: .secondary)

        settings.editsLearnedWords = true
        view.holdSuggestion(held)
        XCTAssertNil(view.vocabularyNotice, "a preview in Hex's settings, which no input controller hosts")

        let controller = UIInputViewController()
        view.hostController = controller
        settings.editsLearnedWords = false
        view.holdSuggestion(held)
        XCTAssertNil(view.vocabularyNotice, "the lab is off")

        settings.editsLearnedWords = true
        target.isSecureTextEntry = true
        view.holdSuggestion(held)
        XCTAssertNil(view.vocabularyNotice, "a password")

        target.isSecureTextEntry = false
        view.holdSuggestion(held)
        XCTAssertEqual(view.vocabularyNotice?.title, "“hello”")
        view.removeOfferedWord("hello")
        XCTAssertNil(view.vocabularyNotice)
        XCTAssertTrue(view.engine.autocorrect.isRemoved("hello"))
        XCTAssertTrue(LearnedWordsStore(defaults: defaults).removed.contains("hello", in: "en"))
        XCTAssertEqual(target.text, "hel", "the text stays as it is")
    }
}
