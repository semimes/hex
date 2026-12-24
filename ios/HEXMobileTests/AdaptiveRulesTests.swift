import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Adaptive rules: which rules match, which wins, and that the keyboard's
/// settings read what they change without saving over them.
@MainActor
final class AdaptiveRulesTests: XCTestCase {
    private let phone = AdaptiveContext(field: .text, orientation: .portrait, width: .narrow, language: "en")

    override func tearDown() {
        AdaptiveRules.active = AdaptiveOverrides()
        super.tearDown()
    }

    private func suite() throws -> (UserDefaults, () -> Void) {
        let name = "hex.tests.rules.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        return (defaults, { defaults.removePersistentDomain(forName: name) })
    }

    func testTheLowerMatchingRuleWinsOnlyWhereItChoosesSomething() {
        let rules = [
            AdaptiveRule(name: "Always", autocorrect: false, numberRow: true),
            AdaptiveRule(name: "Turned", orientation: .landscape, autocorrect: true),
        ]
        var turned = phone
        turned.orientation = .landscape
        let both = AdaptiveRules.overrides(rules, in: turned)
        XCTAssertEqual(both.autocorrect, true, "the lower rule wins")
        XCTAssertEqual(both.numberRow, true, "the upper rule's other change stays")
        XCTAssertNil(both.swipeTyping, "no rule chose it")
        XCTAssertEqual(AdaptiveRules.overrides(rules, in: phone).autocorrect, false)
        // Reversed, the always-on rule is lower and wins.
        XCTAssertEqual(AdaptiveRules.overrides(rules.reversed(), in: turned).autocorrect, false)
    }

    func testEveryChosenConditionMustMatchAndARuleTurnedOffNeverDoes() {
        let romanianSearch = AdaptiveRule(name: "ro", field: .search, language: "ro", autocorrect: false)
        var context = phone
        context.language = "ro"
        XCTAssertFalse(romanianSearch.matches(context), "a text field isn't a search field")
        context.field = .search
        XCTAssertTrue(romanianSearch.matches(context))
        context.language = "en"
        XCTAssertFalse(romanianSearch.matches(context))
        var off = AdaptiveRule(name: "off", numberRow: false)
        off.isOn = false
        XCTAssertFalse(off.matches(phone))
        XCTAssertEqual(AdaptiveRules.overrides([off], in: phone), AdaptiveOverrides())
    }

    func testTheKeyboardsPlaceMapsOntoRuleConditions() {
        let search = AdaptiveContext(field: .webSearch, orientation: .portrait, safeWidth: 599.5, language: .romanian)
        XCTAssertEqual(search, AdaptiveContext(field: .search, orientation: .portrait, width: .narrow, language: "ro"))
        let pad = AdaptiveContext(field: .decimalPad, orientation: .landscape, safeWidth: 600, language: .english)
        XCTAssertEqual(pad, AdaptiveContext(field: .number, orientation: .landscape, width: .wide, language: "en"))
    }

    func testTheLabGatesTheRulesAndBadJSONChangesNothing() throws {
        let (defaults, done) = try suite()
        defer { done() }
        let store = AdaptiveRuleStore(defaults: defaults)
        store.rules = [AdaptiveRule(name: "No row", numberRow: false)]
        XCTAssertFalse(store.isEnabled)
        XCTAssertEqual(store.overrides(in: phone), AdaptiveOverrides(), "off until turned on")
        store.isEnabled = true
        XCTAssertEqual(store.overrides(in: phone).numberRow, false)
        // A changed rule is read again, not the one decoded before.
        store.rules = [AdaptiveRule(name: "Row", numberRow: true)]
        XCTAssertEqual(store.overrides(in: phone).numberRow, true)
        // Moving a rule changes which one wins; past either end nothing moves.
        let off = AdaptiveRule(name: "No row", numberRow: false)
        store.rules = [off, AdaptiveRule(name: "Row", numberRow: true)]
        store.move(off.id, by: -1)
        XCTAssertEqual(store.overrides(in: phone).numberRow, true)
        store.move(off.id, by: 1)
        XCTAssertEqual(store.rules.map(\.name), ["Row", "No row"])
        XCTAssertEqual(store.overrides(in: phone).numberRow, false, "now lower, it wins")
        store.move(off.id, by: 1)
        XCTAssertEqual(store.rules.map(\.name), ["Row", "No row"])
        defaults.set(Data("not json".utf8), forKey: AdaptiveRuleStore.rulesKey)
        XCTAssertEqual(store.overrides(in: phone), AdaptiveOverrides())
        XCTAssertEqual(store.rules, [])
        store.rules = (0..<40).map { AdaptiveRule(name: "\($0)", numberRow: true) }
        XCTAssertEqual(store.rules.count, AdaptiveRuleStore.limit)
    }

    func testSettingsReadTheRulesChangesWithoutSavingOverThem() throws {
        let (defaults, done) = try suite()
        defer { done() }
        let settings = FullKeyboardSettings(defaults: defaults)
        settings.numberRow = false
        settings.autocorrect = true
        AdaptiveRules.active = AdaptiveOverrides(autocorrect: false, numberRow: true, sidekickPlacement: .beside)
        XCTAssertTrue(settings.numberRow)
        XCTAssertFalse(settings.autocorrect)
        XCTAssertTrue(settings.swipeTyping, "a setting no rule changes reads as saved")
        XCTAssertEqual(SidekickSettings(defaults: defaults).placement, .beside)
        AdaptiveRules.active = AdaptiveOverrides()
        XCTAssertFalse(settings.numberRow, "the saved choice comes back")
        XCTAssertTrue(settings.autocorrect)
        XCTAssertEqual(SidekickSettings(defaults: defaults).placement, .floating)
    }
}
