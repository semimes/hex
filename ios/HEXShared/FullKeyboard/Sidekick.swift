import UIKit

/// Settings › Labs › Sidekick: the bar's tools, recent clips and macros in a column beside the
/// keys (`SidekickHost`), as Clink's Sidekick gives tools their own area.
nonisolated enum SidekickPlacement: String, CaseIterable, Sendable {
    /// Beside the keys where the keyboard is wide enough (`SidekickLayout.sideBySideWidth`),
    /// else sliding the keys aside.
    case automatic
    /// Always slides the keys aside, leaving an edge to tap back to them.
    case slide
    /// Always beside the keys, which narrow to make room.
    case sideBySide = "side-by-side"
}

nonisolated enum SidekickSide: String, Sendable {
    case leading, trailing

    var other: SidekickSide { self == .leading ? .trailing : .leading }
}

@MainActor
struct SidekickSettings {
    private enum Key {
        static let enabled = "experiments.sidekick"
        static let placement = "keyboard.sidekick.placement"
        static let side = "keyboard.sidekick.side"
        static let hidden = "keyboard.sidekick.hidden"
    }

    /// Simulator scenes pass `--experiment-sidekick`.
    static let launchArgument = "--experiment-sidekick"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Off until turned on. Needs Tools in the bar, whose rail gets the Sidekick tool.
    var isEnabled: Bool {
        get { defaults?.bool(forKey: Key.enabled) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.enabled) }
    }

    var placement: SidekickPlacement {
        get {
            AdaptiveRules.active.sidekickPlacement
                ?? defaults?.string(forKey: Key.placement).flatMap(SidekickPlacement.init(rawValue:)) ?? .automatic
        }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Key.placement) }
    }

    /// The side it was last on, kept for the next time.
    var side: SidekickSide {
        get { defaults?.string(forKey: Key.side).flatMap(SidekickSide.init(rawValue:)) ?? .trailing }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Key.side) }
    }

    /// Beside the keys, the Sidekick tool hides the column; this keeps that for the next time.
    var hiddenBesideKeys: Bool {
        get { defaults?.bool(forKey: Key.hidden) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.hidden) }
    }

    /// Whether the keyboard shows it: the lab with Tools in the bar.
    var isActive: Bool { isEnabled && FullKeyboardSettings(defaults: defaults).barTools }

    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) { isEnabled = true }
    }
}

/// Where the keys and the column go in the host's width, worked out by width alone, never the
/// device model: an iPad, an unfolded Duo and a turned iPhone get it beside the keys; an
/// upright iPhone, the folded Duo and a narrow iPad window slide the keys aside.
nonisolated struct SidekickLayout: Equatable {
    enum Mode: Equatable { case sideBySide, slide }

    /// From this width (in the safe area) Automatic puts it beside the keys.
    static let sideBySideWidth: CGFloat = 600
    /// What stays of the keys while they're slid aside, to tap back to them.
    static let edgeWidth: CGFloat = 52

    var keyboard: CGRect
    var column: CGRect
    /// The keys' strip left showing while they're slid aside, nil otherwise.
    var edge: CGRect?
    var mode: Mode
    var showsColumn: Bool

    /// The column's width beside the keys: about a third, within 180 to 300 pt.
    static func columnWidth(for width: CGFloat) -> CGFloat {
        min(300, max(180, (width * 0.32).rounded()))
    }

    static func mode(placement: SidekickPlacement, width: CGFloat) -> Mode {
        switch placement {
        case .automatic: width >= sideBySideWidth ? .sideBySide : .slide
        case .slide: .slide
        case .sideBySide: .sideBySide
        }
    }

    /// `open` is whether it shows: beside the keys unless hidden, while slid only once asked for.
    init(bounds: CGRect, safeArea: UIEdgeInsets, placement: SidekickPlacement, side: SidekickSide, open: Bool) {
        let minX = bounds.minX + safeArea.left
        let width = max(0, bounds.width - safeArea.left - safeArea.right)
        mode = Self.mode(placement: placement, width: width)
        showsColumn = open
        let leading = side == .leading
        guard open else {
            keyboard = bounds
            column = .zero
            edge = nil
            return
        }
        switch mode {
        case .sideBySide:
            let columnWidth = Self.columnWidth(for: width)
            let keysWidth = width - columnWidth
            // The keys keep the safe area on their own outer side; the column takes it on its side.
            keyboard = leading
                ? CGRect(x: minX + columnWidth, y: bounds.minY, width: bounds.maxX - minX - columnWidth, height: bounds.height)
                : CGRect(x: bounds.minX, y: bounds.minY, width: minX - bounds.minX + keysWidth, height: bounds.height)
            column = leading
                ? CGRect(x: minX, y: bounds.minY, width: columnWidth, height: bounds.height)
                : CGRect(x: minX + keysWidth, y: bounds.minY, width: columnWidth, height: bounds.height)
            edge = nil
        case .slide:
            // The keys keep their width and slide away from the column's side, leaving an edge.
            let columnWidth = width - Self.edgeWidth
            let shift = bounds.width - Self.edgeWidth - (leading ? safeArea.right : safeArea.left)
            keyboard = bounds.offsetBy(dx: leading ? shift : -shift, dy: 0)
            column = leading
                ? CGRect(x: minX, y: bounds.minY, width: columnWidth, height: bounds.height)
                : CGRect(x: minX + Self.edgeWidth, y: bounds.minY, width: columnWidth, height: bounds.height)
            edge = leading
                ? CGRect(x: minX + columnWidth, y: bounds.minY, width: Self.edgeWidth, height: bounds.height)
                : CGRect(x: minX, y: bounds.minY, width: Self.edgeWidth, height: bounds.height)
        }
    }
}
