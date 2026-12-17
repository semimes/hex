nonisolated enum KeyboardHints {
    private static let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    private static let symbols = [
        KeyboardLayout.numberRowDigits,
        ["@", "#", "$", "%", "&", "-", "(", ")", ":"],
        ["\"", "'", ",", ".", "!", "?", "/"],
    ]

    static func hint(for letter: String, row: Int, numberRow: Bool) -> String? {
        guard letters.indices.contains(row), !(row == 0 && numberRow),
              letter.count == 1, let character = letter.first,
              let index = letters[row].firstIndex(of: character) else { return nil }
        return symbols[row][letters[row].distance(from: letters[row].startIndex, to: index)]
    }
}
