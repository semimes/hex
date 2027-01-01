import SwiftUI

/// Dictation's and Typing and gestures' labs, the ones with more to them than a switch.
extension LabsSection {
    @ViewBuilder
    var dictationLabs: some View {
        if !onlyOn {
            whileDictatingRow
        }

        lab(on: { _ = revision; return TwoLanguageDictationSettings().isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Two-language dictation"),
                detail: twoLanguageDetail,
                isOn: toggleBinding(
                    { TwoLanguageDictationSettings().isEnabled },
                    { TwoLanguageDictationSettings().isEnabled = $0 }
                )
            )
        }

        lab(on: { _ = revision; return ShowWhatGoesInSettings().isEnabled }()) {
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
        }

        lab(on: { _ = revision; return KeepFailedDictationSettings().isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Keep a failed dictation"),
                detail: String(localized: "If the keyboard can't write a dictation, it keeps the recording, tries once more and offers the text as Paste dictation"),
                isOn: toggleBinding(
                    { KeepFailedDictationSettings().isEnabled },
                    { KeepFailedDictationSettings().isEnabled = $0 }
                )
            )
        }

        lab(on: { _ = revision; return VoiceIsolationSettings().isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Voice isolation"),
                detail: String(localized: "Lets Mic Mode in Control Center isolate your voice. Other audio may go quiet, and Bluetooth headphones may drop to call quality while you dictate."),
                isOn: toggleBinding(
                    { VoiceIsolationSettings().isEnabled },
                    { VoiceIsolationSettings().isEnabled = $0 }
                )
            )
        }

        lab(on: { _ = revision; return AppleIntelligenceCleanupSettings().isEnabled }()) {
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

        let signatureOn = { _ = revision; return SignatureSettings().isEnabled }()
        lab(on: signatureOn) {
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

        lab(on: { _ = revision; return HinglishSettings().isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Hinglish (Hindi in Latin letters)"),
                detail: String(localized: "Adds Hinglish to dictation languages"),
                isOn: toggleBinding({ HinglishSettings().isEnabled }, { HinglishSettings().isEnabled = $0 })
            )
        }

        lab(on: { _ = revision; return GreeklishSettings().isEnabled }()) {
            SettingsToggleRow(
                title: String(localized: "Greeklish (Greek in Latin letters)"),
                detail: String(localized: "Adds Greeklish to dictation languages"),
                isOn: toggleBinding({ GreeklishSettings().isEnabled }, { GreeklishSettings().isEnabled = $0 })
            )
        }
    }

    /// On Automatic the multilingual model needs no switch; with a language picked by hand it lets
    /// punctuation, numbers and cleanup follow the one spoken. Otherwise it is Apple's two readings, or nothing.
    private var twoLanguageDetail: String {
        _ = revision
        if MultilingualParakeetSettings().language() != nil {
            return String(localized: "Automatic already does this. Turn it on to do it with a dictation language you picked too")
        }
        if OwnSpeechModelsSettings().isActive() {
            return String(localized: "Needs Parakeet Ultra, V3 or GigaAM: pick one in Settings › Speech model")
        }
        return String(localized: "Checks a second keyboard language and keeps the better match")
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
                    in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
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

    // MARK: - Typing and gestures

    @ViewBuilder
    var typingLabs: some View {
        if !onlyOn {
            AutocorrectStrengthRow(revision: $revision)
        }

        let smartContextOn = { _ = revision; return FullKeyboardSettings().smartContextAutocorrect && TypingLMHardwareGate.isEligible() }()
        lab(on: smartContextOn) {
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
        }

        lab(on: isOn(\.liveWords)) {
            SettingsToggleRow(
                title: String(localized: "Words fix themselves as you type"),
                detail: spatialAutocorrectOn
                    ? String(localized: "Reads the whole word from your taps, so a slip corrects itself before you press space")
                    : String(localized: "Needs Spatial autocorrect"),
                isOn: keyboardBinding(\.liveWords)
            )
            .disabled(!spatialAutocorrectOn)
        }

        lab(on: isOn(\.editsLearnedWords)) {
            SettingsToggleRow(
                title: String(localized: "Edit learned words"),
                detail: String(localized: "Add, fix or delete the words the keyboard learned. Hold a suggestion to delete it"),
                isOn: keyboardBinding(\.editsLearnedWords)
            )
        } settings: {
            LearnedWordsRow()
        }

        lab(on: isOn(\.typedShortcuts)) {
            SettingsToggleRow(
                title: String(localized: "Shortcuts as you type"),
                detail: String(localized: "Type adr and a space to put in your address"),
                isOn: keyboardBinding(\.typedShortcuts)
            )
        } settings: {
            TypedShortcutsRow(revision: $revision)
        }

        let adaptiveTouchOn = { _ = revision; return AdaptiveTouchSettings().isEnabled(fullAccess: KeyboardBridge().fullAccessSeenAt != nil) }()
        lab(on: adaptiveTouchOn) {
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
                adaptiveTouchRows
            }
        }

        keyboardLab(
            String(localized: "Two-thumb selection"),
            String(localized: "On the space bar trackpad, a second thumb selects text"),
            \.twoThumbSelection,
            overrideReason: trackpadOverride
        )
        keyboardLab(
            String(localized: "Gboard delete"),
            String(localized: "Holding delete moves on to whole words sooner, after about seven letters"),
            \.gboardDelete
        )
        keyboardLab(String(localized: "Delete swiped words letter by letter"), nil, \.deletesSwipedWordsLetterByLetter)
        keyboardLab(
            String(localized: "Hold space to dictate"),
            String(localized: "Instead of moving the cursor. A slide still switches language, and a tap still types a space"),
            \.holdSpaceDictates
        )
        keyboardLab(
            String(localized: "Quick accents"),
            String(localized: "Holding a letter selects its main accent, so letting go types it. Slide to pick another."),
            \.quickAccents
        )
        keyboardLab(String(localized: "Hide word suggestions"), String(localized: "Autocorrect still works"), \.hideWordSuggestions)
        keyboardLab(
            String(localized: "Emoji shortcodes"),
            String(localized: "Type a colon and a name, like :pizza, to pick an emoji"),
            \.emojiShortcodes
        )
        keyboardLab(
            String(localized: "Emoji favourites"),
            String(localized: "Hold an emoji in the panel to pin it above your frequently used ones"),
            \.emojiFavourites
        )
    }

    @ViewBuilder
    private var adaptiveTouchRows: some View {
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

    func refreshAdaptiveTouchStatus() {
        adaptiveTouchStatus = SettingsSnapshotFixture.adaptiveTouchStatus
            ?? AdaptiveTouchStatus.current(fullAccessConfirmed: KeyboardBridge().fullAccessSeenAt != nil)
    }
}

/// Typing and gestures › Labs › Autocorrect strength: from Careful (the decoder asks half again
/// as much evidence before replacing a word) to Bold (60% as much), the tuned margins in the
/// middle (`TypingDecoder.Parameters.withStrength`). Saved as the slider lets go.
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
