import CoreGraphics

/// Settings › Keyboard › Key size: how tall the keys are, upright and turned, how far apart, and
/// how round, each as a share of the keys Hex measured beside Apple's on that screen (the iPhone's
/// `KeyboardMetrics.phonePortrait` and `.landscape`, the iPad's `.pad`, the Duo's postures). 1
/// everywhere is Apple's keyboard, as Hex drew it before the setting, on every device.
///
/// The keys' widths follow from the gaps (`KeyboardLayout.letterWidth`), so a key's width needs no
/// control of its own; touch targets still tile the whole key area, gaps included.
nonisolated struct KeyboardKeySize: Equatable, Hashable, Sendable {
    static let heightRange: ClosedRange<CGFloat> = 0.8...1.25
    static let spacingRange: ClosedRange<CGFloat> = 0.5...1.6
    static let roundnessRange: ClosedRange<CGFloat> = 0...2
    static let landscapeHeightRange: ClosedRange<CGFloat> = 0.8...1.25

    /// Upright keycap height, of Apple's (42 pt on a 17 Pro).
    let height: CGFloat
    /// The gaps between keys and between rows, of Apple's (6 pt and 11 pt on a 17 Pro).
    let spacing: CGFloat
    /// Keycap corners, of Apple's 7.9 pt: 0 is square, and a corner never passes half a key.
    let roundness: CGFloat
    /// Turned keycap height, of Apple's (32 pt).
    let landscapeHeight: CGFloat

    init(height: CGFloat = 1, spacing: CGFloat = 1, roundness: CGFloat = 1, landscapeHeight: CGFloat = 1) {
        // Whole percents, so a slider's steps land exactly on a preset's values.
        func clamp(_ value: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
            value.isFinite ? (min(max(value, range.lowerBound), range.upperBound) * 100).rounded() / 100 : 1
        }
        self.height = clamp(height, Self.heightRange)
        self.spacing = clamp(spacing, Self.spacingRange)
        self.roundness = clamp(roundness, Self.roundnessRange)
        self.landscapeHeight = clamp(landscapeHeight, Self.landscapeHeightRange)
    }

    /// Apple's keys: Balanced, and every keyboard before the setting.
    static let standard = KeyboardKeySize()

    /// The presets above the sliders, as Clink's Compact, Balanced and Roomy.
    enum Preset: String, CaseIterable, Sendable {
        case compact
        case balanced
        case roomy

        var size: KeyboardKeySize {
            switch self {
            // Shorter keys and tighter gaps: 37.8 pt keys on a 45.5 pt pitch on a 17 Pro, the
            // letter rows 27 pt shorter.
            case .compact: KeyboardKeySize(height: 0.9, spacing: 0.7, roundness: 0.9, landscapeHeight: 0.9)
            case .balanced: .standard
            // Taller keys with more room between them: 46.2 pt keys on a 59.4 pt pitch on a
            // 17 Pro, the letter rows 23 pt taller.
            case .roomy: KeyboardKeySize(height: 1.1, spacing: 1.2, roundness: 1.2, landscapeHeight: 1.1)
            }
        }
    }

    /// The preset these values are, nil once a slider moved off every preset.
    var preset: Preset? { Preset.allCases.first { $0.size == self } }

    /// Keycap height for `orientation`, of Apple's.
    func heightScale(_ orientation: KeyboardOrientation) -> CGFloat {
        orientation == .landscape ? landscapeHeight : height
    }
}

nonisolated extension KeyboardMetrics {
    /// These metrics with `size`'s keys: taller or shorter keycaps, wider or tighter gaps, rounder
    /// or squarer corners. The strip and the space under row 4 stay as measured; the keyboard
    /// grows or shrinks by the rows' change.
    func sized(_ size: KeyboardKeySize, _ orientation: KeyboardOrientation) -> KeyboardMetrics {
        guard size != .standard else { return self }
        let height = keyHeight * size.heightScale(orientation)
        return rebuilt(
            gap: gap * size.spacing,
            rowGap: rowGap * size.spacing,
            keyHeight: height,
            cornerRadius: min(cornerRadius * size.roundness, height / 2)
        )
    }
}
