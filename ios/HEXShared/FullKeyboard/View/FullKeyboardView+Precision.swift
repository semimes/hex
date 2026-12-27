import UIKit

@MainActor
extension FullKeyboardView {
    private var precisionContext: PrecisionEdit.Context? {
        let target = engine.target
        guard !routedTarget.isSearching, target.isSecureTextEntry != true,
              target.selectedText?.isEmpty != false, !engine.hostIsBehind else { return nil }
        return PrecisionEdit.Context(
            document: target.documentIdentifier, before: target.documentContextBeforeInput,
            after: target.documentContextAfterInput
        )
    }

    func precisionContent() -> SidekickContent {
        guard let panel = activeSidekick, let context = precisionContext else {
            activeSidekick?.precisionEdit = nil
            return SidekickContent(message: String(localized: "Place the cursor in editable text"))
        }
        if panel.precisionEdit?.matches(context) == false { panel.precisionEdit = nil }

        func move(_ title: String, _ spoken: String, forward: Bool, word: Bool) -> SidekickCell {
            let available = forward ? context.after : context.before
            var cell = SidekickCell(
                title: title, symbol: forward ? "arrow.right" : "arrow.left",
                enabled: available?.isEmpty == false, spoken: spoken
            )
            cell.action = { [weak self] _ in
                guard let self, let panel = self.activeSidekick, panel.current == .edit else { return }
                defer { panel.reload() }
                guard let now = self.precisionContext else { return }
                let offset = now.offset(forward: forward, word: word)
                guard offset != 0 else { return }
                panel.precisionEdit = nil
                self.keyFeedback()
                self.engine.forgetTextAroundKeys()
                self.engine.trackpadMovedCursor(by: offset)
                self.noteHostTextForUndo()
            }
            return cell
        }

        var delete = SidekickCell(
            title: String(localized: "Delete"), look: .danger, symbol: "delete.left",
            enabled: PrecisionEdit(context) != nil, waitsForTap: true,
            spoken: String(localized: "Delete previous character")
        )
        delete.action = { [weak self] _ in self?.applyPrecisionEdit(redo: nil) }
        let redo = panel.precisionEdit?.canRedo == true
        var reverse = SidekickCell(
            title: redo ? String(localized: "Redo") : String(localized: "Undo"), look: .quiet,
            symbol: redo ? "arrow.uturn.forward" : "arrow.uturn.backward",
            enabled: panel.precisionEdit != nil, waitsForTap: true,
            spoken: redo ? String(localized: "Redo deletion") : String(localized: "Undo deletion")
        )
        reverse.action = { [weak self] _ in self?.applyPrecisionEdit(redo: redo) }
        return SidekickContent(rows: [
            [move(String(localized: "Word"), String(localized: "Previous word"), forward: false, word: true),
             move(String(localized: "Word"), String(localized: "Next word"), forward: true, word: true)],
            [move(String(localized: "Character"), String(localized: "Previous character"), forward: false, word: false),
             move(String(localized: "Character"), String(localized: "Next character"), forward: true, word: false)],
        ], footer: [delete, reverse])
    }

    /// Nil starts a new deletion. Re-read the proxy on activation: Sidekick can keep
    /// the same buttons across host changes and the host may ignore a request.
    private func applyPrecisionEdit(redo: Bool?) {
        guard let panel = activeSidekick, panel.current == .edit else { return }
        defer { panel.reload() }
        guard let now = precisionContext else { return }
        let edit: PrecisionEdit
        if let redo {
            guard var last = panel.precisionEdit, last.canRedo == redo, last.matches(now) else { return }
            last.canRedo.toggle()
            edit = last
        } else {
            guard let next = PrecisionEdit(now) else { return }
            edit = next
        }
        keyFeedback()
        takingBack = true
        engine.takeBack(edit.canRedo ? 0 : 1, putting: edit.canRedo ? edit.character : "")
        takingBack = false
        noteHostTextForUndo()
        panel.precisionEdit = edit
    }
}
