import UIKit

/// Sidekick's Editing panel (Settings › Labs › Text editing): the cursor by letter, word, line and
/// to the text's ends, Select, Cut, Copy, Paste, Undo and Redo. A button with nothing it can do
/// right now is dimmed, and there's no Select all: an app never shows a keyboard all its text.
@MainActor
extension FullKeyboardView {
    /// What Cut and Copy would take.
    private enum EditingSelection {
        case none
        /// Picked with Select.
        case range(String)
        /// Selected in the app, all of it shared with the keyboard.
        case app(String)
        /// Selected in the app, and maybe missing its middle (`EditingText.isWhole`).
        case part
    }

    private var editingSelection: EditingSelection {
        if let selected = engine.target.selectedText, !selected.isEmpty {
            return EditingText.isWhole(selection: selected) ? .app(selected) : .part
        }
        return textEditing?.selection.map { .range($0) } ?? .none
    }

    private var editingCursor: TextEditingCursor {
        if let textEditing { return textEditing }
        let cursor = TextEditingCursor(target: engine.target, width: { [weak self] in self?.bounds.width ?? 0 }) { [weak self] offset in
            self?.typingLog?.edit("cursor", [
                TypingLogField("offset", .int(offset)),
                TypingLogField("src", .string("editing")),
            ])
            self?.engine.trackpadMovedCursor(by: offset)
        }
        cursor.onChange = { [weak self] in self?.activeSidekick?.reload() }
        textEditing = cursor
        return cursor
    }

    func editingContent() -> SidekickContent {
        let cursor = editingCursor
        if cursor.isIdle { cursor.dropStaleRange() }
        let isSelecting = cursor.range != nil
        let message: String?
        var canTake = false, canSelect = true
        switch editingSelection {
        case .none: message = isSelecting ? String(localized: "Move the cursor to select") : nil
        case .range(let text):
            message = EditingText.preview(text)
            canTake = true
        case .app:
            message = nil
            (canTake, canSelect) = (true, false)
        case .part:
            message = String(localized: "Hex may not see all of a selection this long. Cut or copy it with the app's own menu.")
            canSelect = false
        }

        func arrow(_ title: String, _ symbol: String, _ move: TextEditingCursor.Move) -> SidekickCell {
            var cell = SidekickCell(title: title, look: .glyph, symbol: symbol)
            cell.action = { [weak self] _ in self?.moveEditingCursor(move) }
            cell.onRepeat = SidekickCell.Repeat(every: 0.08) { [weak self] in self?.moveEditingCursor(move, held: true) }
            return cell
        }
        func jump(_ title: String, _ symbol: String, spoken: String, _ move: TextEditingCursor.Move, repeats: Bool) -> SidekickCell {
            var cell = SidekickCell(title: title, look: .tool, symbol: symbol)
            cell.spoken = spoken
            cell.action = { [weak self] _ in self?.moveEditingCursor(move) }
            if repeats {
                cell.onRepeat = SidekickCell.Repeat(every: 0.18) { [weak self] in self?.moveEditingCursor(move, held: true) }
            }
            return cell
        }
        func edit(
            _ title: String, _ symbol: String, enabled: Bool,
            _ work: @escaping @MainActor (FullKeyboardView, TextEditingCursor) async -> Void
        ) -> SidekickCell {
            var cell = SidekickCell(title: title, look: .tool, symbol: symbol, enabled: enabled)
            cell.action = { [weak self] slid in
                self?.keyFeedback()
                cursor.enqueue { [weak self] in
                    guard let self else { return }
                    await work(self, cursor)
                    // Tapped, it stays to be tapped again.
                    if slid { self.closeSidekick() }
                }
            }
            return cell
        }

        var select = SidekickCell(
            title: String(localized: "Select"), look: .tool, symbol: "selection.pin.in.out", selected: isSelecting, enabled: canSelect
        )
        select.action = { [weak self] _ in
            self?.keyFeedback()
            cursor.enqueue { cursor.setSelecting(!isSelecting) }
        }
        let rows = [
            [
                jump(String(localized: "Word"), "chevron.left.2", spoken: String(localized: "Back a word"), .wordLeft, repeats: true),
                arrow(String(localized: "Cursor up"), "arrow.up", .up),
                jump(String(localized: "Word"), "chevron.right.2", spoken: String(localized: "Forward a word"), .wordRight, repeats: true),
            ],
            [
                arrow(String(localized: "Cursor left"), "arrow.left", .left),
                select,
                arrow(String(localized: "Cursor right"), "arrow.right", .right),
            ],
            [
                jump(String(localized: "Start"), "arrow.left.to.line", spoken: String(localized: "Start of the text"), .start, repeats: false),
                arrow(String(localized: "Cursor down"), "arrow.down", .down),
                jump(String(localized: "End"), "arrow.right.to.line", spoken: String(localized: "End of the text"), .end, repeats: false),
            ],
        ]
        let undoing = [
            edit(String(localized: "Undo"), "arrow.uturn.backward", enabled: canUndo) { view, cursor in
                cursor.setSelecting(false)
                view.undo()
            },
            edit(String(localized: "Redo"), "arrow.uturn.forward", enabled: canRedo) { view, cursor in
                cursor.setSelecting(false)
                view.redo()
            },
        ]
        // The pasteboard needs Full Access.
        guard model.hasFullAccess else { return SidekickContent(message: message, rows: rows, footer: undoing) }
        // Hex's own copy is text, before the tracker looks at the pasteboard again.
        let canPaste = clipboard.holdsText || clipboard.isOwnedCopy(changeCount: UIPasteboard.general.changeCount)
        let clips = [
            edit(String(localized: "Cut"), "scissors", enabled: canTake) { view, _ in await view.takeEditingSelection(cutting: true) },
            edit(String(localized: "Copy"), "doc.on.doc", enabled: canTake) { view, _ in await view.takeEditingSelection(cutting: false) },
            edit(String(localized: "Paste"), "doc.on.clipboard", enabled: canPaste) { view, _ in await view.pasteOverEditingRange() },
        ]
        return isNarrowSidekick
            ? SidekickContent(message: message, rows: rows + [clips], footer: undoing)
            : SidekickContent(message: message, rows: rows, footer: undoing + clips)
    }

