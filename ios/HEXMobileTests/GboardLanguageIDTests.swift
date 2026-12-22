import Foundation
import XCTest
@testable import HEX

final class GboardLanguageIDTests: XCTestCase {
    func testSentenceResetAndProjection() {
        for separator in [". ", "! ", "? ", "\n", "\r\n"] {
            XCTAssertEqual(GboardLanguageIDCache.sentence(in: "English" + separator + "Română "), "Română")
        }
        XCTAssertEqual(GboardLanguageIDCache.sentence(in: "English. "), "")
        XCTAssertEqual(GboardLanguageID.project("<EOS>").count, 256)
        XCTAssertTrue(Set(GboardLanguageID.project("ă")).isSubset(of: [0, 127, 255]))
        XCTAssertNotEqual(GboardLanguageID.project("ă"), GboardLanguageID.project("a"))
    }

    func testRejectsMissingOrInvalidConstants() {
        XCTAssertNil(GboardLanguageID(data: Data()))
        XCTAssertNil(GboardLanguageID(data: Data(repeating: 0, count: 219_432)))
        let badQuantization = Data("GLI1".utf8) + Data(repeating: 0, count: 219_428)
        XCTAssertNil(GboardLanguageID(data: badQuantization))
    }

    func testPrivateModelLanguageOdds() throws {
        guard let path = ProcessInfo.processInfo.environment["HEX_GBOARD_LANGID_FILE"] else {
            throw XCTSkip("Set HEX_GBOARD_LANGID_FILE to run the private Gboard language-ID fixture")
        }
        let model = try XCTUnwrap(GboardLanguageID(data: Data(contentsOf: URL(fileURLWithPath: path))))
        XCTAssertNil(model.odds(for: "  "))
        XCTAssertGreaterThan(try XCTUnwrap(model.odds(for: "Good morning, how are you doing today?")).english, 0.9)
        XCTAssertGreaterThan(try XCTUnwrap(model.odds(for: "Bună dimineața, ce mai faci astăzi?")).romanian, 0.9)
        let other = try XCTUnwrap(model.odds(for: "Das ist ein schönes Haus"))
        XCTAssertLessThan(abs(other.romanianPreference), 0.05)
    }
}
