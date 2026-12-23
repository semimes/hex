import UIKit

/// Settings › Labs › Panels in the keyboard: a bar with the way back and a pill per panel, then
/// the panel's nodes (`KeyboardPanelNode`), at the keyboard's own height like the macros'.
/// Buttons share the room left after text, between `buttonHeights`; past that it scrolls, from
/// a drag on a button too, and flashes its scroll bar to say so.
@MainActor
final class KeyboardPanelView: UIView {
    /// From 22 pt, so the Calculator's six rows fit a turned iPhone's keyboard.
    static let buttonHeights: ClosedRange<CGFloat> = 22...54
    private static let gap: CGFloat = 6

    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    var metrics = KeyboardMetrics.portrait { didSet { if metrics != oldValue { setNeedsLayout() } } }
    var horizontalInset: CGFloat = 0 { didSet { if horizontalInset != oldValue { setNeedsLayout() } } }

    var onClose: (() -> Void)? { didSet { backButton.isHidden = onClose == nil } }
    var onPick: ((KeyboardPanel.ID) -> Void)?
    /// A button: its action (sent to the script) and what it types.
    var onButton: ((_ action: String?, _ insert: String?) -> Void)?

    private let backButton = UIButton(type: .custom)
    private let pills = UIScrollView()
    private var pillButtons: [UIButton] = []
    private let topSeparator = UIView()
    private let messageLabel = UILabel()
    private let body = PanelScrollView()
    private var root: KeyboardPanelNode = .column([])
    private var nodeViews: [UIView] = []
    private struct BuildKey: Equatable { var body: CGRect, inset: CGFloat, buttonHeight: CGFloat }
    private var built: BuildKey?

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
        backButton.isHidden = true
        pills.showsHorizontalScrollIndicator = false
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.numberOfLines = 2
        messageLabel.isHidden = true
        // iOS 26's edge blur would cover the whole 30 pt row of pills, and the body's first row.
        pills.hideEdgeEffects()
        body.hideEdgeEffects()
        body.showsHorizontalScrollIndicator = false
        body.delaysContentTouches = false
        body.backgroundColor = .clear
        topSeparator.isUserInteractionEnabled = false
        for view in [backButton, pills, topSeparator, messageLabel, body] as [UIView] { addSubview(view) }
        applyPalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The pills, the current one lit.
    func setPanels(_ panels: [KeyboardPanel], current: KeyboardPanel.ID?) {
        for button in pillButtons { button.removeFromSuperview() }
        pillButtons = panels.map { panel in
            var config = UIButton.Configuration.plain()
            config.title = panel.name
            config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12)
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = UIFont.systemFont(ofSize: 14, weight: panel.id == current ? .semibold : .regular)
                return attributes
            }
            let button = UIButton(configuration: config)
            button.layer.cornerRadius = 14
            button.layer.cornerCurve = .continuous
            button.tag = panel.id == current ? 1 : 0
            if panel.id == current { button.accessibilityTraits.insert(.selected) }
            button.addAction(UIAction { [weak self] _ in self?.onPick?(panel.id) }, for: .touchUpInside)
            pills.addSubview(button)
            return button
        }
        applyPalette()
        setNeedsLayout()
    }

    func show(_ node: KeyboardPanelNode) {
        root = node
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        setNeedsLayout()
    }

    /// A line under the bar: why the panel couldn't run. Nil hides it.
    func show(message: String?) {
        messageLabel.text = message
        messageLabel.isHidden = message == nil
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        setNeedsLayout()
    }

    var message: String? { messageLabel.isHidden ? nil : messageLabel.text }

    private func applyPalette() {
        backButton.tintColor = palette.textBase
        topSeparator.backgroundColor = palette.separator
        messageLabel.textColor = palette.textMuted
        for button in pillButtons {
            let lit = button.tag == 1
            // The open panel's tab: a chip on the glass, or under a theme a key of its colour.
            if palette.hasSystemKeys {
                button.backgroundColor = lit ? palette.chipFill : .clear
                button.tintColor = lit ? palette.textBase : palette.textMuted
            } else {
                button.backgroundColor = lit ? palette.keyFill : .clear
                button.tintColor = lit ? palette.keyText : palette.textMuted
            }
        }
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        setNeedsLayout()
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let room = max(0, bounds.width - 2 * horizontalInset)
        let width = min(room, 720)
        let col = CGRect(x: horizontalInset + (room - width) / 2, y: 0, width: width, height: bounds.height)
        let side = max(4, metrics.side)
        let barHeight = max(38, metrics.stripHeight)
        let band = metrics.stripLineBand
        let midY = metrics.stripTop + band.top + band.height / 2

        backButton.frame = CGRect(x: col.minX + side - 2, y: midY - barHeight / 2, width: 38, height: barHeight)
        let pillsX = backButton.isHidden ? col.minX + side : backButton.frame.maxX + 2
        pills.frame = CGRect(x: pillsX, y: midY - 15, width: max(0, col.maxX - side - pillsX), height: 30)
        var x: CGFloat = 0
        for button in pillButtons {
            let size = button.sizeThatFits(CGSize(width: 200, height: 28))
            button.frame = CGRect(x: x, y: 1, width: min(200, size.width), height: 28)
            x = button.frame.maxX + 4
        }
        pills.contentSize = CGSize(width: max(0, x - 4), height: 30)
        let hairline = 1 / max(1, traitCollection.displayScale)
        let barBottom = metrics.stripTop + barHeight
        topSeparator.frame = CGRect(x: col.minX + side, y: barBottom - hairline, width: col.width - 2 * side, height: hairline)

        let inset = max(6, side + 3)
        var top = barBottom + 4
        if !messageLabel.isHidden {
            let labelWidth = col.width - 2 * inset
            let height = ceil(messageLabel.sizeThatFits(CGSize(width: labelWidth, height: 40)).height)
            messageLabel.frame = CGRect(x: col.minX + inset, y: top, width: labelWidth, height: height)
            top = messageLabel.frame.maxY + Self.gap
        }
        let bottom = max(6, metrics.keysBottom)
        body.frame = CGRect(x: col.minX, y: top, width: col.width, height: max(0, bounds.height - top))
        let available = max(0, body.frame.height - bottom)

        // Buttons share what text leaves, within `buttonHeights`.
        let (fixed, rows) = Self.measure(root)
        let fill = rows > 0 ? (available - fixed) / CGFloat(rows) : Self.buttonHeights.lowerBound
        let buttonHeight = min(max(fill, Self.buttonHeights.lowerBound), Self.buttonHeights.upperBound)

        // Built again only when something changed, never under a finger mid-tap.
        let key = BuildKey(body: body.frame, inset: inset, buttonHeight: buttonHeight)
        guard nodeViews.isEmpty || key != built else { return }
        built = key
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        let height = place(root, in: CGRect(x: inset, y: 0, width: max(0, col.width - 2 * inset), height: 0), buttonHeight: buttonHeight)
        body.contentSize = CGSize(width: col.width, height: height)
        body.contentInset.bottom = bottom
        body.verticalScrollIndicatorInsets.bottom = bottom
        if overflows { body.flashScrollIndicators() }
    }

    /// Taller than the keyboard: the rest is a scroll away.
    var overflows: Bool { body.contentSize.height + body.contentInset.bottom > body.bounds.height + 0.5 }

    /// Lets a drag that starts on a button scroll the panel, as a table does.
    private final class PanelScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    /// A node's height as text's fixed points plus how many rows of buttons it stacks.
    static func measure(_ node: KeyboardPanelNode) -> (fixed: CGFloat, rows: CGFloat) {
        switch node {
        case .text(_, let large, _, _): return (large ? 40 : 22, 0)
        case .button: return (0, 1)
        case .row(let children):
            let parts = children.map(measure)
            // With buttons, text fills their height; only what holds buttons adds fixed points.
            let rows = parts.map(\.rows).max() ?? 0
            let fixed = parts.filter { rows == 0 || $0.rows > 0 }.map(\.fixed).max() ?? 0
            return (fixed, rows)
        case .column(let children):
            let parts = children.map(measure)
            let gaps = CGFloat(max(0, children.count - 1)) * gap
            return (parts.map(\.fixed).reduce(gaps, +), parts.map(\.rows).reduce(0, +))
        case .grid(let columns, let children):
            let lines = CGFloat((children.count + columns - 1) / columns)
            let parts = children.map(measure)
            // With buttons, text fills their height; only what holds buttons adds fixed points.
            let rows = parts.map(\.rows).max() ?? 0
            let fixed = parts.filter { rows == 0 || $0.rows > 0 }.map(\.fixed).max() ?? 0
            return (lines * fixed + max(0, lines - 1) * gap, lines * rows)
        }
    }

    private static func flex(_ node: KeyboardPanelNode) -> Int {
        switch node {
        case .text(_, _, _, let flex), .button(_, _, _, _, let flex): flex
        default: 1
        }
    }

    /// Lays `node` out from `frame`'s top left across its width; returns the height it took.
    private func place(_ node: KeyboardPanelNode, in frame: CGRect, buttonHeight: CGFloat) -> CGFloat {
        let gap = Self.gap
        switch node {
        case .text(let text, let large, let alignRight, _):
            let label = UILabel()
            label.text = text
            label.font = large ? .monospacedDigitSystemFont(ofSize: 30, weight: .light) : .systemFont(ofSize: 15)
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.5
            label.textAlignment = alignRight ? .right : .natural
            label.textColor = palette.textBase
            // In a row of buttons, as tall as they are (`measure`); on its own line, its own height.
            let height = frame.height > 0 ? frame.height : (large ? 40 : 22)
            label.font = label.font.withSize(min(label.font.pointSize, height * 0.8))
            label.frame = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: height)
            add(label)
            return height
        case .button(let title, let action, let insert, let style, _):
            let button = PanelButton(title: title, style: style, palette: palette)
            button.frame = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: max(buttonHeight, frame.height))
            button.addAction(UIAction { [weak self] _ in self?.onButton?(action, insert) }, for: .touchUpInside)
            add(button)
            return button.frame.height
        case .row(let children):
            let (fixed, rows) = Self.measure(node)
            let height = fixed + rows * buttonHeight
            let weights = children.map(Self.flex)
            let total = CGFloat(weights.reduce(0, +))
            let room = frame.width - CGFloat(max(0, children.count - 1)) * gap
            var x = frame.minX
            for (child, weight) in zip(children, weights) {
                let width = room * CGFloat(weight) / max(1, total)
                _ = place(child, in: CGRect(x: x, y: frame.minY, width: width, height: height), buttonHeight: buttonHeight)
                x += width + gap
            }
            return height
        case .column(let children):
            var y = frame.minY
            for child in children {
                y += place(child, in: CGRect(x: frame.minX, y: y, width: frame.width, height: 0), buttonHeight: buttonHeight) + gap
            }
            return max(0, y - frame.minY - (children.isEmpty ? 0 : gap))
        case .grid(let columns, let children):
            let cellWidth = (frame.width - CGFloat(columns - 1) * gap) / CGFloat(columns)
            let lines = CGFloat((children.count + columns - 1) / columns)
            let (fixed, rows) = Self.measure(node)
            let cellHeight = lines > 0 ? (fixed + rows * buttonHeight - (lines - 1) * gap) / lines : 0
            for (index, child) in children.enumerated() {
                let row = index / columns, column = index % columns
                let cell = CGRect(
                    x: frame.minX + CGFloat(column) * (cellWidth + gap), y: frame.minY + CGFloat(row) * (cellHeight + gap),
                    width: cellWidth, height: cellHeight
                )
                _ = place(child, in: cell, buttonHeight: buttonHeight)
            }
            return max(0, lines * (cellHeight + gap) - gap)
        }
    }

    private func add(_ view: UIView) {
        body.addSubview(view)
        nodeViews.append(view)
    }

    private final class PanelButton: UIControl {
        private let label = UILabel()
        private let style: KeyboardPanelNode.ButtonStyle
        private let palette: FullKeyboardPalette

        init(title: String, style: KeyboardPanelNode.ButtonStyle, palette: FullKeyboardPalette) {
            self.style = style
            self.palette = palette
            super.init(frame: .zero)
            layer.cornerRadius = 9
            layer.cornerCurve = .continuous
            label.text = title
            label.font = Self.font(for: title, height: 54)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.isUserInteractionEnabled = false
            addSubview(label)
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityLabel = title
            refresh()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { refresh() } } }

        private func refresh() {
            switch style {
            case .key:
                backgroundColor = isHighlighted ? palette.keyPressedFill : palette.keyFill
                label.textColor = palette.keyText
            case .accent:
                backgroundColor = isHighlighted ? palette.actionPressedFill : palette.actionFill
                label.textColor = .white
            case .plain:
                backgroundColor = isHighlighted ? palette.chipFill : .clear
                label.textColor = palette.textMuted
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = bounds.insetBy(dx: 4, dy: 1)
            label.font = Self.font(for: label.text ?? "", height: bounds.height)
        }

        /// A symbol at 22 pt and a word at 15, smaller only where the button is too short for it.
        private static func font(for title: String, height: CGFloat) -> UIFont {
            let short = title.count <= 2
            return .systemFont(ofSize: min(short ? 22 : 15, max(11, height * 0.72)), weight: short ? .regular : .medium)
        }
    }
}

