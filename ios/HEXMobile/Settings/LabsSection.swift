import SwiftUI

/// Where `LabsSection` draws a group's labs: at the bottom of the group's own page, a lab's
/// settings under its switch once it's on; or in Labs under the group's name, with a link there.
enum LabsPlace {
    case group
    case labs
}

/// One settings group's labs: new or unproven features, each behind its own switch, which keeps
/// its default and saved value wherever it shows. A group's page ends with its labs, and Labs
/// lists every group's under the same names (`ExperimentsSettingsPage`). They live in the App
/// Group, so the keyboard reads them too.
struct LabsSection: View {
    let page: SettingsPage
    var place: LabsPlace = .group
    /// Labs' On filter: only the labs that are on.
    var onlyOn = false
    @Binding var revision: Int
    @State var cleanupAvailability = AppleIntelligenceCleanupAvailability.current
    @State var adaptiveTouchStatus = AdaptiveTouchStatus.sessionOnly
    @State var confirmingTouchReset = false
    @State var signatureDraft = SignatureSettings().signedText

    var body: some View {
        Group(subviews: labs) { rows in
            if !rows.isEmpty {
                header
                SettingsCard {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 {
                            SettingsDivider()
                        }
                        row
                    }
                }
                .onAppear {
                    cleanupAvailability = AppleIntelligenceCleanupAvailability.current
                    refreshAdaptiveTouchStatus()
                }
                if place == .group {
                    Text("Newer features, each with its own switch. Labs lists them all.")
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                }
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        switch place {
        case .group:
            Label("Labs", systemImage: "testtube.2")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
                .padding(.leading, 16)
                .padding(.top, 12)
        case .labs where page == .experiments:
            SettingsSectionHeader(title: "This app")
        case .labs:
            NavigationLink(value: page) {
                HStack(spacing: 4) {
                    Text(page.title)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
                .padding(.leading, 16)
                .padding(.top, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Opens \(page.title)"))
        }
    }

    @ViewBuilder
    private var labs: some View {
        switch page {
        case .dictation: dictationLabs
        case .speechModel: speechModelLabs
        case .look: lookLabs
        case .keyboard: keyboardLabs
        case .languages: languagesLabs
        case .typing: typingLabs
        case .haptics: hapticsLabs
        case .sidekick: sidekickLabs
        case .profiles: profilesLabs
        case .statistics: statisticsLabs
        case .experiments: appLabs
        case .privacy: EmptyView()
        }
    }

    // MARK: - Building blocks

    func toggleBinding(_ get: @escaping () -> Bool, _ set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(
            get: {
                _ = revision
                return get()
            },
            set: { value in
                set(value)
                revision += 1
            }
        )
    }

    func keyboardBinding(_ keyPath: WritableKeyPath<FullKeyboardSettings, Bool>) -> Binding<Bool> {
        toggleBinding(
            { FullKeyboardSettings()[keyPath: keyPath] },
            {
                var current = FullKeyboardSettings()
                current[keyPath: keyPath] = $0
            }
        )
    }

    func isOn(_ keyPath: KeyPath<FullKeyboardSettings, Bool>) -> Bool {
        _ = revision
        return FullKeyboardSettings()[keyPath: keyPath]
    }

    /// A lab: its switch and anything that belongs to the switch itself. Labs' On filter hides it
    /// while it's off.
    @ViewBuilder
    func lab<Row: View>(on: Bool, @ViewBuilder row: () -> Row) -> some View {
        if !onlyOn || on {
            VStack(spacing: 0) {
                row()
            }
        }
    }

    /// A lab whose switch shows ordinary settings, such as Key size's sizes: under the switch on
    /// the group's page once it's on, and in Labs a link to that page.
    @ViewBuilder
    func lab<Row: View, Settings: View>(
        on: Bool,
        @ViewBuilder row: () -> Row,
        @ViewBuilder settings: () -> Settings
    ) -> some View {
        if !onlyOn || on {
            VStack(spacing: 0) {
                row()
                if on {
                    SettingsDivider()
                    switch place {
                    case .group: settings()
                    case .labs: settingsLink
                    }
                }
            }
        }
    }

    /// The commonest lab: a `FullKeyboardSettings` switch.
    func keyboardLab(
        _ title: String,
        _ detail: String? = nil,
        _ keyPath: WritableKeyPath<FullKeyboardSettings, Bool>,
        overrideReason: String? = nil
    ) -> some View {
        lab(on: isOn(keyPath)) {
            SettingsToggleRow(title: title, detail: detail, overrideReason: overrideReason, isOn: keyboardBinding(keyPath))
        }
    }

    /// In Labs, where a lab's settings are once it's on.
    private var settingsLink: some View {
        NavigationLink(value: page) {
            SettingsLinkLabel(title: String(localized: "Its settings, in \(page.title)"))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Labs by group

    @ViewBuilder
    private var speechModelLabs: some View {
        lab(on: OwnSpeechModelsSettings().isActive()) {
            SettingsToggleRow(
                title: String(localized: "Only Hex's speech models"),
                detail: KeyboardParakeetSettings.fits()
                    ? String(localized: "Apple's speech recognition never writes your words. Until Hex's model is ready, dictation waits for it.")
                    : String(localized: "Needs an iPhone with 6 GB of memory or more"),
                isOn: toggleBinding(
                    { OwnSpeechModelsSettings().isActive() },
                    {
                        OwnSpeechModelsSettings().isEnabled = $0
                        DictationController.shared.followEngineSettings()
                    }
                )
            )
            .disabled(!KeyboardParakeetSettings.fits())
        }

        lab(on: ParakeetLiveWordsSettings().isEnabled || OwnSpeechModelsSettings().isActive()) {
            SettingsToggleRow(
                title: String(localized: "Live words from the speech model"),
                detail: String(localized: "The words over the keys come from the speech model that writes your text, so they read like what goes in. Uses more battery while you dictate."),
                overrideReason: speechModelLiveWordsOverride,
                isOn: toggleBinding(
                    { ParakeetLiveWordsSettings().isEnabled || OwnSpeechModelsSettings().isActive() },
                    { ParakeetLiveWordsSettings().isEnabled = $0 }
                )
            )
        }
    }

    @ViewBuilder
    private var lookLabs: some View {
        lab(on: isOn(\.keyboardThemesEnabled)) {
            SettingsToggleRow(
                title: String(localized: "Key colors"),
                detail: String(localized: "Themes for the keys: presets, or your own colors and material"),
                isOn: keyboardBinding(\.keyboardThemesEnabled)
            )
        } settings: {
            KeyboardThemeRow(revision: $revision)
        }

        lab(on: isOn(\.keySizeLab)) {
            SettingsToggleRow(
                title: String(localized: "Key size"),
                detail: String(localized: "Presets and sliders for the keys’ height, spacing and roundness"),
                isOn: keyboardBinding(\.keySizeLab)
            )
        } settings: {
            KeySizeRow(revision: $revision)
        }

        keyboardLab(
            String(localized: "Steady suggestion bar"),
            String(localized: "The bar keeps its height in every app, and its three words share one size"),
            \.steadySuggestionBar
        )
    }

    @ViewBuilder
    private var keyboardLabs: some View {
        lab(on: isOn(\.customLayouts)) {
            SettingsToggleRow(
                title: String(localized: "Custom layouts"),
                detail: String(localized: "Make your own keyboard layouts, every page. Off, the keyboard goes back to its built-in layout and keeps what you made"),
                isOn: keyboardBinding(\.customLayouts)
            )
        } settings: {
            KeyboardLayoutsRows(kind: .layouts)
        }

        keyboardLab(
            String(localized: "Gboard layout"),
            String(localized: "iOS's keys with Gboard's rows: wider shift, delete, 123 and return"),
            \.gboardLayout
        )
        keyboardLab(
            String(localized: "Compact keyboard"),
            String(localized: "The Hex key's menu can hide the suggestions and number row"),
            \.compactKeyboardMenu
        )

        let placement = { _ = revision; return KeyboardPlacementSettings() }()
        lab(on: placement.oneHandedLab) {
            SettingsToggleRow(
                title: String(localized: "One-handed keyboard"),
                detail: String(localized: "Holds the keys under one thumb, from here or the Hex key's menu"),
                isOn: toggleBinding({ KeyboardPlacementSettings().oneHandedLab }, { KeyboardPlacementSettings().oneHandedLab = $0 })
            )
        } settings: {
            KeyboardPlacementSection(revision: $revision, mode: .oneHanded)
        }

        lab(on: placement.splitLab) {
            SettingsToggleRow(
                title: String(localized: "Split keyboard"),
                detail: String(localized: "Splits the keys to both sides, from here or the Hex key's menu"),
                isOn: toggleBinding({ KeyboardPlacementSettings().splitLab }, { KeyboardPlacementSettings().splitLab = $0 })
            )
        } settings: {
            KeyboardPlacementSection(revision: $revision, mode: .split)
        }

        // Only relevant on foldable hardware (iPhone Duo): hidden on slab iPhones.
        if FullKeyboardView.isFoldable {
            keyboardLab(
                String(localized: "Join the keyboard when unfolded"),
                String(localized: "On the iPhone Duo unfolded, keeps the keys on one keyboard instead of splitting them"),
                \.joinsKeyboardWhenUnfolded
            )
        }

        keyboardLab(String(localized: "Comma and period keys"), String(localized: "Comma and period beside the space bar"), \.commaPeriodKeys)
        keyboardLab(
            String(localized: "No comma key"),
            String(localized: "Leaves the comma off the keys beside space and the 123 page, and keeps the period"),
            \.noCommaKey
        )
        keyboardLab(
            String(localized: "Numbers on row 1"),
            String(localized: "Hold a top-row letter and pull straight down to type its number"),
            \.rowOneNumbers
        )
        keyboardLab(
            String(localized: "Dvorak punctuation keys"),
            String(localized: "Adds comma, period and semicolon keys to the English Dvorak keyboard"),
            \.dvorakPunctuation
        )
        keyboardLab(
            String(localized: "Punctuation on the period key"),
            String(localized: "Holding the period offers ? and ! as well as …"),
            \.periodPunctuation
        )
        keyboardLab(
            String(localized: "Comma, ! and ? on a held period"),
            String(localized: "Hold the period beside the space bar for , … ! ?"),
            \.periodComma
        )
        keyboardLab(
            String(localized: "ABC under the emoji key"),
            String(localized: "In the emoji panel, ABC takes the emoji key's place"),
            \.emojiLettersUnderEmojiKey
        )
    }

    @ViewBuilder
    private var languagesLabs: some View {
        keyboardLab(
            String(localized: "Swipe space bar to switch language"),
            String(localized: "Off: hold the space bar to move the cursor, as on Apple's keyboard. Switch from the Hex key's menu."),
            \.spaceSwipeSwitchesLanguage
        )
        keyboardLab(
            String(localized: "Both languages on the space bar"),
            String(localized: "While typing two languages at once, the space bar shows both, like EN · RO"),
            \.bilingualSpaceLabel
        )
        keyboardLab(
            String(localized: "Bilingual swipe"),
            String(localized: "A swipe reads your second keyboard language too, as Gboard mixes its languages"),
            \.bilingualSwipe
        )
        keyboardLab(
            String(localized: "Romanian typing model"),
            String(localized: "Spatial autocorrect, names' capitals and swipe in Română"),
            \.romanianSpatialAutocorrect
        )
        keyboardLab(
            String(localized: "Korean keyboard (두벌식)"),
            String(localized: "Adds 한국어, composing syllables as you type"),
            \.koreanKeyboard
        )
        keyboardLab(
            String(localized: "Swipe typing in more languages"),
            String(localized: "French and Polish, and German with German spatial autocorrect"),
            \.swipeMoreLanguages
        )
        lab(on: isOn(\.germanSpatialAutocorrect)) {
            SettingsToggleRow(
                title: String(localized: "German spatial autocorrect"),
                detail: String(localized: "Needs Spatial autocorrect"),
                isOn: keyboardBinding(\.germanSpatialAutocorrect)
            )
            .disabled(!spatialAutocorrectOn)
        }
        lab(on: { _ = revision; return TypingJournalSettings().learnsPerLanguage }()) {
            SettingsToggleRow(
                title: String(localized: "Learn each language separately"),
                detail: String(localized: "Learned words and fixes stay with their language"),
                isOn: toggleBinding(
                    { TypingJournalSettings().learnsPerLanguage },
                    { TypingJournalSettings().learnsPerLanguage = $0 }
                )
            )
        }
    }

    @ViewBuilder
    private var hapticsLabs: some View {
        let keySoundsOn = { _ = revision; return KeySoundSettings().isEnabled }()
        lab(on: keySoundsOn) {
            SettingsToggleRow(
                title: String(localized: "Key sounds"),
                detail: String(localized: "A sound of your choice for each key, in place of iOS's click. Needs Full Access."),
                isOn: toggleBinding({ KeySoundSettings().isEnabled }, { KeySoundSettings().isEnabled = $0 })
            )
        } settings: {
            KeySoundRows(revision: $revision)
        }
        keyboardLab(
            String(localized: "Haptic feel pad"),
            String(localized: "Set key taps' strength and sharpness on a pad, in place of Strength"),
            \.hapticFeelPad
        )
        keyboardLab(
            String(localized: "Steadier key haptics"),
            String(localized: "A different way to play key taps. Try it if taps drop while you type fast."),
            \.coreHapticsKeyTicks
        )
        keyboardLab(
            String(localized: "Trackpad haptics"),
            String(localized: "On the space bar trackpad, ticks at words, lines, and edges"),
            \.trackpadHaptics,
            overrideReason: trackpadOverride
        )
    }

    @ViewBuilder
    private var sidekickLabs: some View {
        let on = { _ = revision; return SidekickSettings().isEnabled }()
        lab(on: on) {
            SettingsToggleRow(
                title: String(localized: "Sidekick"),
                detail: String(localized: "Slide off the Hex key for dictation, your clipboard, macros, a calculator, symbols and keyboard settings. Let go on what you want."),
                isOn: toggleBinding({ SidekickSettings().isEnabled }, { SidekickSettings().isEnabled = $0 })
            )
            if on, place == .labs {
                SettingsDivider()
                NavigationLink(value: SettingsPage.sidekick) {
                    SettingsLinkLabel(title: String(localized: "Panels, clipboard and macros"))
                }
                .buttonStyle(.plain)
            }
        }
        lab(on: { _ = revision; return SidekickSettings().textEditing }()) {
            SettingsToggleRow(
                title: String(localized: "Text editing"),
                detail: String(localized: "Adds an Editing panel: move the cursor by letter, word or line, select, cut, copy, paste, undo and redo"),
                overrideReason: on ? nil : String(localized: "Needs Sidekick"),
                isOn: toggleBinding({ SidekickSettings().textEditing }, { SidekickSettings().textEditing = $0 })
            )
        }
    }

    @ViewBuilder
    private var profilesLabs: some View {
        lab(on: isOn(\.keyboardProfiles)) {
            SettingsToggleRow(
                title: String(localized: "Keyboard profiles"),
                detail: String(localized: "Save keyboard setups under names and switch them from the Hex key's menu. Off, your profiles stay saved"),
                isOn: keyboardBinding(\.keyboardProfiles)
            )
        } settings: {
            KeyboardLayoutsRows(kind: .profiles)
        }

        lab(on: { _ = revision; return AdaptiveRuleStore().isEnabled }()) {
            AdaptiveRulesSettingsSection(revision: $revision)
        }
        .id("adaptiveRules")
    }

    @ViewBuilder
    private var statisticsLabs: some View {
        lab(on: { _ = revision; return TypingStatsSettings().isEnabled }()) {
            TypingStatsSettingsSection(revision: $revision)
        }
        .id("typingStats")
    }

    @ViewBuilder
    private var appLabs: some View {
        lab(on: { _ = revision; return SettingsSearch.isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Settings search"),
                detail: String(localized: "A search field on Hex's home screen that finds any setting"),
                isOn: toggleBinding({ SettingsSearch.isEnabled }, { SettingsSearch.isEnabled = $0 })
            )
        }
    }

    // MARK: - Overrides

    var trackpadOverride: String? {
        isOn(\.holdSpaceDictates) ? String(localized: "Not used while Hold space to dictate is on") : nil
    }

    var spatialAutocorrectOn: Bool {
        _ = revision
        let settings = FullKeyboardSettings()
        return settings.autocorrect && settings.spatialAutocorrect
    }

    private var speechModelLiveWordsOverride: String? {
        if SettingsDictationRoute.usesWarmMic {
            return String(localized: "Not used while Keep mic warm is active")
        }
        if KeyboardParakeetSettings().isEnabled && SettingsDictationRoute.cohereCanUseKeyboardModel {
            return String(localized: "Not used while the 14-language speech model takes over")
        }
        if OwnSpeechModelsSettings().isActive() {
            return String(localized: "Always on with Only Hex's speech models")
        }
        if TwoLanguageDictationSettings().isEnabled && MultilingualParakeetSettings().language() == nil {
            return String(localized: "Not used while Two-language dictation is on")
        }
        if !KeyboardParakeetSettings().isEnabled {
            return String(localized: "Requires Speech model in keyboard")
        }
        return nil
    }
}

/// A change without a switch of its own: what it does, and that it's always on.
struct TweakInfoRow: View {
    let title: String
    let detail: String
    let status: String
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            SettingsRowLabel(title: title, detail: detail, isSearchTarget: false)
            Spacer(minLength: 8)
            Text(status)
                .font(.footnote)
                .foregroundStyle(HexTheme.textFaint)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
        .accessibilityElement(children: .combine)
    }
}
