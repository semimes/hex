import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Quick emoji: emoji by their Romanian words beside English's, words that only
/// look like one, the emoji you just used first, one skin tone, and a strip that keeps its words.
@MainActor
final class QuickEmojiTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "QuickEmojiTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func library(_ language: String = "ro") throws -> EmojiLibrary {
        try XCTUnwrap(EmojiLibrary.load(language: language, bundle: Bundle(for: FullKeyboardView.self)))
    }

    // MARK: - Index and search

    /// Romanian's index stands in for English's only with the Lab on and Romanian on the keyboard.
    func testRomanianIndexNeedsTheLabAndRomanian() {
        XCTAssertEqual(EmojiLibrary.indexLanguage(typing: "ro", among: ["ro", "en"], quick: false), "en", "off, as before")
        XCTAssertEqual(EmojiLibrary.indexLanguage(typing: "ro", quick: true), "ro")
        XCTAssertEqual(EmojiLibrary.indexLanguage(typing: "en", among: ["en", "ro"], quick: true), "ro")
        XCTAssertEqual(EmojiLibrary.indexLanguage(typing: "en", among: ["en"], quick: true), "en")
        XCTAssertEqual(EmojiLibrary.indexLanguage(typing: "de", among: ["de", "ro"], quick: true), "de", "its own index")
    }

    func testSearchFindsRomanianWordsWithOrWithoutMarks() throws {
        let library = try library()
        func search(_ query: String) -> [String] {
            EmojiSuggester.quickSearch(query, library: library, limit: 8).map { library.entries[$0].emoji }
        }
        for (marked, plain, emoji) in [
            ("inimă", "inima", "❤️"), ("pisică", "pisica", "🐱"), ("câine", "caine", "🐶"),
            ("mulțumesc", "multumesc", "🙏"), ("la mulți ani", "la multi ani", "🎂"),
        ] {
            XCTAssertEqual(search(marked).first, emoji, marked)
            XCTAssertEqual(search(plain), search(marked), plain)
        }
        XCTAssertTrue(search("câinele").contains("🐶"), "without its article")
        XCTAssertTrue(search("steag rom").contains("🇷🇴"), "words still being typed")
        XCTAssertEqual(search("heart").first, "❤️", "English beside it")
        XCTAssertEqual(search("zzzq"), [])
        XCTAssertEqual(Set(search("inima")).count, search("inima").count, "each emoji once")
    }

    func testYourEmojiLeadTheOnesAWordNamesAlike() throws {
        let library = try library()
        let hearts = try XCTUnwrap(library.entryByEmoji["💖"])
        XCTAssertEqual(EmojiSuggester.quickSearch("inima", library: library, usage: [hearts: 1]).first, hearts)
    }

    // MARK: - Lookalikes

    func testAWordOfTheOtherLanguageNamesNoEmoji() throws {
        let words = try library().lookalikes
        XCTAssertTrue(words.mutes("cat") { "ro" }, "\"cât\" typed plain")
        XCTAssertFalse(words.mutes("Cat") { "en" })
        XCTAssertTrue(words.mutes("cât") { "en" }, "its mark says Romanian")
        XCTAssertFalse(words.mutes("nor") { "ro" })
        XCTAssertTrue(words.mutes("nor") { "en" })
        XCTAssertTrue(words.mutes("peste") { "ro" }, "over, not a fish")
        XCTAssertFalse(words.mutes("Pește") { "ro" })
        XCTAssertFalse(words.mutes("pizza") { XCTFail("asked for a word with no lookalike"); return "en" })
        XCTAssertEqual(try library("en").lookalikes, EmojiLookalikes(), "the other indexes mute nothing")
    }

    func testAnEndingNeverLeadsToAnotherWord() throws {
        let library = try library()
        func word(_ text: String) -> [String] {
            EmojiSuggester.forWord(EmojiText.fold(text), library: library, limit: 1).map { library.entries[$0].emoji }
        }
        XCTAssertEqual(word("pisicile"), ["🐱"])
        XCTAssertEqual(word("pizzas"), ["🍕"])
        XCTAssertEqual(word("marele"), [], "\"big\", not \"măr\"")
        XCTAssertEqual(word("dealul"), [], "\"hill\", not \"deal\"")
        XCTAssertEqual(word("lifted"), [], "not Romanian's \"lift\"")
        XCTAssertEqual(word("până"), [], "\"until\", not \"pană\"")
    }

    func testAPhraseHasItsOwnEmoji() throws {
        let library = try library()
        func phrase(_ text: String) -> [String] {
            EmojiSuggester.forFinishedPhrase(text, library: library).map { library.entries[$0].emoji }
        }
        XCTAssertEqual(phrase("Crăciun fericit "), ["🎄"])
        XCTAssertEqual(phrase("Și la multi ani "), ["🎂"])
        XCTAssertEqual(phrase("Vine Crăciun. Fericit "), [], "not across sentences")
        XCTAssertEqual(phrase("din nou "), [], "a phrase that is only a keyword")
        XCTAssertEqual(phrase("la multi ani"), [], "still being typed")
    }

    // MARK: - Latest emoji and skin tone

    func testTheEmojiYouJustUsedLeadThenTheMostUsed() {
        var now = Date(timeIntervalSince1970: 1_000_000)
        let store = EmojiUsageStore(defaults: defaults, now: { now })
        for (emoji, times) in [("😂", 9), ("❤️", 6), ("👍", 4), ("🦄", 1), ("🍕", 1)] {
            for _ in 0..<times { store.record(emoji) }
            now += 60
        }
        XCTAssertEqual(store.ranked(limit: 4).map(\.emoji), ["😂", "❤️", "👍", "🍕"])
        XCTAssertEqual(store.ranked(limit: 4, leadingWithLatest: 2).map(\.emoji), ["🍕", "🦄", "😂", "❤️"])
    }

    func testTheToneYouPickedLastIsEveryEmojisUntilYouPickAnother() {
        let store = EmojiUsageStore(defaults: defaults)
        store.setTone(3, for: "👍")
        XCTAssertEqual(store.tone(for: "👋"), 0, "off, a tone stays with its emoji")
        store.isQuick = true
        store.setTone(4, for: "🙏")
        XCTAssertEqual(store.tone(for: "👋"), 4)
        XCTAssertEqual(store.tone(for: "👍"), 3, "its own tone stays")
        store.setTone(0, for: "👍")
        store.setTone(4, for: "🙏")
        let later = EmojiUsageStore(defaults: defaults)
        later.isQuick = true
        XCTAssertEqual(later.tone(for: "👋"), 4)
        XCTAssertEqual(later.tone(for: "👍"), 0, "yellow is a choice too")
        later.clear()
        XCTAssertEqual(later.tone(for: "👋"), 0)
        XCTAssertTrue(EmojiUsageStore(defaults: defaults).isEmpty)
    }

    // MARK: - Strip

    private func romanianView(_ text: String, quick: Bool = true) -> FullKeyboardView {
        let target = FixtureTextTarget(text: text)
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let view = FullKeyboardView(model: KeyboardViewModel(), target: target)
        view.languageOverride = .romanian
        view.quickEmojiEnabled = quick
        view.emojiOverride = true
        let usage = EmojiUsageStore(defaults: defaults)
        view.makeEmojiUsage = { usage }
        view.refreshEmojiKey()
        view.engine.configureForField()
        return view
    }

    func testTheStripOffersOneEmojiForAFinishedRomanianWord() {
        func strip(_ text: String, quick: Bool = true) -> [String] {
            romanianView(text, quick: quick).emojiForFinishedWord().map(\.replacement)
        }
        XCTAssertEqual(strip("Bem o cafea "), ["☕"])
        XCTAssertEqual(strip("La mulți ani "), ["🎂"])
        XCTAssertEqual(strip("am mâncat pește "), ["🐟"])
        XCTAssertEqual(strip("e peste "), [])
        XCTAssertEqual(strip("nu știu cat "), [])
        XCTAssertEqual(strip("nu știu cat ", quick: false), ["🐱", "🐈"], "off, as before")
        XCTAssertEqual(strip("Bem o cafea ", quick: false), [])
    }

    /// The word being typed: its emoji takes an empty slot or the right one, never the centre's,
    /// and never the word's own spelling.
    func testTheTypedWordsEmojiLeavesUsefulWords() {
        let view = romanianView("o pisica")
        let literal = KeyboardSuggestion(displayText: "“pisica”", replacement: "pisica", kind: .keepLiteral)
        let marked = KeyboardSuggestion(displayText: "pisică", replacement: "pisică", kind: .secondary)
        let other = KeyboardSuggestion(displayText: "pisicile", replacement: "pisicile", kind: .secondary)
        let chip = KeyboardSuggestion(displayText: "🐱", replacement: "🐱", kind: .emoji)
        XCTAssertEqual(view.withTypedWordEmoji([literal, marked]), [literal, marked, chip])
        XCTAssertEqual(view.withTypedWordEmoji([literal, marked, other]), [literal, marked, chip])
        XCTAssertNil(view.withTypedWordEmoji([literal, other, marked]), "the word with its marks stays, and so does the centre")
    }

    // MARK: - Setting

    func testQuickEmojiIsOffByDefault() {
        let settings = FullKeyboardSettings(defaults: defaults)
        XCTAssertFalse(settings.quickEmoji)
        XCTAssertFalse(EmojiUsageStore(defaults: defaults).isQuick)
        settings.applyLaunchArguments(["HEX", FullKeyboardSettings.quickEmojiLaunchArgument])
        XCTAssertEqual(defaults.object(forKey: "experiments.quickEmoji") as? Bool, true)
        XCTAssertTrue(EmojiUsageStore(defaults: defaults).isQuick)
    }
}
