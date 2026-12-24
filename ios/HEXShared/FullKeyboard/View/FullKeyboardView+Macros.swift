import UIKit

/// Macros inside `FullKeyboardView`: Sidekick's Macros panel and a custom layout's keys run them.
@MainActor
extension FullKeyboardView {
    /// A custom layout key's macro (`KeyAction.macro`), while macros are on
    /// (`FullKeyboardSettings.macros`) and it still exists; otherwise the key types its text.
    func runMacroKey(_ id: UUID) -> Bool {
        guard FullKeyboardSettings().macros, let macro = KeyboardMacroStore().macros.first(where: { $0.id == id }) else { return false }
        runMacro(macro)
        return true
    }

    /// Fills the macro's tokens, runs its script if it has one, and types the result where
    /// the cursor is, over any selection. Sidekick stays up when it failed, to say why.
    func runMacro(_ macro: KeyboardMacro) {
        guard runningMacro == nil, engine.target.isSecureTextEntry != true else { return }
        keyFeedback()
        typingLog?.ui("macro", [TypingLogField("script", .bool(macro.runsScript))])
        engine.commitHangulComposition()
        var context = KeyboardMacroContext(
            selection: engine.target.selectedText ?? "",
            before: engine.target.documentContextBeforeInput ?? "",
            after: engine.target.documentContextAfterInput ?? "",
            language: engine.language.rawValue
        )
        if KeyboardMacroExpander.usesClipboard(macro), model.hasFullAccess {
            context.clipboard = KeyboardClipboardTracker.read() ?? ""
            // Typed now, as a paste is: the strip stops offering this copy.
            if !context.clipboard.isEmpty {
                clipboard.markPasted()
                freshClip = nil
            }
        }
        let expanded = KeyboardMacroExpander.expand(macro.text, context)
        guard macro.runsScript, let script = macro.script else { return typeMacro(expanded) }

        let run = UUID()
        runningMacro = run
        KeyboardMacroScript.run(script, text: expanded, context: context.script) { [weak self] outcome in
            guard let self, self.runningMacro == run else { return }
            self.runningMacro = nil
            switch outcome {
            case .text(let text?): self.typeMacro(text)
            case .text(nil): self.closeSidekick()
            case .failed(let error): self.activeSidekick?.show(note: "\(macro.name): \(error)")
            case .timedOut:
                self.activeSidekick?.show(note: String(localized: "\(macro.name) took longer than a second and was stopped"))
            }
        }
    }

    private func typeMacro(_ expanded: String) {
        let (text, back) = KeyboardMacroExpander.cursorSplit(expanded)
        closeSidekick()
        guard !text.isEmpty else { return }
        noteInsertForUndo(text, after: engine.typingContext)
        engine.forgetTextAroundKeys()
        engine.target.insertText(text)
        if back > 0 { engine.target.adjustTextPosition(byCharacterOffset: -back) }
        engine.textDidChange()
        refreshReturnKey()
        refreshStrip()
        onTextEdit?()
    }
}
