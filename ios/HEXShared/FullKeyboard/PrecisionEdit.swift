import Foundation

/// One reversible backspace, scoped to the Edit tab. Never infer hidden text from a
/// partial match: if the host changes its window, the inverse is no longer safe.
struct PrecisionEdit {
    struct Context: Equatable {
        let document: UUID?
        var before: String?
        let after: String?

        /// The proxy counts UTF-16 units, not Swift Characters. Walk only the side
        /// it supplied, stopping at the visible edge even in the middle of a word.
        func offset(forward: Bool, word: Bool) -> Int {
            guard let text = forward ? after : before else { return 0 }
            var rest = text[...]
            var distance = 0
            var inWord = false
            while let character = forward ? rest.popFirst() : rest.popLast() {
                let letter = character.isLetter || character.isNumber
                if inWord && !letter {
                    let next = forward ? rest.first : rest.last
                    guard character == "'" || character == "’" || character == "-",
                          next?.isLetter == true else { break }
                }
                distance += character.utf16.count
                if !word { break }
                inWord = inWord || letter
            }
            return forward ? distance : -distance
        }
    }

    let original: Context
    let deleted: Context
    let character: String
    var canRedo = false

    init?(_ context: Context) {
        guard context.document != nil, context.after != nil,
              var before = context.before, let last = before.popLast() else { return nil }
        original = context
        var result = context
        result.before = before
        deleted = result
        character = String(last)
    }

    func matches(_ context: Context) -> Bool {
        context == (canRedo ? original : deleted)
    }
}
