import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Text editing: Sidekick's Editing panel moves the cursor and selects through
/// what an app shares with a keyboard, which is little and late.
@MainActor
final class TextEditingTests: XCTestCase {
    // MARK: - Moves

    func testArrowsGoOverEmojiAndLineBreaksInOneStep() async {
        for inSafari in [false, true] {
            let field = SharedField("ab👍🏽\n|cd", countsCharacters: inSafari)
            let cursor = makeCursor(field)
            await cursor.run(.left)
            XCTAssertEqual(field.shown, "ab👍🏽|\ncd", "Safari: \(inSafari)")
            await cursor.run(.left)
            XCTAssertEqual(field.shown, "ab|👍🏽\ncd", "Safari: \(inSafari)")
            await cursor.run(.left)
            XCTAssertEqual(field.shown, "a|b👍🏽\ncd", "Safari: \(inSafari)")
            for _ in 0..<3 { await cursor.run(.right) }
            XCTAssertEqual(field.shown, "ab👍🏽\n|cd", "Safari: \(inSafari)")
        }
    }

    func testWordJumpsStopAtWordsAndLineEdges() async {
        let field = SharedField("One don't, (three)\nfour|")
        let cursor = makeCursor(field)
        var stops: [String] = []
        for _ in 0..<5 {
            await cursor.run(.wordLeft)
            stops.append(field.shown)
        }
        XCTAssertEqual(stops, [
            "One don't, (three)\n|four",
            "One don't, (three)|\nfour",
            "One don't, (|three)\nfour",
            "One |don't, (three)\nfour",
            "|One don't, (three)\nfour",
        ])
        await cursor.run(.wordRight)
        await cursor.run(.wordRight)
        XCTAssertEqual(field.shown, "One don't|, (three)\nfour")
    }

    func testStartAndEndGoPastWhatTheAppShares() async {
        let text = "First one. Second 🇷🇴 one!\n\n\nA line. And more?\nLast"
        for inSafari in [false, true] {
            let field = SharedField("First one. Second 🇷🇴 o|ne!\n\n\nA line. And more?\nLast", countsCharacters: inSafari)
            let cursor = makeCursor(field)
            await cursor.run(.end)
            XCTAssertEqual(field.shown, text + "|", "Safari: \(inSafari)")
            await cursor.run(.start)
            XCTAssertEqual(field.shown, "|" + text, "Safari: \(inSafari)")
        }
    }

    func testUpAndDownKeepTheirPlaceAlongALine() async {
        // Digits are all as wide as each other.
        let field = SharedField("0000000\n11\n2222|22\n33333")
        let cursor = makeCursor(field)
        await cursor.run(.up)
        XCTAssertEqual(field.shown, "0000000\n11|\n222222\n33333")
        await cursor.run(.up)
        XCTAssertEqual(field.shown, "0000|000\n11\n222222\n33333")
        await cursor.run(.up)
        XCTAssertEqual(field.shown, "|0000000\n11\n222222\n33333", "the first line goes to the start")
        await cursor.run(.right)
        for _ in 0..<3 { await cursor.run(.down) }
        XCTAssertEqual(field.shown, "0000000\n11\n222222\n3|3333")
        await cursor.run(.down)
        XCTAssertEqual(field.shown, "0000000\n11\n222222\n33333|", "the last line goes to the end")
    }

    func testAnotherTapStopsAJumpToTheEnd() async {
        let field = SharedField("|" + String(repeating: "A line.\n", count: 200))
        let cursor = makeCursor(field)
        cursor.enqueue { await cursor.run(.end) }
        try? await Task.sleep(for: .milliseconds(60))
        XCTAssertFalse(cursor.isIdle)
        cursor.stop()
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(cursor.isIdle)
        XCTAssertFalse(field.shown.hasSuffix("|"))
    }

    // MARK: - Select

    func testSelectPicksEitherWayAcrossLines() async {
        let field = SharedField("One two.\nThree| four")
        let cursor = makeCursor(field)
        cursor.setSelecting(true)
        XCTAssertNil(cursor.selection)
        await cursor.run(.wordRight)
        XCTAssertEqual(cursor.selection, " four")
        await cursor.run(.wordLeft)
        await cursor.run(.wordLeft)
        XCTAssertEqual(cursor.selection, "Three", "back over where it began")
        await cursor.run(.left)
        await cursor.run(.wordLeft)
        XCTAssertEqual(cursor.selection, "two.\nThree")
        let taken = await cursor.finishRange()
        XCTAssertEqual(taken, "two.\nThree")
        XCTAssertEqual(field.shown, "One two.\nThree| four", "ready to delete back over it")
        XCTAssertNil(cursor.range)
    }

