import UIKit

/// Settings › Labs › Macros inside `FullKeyboardView`: the bar's Macros tool opens
/// `MacroPanelView` over the bar and the keys, like the clipboard's, and a tile types its macro.
@MainActor
extension FullKeyboardView {
    /// A panel covers the bar and the keys: the clipboard's or the macros'.
    var showsToolPanel: Bool { clipboardPanel != nil || macroPanel != nil || panelSession != nil }

    func openMacroPanel() {
        guard macroPanel == nil, !showsRecording, engine.target.isSecureTextEntry != true else { return }
        if emojiPanel != nil { closeEmojiPanel() }
        closeClipboardPanel()
        closePanels()
        engine.commitHangulComposition()
        typingLog?.ui("macros_open")
        dismissStyleMenu()
        plane.cancelAllTouches()

        let panel = MacroPanelView()
        panel.palette = palette
        panel.onClose = { [weak self] in
            self?.keyFeedback()
            self?.typingLog?.ui("macros_close")
            self?.closeMacroPanel()
        }
        panel.onRun = { [weak self] in self?.runMacro($0) }
        panel.onEdit = { [weak self] in
            guard let self else { return }
            self.keyFeedback()
            self.closeMacroPanel()
            self.model.onOpenURL?(KeyboardLaunchRequest.macroSettings.url)
        }
        panel.update(KeyboardMacroStore().macros)

        insertSubview(panel, belowSubview: callout)
        macroPanel = panel
        for view in [plane, stripView, hexKey, globeButton] as [UIView] { view.isHidden = true }
        callout.show(nil, label: "")
        accentCallout.isHidden = true
        setNeedsLayout()
        layoutIfNeeded()
    }

    func closeMacroPanel() {
        guard let panel = macroPanel else { return }
        panel.removeFromSuperview()
        macroPanel = nil
        runningMacro = nil
        for view in [plane, stripView, hexKey] as [UIView] {
            view.isHidden = false
            view.alpha = 1
        }
        engine.textDidChange()
        refreshReturnKey()
        refreshStrip()
        setNeedsLayout()
    }

    func layoutMacros() {
        guard let panel = macroPanel else { return }
        panel.frame = bounds
        panel.metrics = engine.layout.metrics
        panel.horizontalInset = engine.layout.horizontalInset
    }

    /// A custom layout key's macro (`KeyAction.macro`), while Settings › Labs › Macros is on and
    /// the macro still exists; otherwise the key types its text.
    func runMacroKey(_ id: UUID) -> Bool {
        guard FullKeyboardSettings().macros, let macro = KeyboardMacroStore().macros.first(where: { $0.id == id }) else { return false }
        runMacro(macro)
        return true
    }

    /// Fills the macro's tokens, runs its script if it has one, and types the result where
    /// the cursor is, over any selection. The panel stays up when it typed nothing, to say why.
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
            // Typed now, as a paste is: the bar's dot stops pointing at this copy.
            if !context.clipboard.isEmpty {
                clipboard.markPasted()
                hasUnpastedCopy = false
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
            case .text(nil): self.closeMacroPanel()
            case .failed(let error): self.macroPanel?.show(message: "\(macro.name): \(error)")
            case .timedOut:
                self.macroPanel?.show(message: String(localized: "\(macro.name) took longer than a second and was stopped"))
            }
        }
    }

    private func typeMacro(_ expanded: String) {
        let (text, back) = KeyboardMacroExpander.cursorSplit(expanded)
        closeMacroPanel()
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
