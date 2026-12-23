import UIKit

/// Settings › Labs › Sidekick: holds the full keyboard and puts the Sidekick column beside it
/// (`SidekickLayout`). Beside the keys, they narrow to make room; where the keyboard is too
/// narrow, the keys slide aside and leave an edge to tap back to them. The keyboard's height
/// never changes. With the lab off it only holds the keyboard at its full size.
@MainActor
final class SidekickHost: UIView {
    let content: UIView
    let keyboard: FullKeyboardView
    private let column = SidekickView()
    private let edge = UIButton(type: .custom)
    /// Slid open on a narrow keyboard; never saved, so the keys come first each time.
    private var slidOpen = false
    private(set) var current: SidekickLayout?

    /// `content` is the keyboard, or a view holding it (one-handed mode's host).
    init(content: UIView, keyboard: FullKeyboardView) {
        self.content = content
        self.keyboard = keyboard
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(content)
        addSubview(column)
        addSubview(edge)
        // Clear to the eye, but every point captures touches in a keyboard extension.
        edge.backgroundColor = .keyboardTouchFill
        edge.accessibilityLabel = String(localized: "Back to keyboard")
        edge.addAction(UIAction { [weak self] _ in self?.slideBack() }, for: .touchUpInside)
        column.host = self
    }

    convenience init(keyboard: FullKeyboardView) {
        self.init(content: keyboard, keyboard: keyboard)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var settings: SidekickSettings { SidekickSettings() }

    /// Whether the Sidekick tool shows it now, in the mode this width gives.
    var isOpen: Bool {
        let settings = settings
        guard settings.isActive else { return false }
        let width = bounds.width - safeAreaInsets.left - safeAreaInsets.right
        switch SidekickLayout.mode(placement: settings.placement, width: width) {
        case .sideBySide: return !settings.hiddenBesideKeys
        case .slide: return slidOpen
        }
    }

    /// The Sidekick tool: beside the keys it hides or shows the column (kept for next time);
    /// on a narrow keyboard it slides the keys aside or back.
    func toggle() {
        let width = bounds.width - safeAreaInsets.left - safeAreaInsets.right
        switch SidekickLayout.mode(placement: settings.placement, width: width) {
        case .sideBySide: settings.hiddenBesideKeys.toggle()
        case .slide: slidOpen.toggle()
        }
        keyboard.typingLog?.ui("sidekick", [TypingLogField("open", .bool(isOpen))])
        animateLayout()
    }

    func slideBack() {
        guard slidOpen else { return }
        slidOpen = false
        animateLayout()
    }

    /// The other side, kept for the next time.
    func moveToOtherSide() {
        settings.side = settings.side.other
        animateLayout()
    }

    /// After a clip or macro went in: a slid Sidekick gives the keys back for the next word.
    func didInsert() {
        if current?.mode == .slide { slideBack() } else { column.reload() }
    }

    /// The keyboard appeared, or its settings changed.
    func refresh() {
        if !settings.isActive { slidOpen = false }
        setNeedsLayout()
        if current?.showsColumn == true { column.reload() }
    }

    private func animateLayout() {
        keyboard.plane.cancelAllTouches()
        keyboard.dismissStyleMenu()
        setNeedsLayout()
        if UIAccessibility.isReduceMotionEnabled {
            layoutIfNeeded()
        } else {
            UIView.animate(springDuration: 0.3, bounce: 0) { self.layoutIfNeeded() }
        }
        if current?.showsColumn == true { column.reload() }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let settings = settings
        let next = SidekickLayout(
            bounds: bounds, safeArea: safeAreaInsets, placement: settings.placement, side: settings.side, open: isOpen
        )
        if let current, current.keyboard.size != next.keyboard.size {
            // Touches under way belong to keys that are about to move.
            keyboard.plane.cancelAllTouches()
        }
        let opening = current?.showsColumn != true && next.showsColumn
        current = next
        // The keyboard's own backdrop, where it draws one, behind the column too.
        backgroundColor = keyboard.backgroundColor
        content.frame = next.keyboard
        column.isHidden = !next.showsColumn
        column.frame = next.column
        column.side = settings.side
        column.palette = keyboard.palette
        column.metrics = keyboard.engine.layout.metrics
        edge.isHidden = next.edge == nil
        edge.frame = next.edge ?? .zero
        // The keys under the edge are only a reminder: the edge takes their touches.
        content.accessibilityElementsHidden = next.edge != nil
        if opening { column.reload() }
    }
}

/// The Sidekick column: the bar's tools as buttons, then your recent clips and macros, each a
/// tap from going in.
@MainActor
final class SidekickView: UIView {
    weak var host: SidekickHost?
    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    var metrics = KeyboardMetrics.for(.portrait) { didSet { if metrics != oldValue { setNeedsLayout() } } }
    var side = SidekickSide.trailing { didSet { if side != oldValue { setNeedsLayout() } } }

    private var toolButtons: [(StripTool?, UIButton)] = []
    private let scroll = UIScrollView()
    private var rows: [UIView] = []
    private let emptyLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .keyboardTouchFill
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = true
        scroll.delaysContentTouches = false
        addSubview(scroll)
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.text = String(localized: "Turn on Clipboard history or Macros in Labs to see them here")
        scroll.addSubview(emptyLabel)
        accessibilityLabel = String(localized: "Sidekick")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private var keyboard: FullKeyboardView? { host?.keyboard }

