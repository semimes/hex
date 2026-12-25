import UIKit

/// Simulator fixtures (`FullKeyboardSnapshotStage`): a key held down, or its accent callout
/// open with an option picked.
extension FullKeyboardView {
    func debugPress(_ character: String) {
        guard let key = engine.layout.key(.character(character)) else { return }
        engine.touchBegan(id: -1, at: CGPoint(x: key.frame.midX, y: key.frame.midY))
    }

    func debugHoldAccent(_ character: String, selecting option: String) {
        debugHoldAccent(character)
        guard let index = engine.activeAccentMenu?.options.firstIndex(of: option) else { return }
        engine.debugSelectAccent(index)
    }

    func debugHoldAccent(_ character: String, selectIndex: Int? = nil) {
        guard let key = engine.layout.key(.character(character)) else { return }
        let center = CGPoint(x: key.frame.midX, y: key.frame.midY)
        engine.touchBegan(id: -2, at: center)
        _ = engine.openAccentMenuIfEligible(forTouch: -2)
        if let selectIndex { engine.debugSelectAccent(selectIndex) }
    }

    /// The `transitions-sequence` scene: typing, an accent callout, the 123 page, the emoji panel
    /// and, with `--experiment-sidekick`, Sidekick, each opened and closed. With
    /// `--smooth-transitions on` and without it, for before and after. Seconds are the
    /// scene's; `--motion-slow` stretches them.
    func debugPlayTransitions() {
        let slow = MotionDebug.slow
        if slow > 1 { window?.layer.speed = Float(1 / slow) }
        keyboardDidAppear()
        func at(_ seconds: Double, _ step: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5 + seconds * slow) { MainActor.assumeIsolated(step) }
        }
        func tap(_ id: Int, at seconds: Double, _ kind: KeyKind) {
            at(seconds) { [weak self] in
                guard let self, let frame = self.engine.layout.key(kind)?.frame else { return }
                self.engine.touchBegan(id: id, at: CGPoint(x: frame.midX, y: frame.midY))
            }
            at(seconds + 0.07) { [weak self] in
                guard let self, let touch = self.engine.touches[id] else { return }
                self.engine.touchEnded(id: id, at: touch.point)
            }
        }
        for (index, letter) in ["h", "e", "l", "l", "o"].enumerated() {
            tap(-10 - index, at: 0.16 * Double(index), .character(letter))
        }
        at(1.6) { [weak self] in self?.debugHoldAccent("e") }
        at(2.4) { [weak self] in self?.plane.cancelAllTouches() }
        tap(-20, at: 3.0, .layerSwitch(.numbers))
        tap(-21, at: 3.8, .layerSwitch(.letters))
        at(4.6) { [weak self] in self?.openEmojiPanel() }
        at(5.8) { [weak self] in self?.closeEmojiPanel() }
        guard sidekickOn else { return }
        at(6.6) { [weak self] in self?.openSidekick() }
        for step in 1...3 {
            at(6.6 + 0.8 * Double(step)) { [weak self] in
                guard let sidekick = self?.sidekick, step < sidekick.panels.count else { return }
                sidekick.open(sidekick.panels[step].id)
            }
        }
        at(10) { [weak self] in self?.closeSidekick() }
    }
}
