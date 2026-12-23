import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Typing statistics: what a day counts, and what the stats card shows.
@MainActor
final class TypingStatsTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var calendar = Calendar(identifier: .gregorian)
    /// Wednesday 23 December 2026, 23:59:40 UTC.
    private var now = Date(timeIntervalSince1970: 1_798_070_380)

    override func setUp() async throws {
        suiteName = "hex.tests.stats.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        calendar.timeZone = TimeZone(identifier: "UTC")!
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func recorder(_ settings: TypingStatsSettings) -> TypingStats {
        TypingStats(settings: settings, now: { [unowned self] in self.now }, calendar: calendar)
    }

    func testPausesDontCountAsTypingAndMidnightStartsANewDay() {
        let settings = TypingStatsSettings(defaults: defaults)
        XCTAssertFalse(settings.isEnabled, "the Lab defaults to OFF")
        let stats = recorder(settings)
        stats.typedKey(startsWord: true)
        now += 0.5
        stats.typedKey(startsWord: false)
        now += 10 // a pause: not typing time (23:59:50.5)
        stats.typedKey(startsWord: false)
        now += 10 // 00:00:00.5, the next day
        stats.typedKey(startsWord: true)
        stats.flush()

        let days = settings.days
        XCTAssertEqual(days["2026-12-23"], TypingStatsDay(words: 1, keys: 3, seconds: 0.5))
        XCTAssertEqual(days["2026-12-24"], TypingStatsDay(words: 1, keys: 1, seconds: 0),
                       "a new day starts its own count")
    }

    func testTheSummaryCountsTheStreakTheWeekAndTheBestSpeed() {
        func day(_ offset: Int) -> String {
            TypingStats.key(for: calendar.date(byAdding: .day, value: -offset, to: now)!, calendar: calendar)
        }
        var days: [String: TypingStatsDay] = [
            day(1): TypingStatsDay(words: 100, keys: 600, seconds: 120), // 50 wpm
            day(2): TypingStatsDay(words: 40, keys: 200, seconds: 20), // too little time for a speed
            day(3): TypingStatsDay(words: 70, keys: 400, seconds: 60), // 70 wpm
            day(5): TypingStatsDay(words: 900, keys: 5000, seconds: 600), // 90 wpm, before the gap
        ]
        var summary = TypingStatsSummary(days: days, now: now, calendar: calendar)
        XCTAssertEqual(summary.today, TypingStatsDay())
        XCTAssertEqual(summary.streak, 3, "nothing yet today keeps yesterday's streak; day 4's gap ends it")
        XCTAssertEqual(summary.bestWordsPerMinute, 90)
        XCTAssertEqual(summary.week, [0, 900, 0, 70, 40, 100, 0], "oldest first, ending today")
        XCTAssertNil(days[day(2)]?.wordsPerMinute)

        days[day(0)] = TypingStatsDay(words: 1, keys: 1, seconds: 0)
        summary = TypingStatsSummary(days: days, now: now, calendar: calendar)
        XCTAssertEqual(summary.streak, 4)
    }

    func testOnlyTheLastNinetyDaysAreKept() {
        let settings = TypingStatsSettings(defaults: defaults)
        var days: [String: TypingStatsDay] = [:]
        for offset in 1...95 {
            let date = calendar.date(byAdding: .day, value: -offset, to: now)!
            days[TypingStats.key(for: date, calendar: calendar)] = TypingStatsDay(words: 1, keys: 1, seconds: 0)
        }
        settings.days = days
        let stats = recorder(settings)
        stats.typedKey(startsWord: true)
        stats.flush()
        let kept = settings.days.keys.sorted()
        XCTAssertEqual(kept.count, TypingStats.keptDays)
        XCTAssertEqual(kept.last, "2026-12-23")
        settings.reset()
        XCTAssertTrue(settings.days.isEmpty)
    }

    func testTheKeysCountWordsAsTheyStartAndNothingInAPasswordField() throws {
        let settings = TypingStatsSettings(defaults: defaults)
        let target = FixtureTextTarget()
        target.autocapitalizationType = .none
        let engine = FullKeyboardEngine(
            suggestionExecution: .immediate, target: target,
            autocorrect: AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        )
        engine.width = 393
        engine.configureForField()
        engine.typingStats = recorder(settings)

        func tap(_ kind: KeyKind) {
            let key = engine.layout.key(kind)!
            let at = CGPoint(x: key.frame.midX, y: key.frame.midY)
            engine.touchBegan(id: 1, at: at)
            engine.touchEnded(id: 1, at: at)
            now += 0.2
        }
        func type(_ text: String) {
            for ch in text { tap(ch == " " ? .space : .character(String(ch))) }
        }

        type("hi there ok")
        engine.typingStats?.flush()
        XCTAssertEqual(target.text.lowercased().filter(\.isLetter), "hithereok")
        let today = try XCTUnwrap(settings.days["2026-12-23"])
        XCTAssertEqual(today.words, 3)
        XCTAssertEqual(today.keys, 11)

        target.isSecureTextEntry = true
        engine.configureForField()
        type("secret")
        engine.typingStats?.flush()
        XCTAssertEqual(settings.days["2026-12-23"]?.keys, 11, "a password field counts nothing")
    }

    /// A swipe and a picked next word are words of their own; a picked completion finishes the
    /// word its letters already counted.
    func testSwipesAndPickedPredictionsCountOnceEach() throws {
        let settings = TypingStatsSettings(defaults: defaults)
        let target = FixtureTextTarget()
        target.autocapitalizationType = .none
        let engine = FullKeyboardEngine(
            suggestionExecution: .immediate, target: target,
            autocorrect: AutocorrectEngine(learnedWords: LearnedWordsStore(defaults: defaults))
        )
        engine.width = 393
        engine.letterOdds = try XCTUnwrap(TypingDecoderModel.bundled("en"))
        engine.configureForField()
        engine.typingStats = recorder(settings)
        func type(_ text: String) {
            for ch in text {
                let key = engine.layout.key(ch == " " ? .space : .character(String(ch)))!
                let at = CGPoint(x: key.frame.midX, y: key.frame.midY)
                engine.touchBegan(id: 1, at: at)
                engine.touchEnded(id: 1, at: at)
                now += 0.2
            }
        }
        func words() -> Int {
            engine.typingStats?.flush()
            return settings.days["2026-12-23"]?.words ?? 0
        }

        type("thank ")
        XCTAssertEqual(words(), 1)
        let you = try XCTUnwrap(engine.suggestions.first { $0.replacement == "you" && $0.kind == .nextWord })
        engine.acceptSuggestion(you)
        XCTAssertEqual(target.text.lowercased(), "thank you ")
        XCTAssertEqual(words(), 2, "a picked next word")

        type("ver")
        XCTAssertEqual(words(), 3)
        let completion = try XCTUnwrap(engine.suggestions.first { $0.kind != .nextWord && $0.replacement.hasPrefix("ver") && $0.replacement != "ver" })
        engine.acceptSuggestion(completion)
        XCTAssertEqual(words(), 3, "a completion finishes the word its letters counted")

        let t = try XCTUnwrap(engine.layout.key(.character("t")))
        engine.touchBegan(id: 93, at: CGPoint(x: t.frame.midX, y: t.frame.midY))
        engine.beginSwipe(touchID: 93)
        engine.endSwipe(typing: ["two"], points: 12, decodeTime: 0.001)
        XCTAssertTrue(target.text.hasSuffix("two"), target.text)
        XCTAssertEqual(words(), 4, "a swipe")
    }
}
