import Foundation
import UIKit

/// The surface every keycap takes: a theme's look on top of its colours. Each is drawn by
/// `CGContext.fillKeycap`, so the keyboard, its previews and its pop-ups agree.
nonisolated enum KeyboardKeyMaterial: String, Codable, CaseIterable, Sendable {
    /// Flat keys of one colour, as Apple's.
    case solid
    /// A polished highlight across the top of each key and a soft shade at its foot.
    case gloss
    /// Frosted keys: the key colour thinned so iOS's glass shows through, under a bright rim.
    case glass

    var name: String {
        switch self {
        case .solid: String(localized: "Solid")
        case .gloss: String(localized: "Gloss")
        case .glass: String(localized: "Glass")
        }
    }

    var detail: String {
        switch self {
        case .solid: String(localized: "Flat keys of one color")
        case .gloss: String(localized: "A polished highlight on every key")
        case .glass: String(localized: "Frosted keys that let iOS’s glass show through")
        }
    }
}

/// What the keys look like: a theme's colours (nil for Automatic, Apple's own keys) and their
/// material. The one value the keyboard's palette needs from a theme.
nonisolated struct KeyboardKeyStyle: Equatable, Sendable {
    var colors: KeyboardThemeColors?
    var material: KeyboardKeyMaterial

    static let automatic = KeyboardKeyStyle(colors: nil, material: .solid)

    init(colors: KeyboardThemeColors?, material: KeyboardKeyMaterial) {
        self.colors = colors
        self.material = material
    }

    init(preset: KeyboardTheme) {
        self.init(colors: preset.colors, material: .solid)
    }
}

/// Which theme the keyboard uses: a built-in preset, or a theme made in the builder, by its id
/// in the library. Stored as one string under `settings.keyboardTheme`: a preset's raw value,
/// as before themes could be made, or `custom:<UUID>`. A value an older build doesn't know
/// reads as Automatic there.
nonisolated enum KeyboardThemeSelection: Equatable, Hashable, Sendable {
    case preset(KeyboardTheme)
    case custom(UUID)

    static let automatic = KeyboardThemeSelection.preset(.automatic)
    private static let customPrefix = "custom:"

    init?(rawValue: String) {
        if rawValue.hasPrefix(Self.customPrefix) {
            guard let id = UUID(uuidString: String(rawValue.dropFirst(Self.customPrefix.count))) else { return nil }
            self = .custom(id)
        } else if let preset = KeyboardTheme(rawValue: rawValue) {
            self = .preset(preset)
        } else {
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case .preset(let preset): preset.rawValue
        case .custom(let id): Self.customPrefix + id.uuidString
        }
    }
}

