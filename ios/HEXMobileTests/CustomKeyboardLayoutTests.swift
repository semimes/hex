import UIKit
import XCTest
@testable import HEX

/// Settings › Keyboard › Layouts and Profiles: custom layouts draw, type, hold and autocorrect
/// as their keys say; profiles and the export file keep and restore a whole setup.
@MainActor
final class CustomKeyboardLayoutTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var runningSystemMajorVersion = 0

    override func setUp() async throws {
        runningSystemMajorVersion = KeyboardLanguage.systemMajorVersion
        KeyboardLanguage.systemMajorVersion = 27
        suiteName = "CustomKeyboardLayoutTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() async throws {
        KeyboardLanguage.systemMajorVersion = runningSystemMajorVersion
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func drawn(_ layout: KeyboardLayout) -> [String] {
        layout.keys.map { "\($0.kind) \($0.label) \($0.frame) \($0.hitFrame)" }
    }

    /// A custom layout's key can be a word: its pop-up shrinks it to fit, and leaves letters alone.
    func testAWordFitsItsPopUp() {
        let font = KeyCalloutView.letterStyle.font
        XCTAssertEqual(font.fitting("W", width: 48), font)
        for word in [".com", "sincerely yo"] {
            let fitted = font.fitting(word, width: 48)
            XCTAssertLessThanOrEqual((word as NSString).size(withAttributes: [.font: fitted]).width, 48.5, word)
        }
    }

    /// A copy nobody edited is key for key the layout it came from, on every page, joined and
    /// split, in languages whose rows differ (11 keys, 12 keys, row 3 of 9).
    func testAnUneditedCopyDrawsLikeItsSource() {
        for (language, letters) in [
            (KeyboardLanguage.english, KeyboardLetterLayout.qwerty), (.english, .azerty), (.german, .own),
            (.russian, .own), (.ukrainian, .own), (.french, .azerty), (.czech, .own),
        ] {
            let copy = CustomKeyboardLayout.duplicate(language, letters: letters)
            for layer in [KeyboardLayer.letters, .numbers, .symbols] {
                for posture in [KeyboardPosture.phone, .unfoldedTall] {
                    let built = KeyboardLayout(width: 402, layer: layer, language: language, letters: letters, posture: posture)
                    let custom = KeyboardLayout(width: 402, layer: layer, language: language, letters: letters, custom: copy, posture: posture)
                    XCTAssertEqual(drawn(custom), drawn(built), "\(language) \(letters) \(layer) \(posture)")
                }
            }
            XCTAssertEqual(copy.sanitized(), copy, "a copy is already clean")
        }
    }

    /// Moved keys type where they now sit, a label shows instead of the output, and a fourth key
    /// moved into row 3 narrows shift and delete rather than spilling past the edge.
    func testEditedRowsDrawWhereTheKeysWereMoved() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        layout.letters[0].swapAt(0, 9) // p first, q last
        layout.letters[1][0].label = "A!"
        layout.letters[2] += [.init(output: "-"), .init(output: "ß")]
        let keys = KeyboardLayout(width: 402, language: .english, custom: layout)
        let p = try XCTUnwrap(keys.key(.character("p")))
        let q = try XCTUnwrap(keys.key(.character("q")))
        let w = try XCTUnwrap(keys.key(.character("w")))
        XCTAssertLessThan(p.frame.maxX, w.frame.minX, "p took q's place at the left")
        XCTAssertGreaterThan(q.frame.minX, w.frame.maxX)
        XCTAssertEqual(keys.key(.character("a"))?.label, "A!")
        XCTAssertEqual(keys.key(.character("s"))?.label, "s")
        let shift = try XCTUnwrap(keys.key(.shift)), delete = try XCTUnwrap(keys.key(.delete))
        let row3 = keys.keys.filter { $0.row == 2 }.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(row3.count, 11, "shift, 9 keys, delete")
        XCTAssertGreaterThan(shift.frame.width, 20)
        XCTAssertLessThanOrEqual(delete.frame.maxX, 402)
        for (left, right) in zip(row3, row3.dropFirst()) {
            XCTAssertLessThan(left.frame.maxX, right.frame.minX + 0.01, "\(left.label) overlaps \(right.label)")
        }
        // The built-in layout is untouched.
        XCTAssertEqual(KeyboardLayout(width: 402).keys.filter { $0.row == 2 }.count, 9)
    }

    /// A top row fills the number row's band on the letters page only, and the keyboard grows
    /// by that band, as Number row does.
    func testATopRowTakesTheNumberRowsBand() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        layout.pages[0].topRow = ["!", "?", "@", "#"].map { .init(output: $0) }
        let target = FixtureTextTarget()
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.width = 402
        engine.configureForField()
        let plain = KeyboardLayout.height(for: .portrait)
        XCTAssertFalse(engine.hasNumberRow)
        engine.customLayout = layout
        XCTAssertTrue(engine.hasNumberRow)
        XCTAssertGreaterThan(KeyboardLayout.height(for: .portrait, numberRow: engine.hasNumberRow), plain)
        XCTAssertEqual(engine.layout.keys.filter(\.isNumberRow).compactMap(\.character), ["!", "?", "@", "#"])
        let bang = try XCTUnwrap(engine.layout.key(.character("!")))
        engine.touchBegan(id: 1, at: CGPoint(x: bang.frame.midX, y: bang.frame.midY))
        engine.touchEnded(id: 1, at: CGPoint(x: bang.frame.midX, y: bang.frame.midY))
        XCTAssertEqual(target.text, "!")
        // A key typing more than one letter capitalizes only its first with shift.
        var dotCom = layout
        dotCom.letters[2].append(.init(output: "th"))
        engine.customLayout = dotCom
        let th = try XCTUnwrap(engine.layout.key(.character("th")))
        engine.shift.shiftDown(now: 0)
        engine.shift.shiftUp()
        XCTAssertEqual(engine.keycapLabel(for: th), "Th")
        engine.touchBegan(id: 2, at: CGPoint(x: th.frame.midX, y: th.frame.midY))
        engine.touchEnded(id: 2, at: CGPoint(x: th.frame.midX, y: th.frame.midY))
        XCTAssertEqual(target.text, "!Th")
        engine.customLayout = layout
        engine.layerState.switchTo(.numbers)
        engine.rebuildLayoutIfNeeded()
        XCTAssertEqual(engine.layout.keys.filter(\.isNumberRow).compactMap(\.character).first, "[", "the 123 page keeps its band, with its own keys")
    }

    /// A key's own alternates replace the language's list when held, in capitals with shift; a
    /// key without its own keeps the language's.
    func testHoldingAKeyOffersItsOwnAlternates() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        let e = try XCTUnwrap(layout.letters[0].firstIndex { $0.output == "e" })
        layout.letters[0][e].alternates = ["€", "ə"]
        layout.letters[1][0].alternates = nil
        let target = FixtureTextTarget()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.width = 402
        engine.configureForField()
        engine.customLayout = layout

        func hold(_ letter: String) throws -> AccentMenu {
            let key = try XCTUnwrap(engine.layout.key(.character(letter)))
            engine.touchBegan(id: 7, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
            XCTAssertTrue(engine.openAccentMenuIfEligible(forTouch: 7))
            return try XCTUnwrap(engine.activeAccentMenu)
        }
        let menu = try hold("e")
        XCTAssertEqual(Set(menu.options), ["e", "€", "ə"])
        let cell = menu.cellFrames[try XCTUnwrap(menu.options.firstIndex(of: "ə"))]
        engine.touchMoved(id: 7, to: CGPoint(x: cell.midX, y: cell.midY))
        engine.touchEnded(id: 7, at: CGPoint(x: cell.midX, y: cell.midY))
        XCTAssertEqual(target.text, "ə")
        engine.shift.shiftDown(now: 0)
        engine.shift.shiftUp()
        XCTAssertEqual(Set(try hold("e").options), ["E", "€", "Ə"])
        engine.cancelAllTouches()
        engine.shift.reset()
        XCTAssertEqual(Set(try hold("a").options), Set(AccentCatalog.options(for: "a", uppercase: false) ?? []), "the language's own")
        engine.cancelAllTouches()
        // A copied list, unchanged, opens the language's callout arranged as Apple's.
        let copied = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        engine.customLayout = copied
        let held = try hold("o").options
        engine.cancelAllTouches()
        engine.customLayout = nil
        XCTAssertEqual(try hold("o").options, held)
    }

    /// The neighbouring-key cost reads the keys where the custom layout put them, and the touch
    /// decoder reads them as drawn: with e and i swapped, bilingual English and Romanian still
    /// correct typos from taps on the moved keys.
    func testAutocorrectReadsTheMovedKeysInBothLanguages() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        let e = try XCTUnwrap(layout.letters[0].firstIndex { $0.output == "e" })
        let i = try XCTUnwrap(layout.letters[0].firstIndex { $0.output == "i" })
        layout.letters[0].swapAt(e, i)
        let coordinates = layout.keyCoordinates
        XCTAssertTrue(AutocorrectEngine.areAdjacentKeys("e", "w"))
        XCTAssertFalse(AutocorrectEngine.areAdjacentKeys("e", "w", coordinates: coordinates), "e moved away from w")
        XCTAssertTrue(AutocorrectEngine.areAdjacentKeys("e", "u", coordinates: coordinates))

        let keys = try XCTUnwrap(TypingDecoder.Keys(layout: KeyboardLayout(width: 393, custom: layout)))
        let built = try XCTUnwrap(TypingDecoder.Keys(layout: KeyboardLayout(width: 393)))
        XCTAssertEqual(try XCTUnwrap(keys.centres["e"]).x, try XCTUnwrap(built.centres["i"]).x, accuracy: 0.01)

        let english = WordListChecker()
        english.valid = ["help", "the", "thank", "you"]
        let autocorrect = AutocorrectEngine(checker: english, learnedWords: LearnedWordsStore(defaults: defaults))
        autocorrect.setLanguage(.english, available: ["en_US"])
        autocorrect.setPartner(.romanian, available: ["en_US"])
        autocorrect.setKeys(.english, letters: .qwerty, custom: coordinates)
        let romanian = try XCTUnwrap(autocorrect.workingPartner)
        XCTAssertNotNil(romanian.layoutCoordinates, "the partner types on the same keys")
        autocorrect.decoder = TypingDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("en")))
        romanian.decoder = TypingDecoder(model: try XCTUnwrap(TypingDecoderModel.bundled("ro")))
        autocorrect.decoderKeys = keys
        autocorrect.addsCapitals = false
        func fix(_ text: String, taps: String) throws -> String? {
            autocorrect.decoderTaps = try taps.map { try XCTUnwrap(keys.centres[$0]) }
            return autocorrect.replacementOnSpace(beforeInput: text, field: .text, autocorrectionType: .default)?.replacement
        }
        XCTAssertEqual(try fix("nu inteleg", taps: "inteleg"), "înțeleg")
        XCTAssertEqual(try fix("please hellp", taps: "hellp"), "help")
        XCTAssertNil(try fix("acum foarte", taps: "foarte"))
    }

    /// The keyboard types on the layout Languages › Layout picked for its language, with English
    /// and Romanian both still read; deleting the layout puts the one it was copied from back.
    func testThePickedLayoutReachesTheKeyboardAndFallsBackWhenDeleted() throws {
        let settings = LanguageSettings(defaults: defaults)
        FullKeyboardSettings(defaults: defaults).customLayouts = true
        settings.keyboardLanguages = [.english, .romanian]
        settings.setLetterLayout(.qwertz, for: .english)
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .azerty)
        layout.letters[0][0].label = "★"
        let store = CustomLayoutStore(defaults: defaults)
        store.save(layout)
        settings.setCustomLayout(layout)
        XCTAssertEqual(settings.customLayout(for: .english), layout)
        XCTAssertEqual(settings.letterLayout(for: .english), .azerty, "the copy's own source, for older readers")
        XCTAssertNil(settings.customLayout(for: .romanian))

        let view = FullKeyboardView(model: KeyboardViewModel(), target: FixtureTextTarget())
        view.languageSettings = settings
        view.frame = CGRect(x: 0, y: 0, width: 393, height: 262)
        view.layoutIfNeeded()
        XCTAssertEqual(view.engine.layout.custom?.id, layout.id)
        XCTAssertEqual(view.engine.keycapLabel(for: try XCTUnwrap(view.engine.layout.key(.character("a")))), "★")
        XCTAssertEqual(view.engine.autocorrect.layoutCoordinates?["a"]?.1, 0, "a leads row 1")
        view.switchLanguage(by: 1)
        XCTAssertNil(view.engine.layout.custom, "Romanian types on its own")

        store.delete(id: layout.id)
        XCTAssertNil(settings.customLayout(for: .english))
        XCTAssertEqual(settings.letterLayout(for: .english), .azerty)
        settings.letterLayouts.forEach { XCTAssertFalse($0.value.hasPrefix("custom:")) }
    }

    /// What a file or an older build saved can't break the keys: blank keys go, rows are three,
    /// and a damaged entry loses only itself.
    func testSavedLayoutsAreCleanedAndOneBadEntryLosesOnlyItself() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        layout.letters = [[.init(output: " "), .init(output: "abcdefghijklmnopq", alternates: ["x", "x", ""])], []]
        layout.name = "  "
        let clean = layout.sanitized()
        XCTAssertEqual(clean.pages.map(\.id), [.letters, .numbers, .symbols], "the three pages, first")
        XCTAssertEqual(clean.letters.count, 3)
        XCTAssertEqual(clean.letters[0].map(\.output), ["abcdefghijkl"])
        XCTAssertEqual(clean.letters[0][0].alternates, ["x"])
        XCTAssertEqual(clean.name, "QWERTY")

        let good = CustomKeyboardLayout.duplicate(.german, letters: .own)
        var array = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode([good])) as? [Any])
        array.append(["id": UUID().uuidString, "name": "From a newer Hex", "language": "tlh", "base": "own", "pages": []])
        defaults.set(try JSONSerialization.data(withJSONObject: array), forKey: CustomLayoutStore.key)
        XCTAssertEqual(CustomLayoutStore(defaults: defaults).layouts.map(\.id), [good.id])
    }

    /// The 123 and #+= pages stay built in until edited, so each device draws its own (the
    /// iPad's 123 page differs from the iPhone's); an edited page is the same everywhere, and its
    /// keys type and hold what they say.
    func testEveryPageIsEditableAndUneditedPagesFollowTheDevice() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        let pad = KeyboardPadPlacement.docked(.mini)
        for layer in [KeyboardLayer.numbers, .symbols] {
            XCTAssertEqual(
                drawn(KeyboardLayout(width: 744, layer: layer, custom: layout, pad: pad)),
                drawn(KeyboardLayout(width: 744, layer: layer, pad: pad)), "the iPad's own \(layer)"
            )
        }
        layout = layout.materialized(.numbers)
        layout.pages[1].rows?[0][0] = .init(output: "½", alternates: ["⅓", "¼"])
        for (width, placement) in [(CGFloat(402), KeyboardPadPlacement?.none), (744, pad)] {
            let keys = KeyboardLayout(width: width, layer: .numbers, custom: layout, pad: placement)
            XCTAssertNotNil(keys.key(.character("½")), "\(width)")
            XCTAssertNil(keys.key(.character("1")), "\(width)")
        }
        let target = FixtureTextTarget()
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.width = 402
        engine.configureForField()
        engine.customLayout = layout
        engine.layerState.switchTo(.numbers)
        engine.rebuildLayoutIfNeeded()
        let half = try XCTUnwrap(engine.layout.key(.character("½")))
        engine.touchBegan(id: 3, at: CGPoint(x: half.frame.midX, y: half.frame.midY))
        XCTAssertTrue(engine.openAccentMenuIfEligible(forTouch: 3))
        XCTAssertEqual(Set(try XCTUnwrap(engine.activeAccentMenu).options), ["½", "⅓", "¼"])
        engine.touchEnded(id: 3, at: CGPoint(x: half.frame.midX, y: half.frame.midY))
        XCTAssertEqual(target.text, "½")
    }

    /// A key opens a page of your own, whose keys type, and a key there goes back to the letters.
    /// The split Duo and a docked iPad draw the page too. A key whose action this Hex doesn't
    /// know types its output.
    func testAKeyOpensAPageOfYourOwn() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        let code = layout.addPage(named: "Code")
        layout.pages[3].rows = [
            ["{", "}"].map { .init(output: $0) },
            [.init(output: "func")],
            [.init(output: "abc", label: "ABC", action: .page(.letters)), .init(output: "?", action: KeyAction(type: "macro-from-the-future"))],
        ]
        layout.letters[2].append(.init(output: "{}", action: .page(code)))
        let saved = try JSONDecoder().decode(CustomKeyboardLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(saved, layout, "pages and actions survive saving")
        XCTAssertEqual(saved.sanitized(), layout)

        let target = FixtureTextTarget()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.width = 402
        engine.configureForField()
        engine.customLayout = layout
        func tap(_ output: String) throws {
            let key = try XCTUnwrap(engine.layout.key(.character(output)), output)
            engine.touchBegan(id: 4, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
            engine.touchEnded(id: 4, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
        }
        try tap("{}")
        XCTAssertEqual(engine.layout.layer, code)
        XCTAssertEqual(target.text, "", "a page key types nothing")
        XCTAssertEqual(engine.layout.key(.layerSwitch(.letters))?.label, "ABC")
        try tap("func")
        try tap("?")
        XCTAssertEqual(target.text, "func?")
        XCTAssertEqual(engine.layout.key(.character("abc"))?.label, "ABC")
        try tap("abc")
        XCTAssertEqual(engine.layout.layer, .letters)
        XCTAssertEqual(target.text, "func?")

        for (posture, pad) in [(KeyboardPosture.unfoldedTall, KeyboardPadPlacement?.none), (.phone, .docked(.mini))] {
            let keys = KeyboardLayout(width: pad == nil ? 402 : 744, layer: code, custom: layout, posture: posture, pad: pad)
            XCTAssertEqual(Set(keys.keys.compactMap(\.character)), ["{", "}", "func", "abc", "?"], "\(posture) \(String(describing: pad))")
        }
        engine.customLayout = nil
        XCTAssertEqual(engine.layout.layer, .letters, "without the layout its page goes")
    }

    /// A key with a macro action runs that macro instead of typing, and types its text when the
    /// macro can't run (Macros off, or the macro deleted).
    func testAKeyRunsAMacro() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        let date = KeyboardMacro.starters[0].id
        layout.letters[2].append(.init(output: "date", label: "Date", action: .macro(date)))
        XCTAssertEqual(layout.macroIDs, [date])
        let saved = try JSONDecoder().decode(CustomKeyboardLayout.self, from: JSONEncoder().encode(layout))
        XCTAssertEqual(saved.sanitized(), layout, "the macro action survives saving")

        let target = FixtureTextTarget()
        target.autocapitalizationType = UITextAutocapitalizationType.none
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.width = 402
        engine.configureForField()
        engine.customLayout = layout
        var ran: [UUID] = []
        var runs = true
        engine.runsMacro = { ran.append($0); return runs }
        let key = try XCTUnwrap(engine.layout.key(.character("date")))
        XCTAssertEqual(key.label, "Date")
        func tap() {
            engine.touchBegan(id: 5, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
            engine.touchEnded(id: 5, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
        }
        tap()
        XCTAssertEqual(ran, [date])
        XCTAssertEqual(target.text, "", "the macro types, not the key")
        runs = false
        tap()
        XCTAssertEqual(target.text, "date", "a macro it can't run types the key")
    }

    /// A docked iPad types on the custom letters, with Apple's two-symbol keys after row 3.
    func testADockedIPadTypesOnCustomLetters() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        layout.letters[0].swapAt(0, 9)
        let keys = KeyboardLayout(width: 744, custom: layout, pad: .docked(.mini))
        let row1 = keys.keys.filter { $0.row == 0 && $0.character != nil }.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(row1.first?.character, "p")
        XCTAssertEqual(row1.last?.character, "q")
        let row3 = keys.keys.filter { $0.row == 2 && $0.character != nil }.sorted { $0.frame.minX < $1.frame.minX }
        XCTAssertEqual(row3.suffix(2).map(\.shifted), ["!", "?"])
    }

    /// A docked iPad draws a custom layout's top row above row 1, growing upward, and a touch
    /// on a band key types it; the Number row switch alone still adds nothing there.
    func testADockedIPadDrawsACustomTopRow() throws {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty)
        layout.pages[0].topRow = ["!", "?", "@", "#"].map { .init(output: $0) }
        let plain = KeyboardLayout(width: 744, custom: layout, pad: .docked(.mini))
        let banded = KeyboardLayout(width: 744, custom: layout, pad: .docked(.mini), numberRow: true)
        XCTAssertEqual(banded.keys.filter(\.isNumberRow).compactMap(\.character), ["!", "?", "@", "#"])
        XCTAssertEqual(banded.totalHeight - plain.totalHeight, banded.metrics.numberRowPitch, accuracy: 0.01)
        let q = try XCTUnwrap(plain.key(.character("q"))), bandQ = try XCTUnwrap(banded.key(.character("q")))
        XCTAssertEqual(bandQ.frame.minY - q.frame.minY, banded.metrics.numberRowPitch, accuracy: 0.01, "row 1 moves down by the band")
        let at = try XCTUnwrap(banded.key(.character("@")))
        XCTAssertLessThanOrEqual(at.hitFrame.maxY, bandQ.hitFrame.minY + 0.01, "the band's targets stop where row 1's start")

        let target = FixtureTextTarget()
        let engine = FullKeyboardEngine(suggestionExecution: .immediate, target: target)
        engine.pad = .docked(.mini)
        engine.width = 744
        engine.configureForField()
        engine.showsNumberRow = true
        XCTAssertFalse(engine.hasNumberRow, "the switch stays iPhone-only")
        engine.customLayout = layout
        XCTAssertTrue(engine.hasNumberRow)
        let key = try XCTUnwrap(engine.layout.key(.character("@")))
        engine.touchBegan(id: 1, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
        engine.touchEnded(id: 1, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
        XCTAssertEqual(target.text, "@")
    }

    /// Settings › Labs › Custom layouts off: the keys type on the layout the copy came from,
    /// and the layout and its choice stay saved for when it's back on.
    func testTurningTheLabOffKeepsWhatYouMade() {
        let settings = LanguageSettings(defaults: defaults)
        let keyboard = FullKeyboardSettings(defaults: defaults)
        let layout = CustomKeyboardLayout.duplicate(.english, letters: .dvorak)
        CustomLayoutStore(defaults: defaults).save(layout)
        settings.setCustomLayout(layout)
        XCTAssertFalse(keyboard.customLayouts, "off by default")
        XCTAssertFalse(keyboard.keyboardProfiles, "off by default")
        XCTAssertNil(settings.customLayout(for: .english))
        XCTAssertEqual(settings.letterLayout(for: .english), .dvorak, "the built-in layout it came from")
        keyboard.customLayouts = true
        XCTAssertEqual(settings.customLayout(for: .english)?.id, layout.id)
        keyboard.customLayouts = false
        XCTAssertEqual(CustomLayoutStore(defaults: defaults).layouts.map(\.id), [layout.id])
        XCTAssertEqual(settings.customLayoutID(for: .english), layout.id)
    }

    /// A profile captures the keyboard's setup, and applying it restores each setting it kept,
    /// clears one that was unset, leaves one it never kept, and never writes a key outside the list.
    func testAProfileRestoresTheSetupItSaved() throws {
        let settings = LanguageSettings(defaults: defaults)
        let keyboard = FullKeyboardSettings(defaults: defaults)
        let profiles = KeyboardProfileStore(defaults: defaults)
        keyboard.customLayouts = true
        let layout = CustomKeyboardLayout.duplicate(.english, letters: .dvorak)
        CustomLayoutStore(defaults: defaults).save(layout)

        settings.keyboardLanguages = [.english, .romanian]
        settings.setCustomLayout(layout)
        keyboard.numberRow = true
        keyboard.hapticFeel = KeyHapticFeel(intensity: 0.7, sharpness: 0.5)
        let work = profiles.capture(name: "Work")
        profiles.save(work)
        XCTAssertEqual(work.customLayoutIDs, [layout.id])
        XCTAssertNil(work.settings["settings.keyboardGboardLayout"].flatMap { $0 == .unset ? nil : $0 })

        settings.keyboardLanguages = [.german]
        settings.setLetterLayout(.qwerty, for: .english)
        keyboard.numberRow = false
        keyboard.hapticFeel = KeyHapticFeel(intensity: 0.3, sharpness: 0.5)
        keyboard.gboardLayout = false
        defaults.set("kept", forKey: "keyboard.notInProfiles")
        var tampered = work
        tampered.settings["keyboard.notInProfiles"] = .string("changed")
        tampered.settings.removeValue(forKey: "settings.keyboardHapticIntensity")
        profiles.apply(tampered)

        XCTAssertEqual(settings.keyboardLanguages, [.english, .romanian])
        XCTAssertEqual(settings.customLayout(for: .english)?.id, layout.id)
        XCTAssertTrue(keyboard.numberRow)
        XCTAssertTrue(keyboard.gboardLayout, "unset when saved: back to its default, on")
        XCTAssertEqual(keyboard.hapticFeel.intensity, 0.3, accuracy: 0.001, "a key the profile doesn't hold stays")
        XCTAssertEqual(defaults.string(forKey: "keyboard.notInProfiles"), "kept")
        XCTAssertEqual(profiles.activeID, work.id)
    }

    /// Applying a profile turns on the Labs switches its setup needs and leaves the rest alone:
    /// Custom layouts for its layout, Key colors for its theme, never one turned off.
    func testAProfileTurnsOnTheLabsItUses() throws {
        let settings = LanguageSettings(defaults: defaults)
        let keyboard = FullKeyboardSettings(defaults: defaults)
        let profiles = KeyboardProfileStore(defaults: defaults)
        keyboard.customLayouts = true
        let layout = CustomKeyboardLayout.duplicate(.english, letters: .dvorak)
        CustomLayoutStore(defaults: defaults).save(layout)
        settings.setCustomLayout(layout)
        // A preset theme as saved, which reads the same before and after themes you make (#35).
        defaults.set("navy", forKey: "settings.keyboardTheme")
        let mine = profiles.capture(name: "Mine")
        settings.setLetterLayout(.qwerty, for: .english)
        keyboard.keyboardTheme = .automatic
        let plain = profiles.capture(name: "Plain")

        keyboard.customLayouts = false
        keyboard.keyboardThemesEnabled = false
        keyboard.deletesSwipedWordsLetterByLetter = true
        profiles.apply(plain)
        XCTAssertFalse(keyboard.customLayouts, "a built-in layout needs no lab")
        XCTAssertFalse(keyboard.keyboardThemesEnabled)
        profiles.apply(mine)
        XCTAssertTrue(keyboard.customLayouts)
        XCTAssertTrue(keyboard.keyboardThemesEnabled)
        XCTAssertEqual(settings.customLayout(for: .english)?.id, layout.id, "its layout types, not the one it came from")
        XCTAssertTrue(keyboard.deletesSwipedWordsLetterByLetter, "a lab it doesn't use stays as it was")
        profiles.apply(plain)
        XCTAssertTrue(keyboard.customLayouts, "switching away never turns a lab off")

        // One-handed or Split turns on its own lab and puts that mode back.
        let placement = KeyboardPlacementSettings(defaults: defaults)
        placement.oneHandedOn = true
        let oneHanded = profiles.capture(name: "One hand")
        placement.oneHandedOn = false
        placement.splitOn = true
        let split = profiles.capture(name: "Split")
        placement.splitOn = false
        placement.oneHandedLab = false
        placement.splitLab = false
        profiles.apply(oneHanded)
        XCTAssertTrue(placement.oneHandedLab)
        XCTAssertTrue(placement.oneHandedOn)
        XCTAssertFalse(placement.splitLab, "only the mode it has on")
        profiles.apply(split)
        XCTAssertTrue(placement.splitLab)
        XCTAssertTrue(placement.splitOn)
        XCTAssertFalse(placement.oneHandedOn, "the split profile has one-handed off")

        // Keys of a size other than Apple's turn on Key size; Apple's size doesn't.
        keyboard.keySize = .standard
        let standard = profiles.capture(name: "Standard")
        keyboard.keySize = KeyboardKeySize.Preset.roomy.size
        let roomy = profiles.capture(name: "Roomy")
        keyboard.keySizeLab = false
        profiles.apply(standard)
        XCTAssertFalse(keyboard.keySizeLab)
        profiles.apply(roomy)
        XCTAssertTrue(keyboard.keySizeLab)
        XCTAssertEqual(keyboard.activeKeySize, KeyboardKeySize.Preset.roomy.size)

        // A layout whose keys run a macro turns on Macros.
        var withMacro = layout
        withMacro.letters[2].append(.init(output: "d", label: "Date", action: .macro(KeyboardMacro.starters[0].id)))
        CustomLayoutStore(defaults: defaults).save(withMacro)
        keyboard.macros = false
        profiles.apply(plain)
        XCTAssertFalse(keyboard.macros)
        profiles.apply(mine)
        XCTAssertTrue(keyboard.macros)

        // A pinned Sidekick turns on Sidekick; a floating one doesn't.
        let sidekick = SidekickSettings(defaults: defaults)
        sidekick.placement = .floating
        let automatic = profiles.capture(name: "Automatic")
        sidekick.placement = .beside
        let beside = profiles.capture(name: "Beside")
        sidekick.isEnabled = false
        profiles.apply(automatic)
        XCTAssertFalse(sidekick.isEnabled)
        profiles.apply(beside)
        XCTAssertTrue(sidekick.isEnabled)
        XCTAssertEqual(defaults.string(forKey: "keyboard.sidekick.placement"), SidekickPlacement.beside.rawValue)
    }

    /// One file carries a profile and the layouts it types on; reading it back gives the same,
    /// and files that aren't Hex's or come from a newer Hex are refused.
    func testTheSetupFileRoundTripsAndRefusesOthers() throws {
        let store = CustomLayoutStore(defaults: defaults)
        let used = CustomKeyboardLayout.duplicate(.english, letters: .qwerty, name: "Mine")
        let unused = CustomKeyboardLayout.duplicate(.german, letters: .own)
        store.save(used)
        store.save(unused)
        LanguageSettings(defaults: defaults).setCustomLayout(used)
        let profile = KeyboardProfileStore(defaults: defaults).capture(name: "Travel")
        let file = KeyboardSetupFile.exporting(profiles: [profile], layouts: store)
        XCTAssertEqual(file.layouts.map(\.id), [used.id], "only the layouts the profile uses")

        let read = try KeyboardSetupFile.read(file.data())
        XCTAssertEqual(read, file)
        let elsewhere = UserDefaults(suiteName: suiteName + ".import")!
        defer { elsewhere.removePersistentDomain(forName: suiteName + ".import") }
        FullKeyboardSettings(defaults: elsewhere).customLayouts = true
        read.importInto(layouts: CustomLayoutStore(defaults: elsewhere), profiles: KeyboardProfileStore(defaults: elsewhere))
        KeyboardProfileStore(defaults: elsewhere).apply(try XCTUnwrap(KeyboardProfileStore(defaults: elsewhere).profiles.first))
        XCTAssertEqual(LanguageSettings(defaults: elsewhere).customLayout(for: .english)?.name, "Mine")

        // A profile with a theme you made carries that theme, and only it; importing replaces by id.
        let theme = ##"{"format":"hex.keyboard-theme","version":1,"id":"T1","name":"Dusk","keys":"#223344","returnKey":"#FF8800","labels":"light","material":"gloss"}"##
        let other = ##"{"format":"hex.keyboard-theme","version":1,"id":"T2","name":"Other","keys":"#000000"}"##
        defaults.set(Data("[\(theme),\(other)]".utf8), forKey: SavedKeyboardThemes.key)
        defaults.set("custom:T1", forKey: "settings.keyboardTheme")
        let themed = KeyboardProfileStore(defaults: defaults).capture(name: "Dusk")
        let themedFile = try KeyboardSetupFile.read(KeyboardSetupFile.exporting(profiles: [themed], layouts: store).data())
        XCTAssertEqual(themedFile.themes.map { $0["name"] }, ["Dusk"])
        elsewhere.set(Data(#"[{"format":"hex.keyboard-theme","version":1,"id":"T1","name":"Old"}]"#.utf8), forKey: SavedKeyboardThemes.key)
        themedFile.importInto(layouts: CustomLayoutStore(defaults: elsewhere), profiles: KeyboardProfileStore(defaults: elsewhere))
        let imported = SavedKeyboardThemes(defaults: elsewhere).themes
        XCTAssertEqual(imported.map { $0["name"] }, ["Dusk"], "replaced by id, not added")
        XCTAssertEqual(imported.first, try JSONDecoder().decode(SetupJSON.self, from: Data(theme.utf8)), "every field kept")

        // A layout whose keys run a macro carries that macro, and importing adds it by id.
        var macroLayout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty, name: "Signed")
        let signOff = KeyboardMacro(name: "Sign-off", text: "Thanks,\nRares")
        KeyboardMacroStore(defaults: defaults).macros = KeyboardMacro.starters + [signOff]
        macroLayout.letters[2].append(.init(output: "sig", action: .macro(signOff.id)))
        store.save(macroLayout)
        LanguageSettings(defaults: defaults).setCustomLayout(macroLayout)
        let signed = KeyboardProfileStore(defaults: defaults).capture(name: "Signed")
        let macroFile = try KeyboardSetupFile.read(KeyboardSetupFile.exporting(profiles: [signed], layouts: store).data())
        XCTAssertEqual(macroFile.macros, [signOff], "only the macros its keys run")
        let fresh = UserDefaults(suiteName: suiteName + ".macros")!
        defer { fresh.removePersistentDomain(forName: suiteName + ".macros") }
        macroFile.importInto(layouts: CustomLayoutStore(defaults: fresh), profiles: KeyboardProfileStore(defaults: fresh))
        XCTAssertEqual(KeyboardMacroStore(defaults: fresh).macros.map(\.id), KeyboardMacro.starters.map(\.id) + [signOff.id], "added beside the starters")

        XCTAssertThrowsError(try KeyboardSetupFile.read(Data("{}".utf8)))
        XCTAssertThrowsError(try KeyboardSetupFile.read(Data(#"{"format":"hex.keyboard-setup","version":99}"#.utf8))) {
            XCTAssertEqual($0 as? KeyboardSetupFile.ImportError, .newerVersion)
        }
        XCTAssertThrowsError(try KeyboardSetupFile.read(Data(#"{"format":"hex.keyboard-setup","version":1}"#.utf8))) {
            XCTAssertEqual($0 as? KeyboardSetupFile.ImportError, .empty)
        }
    }
}

/// The letters page's rows, which most tests edit.
private extension CustomKeyboardLayout {
    var letters: [[Key]] {
        get { pages[0].rows ?? [] }
        set { pages[0].rows = newValue }
    }
}

/// A dictionary of only `valid`'s words.
private final class WordListChecker: TextChecking {
    var valid: Set<String> = []
    func isWordValid(_ word: String) -> Bool { valid.contains(word.lowercased()) }
    func guesses(for word: String) -> [String] { [] }
    func completions(for prefix: String) -> [String] { [] }
}
