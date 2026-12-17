import CoreGraphics

/// Settings › Labs › Gboard layout: an iPhone's keys with iOS's look and Gboard's rows. The
/// keycaps, their corners, the gaps, the side margins and the keyboard's height stay Apple's;
/// the rows are Gboard's (Android): shift and delete a pitch and a half wide, so row 3's letters
/// sit on rows 1 and 2's columns (z under s), and a bottom row of 123 and return a pitch and a
/// half each, with every other key (the globe, emoji, the Hex key, and Comma and period keys'
/// comma and period) one letter wide beside the space bar. The iPad and the Duo keep Apple's
/// rows. (Its first version also took Gboard's sizes, 45 pt keys with 5 pt gaps and 6 pt
/// corners; iOS's look with Gboard's rows read better beside the rest of iOS.)
nonisolated extension KeyboardMetrics {
    /// These metrics with Gboard's rows: everything Apple measured is kept, and only the
    /// turned bottom row's letter columns (`bottomRowReturnColumn`, `bottomRowLeadColumn`) and
    /// Apple's turned modifier width (`modifierLetterRatio`) give way to Gboard's widths.
    func gboarded(_ orientation: KeyboardOrientation, phoneSize: KeyboardPhoneSize) -> KeyboardMetrics {
        var m = KeyboardMetrics(
            side: side, gap: gap, rowGap: rowGap, keyHeight: keyHeight,
            stripTop: stripTop, stripHeight: stripHeight, stripBottom: stripBottom,
            keysTop: keysTop, keysBottom: keysBottom, cornerRadius: cornerRadius,
            bottomRowTrim: bottomRowTrim, numberRowHeight: numberRowHeight
        )
        m.appleBar = appleBar
        m.gboard = true
        return m
    }
}

nonisolated extension KeyboardLayout {
    /// Gboard's shift, delete, 123 and return, in letter pitches (less one gap): with row 3's
    /// seven letters between shift and delete, the row is ten pitches, as rows 1 and 2.
    static let gboardModifierPitches: CGFloat = 1.5

    static func gboardSymbolRows(for layer: KeyboardLayer, question: String, apostrophe: String) -> [[String]] {
        if layer == .numbers {
            return [numberRowDigits,
                    ["@", "#", "$", "%", "&", "-", "+", "(", ")", "/"],
                    ["*", "\"", apostrophe, ":", ";", "!", question == ";" ? "·" : question]]
        }
        return [["~", "`", "|", "•", "√", "π", "÷", "×", "¶", "∆"],
                ["£", "¢", "€", "¥", "^", "°", "=", "{", "}", "\\"],
                ["©", "®", "™", "<", ">", "[", "]", "_"]]
    }
}
