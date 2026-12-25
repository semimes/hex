import XCTest
@testable import HEX

/// Settings › Labs › Keyboard setup file: what a file carries and never carries, what an import
/// says it will do, and what it does.
@MainActor
final class KeyboardSetupFileTests: XCTestCase {
    private var suites: [String] = []
    private var mine: UserDefaults!
    private var other: UserDefaults!

    override func setUp() async throws {
        mine = suite()
        other = suite()
    }

    override func tearDown() async throws {
        for name in suites { UserDefaults.standard.removePersistentDomain(forName: name) }
    }

    private func suite() -> UserDefaults {
        let name = "KeyboardSetupFileTests-\(UUID().uuidString)"
        suites.append(name)
        return UserDefaults(suiteName: name)!
    }

    private let signOff = KeyboardMacro(name: "Sign-off", text: "Thanks,\nRares")
    private let shout = KeyboardMacro(name: "Shout", text: "{selection}", script: "function transform(t) { return t + '!' }")
    private let counter = KeyboardPanel(name: "Counter", script: KeyboardPanel.template)
    private let search = AdaptiveRule(name: "Search", field: .search, numberRow: false)
    private let theme = ##"{"format":"hex.keyboard-theme","version":1,"id":"8E1C2B34-0000-4000-8000-000000000001","name":"Dusk","keys":"#223344","returnKey":"#FF8800","labels":"light","material":"gloss"}"##

