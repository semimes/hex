import CoreGraphics
import XCTest
@testable import HEX

/// Settings › Keyboard › Gboard layout and the Hex menu's Compact keyboard.
final class KeyboardLayoutGboardTests: XCTestCase {
    private var runningSystemMajorVersion = 0

    override func setUp() {
        super.setUp()
        runningSystemMajorVersion = KeyboardLanguage.systemMajorVersion
        KeyboardLanguage.systemMajorVersion = 27
    }

    override func tearDown() {
        KeyboardLanguage.systemMajorVersion = runningSystemMajorVersion
        super.tearDown()
    }

    private func layouts(gboard: Bool = true, compact: Bool = false, numberRow: Bool = true) -> [KeyboardLayout] {
        var all: [KeyboardLayout] = []
        for (width, size) in [(CGFloat(375), KeyboardPhoneSize.homeButton), (402, .regular), (440, .large)] {
            for layer in [KeyboardLayer.letters, .numbers, .symbols] {
                for field in [KeyboardFieldKind.text, .url, .email, .webSearch] {
                    for emoji in [false, true] {
                        all.append(KeyboardLayout(
                            width: width, layer: layer, field: field, showsGlobe: size == .homeButton, showsEmoji: emoji,
                            phoneSize: size, numberRow: numberRow,
                            commaPeriodKeys: true, gboard: gboard, compact: compact
                        ))
                    }
                }
            }
        }
        all.append(KeyboardLayout(
            width: 874, orientation: .landscape, horizontalInset: 62,
            numberRow: numberRow,
            commaPeriodKeys: true, gboard: gboard, compact: compact
        ))
        return all
    }

    private func describe(_ layout: KeyboardLayout) -> String {
        "\(layout.width) \(layout.orientation) \(layout.layer) \(layout.field) emoji \(layout.showsEmoji)"
    }

    func testGboardSymbolPagesFlankTheSpaceBarWithPunctuation() throws {
        for layout in layouts() + layouts(compact: true) where layout.layer != .letters {
            let row = layout.keys.filter { $0.row == 3 }.sorted { $0.frame.minX < $1.frame.minX }
            let space = try XCTUnwrap(row.firstIndex { $0.kind == .space })
            XCTAssertGreaterThan(row.count, 4, describe(layout))
            XCTAssertEqual(row.indices.contains(space - 1) ? row[space - 1].character : nil, ",", describe(layout))
            XCTAssertEqual(row.indices.contains(space + 1) ? row[space + 1].character : nil, ".", describe(layout))
            XCTAssertEqual(layout.keys.filter { $0.character == "." }.count, 1)
            XCTAssertEqual(layout.keys.filter { $0.character == "," }.count, 1)
        }
        let numbers = KeyboardLayout(width: 402, layer: .numbers, gboard: true)
        let symbols = KeyboardLayout(width: 402, layer: .symbols, gboard: true)
        XCTAssertEqual(numbers.key(.character("@"))?.row, 1)
        XCTAssertEqual(symbols.key(.character("√"))?.row, 0)
        XCTAssertEqual(symbols.key(.character("™"))?.row, 2)
        XCTAssertNil(KeyboardLayout(width: 402, layer: .numbers).keys.first { $0.row == 3 && $0.character == "," })
    }

    /// Rares: "I have an emoji. The gboard layout yk": 123, emoji, space, period, return in every
    /// field. Search keeps that row; email's @ and a web address's / stand left of the space bar,
    /// where Gboard's comma is, so 123, emoji, the period and return never move.
    func testGboardFieldsKeepThePeriodBesideReturn() throws {
        for width in [CGFloat(375), 402, 440] {
            func at(_ key: KeyboardKey?) -> [CGFloat] {
                key.map { [$0.frame.minX, $0.frame.width].map { ($0 * 100).rounded() } } ?? []
            }
            func row(_ field: KeyboardFieldKind) -> [KeyboardKey] {
                KeyboardLayout(width: width, field: field, showsEmoji: true, numberRow: true, commaPeriodKeys: true, noCommaKey: true, gboard: true)
                    .keys.filter { $0.row == 3 }.sorted { $0.frame.minX < $1.frame.minX }
            }
            let text = row(.text)
            XCTAssertEqual(text.map(\.label), ["123", "emoji", "space", ".", "return"])
            XCTAssertEqual(row(.webSearch).map(at), text.map(at), "search: \(width)")
            for (field, extra) in [(KeyboardFieldKind.email, "@"), (.url, "/")] {
                let keys = row(field)
                XCTAssertEqual(keys.map(\.label), ["123", "emoji", extra, "space", ".", "return"], "\(field) \(width)")
                for label in ["123", "emoji", ".", "return"] {
                    XCTAssertEqual(at(keys.first { $0.label == label }), at(text.first { $0.label == label }), "\(field) \(label) \(width)")
                }
            }
        }
    }