/// A theme made in the builder, as one small JSON file that a profile can hold and that can be
/// exported and shared:
///
/// ```json
/// { "format": "hex.keyboard-theme", "version": 1, "id": "…", "name": "Lagoon",
///   "keys": "#1F6F78", "returnKey": "#F59E0B", "labels": "light", "material": "gloss" }
/// ```
///
/// It stores what a person picks, not every state's colour: pressed, held, pop-up and the
/// return key's pressed colour are derived from `keys` and `returnKey`
/// (`KeyboardThemeColors.derived`), the same recipe the tinted presets were made with.
/// Reading is lenient where it's safe: an unknown material is Solid and unknown labels are
/// Automatic, so a newer build's file still opens. A file from a newer version, another format,
/// or without both colours is refused.
nonisolated struct KeyboardThemeDocument: Codable, Hashable, Identifiable, Sendable {
    static let format = "hex.keyboard-theme"
    static let currentVersion = 1
    static let maxNameLength = 40

    /// White or black labels, or whichever reads better on the keys.
    enum Labels: String, Codable, CaseIterable, Hashable, Sendable {
        case automatic
        case light
        case dark
    }

    var id: UUID
    var name: String
    /// The keycaps' colour, `#RRGGBB`.
    var keys: RGB
    /// The return key's action colour (Send, Go, Search), `#RRGGBB`.
    var returnKey: RGB
    var labels: Labels
    var material: KeyboardKeyMaterial

    init(
        id: UUID = UUID(),
        name: String,
        keys: RGB,
        returnKey: RGB,
        labels: Labels = .automatic,
        material: KeyboardKeyMaterial = .solid
    ) {
        self.id = id
        self.name = Self.cleanName(name)
        self.keys = keys
        self.returnKey = returnKey
        self.labels = labels
        self.material = material
    }

    /// A preset as a theme to edit: its key and return colours, its labels, Solid.
    init(copying preset: KeyboardTheme, id: UUID = UUID(), name: String? = nil) {
        let colors = preset.colors ?? KeyboardTheme.white.colors!
        self.init(
            id: id,
            name: name ?? preset.name,
            keys: RGB(colors.keyFillHex),
            returnKey: RGB(colors.actionFillHex),
            labels: colors.hasDarkLabels ? .dark : .light
        )
    }

    /// Whether the keys take black labels: as chosen, or by contrast with the keys.
    var hasDarkLabels: Bool {
        switch labels {
        case .light: false
        case .dark: true
        case .automatic: keys.contrast(with: RGB(0x000000)) > keys.contrast(with: RGB(0xFFFFFF))
        }
    }

    var colors: KeyboardThemeColors {
        .derived(keys: keys.hex, returnKey: returnKey.hex, hasDarkLabels: hasDarkLabels)
    }

    var style: KeyboardKeyStyle {
        KeyboardKeyStyle(colors: colors, material: material)
    }

    /// The labels' contrast with the keys at rest, for the builder's warning under 4.5:1.
    var labelContrast: Double {
        keys.contrast(with: hasDarkLabels ? RGB(0x000000) : RGB(0xFFFFFF))
    }

    static func cleanName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? String(localized: "My theme") : trimmed
        return String(name.prefix(maxNameLength))
    }

    // MARK: File

    enum FileError: Error, Equatable {
        case unreadable
        case wrongFormat
        case newerVersion(Int)
    }

    private enum CodingKeys: String, CodingKey {
        case format, version, id, name, keys, returnKey, labels, material
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard try container.decode(String.self, forKey: .format) == Self.format else {
            throw FileError.wrongFormat
        }
        let version = try container.decode(Int.self, forKey: .version)
        guard version <= Self.currentVersion else { throw FileError.newerVersion(version) }
        id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        name = Self.cleanName((try? container.decode(String.self, forKey: .name)) ?? "")
        keys = try container.decode(RGB.self, forKey: .keys)
        returnKey = try container.decode(RGB.self, forKey: .returnKey)
        labels = (try? container.decode(String.self, forKey: .labels)).flatMap(Labels.init(rawValue:)) ?? .automatic
        material = (try? container.decode(String.self, forKey: .material))
            .flatMap(KeyboardKeyMaterial.init(rawValue:)) ?? .solid
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.format, forKey: .format)
        try container.encode(Self.currentVersion, forKey: .version)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(keys, forKey: .keys)
        try container.encode(returnKey, forKey: .returnKey)
        try container.encode(labels, forKey: .labels)
        try container.encode(material, forKey: .material)
    }

    /// The theme as a file: pretty-printed JSON with sorted keys, so a shared file reads well.
    func fileData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    static func read(_ data: Data) throws -> KeyboardThemeDocument {
        do {
            return try JSONDecoder().decode(KeyboardThemeDocument.self, from: data)
        } catch let error as FileError {
            throw error
        } catch {
            throw FileError.unreadable
        }
    }
}

/// An opaque sRGB colour, written `#RRGGBB` in a theme file.
nonisolated struct RGB: Codable, Equatable, Hashable, Sendable {
    let hex: UInt32

    init(_ hex: UInt32) {
        self.hex = hex & 0xFFFFFF
    }

    init?(string: String) {
        var text = string.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(value)
    }

    init(_ color: UIColor) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ c: CGFloat) -> UInt32 { UInt32((min(1, max(0, c)) * 255).rounded()) }
        self.init(byte(r) << 16 | byte(g) << 8 | byte(b))
    }

    var string: String { String(format: "#%06X", hex) }

    var uiColor: UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let rgb = RGB(string: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not #RRGGBB: \(text)"))
        }
        self = rgb
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(string)
    }

    private var channels: (Double, Double, Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = channels
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The same hue and chroma at an OKLCH lightness `delta` higher (lower when negative),
    /// pulled back into sRGB by lowering chroma where the new lightness can't hold it.
    func shiftingLightness(by delta: Double) -> RGB {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func gamma(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
        let (r, g, b) = channels
        let (lr, lg, lb) = (linear(r), linear(g), linear(b))
        let l = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb)
        let m = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb)
        let s = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let target = min(1, max(0, lightness + delta))

        func rgb(chroma scale: Double) -> (Double, Double, Double)? {
            let (ca, cb) = (a * scale, bb * scale)
            let l3 = pow(target + 0.3963377774 * ca + 0.2158037573 * cb, 3)
            let m3 = pow(target - 0.1055613458 * ca - 0.0638541728 * cb, 3)
            let s3 = pow(target - 0.0894841775 * ca - 1.2914855480 * cb, 3)
            let out = (
                4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3,
                -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3,
                -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3
            )
            let tolerance = 0.0005
            guard [out.0, out.1, out.2].allSatisfy({ $0 >= -tolerance && $0 <= 1 + tolerance }) else { return nil }
            return out
        }

        var scale = 1.0
        var result = rgb(chroma: scale)
        while result == nil, scale > 0 {
            scale = max(0, scale - 0.05)
            result = rgb(chroma: scale)
        }
        let (fr, fg, fb) = result ?? (target, target, target)
        func byte(_ c: Double) -> UInt32 { UInt32((min(1, max(0, gamma(c))) * 255).rounded()) }
        return RGB(byte(fr) << 16 | byte(fg) << 8 | byte(fb))
    }
}

