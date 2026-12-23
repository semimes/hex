import XCTest

final class SettingsOverridesUITests: XCTestCase {
    @MainActor
    func testHoldSpaceToDictateOverridesTrackpadControls() {
        let app = launch("settings-experiments")
        let hold = toggle("Hold space to dictate", in: app)
        let selection = toggle("Two-thumb selection", in: app)
        let haptics = toggle("Trackpad haptics", in: app)
        let reason = "Not used while Hold space to dictate is on"

        reveal(hold, in: app, margin: 115)
        let holdSwitch = hold.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        holdSwitch.tap()
        XCTAssertEqual(hold.value as? String, "1")
        reveal(selection, in: app)
        assertOverridden(selection, reason: reason, in: app)
        reveal(haptics, in: app)
        assertOverridden(haptics, reason: reason, in: app)
        capture("labs-trackpad", in: app)

        reveal(hold, in: app, down: false, margin: 115)
        holdSwitch.tap()
        XCTAssertEqual(hold.value as? String, "0")
        reveal(selection, in: app)
        XCTAssertTrue(selection.isEnabled)
        reveal(haptics, in: app)
        XCTAssertTrue(haptics.isEnabled)
        XCTAssertFalse(app.staticTexts[reason].firstMatch.exists)
    }

    @MainActor
    func testVerbatimOverridesFormattingControls() {
        let app = launch("settings-dictation")
        let style = app.buttons.matching(NSPredicate(format: "label IN %@", ["Casual", "Polished", "Verbatim", "Notes"]))
            .firstMatch
        let lists = toggle("Format lists", in: app)
        let cleanup = toggle("Clean up what I say", in: app)
        let reason = "Ignored in Verbatim style"

        XCTAssertTrue(style.waitForExistence(timeout: 10))
        style.tap()
        app.buttons["Verbatim"].tap()
        reveal(lists, in: app)
        assertOverridden(lists, reason: reason, in: app)
        reveal(cleanup, in: app)
        assertOverridden(cleanup, reason: reason, in: app)
        capture("dictation-verbatim", in: app)

        reveal(style, in: app, down: false)
        style.tap()
        app.buttons["Polished"].tap()
        reveal(lists, in: app)
        XCTAssertTrue(lists.isEnabled)
        reveal(cleanup, in: app)
        XCTAssertTrue(cleanup.isEnabled)
        XCTAssertFalse(app.staticTexts[reason].firstMatch.exists)
    }

    @MainActor
    func testTranslationDisablesOnlyIntoField() {
        guard #available(iOS 26.0, *) else { return }
        let app = launch("settings-dictation-on", additionalArguments: ["--experiment-keyboard-parakeet"])
        let intoField = app.buttons["Into field"]
        reveal(intoField, in: app)
        XCTAssertFalse(intoField.isEnabled)
        XCTAssertTrue(app.buttons["In bar"].isEnabled)
        XCTAssertTrue(app.buttons["Off"].firstMatch.isEnabled)
        XCTAssertTrue(app.staticTexts["Into field is off while Translate what I say is on."].exists)
        capture("dictation-live-words", in: app)

        app.buttons["In bar"].tap()
        let translate = toggle("Translate what I say", in: app)
        reveal(translate, in: app, down: false, margin: 115)
        translate.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(translate.value as? String, "0")
        reveal(intoField, in: app)
        XCTAssertTrue(intoField.isEnabled)
        XCTAssertTrue(app.staticTexts["Words can change until you stop"].exists)

        let speech = toggle("Speech model in keyboard", in: app)
        let reason = "Not used while Two-language dictation is on"
        reveal(speech, in: app, margin: 115)
        XCTAssertTrue(speech.isEnabled)
        XCTAssertEqual(speech.value as? String, "1")
        XCTAssertTrue(speech.label.contains(reason) || app.staticTexts[reason].firstMatch.exists)
        speech.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(speech.value as? String, "0")
        assertOverridden(speech, reason: reason, in: app)
        capture("dictation-speech-model", in: app)
    }

    @MainActor
    func testCompactKeyboardOverridesLayoutControls() {
        let app = launch("settings-keyboard-compact-on")
        let numbers = toggle("Number row", in: app)
        reveal(numbers, in: app)
        assertOverridden(numbers, reason: "Not used in Compact keyboard", in: app)
        XCTAssertTrue(app.buttons["Left"].isEnabled)
        XCTAssertTrue(app.buttons["Right"].isEnabled)
        XCTAssertFalse(app.sliders["Number row height"].isEnabled)
        capture("keyboard-compact", in: app)
    }

    @MainActor
    func testTwoLanguageDictationOverridesSpeechModelLiveWords() {
        let app = launch("settings-experiments-on")
        let liveWords = toggle("Live words from the speech model", in: app)
        reveal(liveWords, in: app)
        assertOverridden(liveWords, reason: "Not used while Two-language dictation is on", in: app)
        capture("labs-speech-model", in: app)
    }

    @MainActor
    private func launch(_ scene: String, additionalArguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--snap-state", scene] + additionalArguments
        app.launch()
        return app
    }

    @MainActor
    private func toggle(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, down: Bool = true, margin: CGFloat = 0) {
        let viewport = app.frame.insetBy(dx: 0, dy: margin)
        for _ in 0..<30 {
            if element.isHittable && viewport.contains(CGPoint(x: element.frame.midX, y: element.frame.midY)) { return }
            // A slow drag no longer than the distance left, so a row that comes into view
            // isn't flung past a narrow viewport (a fixed swipe skipped over some rows).
            var dy: CGFloat = down ? -300 : 300
            if element.exists, !element.frame.isEmpty {
                dy = max(-300, min(300, viewport.midY - element.frame.midY))
            }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Could not reveal \(element)")
    }

    @MainActor
    private func assertOverridden(_ control: XCUIElement, reason: String, in app: XCUIApplication) {
        XCTAssertFalse(control.isEnabled)
        XCTAssertTrue(control.label.contains(reason) || app.staticTexts[reason].firstMatch.exists)
    }

    @MainActor
    private func capture(_ name: String, in app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