    func testGboardLetterHintsHideDigitsWhenTheNumberRowIsVisible() {
        for language in [KeyboardLanguage.english, .romanian] {
            let layout = KeyboardLayout(width: 402, language: language, gboard: true)
            XCTAssertEqual(layout.key(.character("q"))?.hint, "1")
            XCTAssertEqual(layout.key(.character("a"))?.hint, "@")
            XCTAssertEqual(layout.key(.character("m"))?.hint, "/")
            let numbered = KeyboardLayout(width: 402, language: language, numberRow: true, gboard: true)
            XCTAssertNil(numbered.key(.character("q"))?.hint)
            XCTAssertEqual(numbered.key(.character("a"))?.hint, "@")
        }
        XCTAssertNil(KeyboardLayout(width: 402).key(.character("a"))?.hint)
        XCTAssertFalse(KeyboardLayout(width: 402, letters: .dvorak, gboard: true).keys.contains { $0.hint != nil })
    }

    /// Gboard's rows: shift and delete a pitch and a half wide, so z sits under s and m's right
    /// edge meets k's; 123 and return as wide as shift; every other bottom-row key a letter wide.
    func testGboardRowsUseAPitchAndAHalfForTheirModifiers() throws {
        for layout in layouts() where layout.layer == .letters {
            let label = describe(layout)
            XCTAssertTrue(layout.metrics.gboard, label)
            let pitch = layout.letterWidth + layout.metrics.gap
            let shift = try XCTUnwrap(layout.key(.shift))
            let delete = try XCTUnwrap(layout.key(.delete))
            XCTAssertEqual(shift.frame.width, 1.5 * pitch - layout.metrics.gap, accuracy: 0.001, label)
            XCTAssertEqual(delete.frame.width, shift.frame.width, accuracy: 0.001, label)
            XCTAssertEqual(try XCTUnwrap(layout.key(.character("z"))).frame.minX, try XCTUnwrap(layout.key(.character("s"))).frame.minX, accuracy: 0.001, label)
            XCTAssertEqual(try XCTUnwrap(layout.key(.character("m"))).frame.maxX, try XCTUnwrap(layout.key(.character("k"))).frame.maxX, accuracy: 0.001, label)
            let pageKey = try XCTUnwrap(layout.key(.layerSwitch(.numbers)))
            let returnKey = try XCTUnwrap(layout.key(.returnKey))
            XCTAssertEqual(pageKey.frame.width, shift.frame.width, accuracy: 0.001, label)
            XCTAssertEqual(returnKey.frame.width, shift.frame.width, accuracy: 0.001, label)
            XCTAssertEqual(returnKey.frame.maxX, layout.width - layout.horizontalInset - layout.metrics.side, accuracy: 0.001, label)
            for key in layout.keys where key.row == 3 && ![.space, .returnKey, .layerSwitch(.numbers)].contains(key.kind) {
                XCTAssertEqual(key.frame.width, layout.letterWidth, accuracy: 0.001, "\(label) \(key.label)")
            }
            if layout.field == .text {
                XCTAssertNotNil(layout.key(.character(",")), label)
                XCTAssertNotNil(layout.key(.character(".")), label)
            }
        }
    }

