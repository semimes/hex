import SwiftUI

/// Hex's content column widths: an iPhone's, and a wide window's (the Duo unfolded, an iPad).
enum HexLayout {
    /// An iPhone's column.
    static let compactColumn: CGFloat = 500
    /// A wide window's: the settings pages and onboarding.
    static let wideColumn: CGFloat = 680

    /// The column a screen's content sits in: 500 pt on an iPhone, 680 in a wide window.
    static func column(for sizeClass: UserInterfaceSizeClass?) -> CGFloat {
        sizeClass == .regular ? wideColumn : compactColumn
    }

    /// The practice step's column: in a wide window its field matches the keyboard under it, so
    /// it takes the whole safe area; an iPhone keeps its 500 pt.
    static func practiceColumn(for sizeClass: UserInterfaceSizeClass?) -> CGFloat? {
        sizeClass == .regular ? nil : compactColumn
    }
}

/// A settings page: a short scrolling column of cards under an inline title.
struct SettingsPageScaffold<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.settingsSearchTarget) private var searchTarget
    let title: LocalizedStringKey
    /// The `id` of a row to start at instead of the top.
    var startsAt: String?
    @ViewBuilder var content: Content
    @State private var openedAtSearchTarget = false

    /// A wide window's bar draws its inline title at the window's edge: the page's title goes in
    /// the column then, lined up with the cards.
    private var wideWindow: Bool { sizeClass == .regular }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if wideWindow {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(HexTheme.textBase)
                    }
                    content
                }
                .frame(maxWidth: HexLayout.column(for: sizeClass))
                .padding(.horizontal, HexTheme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                if let startsAt {
                    DispatchQueue.main.async { proxy.scrollTo(startsAt, anchor: .top) }
                } else if let searchTarget, !openedAtSearchTarget {
                    openedAtSearchTarget = true
                    DispatchQueue.main.async {
                        proxy.scrollTo(SettingsSearch.anchor(searchTarget), anchor: .center)
                    }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .defaultScrollAnchor(SettingsSnapshotFixture.scrollsToEnd ? .bottom : .top)
        .background(HexTheme.bgDeep.ignoresSafeArea())
        .navigationTitle(wideWindow ? Text("") : Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(HexTheme.bgDeep, for: .navigationBar)
    }
}

/// Rows on `bgBase` with the theme's corner radius.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            HexTheme.bgBase,
            in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
        )
    }
}

/// A small label above a card, such as Privacy's "Advanced".
struct SettingsSectionHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(HexTheme.textMuted)
            .padding(.leading, 16)
            .padding(.top, 12)
    }
}

struct SettingsDivider: View {
    var leading: CGFloat = 16

    var body: some View {
        Rectangle()
            .fill(HexTheme.borderWeak)
            .frame(height: 0.5)
            .padding(.leading, leading)
    }
}

/// A row's title, and its one-line description when it has one.
struct SettingsRowLabel: View {
    let title: String
    var detail: String?
    var overrideReason: String?
    /// Whether Settings search opens the page at this row (`settingsSearchTarget`).
    var isSearchTarget = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body)
                .foregroundStyle(overrideReason == nil ? HexTheme.textBase : HexTheme.textMuted)
                .settingsRowTitle()
                .settingsSearchTarget(isSearchTarget ? title : nil)
            if let detail = overrideReason ?? detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .settingsRowDetail()
            }
        }
    }
}

/// A switch with its one-line description.
struct SettingsToggleRow: View {
    let title: String
    var detail: String?
    var overrideReason: String?
    var allowsTurningOffWhenOverridden = false
    @Binding var isOn: Bool
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowLabel(title: title, detail: detail, overrideReason: overrideReason)
        }
        .disabled(overrideReason != nil && !(allowsTurningOffWhenOverridden && isOn))
        .tint(overrideReason == nil ? HexTheme.success : HexTheme.textMuted)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
    }
}

