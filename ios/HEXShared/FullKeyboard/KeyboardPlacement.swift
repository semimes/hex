import CoreGraphics
import Foundation

/// Settings › Keyboard › Split keyboard: on every iPhone either way up, the Duo folded and
/// unfolded, and a docked iPad, each row's keys pulled to the keyboard's sides (`KeyboardLayout.buildSplitKeys`), `gap` of the
/// keys' width left empty between the halves. The halves keep the proportions of Apple's split
/// keyboard on the Duo (`SplitGeometry`), scaled to fit, with the keyboard's own gap between
/// keys and its own key heights (`KeyboardMetrics`, so Settings › Keyboard › Key size applies),
/// and never grow past `maxScale`: on a wide iPad the halves stay thumb-sized at the sides and
/// the middle grows instead.
nonisolated struct KeyboardSplitChoice: Equatable, Sendable {
    static let gapRange: ClosedRange<CGFloat> = 0.1...0.4
    static let defaultGap: CGFloat = 0.25
    /// A 71 pt pitch, about a 13-inch iPad's own letter keys upright.
    static let maxScale: CGFloat = 1.25

    var gap: CGFloat = defaultGap

    /// Each half reaches 5.5 pitches less a key gap in from its side (rows 2 and 3), so the
    /// halves leave `gap` of `keysWidth` between them.
    func scale(keysWidth: CGFloat, keyGap: CGFloat) -> CGFloat {
        let half = keysWidth * (1 - gap) / 2
        return max(0.5, min(Self.maxScale, (half + keyGap) / (5.5 * SplitGeometry.pitch)))
    }

    /// Where the choice splits the keys: everywhere but a floating iPad keyboard, which iPadOS
    /// keeps iPhone-sized and lets you drag, and number pads, which keep their own grid. Upright
    /// on an iPhone the halves' keys reach half the Duo's size at most (`scale`), so there the
    /// gap can't open past what that leaves.
    static func applies(pad: KeyboardPadPlacement?, field: KeyboardFieldKind) -> Bool {
        guard !field.isNumberPad else { return false }
        return pad?.isDocked ?? true
    }
}

/// Which side one-handed mode holds the keys to.
nonisolated enum OneHandedSide: String, CaseIterable, Sendable {
    case left
    case right

    var other: OneHandedSide { self == .left ? .right : .left }
}

/// Settings › Keyboard › One-handed (everywhere but a floating iPad keyboard): the whole
/// keyboard, strip included,
/// narrowed to `width` of the screen and held to one side, with a column on the other holding
/// a button that moves it across and one that restores the full width
/// (`OneHandedKeyboardHost`). The Hex menu's One-handed row turns it on and off.
nonisolated struct OneHandedChoice: Equatable, Sendable {
    static let widthRange: ClosedRange<CGFloat> = 0.7...0.9
    static let defaultWidth: CGFloat = 0.82

    var side: OneHandedSide = .right
    /// The keyboard's share of the screen's width.
    var width: CGFloat = defaultWidth
}

/// One-handed and split choices in the shared App Group, read by the keyboard on every sync.
/// Each sits behind its Settings › Labs › Your tweaks switch (off by default): with the lab off
/// the keyboard, the Hex menu and Settings › Keyboard behave as if the mode didn't exist. Both
/// modes are off until chosen too; the width, side and gap are kept while they're off. They
/// apply in the same places, so turning one on turns the other off, and should both be on
/// (scenes' arguments), one-handed wins.
nonisolated struct KeyboardPlacementSettings {
    static let oneHandedLabKey = "experiments.oneHanded"
    static let splitLabKey = "experiments.splitKeyboard"
    static let oneHandedKey = "settings.keyboardOneHanded"
    static let oneHandedSideKey = "settings.keyboardOneHandedSide"
    static let oneHandedWidthKey = "settings.keyboardOneHandedWidth"
    static let splitKey = "settings.keyboardSplit"
    static let splitGapKey = "settings.keyboardSplitGap"
    /// Simulator scenes pass `--one-handed left|right|off` and `--split-keyboard on|off`, with
    /// `--split-gap 0.3` for the gap; they win over what's saved, in Debug builds.
    static let oneHandedLaunchArgument = "--one-handed"
    static let splitLaunchArgument = "--split-keyboard"
    static let splitGapLaunchArgument = "--split-gap"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Settings › Labs › One-handed keyboard. A scene's `--one-handed` turns it on.
    var oneHandedLab: Bool {
        get { Self.argument(Self.oneHandedLaunchArgument) != nil || defaults?.bool(forKey: Self.oneHandedLabKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.oneHandedLabKey) }
    }

    /// Settings › Labs › Split keyboard. A scene's `--split-keyboard` turns it on.
    var splitLab: Bool {
        get { Self.argument(Self.splitLaunchArgument) != nil || defaults?.bool(forKey: Self.splitLabKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.splitLabKey) }
    }

    var oneHandedOn: Bool {
        get { Self.argument(Self.oneHandedLaunchArgument).map { $0 != "off" } ?? defaults?.bool(forKey: Self.oneHandedKey) ?? false }
        nonmutating set {
            defaults?.set(newValue, forKey: Self.oneHandedKey)
            if newValue { defaults?.set(false, forKey: Self.splitKey) }
        }
    }

    var oneHandedSide: OneHandedSide {
        get {
            (Self.argument(Self.oneHandedLaunchArgument) ?? defaults?.string(forKey: Self.oneHandedSideKey))
                .flatMap(OneHandedSide.init(rawValue:)) ?? .right
        }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Self.oneHandedSideKey) }
    }

    var oneHandedWidth: CGFloat {
        get { Self.clamp(defaults?.object(forKey: Self.oneHandedWidthKey) as? Double, OneHandedChoice.widthRange, OneHandedChoice.defaultWidth) }
        nonmutating set { defaults?.set(Double(newValue), forKey: Self.oneHandedWidthKey) }
    }

    var splitOn: Bool {
        get { Self.argument(Self.splitLaunchArgument).map { $0 == "on" } ?? defaults?.bool(forKey: Self.splitKey) ?? false }
        nonmutating set {
            defaults?.set(newValue, forKey: Self.splitKey)
            if newValue { defaults?.set(false, forKey: Self.oneHandedKey) }
        }
    }

    var splitGap: CGFloat {
        get {
            let saved = Self.argument(Self.splitGapLaunchArgument).flatMap(Double.init) ?? defaults?.object(forKey: Self.splitGapKey) as? Double
            return Self.clamp(saved, KeyboardSplitChoice.gapRange, KeyboardSplitChoice.defaultGap)
        }
        nonmutating set { defaults?.set(Double(newValue), forKey: Self.splitGapKey) }
    }

    /// One-handed mode as the keyboard draws it, nil while it or its lab is off.
    var oneHanded: OneHandedChoice? {
        oneHandedLab && oneHandedOn ? OneHandedChoice(side: oneHandedSide, width: oneHandedWidth) : nil
    }

    /// The split keyboard as the layout takes it, nil while it or its lab is off.
    var split: KeyboardSplitChoice? {
        splitLab && splitOn && oneHanded == nil ? KeyboardSplitChoice(gap: splitGap) : nil
    }

    /// A simulator scene's launch argument's value; always nil in Release builds.
    static func argument(_ flag: String) -> String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return args[index + 1]
        #else
        return nil
        #endif
    }

    private static func clamp(_ value: Double?, _ range: ClosedRange<CGFloat>, _ fallback: CGFloat) -> CGFloat {
        guard let value else { return fallback }
        return min(max(CGFloat(value), range.lowerBound), range.upperBound)
    }
}