    /// Gboard layout keeps iOS's look: Apple's keycaps, gaps, corners and height, with only
    /// the rows Gboard's; the number row stays.
    func testGboardLayoutKeepsApplesLook() {
        let apple = KeyboardLayout(width: 402, numberRow: true)
        let gboard = KeyboardLayout(width: 402, numberRow: true, gboard: true)
        XCTAssertEqual(gboard.metrics.keyHeight, apple.metrics.keyHeight)
        XCTAssertEqual(gboard.metrics.gap, apple.metrics.gap)
        XCTAssertEqual(gboard.metrics.side, apple.metrics.side)
        XCTAssertEqual(gboard.metrics.cornerRadius, apple.metrics.cornerRadius)
        XCTAssertEqual(gboard.totalHeight, apple.totalHeight, accuracy: 0.001)
        XCTAssertEqual(gboard.letterWidth, apple.letterWidth, accuracy: 0.001)
        XCTAssertNotEqual(gboard.key(.shift)?.frame.width, apple.key(.shift)?.frame.width, "Gboard's rows")
        XCTAssertTrue(gboard.hasNumberRow)
        XCTAssertEqual(gboard.metrics.stripArea, apple.metrics.stripArea, accuracy: 0.001, "the strip stays put")
        // The iPad and the Duo keep Apple's rows.
        XCTAssertEqual(KeyboardLayout(width: 834, pad: .docked(.medium), gboard: true).keys, KeyboardLayout(width: 834, pad: .docked(.medium)).keys)
        XCTAssertEqual(
            KeyboardLayout(width: 452, posture: .cover, windowInset: 7, gboard: true).keys,
            KeyboardLayout(width: 452, posture: .cover, windowInset: 7).keys
        )
    }

    /// Settings › Keyboard › Number row height: the row's pitch as a share of a letter row's,
    /// from 0.6 to a whole row; every row below it stays put and the keyboard grows by the
    /// difference.
    func testTheNumberRowHeightIsAdjustable() {
        let usual = KeyboardLayout(width: 402, numberRow: true, gboard: true)
        let whole = KeyboardLayout(width: 402, numberRow: true, gboard: true, numberRowRatio: 1)
        let low = KeyboardLayout(width: 402, numberRow: true, gboard: true, numberRowRatio: 0.6)
        let m = usual.metrics
        XCTAssertEqual(usual.metrics.numberRowHeight, 0.85 * (m.keyHeight + m.rowGap) - m.rowGap, accuracy: 0.001)
        XCTAssertEqual(whole.metrics.numberRowHeight, m.keyHeight, accuracy: 0.001, "a whole row's keycaps")
        XCTAssertEqual(low.metrics.numberRowHeight, 0.6 * (m.keyHeight + m.rowGap) - m.rowGap, accuracy: 0.001)
        XCTAssertEqual(whole.totalHeight - usual.totalHeight, 0.15 * (m.keyHeight + m.rowGap), accuracy: 0.001)
        XCTAssertEqual(
            KeyboardLayout(width: 402, numberRow: true, numberRowRatio: 2).metrics.numberRowHeight,
            whole.metrics.numberRowHeight, accuracy: 0.001, "clamped to a whole row"
        )
        for layout in [usual, whole, low] {
            XCTAssertEqual(
                layout.key(.character("q"))!.frame.maxY - layout.totalHeight,
                usual.key(.character("q"))!.frame.maxY - usual.totalHeight, accuracy: 0.001, "row 1 keeps its place from the bottom"
            )
        }
        XCTAssertEqual(
            KeyboardLayout.height(for: .portrait, numberRow: true, gboard: true, numberRowRatio: 1), whole.totalHeight, accuracy: 0.001
        )
    }

