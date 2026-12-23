import SwiftUI

/// Settings › Labs: unfinished features grouped by domain (Dictation, Output, Languages,
/// Keyboard layout, Typing), off until turned on, except Adaptive touch, Shift key targets,
/// Smart context autocorrect, Swipe typing in more languages, Trackpad haptics, and Steadier
/// key haptics, which are on until turned off. They live in the App Group so the keyboard reads
/// them too. Smart context autocorrect is the one with a download (`TypingLMDownload`), shown
/// under its switch.
struct ExperimentsSettingsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0
    @State private var cleanupAvailability = AppleIntelligenceCleanupAvailability.current
    @State private var adaptiveTouchStatus = AdaptiveTouchStatus.sessionOnly
    @State private var confirmingTouchReset = false
    @State private var signatureDraft = SignatureSettings().signedText
    /// The card the page opens at, taken once (`opensAt`).
    @State private var startsAt = Self.takeOpensAt()

    /// Where the next Labs page opens: Macros when the keyboard's Macros panel sent Hex here
    /// (`KeyboardLaunchRequest.macroSettings`), or the `settings-experiments-on-macros[-edit]` scenes.
    static var opensAt: String?

    private static func takeOpensAt() -> String? {
        defer { opensAt = nil }
        if let opensAt { return opensAt }
        if SettingsSnapshotFixture.scene?.contains("-macros") == true { return MacrosSettingsSection.anchor }
        if SettingsSnapshotFixture.opensAtTypingStats { return "typingStats" }
        if SettingsSnapshotFixture.opensAtAdaptiveRules { return "adaptiveRules" }
        if SettingsSnapshotFixture.opensAtPanels { return "panels" }
        return SettingsSnapshotFixture.opensAtClipboardHistory ? "clipboardHistory" : nil
    }

    private func toggleBinding(_ get: @escaping () -> Bool, _ set: @escaping (Bool) -> Void) -> Binding<Bool> {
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

    private func keyboardBinding(_ keyPath: WritableKeyPath<FullKeyboardSettings, Bool>) -> Binding<Bool> {
        toggleBinding(
            { FullKeyboardSettings()[keyPath: keyPath] },
            {
                var current = FullKeyboardSettings()
                current[keyPath: keyPath] = $0
            }
        )
    }

    /// Adaptive touch as the keyboard runs it: on until turned off, though without Full
    /// Access only once turned on here (`AdaptiveTouchSettings.isEnabled(fullAccess:)`).
    private var adaptiveTouchOn: Bool {
        _ = revision
        return AdaptiveTouchSettings().isEnabled(fullAccess: KeyboardBridge().fullAccessSeenAt != nil)
    }

    private var keyboardThemesOn: Bool {
        _ = revision
        return FullKeyboardSettings().keyboardThemesEnabled
    }

    private var clipboardHistoryOn: Bool {
        _ = revision
        return ClipboardHistorySettings().isEnabled
    }

    /// Smart context autocorrect as the keyboard runs it: its switch, on an iPhone that runs it.
    private var trackpadOverride: String? {
        _ = revision
        return FullKeyboardSettings().holdSpaceDictates
            ? String(localized: "Not used while Hold space to dictate is on") : nil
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

    /// On Automatic the multilingual model needs no switch; with a language picked by hand it lets
    /// punctuation, numbers and cleanup follow the one spoken. Otherwise it is Apple's two readings, or nothing.
    private var twoLanguageDetail: String {
        _ = revision
        if MultilingualParakeetSettings().language() != nil {
            return String(localized: "Automatic already does this. Turn it on to do it with a dictation language you picked too")
        }
        if OwnSpeechModelsSettings().isActive() {
            return String(localized: "Needs Parakeet Ultra, V3 or GigaAM: pick one in Settings › Dictation")
        }
        return String(localized: "Checks a second keyboard language and keeps the better match")
    }

    private var smartContextOn: Bool {
        _ = revision
        return FullKeyboardSettings().smartContextAutocorrect && TypingLMHardwareGate.isEligible()
    }

    private var spatialAutocorrectOn: Bool {
        _ = revision
        let settings = FullKeyboardSettings()
        return settings.autocorrect && settings.spatialAutocorrect
    }

    var body: some View {
        SettingsPageScaffold(title: "Labs", startsAt: startsAt) {
            yourTweaksSection
            dictationSection
            outputSection
            languagesSection
            ClipboardHistorySettingsSection(revision: $revision)
                .id("clipboardHistory")
            TypingStatsSettingsSection(revision: $revision)
                .id("typingStats")
            MacrosSettingsSection(revision: $revision)
            SidekickSettingsSection(revision: $revision)
            AdaptiveRulesSettingsSection(revision: $revision)
                .id("adaptiveRules")
            PanelsSettingsSection(revision: $revision)
                .id("panels")
            layoutSection
            typingSection

            // Testers tell the team how an experiment went (absent without a report key).
            if Feedback.isAvailable {
                SettingsCard {
                    FeedbackRow(screen: "Settings › Labs", dictation: DictationController.shared)
                }
                .padding(.top, 8)
            }
        }
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: adaptiveTouchOn)
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: keyboardThemesOn)
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: clipboardHistoryOn)
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: smartContextOn)
        .onAppear {
            cleanupAvailability = AppleIntelligenceCleanupAvailability.current
            refreshAdaptiveTouchStatus()
            revision += 1
        }
    }

    @ViewBuilder
    private var dictationSection: some View {
        SettingsSectionHeader(title: "Dictation")

        SettingsCard {
            whileDictatingRow
            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Two-language dictation"),
                detail: twoLanguageDetail,
                isOn: toggleBinding(
                    { TwoLanguageDictationSettings().isEnabled },
                    { TwoLanguageDictationSettings().isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Show what goes in"),
                detail: String(localized: "The words over the keys are provisional: the text Hex inserts can read differently. This shows that text for a moment before it goes in."),
                overrideReason: LiveDictationMode.read() == .off
                    ? String(localized: "Not used while Live words is off") : nil,
                isOn: toggleBinding(
                    { ShowWhatGoesInSettings().isEnabled },
                    { ShowWhatGoesInSettings().isEnabled = $0 }
                )
            )
            SettingsToggleRow(
                title: String(localized: "Live words from the speech model"),
                detail: String(localized: "The words over the keys come from the speech model that writes your text, so they read like what goes in. Uses more battery while you dictate."),
                overrideReason: speechModelLiveWordsOverride,
                isOn: toggleBinding(
                    { ParakeetLiveWordsSettings().isEnabled || OwnSpeechModelsSettings().isActive() },
                    { ParakeetLiveWordsSettings().isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Voice isolation"),
                detail: String(localized: "Lets Mic Mode in Control Center isolate your voice. Other audio may go quiet, and Bluetooth headphones may drop to call quality while you dictate."),
                isOn: toggleBinding(
                    { VoiceIsolationSettings().isEnabled },
                    { VoiceIsolationSettings().isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Clean up with Apple Intelligence"),
                detail: cleanupAvailability.reason ?? String(localized: "Fixes misheard words on device"),
                isOn: toggleBinding(
                    { AppleIntelligenceCleanupSettings().isEnabled },
                    { AppleIntelligenceCleanupSettings().isEnabled = $0 }
                )
            )
            .disabled(!cleanupAvailability.isAvailable)
        }
    }

    private var whileDictatingRow: some View {
        let _ = revision
        let selected = WhileDictatingAudioSettings().behavior
        return VStack(alignment: .leading, spacing: 4) {
            SettingsAdaptiveRow(title: String(localized: "While dictating")) {
                Menu {
                    ForEach(WhileDictatingAudioBehavior.allCases, id: \.self) { candidate in
                        Button {
                            WhileDictatingAudioSettings().behavior = candidate
                            revision += 1
                        } label: {
                            if selected == candidate {
                                Label(candidate.label, systemImage: "checkmark")
                            } else {
                                Text(candidate.label)
                            }
                        }
                    }
                } label: {
                    SettingsMenuValue(value: selected.label)
                }
                .accessibilityLabel(String(localized: "While dictating"))
            }
            Text("Controls other apps’ audio when Hex records in the app, with the Action Button, or with Keep mic warm on. Without Keep mic warm, in-keyboard dictation may pause other audio.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }

    @ViewBuilder
    private var outputSection: some View {
        SettingsSectionHeader(title: "Output")

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Signature"),
                detail: String(localized: "Add a line to the end of each dictation, such as “Sent from Hex”"),
                isOn: toggleBinding(
                    { SignatureSettings().isEnabled },
                    { SignatureSettings().isEnabled = $0 }
                )
            )

            if signatureOn {
                SettingsDivider()
                signatureTextRow
            }
        }
    }

    /// The saved line, or the draft while it could be saved: an invalid draft never replaces
    /// it, as on desktop and Android. Empty saves, and appends nothing.
    private var signatureTextRow: some View {
        let problem = Signature.textProblem(signatureDraft)
        return VStack(alignment: .leading, spacing: 4) {
            TextField(Signature.defaultText, text: $signatureDraft)
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onChange(of: signatureDraft) { _, value in
                    guard Signature.textProblem(value) == nil else { return }
                    SignatureSettings().signedText = value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                .accessibilityIdentifier("signature-text")
                .accessibilityLabel(String(localized: "Signature"))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(
                    HexTheme.layer01,
                    in: RoundedRectangle(
                        cornerRadius: HexTheme.controlRadius,
                        style: .continuous
                    )
                )
            if let problem {
                Text(problem == .line
                    ? String(localized: "Use one line")
                    : String(localized: "Use 200 characters or fewer"))
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .accessibilityIdentifier("signature-text-problem")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }

    private var signatureOn: Bool {
        _ = revision
        return SignatureSettings().isEnabled
    }

    @ViewBuilder
    private var languagesSection: some View {
        SettingsSectionHeader(title: "Languages")

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Hinglish (Hindi in Latin letters)"),
                detail: String(localized: "Adds Hinglish to dictation languages"),
                isOn: toggleBinding(
                    { HinglishSettings().isEnabled },
                    { HinglishSettings().isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Greeklish (Greek in Latin letters)"),
                detail: String(localized: "Adds Greeklish to dictation languages"),
                isOn: toggleBinding(
                    { GreeklishSettings().isEnabled },
                    { GreeklishSettings().isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Korean keyboard (두벌식)"),
                detail: String(localized: "Adds 한국어, composing syllables as you type"),
                isOn: keyboardBinding(\.koreanKeyboard)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Swipe typing in more languages"),
                detail: String(localized: "French and Polish, and German with German spatial autocorrect"),
                isOn: keyboardBinding(\.swipeMoreLanguages)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "German spatial autocorrect"),
                detail: String(localized: "Needs Spatial autocorrect"),
                isOn: keyboardBinding(\.germanSpatialAutocorrect)
            )
            .disabled(!spatialAutocorrectOn)
        }
    }

    /// This fork's own changes, together so they're easy to find and turn off: each switch turns
    /// its tweak fully off (`FullKeyboardSettings`, docs/keyboard.md › This fork's Labs switches).
    @ViewBuilder
    private var yourTweaksSection: some View {
        SettingsSectionHeader(title: "Your tweaks")

        SettingsCard {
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

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Settings search"),
                detail: String(localized: "A search field on Hex's home screen that finds any setting"),
                isOn: toggleBinding(
                    { SettingsSearch.isEnabled },
                    { SettingsSearch.isEnabled = $0 }
                )
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Gboard layout"),
                detail: String(localized: "iOS's keys with Gboard's rows: wider shift, delete, 123 and return"),
                isOn: keyboardBinding(\.gboardLayout)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Compact keyboard"),
                detail: String(localized: "The Hex key's menu can hide the suggestions and number row"),
                isOn: keyboardBinding(\.compactKeyboardMenu)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Swipe space bar to switch language"),
                detail: String(localized: "Off: hold the space bar to move the cursor, as on Apple's keyboard. Switch from the Hex key's menu."),
                isOn: keyboardBinding(\.spaceSwipeSwitchesLanguage)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Romanian typing model"),
                detail: String(localized: "Spatial autocorrect, diacritics, names' capitals and swipe in Română"),
                isOn: keyboardBinding(\.romanianSpatialAutocorrect)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Bilingual swipe"),
                detail: String(localized: "A swipe reads your second keyboard language too, as Gboard mixes its languages"),
                isOn: keyboardBinding(\.bilingualSwipe)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Haptic feel pad"),
                detail: String(localized: "Set key taps' strength and sharpness on a pad in Settings › Keyboard"),
                isOn: keyboardBinding(\.hapticFeelPad)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Gboard delete"),
                detail: String(localized: "Holding delete moves on to whole words sooner, after about seven letters"),
                isOn: keyboardBinding(\.gboardDelete)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Comma, ! and ? on a held period"),
                detail: String(localized: "Hold the period beside the space bar for , … ! ?"),
                isOn: keyboardBinding(\.periodComma)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Steady suggestion bar"),
                detail: String(localized: "The bar keeps its height in every app, and its three words share one size"),
                isOn: keyboardBinding(\.steadySuggestionBar)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Both languages on the space bar"),
                detail: String(localized: "While typing two languages at once, the space bar shows both, like EN · RO"),
                isOn: keyboardBinding(\.bilingualSpaceLabel)
            )

            SettingsDivider()

            AutocorrectStrengthRow(revision: $revision)
        }

        // The fork's changes without a switch of their own: what each does, and where it's set.
        SettingsCard {
            TweakInfoRow(
                title: String(localized: "Gboard word models"),
                detail: String(localized: "English and Romanian autocorrect read Gboard's word lists and word pairs; Romanian names keep their capitals, and its common words don't gain one"),
                status: String(localized: "Always on")
            )

            SettingsDivider()

            TweakInfoRow(
                title: String(localized: "Number row"),
                detail: String(localized: "On by default, with its height adjustable"),
                status: String(localized: "Settings › Keyboard")
            )

            SettingsDivider()

            TweakInfoRow(
                title: String(localized: "Comma and period keys"),
                detail: String(localized: "On by default, beside the space bar"),
                status: String(localized: "Keyboard layout, below")
            )

            SettingsDivider()

            TweakInfoRow(
                title: String(localized: "Keyboard language in the Hex menu"),
                detail: String(localized: "With two or more languages, drag off the Hex key to switch"),
                status: String(localized: "Always on")
            )

            SettingsDivider()

            TweakInfoRow(
                title: String(localized: "Shared settings when sideloaded"),
                detail: String(localized: "The app and keyboard find their shared settings however SideStore or Zeus signs them"),
                status: String(localized: "Always on")
            )
        }
    }

    @ViewBuilder
    private var layoutSection: some View {
        SettingsSectionHeader(title: "Keyboard layout")

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Tools in the bar"),
                detail: String(localized: "An arrow above the keys opens clipboard, style, translation, undo and more"),
                isOn: keyboardBinding(\.barTools)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Comma and period keys"),
                detail: String(localized: "Comma and period beside the space bar"),
                isOn: keyboardBinding(\.commaPeriodKeys)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "No comma key"),
                detail: String(localized: "Leaves the comma off the keys beside space and the 123 page, and keeps the period"),
                isOn: keyboardBinding(\.noCommaKey)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Emoji favourites"),
                detail: String(localized: "Hold an emoji in the panel to pin it above your frequently used ones"),
                isOn: keyboardBinding(\.emojiFavourites)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Custom layouts"),
                detail: String(localized: "Make your own keyboard layouts, every page, in Settings › Keyboard › Layouts. Off, the keyboard goes back to its built-in layout and keeps what you made"),
                isOn: keyboardBinding(\.customLayouts)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Keyboard profiles"),
                detail: String(localized: "Save keyboard setups under names and switch them from the Hex key's menu. Off, your profiles stay saved"),
                isOn: keyboardBinding(\.keyboardProfiles)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Hold space to dictate"),
                detail: String(localized: "Instead of moving the cursor. A slide still switches language, and a tap still types a space"),
                isOn: keyboardBinding(\.holdSpaceDictates)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Numbers on row 1"),
                detail: String(localized: "Hold a top-row letter and pull straight down to type its number"),
                isOn: keyboardBinding(\.rowOneNumbers)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Dvorak punctuation keys"),
                detail: String(localized: "Adds comma, period and semicolon keys to the English Dvorak keyboard"),
                isOn: keyboardBinding(\.dvorakPunctuation)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Quick accents"),
                detail: String(localized: "Holding a letter selects its main accent, so letting go types it. Slide to pick another."),
                isOn: keyboardBinding(\.quickAccents)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Punctuation on the period key"),
                detail: String(localized: "Holding the period offers ? and ! as well as …"),
                isOn: keyboardBinding(\.periodPunctuation)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "ABC under the emoji key"),
                detail: String(localized: "In the emoji panel, ABC takes the emoji key's place"),
                isOn: keyboardBinding(\.emojiLettersUnderEmojiKey)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Key size"),
                detail: String(localized: "Presets and sliders for the keys’ height, spacing and roundness, in Settings › Keyboard"),
                isOn: keyboardBinding(\.keySizeLab)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Key colors"),
                isOn: keyboardBinding(\.keyboardThemesEnabled)
            )

            if keyboardThemesOn {
                SettingsDivider()
                KeyboardThemeRow(
                    theme: Binding(
                        get: {
                            _ = revision
                            return FullKeyboardSettings().keyboardTheme
                        },
                        set: { value in
                            FullKeyboardSettings().keyboardTheme = value
                            revision += 1
                        }
                    )
                )
            }

            // Only relevant on foldable hardware (iPhone Duo): hide on slab iPhones.
            if FullKeyboardView.isFoldable {
                SettingsDivider()

                SettingsToggleRow(
                    title: String(localized: "Join the keyboard when unfolded"),
                    detail: String(localized: "On the iPhone Duo unfolded, keeps the keys on one keyboard instead of splitting them"),
                    isOn: keyboardBinding(\.joinsKeyboardWhenUnfolded)
                )
            }
        }
    }

    @ViewBuilder
    private var typingSection: some View {
        SettingsSectionHeader(title: "Typing")

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Smart context autocorrect"),
                detail: String(localized: "Understands the sentence to catch wrong words across languages"),
                isOn: toggleBinding(
                    { FullKeyboardSettings().smartContextAutocorrect && TypingLMHardwareGate.isEligible() },
                    { enabled in
                        FullKeyboardSettings().smartContextAutocorrect = enabled
                        if enabled {
                            TypingLMDownload.shared.switchTurnedOn()
                        } else {
                            TypingLMDownload.shared.switchTurnedOff()
                        }
                    }
                )
            )
            .disabled(!TypingLMHardwareGate.isEligible())

            // Its model's state while it is on, and wherever the model is still on the
            // iPhone, so Remove is always in reach; on an iPhone that can't run it, why.
            if smartContextOn || !TypingLMHardwareGate.isEligible() || TypingLMDownload.shared.isInstalled {
                SmartContextStatus(download: TypingLMDownload.shared)
            }

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Words fix themselves as you type"),
                detail: spatialAutocorrectOn
                    ? String(localized: "Reads the whole word from your taps, so a slip corrects itself before you press space")
                    : String(localized: "Needs Spatial autocorrect"),
                isOn: keyboardBinding(\.liveWords)
            )
            .disabled(!spatialAutocorrectOn)

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Adaptive touch"),
                detail: String(localized: "Learns where you tap each key"),
                isOn: toggleBinding(
                    { AdaptiveTouchSettings().isEnabled(fullAccess: KeyboardBridge().fullAccessSeenAt != nil) },
                    { enabled in
                        AdaptiveTouchSettings().isEnabled = enabled
                        refreshAdaptiveTouchStatus()
                    }
                )
            )

            if adaptiveTouchOn {
                Text(adaptiveTouchStatusText)
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                    .accessibilityIdentifier("adaptive-touch-status")

                SettingsDivider()

                SettingsToggleRow(
                    title: String(localized: "Shift key targets"),
                    detail: String(localized: "Moves each key's tap area slightly to match where your thumbs land"),
                    isOn: keyboardBinding(\.adaptiveTouchHitTest)
                )

                SettingsDivider()

                Button {
                    confirmingTouchReset = true
                } label: {
                    Text("Reset touch learning")
                        .font(.body)
                        .foregroundStyle(HexTheme.danger)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .confirmationDialog("Reset touch learning?", isPresented: $confirmingTouchReset, titleVisibility: .visible) {
                    Button("Reset touch learning", role: .destructive) {
                        AdaptiveTouchSettings().requestReset()
                        refreshAdaptiveTouchStatus()
                    }
                }
            }

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Two-thumb selection"),
                detail: String(localized: "On the space bar trackpad, a second thumb selects text"),
                overrideReason: trackpadOverride,
                isOn: keyboardBinding(\.twoThumbSelection)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Trackpad haptics"),
                detail: String(localized: "On the space bar trackpad, ticks at words, lines, and edges"),
                overrideReason: trackpadOverride,
                isOn: keyboardBinding(\.trackpadHaptics)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Steadier key haptics"),
                detail: String(localized: "A different way to play key taps. Try it if taps drop while you type fast."),
                isOn: keyboardBinding(\.coreHapticsKeyTicks)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Delete swiped words letter by letter"),
                isOn: keyboardBinding(\.deletesSwipedWordsLetterByLetter)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Hide word suggestions"),
                detail: String(localized: "Autocorrect still works"),
                isOn: keyboardBinding(\.hideWordSuggestions)
            )

            SettingsDivider()

            SettingsToggleRow(
                title: String(localized: "Emoji shortcodes"),
                detail: String(localized: "Type a colon and a name, like :pizza, to pick an emoji"),
                isOn: keyboardBinding(\.emojiShortcodes)
            )

            SettingsDivider()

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

    private var adaptiveTouchStatusText: String {
        switch adaptiveTouchStatus {
        case .sessionOnly:
            String(localized: "Without Full Access, resets when the keyboard closes")
        case .learning(let taps):
            String(localized: "Learning: \(taps) of \(AdaptiveTouchModel.activeTaps) taps")
        case .active:
            String(localized: "Active, using your own key centers")
        }
    }

    private func refreshAdaptiveTouchStatus() {
        adaptiveTouchStatus = SettingsSnapshotFixture.adaptiveTouchStatus
            ?? AdaptiveTouchStatus.current(fullAccessConfirmed: KeyboardBridge().fullAccessSeenAt != nil)
    }
}

/// Experiments › Key colors: the colour the full keyboard's keys take while it's on.
private struct KeyboardThemeRow: View {
    @Binding var theme: KeyboardTheme

    var body: some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: String(localized: "Color"))
            Spacer(minLength: 8)
            Menu {
                ForEach(KeyboardTheme.allCases, id: \.self) { option in
                    Button {
                        theme = option
                    } label: {
                        if theme == option {
                            Label(option.name, systemImage: "checkmark")
                        } else {
                            Text(option.name)
                        }
                    }
                }
            } label: {
                SettingsMenuValue(value: theme.name)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
    }
}

/// One of the fork's changes without a switch: what it does, and where it's set or that it's
/// always on (Settings › Labs › Your tweaks).
private struct TweakInfoRow: View {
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

/// Settings › Labs › Your tweaks › Autocorrect strength: from Careful (the decoder asks half
/// again as much evidence before replacing a word) to Bold (60% as much), the tuned margins in
/// the middle (`TypingDecoder.Parameters.withStrength`). Saved as the slider lets go.
private struct AutocorrectStrengthRow: View {
    @Binding var revision: Int
    @State private var dragging: Double?

    private var stored: Double { _ = revision; return FullKeyboardSettings().autocorrectStrength }

    var body: some View {
        let value = dragging ?? stored
        VStack(alignment: .leading, spacing: 6) {
            SettingsRowLabel(
                title: String(localized: "Autocorrect strength"),
                detail: String(localized: "How sure Spatial autocorrect must be before it replaces a word, even one that's already a word")
            )
            Slider(value: Binding(get: { value }, set: { dragging = $0 }), in: 0...1, step: 0.05) { editing in
                guard !editing, let chosen = dragging else { return }
                FullKeyboardSettings().autocorrectStrength = chosen
                dragging = nil
                revision += 1
            }
            .tint(HexTheme.success)
            .accessibilityLabel(String(localized: "Autocorrect strength"))
            .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
            HStack {
                Text(String(localized: "Careful"))
                Spacer()
                Text(String(localized: "Tuned"))
                Spacer()
                Text(String(localized: "Bold"))
            }
            .font(.caption)
            .foregroundStyle(HexTheme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
