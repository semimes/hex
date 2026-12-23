import SwiftUI

/// Settings › Labs › Sidekick: the switch, and while it's on where the column goes.
struct SidekickSettingsSection: View {
    @Binding var revision: Int

    private var isOn: Bool {
        _ = revision
        return SidekickSettings().isEnabled
    }

    private var placement: SidekickPlacement {
        _ = revision
        return SidekickSettings().placement
    }

    var body: some View {
        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Sidekick"),
                detail: String(localized: "A column beside the keys with the bar's tools, your recent clips and macros. The Sidekick tool in the bar shows it"),
                overrideReason: FullKeyboardSettings().barTools ? nil : String(localized: "Requires Tools in the bar"),
                allowsTurningOffWhenOverridden: true,
                isOn: Binding(
                    get: { isOn },
                    set: {
                        SidekickSettings().isEnabled = $0
                        revision += 1
                    }
                )
            )
            if isOn {
                SettingsDivider()
                placementRow
            }
        }
    }

    private var placementRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            SettingsAdaptiveRow(title: String(localized: "Placement")) {
                Menu {
                    ForEach(SidekickPlacement.allCases, id: \.self) { option in
                        Button {
                            SidekickSettings().placement = option
                            revision += 1
                        } label: {
                            if placement == option {
                                Label(option.label, systemImage: "checkmark")
                            } else {
                                Text(option.label)
                            }
                        }
                    }
                } label: {
                    SettingsMenuValue(value: placement.label)
                }
                .accessibilityLabel(String(localized: "Placement"))
            }
            Text("Automatic puts it beside the keys on an iPad, an unfolded phone or a turned iPhone, and slides the keys aside where it's narrower.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }
}

extension SidekickPlacement {
    var label: String {
        switch self {
        case .automatic: String(localized: "Automatic")
        case .slide: String(localized: "Slide aside")
        case .sideBySide: String(localized: "Side by side")
        }
    }
}
