import UIKit

/// Settings › Labs › Smooth transitions: the full keyboard's changes of view dissolve, and the
/// emoji panel, Sidekick and the accent callout grow out of the key that opened them. Off by
/// default. Every change of state happens at once, as without it, and only what Core Animation
/// draws catches up: a view's own frame, transform, alpha and `isHidden` are final before the first
/// frame, so a key under a dissolve takes its touch at once. A pressed key and its pop-up always
/// just show. With Reduce Motion things dissolve in place and nothing grows.
@MainActor
enum KeyboardMotion {
    /// The lab's switch, as the keyboard last synced it (`FullKeyboardView.syncSettings`).
    static var isOn = false

    /// A key pop-up going, the bar's words, letters to symbols and back, and a whole panel.
    static let popUp: TimeInterval = 0.08
    static let words: TimeInterval = 0.1
    static let page: TimeInterval = 0.12
    static let panel: TimeInterval = 0.18
    /// The spring a panel or a callout grows on, with no bounce, and the size it starts at.
    static let growth: TimeInterval = 0.26
    static let panelScale: CGFloat = 0.95
    static let calloutScale: CGFloat = 0.88

    private static var moves: Bool { !UIAccessibility.isReduceMotionEnabled && !MotionDebug.reduceMotion }

    /// Dissolves what `view` last drew into what it shows from now on. Call it in the same turn as
    /// the change. A second one before the first ends starts from what's on screen.
    static func dissolve(_ view: UIView, over duration: TimeInterval) {
        guard isOn, view.window != nil else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        view.layer.add(fade, forKey: kCATransition)
    }

    /// Ends a dissolve now, so what `view` shows next just shows.
    static func cut(_ view: UIView) {
        guard isOn else { return }
        view.layer.removeAnimation(forKey: kCATransition)
    }

    /// Grows `view`, already laid out, to its size out of `point` (in its own coordinates), from
    /// `scale`. `fades` brings it in from clear too, for one no dissolve covers.
    static func grow(_ view: UIView, from scale: CGFloat, about point: CGPoint, fades: Bool = false) {
        guard isOn, view.window != nil, moves || fades else { return }
        if moves { view.transform = scaling(scale, about: point, in: view.bounds) }
        if fades { view.alpha = 0 }
        UIView.animate(springDuration: moves ? growth : page, bounce: 0, initialSpringVelocity: 0, delay: 0, options: [.allowUserInteraction]) {
            view.transform = .identity
            view.alpha = 1
        }
    }

    /// The transform that scales a view of `bounds` and leaves `point` where it is. A layer
    /// scales about its middle, so the rest is moved back.
    nonisolated static func scaling(_ scale: CGFloat, about point: CGPoint, in bounds: CGRect) -> CGAffineTransform {
        CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale,
            tx: (1 - scale) * (point.x - bounds.midX), ty: (1 - scale) * (point.y - bounds.midY)
        )
    }
}

@MainActor
extension FullKeyboardView {
    /// The keyboard's whole view changes to or from a panel. Not while iOS brings the keyboard in:
    /// it starts on its keys then, and the last field's panel shouldn't show through.
    func dissolvePanel() {
        guard !stripView.appearing else { return }
        KeyboardMotion.dissolve(self, over: KeyboardMotion.panel)
    }

    /// Letters to symbols and back, or a page of your own: the keys dissolve. Shift doesn't, as it
    /// changes at every sentence.
    func dissolvePageChange() {
        guard !stripView.appearing, plane.drawsAnotherPage else { return }
        KeyboardMotion.dissolve(plane, over: KeyboardMotion.page)
    }
}
