import Foundation

/// What Select in Sidekick's Editing panel has picked. A keyboard can't select text in an app, so
/// the range is kept here: the text the app's cursor passed since Select was turned on, with the
/// cursor at one end of it.
nonisolated struct EditingRange: Equatable {
    private(set) var text = ""
    /// The cursor went back from where Select began, so the range follows it.
    private(set) var cursorAtStart = false

    /// The app's cursor went over `passed`: away from where Select began it adds to the range,
    /// back towards it takes away from it.
    mutating func pass(_ passed: String, forward: Bool) {
        if text.isEmpty { cursorAtStart = !forward }
        if forward != cursorAtStart {
            text = forward ? text + passed : passed + text
        } else if passed.count <= text.count {
            text = String(forward ? text.dropFirst(passed.count) : text.dropLast(passed.count))
        } else {
            text = String(forward ? passed.dropFirst(text.count) : passed.dropLast(text.count))
            cursorAtStart = !forward
        }
    }

    /// Whether the text the app shares around its cursor still has the range where it was. The
    /// app may share less than the whole range.
    func holds(before: String, after: String) -> Bool {
        cursorAtStart ? EditingText.starts(after, with: text) : EditingText.ends(before, with: text)
    }
}

/// Reading the text an app shares around its cursor.
nonisolated enum EditingText {
    /// The text a word jump passes: to the start of the word before the cursor, or the end of the
    /// one after it, as Option and an arrow go on a Mac. It stops at a line's edge.
    static func word(in text: String, back: Bool) -> String {
        let characters = back ? Array(text.reversed()) : Array(text)
        guard let first = characters.first else { return "" }
        if first.isNewline { return String(first) }
        var end = 0
        while end < characters.count, !isWord(characters, end), !characters[end].isNewline { end += 1 }
        while end < characters.count, isWord(characters, end) { end += 1 }
        return back ? String(text.suffix(end)) : String(text.prefix(end))
    }

    /// Letters and digits, and an apostrophe between two of them ("don't").
    private static func isWord(_ text: [Character], _ index: Int) -> Bool {
        func isLetter(_ index: Int) -> Bool {
            text.indices.contains(index) && (text[index].isLetter || text[index].isNumber)
        }
        if isLetter(index) { return true }
        return "'’".contains(text[index]) && isLetter(index - 1) && isLetter(index + 1)
    }

    /// `shared`, the app's text before its cursor, ends with `text`, or shows only the end of it.
    /// Apps stop at a line break, so with nothing shared `text` has to end in one.
    static func ends(_ shared: String, with text: String) -> Bool {
        if shared.isEmpty { return text.last?.isNewline ?? true }
        return shared.hasSuffix(text) || text.hasSuffix(shared)
    }

    /// `ends(_:with:)` for the text after the cursor.
    static func starts(_ shared: String, with text: String) -> Bool {
        if shared.isEmpty { return text.first?.isNewline ?? true }
        return shared.hasPrefix(text) || text.hasPrefix(shared)
    }

    /// Whether the app's selection is all there in what iOS shares of it. Of three sentences or
    /// lines and up it gives the first and the last, joined, with nothing to tell: so only a
    /// selection within one can be trusted, and Cut on another would lose what's between them.
    static func isWhole(selection: String) -> Bool {
        var body = Substring(selection)
        while let last = body.last, last.isWhitespace || isStop(last) { body.removeLast() }
        var previous: Character?
        for character in body {
            // A period inside a word, a number or an address ends nothing.
            if character.isNewline || (character != "." && isStop(character)) { return false }
            if previous == ".", character.isWhitespace { return false }
            previous = character
        }
        return true
    }

    private static func isStop(_ character: Character) -> Bool { ".!?…。！？।؟".contains(character) }

    /// WebKit puts "\n " before a paragraph's text, which isn't in the field.
    static func withoutMarker(_ before: String) -> String {
        before.count > 2 && before.hasPrefix("\n ") ? String(before.dropFirst(2)) : before
    }

    /// One line of a range for the panel, its middle left out when it's long.
    static func preview(_ text: String, limit: Int = 44) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard line.count > limit else { return line }
        return line.prefix(limit / 2) + " … " + line.suffix(limit / 2)
    }
}
