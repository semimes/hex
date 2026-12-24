import Foundation

/// Settings › Keyboard › Layouts on the keys: a custom layout's held options and its keys' actions.
@MainActor
extension FullKeyboardEngine {
    /// Whether the keys have the number row's band: a custom layout's page has a top row
    /// (`CustomKeyboardLayout.hasTopRow`), on an iPhone or iPad, or its switch is on and this is
    /// an iPhone (the iPad keeps Apple's digits on its keys; `KeyboardMetrics.for`).
    var hasNumberRow: Bool { !compact && (customLayout?.hasTopRow == true || showsNumberRow && pad == nil) }

    /// The new custom layout drawn; a page of your own it doesn't have goes back to the letters.
    func customLayoutChanged() {
        cancelAllTouches()
        if case .custom = layerState.layer, customLayout?.page(layerState.layer) == nil { layerState.switchTo(.letters) }
        rebuildLayout(cause: "letters")
    }

    /// A custom layout key's own held options, or nil for the language's: alternates it copied
    /// unchanged (the system keyboard's whole list, `CustomKeyboardLayout.duplicate`) keep the
    /// language's callout, narrowed to your languages' accents and arranged as Apple's.
    func customHeldOptions(for base: String, punctuationOnPeriod: Bool) -> [String]? {
        let layer = layerState.layer
        let copied = AccentCatalog.options(
            for: base, uppercase: isUppercase, language: layout.language, letters: layout.letters,
            periodPunctuation: punctuationOnPeriod, periodComma: shape.periodComma
        )
        return layout.custom?.alternates(for: base, on: layer, uppercase: isUppercase && layer == .letters)
            .flatMap { $0 == copied ? nil : $0 }
    }

    /// Runs a custom layout key's action instead of typing it: a page key opens its page, as 123
    /// and #+= do, and a macro key runs its macro (`runsMacro`). False for a key without one,
    /// or with one this Hex doesn't know or can't run, which types.
    func runAction(of key: KeyboardKey) -> Bool {
        if let macro = key.action?.macro {
            commitHangulComposition()
            return runsMacro?(macro) ?? false
        }
        guard let page = key.action?.page,
              page == .letters || page == .numbers || page == .symbols || layout.custom?.page(page) != nil else { return false }
        commitHangulComposition()
        layerState.switchTo(page)
        if page == .letters, shift.state != .locked { shift.reset() }
        rebuildLayout(cause: "layer_key")
        if page == .letters { refreshAutoCapitalization() }
        return true
    }
}