/// One showing of the panels: runs the current panel's script, draws what it returns, keeps its
/// state, and switches panels. The keyboard and the app's editor preview both use it. Its
/// JavaScript context lives until the session ends or another panel is picked.
@MainActor
final class KeyboardPanelSession {
    let view = KeyboardPanelView()
    var onInsert: ((String) -> Void)?
    /// Any button, as it's tapped (the keyboard's click and haptic).
    var onTap: (() -> Void)?
    /// What scripts see as `context`: the text around the cursor and the language.
    var context: () -> [String: String] = { [:] }
    /// Persisted state; the preview leaves it off so trying a panel doesn't change it.
    var keepsState = true
    private let store: KeyboardPanelStore
    private var panels: [KeyboardPanel]
    private(set) var current: KeyboardPanel?
    private var runtime: KeyboardPanelRuntime?
    private var running = false

    init(panels: [KeyboardPanel], store: KeyboardPanelStore = KeyboardPanelStore()) {
        self.panels = []
        self.store = store
        view.onPick = { [weak self] in self?.pick($0) }
        view.onButton = { [weak self] action, insert in self?.tap(action: action, insert: insert) }
        show(panels)
    }

    /// Shows the last panel shown, or the first.
    func show(_ panels: [KeyboardPanel]) {
        self.panels = panels
        let last = keepsState ? store.lastPanel : nil
        if let first = panels.first(where: { $0.id == last }) ?? panels.first { pick(first.id) }
    }

