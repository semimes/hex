import SwiftUI

/// Settings › Speech model: whether the keyboard dictates with Hex's own model, and which model,
/// each shown by its errors and speed (`SpeechModelPicker`), with its download; then the speech
/// model labs. Home's speech model card and the keyboard's link open it.
struct SpeechModelSettingsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var dictation: DictationController
    @State private var revision = 0
    @State private var keyboardParakeet = KeyboardParakeetSettings().isOn
    @State private var speechModel = SpeechModelOption.current
    private var keyboardParakeetFits: Bool { _ = speechModel; return KeyboardParakeetSettings.fits() }

    private var keyboardSpeechOverride: String? {
        if SettingsDictationRoute.usesWarmMic {
            return String(localized: "Not used while Keep mic warm is active")
        }
        if speechModel.englishModel != nil, TwoLanguageDictationSettings().isEnabled, !OwnSpeechModelsSettings().isActive() {
            return String(localized: "Two-language dictation needs Parakeet Ultra, V3 or GigaAM here. Pick one below.")
        }
        return nil
    }

    var body: some View {
        SettingsPageScaffold(title: "Speech model") {
            SettingsCard {
                SettingsToggleRow(
                    title: String(localized: "Speech model in keyboard"),
                    detail: keyboardParakeetFits
                        ? OwnSpeechModelsSettings().isActive()
                            ? String(localized: "Dictates right in the keyboard, with Hex closed")
                            : String(localized: "Until it's ready, the keyboard uses Apple's speech recognition")
                        : String(localized: "This iPhone has the memory for Parakeet 110M only. Pick it below."),
                    overrideReason: keyboardSpeechOverride,
                    allowsTurningOffWhenOverridden: true,
                    isOn: $keyboardParakeet
                )
                .disabled(!keyboardParakeetFits)

                SettingsDivider()

                SpeechModelPicker(selected: speechModel) { option in
                    option.select()
                    withAnimation(HexMotion.settleAnimation(reduceMotion: reduceMotion)) {
                        speechModel = option
                    }
                    keyboardParakeet = KeyboardParakeetSettings().isEnabled && option.runs()
                }

                if speechModel.multilingualModel != nil {
                    MultilingualModelStatus(
                        download: dictation.multilingualDownload,
                        retry: { dictation.retryMultilingualParakeet() },
                        turnOff: { SpeechModelOption.parakeetV2.select(); speechModel = .parakeetV2 },
                        useMobileData: { dictation.useMobileDataForMultilingualParakeet() }
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }

                if speechModel == .cohereNano {
                    CohereNanoStatus(download: CohereNanoDownload.shared) {
                        dictation.cohereNanoChanged()
                        revision += 1
                    }
                }

                if keyboardParakeet, speechModel != .cohereNano {
                    KeyboardParakeetStatus(
                        download: KeyboardParakeetDownload.shared,
                        multilingual: speechModel.multilingualModel != nil,
                        offersMobileData: true
                    )
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }

            LabsSection(page: .speechModel, revision: $revision)
        }
        .onChange(of: keyboardParakeet) { _, enabled in
            guard enabled != KeyboardParakeetSettings().isEnabled else { return }
            KeyboardParakeetSettings().isEnabled = enabled
            DictationController.shared.keyboardParakeetChanged()
        }
        .onAppear {
            keyboardParakeet = KeyboardParakeetSettings().isOn
            speechModel = SpeechModelOption.current
            revision += 1
        }
    }
}
