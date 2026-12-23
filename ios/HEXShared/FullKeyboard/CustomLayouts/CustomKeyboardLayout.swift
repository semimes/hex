import Foundation

/// A layout you made in Settings › Keyboard › Layouts: a copy of one of a language's built-in
/// layouts (`KeyboardLetterLayout`) whose pages you edit key by key: the letters, the 123 and
/// #+= pages, and pages of your own, which a key opens (`KeyAction.page`). The bottom row
/// (123/ABC, space, return), shift and delete stay where every Hex keyboard has them.
///
/// It keeps the language it types (for the dictionary, autocorrect and bilingual typing) and
/// the layout it was copied from (`base`), which a build without custom layouts falls back to.
/// Saved as JSON (`CustomLayoutStore`); the same JSON is the export format (`KeyboardSetupFile`).
nonisolated struct CustomKeyboardLayout: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// One key: what a tap types, what the keycap shows when that differs, what a hold offers,
    /// and what it does instead of typing, if anything.
    struct Key: Codable, Equatable, Hashable, Sendable {
        /// The text a tap types, lowercase; shift types it in capitals (only its first letter
        /// when it is longer than one). Any short text works (".com", "th").
        var output: String
        /// What the keycap shows instead of `output`; nil shows `output`.
        var label: String?
        /// A hold's options after `output`, in order. Nil keeps the language's own list.
        var alternates: [String]?
        /// What a tap does instead of typing `output` (`KeyAction`); nil types it.
        var action: KeyAction?

        init(output: String, label: String? = nil, alternates: [String]? = nil, action: KeyAction? = nil) {
            self.output = output
            self.label = label
            self.alternates = alternates
            self.action = action
        }

        /// What the keycap shows.
        var shownLabel: String { label.flatMap { $0.isEmpty ? nil : $0 } ?? output }
    }

    /// One page of keys. The letters, 123 and #+= pages are always there; `rows` nil on the 123
    /// and #+= pages is the built-in page as the device draws it (an iPad's differs from an
    /// iPhone's), until you edit it.
    struct Page: Codable, Equatable, Hashable, Sendable {
        var id: KeyboardLayer
        /// A page of your own's name, which the key that opens it shows by default.
        var name: String?
        /// Three rows: rows 1 and 2 across the keyboard, row 3 between its left key (shift on
        /// letters, the other symbol page's key elsewhere) and delete.
        var rows: [[Key]]?
        /// A row above the three in the number row's band.
        var topRow: [Key]?

        init(id: KeyboardLayer, name: String? = nil, rows: [[Key]]? = nil, topRow: [Key]? = nil) {
            self.id = id
            self.name = name
            self.rows = rows
            self.topRow = topRow
        }
    }

    /// The longest text one key types or one alternate offers.
    static let maxOutputLength = 12
    /// Keys a row may hold: Apple's widest letter row (Ukrainian) has 12.
    static let maxKeysPerRow = 14
    /// A hold's options at most after the key's own: Apple's widest callout (English a) holds 11.
    static let maxAlternates = 16
    /// Pages of your own at most.
    static let maxCustomPages = 8

    var id: UUID
    var name: String
    var language: KeyboardLanguage
    var base: KeyboardLetterLayout
    /// Letters, 123 and #+= first, then pages of your own (`sanitized` keeps them so).
    var pages: [Page]

    init(id: UUID = UUID(), name: String, language: KeyboardLanguage, base: KeyboardLetterLayout, pages: [Page]) {
        self.id = id
        self.name = name
        self.language = language
        self.base = base
        self.pages = pages
    }

    /// An editable copy of `language`'s `letters` layout, its letter keys and their holds as they
    /// are; the 123 and #+= pages stay built in until edited (`materialized`).
    static func duplicate(_ language: KeyboardLanguage, letters: KeyboardLetterLayout, name: String? = nil) -> CustomKeyboardLayout {
        let letters = language.offered(letters)
        let rows = language.letterRows(letters).map { row in
            row.map { Key(output: $0, alternates: AccentCatalog.options(for: $0, uppercase: false, language: language, letters: letters).map { Array($0.dropFirst()) }) }
        }
        return CustomKeyboardLayout(
            name: name ?? "\(language.layoutName(letters)) copy", language: language, base: letters,
            pages: [Page(id: .letters, rows: rows), Page(id: .numbers), Page(id: .symbols)]
        )
    }

    func page(_ layer: KeyboardLayer) -> Page? {
        pages.first { $0.id == layer }
    }

    /// The pages of your own, in order.
    var customPages: [Page] { pages.filter { if case .custom = $0.id { true } else { false } } }

    /// `layer`'s rows as `KeyboardLayout` builds them, outputs only; nil where the page is built in.
    func rows(for layer: KeyboardLayer) -> [[String]]? {
        guard let rows = page(layer)?.rows else { return nil }
        let three = (rows + Array(repeating: [], count: max(0, 3 - rows.count))).prefix(3)
        return three.map { $0.map(\.output) }
    }

    /// The band's keys on `layer`, if that page has a top row.
    func topRow(for layer: KeyboardLayer) -> [Key]? {
        page(layer)?.topRow.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Whether any page has a top row: the band then shows on every page, so the keyboard keeps
    /// its height from page to page.
    var hasTopRow: Bool { pages.contains { $0.topRow?.isEmpty == false } }

    /// The macros this layout's keys run, in key order.
    var macroIDs: [UUID] {
        pages.flatMap { ($0.topRow ?? []) + ($0.rows ?? []).joined() }.compactMap(\.action?.macro)
    }

    /// `layer`'s keys in `row` (`KeyboardLayout.numberRowIndex` the top row), in order.
    func keys(on layer: KeyboardLayer, row: Int) -> [Key] {
        guard let page = page(layer) else { return [] }
        if row == KeyboardLayout.numberRowIndex { return page.topRow ?? [] }
        guard let rows = page.rows, rows.indices.contains(row) else { return [] }
        return rows[row]
    }

    /// The key on `layer` typing `output`, top row first; nil when none does.
    func key(on layer: KeyboardLayer, typing output: String) -> Key? {
        guard let page = page(layer) else { return nil }
        let lower = output.lowercased()
        return ((page.topRow ?? []) + (page.rows ?? []).joined()).first { $0.output == lower || $0.output == output }
    }

    /// A hold's options for `base` on `layer` (the key's own output first), or nil to use the language's.
    func alternates(for base: String, on layer: KeyboardLayer = .letters, uppercase: Bool) -> [String]? {
        guard let key = key(on: layer, typing: base), let alternates = key.alternates, !alternates.isEmpty else { return nil }
        let list = [key.output] + alternates.filter { $0 != key.output }
        return uppercase ? list.map { $0.uppercased() } : list
    }

    /// Each letter's (row, column) for autocorrect's neighbouring-key cost, as `KeyboardLanguage
    /// .keyCoordinates` gives a built-in layout's: rows centred under the widest, as drawn.
    var keyCoordinates: [Character: (Double, Double)] {
        let rows = rows(for: .letters) ?? []
        let widest = Double(rows.map(\.count).max() ?? 0)
        var map: [Character: (Double, Double)] = [:]
        for (row, keys) in rows.enumerated() {
            let offset = (widest - Double(keys.count)) / 2
            for (column, output) in keys.enumerated() where output.count == 1 {
                guard let character = output.first, map[character] == nil else { continue }
                map[character] = (Double(row), Double(column) + offset)
            }
        }
        return map
    }

    /// `layer`'s page with its rows written out, for editing: the built-in page's keys (as an
    /// iPhone draws it) where it had none.
    func materialized(_ layer: KeyboardLayer) -> CustomKeyboardLayout {
        guard let index = pages.firstIndex(where: { $0.id == layer }), pages[index].rows == nil else { return self }
        var copy = self
        let builtIn: [[String]] = switch layer {
        case .letters, .numbers, .symbols: KeyboardLayout.characterRows(for: layer, language: language, letters: base)
        case .custom: [[], [], []]
        }
        copy.pages[index].rows = builtIn.map { $0.map { Key(output: $0) } }
        return copy
    }

    /// Adds a page of your own named `name`, and returns its id.
    mutating func addPage(named name: String) -> KeyboardLayer {
        let layer = KeyboardLayer.custom(UUID())
        pages.append(Page(id: layer, name: name, rows: [[], [], []]))
        return layer
    }

    /// Removes a page of your own, and every key that opened it.
    mutating func removePage(_ layer: KeyboardLayer) {
        guard case .custom = layer else { return }
        pages.removeAll { $0.id == layer }
        for index in pages.indices {
            pages[index].rows = pages[index].rows?.map { $0.filter { $0.action?.page != layer } }
            pages[index].topRow = pages[index].topRow?.filter { $0.action?.page != layer }
        }
    }

    /// The layout made safe to type on: a name, the three built-in pages first and at most
    /// `maxCustomPages` of your own, three rows a page, at most `maxKeysPerRow` keys a row with a
    /// short output each (a key with an action and no output types its label), and at most
    /// `maxAlternates` short alternates. What a file you import or an older build saved can't
    /// break the keyboard.
    func sanitized() -> CustomKeyboardLayout {
        func clean(_ key: Key) -> Key? {
            let label = key.label.map { String($0.prefix(Self.maxOutputLength)) }.flatMap { $0.isEmpty ? nil : $0 }
            var output = String(key.output.prefix(Self.maxOutputLength))
            if output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key.action != nil {
                output = label ?? key.action?.type ?? ""
            }
            guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            var seen = Set([output])
            let alternates = key.alternates?
                .map { String($0.prefix(Self.maxOutputLength)) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
                .prefix(Self.maxAlternates)
            return Key(output: output, label: label, alternates: alternates.map(Array.init), action: key.action)
        }
        func cleanRow(_ row: [Key]) -> [Key] { Array(row.compactMap(clean).prefix(Self.maxKeysPerRow)) }
        func cleanPage(_ page: Page) -> Page {
            var rows = page.rows.map { Array($0.prefix(3).map(cleanRow)) }
            while let count = rows?.count, count < 3 { rows?.append([]) }
            let top = page.topRow.map(cleanRow).flatMap { $0.isEmpty ? nil : $0 }
            let name = page.name.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24)) }
            return Page(id: page.id, name: name, rows: rows, topRow: top)
        }
        var pages: [Page] = [KeyboardLayer.letters, .numbers, .symbols].map { layer in
            self.pages.first { $0.id == layer }.map(cleanPage) ?? Page(id: layer)
        }
        if pages[0].rows == nil {
            pages[0].rows = Self.duplicate(language, letters: base).pages[0].rows
        }
        var seen = Set<KeyboardLayer>()
        let own = self.pages.filter { if case .custom = $0.id { seen.insert($0.id).inserted } else { false } }
        pages += own.prefix(Self.maxCustomPages).map(cleanPage)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return CustomKeyboardLayout(
            id: id, name: trimmed.isEmpty ? language.layoutName(base) : String(trimmed.prefix(40)),
            language: language, base: language.offered(base), pages: pages
        )
    }
}

