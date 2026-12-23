import UIKit

/// Settings › Labs › Macros in the keyboard: the bar's Macros tool swaps this over the bar and
/// the keys, at the keyboard's own height like `ClipboardPanelView`. One tile per macro, in as
/// many columns as the width holds, so an iPad or an unfolded phone shows more at once.
@MainActor
final class MacroPanelView: UIView {
    /// The narrowest a tile gets before the panel drops a column.
    private static let tileWidth: CGFloat = 150
    private static let tileHeight: CGFloat = 50
    private static let gap: CGFloat = 6

    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    var metrics = KeyboardMetrics.portrait { didSet { if metrics != oldValue { setNeedsLayout() } } }
    var horizontalInset: CGFloat = 0 { didSet { if horizontalInset != oldValue { setNeedsLayout() } } }

    var onClose: (() -> Void)?
    var onRun: ((KeyboardMacro) -> Void)?
    var onEdit: (() -> Void)?

    private(set) var macros: [KeyboardMacro] = []
    private let backButton = UIButton(type: .custom)
    private let titleLabel = UILabel()
    private let editButton = UIButton(type: .custom)
    private let topSeparator = UIView()
    private let messageLabel = UILabel()
    private let scroll = UIScrollView()
    private var tiles: [Tile] = []
    private let emptyLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear to the eye, but every point captures touches in a keyboard extension.
        backgroundColor = .keyboardTouchFill
        isOpaque = false

        backButton.setImage(
            UIImage(systemName: "chevron.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)),
            for: .normal
        )
        backButton.accessibilityLabel = String(localized: "Back to keyboard")
        backButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)

        titleLabel.text = String(localized: "Macros")
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.accessibilityTraits = .header

