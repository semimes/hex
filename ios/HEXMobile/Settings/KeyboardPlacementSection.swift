import SwiftUI

/// Settings › Keyboard › One-handed and split (`KeyboardPlacementSettings`): one-handed mode on
/// an iPhone held upright, its side and width; the split keyboard on an iPad's docked keyboard
/// and an iPhone turned sideways, and its gap. Each shows only while its Settings › Labs switch
/// is on. Both are off until chosen, and the Hex key's
/// menu turns either on and off where it applies.
struct KeyboardPlacementSection: View {
    @Binding var revision: Int
    /// Hex is an iPhone app, so on an iPad its idiom says phone; the device's model doesn't.
    let runsOnIPad: Bool

    private var settings: KeyboardPlacementSettings { _ = revision; return KeyboardPlacementSettings() }

    private func binding(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(get: { _ = revision; return get() }, set: { set($0); revision += 1 })
    }

    var body: some View {
        // Each mode shows only while its Settings › Labs switch is on.
        let showsOneHanded = !runsOnIPad && settings.oneHandedLab
        let showsSplit = settings.splitLab
        if showsOneHanded || showsSplit {
            SettingsSectionHeader(title: showsOneHanded && showsSplit ? "One-handed and split" : showsSplit ? "Split" : "One-handed")

            SettingsCard {
                if showsOneHanded {
                    oneHandedRows
                }
                if showsOneHanded && showsSplit {
                    SettingsDivider()
                }
                if showsSplit {
                    splitRows
                }
            }
        }
    }

    @ViewBuilder
    private var oneHandedRows: some View {
        SettingsToggleRow(
            title: String(localized: "One-handed"),
            detail: String(localized: "Keys under one thumb when upright. The Hex key's menu turns it on and off."),
            isOn: binding(get: { KeyboardPlacementSettings().oneHandedOn }, set: { KeyboardPlacementSettings().oneHandedOn = $0 })
        )

        if settings.oneHandedOn {
            SettingsDivider()

            SettingsAdaptiveRow(title: String(localized: "Side")) {
                SettingsSegments(
                    items: OneHandedSide.allCases,
                    selected: settings.oneHandedSide,
                    label: \.label,
                    onSelect: { side in
                        KeyboardPlacementSettings().oneHandedSide = side
                        revision += 1
                    }
                )
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)

            SettingsDivider()

            PlacementSliderRow(
                title: String(localized: "Width"),
                caption: String(localized: "Of the screen's width"),
                range: OneHandedChoice.widthRange,
                stored: settings.oneHandedWidth,
                save: { KeyboardPlacementSettings().oneHandedWidth = $0; revision += 1 }
            )
        }
    }

    @ViewBuilder
    private var splitRows: some View {
        SettingsToggleRow(
            title: String(localized: "Split keyboard"),
            detail: runsOnIPad
                ? String(localized: "Pulls the keys to both sides. The Hex key's menu turns it on and off.")
                : String(localized: "Pulls the keys to both sides when turned. The Hex key's menu turns it on and off."),
            isOn: binding(get: { KeyboardPlacementSettings().splitOn }, set: { KeyboardPlacementSettings().splitOn = $0 })
        )

        if settings.splitOn {
            SettingsDivider()

            PlacementSliderRow(
                title: String(localized: "Gap"),
                caption: String(localized: "Of the keyboard's width, between the halves"),
                range: KeyboardSplitChoice.gapRange,
                stored: settings.splitGap,
                save: { KeyboardPlacementSettings().splitGap = $0; revision += 1 }
            )
        }
    }
}

private extension OneHandedSide {
    var label: String {
        switch self {
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        }
    }
}

/// A share picked on a slider, saved when the drag ends, as Number row height's is.
private struct PlacementSliderRow: View {
    let title: String
    let caption: String
    let range: ClosedRange<CGFloat>
    let stored: CGFloat
    let save: (CGFloat) -> Void
    @State private var dragging: Double?

    var body: some View {
        let value = dragging ?? Double(stored)
        let percent = value.formatted(.percent.precision(.fractionLength(0)))
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                Spacer(minLength: 8)
                Text(percent)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(HexTheme.textMuted)
            }
            Slider(
                value: Binding(get: { value }, set: { dragging = $0 }),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 0.01
            ) { editing in
                guard !editing, let chosen = dragging else { return }
                save(CGFloat(chosen))
                dragging = nil
            }
            .tint(HexTheme.success)
            .accessibilityLabel(title)
            .accessibilityValue(percent)
            Text(caption)
                .font(.caption)
                .foregroundStyle(HexTheme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
