import UIKit

/// Delete after an autocorrection, as on Apple's keyboard (black box, iOS 27.2): delete takes
/// only the space or mark after the corrected words, and Apple's text view then shows what you
/// typed in a bubble with an undo arrow. A keyboard can't draw in the text, so the strip's left
/// slot offers it instead, highlighted with the same arrow (`KeyboardSuggestion.Kind.revert`);
/// tapping it puts back what you typed, without the space, and space after that keeps it. For a
/// retroactive `t-1` repair, both 1-tap Backspace and the strip's revert pill immediately restore
/// `w_{t-1}` while preserving `w_t` and suppressing re-flipping in the current session.
@MainActor
extension FullKeyboardEngine {
    /// `suggestions` with the revert in the left slot, in place of the word as it reads (which
    /// space keeps anyway), while the cursor is right after the latest autocorrection or
    /// retroactive `t-1` repair.
    func offeringRevert(_ suggestions: [KeyboardSuggestion]) -> [KeyboardSuggestion] {
        if let live = activeRetroactiveUndo, !(isRomanianRespelling(live) && romanianSpellingSwap != nil) {
            let revert = KeyboardSuggestion(displayText: live.restoredPlain, replacement: live.restoredPlain, kind: .revert)
            let others = suggestions.filter {
                $0.kind != .keepLiteral && $0.replacement.caseInsensitiveCompare(live.restoredPlain) != .orderedSame
            }
            return [revert] + others.prefix(2)
        }
        if !spacePending, let correction = autocorrect.revertibleCorrection(before: typingContext) {
            let revert = KeyboardSuggestion(displayText: correction.original, replacement: correction.original, kind: .revert)
            let others = suggestions.filter {
                $0.kind != .keepLiteral && $0.replacement.caseInsensitiveCompare(correction.original) != .orderedSame
            }
            return [revert] + others.prefix(2)
        }
        if let reapply = activeRetroactiveReapply {
            let chip = KeyboardSuggestion(displayText: reapply.correctedPlain, replacement: reapply.correctedPlain, kind: .secondary)
            let filtered = suggestions.filter {
                $0.replacement.caseInsensitiveCompare(reapply.correctedPlain) != .orderedSame
            }
            return Array(filtered.prefix(2)) + [chip]
        }
        if let swap = romanianSpellingSwap {
            let chips = swap.offers.map { KeyboardSuggestion(displayText: $0, replacement: $0, kind: .secondary) }
            let others = suggestions.filter { s in !swap.offers.contains { $0.caseInsensitiveCompare(s.replacement) == .orderedSame } }
            return chips + others.prefix(3 - chips.count)
        }
        return offeringTyped(suggestions)
    }