    private func moveEditingCursor(_ move: TextEditingCursor.Move, held: Bool = false) {
        let cursor = editingCursor
        // Held, it goes as fast as the app answers, and stops where the finger lifts.
        guard !held || cursor.isIdle else { return }
        keyFeedback()
        cursor.enqueue { await cursor.run(move) }
    }

    /// Cut or Copy, of the range or of what's selected in the app.
    private func takeEditingSelection(cutting: Bool) async {
        func copy(_ text: String) {
            typingLog?.ui("text_editing", [TypingLogField("action", .string(cutting ? "cut" : "copy"))])
            UIPasteboard.general.string = text
            clipboard.markOwnedCopy()
        }
        switch editingSelection {
        case .none, .part: return
        case .range(let text):
            guard cutting else {
                copy(text)
                textEditing?.setSelecting(false)
                return
            }
            // Copied only once the app still has it to take out.
            guard let picked = await textEditing?.finishRange() else { return }
            copy(picked)
            await takeOut(picked, deletes: picked.count)
        case .app(let text):
            copy(text)
            if cutting { await takeOut(text, deletes: 1) }
        }
    }

    /// Paste, in place of the range if there is one; what's selected in the app the paste replaces itself.
    private func pasteOverEditingRange() async {
        if case .range = editingSelection, let picked = await textEditing?.finishRange() {
            await takeOut(picked, deletes: picked.count)
        }
        textEditing?.setSelecting(false)
        pasteCopy(feedback: false)
    }

    /// Deletes `text`, right before the cursor or selected in the app, as one step for Undo.
    private func takeOut(_ text: String, deletes: Int) async {
        engine.commitHangulComposition()
        // Undo takes this back first, not an earlier dictation.
        hideUndo()
        typingLog?.edit("delete", [
            text.count <= 80 ? TypingLogField("deleted", .string(text)) : TypingLogField("deletedCount", .int(text.count)),
            TypingLogField("src", .string("editing")),
        ])
        engine.forgetTextAroundKeys()
        takingBack = true
        engine.withOwnEdit {
            for _ in 0..<deletes { engine.target.deleteBackward() }
        }
        await textEditing?.settle()
        takingBack = false
        undoStack.tookOut(text, leaving: engine.target.documentContextBeforeInput)
        engine.textDidChange()
        refreshReturnKey()
        refreshStrip()
        onTextEdit?()
    }

    #if DEBUG
    /// The `sidekick-editing-select` scene: Select over the last `count` words.
    func debugSelectWords(_ count: Int) {
        let cursor = editingCursor
        cursor.enqueue { cursor.setSelecting(true) }
        for _ in 0..<count { cursor.enqueue { await cursor.run(.wordLeft) } }
    }
    #endif
}
