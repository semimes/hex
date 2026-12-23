import UIKit

/// Holds the full keyboard and, in one-handed mode (`OneHandedChoice`), narrows it to the
/// chosen share of the width at one side, as Gboard's one-handed mode does. The column left
/// over holds two buttons: one moves the keyboard to the other side, one gives it back the
/// full width. The keyboard's own views (strip, panels, menus) narrow with it, so nothing in
/// it needs to know. An upright iPhone only: turned, on an iPad and on the Duo the keyboard
/// keeps the full width.
@MainActor
final class OneHandedKeyboardHost: UIView {
    let keyboard: FullKeyboardView
    private let column = UIView()
    private let moveButton = UIButton(type: .system)
    private let expandButton = UIButton(type: .system)

    /// The one-handed mode drawn now, nil at full width.
    private(set) var current: OneHandedChoice?

    init(keyboard: FullKeyboardView) {
        self.keyboard = keyboard
        super.init(frame: .zero)
        addSubview(keyboard)
        addSubview(column)
        for button in [moveButton, expandButton] {
            button.layer.cornerRadius = KeyboardMetrics.keyCornerRadius
            button.layer.cornerCurve = .continuous
            column.addSubview(button)
        }
        moveButton.addAction(UIAction { [weak self] _ in self?.moveToOtherSide() }, for: .touchUpInside)
        expandButton.addAction(UIAction { [weak self] _ in self?.keyboard.setOneHanded(false) }, for: .touchUpInside)
        expandButton.setImage(UIImage(systemName: "arrow.up.left.and.arrow.down.right"), for: .normal)
        expandButton.accessibilityLabel = String(localized: "Full-width keyboard")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// One-handed mode where it applies (`FullKeyboardView.allowsOneHanded`), from Settings.
    private var wanted: OneHandedChoice? {
        keyboard.allowsOneHanded ? KeyboardPlacementSettings().oneHanded : nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let choice = wanted
        if choice != current {
            // Touches under way belong to keys that are about to move.
            keyboard.plane.cancelAllTouches()
            current = choice
        }
        let palette = keyboard.palette
        backgroundColor = keyboard.backgroundColor
        guard let choice else {
            keyboard.frame = bounds
            column.isHidden = true
            return
        }
        let width = (bounds.width * choice.width).rounded()
        let rest = bounds.width - width
        keyboard.frame = CGRect(x: choice.side == .left ? 0 : rest, y: 0, width: width, height: bounds.height)
        column.frame = CGRect(x: choice.side == .left ? width : 0, y: 0, width: rest, height: bounds.height)
        column.isHidden = false

        // The buttons stand where the thumb reaches across: level with rows 2 and 3, each a key
        // tall and as wide as the column leaves beside a key's side margin.
        let layout = keyboard.engine.layout
        let m = layout.metrics
        let size = CGSize(width: min(rest - 2 * m.side, 44), height: min(m.keyHeight, 44))
        let pitch = m.keyHeight + m.rowGap
        let rowTwo = layout.keysAreaFrame.minY + m.numberRowPitch + pitch + (m.keyHeight - size.height) / 2
        let x = (rest - size.width) / 2
        moveButton.frame = CGRect(origin: CGPoint(x: x, y: rowTwo), size: size)
        expandButton.frame = CGRect(origin: CGPoint(x: x, y: rowTwo + pitch), size: size)
        let towards = choice.side.other
        moveButton.setImage(UIImage(systemName: towards == .left ? "chevron.left" : "chevron.right"), for: .normal)
        moveButton.accessibilityLabel = towards == .left
            ? String(localized: "Move keyboard left") : String(localized: "Move keyboard right")
        for button in [moveButton, expandButton] {
            button.backgroundColor = palette.functionFill
            button.tintColor = palette.textBase
        }
    }

    private func moveToOtherSide() {
        guard let side = current?.side.other else { return }
        keyboard.typingLog?.ui("one_handed", [TypingLogField("side", .string(side.rawValue))])
        KeyboardPlacementSettings().oneHandedSide = side
        setNeedsLayout()
    }
}
