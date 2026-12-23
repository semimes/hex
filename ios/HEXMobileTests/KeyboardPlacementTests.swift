import CoreGraphics
import XCTest
@testable import HEX

/// Settings › Keyboard's one-handed and split modes (`KeyboardPlacement.swift`).
final class KeyboardPlacementTests: XCTestCase {
    /// A turned iPhone 17 Pro's keyboard: 874 pt across, 62 pt of safe area each side.
    private func turned(split: KeyboardSplitChoice?, field: KeyboardFieldKind = .text) -> KeyboardLayout {
        KeyboardLayout(width: 874, orientation: .landscape, field: field, horizontalInset: 62, splitChoice: split)
    }

    func testSplitPullsATurnedIPhonesKeysToBothSidesWithTheChosenGap() {
        let joined = turned(split: nil)
        XCTAssertFalse(joined.isSplit)
        let narrow = turned(split: KeyboardSplitChoice(gap: 0.15))
        let wide = turned(split: KeyboardSplitChoice(gap: 0.4))
        for layout in [narrow, wide] {
            let split = try! XCTUnwrap(layout.split)
            let t = layout.key(.character("t"))!, y = layout.key(.character("y"))!
            XCTAssertLessThanOrEqual(t.frame.maxX, split.leftEdge + 0.01)
            XCTAssertGreaterThanOrEqual(y.frame.minX, split.rightEdge - 0.01)
            // Nothing in the middle takes a tap.
            XCTAssertNil(layout.hitTest(CGPoint(x: split.middle, y: t.frame.midY)))
            // The halves stay inside the keys' area.
            let keys = layout.keys.filter { $0.row >= 0 }
            XCTAssertGreaterThanOrEqual(keys.map(\.frame.minX).min()!, 62)
            XCTAssertLessThanOrEqual(keys.map(\.frame.maxX).max()!, 874 - 62 + 0.01)
            // Its keys keep the keyboard's own gap.
            let r = layout.key(.character("r"))!
            XCTAssertEqual(t.frame.minX - r.frame.maxX, layout.metrics.gap, accuracy: 0.01)
        }
        let narrowGap = narrow.split!.rightEdge - narrow.split!.leftEdge
        let wideGap = wide.split!.rightEdge - wide.split!.leftEdge
        XCTAssertGreaterThan(wideGap, narrowGap + 100, "a wider gap moves the halves apart")
        XCTAssertLessThan(wide.letterWidth, narrow.letterWidth, "and narrows their keys")
        XCTAssertEqual(narrow.totalHeight, joined.totalHeight, accuracy: 0.001, "the height stays")
    }

    func testSplitLeavesAnUprightIPhoneAndNumberPadsJoined() {
        XCTAssertFalse(KeyboardLayout(width: 402, splitChoice: KeyboardSplitChoice()).isSplit)
        XCTAssertFalse(turned(split: KeyboardSplitChoice(), field: .numberPad).isSplit)
    }

    func testSplitKeepsADockedIPadsKeysOnTheSidesAndThumbSized() {
        let pad = KeyboardLayout(width: 1032, pad: .docked(.large), splitChoice: KeyboardSplitChoice(gap: 0.1))
        let split = try! XCTUnwrap(pad.split)
        XCTAssertEqual(split.pitch, SplitGeometry.pitch * KeyboardSplitChoice.maxScale, accuracy: 0.01, "keys stop growing")
        XCTAssertGreaterThan(split.rightEdge - split.leftEdge, 0.1 * 1032, "the middle grows instead of the keys")
    }

    func testEachModeNeedsItsLabSwitch() {
        let suite = "KeyboardPlacementTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = KeyboardPlacementSettings(defaults: defaults)
        settings.oneHandedOn = true
        settings.splitOn = true
        XCTAssertNil(settings.oneHanded)
        XCTAssertNil(settings.split)
        settings.oneHandedLab = true
        settings.splitLab = true
        settings.oneHandedSide = .left
        settings.oneHandedWidth = 2
        XCTAssertEqual(settings.oneHanded, OneHandedChoice(side: .left, width: OneHandedChoice.widthRange.upperBound))
        XCTAssertEqual(settings.split, KeyboardSplitChoice())
    }
}