    /// Reads the tools, clips and macros again.
    func reload() {
        guard let keyboard else { return }
        for (_, button) in toolButtons { button.removeFromSuperview() }
        for row in rows { row.removeFromSuperview() }
        rows = []

        // The rail's tools that act at once; Style and Translation open the Hex menu over the
        // bar, so they stay there.
        let settings = FullKeyboardSettings()
        var tools: [StripTool] = [.clipboard, .undo, .hideKeyboard, .settings]
        if KeyboardPanelStore().isEnabled { tools.insert(.panels, at: 1) }
        if settings.macros { tools.insert(.macros, at: 1) }
        toolButtons = tools.map { tool in
            let button = makeToolButton(symbol: tool.symbol, label: keyboard.sidekickLabel(for: tool))
            button.isEnabled = keyboard.sidekickAllows(tool)
            button.addAction(UIAction { [weak self] _ in self?.use(tool) }, for: .touchUpInside)
            return (tool, button)
        }
        let swap = makeToolButton(
            symbol: side == .leading ? "arrow.right.to.line" : "arrow.left.to.line",
            label: side == .leading ? String(localized: "Move Sidekick right") : String(localized: "Move Sidekick left")
        )
        swap.addAction(UIAction { [weak self] _ in
            self?.keyboard?.keyFeedback()
            self?.host?.moveToOtherSide()
        }, for: .touchUpInside)
        toolButtons.append((nil, swap))
        for (_, button) in toolButtons { addSubview(button) }

        if keyboard.showsClipboardHistoryInStrip {
            let clips = Array(keyboard.clipboardStore.filtered(.all).prefix(8))
            if !clips.isEmpty { rows.append(header(String(localized: "Clips"))) }
            for clip in clips {
                rows.append(row(clip.text, pinned: clip.pinned, hint: String(localized: "Tap to paste")) { [weak self] in
                    self?.keyboard?.insertFromClipboardHistory(clip.text, clean: false)
                    self?.host?.didInsert()
                })
            }
        }
        if settings.macros, keyboard.engine.target.isSecureTextEntry != true {
            let macros = KeyboardMacroStore().macros
            if !macros.isEmpty { rows.append(header(String(localized: "Macros"))) }
            for macro in macros {
                rows.append(row(macro.name, pinned: false, hint: String(localized: "Runs the macro")) { [weak self] in
                    self?.keyboard?.runMacro(macro)
                    self?.host?.didInsert()
                })
            }
        }
        for row in rows { scroll.addSubview(row) }
        emptyLabel.isHidden = !rows.isEmpty
        applyPalette()
        setNeedsLayout()
    }

    private func use(_ tool: StripTool) {
        guard let keyboard, let host else { return }
        // The clipboard and macro panels cover the keys: a slid Sidekick gives them back first.
        if tool == .clipboard || tool == .macros { host.slideBack() }
        keyboard.useFromSidekick(tool)
        reload()
    }

    private func makeToolButton(symbol: String, label: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
        button.accessibilityLabel = label
        button.layer.cornerCurve = .continuous
        return button
    }

    private func header(_ title: String) -> UIView {
        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        label.accessibilityTraits = .header
        return label
    }

    private func row(_ text: String, pinned: Bool, hint: String, action: @escaping () -> Void) -> UIView {
        var config = UIButton.Configuration.plain()
        config.title = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        config.titleLineBreakMode = .byTruncatingTail
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        config.titleAlignment = .leading
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
            var out = attrs
            out.font = .systemFont(ofSize: 14)
            return out
        }
        if pinned {
            config.image = UIImage(systemName: "pin.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
            config.imagePadding = 5
        }
        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .leading
        button.layer.cornerCurve = .continuous
        button.accessibilityHint = hint
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func applyPalette() {
        // As in the bar's rail: on the system keys the tools are chips on the glass; under a
        // theme each sits on a key of the theme's colour, in its label colour.
        for (_, button) in toolButtons {
            button.backgroundColor = palette.hasSystemKeys ? palette.functionFill : palette.keyFill
            button.tintColor = palette.hasSystemKeys ? palette.textBase : palette.keyText
        }
        for row in rows {
            if let label = row as? UILabel {
                label.textColor = palette.textMuted
            } else if let button = row as? UIButton {
                button.backgroundColor = palette.keyFill
                button.configuration?.baseForegroundColor = palette.keyText
                let warm = palette.warmCore
                button.configuration?.imageColorTransformer = UIConfigurationColorTransformer { _ in warm }
            }
        }
        emptyLabel.textColor = palette.textMuted
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = 8
        let gap: CGFloat = 6
        let width = bounds.width - 2 * inset
        // The tools in rows of square buttons, as many to a row as fit, the strip's height tall.
        let size = min(metrics.stripHeight - 6, 40)
        let perRow = max(1, Int((width + gap) / (size + gap)))
        let spread = perRow > 1 ? (width - CGFloat(perRow) * size) / CGFloat(perRow - 1) : 0
        var y = max(3, (metrics.stripHeight - size) / 2)
        for (index, (_, button)) in toolButtons.enumerated() {
            let column = index % perRow
            if index > 0, column == 0 { y += size + gap }
            button.frame = CGRect(x: inset + CGFloat(column) * (size + spread), y: y, width: size, height: size)
            button.layer.cornerRadius = size / 2
        }
        let top = y + size + gap
        scroll.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
        var rowY: CGFloat = 2
        for row in rows {
            let height: CGFloat = row is UILabel ? 22 : 38
            row.frame = CGRect(x: inset, y: rowY, width: width, height: height)
            row.layer.cornerRadius = 9
            rowY += height + (row is UILabel ? 0 : 5)
        }
        emptyLabel.frame = CGRect(x: inset, y: 8, width: width, height: 80)
        scroll.contentSize = CGSize(width: bounds.width, height: rowY + 8)
    }
}
