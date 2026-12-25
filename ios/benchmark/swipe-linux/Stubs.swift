import CoreGraphics
import Foundation

// Linux stand-ins for what the decoder's sources name from the rest of the keyboard (README.md).
// The decoder, its models, the mix and the spellings are the keyboard's own files; these are the
// pieces of UIKit-bound code around them that the benchmark and its tests need to compile.

/// Named by the decoder's signatures, never used by a swipe.
struct TypingLMWordOdds: Sendable {}
struct TypingLMWordTable { struct Request: Sendable {} }
struct TypingJournalKeyStats: Sendable { var count = 0; var meanOffset = CGVector.zero }

enum KeyboardLanguage: String { case english = "en", romanian = "ro" }

/// As much of a layout as `TypingDecoder.Keys(layout:)` reads.
struct KeyboardLayout {
    enum Layer { case letters }
    enum Kind { case space, character }
    struct Key { var kind: Kind; var frame: CGRect; var character: String? }
    struct Metrics { var gap: CGFloat = 0; var keyHeight: CGFloat = 0; var rowGap: CGFloat = 0 }
    struct Split { var pitch: CGFloat; var leftEdge: CGFloat; var rightEdge: CGFloat; var shift: CGFloat; var gap: CGFloat }
    var layer: Layer = .letters
    var keys: [Key] = []
    var metrics = Metrics()
    var characterWidth: CGFloat = 0
    var split: Split?
    func unsplitX(_ x: CGFloat) -> CGFloat { x }

    /// English's letters on an iPhone `width` points wide: ten keys a row with a 6 pt gap, rows
    /// 54 pt apart. Not the keyboard's own metrics, which differ by a point or two a device.
    init(width: CGFloat, language: KeyboardLanguage) {
        let gap: CGFloat = 6, side: CGFloat = 3
        let keyWidth = (width - 2 * side - 9 * gap) / 10
        metrics = Metrics(gap: gap, keyHeight: 42, rowGap: 12)
        characterWidth = keyWidth
        for (r, row) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            let left = side + CGFloat(10 - row.count) / 2 * (keyWidth + gap)
            for (i, c) in row.enumerated() {
                keys.append(Key(
                    kind: .character,
                    frame: CGRect(x: left + CGFloat(i) * (keyWidth + gap), y: CGFloat(r) * 54, width: keyWidth, height: 42),
                    character: String(c)
                ))
            }
        }
    }
}

/// A sorted word list read whole into a dictionary, where the keyboard maps the file and
/// bisects it in place (`HEXShared/Spelling/HexWordList.swift`, which needs `Compression`).
final class HexWordList: @unchecked Sendable {
    private var lines: [String: String] = [:]

    init() {}

    init?(path: String) {
        guard let data = FileManager.default.contents(atPath: path), let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n") {
            guard let tab = line.firstIndex(of: "\t") else { lines[String(line)] = ""; continue }
            lines[String(line[..<tab])] = String(line[line.index(after: tab)...])
        }
    }

    convenience init?(url: URL) { self.init(path: url.path) }

    func contains(_ word: String) -> Bool { lines[word] != nil }
    func value(of word: String) -> Int? { lines[word].flatMap { Int($0) } }
    func text(of word: String) -> String? { lines[word].flatMap { $0.isEmpty ? nil : $0 } }

    /// The list beside the executable, where build.sh links the keyboard's models for the tests.
    static func bundled(_ language: String, _ kind: String = "valid") -> HexWordList? {
        Bundle.main.url(forResource: language, withExtension: kind).flatMap { HexWordList(url: $0) }
    }
}

extension RomanianDiacritics {
    static var bundled: HexWordList? { list }
    private static let list = HexWordList.bundled("ro", "diacritics")
}
