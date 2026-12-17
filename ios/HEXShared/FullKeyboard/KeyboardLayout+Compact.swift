import CoreGraphics

/// The Hex menu's Compact keyboard (`FullKeyboardSettings.compactKeyboard`): an iPhone's keys
/// with no suggestion strip and no number row above them. Dictation, the emoji panel and
/// the clipboard bring the strip back while they show,
/// within the same height (`KeyboardMetrics.fitted(toHeight:)`), and a number pad keeps it.
nonisolated extension KeyboardMetrics {
    /// These metrics with no strip: row 1 starts `stripGap` below the keyboard's top, the room
    /// its touch targets reach up into.
    func compacted() -> KeyboardMetrics {
        var m = rebuilt(stripHeight: 0, stripBottom: Self.stripGap)
        m.appleBar = false
        m.numberRowHeight = 0
        return m
    }
}
