import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Panels: the script contract, the starters, and what the store keeps.
@MainActor
final class KeyboardPanelsTests: XCTestCase {
    private func shown(_ outcome: KeyboardPanelRuntime.Outcome, file: StaticString = #filePath, line: UInt = #line)
        -> (node: KeyboardPanelNode, state: String?, insert: String)? {
        guard case let .shown(node, state, insert) = outcome else {
            XCTFail("expected a panel, got \(outcome)", file: file, line: line)
            return nil
        }
        return (node, state, insert)
    }

    /// The first text node's text, depth first.
    private func display(_ node: KeyboardPanelNode) -> String? {
        switch node {
        case .text(let text, _, _, _): text
        case .row(let children), .column(let children), .grid(_, let children): children.lazy.compactMap(display).first
        case .button: nil
        }
    }

    func testTheCalculatorKeepsItsStateBetweenTapsAndTypesTheResult() throws {
        let runtime = KeyboardPanelRuntime(source: KeyboardPanel.calculator, savedState: nil)
        XCTAssertEqual(shown(runtime.evaluate(action: nil, context: [:])).flatMap { display($0.node) }, "0")
        // 12 × (3 − 1) ÷ 8 = 3: operator precedence and the display's own symbols.
        for key in ["1", "2", "×", "(", "3", "−", "1", ")", "÷", "8"] { _ = runtime.evaluate(action: key, context: [:]) }
        let result = try XCTUnwrap(shown(runtime.evaluate(action: "=", context: [:])))
        XCTAssertEqual(display(result.node), "3")
        XCTAssertEqual(result.insert, "", "= only shows the result")
        let typed = try XCTUnwrap(shown(runtime.evaluate(action: "type", context: [:])))
        XCTAssertEqual(typed.insert, "3")
        XCTAssertEqual(display(typed.node), "3", "an action returning nothing keeps the state")
        // A division by zero says so and starts over.
        for key in ["÷", "0"] { _ = runtime.evaluate(action: key, context: [:]) }
        XCTAssertEqual(shown(runtime.evaluate(action: "=", context: [:])).flatMap { display($0.node) }, "Error")
        XCTAssertEqual(shown(runtime.evaluate(action: "4", context: [:])).flatMap { display($0.node) }, "4")
    }

    func testSavedStateComesBackAndBadSavedStateStartsFresh() throws {
        let first = KeyboardPanelRuntime(source: KeyboardPanel.calculator, savedState: nil)
        _ = first.evaluate(action: nil, context: [:])
        let state = try XCTUnwrap(shown(first.evaluate(action: "7", context: [:]))?.state)
        let again = KeyboardPanelRuntime(source: KeyboardPanel.calculator, savedState: state)
        XCTAssertEqual(shown(again.evaluate(action: nil, context: [:])).flatMap { display($0.node) }, "7")
        let broken = KeyboardPanelRuntime(source: KeyboardPanel.calculator, savedState: "{not json")
        XCTAssertEqual(shown(broken.evaluate(action: nil, context: [:])).flatMap { display($0.node) }, "0")
    }

    func testSymbolsButtonsTypeWithoutTheScriptAndTabsSwitch() throws {
        let runtime = KeyboardPanelRuntime(source: KeyboardPanel.symbols, savedState: nil)
        let money = try XCTUnwrap(shown(runtime.evaluate(action: "Money", context: [:])))
        guard case .column(let parts) = money.node, case .grid(let columns, let cells) = parts[1],
              case let .button(label, action, insert, _, _) = cells[0] else { return XCTFail("\(money.node)") }
        XCTAssertEqual(columns, 6)
        XCTAssertEqual(label, "€")
        XCTAssertNil(action)
        XCTAssertEqual(insert, "€")
        guard case .row(let tabs) = parts[0], case let .button(_, _, _, style, _) = tabs[2] else { return XCTFail() }
        XCTAssertEqual(style, .accent, "the open tab is lit")
    }

    func testScriptsSeeContextAndBrokenScriptsSayWhy() throws {
        let echo = KeyboardPanelRuntime(source: """
        function view(s, c) { return c.selection }
        function action(s, id, c) { insert(c.selection.toUpperCase()) }
        """, savedState: nil)
        let result = try XCTUnwrap(shown(echo.evaluate(action: "go", context: ["selection": "héllo"])))
        XCTAssertEqual(result.node, .text("héllo", large: false, alignRight: false, flex: 1))
        XCTAssertEqual(result.insert, "HÉLLO")

        guard case .failed(let noView) = KeyboardPanelRuntime(source: "var x = 1", savedState: nil).evaluate(action: nil, context: [:])
        else { return XCTFail() }
        XCTAssertTrue(noView.contains("view(state, context)"), noView)
        guard case .failed = KeyboardPanelRuntime(source: "function view( {", savedState: nil).evaluate(action: nil, context: [:])
        else { return XCTFail("a syntax error") }
        guard case .failed(let unknown) = KeyboardPanelRuntime(source: "function view() { return { type: 'slider' } }", savedState: nil)
            .evaluate(action: nil, context: [:]) else { return XCTFail() }
        XCTAssertTrue(unknown.contains("slider"), unknown)
    }

    /// A turned iPhone cut off the Calculator's bottom row, and a panel taller than the keyboard
    /// couldn't scroll from a drag on its buttons; iOS 26's edge blur hid the pills upright.
    func testPanelsFitATurnedIPhoneAndTallerOnesScrollFromTheirButtons() throws {
        let keyboard = FullKeyboardView(model: KeyboardViewModel(), target: FixtureTextTarget())
        keyboard.orientationOverride = .landscape
        keyboard.frame = CGRect(x: 0, y: 0, width: 874, height: 400)
        keyboard.layoutIfNeeded()
        keyboard.frame.size.height = keyboard.preferredHeight
        keyboard.layoutIfNeeded()

        let panel = KeyboardPanelView()
        panel.metrics = keyboard.engine.layout.metrics
        panel.horizontalInset = keyboard.engine.layout.horizontalInset
        panel.frame = keyboard.bounds
        let calculator = KeyboardPanelRuntime(source: KeyboardPanel.calculator, savedState: nil)
        panel.show(try XCTUnwrap(shown(calculator.evaluate(action: nil, context: [:]))).node)
        panel.layoutIfNeeded()
        XCTAssertFalse(panel.overflows, "all six of the Calculator's rows fit \(keyboard.bounds.size)")

        let tall = KeyboardPanelNode.grid(columns: 2, (0..<40).map {
            .button(label: "\($0)", action: nil, insert: "\($0)", style: .key, flex: 1)
        })
        panel.show(tall)
        panel.layoutIfNeeded()
        XCTAssertTrue(panel.overflows)
        let scrollViews = panel.subviews.compactMap { $0 as? UIScrollView }
        XCTAssertEqual(scrollViews.count, 2, "the pills and the body")
        let body = try XCTUnwrap(scrollViews.max { $0.bounds.height < $1.bounds.height })
        let button = try XCTUnwrap(body.subviews.first { $0 is UIControl })
        XCTAssertTrue(body.touchesShouldCancel(in: button), "a drag from a button scrolls")
        body.layoutIfNeeded()
        XCTAssertGreaterThan(body.contentSize.height + body.adjustedContentInset.bottom, body.bounds.height)
        if #available(iOS 26.0, *) {
            for scrollView in scrollViews {
                for edge in [scrollView.topEdgeEffect, scrollView.bottomEdgeEffect, scrollView.leftEdgeEffect, scrollView.rightEdgeEffect] {
                    XCTAssertTrue(edge.isHidden, "\(scrollView.frame)")
                }
            }
        }
    }