nonisolated extension KeyboardThemeColors {
    /// Every state's colour from the keys and the return key, by the tinted presets' recipe in
    /// OKLCH: each state a fixed lightness step from the keys (pressed 0.09, held 0.11, a held
    /// shift, delete, globe, emoji or return 0.14, a held space 0.045, the pop-up 0.04, the
    /// accent callout's choice 0.14). Dark keys under white labels step lighter, as on dark
    /// glass; light keys under black labels step darker, as Apple's white keys do. A pressed
    /// return key is 0.08 darker either way. A state that would lose its label steps the other
    /// way instead (`state(of:step:label:)`).
    static func derived(keys: UInt32, returnKey: UInt32, hasDarkLabels: Bool) -> KeyboardThemeColors {
        let base = RGB(keys)
        let direction: Double = hasDarkLabels ? -1 : 1
        let label = RGB(hasDarkLabels ? 0x000000 : 0xFFFFFF)
        func step(_ delta: Double) -> UInt32 { state(of: base, step: direction * delta, label: label).hex }
        // The pop-up stands out from the keys around it: lighter on dark keys; on light keys,
        // the keys' own colour, as Apple's white pop-up over white keys.
        return KeyboardThemeColors(
            hasDarkLabels: hasDarkLabels,
            keyFill: base.hex,
            keyPressedFill: step(0.09),
            keyHeldFill: step(0.11),
            functionHeldFill: step(0.14),
            spaceHeldFill: step(0.045),
            bubbleFill: hasDarkLabels ? base.hex : step(0.04),
            accentSelectFill: step(0.14),
            actionFill: returnKey,
            actionPressedFill: RGB(returnKey).shiftingLightness(by: -0.08).hex
        )
    }
}

/// The themes made in the builder, saved as one JSON array under `keyboard.themes` in the App
/// Group, so the keyboard reads the one it's set to. One entry that can't be read is skipped
/// rather than losing the rest.
nonisolated struct KeyboardThemeLibrary {
    static let key = "keyboard.themes"
    static let maxThemes = 50

    let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var themes: [KeyboardThemeDocument] {
        get {
            guard let data = defaults?.data(forKey: Self.key),
                  let entries = try? JSONDecoder().decode([LenientEntry].self, from: data)
            else { return [] }
            return entries.compactMap(\.theme)
        }
        nonmutating set {
            let kept = Array(newValue.prefix(Self.maxThemes))
            defaults?.set(try? JSONEncoder().encode(kept), forKey: Self.key)
        }
    }

    func theme(id: UUID) -> KeyboardThemeDocument? {
        themes.first { $0.id == id }
    }

    /// Adds the theme, or replaces the one with its id.
    func save(_ theme: KeyboardThemeDocument) {
        var all = themes
        if let index = all.firstIndex(where: { $0.id == theme.id }) {
            all[index] = theme
        } else {
            all.append(theme)
        }
        themes = all
    }

    func delete(id: UUID) {
        themes = themes.filter { $0.id != id }
    }

    private struct LenientEntry: Decodable {
        let theme: KeyboardThemeDocument?
        init(from decoder: Decoder) throws {
            theme = try? KeyboardThemeDocument(from: decoder)
        }
    }
}
