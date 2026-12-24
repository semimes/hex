import SwiftUI

/// Settings › Labs › Sidekick, first on the page: the one switch, and the way to its panels.
struct SidekickSettingsSection: View {
    @Binding var revision: Int

    var body: some View {
        SettingsSectionHeader(title: "Sidekick")

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Sidekick"),
                detail: String(localized: "Slide off the Hex key for dictation, your clipboard, macros, a calculator, symbols and keyboard settings. Let go on what you want."),
                isOn: Binding(
                    get: {
                        _ = revision
                        return SidekickSettings().isEnabled
                    },
                    set: {
                        SidekickSettings().isEnabled = $0
                        revision += 1
                    }
                )
            )
            SettingsDivider()
            NavigationLink(value: SettingsPage.sidekick) {
                SettingsLinkLabel(title: String(localized: "Panels, clipboard and macros"))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Settings › Labs › Sidekick › Panels, clipboard and macros: the panels in the order of their tabs,
/// each to hide, move or (a script's) edit; Clipboard history, which works without Sidekick too;
/// and the macros.
struct SidekickSettingsPage: View {
    @State private var revision = 0

    /// Where the next one opens: Macros when the keyboard's Edit sent Hex here
    /// (`KeyboardLaunchRequest.macroSettings`), or the `settings-sidekick-on-macros[-edit]` scenes.
    static var opensAt: String?
    @State private var startsAt = Self.takeOpensAt()

    private static func takeOpensAt() -> String? {
        defer { opensAt = nil }
        if let opensAt { return opensAt }
        if SettingsSnapshotFixture.scene?.contains("-macros") == true { return MacrosSettingsSection.anchor }
        return SettingsSnapshotFixture.opensAtClipboardHistory ? "clipboardHistory" : nil
    }

    var body: some View {
        SettingsPageScaffold(title: "Sidekick", startsAt: startsAt) {
            if !SidekickSettings().isEnabled {
                note(String(localized: "Sidekick is off. Turn it on in Settings › Labs to use its panels and macros. Clipboard history works without it."))
            }
            PanelsSettingsSection(revision: $revision)
            ClipboardHistorySettingsSection(revision: $revision)
                .id("clipboardHistory")
            MacrosSettingsSection(revision: $revision)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(HexTheme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

extension SidekickPlacement {
    var label: String {
        switch self {
        case .floating: String(localized: "Floating")
        case .beside: String(localized: "Beside the keys")
        }
    }
}
