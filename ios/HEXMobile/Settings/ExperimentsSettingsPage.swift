import SwiftUI

/// Labs' filter: every lab, or only those that are on.
private enum LabsFilter: CaseIterable {
    case all
    case on

    var label: String {
        switch self {
        case .all: String(localized: "All")
        case .on: String(localized: "On")
        }
    }
}

/// Settings › Labs: every lab's switch, under the name of the group whose page ends with it
/// (`LabsSection`), so a lab sits under the same name in both places. Each keeps its own default:
/// most are off until turned on, and some, such as Adaptive touch and Settings search, are on
/// until turned off. Smart context autocorrect is the one with a download (`TypingLMDownload`).
struct ExperimentsSettingsPage: View {
    @State private var revision = 0
    @State private var filter = LabsFilter.all
    /// The card a scene opens the page at.
    private let startsAt: String? = SettingsSnapshotFixture.opensAtTypingStats
        ? "typingStats" : SettingsSnapshotFixture.opensAtAdaptiveRules ? "adaptiveRules" : nil

    /// The groups, in Home's order, then this app's own labs.
    private static let groups = SettingsPage.homeCards.joined().filter { $0 != .experiments } + [.experiments]

    var body: some View {
        SettingsPageScaffold(title: "Labs", startsAt: startsAt) {
            SettingsSegments(items: LabsFilter.allCases, selected: filter, label: \.label) { filter = $0 }
                .accessibilityLabel(String(localized: "Show"))

            ForEach(Self.groups, id: \.self) { page in
                LabsSection(page: page, place: .labs, onlyOn: filter == .on, revision: $revision)
            }

            if filter == .all {
                SettingsSectionHeader(title: "Built in")
                SettingsCard {
                    TweakInfoRow(
                        title: String(localized: "Shared settings when sideloaded"),
                        detail: String(localized: "The app and keyboard find their shared settings however SideStore or Zeus signs them"),
                        status: String(localized: "Always on")
                    )
                }
            }

            // Testers tell the team how an experiment went (absent without a report key).
            if Feedback.isAvailable {
                SettingsCard {
                    FeedbackRow(screen: "Settings › Labs", dictation: DictationController.shared)
                }
                .padding(.top, 8)
            }
        }
        .onAppear { revision += 1 }
    }
}