/// What a custom layout's key does instead of typing: kept as a type and its values so a
/// later Hex can add actions (macros, snippets, cursor moves) without changing the file
/// format. A Hex that doesn't know an action's type types the key's output instead.
nonisolated struct KeyAction: Codable, Equatable, Hashable, Sendable {
    /// "page" opens the page named in `value` (`KeyboardLayer`'s saved form); "macro" runs the
    /// macro whose id is `value` (Settings › Labs › Macros, `KeyboardMacroStore`).
    var type: String
    var value: String?
    /// A list for actions that take one (a macro's steps).
    var values: [String]?

    init(type: String, value: String? = nil, values: [String]? = nil) {
        self.type = type
        self.value = value
        self.values = values
    }

    static func page(_ layer: KeyboardLayer) -> KeyAction {
        KeyAction(type: "page", value: layer.savedName)
    }

    /// The page this action opens, if it opens one.
    var page: KeyboardLayer? {
        type == "page" ? value.flatMap(KeyboardLayer.init(savedName:)) : nil
    }

    static func macro(_ id: UUID) -> KeyAction {
        KeyAction(type: "macro", value: id.uuidString)
    }

    /// The macro this action runs, if it runs one.
    var macro: UUID? {
        type == "macro" ? value.flatMap(UUID.init(uuidString:)) : nil
    }
}

extension KeyboardLayer: Codable {
    /// "letters", "numbers", "symbols", or "custom:<uuid>".
    var savedName: String {
        switch self {
        case .letters: "letters"
        case .numbers: "numbers"
        case .symbols: "symbols"
        case .custom(let id): "custom:\(id.uuidString)"
        }
    }

    init?(savedName: String) {
        switch savedName {
        case "letters": self = .letters
        case "numbers": self = .numbers
        case "symbols": self = .symbols
        default:
            guard savedName.hasPrefix("custom:"), let id = UUID(uuidString: String(savedName.dropFirst(7))) else { return nil }
            self = .custom(id)
        }
    }

    init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let layer = KeyboardLayer(savedName: name) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown page \(name)"))
        }
        self = layer
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(savedName)
    }
}

extension KeyboardLanguage: Codable {}
extension KeyboardLetterLayout: Codable {}