    /// `mine` with one of everything: a layout whose key runs a macro, in use with a made theme.
    private func fillMine() -> CustomKeyboardLayout {
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty, name: "Mine")
        layout.pages[0].rows?[2].append(.init(output: "sig", action: .macro(signOff.id)))
        CustomLayoutStore(defaults: mine).save(layout)
        LanguageSettings(defaults: mine).setCustomLayout(layout)
        KeyboardMacroStore(defaults: mine).macros = KeyboardMacro.starters + [signOff, shout]
        KeyboardPanelStore(defaults: mine).panels = KeyboardPanel.starters + [counter]
        AdaptiveRuleStore(defaults: mine).rules = [search]
        mine.set(Data("[\(theme)]".utf8), forKey: SavedKeyboardThemes.key)
        mine.set("custom:8E1C2B34-0000-4000-8000-000000000001", forKey: "settings.keyboardTheme")
        let profiles = KeyboardProfileStore(defaults: mine)
        profiles.save(profiles.capture(name: "Travel"))
        return layout
    }

    private func id(_ kind: KeyboardSetupItem.Kind, _ value: String) -> KeyboardSetupItem.ID { .init(kind: kind, value: value) }

    func testAWholeSetupMovesToAnotherDevice() throws {
        let layout = fillMine()
        let sidekick = SidekickSettings(defaults: mine)
        sidekick.isEnabled = true
        sidekick.setOrder([.macros, .script(counter.id), .dictation])
        AdaptiveRuleStore(defaults: mine).isEnabled = true
        let keyboard = FullKeyboardSettings(defaults: mine)
        keyboard.autocorrectStrength = 0.8
        keyboard.keySize = KeyboardKeySize(height: 1.1)
        // Every switch the file carries, away from where it is now.
        let switches: [WritableKeyPath<FullKeyboardSettings, Bool>] = [
            \.isEnabled, \.autocorrect, \.autoCapitalization, \.spatialAutocorrect, \.germanSpatialAutocorrect, \.koreanKeyboard,
            \.keyPopups, \.animateSuggestions, \.haptics, \.suggestSwearWords, \.emojiKey, \.emojiSuggestions,
            \.emojiLettersUnderEmojiKey, \.keyboardThemesEnabled, \.swipeTyping, \.swipeMoreLanguages,
            \.deletesSwipedWordsLetterByLetter, \.twoThumbSelection, \.trackpadHaptics, \.coreHapticsKeyTicks,
            \.hideWordSuggestions, \.hexKeyOnLeft, \.numberRow, \.gboardLayout, \.compactKeyboard,
            \.spaceSwipeSwitchesLanguage, \.compactKeyboardMenu, \.keySizeLab, \.periodComma, \.gboardDelete,
            \.steadySuggestionBar, \.bilingualSpaceLabel, \.hapticFeelPad, \.bilingualSwipe, \.romanianSpatialAutocorrect,
            \.keyFlicks, \.joinsKeyboardWhenUnfolded, \.dvorakPunctuation, \.commaPeriodKeys, \.noCommaKey, \.liveWords,
            \.periodPunctuation, \.emojiFavourites, \.holdSpaceDictates, \.rowOneNumbers, \.quickAccents, \.emojiShortcodes,
            \.customLayouts, \.keyboardProfiles,
        ]
        for path in switches {
            var settings = keyboard
            settings[keyPath: path].toggle()
        }

        let file = try KeyboardSetupFile.read(KeyboardSetupFile.onThisDevice(mine).data())
        let review = KeyboardSetupReview(file, device: .onThisDevice(other))
        XCTAssertEqual(review.overfull(review.suggested), [])
        review.importing(review.suggested).importAll(into: other)

        XCTAssertEqual(KeyboardSetupFile.onThisDevice(other), .onThisDevice(mine), "the same setup on both")
        let moved = FullKeyboardSettings(defaults: other)
        for (index, path) in switches.enumerated() {
            XCTAssertEqual(moved[keyPath: path], keyboard[keyPath: path], "switch \(index)")
        }
        XCTAssertEqual(moved.autocorrectStrength, 0.8)
        XCTAssertEqual(moved.keySize, KeyboardKeySize(height: 1.1))
        XCTAssertEqual(LanguageSettings(defaults: other).customLayoutID(for: .english), layout.id)
        XCTAssertEqual(SidekickSettings(defaults: other).ordered(scripts: [counter]).first?.id, .macros)
        XCTAssertTrue(KeyboardSetupReview(file, device: .onThisDevice(other)).suggested.isEmpty, "nothing left to import")
    }

    func testAFileNeverCarriesWhatYouTypedCopiedOrTaughtHex() throws {
        _ = fillMine()
        let secret = "hunter2"
        KeyboardPanelStore(defaults: mine).setState(#"{"note":"\#(secret)"}"#, of: counter.id)
        let texts = [
            "keyboard.learnedWords", "keyboard.clipboardHistory.groups", "settings.clipboardHistoryRetention",
            "keyboard.typingStats.days", "keyboard.heldDictation", "experiments.signatureText", "settings.dictationLanguage",
        ]
        let switches = [
            "experiments.typingJournal", "experiments.typingLogs", "experiments.typingStats", "experiments.learnPerLanguage",
            "experiments.clipboardHistory", "experiments.clipboardSearchGroups", "experiments.adaptiveTouch",
            "experiments.customVocabulary", "experiments.smartContextAutocorrect",
        ]
        for key in texts { mine.set(secret, forKey: key) }
        for key in switches { mine.set(true, forKey: key) }
        let text = String(decoding: KeyboardSetupFile.onThisDevice(mine).data(), as: UTF8.self)
        XCTAssertFalse(text.contains(secret))
        for key in texts + switches { XCTAssertFalse(text.contains(key), key) }

        // A file that names other keys anyway changes none of them.
        let hostile = #"{"format":"hex.keyboard-setup","version":1,"settings":{"experiments.typingLogs":true,"settings.keyboardNumberRow":false}}"#
        let review = KeyboardSetupReview(try .read(Data(hostile.utf8)), device: .onThisDevice(other))
        review.importing(review.suggested).importAll(into: other)
        XCTAssertNil(other.object(forKey: "experiments.typingLogs"))
        XCTAssertFalse(FullKeyboardSettings(defaults: other).numberRow)
    }

    func testPickingAProfileBringsWhatItTypesOnAndNothingElse() throws {
        let layout = fillMine()
        let file = KeyboardSetupFile.onThisDevice(mine)
        let profile = try XCTUnwrap(file.profiles.first)
        let picked: Set = [id(.profiles, profile.id.uuidString)]
        let needed = file.needed(by: picked)
        XCTAssertEqual(needed, [
            id(.layouts, layout.id.uuidString): "Travel",
            id(.themes, "8E1C2B34-0000-4000-8000-000000000001"): "Travel",
            id(.macros, signOff.id.uuidString): "Mine",
        ], "its layout, the macro that layout's key runs, and its theme")
        let part = file.keeping(picked.union(needed.keys))
        XCTAssertEqual(part.macros, [signOff])
        XCTAssertEqual(part.panels, [])
        XCTAssertEqual(part.rules, [])
        XCTAssertNil(part.settings)
    }

    func testTheReviewSaysWhatIsNewReplacedOrAlreadyHere() throws {
        let store = KeyboardMacroStore(defaults: other)
        var older = shout
        older.name = "Yell"
        store.macros = KeyboardMacro.starters + [older]
        let file = KeyboardSetupFile(
            macros: [signOff, shout, KeyboardMacro.starters[0]], panels: [counter], settings: ["settings.keyboardNumberRow": .bool(false)]
        )
        let review = KeyboardSetupReview(file, device: .onThisDevice(other))
        XCTAssertEqual(
            review.items.map(review.change),
            [.replaces("Settings in use"), .new, .replaces("Yell"), .same, .new]
        )
        XCTAssertEqual(review.settingChanges.map(\.title), ["Number row"])
        XCTAssertEqual(review.settingChanges.map(\.value), ["Off"])
        XCTAssertEqual(review.incoming(review.suggested).filter(\.hasScript).count, 2, "Shout and Counter")

        // Looking changed nothing, and leaving one out keeps yours.
        XCTAssertEqual(store.macros.last?.name, "Yell")
        review.importing(review.suggested.subtracting([id(.macros, shout.id.uuidString)])).importAll(into: other)
        XCTAssertEqual(store.macros.map(\.name), KeyboardMacro.starters.map(\.name) + ["Yell", "Sign-off"])
        XCTAssertEqual(KeyboardPanelStore(defaults: other).panels.last, counter)
    }

    /// A profile's layout you already have, edited since, isn't replaced just because the profile is picked.
    func testAnItemNeededButAlreadyHereIsLeftToYou() throws {
        var layout = fillMine()
        let file = KeyboardSetupFile.onThisDevice(mine)
        layout.name = "Mine, edited"
        CustomLayoutStore(defaults: other).save(layout)
        let review = KeyboardSetupReview(file, device: .onThisDevice(other))
        let profile: Set = [id(.profiles, file.profiles[0].id.uuidString)]
        XCTAssertNil(review.needed(by: profile)[id(.layouts, layout.id.uuidString)])
        review.importing(profile).importAll(into: other)
        XCTAssertEqual(CustomLayoutStore(defaults: other).layouts.map(\.name), ["Mine, edited"])
        XCTAssertEqual(KeyboardProfileStore(defaults: other).profiles.map(\.name), ["Travel"])
    }

    /// Hex keeps 20 panels and would drop the 21st, so an import that doesn't fit is stopped first.
    func testAnImportThatDoesNotFitIsStopped() {
        KeyboardPanelStore(defaults: other).panels = (1...19).map { KeyboardPanel(name: "\($0)", script: "") }
        let two = [counter, KeyboardPanel(name: "Another", script: "")]
        let review = KeyboardSetupReview(KeyboardSetupFile(panels: two), device: .onThisDevice(other))
        XCTAssertEqual(review.overfull(review.suggested), [.panels])
        XCTAssertEqual(review.overfull([id(.panels, counter.id.uuidString)]), [], "one fits")
    }

    func testOlderDamagedAndRepeatedFiles() throws {
        // As Hex wrote it before panels, rules and settings.
        let layout = CustomKeyboardLayout.duplicate(.german, letters: .own, name: "Alt")
        let encoded = String(decoding: try JSONEncoder().encode(layout), as: UTF8.self)
        let old = try KeyboardSetupFile.read(Data(#"{"format":"hex.keyboard-setup","version":1,"layouts":[\#(encoded)],"profiles":[],"themes":[],"macros":[]}"#.utf8))
        let review = KeyboardSetupReview(old, device: .onThisDevice(other))
        review.importing(review.suggested).importAll(into: other)
        XCTAssertEqual(CustomLayoutStore(defaults: other).layouts.map(\.name), ["Alt"])

        // A rule from a later Hex and a nameless panel are left out and counted; a null setting is
        // one never changed.
        let mixed = try KeyboardSetupFile.read(Data(#"""
        {"format":"hex.keyboard-setup","version":1,
         "rules":[{"id":"\#(search.id.uuidString)","name":"Later","isOn":true,"field":"voice"}],
         "panels":[{"id":"\#(counter.id.uuidString)"},
                   {"id":"\#(counter.id.uuidString)","name":"One","script":""},{"id":"\#(counter.id.uuidString)","name":"Two","script":""}],
         "settings":{"settings.keyboardNumberRow":null,"settings.keyboardHexKeyLeft":true,"settings.keyboardTheme":[[1]]}}
        """#.utf8))
        XCTAssertEqual(mixed.skipped, 2)
        XCTAssertEqual(mixed.settings, ["settings.keyboardNumberRow": .unset, "settings.keyboardHexKeyLeft": .bool(true)])
        XCTAssertEqual(mixed.items.map(\.name), ["Settings in use", "One"], "an id once")
        other.set(false, forKey: "settings.keyboardNumberRow")
        mixed.importAll(into: other)
        XCTAssertTrue(FullKeyboardSettings(defaults: other).numberRow, "back to its default")
    }

    func testAPacksFolderListsItsSetupFilesAndRemembersIt() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("packs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try KeyboardSetupFile(macros: [signOff]).data().write(to: directory.appendingPathComponent("Pack 10.json"))
        try Data("{}".utf8).write(to: directory.appendingPathComponent("Pack 2.JSON"))
        try Data("x".utf8).write(to: directory.appendingPathComponent("notes.txt"))
        try Data("x".utf8).write(to: directory.appendingPathComponent(".hidden.json"))
        // As iCloud shows a file it hasn't downloaded.
        try Data("x".utf8).write(to: directory.appendingPathComponent(".Cloud.json.icloud"))
        XCTAssertEqual(
            KeyboardSetupReader.packs(in: directory)?.map(\.lastPathComponent), ["Cloud.json", "Pack 2.JSON", "Pack 10.json"]
        )

        let folder = KeyboardPackFolder(defaults: other)
        XCTAssertTrue(folder.choose(directory))
        let reopened = KeyboardPackFolder(defaults: other)
        await reopened.reload()
        XCTAssertEqual(reopened.name, directory.lastPathComponent)
        XCTAssertEqual(reopened.packs.map(\.name), ["Cloud", "Pack 2", "Pack 10"])
        XCTAssertEqual(reopened.packs[0].contents, .failure(.couldNotOpen))
        XCTAssertEqual(reopened.packs[1].contents, .failure(.refused(.unreadable)))
        XCTAssertEqual(reopened.packs[2].contents, .success(KeyboardSetupFile(macros: [signOff])))

        try FileManager.default.removeItem(at: directory)
        await reopened.reload()
        XCTAssertTrue(reopened.isMissing)
        XCTAssertTrue(reopened.packs.isEmpty)
        reopened.forget()
        XCTAssertFalse(reopened.isChosen)
    }
}
