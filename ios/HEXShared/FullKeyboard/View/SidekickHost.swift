import UIKit

/// Holds the full keyboard and, while Sidekick is pinned (Settings › Labs › Sidekick), keeps it in
/// a column beside the keys, which narrow to make room (`SidekickLayout`). The keyboard's height
/// never changes. Otherwise it only holds the keyboard at its full size, and Sidekick floats inside
/// it (`FullKeyboardView+Sidekick`).
@MainActor
final class SidekickHost: UIView {
    let content: UIView
    let keyboard: FullKeyboardView
    /// The column, while pinned.
    private(set) var pinned: SidekickView?
    private(set) var current: SidekickLayout?

    /// `content` is the keyboard, or a view holding it (one-handed mode's host).
    init(content: UIView, keyboard: FullKeyboardView) {
        self.content = content
        self.keyboard = keyboard
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Wide enough for a column beside the keys.
    var canPin: Bool {
        bounds.width - safeAreaInsets.left - safeAreaInsets.right >= SidekickLayout.wideWidth
    }

    /// The keyboard appeared, or its settings changed.
    func refresh() {
        setNeedsLayout()
        guard let pinned else { return }
        keyboard.syncPanels(of: pinned)
        pinned.reload()
    }

    /// Pinned, or let go.
    func placementChanged() {
        setNeedsLayout()
        if UIAccessibility.isReduceMotionEnabled || window == nil {
            layoutIfNeeded()
        } else {
            UIView.animate(springDuration: 0.3, bounce: 0) { self.layoutIfNeeded() }
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let settings = SidekickSettings()
        let layout = keyboard.engine.layout
        // On the Hex key's side, so a slide off it stays short.
        let leading = layout.key(.hex).map { $0.hitFrame.midX < layout.width / 2 } ?? layout.hexOnLeading
        let next = SidekickLayout(
            bounds: bounds, safeArea: safeAreaInsets,
            pinned: settings.isEnabled && settings.placement == .beside, onLeading: leading
        )
        if let current, current.keyboard.size != next.keyboard.size {
            // Touches under way belong to keys that are about to move.
            keyboard.plane.cancelAllTouches()
        }
        current = next
        // The keyboard's own backdrop, where it draws one, behind the column too.
        backgroundColor = keyboard.backgroundColor
        content.frame = next.keyboard
        guard let column = next.column else {
            pinned?.endSession()
            pinned?.removeFromSuperview()
            if pinned != nil {
                pinned = nil
                keyboard.syncJoinsUnfoldedKeyboard()
            }
            return
        }
        if let pinned { return place(pinned, in: column, layout: layout, leading: leading) }
        // Laid out in place first: pinning animates this layout, and a new view's cells would
        // otherwise start from its corner. It fades in there as the keys make room.
        let view = SidekickView()
        UIView.performWithoutAnimation {
            place(view, in: column, layout: layout, leading: leading)
            pinned = view
            view.isPinned = true
            addSubview(view)
            keyboard.dismissStyleMenu()
            keyboard.fill(view)
            keyboard.syncJoinsUnfoldedKeyboard()
            view.layoutIfNeeded()
            view.alpha = 0
        }
        view.alpha = 1
    }

    private func place(_ view: SidekickView, in column: CGRect, layout: KeyboardLayout, leading: Bool) {
        view.frame = column
        view.palette = keyboard.palette
        view.metrics = layout.metrics
        view.hexLeads = leading
    }
}