        editButton.setImage(
            UIImage(systemName: "slider.horizontal.3", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)),
            for: .normal
        )
        editButton.accessibilityLabel = String(localized: "Edit macros in Hex")
        editButton.addAction(UIAction { [weak self] _ in self?.onEdit?() }, for: .touchUpInside)

        messageLabel.font = .systemFont(ofSize: 12, weight: .regular)
        messageLabel.numberOfLines = 2
        messageLabel.isHidden = true

        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceVertical = true
        scroll.delaysContentTouches = false
        scroll.backgroundColor = .clear

        emptyLabel.text = String(localized: "No macros yet. Add them in Hex › Settings › Labs › Macros.")
        emptyLabel.font = .systemFont(ofSize: 13.5, weight: .regular)
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 2
        emptyLabel.isHidden = true

        topSeparator.isUserInteractionEnabled = false
        for view in [backButton, titleLabel, editButton, topSeparator, messageLabel, scroll, emptyLabel] as [UIView] {
            addSubview(view)
        }
        applyPalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(_ macros: [KeyboardMacro]) {
        self.macros = macros
        for tile in tiles { tile.removeFromSuperview() }
        tiles = macros.map { macro in
            let tile = Tile(macro: macro)
            tile.palette = palette
            tile.addAction(UIAction { [weak self] _ in self?.onRun?(macro) }, for: .touchUpInside)
            scroll.addSubview(tile)
            return tile
        }
        emptyLabel.isHidden = !macros.isEmpty
        setNeedsLayout()
    }

    /// A line under the bar: why a macro typed nothing. Nil hides it.
    func show(message: String?) {
        messageLabel.text = message
        messageLabel.isHidden = message == nil
        messageLabel.accessibilityLabel = message
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        setNeedsLayout()
    }

    var message: String? { messageLabel.isHidden ? nil : messageLabel.text }

    private func applyPalette() {
        backButton.tintColor = palette.textBase
        editButton.tintColor = palette.textMuted
        titleLabel.textColor = palette.textBase
        topSeparator.backgroundColor = palette.separator
        messageLabel.textColor = palette.textMuted
        emptyLabel.textColor = palette.textMuted
        for tile in tiles { tile.palette = palette }
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        // A column no wider than the clipboard's, centred on a wide keyboard.
        let room = max(0, bounds.width - 2 * horizontalInset)
        let width = min(room, 640)
        let col = CGRect(x: horizontalInset + (room - width) / 2, y: 0, width: width, height: bounds.height)
        let side = max(4, metrics.side)
        let barHeight = max(38, metrics.stripHeight)
        let band = metrics.stripLineBand
        let midY = metrics.stripTop + band.top + band.height / 2

        backButton.frame = CGRect(x: col.minX + side - 2, y: midY - barHeight / 2, width: 38, height: barHeight)
        editButton.frame = CGRect(x: col.maxX - side - 38, y: midY - barHeight / 2, width: 38, height: barHeight)
        titleLabel.frame = CGRect(
            x: backButton.frame.maxX + 2, y: midY - 10,
            width: max(0, editButton.frame.minX - backButton.frame.maxX - 4), height: 20
        )
        let hairline = 1 / max(1, traitCollection.displayScale)
        let barBottom = metrics.stripTop + barHeight
        topSeparator.frame = CGRect(x: col.minX + side, y: barBottom - hairline, width: col.width - 2 * side, height: hairline)

        let inset = max(6, side + 3)
        var top = barBottom + Self.gap
        if !messageLabel.isHidden {
            let labelWidth = col.width - 2 * inset
            let height = ceil(messageLabel.sizeThatFits(CGSize(width: labelWidth, height: 40)).height)
            messageLabel.frame = CGRect(x: col.minX + inset, y: top, width: labelWidth, height: height)
            top = messageLabel.frame.maxY + Self.gap
        }
        scroll.frame = CGRect(x: col.minX, y: top, width: col.width, height: max(0, bounds.height - top))
        let bottomSafe = max(6, metrics.keysBottom)
        scroll.contentInset.bottom = bottomSafe
        scroll.verticalScrollIndicatorInsets.bottom = bottomSafe

        let inner = max(0, col.width - 2 * inset)
        let columns = max(2, Int((inner + Self.gap) / (Self.tileWidth + Self.gap)))
        let tileWidth = (inner - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
        for (index, tile) in tiles.enumerated() {
            let row = index / columns, column = index % columns
            tile.frame = CGRect(
                x: inset + CGFloat(column) * (tileWidth + Self.gap),
                y: CGFloat(row) * (Self.tileHeight + Self.gap),
                width: tileWidth, height: Self.tileHeight
            )
        }
        let rows = (tiles.count + columns - 1) / columns
        scroll.contentSize = CGSize(width: col.width, height: max(0, CGFloat(rows) * (Self.tileHeight + Self.gap) - Self.gap))
        emptyLabel.frame = CGRect(x: col.minX + 20, y: top + 12, width: max(0, col.width - 40), height: 40)
    }

    // MARK: - Tile

    private final class Tile: UIControl {
        private let name = UILabel()
        private let preview = UILabel()
        var palette = FullKeyboardPalette(isDark: false) { didSet { refresh() } }

        init(macro: KeyboardMacro) {
            super.init(frame: .zero)
            layer.cornerRadius = 10
            layer.cornerCurve = .continuous
            name.text = macro.name
            name.font = .systemFont(ofSize: 15, weight: .medium)
            // The template as written, with a mark when a script runs on it.
            let shown = macro.text.replacingOccurrences(of: "\n", with: " ")
            preview.text = macro.runsScript ? "ƒ  " + shown : shown
            preview.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            for label in [name, preview] {
                label.isUserInteractionEnabled = false
                label.lineBreakMode = .byTruncatingTail
                addSubview(label)
            }
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityLabel = macro.name
            accessibilityHint = String(localized: "Types this macro")
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { refresh() } } }

        private func refresh() {
            backgroundColor = isHighlighted ? palette.keyPressedFill : palette.keyFill
            name.textColor = palette.keyText
            preview.textColor = palette.keyTextMuted
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let width = max(0, bounds.width - 20)
            name.frame = CGRect(x: 10, y: 7, width: width, height: 20)
            preview.frame = CGRect(x: 10, y: 28, width: width, height: 15)
        }
    }
}
