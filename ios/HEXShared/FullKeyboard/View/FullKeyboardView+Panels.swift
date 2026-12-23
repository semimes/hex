import UIKit

/// Settings › Labs › Panels inside `FullKeyboardView`: the bar's Panels tool shows the last
/// panel over the bar and the keys, like the macros', and its buttons type into the field.
/// Closing it ends the panel's JavaScript context, so a panel costs memory only while it shows.
@MainActor
extension FullKeyboardView {
    func openPanels() {
        guard panelSession == nil, !showsRecording, engine.target.isSecureTextEntry != true else { return }
        if emojiPanel != nil { closeEmojiPanel() }
        closeClipboardPanel()
        closeMacroPanel()
        engine.commitHangulComposition()
        typingLog?.ui("panels_open")
        dismissStyleMenu()
        plane.cancelAllTouches()

        let session = KeyboardPanelSession(panels: KeyboardPanelStore().panels)
        session.view.palette = palette
        session.view.onClose = { [weak self] in
            self?.keyFeedback()
            self?.typingLog?.ui("panels_close")
            self?.closePanels()
        }
        session.context = { [weak self] in
            guard let self else { return [:] }
            return KeyboardMacroContext(
                selection: self.engine.target.selectedText ?? "",
                before: self.engine.target.documentContextBeforeInput ?? "",
                after: self.engine.target.documentContextAfterInput ?? "",
                language: self.engine.language.rawValue
            ).script
        }
        session.onInsert = { [weak self] in self?.typeFromPanel($0) }
        session.onTap = { [weak self] in self?.keyFeedback() }

        insertSubview(session.view, belowSubview: callout)
        panelSession = session
        for view in [plane, stripView, hexKey, globeButton] as [UIView] { view.isHidden = true }
        callout.show(nil, label: "")
        accentCallout.isHidden = true
        setNeedsLayout()
        layoutIfNeeded()
    }

    func closePanels() {
        guard let session = panelSession else { return }
        session.end()
        session.view.removeFromSuperview()
        panelSession = nil
        for view in [plane, stripView, hexKey] as [UIView] {
            view.isHidden = false
            view.alpha = 1
        }
        engine.textDidChange()
        refreshReturnKey()
        refreshStrip()
        setNeedsLayout()
    }

    func layoutPanels() {
        guard let view = panelSession?.view else { return }
        view.frame = bounds
        view.metrics = engine.layout.metrics
        view.horizontalInset = engine.layout.horizontalInset
    }

    /// Types where the cursor is, over any selection; the panel stays up for the next tap.
    private func typeFromPanel(_ text: String) {
        typingLog?.ui("panel_insert")
        noteInsertForUndo(text, after: engine.typingContext)
        engine.forgetTextAroundKeys()
        engine.target.insertText(text)
        engine.textDidChange()
        onTextEdit?()
    }
}
