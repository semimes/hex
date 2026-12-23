import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Sidekick: where the keys and the column go, by width alone.
@MainActor
final class SidekickTests: XCTestCase {
    func testTheLabIsOffAndNeedsToolsInTheBar() throws {
        let suite = "hex.tests.sidekick.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SidekickSettings(defaults: defaults)
        XCTAssertFalse(settings.isEnabled)
        settings.isEnabled = true
        XCTAssertFalse(settings.isActive, "the Sidekick tool lives in the bar's rail")
        FullKeyboardSettings(defaults: defaults).barTools = true
        XCTAssertTrue(settings.isActive)
        XCTAssertEqual(settings.placement, .automatic)
        XCTAssertEqual(settings.side, .trailing)
    }

    func testAutomaticGoesBesideTheKeysOnlyWhereThereIsRoom() {
        // An upright iPhone and the folded Duo slide; a turned iPhone, an iPad and the unfolded Duo don't.
        XCTAssertEqual(SidekickLayout.mode(placement: .automatic, width: 402), .slide)
        XCTAssertEqual(SidekickLayout.mode(placement: .automatic, width: 599), .slide)
        XCTAssertEqual(SidekickLayout.mode(placement: .automatic, width: 600), .sideBySide)
        XCTAssertEqual(SidekickLayout.mode(placement: .automatic, width: 1032), .sideBySide)
        XCTAssertEqual(SidekickLayout.mode(placement: .slide, width: 1032), .slide)
        XCTAssertEqual(SidekickLayout.mode(placement: .sideBySide, width: 402), .sideBySide)
    }

    func testBesideTheKeysTheyShareTheWidthAndKeepTheSafeArea() {
        // A turned iPhone: 874 wide, 62 pt under the Dynamic Island on the left, 62 on the right.
        let bounds = CGRect(x: 0, y: 0, width: 874, height: 200)
        let safe = UIEdgeInsets(top: 0, left: 62, bottom: 0, right: 62)
        let trailing = SidekickLayout(bounds: bounds, safeArea: safe, placement: .automatic, side: .trailing, open: true)
        XCTAssertEqual(trailing.mode, .sideBySide)
        XCTAssertNil(trailing.edge)
        // 750 inside the safe area: a 240 pt column (32%), the keys the rest from the screen's edge.
        XCTAssertEqual(trailing.column, CGRect(x: 572, y: 0, width: 240, height: 200))
        XCTAssertEqual(trailing.keyboard, CGRect(x: 0, y: 0, width: 572, height: 200))
        let leading = SidekickLayout(bounds: bounds, safeArea: safe, placement: .automatic, side: .leading, open: true)
        XCTAssertEqual(leading.column, CGRect(x: 62, y: 0, width: 240, height: 200))
        XCTAssertEqual(leading.keyboard, CGRect(x: 302, y: 0, width: 572, height: 200))
        // A wide iPad caps the column at 300.
        XCTAssertEqual(SidekickLayout.columnWidth(for: 1366), 300)
        XCTAssertEqual(SidekickLayout.columnWidth(for: 402), 180)
    }

    func testSlidingKeepsTheKeysWidthAndLeavesAnEdge() {
        let bounds = CGRect(x: 0, y: 0, width: 402, height: 300)
        let slid = SidekickLayout(bounds: bounds, safeArea: .zero, placement: .automatic, side: .trailing, open: true)
        XCTAssertEqual(slid.mode, .slide)
        XCTAssertEqual(slid.keyboard.size, bounds.size, "the keys keep their size")
        XCTAssertEqual(slid.keyboard.maxX, SidekickLayout.edgeWidth, "their last 52 pt stay on screen")
        XCTAssertEqual(slid.edge, CGRect(x: 0, y: 0, width: 52, height: 300))
        XCTAssertEqual(slid.column, CGRect(x: 52, y: 0, width: 350, height: 300))

        let closed = SidekickLayout(bounds: bounds, safeArea: .zero, placement: .automatic, side: .trailing, open: false)
        XCTAssertEqual(closed.keyboard, bounds)
        XCTAssertFalse(closed.showsColumn)
        XCTAssertNil(closed.edge)
    }

    func testTheRailGetsTheSidekickToolOnlyWithTheLab() {
        XCTAssertFalse(StripTool.rail(macros: true).contains(.sidekick))
        XCTAssertEqual(StripTool.rail(macros: false, sidekick: true).filter { $0 == .sidekick }.count, 1)
    }
}