    /// Romanian you may write either way ("fata" or "fața"): spellings the strip offers for the
    /// word just finished, or for the one before it once the next is in. What you typed comes
    /// first where the keyboard put marks in it and it's a word too, then the likeliest other spelling while the words
    /// around leave it likely enough (`AutocorrectEngine.romanianAlternative`). `current` is what
    /// the word reads and `tail` the text after it to the cursor.
    var romanianSpellingSwap: (current: String, offers: [String], tail: String)? {
        guard autocorrect.isEnabled, field.takesWords, target.autocorrectionType != .no,
              autocorrect.language == .romanian || autocorrect.workingPartner?.language == .romanian,
              let before = typingContext else { return nil }
        let held = spacePending
        guard held ? before.last?.isLetter == true : before.hasSuffix(" ") && !before.hasSuffix("  ") else { return nil }
        let ending = held ? "" : " "
        let text = String(before.dropLast(ending.count))
        let pieces = text.split(separator: " ", omittingEmptySubsequences: false)
        let words = Array(pieces.reversed().prefix { !$0.isEmpty && $0.allSatisfy(\.isLetter) }.reversed()).map(String.init)
        guard let last = words.last else { return nil }
        let context = AutocorrectEngine.sentenceWords(text, limit: 4)
        func offers(_ i: Int, typed: String?) -> [String] {
            let word = words[i]
            let other = autocorrect.romanianAlternative(
                to: word, previous: i > 0 ? words[i - 1] : nil, next: i + 1 < words.count ? words[i + 1] : nil,
                around: context.filter { $0 != word }
            )
            return [typed, other].compactMap { $0 }.reduce(into: [String]()) { list, offer in
                if offer != word, !list.contains(offer) { list.append(offer) }
            }
        }
        // What you typed, where the keyboard put marks in it (space just now, or the next word)
        // and Romanian's dictionary knows it as a word too ("fata", "sa"; not "stiu").
        let romanian = autocorrect.language == .romanian ? autocorrect : autocorrect.workingPartner
        func typed(_ word: String, plain: String?) -> String? {
            guard let plain, RomanianDiacritics.isPlain(plain.lowercased()), plain != word,
                  RomanianDiacritics.fold(word.lowercased()) == plain.lowercased(),
                  romanian?.knowsAsTyped(plain) == true else { return nil }
            return plain
        }
        let lastTyped = finishedWord.flatMap { $0.text == last ? typed(last, plain: $0.typed) : nil }
        let mine = offers(words.count - 1, typed: lastTyped)
        if !mine.isEmpty { return (last, mine, ending) }
        guard words.count >= 2 else { return nil }
        let previous = words[words.count - 2]
        let respelled = activeRetroactiveUndo.flatMap { $0.right == previous ? typed(previous, plain: RomanianDiacritics.fold($0.wrong)) : nil }
        let theirs = offers(words.count - 2, typed: respelled)
        return theirs.isEmpty ? nil : (previous, theirs, " " + last + ending)
    }

    /// Romanian you mix with English: a plain word before the one the next word revises
    /// (`RetroactiveWordRepair`) takes its diacritics once the sentence's words lean Romanian, as
    /// "si" in "Hi si eu stiu" does at "stiu". Called once space finishes a word; looks up to
    /// three words before the last two, within the sentence. The two words after it must lean
    /// Romanian (by two for a word English uses often) and, with the two before, not English. A
    /// word with marks and one you put back are left.
    func respellEarlierRomanian() {
        guard autocorrect.isEnabled, field.takesWords, target.autocorrectionType != .no,
              activeRetroactiveUndo == nil, let partner = autocorrect.workingPartner,
              autocorrect.language == .romanian || partner.language == .romanian,
              let before = typingContext else { return }
        let english = autocorrect.language == .romanian ? partner : autocorrect
        let romanian = autocorrect.language == .romanian ? autocorrect : partner
        let tail = before.hasSuffix(" ") && !before.hasSuffix("  ") ? " " : ""
        guard tail == " " || before.last?.isLetter == true else { return }
        let text = String(before.dropLast(tail.count))
        let pieces = text.split(separator: " ", omittingEmptySubsequences: false)
        var words = Array(pieces.reversed().prefix { !$0.isEmpty && $0.allSatisfy(\.isLetter) }.reversed()).map(String.init)
        guard words.count >= 3 else { return }
        let start = text.count - words.joined(separator: " ").count
        var changed = false
        for i in max(0, words.count - 5)..<(words.count - 2) where RomanianDiacritics.isPlain(words[i].lowercased()) {
            // The two words after it must lean Romanian (by two for a word English uses often), and
            // with the two before, not English.
            let after = Array(words[(i + 1)...].prefix(2)), around = Array(words[max(0, i - 2)..<i]) + after
            let needed = english.knowsAsTyped(words[i]) && english.isCommon(words[i]) ? 2 : 1
            guard autocorrect.romanianLean(after, english: english, romanian: romanian) >= needed,
                  autocorrect.romanianLean(around, english: english, romanian: romanian) >= 0 else { continue }
            let prefix = String(text.prefix(start + words[..<i].reduce(0) { $0 + $1.count + 1 }))
            guard let spelled = autocorrect.romanianSpelling(
                of: words[i], typed: words[i], previous: i > 0 ? words[i - 1] : nil, next: words[i + 1],
                startsSentence: AutocorrectEngine.startsSentence(before: prefix + words[i], token: words[i]), around: around
            ), spelled != words[i], RomanianDiacritics.fold(spelled.lowercased()) == words[i].lowercased(),
                  !retroactiveRepair.isSuppressed(wrong: words[i], right: spelled) else { continue }
            words[i] = spelled
            changed = true
        }
        guard changed else { return }
        let old = String(text.dropFirst(start)) + tail
        let new = words.joined(separator: " ") + tail
        let last = autocorrect.revertibleCorrection(before: text)
        typingLog?.edit("autocorrect", [
            TypingLogField("deleted", .string(old)),
            TypingLogField("inserted", .string(new)),
            TypingLogField("src", .string("earlier_romanian")),
        ])
        replaceRetroactiveSpan(
            from: old, to: new, plainInserted: new, prefixPlain: String(before.dropLast(old.count)),
            prefixCap: zip(old, new).prefix { $0 == $1 }.count
        )
        // Space's own fix, if any, stays one tap from what you typed.
        if let last { recordCorrection(original: last.original, corrected: last.corrected, ending: tail, changes: last.changes) }
    }

