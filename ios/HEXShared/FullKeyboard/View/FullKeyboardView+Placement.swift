import UIKit

/// One-handed mode and the split keyboard (`KeyboardPlacementSettings`): Settings › Keyboard
/// chooses them and their sizes, and the Hex menu turns them on and off where they apply.
@MainActor
extension FullKeyboardView {
    /// One-handed mode applies everywhere but a floating iPad keyboard, which iPadOS keeps
    /// iPhone-sized and lets you drag (`OneHandedKeyboardHost`).
    var allowsOneHanded: Bool {
        engine.pad?.isDocked ?? true
    }

    /// Where the split keyboard applies now (`KeyboardSplitChoice.applies`).
    var allowsSplitKeyboard: Bool {
        KeyboardSplitChoice.applies(pad: engine.pad, field: engine.field)
    }

    /// Settings › Keyboard › Split keyboard and its gap; the host relays out for One-handed.
    /// Neither changes the keyboard's height, so the host is asked for nothing.
    func syncPlacement() {
        superview?.setNeedsLayout()
        syncJoinsUnfoldedKeyboard()
        let split = KeyboardPlacementSettings().split
        guard engine.shape.split != split else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.shape.split = split
        setNeedsLayout()
    }

    /// The Hex menu's One-handed row, saved for the next time the keyboard shows.
    func setOneHanded(_ on: Bool) {
        typingLog?.ui("one_handed", [TypingLogField("on", .bool(on))])
        KeyboardPlacementSettings().oneHandedOn = on
        dismissStyleMenu()
        syncPlacement()
    }

    /// The Hex menu's Split keyboard row.
    func setSplitKeyboard(_ on: Bool) {
        typingLog?.ui("split_keyboard", [TypingLogField("on", .bool(on))])
        KeyboardPlacementSettings().splitOn = on
        dismissStyleMenu()
        syncPlacement()
    }

    /// Sidekick's Left and Right. Picking one there is asking for it, so its lab comes on too.
    func holdKeys(to side: OneHandedSide) {
        let settings = KeyboardPlacementSettings()
        settings.oneHandedLab = true
        settings.oneHandedSide = side
        setOneHanded(true)
    }

    /// Sidekick's Split, its lab coming on too.
    func splitKeys() {
        KeyboardPlacementSettings().splitLab = true
        setSplitKeyboard(true)
    }

    /// Sidekick's Normal: full width, one keyboard. The Duo unfolded splits by itself until the
    /// split keyboard's lab decides instead (`syncJoinsUnfoldedKeyboard`).
    func restoreKeys() {
        let settings = KeyboardPlacementSettings()
        if settings.oneHandedOn { return setOneHanded(false) }
        if engine.layout.isSplit { settings.splitLab = true }
        setSplitKeyboard(false)
    }

    /// The Hex menu's rows for the two, each while its lab is on: One-handed where the keyboard
    /// sits in a host that can narrow it, Split keyboard where the keys can split.
    func configurePlacementRows(of menu: HexStyleMenuView) {
        let settings = KeyboardPlacementSettings()
        if allowsOneHanded, settings.oneHandedLab, superview is OneHandedKeyboardHost {
            menu.oneHanded = settings.oneHandedOn
            menu.onOneHandedToggle = { [weak self] on in self?.setOneHanded(on) }
        }
        if allowsSplitKeyboard, settings.splitLab {
            menu.splitKeyboard = settings.splitOn
            menu.onSplitToggle = { [weak self] on in self?.setSplitKeyboard(on) }
        }
    }
}