    /// Every point of the touch area is exactly one key's, Gboard or compact, on every page.
    func testGboardAndCompactTargetsTile() {
        var generator = SystemRandomNumberGenerator()
        for layout in layouts() + layouts(compact: true) + layouts(gboard: false, compact: true) {
            let area = layout.touchAreaFrame
            for _ in 0..<300 {
                let point = CGPoint(
                    x: CGFloat.random(in: 0..<layout.width, using: &generator),
                    y: CGFloat.random(in: area.minY..<area.maxY, using: &generator)
                )
                let hits = layout.keys.filter { $0.takes(point) }
                // Apple's emoji key keeps its dead margins on Apple's rows.
                if layout.metrics.gboard || layout.key(.emoji) == nil {
                    XCTAssertEqual(hits.count, 1, "\(describe(layout)) at \(point): \(hits.map(\.label))")
                } else {
                    XCTAssertLessThanOrEqual(hits.count, 1, "\(describe(layout)) at \(point)")
                }
            }
        }
    }

    /// Compact keyboard has no strip or number row and keeps a separate Hex key beside space.
    func testCompactKeyboardDropsTheStripAndTheNumberRow() throws {
        for layout in layouts(compact: true) + layouts(gboard: false, compact: true) where layout.orientation == .portrait {
            let label = describe(layout)
            XCTAssertEqual(layout.metrics.stripHeight, 0, label)
            XCTAssertFalse(layout.hasNumberRow, label)
            let hex = try XCTUnwrap(layout.key(.hex), label)
            let space = try XCTUnwrap(layout.key(.space), label)
            XCTAssertEqual(hex.row, 3, label)
            XCTAssertEqual(layout.hexPlacement, .rightOfSpace, label)
            XCTAssertGreaterThan(hex.frame.minX, space.frame.maxX, label)
            XCTAssertFalse(hex.frame.intersects(space.frame), label)
            XCTAssertLessThan(layout.totalHeight, KeyboardLayout(width: layout.width, numberRow: true, gboard: layout.metrics.gboard).totalHeight, label)
        }
        XCTAssertEqual(
            KeyboardLayout.height(for: .portrait, numberRow: true, gboard: true, compact: true),
            KeyboardLayout(width: 402, numberRow: true, gboard: true, compact: true).totalHeight
        )
        let leading = KeyboardLayout(width: 402, hexPlacement: .stripLeading, gboard: true, compact: true)
        XCTAssertEqual(leading.hexPlacement, .leftOfSpace)
        XCTAssertLessThan(try XCTUnwrap(leading.key(.hex)).frame.maxX, try XCTUnwrap(leading.key(.space)).frame.minX)
    }

    /// A number pad keeps the strip, where its Hex key is, and fits its keys under it in the
    /// compact keyboard's height; so does the strip that dictation or a panel brings back.
    func testCompactKeyboardKeepsTheStripWhereItIsNeeded() throws {
        let height = KeyboardLayout.height(for: .portrait, gboard: true, compact: true)
        let pad = KeyboardLayout(width: 402, field: .numberPad, gboard: true, compact: true, availableHeight: height)
        XCTAssertGreaterThan(pad.metrics.stripHeight, 0)
        XCTAssertLessThan(try XCTUnwrap(pad.key(.hex)).row, 0, "in the strip")
        XCTAssertLessThanOrEqual(pad.totalHeight, height + 0.5)
        let shown = KeyboardLayout(width: 402, gboard: true, compact: false, availableHeight: height)
        XCTAssertGreaterThan(shown.metrics.stripHeight, 0)
        XCTAssertLessThanOrEqual(shown.totalHeight, height + 0.5)
        XCTAssertLessThan(try XCTUnwrap(shown.key(.hex)).row, 0, "the Hex key returns to the strip")
        // An iPad and the Duo keep their strip and its Hex key.
        for layout in [
            KeyboardLayout(width: 320, pad: .floating, compact: true),
            KeyboardLayout(width: 452, posture: .cover, windowInset: 7, compact: true),
        ] {
            XCTAssertGreaterThan(layout.metrics.stripHeight, 0)
            XCTAssertEqual(layout.hexPlacement, .stripTrailing)
        }
    }

    /// Gboard layout is on by default; Compact keyboard is off.
    @MainActor
    func testGboardLayoutIsOnAndCompactOffByDefault() throws {
        let suite = "KeyboardLayoutGboardTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FullKeyboardSettings(defaults: defaults)
        XCTAssertTrue(settings.gboardLayout)
        XCTAssertFalse(settings.compactKeyboard)
        settings.gboardLayout = false
        settings.compactKeyboard = true
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardGboardLayout") as? Bool, false)
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardCompact") as? Bool, true)
    }

