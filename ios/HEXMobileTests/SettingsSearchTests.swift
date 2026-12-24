import XCTest
@testable import HEX

@MainActor
final class SettingsSearchTests: XCTestCase {
    private func titles(_ query: String) -> [String] { SettingsSearch.results(for: query).map(\.title) }

    func testFindsSettingsByTitleDescriptionAndOtherWordsBestFirst() {
        XCTAssertEqual(titles("autoc").first, "Autocorrect", "a title that starts with it, before others that hold it")
        XCTAssertTrue(titles("autoc").contains("Spatial autocorrect"))
        XCTAssertEqual(titles("  NUMBER row height ").first, "Number row height")
        XCTAssertEqual(titles("row number").first, "Number row", "the words in any order")
        XCTAssertTrue(titles("vibration").contains("Haptics"), "another word for it")
        XCTAssertTrue(titles("typos").contains("Autocorrect"), "its description")
        XCTAssertTrue(titles("parakeet").contains("Speech model"))
        XCTAssertTrue(titles("émoji").contains("Emoji key"), "accents don't matter")
        XCTAssertEqual(titles("emoji zebra"), [], "every word has to match")
        XCTAssertFalse(titles("tap").contains("Style"))
        XCTAssertEqual(titles("  "), [])
    }

    func testAHiddenRowOpensAtTheRowThatShowsIt() throws {
        func item(_ title: String, shown: Bool, under: String?) -> SettingsSearch.Item {
            SettingsSearch.Item(page: .haptics, title: title, under: under, isShown: { shown })
        }
        XCTAssertEqual(item("Child", shown: true, under: "Haptics").target, "Child")
        XCTAssertEqual(item("Child", shown: false, under: "Haptics").target, "Haptics")
        for item in SettingsSearch.items where item.under != nil {
            XCTAssertTrue(
                SettingsSearch.items.contains { $0.page == item.page && $0.title == item.under },
                "\(item.title) is under a row that isn't in the index"
            )
        }
        XCTAssertEqual(Set(SettingsSearch.items.map(\.id)).count, SettingsSearch.items.count, "each row once")
    }

    /// Every row of the settings pages can be found, and nothing that isn't there can.
    func testTheIndexAndTheSettingsPagesHaveTheSameRows() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("HEXMobile")
        let settings = app.appendingPathComponent("Settings")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: settings.path), "no source here")
        var files = try FileManager.default.contentsOfDirectory(at: settings, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && !$0.lastPathComponent.hasPrefix("SettingsSearch") }
        files += ["LanguageSettingsRows", "TranslateDictationRow", "CustomVocabularyEditor", "HexWords/HexWordsSettings"]
            .map { app.appendingPathComponent("\($0).swift") }
        let source = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")

        let row = try Regex(
            #"(?:Settings(?:ToggleRow|RowLabel|AdaptiveRow)\(\s*title: |settingsSearchTarget\(|keyboardLab\(\s*|[^a-zA-Z]row\(\s*)String\(localized: "([^"]+)"\)"#,
            as: (Substring, Substring).self
        )
        // Rows of this iPhone's kind only, and those of a page inside a page.
        let elsewhere: Set = [
            "Key flicks", "Join the keyboard when unfolded", "Undo last import",
            "Include fixes Hex learned", "Open a words file…", "Preset",
            // An adaptive rule's editor.
            "Rule on",
            // The theme editor.
            "Name", "Keys", "Return key", "Labels",
        ]
        let indexed = Set(SettingsSearch.items.map(\.title))
        let rows = source.matches(of: row).map { String($0.output.1) }
        XCTAssertGreaterThan(rows.count, 60)
        for title in rows where !elsewhere.contains(title) {
            XCTAssertTrue(indexed.contains(title), "Settings search can't find \(title)")
        }
        for title in indexed {
            XCTAssertTrue(rows.contains(title), "Settings search finds \(title), which no page has")
        }
    }
}
