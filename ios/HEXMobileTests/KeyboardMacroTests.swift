import XCTest
@testable import HEX

@MainActor
final class KeyboardMacroTests: XCTestCase {
    private static let suite = "KeyboardMacroTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: Self.suite)! }

    override func setUp() {
        super.setUp()
        UserDefaults(suiteName: Self.suite)!.removePersistentDomain(forName: Self.suite)
    }

    override func tearDown() {
        UserDefaults(suiteName: Self.suite)!.removePersistentDomain(forName: Self.suite)
        super.tearDown()
    }

    // MARK: - Tokens

    func testTokensFillInAndUnknownBracesStayAsWritten() {
        // 2026-03-05 14:07 UTC: a day and month that differ, so a swapped pattern shows.
        let now = Date(timeIntervalSince1970: 1_772_719_620)
        let context = KeyboardMacroContext(selection: "hi", clipboard: "copied", now: now)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        let expected = String(format: "%04d/%02d/%02d", parts.year!, parts.month!, parts.day!)

        XCTAssertEqual(
            KeyboardMacroExpander.expand("[{selection}] {clipboard} {date:yyyy/MM/dd} {name} {cursor} {open", context),
            "[hi] copied \(expected) {name} {cursor} {open"
        )
        let date = KeyboardMacroExpander.expand("{date}", context, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(date.contains("2026") && date.contains("Mar"), date)
        XCTAssertFalse(KeyboardMacroExpander.expand("{time}", context).contains("{"))
    }

    func testCursorGoesWhereTheFirstMarkerIs() {
        XCTAssertEqual(KeyboardMacroExpander.cursorSplit("(hi{cursor})").text, "(hi)")
        XCTAssertEqual(KeyboardMacroExpander.cursorSplit("(hi{cursor})").back, 1)
        // A second marker is dropped, and counts as nothing typed after the cursor.
        let split = KeyboardMacroExpander.cursorSplit("a{cursor}bc{cursor}d")
        XCTAssertEqual(split.text, "abcd")
        XCTAssertEqual(split.back, 3)
        XCTAssertEqual(KeyboardMacroExpander.cursorSplit("plain").back, 0)
    }

    func testOnlyMacrosThatNameTheClipboardReadIt() {
        XCTAssertFalse(KeyboardMacroExpander.usesClipboard(KeyboardMacro(name: "a", text: "{selection}")))
        XCTAssertTrue(KeyboardMacroExpander.usesClipboard(KeyboardMacro(name: "a", text: "> {clipboard}")))
        XCTAssertTrue(KeyboardMacroExpander.usesClipboard(KeyboardMacro(
            name: "a", text: "", script: "function transform(t, c) { return c.clipboard }"
        )))
    }

    // MARK: - Scripts

    func testScriptTransformsTheFilledInTextWithItsContext() {
        let script = "function transform(text, context) { return text.toUpperCase() + '|' + context.selection }"
        XCTAssertEqual(
            KeyboardMacroScript.evaluate(script, text: "hello {cursor}", context: ["selection": "sel"]),
            .text("HELLO {CURSOR}|sel")
        )
        XCTAssertEqual(KeyboardMacroScript.evaluate("function transform() { return null }", text: "x", context: [:]), .text(nil))
        XCTAssertEqual(KeyboardMacroScript.evaluate("function transform() { return 42 }", text: "x", context: [:]), .text("42"))
    }

    func testBrokenScriptsSayWhy() {
        guard case .failed(let thrown) = KeyboardMacroScript.evaluate(
            "function transform() { throw new Error('nope') }", text: "", context: [:]
        ) else { return XCTFail("a throw must fail") }
        XCTAssertTrue(thrown.contains("nope"), thrown)

        guard case .failed(let syntax) = KeyboardMacroScript.evaluate("function transform( {", text: "", context: [:])
        else { return XCTFail("a syntax error must fail") }
        XCTAssertTrue(syntax.contains("SyntaxError"), syntax)

        guard case .failed(let missing) = KeyboardMacroScript.evaluate("const x = 1", text: "", context: [:])
        else { return XCTFail("no transform must fail") }
        XCTAssertTrue(missing.contains("transform"), missing)
    }

    func testSlowScriptIsGivenUpOn() {
        let done = expectation(description: "outcome")
        // Busy for 1.5 s, then it ends, so the test leaves no thread spinning.
        let slow = "function transform(t) { const end = Date.now() + 1500; while (Date.now() < end) {} return t }"
        let started = Date()
        KeyboardMacroScript.run(slow, text: "x", context: [:], timeLimit: 0.2) { outcome in
            XCTAssertEqual(outcome, .timedOut)
            XCTAssertLessThan(Date().timeIntervalSince(started), 1)
            done.fulfill()
        }
        wait(for: [done], timeout: 3)
    }

    // MARK: - Store

    func testStoreStartsWithStartersAndKeepsWhatIsSaved() {
        let store = KeyboardMacroStore(defaults: defaults)
        XCTAssertEqual(store.macros.map(\.text), KeyboardMacro.starters.map(\.text))
        // Before the first save, a starter keeps its id from one read to the next, so saving an
        // edit replaces it instead of adding a copy.
        var edited = store.macros
        edited[0].text = "{date:yyyy}"
        store.macros = store.macros.map { $0.id == edited[0].id ? edited[0] : $0 }
        XCTAssertEqual(store.macros.count, KeyboardMacro.starters.count)
        XCTAssertEqual(store.macros.first?.text, "{date:yyyy}")

        store.macros = []
        XCTAssertEqual(store.macros, [], "an emptied list stays empty instead of bringing the starters back")

        let long = KeyboardMacro(name: String(repeating: "n", count: 200), text: "t", script: "s")
        store.macros = Array(repeating: long, count: KeyboardMacroStore.limit + 5)
        XCTAssertEqual(store.macros.count, KeyboardMacroStore.limit)
        XCTAssertEqual(store.macros.first?.name.count, KeyboardMacro.nameLimit)
        XCTAssertEqual(store.macros.first?.script, "s")
    }

    func testRailShowsMacrosOnlyWithItsLab() {
        XCTAssertFalse(StripTool.rail(macros: false).contains(.macros))
        XCTAssertEqual(StripTool.rail(macros: true), [.clipboard, .style, .translate, .undo, .macros, .hideKeyboard, .settings])
    }

    // MARK: - In the keyboard

    func testPanelTypesAMacroAndLeavesTheCursorInside() throws {
        let target = FixtureTextTarget(text: "Say ")
        let view = makeView(target)
        let height = view.preferredHeight

        view.openMacroPanel()
        let panel = try XCTUnwrap(view.macroPanel)
        XCTAssertEqual(panel.frame, view.bounds)
        XCTAssertEqual(view.preferredHeight, height, "the panel must not change the keyboard's height")

        target.selectedText = "hi"
        view.runMacro(KeyboardMacro(name: "Brackets", text: "({selection}{cursor})"))
        XCTAssertNil(view.macroPanel)
        XCTAssertEqual(target.text, "Say (hi)")
        XCTAssertEqual(target.documentContextAfterInput, ")")
    }

    func testScriptMacroTypesWhenItReturnsAndExplainsAFailureInThePanel() {
        let target = FixtureTextTarget(text: "")
        let view = makeView(target)
        target.selectedText = "loud"

        view.openMacroPanel()
        let typed = expectation(description: "typed")
        target.onTextDidChange = { typed.fulfill() }
        view.runMacro(KeyboardMacro(name: "Up", text: "{selection}!", script: "function transform(t) { return t.toUpperCase() }"))
        wait(for: [typed], timeout: 2)
        XCTAssertEqual(target.text, "LOUD!")
        target.onTextDidChange = nil

        view.openMacroPanel()
        view.runMacro(KeyboardMacro(name: "Bad", text: "x", script: "function transform() { throw new Error('nope') }"))
        let failed = expectation(description: "message")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { failed.fulfill() }
        wait(for: [failed], timeout: 2)
        XCTAssertEqual(target.text, "LOUD!")
        XCTAssertTrue(view.macroPanel?.message?.hasPrefix("Bad: ") == true, view.macroPanel?.message ?? "no panel")
    }

    func testNothingRunsInAPasswordField() {
        let target = FixtureTextTarget(text: "")
        target.isSecureTextEntry = true
        let view = makeView(target)
        view.openMacroPanel()
        XCTAssertNil(view.macroPanel)
        view.runMacro(KeyboardMacro(name: "Date", text: "{date}"))
        XCTAssertEqual(target.text, "")
    }

    private func makeView(_ target: FixtureTextTarget) -> FullKeyboardView {
        let model = KeyboardViewModel()
        let view = FullKeyboardView(model: model, target: target)
        view.frame = CGRect(x: 0, y: 0, width: 402, height: view.preferredHeight)
        view.layoutIfNeeded()
        return view
    }
}