    /// Settings › Keyboard › Key size: upright and turned heights each scale their own keycaps,
    /// spacing scales both gaps, the keys' widths give way to the gaps within the same row, and
    /// the keyboard's height is what the host is asked for.
    func testKeySizeScalesTheKeysAndTheKeyboard() throws {
        let size = KeyboardKeySize(height: 1.2, spacing: 1.5, roundness: 1, landscapeHeight: 0.8)
        for orientation in [KeyboardOrientation.portrait, .landscape] {
            let width: CGFloat = orientation == .portrait ? 402 : 874
            let apple = KeyboardLayout(width: width, orientation: orientation, numberRow: true, gboard: true)
            let sized = KeyboardLayout(width: width, orientation: orientation, numberRow: true, gboard: true, keySize: size)
            let a = apple.metrics, m = sized.metrics
            let scale: CGFloat = orientation == .portrait ? 1.2 : 0.8
            XCTAssertEqual(m.keyHeight, a.keyHeight * scale, accuracy: 0.001, "\(orientation)")
            XCTAssertEqual(m.gap, a.gap * 1.5, accuracy: 0.001)
            XCTAssertEqual(m.rowGap, a.rowGap * 1.5, accuracy: 0.001)
            XCTAssertEqual(m.stripHeight, a.stripHeight, "the strip keeps its height")
            let rows = 4 * (m.keyHeight - a.keyHeight) + 3 * (m.rowGap - a.rowGap)
            XCTAssertEqual(
                sized.totalHeight - apple.totalHeight, rows + (m.numberRowPitch - a.numberRowPitch), accuracy: 0.001
            )
            XCTAssertEqual(
                KeyboardLayout.height(for: orientation, numberRow: true, gboard: true, keySize: size), sized.totalHeight,
                accuracy: 0.001, "the height asked for is the one drawn"
            )
            let q = try XCTUnwrap(sized.key(.character("q"))), p = try XCTUnwrap(sized.key(.character("p")))
            let appleQ = try XCTUnwrap(apple.key(.character("q"))), appleP = try XCTUnwrap(apple.key(.character("p")))
            XCTAssertLessThan(q.frame.width, appleQ.frame.width, "wider gaps take from the keys")
            XCTAssertEqual(q.frame.minX, appleQ.frame.minX, accuracy: 0.001, "row 1 still starts at the side")
            XCTAssertEqual(p.frame.maxX, appleP.frame.maxX, accuracy: 0.001, "and ends there")
        }
        XCTAssertEqual(KeyboardLayout(width: 402, keySize: .standard), KeyboardLayout(width: 402), "Balanced is Apple's keys")
    }