    func testSelectLetsGoOfTextThatChanged() async {
        let field = SharedField("One two| three")
        let cursor = makeCursor(field)
        cursor.setSelecting(true)
        await cursor.run(.wordLeft)
        XCTAssertEqual(cursor.selection, "two")
        field.replace(with: "Something |else")
        XCTAssertNil(cursor.selection)
        let taken = await cursor.finishRange()
        XCTAssertNil(taken, "nothing to delete")
        XCTAssertEqual(field.shown, "Something |else")
    }

    /// Apps share nothing before a line's start, so one looks like another from there: a tap on
    /// another line can't leave Cut deleting what's before it.
    func testSelectLetsGoWhenTheAppsCursorMovesToALikePlace() async {
        let field = SharedField("|Two\nThree\nFour")
        let cursor = makeCursor(field)
        cursor.setSelecting(true)
        await cursor.run(.wordRight)
        await cursor.run(.right)
        XCTAssertEqual(cursor.selection, "Two\n")
        field.replace(with: "Two\nThree\n|Four")
        XCTAssertNil(cursor.selection)
        await cursor.run(.right)
        XCTAssertEqual(cursor.selection, "F", "it starts over from there")
    }

    /// iOS joins the first and the last sentence of a longer selection and drops what's between.
    func testASelectionThatMayMissItsMiddleIsNotTaken() {
        for whole in ["word", "One sentence, with 3.5 and hex.app.", "A line\n", "Really?! "] {
            XCTAssertTrue(EditingText.isWhole(selection: whole), whole)
        }
        for part in ["First one. Last one.", "aaaa\ndddd", "Yes! No", "一。二"] {
            XCTAssertFalse(EditingText.isWhole(selection: part), part)
        }
    }

    // MARK: - Undo and Redo

    func testRedoPutsBackWhatUndoTookOnlyWhereItWas() throws {
        var stack = KeyboardUndoStack()
        stack.start("Hi ", raw: nil)
        stack.inserted("there", after: "Hi ")
        XCTAssertNil(stack.nextRedo(before: "Hi there"))
        stack.tookBack(leaving: "Hi ")
        XCTAssertEqual(stack.nextRedo(before: "Hi ")?.inserted, "there")
        XCTAssertNil(stack.nextRedo(before: "H"), "the cursor moved")
        stack.putBack(leaving: "Hi there")
        XCTAssertEqual(stack.next(before: "Hi there")?.inserted, "there", "and it can be undone again")
        stack.tookBack(leaving: "Hi ")
        stack.edited("Hi y", raw: nil)
        XCTAssertNil(stack.nextRedo(before: "Hi "), "typing ends it")
    }

    func testUndoOfACutBringsAllOfItBackWhereItWas() throws {
        var stack = KeyboardUndoStack()
        let cut = "Two sentences. More than an app shares."
        stack.start("shares.", raw: nil)
        stack.tookOut(cut, leaving: "")
        XCTAssertEqual(stack.next(before: "")?.removed, cut)
        XCTAssertNil(stack.next(before: "elsewhere"))
    }

    // MARK: - The panel

    func testThePanelIsASwitchOfItsOwn() throws {
        let suite = "hex.tests.editing.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SidekickSettings(defaults: defaults)
        XCTAssertFalse(settings.visible(scripts: []).contains { $0.id == .editing }, "off by default")
        settings.setOrder([.settings, .dictation, .clipboard, .macros])
        settings.textEditing = true
        XCTAssertEqual(settings.visible(scripts: []).map(\.id), [.settings, .dictation, .clipboard, .editing, .macros])
        settings.hidden = [.editing]
        XCTAssertFalse(settings.visible(scripts: []).contains { $0.id == .editing })
    }

    func testCutIsDimmedWithNothingToTakeAndGoneWithoutFullAccess() throws {
        let field = SharedField("One two|")
        let model = KeyboardViewModel()
        model.hasFullAccess = true
        let view = FullKeyboardView(model: model, target: field)
        func cell(_ title: String) -> SidekickCell? {
            let content = view.editingContent()
            return (content.rows.flatMap { $0 } + content.footer).first { $0.title == title }
        }
        XCTAssertEqual(cell("Cut")?.enabled, false)
        XCTAssertEqual(cell("Copy")?.enabled, false)
        field.selectedText = "two"
        XCTAssertEqual(cell("Cut")?.enabled, true)
        XCTAssertEqual(cell("Select")?.enabled, false, "the app has its own selection")
        field.selectedText = "One. Three."
        XCTAssertEqual(cell("Cut")?.enabled, false)
        XCTAssertNotNil(view.editingContent().message, "it says why")
        model.hasFullAccess = false
        XCTAssertNil(cell("Cut"))
        XCTAssertNotNil(cell("Cursor left"))
    }

