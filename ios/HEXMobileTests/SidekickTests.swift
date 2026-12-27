import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Sidekick: its one switch, its panels' order, where it goes by width alone,
/// and the slide off the Hex key.
@MainActor
final class SidekickTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "hex.tests.sidekick.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    // MARK: - Settings

    func testTheLabIsOffUntilSwitchedOnAndTakesOverTheOlderLabs() throws {
        try withDefaults { defaults in
            let settings = SidekickSettings(defaults: defaults)
            XCTAssertFalse(settings.isEnabled)
            // Macros did nothing without Tools in the bar, so alone they don't turn it on.
            defaults.set(true, forKey: "experiments.macros")
            XCTAssertFalse(settings.isEnabled)
            defaults.set(true, forKey: "experiments.barTools")
            XCTAssertTrue(settings.isEnabled)
            settings.isEnabled = false
            XCTAssertFalse(settings.isEnabled, "off by hand wins over an older lab left on")
            settings.isEnabled = true
            XCTAssertTrue(settings.isEnabled)

            // A column that slid the keys aside floats now; one beside the keys is still pinned.
            defaults.set("slide", forKey: SidekickSettings.placementKey)
            XCTAssertEqual(settings.placement, .floating)
            defaults.set("side-by-side", forKey: SidekickSettings.placementKey)
            XCTAssertEqual(settings.placement, .beside)
        }
    }

    func testPanelsKeepYourOrderAndANewOneTakesItsPlace() throws {
        try withDefaults { defaults in
            let settings = SidekickSettings(defaults: defaults)
            let scripts = KeyboardPanel.starters
            let (calculator, symbols) = (SidekickPanelID.script(scripts[0].id), SidekickPanelID.script(scripts[1].id))
            XCTAssertEqual(
                settings.visible(scripts: scripts).map(\.id),
                [.dictation, .clipboard, .macros, .edit, calculator, symbols, .settings]
            )
            settings.setOrder([.settings, .clipboard, .dictation, .macros, calculator])
            XCTAssertEqual(
                settings.ordered(scripts: scripts).map(\.id),
                [.settings, .clipboard, .dictation, .macros, .edit, calculator, symbols], "one it doesn't know follows its neighbor"
            )
            settings.hidden = [.settings, calculator]
            XCTAssertEqual(settings.visible(scripts: scripts).map(\.id), [.clipboard, .dictation, .macros, .edit, symbols])
            settings.hidden = Set(settings.ordered(scripts: scripts).map(\.id))
            XCTAssertEqual(settings.visible(scripts: scripts).count, 7, "hiding every panel shows them all")
        }
    }

    // MARK: - Layout

    func testItFloatsAsACardOnlyWhereThereIsRoom() {
        // Upright iPhone, Hex key at the bar's trailing end: over the keys and the bar.
        let phone = CGRect(x: 0, y: 0, width: 402, height: 260)
        let narrow = SidekickLayout.floating(
            bounds: phone, inset: 0, hex: CGRect(x: 350, y: 0, width: 52, height: 44), hexInStrip: true
        )
        XCTAssertEqual(narrow.panel, phone)
        XCTAssertFalse(narrow.isCard)
        XCTAssertFalse(narrow.hexLeads)

        // An open Duo: a card that ends where the key starts.
        let wide = SidekickLayout.floating(
            bounds: CGRect(x: 0, y: 0, width: 700, height: 300), inset: 0,
            hex: CGRect(x: 640, y: 0, width: 60, height: 44), hexInStrip: true
        )
        XCTAssertTrue(wide.isCard)
        XCTAssertEqual(wide.panel.maxX, 636)
        XCTAssertEqual(wide.panel.width, SidekickLayout.cardWidth)

        // An iPad's Hex key sits in the bottom row: tabs just above it, wherever the key is.
        for x in [CGFloat(4), 760] {
            let key = CGRect(x: x, y: 290, width: 60, height: 60)
            let card = SidekickLayout.floating(
                bounds: CGRect(x: 0, y: 0, width: 834, height: 356), inset: 0, hex: key, hexInStrip: false
            )
            XCTAssertTrue(card.isCard && card.tabsAtBottom)
            XCTAssertEqual(card.panel.maxY, 286)
            XCTAssertEqual(card.hexLeads, x < 400)
            XCTAssertTrue(card.panel.minX >= 0 && card.panel.maxX <= 834, "\(card.panel)")
        }
    }

    func testPinnedItSharesTheWidthAndKeepsTheSafeArea() {
        // A turned iPhone: 874 wide, 62 pt under the Dynamic Island on the left, 62 on the right.
        let bounds = CGRect(x: 0, y: 0, width: 874, height: 200)
        let safe = UIEdgeInsets(top: 0, left: 62, bottom: 0, right: 62)
        let trailing = SidekickLayout(bounds: bounds, safeArea: safe, pinned: true, onLeading: false)
        // 750 inside the safe area: a 240 pt column (32%), the keys the rest from the screen's edge.
        XCTAssertEqual(trailing.column, CGRect(x: 572, y: 0, width: 240, height: 200))
        XCTAssertEqual(trailing.keyboard, CGRect(x: 0, y: 0, width: 572, height: 200))
        let leading = SidekickLayout(bounds: bounds, safeArea: safe, pinned: true, onLeading: true)
        XCTAssertEqual(leading.column, CGRect(x: 62, y: 0, width: 240, height: 200))
        XCTAssertEqual(leading.keyboard, CGRect(x: 302, y: 0, width: 572, height: 200))
        XCTAssertEqual(SidekickLayout.columnWidth(for: 1366), 300)

        // Too narrow to pin, or not pinned: the keys keep it all.
        for (width, pinned) in [(CGFloat(599), true), (874, false)] {
            let bounds = CGRect(x: 0, y: 0, width: width, height: 200)
            let whole = SidekickLayout(bounds: bounds, safeArea: .zero, pinned: pinned, onLeading: false)
            XCTAssertNil(whole.column)
            XCTAssertEqual(whole.keyboard, bounds)
        }
    }

    // MARK: - The slide

    func testASlideOpensOnDictationAndPicksWhatItLetsGoOn() throws {
        let (view, model) = makeView()
        var picked: DictationStyle?
        model.onStyleSelected = { picked = $0 }
        view.openHexMenu(at: CGPoint(x: view.hexKey.bounds.midX, y: 60))
        let sidekick = try XCTUnwrap(view.sidekick)
        XCTAssertEqual(sidekick.current, .dictation)
        XCTAssertNil(view.styleMenu)

        let style = try XCTUnwrap(DictationStyle.allCases.first { $0 != model.style })
        let cell = try XCTUnwrap(control(style.label, in: sidekick))
        slide(view, to: cell, release: true)
        XCTAssertNil(picked, "a quick slide only opens it")
        XCTAssertNotNil(view.sidekick)

        sidekick.shownAt = CACurrentMediaTime() - SidekickView.readDuration
        slide(view, to: cell, release: true)
        XCTAssertEqual(picked, style)
        XCTAssertNil(view.sidekick, "picking gives the keys back")
        XCTAssertFalse(view.plane.isHidden)
    }

    func testRestingOnATabOpensItAndCrossingOneDoesNot() throws {
        let (view, _) = makeView()
        view.openHexMenu(at: .zero)
        let sidekick = try XCTUnwrap(view.sidekick)
        let macros = try XCTUnwrap(control("Macros", in: sidekick))
        let settings = try XCTUnwrap(control("Settings", in: sidekick))
        slide(view, to: macros)
        slide(view, to: settings)
        XCTAssertEqual(sidekick.current, .dictation, "crossed too fast")
        let rested = expectation(description: "rested")
        DispatchQueue.main.asyncAfter(deadline: .now() + SidekickView.restDuration * 3) { rested.fulfill() }
        wait(for: [rested], timeout: 2)
        XCTAssertEqual(sidekick.current, .settings)

        // Let go on a tab: it opens, and Sidekick stays for taps.
        slide(view, to: macros, release: true)
        XCTAssertEqual(sidekick.current, .macros)
        XCTAssertNotNil(view.sidekick)
    }

    func testASlideNeverRunsAMacroThatReplacesASelection() throws {
        let target = FixtureTextTarget(text: "")
        let (view, _) = makeView(target)
        target.selectedText = "a whole paragraph"
        view.openHexMenu(at: .zero)
        let sidekick = try XCTUnwrap(view.sidekick)
        sidekick.open(.macros)
        view.layoutIfNeeded()
        sidekick.layoutIfNeeded()
        let macro = try XCTUnwrap(sidekick.cells.first)
        XCTAssertTrue(macro.waitsForTap)
        sidekick.shownAt = CACurrentMediaTime() - SidekickView.readDuration
        slide(view, to: try XCTUnwrap(control(macro.title, in: sidekick)), release: true)
        XCTAssertEqual(target.text, "")
        XCTAssertNotNil(sidekick.message, "it says to tap")
        XCTAssertNotNil(view.sidekick)
    }

    func testEveryTabIsAFingerWideOnTheNarrowestKeyboards() throws {
        for width in [CGFloat(320), 375, 402] {
            let (view, _) = makeView(width: width)
            view.openSidekick()
            let sidekick = try XCTUnwrap(view.sidekick)
            view.layoutIfNeeded()
            sidekick.layoutIfNeeded()
            for name in sidekick.panels.map(\.name) {
                let tab = try XCTUnwrap(control(name, in: sidekick))
                XCTAssertGreaterThanOrEqual(tab.bounds.width, 38, "\(name) at \(width)")
            }
        }
    }

    // MARK: - Where it can't do everything

    func testOffTheHexKeyOpensItsOwnMenu() {
        let (view, _) = makeView()
        view.sidekickOn = false
        view.openHexMenu(at: .zero)
        XCTAssertNotNil(view.styleMenu)
        XCTAssertNil(view.sidekick)
    }

    func testAPasswordFieldKeepsClipsAndMacrosOut() throws {
        let target = FixtureTextTarget(text: "")
        target.isSecureTextEntry = true
        let (view, _) = makeView(target)
        view.openSidekick()
        let sidekick = try XCTUnwrap(view.sidekick)
        for id in [SidekickPanelID.clipboard, .macros, .edit, .script(KeyboardPanel.starters[0].id)] {
            sidekick.open(id)
            XCTAssertTrue(sidekick.cells.isEmpty, id.rawValue)
            XCTAssertNil(sidekick.session)
            XCTAssertNotNil(sidekick.message)
        }
        sidekick.open(.settings)
        XCTAssertFalse(sidekick.cells.isEmpty)
    }

    func testWithoutFullAccessDictationAsksForItAndSettingsStillWork() throws {
        let (view, model) = makeView()
        model.hasFullAccess = false
        view.openHexMenu(at: .zero)
        let sidekick = try XCTUnwrap(view.sidekick)
        XCTAssertEqual(sidekick.cells.count, 1)
        XCTAssertNotNil(sidekick.message)
        sidekick.open(.settings)
        XCTAssertFalse(sidekick.cells.isEmpty)
    }

    func testEditStepsUseVisibleGraphemesInProxyUnits() {
        let context = PrecisionEdit.Context(document: nil, before: "A👩🏽‍💻", after: "s\u{326}tiință, da")
        XCTAssertEqual(context.offset(forward: false, word: false), -7)
        XCTAssertEqual(context.offset(forward: true, word: false), 2)
        XCTAssertEqual(context.offset(forward: true, word: true), 8)
        let clipped = PrecisionEdit.Context(document: UUID(), before: "ță, ", after: nil)
        XCTAssertEqual(clipped.offset(forward: false, word: true), -4)
        XCTAssertEqual(clipped.offset(forward: true, word: false), 0)
        XCTAssertNil(PrecisionEdit(clipped))
        XCTAssertNil(PrecisionEdit(context))
    }

    func testEditMovesByWordAndReversesOneDeletionWithoutFullAccess() throws {
        let target = FixtureTextTarget(text: "Bună, ți-am scris 👩🏽‍💻")
        target.documentIdentifier = UUID()
        let (view, model) = makeView(target)
        model.hasFullAccess = false
        view.openSidekick()
        let panel = try XCTUnwrap(view.sidekick)
        panel.open(.edit)
        func tap(_ label: String) throws {
            let button = try XCTUnwrap(control(label, in: panel))
            XCTAssertTrue(button.isEnabled)
            button.sendActions(for: .touchUpInside)
        }
        try tap(String(localized: "Delete previous character"))
        XCTAssertEqual(target.text, "Bună, ți-am scris ")
        try tap(String(localized: "Undo deletion"))
        XCTAssertEqual(target.text, "Bună, ți-am scris 👩🏽‍💻")
        try tap(String(localized: "Redo deletion"))
        try tap(String(localized: "Previous word"))
        XCTAssertEqual(target.documentContextBeforeInput, "Bună, ți-am ")
        try tap(String(localized: "Previous word"))
        XCTAssertEqual(target.documentContextBeforeInput, "Bună, ")
        try tap(String(localized: "Next word"))
        XCTAssertEqual(target.documentContextAfterInput, " scris ")
        XCTAssertFalse(try XCTUnwrap(control(String(localized: "Undo deletion"), in: panel)).isEnabled)
    }

    func testEditRechecksHostAtTapTime() throws {
        let target = FixtureTextTarget(text: "șț")
        target.documentIdentifier = UUID()
        let (view, _) = makeView(target)
        view.openSidekick()
        let panel = try XCTUnwrap(view.sidekick)
        panel.open(.edit)
        let delete = try XCTUnwrap(panel.cells.first { $0.spoken == String(localized: "Delete previous character") })
        XCTAssertTrue(delete.waitsForTap)
        target.hidesAfterText = true
        delete.action(false)
        XCTAssertEqual(target.text, "șț")
        target.hidesAfterText = false
        panel.reload()
        delete.action(false)
        XCTAssertEqual(target.text, "ș")
        let undo = try XCTUnwrap(panel.cells.last)
        target.documentIdentifier = UUID()
        undo.action(false)
        XCTAssertEqual(target.text, "ș")
        target.selectedText = "ș"
        delete.action(false)
        XCTAssertEqual(target.text, "ș")
    }

    // MARK: - The last copy

    func testTheLastCopyLeadsNextWordsButNeverAWordBeingTyped() {
        let (view, _) = makeView()
        view.freshClip = FreshClip(text: "two\nlines", until: Date().addingTimeInterval(60))
        func suggestion(_ text: String, _ kind: KeyboardSuggestion.Kind) -> KeyboardSuggestion {
            KeyboardSuggestion(displayText: text, replacement: text, kind: kind)
        }
        let next = ["I", "the", "and"].map { suggestion($0, .nextWord) }
        let led = view.withFreshClip(next)
        XCTAssertEqual(led.map(\.displayText), ["two lines", "I", "the"])
        XCTAssertEqual(led.first?.replacement, "two\nlines")
        let typing = [suggestion("hel", .keepLiteral), suggestion("hello", .primary(autoReplace: true))]
        XCTAssertEqual(view.withFreshClip(typing), typing)
        view.freshClip?.until = Date().addingTimeInterval(-1)
        XCTAssertEqual(view.withFreshClip(next), next, "too old")
    }

    // MARK: - Helpers

    private func makeView(
        _ target: FixtureTextTarget = FixtureTextTarget(text: ""), width: CGFloat = 402
    ) -> (FullKeyboardView, KeyboardViewModel) {
        let model = KeyboardViewModel()
        model.hasFullAccess = true
        let view = FullKeyboardView(model: model, target: target)
        view.sidekickOn = true
        view.frame = CGRect(x: 0, y: 0, width: width, height: view.preferredHeight)
        view.layoutIfNeeded()
        return (view, model)
    }

    private func control(_ label: String, in view: UIView) -> UIControl? {
        for child in view.subviews where !child.isHidden {
            if let control = child as? UIControl, control.accessibilityLabel == label { return control }
            if let found = control(label, in: child) { return found }
        }
        return nil
    }

    /// The finger that opened Sidekick moves to the middle of `control`, and may lift there.
    private func slide(_ view: FullKeyboardView, to control: UIControl, release: Bool = false) {
        view.layoutIfNeeded()
        view.sidekick?.layoutIfNeeded()
        let point = control.convert(CGPoint(x: control.bounds.midX, y: control.bounds.midY), to: view.hexKey)
        view.forwardMenuPoint(point, release: false)
        if release { view.forwardMenuPoint(point, release: true) }
    }
}
