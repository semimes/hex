import SwiftUI
import UIKit

/// Which keyboard Hex shows: the full keyboard (letters, with a Hex key to dictate) or the
/// dictation bar. Stored as `FullKeyboardSettings.isEnabled`.
private enum KeyboardChoice: CaseIterable {
    case full
    case dictationBar

    var label: String {
        switch self {
        case .full: String(localized: "Full")
        case .dictationBar: String(localized: "Dictation bar")
        }
    }
}

/// Settings › Keyboard › Auto-start, while the dictation bar is chosen.
private extension DictationBarAutoStart {
    var label: String {
        switch self {
        case .never: String(localized: "Never")
        case .whenSwitching: String(localized: "On switch")
        case .always: String(localized: "Always")
        }
    }

    var detail: String {
        switch self {
        case .never: String(localized: "Tap Dictate to start")
        case .whenSwitching: String(localized: "When you switch to Hex")
        case .always: String(localized: "Each time the dictation bar opens")
        }
    }
}

extension KeyHapticStrength {
    var label: String {
        switch self {
        case .light: String(localized: "Light")
        case .medium: String(localized: "Medium")
        case .strong: String(localized: "Strong")
        }
    }
}

private enum HexKeySide: CaseIterable {
    case left
    case right

    var label: String {
        switch self {
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        }
    }
}

/// Settings › Keys and layout: which keyboard, the Hex key's side, the number row (key flicks on an
/// iPad) and the emoji key, then the labs that change the keys. Look, Keyboard languages, Typing
/// and gestures and Haptics have their own pages (`KeyboardGroupPages.swift`).
struct KeyboardSettingsPage: View {
    /// `KeyboardSetupMonitor.fullAccessOn`.
    let fullAccessOn: Bool
    var needsAllowPasteSetting = false
    var onDismissAllowPasteSetting: () -> Void = {}
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0

    private var settings: FullKeyboardSettings { FullKeyboardSettings() }

    /// Hex is an iPhone app, so on an iPad its idiom says phone; the device's model doesn't.
    /// There the keyboard has Apple's iPad rows: no number row, and key flicks instead.
    static let runsOnIPad = UIDevice.current.model.hasPrefix("iPad")

    private var fullKeyboard: Bool {
        _ = revision
        return settings.isEnabled
    }

    private var compactKeyboardOverride: String? {
        _ = revision
        return !Self.runsOnIPad && settings.compactKeyboardActive
            ? String(localized: "Not used in Compact keyboard") : nil
    }

    private func binding<T>(_ keyPath: WritableKeyPath<FullKeyboardSettings, T>) -> Binding<T> {
        Binding(
            get: {
                _ = revision
                return FullKeyboardSettings()[keyPath: keyPath]
            },
            set: { value in
                var current = FullKeyboardSettings()
                current[keyPath: keyPath] = value
                revision += 1
            }
        )
    }

    /// The keyboard row's detail with the dictation bar chosen: the full keyboard needs Full Access.
    private var fullAccessNeed: String? {
        fullAccessOn ? nil : String(localized: "Needs Full Access")
    }