    func testNodeLimitsStopRunawayViews() {
        let many = (0...KeyboardPanelNode.nodeLimit).map { _ in "x" as Any }
        XCTAssertThrowsError(try KeyboardPanelNode.parse(many))
        var deep: Any = "x"
        for _ in 0..<KeyboardPanelNode.depthLimit { deep = [deep] }
        XCTAssertThrowsError(try KeyboardPanelNode.parse(deep))
        XCTAssertNoThrow(try KeyboardPanelNode.parse(Array(repeating: "x" as Any, count: 100)))
    }

    func testARunawayScriptTimesOutAndTheRuntimeRefusesMore() {
        let runtime = KeyboardPanelRuntime(source: "function view() { while (true) {} }", savedState: nil)
        let done = expectation(description: "timed out")
        runtime.run(action: nil, context: [:], timeLimit: 0.2) { outcome in
            XCTAssertEqual(outcome, .timedOut)
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
        XCTAssertTrue(runtime.isStuck)
        // Opening it again doesn't start another thread that can't be stopped: it says so at once.
        let again = KeyboardPanelRuntime(source: "function view() { while (true) {} }", savedState: nil)
        let started = Date()
        let refused = expectation(description: "refused")
        again.run(action: nil, context: [:], timeLimit: 5) { outcome in
            XCTAssertEqual(outcome, .stoppedEarlier)
            XCTAssertLessThan(Date().timeIntervalSince(started), 0.5)
            refused.fulfill()
        }
        wait(for: [refused], timeout: 2)
    }

    func testTheStoreStartsWithTheStartersAndForgetsADeletedPanelsState() throws {
        let suite = "hex.tests.panels.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = KeyboardPanelStore(defaults: defaults)
        XCTAssertFalse(store.isEnabled)
        store.isEnabled = true
        XCTAssertFalse(store.isActive, "the Panels tool lives in the bar's rail")
        XCTAssertEqual(store.panels.map(\.name), ["Calculator", "Symbols"])
        let (calculator, symbols) = (store.panels[0], store.panels[1])
        store.setState("{\"expr\":\"7\"}", of: calculator.id)
        store.setState("{\"set\":\"Math\"}", of: symbols.id)
        store.panels = [symbols]
        XCTAssertNil(store.state(of: calculator.id))
        XCTAssertEqual(store.state(of: symbols.id), "{\"set\":\"Math\"}")
        XCTAssertEqual(StripTool.rail(macros: false, panels: true), [.clipboard, .style, .translate, .undo, .panels, .hideKeyboard, .settings])
    }
}
