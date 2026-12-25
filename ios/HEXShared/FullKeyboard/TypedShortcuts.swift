import Foundation

/// Labs › Shortcuts as you type: a macro with a shortcut ("adr") goes in when space, a closing mark
/// or return ends the shortcut, the way iOS's text replacements do
/// (`AutocorrectEngine.textReplacement`), and the bar shows it first. It goes in exactly as
/// written, whatever the shortcut's capitals.
nonisolated struct TypedShortcuts {
    static let lengths = 2...32

    private let macros: [String: KeyboardMacro]

    /// Nil when no macro has a shortcut. Of two with the same one, the first keeps it.
    init?(_ macros: [KeyboardMacro]) {
        let named = macros.filter(Self.canExpand).compactMap { macro in
            macro.shortcut.flatMap(Self.normalized).map { ($0.lowercased(), macro) }
        }
        guard !named.isEmpty else { return nil }
        self.macros = Dictionary(named, uniquingKeysWith: { first, _ in first })
    }

    /// `raw` as a shortcut: 2 to 32 characters with no spaces, a straight apostrophe (as the keys
    /// read text). Nil when it isn't one.
    static func normalized(_ raw: String) -> String? {
        let shortcut = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
        guard lengths.contains(shortcut.count), !shortcut.contains(where: \.isWhitespace) else { return nil }
        return shortcut
    }

    /// Whether a macro can go in as you type: its text is known without running a script or reading
    /// the clipboard, which the bar would do at every shortcut typed.
    static func canExpand(_ macro: KeyboardMacro) -> Bool {
        !macro.runsScript && !KeyboardMacroExpander.usesClipboard(macro) && !macro.text.isEmpty
    }

    /// `text` as the bar shows it: its first line, cut short, with an ellipsis for the rest.
    static func label(_ text: String) -> String {
        let line = text.prefix { !$0.isNewline }
        return line.count < text.count || line.count > 80 ? line.prefix(80) + "…" : text
    }

    /// What `typed` puts in, its tokens filled; nil when it's no shortcut. The cursor stays after
    /// the text, wherever the macro has `{cursor}`.
    func text(for typed: String, now: Date = Date()) -> String? {
        guard let macro = macros[typed.lowercased()] else { return nil }
        let text = KeyboardMacroExpander.cursorSplit(
            KeyboardMacroExpander.expand(macro.text, KeyboardMacroContext(now: now))
        ).text
        return text.isEmpty ? nil : text
    }
}