    var body: some View {
        SettingsPageScaffold(title: "Keys and layout") {
            if needsAllowPasteSetting {
                AllowPasteBanner(
                    openSettings: {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    },
                    dismiss: onDismissAllowPasteSetting
                )
            }

            // Which keyboard, the Hex key's side, the number row.
            SettingsCard {
                SettingsAdaptiveRow(
                    title: String(localized: "Keyboard"),
                    detail: fullKeyboard ? nil : fullAccessNeed
                ) {
                    SettingsSegments(
                        items: KeyboardChoice.allCases,
                        selected: fullKeyboard ? .full : .dictationBar,
                        label: \.label,
                        onSelect: { choice in
                            FullKeyboardSettings().isEnabled = choice == .full
                            revision += 1
                        }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 50)

                if !fullKeyboard {
                    SettingsDivider()

                    let autoStart = { _ = revision; return settings.dictationBarAutoStart }()
                    SettingsAdaptiveRow(title: String(localized: "Auto-start"), detail: autoStart.detail) {
                        SettingsSegments(
                            items: DictationBarAutoStart.allCases,
                            selected: autoStart,
                            label: \.label,
                            onSelect: { choice in
                                FullKeyboardSettings().dictationBarAutoStart = choice
                                revision += 1
                            }
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(minHeight: 50)
                }

                if fullKeyboard {
                    SettingsDivider()

                    let hexOnLeft = { _ = revision; return settings.hexKeyOnLeft }()
                    SettingsAdaptiveRow(title: String(localized: "Hex key")) {
                        SettingsSegments(
                            items: HexKeySide.allCases,
                            selected: hexOnLeft ? .left : .right,
                            label: \.label,
                            onSelect: { side in
                                FullKeyboardSettings().hexKeyOnLeft = side == .left
                                revision += 1
                            }
                        )
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 50)

                    SettingsDivider()

                    if Self.runsOnIPad {
                        SettingsToggleRow(
                            title: String(localized: "Key flicks"),
                            detail: String(localized: "Pull a key down to type the character above its letter"),
                            isOn: binding(\.keyFlicks)
                        )
                    } else {
                        SettingsToggleRow(
                            title: String(localized: "Number row"),
                            detail: String(localized: "Shows 1 to 0 above the letters"),
                            overrideReason: compactKeyboardOverride,
                            isOn: binding(\.numberRow)
                        )

                        let showsNumberRow = { _ = revision; return settings.numberRow }()
                        if showsNumberRow {
                            SettingsDivider()
                            NumberRowHeightRow(revision: $revision, overrideReason: compactKeyboardOverride)
                        }
                    }
                }
            }

            SettingsSectionHeader(title: "Emoji")

            SettingsCard {
                SettingsToggleRow(
                    title: String(localized: "Emoji key"),
                    detail: fullKeyboard
                        ? String(localized: "Opens all emoji from the keyboard")
                        : String(localized: "An emoji key on the dictation bar"),
                    isOn: binding(\.emojiKey)
                )
            }

            if fullKeyboard {
                KeyboardPracticeField()
            }

            LabsSection(page: .keyboard, revision: $revision)
        }
        .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: fullKeyboard)
        .onAppear {
            revision += 1
        }
    }
}

/// Settings › Keys and layout › Number row height: the number row's pitch as a share of a letter
/// row's, from a little over half (0.6) to a whole row, saved as the slider lets go.
private struct NumberRowHeightRow: View {
    @Binding var revision: Int
    var overrideReason: String?
    @State private var dragging: Double?

    private var stored: Double { _ = revision; return Double(FullKeyboardSettings().numberRowRatio) }

    var body: some View {
        let range = KeyboardMetrics.numberRowRatioRange
        let value = dragging ?? stored
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "Number row height"))
                    .font(.body)
                    .foregroundStyle(overrideReason == nil ? HexTheme.textBase : HexTheme.textMuted)
                    .settingsSearchTarget(String(localized: "Number row height"))
                Spacer(minLength: 8)
                Text(value.formatted(.percent.precision(.fractionLength(0))))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(HexTheme.textMuted)
            }
            Slider(
                value: Binding(get: { value }, set: { dragging = $0 }),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 0.05
            ) { editing in
                guard !editing, let chosen = dragging else { return }
                FullKeyboardSettings().numberRowRatio = CGFloat(chosen)
                dragging = nil
                revision += 1
            }
            .tint(overrideReason == nil ? HexTheme.success : HexTheme.textMuted)
            .disabled(overrideReason != nil)
            .accessibilityLabel(String(localized: "Number row height"))
            .accessibilityValue(String(localized: "\(value.formatted(.percent.precision(.fractionLength(0)))) of a letter row"))
            Text(overrideReason ?? String(localized: "Of a letter row's height"))
                .font(.caption)
                .foregroundStyle(HexTheme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
