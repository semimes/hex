import SwiftUI

/// Settings › Sidekick: the panels in the order of their tabs, each to hide, move or (a script's)
/// edit; Clipboard history, which works without Sidekick too; the macros; and, under Labs,
/// Sidekick's own switch.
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
                note(String(localized: "Sidekick is off. Turn it on under Labs, below, to use its panels and macros. Clipboard history works without it."))
            }
            PanelsSettingsSection(revision: $revision)
            ClipboardHistorySettingsSection(revision: $revision)
                .id("clipboardHistory")
            MacrosSettingsSection(revision: $revision)
            LabsSection(page: .sidekick, revision: $revision)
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