    /// Roundness scales Apple's corners, square at 0, and a corner never passes half a key; the
    /// iPad's and the Duo's keys take the size as the iPhone's do.
    func testKeyRoundnessStaysOnTheKeyAndKeySizeWorksOnEveryDevice() throws {
        let apple = KeyboardLayout(width: 402).metrics.cornerRadius
        XCTAssertEqual(KeyboardLayout(width: 402, keySize: KeyboardKeySize(roundness: 0)).metrics.cornerRadius, 0)
        XCTAssertEqual(
            KeyboardLayout(width: 402, keySize: KeyboardKeySize(roundness: 1.5)).metrics.cornerRadius, apple * 1.5, accuracy: 0.001
        )
        let low = KeyboardLayout(width: 874, orientation: .landscape, keySize: KeyboardKeySize(roundness: 2, landscapeHeight: 0.8))
        XCTAssertEqual(low.metrics.cornerRadius, low.metrics.keyHeight / 2, accuracy: 0.001, "a pill, no rounder")
        let roomy = KeyboardKeySize.Preset.roomy.size
        let devices: [(String, (KeyboardKeySize) -> KeyboardLayout)] = [
            ("iPad docked", { KeyboardLayout(width: 744, pad: .docked(.mini), keySize: $0) }),
            ("iPad floating", { KeyboardLayout(width: 320, pad: .floating, keySize: $0) }),
            ("Duo folded", { KeyboardLayout(width: 452, posture: .cover, windowInset: 7, keySize: $0) }),
            ("Duo unfolded", { KeyboardLayout(width: 951, posture: .unfoldedWide, keySize: $0) }),
        ]
        for (name, layout) in devices {
            let apple = layout(.standard), sized = layout(roomy)
            XCTAssertEqual(sized.metrics.keyHeight, apple.metrics.keyHeight * 1.1, accuracy: 0.001, name)
            XCTAssertEqual(sized.metrics.rowGap, apple.metrics.rowGap * 1.2, accuracy: 0.001, name)
            XCTAssertGreaterThan(sized.totalHeight, apple.totalHeight, name)
            let q = try XCTUnwrap(sized.key(.character("q")), name)
            XCTAssertEqual(q.frame.height, sized.metrics.keyHeight, accuracy: 0.001, "\(name): the keys drawn are the sized ones")
            XCTAssertLessThanOrEqual(sized.keys.map(\.frame.maxY).max() ?? 0, sized.totalHeight + 0.001, "\(name): every key inside")
        }
    }

    /// Saved as four shares of Apple's keys, clamped to their ranges and to whole percents, so a
    /// slider that stops on a preset's values reads as that preset.
    @MainActor
    func testKeySizeIsSavedAndReadsBackAsItsPreset() throws {
        let suite = "KeyboardLayoutGboardTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FullKeyboardSettings(defaults: defaults)
        XCTAssertEqual(settings.keySize, .standard)
        XCTAssertEqual(settings.keySize.preset, .balanced)
        XCTAssertFalse(settings.keySizeLab, "Labs, off until turned on")
        settings.keySize = KeyboardKeySize.Preset.roomy.size
        XCTAssertEqual(settings.activeKeySize, .standard, "the keyboard keeps Apple's keys while the lab is off")
        settings.keySizeLab = true
        XCTAssertEqual(settings.activeKeySize, KeyboardKeySize.Preset.roomy.size)
        settings.keySize = KeyboardKeySize(height: 0.85 + 0.05, spacing: 0.1 * 7, roundness: 0.9, landscapeHeight: 0.9)
        XCTAssertEqual(FullKeyboardSettings(defaults: defaults).keySize.preset, .compact)
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardKeySpacing") as? Double ?? 0, 0.7, accuracy: 1e-9)
        settings.keySize = KeyboardKeySize(height: 1.1, spacing: 1.2, roundness: 1.25, landscapeHeight: 1.1)
        XCTAssertNil(settings.keySize.preset, "off every preset: Custom")
        defaults.set(9.0, forKey: "settings.keyboardKeyHeight")
        defaults.set(-1.0, forKey: "settings.keyboardKeyRoundness")
        XCTAssertEqual(settings.keySize.height, KeyboardKeySize.heightRange.upperBound)
        XCTAssertEqual(settings.keySize.roundness, 0)
    }
}

/// Settings › Keyboard › Haptics' feel pad and Swipe space bar to switch language.
@MainActor
final class KeyboardFeelSettingsTests: XCTestCase {
    private func settings() throws -> (FullKeyboardSettings, UserDefaults, String) {
        let suite = "KeyboardFeelSettingsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (FullKeyboardSettings(defaults: defaults), defaults, suite)
    }

