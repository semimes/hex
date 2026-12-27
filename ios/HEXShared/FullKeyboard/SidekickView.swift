import UIKit

/// One thing to pick in a Sidekick panel, or a row's name.
struct SidekickCell {
    enum Look: Equatable {
        /// A key: what the panel is for.
        case key
        /// A quieter chip: options and ways out.
        case quiet
        /// A symbol over a word.
        case tool
        /// A key that's only its symbol, with the title for VoiceOver.
        case glyph
        /// A row's name; nothing to pick.
        case label
        /// Takes something away.
        case danger
    }

    var title: String
    var look: Look = .key
    var symbol: String?
    /// Reads from the leading edge, as a clip does, instead of the middle.
    var leading = false
    var weight: CGFloat = 1
    var selected = false
    var enabled = true
    /// Undo can't always bring back what it does, so letting go of a slide on it only asks for a tap.
    var waitsForTap = false
    /// What VoiceOver reads where the title is short for something.
    var spoken: String?
    var hint: String?
    /// `slid`: a slide from the Hex key let go on it, rather than a tap.
    var action: (_ slid: Bool) -> Void = { _ in }
    var onHold: (() -> Void)?
    var holdName: String?
    /// Held, it goes on by itself, as an arrow key does; `action` runs as the finger lands.
    var onRepeat: Repeat?

    struct Repeat {
        var every: TimeInterval
        var action: () -> Void
    }

    /// What shows, to tell whether a panel has to be drawn again.
    struct Shown: Equatable {
        var title: String, look: Look, symbol: String?, leading: Bool, weight: CGFloat
        var selected: Bool, enabled: Bool, waitsForTap: Bool, spoken: String?
    }

    var shown: Shown {
        Shown(
            title: title, look: look, symbol: symbol, leading: leading, weight: weight,
            selected: selected, enabled: enabled, waitsForTap: waitsForTap, spoken: spoken
        )
    }
}

/// A panel's cells: rows that share its height, and scroll once they no longer fit, over a
/// last row that stays in place. Or a script panel, which draws itself.
struct SidekickContent {
    var message: String?
    var rows: [[SidekickCell]] = []
    var footer: [SidekickCell] = []
    var script: KeyboardPanel?
}

/// Settings › Labs › Sidekick: a row of tabs and the panel of the one that's open. Sliding off the
/// Hex key opens it, and the same finger goes on: across to a tab, where resting opens its panel,
/// then onto what to pick, and letting go picks it. Let go on a tab, between things or before
/// there was time to read it, and it stays for taps. It floats over the keyboard, or sits pinned
/// beside the keys (`SidekickHost`).
@MainActor
final class SidekickView: UIView {
    /// How long a sliding finger rests on a tab before its panel opens, so crossing one doesn't.
    static let restDuration: TimeInterval = 0.12
    /// A slide let go sooner than this after Sidekick appeared was only opening it: the panel comes
    /// up under the finger, too fast to have chosen what it landed on.
    static let readDuration: TimeInterval = 0.6
    /// Rows get no shorter than this before they scroll, nor taller than the other.
    static let rowHeights: ClosedRange<CGFloat> = 26...62
    /// Under this width a panel puts one clip or macro in a row and drops its tabs' names.
    static let narrowWidth: CGFloat = 320
    private static let gap: CGFloat = 5

