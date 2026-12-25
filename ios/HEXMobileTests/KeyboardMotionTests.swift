import UIKit
import XCTest
@testable import HEX

/// Settings › Labs › Smooth transitions: off by default, and never in a keystroke's way.
@MainActor
final class KeyboardMotionTests: XCTestCase {
    func testSmoothTransitionsAreOffUntilSwitchedOn() throws {
        let suite = "KeyboardMotionTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FullKeyboardSettings(defaults: defaults)
        XCTAssertFalse(settings.smoothTransitions)
        settings.applyLaunchArguments(["HEX", FullKeyboardSettings.smoothTransitionsLaunchArgument, "on"])
        XCTAssertEqual(defaults.object(forKey: "experiments.smoothTransitions") as? Bool, true)
        settings.applyLaunchArguments(["HEX", FullKeyboardSettings.smoothTransitionsLaunchArgument, "off"])
        XCTAssertFalse(settings.smoothTransitions)
    }

    /// Motion never holds up a key: with the lab on, the keys take touches in the same turn the
    /// emoji panel or Sidekick goes, and a page's keys type in the turn 123 is tapped.
    func testKeysTypeWhileTheKeyboardIsStillDissolving() throws {
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first)
        let target = FixtureTextTarget(text: "")
        let view = FullKeyboardView(model: KeyboardViewModel(), target: target)
        view.frame = CGRect(x: 0, y: 0, width: 402, height: view.preferredHeight)
        window.addSubview(view)
        let was = KeyboardMotion.isOn
        KeyboardMotion.isOn = true
        defer {
            KeyboardMotion.isOn = was
            view.removeFromSuperview()
        }
        view.sidekickOn = true
        view.emojiOverride = true
        view.layoutIfNeeded()
        view.keyboardDidAppear()
        let letter = try XCTUnwrap(view.engine.layout.key(.character("g"))).frame
        let point = CGPoint(x: letter.midX, y: letter.midY)

        view.openEmojiPanel()
        let panel = try XCTUnwrap(view.emojiPanel)
        XCTAssertNotNil(view.layer.animation(forKey: kCATransition), "the lab is on")
        XCTAssertEqual(panel.transform, .identity)
        XCTAssertTrue(try XCTUnwrap(view.hitTest(point, with: nil)).isDescendant(of: panel))
        view.closeEmojiPanel()
        XCTAssertTrue(view.hitTest(point, with: nil) === view.plane)

        view.openSidekick()
        let sidekick = try XCTUnwrap(view.sidekick)
        XCTAssertEqual(sidekick.transform, .identity, "a slide lands on the cell it's over")
        XCTAssertTrue(try XCTUnwrap(view.hitTest(point, with: nil)).isDescendant(of: sidekick))
        view.closeSidekick()
        XCTAssertTrue(view.hitTest(point, with: nil) === view.plane)

        func tap(_ kind: KeyKind) throws {
            let frame = try XCTUnwrap(view.engine.layout.key(kind)).frame
            let point = CGPoint(x: frame.midX, y: frame.midY)
            view.engine.touchBegan(id: 1, at: point)
            view.engine.touchEnded(id: 1, at: point)
        }
        try tap(.layerSwitch(.numbers))
        try tap(.character("@"))
        XCTAssertEqual(target.text, "@")
    }

    /// Growing out of a key leaves the key's own point still and moves the far side the most.
    func testAPanelGrowsOutOfItsKey() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 260)
        let key = CGPoint(x: 370, y: 20)
        let transform = KeyboardMotion.scaling(0.9, about: key, in: bounds)
        // A layer transforms about its middle.
        func drawn(_ point: CGPoint) -> CGPoint {
            let moved = CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY).applying(transform)
            return CGPoint(x: moved.x + bounds.midX, y: moved.y + bounds.midY)
        }
        XCTAssertEqual(drawn(key).x, 370, accuracy: 0.001)
        XCTAssertEqual(drawn(key).y, 20, accuracy: 0.001)
        XCTAssertEqual(drawn(CGPoint(x: 0, y: 260)).x, 37, accuracy: 0.001)
        XCTAssertEqual(drawn(CGPoint(x: 0, y: 260)).y, 236, accuracy: 0.001)
    }
}