    /// Cut takes out exactly the range, past what the app shares, and Undo and Redo go over it.
    func testCutUndoAndRedoGoOverTheWholeRange() async throws {
        let field = SharedField("Keep. One 👍🏽 two.\nThree| four")
        let model = KeyboardViewModel()
        model.hasFullAccess = true
        let view = FullKeyboardView(model: model, target: field)
        view.sidekickOn = true
        func tap(_ title: String) async throws {
            let content = view.editingContent()
            let cell = try XCTUnwrap((content.rows.flatMap { $0 } + content.footer).first { ($0.spoken ?? $0.title) == title })
            XCTAssertTrue(cell.enabled, title)
            cell.action(false)
            while view.textEditing?.isIdle == false { try await Task.sleep(for: .milliseconds(5)) }
        }
        try await tap("Select")
        for _ in 0..<4 { try await tap("Back a word") }
        XCTAssertEqual(field.shown, "Keep. |One 👍🏽 two.\nThree four")
        try await tap("Cut")
        XCTAssertEqual(field.shown, "Keep. | four")
        XCTAssertEqual(UIPasteboard.general.string, "One 👍🏽 two.\nThree")
        try await tap("Undo")
        XCTAssertEqual(field.shown, "Keep. One 👍🏽 two.\nThree| four")
        try await tap("Redo")
        XCTAssertEqual(field.shown, "Keep. | four")
    }

    // MARK: - Helpers

    private func makeCursor(_ field: SharedField) -> TextEditingCursor {
        TextEditingCursor(target: field, width: { 402 }) { field.adjustTextPosition(byCharacterOffset: $0) }
    }
}

/// A field as a keyboard sees it: the sentence or line on each side of the cursor, some
/// milliseconds after each move, and a move past the text's start or end ignored. It moves by
/// UTF-16 units, or as Safari does by characters.
@MainActor
private final class SharedField: KeyboardTextTarget {
    private var text: [Character]
    /// In UTF-16 units, so a wrong move can stop inside an emoji.
    private var cursor: Int
    private let countsCharacters: Bool
    private var shared: (before: String, after: String) = ("", "")
    var selectedText: String?
    let autocapitalizationType: UITextAutocapitalizationType? = UITextAutocapitalizationType.none
    let keyboardType: UIKeyboardType? = .default
    let returnKeyType: UIReturnKeyType? = .default
    let keyboardAppearance: UIKeyboardAppearance? = nil
    let smartQuotesType: UITextSmartQuotesType? = nil
    let smartDashesType: UITextSmartDashesType? = nil

    /// `marked`: the text with a | at the cursor.
    init(_ marked: String, countsCharacters: Bool = false) {
        let parts = marked.split(separator: "|", omittingEmptySubsequences: false)
        text = Array(parts.joined())
        cursor = parts[0].utf16.count
        self.countsCharacters = countsCharacters
        share()
    }

    var shown: String {
        let units = Array(String(text).utf16)
        return String(decoding: units[..<cursor], as: UTF16.self) + "|" + String(decoding: units[cursor...], as: UTF16.self)
    }

    var documentContextBeforeInput: String? { shared.before }
    var documentContextAfterInput: String? { shared.after }
    var hasText: Bool { !text.isEmpty }

    func replace(with marked: String) {
        let parts = marked.split(separator: "|", omittingEmptySubsequences: false)
        text = Array(parts.joined())
        cursor = parts[0].utf16.count
        share()
    }

    func adjustTextPosition(byCharacterOffset offset: Int) {
        var boundaries = [0]
        for character in text { boundaries.append(boundaries[boundaries.count - 1] + character.utf16.count) }
        let next: Int
        if countsCharacters {
            guard let index = boundaries.firstIndex(of: cursor), boundaries.indices.contains(index + offset) else { return }
            next = boundaries[index + offset]
        } else {
            next = cursor + offset
            guard next >= 0, next <= boundaries[boundaries.count - 1] else { return }
        }
        cursor = next
        Task {
            try? await Task.sleep(for: .milliseconds(5))
            share()
        }
    }

    func insertText(_ inserted: String) { edit(dropping: 0, putting: inserted) }
    func deleteBackward() { edit(dropping: 1, putting: "") }

    private func edit(dropping count: Int, putting inserted: String) {
        let parts = shown.split(separator: "|", omittingEmptySubsequences: false)
        let before = parts[0].dropLast(count) + inserted
        text = Array(before + parts[1])
        cursor = String(before).utf16.count
        share()
    }

    private func share() {
        let parts = shown.split(separator: "|", omittingEmptySubsequences: false)
        shared = (Self.sentence(parts[0].reversed()).reversed().map(String.init).joined(), String(Self.sentence(Array(parts[1]), forward: true)))
    }

    /// Up to a line break, or through a sentence's end.
    private static func sentence(_ characters: [Character], forward: Bool = false) -> [Character] {
        var out: [Character] = []
        for (index, character) in characters.enumerated() {
            if character.isNewline { break }
            if !forward, index > 1, character == ".", characters[index - 1] == " " { break }
            out.append(character)
            if forward, character == " ", index > 0, characters[index - 1] == "." { break }
        }
        return out
    }
}