    /// Until the pad is touched, the feel is the chosen strength's, as Core Haptics played it;
    /// a feel set on the pad is kept, and stays within the ranges.
    func testTheHapticFeelStartsFromTheStrengthAndIsKept() throws {
        let (settings, defaults, suite) = try settings()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(settings.hapticFeel, KeyHapticFeel(intensity: 0.45, sharpness: 0.85), "Light")
        settings.hapticStrength = .strong
        XCTAssertEqual(settings.hapticFeel, KeyHapticFeel(intensity: 1, sharpness: 0.65))
        settings.hapticFeel = KeyHapticFeel(intensity: 0.3, sharpness: 0.2)
        XCTAssertEqual(FullKeyboardSettings(defaults: defaults).hapticFeel, KeyHapticFeel(intensity: 0.3, sharpness: 0.2))
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardHapticIntensity") as? Double, 0.3)
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardHapticSharpness") as? Double, 0.2)
        XCTAssertEqual(KeyHapticFeel(intensity: 0, sharpness: 2), KeyHapticFeel(intensity: 0.15, sharpness: 1), "clamped")
        XCTAssertEqual(CoreHapticsKeyTickDriver.profile(for: .medium), .init(intensity: 0.75, sharpness: 0.85))
    }

    /// Without Core Haptics, UIKit's nearest style: Light and Medium stay rigid and Strong
    /// medium, as before the pad; a dull feel is soft.
    func testUIKitTicksFollowTheFeelsSharpness() {
        XCTAssertEqual(FullKeyboardView.keyTickStyle(KeyHapticFeel(.light)), .rigid)
        XCTAssertEqual(FullKeyboardView.keyTickStyle(KeyHapticFeel(.medium)), .rigid)
        XCTAssertEqual(FullKeyboardView.keyTickStyle(KeyHapticFeel(.strong)), .medium)
        XCTAssertEqual(FullKeyboardView.keyTickStyle(KeyHapticFeel(intensity: 0.5, sharpness: 0.1)), .soft)
        XCTAssertEqual(FullKeyboardView.keyTickIntensity(KeyHapticFeel(intensity: 0.6, sharpness: 0.5)), 0.6, accuracy: 1e-9)
    }

    /// Each of the fork's Labs switches: on by default except the space-bar swipe, and each
    /// turns its tweak off. Off, the feel pad's keys feel as the chosen strength did, Compact
    /// keyboard stays off whatever the menu chose, and Română has no typing model.
    func testTheForksLabsSwitches() throws {
        let (settings, defaults, suite) = try settings()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(settings.gboardLayout)
        XCTAssertTrue(settings.compactKeyboardMenu)
        XCTAssertTrue(settings.hapticFeelPad)
        XCTAssertTrue(settings.bilingualSwipe)
        XCTAssertTrue(settings.romanianSpatialAutocorrect)
        XCTAssertNotNil(settings.typingModel(for: .romanian))

        settings.compactKeyboard = true
        XCTAssertTrue(settings.compactKeyboardActive)
        settings.compactKeyboardMenu = false
        XCTAssertFalse(settings.compactKeyboardActive)

        settings.hapticFeel = KeyHapticFeel(intensity: 0.3, sharpness: 0.2)
        settings.hapticStrength = .strong
        settings.hapticFeelPad = false
        XCTAssertEqual(settings.hapticFeel, KeyHapticFeel(.strong))
        settings.hapticFeelPad = true
        XCTAssertEqual(settings.hapticFeel, KeyHapticFeel(intensity: 0.3, sharpness: 0.2), "the pad's feel is kept")

        settings.romanianSpatialAutocorrect = false
        XCTAssertNil(settings.typingModel(for: .romanian))
        XCTAssertFalse(settings.swipesIn(.romanian))
        XCTAssertNotNil(settings.typingModel(for: .english))
        for key in ["experiments.compactKeyboard", "experiments.hapticFeelPad", "experiments.romanianSpatialAutocorrect"] {
            XCTAssertEqual(defaults.object(forKey: key) as? Bool, key == "experiments.hapticFeelPad", key)
        }
    }

    func testTheNumberRowHeightIsKeptWithinItsRange() throws {
        let (settings, defaults, suite) = try settings()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(settings.numberRowRatio, 0.85, accuracy: 1e-9)
        settings.numberRowRatio = 0.7
        XCTAssertEqual(FullKeyboardSettings(defaults: defaults).numberRowRatio, 0.7, accuracy: 1e-9)
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardNumberRowHeight") as? Double ?? 0, 0.7, accuracy: 1e-9)
        settings.numberRowRatio = 3
        XCTAssertEqual(settings.numberRowRatio, 1, accuracy: 1e-9)
    }

