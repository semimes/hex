import UIKit

/// Whether Sidekick floats or stays beside the keys. A keyboard too narrow for a column
/// (`SidekickLayout.wideWidth`) always covers the keys with it instead.
nonisolated enum SidekickPlacement: String, CaseIterable, Sendable {
    /// Opens from the Hex key and closes again.
    case floating = "automatic"
    /// Pinned: a column beside the keys, which narrow to make room.
    case beside = "side-by-side"

    /// A saved value: "slide" is from builds whose column could slide the keys aside.
    init?(saved: String) {
        self.init(rawValue: saved == "slide" ? Self.floating.rawValue : saved)
    }
}

/// One of Sidekick's panels, by the id its order is saved under: one Hex draws, or one of the
/// script panels (`KeyboardPanel`) by its own id.
nonisolated struct SidekickPanelID: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    static let dictation = SidekickPanelID(rawValue: "dictation")
    static let clipboard = SidekickPanelID(rawValue: "clipboard")
    /// Settings › Labs › Text editing.
    static let editing = SidekickPanelID(rawValue: "editing")
    static let macros = SidekickPanelID(rawValue: "macros")
    static let settings = SidekickPanelID(rawValue: "settings")

    static func script(_ id: KeyboardPanel.ID) -> SidekickPanelID { SidekickPanelID(rawValue: id.uuidString) }

    var scriptID: KeyboardPanel.ID? { UUID(uuidString: rawValue) }
}

/// A panel as its tab shows it.
nonisolated struct SidekickPanel: Equatable, Identifiable, Sendable {
    let id: SidekickPanelID
    let name: String
    let symbol: String

    /// Every panel in the order they start in: the first sits nearest the Hex key. `editing`:
    /// Settings › Labs › Text editing is on.
    static func all(scripts: [KeyboardPanel], editing: Bool) -> [SidekickPanel] {
        [
            SidekickPanel(id: .dictation, name: String(localized: "Dictation"), symbol: "sparkles"),
            SidekickPanel(id: .clipboard, name: String(localized: "Clipboard"), symbol: "doc.on.clipboard"),
        ] + (editing ? [SidekickPanel(id: .editing, name: String(localized: "Editing"), symbol: "arrow.up.and.down.and.arrow.left.and.right")] : []) + [
            SidekickPanel(id: .macros, name: String(localized: "Macros"), symbol: "text.badge.plus"),
        ] + scripts.map { panel in
            let symbol = switch KeyboardPanel.starters.firstIndex(where: { $0.id == panel.id }) {
            case 0: "plus.forwardslash.minus"
            case 1: "number"
            default: "square.grid.2x2"
            }
            return SidekickPanel(id: .script(panel.id), name: panel.name, symbol: symbol)
        } + [SidekickPanel(id: .settings, name: String(localized: "Settings"), symbol: "gearshape")]
    }
}

/// Settings › Labs › Sidekick (off by default): sliding off the Hex key opens a row of panels in
/// place of the Hex menu (`SidekickView`). One switch: it took over Tools in the bar, the older
/// Sidekick column, Macros and Panels, each once a lab of its own.
@MainActor
struct SidekickSettings {
    nonisolated static let enabledKey = "experiments.sidekickPanels"
    nonisolated static let placementKey = "keyboard.sidekick.placement"
    private static let orderKey = "keyboard.sidekick.panels"
    private static let hiddenKey = "keyboard.sidekick.hiddenPanels"
    /// The older labs, read until this one is switched by hand. Macros and Panels did nothing
    /// without Tools in the bar, so it speaks for them.
    private static let olderLabs = ["experiments.barTools", "experiments.sidekick"]

    /// Simulator scenes pass `--experiment-sidekick`.
    static let launchArgument = "--experiment-sidekick"

    private static let textEditingKey = "experiments.textEditing"
    static let textEditingLaunchArgument = "--experiment-text-editing"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var isEnabled: Bool {
        get {
            defaults?.object(forKey: Self.enabledKey) as? Bool
                ?? Self.olderLabs.contains { defaults?.bool(forKey: $0) == true }
        }
        nonmutating set {
            defaults?.set(newValue, forKey: Self.enabledKey)
            // Off turns off everything it brought, macro keys on your own layouts included.
            if !newValue { FullKeyboardSettings(defaults: defaults).macros = false }
        }
    }

    /// Settings › Labs › Text editing (off by default): the Editing panel is one of Sidekick's.
    var textEditing: Bool {
        get { defaults?.bool(forKey: Self.textEditingKey) == true }
        nonmutating set { defaults?.set(newValue, forKey: Self.textEditingKey) }
    }

    var placement: SidekickPlacement {
        get {
            AdaptiveRules.active.sidekickPlacement
                ?? defaults?.string(forKey: Self.placementKey).flatMap(SidekickPlacement.init(saved:)) ?? .floating
        }
        nonmutating set { defaults?.set(newValue.rawValue, forKey: Self.placementKey) }
    }

