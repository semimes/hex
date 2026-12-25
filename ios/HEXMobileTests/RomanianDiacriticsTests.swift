import XCTest
@testable import HEX

/// `RomanianDiacritics` on lists written here: how a sentence's start and end, and the words that
/// choose between a form in "a" and one in "ă", decide a spelling (`ro.diacritics`'s "-a" lines).
@MainActor
final class RomanianDiacriticsTests: XCTestCase {
    private func write(_ lines: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ro-\(UUID().uuidString).diacritics")
        try lines.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func choice(_ plain: String, _ previous: String?, _ next: String?, in list: HexWordList) -> String {
        RomanianDiacritics.choice(for: plain, current: plain, previous: previous, next: next, in: list) ?? plain
    }

    /// A word seen too rarely after "o" to have a count of its own there takes the forms': after
    /// "o" they end in "ă", before "mea" in "a". Its own count, where it has one, still decides.
    func testWordsOfOneFormShareTheirContexts() throws {
        let url = try write("""
        -a\t5000 5000
        -a<o\t20 980
        -a>mea\t900 100
        ca\tcă 800 ca 200|<cred 0 90 1 1
        dacia\tdacia 50 daciă 1
        seringa\tseringa 6 seringă 4
        vata\tvată 80 vata 20|<o 1 30 0 1

        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let list = try XCTUnwrap(HexWordList(url: url))
        XCTAssertEqual(choice("seringa", nil, nil, in: list), "seringa")
        XCTAssertEqual(choice("seringa", "o", nil, in: list), "seringă")
        XCTAssertEqual(choice("seringa", "cu", "mea", in: list), "seringa")
        XCTAssertEqual(choice("vata", nil, nil, in: list), "vată")
        XCTAssertEqual(choice("vata", nil, "mea", in: list), "vata")
        XCTAssertEqual(choice("vata", "o", nil, in: list), "vata", "its own thirty sightings after \"o\" outweigh the forms'")
        // Words of two letters, and a pair whose rarer form is a slip, aren't forms.
        XCTAssertEqual(choice("ca", "o", nil, in: list), "că")
        XCTAssertEqual(choice("dacia", "o", nil, in: list), "dacia")
        XCTAssertEqual(RomanianDiacritics.endings(of: [("școala", 60), ("școală", 40), ("scoala", 1)]).map { $0 ?? -1 }, [0, 1, -1])
        XCTAssertEqual(RomanianDiacritics.endings(of: [("că", 800), ("ca", 200)]).map { $0 ?? -1 }, [-1, -1])
    }

    /// A sentence's first word is chosen as one ("Școala este" far oftener than "Școală este"),
    /// and its last before the sentence's end ("la școală.").
    func testASentencesStartAndEndChoose() throws {
        let url = try write("""
        -a\t5000 5000
        -a<^\t750 250
        -a>$\t200 800
        fata\tfață 450 fata 350 fața 200|<^ 1 40 0 2 2 6
        scoala\tșcoală 55 școala 45

        """)
        defer { try? FileManager.default.removeItem(at: url) }
        let list = try XCTUnwrap(HexWordList(url: url))
        XCTAssertEqual(choice("scoala", nil, nil, in: list), "școală")
        XCTAssertEqual(choice("scoala", RomanianDiacritics.sentenceStart, nil, in: list), "școala")
        XCTAssertEqual(choice("scoala", "la", RomanianDiacritics.sentenceEnd, in: list), "școală")
        XCTAssertEqual(choice("fata", nil, nil, in: list), "fata", "\"față\" is likelier, but not by enough to change the word typed")
        XCTAssertEqual(choice("fata", RomanianDiacritics.sentenceStart, nil, in: list), "fata")
        XCTAssertTrue(RomanianDiacritics.endsSentence("."))
        XCTAssertTrue(RomanianDiacritics.endsSentence("?"))
        XCTAssertFalse(RomanianDiacritics.endsSentence(","))
        XCTAssertFalse(RomanianDiacritics.endsSentence(" "))
    }
}
