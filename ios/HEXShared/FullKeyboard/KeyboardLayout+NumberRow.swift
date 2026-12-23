import CoreGraphics

/// Settings › Keyboard › Number row's band, above row 1 on an iPhone (`KeyboardMetrics.numberRowHeight`).
extension KeyboardLayout {
    /// `KeyboardKey.row` for the band's keys (row 1 is 0, the strip's Hex key -1).
    static let numberRowIndex = -2
    static let numberRowDigits = "1234567890".map(String.init)

    /// Whether this layout has the band: its switch is on and this is an iPhone. Every page
    /// draws keys in it, so the keyboard keeps its height from page to page.
    static func drawsNumberRow(_ metrics: KeyboardMetrics) -> Bool {
        metrics.numberRowHeight > 0
    }

    /// What the band holds on a page: 1 to 0 on the letters and #+= pages, which have no digits
    /// of their own. The 123 page's row 1 is those digits, so its band holds the #+= page's row 1
    /// ([ ] { } # % ^ * + =), as Apple's 13-inch iPad keyboard puts those symbols right under its
    /// number row on its 123 page (iPadOS 27.2 simulator). None of them is on the 123 page already.
    /// A custom layout's page with a top row (`CustomKeyboardLayout.Page.topRow`) fills the band
    /// with it; a page of your own without one shows 1 to 0.
    static func numberRowKeys(for layer: KeyboardLayer, language: KeyboardLanguage, gboard: Bool = false, custom: CustomKeyboardLayout? = nil) -> [String] {
        if let top = custom?.topRow(for: layer) { return top.map(\.output) }
        if gboard && layer == .numbers { return ["[", "]", "{", "}", "_", "=", "^", "<", ">", "\\"] }
        return layer == .numbers ? characterRows(for: .symbols, language: language)[0] : numberRowDigits
    }
}

extension KeyboardLayout {
    /// A custom layout's keys as drawn: each row's character keys, left to right, take the page's
    /// keys in order, their labels (`CustomKeyboardLayout.Key.label`) and actions (`KeyAction`).
    /// Keys a row draws beyond the page's (an iPad's two-symbol keys) keep their own.
    static func customKeys(_ keys: [KeyboardKey], custom: CustomKeyboardLayout?, layer: KeyboardLayer) -> [KeyboardKey] {
        guard let custom, let page = custom.page(layer), page.rows != nil || page.topRow != nil else { return keys }
        var keys = keys
        for row in [numberRowIndex, 0, 1, 2] {
            let own = custom.keys(on: layer, row: row)
            let drawn = keys.indices.filter { keys[$0].row == row && keys[$0].character != nil }
                .sorted { keys[$0].frame.minX < keys[$1].frame.minX }
            for (index, key) in zip(drawn, own) where keys[index].character == key.output {
                if let label = key.label, !label.isEmpty { keys[index].label = label }
                keys[index].action = key.action
            }
        }
        return keys
    }
}
