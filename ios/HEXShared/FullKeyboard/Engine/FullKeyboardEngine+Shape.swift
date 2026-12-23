import Foundation

/// The keyboard's shape beyond Apple's rows: Settings › Keyboard › Gboard layout
/// (`KeyboardMetrics.gboarded`) and the Hex menu's Compact keyboard (no strip or number row,
/// the Hex key in the space bar; `KeyboardMetrics.compacted`), whose strip comes back while
/// dictation or a panel needs it (`compactShowsStrip`). `FullKeyboardEngine.shape` holds it and
/// rebuilds the layout when it changes.
nonisolated struct KeyboardShape: Equatable, Sendable {
    var gboard = false
    var compact = false
    var compactShowsStrip = false
    /// Settings › Labs › Swipe space bar to switch language: off, only the hold moves the cursor.
    var spaceSwipeSwitchesLanguage = true
    /// Settings › Labs › Your tweaks › Gboard delete: a held delete takes whole words sooner.
    var gboardDelete = false
    /// Settings › Labs › Your tweaks › Comma, ! and ? on a held period (`AccentCatalog.options`).
    var periodComma = false
    /// Settings › Labs › Your tweaks › Steady suggestion bar (`KeyboardMetrics.keepsStripHeight`).
    var steadyBar = false
    /// Settings › Keyboard › Number row height, as a share of a letter row's pitch.
    var numberRowRatio = KeyboardMetrics.numberRowPitchRatio
    /// Settings › Keyboard › Key size (`KeyboardMetrics.sized`).
    var keySize = KeyboardKeySize.standard
    /// Settings › Keyboard › Split keyboard (`KeyboardPlacementSettings.split`); nil while off.
    var split: KeyboardSplitChoice?

    /// Whether the layout drops its strip now.
    var compactNow: Bool { compact && !compactShowsStrip }
}

@MainActor
extension FullKeyboardEngine {
    var gboardLayout: Bool {
        get { shape.gboard }
        set { shape.gboard = newValue }
    }

    var compact: Bool {
        get { shape.compact }
        set { shape.compact = newValue }
    }

    var compactShowsStrip: Bool {
        get { shape.compactShowsStrip }
        set { shape.compactShowsStrip = newValue }
    }

    /// Settings › Labs › Your tweaks › Gboard delete: a held delete moves on to whole words at
    /// `gboardWordDeleteAfter`, when its repeat would speed up, rather than `wordDeleteAfter`.
    static let gboardWordDeleteAfter: TimeInterval = 0.85

    var gboardDelete: Bool {
        get { shape.gboardDelete }
        set { shape.gboardDelete = newValue }
    }

    var periodComma: Bool {
        get { shape.periodComma }
        set { shape.periodComma = newValue }
    }

    var steadyBar: Bool {
        get { shape.steadyBar }
        set { shape.steadyBar = newValue }
    }

    var numberRowRatio: CGFloat {
        get { shape.numberRowRatio }
        set { shape.numberRowRatio = newValue }
    }

    var keySize: KeyboardKeySize {
        get { shape.keySize }
        set { shape.keySize = newValue }
    }

    var spaceSwipeSwitchesLanguage: Bool {
        get { shape.spaceSwipeSwitchesLanguage }
        set { shape.spaceSwipeSwitchesLanguage = newValue }
    }
}
