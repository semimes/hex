import UIKit

/// Settings › Labs › Clipboard search and groups: the clipboard panel's search, the way emoji
/// search works (`FullKeyboardView+Emoji.swift`). The panel steps aside for the keys, which type
/// into "Search clips" where the bar was (`EmojiRoutedTarget.query`), and the clips that match
/// show in a row above it. A tap pastes one; Return, or the field's ✕, goes back to the panel.
@MainActor
extension FullKeyboardView {
    var isSearchingClips: Bool { clipboardResults != nil }

    /// The groups the panel shows, or nil while the lab is off.
    var clipboardGroups: [String]? {
        let settings = clipboardStore.settings
        return settings.searchAndGroups ? settings.groups : nil
    }

    func beginClipboardSearch() {
        guard let panel = clipboardPanel, !routedTarget.isSearching, clipboardGroups != nil else { return }
        typingLog?.ui("clipboard_search")
        // Nothing of what you search is logged, as with emoji search.
        suspendedTypingLog = engine.typingLog
        engine.typingLog = nil
        routedTarget.query = ""
        panel.isHidden = true

        let field = EmojiSearchField()
        field.placeholder = String(localized: "Search clips")
        field.palette = palette
        field.onClose = { [weak self] in self?.endClipboardSearch() }
        addSubview(field)
        emojiSearchField = field
        let results = ClipboardSearchResultsView()
        results.palette = palette
        results.onPick = { [weak self] entry in self?.insertFromClipboardHistory(entry.text, clean: false) }
        addSubview(results)
        clipboardResults = results

        plane.isHidden = false
        globeButton.isHidden = false
        emojiSearchLift = engine.layout.metrics.stripHeight
        onPreferredHeightChange?()
        engine.configureForField()
        refreshReturnKey()
        refreshClipboardSearch()
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// Typing changed the query: the row shows what matches, the newest clips while it's empty.
    func refreshClipboardSearch() {
        guard let results = clipboardResults, let query = routedTarget.query else { return }
        emojiSearchField?.query = query
        let blank = query.trimmingCharacters(in: .whitespaces).isEmpty
        results.entries = blank ? Array(clipboardStore.filtered(.all).prefix(30)) : clipboardStore.search(query)
    }

    /// Back to the panel, unless `closingPanel`, when the panel goes too.
    func endClipboardSearch(closingPanel: Bool = false) {
        guard isSearchingClips else { return }
        routedTarget.query = nil
        plane.cancelAllTouches()
        engine.typingLog = suspendedTypingLog
        suspendedTypingLog = nil
        emojiSearchField?.removeFromSuperview()
        emojiSearchField = nil
        clipboardResults?.removeFromSuperview()
        clipboardResults = nil
        emojiSearchLift = 0
        onPreferredHeightChange?()
        engine.configureForField()
        refreshReturnKey()
        if !closingPanel, let panel = clipboardPanel {
            plane.isHidden = true
            globeButton.isHidden = true
            panel.isHidden = false
            refreshClipboardPanelIfOpen()
        }
        setNeedsLayout()
    }

    /// The search's field where the bar's words are, and its row in the room above.
    func layoutClipboardSearch(lift: CGFloat) {
        guard let results = clipboardResults else { return }
        let m = engine.layout.metrics
        let inset = engine.layout.horizontalInset
        let band = m.stripLineBand
        emojiSearchField?.frame = CGRect(x: inset, y: m.stripTop + lift + band.top, width: bounds.width - 2 * inset, height: band.height)
        results.frame = CGRect(x: inset + m.side, y: 0, width: bounds.width - 2 * (inset + m.side), height: lift)
    }
}

/// The clips that match a search, in one row of chips, the most likely first.
@MainActor
final class ClipboardSearchResultsView: UIView {
    var palette = FullKeyboardPalette(isDark: false) { didSet { if palette != oldValue { rebuild() } } }
    var entries: [ClipboardEntry] = [] { didSet { if entries != oldValue { rebuild() } } }
    var onPick: ((ClipboardEntry) -> Void)?

    private let scroll = UIScrollView()
    private let emptyLabel = UILabel()
    private var chips: [UIButton] = []
    private static let widest: CGFloat = 220

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Clear to the eye, but every point captures touches in a keyboard extension.
        backgroundColor = .keyboardTouchFill
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.delaysContentTouches = false
        addSubview(scroll)
        emptyLabel.text = String(localized: "No clips match")
        emptyLabel.font = .systemFont(ofSize: 13)
        addSubview(emptyLabel)
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private func rebuild() {
        for chip in chips { chip.removeFromSuperview() }
        chips = entries.map { entry in
            var config = UIButton.Configuration.plain()
            // One line of the clip, its line breaks as spaces.
            config.title = entry.text.split(whereSeparator: \.isNewline).joined(separator: " ")
            config.titleLineBreakMode = .byTruncatingTail
            config.baseForegroundColor = palette.keyText
            config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
                var out = attrs
                out.font = .systemFont(ofSize: 14)
                return out
            }
            if entry.pinned {
                config.image = UIImage(systemName: "pin.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold))
                config.imagePadding = 4
                config.imageColorTransformer = UIConfigurationColorTransformer { [palette] _ in palette.warmCore }
            }
            let chip = UIButton(configuration: config)
            chip.backgroundColor = palette.keyFill
            chip.layer.cornerCurve = .continuous
            chip.accessibilityHint = String(localized: "Tap to paste")
            chip.addAction(UIAction { [weak self] _ in self?.onPick?(entry) }, for: .touchUpInside)
            scroll.addSubview(chip)
            return chip
        }
        emptyLabel.textColor = palette.textMuted
        emptyLabel.isHidden = !entries.isEmpty
        scroll.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        let height = min(34, max(0, bounds.height - 10))
        var x: CGFloat = 0
        for chip in chips {
            let width = min(Self.widest, ceil(chip.sizeThatFits(CGSize(width: Self.widest, height: height)).width))
            chip.frame = CGRect(x: x, y: (bounds.height - height) / 2, width: width, height: height)
            chip.layer.cornerRadius = 9
            x += width + 6
        }
        scroll.contentSize = CGSize(width: max(0, x - 6), height: bounds.height)
        emptyLabel.frame = bounds.insetBy(dx: 4, dy: 0)
    }
}
