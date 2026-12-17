import Foundation

@MainActor
extension AutocorrectEngine {
    private static let romanianClitics: [String: Set<String>] = [
        "l": ["am", "ai", "a", "au"],
        "m": ["am", "ai", "a", "au"],
        "s": ["a", "au"],
        "n": ["am", "ai", "a", "au", "are"],
        "mi": ["am", "ai", "a", "au"],
        "ți": ["am", "ai", "a", "au"],
        "te": ["am", "ai", "a", "au"],
        "ne": ["am", "ai", "a", "au"],
        "v": ["am", "ai", "a", "au"],
        "le": ["am", "ai", "a", "au"],
        "i": ["am", "ai", "a", "au"],
        "într": ["o", "un"],
        "dintr": ["o", "un"],
    ]

    func romanianCliticFix(before: String, token: String) -> (original: String, replacement: String)? {
        guard language == .romanian || partner?.language == .romanian,
              before.hasSuffix(token) else { return nil }
        let previous = before.dropLast(token.count)
        guard previous.last == " " else { return nil }
        let left = String(previous.dropLast())
        guard let head = Self.currentToken(in: left), left.hasSuffix(head) else { return nil }
        let lower = head.lowercased()
        let normalized = switch lower {
        case "ti", "ţi": "ți"
        case "intr": "într"
        default: lower
        }
        guard Self.romanianClitics[normalized]?.contains(token.lowercased()) == true else { return nil }
        if normalized == "i", token.lowercased() == "am" {
            let context = String(left.dropLast(head.count))
            if let partner, language.usesEnglishFixes || partner.language.usesEnglishFixes {
                let lean = languageLean(partner, before: context)
                if language == .romanian {
                    guard lean < 0 || (lean == 0 && head != "I") else { return nil }
                } else {
                    guard lean > 0 else { return nil }
                }
            }
        }
        let original = head + " " + token
        return (original, Self.matchCase(of: original, onto: normalized + "-" + token.lowercased()))
    }
}