    func testTheSpaceBarSwipeIsOffByDefault() throws {
        let (settings, defaults, suite) = try settings()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertFalse(settings.spaceSwipeSwitchesLanguage)
        settings.spaceSwipeSwitchesLanguage = true
        XCTAssertEqual(defaults.object(forKey: "settings.keyboardSpaceSwipeSwitchesLanguage") as? Bool, true)
    }
}

/// Settings › Labs › Your tweaks: the held period, Autocorrect strength and Steady suggestion bar.
@MainActor
final class YourTweaksTests: XCTestCase {
    /// Comma, ! and ? on a held period: the comma right after the period, then upstream's list.
    func testAHeldPeriodOffersCommaExclamationAndQuestion() {
        XCTAssertEqual(
            AccentCatalog.options(for: ".", uppercase: false, periodPunctuation: true, periodComma: true), [".", ",", "…", "!", "?"]
        )
        XCTAssertEqual(AccentCatalog.options(for: ".", uppercase: false, periodComma: true), [".", "…"], "the 123 page's period keeps Apple's list")
        XCTAssertEqual(AccentCatalog.options(for: ".", uppercase: false, periodPunctuation: true), [".", "…", "!", "?"], "upstream's lab alone")
    }

    /// Autocorrect strength scales the replacement margins: the middle keeps the tuned ones,
    /// Careful asks half again as much, Bold 60% as much; accent fixes keep theirs.
    func testAutocorrectStrengthScalesTheMargins() {
        let tuned = TypingDecoder.Parameters.tuned(for: "en")
        XCTAssertEqual(tuned.withStrength(0.5), tuned)
        let bold = tuned.withStrength(1), careful = tuned.withStrength(0)
        XCTAssertEqual(bold.autoMargin, tuned.autoMargin * 0.6, accuracy: 1e-9)
        XCTAssertEqual(bold.validMargin, tuned.validMargin * 0.6, accuracy: 1e-9)
        XCTAssertEqual(careful.validMargin, tuned.validMargin * 1.5, accuracy: 1e-9)
        XCTAssertEqual(bold.accentMargin, tuned.accentMargin)
        XCTAssertEqual(TypingDecoder.Parameters.marginFactor(strength: 9), 0.6, accuracy: 1e-9)
    }

    /// Steady suggestion bar: where iOS gives less height, the keys give way and Apple's bar
    /// keeps its height; off, the bar gives up its room first, as upstream's does.
    func testTheSteadyBarKeepsItsHeightWhenRoomIsShort() {
        var full = KeyboardMetrics.portrait.withAppleBar(turned: false)
        let short = full.totalHeight - 6
        XCTAssertLessThan(full.fitted(toHeight: short).stripHeight, full.stripHeight)
        full.keepsStripHeight = true
        let steady = full.fitted(toHeight: short)
        XCTAssertEqual(steady.stripHeight, full.stripHeight)
        XCTAssertLessThan(steady.keyHeight, full.keyHeight)
        XCTAssertEqual(steady.totalHeight, short, accuracy: 0.5)
        let base = KeyboardLayout(width: 402)
        let layout = KeyboardLayout(width: 402, steadyBar: true, availableHeight: base.totalHeight - 6)
        XCTAssertEqual(layout.metrics.stripHeight, base.metrics.stripHeight, "through the layout too")
        XCTAssertEqual(layout.totalHeight, base.totalHeight - 6, accuracy: 0.5)
    }

    func testTheNewTweaksDefaults() throws {
        let suite = "YourTweaksTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = FullKeyboardSettings(defaults: defaults)
        XCTAssertTrue(settings.gboardDelete)
        XCTAssertTrue(settings.periodComma)
        XCTAssertTrue(settings.steadySuggestionBar)
        XCTAssertTrue(settings.bilingualSpaceLabel)
        XCTAssertEqual(settings.autocorrectStrength, 0.5, accuracy: 1e-9)
        settings.autocorrectStrength = 4
        XCTAssertEqual(settings.autocorrectStrength, 1, accuracy: 1e-9)
    }
}