    /// A Romanian word the next word respelled with other marks: the strip offers what you typed
    /// (`romanianSpellingSwap`) rather than the spelling space put in.
    func isRomanianRespelling(_ unit: RetroactiveWordRepair.UndoUnit) -> Bool {
        unit.wrong != unit.right && RomanianDiacritics.fold(unit.wrong.lowercased()) == RomanianDiacritics.fold(unit.right.lowercased())
    }

    /// The strip's other spelling picked: it takes that word's place, and the next word leaves it.
    func acceptRomanianSpellingSwapIfNeeded(_ suggestion: KeyboardSuggestion) -> Bool {
        guard suggestion.kind == .secondary, let swap = romanianSpellingSwap, swap.offers.contains(suggestion.replacement),
              let before = typingContext else { return false }
        let held = spacePending
        if held { suggestionSpaceBefore = nil }
        retroactiveRepair.clearTransient()
        autocorrect.forgetCorrection()
        tokenTaps.removeAll()
        finishedWord = nil
        lastSpaceAt = nil
        typingLog?.edit("suggestion", [
            TypingLogField("deleted", .string(swap.current)),
            TypingLogField("inserted", .string(suggestion.replacement)),
            TypingLogField("src", .string("other_spelling")),
        ])
        let old = swap.current + swap.tail
        replaceRetroactiveSpan(
            from: old, to: suggestion.replacement + swap.tail, plainInserted: suggestion.replacement + swap.tail,
            prefixPlain: String(before.dropLast(old.count)),
            prefixCap: min(swap.current.count, suggestion.replacement.count)
        )
        retroactiveRepair.suppress(wrong: suggestion.replacement, right: swap.current)
        didEdit()
        if held { holdSpaceAfterWord() }
        typingLog?.context("suggestion")
        return true
    }

    func isRomanianSpellingSwap(_ suggestion: KeyboardSuggestion) -> Bool {
        suggestion.kind == .secondary && romanianSpellingSwap?.offers.contains(suggestion.replacement) == true
    }

