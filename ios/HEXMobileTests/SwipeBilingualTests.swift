import CoreGraphics
import XCTest
@testable import HEX

/// Bilingual swipe (`SwipeTyping+Bilingual`, `SwipeReadings`): one stroke read by both languages' decoders and
/// their readings mixed, as Gboard's multilingual mode mixes its languages' models.
@MainActor
final class SwipeBilingualTests: XCTestCase {
    private func candidate(_ text: String, geo: Double, lm: Double, weight: Double = 1) -> SwipeDecoder.Candidate {
        SwipeDecoder.Candidate(text: text, cost: geo + weight * lm, geo: geo, lm: lm, lmWeight: weight)
    }

    /// With nothing before, the second language takes a little under half; each word before
    /// that only one language knows moves it, never all the way.
    func testTheSecondLanguagesShareFollowsTheWordsBefore() {
        XCTAssertEqual(SwipeReadings.partnerShare(lean: 0), 0.4, accuracy: 1e-9)
        XCTAssertEqual(SwipeReadings.partnerShare(lean: 2), 0.64, accuracy: 1e-9)
        XCTAssertEqual(SwipeReadings.partnerShare(lean: 4), 0.88, accuracy: 1e-9)
        XCTAssertEqual(SwipeReadings.partnerShare(lean: 9), 0.9, accuracy: 1e-9, "never all of it")
        XCTAssertEqual(SwipeReadings.partnerShare(lean: -4), 0.1, accuracy: 1e-9, "never none of it")
    }

    /// A word only one language reads takes that language's share; a word both read takes the
    /// mixture of both probabilities and the cheaper gesture.
    func testReadingsMixByLanguageShare() {
        let own = [candidate("care", geo: 2, lm: 8), candidate("cafe", geo: 3, lm: 9)]
        let partner = [candidate("care", geo: 2.5, lm: 5), candidate("cară", geo: 2, lm: 7)]
        let mixed = SwipeReadings.mixed(own: own, partner: partner, partnerShare: 0.4, limit: 8)
        XCTAssertEqual(mixed.map(\.text), ["care", "cară", "cafe"])
        let care = mixed[0]
        XCTAssertEqual(care.geo, 2, "the cheaper gesture")
        XCTAssertEqual(care.lm, -log(0.6 * exp(-8) + 0.4 * exp(-5)), accuracy: 1e-9)
        XCTAssertEqual(mixed[1].lm, 7 - log(0.4), accuracy: 1e-9)
        XCTAssertEqual(mixed[2].lm, 9 - log(0.6), accuracy: 1e-9)
        XCTAssertEqual(SwipeReadings.mixed(own: own, partner: partner, partnerShare: 0.4, limit: 1).map(\.text), ["care"])
        XCTAssertEqual(SwipeReadings.mixed(own: own, partner: [], partnerShare: 0.4, limit: 8), own, "no second language: unchanged")
        XCTAssertEqual(SwipeReadings.mixed(own: own, partner: partner, partnerShare: 0, limit: 8), own)
    }

    /// The bundled English and Romanian models on English's keys: a Romanian word swiped on
    /// its base letters reads in Romanian with its marks, and an English word stays English.
    func testEnglishAndRomanianSwipeOnOneKeyboard() throws {
        let en = SwipeDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("en")))
        let ro = SwipeDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("ro")))
        let keys = try XCTUnwrap(TypingDecoder.Keys(layout: KeyboardLayout(width: 390, language: .english)))
        func read(_ word: String, share: Double) -> [String] {
            let path = SwipePath.through(word, keys: keys)
            return SwipeReadings.mixed(
                own: en.decode(path, keys: keys, limit: 8), partner: ro.decode(path, keys: keys, limit: 8),
                partnerShare: share, limit: 8
            ).map(\.text)
        }
        XCTAssertEqual(read("multumesc", share: 0.4).first, "mulțumesc")
        XCTAssertEqual(read("keyboard", share: 0.4).first, "keyboard")
        XCTAssertEqual(read("people", share: 0.4).first, "people")
        XCTAssertEqual(read("people", share: 0.88).first, "people", "a word only English has, even mid-Romanian")
    }
}
