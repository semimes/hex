import SwiftUI
import UIKit

extension Binding {
    /// A `FullKeyboardSettings` value for a settings page: reading it follows `revision`, and
    /// setting it bumps `revision` so the page redraws what depends on it.
    @MainActor
    static func keyboard(_ keyPath: WritableKeyPath<FullKeyboardSettings, Value>, revision: Binding<Int>) -> Binding<Value> {
        Binding(
            get: {
                _ = revision.wrappedValue
                return FullKeyboardSettings()[keyPath: keyPath]
            },
            set: { value in
                var current = FullKeyboardSettings()
                current[keyPath: keyPath] = value
                revision.wrappedValue += 1
            }
        )
    }
}

/// What a keyboard page says with the dictation bar chosen, where its settings don't apply.
private struct NeedsFullKeyboardNote: View {
    var body: some View {
        NavigationLink(value: HomeRoute.settings(.keyboard)) {
            SettingsLinkLabel(
                title: String(localized: "These need the full keyboard"),
                detail: String(localized: "Choose Full in Keys and layout")
            )
        }
        .buttonStyle(.plain)
        .background(HexTheme.bgBase, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
    }
}

/// The keyboard as it looks now, in its theme and key size: on Home it opens Look, and Look shows
/// it above its settings.
struct KeyboardLookPreview: View {
    var revision = 0

    private var caption: String {
        _ = revision
        let settings = FullKeyboardSettings()
        let colors = settings.keyboardThemesEnabled
            ? KeyboardThemesPage.name(of: settings.keyboardTheme) : String(localized: "Standard colors")
        let size = settings.keySizeLab
            ? settings.keySize.preset?.label ?? String(localized: "Custom") : String(localized: "Standard keys")
        return "\(colors) · \(size)"
    }

    var body: some View {
        let _ = revision
        let settings = FullKeyboardSettings()
        VStack(spacing: 8) {
            KeyboardSizePreview(
                size: settings.activeKeySize,
                orientation: .portrait,
                palette: FullKeyboardPalette(isDark: true, style: settings.effectiveKeyStyle)
            )
            Text(caption)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
        }
    }
}

/// The field to try the keyboard in, at the end of Keys and layout and Typing and gestures.
struct KeyboardPracticeField: View {
    @State private var text = ""

    var body: some View {
        TextField("Test keyboard…", text: $text, axis: .vertical)
            .font(.body)
            .foregroundStyle(HexTheme.textBase)
            .lineLimit(1...4)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(HexTheme.bgBase, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
    }
}

/// Settings › Look: the keyboard as it looks, key pop-ups and animated suggestions, then the
/// labs for colors, key size and the steady bar.
struct LookSettingsPage: View {
    @State private var revision = 0

    var body: some View {
        let fullKeyboard = { _ = revision; return FullKeyboardSettings().isEnabled }()
        SettingsPageScaffold(title: "Look") {
            if fullKeyboard {
                KeyboardLookPreview(revision: revision)
                SettingsCard {
                    SettingsToggleRow(title: String(localized: "Key pop-ups"), isOn: .keyboard(\.keyPopups, revision: $revision))
                    SettingsDivider()
                    SettingsToggleRow(
                        title: String(localized: "Animate suggestions"),
                        isOn: .keyboard(\.animateSuggestions, revision: $revision)
                    )
                }
            } else {
                NeedsFullKeyboardNote()
            }
            LabsSection(page: .look, revision: $revision)
        }
        .onAppear { revision += 1 }
    }
}

/// Settings › Keyboard languages: the languages you type in, what's always on for them, then the
/// labs for switching and bilingual typing.
struct KeyboardLanguagesSettingsPage: View {
    @State private var revision = 0

