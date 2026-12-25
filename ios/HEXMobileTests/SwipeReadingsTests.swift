import CoreGraphics
import XCTest
@testable import HEX

/// `SwipeReadings`: two languages' readings of one stroke weighed alike, and Romanian's readings
/// spelled as Romanian is written.
@MainActor
final class SwipeReadingsTests: XCTestCase {
    private func candidate(
        _ text: String, geo: Double, lm: Double, weight: Double = 1, own: Bool = false
    ) -> SwipeDecoder.Candidate {
        SwipeDecoder.Candidate(text: text, cost: geo + weight * lm, geo: geo, lm: lm, lmWeight: weight, isOwnWord: own)
    }

    /// A list as `build-romanian-diacritics.py` writes one: each plain word's spellings with
    /// their counts, then the words before that choose one.
    private func spellings(_ lines: [String]) throws -> HexWordList {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("swipe-readings-\(UUID().uuidString).diacritics")
        try (lines.sorted().joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return try XCTUnwrap(HexWordList(url: url))
    }

    /// English's decoder knows the word before and weighs its language cost 1.45; Romanian's
    /// doesn't and weighs its own 1. Mixed, both are weighed 1.45: the word before that said
    /// "English" must not make Romanian's reading the cheaper one.
    func testBothLanguagesCostsAreWeighedAlike() {
        let own = [candidate("tell", geo: 2, lm: 8, weight: 1.45)]
        let partner = [candidate("tel", geo: 2, lm: 9, weight: 1)]
        let mixed = SwipeReadings.mixed(own: own, partner: partner, partnerShare: 0.1, limit: 8)
        XCTAssertEqual(mixed.map(\.text), ["tell", "tel"])
        XCTAssertEqual(mixed.map(\.lmWeight), [1.45, 1.45])
        XCTAssertEqual(mixed[0].cost, 2 + 1.45 * (8 - log(0.9)), accuracy: 1e-9)
        XCTAssertEqual(mixed[1].cost, 2 + 1.45 * (9 - log(0.1)), accuracy: 1e-9)
        // Each at its own decoder's weight, the Romanian word came first: 13.30 against 13.75.
        XCTAssertLessThan(2 + 1 * (9 - log(0.1)), 2 + 1.45 * (8 - log(0.9)))
        // Romanian's decoder knowing the word before, and English's not, is weighed the same way.
        let after = SwipeReadings.mixed(
            own: [candidate("care", geo: 2, lm: 9, weight: 1)],
            partner: [candidate("care", geo: 2, lm: 4, weight: 1.45), candidate("cară", geo: 2, lm: 8, weight: 1.45)],
            partnerShare: 0.64, limit: 8
        )
        XCTAssertEqual(after.map(\.lmWeight), [1.45, 1.45])
        XCTAssertEqual(after[0].cost, 2 + 1.45 * -log(0.36 * exp(-9) + 0.64 * exp(-4)), accuracy: 1e-9)
    }

    /// Readings that are spellings of one plain word keep their odds together and share them as
    /// Romanian written with its diacritics does; the model's own count of the plain spelling
    /// (text typed without them) no longer chooses.
    func testRomanianSpellingsShareTheirOdds() throws {
        let list = try spellings(["sa\tsă 90 sa 10"])
        let read = [candidate("sa", geo: 2, lm: 5.25), candidate("să", geo: 2, lm: 5.75), candidate("sat", geo: 3, lm: 7)]
        let spelled = SwipeReadings.respelled(read, previous: nil, in: list)
        XCTAssertEqual(spelled.map(\.text), ["să", "sa", "sat"])
        let odds = exp(-5.25) + exp(-5.75)
        XCTAssertEqual(exp(-spelled[0].lm) + exp(-spelled[1].lm), odds, accuracy: 1e-12, "the family's odds are kept")
        XCTAssertEqual(spelled[0].lm, -log(odds * 90.5 / 101), accuracy: 1e-9)
        XCTAssertEqual(spelled[1].lm, -log(odds * 10.5 / 101), accuracy: 1e-9)
        XCTAssertEqual(spelled[0].cost, 2 + spelled[0].lm, accuracy: 1e-9)
        XCTAssertEqual(spelled[2], read[2], "a word the list doesn't count is left")
    }

    /// The word before chooses between spellings where the list saw it choose ("cred că",
    /// "ca" otherwise), and the family takes the cheapest of its costs besides the language
    /// part: one gesture, whatever the decoder charged a pair of words its counts lack.
    func testTheWordBeforeChoosesASpelling() throws {
        let list = try spellings(["ca\tca 60 că 40|<cred 1 50 0 2"])
        var ca = candidate("ca", geo: 2, lm: 5, weight: 1.45)
        var ce = candidate("că", geo: 2, lm: 6, weight: 1.45)
        XCTAssertEqual(SwipeReadings.respelled([ca, ce], previous: nil, in: list).map(\.text), ["ca", "că"])
        XCTAssertEqual(SwipeReadings.respelled([ca, ce], previous: "Cred", in: list).map(\.text), ["că", "ca"])
        ca.cost += 0.5
        ce.cost += 2
        let spelled = SwipeReadings.respelled([ca, ce], previous: "cred", in: list)
        XCTAssertEqual(spelled.map(\.text), ["că", "ca"])
        XCTAssertEqual(spelled[0].cost - 1.45 * spelled[0].lm, 2.5, accuracy: 1e-9)
        XCTAssertEqual(spelled[1].cost - 1.45 * spelled[1].lm, 2.5, accuracy: 1e-9)
    }

    /// One of your own words keeps its cost, and so does a reading whose other spellings the
    /// swipe didn't read: there is nothing to share its odds with.
    func testYourOwnWordAndASpellingAloneAreLeft() throws {
        let list = try spellings(["sa\tsă 90 sa 10"])
        let mine = [candidate("Sa", geo: 2, lm: 11.9, own: true), candidate("să", geo: 2, lm: 5.75)]
        XCTAssertEqual(SwipeReadings.respelled(mine, previous: nil, in: list), mine)
        let alone = [candidate("sa", geo: 2, lm: 5.25), candidate("da", geo: 2.5, lm: 5)]
        XCTAssertEqual(SwipeReadings.respelled(alone, previous: nil, in: list), alone)
    }

    private func decoders() throws -> (en: SwipeDecoder, ro: SwipeDecoder, keys: TypingDecoder.Keys) {
        let en = SwipeDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("en")))
        let ro = SwipeDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("ro")))
        let keys = try XCTUnwrap(TypingDecoder.Keys(layout: KeyboardLayout(width: 390, language: .english)))
        return (en, ro, keys)
    }

    /// The bundled Romanian model and list: a word swiped over its base letters goes in as
    /// Romanian writes it, where the model alone reads the spelling without diacritics, and
    /// the plain spelling stays among the readings for the strip.
    func testRomanianSwipesAreSpelledAsRomanianIsWritten() throws {
        let (_, ro, keys) = try decoders()
        let list = try XCTUnwrap(RomanianDiacritics.bundled)
        func read(_ word: String, after previous: String?) -> [String] {
            ro.readings(
                SwipePath.through(word, keys: keys), keys: keys, previous: previous,
                startsSentence: previous == nil, limit: 4, spellings: list
            ).map(\.text)
        }
        func modelAlone(_ word: String, after previous: String?) -> String? {
            ro.decode(SwipePath.through(word, keys: keys), keys: keys, previous: previous, startsSentence: previous == nil, limit: 4).first?.text
        }
        for (word, previous) in [("în", "este"), ("să", "trebuie"), ("două", "are"), ("există", nil), ("tău", "corpul")] as [(String, String?)] {
            let readings = read(word, after: previous)
            let plain = RomanianDiacritics.fold(word)
            XCTAssertEqual(readings.first, word, "\(previous ?? "") \(word)")
            XCTAssertTrue(readings.contains(plain), "\(plain) stays for the strip")
            XCTAssertEqual(modelAlone(word, after: previous), plain, "the model alone reads \(plain)")
        }
        // A word Romanian writes without them keeps none, and one with no list changes nothing.
        XCTAssertEqual(read("casa", after: "la").first, "casa")
        XCTAssertEqual(read("sunt", after: nil).first, "sunt")
        let english = SwipeDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("en")))
        let path = SwipePath.through("in", keys: keys)
        XCTAssertEqual(
            english.readings(path, keys: keys, limit: 4, spellings: list), english.decode(path, keys: keys, limit: 4),
            "only Romanian's readings are respelled"
        )
        XCTAssertEqual(ro.readings(path, keys: keys, limit: 4, spellings: nil), ro.decode(path, keys: keys, limit: 4))
    }

    /// English's keys with Romanian beside them, both bundled models: after English words an
    /// English word stays English though a Romanian word runs over the same keys, and after
    /// Romanian words a Romanian word goes in with its diacritics.
    func testEnglishAndRomanianAfterTheWordsBefore() throws {
        let (en, ro, keys) = try decoders()
        let list = try XCTUnwrap(RomanianDiacritics.bundled)
        func read(_ word: String, after previous: String, share: Double) -> String? {
            let path = SwipePath.through(word, keys: keys)
            return SwipeReadings.mixed(
                own: en.readings(path, keys: keys, previous: previous, limit: 8, spellings: list),
                partner: ro.readings(path, keys: keys, previous: previous, limit: 8, spellings: list),
                partnerShare: share, limit: 8
            ).first?.text
        }
        // After three English words the second language's share is 0.1 (`partnerShare(lean: -3)`).
        XCTAssertEqual(read("tell", after: "don't", share: 0.1), "tell")
        XCTAssertEqual(read("still", after: "they're", share: 0.1), "still")
        XCTAssertEqual(read("innocent", after: "they're", share: 0.1), "innocent")
        XCTAssertEqual(read("in", after: "doing", share: 0.1), "in")
        // After two Romanian ones it is 0.64.
        XCTAssertEqual(read("în", after: "deja", share: 0.64), "în")
        XCTAssertEqual(read("să", after: "trebuie", share: 0.64), "să")
        XCTAssertEqual(read("mulțumesc", after: "foarte", share: 0.64), "mulțumesc")
        // A word of the other language stays reachable either way.
        XCTAssertEqual(read("keyboard", after: "această", share: 0.64), "keyboard")
        XCTAssertEqual(read("mulțumesc", after: "okay", share: 0.1), "mulțumesc")
    }
}
