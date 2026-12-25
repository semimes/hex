import UIKit

/// Undo in Sidekick (`KeyboardUndoStack`): takes back what you typed, pasted or dictated, a step
/// at a time, tracked while Settings › Labs › Sidekick is on.
@MainActor
extension FullKeyboardView {
    var canUndo: Bool {
        if hasDictationToUndo { return true }
        guard engine.target.selectedText?.isEmpty ?? true else { return false }
        return undoStack.next(before: engine.typingContext) != nil
    }

    /// The app's own text before the cursor, once it has the keys' last edit.
    private var hostTextBefore: String? {
        engine.hostIsBehind ? nil : engine.target.documentContextBeforeInput
    }

    /// A field, or the keyboard, came or went. Nothing is kept of a password.
    func startUndo() {
        textEditing?.stop()
        guard engine.target.isSecureTextEntry != true else { return undoStack = KeyboardUndoStack() }
        undoStack.start(engine.typingContext, raw: hostTextBefore)
    }

    /// Keeps up with the keys' edits (`engine.onEdit`).
    func noteEditForUndo() {
        guard sidekickOn, !takingBack, engine.target.isSecureTextEntry != true else { return }
        textEditing?.stop()
        undoStack.edited(engine.typingContext, raw: hostTextBefore)
    }

    /// The app reported the text (`textDidChange`).
    func noteHostTextForUndo() {
        guard sidekickOn, !takingBack, engine.target.isSecureTextEntry != true else { return }
        undoStack.hostReported(engine.typingContext, raw: hostTextBefore)
        scheduleSidekickReload()
    }

    /// A paste or a dictation went in after `before`.
    func noteInsertForUndo(_ text: String, after before: String?) {
        guard sidekickOn, engine.target.isSecureTextEntry != true else { return }
        undoStack.inserted(text, after: before)
    }

    func undo() {
        if hasDictationToUndo {
            takingBack = true
            undoDictation()
            takingBack = false
            undoStack.tookBack(leaving: engine.typingContext ?? "")
            return
        }
        let before = engine.typingContext
        guard let step = undoStack.next(before: before) else { return }
        typingLog?.edit("undo", [
            TypingLogField("deleted", .string(step.inserted)),
            TypingLogField("inserted", .string(step.removed)),
        ])
        takingBack = true
        engine.takeBack(step.inserted.count, putting: step.removed)
        takingBack = false
        undoStack.tookBack(leaving: String((before ?? "").dropLast(step.inserted.count)) + step.removed)
        typingLog?.context("undo")
        if canUndo == false { UIAccessibility.post(notification: .layoutChanged, argument: nil) }
    }

    var canRedo: Bool {
        guard engine.target.selectedText?.isEmpty ?? true else { return false }
        return undoStack.nextRedo(before: engine.typingContext) != nil
    }

    /// Puts back what Undo last took back.
    func redo() {
        let before = engine.typingContext
        guard let step = undoStack.nextRedo(before: before) else { return }
        typingLog?.edit("redo", [
            TypingLogField("deleted", .string(step.removed)),
            TypingLogField("inserted", .string(step.inserted)),
        ])
        takingBack = true
        engine.takeBack(step.removed.count, putting: step.inserted)
        takingBack = false
        undoStack.putBack(leaving: String((before ?? "").dropLast(step.removed.count)) + step.inserted)
        typingLog?.context("redo")
    }
}