    var body: some View {
        let fullKeyboard = { _ = revision; return FullKeyboardSettings().isEnabled }()
        SettingsPageScaffold(title: "Keyboard languages") {
            if fullKeyboard {
                SettingsCard {
                    KeyboardLanguagesRow()
                }
            } else {
                NeedsFullKeyboardNote()
            }

            SettingsSectionHeader(title: "Built in")
            SettingsCard {
                TweakInfoRow(
                    title: String(localized: "Gboard word models"),
                    detail: String(localized: "English and Romanian autocorrect read Gboard's word lists and word pairs; Romanian names keep their capitals, and its common words don't gain one"),
                    status: String(localized: "Always on")
                )
                SettingsDivider()
                TweakInfoRow(
                    title: String(localized: "Romanian diacritics"),
                    detail: String(localized: "Adds ă, â, î, ș and ț as you type Romanian"),
                    status: String(localized: "Always on")
                )
                SettingsDivider()
                TweakInfoRow(
                    title: String(localized: "Keyboard language in the Hex menu"),
                    detail: String(localized: "With two or more languages, drag off the Hex key to switch"),
                    status: String(localized: "Always on")
                )
            }

            LabsSection(page: .languages, revision: $revision)
        }
        .onAppear { revision += 1 }
    }
}

/// Settings › Typing and gestures: corrections, swipe, vocabulary and emoji, then the typing labs.
struct TypingSettingsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0
    @State private var emojiHistoryEmpty = EmojiUsageStore().isEmpty
    @State private var confirmingClearEmoji = false

    private var settings: FullKeyboardSettings { _ = revision; return FullKeyboardSettings() }

    /// Swipe typing's detail: the layouts that swipe.
    private var swipeLanguages: String {
        let current = settings
        guard current.swipeMoreLanguages else { return String(localized: "English and Spanish only") }
        guard current.spatialAutocorrect, current.germanSpatialAutocorrect else {
            return String(localized: "English, Spanish, French, Polish and Romanian")
        }
        return String(localized: "English, Spanish, French, Polish, Romanian and German")
    }

    var body: some View {
        let fullKeyboard = settings.isEnabled
        let autocorrect = settings.autocorrect
        // The emoji key or the strip's emoji suggestions: either keeps the emoji history.
        let emoji = settings.emojiKey || (fullKeyboard && settings.emojiSuggestions)
        SettingsPageScaffold(title: "Typing and gestures") {
            if fullKeyboard {
                SettingsCard {
                    SettingsToggleRow(
                        title: String(localized: "Auto-capitalization"),
                        isOn: .keyboard(\.autoCapitalization, revision: $revision)
                    )
                    SettingsDivider()
                    SettingsToggleRow(
                        title: String(localized: "Autocorrect"),
                        detail: String(localized: "Fixes typos when you press space"),
                        isOn: .keyboard(\.autocorrect, revision: $revision)
                    )
                    if autocorrect {
                        SettingsDivider()
                        SettingsToggleRow(
                            title: String(localized: "Spatial autocorrect"),
                            detail: String(localized: "English, Spanish, French, Polish and Romanian only"),
                            isOn: .keyboard(\.spatialAutocorrect, revision: $revision)
                        )
                    }
                    SettingsDivider()
                    SettingsToggleRow(
                        title: String(localized: "Swipe typing"),
                        detail: swipeLanguages,
                        isOn: .keyboard(\.swipeTyping, revision: $revision)
                    )
                    SettingsDivider()
                    SettingsToggleRow(
                        title: String(localized: "Suggest swear words"),
                        isOn: .keyboard(\.suggestSwearWords, revision: $revision)
                    )
                    SettingsDivider()
                    KeyboardVocabularyRow()
                }
            } else {
                NeedsFullKeyboardNote()
            }

            if fullKeyboard || emoji {
                SettingsSectionHeader(title: "Emoji")
                SettingsCard {
                    // The dictation bar has no strip to suggest in.
                    if fullKeyboard {
                        SettingsToggleRow(
                            title: String(localized: "Emoji suggestions"),
                            detail: String(localized: "Suggests 😭 as you type cry"),
                            isOn: .keyboard(\.emojiSuggestions, revision: $revision)
                        )
                    }
                    if emoji {
                        if fullKeyboard {
                            SettingsDivider()
                        }
                        clearEmojiHistory
                    }
                }
            }

            if fullKeyboard {
                KeyboardPracticeField()
            }

            LabsSection(page: .typing, revision: $revision)
        }
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: autocorrect)
        .onAppear {
            emojiHistoryEmpty = EmojiUsageStore().isEmpty
            revision += 1
        }
    }