    /// What a panel holds, asked for as it opens and on `reload`.
    var content: ((SidekickPanelID) -> SidekickContent)?
    /// A script panel's session, wired to the field.
    var makeSession: ((KeyboardPanel) -> KeyboardPanelSession)?
    /// The × at the tabs' end, or a tap outside the card; nil while pinned.
    var onClose: (() -> Void)?
    /// The pin: beside the keys, or back to floating. Nil hides it.
    var onPin: (() -> Void)?
    /// The finger moved onto something else to pick.
    var onHover: (() -> Void)?
    /// When a slide brought it up; nil while pinned, where it was already there to read.
    var shownAt: TimeInterval?
    var isPinned = false { didSet { if isPinned != oldValue { syncEnds() } } }

    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { applyPalette() } } }
    var metrics = KeyboardMetrics.portrait { didSet { if metrics != oldValue { setNeedsLayout() } } }
    /// Where it floats, in this view's coordinates (`SidekickLayout.floating`); nil fills it.
    var floating: SidekickLayout.Floating? { didSet { if floating != oldValue { setNeedsLayout() } } }
    /// The Hex key's touch frame here, kept clear where it shares the tabs' row.
    var hexFrame: CGRect? { didSet { if hexFrame != oldValue { setNeedsLayout() } } }
    /// The Hex key's end, while pinned.
    var hexLeads = false { didSet { if hexLeads != oldValue { setNeedsLayout() } } }

    private(set) var panels: [SidekickPanel] = []
    private(set) var current: SidekickPanelID?
    private(set) var session: KeyboardPanelSession?

    private let card = UIView()
    private let tabBar = UIScrollView()
    private var tabs: [TabButton] = []
    private let closeButton = UIButton(type: .system)
    private let pinButton = UIButton(type: .system)
    private let messageLabel = UILabel()
    private let body = CellScrollView()
    private var rows: [[CellView]] = []
    private var footer: [CellView] = []
    private var note: String?
    private var shownContent: ShownContent?
    private var hovered: UIControl?
    private var restWork: DispatchWorkItem?

    private struct ShownContent: Equatable {
        var message: String?, rows: [[SidekickCell.Shown]], footer: [SidekickCell.Shown], script: KeyboardPanel?
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear to the eye, but every point captures touches in a keyboard extension.
        backgroundColor = .keyboardTouchFill
        accessibilityLabel = String(localized: "Sidekick")
        card.layer.cornerCurve = .continuous
        card.layer.shadowOffset = CGSize(width: 0, height: 4)
        card.layer.shadowRadius = 12
        addSubview(card)
        for scroll in [tabBar, body] {
            scroll.showsHorizontalScrollIndicator = false
            scroll.delaysContentTouches = false
            scroll.hideEdgeEffects()
        }
        func image(_ name: String) -> UIImage? {
            UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        }
        closeButton.setImage(image("xmark"), for: .normal)
        closeButton.accessibilityLabel = String(localized: "Close Sidekick")
        closeButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        pinButton.addAction(UIAction { [weak self] _ in self?.onPin?() }, for: .touchUpInside)
        messageLabel.font = .systemFont(ofSize: 13)
        messageLabel.numberOfLines = 3
        messageLabel.textAlignment = .center
        for view in [tabBar, closeButton, pinButton, messageLabel, body] as [UIView] { card.addSubview(view) }
        syncEnds()
        applyPalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Panels

    /// The tabs, the first nearest the Hex key. The open panel stays open while it's still there.
    func setPanels(_ panels: [SidekickPanel]) {
        if panels != self.panels {
            self.panels = panels
            for tab in tabs { tab.removeFromSuperview() }
            tabs = panels.map { panel in
                let tab = TabButton(panel: panel)
                tab.palette = palette
                tab.addAction(UIAction { [weak self] _ in self?.open(panel.id) }, for: .touchUpInside)
                tabBar.addSubview(tab)
                return tab
            }
            setNeedsLayout()
        }
        if !panels.contains(where: { $0.id == current }), let first = panels.first { open(first.id) }
    }

    /// The panel nearest the Hex key, which it always starts on.
    func openFirst() {
        if let first = panels.first { open(first.id) }
    }

    func open(_ id: SidekickPanelID) {
        guard panels.contains(where: { $0.id == id }) else { return }
        if id != current {
            endSession()
            note = nil
            body.contentOffset = .zero
        }
        current = id
        for tab in tabs { tab.isOpen = tab.panel.id == id }
        shownContent = nil
        reload()
    }

    /// Asks for the open panel again, drawing it only where something shows differently, so a
    /// change elsewhere never takes a cell from under a finger.
    func reload() {
        guard let current, let content = content?(current) else { return }
        let next = ShownContent(
            message: content.message, rows: content.rows.map { $0.map(\.shown) }, footer: content.footer.map(\.shown),
            script: content.script
        )
        guard next != shownContent else { return }
        if let shown = shownContent, shown.message != nil, next.message != nil {
            var sameCells = next
            sameCells.message = shown.message
            // Only the line over the cells changed. A held arrow keeps going under the finger too.
            if sameCells == shown || isHolding {
                shownContent?.message = next.message
                return syncMessage()
            }
        }
        // Drawn once the finger lifts.
        guard !isHolding else { return }
        shownContent = next
        hover(nil)
        for cell in rows.flatMap({ $0 }) + footer { cell.removeFromSuperview() }
        rows = content.rows.map { $0.map { make($0, in: body) } }
        footer = content.footer.map { make($0, in: card) }
        showScript(content.script)
        syncMessage()
        setNeedsLayout()
    }

    private var isHolding: Bool { (rows.flatMap { $0 } + footer).contains { $0.isHeld } }

    /// A line over the cells: why a macro typed nothing, or what to do next. Nil goes back to
    /// the panel's own.
    func show(note: String?) {
        self.note = note
        if let note { UIAccessibility.post(notification: .announcement, argument: note) }
        syncMessage()
        setNeedsLayout()
    }

    var message: String? { messageLabel.isHidden ? nil : messageLabel.text }

    /// The open panel's cells, for tests.
    var cells: [SidekickCell] { (rows.flatMap { $0 } + footer).map(\.cell) }

    private func syncMessage() {
        messageLabel.text = note ?? shownContent?.message
        messageLabel.isHidden = messageLabel.text == nil
    }

    private func showScript(_ script: KeyboardPanel?) {
        guard let script else { return endSession() }
        guard session?.current != script, let made = makeSession?(script) else { return }
        endSession()
        made.view.palette = palette
        card.addSubview(made.view)
        session = made
    }

    /// Ends a script panel's JavaScript context: it lives only while its panel shows.
    func endSession() {
        session?.end()
        session?.view.removeFromSuperview()
        session = nil
    }

    private func make(_ cell: SidekickCell, in parent: UIView) -> CellView {
        let view = CellView(cell: cell)
        view.palette = palette
        if cell.look != .label {
            view.addAction(UIAction { _ in cell.action(false) }, for: cell.onRepeat == nil ? .touchUpInside : .touchDown)
            view.onLetGo = { [weak self] in self?.reload() }
        }
        parent.addSubview(view)
        return view
    }

    // MARK: - The slide

    /// The finger that slid off the Hex key moved, in this view's coordinates.
    func updateDrag(at point: CGPoint) {
        let target = control(at: point)
        guard target !== hovered else { return }
        hover(target)
        if target != nil { onHover?() }
        guard let tab = target as? TabButton, !tab.isOpen else { return }
        let work = DispatchWorkItem { [weak self, weak tab] in
            guard let self, let tab, self.hovered === tab else { return }
            self.open(tab.panel.id)
            self.hover(tab)
        }
        restWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.restDuration, execute: work)
    }

    /// It lifted: picks what's under it. On a tab, on nothing, or too soon to have read the panel,
    /// Sidekick stays open for taps.
    func finishDrag(at point: CGPoint) {
        let target = control(at: point)
        hover(nil)
        if let tab = target as? TabButton { return open(tab.panel.id) }
        if let shownAt, CACurrentMediaTime() - shownAt < Self.readDuration { return }
        switch target {
        case let cell as CellView:
            if cell.cell.waitsForTap {
                show(note: String(localized: "Tap \(cell.cell.title) to run it"))
            } else {
                cell.cell.action(true)
            }
        case let button?: button.sendActions(for: .touchUpInside)
        case nil: break
        }
    }

    private func hover(_ target: UIControl?) {
        restWork?.cancel()
        restWork = nil
        for view in [hovered, target].compactMap({ $0 }) {
            let lit = view === target
            switch view {
            case let tab as TabButton: tab.isHovered = lit
            case let cell as CellView: cell.isHovered = lit
            default: view.isHighlighted = lit
            }
        }
        hovered = target
    }

    /// The tab, cell or script button at a point. The × and the pin only take taps: a slide
    /// passes over them on its way out of the Hex key.
    private func control(at point: CGPoint) -> UIControl? {
        func hits(_ view: UIView) -> Bool { !view.isHidden && view.bounds.contains(convert(point, to: view)) }
        if hits(tabBar) { return tabs.first(where: hits) }
        if let cell = footer.first(where: { hits($0) && $0.canPick }) { return cell }
        if let session { return hits(session.view) ? session.view.button(at: convert(point, to: session.view)) : nil }
        guard hits(body) else { return nil }
        return rows.joined().first { hits($0) && $0.canPick }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A tap beside the card closes it.
        if floating?.isCard == true, let touch = touches.first, !card.frame.contains(touch.location(in: self)) { onClose?() }
    }

    override func accessibilityPerformEscape() -> Bool {
        guard let onClose else { return false }
        onClose()
        return true
    }

    /// VoiceOver goes to the open panel's tab.
    func moveVoiceOver() {
        UIAccessibility.post(notification: .screenChanged, argument: tabs.first { $0.isOpen })
    }

    // MARK: - Look

    private func syncEnds() {
        pinButton.setImage(
            UIImage(
                systemName: isPinned ? "pin.fill" : "pin",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            ), for: .normal
        )
        pinButton.accessibilityLabel = isPinned
            ? String(localized: "Stop keeping Sidekick beside the keys") : String(localized: "Keep Sidekick beside the keys")
        setNeedsLayout()
    }

    private func applyPalette() {
        for button in [closeButton, pinButton] { button.tintColor = palette.textBase }
        messageLabel.textColor = palette.textMuted
        card.layer.shadowColor = palette.popupShadow.cgColor
        for tab in tabs { tab.palette = palette }
        for cell in rows.flatMap({ $0 }) + footer { cell.palette = palette }
        session?.view.palette = palette
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isCard = floating?.isCard == true
        card.frame = floating?.panel ?? bounds
        card.layer.cornerRadius = isCard ? 14 : 0
        card.layer.shadowOpacity = isCard ? 1 : 0
        card.backgroundColor = isCard ? palette.backdrop : .clear
        if isCard { card.layer.shadowPath = UIBezierPath(roundedRect: card.bounds, cornerRadius: 14).cgPath }

        // The tabs: level with the bar's words, so a slide off the Hex key runs along them.
        let side: CGFloat = isCard || isPinned ? 6 : max(4, metrics.side)
        // Shorter over a turned iPhone's keys, which leaves the panel more.
        let barHeight = isCard && card.bounds.height < 220 ? 36 : max(40, metrics.stripHeight)
        let atBottom = floating?.tabsAtBottom == true
        let barY = atBottom ? card.bounds.height - barHeight - 2 : (isCard ? 2 : metrics.stripTop)
        var bar = CGRect(x: side, y: barY, width: max(0, card.bounds.width - 2 * side), height: barHeight)
        let leads = floating?.hexLeads ?? hexLeads
        if let hexFrame, let floating, !floating.isCard {
            // The Hex key keeps its end of the bar.
            let hex = convert(hexFrame, to: card)
            bar = leads
                ? CGRect(x: hex.maxX, y: bar.minY, width: bar.maxX - hex.maxX, height: bar.height)
                : CGRect(x: bar.minX, y: bar.minY, width: hex.minX - bar.minX, height: bar.height)
        }
        closeButton.isHidden = onClose == nil || isCard
        pinButton.isHidden = onPin == nil
        // The × beside the Hex key; the pin at the far end.
        let ends: [(UIButton, Bool)] = [(closeButton, leads), (pinButton, !leads)]
        for (button, atLeading) in ends where !button.isHidden {
            let width = min(isPinned ? 32 : 40, bar.width / 6)
            button.frame = CGRect(x: atLeading ? bar.minX : bar.maxX - width, y: bar.minY, width: width, height: bar.height)
            if atLeading { bar.origin.x += width }
            bar.size.width -= width
        }
        layoutTabs(in: bar, leads: leads)

        let top = atBottom ? 6 : bar.maxY + 4
        let bottom = atBottom ? bar.minY - 4 : card.bounds.height - (isCard ? 6 : max(6, metrics.keysBottom))
        layoutBody(in: CGRect(x: side, y: top, width: max(0, card.bounds.width - 2 * side), height: max(0, bottom - top)))
    }

    private func layoutTabs(in bar: CGRect, leads: Bool) {
        tabBar.frame = bar
        guard !tabs.isEmpty else { return }
        // Past what fits, they keep a finger's width and scroll.
        let width = max(isPinned ? 32 : 38, bar.width / CGFloat(tabs.count))
        let total = width * CGFloat(tabs.count)
        for (index, tab) in tabs.enumerated() {
            let place = leads ? index : tabs.count - 1 - index
            tab.showsName = width >= 46
            tab.frame = CGRect(x: CGFloat(place) * width, y: 0, width: width, height: bar.height)
        }
        if tabBar.contentSize != CGSize(width: total, height: bar.height) {
            tabBar.contentSize = CGSize(width: total, height: bar.height)
            tabBar.contentOffset.x = leads ? 0 : max(0, total - bar.width)
        }
    }

    private func layoutBody(in area: CGRect) {
        var area = area
        if !messageLabel.isHidden {
            let fits = messageLabel.sizeThatFits(CGSize(width: area.width - 16, height: 60))
            let height = min(area.height, ceil(fits.height) + 8)
            messageLabel.frame = CGRect(x: area.minX + 8, y: area.minY, width: area.width - 16, height: height)
            area.origin.y += height
            area.size.height -= height
        }
        let count = rows.count + (footer.isEmpty ? 0 : 1)
        let fill = (area.height - CGFloat(max(0, count - 1)) * Self.gap) / CGFloat(max(1, count))
        let height = min(max(fill, Self.rowHeights.lowerBound), Self.rowHeights.upperBound)
        if !footer.isEmpty {
            // Under the rows where they fit, and at the bottom where they scroll.
            let y = min(area.maxY - height, area.minY + CGFloat(rows.count) * (height + Self.gap))
            place(footer, in: CGRect(x: area.minX, y: y, width: area.width, height: height))
            area.size.height = max(0, y - Self.gap - area.minY)
        }
        body.frame = area
        body.isHidden = rows.isEmpty
        for (index, row) in rows.enumerated() {
            place(row, in: CGRect(x: 0, y: CGFloat(index) * (height + Self.gap), width: area.width, height: height))
        }
        body.contentSize = CGSize(width: area.width, height: max(0, CGFloat(rows.count) * (height + Self.gap) - Self.gap))
        body.alwaysBounceVertical = body.contentSize.height > area.height + 0.5
        session?.view.frame = area
    }

    private func place(_ row: [CellView], in frame: CGRect) {
        let total = row.map(\.cell.weight).reduce(0, +)
        let room = frame.width - CGFloat(max(0, row.count - 1)) * Self.gap
        var x = frame.minX
        for cell in row {
            let width = room * cell.cell.weight / max(0.1, total)
            cell.frame = CGRect(x: x, y: frame.minY, width: width, height: frame.height)
            x += width + Self.gap
        }
    }

    // MARK: - Parts

    /// Lets a drag that starts on a cell scroll the panel, as a table does.
    private final class CellScrollView: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    private final class TabButton: UIControl {
        let panel: SidekickPanel
        private let pill = UIView()
        private let icon = UIImageView()
        private let name = UILabel()
        var isOpen = false { didSet { if isOpen != oldValue { refresh() } } }
        var isHovered = false { didSet { if isHovered != oldValue { refresh() } } }
        var showsName = true { didSet { if showsName != oldValue { setNeedsLayout() } } }
        var palette = FullKeyboardPalette(isDark: false) { didSet { refresh() } }

        init(panel: SidekickPanel) {
            self.panel = panel
            super.init(frame: .zero)
            pill.layer.cornerRadius = 9
            pill.layer.cornerCurve = .continuous
            icon.image = UIImage(systemName: panel.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular))
            icon.contentMode = .center
            name.text = panel.name
            name.font = .systemFont(ofSize: 10)
            name.textAlignment = .center
            name.adjustsFontSizeToFitWidth = true
            name.minimumScaleFactor = 0.85
            for view in [pill, icon, name] as [UIView] {
                view.isUserInteractionEnabled = false
                addSubview(view)
            }
            isAccessibilityElement = true
            accessibilityLabel = panel.name
            refresh()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { refresh() } } }

        private func refresh() {
            pill.backgroundColor = isHovered ? palette.actionFill : isOpen ? palette.keyFill : isHighlighted ? palette.chipFill : .clear
            let ink = isHovered ? .white : isOpen ? palette.keyText : palette.textMuted
            icon.tintColor = ink
            name.textColor = ink
            accessibilityTraits = isOpen ? [.button, .selected] : .button
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let height = min(40, bounds.height)
            pill.frame = CGRect(x: 1.5, y: bounds.midY - height / 2, width: bounds.width - 3, height: height)
            name.isHidden = !showsName
            icon.frame = CGRect(x: 0, y: pill.frame.minY + (showsName ? 4 : 0), width: bounds.width, height: showsName ? 20 : height)
            name.frame = CGRect(x: 3, y: pill.frame.minY + 24, width: bounds.width - 6, height: 13)
        }
    }

    private final class CellView: UIControl {
        let cell: SidekickCell
        private let label = UILabel()
        private let icon = UIImageView()
        var isHovered = false { didSet { if isHovered != oldValue { refresh() } } }
        var palette = FullKeyboardPalette(isDark: false) { didSet { refresh() } }
        /// A finger is on a cell that repeats.
        private(set) var isHeld = false
        var onLetGo: (() -> Void)?
        private var repeats: Timer?
        private static let repeatDelay: TimeInterval = 0.4
        var canPick: Bool { cell.look != .label && cell.enabled }

        init(cell: SidekickCell) {
            self.cell = cell
            super.init(frame: .zero)
            layer.cornerRadius = 9
            layer.cornerCurve = .continuous
            isEnabled = canPick
            let size: CGFloat = switch cell.look { case .label: 12.5; case .tool: 11.5; default: 15 }
            label.text = cell.title
            label.font = .systemFont(ofSize: size, weight: cell.selected ? .semibold : .regular)
            label.textAlignment = cell.leading || cell.look == .label ? .natural : .center
            label.lineBreakMode = .byTruncatingTail
            label.adjustsFontSizeToFitWidth = !cell.leading
            label.minimumScaleFactor = 0.75
            icon.contentMode = .center
            icon.image = cell.symbol.flatMap {
                UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: cell.look == .tool || cell.look == .glyph ? 17 : 13, weight: .regular))
            }
            for view in [label, icon] as [UIView] {
                view.isUserInteractionEnabled = false
                addSubview(view)
            }
            isAccessibilityElement = !cell.title.isEmpty
            accessibilityLabel = cell.spoken ?? cell.title
            accessibilityHint = cell.hint
            accessibilityTraits = cell.look == .label ? .staticText : .button
            if cell.selected { accessibilityTraits.insert(.selected) }
            if !cell.enabled { accessibilityTraits.insert(.notEnabled) }
            if let onHold = cell.onHold {
                addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
                accessibilityCustomActions = [
                    UIAccessibilityCustomAction(name: cell.holdName ?? cell.title) { _ in
                        onHold()
                        return true
                    },
                ]
            }
            refresh()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
            if recognizer.state == .began { cell.onHold?() }
        }

        override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { refresh() } } }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            if let every = cell.onRepeat?.every {
                isHeld = true
                let timer = Timer(fire: Date(timeIntervalSinceNow: Self.repeatDelay), interval: every, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, self.isTouchInside else { return }
                        self.cell.onRepeat?.action()
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                repeats = timer
            }
            return super.beginTracking(touch, with: event)
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            super.endTracking(touch, with: event)
            letGo()
        }

        override func cancelTracking(with event: UIEvent?) {
            super.cancelTracking(with: event)
            letGo()
        }

        /// Gone with its panel, it stops too.
        override func willMove(toWindow window: UIWindow?) {
            super.willMove(toWindow: window)
            if window == nil { letGo() }
        }

        private func letGo() {
            guard isHeld else { return }
            isHeld = false
            repeats?.invalidate()
            repeats = nil
            // After UIKit is done with this touch: the panel may draw its cells again.
            DispatchQueue.main.async { [weak self] in self?.onLetGo?() }
        }

        private func refresh() {
            let onKey = cell.look == .key || cell.look == .glyph
            let fill: UIColor = switch cell.look {
            case .label: .clear
            case .key, .glyph: isHighlighted || cell.selected ? palette.keyPressedFill : palette.keyFill
            default: isHighlighted || cell.selected ? palette.systemPressedFill : palette.functionFill
            }
            backgroundColor = isHovered ? palette.actionFill : fill
            let ink: UIColor = switch cell.look {
            case .label: palette.textMuted
            case .danger: UIColor(HexTheme.danger)
            default: onKey ? palette.keyText : palette.textBase
            }
            label.textColor = isHovered ? .white : ink
            icon.tintColor = isHovered ? .white : (cell.look == .glyph ? palette.keyText : onKey ? palette.keyTextMuted : cell.look == .tool ? palette.textBase : palette.textMuted)
            for view in [label, icon] as [UIView] { view.alpha = cell.enabled ? 1 : 0.35 }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let inset: CGFloat = cell.look == .label ? 4 : cell.leading ? 11 : 5
            if cell.look == .tool || cell.look == .glyph {
                let both = cell.look == .tool && bounds.height >= 40
                label.isHidden = !both
                icon.frame = CGRect(x: 0, y: both ? bounds.midY - 18 : 0, width: bounds.width, height: both ? 20 : bounds.height)
                label.frame = CGRect(x: 3, y: bounds.midY + 3, width: bounds.width - 6, height: 15)
                return
            }
            // A clip runs onto a second line where there's room for one.
            label.numberOfLines = cell.leading && bounds.height >= 44 ? 2 : 1
            var area = bounds.insetBy(dx: inset, dy: 0)
            if icon.image != nil {
                if !cell.leading {
                    // The symbol and its word sit together in the middle.
                    let width = min(area.width, ceil(label.intrinsicContentSize.width) + 25)
                    area = CGRect(x: bounds.midX - width / 2, y: 0, width: width, height: bounds.height)
                }
                icon.frame = CGRect(x: area.minX, y: 0, width: 18, height: bounds.height)
                area.origin.x += 25
                area.size.width -= 25
            }
            label.frame = area
        }
    }
}
