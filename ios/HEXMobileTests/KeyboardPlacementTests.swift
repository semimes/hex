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

    func testSplitReachesAnUprightIPhoneAndTheDuoButNotNumberPadsOrAFloatingIPad() {
        let upright = KeyboardLayout(width: 402, splitChoice: KeyboardSplitChoice())
        let split = try! XCTUnwrap(upright.split)
        XCTAssertGreaterThan(split.rightEdge - split.leftEdge, 40, "the halves leave a gap")
        let keys = upright.keys.filter { $0.row >= 0 }
        // Neighbouring keys in a row never overlap, the bottom row's narrowest included.
        for row in Set(keys.map(\.row)) {
            let frames = keys.filter { $0.row == row }.map(\.frame).sorted { $0.minX < $1.minX }
            for (a, b) in zip(frames, frames.dropFirst()) { XCTAssertLessThanOrEqual(a.maxX, b.minX + 0.01, "row \(row)") }
            XCTAssertGreaterThanOrEqual(frames.first!.minX, 0)
            XCTAssertLessThanOrEqual(frames.last!.maxX, 402 + 0.01)
        }
        XCTAssertTrue(KeyboardLayout(width: 466, posture: .cover, splitChoice: KeyboardSplitChoice()).isSplit)
        XCTAssertFalse(turned(split: KeyboardSplitChoice(), field: .numberPad).isSplit)
        XCTAssertFalse(KeyboardLayout(width: 320, pad: .floating, splitChoice: KeyboardSplitChoice()).isSplit)
    }

    /// On the Duo unfolded the gap is the slider's, not Apple's fixed middle.
    func testTheGapSetsTheUnfoldedDuosSplit() {
        func middle(_ gap: CGFloat) -> CGFloat {
            let split = KeyboardLayout(width: 801, posture: .unfoldedWide, windowInset: 75, splitChoice: KeyboardSplitChoice(gap: gap)).split!
            return split.rightEdge - split.leftEdge
        }
        XCTAssertGreaterThan(middle(0.4), middle(0.1) + 150)
    }

    func testSplitKeepsADockedIPadsKeysOnTheSidesAndThumbSized() {
        let pad = KeyboardLayout(width: 1032, pad: .docked(.large), splitChoice: KeyboardSplitChoice(gap: 0.1))
        let split = try! XCTUnwrap(pad.split)
        XCTAssertEqual(split.pitch, SplitGeometry.pitch * KeyboardSplitChoice.maxScale, accuracy: 0.01, "keys stop growing")
        XCTAssertGreaterThan(split.rightEdge - split.leftEdge, 0.1 * 1032, "the middle grows instead of the keys")
    }

    func testEachModeNeedsItsLabSwitchAndTurnsTheOtherOff() {
        let suite = "KeyboardPlacementTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = KeyboardPlacementSettings(defaults: defaults)
        settings.splitOn = true
        XCTAssertNil(settings.split, "off while its lab is")
        settings.splitLab = true
        XCTAssertEqual(settings.split, KeyboardSplitChoice())

        settings.oneHandedOn = true
        XCTAssertNil(settings.oneHanded, "off while its lab is")
        XCTAssertFalse(settings.splitOn, "turning one-handed on turned split off")
        settings.oneHandedLab = true
        settings.oneHandedSide = .left
        settings.oneHandedWidth = 2
        XCTAssertEqual(settings.oneHanded, OneHandedChoice(side: .left, width: OneHandedChoice.widthRange.upperBound))

        settings.splitOn = true
        XCTAssertFalse(settings.oneHandedOn, "and split turned one-handed off")
        XCTAssertNil(settings.oneHanded)
        XCTAssertEqual(settings.split, KeyboardSplitChoice())
    }
}