    private var clearEmojiHistory: some View {
        Button {
            confirmingClearEmoji = true
        } label: {
            Text("Clear emoji history")
                .font(.body)
                .foregroundStyle(emojiHistoryEmpty ? HexTheme.textFaint : HexTheme.danger)
                .settingsSearchTarget(String(localized: "Clear emoji history"))
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(emojiHistoryEmpty)
        .confirmationDialog("Clear emoji history?", isPresented: $confirmingClearEmoji, titleVisibility: .visible) {
            Button("Clear", role: .destructive) {
                EmojiUsageStore().clear()
                emojiHistoryEmpty = true
            }
        }
    }
}

/// Settings › Haptics: key taps and their strength (or the feel pad), then the haptics labs.
struct HapticsSettingsPage: View {
    /// `KeyboardSetupMonitor.fullAccessOn`: haptics need Full Access.
    let fullAccessOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0

    private var settings: FullKeyboardSettings { _ = revision; return FullKeyboardSettings() }

    /// Choosing a Strength plays one key tick at it, as the keyboard's keys will feel.
    private func previewKeyTick(_ feel: KeyHapticFeel) {
        UIImpactFeedbackGenerator(style: FullKeyboardView.keyTickStyle(feel))
            .impactOccurred(intensity: FullKeyboardView.keyTickIntensity(feel))
    }

    var body: some View {
        let haptics = settings.haptics
        SettingsPageScaffold(title: "Haptics") {
            SettingsCard {
                SettingsToggleRow(
                    title: String(localized: "Haptics"),
                    detail: fullAccessOn ? nil : String(localized: "Needs Full Access"),
                    isOn: .keyboard(\.haptics, revision: $revision)
                )

                if haptics {
                    SettingsDivider()
                    if settings.hapticFeelPad {
                        HapticFeelPad(feel: settings.hapticFeel) { chosen in
                            FullKeyboardSettings().hapticFeel = chosen
                            revision += 1
                        }
                    } else {
                        SettingsAdaptiveRow(title: String(localized: "Strength")) {
                            SettingsSegments(
                                items: KeyHapticStrength.allCases,
                                selected: settings.hapticStrength,
                                label: \.label,
                                onSelect: { choice in
                                    FullKeyboardSettings().hapticStrength = choice
                                    revision += 1
                                    previewKeyTick(KeyHapticFeel(choice))
                                }
                            )
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                    }
                }
            }
            LabsSection(page: .haptics, revision: $revision)
        }
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: haptics)
        .onAppear { revision += 1 }
    }
}

/// Settings › Profiles and rules, and Settings › Typing statistics: pages that are all labs.
struct LabsOnlySettingsPage: View {
    let page: SettingsPage
    @State private var revision = 0
    private let startsAt: String? = SettingsSnapshotFixture.opensAtTypingStats
        ? "typingStats" : SettingsSnapshotFixture.opensAtAdaptiveRules ? "adaptiveRules" : nil

    private var intro: String {
        switch page {
        case .statistics: String(localized: "Words, speed and streak each day, counted on this device. Never what you type.")
        default: String(localized: "Whole keyboard setups saved under names, and rules that change a few settings by themselves.")
        }
    }

    var body: some View {
        SettingsPageScaffold(title: LocalizedStringKey(page.title), startsAt: startsAt) {
            Text(intro)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            LabsSection(page: page, revision: $revision)
        }
        .onAppear { revision += 1 }
    }
}