    /// Every panel in your order. One the saved order doesn't know (new, or never moved) goes
    /// where it starts, after the panel it follows there.
    func ordered(scripts: [KeyboardPanel]) -> [SidekickPanel] {
        let all = SidekickPanel.all(scripts: scripts, editing: textEditing)
        let saved = defaults?.stringArray(forKey: Self.orderKey) ?? []
        var out = saved.compactMap { raw in all.first { $0.id.rawValue == raw } }
        for (index, panel) in all.enumerated() where !out.contains(where: { $0.id == panel.id }) {
            let previous = index == 0 ? nil : out.firstIndex { $0.id == all[index - 1].id }
            out.insert(panel, at: previous.map { $0 + 1 } ?? 0)
        }
        return out
    }

    /// The panels the tabs show; hiding every one shows them all.
    func visible(scripts: [KeyboardPanel]) -> [SidekickPanel] {
        let hidden = hidden
        let all = ordered(scripts: scripts)
        let shown = all.filter { !hidden.contains($0.id) }
        return shown.isEmpty ? all : shown
    }

    func setOrder(_ ids: [SidekickPanelID]) {
        defaults?.set(ids.map(\.rawValue), forKey: Self.orderKey)
    }

    var hidden: Set<SidekickPanelID> {
        get { Set((defaults?.stringArray(forKey: Self.hiddenKey) ?? []).map(SidekickPanelID.init(rawValue:))) }
        nonmutating set { defaults?.set(newValue.map(\.rawValue).sorted(), forKey: Self.hiddenKey) }
    }

    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) { isEnabled = true }
        if arguments.contains(Self.textEditingLaunchArgument) { textEditing = true }
    }
}

/// Where Sidekick goes, by width alone, never the device model: an iPad, an unfolded Duo and a
/// turned iPhone are wide; an upright iPhone, the folded Duo and a narrow iPad window aren't.
nonisolated struct SidekickLayout: Equatable {
    /// From this width (in the safe area) it floats as a card, and can be pinned beside the keys.
    static let wideWidth: CGFloat = 600
    static let cardWidth: CGFloat = 430

    /// Pinned: the keys and the column that share the host's width.
    var keyboard: CGRect
    var column: CGRect?

    /// The column's width beside the keys: about a third, within 180 to 300 pt.
    static func columnWidth(for width: CGFloat) -> CGFloat {
        min(300, max(180, (width * 0.32).rounded()))
    }

    /// `side` is the Hex key's, so a slide off it stays short.
    init(bounds: CGRect, safeArea: UIEdgeInsets, pinned: Bool, onLeading leading: Bool) {
        let minX = bounds.minX + safeArea.left
        let width = max(0, bounds.width - safeArea.left - safeArea.right)
        guard pinned, width >= Self.wideWidth else {
            keyboard = bounds
            column = nil
            return
        }
        let columnWidth = Self.columnWidth(for: width)
        // The keys keep the safe area on their own outer side; the column takes it on its side.
        keyboard = leading
            ? CGRect(x: minX + columnWidth, y: bounds.minY, width: bounds.maxX - minX - columnWidth, height: bounds.height)
            : CGRect(x: bounds.minX, y: bounds.minY, width: minX - bounds.minX + width - columnWidth, height: bounds.height)
        column = CGRect(
            x: leading ? minX : minX + width - columnWidth, y: bounds.minY, width: columnWidth, height: bounds.height
        )
    }

    /// Where it opens over a keyboard of `bounds`, its tabs level with or against the Hex key.
    struct Floating: Equatable {
        var panel: CGRect
        /// A card beside the key, with keys still showing around it; otherwise it takes the
        /// keys' place, and the bar's.
        var isCard: Bool
        /// The tabs run along the bottom, above a Hex key in the keys' bottom row.
        var tabsAtBottom: Bool
        /// The Hex key is at the leading end of the tabs.
        var hexLeads: Bool
    }

    /// `hex` is the Hex key's touch frame; `hexInStrip` whether it sits in the bar above the keys.
    static func floating(bounds: CGRect, inset: CGFloat, hex: CGRect, hexInStrip: Bool) -> Floating {
        let leads = hex.midX < bounds.midX
        let room = bounds.width - 2 * inset
        guard room >= wideWidth || !hexInStrip else {
            // The Hex key keeps its corner of the bar, so a finger on it stays put.
            return Floating(panel: bounds, isCard: false, tabsAtBottom: false, hexLeads: leads)
        }
        let top = bounds.minY + 2
        let width = min(cardWidth, room - 12)
        // Level with a Hex key in the bar, beside it; over one in the keys' bottom row.
        let x = hexInStrip ? (leads ? hex.maxX + 4 : hex.minX - 4 - width) : (leads ? hex.minX : hex.maxX - width)
        let bottom = hexInStrip ? bounds.maxY - 4 : hex.minY - 4
        return Floating(
            panel: CGRect(
                x: min(bounds.maxX - inset - 6 - width, max(bounds.minX + inset + 6, x)), y: top,
                width: width, height: max(0, bottom - top)
            ),
            isCard: true, tabsAtBottom: !hexInStrip, hexLeads: leads
        )
    }
}