/// A row that opens something: a page (chevron) or another app (arrow).
struct SettingsLinkLabel: View {
    let title: String
    var icon: String?
    var trailingIcon = "chevron.right"
    /// A line under the title, as Home says what each page holds.
    var detail: String?
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(width: iconWidth)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: trailingIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}

/// A menu's current value with the up-down chevron.
struct SettingsMenuValue: View {
    let value: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 5) {
            Text(value)
                .font(.body)
                .foregroundStyle(HexTheme.textMuted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

extension DynamicTypeSize {
    /// From this text size up, settings rows put their segmented choice under the label and
    /// `SettingsSegments` fills the row's width.
    static var settingsSegmentsStack: DynamicTypeSize { .xxLarge }
}

extension EnvironmentValues {
    /// Inside a `SettingsAdaptiveRow` laid out side by side: the label's title keeps to one
    /// line, and only the title counts toward whether the row fits.
    @Entry var settingsRowSideBySide = false
    /// Inside a stacked `SettingsAdaptiveRow`: `SettingsSegments` fills the row's width.
    @Entry var settingsSegmentsFill = false
}

extension View {
    /// A settings row label's title: on one line while its row is side by side, so a title
    /// that would wrap beside the control stacks the row instead.
    func settingsRowTitle() -> some View {
        modifier(SettingsRowTitle())
    }

    /// A settings row label's description: it wraps beside the control without deciding
    /// whether the row fits.
    func settingsRowDetail() -> some View {
        modifier(SettingsRowDetail())
    }
}

private struct SettingsRowTitle: ViewModifier {
    @Environment(\.settingsRowSideBySide) private var sideBySide

    func body(content: Content) -> some View {
        if sideBySide {
            content
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        } else {
            content
        }
    }
}

private struct SettingsRowDetail: ViewModifier {
    @Environment(\.settingsRowSideBySide) private var sideBySide

    func body(content: Content) -> some View {
        if sideBySide {
            NoIdealWidth { content }
        } else {
            content
        }
    }
}

/// Lays its content out in the width it's given, but asks for none when asked for its ideal
/// width, as `ViewThatFits` does.
private struct NoIdealWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        guard proposal.width != nil else {
            return CGSize(width: 0, height: content.sizeThatFits(proposal).height)
        }
        return content.sizeThatFits(proposal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A row's label beside its control while the label's title fits on one line there,
/// otherwise (and always from `stacksFrom` up) the label above the control so neither is
/// squeezed.
struct SettingsAdaptiveRow<Label: View, Control: View>: View {
    var stacksFrom: DynamicTypeSize = .settingsSegmentsStack
    @ViewBuilder var label: Label
    @ViewBuilder var control: Control
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize >= stacksFrom {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    label
                    Spacer(minLength: 8)
                    control
                }
                .environment(\.settingsRowSideBySide, true)
                stacked
            }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 8) {
            label
            control
                .environment(\.settingsSegmentsFill, true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SettingsAdaptiveRow where Label == SettingsRowLabel {
    init(title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.init(label: { SettingsRowLabel(title: title, detail: detail) }, control: control)
    }
}

/// A small segmented control in the settings rows' style. Under a stacked row's label, and
/// from `.settingsSegmentsStack` up, it fills the width with equal segments, or, where a label
/// wouldn't fit on one line beside the others, puts the segments one under another.
struct SettingsSegments<Item: Hashable>: View {
    let items: [Item]
    let selected: Item
    let label: KeyPath<Item, String>
    var disabledItems: Set<Item> = []
    let onSelect: (Item) -> Void
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .subheadline) private var segmentHeight: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.settingsSegmentsFill) private var fillsRow

    var body: some View {
        Group {
            if fillsRow || dynamicTypeSize >= .settingsSegmentsStack {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) { segments(fill: true, wraps: false) }
                    VStack(spacing: 2) { segments(fill: true, wraps: true) }
                }
            } else {
                HStack(spacing: 2) { segments(fill: false, wraps: false) }
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(
            Color.white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
    }

    private func segments(fill: Bool, wraps: Bool) -> some View {
        ForEach(items, id: \.self) { item in
            let isSelected = item == selected
            let isDisabled = !isEnabled || disabledItems.contains(item)
            Button {
                onSelect(item)
            } label: {
                Text(item[keyPath: label])
                    .font(.subheadline.weight(.medium))
                    .lineLimit(wraps ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: !wraps, vertical: wraps)
                    .foregroundStyle(isSelected ? HexTheme.textBase : HexTheme.textMuted)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: fill ? .infinity : nil, minHeight: segmentHeight)
                    .background(
                        isSelected ? Color.white.opacity(0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(isDisabled ? 0.45 : 1)
            .disabled(isDisabled)
        }
    }
}

/// Simulator scenes for the home screen and its pages (`--snap-state <name>`):
///
/// - `settings-home`: home, everything ready. `setup`: home, keyboard added but Full Access
///   not confirmed yet. `setup-sheet`: the same, with the setup sheet open;
///   `setup-sheet-microphone`: the sheet before iOS has asked for the microphone.
///   A scene with `-noaccess` (`setup-sheet-noaccess`, `settings-keyboard-noaccess`) has the
///   keyboard report Full Access off.
/// - `settings-<page>` opens a page (`dictation`, `keyboard`, `privacy`, `experiments`) with
///   every switch at its default; `-on` turns the switches on, `-end` starts scrolled to the end.
///   `settings-keyboard-languages[-on]` opens Keyboard › Languages.
///   `settings-keyboard-keys[-compact|-roomy][-turned]` opens Keyboard › Key size at that preset
///   (Balanced without one), its preview turned with `-turned`.
///   `settings-experiments-themes[-edit][-light]` opens Labs › Key colors › Theme with two
///   made themes (`-edit`: the first in the builder).
///   `settings-privacy-confirm` opens Record typing logs' consent dialog.
///
/// `KeyboardSetupMonitor.refresh` and `DictationController` supply the matching state.
/// A layout and three profiles for the layout and profile scenes: English QWERTY with a top row
/// of symbols, € on a held e, and a starred A key, in use; Everyday, Work and Romanian.
enum LayoutEditorFixture {
    static let layoutID = UUID(uuidString: "6E0D3F7A-21C4-4F0B-9B57-2A6C1B9E0D11")!
    /// The layout's page of its own, Code, which a key after M opens.
    static let pageLayer = KeyboardLayer.custom(UUID(uuidString: "6E0D3F7A-21C4-4F0B-9B57-2A6C1B9E0D12")!)

    @MainActor
    static func seed() {
        #if DEBUG
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty, name: "My QWERTY")
        layout.id = layoutID
        layout.pages[0].topRow = ["!", "?", "@", "#", "&", "(", ")", "-", "'", "\""].map { .init(output: $0) }
        if var rows = layout.pages[0].rows, let e = rows[0].firstIndex(where: { $0.output == "e" }) {
            rows[0][e].alternates = ["€", "é", "è", "ə"]
            rows[2].append(.init(output: "{}", label: "{}", action: .page(pageLayer)))
            layout.pages[0].rows = rows
        }
        layout.pages.append(.init(id: pageLayer, name: "Code", rows: [
            ["{", "}", "[", "]", "(", ")", "<", ">", "=", ";"].map { .init(output: $0) },
            ["func", "let", "var", "if", "else", "return"].map { .init(output: $0) },
            [
                .init(output: "=>"), .init(output: "->"), .init(output: "//"),
                .init(output: "date", label: "Date", action: .macro(KeyboardMacro.starters[0].id)),
                .init(output: "ABC", action: .page(.letters)),
            ],
        ]))
        let store = CustomLayoutStore()
        store.layouts.forEach { store.delete(id: $0.id) }
        store.save(layout)
        LanguageSettings().keyboardLanguages = [.english, .romanian]
        FullKeyboardSettings().customLayouts = true
        FullKeyboardSettings().keyboardProfiles = true
        FullKeyboardSettings().macros = true
        LanguageSettings().setCustomLayout(layout)
        // Three setups that look different: Everyday on My QWERTY, Work on the built-in QWERTZ
        // with the number row, Romanian first with English.
        let profiles = KeyboardProfileStore()
        profiles.profiles.forEach { profiles.delete(id: $0.id) }
        func id(_ index: Int) -> UUID { UUID(uuidString: "6E0D3F7A-21C4-4F0B-9B57-2A6C1B9E0D2\(index)")! }
        let everyday = profiles.capture(name: "Everyday", id: id(0))
        profiles.save(everyday)
        LanguageSettings().setLetterLayout(.qwertz, for: .english)
        FullKeyboardSettings().numberRow = true
        profiles.save(profiles.capture(name: "Work", id: id(1)))
        FullKeyboardSettings().numberRow = false
        LanguageSettings().setCustomLayout(layout)
        LanguageSettings().keyboardLanguages = [.romanian, .english]
        profiles.save(profiles.capture(name: "Romanian", id: id(2)))
        profiles.apply(everyday)
        #endif
    }
}

enum SettingsSnapshotFixture {
    static let scene: String? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "--snap-state"), idx + 1 < args.count else { return nil }
        let value = args[idx + 1]
        return value.hasPrefix("settings-") || value.hasPrefix("setup-sheet") ? value : nil
        #else
        return nil
        #endif
    }()

    static var initialPath: [SettingsPage] {
        guard let scene else { return [] }
        let name = scene.dropFirst("settings-".count).split(separator: "-").first.map(String.init)
        return name.flatMap(SettingsPage.init(rawValue:)).map { [$0] } ?? []
    }

    static var showsSetupSheet: Bool {
        scene?.hasPrefix("setup-sheet") == true
    }

    /// `settings-privacy-confirm`: Record typing logs' consent dialog, open.
    static var confirmsTypingLogs: Bool {
        scene?.hasSuffix("-confirm") == true
    }

    /// `settings-statistics-on-stats` (or `settings-experiments-on-stats`, in Labs): Typing statistics, on, with two weeks of counts.
    static var opensAtTypingStats: Bool {
        scene?.hasSuffix("-on-stats") == true
    }

    /// `settings-profiles-on-rules[-edit]` (or `settings-experiments-on-rules…`, in Labs): Adaptive rules, on, with two rules.
    static var opensAtAdaptiveRules: Bool {
        scene?.contains("-on-rules") == true
    }

    /// `settings-sidekick-on-panels[-edit]`: Sidekick's page, its panels the starters.
    static var opensAtPanels: Bool {
        scene?.hasPrefix("settings-sidekick-on-panels") == true
    }

    /// `settings-sidekick-on-clipboard`: Sidekick's page at Clipboard history.
    static var opensAtClipboardHistory: Bool {
        scene == "settings-sidekick-on-clipboard"
    }

    /// `settings-typing-on-words`: Typing and gestures › Learned words, open, with a few words.
    static var opensLearnedWords: Bool { scene == "settings-typing-on-words" }

    /// `settings-typing-on-shortcuts`: Typing and gestures › Shortcuts, open, with an address.
    static var opensTypedShortcuts: Bool { scene == "settings-typing-on-shortcuts" }

    static var scrollsToEnd: Bool {
        scene?.hasSuffix("-end") == true
    }

    /// `settings-experiments-on`: Adaptive touch partway through learning, as a keyboard with
    /// Full Access reports it.
    static var adaptiveTouchStatus: AdaptiveTouchStatus? {
        guard let scene, scene.hasPrefix("settings-experiments") || scene.hasPrefix("settings-typing") else { return nil }
        return scene.contains("-on") ? .learning(taps: 240) : nil
    }

    /// `settings-languages-open[-on]`: Keyboard languages › Languages, open (Automatic, or with
    /// `-on` English on QWERTZ, Français and Русский with Switch dictation too).
    static var opensKeyboardLanguages: Bool {
        scene?.hasPrefix("settings-languages-open") == true
    }

    /// `settings-keyboard-layouts`, `-layout-editor` and `-layout-key`: Keys and layout › Layouts
    /// open; `settings-profiles-open`: Profiles and rules › Profiles open. On a seeded layout and
    /// three profiles (`LayoutEditorFixture`).
    static var opensKeyboardLayouts: String? {
        guard let scene else { return nil }
        if scene == "settings-profiles-open" { return "profiles" }
        guard scene.hasPrefix("settings-keyboard-layout") else { return nil }
        return String(scene.dropFirst("settings-keyboard-".count))
    }

    /// Example counts for the stats scene: two weeks with a day off two days ago, so a 2-day streak.
    static func sampleTypingStats(now: Date = Date()) -> [String: TypingStatsDay] {
        let calendar = Calendar.current
        let words = [412, 268, 0, 530, 377, 145, 689, 298, 455, 230, 602, 341, 518, 487, 214]
        var days: [String: TypingStatsDay] = [:]
        for (offset, count) in words.enumerated() where count > 0 {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            days[TypingStats.key(for: date, calendar: calendar)] = TypingStatsDay(
                words: count, keys: count * 6, seconds: Double(count) / Double(34 + offset % 9) * 60
            )
        }
        return days
    }

    /// `settings-look-keys…`: Look › Key size, open.
    static var opensKeySize: Bool {
        scene?.hasPrefix("settings-look-keys") == true
    }

    /// `settings-look-themes[-edit][-light]`: Look › Key colors › Theme, open on a
    /// made theme in use (`-edit`: in the builder), its preview on dark glass (light with `-light`).
    static var opensKeyboardThemes: Bool {
        scene?.hasPrefix("settings-look-themes") == true
    }

    static var opensThemeEditor: Bool {
        opensKeyboardThemes && scene?.contains("-edit") == true
    }

    /// Writes the page's switches to the App Group so every run renders the same.
    @MainActor
    static func applyDefaults() {
        #if DEBUG
        guard let scene, scene.hasPrefix("settings-") else { return }
        let on = scene.contains("-on")
        let keyboard = FullKeyboardSettings()
        keyboard.isEnabled = on || opensKeyboardLanguages || opensKeySize || opensKeyboardLayouts != nil
        keyboard.keySizeLab = on || opensKeySize
        keyboard.keySize = !opensKeySize ? .standard
            : scene.contains("-roomy") ? KeyboardKeySize.Preset.roomy.size
            : scene.contains("-compact") ? KeyboardKeySize.Preset.compact.size : .standard
        keyboard.autoCapitalization = true
        // `--hex-key left` renders the page with the Hex key on the left.
        let args = ProcessInfo.processInfo.arguments
        keyboard.hexKeyOnLeft = args.firstIndex(of: FullKeyboardSettings.hexKeyLaunchArgument)
            .flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } == "left"
        // Key size's preview shows the keyboard as it comes: number row and Gboard layout on.
        keyboard.numberRow = on || opensKeySize
        keyboard.gboardLayout = on || opensKeySize
        keyboard.compactKeyboard = scene == "settings-keyboard-compact-on"
        // `settings-keyboard-placement-on`: both labs on and the split keyboard chosen;
        // `settings-keyboard-placement-onehanded`: both labs on and one-handed chosen.
        let placement = scene.hasPrefix("settings-keyboard-placement")
        KeyboardPlacementSettings().oneHandedLab = placement
        KeyboardPlacementSettings().splitLab = placement
        KeyboardPlacementSettings().oneHandedOn = scene == "settings-keyboard-placement-onehanded"
        KeyboardPlacementSettings().splitOn = scene == "settings-keyboard-placement-on"
        keyboard.spaceSwipeSwitchesLanguage = false
        keyboard.autocorrect = true
        keyboard.spatialAutocorrect = true
        keyboard.germanSpatialAutocorrect = on
        keyboard.koreanKeyboard = on
        keyboard.dvorakPunctuation = on
        keyboard.commaPeriodKeys = on
        keyboard.noCommaKey = on
        keyboard.liveWords = on
        keyboard.editsLearnedWords = on
        keyboard.typedShortcuts = on
        SidekickSettings().isEnabled = on
        SidekickSettings().hidden = []
        keyboard.deleteSlider = on
        keyboard.holdSpaceDictates = on
        keyboard.quickAccents = on
        keyboard.periodPunctuation = on
        keyboard.emojiShortcodes = on
        keyboard.emojiLettersUnderEmojiKey = on
        keyboard.keyboardThemesEnabled = opensKeyboardThemes
        keyboard.keyboardTheme = .automatic
        KeyboardThemeLibrary().themes = []
        if opensKeyboardThemes {
            let lagoon = KeyboardThemeDocument(
                name: "Lagoon", keys: RGB(0x1F5F6B), returnKey: RGB(0xF59E0B), labels: .light, material: .gloss
            )
            KeyboardThemeLibrary().themes = [
                lagoon,
                KeyboardThemeDocument(name: "Frost", keys: RGB(0x3B4A6B), returnKey: RGB(0x60A5FA), material: .glass),
            ]
            keyboard.keyboardTheme = .custom(lagoon.id)
        }
        keyboard.suggestSwearWords = on
        keyboard.keyPopups = true
        keyboard.animateSuggestions = true
        keyboard.haptics = true
        keyboard.emojiKey = true
        keyboard.emojiSuggestions = true
        keyboard.swipeTyping = true
        keyboard.swipeMoreLanguages = on
        let emojiUsage = EmojiUsageStore()
        emojiUsage.clear()
        if on {
            emojiUsage.record("🎉")
        }
        LanguageSettings().keyboardLanguages = on ? [.english, .french, .russian] : []
        LanguageSettings().setLetterLayout(on ? .qwertz : .qwerty, for: .english)
        LanguageSettings().setLetterLayout(.azerty, for: .french)
        LanguageSettings().currentKeyboardLanguage = nil
        LanguageSettings().dictationFollowsKeyboard = on
        CleanupTaggerSettings().isEnabled = on
        AppleIntelligenceCleanupSettings().isEnabled = false
        CustomVocabularySettings().isEnabled = on
        CustomVocabularySettings().terms = on ? ["OpenCode", "SwiftUI", "TestFlight"] : []
        DictationTranslationSettings().isEnabled = on
        LiveDictationSettings().showsPreview = true
        LiveDictationSettings().typesIntoField = on
        DictationTranslationSettings().targetLanguage = "ja"
        TypingJournalSettings().isEnabled = on
        TypingJournalSettings().learnsPerLanguage = on
        if opensLearnedWords {
            let words = LearnedWordsStore(language: KeyboardLanguage.english.rawValue)
            for word in ["McKenna", "moonquill", "OpenCode", "zephyr"] { words.add(word) }
            words.remove("teh", in: [KeyboardLanguage.english.rawValue])
        }
        if opensTypedShortcuts {
            KeyboardMacroStore().macros = KeyboardMacro.starters
                + [KeyboardMacro(name: "Address", text: "12 Main Street, Springfield", shortcut: "adr")]
        }
        TypingLogSettings().isEnabled = on
        HinglishSettings().isEnabled = on
        GreeklishSettings().isEnabled = on
        TwoLanguageDictationSettings().isEnabled = on
        OwnSpeechModelsSettings().isEnabled = true
        SettingsSearch.isEnabled = true
        CohereNanoSettings().isEnabled = false
        MultilingualParakeetSettings().model = .ultra
        EnglishModel.pick(.v2)
        SpeechModelDownloadNetwork.shared.setPaused(false)
        ShowWhatGoesInSettings().isEnabled = on
        ParakeetLiveWordsSettings().isEnabled = on
        VoiceIsolationSettings().isEnabled = on
        MeetingSettings().isEnabled = on
        AdaptiveTouchSettings().isEnabled = on
        keyboard.adaptiveTouchHitTest = on
        keyboard.smartContextAutocorrect = on
        keyboard.trackpadHaptics = on
        keyboard.coreHapticsKeyTicks = on
        // `settings-sidekick-on-clipboard`: Sidekick's page at Clipboard history, with Search and
        // groups on and two groups.
        let clipboard = ClipboardHistorySettings()
        let clipboardScene = opensAtClipboardHistory
        clipboard.isEnabled = clipboardScene
        clipboard.searchAndGroups = clipboardScene
        clipboard.groups = clipboardScene ? ["Work", "Addresses"] : []
        let rules = AdaptiveRuleStore()
        rules.isEnabled = opensAtAdaptiveRules
        rules.rules = opensAtAdaptiveRules ? [
            AdaptiveRule(name: "Unfolded", width: .wide, swipeTyping: false, numberRow: true, sidekickPlacement: "side-by-side"),
            AdaptiveRule(name: "Romanian", language: "ro", autocorrect: false),
        ] : []
        if opensAtPanels {
            // `settings-sidekick-on-panels-broken[-edit]`: a panel whose buttons throw or
            // never finish, and one whose view never finishes (its editor open with `-edit`).
            KeyboardPanelStore().panels = KeyboardPanel.starters + (scene.contains("-panels-broken") ? [
                KeyboardPanel(name: "Broken", script: """
                function view() { return [{ type: "button", label: "Throw", action: "throw" }, { type: "button", label: "Spin", action: "spin" }] }
                function action(s, id) { if (id === "throw") throw new Error("Broke on purpose"); while (true) {} }
                """),
                KeyboardPanel(name: "Loop", script: "function view() { while (true) {} }"),
            ] : []) + (scene.contains("-panels-tall") ? [
                // `settings-sidekick-on-panels-tall`: 40 buttons, far taller than any keyboard.
                KeyboardPanel(name: "Tall", script: """
                function view() {
                  var b = []; for (var i = 1; i <= 40; i++) b.push({ type: "button", label: "Item " + i, insert: "#" + i })
                  return [{ type: "text", text: "Forty items" }, { type: "grid", columns: 2, children: b }]
                }
                """),
            ] : [])
        }
        let stats = TypingStatsSettings()
        stats.isEnabled = opensAtTypingStats
        // `--keep-typing-stats` leaves what the keyboard counted, for a test typing in another app.
        if !ProcessInfo.processInfo.arguments.contains("--keep-typing-stats") {
            stats.days = opensAtTypingStats ? Self.sampleTypingStats() : [:]
        }
        // Settings scenes skip preparing a model, so this only draws the switch.
        MultilingualParakeetSettings().isEnabled = on || scene.contains("-multilingual-")
        if scene == "settings-review-prompt" {
            KeyboardBridge.sharedDefaults?.set(
                ReviewPrompt.minimumDictations,
                forKey: "successful_dictation_count"
            )
            UserDefaults.standard.removeObject(forKey: ReviewPrompt.promptedVersionKey)
        }
        keyboard.customLayouts = opensKeyboardLayouts != nil
        keyboard.keyboardProfiles = opensKeyboardLayouts != nil
        if opensKeyboardLayouts != nil { LayoutEditorFixture.seed() }
        #endif
    }
}