    func pick(_ id: KeyboardPanel.ID) {
        guard let panel = panels.first(where: { $0.id == id }), panel.id != current?.id || runtime == nil else { return }
        current = panel
        if keepsState { store.lastPanel = id }
        view.setPanels(panels, current: id)
        view.show(message: nil)
        // Never the last panel's buttons under this one's name, even if this one never draws.
        view.show(.column([]))
        runtime = KeyboardPanelRuntime(source: panel.script, savedState: keepsState ? store.state(of: id) : nil)
        running = false
        run(action: nil)
    }

    private func tap(action: String?, insert: String?) {
        onTap?()
        if let action { run(action: action, then: insert) } else if let insert, !insert.isEmpty { onInsert?(insert) }
    }

    private func run(action: String?, then insert: String? = nil) {
        guard let runtime, let panel = current, !running else { return }
        running = true
        runtime.run(action: action, context: context()) { [weak self] outcome in
            guard let self, self.runtime === runtime else { return }
            self.running = false
            switch outcome {
            case let .shown(node, state, typed):
                if self.keepsState, let state { self.store.setState(state, of: panel.id) }
                self.view.show(message: nil)
                self.view.show(node)
                let text = typed + (insert ?? "")
                if !text.isEmpty { self.onInsert?(text) }
            case .failed(let error):
                self.view.show(message: "\(panel.name): \(error)")
            case .timedOut:
                self.view.show(message: String(localized: "\(panel.name) took longer than a second and was stopped"))
            case .stoppedEarlier:
                self.view.show(message: String(localized: "\(panel.name) was stopped for taking longer than a second. Change its script in Vox to run it again."))
            }
        }
    }

    /// Ends the panel's JavaScript context.
    func end() {
        runtime = nil
    }
}
