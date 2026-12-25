import UIKit

/// What keeps the keys readable whatever a theme or a custom layout asks for. The presets and
/// Apple's own colours already read well and draw exactly as they did.
nonisolated extension KeyboardThemeColors {
    /// WCAG AA's contrast for text, and its floor for large type and symbols.
    static let textContrast = 4.5
    static let symbolContrast = 3.0

    /// Whether the return key's glyph, and what else sits on its colour, is black: only where
    /// white can't be made out. White over Apple's own blue is 4.0:1 and stays.
    var actionTakesDarkInk: Bool {
        RGB(actionFillHex).contrast(with: RGB(0xFFFFFF)) < Self.symbolContrast
    }

    /// The space bar's language name: grey, or white at 0.7, and on a key where that doesn't read
    /// the label's own colour, dimmed only while it still does.
    var mutedLabel: UIColor {
        let key = RGB(keyFillHex)
        let label = RGB(hasDarkLabels ? 0x000000 : 0xFFFFFF)
        func reads(_ ink: RGB, alpha: Double) -> Bool { ink.over(key, alpha: alpha).contrast(with: key) >= Self.textContrast }
        let (ink, alpha) = hasDarkLabels ? (RGB(0x525763), 1.0) : (label, 0.7)
        if reads(ink, alpha: alpha) { return ink.uiColor.withAlphaComponent(alpha) }
        return label.uiColor.withAlphaComponent(reads(label, alpha: 0.85) ? 0.85 : 1)
    }

    /// `base` a lightness step on, for one of a key's states: `delta` as given, or as far the
    /// other way where that would take a readable label under `textContrast`. A label that
    /// started under it never gets worse.
    static func state(of base: RGB, step delta: Double, label: RGB) -> RGB {
        let usual = base.shiftingLightness(by: delta)
        let floor = min(textContrast, base.contrast(with: label))
        return usual.contrast(with: label) >= floor ? usual : base.shiftingLightness(by: -delta)
    }
}

nonisolated extension RGB {
    /// This colour at `alpha` over an opaque one.
    func over(_ below: RGB, alpha: Double) -> RGB {
        func mix(_ shift: UInt32) -> UInt32 {
            let top = Double((hex >> shift) & 0xFF), bottom = Double((below.hex >> shift) & 0xFF)
            return UInt32((top * alpha + bottom * (1 - alpha)).rounded()) << shift
        }
        return RGB(mix(16) | mix(8) | mix(0))
    }
}

nonisolated extension UIFont {
    /// This font, made smaller only where `text` is wider than `width`: a custom layout's key or
    /// held option can be a word, and a pop-up is little wider than a letter.
    func fitting(_ text: String, width: CGFloat) -> UIFont {
        let wide = (text as NSString).size(withAttributes: [.font: self]).width
        return wide > width && width > 0 ? withSize(pointSize * width / wide) : self
    }
}