    /// The strip's revert: what you typed back in place of the latest autocorrection, without
    /// the space or mark delete took, as Apple's bubble puts it back; space then keeps it.
    /// For a live retroactive `t-1` repair, restores `w_{t-1}` while keeping `w_t` intact.
    @discardableResult
    func revertCorrection(fromBackspace: Bool = false) -> Bool {
        if undoRetroactiveRepairIfNeeded(fromStrip: !fromBackspace) { return true }
        // Backspace consumes the separator and restores only a marks-only correction.
        // Ordinary spelling fixes still lose just their separator.
        if fromBackspace {
            guard let fix = autocorrect.lastCorrection, fix.changes.count == 1,
                  fix.changes.first?.language == .romanian,
                  !RomanianDiacritics.isPlain(fix.corrected.lowercased()),
                  RomanianDiacritics.fold(fix.corrected.lowercased()) == fix.original.lowercased(),
                  (target.selectedText ?? "").isEmpty else { return false }
        }
        let before = typingContext
        var ending = ""
        if fromBackspace, !spacePending {
            guard let last = before?.last, last == " " || Self.wordEnders.contains(last) else { return false }
            ending = String(last)
        }
        guard let correction = autocorrect.revertibleCorrection(before: before.map { String($0.dropLast(ending.count)) }) else {
            if !fromBackspace { refreshSuggestions() }
            return false
        }
        if fromBackspace { suggestionSpaceBefore = nil }
        let deleted = correction.corrected + ending
        retroactiveRepair.clearTransient()
        autocorrect.forgetCorrection()
        typingLog?.edit("autocorrect_undo", [
            TypingLogField("deleted", .string(deleted)),
            TypingLogField("inserted", .string(correction.original)),
            TypingLogField("src", .string(fromBackspace ? "backspace" : "strip")),
        ])
        let prefix = before.map { String($0.dropLast(deleted.count)) }
        let rendered = smartened(correction.original, after: .some(prefix?.last))
        rememberTypingContext(before: prefix, inserted: rendered)
        tokenTaps.removeAll()
        finishedWord = nil
        adaptiveLearning?.undone(original: correction.original)
        withOwnEdit {
            for _ in 0..<deleted.count {
                target.deleteBackward()
            }
            target.insertText(rendered)
        }
        for change in correction.changes {
            if change.isRetroactiveRevision {
                retroactiveRepair.suppress(wrong: change.from, right: change.to)
            } else {
                autocorrect.suppressAndKeep(change.from)
            }
            learning?.record(.undone, typed: change.to, final: change.from, language: change.language?.rawValue)
        }
        lastSpaceAt = nil
        didEdit()
        typingLog?.context("revert")
        return true
    }
}

extension AutocorrectEngine {
    /// The latest autocorrection, which the strip offers to revert while the cursor is right
    /// after it, as Apple's keyboard offers its bubble (black box, iOS 27.2): delete takes only
    /// the space or mark after it, and the cursor may come back to it later.
    struct AppliedCorrection: Equatable {
        /// One word the revert puts back as typed (`from`), and what autocorrect made it.
        struct Change: Equatable {
            let from: String
            let to: String
            /// The language the fix was made in, for what the keys learn from reverting it.
            var language: KeyboardLanguage? = nil
            /// True when `from -> to` was a context-dependent `t-1` repair (session-suppressed only).
            var isRetroactiveRevision = false
        }

        /// What you typed ("teh", "well see", "ofthe").
        let original: String
        /// What autocorrect put in its place, without the space or mark after it.
        let corrected: String
        /// The words in `original` that autocorrect changed; the revert keeps each as typed.
        let changes: [Change]
        /// The text before the cursor right after `corrected`.
        let anchor: String

        /// How much of the text before the cursor must read as `anchor`: hosts give a window of
        /// it, which may start elsewhere once the text is long.
        static let anchorTail = 64

        var prefixAnchor: String {
            anchor.hasSuffix(corrected) ? String(anchor.dropLast(corrected.count)) : ""
        }

        /// Whether the cursor is right after `corrected`, with the same text before it.
        func isAtEnd(of before: String?) -> Bool {
            guard let before, before.hasSuffix(corrected) else { return false }
            guard anchor.count >= Self.anchorTail, before.count >= Self.anchorTail else { return before == anchor }
            return before.suffix(Self.anchorTail) == anchor.suffix(Self.anchorTail)
        }

        /// The text in `before` that follows `prefixAnchor`, comparing up to `anchorTail`
        /// characters so long fields with sliding host windows still match; nil elsewhere.
        func suffixAfterPrefix(in before: String) -> Substring? {
            let prefix = prefixAnchor
            if prefix.count < Self.anchorTail {
                guard before.hasPrefix(prefix) else { return nil }
                return before.dropFirst(prefix.count)
            }
            let tail = prefix.suffix(Self.anchorTail)
            guard let range = before.range(of: tail, options: .backwards) else { return nil }
            return before[range.upperBound...]
        }
    }
}
