import UIKit

/// A script panel in Sidekick, and in its editor's preview: the panel's nodes
/// (`KeyboardPanelNode`) in the room it's given. Buttons share the room left after text, between
/// `buttonHeights`; past that it scrolls, from a drag on a button too, and flashes its scroll bar
/// to say so.
@MainActor
final class KeyboardPanelView: UIView {
    /// From 20 pt, so the Calculator's six rows fit Sidekick's card over a turned iPhone's keyboard.
    static let buttonHeights: ClosedRange<CGFloat> = 20...54
    private static let gap: CGFloat = 6

    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    /// A button: its action (sent to the script) and what it types.
    var onButton: ((_ action: String?, _ insert: String?) -> Void)?

    private let messageLabel = UILabel()
    private let body = PanelScrollView()
    private var root: KeyboardPanelNode = .column([])
    private var nodeViews: [UIView] = []
    private struct BuildKey: Equatable { var body: CGRect, buttonHeight: CGFloat }
    private var built: BuildKey?

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear to the eye, but every point captures touches in a keyboard extension.
        backgroundColor = .keyboardTouchFill
        isOpaque = false
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.numberOfLines = 2
        messageLabel.isHidden = true
        // iOS 26's edge blur would cover the first row.
        body.hideEdgeEffects()
        body.showsHorizontalScrollIndicator = false
        body.delaysContentTouches = false
        body.backgroundColor = .clear
        for view in [messageLabel, body] as [UIView] { addSubview(view) }
        applyPalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ node: KeyboardPanelNode) {
        root = node
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        setNeedsLayout()
    }

    /// A line over the panel: why the panel couldn't run. Nil hides it.
    func show(message: String?) {
        messageLabel.text = message
        messageLabel.isHidden = message == nil
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        setNeedsLayout()
    }

    var message: String? { messageLabel.isHidden ? nil : messageLabel.text }

    private func applyPalette() {
        messageLabel.textColor = palette.textMuted
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        setNeedsLayout()
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        var top: CGFloat = 0
        if !messageLabel.isHidden {
            let height = ceil(messageLabel.sizeThatFits(CGSize(width: bounds.width, height: 40)).height)
            messageLabel.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
            top = height + Self.gap
        }
        body.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
        let available = body.frame.height

        // Buttons share what text leaves, within `buttonHeights`.
        let (fixed, rows) = Self.measure(root)
        let fill = rows > 0 ? (available - fixed) / CGFloat(rows) : Self.buttonHeights.lowerBound
        let buttonHeight = min(max(fill, Self.buttonHeights.lowerBound), Self.buttonHeights.upperBound)

        // Built again only when something changed, never under a finger mid-tap.
        let key = BuildKey(body: body.frame, buttonHeight: buttonHeight)
        guard nodeViews.isEmpty || key != built else { return }
        built = key
        for view in nodeViews { view.removeFromSuperview() }
        nodeViews = []
        let height = place(root, in: CGRect(x: 0, y: 0, width: bounds.width, height: 0), buttonHeight: buttonHeight)
        body.contentSize = CGSize(width: bounds.width, height: height)
        if overflows { body.flashScrollIndicators() }
    }

    /// Taller than the keyboard: the rest is a scroll away.
    var overflows: Bool { body.contentSize.height > body.bounds.height + 0.5 }

    /// The button at a point here, for a slide off the Hex key.
    func button(at point: CGPoint) -> UIControl? {
        guard body.frame.contains(point) else { return nil }
        return nodeViews.lazy.compactMap { $0 as? PanelButton }.first { $0.bounds.contains(self.convert(point, to: $0)) }
    }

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
                label.textColor = palette.actionInk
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

/// One showing of a panel: runs its script, draws what it returns and keeps its state. Sidekick
/// and the app's editor preview both use it. Its JavaScript context lives until the session ends.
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
    private(set) var current: KeyboardPanel?
    private var runtime: KeyboardPanelRuntime?
    private var running = false

    init(store: KeyboardPanelStore = KeyboardPanelStore()) {
        self.store = store
        view.onButton = { [weak self] action, insert in self?.tap(action: action, insert: insert) }
    }

    func show(_ panel: KeyboardPanel) {
        current = panel
        view.show(message: nil)
        // Never an older script's buttons, even if this one never draws.
        view.show(.column([]))
        runtime = KeyboardPanelRuntime(source: panel.script, savedState: keepsState ? store.state(of: panel.id) : nil)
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
                self.view.show(message: String(localized: "\(panel.name) was stopped for taking longer than a second. Change its script in Hex to run it again."))
            }
        }
    }

    /// Ends the panel's JavaScript context.
    func end() {
        runtime = nil
    }
}
